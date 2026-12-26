#!/usr/bin/env bash
# pictures.sh all | list | <file> [file ...]   Takes the pictures of pictures.json, e.g. pictures.sh crown.jpg fight.gif
# Env: PICS_OUT     where they go (default ../docs/images/v15)
#      WALK_OUT     working folder (default ../build/walkthrough)      WALK_RUNNER  as in walkthrough.sh
#      REUSE=1      cut again from what is already filmed
set -euo pipefail; here="$(dirname "$(readlink -f "$0")")"; [ $# -gt 0 ] || { sed -n 2,5p "$0"; exit 2; }
out="$(readlink -m "${WALK_OUT:-$here/../../../build/walkthrough}")/pictures"; pics="$(readlink -m "${PICS_OUT:-$here/../../../docs/images/v15}")"; mkdir -p "$out"
if [ "$1" = list ]; then python3 "$here/pictures.py" list; exit; fi
shots="$(python3 "$here/pictures.py" shots "$@")"
[ "${REUSE:-0}" = 1 ] || for group in $shots; do # a few shots at a time, so one crash costs little
  ${WALK_RUNNER:-$here/film.sh} "$out/film.log" ONLY="$group" KEYS=0 VIEWS=0 CRF=10 LIMIT="${LIMIT:-900}" || echo "failed: $group"; done
python3 "$here/pictures.py" cut "$out" "$pics" "$@"
