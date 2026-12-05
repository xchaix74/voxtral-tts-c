# Voxtral-TTS-C — STD (CPU)

## Executive Summary (BM)

Projek ini adalah Voxtral-TTS dalam C tulen, fork dari mudler/voxtral-tts.c, untuk uji sama ada Voxtral-4B-TTS-2603 sesuai untuk projek TTS Cikgu Sayang (CS).

Verdict STD CPU: enjin BOLEH jalan, tapi suara TIDAK sesuai untuk CS.
- Dengar jelas lepas loudnorm, tapi slang US untuk Bahasa Melayu.
- Timbre berbisik, bukan tegas macam pembaca berita TV3.
- CPU terlalu lambat untuk CS: 52.08 saat audio ambil 40m47s.
- CUDA hanya lajukan, tidak betulkan slang. Sebab itu FAT CUDA disimpan sebagai varian laju sahaja, bukan penyelesaian slang.

STD ini kekal CPU asal. Jangan tukar STD jadi CUDA. FAT adalah fork dari STD untuk CUDA sm_120.

## Project

- Name: voxtral-tts-c
- Base: mudler/voxtral-tts.c (MIT)
- Model: mistralai/Voxtral-4B-TTS-2603 (CC BY-NC 4.0)
- Weights: reused via symlink from ../voxtral-tts/weights, do NOT download again
- Old STD-21: ../voxtral-tts/ (sglang-omni) preserved, do NOT delete, do NOT touch
- License (this repo): GFGF @ 2GF — I got free, I give free
- Maintainer: @xchaix74

## Layout


Show less
voxtral-tts-c/
docs/ — STD docs (this file)
src/ — STD source, CPU only, do NOT modify to CUDA
fat/ — FAT fork from src/, CUDA sm_120 only, do NOT touch STD
std/ — STD test outputs (local only, NOT for GitHub)
weights -> ../voxtral-tts/weights

Code

## STD Test Results (node1, CPU OpenBLAS)

Host: node1, user chai, RTX 5060 Ti present but NOT used for STD.
STD build: `make` (OpenBLAS), CPU only.

4 lines hidden
./voxtral_tts -d ../weights -v neutral_female -o ../std/hello-world-c.wav "Hello world"

Code

Result:
- Tensors: 386 found
- Warning (non-fatal): acoustic_transformer.time_embedding.inv_freq not found, continued
- Frames: 34 frames, 2.72 seconds, 65280 samples

17 lines hidden
./voxtral_tts -d ../weights -v neutral_female -o ../std/ms3-c.wav "$(cat /opt/03-ai-heavy/audio/transcripts/ms/3.txt)"

Code

Result:
- Frames: 651 frames, 52.08 seconds, 1249920 samples
- Time: real 40m47.741s, user 259m38.260s, sys 0m12.276s
- RTF: ~47x, consistent with Test 1

52 lines hidden
For longer BM test (takes ∼40 min on CPU, do NOT run unless needed):

Bash
time ./voxtral_tts -d ../weights -v neutral_female -o ../std/ms3-c.wav "$(cat /opt/03-ai-heavy/audio/transcripts/ms/3.txt)"
ffmpeg -y -i ../std/ms3-c.wav -af loudnorm=I=-14:TP=-1:LRA=11,aresample=24000 ../std/ms3-c-loud24.wav
References
mudler/voxtral-tts.c — main TTS reference
antirez/voxtral.c — STT reference, KIV, do NOT touch yet
mistralai/Voxtral-4B-TTS-2603 — model
