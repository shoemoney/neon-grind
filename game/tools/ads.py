#!/usr/bin/env python3
"""python3 tools/ads.py [assets/tex/ads]   Draws the neon adverts of the city's own businesses (needs Pillow).
Line drawings and lettering only, in the fonts the game ships with, so nothing here has a source to credit."""
import math, sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

GAME = Path(__file__).resolve().parent.parent
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else GAME / "assets/tex/ads"
W, H, K = 1024, 572, 2
BIG, THIN = "BlackOpsOne-Regular.ttf", "ChakraPetch-Bold.ttf"


class Neon:
    def __init__(self, top, bottom, grid):
        self.im = Image.new("RGB", (W * K, H * K))
        d = ImageDraw.Draw(self.im)
        for y in range(H * K):
            t = y / (H * K)
            d.line([(0, y), (W * K, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
        for x in range(0, W * K, 64 * K):
            d.line([(x, 0), (x, H * K)], fill=grid, width=K)
        for y in range(0, H * K, 64 * K):
            d.line([(0, y), (W * K, y)], fill=grid, width=K)

    def _glow(self, mask, color, core=0.72):
        """mask: the tube itself. Halo wide and near, then the tube, then its hot middle."""
        for radius, power in ((26, 0.75), (9, 0.6)):
            halo = mask.filter(ImageFilter.GaussianBlur(radius * K / 2)).point(lambda v: min(255, int(v * power * 1.6)))
            self.im = ImageChops.screen(self.im, Image.composite(Image.new("RGB", mask.size, color), Image.new("RGB", mask.size), halo))
        self.im.paste(Image.new("RGB", mask.size, color), mask=mask)
        hot = mask.filter(ImageFilter.MinFilter(5)).filter(ImageFilter.GaussianBlur(1.5 * K)).point(lambda v: int(v * core))
        self.im.paste(Image.new("RGB", mask.size, tuple(min(255, c + 170) for c in color)), mask=hot)

    def lines(self, paths, color, width=7):
        m = Image.new("L", self.im.size)
        d = ImageDraw.Draw(m)
        for path in paths:
            p = [(x * K, y * K) for x, y in path]
            d.line(p, fill=255, width=width * K, joint="curve")
            for x, y in (p[0], p[-1]):
                r = width * K / 2
                d.ellipse((x - r, y - r, x + r, y + r), fill=255)
        self._glow(m, color)

    def text(self, xy, words, size, color, font=BIG, fit=None, outline=0):
        f = ImageFont.truetype(str(GAME / "assets/fonts" / font), size * K)
        while fit and f.getlength(words) > fit * K:
            size -= 2
            f = ImageFont.truetype(str(GAME / "assets/fonts" / font), size * K)
        m = Image.new("L", self.im.size)
        d = ImageDraw.Draw(m)
        d.text((xy[0] * K, xy[1] * K), words, font=f, anchor="mm", fill=0 if outline else 255, stroke_width=outline * K, stroke_fill=255)
        if outline:
            d.text((xy[0] * K, xy[1] * K), words, font=f, anchor="mm", fill=0)
        self._glow(m, color, 0.5)

    def save(self, name):
        self.im.resize((W, H), Image.LANCZOS).save(OUT / f"{name}.png", optimize=True)


def curve(*pts, n=14):
    """Smooth line through the points."""
    p = [pts[0], *pts, pts[-1]]
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1:i + 3]
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t * t + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t ** 3) for j in (0, 1)))
    return out + [pts[-1]]


def ring(x, y, rx, ry=None, a=0.0, b=360.0, n=40):
    ry = ry or rx
    return [(x + rx * math.cos(math.radians(a + (b - a) * i / n)), y + ry * math.sin(math.radians(a + (b - a) * i / n))) for i in range(n + 1)]


def catfish():
    a = Neon((4, 26, 34), (2, 8, 14), (6, 40, 48))
    ice, warm = (90, 235, 255), (255, 176, 64)
    a.lines([curve((214, 238), (300, 168), (450, 142), (620, 164), (742, 226), (836, 236)), curve((214, 238), (300, 306), (450, 336), (620, 318), (742, 258), (836, 236)),
             curve((830, 236), (880, 176), (924, 158), (900, 236), (924, 316), (880, 300), (830, 236))], ice, 8)
    a.lines([curve((440, 142), (500, 82), (560, 84), (548, 150)), curve((430, 246), (490, 290), (560, 292), (500, 240)), curve((352, 168), (376, 236), (352, 308))], ice, 6)
    a.lines([curve((226, 250), (160, 262), (112, 316), (78, 306)), curve((224, 262), (190, 306), (164, 356), (120, 366)), curve((226, 226), (170, 196), (128, 150), (88, 164))], warm, 6)
    a.lines([ring(292, 222, 15)], warm, 7)
    a.text((512, 424), "CATFISH", 122, warm, fit=560)
    a.text((512, 514), "COLD STORAGE  //  WE KEEP THINGS", 42, ice, THIN, fit=880)
    a.save("ad_catfish")


def rodeo():
    a = Neon((52, 12, 6), (14, 4, 10), (74, 22, 12))
    hot, gold = (255, 84, 44), (255, 206, 84)
    # a bull's head made of machine plates
    a.lines([curve((420, 176), (330, 178), (262, 120), (270, 40)), curve((420, 212), (300, 224), (212, 140), (270, 40)),
             curve((604, 176), (694, 178), (762, 120), (754, 40)), curve((604, 212), (724, 224), (812, 140), (754, 40))], gold, 7)
    a.lines([[(420, 170), (604, 170), (632, 214), (576, 330), (548, 366), (476, 366), (448, 330), (392, 214), (420, 170)], [(448, 330), (576, 330)], [(512, 170), (512, 300)]], hot, 8)
    a.lines([[(430, 226), (486, 244)], [(594, 226), (538, 244)], ring(490, 348, 8), ring(534, 348, 8)], gold, 8)
    a.text((512, 432), "ROBO RODEO", 112, gold, fit=800)
    a.text((512, 518), "SATURDAYS  //  HOLD ON TO SOMETHING", 40, hot, THIN, fit=880)
    a.save("ad_rodeo")


def armadillo():
    a = Neon((10, 14, 48), (26, 8, 40), (24, 26, 78))
    pink, green = (255, 96, 190), (120, 255, 170)
    shell = ring(560, 262, 170, 128, 180, 360)
    a.lines([shell + [shell[0]]], pink, 8)
    a.lines([ring(560, 262, 170 * k, 128, 180, 360) for k in (0.66, 0.33)] + [[(560, 134), (560, 262)]], pink, 5)
    a.lines([curve((392, 250), (330, 214), (286, 246), (226, 288), (300, 288), (398, 262)), curve((330, 216), (336, 176), (356, 214)), curve((728, 258), (800, 262), (866, 214)),
             curve((450, 264), (440, 304), (420, 306)), curve((520, 264), (516, 304), (496, 306)), curve((620, 264), (626, 304), (646, 306)), curve((686, 264), (696, 304), (718, 306))], pink, 7)
    a.lines([ring(296, 252, 5), ring(180, 96, 44, None, 60, 300), curve((202, 134), (166, 96), (202, 58))], green, 6)
    a.text((512, 384), "THE ARMADILLO", 100, pink, fit=860)
    a.text((512, 466), "MOTEL  //  ROLL UP, ROLL IN", 46, green, THIN, fit=820)
    a.text((512, 526), "NO VACANCY SINCE 2071", 30, (255, 214, 120), THIN)
    a.save("ad_armadillo")


def dental():
    a = Neon((44, 6, 14), (12, 2, 8), (72, 12, 22))
    gold, red = (255, 200, 80), (255, 60, 66)
    a.lines([curve((248, 180), (214, 116), (262, 70), (330, 92), (398, 70), (446, 116), (412, 180), (398, 250), (384, 330), (352, 330), (344, 252), (316, 252), (308, 330), (276, 330), (262, 250), (248, 180))], gold, 9)
    a.lines([curve((272, 122), (290, 100), (316, 108)), [(472, 84), (472, 124)], [(452, 104), (492, 104)], [(196, 224), (196, 252)], [(182, 238), (210, 238)]], (255, 240, 200), 6)
    a.text((690, 140), "VOSS", 132, gold, fit=440)
    a.text((690, 246), "DENTAL", 104, red, fit=440)
    a.text((512, 420), "SMILE. IT'S MANDATORY.", 74, gold, fit=900)
    a.text((512, 508), "GOLD FILLINGS  //  SILVER TONGUES", 40, red, THIN, fit=880)
    a.save("ad_dental")


def bowl():
    """The hologram over Neon Row's gate: added as light, so black is clear. Square."""
    global W, H
    W = H = 1024
    a = Neon((0, 0, 0), (0, 0, 0), (0, 0, 0))
    red, gold = (255, 70, 60), (255, 190, 80)
    a.lines([[(150, 560), (874, 560)], curve((158, 560), (200, 730), (350, 870), (512, 880), (674, 870), (824, 730), (866, 560)), [(390, 884), (400, 940), (624, 940), (634, 884)]], red, 16)
    a.lines([curve((180, 560), (230, 500), (290, 552), (350, 492), (410, 552), (470, 492), (530, 552), (590, 492), (650, 552)), curve((214, 640), (360, 700), (512, 712), (664, 700), (810, 640))], gold, 12)
    a.lines([[(600, 540), (806, 120)], [(690, 540), (880, 160)]], gold, 14)
    a.lines([curve((x, 440), (x - 50, 360), (x + 30, 280), (x - 40, 180), (x + 20, 90)) for x in (260, 390, 520)], (255, 236, 214), 11)
    a.save("holo_bowl")


def lost():
    """Upright, for bus stops."""
    global W, H
    W, H = 576, 1032
    a = Neon((14, 34, 30), (4, 12, 12), (18, 48, 42))
    mint, warm = (110, 255, 200), (255, 186, 76)
    a.text((288, 116), "LOST", 150, warm, fit=440)
    for x in (120, 456):
        a.lines([ring(x, 330, 70, 18), [(x, 330), (x, 378)]], mint, 7)
    a.lines([[(120, 378), (218, 402)], [(456, 378), (358, 402)], [(218, 372), (358, 372), (386, 410), (358, 470), (218, 470), (190, 410), (218, 372)], [(232, 470), (208, 530)], [(344, 470), (368, 530)]], mint, 8)
    a.lines([ring(252, 418, 16), ring(324, 418, 16), curve((254, 452), (288, 442), (322, 452))], warm, 6)
    a.text((288, 616), "DRONE", 116, mint, fit=440)
    a.text((288, 716), "ANSWERS TO KEVIN", 44, warm, THIN, fit=480)
    a.text((288, 780), "AFRAID OF RAIN", 44, warm, THIN, fit=480)
    a.text((288, 900), "REWARD:", 52, mint, THIN)
    a.text((288, 960), "HALF A BRISKET", 52, mint, THIN, fit=480)
    a.save("ad_lost")


for draw in (catfish, rodeo, armadillo, dental, bowl, lost):
    draw()
