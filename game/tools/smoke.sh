#!/usr/bin/env bash
# smoke.sh <package> [runs]   Proves a finished package from build/dist: unpacks it, then starts it again and again (default 20).
# Every run: title, new game, skate 15 s, pause, quit to title, quit, with real key events (core/smoke.gd). Counts every exit that is not clean.
#   ON=<ssh host>   run it there instead: copies the package over, runs, deletes everything again
#   HEADLESS=1      no window, no graphics card
#   PAR=3           that many side by side, each with a save folder of its own
#   SECS=15  LIMIT=300 (seconds one run may take)  SOUND=1 (real sound instead of silence)  KEEP=<dir> (copy the logs here)
#   SHOTS=1         keep four pictures of every run (needs KEEP). A run with a window fails anyway when its picture is empty.
#   COLD=1          every run is a first launch: empty save folder, and on a Mac an app identity of its own, because macOS keeps
#                   compiled shaders per app. Touches no other app's cache and removes its own. Prints where the loading time went.
#   SLOW=1          for a machine without a graphics card: low quality, small window, much more patience
#   ARGS="..."      more arguments for the game, such as "--rendering-driver d3d12"
#   GATE=<command>  put in front of every start, for boxes shared with other work: GATE="flock /tmp/gpu.lock"
# The first run starts with an empty save folder, like a new player. Your own save is never touched. Exit 1 on any bad run.
set -uo pipefail
pkg="${1:?which package? One of build/dist/NeonGrind-*}"; runs="${2:-20}"; [ -s "$pkg" ] || { echo "no such package: $pkg"; exit 2; }
export HEADLESS="${HEADLESS:-0}" PAR="${PAR:-1}" SECS="${SECS:-15}" LIMIT="${LIMIT:-300}" SOUND="${SOUND:-0}" SHOTS="${SHOTS:-0}" COLD="${COLD:-0}" SLOW="${SLOW:-0}" ARGS="${ARGS:-}"
if [ -n "${ON:-}" ]; then
  d="$(ssh "$ON" 'mktemp -d "$([ -d /var/tmp ] && echo /var/tmp || echo /tmp)/ng_smoke.XXXXXX"')" || exit 2
  trap 'ssh "$ON" "rm -rf \"$d\""' EXIT
  scp -q "$pkg" "$0" "$ON:$d/" || exit 2
  ssh "$ON" "cd '$d' && HEADLESS=$HEADLESS PAR=$PAR SECS=$SECS LIMIT=$LIMIT SOUND=$SOUND SHOTS=$SHOTS COLD=$COLD SLOW=$SLOW ARGS='$ARGS' GATE='${GATE:-}' KEEP='$d/logs' DISPLAY=${DISPLAY_ON:-:1} bash smoke.sh './$(basename "$pkg")' $runs"; rc=$?
  [ -z "${KEEP:-}" ] || { mkdir -p "$KEEP"; scp -qr "$ON:$d/logs/*" "$KEEP/"; }
  exit $rc
fi

[ -d /var/tmp ] && tmp=/var/tmp || tmp=/tmp; tmp="${TMPDIR:-$tmp}"; t="$(mktemp -d "${tmp%/}/ng_smoke_run.XXXXXX")" # a double slash in the path costs Godot its shader cache
trap 'rm -rf "$t"' EXIT; mkdir -p "$t/app" "$t/logs"
case "$pkg" in
  *.tar.xz) tar -C "$t/app" -xf "$pkg" ;;
  *.zip) unzip -q "$pkg" -d "$t/app" ;;
  *) cp "$pkg" "$t/app/" ;;
esac || { echo "BAD: the package does not unpack"; exit 1; }
sys=linux; exe="$(find "$t/app" -name '*.x86_64' | head -1)"
if [ -z "$exe" ]; then exe="$(find "$t/app" -maxdepth 1 -name '*.exe' | head -1)"; sys=windows; fi
if [ -z "$exe" ]; then app="$(find "$t/app" -maxdepth 1 -name '*.app' | head -1)"; exe="$(find "$app/Contents/MacOS" -type f | head -1)"; sys=macos; fi
[ -n "$exe" ] || { echo "BAD: no game in the package"; exit 1; }
if [ "$(find "$t/app" -mindepth 1 -maxdepth 1 | wc -l)" -ne 1 ]; then echo "BAD: more than the game in the package:"; ls "$t/app"; exit 1; fi
[ $sys != linux ] || [ -x "$exe" ] || { echo "BAD: the game is not marked executable"; exit 1; }
if [ $sys = macos ]; then
  codesign --verify --deep --strict "$app" && echo "signature holds (ad hoc)" || { echo "BAD: broken signature"; exit 1; }
  echo "runs on: $(lipo -archs "$exe"); version $(defaults read "$app/Contents/Info" CFBundleShortVersionString), needs macOS $(plutil -extract LSMinimumSystemVersionByArchitecture json -o - "$app/Contents/Info.plist" 2>/dev/null | tr -d '{}"')"
  xattr -cr "$app"
fi
real_windows=0; case "$(uname -s)" in MINGW*|MSYS*) real_windows=1 ;; esac
size=1280x720; [ "$SLOW" = 1 ] && size=480x270
args=(); [ "$HEADLESS" = 1 ] && args+=(--headless) || args+=(--windowed --resolution $size --position 40,40)
read -ra more <<<"$ARGS"; args+=(${more[@]+"${more[@]}"})
[ "$SOUND" = 1 ] || args+=(--audio-driver Dummy)
[ $sys = macos ] || export DISPLAY="${DISPLAY:-:1}"
[ -z "${VK_ICD_FILENAMES:-}" ] && [ "$HEADLESS" = 0 ] && [ -f /usr/share/vulkan/icd.d/nvidia_icd.json ] && export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/nvidia_icd.json
cmd=("$exe"); [ $sys = windows ] && [ $real_windows = 0 ] && { cmd=(wine "$exe"); export WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="; }
echo "$(basename "$pkg") on $(hostname | cut -d. -f1), $([ "$HEADLESS" = 1 ] && echo headless || echo 'with a window'), $runs runs of $SECS s"

one() { # <lane> <run>
  local home="$t/home$1"; [ "$COLD" = 0 ] || home="$t/cold$2"
  local start=("${cmd[@]}") id="" cache=""; local log="$t/logs/run$2.log" rc why=""; mkdir -p "$home/Library/Application Support" "$home/Library/Caches" # macOS does not make these itself
  mkdir -p "$t/logs/pictures$2"
  if [ "$COLD" = 1 ] && [ $sys = macos ]; then # a copy with an identity macOS has never seen (a clone on APFS: no space, no time)
    id="com.shoemoney.neongrind.cold$$x$2"; cache="$(getconf DARWIN_USER_CACHE_DIR)$id"
    cp -cR "$app" "$home/cold.app"; plutil -replace CFBundleIdentifier -string "$id" "$home/cold.app/Contents/Info.plist"
    codesign --force --sign - "$home/cold.app" 2>/dev/null; start=("$home/cold.app/Contents/MacOS/$(basename "$exe")")
  fi
  ( export HOME="$home" XDG_DATA_HOME="$home/data" XDG_CONFIG_HOME="$home/config" XDG_CACHE_HOME="$home/cache" NG_SMOKE="$SECS"; unset NG_NOSAVE NG_BENCH NG_AUTOSTART
    [ "$SLOW" = 0 ] || export NG_SMOKE_SLOW=1 NG_SWATCH=0 # compiling every shader ahead takes a software card 16 GB
    [ "$COLD" = 0 ] || export NG_LOADLOG=1
    [ "$SHOTS" = 0 ] || export NG_SMOKE_SHOTS="$t/logs/pictures$2"
    if [ $real_windows = 1 ]; then # its save goes into the test folder too, and perl's alarm does not reach a Windows program
      export APPDATA="$(cygpath -w "$home")" LOCALAPPDATA="$(cygpath -w "$home")"; [ "$SHOTS" = 0 ] || export NG_SMOKE_SHOTS="$(cygpath -m "$t/logs/pictures$2")"
      exec timeout -k 5 "$LIMIT" "${start[@]}" "${args[@]}"
    fi
    [ $sys = windows ] && { export WINEPREFIX="$home/wine"; [ "$SHOTS" = 0 ] || export NG_SMOKE_SHOTS="Z:$t/logs/pictures$2"; }
    [ $sys = macos ] && unset XDG_DATA_HOME XDG_CONFIG_HOME XDG_CACHE_HOME # HOME is enough there, and with these it finds no place for its shader cache
    exec ${GATE:-} perl -e 'alarm shift; exec @ARGV or exit 127' "$LIMIT" "${start[@]}" "${args[@]}" ) > "$log" 2>&1; rc=$?
  if [ -n "$id" ]; then rm -rf "$home/cold.app"; case "$cache" in */com.shoemoney.neongrind.cold*) rm -rf "$cache" ;; esac; fi
  # a Windows program without a console may keep its words to itself; the game's own log has them as well
  if ! grep -q '^SMOKE' "$log"; then find "$home" -name godot.log -exec cat {} + >> "$log" 2>/dev/null; fi
  if ! grep -q '^SMOKE' "$log"; then why="never reached the game"
  elif grep -q '^SMOKE STUCK' "$log"; then why="$(tr -d '\r' < "$log" | grep '^SMOKE STUCK' | head -1)"
  elif ! grep -q '^SMOKE bye' "$log"; then why="ended early, after: $(tr -d '\r' < "$log" | grep '^SMOKE' | tail -1)"
  elif [ $rc -ne 0 ]; then why="did not quit cleanly"; fi
  { [ $rc -eq 142 ] || [ $rc -eq 124 ]; } && why="still running after $LIMIT s; $why"
  local hit; hit="$(grep -m1 -E 'SCRIPT ERROR|Parse Error|handle_crash|Program crashed|corrupted|double free|Failed loading|Unable to load shader library|Condition .*ERR_FILE' "$log")"
  [ -z "$hit" ] || why="${why:+$why; }$hit"
  if [ -n "$why" ]; then echo "run $2 BAD (exit $rc): $why"; touch "$t/logs/run$2.bad"; else echo "run $2 ok   $(tr -d '\r' < "$log" | grep -oE 'loaded in [0-9.]+ s|skated .* fps' | paste -sd, -)"; fi
  [ "$COLD" = 0 ] || tr -d '\r' < "$log" | grep '^LOAD' | sed 's/^LOAD/     /' | cut -c1-150
}
for lane in $(seq 1 "$PAR"); do ( n=$lane; while [ "$n" -le "$runs" ]; do one "$lane" "$n"; n=$((n + PAR)); done ) & done; wait

bad=$(find "$t/logs" -name '*.bad' | wc -l | tr -d ' ')
echo; echo "engine messages over all runs:"; cat "$t"/logs/*.log | tr -d '\r' | grep -E '^(ERROR|WARNING|USER)' | sed -E 's/[0-9]+ (ObjectDB|resources)/N \1/' | sort | uniq -c | sort -rn | head -12
[ -z "${KEEP:-}" ] || { mkdir -p "$KEEP"; cp "$t"/logs/*.log "$KEEP/"; [ "$SHOTS" = 0 ] || cp -R "$t"/logs/pictures* "$KEEP/"; }
echo; echo "$bad bad exits in $runs runs"; [ "$bad" = 0 ]
