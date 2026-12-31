"""Landmarks iconicos da Avenida Paulista no estilo estilizado do jogo (2026-12-31):
  - masp.json      (MASP: portico vermelho, caixa suspensa de vidro/concreto, vao livre)
  - fiesp.json     (FIESP: piramide truncada escura perfurada sobre pilotis em V + saguão cultural)
  - nacional.json  (Conjunto Nacional: base horizontal com brises + cupula + torre branca + relogio)
  - mequi1000.json (Mequi 1000: casarao historico creme com mansarda, grades e jardim + torre de vidro)
  - gazeta.json    (Edificio Gazeta: base modernista com escadaria e painel GAZETA + torre TV Gazeta)

Uso:
  python3 art/marcos/src/paulista.py
Escreve art/marcos/<nome>.json, em metros, frente para +Z, y para cima.
"""
import json, math, random
from pathlib import Path

OUT_DIR = Path(__file__).resolve().parents[1]
LISO, GLASS, PEDRA = 0, 1, 22


class Builder:
    def __init__(self):
        self.points = []
        self.index = {}
        self.tris = []
        self.tones = []
        self.palette = {}

    def tri(self, a, b, c, colour, kind=LISO, out=None):
        u = (b[0] - a[0], b[1] - a[1], b[2] - a[2])
        v = (c[0] - a[0], c[1] - a[1], c[2] - a[2])
        n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
        if n[0] * n[0] + n[1] * n[1] + n[2] * n[2] < 1e-10:
            return
        if out is not None and (n[0] * out[0] + n[1] * out[1] + n[2] * out[2]) < 0:
            b, c = c, b
        for p in (a, b, c):
            key = (round(p[0], 3), round(p[1], 3), round(p[2], 3))
            idx = self.index.get(key)
            if idx is None:
                idx = len(self.points) // 3
                self.index[key] = idx
                self.points.extend(key)
            self.tris.append(idx)
        c_hex = colour.lstrip('#').lower()
        t_key = (c_hex, kind)
        t_idx = self.palette.get(t_key)
        if t_idx is None:
            t_idx = len(self.palette)
            self.palette[t_key] = t_idx
        self.tones.append(t_idx)

    def quad(self, a, b, c, d, colour, kind=LISO, out=None):
        self.tri(a, b, c, colour, kind, out)
        self.tri(a, c, d, colour, kind, out)

    def box(self, x0, x1, y0, y1, z0, z1, colour, kind=LISO, bottom=False, top=True):
        if x1 < x0: x0, x1 = x1, x0
        if y1 < y0: y0, y1 = y1, y0
        if z1 < z0: z0, z1 = z1, z0
        self.quad((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1), colour, kind, (0, 0, 1))
        self.quad((x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0), colour, kind, (0, 0, -1))
        self.quad((x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1), colour, kind, (1, 0, 0))
        self.quad((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0), colour, kind, (-1, 0, 0))
        if top:
            self.quad((x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0), colour, kind, (0, 1, 0))
        if bottom:
            self.quad((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), colour, kind, (0, -1, 0))

    def cbox(self, cx, cy, cz, sx, sy, sz, colour, kind=LISO, bottom=False, top=True):
        self.box(cx - sx * 0.5, cx + sx * 0.5, cy - sy * 0.5, cy + sy * 0.5, cz - sz * 0.5, cz + sz * 0.5, colour, kind, bottom, top)

    def beam(self, p0, p1, r, colour, kind=LISO, segs=4):
        d = (p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2])
        length = math.sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2])
        if length < 1e-4:
            return
        w = (d[0] / length, d[1] / length, d[2] / length)
        ref = (0.0, 1.0, 0.0) if abs(w[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = (ref[1] * w[2] - ref[2] * w[1], ref[2] * w[0] - ref[0] * w[2], ref[0] * w[1] - ref[1] * w[0])
        ul = math.sqrt(u[0] * u[0] + u[1] * u[1] + u[2] * u[2])
        u = (u[0] / ul, u[1] / ul, u[2] / ul)
        v = (w[1] * u[2] - w[2] * u[1], w[2] * u[0] - w[0] * u[2], w[0] * u[1] - w[1] * u[0])
        a_ring, b_ring = [], []
        for i in range(segs):
            ang = math.pi / segs + i * math.tau / segs
            ca, sa = math.cos(ang) * r, math.sin(ang) * r
            off = (u[0] * ca + v[0] * sa, u[1] * ca + v[1] * sa, u[2] * ca + v[2] * sa)
            a_ring.append((p0[0] + off[0], p0[1] + off[1], p0[2] + off[2]))
            b_ring.append((p1[0] + off[0], p1[1] + off[1], p1[2] + off[2]))
        for i in range(segs):
            j = (i + 1) % segs
            mid = ((a_ring[i][k] + a_ring[j][k]) * 0.5 for k in range(3))
            mx, my, mz = mid
            out = (mx - p0[0], my - p0[1], mz - p0[2])
            self.quad(a_ring[i], a_ring[j], b_ring[j], b_ring[i], colour, kind, out)

    def tapered_pillar(self, bx, by, bz, tx, ty, tz, rx, rz, colour, kind=LISO):
        b = [(bx - rx, by, bz - rz), (bx + rx, by, bz - rz), (bx + rx, by, bz + rz), (bx - rx, by, bz + rz)]
        t = [(tx - rx, ty, tz - rz), (tx + rx, ty, tz - rz), (tx + rx, ty, tz + rz), (tx - rx, ty, tz + rz)]
        outs = [(0, 0, -1), (1, 0, 0), (0, 0, 1), (-1, 0, 0)]
        for i in range(4):
            j = (i + 1) % 4
            self.quad(b[i], b[j], t[j], t[i], colour, kind, outs[i])
        self.quad(t[3], t[2], t[1], t[0], colour, kind, (0, 1, 0))
        self.quad(b[0], b[1], b[2], b[3], colour, kind, (0, -1, 0))

    def cylinder(self, cx, cz, r0, r1, y0, y1, segs, colour, kind=LISO, cap=True):
        ring0, ring1 = [], []
        for i in range(segs):
            ang = i * math.tau / segs
            ca, sa = math.cos(ang), math.sin(ang)
            ring0.append((cx + ca * r0, y0, cz + sa * r0))
            ring1.append((cx + ca * r1, y1, cz + sa * r1))
        for i in range(segs):
            j = (i + 1) % segs
            ang = (i + 0.5) * math.tau / segs
            self.quad(ring0[i], ring0[j], ring1[j], ring1[i], colour, kind, (math.cos(ang), 0, math.sin(ang)))
        if cap and r1 > 0.01:
            for i in range(1, segs - 1):
                self.tri(ring1[0], ring1[i], ring1[i + 1], colour, kind, (0, 1, 0))

    def dome(self, cx, cz, y0, r, h, segs, rings, colour, kind=LISO):
        prev = None
        for ri in range(rings + 1):
            phi = (math.pi * 0.5) * (ri / rings)
            rr = r * math.cos(phi)
            yy = y0 + h * math.sin(phi)
            cur = []
            for si in range(segs):
                ang = si * math.tau / segs
                cur.append((cx + rr * math.cos(ang), yy, cz + rr * math.sin(ang)))
            if prev is not None:
                for si in range(segs):
                    sj = (si + 1) % segs
                    ang = (si + 0.5) * math.tau / segs
                    out = (math.cos(ang) * math.cos(phi), math.sin(phi), math.sin(ang) * math.cos(phi))
                    if ri == rings:
                        self.tri(prev[si], prev[sj], (cx, y0 + h, cz), colour, kind, out)
                    else:
                        self.quad(prev[si], prev[sj], cur[sj], cur[si], colour, kind, out)
            prev = cur

    def save(self, name):
        path = OUT_DIR / f"{name}.json"
        data = {
            "points": self.points,
            "triangles": self.tris,
            "tones": self.tones,
            "palette": [[c, k] for c, k in self.palette.keys()],
        }
        path.write_text(json.dumps(data, separators=(",", ":")))
        xs = self.points[0::3]
        ys = self.points[1::3]
        zs = self.points[2::3]
        print(f"MARCO {name:10s} x=[{min(xs):.1f},{max(xs):.1f}] y=[{min(ys):.1f},{max(ys):.1f}] z=[{min(zs):.1f},{max(zs):.1f}] tris={len(self.tones)}")


# Minimal bold 5x3 block font for landmark signage (GAZETA, FIESP, MASP, etc.)
FONT = {
    'A': ["010", "101", "111", "101", "101"],
    'B': ["110", "101", "110", "101", "110"],
    'C': ["111", "100", "100", "100", "111"],
    'D': ["110", "101", "101", "101", "110"],
    'E': ["111", "100", "110", "100", "111"],
    'F': ["111", "100", "110", "100", "100"],
    'G': ["111", "100", "101", "101", "111"],
    'H': ["101", "101", "111", "101", "101"],
    'I': ["111", "010", "010", "010", "111"],
    'J': ["001", "001", "001", "101", "111"],
    'L': ["100", "100", "100", "100", "111"],
    'M': ["10001", "11011", "10101", "10001", "10001"],
    'N': ["111", "101", "101", "101", "101"],
    'O': ["111", "101", "101", "101", "111"],
    'P': ["111", "101", "111", "100", "100"],
    'Q': ["111", "101", "101", "111", "001"],
    'R': ["110", "101", "110", "101", "101"],
    'S': ["111", "100", "111", "001", "111"],
    'T': ["111", "010", "010", "010", "010"],
    'U': ["101", "101", "101", "101", "111"],
    'Z': ["111", "001", "010", "100", "111"],
    '0': ["111", "101", "101", "101", "111"],
    '1': ["010", "110", "010", "010", "111"],
    '2': ["111", "001", "111", "100", "111"],
    '4': ["101", "101", "111", "001", "001"],
    '6': ["111", "100", "111", "101", "111"],
    ':': ["000", "010", "000", "010", "000"],
    ' ': ["000", "000", "000", "000", "000"],
}

def draw_text(b, text, cx, cy, z, total_w, h, depth, colour, kind=LISO):
    chars = list(text.upper())
    cols = sum(len(FONT.get(ch, FONT[' '])[0]) + 1 for ch in chars) - 1
    pw = total_w / max(cols, 1)
    ph = h / 5.0
    x_cur = cx - total_w * 0.5
    y0 = cy - h * 0.5
    for ch in chars:
        glyph = FONT.get(ch, FONT[' '])
        gw = len(glyph[0])
        for ri, row in enumerate(glyph):
            for ki, bit in enumerate(row):
                if bit == '1':
                    px = x_cur + ki * pw
                    py = y0 + (4 - ri) * ph
                    b.box(px, px + pw * 0.96, py, py + ph * 0.96, z, z + depth, colour, kind, bottom=True)
        x_cur += (gw + 1) * pw


def build_masp():
    """MASP (Av. Paulista 1578): 4 grandes pilares vermelhos + 2 vigas vermelhas + caixa suspensa
    de concreto e vidro azul reflexivo, deixando o vao livre totalmente aberto para carros."""
    b = Builder()
    rng = random.Random(1968)
    RED = 'd92920'
    RED_D = 'b01f19'
    RED_L = 'eb4438'
    CONC = 'b9b2a4'
    CONC_D = '8f8779'
    DARK = '232b34'
    GLASS_T = ['2b5073', '356188', '45779f', '22405e', '5d8fb2']

    # Pilares vermelhos (separados no solo para settle() permitir transito pelo vao livre)
    for sx in (-1, 1):
        for sz in (-1, 1):
            px, pz = sx * 33.8, sz * 11.2
            b.cbox(px, 0.35, pz, 4.0, 0.7, 3.2, RED_D, LISO, bottom=True)
            b.cbox(px, 12.15, pz, 3.4, 23.0, 2.7, RED, LISO, bottom=True)
            # Chanfro/friso lateral sutil
            b.cbox(px + sx * 1.72, 12.15, pz, 0.14, 23.0, 2.1, RED_L, LISO)

    # Duas vigas superiores vermelhas que sustentam a caixa suspensa
    for sz in (-1, 1):
        b.cbox(0, 22.1, sz * 11.2, 71.2, 3.2, 2.7, RED, LISO, bottom=True)
        b.cbox(0, 23.82, sz * 11.2, 71.4, 0.28, 2.9, RED_L, LISO)
        # Tirantes de cobertura visiveis sobre a caixa
        b.cbox(0, 20.42, sz * 11.2, 71.2, 0.22, 2.7, RED_D, LISO, bottom=True)

    # Laje inferior e teto de concreto da galeria suspensa (8.4 m livre do chao!)
    b.cbox(0, 8.85, 0, 66.0, 1.35, 29.0, CONC, PEDRA, bottom=True)
    for x in range(-30, 31, 4):
        b.cbox(x, 8.08, 0, 0.38, 0.24, 28.4, CONC_D, LISO, bottom=True)
    b.cbox(0, 19.95, 0, 66.2, 0.95, 29.2, CONC, PEDRA, bottom=True)

    # Caixa de vidro azul escuro com montantes verticais pretos
    b.cbox(0, 14.4, 0, 65.4, 9.8, 28.4, GLASS_T[0], GLASS, bottom=False, top=False)
    for sz in (-1, 1):
        zz = sz * 14.26
        for i in range(28):
            x = -32.2 + i * (64.4 / 27.0)
            b.cbox(x, 14.4, zz, 0.16, 9.9, 0.26, DARK, LISO)
        for i in range(27):
            x0 = -32.2 + i * (64.4 / 27.0)
            x1 = -32.2 + (i + 1) * (64.4 / 27.0)
            for k in range(2):
                y0 = 9.65 + k * 4.75
                col = rng.choice(GLASS_T)
                if sz > 0:
                    b.quad((x0 + 0.08, y0, zz + 0.02), (x1 - 0.08, y0, zz + 0.02),
                           (x1 - 0.08, y0 + 4.6, zz + 0.02), (x0 + 0.08, y0 + 4.6, zz + 0.02), col, GLASS, (0, 0, 1))
                else:
                    b.quad((x1 - 0.08, y0, zz - 0.02), (x0 + 0.08, y0, zz - 0.02),
                           (x0 + 0.08, y0 + 4.6, zz - 0.02), (x1 - 0.08, y0 + 4.6, zz - 0.02), col, GLASS, (0, 0, -1))
        for hy in (11.9, 14.4, 16.9):
            b.cbox(0, hy, zz + sz * 0.06, 65.8, 0.18, 0.2, DARK, LISO)

    for sx in (-1, 1):
        xx = sx * 32.8
        for j in range(11):
            z = -13.6 + j * 2.72
            b.cbox(xx, 14.4, z, 0.26, 9.9, 0.16, DARK, LISO)
        for hy in (11.9, 14.4, 16.9):
            b.cbox(xx, hy, 0, 0.22, 0.18, 28.8, DARK, LISO)

    # Claraboias e caixas tecnicas no topo
    for cx in (-18, -6, 6, 18):
        b.cbox(cx, 20.85, 0, 8.2, 0.9, 4.2, 'cbc7bc', LISO)

    # Totem vermelho MASP discreto no canto frontal (perto de um pilar, fora do fluxo central)
    b.cbox(-28.0, 2.7, 15.2, 3.0, 5.4, 0.6, 'b81f1a', LISO, bottom=True)
    draw_text(b, 'MASP', -28.0, 4.35, 15.5, 2.5, 0.72, 0.08, 'fff7e6', LISO)
    b.save("masp")


def build_fiesp():
    """Edificio da FIESP (Av. Paulista 1313): grande piramide truncada escura perfurada
    sobre pilotis inclinados em concreto + saguão cultural envidracado e escultura vermelha."""
    b = Builder()
    rng = random.Random(1313)
    BASE_DARK = '414a59'
    SLAB_M = '566172'
    SLAB_L = '6e7a8c'
    CONC = 'b5aea3'
    CONC_D = '8d877d'
    WARM = 'f5c77e'
    GLASS_C = '2b4f6e'
    GLASS_L = '477498'
    SCULPT = 'e03e2d'
    CYAN = '30cbe0'
    MAG = 'e0489e'

    # Saguão cultural envidracado no terreo
    b.cbox(0, 0.6, 1.5, 38.0, 1.2, 18.0, CONC_D, PEDRA, bottom=True)
    b.cbox(0, 5.8, 1.5, 35.0, 9.2, 16.0, GLASS_C, GLASS, bottom=False, top=False)
    # Interior iluminado quente + escultura vermelha vibrante visivel atraves do vidro
    b.cbox(0, 5.2, 3.5, 32.0, 7.6, 10.0, '594a3c', LISO)
    b.cbox(0, 3.0, 5.0, 10.0, 0.4, 3.0, WARM, LISO)
    b.beam((-3.0, 1.2, 9.6), (2.2, 7.2, 9.6), 0.75, SCULPT, LISO, 6)
    b.beam((3.2, 1.2, 9.8), (-2.0, 6.8, 9.8), 0.68, 'f56e28', LISO, 6)

    # Montantes frontais do lobby
    for i in range(13):
        x = -17.0 + i * (34.0 / 12.0)
        b.cbox(x, 5.8, 9.62, 0.22, 9.4, 0.3, '2a3038', LISO)
    b.cbox(0, 10.5, 1.5, 42.0, 1.1, 22.0, CONC, PEDRA, bottom=True)

    # Pilotis inclinados em concreto (como na foto/referencia 2!)
    for x_off in (-16.0, -7.2, 7.2, 16.0):
        sign = -1.0 if x_off < 0 else 1.0
        b.tapered_pillar(x_off + sign * 1.4, 0.0, 11.4, x_off - sign * 1.3, 11.0, 9.5, 1.15, 0.95, CONC, PEDRA)
        b.tapered_pillar(x_off + sign * 1.4, 0.0, -8.8, x_off - sign * 1.3, 11.0, -6.5, 1.15, 0.95, CONC, PEDRA)

    # Faixa escura frontal com letreiro FIESP e galeria digital LED sutil
    b.cbox(0, 11.2, 11.4, 24.0, 2.2, 0.7, '1d232b', LISO)
    draw_text(b, 'FIESP', 0, 11.25, 11.75, 10.5, 1.45, 0.14, 'f2efe6', LISO)

    # Tronco de piramide escuro ("ralador de queijo") com faixas horizontais texturizadas
    def ring_corners(y):
        t = (y - 10.8) / 56.0
        hw = 21.6 - 9.8 * t
        hd = 12.8 - 4.8 * t
        cz = 1.2 - 1.5 * t
        return (-hw, hw, cz - hd, cz + hd)

    steps = 18
    for i in range(steps):
        y0 = 10.8 + i * (56.0 / steps)
        y1 = 10.8 + (i + 1) * (56.0 / steps)
        x0a, x1a, z0a, z1a = ring_corners(y0)
        x0b, x1b, z0b, z1b = ring_corners(y1)
        col = BASE_DARK if i % 2 == 0 else SLAB_M
        # 4 faces inclinadas
        b.quad((x0a, y0, z1a), (x1a, y0, z1a), (x1b, y1, z1b), (x0b, y1, z1b), col, LISO, (0, 0.25, 1))
        b.quad((x1a, y0, z0a), (x0a, y0, z0a), (x0b, y1, z0b), (x1b, y1, z0b), col, LISO, (0, 0.25, -1))
        b.quad((x1a, y0, z1a), (x1a, y0, z0a), (x1b, y1, z0b), (x1b, y1, z1b), SLAB_M, LISO, (1, 0.25, 0))
        b.quad((x0a, y0, z0a), (x0a, y0, z1a), (x0b, y1, z1b), (x0b, y1, z0b), SLAB_M, LISO, (-1, 0.25, 0))
        # Frisos horizontais / relevo perfurado estilizado
        x0m, x1m, z0m, z1m = ring_corners((y0 + y1) * 0.5)
        b.box(x0m - 0.16, x1m + 0.16, y1 - 0.36, y1, z0m - 0.16, z1m + 0.16, SLAB_L, LISO)
        # Pontinhos escuros de janela/perfuracao na face frontal (+Z)
        cols = max(6, int((x1m - x0m) / 1.9))
        for k in range(cols):
            px = x0m + 1.0 + k * ((x1m - x0m - 2.0) / max(cols - 1, 1))
            b.cbox(px, (y0 + y1) * 0.5, z1m + 0.18, 0.65, 1.0, 0.14, '181d25', LISO)

    # Arestas inclinadas destacadas em concreto/aco claro
    c0 = ring_corners(10.8)
    c1 = ring_corners(66.8)
    for xi in (0, 1):
        for zi in (2, 3):
            b.beam((c0[xi], 10.8, c0[zi]), (c1[xi], 66.8, c1[zi]), 0.42, '7e848d', LISO, 4)

    # Coroamento tecnico no topo
    b.box(c1[0], c1[1], 66.8, 68.4, c1[2], c1[3], '3c434d', LISO)
    b.box(c1[0] + 2.5, c1[1] - 2.5, 68.4, 71.2, c1[2] + 1.8, c1[3] - 1.8, '505863', LISO)

    # Galeria Digital LED sutil na porcao media da fachada frontal
    for k in range(14):
        yk = 20.0 + k * 2.1
        xm0, xm1, _, zm1 = ring_corners(yk)
        span = (xm1 - xm0) * 0.42
        col = CYAN if (k % 3 == 0) else (MAG if k % 3 == 1 else '98eaf0')
        b.cbox((k - 6.5) * 0.85, yk, zm1 + 0.25, 2.2, 0.55, 0.14, col, LISO)

    b.save("fiesp")


def build_nacional():
    """Conjunto Nacional (Av. Paulista 2073): extensa base horizontal com brises cinza,
    terreo comercial aberto com pilares e lojas iluminadas, cupula geodesica e torre branca
    em grade modernista com letreiro luminoso/relogio no topo."""
    b = Builder()
    rng = random.Random(1956)
    WHITE = 'eceae3'
    CREAM = 'd8d4c9'
    BRISE = '686e78'
    BRISE_D = '464b54'
    CONC = 'b7b2a8'
    DARK = '262d36'
    GLASS_T = ['2f587d', '3d6d96', '5383aa', '284b6b']
    WARM = 'f5cb7f'

    # Galeria comercial terrea aberta sob pilares + vitrines iluminadas
    b.cbox(0, 2.8, -1.5, 56.0, 5.6, 22.0, '383d45', LISO, bottom=True)
    for k in range(9):
        x = -24.0 + k * 6.0
        b.cbox(x, 2.3, 9.6, 4.6, 3.8, 0.35, rng.choice([WARM, 'f0b467', '7fc2cf', 'e89b6e']), LISO)
    for k in range(11):
        x = -27.5 + k * 5.5
        b.cbox(x, 2.9, 12.2, 0.85, 5.8, 0.85, CONC, PEDRA, bottom=True)

    # Grande lamina horizontal com brises-soleil horizontais escuros (como imagens 1 e 5!)
    b.cbox(0, 5.9, 0.0, 59.0, 0.9, 26.8, CREAM, PEDRA, bottom=True)
    b.cbox(0, 11.4, 0.0, 58.6, 10.2, 26.0, BRISE_D, LISO)
    for i in range(14):
        yy = 6.9 + i * 0.72
        b.cbox(0, yy, 13.25, 58.8, 0.28, 0.95, BRISE, LISO)
        b.cbox(0, yy, -13.25, 58.8, 0.28, 0.75, BRISE, LISO)
    for sx in (-1, 1):
        for i in range(14):
            yy = 6.9 + i * 0.72
            b.cbox(sx * 29.45, yy, 0.0, 0.8, 0.28, 26.2, BRISE, LISO)
    b.cbox(0, 16.9, 0.0, 59.2, 1.0, 27.0, WHITE, PEDRA)

    # Letreiro CONJUNTO NACIONAL na marquise
    b.cbox(0, 5.9, 13.55, 28.0, 1.4, 0.32, DARK, LISO)
    draw_text(b, 'CONJUNTO NACIONAL', 0, 5.92, 13.75, 24.5, 0.85, 0.1, 'f7f3e8', LISO)

    # Cupula geodesica em aluminio no terraco
    b.cylinder(-16.0, 3.0, 6.2, 6.2, 17.4, 18.6, 16, 'aeb8bf', LISO, cap=False)
    b.dome(-16.0, 3.0, 18.6, 6.2, 4.2, 16, 4, 'c6d8e0', GLASS)

    # Torre vertical branca em grade modernista (acima da base horizontal)
    b.cbox(2.0, 46.5, -2.2, 54.0, 58.0, 15.0, WHITE, PEDRA)
    floors = 18
    cols = 20
    for r in range(floors):
        yy = 19.2 + r * 3.05
        b.cbox(2.0, yy, -2.2, 54.8, 0.62, 15.6, WHITE, LISO)
        for c in range(cols):
            xx = -23.6 + c * (51.2 / (cols - 1))
            col = rng.choice(GLASS_T)
            b.cbox(xx, yy + 1.45, 5.45, 2.0, 1.85, 0.22, col, GLASS)
            b.cbox(xx, yy + 1.45, -9.85, 2.0, 1.85, 0.22, col, GLASS)
    for c in range(cols + 1):
        xx = -24.8 + c * (53.6 / cols)
        b.cbox(xx, 46.5, 5.65, 0.35, 58.2, 0.42, CREAM, LISO)
    # Cores laterais de concreto
    for cx in (-21.0, 25.0):
        b.cbox(cx, 48.0, -7.8, 5.6, 61.0, 5.0, CONC, PEDRA)

    # Estrutura metalica de outdoor + relogio/termometro ambar no topo (como imagens 1 e 5!)
    b.cbox(2.0, 76.2, -2.2, 55.2, 1.0, 16.0, WHITE, LISO)
    for sx in range(-3, 4):
        b.beam((sx * 4.2 + 2.0, 76.7, 3.8), (sx * 4.2 + 2.0, 83.2, 3.8), 0.16, DARK, LISO, 4)
    for hy in (77.5, 80.2, 83.0):
        b.beam((-10.8, hy, 3.8), (14.8, hy, 3.8), 0.14, DARK, LISO, 4)
    b.cbox(2.0, 80.4, 4.15, 22.0, 4.2, 0.8, '1e242d', LISO)
    draw_text(b, '12:40 26C', 2.0, 80.45, 4.58, 17.5, 2.4, 0.12, 'ffbd38', LISO)

    b.save("nacional")


def build_mequi1000():
    """Mequi 1000 (Av. Paulista 1811): casarao historico creme estilo classico/mansarda
    com colunas, balaustrada, escadaria, porta iluminada, gradil de ferro preto com rosas
    e sutil identidade vermelho/amarelo + torre espelhada corporativa azul ao fundo."""
    b = Builder()
    CREAM = 'efe1c4'
    CREAM_L = 'f8eed9'
    CREAM_D = 'cfc0a0'
    SLATE = '474f5c'
    SLATE_D = '313742'
    SHUTTER = '394d66'
    IRON = '20242b'
    GOLD = 'f7c12c'
    MC_RED = 'd92b24'
    WARM = 'ffce73'
    HEDGE = '347a32'
    HEDGE_L = '529e3b'
    ROSE = 'e6559a'
    GLASS_T = ['2e6291', '3d78ab', '5694c4', '265078']

    # Piso de pedra do jardim frontal
    b.cbox(0, 0.2, 0.0, 46.0, 0.4, 26.8, 'c8b99e', PEDRA, bottom=True)

    # Torre corporativa envidracada azul ao fundo (como referencia 4!)
    b.cbox(0, 28.0, -7.8, 42.0, 56.0, 11.2, GLASS_T[0], GLASS, bottom=True)
    for r in range(15):
        yy = 4.0 + r * 3.5
        b.cbox(0, yy, -2.15, 42.2, 0.34, 0.24, '9cb4c7', LISO)
    for c in range(15):
        xx = -20.0 + c * (40.0 / 14.0)
        b.cbox(xx, 28.0, -2.1, 0.26, 56.0, 0.28, '6e869c', LISO)
    b.cbox(0, 56.4, -7.8, 42.6, 1.0, 11.8, '7e8c99', LISO)

    # Corpo principal do Casarao Historico (neoclassico creme)
    b.cbox(0, 5.2, 3.2, 26.0, 9.6, 11.4, CREAM, PEDRA, bottom=True)
    b.cbox(0, 1.0, 3.2, 26.8, 1.4, 12.2, CREAM_D, PEDRA, bottom=True)
    b.cbox(0, 5.8, 3.2, 26.9, 0.55, 12.3, CREAM_L, LISO)
    b.cbox(0, 10.15, 3.2, 27.2, 0.7, 12.6, CREAM_L, LISO)

    # Varanda/terraco frontal com colunas toscanas e balaustrada
    b.cbox(0, 1.1, 9.6, 20.6, 1.4, 3.2, CREAM_D, PEDRA, bottom=True)
    for cx in (-9.6, -5.2, -2.4, 2.4, 5.2, 9.6):
        b.cylinder(cx, 10.7, 0.38, 0.33, 1.8, 5.6, 8, CREAM_L, LISO)
        b.cbox(cx, 5.75, 10.7, 0.95, 0.32, 0.95, CREAM_L, LISO)
    b.cbox(0, 6.0, 9.8, 21.0, 0.48, 3.4, CREAM_L, LISO)
    # Balaustrada
    for s in range(-10, 11):
        bx = s * 0.96
        b.cbox(bx, 6.65, 11.2, 0.24, 0.85, 0.24, CREAM, LISO)
    b.cbox(0, 7.15, 11.2, 20.6, 0.24, 0.38, CREAM_L, LISO)

    # Escadaria nobre frontal + porta em arco iluminada
    for step in range(5):
        b.cbox(0, 0.4 + step * 0.26, 12.2 - step * 0.42, 4.6, 0.28, 0.55, 'ded2b9', PEDRA, bottom=True)
    b.cbox(0, 3.55, 8.95, 3.6, 4.0, 0.3, WARM, LISO)
    b.cbox(0, 3.55, 9.05, 4.1, 4.3, 0.2, CREAM_L, LISO)
    b.cbox(0, 3.55, 9.16, 2.8, 3.6, 0.16, '5c3c22', LISO)
    b.cbox(0, 3.55, 9.22, 2.3, 3.1, 0.12, WARM, LISO)

    # Janelas classicas com venezianas azuis nos dois andares
    for y_win in (3.7, 8.3):
        for wx in (-8.2, 8.2):
            b.cbox(wx, y_win, 9.02, 2.2, 2.6, 0.22, '27354a', GLASS)
            b.cbox(wx - 1.38, y_win, 9.06, 0.52, 2.6, 0.16, SHUTTER, LISO)
            b.cbox(wx + 1.38, y_win, 9.06, 0.52, 2.6, 0.16, SHUTTER, LISO)
            b.cbox(wx, y_win + 1.48, 9.12, 3.2, 0.28, 0.36, CREAM_L, LISO)
    # Janela central do segundo andar
    b.cbox(0, 8.3, 9.02, 2.4, 2.7, 0.22, '27354a', GLASS)
    b.cbox(0, 9.85, 9.12, 3.3, 0.28, 0.36, CREAM_L, LISO)

    # Telhado mansarda de ardosia escura com 3 aguas-furtadas (dormers)
    b.quad((-13.4, 10.5, 9.4), (13.4, 10.5, 9.4), (10.6, 15.2, 6.2), (-10.6, 15.2, 6.2), SLATE, LISO, (0, 0.6, 0.8))
    b.quad((13.4, 10.5, -3.0), (-13.4, 10.5, -3.0), (-10.6, 15.2, 0.2), (10.6, 15.2, 0.2), SLATE, LISO, (0, 0.6, -0.8))
    b.quad((13.4, 10.5, 9.4), (13.4, 10.5, -3.0), (10.6, 15.2, 0.2), (10.6, 15.2, 6.2), SLATE_D, LISO, (0.8, 0.6, 0))
    b.quad((-13.4, 10.5, -3.0), (-13.4, 10.5, 9.4), (-10.6, 15.2, 6.2), (-10.6, 15.2, 0.2), SLATE_D, LISO, (-0.8, 0.6, 0))
    b.quad((-10.6, 15.2, 6.2), (10.6, 15.2, 6.2), (10.6, 15.2, 0.2), (-10.6, 15.2, 0.2), SLATE_D, LISO, (0, 1, 0))
    for dx, dh in ((-7.6, 2.8), (0.0, 3.6), (7.6, 2.8)):
        b.cbox(dx, 12.2 + (dh - 2.8) * 0.4, 8.2, 2.5, dh, 2.2, CREAM, PEDRA)
        b.cbox(dx, 12.2 + (dh - 2.8) * 0.4, 9.35, 1.35, dh * 0.62, 0.16, '27354a', GLASS)
        b.cbox(dx, 12.2 + dh * 0.56 + (dh - 2.8) * 0.4, 8.3, 3.0, 0.45, 2.6, CREAM_L, LISO)

    # Gradil de ferro preto na frente + pilastras creme + arbustos com flores rosa!
    for px in (-21.0, -12.0, -4.0, 4.0, 12.0, 21.0):
        b.cbox(px, 1.5, 12.8, 0.95, 2.6, 0.95, CREAM, PEDRA, bottom=True)
        b.cbox(px, 2.9, 12.8, 1.15, 0.26, 1.15, CREAM_L, LISO)
    # Grades laterais (deixa portao central aberto!)
    for seg_x0, seg_x1 in ((-21.0, -12.0), (-12.0, -4.0), (4.0, 12.0), (12.0, 21.0)):
        b.cbox((seg_x0 + seg_x1) * 0.5, 0.75, 12.8, seg_x1 - seg_x0, 0.7, 0.48, CREAM_D, PEDRA, bottom=True)
        b.cbox((seg_x0 + seg_x1) * 0.5, 2.2, 12.8, seg_x1 - seg_x0, 0.12, 0.12, IRON, LISO)
        n_bars = int((seg_x1 - seg_x0) / 0.55)
        for bi in range(n_bars):
            bx = seg_x0 + 0.35 + bi * ((seg_x1 - seg_x0 - 0.7) / max(n_bars - 1, 1))
            b.cbox(bx, 1.65, 12.8, 0.08, 1.35, 0.08, IRON, LISO)
    # Arbustos e flores rosa atras do gradil
    for hx in (-16.5, -8.5, 8.5, 16.5):
        b.cbox(hx, 1.1, 11.7, 6.2, 1.4, 1.6, HEDGE, LISO)
        b.cbox(hx, 1.6, 11.5, 5.4, 0.6, 1.1, HEDGE_L, LISO)
        for fx in (-2.0, -0.6, 0.8, 2.1):
            b.cbox(hx + fx, 1.85, 11.95, 0.55, 0.48, 0.45, ROSE, LISO)

    # Identidade iconica do Mequi 1000: totem vermelho com arcos dourados
    b.cbox(-17.0, 2.8, 13.0, 3.4, 5.0, 0.52, MC_RED, LISO, bottom=True)
    b.cbox(-17.0, 3.55, 13.28, 2.2, 1.8, 0.12, MC_RED, LISO)
    # Arcos dourados "M" em relevo
    for ox in (-0.75, 0.0, 0.75):
        b.cbox(-17.0 + ox, 3.4, 13.38, 0.28, 1.45, 0.14, GOLD, LISO)
    for ox in (-0.375, 0.375):
        b.cbox(-17.0 + ox, 4.1, 13.38, 0.92, 0.28, 0.14, GOLD, LISO)
    draw_text(b, '1000', -17.0, 1.85, 13.3, 2.2, 0.65, 0.08, GOLD, LISO)

    b.save("mequi1000")


def build_gazeta():
    """Edificio Gazeta (Av. Paulista 900 - Fundacao Casper Libero):
    base modernista larga em concreto e vidro, grande escadaria frontal, painel horizontal
    GAZETA e a iconica torre metalica trelicada vermelha e branca da TV Gazeta (100+ m)."""
    b = Builder()
    rng = random.Random(1983)
    CONC = 'cac4b8'
    CONC_D = '9e988c'
    DARK = '272d36'
    GLASS_T = ['2e5070', '3c668a', '4f7c9e']
    RED = 'd92e26'
    WHITE = 'f4f2ec'
    YELLOW = 'ffcb3d'

    # Escadaria monumental de acesso frontal
    for s in range(6):
        b.cbox(0, 0.25 + s * 0.34, 17.5 - s * 0.72, 28.0, 0.36, 0.8, 'c9c2b6', PEDRA, bottom=True)

    # Podio modernista largo
    b.cbox(0, 1.8, 1.0, 52.0, 3.6, 26.0, CONC_D, PEDRA, bottom=True)
    b.cbox(0, 18.0, -0.5, 50.0, 29.0, 22.0, CONC, PEDRA)

    # Vidros horizontais em fita na fachada principal
    for r in range(8):
        yy = 7.4 + r * 3.1
        b.cbox(0, yy, 10.62, 46.0, 1.65, 0.25, rng.choice(GLASS_T), GLASS)
        b.cbox(0, yy, -11.62, 46.0, 1.65, 0.25, rng.choice(GLASS_T), GLASS)
        b.cbox(0, yy - 0.95, 10.85, 47.2, 0.48, 0.45, 'e0dbd0', LISO)
    # Brises verticais discretos
    for c in range(13):
        xx = -23.0 + c * (46.0 / 12.0)
        b.cbox(xx, 18.2, 10.72, 0.36, 27.6, 0.48, CONC_D, LISO)

    # Grande painel frontispicio de concreto "GAZETA" acima da escadaria
    b.cbox(0, 4.9, 12.6, 32.0, 3.1, 2.2, 'e3ddd1', PEDRA)
    b.cbox(0, 4.9, 13.72, 29.2, 2.3, 0.22, '202630', LISO)
    draw_text(b, 'GAZETA', 0, 4.92, 13.9, 24.0, 1.7, 0.14, 'ffcb3d', LISO)

    # Base tecnica no topo do edificio
    b.cbox(0, 33.4, -0.5, 44.0, 1.8, 18.0, CONC_D, PEDRA)
    b.cbox(0, 35.4, -0.5, 18.0, 2.4, 14.0, '49525e', LISO)

    # Iconica Torre da TV Gazeta (trelica vermelha e branca inspirada na Torre Eiffel)
    levels = [
        (36.4, 7.6, RED),
        (45.5, 5.8, WHITE),
        (54.5, 4.4, RED),
        (63.5, 3.3, WHITE),
        (72.5, 2.4, RED),
        (80.5, 1.7, WHITE),
        (88.5, 1.1, RED),
        (95.5, 0.65, WHITE),
    ]
    for i in range(len(levels) - 1):
        y0, r0, col = levels[i]
        y1, r1, _ = levels[i + 1]
        c0 = [(-r0, y0, -r0), (r0, y0, -r0), (r0, y0, r0), (-r0, y0, r0)]
        c1 = [(-r1, y1, -r1), (r1, y1, -r1), (r1, y1, r1), (-r1, y1, r1)]
        leg_r = max(0.22, 0.56 - i * 0.05)
        for k in range(4):
            kn = (k + 1) % 4
            b.beam(c0[k], c1[k], leg_r, col, LISO, 4)
            b.beam(c1[k], c1[kn], leg_r * 0.65, col, LISO, 4)
            b.beam(c0[k], c1[kn], leg_r * 0.42, col, LISO, 4)
            b.beam(c0[kn], c1[k], leg_r * 0.42, col, LISO, 4)

    # Aneis amarelos de iluminacao cenica caracteristicos da TV Gazeta
    for y_ring, r_ring in ((45.5, 6.2), (63.5, 3.7), (80.5, 2.0)):
        b.cbox(0, y_ring, 0, r_ring * 2.0, 0.55, r_ring * 2.0, YELLOW, LISO)

    # Antena/agulha final vermelha e branca com farol no topo
    b.cylinder(0, 0, 0.42, 0.22, 95.5, 102.0, 6, RED, LISO)
    b.cylinder(0, 0, 0.22, 0.08, 102.0, 108.0, 6, WHITE, LISO)
    b.cbox(0, 108.5, 0, 0.9, 0.9, 0.9, YELLOW, LISO)

    b.save("gazeta")


if __name__ == "__main__":
    build_masp()
    build_fiesp()
    build_nacional()
    build_mequi1000()
    build_gazeta()
