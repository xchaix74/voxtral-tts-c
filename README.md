# Voxtral-TTS-C — STD (CPU)

Pure C inference for Mistral Voxtral-4B-TTS-2603. Fork from mudler/voxtral-tts.c.

> STD stays CPU. FAT is a fork from STD for CUDA sm_120. Do NOT convert STD to CUDA.

## Verdict (STD CPU, node1)

- Engine: PASS. Loads 386 tensors, generates audio.
- Voice for Cikgu Sayang (CS): FAIL. Heard clearly after loudnorm, but US slang for Bahasa Melayu, whispering timbre, not baku / tegas like TV3 news reader.
- Speed for CS: FAIL on CPU. 52.08s audio needs 40m47s, RTF ~47x.
- CUDA only speeds up, does NOT fix slang.

Full results: [docs/README.md](docs/README.md)
Changelog: [docs/CHANGELOG.md](docs/CHANGELOG.md)

## Layout


Show less
voxtral-tts-c/
docs/ — STD docs
src/ — STD source, CPU only
fat/ — FAT fork from src/, CUDA sm_120 only, 1.0.0-fat, port 9146, opus default - BUILT + PUSHED
std/ — STD test outputs, local only, NOT for GitHub
weights — symlink to ../voxtral-tts/weights, do NOT download again

Code

## Build STD (CPU)

```bash
cd src
make
./voxtral_tts -d ../weights -v neutral_female -o ../std/hello-world-c.wav "Hello world"

Show less
Loudnorm, keep 24kHz (do NOT use 192kHz file):

Bash
ffmpeg -y -i ../std/hello-world-c.wav -af loudnorm=I=-14:TP=-1:LRA=11,aresample=24000 ../std/hello-world-c-loud24.wav
Tested
Hello world: 34 frames, 2.72s, real 2m16s, RTF ∼50x, original mean -37.0 dB, loud mean -14.2 dB.
ms/3 BM (528 chars): 651 frames, 52.08s, real 40m47s, RTF ∼47x, original mean -45.7 dB, loud mean -17.5 dB.
Rules
Do NOT delete ../voxtral-tts/ (STD-21 sglang-omni).
Do NOT download weights again. Reuse via symlink.
Do NOT upload std/*.wav, weights, backups, logs to GitHub.
Code/docs in English. Chat in Bahasa Melayu Malaysia.
License: GFGF @ 2GF — I got free, I give free.
Model weights: Mistral AI, CC BY-NC 4.0. Engine: MIT (mudler).
References
mudler/voxtral-tts.c — main TTS reference
antirez/voxtral.c — STT reference, KIV
mistralai/Voxtral-4B-TTS-2603 — model
