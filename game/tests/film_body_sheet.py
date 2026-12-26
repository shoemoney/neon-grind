#!/usr/bin/env python3
"""film_body_sheet.py out.jpg new.png [old.png] - strips of tests/film_body.gd wrapped 10 to a row, old above new."""
import sys
from PIL import Image, ImageDraw

CELL, ROW = 320, 10


def wrapped(path, name):
    strip = Image.open(path).convert("RGB")
    n = strip.width // CELL
    out = Image.new("RGB", (CELL * ROW, CELL * ((n + ROW - 1) // ROW) + 28), (12, 12, 16))
    pen = ImageDraw.Draw(out)
    pen.text((8, 6), name, fill=(255, 220, 90), font_size=18)
    for i in range(n):
        at = (i % ROW * CELL, i // ROW * CELL + 28)
        out.paste(strip.crop((i * CELL, 0, (i + 1) * CELL, CELL)), at)
        pen.text((at[0] + 6, at[1] + 4), "%.2f" % (i * 0.05), fill=(255, 255, 255), font_size=16)
    return out


rows = [wrapped(sys.argv[3], "OLD")] if len(sys.argv) > 3 else []
rows.append(wrapped(sys.argv[2], "NEW"))
sheet = Image.new("RGB", (CELL * ROW, sum(r.height for r in rows) + 8 * (len(rows) - 1)), (255, 220, 90))
y = 0
for r in rows:
    sheet.paste(r, (0, y))
    y += r.height + 8
sheet.save(sys.argv[1], quality=88)
