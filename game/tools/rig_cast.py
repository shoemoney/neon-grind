"""Rig the COOK wave cast: seven high-detail characters with a face strip in their atlas.

blender -b --factory-startup --python-exit-code 1 --python tools/rig_cast.py -- [kind ...] [--src DIR]

Needs a python with opencv for the concept alignment (RIG_CV=/path/to/venv/bin/python).
Each character gets one material: a 2048x3072 albedo whose lower 2048x2048 is the generated atlas and
whose top strip is a new high-density head unwrap, the sharp concept image projected on face and chest,
region detail in the normal and roughness maps, and swing_* bones that carry their parent's weight.
"""
import os
import subprocess
import sys

import numpy as np

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.environ.get("RIG_SRC", "/data/Projects/GameAssets/source/originals/neon-grind")
CV = os.environ.get("RIG_CV", "python3")
WORK = os.environ.get("RIG_WORK", "/tmp/rig_cast")
RENDER = (1600, 2400)  # width, height of the front render the concept is aligned to
MARGIN = 1.08

# source stem, height (m), triangles, gang glow
CAST = {
    "brawler": ("n_brawler", 1.88, 28000, True),
    "gunner": ("n_gunner", 1.72, 28000, True),
    "brute": ("n_brute", 2.12, 28000, True),
    "rider": ("n_rider", 1.74, 28000, True),
    "ped3": ("n_ped3", 1.66, 28000, False),
    "ped4": ("n_ped4", 1.75, 28000, False),
    "boss": ("n_voss", 1.95, 60000, False),
}


# ------------------------------------------------------------------ concept alignment (system python + cv2)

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
    return np.array([(p.x * (x1 - x0) + x0, p.y * (y1 - y0) + y0) for p in found.face_landmarks[0]][:468])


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


def warp_concept(render_path, concept_path, out_path, debug_path):
    import cv2
    ren = cv2.imread(render_path, cv2.IMREAD_UNCHANGED)
    art = cv2.imread(concept_path)
    am, bg = concept_mask(art)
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


def project(tex, surf, warped, co, tris, H, neck_z, kind):
    """Lay the aligned concept over every front-facing, unhidden texel of head and torso."""
    p, n = surf.p, surf.n
    head = p[:, 2] > neck_z - 0.02 * H
    torso = (np.abs(p[:, 0]) < 0.17 * H) & (p[:, 2] > 0.47 * H)
    if kind == "brute":
        torso = (np.abs(p[:, 0]) < 0.2 * H) & (p[:, 2] > 0.47 * H)
    facing = np.where(head, smoothstep(0.18, 0.6, n[:, 1]), smoothstep(0.35, 0.72, n[:, 1]))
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
    tex[yy, xx, :3] += (col[:, :3] - tex[yy, xx, :3]) * weight[:, None]
    print("  concept projected on %d texels" % int((weight > 0.5).sum()))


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
        skin &= head | ((ax > 0.2) & (z < 0.62))  # face, neck and hands: sleeves cover the rest
    else:
        skin &= head | arm
    boots = z < 0.11
    out = {"skin": skin, "hair": head & ~skin & (mx < 0.55)}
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
    take("boots", boots)
    if kind == "brawler":
        take("denim", (z > 0.5) & (hue > 180) & (hue < 250) & (sat > 0.12))
    if kind == "ped3":
        take("denim", (hue > 185) & (hue < 250) & (sat > 0.12))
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
        "velvet": (fine * 0.55, 0.93 + (broad - 0.5) * 0.08, 0.0),
        "gold": (fine * 0.08, 0.27 + (broad - 0.5) * 0.12, 1.0),
        "metal": (fine * 0.12 + np.abs(grain - 0.5) * 0.15, 0.5 + (broad - 0.5) * 0.24, 0.55),
    }
    height = np.zeros(len(p), np.float32)
    for name, mask in reg.items():
        h, rough, metal = spec[name]
        height[mask] = h[mask]
        old = orm[yy[mask], xx[mask], 1]
        mix = 1.0 if name in ("gold", "metal", "velvet") else 0.9 if name == "skin" else 0.65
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


def gang_glow(surf, col, H, neck_z, top):
    mx, mn = col.max(axis=1), col.min(axis=1)
    d = np.maximum(mx - mn, 1e-5)
    r, g, b = col[:, 0], col[:, 1], col[:, 2]
    hue = np.where(mx == r, (g - b) / d % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60.0
    sat = d / np.maximum(mx, 1e-5)
    z = surf.p[:, 2]
    mask = (hue > 292) & (hue < 342) & (sat > 0.52) & (z > 0.14 * H) & (z < top)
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
    if kind in ("boss", "ped4"):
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


def loosen_coat(kind, names, W, co, j, H):
    """Coat and apron cloth that stands off the leg follows the hips partly, so it does not tear."""
    if kind not in ("boss", "ped3", "ped4"):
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
    subprocess.run([CV, os.path.abspath(__file__), "--warp", render, os.path.join(src, stem + ".png"),
                    warped, os.path.join(WORK, kind + "_align.png")], check=True)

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

    tex_small = albedo.reshape(1536, 2, 1024, 2, 4).mean(axis=(1, 3))
    reg = detail(kind, small, tex_small, orm, normal, H, neck_z, j)
    emit = None
    if gang:
        glow = gang_glow(big, albedo[big.yy, big.xx, :3].astype(float), H, neck_z,
                         H if kind == "brawler" else neck_z - 0.01 * H)  # his scalp ink and eye implant light up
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
    save_skin(kind, skin)
    material(obj, kind, new_image(kind + "_albedo", albedo), new_image(kind + "_normal", normal, True),
             new_image(kind + "_orm", orm, True), emit)

    ao = rig.build_armature(j)
    names, W = rig.proxy_weights(obj, ao)
    W = rig.clean_weights(obj, names, W, j, H)
    W = loosen_coat(kind, names, W, rig.coords(obj.data), j, H)
    names, W = swing_bones(obj, ao, kind, j, H, names, W)
    top = np.argsort(W, axis=1)[:, :-4]
    np.put_along_axis(W, top, 0.0, axis=1)
    W /= W.sum(axis=1)[:, None]
    rig.bind(obj, ao, names, W)
    dst = os.path.join(GAME, "assets", "models", kind + ".glb")
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_yup=True, export_animations=False,
                              export_skins=True, export_image_format="WEBP", export_image_quality=90, export_normals=True)
    rig.write_import(dst, kind == "boss")
    print("  wrote %s (%.1f MB, %d tris)" % (dst, os.path.getsize(dst) / 1e6, rig.tri_count(obj.data)))


def save_skin(kind, mask):
    out = np.ones((*mask.shape, 4), np.float32)
    out[:, :, :3] = mask[:, :, None]
    img = bpy.data.images.new(kind + "_skin", mask.shape[1], mask.shape[0], alpha=True)
    img.pixels.foreach_set(out.ravel())
    img.filepath_raw = os.path.join(GAME, "assets", "models", "chars", kind + "_skin.png")
    img.file_format = "PNG"
    img.save()


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    src = SRC
    if "--src" in args:
        i = args.index("--src")
        src = args[i + 1]
        del args[i:i + 2]
    for kind in args or list(CAST):
        build(kind, src)


if __name__ == "__main__":
    if sys.argv[1:2] == ["--warp"]:
        warp_concept(*sys.argv[2:6])
    else:
        import bpy
        from mathutils import Vector
        from mathutils.bvhtree import BVHTree
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import rig
        main()
