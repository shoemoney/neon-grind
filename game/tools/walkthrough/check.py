#!/usr/bin/env python3
"""check.py DIR [shot ...]   Looks at filmed shots (DIR/<shot>.mp4) for what a viewer would trip over. Exits 1 for warnings, 2 if a check could not run.

JUMP   the first frames do not belong to the rest: light, sky or camera still settling. The colours of frames 0 to 5 are held
       against those half a second later, and that against how much the picture changes anyway from there on. A flat
       patch that is gone by then is a camera that began inside a wall.
STILL  a stretch in which nothing much moves, longer than STILL_MAX seconds (default 1.6).
BLACK  a frame with next to nothing on it.
"""
import os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

W, H, FPS = 64, 36, 60
STILL_MAX = float(os.environ.get("STILL_MAX", 1.6))


def frames(p):
    result = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-threads", "1", "-i", str(p), "-vf", f"fps={FPS},scale={W}:{H}:flags=area", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True)
    if result.returncode or not result.stdout:
        raise OSError(f"{p.name}: cannot decode video. {result.stderr.decode(errors='replace').strip()}")
    raw = result.stdout
    n = W * H * 3
    return [raw[i:i + n] for i in range(0, len(raw) - n + 1, n)]


def colours(f):
    """Share of the picture in each of 64 colours."""
    h = [0] * 64
    for i in range(0, len(f), 3):
        h[(f[i] >> 6) << 4 | (f[i + 1] >> 6) << 2 | f[i + 2] >> 6] += 1
    return h


def apart(a, b):
    return sum(abs(x - y) for x, y in zip(a, b)) / (2 * W * H)


def flat(f):
    """Share of the picture that is one strong, even colour: a wall or a sky right in front of the lens."""
    n = 0
    for i in range(0, len(f) - 3, 3):
        n += max(f[i:i + 3]) > 100 and abs(f[i] - f[i + 3]) + abs(f[i + 1] - f[i + 4]) + abs(f[i + 2] - f[i + 5]) < 24
    return n / (W * H)


def moved(a, b):
    return sum(abs(x - y) for x, y in zip(a, b)) / len(a)


def look(p):
    f, out = frames(p), []
    if len(f) < 40:
        return p.stem, ["SHORT  %.2f s" % (len(f) / FPS)]
    half = FPS // 2
    later = colours(f[min(half, len(f) - 1)])
    usual = max(apart(colours(f[half + k]), later) for k in (6, 12, 18) if half + k < len(f))
    worst = max((apart(colours(f[k]), later), k) for k in range(6))
    if worst[0] > 0.22 and worst[0] > 2.2 * usual + 0.08:
        out.append("JUMP   frame %d is %.0f%% other colours than half a second on (usual here %.0f%%)" % (worst[1], worst[0] * 100, usual * 100))
    blind = max(flat(x) for x in f[:6])
    if blind > 0.2 and blind - flat(f[half]) > 0.15:
        out.append("JUMP   opens on a flat colour over %.0f%% of the picture, gone half a second on" % (blind * 100))
    # one odd frame anywhere near the start: far from both neighbours, which agree with each other
    for k in range(1, min(FPS, len(f) - 2)):
        a, b, c = f[k - 1], f[k], f[k + 1]
        if moved(a, b) > 22 and moved(b, c) > 22 and moved(a, c) < 0.5 * moved(a, b):
            out.append("JUMP   one odd frame at %.2f s" % (k / FPS))
            break
    run = best = at = 0
    for k in range(12, len(f), 2):
        run = run + 2 if moved(f[k - 12], f[k]) < 1.9 else 0
        if run > best:
            best, at = run, k
    if best / FPS > STILL_MAX:
        out.append("STILL  %.1f s without movement, until %.1f s" % (best / FPS, at / FPS))
    dark = [k for k in range(len(f)) if max(f[k]) < 26]
    if dark:
        out.append("BLACK  at %.2f s" % (dark[0] / FPS))
    return p.stem, out


def main():
    d = Path(sys.argv[1])
    files = [d / f"{s}.mp4" for s in sys.argv[2:]] or sorted(d.glob("*.mp4"))
    if not files:
        print(f"No shots to check in {d}", file=sys.stderr)
        return 2
    bad = 0
    with ThreadPoolExecutor(8) as pool:
        for name, out in pool.map(look, files):
            bad += bool(out)
            for o in out:
                print(f"{name:14} {o}")
    print(f"{len(files)} shots looked at, {bad} to look at again")
    return 1 if bad else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except OSError as exc:
        print(exc, file=sys.stderr)
        sys.exit(2)
