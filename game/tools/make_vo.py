#!/usr/bin/env python3
"""Voices of Neon Grind: ShoeMoney's lines and effort sounds, and the checks for every clip in assets/vo.

  make_vo.py lines ID... [--takes 6]     new takes of hero lines, into $NG_VO_WORK/lines
  make_vo.py cast ID... [--style TEXT]   new takes of the other characters, same folder (needs REPLICATE_API_TOKEN)
  make_vo.py keep ID FILE [--pause 0.2]  trim, close long pauses, match his tone, level and store one take as assets/vo/ID.mp3
  make_vo.py efforts [NAME...]           rebuild assets/vo/hero_*.wav from the recordings in EFFORTS
  make_vo.py check [ID...] [--csv FILE]  words, clipping and silence of every clip, or of some; exit 1 on a fault

Hero lines come from `audio_make --voice jeremy`, a clone of his own voice. It cannot grunt: it reads "oof" out loud.
So efforts are real people's recordings (Freesound, CC0) carried into his voice by Seed-VC on a local GPU.
Set by environment, nothing here knows a machine:
  NG_VO_WORK   scratch folder (default: a folder in the system temp dir)
  AUDIO_MAKE   the speech command (default: audio_make)
  SEED_VC      a checkout of github.com/Plachtaa/seed-vc        SEED_VC_PYTHON  its Python (default: this one)
  NG_VOICE_REF a clean 10 s recording of the hero's voice
  DEEP_FILTER  the DeepFilterNet command (default: deep-filter); takes the hiss of the clone away
Needs ffmpeg, numpy; `check` also needs faster-whisper. In every script the surname is written "Shoe Maker"."""
import argparse, concurrent.futures as cf, csv, difflib, json, os, re, subprocess, sys, tempfile, time, urllib.request, wave
from pathlib import Path
import numpy as np

GAME = Path(__file__).resolve().parent.parent
VO = GAME / "assets" / "vo"
WORK = Path(os.environ.get("NG_VO_WORK") or Path(tempfile.gettempdir()) / "ng_vo")
SR = 44100
HERO = "SHOEMONEY"
LINE_LUFS = -17.0

## Everyone else: voice of google/gemini-3.8-flash-tts and how they talk. The gang has three mouths.
CAST = {
    "DELLA": ("Gacrux", "A Texan woman in her late fifties, warm, dry and amused, a mechanic who has seen it all, talking to an old friend over a two-way radio. Southern drawl, unhurried, a smile in the voice."),
    "VOSS": ("Orus", "A rich Dallas crime boss with a gold jaw: deep, slow, silky, contemptuous, enjoying every word, menace under perfect manners."),
    "NOVA": ("Zephyr", "A city security system: a pleasant, even, helpful woman's voice that means none of it."),
    "RAZORBACK": ("Puck", "A rough street thug shouting across a yard."),
}

## name -> takes of (Freesound id, from s, to s)
EFFORTS = {
    "ollie": [("511023", 16.63, 17.0), ("524558", 25.77, 25.99), ("342229", 0.1, 0.45), ("718967", 5.64, 5.92), ("511023", 27.46, 27.73)],
    "pop_big": [("712116", 3.28, 3.83), ("719511", 5.72, 6.13), ("547126", 71.99, 72.45), ("719511", 9.29, 9.72), ("719511", 12.08, 12.4)],
    "land": [("609797", 0.89, 1.36), ("588557", 25.52, 26.05), ("502053", 2.76, 3.28), ("588557", 11.27, 11.69), ("481737", 5.68, 6.34)],
    "hurt": [("711858", 8.12, 8.57), ("502053", 7.98, 8.47), ("643670", 14.05, 14.46), ("588557", 6.53, 7.02), ("524558", 29.55, 29.79)],
    "bail": [("609797", 5.71, 6.27), ("610998", 1.07, 2.28), ("500802", 6.47, 7.36), ("610998", 4.84, 6.18), ("719511", 4.02, 5.01)],
    "punch": [("380471", 0.04, 0.27), ("719511", 19.5, 19.83), ("547126", 50.68, 50.91), ("547126", 66.14, 66.37), ("171659", 2.73, 2.97), ("511023", 11.46, 11.77)],
    "swing": [("643670", 3.16, 3.72), ("467132", 7.23, 7.89), ("719511", 2.32, 2.88), ("567989", 8.16, 8.67), ("416839", 0.04, 0.46)],
    "slam": [("500802", 13.25, 14.58), ("876075", 1.7, 2.42), ("876075", 0.52, 1.06), ("445687", 1.26, 2.06), ("264196", 16.88, 17.49)],
    "breath": [("317478", 2.47, 6.4), ("163383", 0.11, 4.22), ("320258", 9.26, 13.01), ("716947", 0.13, 4.71)],
    "win": [("468898", 0.08, 1.65), ("719476", 15.91, 16.87), ("801291", 0.0, 0.66), ("345087", 0.19, 0.69), ("719476", 4.42, 6.31)],
    "laugh": [("450528", 10.13, 11.54), ("450528", 7.5, 9.37), ("529818", 0.12, 2.56), ("611480", 6.6, 8.18), ("611480", 17.19, 19.5)],
}

## What each sound may be: shortest, longest second, loudest 50 ms in dBFS.
SHAPE = {"ollie": (0.12, 0.6, -17), "pop_big": (0.2, 1.1, -14), "land": (0.2, 1.1, -13), "hurt": (0.2, 1.1, -13), "bail": (0.35, 1.6, -12),
         "punch": (0.12, 0.7, -14), "swing": (0.2, 1.1, -12), "slam": (0.25, 1.8, -12), "breath": (1.0, 5.0, -20), "win": (0.4, 2.2, -12), "laugh": (0.7, 2.8, -15)}


def pcm(path, rate=SR):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(rate), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").copy()


def save_wav(path, x):
    with wave.open(str(path), "wb") as f:
        f.setnchannels(1), f.setsampwidth(2), f.setframerate(SR)
        f.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def levels(x, ms=10):
    h = SR * ms // 1000
    n = max(1, len(x) // h)
    x = np.pad(x, (0, max(0, h - len(x))))
    return 10 * np.log10(np.mean(x[: n * h].reshape(n, h) ** 2, 1) + 1e-10)


def trim(x, below, lead, tail, guide=None):
    """Cut dead air, keep a breath of room, and let both ends start and stop at nothing. `guide`: the same clip, cleaner, to find the ends on."""
    e = levels(x if guide is None else guide)
    on = np.nonzero(e > e.max() - below)[0]
    x = x[int(max(0, on[0] / 100 - lead) * SR): int(((on[-1] + 1) / 100 + tail) * SR)].copy()
    a, b = min(len(x), int(0.004 * SR)), min(len(x), int(tail * SR))
    x[:a] *= np.linspace(0, 1, a)
    x[-b:] *= np.linspace(1, 0, b) ** 2
    return x


def close_up(x, guide, longest, beat=0.0):
    """Shorten the pauses inside a line to `longest` seconds. `beat`: the last pause may stay this long, for the joke."""
    e, h = levels(guide), SR // 100
    still = np.append(e < e.max() - 34, False)
    gaps, start = [], None
    for i, s in enumerate(still):
        if s and start is None:
            start = i
        elif not s and start is not None:
            if start > 0 and i < len(e):
                gaps.append((start, i))
            start = None
    gaps = [g for g in gaps if g[1] - g[0] > longest * 100]
    out, at, soft = [], 0, int(0.008 * SR)
    for n, (a, b) in enumerate(gaps):
        room = int((max(beat, longest) if n == len(gaps) - 1 else longest) * SR)
        a, b = a * h, b * h
        if b - a <= room:
            continue
        left, right = x[at: a + room // 2].copy(), b - (room - room // 2)
        blend = np.linspace(0, 1, soft)
        left[-soft:] = left[-soft:] * (1 - blend) + x[right - soft: right] * blend
        out.append(left)
        at = right
    return np.concatenate([*out, x[at:]])


## How the hero sounds: share of each band in dB of the whole, the median of his 24 lines in the game. A real recording of him is within 3 dB.
TONE = {(100, 250): -5.2, (250, 500): -3.2, (500, 1000): -9.4, (1000, 2000): -16.4, (2000, 3000): -26.2, (3000, 4000): -26.6, (4000, 6000): -29.0, (6000, 9000): -33.2}
LIFT, CUT, NEAR = 5.0, 3.0, 1.5 ## most it adds, most it takes, and what it leaves alone, dB


def tone(x):
    """dB per band of TONE, over the parts where he speaks."""
    h, n = SR // 50, 2048
    e = levels(x, 20)
    y = x[: len(e) * h][np.repeat(e > e.max() - 25, h)[: len(x)]]
    y = np.pad(y, (0, max(0, n - len(y))))
    p = sum(np.abs(np.fft.rfft(y[a: a + n] * np.hanning(n))) ** 2 for a in range(0, len(y) - n + 1, n // 2))
    f = np.fft.rfftfreq(n, 1 / SR)
    band = np.array([p[(f >= a) & (f < b)].sum() for a, b in TONE])
    return 10 * np.log10(band / band.sum() + 1e-12)


def match(x):
    """Bring a take from another microphone or a duller reference to the sound of his other lines. Same length."""
    off = np.array(list(TONE.values())) - tone(x)
    gain = np.clip(np.sign(off) * np.maximum(np.abs(off) - NEAR, 0), -CUT, LIFT)
    gain[0] = min(gain[0], 0.0) # no rumble
    gain[-2:] = np.minimum(gain[-2:], (3.0, 1.0)) # no hiss
    mid = [np.sqrt(a * b) for a, b in TONE]
    n = 2 * len(x)
    f = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1.0)
    curve = np.interp(np.log(f), np.log([50, *mid, 14000]), [0.0, *gain, 0.0])
    return np.fft.irfft(np.fft.rfft(x, n) * 10 ** (curve / 20), n)[: len(x)], gain


def soft_top(x, top=0.84):
    """Round off peaks over `top` instead of cutting them."""
    knee, y = top * 0.7, np.abs(x)
    over = y > knee
    y[over] = knee + (top - knee) * np.tanh((y[over] - knee) / (top - knee))
    return np.sign(x) * y


def quiet(path, limit_db=100):
    """The clip without the hiss that the clone copies from its reference."""
    WORK.mkdir(parents=True, exist_ok=True)
    src = WORK / "df_in" / (Path(path).stem + ".wav")
    src.parent.mkdir(exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(path), "-ac", "1", "-ar", "48000", str(src)], check=True)
    subprocess.run([os.environ.get("DEEP_FILTER", "deep-filter"), "-D", "-a", str(limit_db), "-o", str(WORK / "df_out"), str(src)], check=True, capture_output=True)
    return WORK / "df_out" / src.name


def loudness(path):
    err = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(path), "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True).stderr
    return float(re.findall(r"I:\s+(-?[\d.]+) LUFS", err)[-1])


def script():
    return json.loads((GAME / "story" / "lines.json").read_text())


# ---- lines

def lines(ids, takes):
    said = {i: text for i, (who, text) in spoken().items() if who == HERO}
    out = WORK / "lines"
    out.mkdir(parents=True, exist_ok=True)

    def one(job):
        i, k = job
        text = re.sub(r"schoemaker", "Shoe Maker", said[i], flags=re.I)
        if k % 2: # the same words with more life in them
            text = text.replace(".", "!", 1)
        dst = out / f"{i}_{k}.mp3"
        if not dst.exists(): # never --tempo on this voice
            subprocess.run([os.environ.get("AUDIO_MAKE", "audio_make"), "--no-send", "--voice", "jeremy", "-t", str([0.8, 0.95, 1.1][k % 3]), "-o", str(dst), text],
                           check=True, capture_output=True)
        return dst
    with cf.ThreadPoolExecutor(2) as pool: # the voice server is shared
        for p in pool.map(one, [(i, k) for i in ids for k in range(takes)]):
            print(p)


def cast(ids, style, takes=4):
    known = spoken()
    out = WORK / "lines"
    out.mkdir(parents=True, exist_ok=True)

    def ask(url, body=None):
        head = {"Authorization": "Bearer " + os.environ["REPLICATE_API_TOKEN"], "Content-Type": "application/json", "User-Agent": "Mozilla/5.0"}
        return json.load(urllib.request.urlopen(urllib.request.Request(url, data=body and json.dumps(body).encode(), headers=head), timeout=120))

    def one(job):
        i, k = job
        who, text = known[i]
        voice, manner = CAST[who]
        more = ["", "", " Natural and conversational, never announcing.", " Bigger performance, one real pause where the joke or threat turns."][k % 4]
        r = ask("https://api.replicate.com/v1/models/google/gemini-3.8-flash-tts/predictions", {"input": {"text": text, "voice": voice, "style": f"{manner} {style}{more}"}})
        while r["status"] in ("starting", "processing"):
            time.sleep(2)
            r = ask(r["urls"]["get"])
        made = r["output"][0] if isinstance(r["output"], list) else r["output"]
        dst = out / f"{i}_{k}.wav"
        dst.write_bytes(urllib.request.urlopen(urllib.request.Request(made, headers={"User-Agent": "Mozilla/5.0"}), timeout=120).read())
        return dst
    with cf.ThreadPoolExecutor(8) as pool:
        for p in pool.map(one, [(i, k) for i in ids for k in range(takes)]):
            print(p)


def keep(name, take, denoise=True, pause=0.0, beat=0.0, alike=True):
    # 12 dB: at 24 a blind listener called the lines synthetic more often, at 0 others named the hiss
    x = pcm(quiet(take, 12) if denoise else take)
    guide = pcm(quiet(take, 100)) if denoise else x
    if pause: # the same cuts in both, so the guide still fits
        x, guide = close_up(x, guide, pause, beat), close_up(guide, guide, pause, beat)
    x = trim(x, 42, 0.02, 0.09, guide)
    if name not in spoken():
        sys.exit(f"nobody says {name}: check the id")
    if alike and spoken()[name][0] == HERO:
        x, gain = match(x)
        print(name, "tone:", ", ".join(f"{a} Hz {g:+.1f}" for (a, _), g in zip(TONE, gain) if g) or "as it was")
    tmp = WORK / "keep.wav"
    save_wav(tmp, x * 0.5 / np.abs(x).max())
    x = soft_top(x * 0.5 / np.abs(x).max() * 10 ** ((LINE_LUFS - loudness(tmp)) / 20))
    save_wav(tmp, x)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(tmp), "-b:a", "128k", "-map_metadata", "-1", str(VO / f"{name}.mp3")], check=True)


# ---- efforts

def recording(sound_id):
    dst = WORK / "src" / f"{sound_id}.mp3"
    if not dst.exists():
        dst.parent.mkdir(parents=True, exist_ok=True)
        def get(url):
            return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"}), timeout=60).read()
        page = get(f"https://freesound.org/s/{sound_id}/").decode()
        assert "publicdomain/zero" in page, f"{sound_id} is not CC0"
        dst.write_bytes(get(re.search(r'https://[^"]+/previews/[^"]+-hq\.mp3', page).group(0)))
    return dst


def convert(jobs):
    """[(wav, wav)] through Seed-VC, the model loaded once."""
    code = """
import argparse, contextlib, glob, io, json, os, shutil, sys, tempfile
sys.path.insert(0, '.')
import inference as I
ref, jobs = sys.argv[1], json.loads(sys.argv[2])
a = argparse.Namespace(source='', target=ref, output='', diffusion_steps=40, length_adjust=1.0, inference_cfg_rate=0.7, f0_condition=True,
    auto_f0_adjust=False, semi_tone_shift=0, checkpoint=None, config=None, fp16=True)
m = I.load_models(a)
I.load_models = lambda _: m
for src, dst in jobs:
    a.source, a.output = src, tempfile.mkdtemp()
    with contextlib.redirect_stdout(io.StringIO()):
        I.main(a)
    shutil.move(glob.glob(a.output + '/*.wav')[0], dst)
"""
    subprocess.run([os.environ.get("SEED_VC_PYTHON", sys.executable), "-c", code, os.path.abspath(os.environ["NG_VOICE_REF"]), json.dumps([[str(a), str(b)] for a, b in jobs])],
                   cwd=os.environ["SEED_VC"], check=True, stderr=subprocess.DEVNULL)


def master(name, x):
    """One effort: cut to the sound, one loudness per kind, no hard ends."""
    x = trim(x, 34, 0.006, 0.07)
    loud = SHAPE[name][2]
    for _ in range(2): # the rounded peaks cost a little level
        x = soft_top(x * 10 ** ((loud - levels(x, 50).max()) / 20))
    return x


def efforts(names):
    todo = [(n, i + 1, t) for n in (names or EFFORTS) for i, t in enumerate(EFFORTS[n])]
    WORK.mkdir(parents=True, exist_ok=True)
    jobs = []
    for n, i, (sid, a, b) in todo:
        cut = WORK / f"cut_{sid}_{a}.wav"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(recording(sid)), "-af", f"highpass=f=70,atrim={a}:{b}", "-ac", "1", "-ar", str(SR), str(cut)], check=True)
        x = pcm(cut)
        save_wav(cut, x / np.abs(x).max() * 0.8)
        jobs.append((cut.resolve(), (WORK / f"vc_{sid}_{a}.wav").resolve()))
    new = [j for j in jobs if not j[1].exists()]
    if new:
        convert(new)
    for (n, i, _), (_, made) in zip(todo, jobs):
        save_wav(VO / f"hero_{n}_{i}.wav", master(n, pcm(made)))
        print(f"hero_{n}_{i}.wav")


# ---- checks

NUMBERS = {"one", "two", "three", "four", "five", "eight", "sixty", "ninety", "2000", "2089"}


def plain(text):
    text = text.lower().replace("-", " ").replace("’", "'")
    for a, b in {"might've": "might have", "gonna": "going to", "twenty eighty nine": "2089", "shoemaker": "shoe maker", "2 000": "2000", "two thousand": "2000", "90": "ninety", "60": "sixty", "mister": "mr", "8 complaints": "eight complaints", "0 survivors": "zero survivors"}.items():
        text = text.replace(a, b)
    return re.sub(r"[^a-z0-9 ]", "", text).split()


def heard_right(text, heard):
    """Same words; a compound written apart is the same word, a different number or name is not."""
    a, b = plain(text), plain(heard)
    if "".join(a) == "".join(b):
        return True
    odd = [w for op in difflib.SequenceMatcher(None, a, b).get_opcodes() if op[0] != "equal" for w in a[op[1]:op[2]]]
    return difflib.SequenceMatcher(None, "".join(a), "".join(b)).ratio() >= 0.93 and not set(odd) & NUMBERS


def spoken():
    """id -> (speaker, words) for every line that has a home in the game's own files."""
    out = {l["id"]: (l["speaker"], l["text"]) for l in script()}
    sfx = (GAME / "audio" / "sfx.gd").read_text()
    for const, who in (("BARKS", "RAZORBACK"), ("RADIO_TIPS", "DELLA")):
        body = re.search(r"const %s: Dictionary = \{(.*?)\}\n" % const, sfx, re.S).group(1)
        out.update({i: (who, t) for t, i in re.findall(r'"([^"]+)": "(\w+)"', body)})
    for film in (GAME / "intro").glob("cut_*.gd"):
        out.update({i: (who, t.replace("|", " ")) for i, who, t in re.findall(r'"(\w+)", "([A-Z]+)", "([^"]+)"', film.read_text())}) # "|" is a subtitle break
    return out


def faults(path, effort=""):
    """What is wrong with the recording itself."""
    x, bad = pcm(path), []
    e = levels(x)
    top = e.max()
    if (np.abs(x) > 0.985).sum() > 2:
        bad.append("clipped")
    if e[0] > top - (12 if effort else 20) and np.abs(x[:44]).max() > 0.1:
        bad.append("starts hard")
    if e[-1] > top - 24:
        bad.append("ends hard")
    on = np.nonzero(e > top - 40)[0]
    if on[0] > 25:
        bad.append("%.2f s of silence first" % (on[0] / 100))
    if len(e) - on[-1] > 45:
        bad.append("%.2f s of silence last" % ((len(e) - on[-1]) / 100))
    if effort and not SHAPE[effort][0] <= len(x) / SR <= SHAPE[effort][1]:
        bad.append("wrong length")
    return bad, len(x) / SR


def check(out, only=()):
    from faster_whisper import WhisperModel
    ear = WhisperModel(os.environ.get("NG_WHISPER", "small.en"), device="cpu", compute_type="int8", cpu_threads=6)
    known, rows, wrong = spoken(), [], 0
    for path in sorted([*VO.glob("*.mp3"), *VO.glob("*.wav")]):
        name = path.stem
        if only and name not in only:
            continue
        kind = re.match(r"hero_(\w+)_\d+$", name)
        bad, secs = faults(path, kind.group(1) if kind and path.suffix == ".wav" else "")
        if path.suffix == ".wav":
            who, text, engine, voice = HERO, f"({kind.group(1)})", "CC0 recording + Seed-VC", "Jeremy (own voice, converted)"
        else:
            who, text = known.get(name, ("?", ""))
            engine, voice = ("Qwen3-TTS clone (audio_make)", "Jeremy (own voice)") if who == HERO else ("gemini-3.8-flash-tts", {"DELLA": "Gacrux", "VOSS": "Orus", "NOVA": "Zephyr", "RAZORBACK": "Puck / Algieba / Zubenelgenubi"}.get(who, "?"))
            heard = " ".join(s.text.strip() for s in ear.transcribe(pcm(path, 16000), beam_size=5)[0])
            if not heard_right(text, heard):
                bad.append(f'heard "{heard}"')
        wrong += bool(bad)
        rows.append([name, who, text, engine, voice, "%.2f" % secs, "; ".join(bad) or "ok"])
        if bad:
            print(name, rows[-1][-1])
    print(f"{len(rows)} clips, {wrong} with a fault;", "missing:", sorted(set(known) - {p.stem for p in VO.glob("*.mp3")}) or "none")
    if out:
        if only: # the other rows stand as they were
            with open(out, newline="") as f:
                rows = sorted([*rows, *(r for r in list(csv.reader(f))[1:] if r[0] not in only)])
        with open(out, "w", newline="") as f:
            csv.writer(f).writerows([["clip", "speaker", "text", "engine", "voice", "seconds", "checked"], *rows])
    return wrong


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    s = p.add_subparsers(dest="cmd", required=True)
    a = s.add_parser("lines"); a.add_argument("ids", nargs="+"); a.add_argument("--takes", type=int, default=6)
    a = s.add_parser("cast"); a.add_argument("ids", nargs="+"); a.add_argument("--style", default="")
    a = s.add_parser("keep"); a.add_argument("id"); a.add_argument("file"); a.add_argument("--raw", action="store_true", help="leave the hiss alone"); a.add_argument("--as-is", action="store_true", help="do not match the hero's tone"); a.add_argument("--pause", type=float, default=0.0, help="longest pause inside the line, s"); a.add_argument("--beat", type=float, default=0.0, help="longest last pause, s")
    a = s.add_parser("efforts"); a.add_argument("names", nargs="*")
    a = s.add_parser("check"); a.add_argument("ids", nargs="*"); a.add_argument("--csv")
    o = p.parse_args()
    if o.cmd == "lines": lines(o.ids, o.takes)
    elif o.cmd == "cast": cast(o.ids, o.style)
    elif o.cmd == "keep": keep(o.id, o.file, not o.raw, o.pause, o.beat, not o.as_is)
    elif o.cmd == "efforts": efforts(o.names)
    else: sys.exit(1 if check(o.csv, o.ids) else 0)
