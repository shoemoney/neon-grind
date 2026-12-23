#!/usr/bin/env python3
"""Reads the outlines of the logo off assets/tex/logo.png and writes intro/logo_shape.gd: what intro/studio.gd is built from.

    uv run --no-project --with numpy --with opencv-python-headless python intro/logo_shape.py

Points are pixels of the 1024 px picture. The field is the inside of the frame, which the S covers in part."""
from pathlib import Path
import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
a = cv2.imread(str(HERE.parent / "assets/tex/logo.png"), cv2.IMREAD_UNCHANGED).astype(int)
b, g, r, alpha = (a[..., i] for i in range(4))
UP = 4 # finer than the pixels: a drawn edge is a grey ramp, and where it crosses the middle is the line


def outlines(soft, least, blur, eps):
    big = cv2.GaussianBlur(cv2.resize(soft.astype(np.float32), None, fx=UP, fy=UP, interpolation=cv2.INTER_CUBIC), (0, 0), blur)
    found, _ = cv2.findContours((big > 0.5).astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    found = sorted((c for c in found if cv2.contourArea(c) >= least * UP * UP), key=cv2.contourArea, reverse=True)
    return [cv2.approxPolyDP(calm(c[:, 0].astype(np.float32))[:, None], eps * UP, True)[:, 0] / UP for c in found]


def calm(p, far=26, reach=14):
    """The steps of the pixels go, corners stay where they are."""
    a, b = p - np.roll(p, far, 0), np.roll(p, -far, 0) - p
    turn = np.abs(np.arctan2(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0], (a * b).sum(1)))
    corner = np.convolve(np.r_[turn[-far:], turn, turn[:far]] > .55, np.ones(2 * reach + 1), "same")[far:-far] > 0
    k = np.ones(2 * reach + 1) / (2 * reach + 1)
    soft = np.stack([np.convolve(np.r_[p[-reach:, i], p[:, i], p[:reach, i]], k, "valid") for i in (0, 1)], 1)
    return np.where(corner[:, None], p, soft).astype(np.float32)


blue = np.clip((b - r - 20) / 50.0, 0, 1) * (alpha > 128)
dark = np.clip((60 - np.maximum(np.maximum(r, g), b)) / 50.0, 0, 1) * (alpha > 235)
solid = cv2.morphologyEx((dark > 0.5).astype(np.uint8), cv2.MORPH_OPEN, np.ones((11, 11), np.uint8))
dark = dark * cv2.dilate(solid, np.ones((9, 9), np.uint8)) # without the thin shadows


def text(p):
    return "PackedVector2Array([" + ", ".join(f"Vector2({x:.2f}, {y:.2f})" for x, y in p) + "])"


s = outlines(blue, 20000, 7, 0.12)[0]
frame = outlines(dark, 1500, 5, 1.7)
print("S", len(s), "points, frame", [len(f) for f in frame])
(HERE / "logo_shape.gd").write_text(
    "extends RefCounted\n## The outlines of the logo, in pixels of assets/tex/logo.png. Written by intro/logo_shape.py.\n"
    + "static func letter() -> PackedVector2Array:\n\treturn " + text(s) + "\n\n\nstatic func frame() -> Array[PackedVector2Array]:\n\treturn [" + ",\n\t\t".join(text(f) for f in frame) + "]\n")
