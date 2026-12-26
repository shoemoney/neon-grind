#!/usr/bin/env bash
# smoke.sh <package> [runs]   Proves a finished package from build/dist: unpacks it, then starts it again and again (default 20).
# Every run: title, new game, skate 15 s, pause, quit to title, quit, with real key events (core/smoke.gd). Counts every exit that is not clean.
#   ON=<ssh host>   run it there instead: copies the package over, runs, deletes everything again
#   HEADLESS=1      no window, no graphics card
#   PAR=3           that many side by side, each with a save folder of its own
#   LOCK=<file>   for a shared card: hold this lock for HOLD=1 runs at a time, then let others in. Waiting for it is not counted (LOCK_WAIT=3600 s at most).
#   SECS=15  LIMIT=300 (seconds one run may take)  SOUND=1 (real sound instead of silence)  KEEP=<dir> (copy the logs here)
#   SHOTS=1         keep four pictures of every run (needs KEEP). A run with a window fails anyway when its picture is empty.
#   COLD=1          every run is a first launch: empty save folder, and on a Mac an app identity of its own, because macOS keeps
#                   compiled shaders per app. Prints where the loading time went.
#   SLOW=1          for a machine without a graphics card: low quality, small window, much more patience
#   QUIT=player     the last step as a player gets it. A Mac ends its process there and then (main.gd leave), which gives no exit code, so
#                   every other run asks for the engine's own quit instead. With this the kill counts as clean. Real sound, but muted.
#                   QUIT=engine is the other way out with the same real, muted sound: some Macs then need 30 s to let go of it.
#   QUALITY=0       picture quality: 0 low, 1 medium, 2 high (what a new player gets). QUIT and QUALITY were tried on Macs only
#   SEED=<folder>   Linux and Wine: start with the compiled shaders of this user folder of the game (.../app_userdata/<name>) and with the
#                   driver's own cache, for a shared card that should not compile everything anew. Nothing else is taken from it.
#   ARGS="..."      more arguments for the game, such as "--rendering-driver d3d12"
#   GATE=<command>  put in front of every start, for boxes shared with other work: GATE="flock /tmp/gpu.lock"
# Every line tells how long it took until the game could be played, and from QUIT to the end of the process. The save has to be readable.
# The first run starts with an empty save folder, like a new player. Your own save is never touched. Exit 1 on any bad run.
set -uo pipefail
pkg="${1:?which package? One of build/dist/NeonGrind-*}"; runs="${2:-20}"; [ -s "$pkg" ] || { echo "no such package: $pkg"; exit 2; }
export HEADLESS="${HEADLESS:-0}" PAR="${PAR:-1}" SECS="${SECS:-15}" LIMIT="${LIMIT:-300}" SOUND="${SOUND:-0}" SHOTS="${SHOTS:-0}" COLD="${COLD:-0}" SLOW="${SLOW:-0}" QUIT="${QUIT:-}" QUALITY="${QUALITY:-}" SEED="${SEED:-}" ARGS="${ARGS:-}"
if [ -n "${ON:-}" ]; then
  d="$(ssh "$ON" 'mktemp -d "$([ -d /var/tmp ] && echo /var/tmp || echo /tmp)/ng_smoke.XXXXXX"')" || exit 2
  trap 'ssh "$ON" "rm -rf \"$d\""' EXIT
  scp -q "$pkg" "$0" "$ON:$d/" || exit 2
  ssh "$ON" "cd '$d' && HEADLESS=$HEADLESS PAR=$PAR SECS=$SECS LIMIT=$LIMIT SOUND=$SOUND SHOTS=$SHOTS COLD=$COLD SLOW=$SLOW QUIT=$QUIT QUALITY=$QUALITY SEED='$SEED' ARGS='$ARGS' GATE='${GATE:-}' KEEP='$d/logs' DISPLAY=${DISPLAY_ON:-:1} bash smoke.sh './$(basename "$pkg")' $runs"; rc=$?
  [ -z "${KEEP:-}" ] || { mkdir -p "$KEEP"; scp -qr "$ON:$d/logs/*" "$KEEP/"; }
  exit $rc
fi

[ -d /var/tmp ] && tmp=/var/tmp || tmp=/tmp; tmp="${TMPDIR:-$tmp}"; t="$(mktemp -d "${tmp%/}/ng_smoke_run.XXXXXX")" # a double slash in the path costs Godot its shader cache
cache=""; trap 'rm -rf "$t"; case "$cache" in */com.shoemoney.neongrind.smoke*) rm -rf "$cache"* ;; esac' EXIT; mkdir -p "$t/app" "$t/logs"
case "$pkg" in
  *.tar.xz) tar -C "$t/app" -xf "$pkg" ;;
  *.zip) if command -v unzip > /dev/null; then unzip -q "$pkg" -d "$t/app"
    else "$SYSTEMROOT/System32/tar.exe" -xf "$(cygpath -w "$pkg")" -C "$(cygpath -w "$t/app")"; fi ;; # Git for Windows has no unzip, Windows' own tar reads zip files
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
[ -z "$QUIT" ] || SOUND=1
if [ -n "$QUIT$QUALITY" ]; then # a small helper next to the game, only in this unpacked copy: it takes NG_SMOKE away once the game was played
  printf '[autoload]\n\nSmokeQuit="*%s"\n' "$t/quit.gd" > "$t/override.cfg"; [ $sys = macos ] || cp "$t/override.cfg" "$(dirname "$exe")/"
  { echo "extends Node"; echo "const PLAYER := $([ "$QUIT" = player ] && echo true || echo false)"; echo "const QUALITY := ${QUALITY:--1}"; cat; } > "$t/quit.gd" <<'G'
var played := false
var told := false
var looked := false
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioServer.set_bus_mute(0, true)
	if QUALITY >= 0:
		get_node("/root/G").get("settings")["quality"] = QUALITY
func _process(_delta: float) -> void:
	var state: String = get_node("/root/G").get("state")
	played = played or state == "play"
	if PLAYER and played and state == "title" and OS.has_environment("NG_SMOKE"):
		OS.unset_environment("NG_SMOKE")
		printerr("SMOKE quits as a player does")
	var main := get_tree().current_scene
	if QUALITY >= 0 and not looked and main and main.get("ready_to_play") == true:
		looked = true
		printerr("SMOKE quality ", get_node("/root/G").get("settings")["quality"])
	if not told and main and main.get("menus") and main.get("menus").get("leaving") == true:
		told = true
		printerr("SMOKE leaving")
G
fi
# macOS keeps compiled shaders and settings per app: the test gets a name of its own, so the game of whoever uses this Mac is left alone
rename() { # <app> <new id>
  rm -f "$1/Contents/MacOS/override.cfg"; plutil -replace CFBundleIdentifier -string "$2" "$1/Contents/Info.plist"
  codesign --force --sign - "$1" 2>/dev/null; [ ! -f "$t/override.cfg" ] || cp "$t/override.cfg" "$1/Contents/MacOS/"; }
if [ $sys = macos ]; then id="com.shoemoney.neongrind.smoke$$"; cache="$(getconf DARWIN_USER_CACHE_DIR)$id"; rename "$app" "$id"; fi
real_windows=0; case "$(uname -s)" in MINGW*|MSYS*) real_windows=1 ;; esac
size=1280x720; [ "$SLOW" = 1 ] && size=480x270
args=(); [ "$HEADLESS" = 1 ] && args+=(--headless) || args+=(--windowed --resolution $size --position 40,40)
read -ra more <<<"$ARGS"; args+=(${more[@]+"${more[@]}"})
[ "$SOUND" = 1 ] || args+=(--audio-driver Dummy)
[ $sys = macos ] || export DISPLAY="${DISPLAY:-:1}"
[ -z "${VK_ICD_FILENAMES:-}" ] && [ "$HEADLESS" = 0 ] && [ -f /usr/share/vulkan/icd.d/nvidia_icd.json ] && export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/nvidia_icd.json
cmd=("$exe"); [ $sys = windows ] && [ $real_windows = 0 ] && { cmd=(wine "$exe"); export WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="; }
echo "$(basename "$pkg") on $(hostname | cut -d. -f1), $([ "$HEADLESS" = 1 ] && echo headless || echo 'with a window'), $runs runs of $SECS s"

now() { perl -MTime::HiRes=time -e 'printf "%.1f", time' 2>/dev/null || date +%s; }
json() { if perl -MJSON::PP -e 1 2>/dev/null; then perl -MJSON::PP -0777 -ne 'decode_json($_)' "$1" 2>/dev/null; else head -c 1 "$1" | grep -q '{' && tail -c 3 "$1" | grep -q '}'; fi; } # the Perl of Git for Windows is a small one
minus() { awk "BEGIN {printf \"%.1f\", $1 - $2}"; }
# What a clean exit code hides. One start in twenty once drew sky, rain and nothing else: a surface without its uniform set stops everything
# after it in the same pass from being drawn. So a single such message is bad, any other error is when it comes more than 20 times, and so is
# a world of less than a third of the light an ordinary night in Dallas has (0.16 to 0.30 in play, 0.015 and 0.026 in that start).
faults() { # <log>
  tr -d '\r' < "$1" | awk '
    /uniform_set" is null|Uniforms were never supplied for set/ { sets++ }
    /Pages in use exist at exit in PagedAllocator.*VersatileResource/ { pages = 1 } # the same damage, seen at the end: also when that surface was never drawn
    /^(ERROR|USER ERROR|SCRIPT ERROR)/ { if (++n[$0] == 21) many = $0 }
    /^SMOKE picture [234]_/ { name = $3; sub(/:$/, "", name); if ($NF + 0 < 0.05) dark = dark (dark ? ", " : "") name " " $NF }
    END { out = ""
      if (dark) out = "nearly black: " dark
      if (sets) out = out (out ? "; " : "") "a surface without its uniform set, " sets " times"
      if (pages) out = out (out ? "; " : "") "a shader was made twice (PagedAllocator at exit)"
      if (many && many !~ /uniform_set" is null|Uniforms were never supplied/) out = out (out ? "; " : "") n[many] " times " substr(many, 1, 110)
      print out }'; }
one() { # <lane> <run>
  local from up="" title="" bye="" pid save
  if [ -n "${LOCK:-}" ] && [ "${held:-0}" = 0 ]; then exec 7> "$LOCK"; flock -w "${LOCK_WAIT:-3600}" 7 || { echo "run $2 BAD: $LOCK stayed busy"; touch "$t/logs/run$2.bad"; return; }; fi
  local home="$t/home$1"; [ "$COLD" = 0 ] || home="$t/cold$2"
  local start=("${cmd[@]}"); local log="$t/logs/run$2.log" rc why=""; mkdir -p "$home/Library/Application Support" "$home/Library/Caches" # macOS does not make these itself
  mkdir -p "$t/logs/pictures$2"
  if [ "$COLD" = 1 ] && [ $sys = macos ]; then # a copy with an identity macOS has never seen (a clone on APFS: no space, no time)
    cp -cR "$app" "$home/cold.app"; rename "$home/cold.app" "${id}x$2"; start=("$home/cold.app/Contents/MacOS/$(basename "$exe")")
  fi
  if [ -n "$SEED" ]; then
    local to="$home/data/godot/app_userdata"; [ $sys = linux ] || to="$home/wine/drive_c/users/$(id -un)/AppData/Roaming/Godot/app_userdata"
    to="$to/$(basename "$SEED")"; export __GL_SHADER_DISK_CACHE_PATH="${XDG_CACHE_HOME:-$HOME/.cache}/nvidia"
    if [ ! -d "$to" ]; then mkdir -p "$to"; cp -a "$SEED/shader_cache" "$SEED/vulkan" "$to/"; fi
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
    exec ${GATE:-} perl -e 'alarm shift; exec @ARGV or exit 127' "$LIMIT" "${start[@]}" "${args[@]}" ) > "$log" 2>&1 & pid=$!; from=$(now)
  { while kill -0 $pid; do sleep 0.1
    [ -n "$up" ] || ! grep -q 'SMOKE loaded' "$log" || up=$(now)
    [ -n "$title" ] || ! grep -qE '^SMOKE title.?$' "$log" || title=$(now)
    [ -n "$bye" ] || ! grep -qE "^SMOKE $([ -n "$QUIT" ] && echo leaving || echo bye)" "$log" || bye=$(now); done
    wait $pid; } 2>/dev/null; rc=$? # the shell would tell at length that the process was killed
  if [ -n "${LOCK:-}" ]; then held=$((${held:-0} + 1)); [ "$held" -lt "${HOLD:-1}" ] || { held=0; exec 7>&-; }; fi
  [ -z "$title" ] || title=$(minus "$title" "$from")
  [ -z "$bye" ] || bye=$(minus "$(now)" "$bye"); [ -z "$up" ] || up=$(minus "$up" "$from")
  rm -rf "$home/cold.app"
  # a Windows program without a console may keep its words to itself; the game's own log has them as well
  if ! grep -q '^SMOKE' "$log"; then find "$home" -name godot.log -exec cat {} + >> "$log" 2>/dev/null; fi
  if ! grep -q '^SMOKE' "$log"; then why="never reached the game"
  elif grep -q '^SMOKE STUCK' "$log"; then why="$(tr -d '\r' < "$log" | grep '^SMOKE STUCK' | head -1)"
  elif ! grep -q '^SMOKE bye' "$log"; then why="ended early, after: $(tr -d '\r' < "$log" | grep '^SMOKE' | tail -1)"
  elif [ $rc -eq 137 ] && [ $sys = macos ] && grep -q '^SMOKE quits as a player' "$log"; then : # OS.kill on itself, everything saved
  elif [ $rc -ne 0 ]; then why="did not quit cleanly"; fi
  save="$(find "$home" -name neon_grind.save 2>/dev/null | head -1)"
  if [ -z "$why" ]; then
    if [ -z "$save" ]; then why="it left no save"; elif ! json "$save"; then why="its save is not readable"; fi
  fi
  { [ $rc -eq 142 ] || [ $rc -eq 124 ]; } && why="still running after $LIMIT s; $why"
  local hit; hit="$(grep -m1 -E 'SCRIPT ERROR|Parse Error|handle_crash|Program crashed|corrupted|double free|Failed loading [^c]|Unable to load shader library|Condition .*ERR_FILE' "$log")"
  [ -z "$hit" ] || why="${why:+$why; }$hit"
  hit="$(faults "$log")"; [ -z "$hit" ] || why="${why:+$why; }$hit"
  if [ -n "$why" ]; then echo "run $2 BAD (exit $rc): $why"; touch "$t/logs/run$2.bad"; else echo "run $2 ok   $(tr -d '\r' < "$log" | grep -oE 'skated .* fps' | head -1), start to playable ${up:-?} s, to title ${title:-?} s, quit to end ${bye:-?} s"; fi
  [ "$COLD" = 0 ] || tr -d '\r' < "$log" | grep '^LOAD' | sed 's/^LOAD/     /' | cut -c1-150
}
for lane in $(seq 1 "$PAR"); do ( n=$lane; while [ "$n" -le "$runs" ]; do one "$lane" "$n"; n=$((n + PAR)); done ) & done; wait

bad=$(find "$t/logs" -name '*.bad' | wc -l | tr -d ' ')
echo; echo "engine messages over all runs:"; cat "$t"/logs/*.log | tr -d '\r' | grep -E '^(ERROR|WARNING|USER)' | sed -E 's/[0-9]+ (ObjectDB|resources)/N \1/' | sort | uniq -c | sort -rn | head -12
[ -z "${KEEP:-}" ] || { mkdir -p "$KEEP"; cp "$t"/logs/*.log "$KEEP/"; [ "$SHOTS" = 0 ] || cp -R "$t"/logs/pictures* "$KEEP/"; }
echo; echo "$bad bad exits in $runs runs"; [ "$bad" = 0 ]
