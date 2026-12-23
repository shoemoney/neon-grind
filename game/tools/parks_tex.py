"""python3 tools/parks_tex.py [name ...] : draws the park decals into assets/tex/parks/ (arena floor, Cut grime, ground wear)."""
import math
import os
import sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(GAME, "assets/tex/parks")
FONT = os.path.join(GAME, "assets/fonts/BlackOpsOne-Regular.ttf")
rng = np.random.default_rng(7)


def noise(w, h, scale, octaves=4):
    out = np.zeros((h, w), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        s = max(1, int(scale / 2 ** o))
        small = rng.random((h // s + 2, w // s + 2)).astype(np.float32)
        layer = Image.fromarray((small * 255).astype(np.uint8)).resize(((w // s + 2) * s, (h // s + 2) * s), Image.BICUBIC)
        out += np.asarray(layer, np.float32)[:h, :w] / 255.0 * amp
        total += amp
        amp *= 0.55
    return out / total


def save(name, rgb, alpha=None):
    a = np.clip(rgb, 0, 255).astype(np.uint8)
    if alpha is not None:
        a = np.dstack([a, np.clip(alpha * 255, 0, 255).astype(np.uint8)])
    Image.fromarray(a).save(os.path.join(OUT, name + ".png"))


def flat(w, h, colour):
    return np.ones((h, w, 3), np.float32) * np.array(colour, np.float32)


def text(d, xy, s, size, fill, anchor="mm"):
    d.text(xy, s, font=ImageFont.truetype(FONT, size), fill=fill, anchor=anchor)


# ------------------------------------------------------------------ Voss arena floor

def voss():
    n = 2048
    s = 4  # supersample for the linework
    line = Image.new("L", (n * 2, n * 2), 0)
    d = ImageDraw.Draw(line)
    c = n
    u = (n * 2) / 31.0  # pixels per metre over a 31 m square

    def pt(x, z):
        return (c + x * u, c + z * u)

    def ring(r, w):
        d.ellipse([pt(-r, -r), pt(r, r)], outline=255, width=max(1, int(w * u * 1.7)))

    def path(points, w, closed=True):
        p = [pt(*q) for q in points]
        if closed:
            p.append(p[0])
        d.line(p, fill=255, width=max(1, int(w * u * 1.7)), joint="curve")

    for r, w in [(15.0, 0.11), (14.72, 0.025), (13.2, 0.04), (9.4, 0.08), (9.15, 0.025), (8.2, 0.03)]:
        ring(r, w)
    for i in range(72):
        a = math.tau * i / 72
        r0 = 13.2 if i % 6 else 12.2
        path([(math.cos(a) * r0, math.sin(a) * r0), (math.cos(a) * 14.72, math.sin(a) * 14.72)], 0.07 if i % 6 == 0 else 0.025, False)
    for i in range(12):  # lozenges between the rings
        a = math.tau * (i + 0.5) / 12
        ca, sa = math.cos(a), math.sin(a)
        path([(ca * 11.9, sa * 11.9), (ca * 10.9 - sa * 0.45, sa * 10.9 + ca * 0.45), (ca * 9.9, sa * 9.9), (ca * 10.9 + sa * 0.45, sa * 10.9 - ca * 0.45)], 0.04)
    # crest: a great V in triple line, a three point crown, a fanged jaw
    for k, w in [(0.0, 0.11), (0.34, 0.035), (0.6, 0.02)]:
        path([(-5.6 + k * 1.5, -2.4 + k * 0.6), (-3.5 - k * 0.9, -2.4 + k * 0.6), (0, 3.6 - k * 2.0), (3.5 + k * 0.9, -2.4 + k * 0.6), (5.6 - k * 1.5, -2.4 + k * 0.6), (0, 6.6 - k * 2.0)], w)
    path([(-3.2, -3.1), (-3.6, -5.6), (-1.7, -4.2), (0, -6.6), (1.7, -4.2), (3.6, -5.6), (3.2, -3.1)], 0.1)
    path([(-2.75, -3.45), (-3.0, -4.75), (-1.55, -3.7), (0, -5.75), (1.55, -3.7), (3.0, -4.75), (2.75, -3.45)], 0.025)
    path([(-3.2, -3.1), (3.2, -3.1), (3.0, -2.55), (-3.0, -2.55)], 0.05)
    for x, z in [(-3.6, -5.9), (0, -6.95), (3.6, -5.9)]:
        path([(x, z - 0.32), (x + 0.24, z), (x, z + 0.32), (x - 0.24, z)], 0.05)
    for i in range(7):
        x = -1.8 + i * 0.6
        path([(x - 0.26, -2.55), (x, -1.7 + 0.25 * (i % 2)), (x + 0.26, -2.55)], 0.04, False)
    for k in range(9):  # hatching inside the V arms
        t = k / 9.0
        for sgn in (-1, 1):
            path([(sgn * (5.0 - 4.6 * t), -2.1 + 7.2 * t), (sgn * (3.6 - 3.4 * t), -2.1 + 5.0 * t)], 0.018, False)
    text(d, pt(0, 8.1) if False else pt(0, 7.6), "V O S S", int(0.95 * u), 255)
    motto = "EVERYTHING  SKATES  FOR  A  FEE  \u2022  VOSS HOLDINGS  \u2022  "
    for i, ch in enumerate(motto):
        a = math.tau * i / len(motto) - math.pi / 2
        tile = Image.new("L", (int(1.2 * u), int(1.2 * u)), 0)
        text(ImageDraw.Draw(tile), (tile.width / 2, tile.height / 2), ch, int(0.62 * u), 255)
        tile = tile.rotate(-math.degrees(a + math.pi / 2), Image.BICUBIC)
        x, y = pt(math.cos(a) * 8.75, math.sin(a) * 8.75)
        line.paste(255, (int(x - tile.width / 2), int(y - tile.height / 2)), tile)
    mask = np.asarray(line.resize((n, n), Image.LANCZOS), np.float32) / 255.0

    # dark marble with veins and slab joints
    base = noise(n, n, 256, 5)
    warp = noise(n, n, 160, 4) * 9.0 + noise(n, n, 40, 3) * 2.0
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    vein = np.clip(1.0 - np.abs(np.sin((x * 0.006 + y * 0.0035) + warp * 1.7)) * 9.0, 0, 1) * noise(n, n, 200, 3)
    fine = np.clip(1.0 - np.abs(np.sin((x * 0.011 - y * 0.008) + warp * 3.1)) * 14.0, 0, 1) * noise(n, n, 90, 3)
    marble = flat(n, n, (26, 24, 30)) * (0.75 + base[..., None] * 0.55) + vein[..., None] * np.array((40, 36, 38)) + fine[..., None] * np.array((18, 15, 18))
    joint = ((x % 256 < 2) | (y % 256 < 2)).astype(np.float32)
    marble *= 1.0 - joint[..., None] * 0.45
    # engraving shadow, then worn brushed gold in the groove
    shadow = np.roll(np.roll(mask, 3, 0), 3, 1)
    marble *= 1.0 - np.clip(shadow - mask, 0, 1)[..., None] * 0.65
    brush = noise(n, n, 6, 2) * 0.35 + noise(n, n, 70, 3) * 0.65
    wear = np.clip((noise(n, n, 120, 4) - 0.28) * 3.2, 0.45, 1.0)
    gold = flat(n, n, (226, 178, 92)) * (0.68 + brush[..., None] * 0.7)
    m = (mask * wear)[..., None]
    rgb = marble * (1 - m) + gold * m
    scuff = noise(n, n, 24, 4)
    rgb *= 1.0 - np.clip((scuff - 0.62) * 2.0, 0, 0.3)[..., None]
    r = np.hypot(x - n / 2, y - n / 2) / (n / 31.0)
    alpha = np.clip((15.35 - r) * 10.0, 0, 1)
    save("voss", rgb, alpha)
    # R = metallic, G = roughness
    mr = np.zeros((n, n, 3), np.float32)
    mr[..., 0] = m[..., 0] * 170
    mr[..., 1] = 80 + base * 70 + m[..., 0] * 30 + np.clip(scuff - 0.55, 0, 1) * 160
    save("voss_mr", mr)


# ------------------------------------------------------------------ the Cut

def stain():
    w, h = 512, 768
    a = np.zeros((h, w), np.float32)
    for _ in range(46):
        x = int(rng.integers(20, w - 20))
        width = float(rng.uniform(3, 26))
        length = float(rng.uniform(0.25, 1.0)) * h
        xs = np.arange(w)[None, :]
        ys = np.arange(h)[:, None]
        wob = noise(1, h, 40, 3)[:, 0:1] * 18 - 9
        body = np.exp(-(((xs - x - wob) / (width * (1.0 - 0.6 * np.clip(ys / length, 0, 1)) + 1)) ** 2))
        fade = np.clip(1.0 - ys / length, 0, 1) ** 0.6
        a = np.maximum(a, body * fade * rng.uniform(0.35, 0.85))
    a *= 0.55 + noise(w, h, 30, 4) * 0.9
    a *= np.clip(np.minimum(np.arange(w), w - 1 - np.arange(w)) / 40.0, 0, 1)[None, :]
    save("stain", flat(w, h, (20, 17, 15)) * (0.7 + noise(w, h, 80)[..., None] * 0.7), np.clip(a, 0, 0.82))


def silt():
    w, h = 1024, 128
    ys = np.arange(h)[:, None].astype(np.float32)
    a = np.zeros((h, w), np.float32)
    for y0, th, k in [(26, 7, 0.75), (52, 3, 0.55), (68, 14, 0.4), (98, 4, 0.6), (112, 20, 0.5)]:
        wob = noise(w, 1, 90, 4)[0:1, :] * 22 - 11
        a = np.maximum(a, np.exp(-(((ys - y0 - wob) / th) ** 2)) * k)
    a *= 0.4 + noise(w, h, 18, 4) * 1.1
    save("silt", flat(w, h, (112, 98, 72)) * (0.6 + noise(w, h, 40)[..., None] * 0.8), np.clip(a, 0, 0.75))


def blob(n, scale, edge):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    r = np.hypot(x - n / 2, y - n / 2) / (n / 2)
    return np.clip((edge - r - (noise(n, n, scale, 4) - 0.5) * 1.1) * 6.0, 0, 1)


def puddle():
    n = 512
    a = blob(n, 90, 0.68)
    rim = np.clip(a * (1 - a) * 4, 0, 1)
    rgb = flat(n, n, (9, 14, 20)) + rim[..., None] * np.array((60, 66, 74))
    save("puddle", rgb, a * 0.88)


def moss():
    w, h = 1024, 192
    ys = np.linspace(0, 1, h)[:, None]
    ragged = noise(w, h, 36, 5)
    a = np.clip((ys - 0.25 - (ragged - 0.5) * 1.5) * 3.0, 0, 1) * np.clip(noise(w, h, 7, 3) * 2.2 - 0.35, 0, 1)
    mix = noise(w, h, 60, 4)[..., None]
    rgb = flat(w, h, (30, 62, 26)) * (1 - mix) + flat(w, h, (70, 96, 36)) * mix
    save("moss", rgb * (0.5 + noise(w, h, 5, 2)[..., None]), a * 0.92)


def weather(img, keep=0.72):
    """Fade and chip a painted mural."""
    a = np.asarray(img, np.float32)
    h, w = a.shape[:2]
    chips = np.clip((noise(w, h, 48, 5) - 0.27) * 4.0, 0.25, 1.0)
    streak = 1.0 - np.clip(noise(w, 1, 14, 3)[0] - 0.55, 0, 1)[None, :] * 1.2 * np.linspace(0.3, 1, h)[:, None]
    rgb = a[..., :3] * (0.7 + noise(w, h, 130)[..., None] * 0.55)
    return rgb, a[..., 3] / 255.0 * chips * streak * keep


def murals():
    w, h = 1024, 440
    # a: Dallas skyline at dusk with the reunion ball
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([16, 16, w - 16, h - 16], 24, fill=(36, 58, 96, 255))
    d.pieslice([w / 2 - 210, 90, w / 2 + 210, 510], 180, 360, fill=(214, 112, 58, 255))
    x = 60
    while x < w - 90:
        bw, bh = int(rng.integers(34, 90)), int(rng.integers(90, 270))
        d.rectangle([x, h - 30 - bh, x + bw, h - 30], fill=(16, 22, 40, 255))
        for yy in range(h - 20 - bh, h - 50, 22):
            for xx in range(x + 7, x + bw - 8, 15):
                if rng.random() < 0.25:
                    d.rectangle([xx, yy, xx + 6, yy + 10], fill=(232, 196, 110, 255))
        x += bw + int(rng.integers(2, 20))
    d.rectangle([772, 130, 788, h - 30], fill=(24, 30, 52, 255))
    d.ellipse([730, 60, 830, 160], outline=(96, 190, 230, 255), width=9)
    for k in range(-2, 3):
        d.line([730 + abs(k) * 6, 110 + k * 20, 830 - abs(k) * 6, 110 + k * 20], fill=(96, 190, 230, 255), width=4)
    text(d, (w / 2, 70), "DEEP ELLUM FOREVER", 54, (226, 218, 196, 255))
    save("mural_a", *weather(img))
    # b: the longhorn and a slogan
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([16, 16, w - 16, h - 16], 24, fill=(150, 48, 62, 255))
    for i in range(18):
        a = math.tau * i / 18
        d.polygon([(250, 220), (250 + 420 * math.cos(a), 220 + 420 * math.sin(a)), (250 + 420 * math.cos(a + 0.17), 220 + 420 * math.sin(a + 0.17))], fill=(172, 66, 70, 255))
    bone = (222, 208, 176, 255)
    d.polygon([(195, 190), (305, 190), (284, 330), (250, 372), (216, 330)], fill=bone)
    for s in (-1, 1):
        d.line([(250 + s * 52, 200), (250 + s * 120, 196), (250 + s * 170, 160), (250 + s * 176, 100)], fill=bone, width=26, joint="curve")
        d.ellipse([250 + s * 34 - 15, 226, 250 + s * 34 + 15, 252], fill=(60, 20, 30, 255))
    text(d, (690, 140), "RIDE THE", 96, bone)
    text(d, (690, 250), "TRINITY", 128, (240, 186, 76, 255))
    text(d, (690, 350), "SINCE 2051", 46, bone)
    d.rectangle([0, 0, w, 14], fill=(0, 0, 0, 0))
    mask = img.getchannel("A")
    frame = Image.new("L", (w, h), 0)
    ImageDraw.Draw(frame).rounded_rectangle([16, 16, w - 16, h - 16], 24, fill=255)
    img.putalpha(ImageChops.multiply(mask, frame))
    save("mural_b", *weather(img))
    # c: razorback silhouette, "the drain belongs to us"
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([16, 16, w - 16, h - 16], 24, fill=(52, 46, 58, 255))
    boar = [(90, 300), (70, 250), (130, 190), (170, 90), (222, 160), (330, 140), (470, 150), (560, 205), (610, 210), (600, 290), (540, 305), (480, 275), (440, 345), (300, 372), (150, 352)]
    d.polygon(boar, fill=(196, 44, 118, 255))
    d.polygon([(478, 272), (522, 250), (548, 196), (528, 196), (500, 232), (462, 250)], fill=(226, 214, 196, 255))
    d.polygon([(372, 196), (420, 202), (392, 224)], fill=(30, 20, 30, 255))
    for i in range(9):
        d.polygon([(180 + i * 34, 150 - i), (196 + i * 34, 96 + i * 4), (214 + i * 34, 150)], fill=(196, 44, 118, 255))
    text(d, (806, 160), "OUR", 104, (226, 214, 196, 255))
    text(d, (806, 270), "DRAIN", 104, (226, 60, 132, 255))
    save("mural_c", *weather(img, 0.7))


def stencils():
    # one atlas, 2 x 4 cells
    w, h = 1024, 1024
    img = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(img)
    labels = ["TR-01", "TR-02", "OUTFALL 7", "TR-04", "DEPTH 5M", "TR-06", "NO DUMPING", "TR-08"]
    for i, s in enumerate(labels):
        cx, cy = 256 + 512 * (i % 2), 128 + 256 * (i // 2)
        text(d, (cx, cy), s, 110 if len(s) < 7 else 70, 255)
        d.rectangle([cx - 230, cy - 95, cx + 230, cy - 85], fill=255)
        d.rectangle([cx - 230, cy + 85, cx + 230, cy + 95], fill=255)
    for x in range(0, w, 58):  # stencil bridges
        d.rectangle([x, 0, x + 5, h], fill=0)
    a = np.asarray(img, np.float32) / 255.0
    a *= np.clip((noise(w, h, 26, 4) - 0.28) * 3.0, 0, 1)
    save("stencils", flat(w, h, (214, 190, 120)), a * 0.8)


# ------------------------------------------------------------------ ground wear

def patch():
    n = 512
    img = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(img)
    d.polygon([(46, 70), (300, 44), (470, 96), (452, 430), (250, 466), (62, 420)], fill=255)
    a = np.asarray(img.filter(ImageFilter.GaussianBlur(1.5)), np.float32) / 255.0
    edge = np.clip(np.asarray(img.filter(ImageFilter.FIND_EDGES).filter(ImageFilter.MaxFilter(7)), np.float32) / 255.0, 0, 1)
    rgb = flat(n, n, (66, 66, 76)) * (0.7 + noise(n, n, 20, 4)[..., None] * 0.7) * (1.0 - edge[..., None] * 0.6)
    save("patch", rgb, np.clip(a * 0.72 + edge * 0.6, 0, 0.85))


def tyre():
    w, h = 1024, 256
    a = np.zeros((h, w), np.float32)
    x = np.arange(w)[None, :].astype(np.float32)
    y = np.arange(h)[:, None].astype(np.float32)
    bend = 70 * np.sin(x / w * math.pi * 1.15) + 40
    for off in (0, 76):
        dist = y - (30 + off + bend * 0.8)
        band = np.exp(-((dist / 15.0) ** 4))
        tread = 0.65 + 0.35 * np.sin(x * 0.19 + dist * 0.35)
        a = np.maximum(a, band * tread)
    a *= np.clip(np.sin(x / w * math.pi), 0, 1) ** 0.5 * (0.35 + noise(w, h, 40, 4))
    save("tyre", flat(w, h, (8, 8, 10)), np.clip(a * 0.8, 0, 0.75))


def cracks():
    n = 512
    img = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(img)

    def walk(p, a, steps, w):
        for i in range(steps):
            a += rng.uniform(-0.55, 0.55)
            q = (p[0] + math.cos(a) * 17, p[1] + math.sin(a) * 17)
            d.line([p, q], fill=255, width=max(1, int(w * (1 - i / steps)) + 1))
            if rng.random() < 0.09 and w > 1:
                walk(q, a + rng.choice([-1.1, 1.1]), steps // 2, w - 1)
            p = q

    for k in range(3):
        walk((n / 2, n / 2), k * 2.1 + 0.4, 15, 4)
    a = np.asarray(img.filter(ImageFilter.GaussianBlur(0.6)), np.float32) / 255.0
    save("cracks", flat(n, n, (10, 10, 14)), a * 0.85)


def scuff():
    """Bundles of black wheel streaks running up a bank, thinning toward the top. Image top = top of the bank."""
    w, h = 512, 768
    x = np.arange(w)[None, :].astype(np.float32)
    y = np.arange(h)[:, None].astype(np.float32) / h
    a = np.zeros((h, w), np.float32)
    for k in range(34):
        c = rng.normal(w / 2, w * 0.17)
        top = rng.uniform(0.02, 0.6)
        lean, bow, width = rng.uniform(-70, 70), rng.uniform(-60, 60), rng.uniform(2.0, 6.5)
        line = c + lean * (1 - y) + bow * np.sin(y * math.pi)
        fade = np.clip((y - top) * 5, 0, 1) * np.clip((1.02 - y) * 9, 0, 1)
        a = np.maximum(a, np.exp(-(((x - line) / width) ** 2)) * fade * rng.uniform(0.3, 0.9))
    foot = np.clip(1.0 - np.abs(y - 0.9) * 9, 0, 1) * np.clip(1.0 - np.abs(x / w - 0.5) * 2.3, 0, 1)
    a = np.maximum(a, foot * noise(w, h, 60, 5) * 0.7)
    a *= 0.35 + noise(w, h, 30, 4)
    save("scuff", flat(w, h, (9, 9, 12)), np.clip(a * 0.85, 0, 0.72))


ALL = (voss, stain, silt, puddle, moss, murals, stencils, patch, tyre, cracks, scuff)
os.makedirs(OUT, exist_ok=True)
for fn in ALL:
    if len(sys.argv) < 2 or fn.__name__ in sys.argv[1:]:
        fn()
print("ok", sorted(os.listdir(OUT)))
