#!/usr/bin/env python3
"""pictures.py list | shots NAMES | cut SHOTDIR OUTDIR NAMES   Behind pictures.sh: which shots a picture needs, and cutting it."""
import json, subprocess, sys, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PICS = json.loads((HERE / "pictures.json").read_text())["pictures"]


def ff(*a):
    subprocess.run(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", *map(str, a)], check=True)


def length(p):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(p)], capture_output=True, text=True).stdout or 0)


def chosen(names):
    if names == ["all"]:
        return PICS
    known = {p["file"] for p in PICS}
    for n in names:
        if n not in known:
            sys.exit(f"{n} is not in pictures.json. It has: {', '.join(sorted(known))}")
    return [p for p in PICS if p["file"] in names]


def main():
    what, rest = sys.argv[1], sys.argv[2:]
    if what == "list":
        for p in PICS:
            print(f"tools/walkthrough/pictures.sh {p['file']:<18} # {p['alt']}" + (f"  [{p['slot']}]" if "slot" in p else ""))
        return 0
    if what == "shots":
        seen = list(dict.fromkeys(s for p in chosen(rest) for s in p["shots"]))
        groups, now = [], []
        for s in seen:
            now.append(s)
            if len(now) >= 6 and s != "pause_photo":  # photo follows straight on from pause_photo
                groups.append(",".join(now)); now = []
        print(" ".join(groups + ([",".join(now)] if now else [])))
        return 0
    src, out, bad = Path(rest[0]), Path(rest[1]), 0
    out.mkdir(parents=True, exist_ok=True)
    for p in chosen(rest[2:]):
        clips = [src / f"{s}.mp4" for s in p["shots"]]
        if not all(c.exists() for c in clips):
            print("NOT TAKEN", p["file"]); bad += 1; continue
        w, h = p.get("size", [1280, 720])
        dst = out / p["file"]
        if dst.suffix == ".gif":
            with tempfile.TemporaryDirectory() as tmp:
                a, b = p["span"]; parts = []
                for i, c in enumerate(clips):
                    n = length(c); q = Path(tmp) / f"{i}.mp4"
                    ff("-ss", n * a, "-t", n * (b - a), "-i", c, "-an", "-vf", f"fps=12,scale={w}:{h}:flags=lanczos", "-pix_fmt", "yuv444p", "-crf", 8, q)
                    parts.append(f"file '{q}'\n")
                (Path(tmp) / "l").write_text("".join(parts))
                ff("-f", "concat", "-safe", 0, "-i", Path(tmp) / "l", "-vf", "split[a][b];[a]palettegen=max_colors=96:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle", "-loop", 0, dst)
        else:
            c = clips[-1]
            ff("-ss", max(0.0, min(length(c) - 0.05, length(c) * p["at"])), "-i", c, "-frames:v", 1, "-vf", f"scale={w}:{h}:flags=lanczos", "-q:v", 2, dst)
        print(f"{dst.name}  {dst.stat().st_size / 1e6:.2f} MB")
    return 1 if bad else 0


sys.exit(main())
