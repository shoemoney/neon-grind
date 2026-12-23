#!/usr/bin/env bash
# bench_mac.sh <ssh host> [out.txt]   Runs the built-in benchmark of build/dist/NeonGrind-macos.zip on a Mac, twice, and leaves nothing behind there.
# The first run compiles every shader, so only the second one counts; both are shown. Stops no other program: look at the load average before you trust a number.
set -euo pipefail; cd "$(dirname "$(readlink -f "$0")")/../.."
h="${1:?which Mac? bench_mac.sh <ssh host>}"; z=build/dist/NeonGrind-macos.zip; [ -s "$z" ] || { echo "no $z: run game/tools/build.sh macos first"; exit 2; }
d="$(ssh "$h" 'mktemp -d /tmp/ngbench.XXXXXX')"; trap 'ssh "$h" "rm -rf \"$d\""' EXIT; scp -q "$z" "$h:$d/"
ssh "$h" "cd $d && unzip -q *.zip && xattr -cr *.app && mkdir home && uptime
B=\$(ls -d $d/*.app/Contents/MacOS/* | head -1)
for i in 1 2; do rm -f out.txt; echo \"-- run \$i\"
  HOME=$d/home NG_NOSAVE=1 NG_BENCH=$d/out.txt perl -e 'alarm 240; exec @ARGV' \"\$B\" --windowed --resolution 1920x1080 --audio-driver Dummy > log.txt 2>&1 || echo \"exit \$?\"
  cat out.txt 2>/dev/null || { echo 'no result'; tail -5 log.txt; }
  grep -E 'SCRIPT|Parse' log.txt | sort | uniq -c | head; done" | tee "${2:-/dev/null}"
