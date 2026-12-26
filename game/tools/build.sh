#!/usr/bin/env bash
# build.sh [linux] [windows] [macos]   The release builds (all three by default), ready to upload, in build/dist with SHA256SUMS.txt.
#   A full build stops unless every bought file is as tools/licensed.txt has it (tools/licensed.py).
#   PUBLIC=1       without the bought clips, props and people (what anybody can build from the public repo)
#   WORK=<dir>     where the build copy lives (default build/work; about 2 GB; keep it and the next build is quick)
#   PLAIN=1        store textures as they are in the project: quicker first build, bigger download
#   BAKE=1         Linux and Windows: stop if the shaders cannot be baked into the package. They are baked whenever this box has a screen (DISPLAY) and
#                  Vulkan, a software one will do: 45 MB more, a first launch of 225 instead of 290 s on a Windows PC with four slow threads. BAKE=0: never
#   MAC_ON=<ssh host>  export the Mac package on that Mac, with its shaders baked: a first launch of 19 to 37 s instead of 100 to 165 (tools/build_mac.sh, about 5 minutes more, some 240 MB more)
# The version comes from config/version in project.godot and from nowhere else. Needs godot 4.7.2 with its export templates, python3, rsync, zip, xz.
# Afterwards prove the packages: tools/smoke.sh.
set -euo pipefail; cd "$(dirname "$(readlink -f "$0")")/.."
say() { printf '\n== %s\n' "$*"; }; die() { printf '\nBUILD STOPPED: %s\n' "$*" >&2; exit 1; }
PUBLIC="${PUBLIC:-0}"; licensed=1; [ "$PUBLIC" = 1 ] && licensed=0
[ $# -gt 0 ] && want=("$@") || want=(linux windows macos)
for w in "${want[@]}"; do case $w in linux|windows|macos) ;; *) die "unknown system '$w'. Choose from: linux windows macos" ;; esac; done
for c in godot python3 rsync zip xz sha256sum; do command -v $c >/dev/null || die "$c is not installed"; done
version="$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)"; [ -n "$version" ] || die "no config/version in project.godot"
templates="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$(godot --version | grep -oE '^[0-9.]+\.[a-z]+[0-9]*')"
need=(version.txt); for w in "${want[@]}"; do case $w in linux) need+=(linux_release.x86_64) ;; windows) need+=(windows_release_x86_64.exe) ;; macos) need+=(macos.zip) ;; esac; done
for t in "${need[@]}"; do [ -s "$templates/$t" ] || die "export templates are missing: $templates/$t. In the Godot editor: Editor > Manage Export Templates."; done

say "Neon Grind $version, $([ $licensed = 1 ] && echo 'full build' || echo 'PUBLIC build, no licensed files')"
if git rev-parse HEAD >/dev/null 2>&1; then
  ../.github/tracked.sh || die "fix the list above first"
  dirty="$(git status --porcelain -- . | wc -l)"; commit="$(git rev-parse --short HEAD)$([ "$dirty" = 0 ] || echo " + $dirty uncommitted changes")"
else commit="a copy without git"; fi
echo "from $commit"
if [ $licensed = 1 ]; then python3 - <<'P' || die "the bought files are not all here. Copy the four folders from the machine that has them, or build with PUBLIC=1."
import json, os, sys
bad = []
clips = "assets/mocap_skate/index.json"
if not os.path.exists(clips): bad.append("assets/mocap_skate (26 skate clips and 5 loops)")
else:
    d = json.load(open(clips)); d = d.get("clips", d)
    need = [c if isinstance(c, str) else c.get("name", c.get("id")) for c in d] + ["falls"] # the captured falls (player/fall.gd)
    bad += [p for p in (f"assets/mocap_skate/{n}.res" for n in need) if not os.path.exists(p) or not os.path.getsize(p)]
for f in ("pieces", "albedo", "normal", "orm"):
    p = f"assets/props_skate/{f}.res"
    if not os.path.exists(p) or not os.path.getsize(p): bad.append(p)
if not os.path.exists("assets/sfx_bought/table.csv"): bad.append("assets/sfx_bought (the bought recordings)")
people = "assets/people_bought/people.json" # the bought people of the street, one file each
if not os.path.exists(people): bad.append("assets/people_bought (19 people, 7 gang, 8 Nova)")
else: bad += [p for p in (f"assets/people_bought/{n}.scn" for n in json.load(open(people))) if not os.path.exists(p) or not os.path.getsize(p)]
if os.path.exists(people): bad += [f"assets/people_bought: no {k} in people.json" for k in ("ped", "gang", "nova") if not any(n.startswith(k) for n in json.load(open(people)))]
print("\n".join("  MISSING " + b for b in bad)); sys.exit(bool(bad))
P
  # The game falls back to its own pieces without a word when a bought file is missing or old, so every one must be as listed
  python3 tools/licensed.py check || die "the bought files are not the ones tools/licensed.txt names. Copy the four folders from the machine that has them or, if they were remade on purpose here, run python3 tools/licensed.py write and commit the list."
fi

# export_baked <preset> <file> <log>   Exports with the shaders translated already; the player's driver only has its own half left. Needs a window, for the
# editor translates them with the graphics device it draws with. 0 when they are really inside.
export_baked() {
  [ "${BAKE:-}" != 0 ] && [ -n "${DISPLAY:-}" ] || return 1
  cp export_presets.cfg ../presets.keep
  perl -0pi -e 's/^shader_baker.enabled=.*\n//mg; s/(name="'"$1"'".*?\[preset\.\d+\.options\]\n)/$1shader_baker\/enabled=true\n/s' export_presets.cfg
  rm -rf .godot/exported # scenes kept there from an export without baking would go in as they are
  timeout 1500 godot --path . --audio-driver Dummy --export-release "$1" "$2" > "$3" 2>&1 || true
  cp ../presets.keep export_presets.cfg; sed -i 's/\x1b\[[0-9;]*m//g' "$3"
  [ -s "$2" ] && grep -q 'DONE.*baking_shaders' "$3" && ! grep -q 'compiled at runtime' "$3" && echo "  shaders baked"
}

work="$(readlink -m "${WORK:-../build/work}")"; dist="$(readlink -m ../build/dist)"
say "Build copy in $work"
mkdir -p "$work/game" "$dist"; : > "$work/game/.build_copy"
skip=(--exclude .godot --exclude .build_copy --exclude __pycache__ --exclude /tests)
[ $licensed = 1 ] || skip+=(--exclude '/assets/mocap_skate/*' --exclude '/assets/props_skate/*' --exclude '/assets/people_bought/*' --exclude '/assets/sfx_bought/*')
if [ $licensed = 1 ]; then
  # table.csv is the notes of tools/sfx_bought.py: godot would take it for a translation, fail on it and pack the pieces
  skip+=(--exclude '/assets/sfx_bought/table*')
  # A sound with a bought recording never plays our own takes of it (audio/sfx.gd), so those stay home. Not one that a script names by its file.
  named="$(grep -rhoE --include='*.gd' 'res://assets/sfx/[A-Za-z0-9_]+\.wav' --exclude-dir=tests --exclude-dir=tools . | sed 's|.*/||' | sort -u || true)"
  left=0; for f in assets/sfx/*.wav; do n="${f##*/}"; n="${n%.wav}"; [[ $n =~ ^(.*)_[0-9]+$ ]] && n="${BASH_REMATCH[1]}"
    { [ -e "assets/sfx_bought/$n.wav" ] || [ -e "assets/sfx_bought/${n}_1.wav" ]; } && ! grep -qx "${f##*/}" <<< "$named" || continue
    skip+=(--exclude "/$f" --exclude "/$f.import"); left=$((left + 1)); done
  echo "$left of our own sound takes left out: bought recordings play in their place"
fi
rsync -a --delete --delete-excluded --filter 'P .godot' --filter 'P .build_copy' "${skip[@]}" ./ "$work/game/"
cd "$work/game"
stamp="$(cat tools/pack_prep.py tools/pack_textures.gd | sha256sum | cut -c1-16)-${PLAIN:-0}" # the importer does not notice when only its script changes
[ "$(cat ../stamp 2>/dev/null)" = "$stamp" ] || rm -rf .godot
[ "${PLAIN:-0}" = 1 ] || python3 tools/pack_prep.py .
for try in 1 2 3; do # the first import of an empty copy can end in a crash after its work is done; the next one finishes it
  began=$SECONDS; rc=0; godot --headless --path . --import > "../import$try.log" 2>&1 || rc=$?
  echo "import $try: exit $rc, $((SECONDS - began)) s"; [ $rc = 0 ] && [ $try -gt 1 ] && break; done
echo "$stamp" > ../stamp
[ $rc = 0 ] || die "the import never finished: $work/import3.log"
if grep -E 'Parse Error|SCRIPT ERROR|Failed loading resource|Error importing' "../import$try.log" | sort -u | head -8 | grep .; then die "the project does not import cleanly: $work/import$try.log"; fi

fail=0; made=() # only what this run made goes into the checksum file: older packages may be from another commit
for w in "${want[@]}"; do say "$w"
  case $w in
    linux) preset=Linux; bin=NeonGrind.x86_64; pack=NeonGrind-linux.tar.xz ;;
    windows) preset=Windows; bin=NeonGrind.exe; pack=NeonGrind-windows.zip ;;
    macos) preset=macOS; bin=NeonGrind-macos.zip; pack=$bin
      # A universal Mac build carries every texture twice, for desktop and for phone chips. Every Mac reads the desktop kind
      # (path.s3tc is listed first), so the second set goes in empty.
      find .godot/imported \( -name '*.etc2.*' -o -name '*.astc.*' \) -size +1c -exec sh -c 'for f; do printf x > "$f"; done' _ {} + ;;
  esac
  rm -rf "../out/$w"; mkdir -p "../out/$w"
  if [ $w = macos ] && [ -n "${MAC_ON:-}" ]; then tools/build_mac.sh "$MAC_ON" . "../out/$w/$bin" "$templates" || die "no Mac package from $MAC_ON"; rm -f "../export-$w.log"; mv "../out/$w/$bin.log" "../export-$w.log"
  elif [ $w = macos ] || ! export_baked "$preset" "../out/$w/$bin" "../export-$w.log"; then
    [ $w = macos ] || { [ "${BAKE:-}" != 1 ] || die "the shaders could not be baked: $work/export-$w.log"; echo "  shaders not baked: the first launch takes longer"; rm -f "../out/$w/$bin"; }
    godot --headless --path . --export-release "$preset" "../out/$w/$bin" > "../export-$w.log" 2>&1 || true; fi
  [ -s "../out/$w/$bin" ] || { tail -5 "../export-$w.log"; die "no $w build: $work/export-$w.log"; }
  grep -E '^ERROR|Parse Error|SCRIPT ERROR' "../export-$w.log" | sort -u | head -5 || true
  python3 tools/pck.py check "../out/$w/$bin" "$version" $licensed || fail=1
  extra="$(find "../out/$w" -type f ! -name "$bin" -printf '%P ')"; [ -z "$extra" ] || { echo "  BAD loose files next to the game: $extra"; fail=1; }
  [ $licensed = 1 ] || pack="${pack/./-public.}"
  rm -f "$dist/$pack"; made+=("$pack")
  case $w in linux) tar -C "../out/$w" --owner=0 --group=0 -cf - "$bin" | xz -T0 -6 > "$dist/$pack" ;; windows) (cd "../out/$w" && zip -q -9 "$dist/$pack" "$bin") ;; macos) cp "../out/$w/$bin" "$dist/$pack" ;; esac
done
[ $fail = 0 ] || die "a package failed its check, see BAD above"

cd "$dist"; rm -f SHA256SUMS.txt
sha256sum "${made[@]}" > SHA256SUMS.txt
say "Ready in $dist ($version, $commit)"; ls -l "${made[@]}" | awk '{printf "%7.1f MB  %s\n", $5 / 1e6, $NF}'; cat SHA256SUMS.txt
echo; echo "Next: tools/smoke.sh $dist/<package> [runs]"
