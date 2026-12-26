#!/usr/bin/env python3
"""film_chase_sheet.py out.jpg name,name,... OLD=dir NEW=dir - the stills of tests/film_chase.gd, one row a version, unscaled.
film_chase_sheet.py --cut film.mp4 log.txt dir - cuts the stills the log's "FILM at=" lines name (640x360 film)."""
import os
import re
import subprocess
import sys

from PIL import Image, ImageDraw

BOX = (170, 40, 470, 340)  # the rider as the chase camera frames him, out of 640x360, pixel for pixel

if sys.argv[1] == "--cut":
    film, log, out = sys.argv[2:5]
    os.makedirs(out, exist_ok=True)
    for name, frame in re.findall(r"FILM at=(\w+):(\d+)", open(log).read()):
        subprocess.run(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", "-i", film, "-vf", "select=eq(n\\,%s),scale=640:360:flags=lanczos" % frame,
                        "-frames:v", "1", "%s/%s.png" % (out, name)], check=True)
    sys.exit()

out, names = sys.argv[1], sys.argv[2].split(",")
rows = [a.split("=", 1) for a in sys.argv[3:]]  # label=folder, oldest first
w, h = BOX[2] - BOX[0], BOX[3] - BOX[1]
wide, gap = 7, 10
block = h * len(rows) + gap
sheet = Image.new("RGB", (w * wide, block * ((len(names) + wide - 1) // wide)), (255, 220, 90))
pen = ImageDraw.Draw(sheet)
for i, name in enumerate(names):
    for row, (label, folder) in enumerate(rows):
        at = (i % wide * w, i // wide * block + row * h)
        path = "%s/%s.png" % (folder, name)
        if os.path.exists(path):
            sheet.paste(Image.open(path).convert("RGB").crop(BOX), at)
        pen.text((at[0] + 6, at[1] + 4), label + " " + name, fill=(255, 255, 255), font_size=16)
sheet.save(out, quality=90)
