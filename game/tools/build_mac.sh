#!/usr/bin/env bash
# build_mac.sh <ssh host> <build copy of game/> <out.zip> <templates folder>   Exports the Mac package on a Mac, with its shaders baked.
# tools/build.sh calls it when MAC_ON=<ssh host> is set. Baking needs Apple's Metal compiler (Xcode) and the editor with a window open.
# Everything lives in one temporary folder there, the editor included, and is deleted afterwards, whatever happens. Takes about 7 minutes.
set -euo pipefail
h="$1"; game="$(readlink -f "$2")"; out="$(readlink -m "$3")"; templates="$4"
stop() { echo "MAC EXPORT STOPPED: $*" >&2; echo "  Choose: another Mac (MAC_ON=<ssh host>), or build without MAC_ON (the first launch on a Mac then takes much longer)." >&2; exit 1; }
run() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$h" "$@"; }
run true 2>/dev/null || stop "$h does not answer over ssh. Is it awake and on the network?"
[ "$(run uname -s)" = Darwin ] || stop "$h is not a Mac"
run 'xcrun --find metal' >/dev/null 2>&1 || stop "$h has no Metal compiler (xcrun metal). It comes with Xcode."
run 'stat -f%Su /dev/console' | grep -qvx root || stop "nobody is logged in on $h's screen, so the editor cannot open its window"
free=$(run "df -g /tmp | awk 'NR==2 {print \$4}'"); [ "$free" -ge 10 ] || stop "$h has $free GB free, 10 are needed"
version="$(basename "$templates")"; release="${version/.stable/-stable}"
d="$(run 'mktemp -d /tmp/ng_bake.XXXXXX')"; case "$d" in /tmp/ng_bake.*) ;; *) stop "no temporary folder on $h" ;; esac
had="$(run 'ls -d "$(getconf DARWIN_USER_CACHE_DIR)org.godotengine.godot" 2>/dev/null' || true)" # leave the shader cache of an editor that is in use there
# Metal's tools leave thousands of small folders in the temporary folder of the user: those made since the start go too
clean() { run "pkill -9 -f '$d/[G]odot.app'; sleep 1; [ ! -f $d/sum ] || find \"\$(getconf DARWIN_USER_TEMP_DIR)\" -maxdepth 1 -name '*ShaderRD_*.metal*' -newer $d/sum -exec rm -rf {} +; rm -rf '$d'" || true; [ -n "$had" ] || run 'rm -rf "$(getconf DARWIN_USER_CACHE_DIR)org.godotengine.godot"' || true; }
trap clean EXIT
echo "  $h: $d, removed afterwards"
run "cd $d && u=https://github.com/godotengine/godot/releases/download/$release && f=Godot_v${release}_macos.universal.zip && curl -fsSLO --retry 3 \$u/\$f && curl -fsSL --retry 3 \$u/SHA512-SUMS.txt | grep \" \$f\$\" > sum && shasum -a 512 -c sum >/dev/null && unzip -q \$f && xattr -cr Godot.app" || stop "the Godot editor did not arrive on $h, or its checksum is wrong"
t="$d/home/Library/Application Support/Godot/export_templates/$version"
run "mkdir -p '$t' $d/home/Library/Caches"; tar -C "$templates" -cf - version.txt macos.zip | run "tar -xf - -C '$t'"
(cd "$game" && godot --headless --import --path . >/dev/null 2>&1) || exit 3 # a stale cache draws pale squares
rsync -a --exclude .build_copy --exclude /.godot/exported "$game/" "$h:$d/game/"
# Godot 4.7.2 crashes on its own baked shaders unless the package asks for macOS 14 (issue 123266) and nothing stale is in .godot/exported
run "cd $d/game && perl -0pi -e 's/^(shader_baker.enabled|application.min_macos_version_arm64)=.*\n//mg; s/(name=\"macOS\".*?\[preset\.\d+\.options\]\n)/\$1shader_baker\/enabled=true\napplication\/min_macos_version_arm64=\"14.00\"\n/s' export_presets.cfg && grep -c '^shader_baker/enabled=true' export_presets.cfg" | grep -qx 1 || stop "could not switch the baker on"
began=$SECONDS; rc=0
run "cd $d/game && rm -rf .godot/exported && HOME=$d/home perl -e 'alarm 2400; exec @ARGV' $d/Godot.app/Contents/MacOS/Godot --path . --audio-driver Dummy --export-release macOS ../out.zip > ../export.log 2>&1" || rc=$?
scp -q "$h:$d/export.log" "$out.log" && sed -i 's/\x1b\[[0-9;]*m//g' "$out.log" || true
[ $rc = 0 ] && grep -q 'DONE.*baking_shaders' "$out.log" || { tail -5 "$out.log"; stop "the export on $h ended with $rc, or baked nothing. Log: $out.log"; }
! grep -q 'compiled at runtime' "$out.log" || stop "some shaders were left out of the bake: such a package crashes at its first start"
# Two threads of the baker sometimes pick the same temporary file for the same shader. One then finds it empty and leaves its copy out, the other
# finds it gone after it has read it. Both are harmless. Anything else the compiler says is not, and smoke.sh fails on a library that does not load.
bad="$(grep -E '^(error: |ERROR: .*([Mm]etal|SPIR-V|temporary))' "$out.log" | grep -vE "^error: cannot parse the debug map for .*No such file|^ERROR: Metal compiler created empty library|^ERROR: metal-dsymutil Compiler exited" || true)"
[ -z "$bad" ] || { head -5 <<< "$bad"; stop "the shader compiler reported an error. Log: $out.log"; }
[ "$(grep -c '^ERROR: metal-dsymutil Compiler exited' "$out.log")" = "$(grep -c '^error: cannot parse the debug map for .*No such file' "$out.log")" ] || stop "a baked shader may be damaged: run it again. Log: $out.log"
mkdir -p "$(dirname "$out")"; scp -q "$h:$d/out.zip" "$out"; echo "  exported and baked on $h in $((SECONDS - began)) s"
