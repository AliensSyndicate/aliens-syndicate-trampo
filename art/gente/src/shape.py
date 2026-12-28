"""Signed distance shapes. Every shape is a function: points (N,3) -> distance (N).
Axes follow Godot: x to the character's left, y up, z to the front."""
import numpy as np

V = lambda *a: np.array(a, dtype=np.float32)

def norm(v):
    return np.sqrt((v * v).sum(-1))

def unit(v):
    v = np.asarray(v, dtype=np.float32)
    return v / max(1e-9, float(np.sqrt((v * v).sum())))

def turn(x=0, y=0, z=0):
    """Rotation matrix from degrees, applied z, then x, then y."""
    x, y, z = np.radians([x, y, z])
    cx, sx, cy, sy, cz, sz = np.cos(x), np.sin(x), np.cos(y), np.sin(y), np.cos(z), np.sin(z)
    rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return (ry @ rx @ rz).astype(np.float32)

def curve(*keys):
    """Smooth curve through (t, value) pairs, flat outside the range."""
    k = np.array(sorted(keys), dtype=np.float32)
    t, v = k[:, 0], k[:, 1]
    if len(t) == 1:
        return lambda x: np.full_like(np.asarray(x, dtype=np.float32), v[0])
    s = np.diff(v) / np.diff(t)
    m = np.concatenate([[0], (s[1:] + s[:-1]) / 2, [0]])
    m[1:-1] = np.where(s[1:] * s[:-1] <= 0, 0, m[1:-1])
    def f(x):
        x = np.clip(x, t[0], t[-1])
        i = np.clip(np.searchsorted(t, x, side="right") - 1, 0, len(t) - 2)
        h = t[i + 1] - t[i]
        u = (x - t[i]) / h
        return ((2 * u**3 - 3 * u**2 + 1) * v[i] + (u**3 - 2 * u**2 + u) * h * m[i]
                + (3 * u**2 - 2 * u**3) * v[i + 1] + (u**3 - u**2) * h * m[i + 1])
    return f

def ell(c, r, rot=None):
    c, r = V(*c), V(*(r if np.ndim(r) else (r, r, r)))
    def f(p):
        q = p - c
        if rot is not None:
            q = q @ rot
        a, b = norm(q / r), norm(q / (r * r))
        return np.where(b > 1e-6, a * (a - 1) / np.maximum(b, 1e-6), -r.min())
    return f

def cone(a, b, ra, rb=None):
    a, b = V(*a), V(*b)
    rb = ra if rb is None else rb
    ab = b - a
    def f(p):
        t = np.clip((p - a) @ ab / max(1e-9, float(ab @ ab)), 0, 1)
        return norm(p - a - t[:, None] * ab) - (ra + (rb - ra) * t)
    return f

def box(c, h, r=0.01, rot=None):
    c, h = V(*c), V(*h) - r
    def f(p):
        q = p - c
        if rot is not None:
            q = q @ rot
        q = np.abs(q) - h
        return norm(np.maximum(q, 0)) + np.minimum(q.max(-1), 0) - r
    return f

def ring(c, axis, radius, tube, flat=1.0):
    c, axis = V(*c), unit(axis)
    def f(p):
        q = p - c
        h = q @ axis
        r = norm(q - h[:, None] * axis) - radius
        return np.sqrt(r * r + (h / flat) ** 2) - tube
    return f

def disc(c, axis, radius, half, r=0.004):
    c, axis = V(*c), unit(axis)
    def f(p):
        q = p - c
        h = np.abs(q @ axis) - half + r
        s = norm(q - (q @ axis)[:, None] * axis) - radius + r
        return np.sqrt(np.maximum(h, 0)**2 + np.maximum(s, 0)**2) + np.minimum(np.maximum(h, s), 0) - r
    return f

def loft(side, front, back=None, depth=None, power=2.0, low=None, high=None, tip=0.0):
    """Upright body whose half widths are curves of the height."""
    back = back or front
    def f(p):
        y = p[:, 1]
        a = side(y)
        z = p[:, 2] - (depth(y) if depth else 0)
        b = np.where(z >= 0, front(y), back(y))
        k = (np.abs(p[:, 0] / a) ** power + np.abs(z / b) ** power) ** (1 / power)
        d = (k - 1) * np.minimum(a, b)
        if low is not None:
            d = np.maximum(d, low - y - tip)
        if high is not None:
            d = np.maximum(d, y - high - tip)
        return d
    return f

def limb(a, b, side, front=None, back=None, toward=(0, 0, 1), start=0.0, end=1.0, shift=None, power=2.0):
    """Like loft, along the segment a-b, with curves of the 0..1 position."""
    a, b = V(*a), V(*b)
    length = float(norm(b - a))
    axis = (b - a) / length
    u = unit(np.cross(axis, V(*toward)))
    v = np.cross(u, axis)
    front = front or side
    back = back or front
    def f(p):
        q = p - a
        t = q @ axis / length
        s = np.clip(t, start, end)
        x, y = q @ u, q @ v - (shift(s) if shift else 0)
        ra = side(s)
        rb = np.where(y >= 0, front(s), back(s))
        d = ((np.abs(x / ra) ** power + np.abs(y / rb) ** power) ** (1 / power) - 1) * np.minimum(ra, rb)
        return np.maximum(d, np.maximum(start - t, t - end) * length)
    return f

def smooth(k, *fs):
    def f(p):
        d = fs[0](p)
        for g in fs[1:]:
            e = g(p)
            h = np.clip(0.5 + 0.5 * (e - d) / k, 0, 1)
            d = e + (d - e) * h - k * h * (1 - h)
        return d
    return f

def union(*fs):
    return lambda p: np.min([f(p) for f in fs], axis=0)

def carve(k, body, *tools):
    """Smooth subtraction."""
    def f(p):
        d = body(p)
        for g in tools:
            e = -g(p)
            h = np.clip(0.5 - 0.5 * (d - e) / k, 0, 1) if k else (e > d).astype(np.float32)
            d = d + (e - d) * h + k * h * (1 - h)
        return d
    return f

def both(*fs):
    return lambda p: np.max([f(p) for f in fs], axis=0)

def grow(f, by):
    return lambda p: f(p) - by

def above(y, slope=0.0, side=0.0):
    return lambda p: y + slope * p[:, 2] + side * np.abs(p[:, 0]) - p[:, 1]

def below(y, slope=0.0, side=0.0):
    return lambda p: p[:, 1] - y - slope * p[:, 2] - side * np.abs(p[:, 0])

def bumpy(f, amount, scale, seed=0):
    """Displace by smooth noise; used by curls and fur."""
    def g(p):
        d = f(p)
        near = d < amount * 3 + 0.02
        out = d.copy()
        out[near] -= amount * waves(p[near] * scale, seed)
        return out
    return g

def waves(q, seed=0):
    rng = np.random.default_rng(seed)
    total = np.zeros(len(q), dtype=np.float32)
    for i in range(6):
        d = unit(rng.normal(size=3))
        total += np.sin(q @ (d * (0.8 + 0.25 * i)) * 6.283 + rng.uniform(0, 6.28))
    return total / 3.2

def value(q, seed=0):
    """Value noise in 0..1."""
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3 - 2 * f)
    def h(o):
        n = (i + o) @ np.array([374761393, 668265263, 2147483647]) + seed * 974711
        n = (n ^ (n >> 13)) * 1274126177
        return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0
    r = 0
    for x in (0, 1):
        for y in (0, 1):
            for z in (0, 1):
                w = np.where(x, f[:, 0], 1 - f[:, 0]) * np.where(y, f[:, 1], 1 - f[:, 1]) * np.where(z, f[:, 2], 1 - f[:, 2])
                r = r + w * h(np.array([x, y, z]))
    return r

def cells(q, seed=0, vector=False):
    """Distance to the nearest and second scattered point, and that point's id."""
    i = np.floor(q).astype(np.int64)
    best = np.full(len(q), 9.0)
    next_ = np.full(len(q), 9.0)
    who = np.zeros(len(q))
    way = np.zeros((len(q), 3))
    for x in (-1, 0, 1):
        for y in (-1, 0, 1):
            for z in (-1, 0, 1):
                c = i + np.array([x, y, z])
                n = c @ np.array([374761393, 668265263, 1440662683]) + seed * 974711
                n = (n ^ (n >> 13)) * 1274126177
                n = n ^ (n >> 16)
                o = np.stack([(n >> s & 1023) / 1023.0 for s in (0, 10, 20)], -1)
                v = q - c - o
                d = norm(v)
                closer = d < best
                next_ = np.where(closer, best, np.minimum(next_, d))
                who = np.where(closer, (n >> 7 & 255) / 255.0, who)
                way = np.where(closer[:, None], v, way)
                best = np.minimum(best, d)
    return (best, next_, who, way) if vector else (best, next_, who)
