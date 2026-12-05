# CHANGELOG — Voxtral-TTS-C

## 1.0.0-fat - 2026-12-06 - FAT GPU

- Pure C CUDA sm_120, CUDA 13.5.0, GPU ONLY, no CPU fallback
- Port 9146 FAT (9145 STD), VOXTRAL_PORT env
- OpenAI POST /v1/audio/speech, default opus, volume+alimiter, no loudnorm, ffmpeg -nostdin
- dev-c.sh CG pool-first, Dockerfile ARG CG_AVAILABLE, do_start gpus+weights
- DockerHub xchaix74/voxtral-tts-c:fat + :1.0.0-fat digest 171cee36c866
- Test EN1 transcripts/en/1.txt 205 chars: 157K opus, 17.44s, clear English female


All changes in English. Chat in Bahasa Melayu Malaysia.

## [STD 1.0.0] — 2026-12-05 — CPU STD

### Added
- Fork from mudler/voxtral-tts.c (MIT) as STD CPU.
- Layout: docs/, src/ (STD CPU), fat/ (fork from src, NOT built yet), std/ (local test outputs), weights symlink to ../voxtral-tts/weights.
- docs/README.md with STD verdict, benchmarks, volume, listening verdict.

### Tested (node1, CPU OpenBLAS)
- Test 1: "Hello world", 34 frames, 2.72s, real 2m16.094s, RTF ~50x.
- Test 1 volume: original mean -37.0 dB, max -23.9 dB. Loudnorm I=-14 + aresample 24000: mean -14.2 dB, max -1.0 dB.
- Test 2: ms/3 BM 528 chars, 651 frames, 52.08s, real 40m47.741s, RTF ~47x.
- Test 2 volume: original mean -45.7 dB, max -21.7 dB. Loudnorm I=-14 + aresample 24000: mean -17.5 dB, max -1.0 dB, 24000 Hz.
- Warning (non-fatal): acoustic_transformer.time_embedding.inv_freq not found, continued.

### Verdict
- Engine: PASS. Loads 386 tensors, generates audio.
- Voice for CS: FAIL. Heard clearly after loudnorm, but US slang for BM, whispering timbre, not baku / tegas like TV3 news reader.
- Speed for CS: FAIL on CPU. 52.08s audio needs 40m47s.
- CUDA will only speed up, will NOT fix slang. FAT kept as speed variant only.

### Fixed in docs
- loudnorm without aresample upsampled to 192000 Hz, 1021K. Do NOT use. Always use aresample=24000.

### NOT done (for later, after STD upload)
- FAT CUDA sm_120 build — folder exists, NOT built, NOT modified.
- Driver fix — nvidia-smi NVML mismatch 595.112 vs 595.112.07, kernel 7.0.0-44-generic, needs reboot.
- STT — KIV (antirez/voxtral.c), do NOT touch yet.
- GitHub / DockerHub upload — pending user ok after STD docs complete.

## [Unreleased] — FAT

- Planned: FAT fork from STD, CUDA_ARCH=sm_120 for RTX 5060 Ti, in fat/ only.
- STD must stay CPU. Do NOT modify src/Makefile for CUDA.
