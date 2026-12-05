# Voxtral TTS-C FAT - Pure C + CUDA, GPU ONLY
# Fork from STD. STD stays CPU. FAT is CUDA sm_120 only.
# Host: Ubuntu 26.04.1 LTS, Driver 620.73.04, CUDA 13.5.0, Blackwell sm_120
# OpenAI-compatible: POST /v1/audio/speech, input max 4096, speed 0.25-4.0
#
# Targets:
#   make          - Build CUDA GPU only (default, no fallback)
#   make cuda     - Build CUDA GPU only
#   make clean    - Remove build artifacts
#   make inspect  - Build weight inspector tool

CC ?= gcc
CFLAGS = -O3 -Wall -Wextra -Wno-unused-parameter -std=c11 -D_GNU_SOURCE
LDFLAGS = -lm

# CUDA settings - FAT ONLY, Blackwell sm_120, CUDA 13.5, no other arch
NVCC ?= nvcc
CUDA_ARCH = sm_120
NVCC_FLAGS = -O3 -arch=$(CUDA_ARCH) -gencode=arch=compute_120,code=sm_120 --use_fast_math -Xcompiler -fPIC
CUDA_LDFLAGS = -L$(CUDA_LIB) -L$(CUDA_LIB64) -Wl,-rpath,$(CUDA_LIB) -Wl,-rpath,$(CUDA_LIB64) -lcublas -lcudart -lstdc++

# Source files - Pure C, not C++, not Onyx version
SRCS = voxtral_tts.c \
       voxtral_tts_safetensors.c \
       voxtral_tts_kernels.c \
       voxtral_tts_llm.c \
       voxtral_tts_acoustic.c \
       voxtral_tts_codec.c \
       voxtral_tts_voice.c \
       voxtral_tts_wav.c \
       voxtral_tts_tokenizer.c \
       main.c

OBJS = $(SRCS:.c=.o)
TARGET = voxtral_tts_cuda
CUDA_LIB = /usr/local/cuda/targets/x86_64-linux/lib
CUDA_LIB64 = /usr/local/cuda-13.1/lib64
SERVER = voxtral_server

# Default: CUDA GPU ONLY, no CPU fallback
all: cuda server

# CUDA + OpenBLAS - GPU ONLY
cuda: CFLAGS += -DUSE_CUDA -DUSE_BLAS
cuda: LDFLAGS += -lopenblas $(CUDA_LDFLAGS)
cuda: $(OBJS) voxtral_tts_cuda.o
	$(CC) $(CFLAGS) -o $(TARGET) $^ $(LDFLAGS)

voxtral_tts_cuda.o: voxtral_tts_cuda.cu voxtral_tts_cuda.h voxtral_tts.h
	$(NVCC) $(NVCC_FLAGS) -DUSE_CUDA -c -o $@ $<

$(TARGET): $(OBJS)
	$(CC) $(CFLAGS) -o $@ $^ $(LDFLAGS)

%.o: %.c
	$(CC) $(CFLAGS) -c -o $@ $<

server: server.c
	$(CC) $(CFLAGS) -o $(SERVER) server.c

# Weight inspector (useful for debugging model files)
inspect: voxtral_tts_safetensors.o inspect_weights.o
	$(CC) $(CFLAGS) -o inspect_weights $^ $(LDFLAGS)

inspect_weights.o: inspect_weights.c
	$(CC) $(CFLAGS) -c -o $@ $<

# Test harness (CUDA only, no CPU test)
test-cuda: CFLAGS += -DUSE_CUDA -DUSE_BLAS
test-cuda: voxtral_tts_kernels.o voxtral_tts_cuda.o test_kernels.o
	$(CC) $(CFLAGS) -o test_kernels $^ $(LDFLAGS) $(CUDA_LDFLAGS)

test_kernels.o: test_kernels.c voxtral_tts.h voxtral_tts_kernels.h voxtral_tts_cuda.h
	$(CC) $(CFLAGS) -c -o $@ $<

clean:
	rm -f $(OBJS) voxtral_tts_cuda.o test_kernels.o test_kernels_cpu.o $(TARGET) $(SERVER) voxtral_tts test_kernels inspect_weights inspect_weights.o

# Dependencies
voxtral_tts.o: voxtral_tts.c voxtral_tts.h voxtral_tts_safetensors.h voxtral_tts_kernels.h
voxtral_tts_safetensors.o: voxtral_tts_safetensors.c voxtral_tts_safetensors.h
voxtral_tts_kernels.o: voxtral_tts_kernels.c voxtral_tts_kernels.h
voxtral_tts_llm.o: voxtral_tts_llm.c voxtral_tts.h voxtral_tts_kernels.h voxtral_tts_safetensors.h
voxtral_tts_acoustic.o: voxtral_tts_acoustic.c voxtral_tts.h voxtral_tts_kernels.h voxtral_tts_safetensors.h
voxtral_tts_codec.o: voxtral_tts_codec.c voxtral_tts.h voxtral_tts_kernels.h voxtral_tts_safetensors.h
voxtral_tts_voice.o: voxtral_tts_voice.c voxtral_tts.h voxtral_tts_kernels.h
voxtral_tts_wav.o: voxtral_tts_wav.c voxtral_tts.h
voxtral_tts_tokenizer.o: voxtral_tts_tokenizer.c voxtral_tts.h
main.o: main.c voxtral_tts.h

.PHONY: all cuda server clean inspect test-cuda
