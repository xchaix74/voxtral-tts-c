#!/usr/bin/env bash
# Generic dev.sh - build + push STD image via Docker.
# Usage: ./scripts/dev.sh install
# Usage: ./scripts/dev.sh build
# Usage: ./scripts/dev.sh push
# Usage: ./scripts/dev.sh run
# STD only. Do NOT build FAT here.

# --- CONFIG: only this block editable ---
IMAGE="xchaix74/voxtral-tts-c"
TAG="STD-1.0.0"
# --- END CONFIG: do NOT edit below ---

set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

cmd="${1:-install}"

do_build() {
  echo "BUILD $IMAGE:$TAG"
  docker build -t "$IMAGE:$TAG" -t "$IMAGE:STD" -t "$IMAGE:latest" .
  echo "BUILD OK"
}

do_push() {
  echo "PUSH $IMAGE:$TAG"
  docker push "$IMAGE:$TAG"
  docker push "$IMAGE:STD"
  docker push "$IMAGE:latest"
  echo "PUSH OK"
}

do_run() {
  echo "RUN $IMAGE:$TAG --help"
  docker run --rm "$IMAGE:$TAG"
}

case "$cmd" in
  build)
    do_build
    ;;
  push)
    do_push
    ;;
  run)
    do_run
    ;;
  install)
    do_build
    do_push
    ;;
  *)
    echo "Usage: $0 {install|build|push|run}"
    exit 1
    ;;
esac
