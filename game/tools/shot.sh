#!/usr/bin/env bash
# shot.sh <scene.tscn|script.gd> <out.png> [KEY=VAL ...]   Windowed capture, one GPU job at a time.
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."
target="$1"; out="$(readlink -m "$2")"; shift 2
for kv in "$@"; do export "${kv?}"; done
export SHOT="$out" DISPLAY="${DISPLAY:-:1}" NG_NOSAVE=1
[ -f /usr/share/vulkan/icd.d/nvidia_icd.json ] && export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/nvidia_icd.json
rm -f "$out"; mkdir -p "$(dirname "$out")"
args=(--path . --rendering-driver vulkan --resolution "${RES:-1600x900}" --position 0,0 --audio-driver Dummy)
case "$target" in *.gd) args+=(--script "$target") ;; *) args+=("$target") ;; esac
flock -w 1200 -E 75 "${NG_GPU_LOCK:-/tmp/ng_gpu.lock}" timeout -k 3 "${LIMIT:-100}" godot "${args[@]}" 2>&1 | grep -v -E '^(Godot Engine|Vulkan|$)' | tail -"${LINES_OUT:-30}"
ls -la "$out"* 2>/dev/null || { echo "NO SHOT PRODUCED"; exit 1; }
