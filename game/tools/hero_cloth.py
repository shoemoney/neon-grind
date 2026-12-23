"""Where the hero's clothes fold and where his leather is worn, as fields over the body in metres: tools/hero_detail.py
turns them into relief, shine and colour. Everything is placed from his own joints, so it lies where he bends."""
import numpy as np

from hero_detail import smoothstep
from hero_skin import noise

KNEE, ANKLE, HIP = (0.150, 0.495, 0.0), (0.165, 0.126, 0.018), (0.099, 0.835, 0.018)
ELBOW, SHOULDER, HAND = (0.365, 1.204, 0.046), (0.171, 1.413, 0.057), (0.524, 1.051, -0.043)


def limb(q, joint, above, below, inner):
    """Along the limb from the joint (m, down positive), and how far a point lies on the side the joint folds to, -1..1."""
    joint, above, below, inner = (np.array(v, float) for v in (joint, above, below, inner))
    way = below - above
    way /= np.linalg.norm(way)
    r = q - joint
    t = r @ way
    r = r - t[:, None] * way
    inner = inner - way * (inner @ way)
    return t, (r @ inner) / (np.linalg.norm(r, axis=1) * np.linalg.norm(inner) + 1e-6), np.linalg.norm(q - joint, axis=1)


def ridge(phase, sharp=1.6):
    """Folds are round on top and pinched in the valley."""
    return (0.5 + 0.5 * np.cos(2 * np.pi * phase)) ** (1 / sharp)


def folds(p):
    """(height in metres, 0..1 how much it is folded here): trousers and jacket together, cut by the caller to cloth and leather."""
    p = p.astype(np.float64)
    q = p * np.array([1.0, 1.0, 1.0])
    left = p[:, 0] < 0
    q[:, 0] = np.abs(p[:, 0])
    y, z = p[:, 1], p[:, 2]
    n1 = noise(p, 0.045, 101) - 0.5
    n2 = noise(p, 0.016, 102) - 0.5
    h = np.zeros(len(p))

    # the hollow of the knee: rings that run together at the sides; in front the cloth is drawn over the cap
    t, inside, far = limb(q, KNEE, HIP, ANKLE, (0, 0, 1))
    leg = (y < 0.8) & (far < 0.2)
    fan = 0.40 + 0.60 * np.clip(inside, 0, 1)
    h += leg * 0.0034 * ridge(t / (0.030 * fan) + n1 * 0.9 + n2 * 0.25) * np.exp(-(t / 0.075) ** 2) * smoothstep(-0.25, 0.5, inside)
    drawn = np.arctan2(t + 0.01, np.clip(q[:, 0] - KNEE[0], -1, 1)) # rays from the cap
    h += leg * 0.0016 * ridge(drawn * 2.2 + n1 * 1.6) * smoothstep(0.035, 0.07, far) * smoothstep(0.17, 0.09, far) * smoothstep(0.1, -0.4, inside)

    # the leg stacks on the shoe
    low = smoothstep(0.38, 0.22, y) * smoothstep(0.10, 0.14, y)
    h += 0.0036 * low * ridge(y / 0.031 + 0.35 * np.sin(np.arctan2(z, q[:, 0] - 0.16) + 1.3) + n1 * 1.1 + left * 0.37)

    # from the crotch outward, and under the seat
    turn = np.arctan2(y - 0.79, q[:, 0] + 0.02)
    away = np.hypot(q[:, 0], y - 0.79)
    h += 0.0028 * ridge(turn * 2.9 + n1 * 1.5 + left * 0.5) * smoothstep(0.015, 0.05, away) * smoothstep(0.19, 0.07, away) * (y < 0.93)
    h += 0.0030 * ridge((y - 0.02 * q[:, 0] * 10) / 0.036 + n1 * 1.2) * smoothstep(0.02, 0.07, z) * np.exp(-((y - 0.745) / 0.05) ** 2)

    # wherever it hangs free: long shallow pulls, no two alike
    pull = np.abs(noise(p * np.array([1.0, 0.42, 1.0]) + n1[:, None] * 0.02, 0.034, 105) - 0.5)
    h += 0.0022 * smoothstep(0.13, 0.0, pull) * smoothstep(0.35, 0.6, noise(p, 0.07, 106)) * (y < 0.98)

    # sleeve: the inner elbow, and what is pushed up above the cuff
    t, inside, far = limb(q, ELBOW, SHOULDER, HAND, (-0.2, 0.55, -1.0))
    arm = far < 0.2
    fan = 0.45 + 0.55 * np.clip(inside, 0, 1)
    h += arm * 0.0030 * ridge(t / (0.026 * fan) + n1 * 0.9 + n2 * 0.3 + left * 0.4) * np.exp(-((t + 0.012) / 0.07) ** 2) * smoothstep(-0.55, 0.35, inside)
    # the armpit pulls toward the chest and the back
    away = np.linalg.norm(q - np.array([0.175, 1.33, 0.04]), axis=1)
    turn = np.arctan2(y - 1.34, 0.21 - q[:, 0])
    h += 0.0024 * ridge(turn * 2.4 + n1 * 1.3) * smoothstep(0.02, 0.06, away) * smoothstep(0.17, 0.07, away)

    # the jacket gathers above its hem
    round_ = np.arctan2(q[:, 0], -z) * 0.15
    waist = smoothstep(1.17, 1.05, y) * smoothstep(1.005, 1.03, y) * (q[:, 0] < 0.24)
    h += 0.0030 * waist * ridge(round_ / 0.040 + n1 * 1.5 + (y - 1.03) * 2.0)
    slack = np.abs(noise(p * np.array([0.6, 1.0, 0.6]) + n1[:, None] * 0.015, 0.040, 108) - 0.5)
    h += 0.0020 * smoothstep(0.12, 0.0, slack) * smoothstep(0.4, 0.65, noise(p, 0.08, 109)) * smoothstep(1.02, 1.06, y) * (y < 1.42)
    tee = smoothstep(0.985, 1.01, y) * smoothstep(0.10, 0.07, q[:, 0]) * smoothstep(-0.02, -0.05, z)  # it hangs smooth, and carries his sign
    return h * (1 - tee)


def arm(p):
    """The bare forearm: (how much darker 0..1, how much redder -1..1, relief in metres, shine -1..1)."""
    q = p.astype(np.float64)
    t, inside, far = limb(q, ELBOW, SHOULDER, HAND, (-0.2, 0.55, -1.0))
    patch = noise(p, 0.021, 140) * 0.6 + noise(p, 0.007, 141) * 0.4 - 0.5
    outer = smoothstep(0.35, -0.45, inside)
    way = np.array(HAND) - np.array(ELBOW)
    way /= np.linalg.norm(way)
    r = q - np.array(ELBOW)
    along = np.stack([r @ way * 0.16, (r - (r @ way)[:, None] * way) @ np.array([0.0, 0.0, 1.0]), np.linalg.norm(r - (r @ way)[:, None] * way, axis=1)], 1)
    skewed = along + np.stack([along[:, 1] * 0.10, 0 * t, 0 * t], 1)
    n = np.abs(noise(skewed + 0.0008 * noise(p, 0.01, 142)[:, None], 0.0019, 143) - 0.5)
    hair = smoothstep(0.07, 0.0, n) * smoothstep(0.35, 0.7, noise(p, 0.006, 144)) * (0.15 + 0.85 * outer)
    vein = smoothstep(0.05, 0.0, np.abs(noise(along * np.array([2.2, 1.0, 1.0]), 0.019, 145) - 0.5)) * (1 - 0.6 * outer)
    cuff = smoothstep(0.075, 0.02, t)  # the shade of the rolled sleeve
    dark = np.clip(0.10 + 0.20 * outer - 0.30 * patch + 0.34 * hair + 0.45 * cuff + 0.08 * vein, 0, 0.8)
    return dark, patch * 1.2 + 0.25 * outer - 0.6 * vein, 0.0006 * vein + 0.00012 * hair + 0.0004 * patch, -patch + 0.5 * hair - 0.4 * vein


def wear(p, height):
    """0..1: how much of the leather's dye is gone. Elbows, shoulders, cuffs, hem, along the zip and on top of the folds."""
    q = p.astype(np.float64).copy()
    q[:, 0] = np.abs(q[:, 0])
    y, z = q[:, 1], q[:, 2]
    t, inside, far = limb(q, ELBOW, SHOULDER, HAND, (-0.2, 0.55, -1.0))
    where = 0.95 * np.exp(-(far / 0.075) ** 2) * smoothstep(0.2, -0.5, inside)
    where = np.maximum(where, 0.6 * smoothstep(1.425, 1.465, y) * smoothstep(0.10, 0.14, q[:, 0]))
    where = np.maximum(where, 0.75 * smoothstep(0.03, 0.055, t) * (far < 0.13))
    where = np.maximum(where, 0.7 * np.exp(-((y - 0.99) / 0.02) ** 2) * (q[:, 0] < 0.24))
    where = np.maximum(where, 0.6 * np.exp(-((q[:, 0] - 0.075) / 0.018) ** 2) * (z < -0.03))
    where = np.maximum(where, 0.45 * smoothstep(0.0024, 0.0040, height))
    where = np.maximum(where, 0.14)
    rub = 0.55 * noise(p, 0.012, 120) + 0.45 * noise(p, 0.0042, 121)
    scuff = smoothstep(0.05, 0.0, np.abs(noise(p * np.array([1.0, 0.5, 1.0]), 0.006, 122) - 0.5))
    return np.clip(smoothstep(0.78 - 0.55 * where, 1.02 - 0.55 * where, rub) + 0.45 * scuff * where * smoothstep(0.4, 0.6, rub), 0, 1)
