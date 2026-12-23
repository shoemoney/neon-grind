"""Rig the cast: eleven high-detail characters with a face strip in their atlas.

blender -b --factory-startup --python-exit-code 1 --python tools/rig_cast.py -- [kind ...] [--src DIR]

Needs a python with opencv for the concept alignment (RIG_CV=/path/to/venv/bin/python).
Each character gets one material: a 2048x3072 albedo whose lower 2048x2048 is the generated atlas and
whose top strip is a new high-density head unwrap, the sharp concept image projected on face and chest,
region detail in the normal and roughness maps, swing_* bones that carry their parent's weight and
curl_* bones that close the fingers. Next to the model go <kind>_skin.png, <kind>_zones.png (red skin,
green top, blue trousers, green+blue hair: what Humanoid may recolour) and fit.json (where a hat or a
backpack sits).
"""
import json
import os
import subprocess
import sys

import numpy as np

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.environ.get("RIG_SRC", "")  # the folder with the sculpts and their front pictures
CV = os.environ.get("RIG_CV", "python3")
WORK = os.environ.get("RIG_WORK", "/tmp/rig_cast")
RENDER = (1600, 2400)  # width, height of the front render the concept is aligned to
MARGIN = 1.08

# source stem, height (m), triangles, hue range (deg) that glows or None
MAGENTA = (292, 342)
CAST = {
    "brawler": ("n_brawler", 1.88, 28000, MAGENTA),
    "gunner": ("n_gunner", 1.72, 28000, MAGENTA),
    "brute": ("n_brute", 2.12, 28000, MAGENTA),
    "rider": ("n_rider", 1.74, 28000, MAGENTA),
    "ped3": ("n_ped3", 1.66, 28000, None),
    "ped4": ("n_ped4", 1.75, 28000, None),
    "boss": ("n_voss", 1.95, 60000, None),
    "thug": ("g_thug", 1.85, 24000, MAGENTA),
    "enforcer": ("g_enforcer", 1.90, 24000, (18, 52)),
    "ped": ("g_ped", 1.68, 24000, None),
    "ped2": ("g_ped2", 1.76, 24000, None),
    # hats and hair count toward the height
    "ped5": ("n_ped5", 1.93, 24000, None),  # rancher in a duster
    "ped6": ("n_ped6", 1.94, 24000, None),  # cook
    "ped7": ("n_ped7", 1.75, 24000, None),  # courier
    "ped8": ("n_ped8", 1.76, 26000, None),  # big red hair, flowered dress
    "ped9": ("n_ped9", 1.90, 24000, None),  # silver suit, turban
    "ped10": ("n_ped10", 1.62, 24000, None),  # boy in a bucket hat
    "ped11": ("n_ped11", 1.56, 24000, None),  # grandmother in a red quilted coat
    "ped12": ("n_ped12", 1.77, 24000, None),  # headscarf, white trench coat
    "ped13": ("n_ped13", 1.97, 26000, None),  # big man, afro, teal tracksuit
}
COATS = ("ped4", "ped5", "ped11", "ped12", "boss")
STREET = ("ped5", "ped6", "ped7", "ped8", "ped9", "ped10", "ped11", "ped12", "ped13")
# concept picture when it is not <stem>.png, and the rows (fractions) free of captions
CONCEPT = {"ped2": ("p_ped2.png", 0.06, 0.945), "thug": ("g_thug.png", 0.0, 0.965)}
# Razorback boar on the back: centre height and width in body heights
BACK_ART = {"thug": (0.71, 0.14), "brawler": (0.705, 0.17), "rider": (0.70, 0.17)}
EYES = ((468, (33, 7, 163, 144, 145, 153, 154, 155, 133, 173, 157, 158, 159, 160, 161, 246)),
        (473, (263, 249, 390, 373, 374, 380, 381, 382, 362, 398, 384, 385, 386, 387, 388, 466)))


# ------------------------------------------------------------------ concept alignment (system python + cv2)

def light_mask(img):
    """White clothes on light grey defeat a colour key: follow the outline and the weave, and fill it in."""
    import cv2
    h, w = img.shape[:2]
    g = cv2.GaussianBlur(cv2.resize(img, (w // 3, h // 3), interpolation=cv2.INTER_AREA), (0, 0), 1.2).astype(np.float32)
    edge = np.max([np.hypot(cv2.Sobel(g[:, :, c], cv2.CV_32F, 1, 0), cv2.Sobel(g[:, :, c], cv2.CV_32F, 0, 1)) for c in range(3)], axis=0)
    m = cv2.morphologyEx((edge > 9).astype(np.uint8), cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))
    m[:3] = m[-3:] = 0
    m[:, :3] = m[:, -3:] = 0
    _n, lab, stats, _c = cv2.connectedComponentsWithStats(m)
    m = (lab == 1 + np.argmax(stats[1:, cv2.CC_STAT_AREA])).astype(np.uint8)
    lines, _h = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    out = np.zeros_like(m)
    cv2.drawContours(out, lines, -1, 1, -1)
    out = cv2.erode(out, np.ones((3, 3), np.uint8))
    return cv2.resize(out * 255, (w, h)) > 127


def concept_mask(img):
    """Figure against the studio grey: distance from the per-row backdrop, refined with GrabCut."""
    import cv2
    h, w = img.shape[:2]
    f = img.astype(np.float32)
    left, right = np.median(f[:, :30], axis=1), np.median(f[:, -30:], axis=1)
    t = np.linspace(0, 1, w)[None, :, None]
    bg = left[:, None] * (1 - t) + right[:, None] * t
    dist = np.abs(f - bg).max(axis=2)
    small = cv2.resize(img, (w // 3, h // 3), interpolation=cv2.INTER_AREA)
    d = cv2.resize(dist, (w // 3, h // 3))
    mask = np.where(d > 22, cv2.GC_PR_FGD, cv2.GC_PR_BGD).astype(np.uint8)
    mask[d > 70] = cv2.GC_FGD
    mask[d < 5] = cv2.GC_BGD
    cv2.grabCut(small, mask, None, np.zeros((1, 65)), np.zeros((1, 65)), 4, cv2.GC_INIT_WITH_MASK)
    fg = ((mask == cv2.GC_FGD) | (mask == cv2.GC_PR_FGD)).astype(np.uint8)
    n, lab, stats, _ = cv2.connectedComponentsWithStats(fg)
    fg = (lab == 1 + np.argmax(stats[1:, cv2.CC_STAT_AREA])).astype(np.uint8)
    return cv2.resize(fg * 255, (w, h)) > 127, bg


def extents(mask):
    ys = np.where(mask.any(axis=1))[0]
    top, bot = ys[0], ys[-1]
    head = np.where(mask[top:top + int((bot - top) * 0.07)])[1]
    return top, bot, (np.percentile(head, 1) + np.percentile(head, 99)) * 0.5


def face_landmarks(img, box):
    """MediaPipe face mesh (468 points) in image pixels, or None. Optional: needs RIG_FACE=<model.task>."""
    import types
    import cv2
    model = os.environ.get("RIG_FACE", "")
    if not os.path.exists(model):
        return None
    sys.modules.setdefault("sounddevice", types.ModuleType("sounddevice"))  # no audio server on a build box
    import mediapipe as mp
    from mediapipe.tasks import python as tasks
    from mediapipe.tasks.python import vision
    options = vision.FaceLandmarkerOptions(base_options=tasks.BaseOptions(model_asset_path=model),
                                           min_face_detection_confidence=0.2, min_face_presence_confidence=0.2)
    x0, y0, x1, y1 = box
    crop = cv2.resize(img[y0:y1, x0:x1], None, fx=4, fy=4, interpolation=cv2.INTER_CUBIC)
    found = vision.FaceLandmarker.create_from_options(options).detect(
        mp.Image(image_format=mp.ImageFormat.SRGB, data=np.ascontiguousarray(crop[:, :, ::-1])))
    if not found.face_landmarks:
        return None
    return np.array([(p.x * (x1 - x0) + x0, p.y * (y1 - y0) + y0) for p in found.face_landmarks[0]])


def spline(src, dst, q, smooth):
    """Thin plate spline taking src to dst, evaluated at q."""
    def kernel(a, b):
        r2 = ((a[:, None] - b[None]) ** 2).sum(axis=2)
        return r2 * np.log(np.maximum(r2, 1e-9)) * 0.5

    s, d, n = src / 100.0, dst / 100.0, len(src)
    P = np.c_[np.ones(n), s]
    A = np.zeros((n + 3, n + 3))
    A[:n, :n] = kernel(s, s) + np.eye(n) * smooth
    A[:n, n:], A[n:, :n] = P, P.T
    coef = np.linalg.solve(A, np.r_[d, np.zeros((3, 2))])
    out = np.empty((len(q), 2))
    for i in range(0, len(q), 20000):
        c = q[i:i + 20000] / 100.0
        out[i:i + 20000] = kernel(c, s) @ coef[:n] + np.c_[np.ones(len(c)), c] @ coef[n:]
    return out * 100.0


def warp_concept(render_path, concept_path, out_path, debug_path, top="0", bottom="1"):
    import cv2
    ren = cv2.imread(render_path, cv2.IMREAD_UNCHANGED)
    art = cv2.imread(concept_path)
    art = art[int(len(art) * float(top)):int(len(art) * float(bottom))].copy()
    am, bg = concept_mask(art)
    if os.path.basename(concept_path)[2:-4] in STREET:
        am = light_mask(art)
    rm = ren[:, :, 3] > 127
    at, ab, ax = extents(am)
    rt, rb, rx = extents(rm)
    s = (rb - rt) / (ab - at)
    M = np.float32([[s, 0, rx - s * ax], [0, s, rt - s * at]])
    size = (ren.shape[1], ren.shape[0])
    a1 = cv2.warpAffine(art, M, size, flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
    m1 = cv2.warpAffine(am.astype(np.uint8) * 255, M, size) > 127
    back = np.median(bg.reshape(-1, 3), axis=0)
    r1 = np.where(rm[:, :, None], ren[:, :, :3], back).astype(np.uint8)
    a2 = np.where(m1[:, :, None], a1, back).astype(np.uint8)
    dis = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
    dis.setFinestScale(1)
    dis.setVariationalRefinementIterations(10)
    g = lambda i: cv2.cvtColor(i, cv2.COLOR_BGR2GRAY)
    grid = np.dstack(np.meshgrid(np.arange(size[0]), np.arange(size[1]))).astype(np.float32)
    flow = cv2.GaussianBlur(dis.calc(g(r1), g(a2), None), (0, 0), 14)
    mapping = grid + flow
    # the head is aligned on its own
    h = rb - rt
    y0, y1 = max(rt - 10, 0), rt + int(h * 0.17)
    x0, x1 = int(rx - h * 0.1), int(rx + h * 0.1)
    k = 3
    crop = lambda i: cv2.resize(g(i[y0:y1, x0:x1]), None, fx=k, fy=k, interpolation=cv2.INTER_CUBIC)
    clahe = cv2.createCLAHE(2.0, (8, 8))
    fine = dis.calc(clahe.apply(crop(r1)), clahe.apply(crop(a2)), None)
    # a face may only be moved, scaled and sheared: free flow melts eyes and mouths
    cy, cx = np.mgrid[y0:y1:4, x0:x1:4]
    keep = rm[cy, cx] & m1[cy, cx]
    pts = np.c_[cx[keep], cy[keep]].astype(np.float32)
    moved_pts = pts + fine[(pts[:, 1].astype(int) - y0) * k, (pts[:, 0].astype(int) - x0) * k] / k
    A, _inliers = cv2.estimateAffine2D(pts, moved_pts.astype(np.float32), method=cv2.RANSAC, ransacReprojThreshold=3.0)
    if A is None or np.abs(A[:, :2] - np.eye(2)).max() > 0.12 or np.abs(A @ (rx, (y0 + y1) / 2, 1) - (rx, (y0 + y1) / 2)).max() > h * 0.02:
        A = np.float64([[1, 0, 0], [0, 1, 0]])
    print("  head affine", np.round(A, 3).tolist())
    rigid = (grid @ A[:, :2].T + A[:, 2]).astype(np.float32)
    fade = np.zeros(rm.shape, np.float32)
    fade[y0:y1 - 25, x0 + 15:x1 - 15] = 1
    fade = cv2.GaussianBlur(fade, (0, 0), 10)[:, :, None]
    mapping = mapping * (1 - fade) + rigid * fade
    # where both show a face, its landmarks decide: eyes onto eye sockets, nose onto the nose
    box = (x0, y0, x1, y1)
    clay = cv2.imread(render_path.replace("_front", "_clay"))
    lm_model = face_landmarks(clay, box)
    lm_from = "geometry"
    if lm_model is None:
        lm_model, lm_from = face_landmarks(r1, box), "texture"
    lm_art = face_landmarks(a2, box)
    iris_art = lm_art
    lm_model = lm_model[:468] if lm_model is not None else None
    lm_art = lm_art[:468] if lm_art is not None else None
    if lm_model is not None and lm_art is not None:
        print("  face landmarks: " + lm_from)
        base, _ = cv2.estimateAffine2D(lm_model.astype(np.float32), lm_art.astype(np.float32), method=cv2.LMEDS)
        gy, gx = np.mgrid[y0:y1, x0:x1]
        q = np.c_[gx.ravel(), gy.ravel()].astype(float)
        hull = np.zeros(rm.shape, np.uint8)
        cv2.fillConvexPoly(hull, cv2.convexHull(lm_model.astype(np.int32)), 255)
        near = cv2.GaussianBlur(cv2.dilate(hull, np.ones((9, 9), np.uint8)).astype(np.float32) / 255.0, (0, 0), 7)
        flat = q @ base[:, :2].T + base[:, 2]
        bent = spline(lm_model, lm_art, q, 0.004)
        k = near[y0:y1, x0:x1].ravel()[:, None]
        local = (flat * (1 - k) + bent * k).reshape(y1 - y0, x1 - x0, 2).astype(np.float32)
        f = fade[y0:y1, x0:x1]
        mapping[y0:y1, x0:x1] = mapping[y0:y1, x0:x1] * (1 - f) + local * f
    full = mapping + 0
    # where the painted eyes land on the model, for the wet look and the catch light
    eyes = []
    if iris_art is not None and len(iris_art) >= 478:
        region = mapping[y0:y1, x0:x1].reshape(-1, 2)

        def back(q):
            i = int(((region - q) ** 2).sum(axis=1).argmin())
            return [int(x0 + i % (x1 - x0)), int(y0 + i // (x1 - x0))]
        for iris, ring in EYES:
            radius = float(np.linalg.norm(iris_art[iris + 1:iris + 5] - iris_art[iris], axis=1).mean())
            eyes.append({"iris": back(iris_art[iris]), "r": radius, "ring": [back(iris_art[i]) for i in ring]})
    with open(out_path.replace("_warped.png", "_eyes.json"), "w") as f:
        json.dump(eyes, f)
    # one resample from the original art keeps it crisp
    src = np.dstack(((full[:, :, 0] - M[0, 2]) / s, (full[:, :, 1] - M[1, 2]) / s)).astype(np.float32)
    col = cv2.remap(art, src, None, cv2.INTER_LANCZOS4, borderMode=cv2.BORDER_REPLICATE)
    valid = cv2.remap(am.astype(np.uint8) * 255, src, None, cv2.INTER_LINEAR)
    valid = cv2.GaussianBlur(cv2.erode(valid, np.ones((7, 7), np.uint8)), (0, 0), 2)
    cv2.imwrite(out_path, np.dstack((col, valid)))
    half = np.where((np.indices(rm.shape).sum(axis=0) // 60 % 2 == 0)[:, :, None], col, r1)
    cv2.imwrite(debug_path, np.hstack((r1, half.astype(np.uint8), col)))


# ------------------------------------------------------------------ blender side

def smoothstep(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def upstream_image(socket):
    seen = [socket]
    while seen:
        s = seen.pop()
        for link in s.links:
            node = link.from_node
            if node.type == "TEX_IMAGE":
                return node.image
            seen.extend(node.inputs)
    return None


def pixels_at(img, w, h, fill):
    if img is None:
        return np.tile(np.array(fill, np.float32), (h, w, 1))
    img = img.copy()
    img.scale(w, h)
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    bpy.data.images.remove(img)
    return a.reshape(h, w, 4)


def bilinear(a, u, v):
    """a is bottom-up, (u, v) in 0..1."""
    h, w = a.shape[:2]
    x = np.clip(u * w - 0.5, 0, w - 1.001)
    y = np.clip(v * h - 0.5, 0, h - 1.001)
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = (x - x0)[:, None], (y - y0)[:, None]
    return (a[y0, x0] * (1 - fx) * (1 - fy) + a[y0, x0 + 1] * fx * (1 - fy)
            + a[y0 + 1, x0] * (1 - fx) * fy + a[y0 + 1, x0 + 1] * fx * fy)


class Surface:
    """Every covered texel of a w x h atlas: its triangle, barycentrics, model position and normal."""

    def __init__(self, uv, loops, verts, co, no, w, h):
        hit = np.zeros((h, w), bool)
        inner = np.zeros((h, w), bool)
        tri = np.zeros((h, w), np.int32)
        bary = np.zeros((h, w, 3), np.float32)
        scale = np.array((w, h))
        for i, lp in enumerate(loops):
            a, b, c = uv[lp] * scale - 0.5
            den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
            if abs(den) < 1e-9:
                continue
            x0 = max(int(min(a[0], b[0], c[0])) - 1, 0)
            x1 = min(int(max(a[0], b[0], c[0])) + 3, w)
            y0 = max(int(min(a[1], b[1], c[1])) - 1, 0)
            y1 = min(int(max(a[1], b[1], c[1])) + 3, h)
            gx, gy = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
            w0 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / den
            w1 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / den
            wt = np.stack((w0, w1, 1.0 - w0 - w1), axis=2)
            least = wt.min(axis=2)
            inside = least > -0.001
            m = inside | ((least > -1.0) & ~hit[y0:y1, x0:x1])  # pad past the seams
            yy, xx = gy[m], gx[m]
            tri[yy, xx] = i
            bary[yy, xx] = wt[m]
            hit[yy, xx] = True
            inner[gy[inside], gx[inside]] = True
        self.yy, self.xx = np.where(hit)
        self.tri = tri[self.yy, self.xx]
        self.bary = bary[self.yy, self.xx].astype(float)
        self.hit = hit
        self.p = self.mix(co[verts])
        n = self.mix(no[verts])
        self.n = n / np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]

    def mix(self, corner):
        """corner: (triangles, 3, k) values interpolated at every texel."""
        return (corner[self.tri] * self.bary[:, :, None]).sum(axis=1)


def unwrap_head(obj, neck_z, H):
    """New UVs: the old atlas in the lower two thirds, a fresh head unwrap in the top strip."""
    me = obj.data
    nloop = len(me.loops)
    uv0 = np.empty(nloop * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv0)
    uv0 = uv0.reshape(-1, 2).astype(float)
    co = rig.coords(me)
    head = np.zeros(len(me.polygons), bool)
    for poly in me.polygons:
        c = co[list(poly.vertices)].mean(axis=0)
        head[poly.index] = c[2] > neck_z and abs(c[0]) < 0.11 * H
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    me.polygons.foreach_set("select", head)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.smart_project(angle_limit=1.25, island_margin=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")
    me = obj.data
    uv1 = np.empty(nloop * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv1)
    uv1 = uv1.reshape(-1, 2).astype(float)
    out = uv0 * np.array((1.0, 2.0 / 3.0))
    head_loops = np.zeros(nloop, bool)
    for poly in me.polygons:
        if head[poly.index]:
            head_loops[poly.loop_start:poly.loop_start + poly.loop_total] = True
    out[head_loops] = uv1[head_loops] * np.array((0.996, 0.33)) + np.array((0.002, 0.668))
    me.uv_layers.active.data.foreach_set("uv", out.astype(np.float32).ravel())
    return uv0, out, head_loops


def atlas(src, w, h, uv0, loops, head_tri, surf, normal=False):
    """Old atlas resized into the lower two thirds; head texels resampled from it through the old UVs."""
    out = np.zeros((h, w, 4), np.float32)
    low = h * 2 // 3
    out[:low] = src(w, low)
    big = src(w, low)
    m = head_tri[surf.tri]
    at = surf.mix(uv0[loops])[m]
    val = bilinear(big, at[:, 0], at[:, 1])
    if normal:
        # turn each tangent-space vector by the rotation between the old and the new unwrap
        new = surf.uv1[loops] * np.array((w, h))
        old = uv0[loops] * np.array((w, low))
        dn = np.stack((new[:, 1] - new[:, 0], new[:, 2] - new[:, 0]), axis=2)
        do = np.stack((old[:, 1] - old[:, 0], old[:, 2] - old[:, 0]), axis=2)
        ok = np.abs(np.linalg.det(dn)) > 1e-9
        J = np.tile(np.eye(2), (len(loops), 1, 1))
        J[ok] = do[ok] @ np.linalg.inv(dn[ok])
        U, _s, Vt = np.linalg.svd(J)
        R = (U @ Vt)[surf.tri[m]]
        xy = val[:, :2] * 2 - 1
        val[:, :2] = np.einsum("nji,nj->ni", R, xy) * 0.5 + 0.5
    out[surf.yy[m], surf.xx[m]] = val
    return out


def front_render(obj, base, H, path):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT"
    sc.display.shading.color_type = "TEXTURE"
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = RENDER
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    nt = obj.data.materials[0].node_tree
    for node in nt.nodes:
        if node.type == "TEX_IMAGE" and node.image == base:
            nt.nodes.active = node
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = H * MARGIN
    cam.location = (0, 5, H / 2)
    cam.rotation_euler = Vector((0, -1, 0)).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    # an untextured, lit copy for the face detector: it reads the sculpt, not the smeared paint
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "SINGLE"
    sc.display.shading.single_color = (0.62, 0.45, 0.36)
    sc.render.film_transparent = False
    sc.render.filepath = path.replace("_front", "_clay")
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def local_mean(p, value, weight, cell=0.05):
    """Weighted mean of value around each point, on a lattice, interpolated."""
    g = (p - p.mean(axis=0)) / cell
    half = np.ceil(np.abs(g).max(axis=0)).astype(int) + 2  # lattice as large as the thing it covers
    g = g + half
    base = np.floor(g).astype(np.int64)
    f = g - base
    corners = [np.array((a, b, c)) for a in (0, 1) for b in (0, 1) for c in (0, 1)]
    share = [np.abs(1 - c - f).prod(axis=1) for c in corners]
    total = np.zeros((*(2 * half + 1), 4))
    for c, w in zip(corners, share):
        w = w * (weight + 1e-4)
        np.add.at(total, tuple((base + c).T), np.c_[value * w[:, None], w])
    out, amount = np.zeros((len(p), 3)), np.zeros(len(p))
    for c, w in zip(corners, share):
        v = total[tuple((base + c).T)]
        out += v[:, :3] * w[:, None]
        amount += v[:, 3] * w
    return out / np.maximum(amount, 1e-9)[:, None]


def paint_eyes(kind, surf, albedo, H, path):
    """Whiter whites, a clear iris and a catch light. Returns the eye texels as a mask over surf."""
    mask = np.zeros(len(surf.p), bool)
    if not os.path.exists(path):
        return mask, []
    with open(path) as f:
        eyes = json.load(f)
    ppm = RENDER[1] / (H * MARGIN)
    front = np.where((surf.n[:, 1] > 0.15) & (surf.p[:, 2] > 0.8 * H))[0]
    u = RENDER[0] / 2 - surf.p[front, 0] * ppm
    v = RENDER[1] / 2 - (surf.p[front, 2] - H / 2) * ppm
    for eye in eyes:
        ring = eye["ring"]
        inside = np.zeros(len(front), bool)
        for (ax, ay), (bx, by) in zip(ring, ring[1:] + ring[:1]):
            if ay != by:
                inside ^= ((ay > v) != (by > v)) & (u < (bx - ax) * (v - ay) / (by - ay) + ax)
        if inside.sum() < 20:
            continue
        ids = front[inside]
        mask[ids] = True
        yy, xx = surf.yy[ids], surf.xx[ids]
        col = albedo[yy, xx, :3].astype(float)
        r = max(eye["r"], 2.5)
        d = np.hypot(u[inside] - eye["iris"][0], v[inside] - eye["iris"][1]) / r
        white = smoothstep(0.95, 1.2, d)[:, None]
        col = col * (1 - white) + np.clip(col * 1.15 + 0.02, 0, 0.62) * white
        ringed = np.clip(col * 1.2, 0, 0.7) * (1 - 0.55 * smoothstep(0.75, 1.0, d))[:, None]
        ringed[d < 0.42] = 0.015
        col = col * white + ringed * (1 - white)
        # the light sits up and to one side, but never above the lid
        top = v[inside][np.abs(u[inside] - eye["iris"][0]) < r * 0.6]
        cy = max(eye["iris"][1] - 0.4 * r, (top.min() if len(top) else eye["iris"][1]) + 0.3 * r)
        spark = np.hypot(u[inside] - (eye["iris"][0] - 0.35 * r), v[inside] - cy) / r
        k = smoothstep(0.27, 0.12, spark)[:, None] * 0.9
        albedo[yy, xx, :3] = col * (1 - k) + k
    print("  eyes: %d texels" % mask.sum())
    return mask, eyes


def project(tex, surf, warped, co, tris, H, neck_z, kind):
    """Lay the aligned concept over every front-facing, unhidden texel of head and torso."""
    p, n = surf.p, surf.n
    head = p[:, 2] > neck_z - 0.02 * H
    torso = (np.abs(p[:, 0]) < 0.17 * H) & (p[:, 2] > 0.47 * H)
    if kind == "brute":
        torso = (np.abs(p[:, 0]) < 0.2 * H) & (p[:, 2] > 0.47 * H)
    # at a grazing angle one dark pixel of eye shadow smears over a whole bald temple
    graze = (0.45, 0.78) if kind == "brawler" else (0.18, 0.6)
    facing = np.where(head, smoothstep(*graze, n[:, 1]), smoothstep(0.35, 0.72, n[:, 1]))
    # no hard edge where the concept stops and the atlas goes on
    side = 0.2 if kind == "brute" else 0.17
    facing = facing * np.where(head, 1.0, smoothstep(side * H, (side - 0.035) * H, np.abs(p[:, 0])) * smoothstep(0.47 * H, 0.52 * H, p[:, 2]))
    want = np.where((head | torso) & (facing > 0.0))[0]
    ppm = RENDER[1] / (H * MARGIN)
    u = 0.5 - p[want, 0] * ppm / RENDER[0]
    v = 0.5 + (p[want, 2] - H / 2) * ppm / RENDER[1]
    col = bilinear(warped, u, v)
    bvh = BVHTree.FromPolygons([Vector(q) for q in co], tris)
    seen = np.zeros(len(want), bool)
    down = Vector((0, -1, 0))
    for i, q in enumerate(p[want]):
        hit = bvh.ray_cast(Vector((q[0], 3.0, q[2])), down)
        seen[i] = hit[0] is None or hit[0].y - q[1] < 0.012
    weight = facing[want] * smoothstep(0.35, 0.9, col[:, 3]) * seen
    weight *= np.where(head[want], 1.0, 0.88)
    yy, xx = surf.yy[want], surf.xx[want]
    # tone the sides and back of the head to the photo, so no seam shows at three quarters
    old = tex[yy, xx, :3].copy()
    skin = lambda c: (c[:, 0] > c[:, 2] * 1.1) & (c[:, 0] >= c[:, 1]) & (c[:, 0] > 0.12)
    both = head[want] & (weight > 0.8) & skin(old)
    if both.sum() > 500:
        gain = np.clip(np.median(col[both, :3], axis=0) / np.maximum(np.median(old[both], axis=0), 0.02), 0.75, 1.3)
        sides = np.where(p[:, 2] > neck_z - 0.02 * H)[0]
        sy, sx_ = surf.yy[sides], surf.xx[sides]
        cur = tex[sy, sx_, :3]
        m = skin(cur)
        tex[sy[m], sx_[m], :3] = np.clip(cur[m] * gain, 0, 1)
    # below the neck the concept gives the detail and the atlas the tone, or a coat shows a lit panel
    tone_art, tone_old = local_mean(p[want], col[:, :3], weight), local_mean(p[want], old, weight)
    gain = np.clip(tone_old / np.maximum(tone_art, 0.02), 0.5, 2.2)
    cloth = smoothstep(neck_z + 0.01 * H, neck_z - 0.02 * H, p[want, 2])[:, None]
    if kind in ("thug", "brute"):
        cloth = cloth * 0.35  # printed plates and paint keep the concept's own values
    col[:, :3] = np.clip(col[:, :3] * (1.0 + (gain - 1.0) * cloth), 0, 1)
    tex[yy, xx, :3] += (col[:, :3] - tex[yy, xx, :3]) * weight[:, None]
    if kind in ("brawler", "brute"):
        # bald heads: the atlas bakes dark smears where the concept does not reach
        side = np.where((p[:, 2] > neck_z + (0.0 if kind == "brawler" else 0.035) * H) & (np.abs(p[:, 0]) < 0.09 * H))[0]
        sy, sx_ = surf.yy[side], surf.xx[side]
        cur = tex[sy, sx_, :3].copy()
        done = np.zeros(surf.hit.shape, np.float32)
        done[yy, xx] = weight
        rest_w = 1.0 - done[sy, sx_]
        ink = (cur[:, 0] > cur[:, 1] * 1.55) & (cur[:, 2] > cur[:, 1] * 1.15)
        # down to the cheekbone on the brawler, to the mask on the brute
        floor = eye_level(kind, H, neck_z) - (0.045 if kind == "brawler" else 0.01) * H
        above = smoothstep(0.0, 0.02 * H if kind == "brawler" else 0.03 * H, p[side, 2] - floor)
        lit = (rest_w < 0.2) & (above > 0.5) & ~ink & (cur.mean(axis=1) > 0.2)
        if lit.sum() > 500:
            target = np.median(cur[lit], axis=0)
            mean = local_mean(p[side], cur, np.ones(len(side)), 0.03)
            even = np.clip(cur * np.clip(target / np.maximum(mean, 0.03), 0.6, 3.5), 0, 1)
            amount = rest_w * above * ~ink * 0.8
            if kind == "brawler":
                # dirt-coloured smears: take the tone from clean skin, keep only the fine grain
                grain = np.clip(cur.mean(axis=1) / np.maximum(mean.mean(axis=1), 0.03), 0.8, 1.2)
                even = np.clip(target * (0.35 + 0.65 * grain)[:, None], 0, 1)
                amount = rest_w * above * ~ink * 0.92 * smoothstep(0.13, 0.24, mean.mean(axis=1))  # the beard stays
            tex[sy, sx_, :3] = cur + (even - cur) * amount[:, None]
    print("  concept projected on %d texels" % int((weight > 0.5).sum()))


def fill_holes(p, mask, cell=0.0025):
    """Seen from the front, spots that skin surrounds on all sides are skin: highlights painted on it."""
    at = np.round((p[:, (0, 2)] - p[:, (0, 2)].min(axis=0)) / cell).astype(int) + 2
    shape = tuple(at.max(axis=0) + 3)
    yes, count = np.zeros(shape), np.zeros(shape)
    np.add.at(yes, (at[:, 0], at[:, 1]), mask.astype(float))
    np.add.at(count, (at[:, 0], at[:, 1]), 1.0)
    outside = yes < 0.5 * np.maximum(count, 1.0)

    def spread(m):
        out = m.copy()
        out[1:] |= m[:-1]; out[:-1] |= m[1:]; out[:, 1:] |= m[:, :-1]; out[:, :-1] |= m[:, 1:]
        return out
    core = ~spread(~outside)  # a bridge a few millimetres wide does not count as a way out
    reached = np.zeros(shape, bool)
    reached[:2] = reached[-2:] = True
    reached[:, :2] = reached[:, -2:] = True
    while True:
        wider = spread(reached) & core | reached
        if (wider == reached).all():
            break
        reached = wider
    reached = spread(reached)
    return mask | ~reached[at[:, 0], at[:, 1]]


def regions(kind, p, col, H, neck_z, j):
    """Material classes per texel, from colour and place."""
    mx, mn = col.max(axis=1), col.min(axis=1)
    d = np.maximum(mx - mn, 1e-5)
    r, g, b = col[:, 0], col[:, 1], col[:, 2]
    hue = np.where(mx == r, (g - b) / d % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60.0
    sat = d / np.maximum(mx, 1e-5)
    z = p[:, 2] / H
    ax = np.abs(p[:, 0]) / H
    head = p[:, 2] > neck_z
    skin = (hue > 4) & (hue < 42) & (sat > 0.2) & (sat < 0.7) & (mx > 0.25) & (z > 0.42)
    arm = (ax > 0.13) & (z > 0.4) & (z < 0.8)
    if kind not in ("brawler", "brute"):
        cuff = max(j["wrist_l"][2], j["wrist_r"][2]) / H + {"gunner": 0.06, "ped3": 0.16}.get(kind, 0.012)
        skin &= head | ((ax > 0.2) & (z < cuff))  # face, neck and hands: sleeves cover the rest
    else:
        skin &= head | arm
    if kind == "ped4":  # blonde hair has the colour of skin: the face is where the face is
        eye = eye_level(kind, H, neck_z)
        dz = p[:, 2] - eye
        ahead = p[:, 1] > np.percentile(p[head, 1], 50)
        face = (np.abs(p[:, 0]) < 0.036 * H) & (dz < 0.0) & ahead
        # above the eyes the parting decides: warm and saturated is forehead, ashen is hair
        brow = np.where(head & ahead & (np.abs(p[:, 0]) < 0.056 * H) & (dz > -0.07 * H) & (dz < 0.06 * H))[0]
        score = np.clip((sat[brow] - 0.285) * 8.0 + (23.5 - np.minimum(hue[brow], 60.0)) / 7.0, -1, 1)
        score = local_mean(p[brow], np.repeat(score[:, None], 3, axis=1), np.ones(len(brow)), 0.007)[:, 0]
        warm = np.zeros(len(p), bool)
        warm[brow] = score > 0
        skin &= ~head
        skin |= head & ((face & (dz < -0.012 * H)) | warm | (dz < -0.062 * H))
        front = np.where(head & ahead)[0]
        skin[front] = fill_holes(p[front], skin[front])
    boots = z < 0.11
    out = {"skin": skin, "hair": head & ~skin & ((mx < 0.55) | (kind == "ped4"))}
    used = skin | out["hair"]

    def take(name, mask):
        nonlocal used
        out[name] = mask & ~used
        used = used | out[name]

    if kind == "boss":
        take("gold", (hue > 28) & (hue < 56) & (sat > 0.45) & (mx > 0.3) & ((head & (p[:, 2] < neck_z + 0.07 * H)) | (z > 0.4)))
        take("velvet", ((hue < 20) | (hue > 335)) & (sat > 0.55) & (z > 0.3))
    if kind == "brute":
        take("metal", (ax > 0.17) & (z > 0.42) & (z < 0.82) & (p[:, 0] > 0) & (sat < 0.45) & (mx < 0.65))
    if kind != "enforcer":
        take("boots", boots)
    if kind == "brawler":
        take("denim", (z > 0.5) & (hue > 180) & (hue < 250) & (sat > 0.12))
    if kind == "ped3":
        take("denim", (hue > 185) & (hue < 250) & (sat > 0.12))
    if kind == "enforcer":
        out["skin"][:] = False
        out["hair"][:] = False
        used = np.zeros(len(p), bool)
        take("visor", (hue > 15) & (hue < 58) & (sat > 0.5) & (mx > 0.4))
        take("rubber", (mx < 0.2) | (z < 0.045))
        take("armor", sat > 0.0)
    if kind == "thug":
        take("leather", (z > 0.5) & ~head & (ax < 0.125))
    if kind == "ped":
        take("vinyl", (hue > 30) & (hue < 68) & (sat > 0.16) & (mx > 0.3) & (z > 0.4) & ~head)
        take("leather", (z < 0.5) | (ax > 0.17))
    if kind == "ped2":
        take("nylon", (z > 0.47) & ~head)
        take("denim", z <= 0.47)
    if kind == "gunner":
        take("leather", (z > 0.55) & ((hue < 30) | (hue > 320)) & (sat > 0.25))
    if kind == "rider":
        take("nylon", (z > 0.52) & ~head)
    take("cloth", ~head)
    return out


def detail(kind, surf, tex_small, orm, normal, H, neck_z, j):
    """Pores, weaves and grains in the normal map; roughness and metalness by region."""
    p = surf.p
    yy, xx = surf.yy, surf.xx
    col = tex_small[yy, xx, :3]
    reg = regions(kind, p, col, H, neck_z, j)
    fine = rig.noise3(p, 620.0)
    pore = rig.noise3(p, 380.0)
    grain = rig.noise3(p, 130.0)
    broad = rig.noise3(p, 28.0)
    a = p[:, 0] + p[:, 1] * 0.7
    b = p[:, 2] + p[:, 1] * 0.7
    twill = np.abs(np.sin((a + b) * np.pi / 0.009)) * 0.55 + fine * 0.3
    weave = (np.abs(np.sin(a * np.pi / 0.008)) * np.abs(np.sin(b * np.pi / 0.008))) * 0.45 + fine * 0.35
    spec = {
        "skin": (np.maximum(0.0, 0.55 - pore) * 0.8 + fine * 0.15, 0.66 + (broad - 0.5) * 0.14, 0.0),
        "hair": (fine * 0.3, 0.62 + (broad - 0.5) * 0.1, 0.0),
        "denim": (twill, 0.86 + (broad - 0.5) * 0.12, 0.0),
        "cloth": (weave, 0.8 + (broad - 0.5) * 0.16, 0.0),
        "nylon": (np.abs(grain - 0.5) * 0.35 + fine * 0.1, 0.48 + (broad - 0.5) * 0.3, 0.0),
        "leather": (np.abs(grain - 0.5) * 0.9 + pore * 0.2, 0.44 + (broad - 0.5) * 0.3, 0.0),
        "boots": (np.abs(grain - 0.5) * 0.7 + fine * 0.2, 0.58 + (broad - 0.5) * 0.25, 0.0),
        "vinyl": (np.abs(grain - 0.5) * 0.12, 0.2 + (broad - 0.5) * 0.22, 0.0),
        "armor": (fine * 0.1 + np.abs(grain - 0.5) * 0.12, 0.34 + (broad - 0.5) * 0.2 + (grain - 0.5) * 0.12, 0.45),
        "rubber": (weave, 0.88 + (broad - 0.5) * 0.1, 0.0),
        "visor": (fine * 0.0, 0.1 + broad * 0.02, 0.0),
        "velvet": (fine * 0.55, 0.93 + (broad - 0.5) * 0.08, 0.0),
        "gold": (fine * 0.08, 0.27 + (broad - 0.5) * 0.12, 1.0),
        "metal": (fine * 0.12 + np.abs(grain - 0.5) * 0.15, 0.5 + (broad - 0.5) * 0.24, 0.55),
    }
    height = np.zeros(len(p), np.float32)
    for name, mask in reg.items():
        h, rough, metal = spec[name]
        height[mask] = h[mask]
        old = orm[yy[mask], xx[mask], 1]
        mix = 1.0 if name in ("gold", "metal", "velvet", "vinyl", "armor", "rubber", "visor") else 0.9 if name == "skin" else 0.65
        orm[yy[mask], xx[mask], 1] = np.clip(old * (1 - mix) + rough[mask] * mix, 0.05, 1.0)
        orm[yy[mask], xx[mask], 2] = metal
    hmap = np.zeros(tex_small.shape[:2], np.float32)
    hmap[yy, xx] = height
    pos = np.zeros((*tex_small.shape[:2], 3))
    pos[yy, xx] = p
    du = (np.roll(hmap, -1, axis=1) - np.roll(hmap, 1, axis=1)) * 0.5
    dv = (np.roll(hmap, -1, axis=0) - np.roll(hmap, 1, axis=0)) * 0.5
    same = surf.hit.copy()
    for axis in (0, 1):
        for step in (-1, 1):
            gap = np.abs(np.roll(pos, step, axis=axis) - pos).max(axis=2)
            same &= np.roll(surf.hit, step, axis=axis) & (gap < 0.012)
    nv = normal[:, :, :3] * 2.0 - 1.0
    nv[:, :, 0] -= np.where(same, du, 0.0) * 0.9
    nv[:, :, 1] -= np.where(same, dv, 0.0) * 0.9
    nv /= np.maximum(np.linalg.norm(nv, axis=2, keepdims=True), 1e-4)
    normal[:, :, :3] = nv * 0.5 + 0.5
    print("  regions: " + ", ".join("%s %d" % (k, v.sum()) for k, v in reg.items()))
    return reg


def gang_glow(surf, col, H, hues, top):
    mx, mn = col.max(axis=1), col.min(axis=1)
    d = np.maximum(mx - mn, 1e-5)
    r, g, b = col[:, 0], col[:, 1], col[:, 2]
    hue = np.where(mx == r, (g - b) / d % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60.0
    sat = d / np.maximum(mx, 1e-5)
    z = surf.p[:, 2]
    mask = (hue > hues[0]) & (hue < hues[1]) & (sat > 0.52) & (z > 0.14 * H) & (z < top)
    level = smoothstep(0.34, 0.62, mx) * 0.6 * mask
    return col / np.maximum(mx, 1e-5)[:, None] * level[:, None]


def new_image(name, a, data=False):
    img = bpy.data.images.new(name, a.shape[1], a.shape[0], alpha=True, is_data=data)
    a = a.astype(np.float32).copy()
    a[:, :, 3] = 1.0
    img.pixels.foreach_set(a.ravel())
    img.file_format = "PNG"
    img.pack()
    return img


def material(obj, kind, albedo, normal, orm, emit):
    mat = bpy.data.materials.new(kind)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    def tex(img):
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = img
        return node.outputs["Color"]

    nt.links.new(tex(albedo), bsdf.inputs["Base Color"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex(normal), nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex(orm), sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    if emit is not None:
        nt.links.new(tex(emit), bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 1.0
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    obj.data.polygons.foreach_set("material_index", np.zeros(len(obj.data.polygons), np.int32))


def swing_bones(obj, ao, kind, j, H, names, W):
    """Extra bones for loose things. Each takes part of its PARENT's weight only, so a game that
    never moves them sees exactly the same skin."""
    co = rig.coords(obj.data)
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    hz, hy = j["hips"][2], j["hips"][1]
    specs = []
    if kind in ("boss", "ped4", "ped5", "ped11", "ped12"):
        for side, sx in rig.SIDES:
            head = np.array((sx * 0.07 * H, hy - 0.06 * H, hz))
            tail = head + np.array((0, -0.01 * H, -0.2 * H))
            amount = smoothstep(hz, hz - 0.14 * H, z) * smoothstep(hy - 0.01 * H, hy - 0.05 * H, y) * (x * sx > 0)
            specs.append(("swing_coat." + side, "hips", head, tail, amount))
    if kind == "gunner":
        ny = j["neck"][1]
        head = np.array((0.0, ny - 0.05 * H, j["head"][2] + 0.03 * H))
        tail = head + np.array((0, -0.02 * H, -0.18 * H))
        for bone in ("head", "chest"):
            amount = smoothstep(ny - 0.045 * H, ny - 0.07 * H, y) * smoothstep(head[2], head[2] - 0.12 * H, z) * (np.abs(x) < 0.09 * H) * (z > j["chest"][2])
            specs.append(("swing_braid" if bone == "head" else "swing_braid_low", bone, head, tail, amount))
    if kind == "brute":
        head = np.array((-0.12 * H, hy + 0.07 * H, hz))
        tail = head + np.array((0, 0.01 * H, -0.16 * H))
        amount = smoothstep(0.035 * H, 0.015 * H, np.hypot(x - head[0], (z - (hz - 0.09 * H)) * 0.4)) * (y > hy + 0.05 * H)
        specs.append(("swing_chain", "hips", head, tail, amount))
    if not specs:
        return names, W
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    for name, parent, head, tail, _a in specs:
        bone = ao.data.edit_bones.new(name)
        bone.head, bone.tail = Vector(head), Vector(tail)
        bone.parent = ao.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for name, parent, _h, _t, amount in specs:
        moved = W[:, names.index(parent)] * np.clip(amount, 0, 1) * 0.9
        W[:, names.index(parent)] -= moved
        W = np.c_[W, moved]
        names = names + [name]
    return names, W


def strip_hidden_legs(kind, obj, j, H, names, W):
    """Take out the parts of the legs a coat covers from every side: in a stride they would come through it.
    A triangle goes when a ray out of it, and half of four around that, meet a thin sheet of cloth: the
    lining first and the outside of the coat within a few centimetres of it."""
    if kind not in COATS:
        return
    me = obj.data
    me.calc_loop_triangles()
    co = rig.coords(me)
    bvh = BVHTree.FromPolygons([Vector(q) for q in co], [tuple(p.vertices) for p in me.polygons])
    top = j["hips"][2] + 0.01 * H

    def covered(at, way):
        hit = bvh.ray_cast(at + way * 0.003, way, 0.14 * H)
        if hit[0] is None or hit[1].dot(way) > 0.0:
            return False
        back = bvh.ray_cast(hit[0] + way * 0.0005, way, 0.034 * H)
        return back[0] is not None and back[1].dot(way) > 0.0
    gone = []
    for p in me.polygons:
        if not 0.08 * H < p.center.z < top:
            continue
        n = p.normal
        side = n.cross(Vector((0, 0, 1)))
        if side.length < 0.2:
            continue
        side.normalize()
        ways = [n] + [(n + side * a + Vector((0, 0, b))).normalized() for a, b in ((0.5, 0), (-0.5, 0), (0, 0.4), (0, -0.4))]
        if covered(p.center, ways[0]) and sum(covered(p.center, w) for w in ways[1:]) >= 2:
            gone.append(p.index)
    # and whatever nobody can see on a standing figure but shows through the back of the coat in a stride
    polys = [tuple(p.vertices) for p in me.polygons]
    taken = set(gone)
    hem = 0.12 * H
    for z in np.arange(0.12, 0.45, 0.01) * H:  # the coat ends where the ring round both legs gets narrow
        ring = np.abs(co[:, 2] - z) < 0.01 * H
        if ring.sum() > 8 and np.ptp(co[ring, 1]) > 0.135 * H and np.ptp(co[ring, 0]) > 0.2 * H:
            hem = z
            break
    maybe = [p.index for p in me.polygons if p.index not in taken and hem + 0.02 * H < p.center.z < top]

    def seen(tree, pts, i, ways):
        a, b, c = (pts[v] for v in polys[i][:3])
        n = np.cross(b - a, c - a)
        n = n / max(np.linalg.norm(n), 1e-12)
        mid = (a + b + c) / 3.0
        return any(tree.ray_cast(Vector(mid + n * 0.0008), Vector(w), 3.0)[0] is None for w in ways if n @ w > 0.05)

    def way(deg, up):
        return np.array((np.sin(np.radians(deg)), -np.cos(np.radians(deg)), up)) / np.hypot(1.0, up)

    def turn(t):
        return np.array(((1, 0, 0), (0, np.cos(t), -np.sin(t)), (0, np.sin(t), np.cos(t))))
    around = [way(d, u) for d in range(0, 360, 20) for u in (-0.15, 0.1, 0.4)]
    behind = [way(d, u) for d in range(-90, 91, 18) for u in (0.0, 0.25)]  # he looks along +y
    hidden = [i for i in maybe if not seen(bvh, co, i, around)]
    poking = set()
    for back, bent, ahead in ((-24, -48, 28), (-14, -62, 14), (-28, -20, 30)):
        for first, second in (("L", "R"), ("R", "L")):
            pts = np.zeros_like(co)
            for i, name in enumerate(names):
                if not W[:, i].any():
                    continue
                q = co
                for side, thigh, shin in ((first, back, bent), (second, ahead, -8)):
                    hip, knee = np.array(j["hip_" + side.lower()], float), np.array(j["knee_" + side.lower()], float)
                    if name in ("shin." + side, "foot." + side):
                        q = (q - knee) @ turn(np.radians(shin)).T + knee
                    if name in ("thigh." + side, "shin." + side, "foot." + side):
                        q = (q - hip) @ turn(np.radians(thigh)).T + hip
                pts += W[:, i:i + 1] * q
            tree = BVHTree.FromPolygons([Vector(q) for q in pts], polys)
            poking.update(i for i in hidden if i not in poking and seen(tree, pts, i, behind))
    print("  through the coat in a stride: %d of %d hidden triangles, hem at %.2f m" % (len(poking), len(hidden), hem))
    gone += sorted(poking)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for i in gone:
        me.polygons[i].select = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="FACE")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.delete_loose(use_verts=True, use_edges=True, use_faces=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    print("  hidden legs: %d triangles out" % len(gone))


def one_sheet(kind, obj, j, H, names, W):
    """The lining and the outside of a coat move as one: below the hips every point of the cloth takes the
    mean weights of the cloth within a few centimetres. Shins pull at it less, or a lifted heel folds the hem."""
    if kind not in COATS:
        return W
    me = obj.data
    co = rig.coords(me)
    bvh = BVHTree.FromPolygons([Vector(q) for q in co], [tuple(p.vertices) for p in me.polygons])
    hz = j["hips"][2]
    low = np.where(co[:, 2] < hz + 0.03 * H)[0]
    thin = []
    for i in low:
        v = me.vertices[int(i)]
        if v.co.z < 0.06 * H:
            continue
        back = bvh.ray_cast(v.co - v.normal * 0.0015, -v.normal, 0.03 * H)
        if back[0] is not None and back[1].dot(v.normal) < 0.0:
            thin.append(i)
    thin = np.array(thin)
    near = co[thin]
    mean = np.empty((len(thin), W.shape[1]))
    for a in range(0, len(thin), 2000):
        d = ((near[a:a + 2000, None] - near[None]) ** 2).sum(axis=2)
        g = np.exp(-d / (0.017 * H) ** 2)
        mean[a:a + 2000] = (g @ W[thin]) / g.sum(axis=1, keepdims=True)
    k = smoothstep(hz + 0.03 * H, hz - 0.03 * H, near[:, 2])[:, None]
    W[thin] = W[thin] * (1 - k) + mean * k
    for side, _sx in rig.SIDES:
        a, b = names.index("shin." + side), names.index("thigh." + side)
        moved = W[thin, a] * 0.6
        W[thin, a] -= moved
        W[thin, b] += moved
    print("  coat cloth: %d points" % len(thin))
    return W


def loosen_coat(kind, names, W, co, j, H):
    """Coat and apron cloth that stands off the leg follows the hips partly, so it does not tear."""
    if kind not in ("boss", "ped3", "ped4", "ped5", "ped6", "ped8", "ped11", "ped12"):
        return W
    z = co[:, 2]
    hz = j["hips"][2]
    for side, _sx in rig.SIDES:
        a, b = j["hip_" + side.lower()], j["knee_" + side.lower()]
        away = rig.segment_distance(co, a, b)
        amount = smoothstep(0.065 * H, 0.095 * H, away) * smoothstep(b[2] - 0.02 * H, b[2] + 0.08 * H, z) * (z < hz + 0.04 * H) * 0.6
        k = names.index("thigh." + side)
        moved = W[:, k] * amount
        W[:, k] -= moved
        W[:, names.index("hips")] += moved
    return W


def build(kind, src):
    stem, H, budget, gang = CAST[kind]
    path = os.path.join(src, stem + ".glb")
    print("== %s <- %s" % (kind, path), flush=True)
    if not os.path.exists(path):
        path = os.path.join(SRC, stem + ".glb")
    obj = rig.import_mesh(path, H)
    j = rig.detect_joints(rig.coords(obj.data), H)
    rig.apply_overrides(kind, j, H)
    rig.decimate(obj, budget, j["neck"][2], 0.3)
    neck_z = j["neck"][2] + 0.005 * H
    bsdf = next(n for n in obj.data.materials[0].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    sources = [upstream_image(bsdf.inputs[s]) for s in ("Base Color", "Normal", "Roughness")]
    base = sources[0]
    print("  source maps:", [tuple(i.size) if i else None for i in sources])

    os.makedirs(WORK, exist_ok=True)
    render, warped = os.path.join(WORK, kind + "_front.png"), os.path.join(WORK, kind + "_warped.png")
    front_render(obj, base, H, render)
    concept, first, last = CONCEPT.get(kind, (stem + ".png", 0.0, 1.0))
    subprocess.run([CV, os.path.abspath(__file__), "--warp", render, os.path.join(SRC, concept),
                    warped, os.path.join(WORK, kind + "_align.png"), str(first), str(last)], check=True)

    uv0, uv1, head_loops = unwrap_head(obj, neck_z, H)
    me = obj.data
    me.calc_loop_triangles()
    loops = np.array([t.loops for t in me.loop_triangles])
    verts = np.array([t.vertices for t in me.loop_triangles])
    head_tri = head_loops[loops[:, 0]]
    co = rig.coords(me)
    no = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("normal", no)
    no = no.reshape(-1, 3)
    big = Surface(uv1, loops, verts, co, no, 2048, 3072)
    small = Surface(uv1, loops, verts, co, no, 1024, 1536)
    big.uv1 = small.uv1 = uv1

    fills = [(0.5, 0.5, 0.5, 1), (0.5, 0.5, 1, 1), (1, 0.8, 0, 1)]
    get = [lambda w, h, i=i: pixels_at(sources[i], w, h, fills[i]) for i in range(3)]
    albedo = atlas(get[0], 2048, 3072, uv0, loops, head_tri, big)
    normal = atlas(get[1], 1024, 1536, uv0, loops, head_tri, small, True)
    orm = atlas(get[2], 1024, 1536, uv0, loops, head_tri, small)

    a = bpy.data.images.load(warped)
    art = np.empty(a.size[0] * a.size[1] * 4, np.float32)
    a.pixels.foreach_get(art)
    art = art.reshape(a.size[1], a.size[0], 4)
    bpy.data.images.remove(a)
    project(albedo, big, art, co, [tuple(int(i) for i in t) for t in verts], H, neck_z, kind)

    eye_file = os.path.join(WORK, kind + "_eyes.json")
    if kind not in ("thug", "enforcer"):
        paint_eyes(kind, big, albedo, H, eye_file)
    back_glow = None
    if kind in BACK_ART:
        level, width = BACK_ART[kind]
        inside = (np.abs(big.p[:, 0]) < 0.13 * H) & (big.p[:, 2] > 0.53 * H) & (big.p[:, 2] < 0.85 * H)
        art_col, art_glow, weight = rig.stamp(rig.boar_badge(), big.p, level * H, width * H, smoothstep(0.08, 0.34, -big.n[:, 1]) * inside)
        # paint on cloth: worn through in places
        weight = weight * (1.0 if kind == "thug" else 0.55 + 0.45 * smoothstep(0.3, 0.55, rig.noise3(big.p, 60.0)))
        albedo[big.yy, big.xx, :3] += (art_col - albedo[big.yy, big.xx, :3]) * weight[:, None]
        back_glow = art_glow * weight[:, None] * 0.45
    tex_small = albedo.reshape(1536, 2, 1024, 2, 4).mean(axis=(1, 3))
    reg = detail(kind, small, tex_small, orm, normal, H, neck_z, j)
    wet, _eyes = paint_eyes(kind, small, tex_small.copy(), H, eye_file) if kind not in ("thug", "enforcer") else (np.zeros(len(small.p), bool), [])
    orm[small.yy[wet], small.xx[wet], 1] = 0.07
    orm[small.yy[wet], small.xx[wet], 2] = 0.0
    normal[small.yy[wet], small.xx[wet], :3] = (0.5, 0.5, 1.0)
    if kind == "ped10":  # a straw-coloured hat is not a tanned forehead
        c = tex_small[small.yy, small.xx, :3].astype(float)
        yellow = (c[:, 0] - c[:, 1]) < 0.55 * (c[:, 0] - c[:, 2])
        reg["skin"] = reg["skin"] & ~(yellow & (small.p[:, 2] > eye_level(kind, H, neck_z) + 0.012 * H))
    reg["skin"] = reg["skin"] & ~wet
    reg["hair"] = reg["hair"] & ~wet
    emit = None
    if gang:
        glow = gang_glow(big, albedo[big.yy, big.xx, :3].astype(float), H, gang,
                         H if kind in ("brawler", "enforcer", "thug") else neck_z - 0.01 * H)  # his scalp ink and eye implant light up
        if back_glow is not None:
            glow = np.maximum(glow, back_glow)
        full = np.zeros((3072, 2048, 4), np.float32)
        full[big.yy, big.xx, :3] = glow
        print("  glow texels: %d" % (glow.max(axis=1) > 0.2).sum())
        emit = new_image(kind + "_emit", full.reshape(1536, 2, 1024, 2, 4).mean(axis=(1, 3)))
    if kind == "brute":
        col = albedo[big.yy, big.xx, :3].astype(float)
        arm = regions(kind, big.p, col, H, neck_z, j)["metal"]
        col[arm] = np.clip(col[arm] * 1.35 + 0.05, 0, 1)
        albedo[big.yy, big.xx, :3] = col
    if kind == "boss":
        col = albedo[big.yy, big.xx, :3].astype(float)
        gold = regions(kind, big.p, col, H, neck_z, j)["gold"]
        col[gold] = np.clip(col[gold] * (1.28, 1.24, 1.0) + (0.05, 0.03, 0.0), 0, 1)
        albedo[big.yy, big.xx, :3] = col
    skin = np.zeros((1536, 1024), np.float32)
    skin[small.yy[reg["skin"]], small.xx[reg["skin"]]] = 1.0
    save_mask(kind + "_skin", np.repeat(skin[:, :, None], 3, axis=2))
    zone = zones(kind, small, reg, tex_small, H, neck_z, float(j["neck"][1]))
    save_mask(kind + "_zones", zone)
    write_mask_import(kind + "_zones")
    linear = tex_small[:, :, :3] ** 2.2 @ np.array((0.2126, 0.7152, 0.0722))
    red, green, blue = zone[:, :, 0] > 0.5, zone[:, :, 1] > 0.5, zone[:, :, 2] > 0.5
    means = {n: round(float(linear[m].mean()), 4) if m.any() else 0.1
             for n, m in (("top", green & ~blue), ("legs", blue & ~green), ("hair", green & blue), ("skin", red))}
    material(obj, kind, new_image(kind + "_albedo", albedo), new_image(kind + "_normal", normal, True),
             new_image(kind + "_orm", orm, True), emit)

    ao = rig.build_armature(j)
    names, W = rig.proxy_weights(obj, ao)
    W = rig.clean_weights(obj, names, W, j, H)
    W = loosen_coat(kind, names, W, rig.coords(obj.data), j, H)
    if kind == "brute":  # his shoulder guards sit on the vest: a raised elbow must not push them over his mask
        co = rig.coords(obj.data)
        for side, _sx in rig.SIDES:
            joint = j["shoulder_" + side.lower()]
            k = names.index("upper_arm." + side)
            moved = W[:, k] * 0.85 * smoothstep(joint[2] - 0.01 * H, joint[2] + 0.035 * H, co[:, 2]) * smoothstep(abs(joint[0]) + 0.05 * H, abs(joint[0]) - 0.005 * H, np.abs(co[:, 0]))
            W[:, k] -= moved
            W[:, names.index("chest")] += moved
    names, W = swing_bones(obj, ao, kind, j, H, names, W)
    W = one_sheet(kind, obj, j, H, names, W)
    names, W = curl_bones(obj, ao, j, H, names, W)
    top = np.argsort(W, axis=1)[:, :-4]
    np.put_along_axis(W, top, 0.0, axis=1)
    W /= W.sum(axis=1)[:, None]
    save_fit(kind, rig.coords(obj.data), [tuple(int(i) for i in t) for t in verts], j, H, means, names, W)
    rig.bind(obj, ao, names, W)
    strip_hidden_legs(kind, obj, j, H, names, W)
    if kind == "boss":
        if os.environ.get("RIG_KEEP"):  # to work on his jaw and gauntlet without the rest of the build
            import pickle
            with open(os.path.join(WORK, "boss_joints.pickle"), "wb") as f:
                pickle.dump((j, H), f)
            bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "boss_bound.blend"))
        if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "voss.py")):
            import voss
            voss.finish(obj, ao, j, H, WORK)
    dst = os.path.join(GAME, "assets", "models", kind + ".glb")
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_yup=True, export_animations=False,
                              export_skins=True, export_image_format="WEBP", export_image_quality=90, export_normals=True)
    rig.write_import(dst, kind == "boss")
    faces = os.path.join(os.path.dirname(os.path.abspath(__file__)), "faces.py")
    if kind == "boss":
        subprocess.run([CV, faces, kind, dst, dst], check=True)
    elif os.path.exists(eye_file):  # the crowd blinks in the shader: tell it where the lids are
        ppm = RENDER[1] / (H * MARGIN)
        with open(eye_file) as f:
            rings = [[((RENDER[0] / 2 - u) / ppm, H / 2 + (RENDER[1] / 2 - v) / ppm) for u, v in e["ring"]] for e in json.load(f)]
        with open(os.path.join(WORK, kind + "_rings.json"), "w") as f:
            json.dump(rings, f)
        subprocess.run([CV, faces, "--blink", kind, f.name], check=True)
    print("  wrote %s (%.1f MB, %d tris)" % (dst, os.path.getsize(dst) / 1e6, rig.tri_count(obj.data)))


def zones(kind, surf, reg, tex, H, neck_z, neck_y):
    """Red skin, green top, blue trousers, green+blue hair. Prints, trims, metal and boots stay out."""
    p = surf.p
    col = tex[surf.yy, surf.xx, :3]
    z = p[:, 2] / H
    sat = (col.max(axis=1) - col.min(axis=1)) / np.maximum(col.max(axis=1), 1e-5)
    fabric = np.zeros(len(p), bool)
    for name in ("cloth", "denim", "nylon", "leather", "vinyl", "velvet", "armor"):
        if name in reg:
            fabric |= reg[name]
    # painted colour on dark cloth is a print; a raincoat is colour all over
    if kind in ("rider", "brute", "thug", "gunner", "brawler"):
        hot = (sat > 0.45) & (col.max(axis=1) > 0.3) & (kind != "gunner")
        fabric &= ~hot
    waist = {"ped": 0.40, "ped2": 0.47, "ped3": 0.295, "ped4": 0.36}.get(kind, 0.52)
    top = fabric & (z > waist)
    if kind == "ped":
        top &= reg["vinyl"]
    if kind == "ped3":
        top &= z > 0.45
    if kind == "ped3":
        top &= ~reg["denim"]  # the quilted vest; shirt and apron stay blue
    if kind in ("brawler", "thug"):
        top &= np.abs(p[:, 0]) < 0.14 * H  # not the wraps and tattoos on their arms
    top &= ~((np.abs(p[:, 0]) > 0.2 * H) & (z < 0.51))  # nor gloves
    if kind in ("ped3", "ped4"):  # nor the throat, which sits in the shade of the collar
        top &= ~((np.hypot(p[:, 0], p[:, 1] - neck_y) < 0.05 * H) & (z > 0.79) & (p[:, 1] > neck_y - 0.015 * H))
    if kind == "gunner":
        top &= reg["leather"]
        dreads = (p[:, 1] < neck_y - 0.05 * H) & (np.abs(p[:, 0]) < 0.08 * H) & (z > 0.62) & (col.max(axis=1) < 0.4)
        reg["hair"] = reg["hair"] | dreads
        top &= ~dreads
    if kind == "ped":  # every teal strand, light or dark
        teal = (col[:, 1] > col[:, 0] * 1.2) & (col[:, 2] > col[:, 0] * 1.2) & (p[:, 2] > neck_z)
        reg["hair"] = reg["hair"] | teal
    hair = reg["hair"] & (kind in ("ped", "ped3", "ped4", "rider", "gunner"))
    if kind == "ped2":  # the beanie goes with the jacket's zone
        top |= reg["hair"]
    legs = fabric & (z <= waist) & (z > (0.21 if kind == "ped4" else 0.09))
    if kind == "ped":
        legs = reg["leather"] & (z <= 0.55) & (np.abs(p[:, 0]) < 0.17 * H) & (z > 0.09)
    if kind in STREET:  # what may be dyed is a colour, not a height
        lum = col.max(axis=1)
        d = np.maximum(lum - col.min(axis=1), 1e-5)
        r_, g_, b_ = col[:, 0], col[:, 1], col[:, 2]
        hue = np.where(lum == r_, (g_ - b_) / d % 6, np.where(lum == g_, (b_ - r_) / d + 2, (r_ - g_) / d + 4)) * 60.0
        above = p[:, 2] > neck_z
        free = ~reg["skin"] & ~above
        none = np.zeros(len(p), bool)
        plain = (sat < 0.24) & (lum > 0.42)
        top, legs, hair = {
            "ped5": (free & (hue > 20) & (hue < 52) & (sat > 0.22) & (z > 0.2), none, none),
            "ped6": (free & plain & (lum > 0.6) & (z > 0.5) & (z < 0.86), free & ((hue > 318) | (hue < 14)) & (sat > 0.35) & (z > 0.2) & (z < 0.6), none),
            "ped7": (free & (hue > 8) & (hue < 42) & (sat > 0.5) & (z > 0.5), none, none),
            "ped8": (free & (hue > 190) & (hue < 235) & (sat > 0.12) & (z > 0.52) & ((np.abs(p[:, 0]) > 0.05 * H) | (z > 0.7)), none, above & ~reg["skin"] & (hue > 4) & (hue < 34) & (sat > 0.45)),
            "ped9": (free & plain & (z > 0.45), free & plain & (z <= 0.45), above & (hue > 205) & (hue < 265) & (sat > 0.25)),
            "ped11": (free & ((hue > 335) | (hue < 14)) & (sat > 0.45) & (z > 0.12), none, none),
            "ped12": (free & plain & (z > 0.2), none, ~reg["skin"] & (z > 0.72) & (hue > 30) & (hue < 54) & (sat > 0.4)),
            "ped13": (free & (hue > 165) & (hue < 205) & (sat > 0.35) & (z > 0.5), free & (hue > 165) & (hue < 205) & (sat > 0.35) & (z <= 0.5), none),
            "ped10": (free & plain & (z > 0.47), none, above & ~reg["skin"] & (hue > 27) & (hue < 62) & (sat > 0.3) & (lum > 0.38)),
        }[kind]
        around = np.where(top | legs | hair)[0]
        # speckle where shade or weave leaves the range: decide by neighbourhood
        every = np.where(~reg["skin"])[0]
        near = local_mean(p[every], np.stack([top[every], legs[every], hair[every]], axis=1).astype(float), np.ones(len(every)), 0.008)
        top, legs, hair = (np.zeros(len(p), bool) for _ in range(3))
        top[every], legs[every], hair[every] = near[:, 0] > 0.5, near[:, 1] > 0.5, near[:, 2] > 0.5
        print("  dyed: top %d, legs %d, hair %d of %d" % (top.sum(), legs.sum(), hair.sum(), len(around)))
    out = np.zeros((*tex.shape[:2], 3), np.float32)
    soft = hair.astype(float)
    face = np.where((p[:, 2] > neck_z) & (p[:, 1] > neck_y))[0]
    if hair.any():  # dye fades out over the roots instead of stopping at a texel
        soft[face] = np.minimum(1.0, local_mean(p[face], np.repeat(soft[face][:, None], 3, axis=1), np.ones(len(face)), 0.005)[:, 0])
    bare = reg["skin"].copy()
    if kind in ("ped", "ped4"):  # throat and neckline take the face's tone
        d = np.maximum(col.max(axis=1) - col.min(axis=1), 1e-5)
        hue = np.where(col.max(axis=1) == col[:, 0], (col[:, 1] - col[:, 2]) / d % 6, 3.0) * 60.0
        near = np.where((z > 0.76) & (p[:, 2] < neck_z + 0.03 * H) & (p[:, 1] > neck_y - 0.02 * H) & (np.abs(p[:, 0]) < 0.055 * H))[0]
        flesh = ((hue[near] > 4) & (hue[near] < 42) & ((sat[near] > 0.24) | ((kind == "ped") & (sat[near] > 0.08) & (col.max(axis=1)[near] > 0.5) & (z[near] > 0.78))) & (sat[near] < 0.75) & (col.max(axis=1)[near] > 0.22) & ~hair[near]).astype(float)
        flesh = local_mean(p[near], np.repeat(flesh[:, None], 3, axis=1), np.ones(len(near)), 0.006)[:, 0]
        flesh = np.maximum(flesh, fill_holes(p[near], flesh > 0.5))
        bare = bare.astype(float)
        bare[near] = np.maximum(bare[near], smoothstep(0.35, 0.65, flesh))
        top = top & (bare < 0.5)
    out[surf.yy, surf.xx, 0] = bare
    out[surf.yy, surf.xx, 1] = np.maximum(top, soft)
    out[surf.yy, surf.xx, 2] = np.maximum(legs, soft)
    return out


def save_mask(name, mask):
    out = np.ones((*mask.shape[:2], 4), np.float32)
    out[:, :, :3] = mask
    img = bpy.data.images.new(name, mask.shape[1], mask.shape[0], alpha=True)
    img.pixels.foreach_set(out.ravel())
    img.filepath_raw = os.path.join(GAME, "assets", "models", "chars", name + ".png")
    img.file_format = "PNG"
    img.save()


def write_mask_import(name):
    """Masks sit on moving bodies: they need mipmaps and video-memory compression from the start."""
    path = os.path.join(GAME, "assets", "models", "chars", name + ".png.import")
    if not os.path.exists(path):
        with open(path, "w") as f:
            f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\n[params]\n\n'
                    'compress/mode=2\nmipmaps/generate=true\ndetect_3d/compress_to=0\n')


def save_fit(kind, co, tris, j, H, means, names, W, keep=True):
    """Sizes a hat, glasses, headphones or a backpack are built to, in Godot model space (y up, -z front). `keep` false only returns them."""
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    hz = j["head"][2]
    skull = (z > hz + 0.02 * H) & (np.abs(x) < 0.09 * H)
    top = float(z[skull].max())
    eye = j["eye"] if "eye" in j else eye_level(kind, H, hz)

    def ring(level, half=0.012):
        # the level alone picks the ring: some heads hang low on their neck joint
        m = (np.abs(x) < 0.09 * H) & (np.abs(z - level) < half)
        return {"y": round(level, 4), "w": round(float(np.percentile(np.abs(x[m]), 98)), 4),
                "front": round(-float(y[m].max()), 4), "back": round(-float(y[m].min()), 4)}
    centre = np.abs(x) < 0.035 * H
    back = {}
    for name, level in (("high", 0.79), ("mid", 0.70), ("low", 0.61)):
        m = centre & (np.abs(z - level * H) < 0.012 * H)
        side = (np.abs(z - level * H) < 0.012 * H) & (np.abs(x) < 0.13 * H)
        back[name] = {"y": round(level * H, 4), "back": round(-float(y[m].min()), 4), "front": round(-float(y[m].max()), 4),
                      "w": round(float(np.percentile(np.abs(x[side]), 97)), 4)}
    # left upper arm: joint, elbow and how thick it is half way
    S, E = np.array(j["shoulder_l"], float), np.array(j["elbow_l"], float)
    t = (co - S) @ (E - S) / ((E - S) @ (E - S))
    off = np.linalg.norm(co - S - np.outer(t, E - S), axis=1)
    outer = np.cross(E - S, (0.0, 1.0, 0.0))
    outer = outer / np.linalg.norm(outer) * (1.0 if outer[0] < 0 else -1.0)
    rel = (co - S) @ outer
    m = (np.abs(t - 0.35) < 0.1) & (rel > 0.7 * off) & (off < 0.09 * H)
    thick = float(np.percentile(off[m], 80))
    arm = {"joint": [round(float(v), 4) for v in (S[0], S[2], -S[1])], "elbow": [round(float(v), 4) for v in (E[0], E[2], -E[1])], "r": round(thick, 4)}
    # the real surface, so that worn things are laid on it and not on a guess
    bvh = BVHTree.FromPolygons([Vector(q) for q in co], tris)

    def cast(origin, direction, reach):
        hit = bvh.ray_cast(Vector(origin), Vector(direction), reach)
        return None if hit[0] is None else hit[0]

    # bones a strap, a pack or a pelt may follow; a hand in front of the hip is not the trunk
    trunk = [names.index(n) for n in ("hips", "spine", "chest", "neck", "upper_arm.L", "upper_arm.R")]
    on_trunk = W[:, trunk].sum(axis=1)
    on_arm = W[:, [names.index("upper_arm.L"), names.index("upper_arm.R")]].sum(axis=1)
    on_head = W[:, [i for i, n in enumerate(names) if n == "head" or (n.startswith("swing_") and "coat" not in n)]].sum(axis=1)

    def probe(origin, direction, reach, axis, sign):
        """Surface coordinate under a ray and the bones that carry it there."""
        start = Vector(origin)
        for _ in range(12):
            hit = bvh.ray_cast(start, Vector(direction), reach)
            # down onto a shoulder: past the head, its hair and the insides of what overlaps there
            if hit[0] is None or axis == 1 or (hit[1].dot(Vector(direction)) < -0.2 and on_head[min(tris[hit[2]], key=lambda v: (Vector(co[v]) - hit[0]).length)] < 0.4):
                break
            start = hit[0] + Vector(direction) * 1e-4
        if hit[0] is None:
            return None
        near = min(tris[hit[2]], key=lambda v: (Vector(co[v]) - hit[0]).length)
        at = round(float(sign * hit[0][axis]), 4)
        if on_head[near] > 0.15:  # a jaw is not a shoulder, and a braid swings off the back it hangs on
            return None
        w = W[near, trunk].copy()
        if axis == 1 and co[near, 2] < 0.72 * H:  # a sleeve beside the waist is not the waist
            w[4:] = 0.0
        if w.sum() < 0.5:
            return None
        return at, [round(float(v), 3) for v in w / w.sum()]

    def filled(grid, fallback):
        """Gaps take the nearest cell. Returns the heights and the weights."""
        known = [(a, b) for a, row in enumerate(grid) for b, v in enumerate(row) if v is not None]
        near = lambda a, b: min(known, key=lambda q: 4 * (q[0] - a) ** 2 + (q[1] - b) ** 2)
        full = [[v if v is not None else (grid[near(a, b)[0]][near(a, b)[1]] if known else (fallback, [0, 0, 1, 0, 0, 0]))
                 for b, v in enumerate(row)] for a, row in enumerate(grid)]
        return [[v[0] for v in row] for row in full], [[v[1] for v in row] for row in full]
    mid_y = float(np.percentile(y[(z > 0.7 * H) & (z < 0.82 * H) & (np.abs(x) < 0.1 * H)], (3, 97)).mean())
    xs = np.linspace(-0.13 * H, 0.13 * H, 11)
    ys = np.linspace(0.56 * H, 0.86 * H, 13)
    zs = np.linspace(-0.09 * H, 0.09 * H, 11)
    front, front_w = filled([[probe((a, mid_y + 0.6, b), (0, -1, 0), 0.75, 1, -1) for b in ys] for a in xs], -0.12)
    rear, rear_w = filled([[probe((a, mid_y - 0.6, b), (0, 1, 0), 0.75, 1, -1) for b in ys] for a in xs], 0.12)
    over, over_w = filled([[probe((a, mid_y - c, 1.02 * H), (0, 0, -1), 0.45 * H, 2, 1) for c in zs] for a in xs], 0.8 * H)
    maps = {"x": [round(float(v), 4) for v in xs], "y": [round(float(v), 4) for v in ys], "z": [round(float(c - mid_y), 4) for c in zs],
            "front": front, "back": rear, "over": over,
            "bones": [names[i] for i in trunk], "front_w": front_w, "back_w": rear_w, "over_w": over_w}
    # the left upper arm as rings of surface points round its bone, outer side only
    along = (E - S) / np.linalg.norm(E - S)
    size = np.linalg.norm(E - S)
    up = np.cross(along, (0.0, 1.0, 0.0))
    up *= -np.sign(up[0]) / np.linalg.norm(up)
    across = np.cross(along, up)
    # the joints can lie outside the flesh: walk in from outside and centre on the arm itself
    steps = np.linspace(0.02, 0.72, 9)
    centres = []
    for step in steps:
        base = S + along * size * step
        got = cast(base + up * 0.3, -up, 0.5)
        centres.append(np.full(3, np.nan) if got is None else np.array(got) - up * 0.034 * H)
    centres = np.array(centres)
    good = ~np.isnan(centres[:, 0])
    line3 = [np.polyfit(steps[good], centres[good, i], 1) for i in range(3)]
    centres = np.stack([np.polyval(c, steps) for c in line3], axis=1)
    print("  arm axis moved %.1f cm" % (np.linalg.norm(centres - (S + along * size * steps[:, None]), axis=1).max() * 100))
    angles = np.radians(np.linspace(-84, 84, 13))
    radii = np.zeros((9, len(angles)))
    for a, base in enumerate(centres):
        for b, angle in enumerate(angles):
            d = up * np.cos(angle) + across * np.sin(angle)
            got = cast(base + d * 0.3, -d, 0.3)
            radii[a, b] = np.nan if got is None else np.linalg.norm(np.array(got) - base)
    limit = 1.35 * np.nanmedian(radii[3:, 4:9])
    radii = np.where(np.isnan(radii) | (radii > limit), limit, radii)
    for _ in range(2):  # no dents or spikes: a plate is stiff
        pad = np.pad(radii, 1, mode="edge")
        radii = np.median([pad[1 + i:pad.shape[0] - 1 + i, 1 + k:pad.shape[1] - 1 + k] for i in (-1, 0, 1) for k in (-1, 0, 1)], axis=0)
    godot = lambda v: [round(float(v[0]), 4), round(float(v[2]), 4), round(float(-v[1]), 4)]
    arm["axis"] = [godot(c) for c in centres]
    arm["skin"] = [[godot(base + (up * np.cos(angle) + across * np.sin(angle)) * radii[a, b]) for b, angle in enumerate(angles)]
                   for a, base in enumerate(centres)]
    # how wide the face is where glasses wrap round it, ears and back of the head left out
    level = (np.abs(x) < 0.09 * H) & (np.abs(z - eye) < 0.014)
    nose = y[level].max()
    wrap = level & (y < nose - 0.035) & (y > nose - 0.075)
    face = round(float(np.percentile(np.abs(x[wrap]), 96)), 4)
    made = {"mean": means, "height": H, "arm": arm, "map": maps, "face": face, "top": round(top, 4), "eye": ring(eye), "brow": ring(eye + 0.035), "torso": back}
    if not keep:
        return made
    path = os.path.join(GAME, "assets", "models", "chars", "fit.json")
    import fcntl
    with open(os.path.join(WORK, "fit.lock"), "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        data = json.load(open(path)) if os.path.exists(path) else {}
        data[kind] = made
        with open(path, "w") as f:
            json.dump(data, f, sort_keys=True)


def eye_level(kind, H, head_z):
    try:
        with open(os.path.join(WORK, kind + "_eyes.json")) as f:
            eyes = json.load(f)
        if not eyes:
            return head_z + 0.045 * H
        v = np.mean([e["iris"][1] for e in eyes])
        return float(H / 2 + (RENDER[1] / 2 - v) / (RENDER[1] / (H * MARGIN)))
    except (OSError, ValueError, FloatingPointError):
        return head_z + 0.045 * H


def curl_bones(obj, ao, j, H, names, W):
    """Two extra bones per hand that close the fingers. Local +X turns them into the palm."""
    co = rig.coords(obj.data)
    made = []
    for side, sx in rig.SIDES:
        wrist = np.array(j["wrist_" + side.lower()], float)
        a = np.array(j["hand_" + side.lower()], float) - wrist
        a /= np.linalg.norm(a)
        k = names.index("hand." + side)
        mine = W[:, k] > 0.6
        t = (co - wrist) @ a
        length = float(np.percentile(t[mine], 99.7))
        fingers = mine & (t > 0.62 * length)
        mid = co[fingers].mean(axis=0)
        rel = co[fingers] - mid
        rel -= np.outer(rel @ a, a)
        _w, vec = np.linalg.eigh(rel.T @ rel)
        hinge = vec[:, 2] - a * (vec[:, 2] @ a)
        hinge /= np.linalg.norm(hinge)
        # every sculpt stands with its palms toward the thighs
        inward = np.cross(hinge, a)
        if inward @ np.array((-sx, 0.0, -0.7)) < 0:
            inward = -inward
        at = lambda f: wrist + a * (f * length) + (mid - wrist - a * ((mid - wrist) @ a)) * min(1.0, f / 0.75)
        made.append((side, at(0.50), at(0.74), at(1.0), inward, smoothstep(0.47 * length, 0.55 * length, t), smoothstep(0.71 * length, 0.78 * length, t), k))
        print("  hand %s: %.0f mm, palm faces %s" % (side, length * 1000, np.round(inward, 2)))
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    for side, p0, p1, p2, inward, _a, _b, _k in made:
        parent = "hand." + side
        for name, head, tail in (("curl_a." + side, p0, p1), ("curl_b." + side, p1, p2)):
            bone = ao.data.edit_bones.new(name)
            bone.head, bone.tail = Vector(head), Vector(tail)
            bone.align_roll(Vector(inward))
            bone.parent = ao.data.edit_bones[parent]
            parent = name
    bpy.ops.object.mode_set(mode="OBJECT")
    for side, _p0, _p1, _p2, _i, near, far, k in made:
        hand = W[:, k].copy()
        W[:, k] = hand * (1 - near)
        W = np.c_[W, hand * near * (1 - far), hand * near * far]
        names = names + ["curl_a." + side, "curl_b." + side]
    return names, W


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    src = SRC
    if "--src" in args:
        i = args.index("--src")
        src = args[i + 1]
        del args[i:i + 2]
    if not os.path.isdir(src):
        sys.exit("Set RIG_SRC (or --src) to the folder with the sculpts; they are not in this repository.")
    for kind in args or list(CAST):
        build(kind, src)


if __name__ == "__main__":
    if sys.argv[1:2] == ["--warp"]:
        warp_concept(*sys.argv[2:8])
    else:
        import bpy
        from mathutils import Vector
        from mathutils.bvhtree import BVHTree
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import rig
        main()
