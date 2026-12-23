#!/usr/bin/env bash
# film.sh <out.mp4> <scenes,comma> <secs per scene>   Records the bot at a true 60 fps with sound.
# The film starts where the bot prints "FILM cut=<seconds>": first played frame, faded in from black.
# "FILM scene=.. start=.. end=.." are times in the finished film.  SKIP=<seconds> overrides the cut.
set -uo pipefail; cd "$(dirname "$(readlink -f "$0")")/.."
out="$(readlink -m "$1")"; tmp="$(mktemp -d -p "${FILM_TMP:-/var/tmp}")"; export DISPLAY="${DISPLAY:-:1}" NG_NOSAVE=1 SCENES="$2" SECS="$3"
[ -f /usr/share/vulkan/icd.d/nvidia_icd.json ] && export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/nvidia_icd.json
flock -w 1200 -E 75 "${NG_GPU_LOCK:-/tmp/ng_gpu.lock}" timeout "${LIMIT:-900}" godot --path . --rendering-driver vulkan --resolution "${RES:-1280x720}" --position 0,0 --fixed-fps 60 --write-movie "$tmp/m.avi" --script "${SCRIPT:-res://tests/play.gd}" 2>&1 | grep -E 'SCN|BOT|FILM|SCRIPT ERROR' | tee "$tmp/log"
grep -q '^FILM done' "$tmp/log" || [ -n "${SCRIPT:-}" ] || echo "FILM INCOMPLETE: stopped at LIMIT=${LIMIT:-900} s or crashed"
cut="$(sed -n 's/^FILM cut=//p' "$tmp/log" | head -1)"
ffmpeg -y -loglevel error -ss "${SKIP:-${cut:-1}}" -i "$tmp/m.avi" -c:v libx264 -crf "${CRF:-24}" -preset fast -pix_fmt yuv420p -c:a aac -b:a 128k "$out"; rm -rf "$tmp"; ls -la "$out"
