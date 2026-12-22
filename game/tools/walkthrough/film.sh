#!/usr/bin/env bash
# film.sh <DIR/film.log> [KEY=VAL ...]   Films shots with tests/film_walkthrough.gd at 1080p60 and leaves DIR/<shot>.mp4.
# KEYs: CHAPTER, ONLY, TIMING, TAKES (see the test), RES (default 1920x1080), LIMIT (seconds, default 900), CRF (default 15).
# Needs a desktop with a GPU. One film at a time per machine: it shares the lock of tools/shot.sh.
set -uo pipefail; cd "$(dirname "$(readlink -f "$0")")/../.."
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
wait $run 2>/dev/null
grep -E '^TAKE|^WALK|^NO SHOT|^  +[0-9.]+  |SCRIPT ERROR|^ +at: .*\.gd' "$tmp/all.log" | tee "$log"
grep -q '^WALK done' "$log" || echo "INCOMPLETE: stopped at LIMIT=${LIMIT:-900} s or crashed" | tee -a "$log"
# the last take of each shot is the good one, or the best there is
grep '^TAKE' "$log" | awk '{split($2,a,"="); last[a[2]]=$5" "$6} END{for(k in last) print k, last[k]}' | while read -r shot start end; do
  a="${start#start=}"; b="${end#end=}"
  ffmpeg -nostdin -y -loglevel error -ss "$a" -i "$tmp/m.avi" -t "$(awk "BEGIN{print $b-$a}")" -c:v libx264 -crf "${CRF:-15}" -preset veryfast -pix_fmt yuv420p \
    -c:a aac -b:a 256k -ar 48000 "$dir/$shot.mp4" || echo "NO CUT $shot"
done
ls "$dir" | wc -l
