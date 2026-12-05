#!/usr/bin/env bash
# release-vram.sh - Release VRAM politely: list GPU holders, ask per PID, SIGTERM then SIGKILL
# Usage: ./tools/release-vram.sh [--dry-run] [--all]
#   --dry-run : tunjuk saja, tak kill apa-apa
#   --all     : tanya sekali saja untuk semua, bukan satu-satu
# Protect: gnome-shell, Xwayland, nvidia-persistenced - never kill
# English code/comments, BM chat only.
set -u
DRY_RUN=0
ASK_ALL=0
for a in "$@"; do
  case "$a" in
    --dry-run) DRY_RUN=1 ;;
    --all) ASK_ALL=1 ;;
  esac
done
echo "=== VRAM NOW ==="
nvidia-smi --query-gpu=memory.used,memory.total --format=csv
echo ""
echo "=== GPU HOLDERS ==="
nvidia-smi --query-compute-apps=pid,used_memory --format=csv,noheader | while read -r line; do
  pid=$(echo "$line" | cut -d, -f1 | tr -d ' ')
  mem=$(echo "$line" | cut -d, -f2)
  echo "PID $pid : $mem"
  ps -o pid,ppid,etime,cmd -p "$pid" 2>/dev/null | tail -1
  echo "  cmdline: $(tr '\0' ' ' < /proc/$pid/cmdline 2>/dev/null | cut -c1-300)"
  echo ""
done
if [ "$DRY_RUN" = "1" ]; then
  echo "DRY-RUN: tak kill apa-apa."
  exit 0
fi
echo "=== RELEASE ==="
echo "gnome-shell / Xwayland dilindungi, tak akan kill."
if [ "$ASK_ALL" = "1" ]; then
  printf "Kill SEMUA GPU python di atas? [y/N] "
  read -r ans
  if [ "$ans" != "y" ] && [ "$ans" != "Y" ]; then echo "Batal."; exit 0; fi
  confirm_all=1
else
  confirm_all=0
fi
nvidia-smi --query-compute-apps=pid --format=csv,noheader | while read -r pid; do
  pid=$(echo "$pid" | tr -d ' ')
  pname=$(ps -o comm= -p "$pid" 2>/dev/null)
  fullcmd=$(tr '\0' ' ' < /proc/$pid/cmdline 2>/dev/null)
  case "$fullcmd" in
    *gnome-shell*|*Xwayland*|*nvidia-persistenced*)
      echo "SKIP $pid ($pname) - system, dilindungi"
      continue
      ;;
  esac
  if [ "$confirm_all" = "0" ]; then
    echo "---"
    echo "PID $pid : $fullcmd" | cut -c1-300
    printf "Kill PID %s sopan (SIGTERM)? [y/N] " "$pid"
    read -r ans
    if [ "$ans" != "y" ] && [ "$ans" != "Y" ]; then echo "SKIP $pid"; continue; fi
  fi
  echo "SIGTERM $pid ..."
  kill -TERM "$pid" 2>/dev/null || echo "  sudah tiada"
  for i in 1 2 3 4 5; do
    if ! kill -0 "$pid" 2>/dev/null; then break; fi
    sleep 1
  done
  if kill -0 "$pid" 2>/dev/null; then
    echo "  masih hidup lepas 5s, SIGKILL $pid ..."
    kill -KILL "$pid" 2>/dev/null || true
    sleep 1
  fi
  if kill -0 "$pid" 2>/dev/null; then echo "  GAGAL kill $pid"; else echo "  OK released $pid"; fi
done
echo ""
echo "=== VRAM AFTER ==="
nvidia-smi --query-gpu=memory.used,memory.total --format=csv
nvidia-smi --query-compute-apps=pid,used_memory --format=csv,noheader || echo "GPU CLEAR"
