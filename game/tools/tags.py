#!/usr/bin/env python3
"""python3 tools/tags.py FONT_DIR   Draws the graffiti atlases tags_rival.png (2 x 5 pieces) and tags_shoe.png (2 x 2).
Needs Pillow, numpy and, in FONT_DIR, these open fonts from github.com/google/fonts (OFL or Apache; they are drawn with, never
shipped): SedgwickAveDisplay, Knewave, Piedra, Chango, LilitaOne, PermanentMarker, NewRocker.
Piece 0 of each atlas is the crew's own full piece, tag_rival.png and tag_shoe.png."""
import math, random, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont, ImageOps

GAME = Path(__file__).resolve().parent.parent
ADS = GAME / "assets/tex/ads"
FONTS = Path(sys.argv[1])
W, H = 1392, 600  # one piece, 3.2 x 1.38 m on the wall
MAG, PINK, INK, WHITE = (255, 24, 150), (255, 150, 214), (10, 8, 14), (238, 236, 230)
rng = random.Random(9)
nrng = np.random.default_rng(9)


def noise(cell, w=W, h=H):
    small = nrng.random((h // cell + 2, w // cell + 2)) * 255
    return np.asarray(Image.fromarray(small.astype("uint8")).resize((w, h), Image.BICUBIC), dtype=float) / 255


def font(name, size):
    return ImageFont.truetype(str(next(FONTS.glob(name + "*.ttf"))), size)


def layer():
    return Image.new("RGBA", (W, H))


def paint(im, mask, top, bottom=None, spray=0.0):
    """Puts colour through a mask, fading from top to bottom over the mask's own height; spray > 0 roughens the coat."""
    bottom = bottom or top
    box = mask.getbbox()
    if not box:
        return
    y = np.clip((np.arange(H) - box[1]) / max(box[3] - box[1], 1), 0, 1)[:, None, None]
    col = np.array(top) * (1 - y) + np.array(bottom) * y
    col = np.broadcast_to(col, (H, W, 3)) * (1 + spray * ((noise(70)[..., None] - 0.6) * 0.5 + (noise(3)[..., None] - 0.5) * 0.55))
    im.paste(Image.fromarray(np.clip(col, 0, 255).astype("uint8")), mask=mask)
    im.putalpha(ImageChops.lighter(im.getchannel("A"), mask))


def letters(words, face, size, x0, y0, width, lean=0.0, wobble=6.0, squeeze=0.8, bounce=16, arch=0.0):
    """One mask per letter: each turned, stretched and pushed into the one before, as a hand would."""
    f = font(face, size)
    raw = []
    total = 0.0
    for ch in words:
        w = f.getlength(ch) * squeeze if ch != " " else size * 0.16
        raw.append((ch, total, w))
        total += w
    k = width / total
    out = []
    for i, (ch, at, w) in enumerate(raw):
        if ch == " ":
            continue
        tile = Image.new("L", (size * 2, size * 2))
        ImageDraw.Draw(tile).text((size, size), ch, font=f, anchor="mm", fill=255)
        tile = tile.transform(tile.size, Image.AFFINE, (1, lean + rng.uniform(-0.08, 0.08), -size * lean, 0, 1, 0), Image.BICUBIC)
        tile = tile.rotate(rng.uniform(-wobble, wobble), Image.BICUBIC)
        tile = tile.resize((int(size * 2 * k * rng.uniform(1.0, 1.12)), int(size * 2 * rng.uniform(0.94, 1.1))), Image.BICUBIC)
        t = (at + w / 2) / total * 2 - 1
        x = x0 + (at + w / 2) * k - tile.width / 2
        y = y0 + rng.uniform(-bounce, bounce) + arch * t * t - tile.height / 2
        m = Image.new("L", (W, H))
        m.paste(tile, (int(x), int(y)))
        out.append(m)
    return out


def grow(mask, r):
    for _ in range(r // 6):
        mask = mask.filter(ImageFilter.MaxFilter(13))
    return mask.filter(ImageFilter.GaussianBlur(2.2)).point(lambda v: min(255, int(max(0, v - 70) * 2.6)))


def joined(masks):
    out = Image.new("L", (W, H))
    for m in masks:
        out = ImageChops.lighter(out, m)
    return out


def drips(mask, n, length=(30, 120), wide=(3, 6)):
    """Runs of paint from the lower edges of a mask."""
    a = np.asarray(mask)
    out = Image.new("L", (W, H))
    d = ImageDraw.Draw(out)
    for _ in range(n * 6):
        x = rng.randrange(20, W - 20)
        ys = np.nonzero(a[:, x] > 200)[0]
        if not len(ys):
            continue
        y, l, w = int(ys[-1]) - 3, rng.uniform(*length), rng.uniform(*wide)
        d.line([(x, y), (x, y + l)], fill=255, width=int(w))
        d.ellipse((x - w * 0.8, y + l - w, x + w * 0.8, y + l + w * 1.2), fill=255)
        n -= 1
        if n <= 0:
            break
    return out


def halo(mask, r, power):
    """Overspray: a soft cloud of dots round the coat."""
    soft = np.asarray(mask.filter(ImageFilter.GaussianBlur(r)), dtype=float) / 255
    dots = (nrng.random((H, W)) < soft * power).astype("uint8") * 255
    return ImageChops.lighter(Image.fromarray((soft * 110 * power).astype("uint8")), Image.fromarray(dots).filter(ImageFilter.GaussianBlur(0.7)))


def piece(words, face, size, x0, y0, width, top, bottom, edge=INK, shine=WHITE, deep=(18, 22), rim=None, n_drips=7, **how):
    """A full piece: cloud, block shadow, outline, filled letters cut apart by their own outlines, shine, drips."""
    im = layer()
    ls = letters(words, face, size, x0, y0, width, **how)
    body = joined(ls)
    fat = grow(body, 12)
    paint(im, halo(fat, 26, 0.5), rim or top)
    if rim:
        paint(im, grow(fat, 14), rim, spray=0.2)
    block = fat
    for i in range(0, max(deep) + 1, 4):
        block = ImageChops.lighter(block, ImageChops.offset(fat, int(deep[0] * i / max(deep)), int(deep[1] * i / max(deep))))
    paint(im, block, edge)
    for m in ls:
        paint(im, grow(m, 6), edge)
        paint(im, m, top, bottom, 0.35)
        lit = ImageChops.subtract(m, ImageChops.offset(m, 6, 7)).filter(ImageFilter.MinFilter(3))
        cut = Image.fromarray(((noise(60) > 0.42) * 255).astype("uint8"))
        paint(im, ImageChops.multiply(lit, cut), shine)
    paint(im, drips(body, n_drips), bottom)
    return im


def script(im, words, face, size, xy, color, turn=0.0, stroke=0, run=2):
    m = Image.new("L", (W, H))
    ImageDraw.Draw(m).text(xy, words, font=font(face, size), anchor="mm", fill=255, stroke_width=stroke)
    m = m.rotate(turn, Image.BICUBIC, center=xy)
    paint(im, halo(m, 7, 0.22), color)
    paint(im, m, color, spray=0.18)
    if run:
        paint(im, drips(m, run, (20, 70), (3, 5)), color)


def stroke(im, pts, color, width, run=3):
    m = Image.new("L", (W, H))
    d = ImageDraw.Draw(m)
    d.line(pts, fill=255, width=width, joint="curve")
    for x, y in pts:
        d.ellipse((x - width / 2, y - width / 2, x + width / 2, y + width / 2), fill=255)
    m = m.filter(ImageFilter.GaussianBlur(width * 0.12))
    paint(im, halo(m, width * 0.7, 0.45), color)
    paint(im, m, color, spray=0.2)
    paint(im, drips(m, run, (30, 130)), color)


def over(*ims):
    out = layer()
    for im in ims:
        out.alpha_composite(im)
    return out


def art(name):
    im = Image.open(ADS / name).convert("RGBA").resize((W, H), Image.LANCZOS)
    return im


def boar(height):
    """The boar's head cut from the crew's piece, its edges drawn again at the new size."""
    im = Image.open(ADS / "tag_rival.png").convert("RGBA").crop((8, 0, 208, 306))
    im = im.resize((int(200 * height / 306), height), Image.BICUBIC).filter(ImageFilter.GaussianBlur(height / 330))
    a = np.asarray(im, dtype=float)
    sharp = np.clip((a[..., 3] - 128) * 6 + 128, 0, 255)
    hh, ww = sharp.shape  # the first letter of the piece leans into the crop
    yy, xx = np.mgrid[0:hh, 0:ww]
    round_off = ((xx - ww * 0.5) / (ww * 0.44)) ** 2 + ((yy - hh * 0.45) / (hh * 0.53)) ** 2 > 1
    sharp[(xx > ww * 0.95) | ((xx > ww * 0.5) & (yy > hh * 0.45) & round_off) | ((xx < ww * 0.3) & (yy > hh * 0.9))] = 0
    pink = np.clip((a[..., 0] - 92) * 5 + 128, 0, 255) / 255
    return Image.fromarray((pink * 255).astype("uint8")), Image.fromarray(sharp.astype("uint8"))


def stamp(im, height, xy, color, back=INK):
    ink, shape = boar(height)
    for mask, c in ((shape, back), (ImageChops.multiply(ink, shape), color)):
        if c:
            m = Image.new("L", (W, H))
            m.paste(mask, xy)
            paint(im, m, c, spray=0.25)


def roller(im, box, tone):
    """A coat of whatever paint was left: straight passes with ragged ends, thin where the roller ran dry."""
    m = Image.new("L", (W, H))
    d = ImageDraw.Draw(m)
    x0, y0, x1, y1 = box
    y = y0
    while y < y1:
        d.rectangle((x0 + rng.randint(-60, 40), y + rng.randint(-5, 5), x1 + rng.randint(-90, 50), y + 92), fill=255)
        y += 84
    lanes = nrng.random((H, 1)) * 0.25 + np.asarray(Image.fromarray((nrng.random((H, 12)) * 255).astype("uint8")).resize((W, H), Image.BICUBIC), dtype=float) / 255 * 0.5
    thin = np.clip(0.72 + lanes * 0.5 - (noise(9) > 0.82) * 0.12, 0.6, 1.0)
    m = Image.fromarray((np.asarray(m) * thin).astype("uint8"))
    paint(im, m, tone, spray=0.22)
    paint(im, drips(m, 5, (16, 60)), tone)


def sheet(im, xy, size, turn, ground, draw):
    """One pasted poster: a page, wrinkled, with a torn corner."""
    w, h = size
    p = Image.new("RGBA", size, ground + (255,))
    draw(p, ImageDraw.Draw(p))
    a = np.asarray(p, dtype=float).copy()
    a[..., :3] *= (0.62 + 0.3 * noise(34, w, h) + 0.16 * noise(5, w, h))[..., None]
    hole = noise(40, w, h) * 0.6 + noise(9, w, h) * 0.25
    edge = np.minimum.reduce([np.arange(w)[None, :].repeat(h, 0), np.arange(w)[::-1][None, :].repeat(h, 0), np.arange(h)[:, None].repeat(w, 1) * 1.4, np.arange(h)[::-1][:, None].repeat(w, 1)]) / 60.0
    a[..., 3] = np.where(hole + np.clip(edge, 0, 1) * 0.6 > 0.4, 255, 0)
    p = Image.fromarray(np.clip(a, 0, 255).astype("uint8")).rotate(turn, Image.BICUBIC, expand=True)
    im.alpha_composite(p, xy)


def rival():
    own = art("tag_rival.png")
    out = [own]
    # 1 the boar over a fat throw-up
    im = piece("RZB", "Chango", 330, 500, 300, 790, WHITE, (250, 170, 220), MAG, WHITE, (20, 24), INK, squeeze=0.86, wobble=9)
    stamp(im, 520, (60, 40), MAG)
    out.append(im)
    # 2 the yard's name in rust
    out.append(piece("YARD HOGS", "Piedra", 400, 60, 285, 1260, (255, 196, 60), (232, 62, 20), INK, (255, 240, 190), (26, 26), None, squeeze=0.8, arch=-36))
    # 3 crossed out: his piece, and what they think of it
    im = art("tag_shoe.png")
    im.putalpha(im.getchannel("A").point(lambda v: int(v * 0.82)))
    im = over(im)
    stroke(im, [(110, 500), (520, 330), (1290, 90)], MAG, 40, 6)
    stroke(im, [(170, 90), (700, 300), (1260, 520)], MAG, 40, 6)
    script(im, "TOY", "SedgwickAveDisplay", 250, (1130, 330), WHITE, 9, 5, 4)
    out.append(im)
    # 4 half painted over, and signed again
    im = over(own)
    roller(im, (560, 60, 1290, 500), (88, 84, 80))
    script(im, "still here", "SedgwickAveDisplay", 170, (930, 290), MAG, 6, 3, 4)
    out.append(im)
    # 5 handstyles, one over the other
    im = layer()
    for words, face, size, xy, color, turn in [("Hog Life", "SedgwickAveDisplay", 210, (400, 180), WHITE, 5), ("RZB 214", "PermanentMarker", 120, (1080, 130), MAG, -4), ("snout crew", "Knewave", 130, (960, 330), (60, 214, 255), 4),
            ("NO TOYS", "PermanentMarker", 110, (330, 420), (255, 176, 40), -3), ("tusk", "SedgwickAveDisplay", 190, (720, 480), MAG, 8), ("Rat was here", "SedgwickAveDisplay", 90, (1140, 480), (150, 240, 90), -5)]:
        script(im, words, face, size, xy, color, turn, 2)
    stroke(im, [(610, 80), (660, 40), (690, 84), (730, 36), (764, 84), (806, 44), (800, 110), (616, 112), (610, 80)], (255, 200, 60), 10, 1)
    out.append(im)
    # 6 posters, pasted in a row and picked at
    im = layer()

    def bill(lines, color, boar_h=0):
        def draw(p, d):
            w, h = p.size
            y = 28
            for words, size, face in lines:
                f = font(face, size)
                while f.getlength(words) > w - 30:
                    size -= 4
                    f = font(face, size)
                d.text((w / 2, y), words, font=f, anchor="mt", fill=color)
                y += size + 14
            if boar_h:
                ink, shape = boar(boar_h)
                p.paste(Image.new("RGB", ink.size, color), ((w - ink.width) // 2, h - boar_h - 18), ImageChops.multiply(ink, shape))
        return draw
    pages = [((214, 198, 160), bill([("HOG PIT", 90, "NewRocker"), ("FRIDAY", 60, "PermanentMarker")], (30, 10, 14), 290)), ((230, 40, 120), bill([("RIDE", 120, "Chango"), ("OR", 60, "Chango"), ("PAY", 120, "Chango"), ("RAZORBACKS", 60, "Piedra")], INK)),
             ((40, 180, 190), bill([("LOST", 110, "LilitaOne"), ("ONE DRONE", 60, "LilitaOne"), ("answers to Kevin", 50, "PermanentMarker"), ("reward: brisket", 50, "PermanentMarker")], WHITE)), ((236, 180, 40), bill([("SCRAP", 110, "Piedra"), ("BOUGHT", 80, "Piedra"), ("NO QUESTIONS", 60, "LilitaOne")], INK, 200))]
    for i, x in enumerate((14, 246, 470, 700, 926, 1150)):
        ground, draw = pages[[0, 1, 2, 0, 3, 1][i]]
        sheet(im, (x, 24 + rng.randint(-10, 26)), (228, 520), rng.uniform(-2.6, 2.6), ground, draw)
    script(im, "RZB", "SedgwickAveDisplay", 260, (820, 330), INK, 7, 6, 4)
    out.append(im)
    # 7 and 8: they are not the only ones with a can
    im = piece("RIVER RATS", "LilitaOne", 330, 60, 310, 1240, (206, 255, 120), (20, 170, 84), (8, 30, 22), (246, 255, 220), (20, 26), (150, 60, 220), squeeze=0.82, wobble=8, arch=44)
    out.append(im)
    out.append(piece("CHROME KIN", "NewRocker", 330, 70, 290, 1180, (244, 246, 255), (96, 104, 150), INK, WHITE, (22, 22), (70, 190, 255), squeeze=0.86, wobble=4))
    # 9 the stencil: three heads and a notice
    im = layer()
    for i, x in enumerate((30, 290, 550)):
        stamp(im, 380 - i * 14, (x, 60 + i * 12), (WHITE, MAG, WHITE)[i], None)
    script(im, "OUR", "Chango", 170, (1130, 190), MAG, 0, 0, 5)
    script(im, "YARD", "Chango", 132, (1130, 380), WHITE, 0, 0, 5)
    out.append(im)
    return out


def shoe():
    blue, deep_blue, ice = (40, 170, 255), (10, 60, 220), (210, 244, 255)
    out = [art("tag_shoe.png")]
    out.append(piece("SHOE", "Chango", 380, 120, 300, 1140, WHITE, (120, 210, 255), deep_blue, WHITE, (22, 26), INK, squeeze=0.84, wobble=9))
    im = layer()
    script(im, "$hoe was here", "SedgwickAveDisplay", 216, (690, 230), blue, 5, 5, 6)
    script(im, "Dallas", "Knewave", 150, (1020, 440), ice, 4, 2, 3)
    stroke(im, [(90, 420), (330, 390), (640, 420), (780, 400)], blue, 16, 3)
    stroke(im, [(720, 360), (790, 400), (730, 446)], blue, 16, 1)
    out.append(im)
    im = over(art("tag_rival.png"))
    im.putalpha(im.getchannel("A").point(lambda v: int(v * 0.7)))
    im = over(im, piece("MONEY", "Piedra", 400, 130, 300, 1130, (120, 250, 255), deep_blue, INK, WHITE, (24, 24), None, squeeze=0.8))
    out.append(im)
    return out


def save(cells, cols, rows, size, name):
    out = Image.new("RGBA", size)
    for i, im in enumerate(cells):
        a = im.getchannel("A")
        frame = Image.new("L", (W, H))
        ImageDraw.Draw(frame).rectangle((10, 10, W - 11, H - 11), fill=255)  # clear border: neighbours never bleed in through the mips
        im.putalpha(ImageChops.multiply(a, frame))
        x0, x1 = round(size[0] * (i % cols) / cols), round(size[0] * (i % cols + 1) / cols)
        y0, y1 = round(size[1] * (i // cols) / rows), round(size[1] * (i // cols + 1) / rows)
        out.paste(im.resize((x1 - x0, y1 - y0), Image.LANCZOS), (x0, y0))
    out.save(ADS / name, optimize=True)


save(rival(), 2, 5, (2048, 2048), "tags_rival.png")
save(shoe(), 2, 2, (2048, 1024), "tags_shoe.png")
