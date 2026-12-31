"""Build high-detail stylized urban street props at true real-world heights.

Directly in Godot coordinates (X right, Y up from Y=0, Z back).
Includes per-vertex AO in color attribute, rich multi-part geometry, true-scale
dimensions, separate 3D recyclables + translucent blue outer bag shell, and
exports build/props/props.json for tools/props/bake_props.gd.

Usage:
  /Applications/Blender.app/Contents/MacOS/Blender --background --python tools/props/build_props.py
"""
import json
import math
import os
import sys

import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import make_atlas  # noqa: E402

OUT_DIR = os.path.join(ROOT, "build", "props")
JSON_PATH = os.path.join(OUT_DIR, "props.json")


def tile_uv(name, u, v, pad=0.012):
    u0, v0, u1, v1 = make_atlas.tile_uv_box(name, pad=pad)
    return (u0 + u * (u1 - u0), v0 + v * (v1 - v0))


def _norm(v):
    l = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    return (v[0] / l, v[1] / l, v[2] / l) if l > 1e-8 else (0.0, 1.0, 0.0)


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def _add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def _scale(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def _rot_pt(p, rot):
    v = rot @ Vector(p)
    return (v.x, v.y, v.z)


class MeshBuilder:
    """Stores [x, y, z, nx, ny, nz, u, v, r, g, b] vertices with Godot CW winding."""

    def __init__(self, ground_ao=0.35):
        self.verts = {}
        self.vert_list = []
        self.indices = []
        self.ground_ao = ground_ao
        self.tint = (1.0, 1.0, 1.0)
        self.ao_mul = 1.0

    def set_color(self, r, g, b, ao=1.0):
        self.tint = (r, g, b)
        self.ao_mul = ao

    def reset_color(self):
        self.tint = (1.0, 1.0, 1.0)
        self.ao_mul = 1.0

    def _vertex_col(self, pos, ao_override=None):
        ao = self.ao_mul if ao_override is None else ao_override
        if self.ground_ao > 0.0:
            t = max(0.0, min(1.0, pos[1] / self.ground_ao))
            ao *= 0.72 + 0.28 * (t * t * (3.0 - 2.0 * t))
        ao = max(0.32, min(1.12, ao))
        return (self.tint[0] * ao, self.tint[1] * ao, self.tint[2] * ao)

    def _push(self, pos, nrm, uv, ao=None):
        col = self._vertex_col(pos, ao)
        key = (
            round(pos[0], 4), round(pos[1], 4), round(pos[2], 4),
            round(nrm[0], 3), round(nrm[1], 3), round(nrm[2], 3),
            round(uv[0], 4), round(uv[1], 4),
            round(col[0], 2), round(col[1], 2), round(col[2], 2),
        )
        idx = self.verts.get(key)
        if idx is None:
            idx = len(self.vert_list)
            self.verts[key] = idx
            self.vert_list.append([
                pos[0], pos[1], pos[2],
                nrm[0], nrm[1], nrm[2],
                uv[0], uv[1],
                col[0], col[1], col[2],
            ])
        return idx

    def tri(self, p0, p1, p2, n0, n1, n2, uv0, uv1, uv2, desired_out=None, aos=(None, None, None)):
        if desired_out is not None:
            fn = _cross(_sub(p1, p0), _sub(p2, p0))
            if _dot(fn, desired_out) > 0.0:
                p1, p2 = p2, p1
                n1, n2 = n2, n1
                uv1, uv2 = uv2, uv1
                aos = (aos[0], aos[2], aos[1])
        i0 = self._push(p0, n0, uv0, aos[0])
        i1 = self._push(p1, n1, uv1, aos[1])
        i2 = self._push(p2, n2, uv2, aos[2])
        self.indices.extend((i0, i1, i2))

    def quad(self, p0, p1, p2, p3, tile, uvs=None, nrms=None, desired_out=None, aos=(None, None, None, None)):
        if uvs is None:
            uvs = [(0, 0), (1, 0), (1, 1), (0, 1)]
        t_uvs = [tile_uv(tile, u, v) for u, v in uvs]
        if desired_out is None:
            desired_out = _norm(_cross(_sub(p1, p0), _sub(p2, p0)))
        if nrms is None:
            n = _norm(desired_out)
            nrms = [n, n, n, n]
        self.tri(p0, p1, p2, nrms[0], nrms[1], nrms[2], t_uvs[0], t_uvs[1], t_uvs[2], desired_out, (aos[0], aos[1], aos[2]))
        self.tri(p0, p2, p3, nrms[0], nrms[2], nrms[3], t_uvs[0], t_uvs[2], t_uvs[3], desired_out, (aos[0], aos[2], aos[3]))

    def box(self, center, size, tile, rot=None, uv_scale=(1.0, 1.0), top_tile=None, side_tile=None, ao=None):
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        R = rot if rot is not None else Matrix.Identity(3)

        def xf(p):
            v = R @ Vector(p)
            return (center[0] + v.x, center[1] + v.y, center[2] + v.z)

        def xfn(n):
            v = R @ Vector(n)
            return _norm((v.x, v.y, v.z))

        st = side_tile or tile
        tt = top_tile or tile
        faces = [
            ([(-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz)], (0, 0, 1), st),
            ([(hx, -hy, -hz), (-hx, -hy, -hz), (-hx, hy, -hz), (hx, hy, -hz)], (0, 0, -1), st),
            ([(hx, -hy, hz), (hx, -hy, -hz), (hx, hy, -hz), (hx, hy, hz)], (1, 0, 0), st),
            ([(-hx, -hy, -hz), (-hx, -hy, hz), (-hx, hy, hz), (-hx, hy, -hz)], (-1, 0, 0), st),
            ([(-hx, hy, hz), (hx, hy, hz), (hx, hy, -hz), (-hx, hy, -hz)], (0, 1, 0), tt),
            ([(-hx, -hy, -hz), (hx, -hy, -hz), (hx, -hy, hz), (-hx, -hy, hz)], (0, -1, 0), tt),
        ]
        us, vs = uv_scale
        aos = (ao, ao, ao, ao) if ao is not None else (None, None, None, None)
        for pts, n, tl in faces:
            self.quad(
                xf(pts[0]), xf(pts[1]), xf(pts[2]), xf(pts[3]), tl,
                uvs=[(0, 0), (min(1, us), 0), (min(1, us), min(1, vs)), (0, min(1, vs))],
                desired_out=xfn(n), aos=aos,
            )

    def bevel_box(self, center, size, tile, bev=0.015, rot=None):
        """Chamfered 3-tier box giving crisp light-catching edges."""
        w, h, d = size
        b = min(bev, w * 0.2, h * 0.2, d * 0.2)
        self.box(center, (w, h - b * 2, d - b * 2), tile, rot=rot)
        self.box(center, (w - b * 2, h, d - b * 2), tile, rot=rot)
        self.box(center, (w - b * 2, h - b * 2, d), tile, rot=rot)

    def tapered_cyl(self, p0, p1, r0, r1, segs, tile, cap0=True, cap1=True, smooth=True, v0=0.0, v1=1.0, ao=None):
        axis = _sub(p1, p0)
        length = math.sqrt(_dot(axis, axis))
        if length < 1e-6:
            return
        d = _scale(axis, 1.0 / length)
        ref = (0, 0, 1) if abs(d[1]) > 0.9 else (0, 1, 0)
        tx = _norm(_cross(ref, d))
        ty = _norm(_cross(d, tx))

        ring0, ring1, rads = [], [], []
        for i in range(segs):
            a = math.tau * i / segs
            rn = _add(_scale(tx, math.cos(a)), _scale(ty, math.sin(a)))
            rads.append(rn)
            ring0.append(_add(p0, _scale(rn, r0)))
            ring1.append(_add(p1, _scale(rn, r1)))

        slope = (r0 - r1) / length
        aos4 = (ao, ao, ao, ao) if ao is not None else (None, None, None, None)
        for i in range(segs):
            j = (i + 1) % segs
            u0, u1 = i / segs, (i + 1) / segs
            out = _norm(_add(_scale(_add(rads[i], rads[j]), 0.5), _scale(d, slope)))
            if smooth:
                n0 = _norm(_add(rads[i], _scale(d, slope)))
                n1 = _norm(_add(rads[j], _scale(d, slope)))
                nrms = [n0, n1, n1, n0]
            else:
                nrms = [out, out, out, out]
            self.quad(ring0[i], ring0[j], ring1[j], ring1[i], tile,
                      uvs=[(u0, v0), (u1, v0), (u1, v1), (u0, v1)],
                      nrms=nrms, desired_out=out, aos=aos4)

        aos3 = (ao, ao, ao) if ao is not None else (None, None, None)
        if cap0 and r0 > 1e-5:
            nb = _scale(d, -1.0)
            uvc = tile_uv(tile, 0.5, 0.5)
            for i in range(segs):
                j = (i + 1) % segs
                self.tri(p0, ring0[j], ring0[i], nb, nb, nb, uvc, uvc, uvc, nb, aos3)
        if cap1 and r1 > 1e-5:
            nt = d
            uvc = tile_uv(tile, 0.5, 0.5)
            for i in range(segs):
                j = (i + 1) % segs
                self.tri(p1, ring1[i], ring1[j], nt, nt, nt, uvc, uvc, uvc, nt, aos3)

    def tube(self, points, radii, segs, tile, closed=False, cap_ends=True, smooth=True, ao=None):
        n = len(points)
        if n < 2:
            return
        if isinstance(radii, (int, float)):
            radii = [float(radii)] * n
        tangents = []
        for i in range(n):
            a = points[(i - 1) % n] if closed else points[max(0, i - 1)]
            b = points[(i + 1) % n] if closed else points[min(n - 1, i + 1)]
            tangents.append(_norm(_sub(b, a)))

        d0 = tangents[0]
        ref = (0, 0, 1) if abs(d0[1]) > 0.9 else (0, 1, 0)
        tx = _norm(_cross(ref, d0))
        ty = _norm(_cross(d0, tx))
        frames = [(tx, ty)]
        for i in range(1, n):
            prev_t, cur_t = tangents[i - 1], tangents[i]
            axis = _cross(prev_t, cur_t)
            dot = max(-1.0, min(1.0, _dot(prev_t, cur_t)))
            al = math.sqrt(_dot(axis, axis))
            if al > 1e-6:
                rot = Matrix.Rotation(math.acos(dot), 3, Vector(_scale(axis, 1.0 / al)))
                tx = _rot_pt(tx, rot)
            tx = _norm(tx)
            ty = _norm(_cross(cur_t, tx))
            frames.append((tx, ty))

        rings, rvecs = [], []
        for i in range(n):
            fx, fy = frames[i]
            r = radii[i]
            pts, rns = [], []
            for s in range(segs):
                a = math.tau * s / segs
                rn = _norm(_add(_scale(fx, math.cos(a)), _scale(fy, math.sin(a))))
                rns.append(rn)
                pts.append(_add(points[i], _scale(rn, r)))
            rings.append(pts)
            rvecs.append(rns)

        steps = n if closed else n - 1
        aos4 = (ao, ao, ao, ao) if ao is not None else (None, None, None, None)
        for i in range(steps):
            ni = (i + 1) % n
            v0, v1 = i / max(1, steps), (i + 1) / max(1, steps)
            for s in range(segs):
                ns = (s + 1) % segs
                u0, u1 = s / segs, (s + 1) / segs
                out = _norm(_add(_add(rvecs[i][s], rvecs[i][ns]), _add(rvecs[ni][s], rvecs[ni][ns])))
                nrms = [rvecs[i][s], rvecs[i][ns], rvecs[ni][ns], rvecs[ni][s]] if smooth else [out] * 4
                self.quad(rings[i][s], rings[i][ns], rings[ni][ns], rings[ni][s], tile,
                          uvs=[(u0, v0), (u1, v0), (u1, v1), (u0, v1)],
                          nrms=nrms, desired_out=out, aos=aos4)

        if not closed and cap_ends:
            aos3 = (ao, ao, ao) if ao is not None else (None, None, None)
            if radii[0] > 1e-5:
                nb = _scale(tangents[0], -1.0)
                uvc = tile_uv(tile, 0.5, 0.5)
                for s in range(segs):
                    ns = (s + 1) % segs
                    self.tri(points[0], rings[0][ns], rings[0][s], nb, nb, nb, uvc, uvc, uvc, nb, aos3)
            if radii[-1] > 1e-5:
                nt = tangents[-1]
                uvc = tile_uv(tile, 0.5, 0.5)
                for s in range(segs):
                    ns = (s + 1) % segs
                    self.tri(points[-1], rings[-1][s], rings[-1][ns], nt, nt, nt, uvc, uvc, uvc, nt, aos3)

    def blob(self, center, rx, ry, rz, segs, rings, tile, wobble=0.0, seed=1, smooth=True, ao_shade=False):
        rng = np.random.default_rng(seed)
        grid_pts, grid_nrm, grid_ao = [], [], []
        for r in range(rings + 1):
            phi = math.pi * r / rings
            sp, cp = math.sin(phi), math.cos(phi)
            row_p, row_n, row_ao = [], [], []
            for s in range(segs):
                theta = math.tau * s / segs
                st, ct = math.sin(theta), math.cos(theta)
                dirv = (sp * ct, cp, sp * st)
                w = 1.0
                if wobble > 0.0 and 0 < r < rings:
                    w += wobble * (0.5 * math.sin(theta * 3.0 + seed) + 0.5 * math.cos(phi * 4.0 + theta * 2.0 + seed * 1.7))
                    w += rng.uniform(-wobble * 0.25, wobble * 0.25)
                px = center[0] + dirv[0] * rx * w
                py = center[1] + dirv[1] * ry * w
                pz = center[2] + dirv[2] * rz * w
                row_p.append((px, py, pz))
                nrm = _norm((dirv[0] / max(rx, 1e-4), dirv[1] / max(ry, 1e-4), dirv[2] / max(rz, 1e-4)))
                row_n.append(nrm)
                row_ao.append(0.62 + 0.46 * (nrm[1] * 0.5 + 0.5) if ao_shade else None)
            grid_pts.append(row_p)
            grid_nrm.append(row_n)
            grid_ao.append(row_ao)

        for r in range(rings):
            v0, v1 = 1.0 - r / rings, 1.0 - (r + 1) / rings
            for s in range(segs):
                ns = (s + 1) % segs
                u0, u1 = s / segs, (s + 1) / segs
                p00, p10 = grid_pts[r][s], grid_pts[r][ns]
                p11, p01 = grid_pts[r + 1][ns], grid_pts[r + 1][s]
                n00, n10 = grid_nrm[r][s], grid_nrm[r][ns]
                n11, n01 = grid_nrm[r + 1][ns], grid_nrm[r + 1][s]
                a00, a10 = grid_ao[r][s], grid_ao[r][ns]
                a11, a01 = grid_ao[r + 1][ns], grid_ao[r + 1][s]
                out = _norm(_add(_add(n00, n10), _add(n11, n01)))
                if r == 0:
                    self.tri(p00, p01, p11,
                             n00 if smooth else out, n01 if smooth else out, n11 if smooth else out,
                             tile_uv(tile, u0, v0), tile_uv(tile, u0, v1), tile_uv(tile, u1, v1),
                             out, (a00, a01, a11))
                elif r == rings - 1:
                    self.tri(p00, p01, p10,
                             n00 if smooth else out, n01 if smooth else out, n10 if smooth else out,
                             tile_uv(tile, u0, v0), tile_uv(tile, u0, v1), tile_uv(tile, u1, v0),
                             out, (a00, a01, a10))
                else:
                    nrms = [n00, n01, n11, n10] if smooth else [out] * 4
                    self.quad(p00, p01, p11, p10, tile,
                              uvs=[(u0, v0), (u0, v1), (u1, v1), (u1, v0)],
                              nrms=nrms, desired_out=out, aos=(a00, a01, a11, a10))

    def lathe(self, profile, segs, tile, center=(0, 0, 0), smooth=True, v_range=(0.0, 1.0)):
        rings = []
        for r, y in profile:
            ring = [
                (center[0] + math.cos(math.tau * s / segs) * r, center[1] + y, center[2] + math.sin(math.tau * s / segs) * r)
                for s in range(segs)
            ]
            rings.append((r, y, ring))
        y_min = profile[0][1]
        y_max = max(y_min + 1e-4, profile[-1][1])
        vr0, vr1 = v_range
        for k in range(len(rings) - 1):
            r0, y0, pts0 = rings[k]
            r1, y1, pts1 = rings[k + 1]
            v0 = vr0 + (vr1 - vr0) * ((y0 - y_min) / (y_max - y_min))
            v1 = vr0 + (vr1 - vr0) * ((y1 - y_min) / (y_max - y_min))
            dy, dr = y1 - y0, r0 - r1
            for s in range(segs):
                ns = (s + 1) % segs
                u0, u1 = s / segs, (s + 1) / segs
                a0, a1 = math.tau * s / segs, math.tau * ns / segs
                am = math.tau * (s + 0.5) / segs
                out = _norm((math.cos(am) * dy, dr, math.sin(am) * dy))
                if r0 < 1e-4:
                    n0 = (0, -1 if dy > 0 else 1, 0)
                    self.tri(pts0[0], pts1[ns], pts1[s], n0, out, out,
                             tile_uv(tile, 0.5, v0), tile_uv(tile, u1, v1), tile_uv(tile, u0, v1), out)
                elif r1 < 1e-4:
                    n1 = (0, 1 if dy > 0 else -1, 0)
                    self.tri(pts0[s], pts0[ns], pts1[0], out, out, n1,
                             tile_uv(tile, u0, v0), tile_uv(tile, u1, v0), tile_uv(tile, 0.5, v1), out)
                else:
                    n0 = _norm((math.cos(a0) * dy, dr, math.sin(a0) * dy))
                    n1 = _norm((math.cos(a1) * dy, dr, math.sin(a1) * dy))
                    nrms = [n0, n1, n1, n0] if smooth else [out] * 4
                    self.quad(pts0[s], pts0[ns], pts1[ns], pts1[s], tile,
                              uvs=[(u0, v0), (u1, v0), (u1, v1), (u0, v1)],
                              nrms=nrms, desired_out=out)

    def to_dict(self):
        return {"vertices": self.vert_list, "indices": self.indices}


# ---------------------------------------------------------------------------
# Prop builders — true real-world urban heights (Y=0 strictly at ground)
# ---------------------------------------------------------------------------

def build_cone():
    """M168: Standard ABNT/CET-SP orange traffic cone — EXACT 0.75 m tall."""
    m = MeshBuilder(ground_ao=0.14)
    # Heavy rubber square base with chamfered corners & bottom lip (pure orange bottom UV strip)
    m.bevel_box((0, 0.026, 0), (0.44, 0.052, 0.44), "cone_orange_white", bev=0.012)
    # Remap base box V strictly into [0.02..0.18] (solid orange, never hitting white collar bands)
    for v in m.vert_list:
        u0, v0, u1, v1 = make_atlas.tile_uv_box("cone_orange_white", pad=0.012)
        t = (v[7] - v0) / max(1e-6, v1 - v0)
        v[7] = v0 + (0.04 + 0.14 * t) * (v1 - v0)
    # Smooth tapered cone body with crisp reflective bands & rounded top lip (strict V pad away from tile above)
    prof = [
        (0.180, 0.068), (0.168, 0.14), (0.142, 0.26), (0.120, 0.37),
        (0.097, 0.49), (0.075, 0.60), (0.056, 0.70), (0.052, 0.732),
        (0.044, 0.746), (0.028, 0.750), (0.022, 0.732), (0.0, 0.725),
    ]
    m.lathe(prof, 24, "cone_orange_white", smooth=True, v_range=(0.04, 0.90))
    return m


def build_hydrant():
    """M159: Rich cast-iron red fire hydrant with flanges, bolts, pentagon caps & chains — 0.80 m tall."""
    m = MeshBuilder(ground_ao=0.18)
    prof = [
        (0.210, 0.0), (0.210, 0.048), (0.175, 0.062), (0.142, 0.088),
        (0.132, 0.120), (0.128, 0.480), (0.160, 0.505), (0.162, 0.548),
        (0.136, 0.568), (0.134, 0.618), (0.118, 0.680), (0.082, 0.732),
        (0.042, 0.755), (0.0, 0.760),
    ]
    m.lathe(prof, 20, "hydrant_red", smooth=True)
    # Top pentagon operating nut & washer collar
    m.tapered_cyl((0, 0.748, 0), (0, 0.764, 0), 0.048, 0.046, 12, "hydrant_red", smooth=True)
    m.tapered_cyl((0, 0.762, 0), (0, 0.802, 0), 0.036, 0.032, 5, "hydrant_red", smooth=False)
    # Decorative bonnet vertical ribs
    for i in range(6):
        a = math.tau * i / 6
        ca, sa = math.cos(a), math.sin(a)
        m.tube([(ca * 0.130, 0.58, sa * 0.130), (ca * 0.114, 0.66, sa * 0.114), (ca * 0.068, 0.735, sa * 0.068)],
               0.012, 5, "hydrant_red", smooth=True)
    # Base & collar hex bolts
    for i in range(8):
        a = math.tau * i / 8
        m.tapered_cyl((math.cos(a) * 0.178, 0.042, math.sin(a) * 0.178),
                      (math.cos(a) * 0.178, 0.072, math.sin(a) * 0.178), 0.015, 0.014, 6, "metal_silver", smooth=False)
        m.tapered_cyl((math.cos(a) * 0.146, 0.532, math.sin(a) * 0.146),
                      (math.cos(a) * 0.146, 0.562, math.sin(a) * 0.146), 0.013, 0.012, 6, "metal_silver", smooth=False)
    # Left & right hose nozzles + collars + pentagon caps + real link-style hanging chains
    for s in (-1, 1):
        m.tapered_cyl((s * 0.115, 0.40, 0), (s * 0.185, 0.40, 0), 0.076, 0.068, 16, "hydrant_red", smooth=True)
        m.tapered_cyl((s * 0.178, 0.40, 0), (s * 0.215, 0.40, 0), 0.078, 0.076, 16, "hydrant_red", smooth=True)
        m.tapered_cyl((s * 0.208, 0.40, 0), (s * 0.238, 0.40, 0), 0.072, 0.064, 5, "hydrant_red", smooth=False)
        m.tapered_cyl((s * 0.234, 0.40, 0), (s * 0.252, 0.40, 0), 0.032, 0.028, 5, "metal_silver", smooth=False)
        # Beaded link chain hanging down gracefully
        chain_pts = [
            (s * 0.228, 0.345, 0.0), (s * 0.232, 0.28, 0.025), (s * 0.215, 0.215, 0.032),
            (s * 0.182, 0.200, 0.022), (s * 0.155, 0.245, 0.010), (s * 0.132, 0.315, 0.0),
        ]
        m.tube(chain_pts, 0.011, 6, "charcoal", smooth=True)
        for p in chain_pts[1:-1]:
            m.blob(p, 0.016, 0.018, 0.014, 6, 4, "charcoal", smooth=True)
    # Front larger steamer nozzle (-Z)
    m.tapered_cyl((0, 0.36, -0.105), (0, 0.36, -0.195), 0.096, 0.088, 16, "hydrant_red", smooth=True)
    m.tapered_cyl((0, 0.36, -0.188), (0, 0.36, -0.228), 0.098, 0.094, 16, "hydrant_red", smooth=True)
    m.tapered_cyl((0, 0.36, -0.222), (0, 0.36, -0.254), 0.086, 0.076, 5, "hydrant_red", smooth=False)
    m.tapered_cyl((0, 0.36, -0.250), (0, 0.36, -0.268), 0.034, 0.030, 5, "metal_silver", smooth=False)
    return m


def build_bin():
    """M061: Deep forest-green weathered wire-mesh trash bin — 1.02 m tall."""
    m = MeshBuilder(ground_ao=0.16)
    # Heavy bolted base flange + 4 hex anchor bolts
    m.tapered_cyl((0, 0.0, 0), (0, 0.030, 0), 0.135, 0.122, 16, "bin_green", smooth=True)
    for i in range(4):
        a = math.tau * i / 4 + math.pi * 0.25
        m.tapered_cyl((math.cos(a) * 0.095, 0.025, math.sin(a) * 0.095),
                      (math.cos(a) * 0.095, 0.048, math.sin(a) * 0.095), 0.014, 0.013, 6, "metal_silver", smooth=False)
    # Slim post with collar sleeve
    m.tapered_cyl((0, 0.028, 0), (0, 0.085, 0), 0.068, 0.052, 12, "bin_green", smooth=True)
    m.tapered_cyl((0, 0.075, 0), (0, 0.43, 0), 0.044, 0.040, 12, "bin_green", smooth=True)
    # Solid lower basket pan
    m.tapered_cyl((0, 0.415, 0), (0, 0.475, 0), 0.168, 0.194, 20, "bin_green", smooth=True)
    # 20 crisp vertical wire bars
    r_bot, r_top = 0.186, 0.264
    y_bot, y_top = 0.455, 1.000
    for i in range(20):
        a = math.tau * i / 20
        ca, sa = math.cos(a), math.sin(a)
        m.tapered_cyl((ca * r_bot, y_bot, sa * r_bot), (ca * r_top, y_top, sa * r_top),
                      0.0085, 0.0085, 5, "bin_green", smooth=False)
    # 6 horizontal rings including thick rolled top rim
    for frac, thick in [(0.0, 0.018), (0.20, 0.009), (0.40, 0.009), (0.60, 0.009), (0.80, 0.009), (1.0, 0.024)]:
        ry = y_bot + frac * (y_top - y_bot)
        rr = r_bot + frac * (r_top - r_bot)
        pts = [(math.cos(math.tau * s / 24) * rr, ry, math.sin(math.tau * s / 24) * rr) for s in range(24)]
        m.tube(pts, thick, 6, "bin_green", closed=True, smooth=True)
    return m


def build_bench():
    """M112: Rich varnished mahogany park bench with sculpted cast-iron legs & bolts — 0.86 m tall, 1.80 m wide."""
    m = MeshBuilder(ground_ao=0.18)
    for x in (-0.70, 0.70):
        # Curved heavy cast-iron front leg
        front_leg = [(x, 0.02, -0.255), (x, 0.16, -0.215), (x, 0.30, -0.175), (x, 0.415, -0.165)]
        m.tube(front_leg, [0.044, 0.036, 0.032, 0.032], 8, "charcoal", smooth=True)
        # Curved heavy cast-iron back leg flowing up into backrest spine
        back_leg = [
            (x, 0.02, 0.255), (x, 0.16, 0.218), (x, 0.32, 0.168), (x, 0.425, 0.158),
            (x, 0.62, 0.218), (x, 0.84, 0.275),
        ]
        m.tube(back_leg, [0.044, 0.036, 0.034, 0.034, 0.030, 0.024], 8, "charcoal", smooth=True)
        # Seat cross support & sculpted arch brace + lower tie bar
        m.bevel_box((x, 0.415, -0.005), (0.056, 0.052, 0.38), "charcoal", bev=0.008)
        arch = [(x, 0.16, -0.20), (x, 0.26, -0.10), (x, 0.285, 0.0), (x, 0.26, 0.10), (x, 0.16, 0.20)]
        m.tube(arch, 0.024, 6, "charcoal", smooth=True)
        # Bolted foot pads at y=0
        m.bevel_box((x, 0.016, -0.26), (0.10, 0.032, 0.11), "charcoal", bev=0.005)
        m.bevel_box((x, 0.016, 0.26), (0.10, 0.032, 0.11), "charcoal", bev=0.005)
    # Central iron crossbar joining legs underneath
    m.tapered_cyl((-0.70, 0.28, 0.0), (0.70, 0.28, 0.0), 0.018, 0.018, 8, "charcoal", smooth=True)
    # 5 rich chamfered varnished wooden seat slats (seat top at ~0.46 m)
    for z, y in [(-0.205, 0.438), (-0.110, 0.450), (-0.015, 0.452), (0.080, 0.448), (0.172, 0.438)]:
        m.bevel_box((0, y, z), (1.80, 0.044, 0.082), "wood_bench", bev=0.007)
        for bx in (-0.70, 0.70):
            m.tapered_cyl((bx, y + 0.019, z), (bx, y + 0.026, z), 0.011, 0.009, 6, "metal_silver", smooth=False)
    # 3 angled backrest wooden slats with bolts
    tilt = Matrix.Rotation(math.radians(-16), 3, "X")
    for y, z in [(0.56, 0.202), (0.69, 0.240), (0.815, 0.276)]:
        m.bevel_box((0, y, z), (1.80, 0.102, 0.042), "wood_bench", bev=0.007, rot=tilt)
        for bx in (-0.70, 0.70):
            v = tilt @ Vector((0, 0, -0.024))
            m.tapered_cyl((bx, y + v.y, z + v.z), (bx, y + v.y * 1.25, z + v.z * 1.25),
                          0.011, 0.009, 6, "metal_silver", smooth=False)
    return m


def build_sign():
    """M127: Real SP street-name sign — 3.30 m tall, 1.06 x 0.40 m 'Av. Paulista' blade (bottom at 2.78 m)."""
    m = MeshBuilder(ground_ao=0.25)
    # 4-bolt square base flange + welded collar
    m.bevel_box((0, 0.026, 0), (0.30, 0.052, 0.30), "metal_silver", bev=0.008)
    for sx in (-0.105, 0.105):
        for sz in (-0.105, 0.105):
            m.tapered_cyl((sx, 0.048, sz), (sx, 0.078, sz), 0.018, 0.015, 6, "charcoal", smooth=False)
    m.tapered_cyl((0, 0.045, 0), (0, 0.16, 0), 0.098, 0.070, 14, "metal_silver", smooth=True)
    # Tall galvanized steel signpost (3.30 m — clears pedestrians, vans & bus shelter roofs!)
    m.tapered_cyl((0, 0.14, 0), (0, 3.25, 0), 0.056, 0.048, 16, "metal_silver", smooth=True)
    m.blob((0, 3.27, 0), 0.058, 0.040, 0.058, 12, 5, "metal_silver", smooth=True)
    # Steel U-clamp mounting brackets
    for by in (2.87, 3.09):
        m.tapered_cyl((0, by - 0.022, 0), (0, by + 0.022, 0), 0.064, 0.064, 14, "charcoal", smooth=True)
        m.box((0, by, 0), (0.14, 0.040, 0.156), "metal_silver")
    # Large crisp readable double-sided 'Av. Paulista' blade (1.06 x 0.40 m, centered at y=2.98 m)
    sw, sh, st = 1.06, 0.40, 0.026
    cy = 2.98
    for sz in (-0.072, 0.072):
        m.bevel_box((0, cy, sz), (sw, sh, st), "metal_silver", bev=0.006)
    m.quad((-sw * 0.492, cy - sh * 0.485, -0.086),
           (sw * 0.492, cy - sh * 0.485, -0.086),
           (sw * 0.492, cy + sh * 0.485, -0.086),
           (-sw * 0.492, cy + sh * 0.485, -0.086),
           "sign_paulista", uvs=[(1, 0), (0, 0), (0, 1), (1, 1)], desired_out=(0, 0, -1))
    m.quad((sw * 0.492, cy - sh * 0.485, 0.086),
           (-sw * 0.492, cy - sh * 0.485, 0.086),
           (-sw * 0.492, cy + sh * 0.485, 0.086),
           (sw * 0.492, cy + sh * 0.485, 0.086),
           "sign_paulista", uvs=[(1, 0), (0, 0), (0, 1), (1, 1)], desired_out=(0, 0, 1))
    return m


def build_barricade():
    """Properly carpentered A-frame wooden striped barricade — 1.10 m tall, 2.40 m wide.
    Front and back striped boards sit FLUSH on the OUTER faces of the splayed legs!
    """
    m = MeshBuilder(ground_ao=0.18)
    leg_angle = math.radians(13.5)
    for sx in (-0.86, 0.86):
        for sz in (-1, 1):
            rot = Matrix.Rotation(-sz * leg_angle, 3, "X")
            # At y=0 -> z = ±0.265, at y=1.10 -> z = ±0.00
            mid_z = sz * (0.265 - 0.55 * math.tan(leg_angle))
            m.bevel_box((sx, 0.55, mid_z), (0.11, 1.10, 0.072), "barricade_wood", bev=0.008, rot=rot)
        # Side wooden horizontal tie brace
        m.bevel_box((sx, 0.36, 0.0), (0.08, 0.068, 0.34), "barricade_wood", bev=0.006)
        # Metal hinge cap at top apex
        m.bevel_box((sx, 1.08, 0.0), (0.125, 0.06, 0.12), "charcoal", bev=0.006)
    # Two horizontal orange/white striped rails mounted STRICTLY on the OUTER face of the legs!
    for ry in (0.84, 0.44):
        outer_z = 0.265 - ry * math.tan(leg_angle) + 0.036 + 0.026
        tilt = Matrix.Rotation(-leg_angle, 3, "X")
        for sz in (-1, 1):
            r = Matrix.Rotation(-sz * leg_angle, 3, "X")
            m.bevel_box((0.0, ry, sz * outer_z), (2.40, 0.25, 0.044), "barricade_stripe", bev=0.006, rot=r)
            # 3D metallic carriage bolts & washers holding rail to each leg
            for bx in (-0.86, 0.86):
                for by_off in (-0.065, 0.065):
                    p_loc = r @ Vector((bx, by_off, sz * 0.026))
                    m.tapered_cyl((bx, ry + p_loc.y, sz * outer_z + p_loc.z),
                                  (bx, ry + p_loc.y, sz * (outer_z + 0.042)),
                                  0.017, 0.014, 8, "metal_silver", smooth=False)
    return m


def _add_sculpted_bag(m, cx, cz, rx, ry, rz, tile, seed, rot_y=0.0):
    """High-res faceted crinkled plastic sack with cinched collar & sculpted bunny-ear knot."""
    rng = np.random.default_rng(seed)
    ry_rot = Matrix.Rotation(rot_y, 3, "Y")

    def xf(p):
        v = ry_rot @ Vector(p)
        return (cx + v.x, v.y, cz + v.z)

    # Richer vertical silhouette with cinched tight neck & organic creases
    rings_def = [
        (0.00, 0.64), (0.09, 0.94), (0.24, 1.04), (0.42, 0.96),
        (0.58, 0.78), (0.72, 0.48), (0.81, 0.18), (0.85, 0.13),
    ]
    segs = 12
    rings = []
    for k, (hf, wf) in enumerate(rings_def):
        ring = []
        for s in range(segs):
            a = math.tau * s / segs
            jit = 1.0 if k == 0 else (0.94 + 0.14 * math.sin(a * 3 + seed) + rng.uniform(-0.08, 0.08))
            ring.append(xf((math.cos(a) * rx * wf * jit, hf * ry, math.sin(a) * rz * wf * jit)))
        rings.append(ring)

    # Crisp flat-shaded facets catch sharp glossy specular highlights like real trash bags!
    for k in range(len(rings) - 1):
        v0, v1 = rings_def[k][0], rings_def[k + 1][0]
        for s in range(segs):
            ns = (s + 1) % segs
            p0, p1, p2, p3 = rings[k][s], rings[k][ns], rings[k + 1][ns], rings[k + 1][s]
            out = _norm(_cross(_sub(p1, p0), _sub(p2, p0)))
            mid = _scale(_add(_add(p0, p1), _add(p2, p3)), 0.25)
            if _dot(out, _sub(mid, (cx, ry * 0.35, cz))) < 0:
                out = _scale(out, -1.0)
            m.quad(p0, p1, p2, p3, tile,
                   uvs=[(s / segs, v0), ((s + 1) / segs, v0), ((s + 1) / segs, v1), (s / segs, v1)],
                   desired_out=out)
    bot_c = xf((0, 0, 0))
    for s in range(segs):
        ns = (s + 1) % segs
        m.tri(bot_c, rings[0][ns], rings[0][s], (0, -1, 0), (0, -1, 0), (0, -1, 0),
              tile_uv(tile, 0.5, 0.05), tile_uv(tile, 0.5, 0.1), tile_uv(tile, 0.6, 0.1), (0, -1, 0))

    # Cinched knot collar band
    neck = xf((0, ry * 0.84, 0))
    m.tapered_cyl((neck[0], neck[1] - 0.015, neck[2]), (neck[0], neck[1] + 0.018, neck[2]),
                  rx * 0.16, rx * 0.15, 10, tile, smooth=True)
    # Softly pleated flared triangular bunny ears attached cleanly inside the neck!
    for ea, tilt_d in [(-0.75, 40), (0.95, 34), (2.5, 22)]:
        ear_rot = ry_rot @ Matrix.Rotation(ea, 3, "Y") @ Matrix.Rotation(math.radians(tilt_d), 3, "Z")
        base_p = xf((0, ry * 0.835, 0))
        tip_off = ear_rot @ Vector((0, ry * 0.165, 0))
        tip_p = (base_p[0] + tip_off.x, base_p[1] + tip_off.y, base_p[2] + tip_off.z)
        m.tapered_cyl(base_p, tip_p, rx * 0.10, rx * 0.19, 6, tile, smooth=False)


def build_bags_pile():
    """3 glossy obsidian-black trash bags (100L/50L/30L) + 3D recyclables inside translucent blue bag."""
    opaque = MeshBuilder(ground_ao=0.14)
    _add_sculpted_bag(opaque, -0.34, 0.04, 0.29, 0.72, 0.27, "bag_black", 11, 0.3)
    _add_sculpted_bag(opaque, 0.22, -0.16, 0.23, 0.54, 0.22, "bag_black", 22, 1.4)
    _add_sculpted_bag(opaque, -0.02, -0.28, 0.16, 0.36, 0.16, "bag_black", 33, 2.5)

    # Real 3D colorful bottles, cans & cartons nested inside the blue recycling bag!
    bx, bz = 0.34, 0.18
    # Green plastic bottle
    opaque.tapered_cyl((bx - 0.07, 0.05, bz + 0.04), (bx - 0.07, 0.30, bz + 0.04), 0.055, 0.052, 10, "bottle_green", smooth=True)
    opaque.tapered_cyl((bx - 0.07, 0.30, bz + 0.04), (bx - 0.07, 0.39, bz + 0.04), 0.052, 0.022, 10, "bottle_green", smooth=True)
    # Red soda can
    opaque.tapered_cyl((bx + 0.07, 0.04, bz - 0.02), (bx + 0.07, 0.24, bz - 0.02), 0.048, 0.048, 10, "hydrant_red", smooth=True)
    # Yellow juice carton
    opaque.box((bx + 0.01, 0.18, bz + 0.06), (0.09, 0.24, 0.08), "yellow_metal", rot=Matrix.Rotation(0.35, 3, "Y"))
    # White milk carton
    opaque.box((bx - 0.02, 0.16, bz - 0.06), (0.09, 0.22, 0.085), "metal_silver", rot=Matrix.Rotation(-0.4, 3, "Y"))

    # Separate translucent glossy sky-blue outer bag shell!
    shell = MeshBuilder(ground_ao=0.0)
    shell.set_color(0.28, 0.68, 1.0, 1.0)
    _add_sculpted_bag(shell, bx, bz, 0.24, 0.66, 0.23, "metal_silver", 44, -0.5)
    return opaque, shell


def build_dumpster_blue():
    """Real Eurobin 1000L blue wheeled dumpster — 1.20 m tall."""
    m = MeshBuilder(ground_ao=0.22)
    # 4 heavy swivel casters (rubber tire, silver hub, fork & mounting plate) strictly at y=0
    for sx in (-0.43, 0.43):
        for sz in (-0.28, 0.28):
            m.tapered_cyl((sx - 0.032, 0.098, sz), (sx + 0.032, 0.098, sz), 0.098, 0.098, 14, "charcoal", smooth=True)
            m.tapered_cyl((sx - 0.036, 0.098, sz), (sx + 0.036, 0.098, sz), 0.046, 0.046, 10, "metal_silver", smooth=True)
            m.box((sx, 0.165, sz), (0.082, 0.11, 0.082), "metal_silver")
            m.box((sx, 0.222, sz), (0.12, 0.022, 0.12), "charcoal")
    # Main ribbed cobalt blue container (y=0.23 to 1.01)
    m.bevel_box((0, 0.62, 0), (1.16, 0.78, 0.78), "dumpster_blue", bev=0.020)
    # Heavy upper reinforced rim lip
    m.bevel_box((0, 1.00, 0), (1.24, 0.075, 0.85), "dumpster_blue", bev=0.015)
    # Vertical reinforcing side ribs
    for rx in (-0.40, -0.14, 0.14, 0.40):
        m.bevel_box((rx, 0.61, -0.402), (0.062, 0.68, 0.038), "dumpster_blue", bev=0.006)
        m.bevel_box((rx, 0.61, 0.402), (0.062, 0.68, 0.038), "dumpster_blue", bev=0.006)
    # Side trunnion lift pins
    for s in (-1, 1):
        m.tapered_cyl((s * 0.57, 0.84, 0), (s * 0.65, 0.84, 0), 0.032, 0.032, 8, "charcoal", smooth=True)
    # Hinged domed ridged lid (top at exact 1.20 m!)
    m.bevel_box((0, 1.09, 0), (1.22, 0.115, 0.84), "dumpster_blue", bev=0.028)
    m.bevel_box((0, 1.155, 0), (1.08, 0.055, 0.68), "dumpster_blue", bev=0.018)
    for rx in (-0.34, 0.0, 0.34):
        m.bevel_box((rx, 1.182, 0), (0.095, 0.036, 0.72), "dumpster_blue", bev=0.008)
    # Rear lid hinges
    for hx in (-0.38, 0.0, 0.38):
        m.tapered_cyl((hx - 0.04, 1.04, 0.43), (hx + 0.04, 1.04, 0.43), 0.024, 0.024, 8, "charcoal", smooth=True)
    # Crisp red-and-white diagonal hazard reflective corner plates
    for sx in (-0.50, 0.50):
        for sz in (-0.398, 0.398):
            m.box((sx, 0.68, sz), (0.115, 0.31, 0.016), "hazard_red_white")
    return m


def _add_wooden_crate(m, cx, cz, w, h, d, rot_y=0.0):
    R = Matrix.Rotation(rot_y, 3, "Y")

    def xf(p):
        v = R @ Vector(p)
        return (cx + v.x, v.y, cz + v.z)

    pw = 0.046
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.bevel_box(xf((sx * (w * 0.5 - pw * 0.5), h * 0.5, sz * (d * 0.5 - pw * 0.5))),
                        (pw, h, pw), "wood_crate", bev=0.004, rot=R)
    m.box(xf((0, 0.018, 0)), (w - 0.02, 0.034, d - 0.02), "wood_crate", rot=R, ao=0.68)
    for ry in (0.068, h * 0.39, h * 0.69, h - 0.056):
        for sz in (-1, 1):
            m.bevel_box(xf((0, ry, sz * (d * 0.5 - 0.014))), (w, 0.072, 0.024), "wood_crate", bev=0.003, rot=R)
        for sx in (-1, 1):
            m.bevel_box(xf((sx * (w * 0.5 - 0.014), ry, 0)), (0.024, 0.072, d - 0.02), "wood_crate", bev=0.003, rot=R)


def _add_open_box(m, cx, cy, cz, w, h, d, rot_y=0.0):
    R = Matrix.Rotation(rot_y, 3, "Y")

    def xf(p):
        v = R @ Vector(p)
        return (cx + v.x, cy + v.y, cz + v.z)

    t = 0.018
    # Darkened hollow interior bottom
    m.box(xf((0, t * 0.5, 0)), (w, t, d), "cardboard_open", rot=R, ao=0.52)
    for sz in (-1, 1):
        m.bevel_box(xf((0, h * 0.5, sz * (d * 0.5 - t * 0.5))), (w, h, t), "cardboard_open", bev=0.003, rot=R)
    for sx in (-1, 1):
        m.bevel_box(xf((sx * (w * 0.5 - t * 0.5), h * 0.5, 0)), (t, h, d - t * 2), "cardboard_open", bev=0.003, rot=R)
    flap_len = d * 0.44
    for sz in (-1, 1):
        fr = R @ Matrix.Rotation(math.radians(sz * 124), 3, "X")
        p = xf((0, h + 0.032, sz * (d * 0.5 + flap_len * 0.34)))
        m.bevel_box(p, (w - 0.01, t, flap_len), "cardboard_open", bev=0.003, rot=fr)
    flap_w = w * 0.40
    for sx in (-1, 1):
        fr = R @ Matrix.Rotation(math.radians(-sx * 116), 3, "Z")
        p = xf((sx * (w * 0.5 + flap_w * 0.34), h + 0.042, 0))
        m.bevel_box(p, (flap_w, t, d - 0.02), "cardboard_open", bev=0.003, rot=fr)


def build_crates_pile():
    """Market wooden crate + closed taped box + hollow open box + tied cardboard stack — ~0.82 m tall."""
    m = MeshBuilder(ground_ao=0.18)
    _add_wooden_crate(m, -0.27, 0.03, 0.54, 0.38, 0.44, rot_y=0.14)
    m.bevel_box((0.28, 0.20, -0.02), (0.44, 0.40, 0.42), "cardboard_closed", bev=0.008, rot=Matrix.Rotation(-0.12, 3, "Y"))
    _add_open_box(m, -0.26, 0.38, 0.03, 0.42, 0.31, 0.38, rot_y=-0.22)
    # 5 fanned corrugated sheets tied neatly with twine + 3D bow knot on top
    for i in range(5):
        rot = Matrix.Rotation(0.06 * (i - 2), 3, "Y")
        m.box((0.27, 0.42 + i * 0.034, -0.01), (0.46, 0.030, 0.38), "cardboard_stack", rot=rot)
    # Twine straps + 3D bow knot
    m.box((0.27, 0.49, -0.01), (0.48, 0.175, 0.018), "stone_planter")
    m.box((0.27, 0.49, -0.01), (0.018, 0.175, 0.40), "stone_planter")
    for a in (-0.5, 0.5):
        m.blob((0.27 + math.cos(a) * 0.045, 0.585, -0.01 + math.sin(a) * 0.045),
               0.045, 0.016, 0.022, 8, 4, "stone_planter", smooth=True)
    return m


def build_pole_modern():
    """Real-scale curved modern avenue streetlight — 7.60 m tall."""
    m = MeshBuilder(ground_ao=0.30)
    m.bevel_box((0, 0.04, 0), (0.46, 0.08, 0.46), "metal_silver", bev=0.010)
    for sx in (-0.16, 0.16):
        for sz in (-0.16, 0.16):
            m.tapered_cyl((sx, 0.075, sz), (sx, 0.115, sz), 0.022, 0.018, 6, "charcoal", smooth=False)
    # Stepped collar + inspection hatch panel
    m.tapered_cyl((0, 0.07, 0), (0, 0.28, 0), 0.17, 0.125, 16, "metal_silver", smooth=True)
    m.bevel_box((0.0, 1.35, 0.102), (0.11, 0.36, 0.03), "charcoal", bev=0.005)
    # Sweeping curved goose-neck shaft rising to 7.60 m
    pts = [(0, 0.26, 0), (0, 3.2, 0), (0, 5.5, 0)]
    for i in range(1, 14):
        t = i / 13.0
        ang = t * math.pi * 0.49
        pts.append((-2.08 * (1.0 - math.cos(ang)), 5.5 + 1.98 * math.sin(ang), 0))
    radii = [0.112, 0.092, 0.074] + [0.072 - 0.022 * (i / 13.0) for i in range(1, 14)]
    m.tube(pts, radii, 14, "metal_silver", smooth=True)
    # Multi-part aerodynamic luminaire head with cooling ribs & glowing lens
    end = pts[-1]
    m.tapered_cyl((end[0] + 0.06, end[1], 0), (end[0] - 0.16, end[1] - 0.01, 0), 0.062, 0.078, 12, "charcoal", smooth=True)
    m.blob((end[0] - 0.34, end[1] - 0.01, 0), 0.46, 0.11, 0.22, 16, 8, "metal_silver", smooth=True)
    m.blob((end[0] - 0.34, end[1] + 0.05, 0), 0.34, 0.06, 0.15, 12, 5, "charcoal", smooth=True)
    m.blob((end[0] - 0.36, end[1] - 0.095, 0), 0.30, 0.042, 0.14, 12, 5, "lantern_glow", smooth=True)
    return m


def build_pole_utility():
    """Real-scale concrete utility pole with cross-arms, 3D finned transformer, conduit, hook & posters — 8.80 m tall."""
    m = MeshBuilder(ground_ao=0.35)
    # Tapered weathered concrete shaft (8.80 m real SP height!)
    m.tapered_cyl((0, 0.0, 0), (0, 2.25, 0), 0.205, 0.182, 14, "pole_posters", smooth=True)
    m.tapered_cyl((0, 2.25, 0), (0, 8.80, 0), 0.182, 0.125, 14, "concrete_pole", smooth=True)
    # Galvanized steel mounting bands along shaft
    for by in (2.5, 4.9, 5.9, 7.6, 8.2):
        r = 0.205 - (by / 8.80) * 0.080
        m.tapered_cyl((0, by - 0.035, 0), (0, by + 0.035, 0), r + 0.012, r + 0.012, 14, "charcoal", smooth=True)
    # Two wooden cross-arms along Z with diagonal braces & 8 multi-shed porcelain insulators
    for cy in (8.22, 7.62):
        m.bevel_box((0, cy, 0), (0.14, 0.14, 2.10), "wood_crossarm", bev=0.008)
        for sz in (-1, 1):
            m.tapered_cyl((0, cy - 0.56, 0), (0, cy - 0.04, sz * 0.66), 0.020, 0.020, 6, "charcoal", smooth=False)
        for iz in (-0.88, -0.38, 0.38, 0.88):
            m.tapered_cyl((0, cy + 0.06, iz), (0, cy + 0.12, iz), 0.024, 0.024, 8, "charcoal", smooth=False)
            m.tapered_cyl((0, cy + 0.11, iz), (0, cy + 0.18, iz), 0.056, 0.032, 10, "ceramic_brown", smooth=True)
            m.tapered_cyl((0, cy + 0.17, iz), (0, cy + 0.24, iz), 0.052, 0.024, 10, "ceramic_brown", smooth=True)
            m.tapered_cyl((0, cy + 0.23, iz), (0, cy + 0.28, iz), 0.040, 0.018, 10, "ceramic_brown", smooth=True)
    # Heavy 3D finned radiator transformer box mounted securely at y=5.4 on -X side
    tx = -0.44
    m.bevel_box((tx, 5.42, 0), (0.56, 0.92, 0.62), "transformer", bev=0.020)
    # 3D cooling radiator fins on front/back faces
    for fz in (-0.22, -0.11, 0.0, 0.11, 0.22):
        m.box((tx - 0.29, 5.40, fz), (0.08, 0.72, 0.028), "transformer")
        m.box((tx + 0.0, 5.40, 0.335 if fz > 0 else -0.335), (0.34, 0.68, 0.028), "transformer")
    # Heavy steel brackets bolted flush to pole
    m.box((-0.18, 5.72, 0), (0.28, 0.075, 0.26), "charcoal")
    m.box((-0.18, 5.12, 0), (0.28, 0.075, 0.26), "charcoal")
    # 3 ceramic HV bushings on top of transformer
    for bz in (-0.18, 0.0, 0.18):
        m.tapered_cyl((tx, 5.88, bz), (tx, 6.14, bz), 0.046, 0.026, 10, "ceramic_brown", smooth=True)
        m.tapered_cyl((tx, 5.98, bz), (tx, 6.02, bz), 0.062, 0.062, 10, "ceramic_brown", smooth=True)
    # FLUSH bolted grey junction box + vertical steel conduit pipe running up to transformer!
    m.bevel_box((-0.24, 2.48, 0.0), (0.18, 0.40, 0.28), "transformer", bev=0.012)
    m.box((-0.16, 2.48, 0.0), (0.09, 0.32, 0.20), "charcoal")  # flush bracket directly into pole!
    m.tapered_cyl((-0.22, 2.66, 0.0), (-0.22, 5.05, 0.0), 0.026, 0.026, 8, "charcoal", smooth=True)
    # Iron hook + thick 3-loop coiled black cable hanging right on pole
    m.tapered_cyl((0.15, 3.62, 0), (0.29, 3.62, 0), 0.020, 0.016, 6, "charcoal", smooth=True)
    for loop_i, off in enumerate((-0.055, 0.0, 0.055)):
        pts = [
            (0.27 + off, 3.22 + math.sin(math.tau * s / 18) * 0.42, math.cos(math.tau * s / 18) * (0.31 + loop_i * 0.02))
            for s in range(18)
        ]
        m.tube(pts, 0.022, 6, "charcoal", closed=True, smooth=True)
    # Sweeping catenary black stub overhead cables off insulators
    for iz in (-0.88, -0.38, 0.88):
        wire = [(0, 8.44, iz), (-0.42, 8.05, iz * 1.06), (-0.92, 7.90, iz * 1.14), (-1.35, 8.02, iz * 1.18)]
        m.tube(wire, 0.018, 6, "charcoal", smooth=True)
    return m


def build_signal_yellow():
    """CONTRAN/CET-SP real-scale yellow cantilevered traffic light — 7.80 m tall, 5.36 m clear height!"""
    m = MeshBuilder(ground_ao=0.32)
    m.bevel_box((0, 0.045, 0), (0.56, 0.09, 0.56), "metal_silver", bev=0.012)
    for sx in (-0.20, 0.20):
        for sz in (-0.20, 0.20):
            m.tapered_cyl((sx, 0.085, sz), (sx, 0.13, sz), 0.028, 0.022, 6, "charcoal", smooth=False)
    m.tapered_cyl((0, 0.08, 0), (0, 0.34, 0), 0.21, 0.145, 16, "yellow_metal", smooth=True)
    # Sturdy tapered bright yellow steel mast rising to 7.80 m
    m.tapered_cyl((0, 0.32, 0), (0, 7.72, 0), 0.142, 0.116, 16, "yellow_metal", smooth=True)
    # Pedestrian crosswalk button box at real ABNT NBR 9050 reachable height (y=1.15 m)
    m.bevel_box((0, 1.15, 0.165), (0.20, 0.40, 0.13), "charcoal", bev=0.012)
    m.box((0, 1.24, 0.232), (0.12, 0.13, 0.016), "yellow_metal")
    m.tapered_cyl((0, 1.08, 0.222), (0, 1.08, 0.260), 0.044, 0.038, 12, "yellow_metal", smooth=True)
    # Top finial cap + heavy collar bracket + diagonal gusset brace
    m.blob((0, 7.76, 0), 0.126, 0.075, 0.126, 12, 5, "yellow_metal", smooth=True)
    m.tapered_cyl((0, 7.42, 0), (0, 7.80, 0), 0.148, 0.140, 14, "charcoal", smooth=True)
    m.tapered_cyl((-0.06, 7.18, 0), (-0.82, 7.68, 0), 0.045, 0.036, 8, "yellow_metal", smooth=True)
    # Cantilevered yellow mast arm at y=7.68 m reaching -5.05 m over the traffic lanes
    m.tapered_cyl((0, 7.68, 0), (-5.05, 7.68, 0), 0.110, 0.092, 14, "yellow_metal", smooth=True)
    # Heavy signal head centered at (-4.85, 6.50, 0) -> bottom at 5.31 m (ABOVE buses & trucks!)
    hx, hy = -4.85, 6.50
    m.bevel_box((hx, hy, -0.028), (1.04, 2.38, 0.40), "yellow_metal", bev=0.024)
    m.bevel_box((hx, hy, 0.012), (0.92, 2.26, 0.44), "charcoal", bev=0.018)
    # 3 rubber gasket rings + deep overhanging hooded visors aligned to signals.gd (7.18, 6.50, 5.82)
    for i in range(3):
        ly = 7.18 - 0.68 * i
        ring_pts = [(hx + math.cos(math.tau * k / 16) * 0.30, ly + math.sin(math.tau * k / 16) * 0.30, 0.23) for k in range(16)]
        m.tube(ring_pts, 0.030, 6, "charcoal", closed=True, smooth=True)
        pts_top = [(hx + math.cos(math.pi * k / 12) * 0.34, ly + math.sin(math.pi * k / 12) * 0.34, 0.22) for k in range(13)]
        pts_out = [(p[0], p[1], 0.62) for p in pts_top]
        for k in range(12):
            out = _norm((pts_top[k][0] - hx, pts_top[k][1] - ly, 0.0))
            m.quad(pts_top[k], pts_top[k + 1], pts_out[k + 1], pts_out[k], "charcoal", desired_out=out)
            m.quad(pts_top[k + 1], pts_top[k], pts_out[k], pts_out[k + 1], "charcoal", desired_out=_scale(out, -1.0))
    return m


def build_lamp_viaduct():
    """Ornate patinated antique bronze double-globe lamp post — 3.40 m above parapet (4.80 m total!)."""
    body = MeshBuilder(ground_ao=0.22)
    glow = MeshBuilder(ground_ao=0.0)
    sc = 3.40 / 2.95  # Scale cleanly to 3.40 m height above viaduct parapet
    # Stepped molded square bronze pedestal
    body.bevel_box((0, 0.09 * sc, 0), (0.64, 0.18 * sc, 0.64), "bronze", bev=0.020)
    body.bevel_box((0, 0.21 * sc, 0), (0.52, 0.08 * sc, 0.52), "bronze", bev=0.015)
    body.bevel_box((0, 0.44 * sc, 0), (0.44, 0.44 * sc, 0.44), "bronze", bev=0.014)
    for sz in (-0.228, 0.228):
        body.bevel_box((0, 0.44 * sc, sz), (0.30, 0.32 * sc, 0.025), "bronze_shield", bev=0.004)
    # Molded fluted column
    prof = [
        (0.26, 0.64 * sc), (0.20, 0.72 * sc), (0.155, 0.80 * sc), (0.125, 1.15 * sc),
        (0.155, 1.24 * sc), (0.115, 1.32 * sc), (0.088, 1.98 * sc), (0.135, 2.08 * sc),
        (0.095, 2.16 * sc), (0.068, 2.38 * sc), (0.035, 2.48 * sc), (0.0, 2.54 * sc),
    ]
    body.lathe(prof, 16, "bronze", smooth=True)
    for s in (-1, 1):
        arm = [
            (s * 0.06, 1.88 * sc, 0), (s * 0.28, 1.74 * sc, 0), (s * 0.48, 1.90 * sc, 0),
            (s * 0.59, 2.15 * sc, 0), (s * 0.64, 2.28 * sc, 0),
        ]
        body.tube(arm, [0.052, 0.042, 0.038, 0.036, 0.048], 8, "bronze", smooth=True)
        curl = [(s * 0.09, 1.66 * sc, 0), (s * 0.26, 1.54 * sc, 0), (s * 0.38, 1.68 * sc, 0), (s * 0.30, 1.82 * sc, 0)]
        body.tube(curl, 0.026, 6, "bronze", smooth=True)
        lx = s * 0.64
        body.tapered_cyl((lx, 2.20 * sc, 0), (lx, 2.32 * sc, 0), 0.11, 0.175, 6, "bronze", smooth=False)
        body.tapered_cyl((lx, 2.66 * sc, 0), (lx, 2.86 * sc, 0), 0.26, 0.050, 6, "bronze", smooth=False)
        body.blob((lx, 2.90 * sc, 0), 0.056, 0.072, 0.056, 8, 5, "bronze", smooth=True)
        for i in range(6):
            a = math.tau * i / 6
            body.tapered_cyl((lx + math.cos(a) * 0.16, 2.30 * sc, math.sin(a) * 0.16),
                             (lx + math.cos(a) * 0.22, 2.67 * sc, math.sin(a) * 0.22),
                             0.017, 0.017, 5, "bronze", smooth=False)
        glow.tapered_cyl((lx, 2.32 * sc, 0), (lx, 2.66 * sc, 0), 0.145, 0.20, 6, "lantern_glow", smooth=False)
    return body, glow


def _add_planter(m, soil_tile):
    """Carved chamfered light-stone square curb planter with corner caps & soil mound."""
    size, h, rim = 1.68, 0.24, 0.16
    m.bevel_box((0, h * 0.5, size * 0.5 - rim * 0.5), (size, h, rim), "stone_planter", bev=0.018)
    m.bevel_box((0, h * 0.5, -size * 0.5 + rim * 0.5), (size, h, rim), "stone_planter", bev=0.018)
    m.bevel_box((size * 0.5 - rim * 0.5, h * 0.5, 0), (rim, h, size - rim * 2), "stone_planter", bev=0.018)
    m.bevel_box((-size * 0.5 + rim * 0.5, h * 0.5, 0), (rim, h, size - rim * 2), "stone_planter", bev=0.018)
    m.bevel_box((0, h * 0.44, 0), (size - rim * 1.9, h * 0.88, size - rim * 1.9), soil_tile, bev=0.01)


def _add_canopy_tufts(m, centers, tile, count_per, spread, r_min, r_max, seed):
    """Dense organic layered foliage/blossom rosette tufts (rich AO, NO smooth potato balls!)."""
    rng = np.random.default_rng(seed)
    idx = 0
    for cx, cy, cz, sx, sy, sz in centers:
        for _ in range(count_per):
            ang = rng.uniform(0, math.tau)
            elev = rng.uniform(-0.35, 1.0)
            rad = rng.uniform(0.0, spread)
            px = cx + math.cos(ang) * sx * rad * math.sqrt(max(0.15, 1.0 - elev * elev * 0.5))
            py = cy + elev * sy * rad
            pz = cz + math.sin(ang) * sz * rad * math.sqrt(max(0.15, 1.0 - elev * elev * 0.5))
            rx = rng.uniform(r_min, r_max)
            ry = rx * rng.uniform(0.55, 0.80)
            rz = rx * rng.uniform(0.85, 1.15)
            # Rich sunlit top vs deep shaded underside AO!
            height_t = max(0.0, min(1.0, (py - 3.8) / 3.4))
            ao = 0.52 + 0.56 * height_t
            m.set_color(1.0, 1.0, 1.0, ao)
            m.blob((px, py, pz), rx, ry, rz, 8, 5, tile, wobble=0.18, seed=seed + idx * 7, smooth=True, ao_shade=True)
            idx += 1
    m.reset_color()


def build_tree_green():
    """Real-scale gnarled green urban tree in chamfered stone planter — 7.40 m tall."""
    m = MeshBuilder(ground_ao=0.35)
    _add_planter(m, "soil")
    trunk = [(0.0, 0.14, 0.0), (-0.22, 1.05, 0.09), (0.18, 2.10, -0.07), (0.46, 3.10, 0.05), (0.14, 4.10, 0.0)]
    m.tube(trunk, [0.46, 0.34, 0.29, 0.25, 0.18], 12, "bark", smooth=True)
    for a in (0.2, 1.4, 2.6, 3.8, 5.1):
        rt = [(math.cos(a) * 0.28, 0.42, math.sin(a) * 0.28), (math.cos(a) * 0.62, 0.20, math.sin(a) * 0.62)]
        m.tube(rt, [0.16, 0.075], 7, "bark", smooth=True)
    branches = [
        [(0.18, 2.10, -0.07), (-0.95, 3.15, 0.28), (-1.62, 4.05, 0.42)],
        [(0.46, 3.10, 0.05), (1.38, 3.92, -0.28), (1.88, 4.55, -0.36)],
        [(0.14, 4.10, 0.0), (-0.42, 5.05, -0.72), (-0.68, 5.62, -1.05)],
        [(0.14, 4.10, 0.0), (0.58, 4.95, 0.78), (0.85, 5.45, 1.12)],
        [(-0.95, 3.15, 0.28), (-1.10, 4.35, -0.35)],
        [(1.38, 3.92, -0.28), (1.02, 4.85, 0.32)],
    ]
    for br in branches:
        m.tube(br, [0.18, 0.12, 0.065][:len(br)], 8, "bark", smooth=True)
    # Also cover side-branch junction solidly
    crowns = [
        (0.0, 5.85, 0.0, 1.6, 0.9, 1.5),
        (-1.62, 4.70, 0.40, 1.25, 0.75, 1.15),
        (-1.05, 4.65, -0.45, 0.95, 0.65, 0.95),
        (1.80, 4.95, -0.30, 1.32, 0.78, 1.20),
        (-0.68, 5.80, -1.02, 1.15, 0.70, 1.05),
        (0.85, 5.55, 1.08, 1.18, 0.70, 1.08),
        (0.15, 6.75, -0.10, 1.10, 0.60, 1.05),
    ]
    _add_canopy_tufts(m, crowns, "leaves_green", count_per=10, spread=0.92, r_min=0.48, r_max=0.78, seed=101)
    return m


def build_tree_purple():
    """Real-scale purple ipê/jacaranda tree in stone planter with fallen petals — 7.20 m tall."""
    m = MeshBuilder(ground_ao=0.35)
    _add_planter(m, "soil_petals")
    trunk = [(0.0, 0.14, 0.0), (0.16, 1.25, -0.06), (0.32, 2.50, 0.09), (0.14, 3.70, -0.05)]
    m.tube(trunk, [0.34, 0.24, 0.19, 0.14], 10, "bark", smooth=True)
    for a in (0.5, 1.8, 3.1, 4.4, 5.6):
        rt = [(math.cos(a) * 0.22, 0.34, math.sin(a) * 0.22), (math.cos(a) * 0.48, 0.18, math.sin(a) * 0.48)]
        m.tube(rt, [0.12, 0.055], 6, "bark", smooth=True)
    branches = [
        [(0.32, 2.50, 0.09), (-0.82, 3.65, 0.32), (-1.58, 4.55, 0.46)],
        [(0.32, 2.50, 0.09), (1.18, 3.75, -0.22), (1.82, 4.52, -0.38)],
        [(0.14, 3.70, -0.05), (-0.48, 4.95, -0.82), (-0.72, 5.60, -1.18)],
        [(0.14, 3.70, -0.05), (0.55, 5.05, 0.78), (0.82, 5.60, 1.05)],
        [(0.14, 3.70, -0.05), (0.04, 5.05, 0.02)],
    ]
    for br in branches:
        m.tube(br, [0.12, 0.075, 0.042][:len(br)], 7, "bark", smooth=True)
    crowns = [
        (0.0, 5.95, 0.0, 1.50, 0.85, 1.40),
        (-1.55, 4.85, 0.44, 1.18, 0.68, 1.08),
        (1.75, 4.78, -0.34, 1.16, 0.68, 1.05),
        (-0.72, 5.68, -1.12, 1.05, 0.64, 0.98),
        (0.84, 5.68, 1.02, 1.05, 0.64, 0.98),
        (0.15, 6.65, -0.08, 0.95, 0.52, 0.90),
    ]
    _add_canopy_tufts(m, crowns, "blossoms_purple", count_per=11, spread=0.95, r_min=0.40, r_max=0.68, seed=202)
    rng = np.random.default_rng(303)
    for _ in range(22):
        ang = rng.uniform(0, math.tau)
        dist = rng.uniform(0.88, 1.24)
        m.blob((math.cos(ang) * dist, 0.02, math.sin(ang) * dist),
               rng.uniform(0.045, 0.085), 0.015, rng.uniform(0.045, 0.085), 6, 3, "blossoms_purple", smooth=False)
    return m


def build_all():
    lamp_body, lamp_glow = build_lamp_viaduct()
    bags_opaque, bags_shell = build_bags_pile()
    return {
        "M061": build_bin(),
        "M112": build_bench(),
        "M127": build_sign(),
        "M159": build_hydrant(),
        "M168": build_cone(),
        "pole_utility": build_pole_utility(),
        "pole_modern": build_pole_modern(),
        "signal_yellow": build_signal_yellow(),
        "barricade": build_barricade(),
        "bags_pile": bags_opaque,
        "bags_recycle_shell": bags_shell,
        "dumpster_blue": build_dumpster_blue(),
        "crates_pile": build_crates_pile(),
        "lamp_viaduct": lamp_body,
        "lamp_viaduct_glow": lamp_glow,
        "tree_green": build_tree_green(),
        "tree_purple": build_tree_purple(),
    }


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    models = build_all()
    payload = {name: mb.to_dict() for name, mb in models.items()}
    with open(JSON_PATH, "w", encoding="utf-8") as f:
        json.dump(payload, f, separators=(",", ":"))
    for name, data in payload.items():
        ys = [v[1] for v in data["vertices"]]
        h = max(ys) - min(ys)
        print(f"  {name:20s}  verts={len(data['vertices']):5d}  tris={len(data['indices'])//3:5d}  height={h:.2f} m")
    print(f"Wrote {JSON_PATH}")


if __name__ == "__main__":
    main()
