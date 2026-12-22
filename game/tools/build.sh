#!/usr/bin/env bash
# Exports all three platforms into build/. Needs the Godot 4.7.2 export templates.
set -euo pipefail; cd "$(dirname "$(readlink -f "$0")")/.."
mkdir -p ../build/{linux,windows,macos}
for p in Linux Windows macOS; do case $p in Linux) o=linux/NeonGrind.x86_64;; Windows) o=windows/NeonGrind.exe;; macOS) o=macos/NeonGrind.zip;; esac
  godot --headless --path . --export-release "$p" "../build/$o" 2>&1 | grep -E '^ERROR|Parse Error' | sort -u | head -5 || true
  [ -s "../build/$o" ] && ls -la "../build/$o" || { echo "FAILED $p"; exit 1; }; done
