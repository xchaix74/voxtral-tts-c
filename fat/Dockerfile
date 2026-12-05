# Voxtral-TTS-C FAT - Pure C + CUDA, GPU ONLY
# Fork from STD. STD stays CPU. FAT is CUDA sm_120 only.
# Host: Ubuntu 26.04.1 LTS, Driver 620.73.04, CUDA 13.5.0, Blackwell sm_120
# OpenAI-compatible: POST /v1/audio/speech, input max 4096, speed 0.25-4.0
# Pure C, not C++, not Onyx version. Onyx is OpenAI voice name, mapped to Voxtral voice.
# Ports: 9145 STD, 9146 FAT
# CG: dev-c.sh passes ARG CG_AVAILABLE. CG_AVAILABLE=1 -> install .deb from .cg-build-debs (CG pool).
# CG_AVAILABLE=0 -> apt-get internet, do not fail build.
ARG CG_AVAILABLE=0

# Stage 1 - build only
FROM nvidia/cuda:13.5.0-devel-ubuntu26.04 AS build
ARG CG_AVAILABLE=0
ENV DEBIAN_FRONTEND=noninteractive
COPY .cg-build-debs/ /tmp/cg-debs/
RUN if [ "${CG_AVAILABLE}" = "1" ] && ls /tmp/cg-debs/*.deb 1>/dev/null 2>&1; then \
      echo "CG: install debs from pool + fix deps via apt"; \
      apt-get update && dpkg -i /tmp/cg-debs/*.deb || true; \
      apt-get install -f -y --no-install-recommends; \
      apt-get install -y --no-install-recommends build-essential gcc make libopenblas-dev; \
    else \
      echo "CG bypass: apt-get internet"; \
      apt-get update && apt-get install -y --no-install-recommends build-essential gcc make libopenblas-dev; \
    fi && rm -rf /var/lib/apt/lists/* /tmp/cg-debs
WORKDIR /build
COPY Makefile LICENSE ./
COPY *.c *.h *.cu ./
RUN make clean && make cuda server && ls -lh voxtral_tts_cuda voxtral_server

# Stage 2 - runtime only, trimmed
FROM nvidia/cuda:13.5.0-runtime-ubuntu26.04
ARG CG_AVAILABLE=0
ENV DEBIAN_FRONTEND=noninteractive
# libopenblas + ffmpeg needed at runtime:
# - libopenblas: linked by voxtral_tts_cuda (CUDA + OpenBLAS build)
# - ffmpeg: FAT MUST output opus, others optional. opus via ffmpeg libopus, wav/pcm native.
COPY .cg-build-debs/ /tmp/cg-debs/
RUN if [ "${CG_AVAILABLE}" = "1" ] && ls /tmp/cg-debs/*.deb 1>/dev/null 2>&1; then \
      echo "CG: install debs from pool + fix deps via apt"; \
      apt-get update && dpkg -i /tmp/cg-debs/*.deb || true; \
      apt-get install -f -y --no-install-recommends; \
      apt-get install -y --no-install-recommends libopenblas0 ffmpeg ca-certificates; \
    else \
      echo "CG bypass: apt-get internet"; \
      apt-get update && apt-get install -y --no-install-recommends libopenblas0 ffmpeg ca-certificates; \
    fi && rm -rf /var/lib/apt/lists/* /tmp/cg-debs
WORKDIR /app
COPY --from=build /build/voxtral_tts_cuda ./
COPY --from=build /build/voxtral_server ./
COPY LICENSE ./
# GPU ONLY - fail if no GPU, no CPU fallback
# Weights NOT included, mount at runtime: -v /path/to/weights:/weights
# Default: OpenAI-compatible server, output opus by default
ENV VOXTRAL_PORT=9146
ENV VOXTRAL_WEIGHTS=/weights
EXPOSE 9146
ENTRYPOINT ["./voxtral_server"]
CMD []
