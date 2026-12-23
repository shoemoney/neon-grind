#!/usr/bin/env python3
"""assemble.py [OUTDIR] [FILM.mp4]   Cuts shots, voice, music, captions and chapter titles into the finished film.

Reads OUTDIR/timing.json, OUTDIR/voice/*.wav (narrate.py) and OUTDIR/shots/*.mp4 (film.sh). Writes the film,
FILM.srt, FILM.chapters.txt (times for a video page) and FILM.report.json. A shot that is missing or too short
is held on its last frame and named in the report, so a rough cut always comes out.
Env: FONTS = folder with the game's fonts (default assets/fonts), MBIT = megabits a second of picture (default 11), PRESET (default medium).
"""
import json, os, re, subprocess, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = Path(sys.argv[1] if len(sys.argv) > 1 else os.environ.get("WALK_OUT", "build/walkthrough")).resolve()
FILM = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else OUT / "walkthrough.mp4"
FONTS = os.environ.get("FONTS", str(HERE.parents[1] / "assets/fonts"))
TITLE = 2.3                            # seconds a chapter title stays, over the running picture
MUSIC, MUSIC_UNDER = -21.0, 5.0        # loudness of the music, and how far it steps back for the voice
TRACKS = HERE.parents[1] / "assets/music"
FPS = 60
GAME_UNDER, GAME_ALONE = -13.0, -3.0   # dB of the game under the voice, and without it
WIDE = 46                              # letters to a caption row
MENUS = {"rebind", "map", "shop", "style"}  # their page title stands top left: captions go beside it, in short rows
WIDE_MENU = 40                         # and only one, or they lie on the tabs
MBIT = 11.0                            # of picture: about 400 MB for five minutes
KEYS = r"\b(W, A, S, D|Space|Control|Shift|J|K|L|E|F|Q|Tab|Enter|B|A(?=\.))\b"


def run(*cmd):
    r = subprocess.run(["nice", *(str(c) for c in cmd)], capture_output=True, text=True)
    if r.returncode:
        sys.exit(f"failed: {' '.join(map(str, cmd))[:400]}\n{r.stderr[-2500:]}")
    return r


def seconds(p):
    r = run("ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", p)
    return float(r.stdout or 0)


def stamp(t, comma=","):
    ms = round(t * 1000)
    return f"{ms // 3600000:02}:{ms // 60000 % 60:02}:{ms // 1000 % 60:02}{comma}{ms % 1000:03}"


def rows(text, wide=WIDE):
    """At most two rows, broken as evenly as the words allow."""
    if len(text) <= wide:
        return [text]
    words = re.findall(r"W, A, S, D,?|\S+", text) # keys that belong together stay in one row
    best = min(range(1, len(words)), key=lambda i: max(len(" ".join(words[:i])), len(" ".join(words[i:]))))
    return [" ".join(words[:best]), " ".join(words[best:])]


def pages(text, start, said, wide=WIDE, high=2):
    """Caption pages of what is said over one shot: whole phrases, at most `high` rows each, timed by their share of the letters."""
    parts = [p.strip() for p in re.split(r"(?<=[.?!,:])\s+", text) if p.strip()]
    out = []
    for p in parts:
        joined = f"{out[-1]} {p}" if out else p
        if out and len(joined) <= wide * (1.75 if high > 1 else 1.0) and not (out[-1][-1] in ".?!" and len(out[-1]) > wide * 0.8):
            out[-1] = joined
        else:
            out.append(p)
    flat = []
    for p in out:
        while len(p) > wide * high:
            cut = p.rfind(" ", 0, wide * high)
            flat.append(p[:cut]); p = p[cut + 1:]
        flat.append(p)
    weight = [len(re.sub(r"\W", "", p)) + 3 for p in flat]
    t, done = start, []
    for p, w in zip(flat, weight):
        d = said * w / sum(weight)
        done.append((t, t + d, p)); t += d
    return done


def title(t, number, name, sub):
    """Left of the picture, above the small map: number in a diamond, name, a line in small. Slides in, fades out."""
    say = lambda style, layer, x, y, text, off=0: f"Dialogue: {layer},{stamp(t + off, '.')[1:-1]},{stamp(t + TITLE, '.')[1:-1]},{style},,0,0,0,,{{\\fad(120,260)\\move({x - 90},{y},{x},{y},0,160)}}{text}\n"
    wide = max(len(name) * 29, len(sub) * 18) + 220
    plate = f"{{\\p1}}m 0 0 l {wide} 0 l {wide - 34} 150 l 0 150{{\\p0}}"
    gem = "{\\p1}m 50 0 l 100 50 l 50 100 l 0 50{\\p0}"
    return say("Plate", 1, 60, 250, plate) + say("Gem", 2, 84, 275, gem) + say("Number", 3, 134, 299, str(number)) + say("Title", 3, 214, 262, name) + say("Sub", 3, 216, 340, sub, 0.12)


def ass(caps, boss, titles):
    head = f"""[Script Info]
ScriptType: v4.00+
PlayResX: 1920
PlayResY: 1080
WrapStyle: 2
ScaledBorderAndShadow: yes

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Say,Chakra Petch,60,&H00FFF9F4,&H00FFF9F4,&H1E0E0805,&H1E0E0805,-1,0,0,0,100,100,0,0,3,12,0,8,60,60,30,1
Style: Menu,Chakra Petch,46,&H00FFF9F4,&H00FFF9F4,&H1E0E0805,&H1E0E0805,-1,0,0,0,100,100,0,0,3,10,0,8,640,300,22,1
Style: Plate,Chakra Petch,20,&H30140A06,&H00FFFFFF,&H00FFB519,&H00000000,0,0,0,0,100,100,0,0,1,3,0,7,0,0,0,1
Style: Gem,Chakra Petch,20,&H00FFB519,&H00FFFFFF,&H00FFF9F4,&H00000000,0,0,0,0,100,100,0,0,1,3,0,7,0,0,0,1
Style: Number,Chakra Petch,54,&H00FFF9F4,&H00FFFFFF,&H00000000,&H00000000,-1,0,0,0,100,100,0,0,1,0,0,8,0,0,0,1
Style: Title,Black Ops One,66,&H00FFF9F4,&H00FFFFFF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,0,0,7,0,0,0,1
Style: Sub,Chakra Petch,40,&H00FFD9A0,&H00FFFFFF,&H00000000,&H00000000,-1,0,0,0,100,100,0,0,1,0,0,7,0,0,0,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
"""
    f = lambda t: stamp(t, ".")[1:-1]
    body = "".join(title(*x) for x in titles)
    for a, b, text, menu in caps:
        low = any(x <= a < y for x, y in boss)
        text = r"\N".join(re.sub(KEYS, r"{\\c&HFFB519&}\1{\\c&HFFF9F4&}", r) for r in rows(text, WIDE_MENU if menu else WIDE))
        body += f"Dialogue: 0,{f(a)},{f(b)},{'Menu' if menu else 'Say'},,0,0,{116 if low else 0},,{{\\fad(70,50)}}{text}\n"
    return head + body


def music(parts, total):
    """One bed under the whole film: a stretch of the game's own music for every chapter, on its three layers, faded into the next."""
    inputs, graph, names = [], "", []
    for i, (track, start, at, end) in enumerate(parts):
        files = [TRACKS / f"{track}.ogg"] if (TRACKS / f"{track}.ogg").exists() else sorted(TRACKS.glob(f"{track}_*.ogg"))
        first = len(inputs) // 6
        for f in files:
            inputs += ["-stream_loop", "-1", "-ss", start, "-i", f]
        lead = 0.0 if i == 0 else 0.5
        long = end - at + lead + (0.5 if i < len(parts) - 1 else 0.0)
        graph += "".join(f"[{first + k}:a]" for k in range(len(files))) + f"amix=inputs={len(files)}:normalize=0,atrim=0:{long:.3f},asetpts=PTS-STARTPTS,aresample=48000,"
        graph += f"afade=t=in:d={max(lead * 2, 0.02)},afade=t=out:st={long - (1.0 if i < len(parts) - 1 else 2.0):.3f}:d={1.0 if i < len(parts) - 1 else 2.0},adelay={round((at - lead) * 1000)}:all=1[m{i}];"
        names.append(f"[m{i}]")
    graph += "".join(names) + f"amix=inputs={len(names)}:normalize=0:duration=longest,loudnorm=I={MUSIC}:TP=-3:LRA=7,aresample=48000,aformat=channel_layouts=stereo,apad,atrim=0:{total:.3f}[m]"
    run("ffmpeg", "-y", "-loglevel", "error", *inputs, "-filter_complex", graph, "-map", "[m]", OUT / "music.wav")


def main():
    script = json.loads((HERE / "script.json").read_text())
    timing = json.loads((OUT / "timing.json").read_text())
    parts = OUT / "parts"; parts.mkdir(exist_ok=True)
    order, voice, caps, heard, marks, boss, titles, beds, trouble = [], [], [], [], [], [], [], [], []
    t = 0.0
    for c in script["chapters"]:
        name = c.get("name", c["title"].capitalize().replace("voss", "Voss"))
        if name:
            marks.append((t, name))
        begin = t
        if c["title"]:
            titles.append((t + 0.1, len(titles) + 1, c["title"], c["sub"]))
        for l in c["lines"]:
            m = timing[l["id"]]
            if l["text"]:
                voice.append((t + m["lead"], OUT / "voice" / f"{l['id']}.wav"))
            at, spoken = t, (t + m["lead"], t + m["lead"] + m["said"])
            for words, (s, d) in zip(l["text"].split("|") if l["text"] else [], m["shots"].items()):
                a, b = max(at, spoken[0]), min(at + d, spoken[1])
                menu = s in MENUS
                caps += [(*p, menu) for p in pages(words.strip(), a, b - a, *((WIDE_MENU, 1) if menu else (WIDE, 2)))]
                at += d
            if l.get("heard"):
                heard.append((spoken[1] + 0.2, t + m["length"] - 0.05, l["heard"], False))
            for s, d in m["shots"].items():
                order.append((s, d))
            t += m["length"]
        if c["id"] == "voss":
            boss.append((begin, t))
        track, start = c["music"] or (None, 0)
        if not track:
            pass # the shot brings its own
        elif start is None: # the track of the chapter before runs on
            beds[-1][3] = t
        else:
            beds.append([track, start, begin, t])
    total = t
    # every shot to the same shape and an exact number of frames, so nothing drifts over five minutes
    clock, frames = 0.0, 0
    for i, (s, d) in enumerate(order):
        clock += d
        n = round(clock * FPS) - frames; frames += n
        src, dst = OUT / "shots" / f"{s}.mp4", parts / f"{i:03}_{s}.mov"
        have = seconds(src) if src.exists() else 0.0
        if have <= 0.0:
            trouble.append(f"{s}: not filmed"); dst.with_suffix(".key").unlink(missing_ok=True)
            run("ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i", f"color=0x070814:s=1920x1080:r={FPS}", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo",
                "-frames:v", n, "-t", n / FPS, "-c:v", "libx264", "-crf", 10, "-preset", "ultrafast", "-pix_fmt", "yuv420p", "-c:a", "pcm_s16le", dst)
            continue
        if have < n / FPS - 0.05:
            trouble.append(f"{s}: {n / FPS - have:.1f} s short, last frame held")
        long = n / FPS
        done, key = dst.with_suffix(".key"), f"{src.stat().st_mtime_ns} {src.stat().st_size} {n}"
        if dst.exists() and done.exists() and done.read_text() == key:
            continue # same take, same length: already cut
        done.unlink(missing_ok=True)
        run("ffmpeg", "-y", "-loglevel", "error", "-i", src,
            "-vf", f"fps={FPS},scale=1920:1080:flags=lanczos,tpad=stop_mode=clone:stop_duration=30,setsar=1",
            "-af", f"aresample=48000,aformat=channel_layouts=stereo,apad,atrim=0:{long:.5f},afade=t=in:d=0.02,afade=t=out:st={max(0.0, long - 0.04):.5f}:d=0.04",
            "-frames:v", n, "-t", f"{long:.5f}", "-c:v", "libx264", "-crf", 10, "-preset", "ultrafast", "-pix_fmt", "yuv420p", "-c:a", "pcm_s16le", dst)
        done.write_text(key)
    (OUT / "list.txt").write_text("".join(f"file '{parts / f'{i:03}_{s}.mov'}'\n" for i, (s, _) in enumerate(order)))
    run("ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", 0, "-i", OUT / "list.txt", "-c", "copy", OUT / "picture.mov")
    # the voice on its own track, then the game steps back whenever it speaks
    inputs, graph = [], ""
    for i, (at, wav) in enumerate(voice):
        inputs += ["-i", wav]
        graph += f"[{i}:a]adelay={round(at * 1000)}:all=1[v{i}];"
    graph += "".join(f"[v{i}]" for i in range(len(voice))) + f"amix=inputs={len(voice)}:normalize=0:duration=longest,apad,atrim=0:{total:.3f}[v]"
    run("ffmpeg", "-y", "-loglevel", "error", *inputs, "-filter_complex", graph, "-map", "[v]", "-ar", 48000, OUT / "voice.wav")
    music(beds, total)
    cap = OUT / "captions.ass"; cap.write_text(ass(caps, boss, titles))
    FILM.with_suffix(".srt").write_text("".join(f"{i}\n{stamp(a)} --> {stamp(b)}\n" + "\n".join(rows(x)) + "\n\n" for i, (a, b, x, _) in enumerate(sorted(caps + heard), 1)))
    FILM.with_suffix(".chapters.txt").write_text("".join(f"{int(a) // 60}:{int(a) % 60:02} {n}\n" for a, n in marks))
    esc = lambda p: str(p).replace("\\", "/").replace(":", r"\:").replace("'", r"\'")
    drop = GAME_ALONE - GAME_UNDER
    speak = "+".join(f"between(t,{at - 0.12:.2f},{at + seconds(w) + 0.15:.2f})" for at, w in voice)
    mix = (f"[1:a]aformat=channel_layouts=stereo,asplit=2[say][key];"
           f"[0:a]volume={GAME_ALONE}dB,volume='if({speak},{10 ** (-(drop - 6) / 20):.4f},1)':eval=frame[g0];"
           f"[2:a]volume='if({speak},{10 ** (-MUSIC_UNDER / 20):.4f},1)':eval=frame[m];"
           f"[g0][m]amix=inputs=2:normalize=0:duration=first[bed];"
           f"[bed][key]sidechaincompress=threshold=0.02:ratio=3:attack=15:release=350[g];"
           f"[g][say]amix=inputs=2:normalize=0:duration=first,loudnorm=I=-16:TP=-1.5:LRA=11,aresample=48000[a];"
           # the game films in JPEG colours, full range; players expect those of television
           f"[0:v]scale=in_color_matrix=bt601:in_range=full:out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p,setparams=range=tv:colorspace=bt709:color_primaries=bt709:color_trc=bt709,subtitles='{esc(cap)}':fontsdir='{esc(FONTS)}'[v]")
    rate = float(os.environ.get("MBIT", MBIT))
    # in two passes: the menus need next to nothing, the rain and the sparks get what is left
    video = ["-c:v", "libx264", "-preset", os.environ.get("PRESET", "medium"), "-b:v", f"{rate}M", "-maxrate", f"{rate * 3}M", "-bufsize", f"{rate * 4}M", "-g", 2 * FPS, "-pix_fmt", "yuv420p", "-color_range", "tv", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-passlogfile", OUT / "pass"]
    burn = mix[mix.index("[0:v]"):]
    run("ffmpeg", "-y", "-loglevel", "error", "-i", OUT / "picture.mov", "-filter_complex", burn, "-map", "[v]", *video, "-pass", 1, "-t", f"{total:.3f}", "-f", "null", "-")
    run("ffmpeg", "-y", "-loglevel", "error", "-i", OUT / "picture.mov", "-i", OUT / "voice.wav", "-i", OUT / "music.wav", "-filter_complex", mix, "-map", "[v]", "-map", "[a]",
        *video, "-pass", 2, "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", "-t", f"{total:.3f}", FILM)
    for left in OUT.glob("pass-0.log*"):
        left.unlink()
    (OUT / "picture.mov").unlink() # several GB, and quick to make again
    length = seconds(FILM)
    report = {"film": FILM.name, "seconds": round(length, 2), "planned": round(total, 2), "shots": len(order), "captions": len(caps), "trouble": trouble}
    FILM.with_suffix(".report.json").write_text(json.dumps(report, indent=1))
    print(json.dumps(report, indent=1))


main()
