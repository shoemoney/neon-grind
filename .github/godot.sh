#!/usr/bin/env bash
# godot.sh   Puts the Godot version named in $GODOT on a GitHub runner.
set -euo pipefail
n="Godot_v${GODOT:?}_linux.x86_64"; t="$(mktemp -d)"
curl -fsSL --retry 3 -o "$t/g.zip" "https://github.com/godotengine/godot/releases/download/$GODOT/$n.zip"
unzip -q "$t/g.zip" -d "$t"; sudo install -m 755 "$t/$n" /usr/local/bin/godot; rm -rf "$t"; godot --version
