#!/usr/bin/env bash
# film.sh <DIR/film.log> [KEY=VAL ...]   Films shots with tests/film_walkthrough.gd at 1080p60 and leaves DIR/<shot>.mp4.
# KEYs: CHAPTER, ONLY, TIMING, TAKES (see the test), RES (default 1920x1080), LIMIT (seconds, default 900), CRF (default 15).
# Needs a desktop with a GPU. One film at a time per machine: it shares the lock of tools/shot.sh.
set -uo pipefail; cd "$(dirname "$(readlink -f "$0")")/../.." || exit
log="$(readlink -m "$1")"; shift; dir="$(dirname "$log")"; mkdir -p "$dir"
for kv in "$@"; do export "${kv?}"; done
tmp="$(mktemp -d -p "${FILM_TMP:-/var/tmp}")"; trap 'rm -rf "$tmp"' EXIT
export DISPLAY="${DISPLAY:-:1}" NG_NOSAVE=1
[ -f /usr/share/vulkan/icd.d/nvidia_icd.json ] && export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/nvidia_icd.json
flock "${NG_GPU_LOCK:-/tmp/ng_gpu.lock}" timeout -k 3 "${LIMIT:-900}" godot --path . --rendering-driver vulkan --resolution "${RES:-1920x1080}" --position 0,0 \
  --fixed-fps 60 --write-movie "$tmp/m.avi" --script res://tests/film_walkthrough.gd >"$tmp/all.log" 2>&1 &
run=$!
while kill -0 $run 2>/dev/null; do # a game that does not compile would sit there until LIMIT
  if grep -qE 'SCRIPT ERROR: (Parse|Compile) Error' "$tmp/all.log" 2>/dev/null; then pkill -P $run; kill $run 2>/dev/null; echo "the game does not compile"; break; fi
  sleep 2; done
rc=0
wait "$run" 2>/dev/null || rc=$?
grep -E '^TAKE|^WALK|^NO SHOT|^  +[0-9.]+  |SCRIPT ERROR|^ +at: .*\.gd' "$tmp/all.log" | tee "$log"
if ! grep -q '^WALK done' "$log"; then
  echo "INCOMPLETE: stopped at LIMIT=${LIMIT:-900} s or crashed" | tee -a "$log"
  rc=1
fi
# the last good take of each shot, or the last one if none is. Three cuts at a time.
cut_one() { ffmpeg -nostdin -y -loglevel error -threads 4 -ss "$2" -i "$tmp/m.avi" -t "$(awk "BEGIN{print $3-$2}")" -c:v libx264 -crf "${CRF:-15}" -preset "${CUT_PRESET:-superfast}" -pix_fmt yuv420p \
    -c:a aac -b:a 256k -ar 48000 "$dir/$1.mp4" || { echo "NO CUT $1"; return 1; }; }
export -f cut_one; export tmp dir
grep '^TAKE' "$log" | awk '{split($2,a,"="); sub("start=","",$5); sub("end=","",$6); if($4=="ok=1" || !(a[2] in good)) last[a[2]]=$5" "$6; if($4=="ok=1") good[a[2]]=1} END{for(k in last) print k, last[k]}' | xargs -r -P 3 -L 1 bash -c 'cut_one "$@"' _ || rc=1
exit "$rc"
