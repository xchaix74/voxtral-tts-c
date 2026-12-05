/* Voxtral-TTS-C FAT - OpenAI-compatible server, Pure C, GPU ONLY
 * POST /v1/audio/speech - OpenAI TTS standard
 * Input max 4096, speed 0.25-4.0, response_format opus REQUIRED, mp3/aac/flac/wav/pcm optional
 * Voice map: OpenAI name -> Voxtral voice. Onyx is a voice name, not a version.
 * Calls ./voxtral_tts_cuda + ffmpeg. No Python, no external JSON lib.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <arpa/inet.h>
#include <sys/socket.h>
#include <sys/wait.h>

// PORT from env VOXTRAL_PORT, default 9146 FAT (9145 STD, 9146 FAT)
#define MAX_BODY 8192
#define MAX_INPUT 4096

static const char *map_voice(const char *v) {
    if (!v || !*v) return "neutral_female";
    if (!strcmp(v, "alloy") || !strcmp(v, "nova") || !strcmp(v, "shimmer")) return "neutral_female";
    if (!strcmp(v, "echo") || !strcmp(v, "fable") || !strcmp(v, "sage")) return "neutral_male";
    if (!strcmp(v, "onyx") || !strcmp(v, "ballad") || !strcmp(v, "coral")) return "casual_male";
    if (!strcmp(v, "ash") || !strcmp(v, "verse") || !strcmp(v, "marin") || !strcmp(v, "cedar")) return "casual_female";
    return "neutral_female";
}

static int find_json_string(const char *body, const char *key, char *out, int outcap) {
    char pat[64];
    snprintf(pat, sizeof(pat), "\"%s\"", key);
    const char *p = strstr(body, pat);
    if (!p) return 0;
    p = strchr(p + strlen(pat), ':');
    if (!p) return 0;
    p++;
    while (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\r') p++;
    if (*p != '"') return 0;
    p++;
    int i = 0;
    while (*p && *p != '"' && i < outcap - 1) {
        if (*p == '\\' && *(p + 1) == '"') { out[i++] = '"'; p += 2; continue; }
        if (*p == '\\' && *(p + 1) == 'n') { out[i++] = ' '; p += 2; continue; }
        out[i++] = *p++;
    }
    out[i] = 0;
    return 1;
}

static double find_json_number(const char *body, const char *key, double def) {
    char pat[64];
    snprintf(pat, sizeof(pat), "\"%s\"", key);
    const char *p = strstr(body, pat);
    if (!p) return def;
    p = strchr(p + strlen(pat), ':');
    if (!p) return def;
    return atof(p + 1);
}

static void send_json_error(int fd, int code, const char *msg) {
    char buf[1024];
    int n = snprintf(buf, sizeof(buf),
        "HTTP/1.1 %d Bad Request\r\nContent-Type: application/json\r\nConnection: close\r\n\r\n"
        "{\"error\":{\"message\":\"%s\",\"type\":\"invalid_request_error\"}}",
        code, msg);
    send(fd, buf, n, 0);
}

static void send_file(int fd, const char *path, const char *ctype) {
    FILE *f = fopen(path, "rb");
    if (!f) { send_json_error(fd, 500, "failed to read output"); return; }
    fseek(f, 0, SEEK_END);
    long sz = ftell(f);
    fseek(f, 0, SEEK_SET);
    char hdr[512];
    int hn = snprintf(hdr, sizeof(hdr),
        "HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %ld\r\nConnection: close\r\n\r\n", ctype, sz);
    send(fd, hdr, hn, 0);
    char b[8192];
    size_t r;
    while ((r = fread(b, 1, sizeof(b), f)) > 0) send(fd, b, r, 0);
    fclose(f);
}

int main(void) {
    const char *weights = getenv("VOXTRAL_WEIGHTS");
    if (!weights || !*weights) weights = "/weights";
    int srv = socket(AF_INET, SOCK_STREAM, 0);
    if (srv < 0) { perror("socket"); return 1; }
    int opt = 1;
    setsockopt(srv, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt));
    struct sockaddr_in addr = {0};
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = INADDR_ANY;
    int PORT = atoi(getenv("VOXTRAL_PORT") ? getenv("VOXTRAL_PORT") : "9146");
    addr.sin_port = htons(PORT);
    if (bind(srv, (struct sockaddr*)&addr, sizeof(addr)) < 0) { perror("bind"); return 1; }
    if (listen(srv, 16) < 0) { perror("listen"); return 1; }
    printf("Voxtral-TTS-C FAT server listening on 0.0.0.0:%d, weights=%s, gpu=sm_120, cuda=13.5.0\n", PORT, weights);
    fflush(stdout);
    for (;;) {
        int fd = accept(srv, NULL, NULL);
        if (fd < 0) continue;
        char req[MAX_BODY];
        int n = recv(fd, req, sizeof(req) - 1, 0);
        if (n <= 0) { close(fd); continue; }
        req[n] = 0;
        if (strstr(req, "GET /health")) {
            const char *h = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nConnection: close\r\n\r\n{\"status\":\"ok\",\"gpu\":\"sm_120\",\"cuda\":\"13.5.0\"}";
            send(fd, h, strlen(h), 0);
            close(fd);
            continue;
        }
        if (!strstr(req, "POST /v1/audio/speech")) {
            send_json_error(fd, 404, "not found, use POST /v1/audio/speech");
            close(fd);
            continue;
        }
        char *body = strstr(req, "\r\n\r\n");
        if (!body) { send_json_error(fd, 400, "missing body"); close(fd); continue; }
        body += 4;
        char input[MAX_INPUT + 1] = {0};
        char voice[64] = {0};
        char fmt[16] = {0};
        if (!find_json_string(body, "input", input, sizeof(input)) || !*input) {
            send_json_error(fd, 400, "input is required");
            close(fd);
            continue;
        }
        if ((int)strlen(input) > MAX_INPUT) {
            send_json_error(fd, 400, "input exceeds 4096 characters");
            close(fd);
            continue;
        }
        find_json_string(body, "voice", voice, sizeof(voice));
        find_json_string(body, "response_format", fmt, sizeof(fmt));
        double speed = find_json_number(body, "speed", 1.0);
        if (speed < 0.25) speed = 0.25;
        if (speed > 4.0) speed = 4.0;
        if (!*fmt) strcpy(fmt, "opus");
        const char *vvoice = map_voice(voice);
        char wavpath[] = "/tmp/fat_out.wav";
        char cmd[8192];
        /* Escape double quotes in input for shell */
        char esc[MAX_INPUT * 2 + 1] = {0};
        int ei = 0;
        for (int i = 0; input[i] && ei < (int)sizeof(esc) - 2; i++) {
            if (input[i] == '"') { esc[ei++] = '\\'; esc[ei++] = '"'; }
            else esc[ei++] = input[i];
        }
        esc[ei] = 0;
        snprintf(cmd, sizeof(cmd), "./voxtral_tts_cuda -d %s -v %s -o %s \"%s\" 2>/tmp/fat_tts.log",
            weights, vvoice, wavpath, esc);
        int rc = system(cmd);
        if (rc != 0) { send_json_error(fd, 500, "tts generation failed"); close(fd); continue; }
        if (!strcmp(fmt, "wav")) {
            send_file(fd, wavpath, "audio/wav");
        } else if (!strcmp(fmt, "pcm")) {
            char pcm[] = "/tmp/fat_out.pcm";
            char c2[512];
            snprintf(c2, sizeof(c2), "ffmpeg -nostdin -y -v error -i %s -f s16le -ac 1 -ar 24000 %s", wavpath, pcm);
            system(c2);
            send_file(fd, pcm, "audio/L16; rate=24000");
        } else {
            const char *ct = "audio/mpeg";
            if (!strcmp(fmt, "opus")) ct = "audio/opus";
            else if (!strcmp(fmt, "aac")) ct = "audio/aac";
            else if (!strcmp(fmt, "flac")) ct = "audio/flac";
            else strcpy(fmt, "mp3");
            char outp[64];
            snprintf(outp, sizeof(outp), "/tmp/fat_out.%s", fmt);
            char c2[1024];
            if (speed != 1.0)
                snprintf(c2, sizeof(c2), "ffmpeg -nostdin -y -v error -i %s -filter:a atempo=%.3f,volume=7.0,alimiter=limit=0.99 -ar 24000 %s", wavpath, speed, outp);
            else
                snprintf(c2, sizeof(c2), "ffmpeg -nostdin -y -v error -i %s -af volume=7.0,alimiter=limit=0.99 -ar 24000 %s", wavpath, outp);
            system(c2);
            send_file(fd, outp, ct);
        }
        close(fd);
    }
    return 0;
}
