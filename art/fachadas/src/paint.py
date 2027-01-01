"""Paints flat pieces of a front as a relief: every shape has a height, a colour and a
material, and light, edges and dirt come out of the heights. Metres, y upwards.
Everything wraps around, so a piece can be repeated without a seam."""
import numpy as np, bpy
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
LIB = ROOT / 'world/materials/trampo_library/textures'
SIDE = 512
FINE = 2
N = SIDE * FINE

# Remap legacy CC0 library names to the new HC2-inspired TRAMPO Texture Library
TRAMPO_REMAP = {
    'fachadas_antigas/ant_reboco_bege': 'concreto_reboco/reb_creme_neoclassico',
    'fachadas_antigas/ant_granito_se_altino': 'concreto_reboco/con_viaduto',
    'fachadas_antigas/ant_marmore_claro_moldura': 'concreto_reboco/reb_creme_neoclassico',
    'tijolos/tij_vermelho_mercadao': 'tijolos_blocos/tij_terracota_historico',
    'fachadas_comerciais/com_pastilha_ceramica_02': 'fachadas/fac_centro_art_deco',
    'concreto/con_cinza_claro': 'concreto_reboco/con_viaduto',
    'concreto/con_aparente_liso': 'concreto_reboco/con_cimento_queimado',
    'concreto/con_cinza_medio': 'concreto_reboco/con_cimento_queimado',
    'calcadas/cal_pedra_pequena_cinza': 'calcadas_pedras/cal_pedra_portuguesa_arcos',
}

def rgb(code):
    return np.array([int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)

_pictures = {}
def picture(name):
    """A colour texture of the TRAMPO Texture Library, as display values, first row at the bottom."""
    key = TRAMPO_REMAP.get(name, name)
    if key not in _pictures:
        im = bpy.data.images.load(str(LIB / (key + '_albedo.png')))
        im.colorspace_settings.name = 'Non-Color'
        im.scale(N, N)
        a = np.empty(N * N * 4, np.float32)
        im.pixels.foreach_get(a)
        _pictures[key] = a.reshape(N, N, 4)[..., :3].copy()
        bpy.data.images.remove(im)
    return _pictures[key]

def blur(a, px):
    """Three box filters, around the edges."""
    px = max(1, int(px))
    for _ in range(2):
        for axis in (0, 1):
            pad = np.concatenate([np.take(a, range(-px - 1, 0), axis), a, np.take(a, range(px), axis)], axis)
            c = np.cumsum(pad, axis, dtype=np.float64)
            n = a.shape[axis]
            a = ((np.take(c, range(2 * px + 1, 2 * px + 1 + n), axis) - np.take(c, range(0, n), axis)) / (2 * px + 1)).astype(np.float32)
    return a

def noise(cells, seed):
    """Smooth noise from 0 to 1 that wraps."""
    r = np.random.default_rng(seed).random((cells, cells)).astype(np.float32)
    t = (np.arange(N) + .5) / N * cells
    i = np.floor(t).astype(int); f = t - i; f = f * f * (3 - 2 * f)
    a = r[i % cells][:, i % cells]; b = r[i % cells][:, (i + 1) % cells]
    c = r[(i + 1) % cells][:, i % cells]; d = r[(i + 1) % cells][:, (i + 1) % cells]
    u = f[None, :]; v = f[:, None]
    return ((a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v).astype(np.float32)

class Piece:
    def __init__(self, w, h, seed=1):
        self.w, self.h = w, h
        self.x = np.broadcast_to(((np.arange(N) + .5) / N * w).astype(np.float32)[None, :], (N, N))
        self.y = np.broadcast_to(((np.arange(N) + .5) / N * h).astype(np.float32)[:, None], (N, N))
        self.z = np.zeros((N, N), np.float32)
        self.c = np.ones((N, N, 3), np.float32) * .9
        self.t = np.ones((N, N), np.float32)      # how much the colour of the house shows
        self.r = np.full((N, N), .82, np.float32)  # roughness
        self.g = np.zeros((N, N), np.float32)     # glass: reflects the sky
        self.rng = np.random.default_rng(seed)
        self.seed = seed
        self.wraps = True

    # --- shapes: masks from 0 to 1 -----------------------------------------
    def _wrap(self, x, y):
        dx = self.x - x; dy = self.y - y
        if not self.wraps: return dx, dy
        return dx - np.round(dx / self.w) * self.w, dy - np.round(dy / self.h) * self.h

    def _edge(self, d):
        """Signed distance in metres to coverage."""
        return np.clip(.5 - d / (self.w / N), 0, 1)

    def rect(self, x0, y0, x1, y1, round_=0.0):
        dx, dy = self._wrap((x0 + x1) / 2, (y0 + y1) / 2)
        qx = np.abs(dx) - (x1 - x0) / 2 + round_; qy = np.abs(dy) - (y1 - y0) / 2 + round_
        return self._edge(np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - round_)

    def oval(self, x, y, rx, ry=None):
        ry = ry or rx
        dx, dy = self._wrap(x, y)
        return self._edge((np.hypot(dx / rx, dy / ry) - 1) * min(rx, ry))

    def arch(self, x0, y0, x1, y1, rise=None):
        r = (x1 - x0) / 2; rise = r if rise is None else rise
        dx, dy = self._wrap((x0 + x1) / 2, y1 - rise)
        top = self._edge((np.hypot(dx / r, dy / rise) - 1) * min(r, rise)) * (dy >= 0)
        return np.maximum(top, self.rect(x0, y0, x1, y1 - rise) )

    def line(self, a, b, r):
        px, py = self._wrap(a[0], a[1])
        vx, vy = b[0] - a[0], b[1] - a[1]
        k = np.clip((px * vx + py * vy) / (vx * vx + vy * vy + 1e-9), 0, 1)
        return self._edge(np.hypot(px - k * vx, py - k * vy) - r)

    def poly(self, points):
        """A convex or concave outline, without wrapping."""
        inside = np.zeros((N, N), bool); d = np.full((N, N), 1e9, np.float32)
        for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
            cross = (ay > self.y) != (by > self.y)
            with np.errstate(divide='ignore', invalid='ignore'):
                hit = self.x < (bx - ax) * (self.y - ay) / (by - ay + 1e-12) + ax
            inside ^= cross & hit
            vx, vy = bx - ax, by - ay
            k = np.clip(((self.x - ax) * vx + (self.y - ay) * vy) / (vx * vx + vy * vy + 1e-9), 0, 1)
            d = np.minimum(d, np.hypot(self.x - ax - k * vx, self.y - ay - k * vy))
        return self._edge(np.where(inside, -d, d))

    # --- paint --------------------------------------------------------------
    def put(self, m, colour=None, z=None, tint=0.0, rough=None, glass=None, by=None):
        """z sets a height, by adds to it."""
        k = m[..., None]
        if colour is not None:
            c = rgb(colour) if isinstance(colour, str) else colour
            self.c = self.c * (1 - k) + c * k
            self.t = self.t * (1 - m) + tint * m
        if z is not None: self.z = self.z * (1 - m) + z * m
        if by is not None: self.z = self.z + by * m
        if rough is not None: self.r = self.r * (1 - m) + rough * m
        if glass is not None: self.g = self.g * (1 - m) + glass * m
        elif colour is not None: self.g = self.g * (1 - m)
        return m

    def grain(self, name, times=2, much=.35, m=1.0, relief=0.0, colour=False):
        """A material of the library, without its own colour unless asked for."""
        p = picture(name)
        i = (np.arange(N) * times) % N
        p = p[i][:, i]
        light = p.mean(2)
        light = light / max(.05, light.mean())
        if colour:
            tone = p / max(.05, p.mean())
            self.c = self.c * (1 - np.asarray(m)[..., None] * much) + p * (np.asarray(m)[..., None] * much)
        else:
            self.c = self.c * (1 + (np.clip(light, .5, 1.5) - 1)[..., None] * (np.asarray(m)[..., None] if np.ndim(m) else m) * much)
        if relief: self.z = self.z + (light - 1) * relief * m

    def text(self, word, x, y, w, h, colour, z=None):
        pts, faces = lettering(word)
        m = np.zeros((N, N), np.float32)
        S = 3
        for f in faces:
            for k in range(1, len(f) - 1):
                t = [(x + pts[i][0] * w, y + pts[i][1] * h) for i in (f[0], f[k], f[k + 1])]
                x0 = int(min(p[0] for p in t) / self.w * N) - 1; x1 = int(max(p[0] for p in t) / self.w * N) + 2
                y0 = int(min(p[1] for p in t) / self.h * N) - 1; y1 = int(max(p[1] for p in t) / self.h * N) + 2
                x0, y0 = max(0, x0), max(0, y0); x1, y1 = min(N, x1), min(N, y1)
                if x1 <= x0 or y1 <= y0: continue
                gx = (np.arange((x1 - x0) * S) + .5) / S + x0; gy = (np.arange((y1 - y0) * S) + .5) / S + y0
                gx = (gx / N * self.w)[None, :]; gy = (gy / N * self.h)[:, None]
                side = [(b[0] - a[0]) * (gy - a[1]) - (b[1] - a[1]) * (gx - a[0]) for a, b in zip(t, t[1:] + t[:1])]
                inside = (np.minimum.reduce(side) >= 0) | (np.maximum.reduce(side) <= 0)
                m[y0:y1, x0:x1] += inside.reshape(y1 - y0, S, x1 - x0, S).mean((1, 3))
        m = np.clip(m, 0, 1)
        self.put(m, colour, rough=.5)
        if z: self.z = self.z + m * z
        return m

    # --- result -------------------------------------------------------------
    def finish(self, dirt=.10, ao=1.0, relief=1.0):
        px = N / self.w
        shade = np.ones((N, N), np.float32)
        for metres, much in ((.05, .8), (.18, .8), (.5, .45)):
            deep = blur(self.z, metres * px) - self.z
            shade *= 1 - np.clip(deep / metres * .55 * much * ao, 0, .5)
        # Light catches the upper edges a little.
        edge = np.clip(self.z - blur(self.z, .025 * px), 0, .05) * 2.2
        rain = noise(24, self.seed + 5) * .5 + noise(6, self.seed + 6) * .5
        c = self.c * shade[..., None] * (1 + edge[..., None]) * (1 - dirt * (rain * (1 - self.g))[..., None])
        # Shade is never grey: it goes towards blue.
        cool = np.array([.94, .98, 1.08], np.float32)
        c = c * (1 + (cool - 1) * (1 - shade)[..., None] * 1.4)
        gx = (np.roll(self.z, -1, 1) - np.roll(self.z, 1, 1)) * px / 2
        gy = (np.roll(self.z, -1, 0) - np.roll(self.z, 1, 0)) * (N / self.h) / 2
        nx, ny = -gx * .7 * relief, -gy * .7 * relief
        l = np.sqrt(nx * nx + ny * ny + 1)
        nx, ny = np.clip(nx / l, -.75, .75), np.clip(ny / l, -.75, .75)
        one = np.dstack([np.clip(c, 0, 1), self.t])
        two = np.dstack([nx * .5 + .5, ny * .5 + .5, np.clip(self.r, 0, 1), self.g])
        half = lambda a: a.reshape(SIDE, FINE, SIDE, FINE, 4).mean((1, 3))
        return half(one), half(two)

_letters = {}
def lettering(word):
    if word not in _letters:
        font = bpy.data.curves.new('L', 'FONT')
        font.body = word; font.align_x = 'CENTER'; font.align_y = 'CENTER'; font.space_character = 1.06; font.resolution_u = 4; font.offset = .012
        o = bpy.data.objects.new('S', font)
        bpy.context.collection.objects.link(o)
        dg = bpy.context.evaluated_depsgraph_get()
        m = o.evaluated_get(dg).to_mesh()
        pts = [(v.co.x, v.co.y) for v in m.vertices]
        faces = [tuple(p.vertices) for p in m.polygons]
        x0, x1 = min(p[0] for p in pts), max(p[0] for p in pts)
        y0, y1 = min(p[1] for p in pts), max(p[1] for p in pts)
        _letters[word] = ([((p[0] - (x0 + x1) / 2) / (x1 - x0), (p[1] - (y0 + y1) / 2) / (y1 - y0)) for p in pts], faces)
        bpy.data.objects.remove(o, do_unlink=True)
    return _letters[word]

def save(path, sheet):
    """sheet: rows from the bottom up, values as they are written."""
    h, w = sheet.shape[:2]
    im = bpy.data.images.new('out', w, h, alpha=True, float_buffer=False)
    im.colorspace_settings.name = 'Non-Color'
    im.alpha_mode = 'CHANNEL_PACKED'
    im.pixels.foreach_set(sheet.astype(np.float32).ravel())
    im.filepath_raw = str(path); im.file_format = 'PNG'
    im.save()
