#!/usr/bin/env bash
# bench_mac.sh <host>   Copies build/macos to a Mac over ssh and runs the built-in benchmark there.
set -euo pipefail; cd "$(dirname "$(readlink -f "$0")")/../.."; h="$1"; d=/tmp/ngbench
ssh "$h" "rm -rf $d && mkdir -p $d"; scp -q build/macos/NeonGrind.zip "$h:$d/"
ssh "$h" "cd $d && unzip -q NeonGrind.zip && xattr -cr *.app; B=\$(ls -d $d/*.app/Contents/MacOS/* | head -1); NG_NOSAVE=1 NG_BENCH=$d/out.txt perl -e 'alarm 100; exec @ARGV' \"\$B\" --resolution 1920x1080 > log.txt 2>&1; cat out.txt; grep -E 'SCRIPT|Parse' log.txt | sort | uniq -c | head; rm -rf $d"
