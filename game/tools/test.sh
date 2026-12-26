#!/usr/bin/env bash
# Runs every tests/test_*.gd headless, in parallel. --fixed-fps ties game logic to physics, so results do not depend on machine speed. Exit 1 on any failure or script error.
cd "$(dirname "$(readlink -f "$0")")/.." || exit 2
export NG_NOSAVE=1; logs="$(mktemp -d)"; pids=()
run() { local f n; f="$(basename "${1%%@*}" .gd)"; n="$f"; [ "$1" = "${1%@*}" ] || { export CUT="${1#*@}"; n="$f@$CUT"; }
  timeout 700 godot --headless --fixed-fps 120 --path . --script "res://tests/$f.gd" >"$logs/$n.log" 2>&1; local rc=$?
  if [ $rc -ne 0 ] || [ ! -s "$logs/$n.log" ] || grep -q -E 'SCRIPT ERROR|Parse Error' "$logs/$n.log"; then echo "FAIL $n (exit $rc)"; grep -E 'FAIL|SCRIPT ERROR|Parse Error|not ok' "$logs/$n.log" | head -12; return 1; fi; echo "ok   $n"; }
export -f run; export logs
# the opening film is the longest by far: its four cuts run side by side, and first
{ printf 'tests/test_intro.gd@%s\n' story skate flare director; printf '%s\n' tests/test_*.gd | grep -v /test_intro.gd; } | xargs -P "${JOBS:-6}" -I{} bash -c 'run {}'; rc=$?; [ $rc -eq 0 ] && echo "ALL SUITES PASS"; exit $((rc != 0))
