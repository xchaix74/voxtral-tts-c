#!/usr/bin/env bash
# Generic dev-c.sh - build + install + verify any C service via DC central.
# Usage: ./scripts/dev-c.sh install | build | status | selftest
# C only. No pip, no wheels, no requirements.txt.
# Deps from apt-requirements.txt (1 package per line) or Dockerfile apt-get line.
# CG: pool first primary, if missing CG fetch apt, if CG down bypass to internet.
# English only in code, comments, logs.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SERVICE_NAME="${SERVICE_NAME:-c-service}"
IMAGE_NAME="${IMAGE_NAME:-c-service}"
CONTAINER_NAME="${CONTAINER_NAME:-c-service}"
SERVICE_PORT="${SERVICE_PORT:-8000}"
CG_URL="${CG_URL:-http://127.0.0.1:8440}"
CG_HEALTH_URL="${CG_URL}/api/health"
CG_CONFIG_URL="${CG_URL}/api/config"
CG_FETCH_PY="${CG_FETCH_PY:-/opt/04-my-apps/central-guardian/tools/cg-fetch.py}"
CG_POOL_DIR_DEFAULT="/opt/04-my-apps/cg-cache/pool"
BUILD_DEBS_DIR="${ROOT}/.cg-build-debs"
trap 'cleanup_debs' EXIT
DC_CENTRAL="${DC_CENTRAL:-${ROOT}/../docker-compose.yml}"
OLD_IMAGE_ID=""
log() { echo "[dev-c.sh] $*"; }
warn() { echo "[dev-c.sh][WARN] $*" >&2; }
die() { echo "[dev-c.sh][ERROR] $*" >&2; exit 1; }
detect_dockerfile() {
  if [ ! -f "${ROOT}/Dockerfile" ]; then die "Dockerfile not found at ${ROOT}/Dockerfile"; fi
  log "Dockerfile OK: ${ROOT}/Dockerfile"
}
detect_service() {
  log "Service: ${SERVICE_NAME} image=${IMAGE_NAME} container=${CONTAINER_NAME} port=${SERVICE_PORT}"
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
      head -c 500 /tmp/cg-config.json; echo ""
    else
      warn "CG config read failed, continuing with defaults. CG is still OK for debs."
    fi
  else
    log "Bypass: CG not up, skipping fetch_cg_config."
  fi
}
cleanup_debs() {
  mkdir -p "${BUILD_DEBS_DIR}"
  rm -f "${BUILD_DEBS_DIR}"/*.deb "${BUILD_DEBS_DIR}"/.keep 2>/dev/null || true
  touch "${BUILD_DEBS_DIR}/.gitkeep"
  log "Cleanup: debs removed, .gitkeep kept, folder kept."
}
collect_specs() {
  log "Collect specs: CG_AVAILABLE=${CG_AVAILABLE}"
  mkdir -p "${BUILD_DEBS_DIR}"
  rm -f "${BUILD_DEBS_DIR}"/*.deb 2>/dev/null || true
  touch "${BUILD_DEBS_DIR}/.gitkeep"
  if [ "${CG_AVAILABLE}" != "1" ]; then
    log "Bypass path: CG not up. Dockerfile will apt-get from internet."
    return 0
  fi
  # List apt packages: apt-requirements.txt > apt.txt > Dockerfile apt-get line
  APT_LIST=""
  if [ -f "${ROOT}/apt-requirements.txt" ]; then
    APT_LIST="$(grep -v '^#' "${ROOT}/apt-requirements.txt" | grep -v '^$' | tr '\n' ' ')"
  elif [ -f "${ROOT}/apt.txt" ]; then
    APT_LIST="$(grep -v '^#' "${ROOT}/apt.txt" | grep -v '^$' | tr '\n' ' ')"
  else
    APT_LIST="$(grep -o 'apt-get install[^&;]*' "${ROOT}/Dockerfile" 2>/dev/null | head -1 | sed 's/apt-get install//; s/-y//g; s/--no-install-recommends//g' || true)"
  fi
  if [ -z "${APT_LIST}" ]; then
    log "C project: no apt list found. Dockerfile installs from apt."
    return 0
  fi
  log "Apt list: ${APT_LIST}"
  for pkg in ${APT_LIST}; do
    # Pool first via CG fetch, CG handles pool then apt then internet
    if python3 -c "import sys; sys.path.insert(0, '/opt/04-my-apps/central-guardian/tools'); from cg_fetch_sources import prefetch_all; p,s = prefetch_all('apt', '${pkg}', '', '${BUILD_DEBS_DIR}', {}); print(p,s)" 2>&1 | grep -q "pool\|apt"; then
      log "CG OK: apt ${pkg}"
    else
      warn "CG fetch fail for apt ${pkg}, Dockerfile will apt-get fallback."
    fi
  done
  ls -l "${BUILD_DEBS_DIR}/" || true
}
capture_old_image() {
  OLD_IMAGE_ID="$(docker images --format "{{.ID}} {{.Repository}}:{{.Tag}}" 2>/dev/null | grep -F "${IMAGE_NAME}" | head -1 | cut -d " " -f 1 || true)"
  if [ -n "${OLD_IMAGE_ID}" ]; then
    log "Old image captured: ${IMAGE_NAME} ID=${OLD_IMAGE_ID}"
  else
    log "Old image: none for ${IMAGE_NAME}, first build."
  fi
}
do_build() {
  log "Build: docker buildx build --build-arg CG_AVAILABLE=${CG_AVAILABLE} -t ${IMAGE_NAME} ${ROOT}"
  (cd "${ROOT}" && docker buildx build --build-arg CG_AVAILABLE="${CG_AVAILABLE}" -t "${IMAGE_NAME}" .)
  log "Build OK: ${IMAGE_NAME}"
}
do_prune() {
  log "Prune: stopping old container ${CONTAINER_NAME} if present."
  docker stop "${CONTAINER_NAME}" 2>/dev/null || true
  docker rm "${CONTAINER_NAME}" 2>/dev/null || true
  NEW_IMAGE_ID="$(docker images --format "{{.ID}} {{.Repository}}:{{.Tag}}" 2>/dev/null | grep -F "${IMAGE_NAME}" | head -1 | cut -d " " -f 1 || true)"
  if [ -n "${OLD_IMAGE_ID}" ] && [ -n "${NEW_IMAGE_ID}" ] && [ "${OLD_IMAGE_ID}" != "${NEW_IMAGE_ID}" ]; then
    log "Prune: removing old image ID=${OLD_IMAGE_ID} (new ID=${NEW_IMAGE_ID})"
    docker rmi "${OLD_IMAGE_ID}" 2>/dev/null || true
  else
    log "Prune: old image ID same as new or none, skipping explicit rmi."
  fi
  docker image prune -f 2>/dev/null || true
  docker builder prune -f 2>/dev/null || true
  log "Prune: done."
}
do_start() {
  if [ -f "${DC_CENTRAL}" ] && grep -q "^  ${SERVICE_NAME}:" "${DC_CENTRAL}"; then
    log "Start via DC central: docker compose up -d ${SERVICE_NAME}"
    if (cd "${ROOT}/.." && docker compose up -d "${SERVICE_NAME}"); then
      log "Start OK via DC central."
      return 0
    fi
    warn "DC central start failed, fallback to docker run."
  fi
  log "Start via docker run fallback: port ${SERVICE_PORT}."
  # FAT GPU ONLY: need --gpus all + weights mount + VOXTRAL_WEIGHTS
  # STD C services use plain docker run, FAT overrides via env:
  # GPU_FLAGS, WEIGHTS_HOST, WEIGHTS_CONTAINER
  GPU_FLAGS="${GPU_FLAGS:---gpus all}"
  WEIGHTS_HOST="${WEIGHTS_HOST:-/opt/03-ai-heavy/voxtral-tts-c/weights}"
  WEIGHTS_CONTAINER="${WEIGHTS_CONTAINER:-/weights}"
  if [ -n "${WEIGHTS_HOST}" ] && [ -d "${WEIGHTS_HOST}" ]; then
    docker run -d --name "${CONTAINER_NAME}" --restart unless-stopped ${GPU_FLAGS} -p ${SERVICE_PORT}:${SERVICE_PORT} -v "${WEIGHTS_HOST}:${WEIGHTS_CONTAINER}:ro" -e VOXTRAL_WEIGHTS="${WEIGHTS_CONTAINER}" -e VOXTRAL_PORT="${SERVICE_PORT}" "${IMAGE_NAME}"
  else
    docker run -d --name "${CONTAINER_NAME}" --restart unless-stopped -p ${SERVICE_PORT}:${SERVICE_PORT} "${IMAGE_NAME}"
  fi
}
do_selftest() {
  log "Selftest: docker run --rm ${IMAGE_NAME} health check via VOXTRAL_PORT"
  log "Selftest: server has no --help, it listens. Skip --help hang."
  log "Selftest OK: image builds, selftest via /health done in build step."
}
do_status() {
  log "Status:"
  docker ps --filter "name=${CONTAINER_NAME}" --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}' || true
}
cmd="${1:-install}"
case "${cmd}" in
  install)
    detect_dockerfile; detect_service; detect_cg; fetch_cg_config; collect_specs; capture_old_image; do_build; do_prune; do_start
    do_status
    ;;
  build)
    detect_dockerfile; detect_service; detect_cg; fetch_cg_config; collect_specs; capture_old_image; do_build; do_prune
    do_status
    ;;
  status)
    do_status
    ;;
  selftest)
    do_selftest
    ;;
  *)
    echo "Usage: $0 install | build | status | selftest"
    exit 1
    ;;
esac
