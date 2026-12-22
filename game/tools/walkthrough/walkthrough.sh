#!/usr/bin/env bash
# walkthrough.sh all|voice|film|check|cut [chapters ...]   The narrated walkthrough, from script.json to one MP4. One command: walkthrough.sh all
# Env: WALK_OUT     working folder and result (default ../build/walkthrough, outside git)
#      WALK_FILM    name of the finished file (default $WALK_OUT/walkthrough.mp4)
#      WALK_RUNNER  command that films on another machine; gets the arguments of film.sh (default: film.sh here)
#      WALK_PAR     runs side by side (default 1; only with a runner that queues them)
#      WALK_TRIES   how often a run that broke off is started again (default 3)
#      WALK_SAY     command that speaks (see narrate.py)      SHOTS=a,b  films only these shots
set -euo pipefail; here="$(dirname "$(readlink -f "$0")")"; what="${1:-all}"; shift || true
export WALK_OUT="$(readlink -m "${WALK_OUT:-$here/../../../build/walkthrough}")"; mkdir -p "$WALK_OUT/shots"
film_one() { local c=$1 t d; d="$WALK_OUT/film/$c"; mkdir -p "$d"
  t=$(python3 - "$WALK_OUT/timing.json" <<'P'
import json, sys
print(",".join(f"{s}:{d}" for m in json.load(open(sys.argv[1])).values() for s, d in m["shots"].items()))
P
)
  for try in $(seq "${WALK_TRIES:-3}"); do
    ${WALK_RUNNER:-$here/film.sh} "$d/film.log" CHAPTER="$c" TIMING="$t" ONLY="${SHOTS:-}" LIMIT="${LIMIT:-900}" || true
    grep -q '^WALK done' "$d/film.log" 2>/dev/null && break; echo "$c: try $try failed"; done
  cp "$d"/*.mp4 "$WALK_OUT/shots/" 2>/dev/null || true; }
check() { python3 "$here/check.py" "$WALK_OUT/shots" || true; }
voice() { python3 "$here/narrate.py" "$WALK_OUT"; }
# a few chapters to a run: loading the game costs more than a chapter. WALK_PAR runs go side by side (remote lanes).
film() { local list=("$@"); [ $# -gt 0 ] || list=(open,controls combo city fight,heat jobs secrets,get,end voss)
  export -f film_one; export here LIMIT="${LIMIT:-900}" SHOTS="${SHOTS:-}" WALK_TRIES="${WALK_TRIES:-3}"; printf '%s\n' "${list[@]}" | xargs -P "${WALK_PAR:-1}" -I{} bash -c 'film_one {}'
  ls -tr "$WALK_OUT"/film/*/film.log | tr '\n' '\0' | xargs -0 grep -h '^TAKE' | awk '{split($2,a,"=");o[a[2]]=$4} END{for(k in o) if(o[k]!="ok=1") print "not clean:",k}'; }
cut_() { python3 "$here/assemble.py" "$WALK_OUT" "${WALK_FILM:-$WALK_OUT/walkthrough.mp4}"; }
main() { case "$what" in voice) voice ;; film) film "$@" ;; cut) cut_ ;; check) check ;; all) voice; film; check; cut_ ;; *) sed -n 2,9p "$0"; exit 2 ;; esac; }
main "$@"; exit # read whole before it runs: safe to edit during a film
