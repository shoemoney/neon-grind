#!/usr/bin/env bash
# templates.sh <linux|windows|macos>...   Puts the export templates of the Godot version named in $GODOT where Godot looks for them.
set -euo pipefail
d="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/${GODOT/-/.}"; want=(version.txt)
for s in "$@"; do case $s in linux) want+=(linux_release.x86_64) ;; windows) want+=(windows_release_x86_64.exe) ;; macos) want+=(macos.zip) ;; *) echo "unknown system $s"; exit 2 ;; esac; done
missing=0; for f in "${want[@]}"; do [ -s "$d/$f" ] || missing=1; done
[ $missing = 1 ] || { echo "templates are there: $d"; exit 0; }
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT; mkdir -p "$d"
curl -fsSL --retry 3 -o "$t/t.zip" "https://github.com/godotengine/godot/releases/download/$GODOT/Godot_v${GODOT}_export_templates.tpz"
unzip -q -o -j "$t/t.zip" "${want[@]/#/templates/}" -d "$d"; chmod +x "$d"/linux_* 2>/dev/null || true; ls -l "$d"
