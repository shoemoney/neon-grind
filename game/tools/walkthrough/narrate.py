#!/usr/bin/env python3
"""narrate.py [OUTDIR]   Speaks script.json, one clip per line, and measures it. Unchanged lines are kept.

Needs a command that speaks text and prints or writes an MP3. Set WALK_SAY to override; it gets the text as
its last argument and the target path in place of {out}. The default is our own voice tool.
Writes OUTDIR/voice/<line>.wav (48 kHz, trimmed, evened out) and OUTDIR/timing.json.
"""
import concurrent.futures as cf, hashlib, json, os, re, shlex, subprocess, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = Path(sys.argv[1] if len(sys.argv) > 1 else os.environ.get("WALK_OUT", "build/walkthrough")).resolve()
SAY = os.environ.get("WALK_SAY", "audio_make --voice {voice} --no-send -o {out}")  # never --tempo: the voice is recorded at full speed
SHORTEST = 0.9                       # no shot is shorter than this
LEAD, TAIL, GAP = 0.18, 0.30, 0.12   # silence before a line, after it, and how near a cut snaps to a pause


def run(*cmd, **kw):
    return subprocess.run([str(c) for c in cmd], check=True, capture_output=True, text=True, **kw)


def length(p):
    return float(run("ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", p).stdout)


def speak(line, voice):
    text = re.sub(r"\s*\|\s*", " ", line["text"]).strip()
    key = hashlib.sha1(f"{voice}|{SAY}|{text}|{line.get('take', 0)}".encode()).hexdigest()[:12]
    wav, stamp = OUT / "voice" / f"{line['id']}.wav", OUT / "voice" / f"{line['id']}.key"
    if not (wav.exists() and stamp.exists() and stamp.read_text() == key):
        mp3 = wav.with_name(f"{line['id']}_{key}.mp3")
        cmd = [a.format(voice=voice, out=mp3) for a in shlex.split(SAY)] + [text]
        for attempt in range(3):
            subprocess.run(cmd, check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            if mp3.exists() and mp3.stat().st_size > 2000:
                break
        else:
            raise SystemExit(f"no audio for {line['id']}: {text}")
        trim = "silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.03"
        run("ffmpeg", "-y", "-loglevel", "error", "-i", mp3, "-af",
            f"{trim},areverse,{trim},areverse,highpass=f=70,loudnorm=I=-16:TP=-1.5:LRA=7", "-ar", 48000, "-ac", 1, wav)
        stamp.write_text(key)
    return line["id"], wav


def cuts(wav, text, dur):
    """Where each bar falls: by share of the letters, then moved to the nearest pause in the voice."""
    parts = [len(re.sub(r"[^\w]", "", p)) for p in text.split("|")]
    if len(parts) == 1:
        return []
    log = subprocess.run(["ffmpeg", "-hide_banner", "-i", str(wav), "-af", "silencedetect=noise=-34dB:d=0.1", "-f", "null", "-"], capture_output=True, text=True).stderr
    ends = [float(x) for x in re.findall(r"silence_end: ([\d.]+)", log)]
    out, run_ = [], 0
    for p in parts[:-1]:
        run_ += p
        guess = dur * run_ / sum(parts)
        low = (out[-1] if out else -LEAD) + SHORTEST
        near = [e - GAP for e in ends if abs(e - guess) < 1.1 and low < e - GAP < dur - 0.3]
        out.append(round(min(near, key=lambda e: abs(e + GAP - guess)) if near else max(guess, low), 3))
    return out


def main():
    script = json.loads((HERE / "script.json").read_text())
    (OUT / "voice").mkdir(parents=True, exist_ok=True)
    lines = [l for c in script["chapters"] for l in c["lines"]]
    with cf.ThreadPoolExecutor(int(os.environ.get("WALK_JOBS", 4))) as pool:
        wavs = dict(pool.map(lambda l: speak(l, script["voice"]), [l for l in lines if l["text"]]))
    timing = {}
    for l in lines:
        if not l["text"]:
            timing[l["id"]] = {"said": 0.0, "lead": 0.0, "length": l["tail"], "shots": {l["shots"][0]: l["tail"]}}
            continue
        said = length(wavs[l["id"]])
        inside = cuts(wavs[l["id"]], l["text"], said)
        whole = LEAD + said + TAIL + l.get("tail", 0.0)
        edges = [0.0] + [LEAD + c for c in inside] + [whole]
        timing[l["id"]] = {"said": round(said, 3), "lead": LEAD, "length": round(whole, 3),
                           "shots": {s: round(b - a, 3) for s, a, b in zip(l["shots"], edges, edges[1:])}}
    (OUT / "timing.json").write_text(json.dumps(timing, indent=1))
    total = sum(t["length"] for t in timing.values())
    print(f"{len(lines)} lines, voice {sum(t['said'] for t in timing.values()):.1f} s, film {total:.1f} s without cards")


main()
