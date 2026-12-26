#!/usr/bin/env bash
# suites.sh <shard> <shards>   Runs this machine's share of game/tests/test_*.gd. Every suite lands in exactly one share, new ones by themselves.
# WEIGHT holds rough seconds, so the shares end together; a suite that is not listed counts as 20. The run prints the real ones.
# Same rules as game/tools/test.sh: a fixed clock, a clean exit, and no script error anywhere in the log.
set -uo pipefail; cd "$(dirname "$(readlink -f "$0")")/../game" || exit 2
shard="${1:?shard}"; shards="${2:?shards}"; export NG_NOSAVE=1 logs="$(mktemp -d)"
WEIGHT="test_ai=35 test_audio=2 test_boss=89 test_camera=75 test_camera_film=63 test_campaign=153 test_city=11 test_guards=31 test_guards_street=47 test_humanoid=25 test_input=48 test_intro@story=140 test_intro@skate=140 test_intro@flare=160 test_intro@director=170 test_lines=108 test_look=4 test_missions=2 test_mocap=2 test_parks=14 test_rehearsal=20 test_rider=31 test_skate_import=1 test_skater=10 test_ui=17 test_voice=1"
mine() {
  # the opening film is the longest by far: each of its four cuts is a share of work of its own
  for n in test_intro@{story,skate,flare,director} $(basename -s .gd -a tests/test_*.gd | grep -vx test_intro); do w="$(tr ' ' '\n' <<<"$WEIGHT" | sed -n "s/^$n=//p")"; echo "${w:-20} $n"; done | sort -k1,1nr -k2 |
    awk -v me="$shard" -v k="$shards" '{ m = 1; for (i = 2; i <= k; i++) if (load[i] + 0 < load[m] + 0) m = i; load[m] += $1; if (m == me) print $2 }'
}
run() {
  local n="$1" rc s=$SECONDS; [ "$n" = "${n%@*}" ] || export CUT="${n#*@}"
  timeout 700 godot --headless --fixed-fps 120 --path . --script "res://tests/${n%@*}.gd" >"$logs/$n.log" 2>&1; rc=$?
  if [ $rc -ne 0 ] || grep -qE 'SCRIPT ERROR|Parse Error' "$logs/$n.log"; then
    echo "FAIL $n (exit $rc, $((SECONDS - s)) s)"; grep -E 'FAIL|SCRIPT ERROR|Parse Error|not ok' "$logs/$n.log" | head -12
    [ -z "${GITHUB_ACTIONS:-}" ] || echo "::error title=$n::$(grep -m1 -E 'FAIL|SCRIPT ERROR|Parse Error|not ok' "$logs/$n.log" || echo "exit $rc")"
    if [ $rc -gt 128 ]; then echo "--- before the crash"; grep -m1 -B25 -A3 -E 'handle_crash|Program crashed' "$logs/$n.log"; fi # what it was doing, and which signal
    echo "--- last lines"; tail -15 "$logs/$n.log"; return 1; fi
  echo "ok   $n ($((SECONDS - s)) s)"
}
export -f run
[ "${LIST:-0}" = 1 ] && { mine; exit; }
echo "share $shard of $shards: $(mine | paste -sd' ')"
mine | xargs -P "${JOBS:-$(nproc)}" -I{} bash -c 'run {}'; rc=$?
[ $rc -eq 0 ] && echo "SHARE $shard PASSES"; exit $((rc != 0))
