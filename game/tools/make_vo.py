#!/usr/bin/env python3
"""Voices of Neon Grind: ShoeMoney's lines and effort sounds, and the checks for every clip in assets/vo.

  make_vo.py lines ID... [--takes 6]     new takes of hero lines, into $NG_VO_WORK/lines
  make_vo.py cast ID... [--style TEXT]   new takes of the other characters, same folder (needs REPLICATE_API_TOKEN)
  make_vo.py keep ID FILE [--pause 0.2]  trim, close long pauses, match his tone, level and store one take as assets/vo/ID.mp3
  make_vo.py memo FILE [--into-game]     one long recording of the hero's own voice, any order, any number of tries: finds
                                         every line in it by its words, takes the last good try, cuts, cleans, levels, names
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
import argparse, concurrent.futures as cf, csv, difflib, json, os, re, shutil, subprocess, sys, tempfile, time, urllib.request, wave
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


## How the hero sounds: share of each band in dB of the whole, the median of the lines he has read himself. The clone is brought to them, not they to the clone.
TONE = {(100, 250): -4.4, (250, 500): -3.4, (500, 1000): -8.5, (1000, 2000): -18.8, (2000, 3000): -25.3, (3000, 4000): -28.3, (4000, 6000): -25.7, (6000, 9000): -29.2}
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
    if not shutil.which(os.environ.get("DEEP_FILTER", "deep-filter")): # good enough for a phone in a quiet room
        out = WORK / "df_out" / (Path(path).stem + ".wav")
        out.parent.mkdir(exist_ok=True)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(path), "-ac", "1", "-ar", "48000", "-af", f"afftdn=nr={min(limit_db, 30)}:nf=-50:tn=1", str(out)], check=True)
        return out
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


def keep(name, take, denoise=True, pause=0.0, beat=0.0, alike=True, dest=None):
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
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(tmp), "-b:a", "128k", "-map_metadata", "-1", str((dest or VO) / f"{name}.mp3")], check=True)


# ---- his own recording

## "Now the hits", said before a row of sounds in the memo -> what they become.
HEADINGS = {"hits": "hurt", "jumps": "pop_big", "falls": "bail", "slams": "slam", "landings": "land", "wins": "win", "laughs": "laugh", "swings": "swing"}
OWN = VO / "own.json" ## ids he has read himself, for the credits
FEWEST = 3 ## sounds of a kind it takes to replace the old ones


def pieces(x, still):
    """[from, to] in seconds of everything between two silences of `still` seconds."""
    e = levels(x)
    top = np.percentile(e, 97)
    out = []
    for t in np.nonzero(e > max(np.percentile(e, 10) + 8, top - 28))[0] / 100:
        if out and t - out[-1][1] < still:
            out[-1][1] = t + 0.01
        else:
            out.append([t, t + 0.01])
    return [p for p in out if p[1] - p[0] > 0.06]


def room(x):
    """One curve for a whole recording: from this microphone and room to those of his other clips. Never line by line, or every mood sounds alike."""
    off = np.array(list(TONE.values())) - tone(x)
    gain = np.clip(np.sign(off) * np.maximum(np.abs(off) - 1.0, 0), -6.0, 5.0)
    gain[0] = min(gain[0], 0.0)
    f = np.log([100, *[np.sqrt(a * b) for a, b in TONE], 14000])
    def apply(y):
        n = 2 * len(y)
        hz = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1.0)
        curve = 10 ** (np.interp(np.log(hz), f, [0.0, *gain, gain[-1]]) / 20) / np.sqrt(1 + (70 / hz) ** 8) # and no rumble
        return np.fft.irfft(np.fft.rfft(y, n) * curve, n)[: len(y)]
    return apply


def own_clip(y, dst, lufs=LINE_LUFS):
    """His own voice as it is: brought to level, no filter for noise, no compressor. Only a lone peak over 0.86 is rounded."""
    tmp = WORK / "own.wav"
    y = y * 0.4 / np.abs(y).max()
    save_wav(tmp, y)
    y *= 10 ** ((lufs - loudness(tmp)) / 20)
    a = np.abs(y)
    save_wav(tmp, np.sign(y) * np.where(a > 0.86, 0.86 + 0.11 * np.tanh((a - 0.86) / 0.11), a))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(tmp), "-b:a", "128k", "-map_metadata", "-1", str(dst)], check=True)


def memo(path, install):
    from faster_whisper import WhisperModel
    ear = WhisperModel(os.environ.get("NG_WHISPER", "large-v3"), device="cpu", compute_type="int8", cpu_threads=8)
    x, out = pcm(path), WORK / "memo"
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    lines = {i: "".join(plain(t)) for i, (who, t) in spoken().items() if who == HERO}
    voiced = pieces(x, 0.12)
    def snug(a, b):
        """The sound from a to b, to the edges of its own pieces."""
        inside = [p for p in voiced if p[1] > a + 0.05 and p[0] < b - 0.05]
        return (inside[0][0], inside[-1][1]) if inside else (a, b)
    # every word with its time; heard in stretches between long silences, so that a repeated line is not taken for a loop
    words = []
    for a, b in pieces(x, 2.5):
        save_wav(out / "ear.wav", x[int(max(0, a - 0.2) * SR): int((b + 0.3) * SR)])
        for part in ear.transcribe(pcm(out / "ear.wav", 16000), language="en", beam_size=5, word_timestamps=True, condition_on_previous_text=False)[0]:
            words += [(max(0, a - 0.2) + float(w.start), max(0, a - 0.2) + float(w.end), "".join(plain(w.word))) for w in part.words]
    words = [w for w in words if w[2]]
    # where each line could be; the surest first, and no word belongs to two of them
    could = []
    for name, want in lines.items():
        for i in range(len(words)):
            said = ""
            for j in range(i, min(len(words), i + 40)):
                if j > i and words[j][0] - words[j - 1][1] > 3.0:
                    break
                said += words[j][2]
                if len(said) > 1.4 * len(want):
                    break
                if len(said) > 0.6 * len(want):
                    same = difflib.SequenceMatcher(None, want, said, False).ratio()
                    if same >= 0.72:
                        could.append((same, len(want), name, i, j))
    taken, found = set(), {}
    for same, _, name, i, j in sorted(could, reverse=True):
        if not taken & set(range(i, j + 1)):
            taken |= set(range(i, j + 1))
            found.setdefault(name, []).append((*snug(words[i][0], words[j][1]), same))
    # sounds: what holds no word of a line. After "Now the hits" they are hits, up to the next heading or line
    marks = [(words[i][0], words[i + 2][1], HEADINGS[k[0]]) for i in range(len(words) - 2) if words[i][2] == "now" and words[i + 1][2] == "the" for k in [difflib.get_close_matches(words[i + 2][2], HEADINGS, 1, 0.6)] if k]
    used = [(a, b) for tries in found.values() for a, b, _ in tries] + [(a, b) for a, b, _ in marks]
    sounds, loose = {}, []
    for a, b in pieces(x, 0.35):
        if any(b > u + 0.05 and a < v - 0.05 for u, v in used):
            continue
        kind = ""
        for at, what in sorted([(m[0], m[2]) for m in marks] + [(t[0], "") for tries in found.values() for t in tries]):
            if at < a:
                kind = what
        (sounds.setdefault(kind, []) if kind and b - a < 3.0 else loose).append((a, b))
    for a, b in loose:
        print("  %6.1f s  %.1f s not used: %s" % (a, b - a, " ".join(w[2] for w in words if a - 0.2 < w[0] < b) or "(a sound)"))
    if not found and not sounds:
        sys.exit("no line of the game in this recording")
    curve = room(np.concatenate([x[int(a * SR): int(b * SR)] for a, b in used]))
    done = []
    for name in lines:
        tries = sorted(found.get(name, []))
        if not tries:
            continue
        good = [t for t in tries if t[2] >= max(k[2] for k in tries) - 0.05] # the last one counts, unless he stumbled in it
        a, b, same = good[-1]
        def clip(a):
            y = curve(x[int(max(0, a - 0.1) * SR): int((b + 0.24) * SR)])
            y = close_up(y, y, 0.6)
            y[:88] *= np.linspace(0, 1, 88)
            y[-int(0.12 * SR):] *= np.linspace(1, 0, int(0.12 * SR)) ** 2
            own_clip(y, out / f"{name}.mp3")
            said = " ".join(s.text.strip() for s in ear.transcribe(pcm(out / f"{name}.mp3", 16000), language="en", beam_size=5)[0])
            return said, heard_right(spoken()[name][1], said), difflib.SequenceMatcher(None, lines[name], "".join(plain(said)), False).ratio()
        # words are timed too early after a pause: leave off what comes first for as long as the whole line is still there
        tested = [(a, *clip(a))]
        for start in [p[0] for p in voiced if a + 0.05 < p[0] < b][:5]:
            tested.append((start, *clip(start)))
            if tested[-1][3] < tested[-2][3] - 0.02:
                break
        whole = [t for t in tested if t[2] and t[3] >= max(k[3] for k in tested) - 0.005] # no word may go with it
        a, heard, fine, _ = whole[-1] if whole else max(tested, key=lambda t: t[3])
        clip(a)
        bad, secs = faults(out / f"{name}.mp3")
        if not fine:
            bad.append(f'heard "{heard}"')
        print("  %6.1f s  %-10s %.1f s, try %d of %d  %s" % (a, name, secs, tries.index(good[-1]) + 1, len(tries), "; ".join(bad) or "ok"))
        done.append((name, bad))
    for k, rows in sounds.items():
        for n, (a, b) in enumerate(rows[:12], 1):
            save_wav(out / f"hero_{k}_{n}.wav", master(k, curve(x[int(max(0, a - 0.05) * SR): int((b + 0.1) * SR)])))
        print("  %-9s %d sounds%s" % (k, len(rows), "" if len(rows) >= FEWEST else ", %d are needed to replace the old ones" % FEWEST))
    missing = [i for i in lines if i not in found]
    ready = [n for n, bad in done if not bad]
    print(f"{len(ready)} lines ready, {len(done) - len(ready)} to listen to first, {len(missing)} not in the recording: {' '.join(missing) or 'none'}")
    if not install:
        print(f"Listen: {out}. Nothing in the game has changed. Again with --into-game to use them.")
        return
    old = WORK / ("before_memo_" + time.strftime("%Y%m%d_%H%M%S"))
    old.mkdir()
    for n in ready:
        if (VO / f"{n}.mp3").exists():
            shutil.copy2(VO / f"{n}.mp3", old)
        shutil.copy2(out / f"{n}.mp3", VO)
    enough = [k for k, rows in sounds.items() if len(rows) >= FEWEST]
    for k in enough:
        for f in VO.glob(f"hero_{k}_*.wav"):
            shutil.move(f, old)
        for f in out.glob(f"hero_{k}_*.wav"):
            shutil.copy2(f, VO)
    OWN.write_text(json.dumps(sorted({i for i in own() if not any(re.match(rf"hero_{k}_\d+$", i) for k in enough)} | {*ready, *(f.stem for k in enough for f in VO.glob(f"hero_{k}_*.wav"))})) + "\n")
    print(f"{len(ready)} lines are in the game. The old ones: {old}.")
    if any(n.startswith("intro_") for n in ready):
        print("The opening film is cut to these readings: run intro/retime.py, then tools/make_intro_score.py.")


def own():
    return json.loads(OWN.read_text()) if OWN.exists() else []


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
        if f"hero_{n}_{i}" in own(): # he has done that one himself
            continue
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
    known, rows, wrong, mine = spoken(), [], 0, own()
    for path in sorted([*VO.glob("*.mp3"), *VO.glob("*.wav")]):
        name = path.stem
        if only and name not in only:
            continue
        kind = re.match(r"hero_(\w+)_\d+$", name)
        bad, secs = faults(path, kind.group(1) if kind and path.suffix == ".wav" else "")
        if path.suffix == ".wav":
            who, text, engine, voice = HERO, f"({kind.group(1)})", *(("recorded by himself", "Jeremy") if name in mine else ("CC0 recording + Seed-VC", "Jeremy (own voice, converted)"))
        else:
            who, text = known.get(name, ("?", ""))
            engine, voice = ("read by himself", "Jeremy") if name in mine else ("Qwen3-TTS clone (audio_make)", "Jeremy (own voice)") if who == HERO else ("Qwen3-TTS from his other lines", "Orus") if name.startswith("voss_curse") else ("gemini-3.8-flash-tts", {"DELLA": "Gacrux", "VOSS": "Orus", "NOVA": "Zephyr", "RAZORBACK": "Puck / Algieba / Zubenelgenubi"}.get(who, "?"))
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
    a = s.add_parser("memo"); a.add_argument("file"); a.add_argument("--into-game", action="store_true")
    a = s.add_parser("efforts"); a.add_argument("names", nargs="*")
    a = s.add_parser("check"); a.add_argument("ids", nargs="*"); a.add_argument("--csv")
    o = p.parse_args()
    if o.cmd == "lines": lines(o.ids, o.takes)
    elif o.cmd == "cast": cast(o.ids, o.style)
    elif o.cmd == "keep": keep(o.id, o.file, not o.raw, o.pause, o.beat, not o.as_is)
    elif o.cmd == "memo": memo(o.file, o.into_game)
    elif o.cmd == "efforts": efforts(o.names)
    else: sys.exit(1 if check(o.csv, o.ids) else 0)
