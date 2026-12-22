#!/usr/bin/env bash
# film.sh <out.mp4> <scenes,comma> <secs per scene>   Records the bot at a true 60 fps with sound.
set -uo pipefail; cd "$(dirname "$(readlink -f "$0")")/.."
out="$(readlink -m "$1")"; tmp="$(mktemp -d)"; export DISPLAY="${DISPLAY:-:1}" NG_NOSAVE=1 SCENES="$2" SECS="$3"
[ -f /usr/share/vulkan/icd.d/nvidia_icd.json ] && export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/nvidia_icd.json
flock /tmp/ng_gpu.lock timeout "${LIMIT:-280}" godot --path . --rendering-driver vulkan --resolution "${RES:-1280x720}" --position 0,0 --fixed-fps 60 --write-movie "$tmp/m.avi" --script "${SCRIPT:-res://tests/play.gd}" 2>&1 | grep -E 'SCN|BOT|SCRIPT ERROR'
# drop the loading screen
ffmpeg -y -loglevel error -ss "${SKIP:-1}" -i "$tmp/m.avi" -c:v libx264 -crf "${CRF:-24}" -preset fast -pix_fmt yuv420p -c:a aac -b:a 128k "$out"; rm -rf "$tmp"; ls -la "$out"
