#!/usr/bin/env bash
# import.sh   Imports the project the way a fresh clone does and fails on ANY error the engine reports: a file it refuses would
# otherwise only be missing in the game (the dumpsters had no colour for a whole release).
#   COPY=1    work in a throwaway copy of the tree as it is now, uncommitted and git-ignored files included, and delete it afterwards.
#             For people and for the freeze: COPY=1 QUICK=1 .github/import.sh
#   QUICK=1   leave textures uncompressed, which is most of the work and not what goes wrong. Rewrites .import files, so only in a copy or on CI.
# The first pass over an empty project may crash after its work is done (Godot 4.7.2). The pass after it may not.
set -uo pipefail; root="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)" || exit 2
if [ "${COPY:-0}" = 1 ]; then
  copy="$(mktemp -d "${TMPDIR:-/var/tmp}/ng_import.XXXXXX")"; trap 'rm -rf "$copy"' EXIT
  rsync -a --exclude .godot --exclude __pycache__ "$root/game" "$copy/" || exit 2
  root="$copy"; GITHUB_ACTIONS=copy
fi
cd "$root/game" || exit 2
if [ "${QUICK:-0}" = 1 ]; then
  [ -n "${GITHUB_ACTIONS:-}" ] || { echo "QUICK=1 rewrites .import files. Add COPY=1 to work in a throwaway copy."; exit 2; }
  sed -i 's/^textures\/vram_compression\/import_etc2_astc=true/textures\/vram_compression\/import_etc2_astc=false/' project.godot
  find assets -name '*.import' -exec sed -i 's/^gltf\/embedded_image_handling=2$/gltf\/embedded_image_handling=3/' {} +
  grep -rlE '^importer="(texture|2d_array_texture)"' assets --include='*.import' | xargs sed -i 's/^compress\/mode=2$/compress\/mode=3/'
fi
one="$(mktemp)"; two="$(mktemp)"
godot --headless --path . --import >"$one" 2>&1; echo "first pass: exit $?, $SECONDS s"
godot --headless --path . --import >"$two" 2>&1; rc=$?; echo "second pass: exit $rc, $SECONDS s in all"
bad=0; sed -i 's/\x1b\[[0-9;]*m//g' "$one" "$two"
if grep -qE '^(ERROR|SCRIPT ERROR)|Parse Error' "$one" "$two"; then
  bad=1; echo "--- files in work when the engine complained:"
  awk '/reimport \| / { f = $0; sub(/.*reimport \| /, "", f) } /^(ERROR|SCRIPT ERROR)/ { print "  " (f ? f : "?") }' "$one" | uniq | sort -u | head -20
  echo "--- what it said:"
  grep -hE '^(ERROR|SCRIPT ERROR)|Parse Error' "$one" "$two" | sort | uniq -c | sort -k3,3 | awk '/Condition/ { n++; next } { print } END { if (n) print "  and " n " more kinds of line without a name" }' | head -25
fi
refused="$(grep -rl '^valid=false' assets --include='*.import' | sed 's/\.import$//')"
[ -z "$refused" ] || { bad=1; echo "--- refused:"; echo "$refused" | head -20; }
left="$(grep -rhoE '^path(\.[a-z0-9]+)?="res://[^"]+' assets --include='*.import' | sed 's/.*="res:\/\///' | while read -r f; do [ -s "$f" ] || echo "$f"; done)"
[ -z "$left" ] || { bad=1; echo "--- imported, but the result is missing:"; echo "$left" | head -20; }
[ $rc -eq 0 ] || { bad=1; tail -20 "$two"; }
[ $bad = 0 ] && echo "ok   clean import, $(find assets -name '*.import' | wc -l) files" || echo "FAIL the import is not clean"
exit $bad
