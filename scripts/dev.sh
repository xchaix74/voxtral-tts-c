#!/usr/bin/env bash
# Generic dev.sh - Voxtral-TTS-C (std). Mengikut corak dev.sh CG generik.
# Usage: ./scripts/dev.sh install | build | push | status | selftest
# STD only. Do NOT build FAT here. Pilihan B: DockerHub xchaix74/voxtral-tts-c:std + :1.0.0
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SERVICE_NAME="${SERVICE_NAME:-voxtral-tts-c-std}"
IMAGE_NAME="${IMAGE_NAME:-xchaix74/voxtral-tts-c:std}"
IMAGE_VERSION="${IMAGE_VERSION:-xchaix74/voxtral-tts-c:1.0.0}"
CONTAINER_NAME="${CONTAINER_NAME:-voxtral-tts-c-std}"
CG_URL="${CG_URL:-http://127.0.0.1:8440}"
CG_HEALTH_URL="${CG_URL}/api/health"
CG_CONFIG_URL="${CG_URL}/api/config"
BUILD_WHEELS_DIR="${ROOT}/.cg-build-wheels"
CG_POOL_DIR_DEFAULT="/opt/04-my-apps/cg-cache/pool"
trap 'cleanup_wheels' EXIT
DC_CENTRAL="${DC_CENTRAL:-${ROOT}/../../docker-compose.yml}"
OLD_IMAGE_ID=""
log() { echo "[dev.sh] $*"; }
warn() { echo "[dev.sh][WARN] $*" >&2; }
die() { echo "[dev.sh][ERROR] $*" >&2; exit 1; }

detect_dockerfile() {
  if [ ! -f "${ROOT}/Dockerfile" ]; then die "Dockerfile not found at ${ROOT}/Dockerfile"; fi
  log "Dockerfile OK: ${ROOT}/Dockerfile"
}
detect_service() {
  log "Service: ${SERVICE_NAME} image=${IMAGE_NAME} version=${IMAGE_VERSION} container=${CONTAINER_NAME}"
}
CG_AVAILABLE=0
CG_STATUS="FAIL"
detect_cg() {
  log "Detect CG: asking ${CG_HEALTH_URL} ..."
  if curl -sf --max-time 5 "${CG_HEALTH_URL}" >/dev/null 2>&1; then
    CG_AVAILABLE=1
    CG_STATUS="OK"
    log "CG status OK - CG is active, alive, usable. Using CG."
  else
    CG_AVAILABLE=0
    CG_STATUS="FAIL"
    warn "CG status FAIL / not up yet - bypass, fly internet first (bootstrap)."
  fi
  log "CG_AVAILABLE=${CG_AVAILABLE} CG_STATUS=${CG_STATUS}"
}
fetch_cg_config() {
  if [ "${CG_AVAILABLE}" = "1" ]; then
    log "Fetch CG config: ${CG_CONFIG_URL}"
    if curl -sf --max-time 5 "${CG_CONFIG_URL}" -o /tmp/cg-config.json 2>/dev/null; then
      log "CG config OK: /tmp/cg-config.json"
      cut -c1-500 /tmp/cg-config.json; echo ""
    else
      warn "CG config read failed, continuing with defaults."
    fi
  else
    log "Bypass: CG not up, skipping fetch_cg_config."
  fi
}
cleanup_wheels() {
  mkdir -p "${BUILD_WHEELS_DIR}"
  rm -f "${BUILD_WHEELS_DIR}"/*.whl "${BUILD_WHEELS_DIR}"/*.tar.gz "${BUILD_WHEELS_DIR}"/*.pieces "${BUILD_WHEELS_DIR}"/.keep 2>/dev/null || true
  touch "${BUILD_WHEELS_DIR}/.gitkeep"
  log "Cleanup: wheels removed, .gitkeep kept, folder kept."
}
cleanup_pycache() {
  log "Cleanup pycache: deleting __pycache__ / *.pyc / *.pyo under ${ROOT}"
  find "${ROOT}" -type d -name "__pycache__" -prune -exec rm -rf {} + 2>/dev/null || true
  find "${ROOT}" -type f \( -name "*.pyc" -o -name "*.pyo" \) -delete 2>/dev/null || true
  log "Cleanup pycache: done."
}
collect_specs() {
  log "Collect specs: CG_AVAILABLE=${CG_AVAILABLE}"
  cleanup_pycache
  mkdir -p "${BUILD_WHEELS_DIR}"
  touch "${BUILD_WHEELS_DIR}/.gitkeep"
  log "C project: no Python wheels. Dockerfile installs gcc + libopenblas-dev + ffmpeg from apt."
}
capture_old_image() {
  OLD_IMAGE_ID="$(docker images --format "{{.ID}} {{.Repository}}:{{.Tag}}" 2>/dev/null | grep -F "${IMAGE_NAME}" | grep -m 1 -o -E '^[a-f0-9]+' || true)"
  if [ -n "${OLD_IMAGE_ID}" ]; then
    log "Old image captured: ${IMAGE_NAME} ID=${OLD_IMAGE_ID}"
  else
    log "Old image: none for ${IMAGE_NAME}, first build."
  fi
}
do_build() {
  log "Build: docker buildx build --build-arg CG_AVAILABLE=${CG_AVAILABLE} -t ${IMAGE_NAME} -t ${IMAGE_VERSION} ${ROOT}"
  (cd "${ROOT}" && docker buildx build --build-arg CG_AVAILABLE="${CG_AVAILABLE}" -t "${IMAGE_NAME}" -t "${IMAGE_VERSION}" .)
  log "Build OK: ${IMAGE_NAME} + ${IMAGE_VERSION}"
}
do_prune() {
  log "Prune: stopping old container ${CONTAINER_NAME} if present."
  docker stop "${CONTAINER_NAME}" 2>/dev/null || true
  docker rm "${CONTAINER_NAME}" 2>/dev/null || true
  NEW_IMAGE_ID="$(docker images --format "{{.ID}} {{.Repository}}:{{.Tag}}" 2>/dev/null | grep -F "${IMAGE_NAME}" | grep -m 1 -o -E '^[a-f0-9]+' || true)"
  if [ -n "${OLD_IMAGE_ID}" ] && [ -n "${NEW_IMAGE_ID}" ] && [ "${OLD_IMAGE_ID}" != "${NEW_IMAGE_ID}" ]; then
    log "Prune: removing old image ID=${OLD_IMAGE_ID} (new ID=${NEW_IMAGE_ID})"
    docker rmi "${OLD_IMAGE_ID}" 2>/dev/null || true
  else
    log "Prune: old image ID same as new or none, skipping explicit rmi."
  fi
  log "Prune: removing dangling images."
  docker image prune -f 2>/dev/null || true
  log "Prune: removing build cache."
  docker builder prune -f 2>/dev/null || true
  log "Prune: done."
}
do_push() {
  log "Push: ${IMAGE_NAME} + ${IMAGE_VERSION} to DockerHub"
  docker push "${IMAGE_NAME}"
  docker push "${IMAGE_VERSION}"
  log "Push OK."
}
do_selftest() {
  log "Selftest: docker run --rm ${IMAGE_NAME} --help"
  if out=$(docker run --rm "${IMAGE_NAME}" --help 2>&1); then
    echo "$out" | head -20
    if echo "$out" | grep -qi "not found\|error\|GLIBC"; then
      echo "$out" | head -20
      die "Selftest FAIL: binary error inside image."
    fi
    log "Selftest OK: image runs."
  else
    echo "$out" | head -20
    die "Selftest FAIL: docker run exit non-zero."
  fi
}
do_status() {
  log "Status:"
  docker images --filter "reference=${IMAGE_NAME}" --format 'table {{.Repository}}:{{.Tag}}\t{{.ID}}\t{{.Size}}' || true
  docker images --filter "reference=${IMAGE_VERSION}" --format 'table {{.Repository}}:{{.Tag}}\t{{.ID}}\t{{.Size}}' || true
}
cmd="${1:-install}"
case "${cmd}" in
  install)
      detect_dockerfile
      detect_service
      detect_cg
      fetch_cg_config
      collect_specs
      capture_old_image
      do_build
      cleanup_wheels
      do_prune
      do_push
      do_selftest || true
    do_status
    ;;
  build)
      detect_dockerfile
      detect_service
      detect_cg
      fetch_cg_config
      collect_specs
      capture_old_image
      do_build
      cleanup_wheels
      do_prune
      do_selftest || true
    do_status
    ;;
  push)
    do_push
    ;;
  status)
    do_status
    ;;
  selftest)
    do_selftest
    ;;
  *)
    echo "Usage: $0 install | build | push | status | selftest"
    exit 1
    ;;
esac
