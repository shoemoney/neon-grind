#!/usr/bin/env bash
# starts.sh <package> [runs]   Release day: cold starts in a row (default 20) of a finished package from build/dist, one after the other.
# Every start is a first launch (empty save folder, nothing compiled yet), must show the title within TITLE_LIMIT seconds (default 150)
# and quit clean. smoke.sh does the starting and judging, so its switches work here too (ON, LOCK, HOLD, KEEP, LIMIT, SECS, HEADLESS).
# Times are from the start of the process. "playable" is the end of loading; the title comes after a few seconds of the opening film,
# which the test watches and then skips. Ends with "N of N" and exit 0 only when all starts are good.
set -uo pipefail
pkg="${1:?which package? One of build/dist/NeonGrind-*}"; runs="${2:-20}"; limit="${TITLE_LIMIT:-150}"
out="$(mktemp)"; trap 'rm -f "$out"' EXIT
COLD=1 PAR=1 SECS="${SECS:-5}" bash "$(dirname "$(readlink -f "$0")")/smoke.sh" "$pkg" "$runs" | grep --line-buffered -v '^     ' | tee "$out"
rc=${PIPESTATUS[0]}
good=0; while read -r t; do awk "BEGIN {exit !($t <= $limit)}" && good=$((good + 1)); done < <(sed -n 's/^run [0-9]* ok .* to title \([0-9.]*\) s.*/\1/p' "$out")
spread() { # <name> <words before the number>
  sed -n "s/^run [0-9]* .*$2 \([0-9.]*\) s.*/\1/p" "$out" | sort -g | awk -v n="$1" '{v[NR] = $1} END {if (NR) printf "%s: median %.1f s, longest %.1f s, shortest %.1f s, %d starts\n", n, (v[int((NR + 1) / 2)] + v[int(NR / 2) + 1]) / 2, v[NR], v[1], NR}'; }
echo; spread "to playable" "start to playable"; spread "to title   " "to title"; spread "quit to end" "quit to end"
echo "$good of $runs reached the title within $limit s and quit clean"
[ "$rc" = 0 ] && [ "$good" = "$runs" ]
