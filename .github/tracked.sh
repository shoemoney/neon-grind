#!/usr/bin/env bash
# tracked.sh   Stops a push or a build when git holds something this public repo must not: bought files, private paths, keys.
cd "$(dirname "$(readlink -f "$0")")/.." || exit 2
bad=0; report() { [ -z "$2" ] || { echo "FAIL $1"; printf '%s\n' "$2" | cut -c1-200 | head -15 | sed 's/^/  /'; bad=1; }; }
report "bought files are tracked (only .gitignore and notes may be)" "$(git ls-files -- game/assets/mocap_skate game/assets/props_skate game/assets/people_bought | grep -vE '/(\.gitignore|[A-Z]+\.(md|txt))$')"
report "raw motion or pack files are tracked" "$(git ls-files | grep -iE '\.(fbx|bvh|npz|imotion|iavatar|iprop|pck)$')"
report "a bought folder is no longer git-ignored" "$(for f in mocap_skate/x.res mocap_skate/index.json props_skate/x.res props_skate/x.png people_bought/x.res people_bought/x.png people_bought/index.json; do git check-ignore -q --no-index "game/assets/$f" || echo "$f"; done)"
# -a: pictures, sound and models carry paths in their notes too
report "private paths or addresses" "$(git grep -aIohnE '(/home/[a-z][a-z0-9_-]+/|/Users/[a-z][a-z0-9_-]+/|/data/(Projects|wiki)|/tmp/claude|\b192\.168\.[0-9]+\.[0-9]+|\.ts\.net\b)' -- . ':!.github/tracked.sh' ':!game/tools/pck.py' | sort -u; git grep -alE '(/home/[a-z][a-z0-9_-]+/|/Users/[a-z][a-z0-9_-]+/|/data/Projects|/tmp/claude)' -- game docs ':!game/tools/pck.py')"
report "something that looks like a key" "$(git grep -InE '(sk-(ant|proj|or)-[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{30,}|r8_[A-Za-z0-9]{30,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY)' -- . ':!.github/tracked.sh')"
[ $bad = 0 ] && echo "ok   nothing private or bought is tracked"
exit $bad
