# Voxtral-TTS-C — STD (CPU)
# STD stays CPU. Do NOT add CUDA here. FAT is separate.
ARG CG_VERSION=1.0.0
FROM ubuntu:24.04
ARG CG_VERSION
LABEL maintainer="xchaix74"
LABEL version="${CG_VERSION}"
LABEL description="Voxtral-TTS-C STD CPU - Pure C inference for Mistral Voxtral-4B-TTS-2603"
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    gcc \
    make \
    libopenblas-dev \
    ffmpeg \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY src/ ./src/
COPY README.md LICENSE ./
RUN cd src && make clean && make blas && ./voxtral_tts --help 2>&1 | head -20 || true
WORKDIR /app/src
ENTRYPOINT ["./voxtral_tts"]
CMD ["--help"]
