"""Builds the Sao Paulo tactical police uniform and 3D gear on both male ('police')
and female ('policewoman') VRoid models:
  - Tilted slate-blue beret with black rim band
  - Slate grey-blue tactical short-sleeve shirt and cargo pants
  - Dark charcoal quilted tactical vest with front SP skyline shield patch and back 'POLÍCIA'
  - Black tactical belt with front buckle and two hip pouches
  - Left-thigh drop-leg pouch with two horizontal thigh straps
  - Dark combat boot cuffs

All custom 3D gear uses region OWN (8) mapped into the unused 'gear' tile
(x in 256..512, y in 768..1024 -> u in 0.25..0.50, v in 0.75..1.00) for full-color
RGB without overlapping any clothing UV island or touching the 3-color table."""
import math, os
import numpy as np
import bpy
from sculpt import raster
from figure import BONES

OWN = 8
SIZE = 1024

# Exact colors sampled from the user's reference image (sRGB 0..1).
def _hex(h):
    h = h.lstrip("#")
    return np.array([int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0], dtype=np.float32)

def _lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((np.maximum(c, 0.0) + 0.055) / 1.055) ** 2.4)

def _own(c_srgb):
    """Encodes an sRGB color into OWN page format (living.gdshader computes page.rgb^2)."""
    return np.sqrt(np.clip(_lin(c_srgb), 0.0, 1.0))

COL_BERET = _hex("#6e7898")
COL_BERET_DARK = _hex("#4d5570")
COL_RIM = _hex("#1c1c22")
COL_VEST = _hex("#34333a")
COL_VEST_RIB = _hex("#42414a")
COL_VEST_GROOVE = _hex("#202025")
COL_VELCRO = _hex("#222227")
COL_GEAR = _hex("#26262c")
COL_GEAR_HI = _hex("#3a3a43")
COL_WHITE = _hex("#f4f5f7")
COL_BLACK = _hex("#141418")
COL_RED = _hex("#c9242e")
COL_GREY_TXT = _hex("#e8eaf0")

def _text_mask(text, out_w, out_h, bold_paths=("/System/Library/Fonts/Supplemental/Arial Bold.ttf", "/System/Library/Fonts/Supplemental/Arial Black.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf")):
    curve = bpy.data.curves.new("p_txt", "FONT")
    curve.body = text
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.resolution_u = 6
    curve.space_character = 0.94
    for fp in bold_paths:
        if os.path.exists(fp):
            curve.font = bpy.data.fonts.load(fp, check_existing=True)
            break
    ob = bpy.data.objects.new("p_txt", curve)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me = ob.evaluated_get(dg).to_mesh()
    me.calc_loop_triangles()
    pts = np.array([v.co[:2] for v in me.vertices], dtype=np.float32)
    tris = np.array([t.vertices for t in me.loop_triangles], dtype=np.int32)
    ob.evaluated_get(dg).to_mesh_clear()
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.curves.remove(curve)
    lo, hi = pts.min(0), pts.max(0)
    span = np.maximum(hi - lo, 1e-6)
    ss = 4
    sw, sh = out_w * ss, out_h * ss
    scale = min((sw - 2 * ss) / span[0], (sh - 2 * ss) / span[1])
    uv = (pts - (lo + hi) * 0.5) * scale
    uv[:, 0] = (uv[:, 0] + sw * 0.5) / sw
    uv[:, 1] = (uv[:, 1] + sh * 0.5) / sh
    sq = max(sw, sh)
    uv_sq = np.stack([uv[:, 0] * (sw / sq), uv[:, 1] * (sh / sq)], 1).astype(np.float32)
    who, _ = raster(tris, uv_sq[tris], sq)
    hit = (who[:sh, :sw] >= 0).astype(np.float32)
    return hit.reshape(out_h, ss, out_w, ss).mean((1, 3))

def _paint_sp_patch(canvas):
    """Paints the rectangular Sao Paulo police shield patch (h x w, row 0 = bottom) in sRGB."""
    h, w, _ = canvas.shape
    canvas[:] = COL_WHITE
    # Black outer border + thin white inset frame.
    bw = max(2, int(round(w * 0.065)))
    canvas[:bw, :] = COL_BLACK; canvas[-bw:, :] = COL_BLACK
    canvas[:, :bw] = COL_BLACK; canvas[:, -bw:] = COL_BLACK
    # Sweeping red stripe and black base at the bottom third.
    ys = np.linspace(0.0, 1.0, h)[:, None]
    xs = np.linspace(0.0, 1.0, w)[None, :]
    # Rising curve from left to right.
    wave_y = 0.22 + 0.16 * (xs ** 1.4) + 0.04 * np.sin(xs * math.pi)
    in_inner = (xs > 0.08) & (xs < 0.92) & (ys > 0.08) & (ys < 0.92)
    red_band = in_inner & (ys < wave_y) & (ys >= wave_y - 0.12)
    bot_blk = in_inner & (ys < wave_y - 0.12)
    canvas[red_band] = COL_RED
    canvas[bot_blk] = COL_BLACK
    # Stylized city skyline silhouette sitting cleanly below "SP".
    buildings = [
        (0.16, 0.25, 0.38), (0.27, 0.34, 0.44), (0.36, 0.45, 0.50),
        (0.47, 0.54, 0.46), (0.56, 0.66, 0.54), (0.68, 0.76, 0.48),
        (0.78, 0.87, 0.42),
    ]
    for x0, x1, top_y in buildings:
        bmask = in_inner & (xs >= x0) & (xs <= x1) & (ys >= wave_y - 0.02) & (ys <= top_y)
        canvas[bmask] = COL_BLACK
    # Antenna spire on tallest tower.
    spire = in_inner & (np.abs(xs - 0.61) < 0.015) & (ys >= 0.52) & (ys <= 0.64)
    canvas[spire] = COL_BLACK
    # Bold black "SP" cleanly above the skyline silhouette!
    tw, th = max(14, int(round(w * 0.50))), max(10, int(round(h * 0.36)))
    tm = _text_mask("SP", tw, th)
    x0, y0 = int(round(w * 0.12)), int(round(h * 0.56))
    sub = canvas[y0:y0 + th, x0:x0 + tw]
    a = tm[:sub.shape[0], :sub.shape[1], None]
    canvas[y0:y0 + th, x0:x0 + tw] = sub * (1.0 - a) + COL_BLACK * a

def _paint_atlas_tile(page):
    """Paints the 256x256 full-color tactical gear atlas in page[768:1024, 256:512].
    Returns UV sub-rects (u0, v0, du, dv) for each piece."""
    tile = np.zeros((256, 256, 3), dtype=np.float32)
    tile[:] = _own(COL_VEST)

    def quilted(rect_srgb, rows=5, pad_top=0.0):
        rh, rw, _ = rect_srgb.shape
        rect_srgb[:] = COL_VEST
        ys = np.linspace(0.0, 1.0, rh)[:, None]
        # Horizontal MOLLE ribs across the lower/body area.
        rib_zone = ys < (1.0 - pad_top)
        phase = (ys / max(1e-4, 1.0 - pad_top)) * rows
        frac = np.mod(phase, 1.0)
        # Groove near bottom/top of each rib, soft highlight in upper middle.
        col = np.broadcast_to(COL_VEST, (rh, rw, 3)).copy()
        groove = (rib_zone & ((frac < 0.11) | (frac > 0.90)))[:, 0]
        hi = (rib_zone & (frac >= 0.45) & (frac <= 0.78))[:, 0]
        col[hi, :] = COL_VEST_RIB
        col[groove, :] = COL_VEST_GROOVE
        # Subtle vertical stitching along outer edges.
        xs = np.linspace(0.0, 1.0, rw)
        stitch = (xs < 0.04) | (xs > 0.96)
        col[:, stitch] = COL_VEST_GROOVE
        rect_srgb[:] = col

    # --- Vest FRONT (local x: 4..124, y: 132..252 -> 120x120) ---
    vf = np.zeros((120, 120, 3), dtype=np.float32)
    quilted(vf, rows=4, pad_top=0.28)
    # Upper smooth chest plate + subtle seam.
    vf[88:, :] = COL_VEST
    vf[86:89, :] = COL_VEST_GROOVE
    # Sao Paulo shield patch on wearer's left chest (viewer's right -> high x in front rect).
    pw, ph = 36, 30
    patch = np.zeros((ph, pw, 3), dtype=np.float32)
    _paint_sp_patch(patch)
    px0, py0 = 68, 76
    vf[py0:py0 + ph, px0:px0 + pw] = patch
    tile[132:252, 4:124] = _own(vf)

    # --- Vest BACK (local x: 132..252, y: 132..252 -> 120x120) ---
    vb = np.zeros((120, 120, 3), dtype=np.float32)
    quilted(vb, rows=4, pad_top=0.32)
    vb[80:, :] = COL_VELCRO
    vb[78:81, :] = COL_VEST_GROOVE
    # Bold white "POLÍCIA" across upper back velcro panel.
    tw, th = 104, 28
    tm = _text_mask("POLÍCIA", tw, th)
    sub = vb[86:86 + th, 8:8 + tw]
    a = tm[..., None]
    vb[86:86 + th, 8:8 + tw] = sub * (1.0 - a) + COL_GREY_TXT * a
    tile[132:252, 132:252] = _own(vb)

    # --- Beret (local x: 4..124, y: 4..60 -> 120x56) ---
    br = np.zeros((56, 120, 3), dtype=np.float32)
    ys = np.linspace(0.0, 1.0, 56)[:, None]
    shade = np.clip(0.84 + 0.24 * ys, 0.72, 1.08)
    br[:] = COL_BERET * shade[..., None]
    # Dark black leather rim band at the bottom (row 0..10).
    br[:10, :] = COL_RIM
    br[10:12, :] = COL_BERET_DARK
    tile[4:60, 4:124] = _own(br)

    # --- Tactical gear dark / pouches / belt / drop-leg / boots (local x: 132..252, y: 4..60 -> 120x56) ---
    tg = np.zeros((56, 120, 3), dtype=np.float32)
    ys = np.linspace(0.0, 1.0, 56)[:, None]
    tg[:] = COL_GEAR
    # Subtle flap / bevel highlight near top and dark seam line.
    tg[38:41, :] = COL_VELCRO
    tg[41:, :] = COL_GEAR_HI
    tg[:4, :] = COL_VELCRO
    tile[4:60, 132:252] = _own(tg)

    # --- Vest straps & sides (local x: 4..124, y: 66..126 -> 120x60) ---
    vs = np.zeros((60, 120, 3), dtype=np.float32)
    quilted(vs, rows=3, pad_top=0.0)
    tile[66:126, 4:124] = _own(vs)

    # --- Solid dark black buckle / boot sole (local x: 132..252, y: 66..126 -> 120x60) ---
    bk = np.zeros((60, 120, 3), dtype=np.float32)
    bk[:] = COL_BLACK
    bk[20:40, 20:100] = COL_GEAR_HI * 0.85
    tile[66:126, 132:252] = _own(bk)

    # Write into unused 'gear' tile (alpha = 0 means OWN direct RGB in living.gdshader).
    page[768:1024, 256:512, :3] = tile
    page[768:1024, 256:512, 3] = 0.0

    def uv_rect(lx0, ly0, lw, lh):
        return ((256 + lx0) / SIZE, (768 + ly0) / SIZE, lw / SIZE, lh / SIZE)

    return dict(
        front=uv_rect(4, 132, 120, 120),
        back=uv_rect(132, 132, 120, 120),
        beret=uv_rect(4, 4, 120, 56),
        gear=uv_rect(132, 4, 120, 56),
        sides=uv_rect(4, 66, 120, 60),
        buckle=uv_rect(132, 66, 120, 60),
    )

def _clean_uniform_clothing(page, parts, paged):
    """Cleans the slate grey-blue shirt (top), adds cargo pocket flaps/knee seams (legs),
    and turns shoes into solid dark tactical boots."""
    # Shirt (top): clean even shading (removes dark VRoid hem line) + subtle collar & cuffs.
    top = parts["top"]
    tc = paged["top"].reshape(-1, 3, 2)
    who, bary = raster(np.arange(len(top.p)).reshape(-1, 3), tc, SIZE)
    ys, xs = np.nonzero(who >= 0)
    tri, b = who[ys, xs], bary[ys, xs]
    at = np.einsum("nk,nkj->nj", b, top.p.reshape(-1, 3, 3)[tri])
    lum = np.clip(page[ys, xs, 0], 0.45, 0.54)
    page[ys, xs, 0] = lum
    page[ys, xs, 1] = 0.0
    page[ys, xs, 2] = 0.0
    page[ys, xs, 3] = 0.0

    # Cargo pants (legs): subtle side pocket outline and knee seam shadows.
    if "legs" in parts:
        legs = parts["legs"]
        lc = paged["legs"].reshape(-1, 3, 2)
        wl, bl = raster(np.arange(len(legs.p)).reshape(-1, 3), lc, SIZE)
        yl, xl = np.nonzero(wl >= 0)
        tl, br = wl[yl, xl], bl[yl, xl]
        atl = np.einsum("nk,nkj->nj", br, legs.p.reshape(-1, 3, 3)[tl])
        nol = np.einsum("nk,nkj->nj", br, legs.n.reshape(-1, 3, 3)[tl])
        ll = np.clip(page[yl, xl, 0], 0.44, 0.54)
        y_lo, y_hi = float(atl[:, 1].min()), float(atl[:, 1].max())
        span = max(0.3, y_hi - y_lo)
        # Side cargo pockets on outer thighs.
        outer = (np.abs(atl[:, 0]) > 0.085) & (np.abs(nol[:, 0]) > 0.45)
        y_p0, y_p1 = y_lo + span * 0.50, y_lo + span * 0.72
        z_p = np.abs(atl[:, 2]) < 0.058
        pocket_edge = outer & z_p & (
            (np.abs(atl[:, 1] - y_p0) < 0.006) |
            (np.abs(atl[:, 1] - y_p1) < 0.006) |
            (np.abs(atl[:, 1] - (y_p1 - 0.040)) < 0.006) |
            (np.abs(np.abs(atl[:, 2]) - 0.054) < 0.006) & (atl[:, 1] >= y_p0) & (atl[:, 1] <= y_p1)
        )
        # Knee seams horizontally across front of legs.
        knee_y = y_lo + span * 0.36
        knee = (nol[:, 2] > 0.3) & (np.abs(atl[:, 1] - knee_y) < 0.005)
        # Back pocket flaps.
        back_y = y_hi - span * 0.14
        back_p = (nol[:, 2] < -0.5) & (np.abs(atl[:, 0]) > 0.028) & (np.abs(atl[:, 0]) < 0.115) & (
            (np.abs(atl[:, 1] - back_y) < 0.006) | (np.abs(atl[:, 1] - (back_y - 0.045)) < 0.005)
        )
        ll = np.where(pocket_edge | knee | back_p, ll * 0.72, ll)
        page[yl, xl, 0] = ll
        page[yl, xl, 1] = 0.0
        page[yl, xl, 2] = 0.0
        page[yl, xl, 3] = 0.0

    # Combat boots (shoes): crisp solid charcoal-black with subtle sole contrast.
    if "shoes" in parts:
        shoes = parts["shoes"]
        sc = paged["shoes"].reshape(-1, 3, 2)
        ws, bs = raster(np.arange(len(shoes.p)).reshape(-1, 3), sc, SIZE)
        ys2, xs2 = np.nonzero(ws >= 0)
        ts, b2 = ws[ys2, xs2], bs[ys2, xs2]
        ats = np.einsum("nk,nkj->nj", b2, shoes.p.reshape(-1, 3, 3)[ts])
        sl = np.where(ats[:, 1] < 0.022, 0.36, 0.50)
        page[ys2, xs2, 0] = sl
        page[ys2, xs2, 1] = 0.0
        page[ys2, xs2, 2] = 0.0
        page[ys2, xs2, 3] = 0.0

# ---------------------------------------------------------------------------
# Lightweight procedural mesh builders (clockwise winding for Godot!)
# ---------------------------------------------------------------------------
class _Builder:
    def __init__(self):
        self.p, self.n, self.uv, self.t, self.ids, self.w, self.reg = [], [], [], [], [], [], []

    def add_quad(self, a, b, c, d, uva, uvb, uvc, uvd, bone_idx, region=OWN, double=False):
        a, b, c, d = [np.asarray(x, dtype=np.float32) for x in (a, b, c, d)]
        nrm = np.cross(b - a, c - a)
        ln = np.linalg.norm(nrm)
        nrm = nrm / ln if ln > 1e-8 else np.array([0.0, 1.0, 0.0], dtype=np.float32)
        base = len(self.p)
        for v, uv in ((a, uva), (b, uvb), (c, uvc), (d, uvd)):
            self.p.append(v); self.n.append(nrm); self.uv.append(np.asarray(uv, dtype=np.float32))
            self.ids.append((bone_idx, bone_idx)); self.w.append(1.0); self.reg.append(region)
        # Godot clockwise front faces (vroid.py flips Blender CCW -> Godot CW).
        self.t.append((base, base + 2, base + 1))
        self.t.append((base, base + 3, base + 2))
        if double:
            b2 = len(self.p)
            for v, uv in ((a, uva), (b, uvb), (c, uvc), (d, uvd)):
                self.p.append(v); self.n.append(-nrm); self.uv.append(np.asarray(uv, dtype=np.float32))
                self.ids.append((bone_idx, bone_idx)); self.w.append(1.0); self.reg.append(region)
            self.t.append((b2, b2 + 1, b2 + 2))
            self.t.append((b2, b2 + 2, b2 + 3))

    def add_box(self, center, half, uv_rect, bone_idx, rot=None):
        u0, v0, du, dv = uv_rect
        c = np.asarray(center, dtype=np.float32)
        h = np.asarray(half, dtype=np.float32)
        R = np.eye(3, dtype=np.float32) if rot is None else np.asarray(rot, dtype=np.float32)
        def pt(sx, sy, sz):
            return c + R @ (h * np.array([sx, sy, sz], dtype=np.float32))
        faces = [
            # +z front, -z back, +x left, -x right, +y top, -y bottom
            (pt(-1, -1, 1), pt(1, -1, 1), pt(1, 1, 1), pt(-1, 1, 1)),
            (pt(1, -1, -1), pt(-1, -1, -1), pt(-1, 1, -1), pt(1, 1, -1)),
            (pt(1, -1, 1), pt(1, -1, -1), pt(1, 1, -1), pt(1, 1, 1)),
            (pt(-1, -1, -1), pt(-1, -1, 1), pt(-1, 1, 1), pt(-1, 1, -1)),
            (pt(-1, 1, 1), pt(1, 1, 1), pt(1, 1, -1), pt(-1, 1, -1)),
            (pt(-1, -1, -1), pt(1, -1, -1), pt(1, -1, 1), pt(-1, -1, 1)),
        ]
        # Map outward face normals properly (counter-clockwise outward -> add_quad converts to CW).
        for p0, p1, p2, p3 in faces:
            self.add_quad(p0, p1, p2, p3, (u0, v0), (u0 + du, v0), (u0 + du, v0 + dv), (u0, v0 + dv), bone_idx)

    def add_ring(self, y0, y1, rx0, rz0, rx1, rz1, cx, cz0, cz1, uv_rect, bone_idx, segs=18, thick=0.012):
        u0, v0, du, dv = uv_rect
        for i in range(segs):
            a0 = i / segs * math.tau
            a1 = (i + 1) / segs * math.tau
            c0, s0 = math.cos(a0), math.sin(a0)
            c1, s1 = math.cos(a1), math.sin(a1)
            # Outer wall
            p0 = (cx + s0 * rx0, y0, cz0 + c0 * rz0)
            p1 = (cx + s1 * rx0, y0, cz0 + c1 * rz0)
            p2 = (cx + s1 * rx1, y1, cz1 + c1 * rz1)
            p3 = (cx + s0 * rx1, y1, cz1 + c0 * rz1)
            ua = u0 + (i / segs) * du
            ub = u0 + ((i + 1) / segs) * du
            self.add_quad(p0, p1, p2, p3, (ua, v0), (ub, v0), (ub, v0 + dv), (ua, v0 + dv), bone_idx)
            # Top & bottom rim caps so bands look solid from above/below.
            if thick > 0:
                q0 = (cx + s0 * max(0.01, rx0 - thick), y0, cz0 + c0 * max(0.01, rz0 - thick))
                q1 = (cx + s1 * max(0.01, rx0 - thick), y0, cz0 + c1 * max(0.01, rz0 - thick))
                q2 = (cx + s1 * max(0.01, rx1 - thick), y1, cz1 + c1 * max(0.01, rz1 - thick))
                q3 = (cx + s0 * max(0.01, rx1 - thick), y1, cz1 + c0 * max(0.01, rz1 - thick))
                self.add_quad(p3, p2, q2, q3, (ua, v0 + dv), (ub, v0 + dv), (ub, v0 + dv), (ua, v0 + dv), bone_idx)
                self.add_quad(q0, q1, p1, p0, (ua, v0), (ub, v0), (ub, v0), (ua, v0), bone_idx)

    def to_dict(self):
        return dict(
            p=np.array(self.p, dtype=np.float32),
            n=np.array(self.n, dtype=np.float32),
            uv=np.array(self.uv, dtype=np.float32),
            t=np.array(self.t, dtype=np.int32),
            ids=np.array(self.ids, dtype=np.uint8),
            w=np.array(self.w, dtype=np.float32),
            region=np.array(self.reg, dtype=np.uint8),
        )

def _rot_z(deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0.0], [s, c, 0.0], [0.0, 0.0, 1.0]], dtype=np.float32)

def _rot_x(deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return np.array([[1.0, 0.0, 0.0], [0.0, c, -s], [0.0, s, c]], dtype=np.float32)

def _slice_bounds(pts, y, band=0.045, max_abs_x=0.18):
    m = (np.abs(pts[:, 1] - y) < band) & (np.abs(pts[:, 0]) < max_abs_x)
    if m.sum() < 6:
        m = np.abs(pts[:, 1] - y) < band * 2.0
    sub = pts[m]
    return float(np.percentile(sub[:, 0], 98)), float(np.percentile(sub[:, 0], 2)), float(np.percentile(sub[:, 2], 98)), float(np.percentile(sub[:, 2], 2))

def _build_vest(b, top_pts, joints, rects, lod_idx):
    """Builds a fitted 3D quilted tactical vest with front SP patch, back POLÍCIA panel,
    side cummerbunds, and thick shoulder straps."""
    chest_b = BONES.index("chest")
    hips_b = BONES.index("hips")
    y_bot = float(joints["hips"][1]) + 0.088
    y_top = float(joints["armL"][1]) - 0.018
    y_sh = float(joints["armL"][1]) + 0.032
    # Fit chest/waist cross-sections from actual shirt torso vertices (excludes sleeves).
    arm_x = float(abs(joints["armL"][0])) + 0.018
    rows = 4 if lod_idx == 0 else (2 if lod_idx == 1 else 1)
    pad = 0.012
    def sample_plate(y, side_sign):
        xl, xr, zf, zb = _slice_bounds(top_pts, y, band=0.045, max_abs_x=arm_x)
        # Keep plate snug across chest and clear of arms.
        hw = min(0.138, max(0.112, 0.5 * (xl - xr) * 0.88))
        z = (zf + pad) if side_sign > 0 else (zb - pad)
        return hw, z

    # Front and back curved plates (5 columns across chest for smooth wrap!).
    cols = 5 if lod_idx == 0 else (3 if lod_idx == 1 else 2)
    def build_plate(sign, uv_rect):
        u0, v0, du, dv = uv_rect
        for r in range(rows):
            t0, t1 = r / rows, (r + 1) / rows
            y0 = y_bot + (y_top - y_bot) * t0
            y1 = y_bot + (y_top - y_bot) * t1
            hw0, z0 = sample_plate(y0, sign)
            hw1, z1 = sample_plate(y1, sign)
            bone = hips_b if (y0 + y1) * 0.5 < joints["spine"][1] + 0.03 else chest_b
            for c in range(cols):
                s0, s1 = c / cols, (c + 1) / cols
                x_dir = 1.0 if sign > 0 else -1.0
                fx0 = (-1.0 + 2.0 * s0) * x_dir
                fx1 = (-1.0 + 2.0 * s1) * x_dir
                bulge0 = 0.011 * (1.0 - fx0 * fx0) * sign
                bulge1 = 0.011 * (1.0 - fx1 * fx1) * sign
                p0 = (fx0 * hw0, y0, z0 + bulge0)
                p1 = (fx1 * hw0, y0, z0 + bulge1)
                p2 = (fx1 * hw1, y1, z1 + bulge1)
                p3 = (fx0 * hw1, y1, z1 + bulge0)
                ua = u0 + s0 * du; ub = u0 + s1 * du
                va = v0 + t0 * dv; vb = v0 + t1 * dv
                b.add_quad(p0, p1, p2, p3, (ua, va), (ub, va), (ub, vb), (ua, vb), bone)
                # Return edge into body so vest looks solid/thick from side and top.
                if r == rows - 1:
                    b.add_quad(p3, p2, (p2[0], p2[1], p2[2] - sign * 0.026), (p3[0], p3[1], p3[2] - sign * 0.026), (ua, vb), (ub, vb), (ub, vb), (ua, vb), bone)
                if r == 0:
                    b.add_quad((p0[0], p0[1], p0[2] - sign * 0.026), (p1[0], p1[1], p1[2] - sign * 0.026), p1, p0, (ua, va), (ub, va), (ub, va), (ua, va), bone)
    build_plate(1.0, rects["front"])
    build_plate(-1.0, rects["back"])

    # Side cummerbund straps connecting front and back plates under the arms.
    hw_b, zf_b = sample_plate(y_bot, 1.0)
    _, zb_b = sample_plate(y_bot, -1.0)
    hw_m, zf_m = sample_plate(y_bot + (y_top - y_bot) * 0.55, 1.0)
    _, zb_m = sample_plate(y_bot + (y_top - y_bot) * 0.55, -1.0)
    y_side_hi = y_bot + (y_top - y_bot) * 0.58
    u0, v0, du, dv = rects["sides"]
    for side in (-1.0, 1.0):
        p0 = (side * hw_b, y_bot, zf_b if side > 0 else zb_b)
        p1 = (side * hw_b, y_bot, zb_b if side > 0 else zf_b)
        p2 = (side * hw_m, y_side_hi, zb_m if side > 0 else zf_m)
        p3 = (side * hw_m, y_side_hi, zf_m if side > 0 else zb_m)
        b.add_quad(p0, p1, p2, p3, (u0, v0), (u0 + du, v0), (u0 + du, v0 + dv), (u0, v0 + dv), chest_b)

    # Thick shoulder straps hugging the shoulders from front plate to back plate.
    hw_t, zf_t = sample_plate(y_top, 1.0)
    _, zb_t = sample_plate(y_top, -1.0)
    for side in (-1.0, 1.0):
        xc = side * min(0.088, hw_t * 0.68)
        sw = 0.026
        b.add_box((xc, y_sh + 0.008, (zf_t + zb_t) * 0.5), (sw, 0.012, (zf_t - zb_t) * 0.48), rects["sides"], chest_b)
        b.add_box((xc, (y_top + y_sh) * 0.5, zf_t - 0.008), (sw, (y_sh - y_top) * 0.58, 0.014), rects["sides"], chest_b)
        b.add_box((xc, (y_top + y_sh) * 0.5, zb_t + 0.008), (sw, (y_sh - y_top) * 0.58, 0.014), rects["sides"], chest_b)

def _build_belt_and_pouches(b, legs_pts, joints, rects, lod_idx):
    """Black tactical belt around waist, front rectangular buckle, and two chunky hip pouches."""
    hips_b = BONES.index("hips")
    y_belt = float(joints["hips"][1]) + 0.048
    xl, xr, zf, zb = _slice_bounds(legs_pts, y_belt, band=0.050, max_abs_x=0.22)
    rx = max(0.132, 0.5 * (xl - xr) + 0.016)
    rz = max(0.105, 0.5 * (zf - zb) + 0.020)
    cx = 0.5 * (xl + xr)
    cz = 0.5 * (zf + zb)
    segs = 18 if lod_idx == 0 else (12 if lod_idx == 1 else 8)
    b.add_ring(y_belt - 0.028, y_belt + 0.028, rx, rz, rx, rz, cx, cz, cz, rects["gear"], hips_b, segs=segs, thick=0.012)
    # Front buckle
    b.add_box((cx, y_belt, cz + rz + 0.006), (0.032, 0.026, 0.012), rects["buckle"], hips_b)
    # Two snug chunky hip utility pouches (left and right).
    for side in (-1.0, 1.0):
        b.add_box((cx + side * (rx + 0.010), y_belt - 0.016, cz + 0.006), (0.024, 0.048, 0.042), rects["gear"], hips_b)

def _build_drop_leg_pouch(b, legs_pts, joints, rects, lod_idx):
    """Black drop-leg pouch with two horizontal thigh straps on wearer's left thigh (+x)."""
    thigh_b = BONES.index("thighL")
    y_mid = 0.55 * float(joints["thighL"][1]) + 0.45 * float(joints["shinL"][1]) + 0.01
    lt = legs_pts[(legs_pts[:, 0] > 0.01) & (np.abs(legs_pts[:, 1] - y_mid) < 0.09)]
    if len(lt) < 6:
        cx, cz, rx, rz = float(joints["thighL"][0]), float(joints["thighL"][2]), 0.064, 0.068
    else:
        xl, xr = float(np.percentile(lt[:, 0], 98)), float(np.percentile(lt[:, 0], 2))
        zf, zb = float(np.percentile(lt[:, 2], 98)), float(np.percentile(lt[:, 2], 2))
        cx, cz = 0.5 * (xl + xr), 0.5 * (zf + zb)
        rx, rz = max(0.056, 0.5 * (xl - xr) + 0.006), max(0.060, 0.5 * (zf - zb) + 0.008)
    segs = 14 if lod_idx == 0 else (10 if lod_idx == 1 else 6)
    for dy in (-0.036, 0.036):
        b.add_ring(y_mid + dy - 0.012, y_mid + dy + 0.012, rx, rz, rx, rz, cx, cz, cz, rects["gear"], thigh_b, segs=segs, thick=0.006)
    # Snug outer pouch mounted on left thigh (+x).
    b.add_box((cx + rx + 0.012, y_mid + 0.002, cz), (0.022, 0.064, 0.044), rects["gear"], thigh_b)

def _build_beret(b, head_pts, joints, rects, lod_idx):
    """Slate blue-grey wool beret with dark black rim band, tilted cleanly down over wearer's left (+x)."""
    head_b = BONES.index("head")
    top_y = float(np.percentile(head_pts[:, 1], 99.5))
    mid_x = float(np.median(head_pts[:, 0]))
    mid_z = float(np.median(head_pts[:, 2]))
    wide = float(np.percentile(head_pts[:, 0], 97) - np.percentile(head_pts[:, 0], 3))
    r_base = max(0.105, wide * 0.54)
    # Tilt matches reference image: high on viewer's left (-x), drooping down on viewer's right (+x).
    R = _rot_z(-15.0) @ _rot_x(-8.0)
    center = np.array([mid_x + 0.014, top_y - 0.052, mid_z + 0.006], dtype=np.float32)
    u0, v0, du, dv = rects["beret"]
    segs = 18 if lod_idx == 0 else (12 if lod_idx == 1 else 8)
    # Profiles (radius_scale, y_local, v_frac) from rim up to soft puffed crown.
    rings = [
        (0.95, -0.018, 0.02),
        (1.00, 0.002, 0.18),
        (1.24, 0.026, 0.42),
        (1.22, 0.056, 0.72),
        (0.86, 0.082, 0.90),
        (0.04, 0.090, 0.99),
    ]
    def ring_pt(rs, yl, ang, side_pull=0.0):
        # Soft puff drapes toward +x (wearer's left).
        lx = math.sin(ang) * r_base * rs + side_pull
        lz = math.cos(ang) * r_base * rs * 1.06
        return center + R @ np.array([lx, yl, lz], dtype=np.float32)
    for k in range(len(rings) - 1):
        rs0, y0, vf0 = rings[k]
        rs1, y1, vf1 = rings[k + 1]
        pull0 = 0.022 if k >= 2 else 0.0
        pull1 = 0.022 if k + 1 >= 2 else 0.0
        for i in range(segs):
            a0 = i / segs * math.tau
            a1 = (i + 1) / segs * math.tau
            p0 = ring_pt(rs0, y0, a0, pull0)
            p1 = ring_pt(rs0, y0, a1, pull0)
            p2 = ring_pt(rs1, y1, a1, pull1)
            p3 = ring_pt(rs1, y1, a0, pull1)
            ua = u0 + (i / segs) * du; ub = u0 + ((i + 1) / segs) * du
            va = v0 + vf0 * dv; vb = v0 + vf1 * dv
            b.add_quad(p0, p1, p2, p3, (ua, va), (ub, va), (ub, vb), (ua, vb), head_b)

def _build_boot_cuffs(b, shoes_pts, joints, rects, lod_idx):
    """Extends dark tactical combat boots up the shins to match the reference photo."""
    segs = 12 if lod_idx == 0 else (8 if lod_idx == 1 else 6)
    for side, bn in ((1.0, "shinL"), (-1.0, "shinR")):
        m = (shoes_pts[:, 0] * side) > 0.01
        if m.sum() < 4:
            continue
        sub = shoes_pts[m]
        y_lo = max(0.055, float(sub[:, 1].max()) - 0.025)
        y_hi = y_lo + 0.165
        cx = float(joints["footL" if side > 0 else "footR"][0])
        cz = float(joints["footL" if side > 0 else "footR"][2]) + 0.008
        rx, rz = 0.054, 0.060
        b.add_ring(y_lo, y_hi, rx, rz, rx * 1.06, rz * 1.06, cx, cz, cz, rects["gear"], BONES.index(bn), segs=segs, thick=0.008)

def apply(levels, page, parts, paged, joints):
    """Paints the uniform textures and attaches the 3D beret, tactical vest, belt/pouches,
    drop-leg pouch, and combat boot cuffs across all 3 LOD levels."""
    rects = _paint_atlas_tile(page)
    _clean_uniform_clothing(page, parts, paged)
    top_pts = parts["top"].p
    legs_pts = parts["legs"].p if "legs" in parts else top_pts
    head_pts = np.concatenate([parts[k].p for k in ("face", "hair") if k in parts])
    shoes_pts = parts["shoes"].p if "shoes" in parts else np.zeros((0, 3), dtype=np.float32)

    for lod_idx, level in enumerate(levels):
        b = _Builder()
        _build_vest(b, top_pts, joints, rects, lod_idx)
        _build_belt_and_pouches(b, legs_pts, joints, rects, lod_idx)
        _build_drop_leg_pouch(b, legs_pts, joints, rects, lod_idx)
        _build_beret(b, head_pts, joints, rects, lod_idx)
        if len(shoes_pts):
            _build_boot_cuffs(b, shoes_pts, joints, rects, lod_idx)
        gear = b.to_dict()
        base = len(level["p"])
        for key in ("p", "n", "uv", "ids", "w", "region"):
            level[key] = np.concatenate([level[key], gear[key].astype(level[key].dtype)])
        level["t"] = np.concatenate([level["t"], gear["t"].astype(level["t"].dtype) + base])
