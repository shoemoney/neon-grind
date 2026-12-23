#!/usr/bin/env bash
# walkthrough.sh all|voice|film|check|cut [chapters ...]   The narrated walkthrough, from script.json to one MP4. One command: walkthrough.sh all
# Env: WALK_OUT     working folder and result (default ../build/walkthrough, outside git)
#      WALK_FILM    name of the finished file (default $WALK_OUT/walkthrough.mp4)
#      WALK_RUNNER  command that films on another machine; gets the arguments of film.sh (default: film.sh here)
#      WALK_PAR     runs side by side (default 1; only with a runner that queues them)
#      WALK_TRIES   how often a run that broke off is started again (default 3)
#      WALK_PAUSE   seconds between two runs       WALK_ARGS  more KEY=VAL for film.sh, e.g. NG_THREADS=0
#      A file named STOP in WALK_OUT ends it after the run in hand
#      WALK_SAY     command that speaks (see narrate.py)      SHOTS=a,b  films only these shots
set -euo pipefail; here="$(dirname "$(readlink -f "$0")")"; what="${1:-all}"; shift || true
WALK_OUT="$(readlink -m "${WALK_OUT:-$here/../../../build/walkthrough}")"; export WALK_OUT; mkdir -p "$WALK_OUT/shots"
film_one() {
  local c=$1 t d attempt try shot from=$SECONDS
  [[ $c =~ ^[a-zA-Z0-9_,]+$ ]] || { echo "Invalid chapter list: $c" >&2; return 255; }
  d="$WALK_OUT/film/$c"
  mkdir -p "$d"
  t=$(python3 - "$WALK_OUT/timing.json" <<'P'
import json, sys
print(",".join(f"{s}:{d}" for m in json.load(open(sys.argv[1])).values() for s, d in m["shots"].items()))
P
)
  for ((try=1; try<=WALK_TRIES; try++)); do
    [ ! -e "$WALK_OUT/STOP" ] || { echo "$c: stopped"; return 255; }
    # A separate directory also keeps a remote sync from returning a previous run's log or cuts.
    attempt=$(mktemp -d "$d/take.XXXXXXXX")
    if ${WALK_RUNNER:-$here/film.sh} "$attempt/film.log" CHAPTER="$c" TIMING="$t" ONLY="$SHOTS" LIMIT="$LIMIT" ${WALK_ARGS:-} &&
       grep -qx 'WALK done, missed: none' "$attempt/film.log" &&
       [ ! -e "$WALK_OUT/STOP" ]; then
      python3 - "$here/script.json" "$c" "$SHOTS" "$attempt" <<'P' || return 255
import json, sys
from pathlib import Path
script, chapters, only, dest = sys.argv[1:]
expected = only.split(",") if only else [
    shot for c in json.loads(Path(script).read_text())["chapters"] if c["id"] in chapters.split(",")
    for line in c["lines"] for shot in line["shots"]]
files = {p.stem for p in Path(dest).glob("*.mp4") if p.stat().st_size}
if not expected or set(expected) - files:
    raise SystemExit(f"{chapters}: missing cuts {sorted(set(expected) - files)} in {dest}")
P
      cp "$attempt/film.log" "$d/film.log"
      for shot in "$attempt"/*.mp4; do cp "$shot" "$WALK_OUT/shots/"; done
      echo "$(date +%T) $c: filmed in $((SECONDS - from)) s"
      sleep "${WALK_PAUSE:-0}"
      return 0
    fi
    echo "$c: attempt $try failed, see $attempt/film.log" >&2
    [ ! -e "$WALK_OUT/STOP" ] || return 255
    if ((try < WALK_TRIES)); then sleep "${WALK_PAUSE:-0}"; fi
  done
  return 255
}
check() { python3 "$here/check.py" "$WALK_OUT/shots"; }
voice() { python3 "$here/narrate.py" "$WALK_OUT"; }
# a few chapters to a run: loading the game costs more than a chapter. WALK_PAR runs go side by side (remote lanes).
film() {
  local list=("$@")
  if [ -n "${SHOTS:-}" ] && [ $# -ne 1 ]; then
    list=(selected) # ONLY also includes shots outside the script.
  elif [ $# -eq 0 ]; then
    list=("studio,open,controls" combo city "fight,heat" jobs "secrets,get,end" voss)
  fi
  export -f film_one
  export here LIMIT="${LIMIT:-900}" SHOTS="${SHOTS:-}" WALK_TRIES="${WALK_TRIES:-3}"
  printf '%s\0' "${list[@]}" | xargs -0 -P "${WALK_PAR:-1}" -n 1 bash -euo pipefail -c 'film_one "$1"' _
  [ ! -e "$WALK_OUT/STOP" ] || { echo "Stopped before assembly"; return 1; }
}
cut_() { python3 "$here/assemble.py" "$WALK_OUT" "${WALK_FILM:-$WALK_OUT/walkthrough.mp4}"; }
timed() { local from=$SECONDS; "$@"; echo "$(date +%T) $1: $((SECONDS - from)) s"; }
main() {
  case "$what" in
    voice) voice ;;
    film) film "$@" ;;
    cut) cut_ ;;
    check) check ;;
    all)
      [ -z "${SHOTS:-}" ] || { echo "For selected shots use film, then cut"; exit 2; }
      timed voice
      timed film
      # Image warnings need human review, but should not prevent a rough cut.
      timed check_for_cut
      timed cut_
      ;;
    *) sed -n 2,11p "$0"; exit 2 ;;
  esac
}
check_for_cut() { check || [ "$?" = 1 ]; }
main "$@"; exit # read whole before it runs: safe to edit during a film
