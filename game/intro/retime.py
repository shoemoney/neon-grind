#!/usr/bin/env python3
"""Puts new recordings of the opening film's lines in, and moves the film to fit them.

    python3 intro/retime.py FOLDER            FOLDER holds intro_1 .. intro_7 as wav, mp3, m4a, ogg or flac; what is
                                              missing stays as it is
    python3 intro/retime.py FOLDER --dry      only says what would move
    python3 intro/retime.py --undo            puts back what the last run replaced

There are four cuts of the film, "skate", "flare", "director" and "story", with their own timing files and scores. All are
fitted to the new lines, so the game may play any of them. The cut "skate" has no intro_4 and intro_5, "flare" no intro_5.

It cuts the silence off both ends, brings every line to the same loudness, finds the pauses inside, and writes
intro/timing.gd, timing_skate.gd and timing_flare.gd: from there come the cuts, the captions and what waits for a line. The jaw follows the sound itself.
Then the score is rebuilt to the new cuts from its stems, and Godot imports the clips. Say once where the stems are, with
--stems DIR or NG_SCORE_STEMS=DIR; this machine remembers it.
Needs ffmpeg; the score needs what tools/make_intro_score.py needs.
"""
import argparse, math, os, re, shutil, subprocess, sys
from pathlib import Path

GAME = Path(__file__).resolve().parent.parent
VO = GAME / "assets/vo"
CUTS = {"story": (GAME / "intro/timing.gd", GAME / "assets/music/intro.ogg"), "skate": (GAME / "intro/timing_skate.gd", GAME / "assets/music/intro_skate.ogg"),
        "flare": (GAME / "intro/timing_flare.gd", GAME / "assets/music/intro_flare.ogg"),
        "director": (GAME / "intro/timing_director.gd", GAME / "assets/music/intro_director.ogg")}
KEEP = Path.home() / ".cache/neon-grind-retime"
BEAT = 2 / 3
CARD = 6 # beats of the company card
LUFS = -17.5
# where each part of a caption starts, as a share of the spoken text: a guess, moved to the nearest pause
PARTS = {1: [.83], 2: [.45, .73], 3: [.62], 4: [], 5: [.44], 6: [], 7: [], 8: [.37], 9: [.42]}
NAMES = {8: "yard_hey", 9: "yard_block"} # his two shouts from the yard: read where they are, never replaced here
WORDS = {1: "It only rains at night now. / It's always night.", 2: "streets. / Then the sky. / Then the jaw.", 5: "good plan. / This is the other one."}


def run(*a, data=None):
    p = subprocess.run([str(x) for x in a], input=data, capture_output=True)
    if p.returncode:
        sys.exit("failed: %s\n%s" % (" ".join(map(str, a)), p.stderr.decode()[-800:]))
    return p.stdout.decode() + p.stderr.decode()


def length(f):
    return float(run("ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", f).strip())


def quiet(f, floor, least):
    out = run("ffmpeg", "-hide_banner", "-i", f, "-af", f"silencedetect=n={floor}dB:d={least}", "-f", "null", "-")
    a = [float(x) for x in re.findall(r"silence_start: (-?[\d.]+)", out)]
    b = [float(x) for x in re.findall(r"silence_end: ([\d.]+)", out)]
    return list(zip(a, b + [length(f)] * (len(a) - len(b))))


def clean(src, dst):
    """Voice only, at one loudness, no dead air at either end."""
    level = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", run("ffmpeg", "-hide_banner", "-i", src, "-af", "highpass=f=70,ebur128", "-f", "null", "-"))[-1])
    cut = "silenceremove=start_periods=1:start_threshold=-42dB:start_silence=0.03"
    run("ffmpeg", "-y", "-v", "error", "-i", src, "-af", f"highpass=f=70,volume={LUFS - level:.2f}dB,{cut},areverse,{cut.replace('0.03', '0.10')},areverse,alimiter=limit=0.89:level=0",
        "-ac", 1, "-ar", 44100, "-c:a", "libmp3lame", "-b:a", "128k", "-map_metadata", "-1", dst)


def measure(n, f):
    """[length, where the voice ends, when each part starts]"""
    long, still = length(f), quiet(f, -38, .11)
    end = still[-1][0] if still and still[-1][1] >= long - .03 else long
    inner = [b for a, b in still if a > .15 and b < end - .1]
    parts, last = [], 0.0
    for share in PARTS[n]:
        guess = share * end
        near = [b for b in inner if abs(b - guess) < .2 * end and b > last + .3]
        # a caption a blink early reads better than one late
        last = (min(near, key=lambda b: abs(b - guess)) - .02) if near else guess
        parts.append(round(last, 2))
    return round(long, 2), end, parts


def beats(sec, least, most, what):
    n = max(least, math.ceil(sec / BEAT - .05))
    if n > most:
        sys.exit(f"{what}: the lines there need {sec:.2f} s, and the picture can hold {most * BEAT:.2f} s. A quicker take, please. Nothing was changed.")
    return n


def plan(m):
    """The film follows him: every section is as many whole beats as its lines need."""
    t, s = {}, {}
    long, end, parts = (lambda n: m[n][0]), (lambda n: m[n][1]), (lambda n: m[n][2])
    t["CITY"] = CARD
    t["THRONE"] = t["CITY"] + beats(.47 + end(1) + .1, 8, 12, "The city")
    s[1] = t["CITY"] * BEAT + .47
    # the cut to the jaw falls on the word: a third of a second into "Then the jaw."
    word = parts(2)[1] + .3
    t["JAW"] = t["THRONE"] + beats(.3 + word, 6, 9, "Voss on his throne")
    s[2] = t["JAW"] * BEAT - word
    t["GANG"] = t["JAW"] + 2
    s[3] = max(t["GANG"] * BEAT + .3, s[2] + long(2) + .15)
    t["BRUTE"] = t["GANG"] + beats(s[3] - t["GANG"] * BEAT + end(3) - .1, 6, 9, "The gang")
    t["EDGE"] = t["BRUTE"] + 2
    s[4] = max(t["EDGE"] * BEAT + .2, s[3] + long(3) + .15)
    t["ABOVE"] = t["EDGE"] + 4
    # and the drop comes on the heels of "the other one"
    t["DROP"] = t["ABOVE"] + beats(s[4] + long(4) + .1 + end(5) + .07 - t["ABOVE"] * BEAT, 4, 9, "The edge")
    s[5] = t["DROP"] * BEAT - .07 - end(5)
    t["LAP"] = t["DROP"] + 17
    s[6] = t["LAP"] * BEAT + 1.333
    t["AWAY"] = t["LAP"] + beats(1.333 + end(6), 5, 8, "Voss's line")
    s[7] = t["AWAY"] * BEAT + .15
    if .15 + long(7) > 4 * BEAT:
        sys.exit(f"The last line is {long(7):.2f} s, and the title comes at {4 * BEAT - .15:.2f} s. A quicker take, please. Nothing was changed.")
    t["TITLE"] = t["AWAY"] + (3 if .15 + end(7) <= 3 * BEAT + .06 else 4)
    t["FIN"] = t["AWAY"] + 6
    return t, s


def plan_skate(m, card=4, ride=8, ramp=10, breath=.1, flare=False):
    """The short one: three lines over pictures that move, two that are played. Beats of the card, the least of the ride through
    the city, and of the ramp; the seconds of quiet after "the jaw"; `flare`: a light goes on before "and my parking space", and he says
    intro_4 at the edge."""
    t, s = {"RUN": card}, {}
    long, end, parts = (lambda n: m[n][0]), (lambda n: m[n][1]), (lambda n: m[n][2])
    s[1] = card * BEAT + .13
    word = parts(2)[1] + .3
    # he may start on Voss while he is still riding: the throne has 4 beats, the jaw comes on the word
    n = beats(s[1] + end(1) + .1 + word - (card + 4) * BEAT, ride, 14, "The ride through the city")
    more = min(2, n - ride) # the first two beats he needs more go to the shot of Voss
    t["THRONE"] = card + n - more
    t["JAW"] = t["THRONE"] + 4 + more
    s[2] = t["JAW"] * BEAT - word
    t["GANG"] = t["JAW"] + 2
    s[3] = max(t["GANG"] * BEAT + (.02 if flare else .12), s[2] + end(2) + breath)
    if flare:
        t["LIT"] = math.floor((s[3] + parts(3)[0] - .05) / BEAT * 2) / 2
    t["EDGE"] = t["GANG"] + beats(s[3] - t["GANG"] * BEAT + end(3) - .1, 6, 9, "The Razorbacks")
    t["DROP"] = t["EDGE"] + 2
    if flare:
        s[4] = t["EDGE"] * BEAT + .2
        t["DROP"] = t["EDGE"] + beats(.2 + end(4) + .3, 3, 4, "The edge")
    t["LAP"] = t["DROP"] + ramp
    s[6] = t["LAP"] * BEAT + 1.333
    t["AWAY"] = t["LAP"] + beats(1.333 + end(6), 5, 8, "Voss's line")
    s[7] = t["AWAY"] * BEAT + .15
    if .15 + end(7) > 4 * BEAT:
        sys.exit(f"The last line is {end(7):.2f} s, and the title comes at {4 * BEAT - .15:.2f} s. A quicker take, please. Nothing was changed.")
    t["TITLE"] = t["AWAY"] + (3 if flare and .15 + end(7) <= 3 * BEAT - .15 else 4)
    t["FIN"] = t["TITLE"] + 3
    return t, s


def plan_director(m):
    """The long dark one: the logo, a cold open cut dead, then four lines back to back and the hunt."""
    t, s = {}, {}
    end, parts = (lambda n: m[n][1]), (lambda n: m[n][2])
    t.update(COLD=11, BLOWN=13, BLACK=15.5, RAIN=17, PALM=20, EYES=21.5)
    half = lambda sec: math.floor(sec / BEAT * 2 + .5) / 2
    s[1] = t["RAIN"] * BEAT + .35
    t["OUT"] = half(s[1] + parts(1)[0] - .3)
    word = parts(2)[1] + .3
    t["JAW"] = math.ceil((s[1] + end(1) + .3 + word) / BEAT * 2) / 2
    s[2] = t["JAW"] * BEAT - word
    t["STREET"] = half(s[2] + .15)
    t["LID"] = math.floor((s[2] + parts(2)[0]) / BEAT * 2) / 2
    t["FOG"] = t["JAW"] + 2
    s[3] = max(t["FOG"] * BEAT - .15, s[2] + end(2) + .3)
    t["LAMPS"] = math.floor((s[3] + parts(3)[0] - .1) / BEAT * 2) / 2
    t["STILL"] = math.ceil((s[3] + end(3) + .1) / BEAT * 2) / 2
    s[4] = t["STILL"] * BEAT + .25
    t["CLACK"] = t["STILL"] + max(2.5, math.ceil((.25 + end(4) + .05) / BEAT * 2) / 2)
    t["LOOSE"] = t["CLACK"] + 2.5
    if t["LOOSE"] - t["RAIN"] > 32:
        sys.exit("The lines before the hunt are too long for the director's cut: he has to skate within 21 seconds of the drop.")
    t["HUNT"] = t["LOOSE"] + 4
    s[8] = (t["HUNT"] + 1) * BEAT
    t["GRIND"] = t["HUNT"] + 11
    t["PARRY"] = t["GRIND"] + 4
    t["LEAP"] = t["PARRY"] + 3.5
    t["ANSWER"] = t["PARRY"] + 8
    t["BLAZE"] = t["ANSWER"] + 4
    s[9] = (t["BLAZE"] + .25) * BEAT
    t["JAM"] = t["BLAZE"] + 2
    t["BOOM"] = t["BLAZE"] + beats(.25 * BEAT + end(9) + .3, 6, 7, "Behind him")
    t["FRONT"] = t["BOOM"] - 2
    t["TOP"] = t["BOOM"] + 5
    s[5] = (t["TOP"] + .5) * BEAT
    t["OTHER"] = math.floor((s[5] + parts(5)[0]) / BEAT * 2) / 2
    t["PLUNGE"] = t["TOP"] + beats(.5 * BEAT + end(5) + .5, 5, 8, "The ramp")
    t["HANG"] = t["PLUNGE"] + 3
    t["TURNS"] = t["HANG"] + 2.5
    t["KNOWS"] = t["TURNS"] + 2.5
    t["IMPACT"] = t["KNOWS"] + 2.5
    t["CRUSH"] = t["IMPACT"] + 1
    t["DARK"] = t["CRUSH"] + 3
    t["TITLE"] = t["DARK"] + 1.5
    s[7] = (t["TITLE"] + 1.5) * BEAT
    t["FIN"] = t["TITLE"] + beats(1.5 * BEAT + end(7) + .5, 5, 7, "The last line")
    return t, dict(sorted(s.items(), key=lambda x: x[1]))


def write(TIMING, t, s, m):
    m = {n: m[n] for n in sorted(s, key=s.get)}
    head = re.split(r"^const ", TIMING.read_text(), flags=re.M)[0]
    out = head + "".join(f"const {k} := {float(t[k])}\n" for k in t)
    out += "## Line -> [start in seconds, length of the recording, when each part of the caption after the first is said].\nconst SAID := {\n"
    out += "".join(f'\t"{NAMES.get(n, f'intro_{n}')}": [{s[n]:.3f}, {m[n][0]}, {m[n][2]}],\n' for n in m) + "}\n"
    out += "const SPANS := [" + ", ".join(f"[{s[n]:.2f}, {s[n] + m[n][1]:.2f}]" for n in m) + "]\n"
    TIMING.write_text(out)


def stems(a):
    """Where the parts of the score are, or None."""
    note = KEEP / "stems"
    said = a.stems or os.environ.get("NG_SCORE_STEMS") or (note.read_text().strip() if note.exists() else "")
    if not said or not Path(said).is_dir():
        return None
    KEEP.mkdir(parents=True, exist_ok=True); note.write_text(str(Path(said).resolve()))
    return Path(said)


def finish(a, parts, moved=()):
    for cut in moved if parts else ():
        print(f"score of the cut {cut}: building it to the new cuts")
        print(run(sys.executable, GAME / "tools/make_intro_score.py", parts, "--cut", cut))
    if shutil.which("godot") and not a.no_import:
        subprocess.run(["godot", "--headless", "--path", str(GAME), "--import"], capture_output=True)
        print("imported")
    else:
        print("Not imported: open the project once, or run godot --headless --path game --import")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("folder", nargs="?", type=Path); p.add_argument("--dry", action="store_true"); p.add_argument("--undo", action="store_true")
    p.add_argument("--stems"); p.add_argument("--no-score", action="store_true"); p.add_argument("--no-import", action="store_true")
    a = p.parse_args()
    if a.undo:
        if not (KEEP / "timing.gd").exists():
            sys.exit("Nothing to undo.")
        for f in KEEP.glob("*.mp3"): shutil.copy(f, VO / f.name)
        for f in [f for pair in CUTS.values() for f in pair if (KEEP / f.name).exists()]: shutil.copy(KEEP / f.name, f)
        print("The lines, the cuts and the scores are as they were."); return finish(a, None)
    work = Path(run("mktemp", "-d").strip()); m, new = {}, []
    for n in range(1, 8):
        found = [f for f in sorted(a.folder.glob(f"intro_{n}.*")) if f.suffix.lower() in (".wav", ".mp3", ".m4a", ".ogg", ".flac")] if a.folder else []
        if found:
            clean(found[0], work / f"intro_{n}.mp3"); new.append(n)
        m[n] = measure(n, work / f"intro_{n}.mp3" if found else VO / f"intro_{n}.mp3")
    for n, name in NAMES.items(): m[n] = measure(n, VO / f"{name}.mp3")
    if a.folder and not new:
        sys.exit(f"No intro_1 .. intro_7 in {a.folder}. Nothing was changed.")
    plans, moved = {"story": plan(m), "skate": plan_skate(m), "flare": plan_skate(m, 6, 9, 13, .5, True), "director": plan_director(m)}, []
    for cut, (t, s) in plans.items():
        print(f"The cut {cut}:")
        old = {k: float(v) for k, v in re.findall(r"^const (\w+) := ([\d.]+)$", CUTS[cut][0].read_text(), re.M)}
        for n in s:
            print(f"  {NAMES.get(n, f'intro_{n}'):10} {'NEW ' if n in new else 'kept'} {m[n][0]:.2f} s, starts {s[n]:6.2f}" + (f", parts at {m[n][2]}   {WORDS.get(n, '')}" if m[n][2] else ""))
        for k in t:
            print(f"  {k:7} beat {t[k]:4}  {t[k] * BEAT:6.2f} s" + (f"   was {old[k] * BEAT:.2f}" if k in old and old[k] != t[k] else ""))
        # the music makes room under his voice, so new words need a new mix even where no cut moves
        if new or any(old.get(k) != t[k] for k in t): moved.append(cut)
    if a.dry:
        shutil.rmtree(work); return print("Dry run: nothing was changed.")
    parts = stems(a) if moved and not a.no_score else None
    if moved and not parts and not a.no_score:
        shutil.rmtree(work)
        sys.exit("The scores have to be rebuilt, and I do not know where its stems are. Nothing was changed.\n"
                 "  1. (recommended) run this again with --stems DIR\n  2. set NG_SCORE_STEMS=DIR\n  3. --no-score: move the cuts and leave the old music, which will not fit")
    KEEP.mkdir(parents=True, exist_ok=True)
    for f in [*VO.glob("intro_?.mp3"), *(f for pair in CUTS.values() for f in pair if f.exists())]: shutil.copy(f, KEEP / f.name)
    for n in new: shutil.copy(work / f"intro_{n}.mp3", VO / f"intro_{n}.mp3")
    shutil.rmtree(work)
    for cut, (t, s) in plans.items(): write(CUTS[cut][0], t, s, m)
    finish(a, parts, moved)


if __name__ == "__main__":
    main()
