"""Remaining GDD landmarks, Metro accesses, generic São Paulo blocks, and city boundaries for SP02.

Material indices (from materiais.py):
  0 Reboco, 1 Vidro laminado, 2 Asfalto, 3 Calcada, 4 Caixilho, 5 Pastilha,
  6 Cortina, 7 Metal pintado, 8 Esmalte, 9 Emissivo, 10 Folhagem (alpha), 11 Grade (alpha)
"""
from math import cos, sin, tau, pi, atan2
from random import Random
from plano import xy, level, W, H, VW, HW, DX, DY, alley

PALETTES = [
    ('e8cfa2', 'c49a6c', '3c586b', 4),
    ('d98562', 'f0dfbe', '2f4c5e', 5),
    ('9eb8be', 'e5dec9', '274759', 6),
    ('dfd5be', 'a89882', '355466', 4),
    ('c9b296', '8a6f5a', '294558', 5),
    ('7ca3a1', 'efe6cf', '243f52', 6),
    ('d2a773', '6f5848', '375668', 0),
]
SIGN_COLORS = ['ff5938', 'ffca2b', '2be0ff', 'ff4da6', '5bff6b', 'ff962b', 'fff0b8']
AWNING_COLORS = ['cc3b2b', '23648c', 'e09a24', '2c7a4b', '8c305e', 'd45d2a']


def _foliage_tree(g, x, y, z, h=7.5, r=3.2, rng=None):
    """Tree with trunk + crossed alpha-cutout foliage cards (mat 10) for crisp mobile silhouettes."""
    g.gloss = 0
    g.cyl((x, y, z + h * 0.32), 0.24, h * 0.64, '6b4e38', 6)
    g.gloss = 10
    cy = z + h * 0.72
    tint = '6da84e' if rng is None else rng.choice(['5f9e46', '78b252', '4e8f48', '85b856'])
    for k in range(3):
        a = k * pi / 3.0
        dx, dy = cos(a) * r, sin(a) * r
        g.quad([
            (x - dx, y - dy, cy - r * 0.72),
            (x + dx, y + dy, cy - r * 0.72),
            (x + dx, y + dy, cy + r * 0.78),
            (x - dx, y - dy, cy + r * 0.78),
        ], tint)
    # Horizontal canopy cap
    g.quad([
        (x - r * 0.85, y - r * 0.85, cy + r * 0.15),
        (x + r * 0.85, y - r * 0.85, cy + r * 0.15),
        (x + r * 0.85, y + r * 0.85, cy + r * 0.15),
        (x - r * 0.85, y + r * 0.85, cy + r * 0.15),
    ], tint)
    g.gloss = 0


def _railing(g, x0, y0, x1, y1, z, h=1.15, tint='2e3e46'):
    """Alpha-cutout iron grate/railing panel (mat 11)."""
    g.gloss = 11
    g.quad([(x0, y0, z), (x1, y1, z), (x1, y1, z + h), (x0, y0, z + h)], tint)
    g.gloss = 0


def _emissive_sign(g, center, size, tint):
    g.gloss = 9
    g.box(center, size, tint)
    g.gloss = 0


def bandeira(g):
    """Praça e Terminal Bandeira: concrete platforms, sweeping bus bays, emissive panels."""
    rng = Random(201)
    g.gloss = 3
    g.box((0, 0, -0.1), (78, 72, 0.35), 'b5ab9c')
    g.gloss = 0
    # Three parallel bus boarding platforms with ribbed canopies
    for py in (-20, 0, 20):
        g.box((0, py, 0.28), (64, 7.5, 0.56), 'c6beb0')
        g.gloss = 7
        g.box((0, py, 4.9), (66, 9.2, 0.48), 'd8d4c8')
        g.box((0, py, 5.25), (66.4, 9.6, 0.22), '24648c')
        g.gloss = 0
        for px in range(-28, 29, 8):
            g.cyl((px, py, 2.6), 0.34, 4.6, '8a877f', 8)
        _railing(g, -30, py - 3.6, 30, py - 3.6, 0.56, 1.05)
        _emissive_sign(g, (0, py - 4.7, 4.75), (14, 0.18, 0.65), 'ffdc5e')
    # Central control booth
    g.gloss = 1
    g.box((-26, 0, 2.2), (7.5, 5.2, 3.8), '365769')
    g.gloss = 8
    g.box((-26, 0, 4.3), (8.2, 5.8, 0.45), 'd93829')
    g.gloss = 0
    for tx, ty in [(-34, -30), (34, -30), (-34, 30), (34, 30)]:
        _foliage_tree(g, tx, ty, 0.1, 8.2, 3.6, rng)


def republica(g):
    """Praça da República: lush trees with alpha foliage, central water mirror & pergola."""
    rng = Random(202)
    g.gloss = 3
    g.box((0, 0, -0.1), (78, 76, 0.35), 'c3b8a6')
    # Grass lawns
    g.gloss = 0
    for sx in (-1, 1):
        for sy in (-1, 1):
            g.box((sx * 21, sy * 19, 0.14), (26, 24, 0.28), '588547')
            _railing(g, sx * 8, sy * 7, sx * 34, sy * 7, 0.28, 0.85, '2e4238')
    # Central reflecting pool rim (planar reflection surface overlaid in Godot)
    g.box((0, 0, 0.32), (18, 14, 0.64), 'd4cab8')
    g.gloss = 1
    g.box((0, 0, 0.54), (16.4, 12.4, 0.12), '2e6f87')
    g.gloss = 0
    # Classic modernist pergola & kiosk
    g.box((0, -24, 0.35), (22, 6, 0.7), 'd9cfb8')
    for x in range(-9, 10, 3):
        g.cyl((x, -24, 2.4), 0.22, 4.0, 'efe4cd', 8)
    g.box((0, -24, 4.55), (23, 6.6, 0.35), 'e8dcc4')
    _emissive_sign(g, (0, -27.2, 4.55), (8.5, 0.15, 0.55), 'fff2b2')
    # Dense tree canopy around the square
    for i in range(18):
        a = i * tau / 18.0
        r = 25.0 + (i % 3) * 5.0
        _foliage_tree(g, cos(a) * r, sin(a) * r * 0.9, 0.2, 8.5 + (i % 4), 4.0, rng)


def roosevelt(g):
    """Praça Roosevelt: brutalist concrete terraces, ramps, planters, cultural neon."""
    rng = Random(203)
    g.gloss = 3
    g.box((0, 0, -0.1), (78, 72, 0.35), 'bfb7aa')
    g.gloss = 0
    # Stepped concrete brutalist deck + skateable ramps
    g.box((0, 8, 1.1), (62, 34, 2.2), 'b4ada0')
    g.box((-16, -12, 0.55), (26, 16, 1.1), 'c4bcb0')
    # Diagonal concrete ramp connecting lower and upper deck
    g.quad([(-6, -20, 0.1), (6, -20, 0.1), (6, -8, 2.2), (-6, -8, 2.2)], 'c9c1b4')
    _railing(g, -30, -9, -6, -9, 2.2, 1.1)
    _railing(g, 6, -9, 30, -9, 2.2, 1.1)
    # Cultural theater pavilion on the north edge
    g.gloss = 5
    g.box((0, 22, 5.2), (34, 12, 6.2), 'd9cfc0')
    g.gloss = 1
    g.box((0, 15.9, 4.5), (28, 0.3, 4.2), '315263')
    _emissive_sign(g, (0, 15.7, 7.6), (14, 0.25, 1.1), 'ff5938')
    # Planters & trees
    for x in (-24, -12, 12, 24):
        g.box((x, 4, 2.55), (5.5, 5.5, 0.7), '9b9488')
        _foliage_tree(g, x, 4, 2.8, 7.2, 3.2, rng)


def orione(g):
    """Praça Dom Orione: Bixiga weekend fair plaza with colorful stalls & trees."""
    rng = Random(204)
    g.gloss = 3
    g.box((0, 0, -0.1), (72, 68, 0.35), 'c7b9a4')
    g.gloss = 0
    # Raised octagonal bandstand
    g.cyl((0, 0, 0.6), 7.2, 1.2, 'd9c8ab', 8)
    for k in range(8):
        a = k * tau / 8.0
        g.cyl((cos(a) * 6.2, sin(a) * 6.2, 2.6), 0.16, 3.2, '2a444a', 6)
    g.cyl((0, 0, 4.5), 7.6, 0.6, 'b85437', 8)
    _emissive_sign(g, (0, 0, 4.05), (5.0, 5.0, 0.25), 'ffe28a')
    # Fair stalls around the square
    for i in range(10):
        a = i * tau / 10.0
        sx, sy = cos(a) * 19.0, sin(a) * 17.0
        g.box((sx, sy, 1.2), (4.6, 3.2, 0.15), 'd6c2a1')
        g.gloss = 8
        g.box((sx, sy, 2.85), (5.0, 3.6, 0.35), AWNING_COLORS[i % len(AWNING_COLORS)])
        g.gloss = 0
    for tx, ty in [(-26, -22), (26, -22), (-26, 22), (26, 22), (0, 25)]:
        _foliage_tree(g, tx, ty, 0.1, 8.0, 3.6, rng)


def bixiga(g):
    """Bixiga: historic colorful Italian-Brazilian sobrados, cantinas & neon signs."""
    rng = Random(205)
    g.gloss = 3
    g.box((0, 0, -0.1), (74, 70, 0.35), 'c4b59f')
    colors = ['d66a4b', 'e8b95b', '6fa38d', 'c95b6e', 'e3d3b1', '6c8eb0']
    idx = 0
    for sy in (-16, 16):
        for sx in range(-27, 28, 11):
            h = rng.uniform(8.5, 13.5)
            col = colors[idx % len(colors)]
            idx += 1
            g.gloss = 4 if idx % 2 else 0
            g.box((sx, sy, h * 0.5), (10.2, 16.5, h), col)
            # Decorative cornice
            g.gloss = 0
            g.box((sx, sy, h + 0.35), (10.6, 17.0, 0.7), 'f2e6cf')
            # Cantina awning + glowing sign on street face
            face_y = sy - 8.4 if sy < 0 else sy + 8.4
            g.gloss = 8
            g.box((sx, face_y, 3.5), (8.4, 1.8, 0.35), AWNING_COLORS[idx % len(AWNING_COLORS)])
            _emissive_sign(g, (sx, face_y + (-0.35 if sy < 0 else 0.35), 4.35),
                           (6.4, 0.22, 0.85), SIGN_COLORS[idx % len(SIGN_COLORS)])
            _railing(g, sx - 4.2, face_y, sx + 4.2, face_y, 5.8, 1.0)
    for tx in (-22, 0, 22):
        _foliage_tree(g, tx, 0, 0.1, 7.0, 3.0, rng)


def imposto(g):
    """Impostômetro / Rua Boa Vista: historic association building + iconic glowing LED counter."""
    g.gloss = 3
    g.box((0, 0, -0.1), (74, 70, 0.35), 'c5baa8')
    # Main historic stone/plaster building
    g.gloss = 4
    g.box((0, 6, 14.0), (54, 40, 28.0), 'dfd1b6')
    g.gloss = 0
    g.box((0, 6, 28.6), (56, 42, 1.2), 'efe3cb')
    # Ground colonnade
    for x in range(-22, 23, 5.5 if False else 6):
        g.box((x, -14.2, 3.2), (1.4, 1.4, 6.4), 'cbbda2')
    # Iconic Impostômetro LED billboard mounted prominently on front facade
    g.gloss = 7
    g.box((0, -15.2, 9.8), (22.0, 1.4, 6.2), '1e2630')
    # Glowing amber/yellow LED digits strip + header bar
    _emissive_sign(g, (0, -16.0, 11.4), (19.6, 0.25, 1.15), 'ff3d2b')
    _emissive_sign(g, (0, -16.0, 9.1), (20.2, 0.28, 2.35), 'ffca28')
    # Glowing vertical trim bars
    for sx in (-10.5, 10.5):
        _emissive_sign(g, (sx, -15.9, 9.8), (0.35, 0.25, 5.6), 'ffe066')


def comercio(g):
    """Rua 25 de Março: bustling commercial galleries, dense colorful signs & awnings."""
    rng = Random(206)
    g.gloss = 3
    g.box((0, 0, -0.1), (74, 70, 0.35), 'c4b8a6')
    for sy in (-16, 16):
        for i, sx in enumerate(range(-28, 29, 9)):
            h = rng.uniform(11.0, 22.0)
            pal = PALETTES[(i + (0 if sy < 0 else 3)) % len(PALETTES)]
            g.gloss = pal[3]
            g.box((sx, sy, h * 0.5), (8.5, 19.0, h), pal[0])
            face_y = sy - 9.8 if sy < 0 else sy + 9.8
            # Bright shop awnings + stacked emissive commercial signs
            g.gloss = 8
            g.box((sx, face_y, 3.6), (8.0, 2.1, 0.32), AWNING_COLORS[(i * 3) % len(AWNING_COLORS)])
            _emissive_sign(g, (sx, face_y + (-0.2 if sy < 0 else 0.2), 4.8),
                           (7.2, 0.24, 1.15), SIGN_COLORS[(i + int(sy > 0) * 2) % len(SIGN_COLORS)])
            if i % 2 == 0:
                _emissive_sign(g, (sx, face_y + (-0.4 if sy < 0 else 0.4), 7.8),
                               (1.1, 0.25, 3.6), SIGN_COLORS[(i + 4) % len(SIGN_COLORS)])
            _railing(g, sx - 3.8, face_y, sx + 3.8, face_y, 0.1, 2.8, '3a444d')


def esquina(g):
    """Esquina Ipiranga e São João: iconic chamfered Art Deco corner + glowing marquee."""
    g.gloss = 3
    g.box((0, 0, -0.1), (74, 70, 0.35), 'c5baaa')
    # Chamfered corner tower
    g.gloss = 5
    g.box((4, 4, 18.0), (46, 44, 36.0), 'e5d3b3')
    g.gloss = 0
    g.box((-16, -15, 20.0), (14, 14, 40.0), 'd9c29c')
    # Art Deco vertical fins
    for k in range(-2, 3):
        g.box((-16 + k * 2.6, -22.2, 22.0), (0.65, 0.65, 34.0), 'f5ead2')
    # Famous corner bar marquee (emissive)
    g.gloss = 7
    g.box((-18, -18, 4.6), (18, 18, 0.8), '232d36')
    _emissive_sign(g, (-18, -27.2, 4.7), (14, 0.24, 0.9), 'ff6338')
    _emissive_sign(g, (-27.2, -18, 4.7), (0.24, 14, 0.9), 'ffca2b')
    _foliage_tree(g, 24, -22, 0.1, 7.5, 3.4, Random(207))


def metro_access(g, name, x, y, z):
    """External Metrô SP access totem & glass/enamel entrance canopy."""
    # Blue enameled canopy (mat 8 clearcoat)
    g.gloss = 8
    g.box((x, y, z + 3.4), (6.4, 3.8, 0.42), '1857a8')
    g.gloss = 7
    for sx in (-2.8, 2.8):
        for sy in (-1.5, 1.5):
            g.cyl((x + sx, y + sy, z + 1.7), 0.14, 3.4, 'c9d1d6', 6)
    _railing(g, x - 3.0, y - 1.7, x + 3.0, y - 1.7, z + 0.05, 1.05)
    # Tall illuminated Metrô totem
    g.gloss = 8
    g.box((x + 3.9, y - 1.6, z + 2.6), (1.1, 0.55, 5.2), '124a94')
    _emissive_sign(g, (x + 3.9, y - 1.92, z + 4.4), (0.85, 0.14, 0.85), 'ffffff')
    _emissive_sign(g, (x + 3.9, y - 1.92, z + 3.2), (0.95, 0.14, 0.42), '4ce0ff')
    g.gloss = 0


def city_block(g, u0, v0, u1, v1, i, j, k, rng):
    """Populate a regular São Paulo city block with varied PBR buildings, awnings, signs & trees."""
    # Subdivide into 2x2 or 1x2 sub-lots respecting alleys (k: 0 none, 1 vert, 2 horiz, 3/4 diag)
    sublots = []
    margin = 0.06
    if k == 0:
        um, vm = (u0 + u1) * 0.5, (v0 + v1) * 0.5
        sublots = [
            (u0 + margin, v0 + margin, um - 0.02, vm - 0.02),
            (um + 0.02, v0 + margin, u1 - margin, vm - 0.02),
            (u0 + margin, vm + 0.02, um - 0.02, v1 - margin),
            (um + 0.02, vm + 0.02, u1 - margin, v1 - margin),
        ]
    elif k == 1:  # Vertical alley at i + 0.5
        sublots = [
            (u0 + margin, v0 + margin, i + 0.42, v1 - margin),
            (i + 0.58, v0 + margin, u1 - margin, v1 - margin),
        ]
    elif k == 2:  # Horizontal alley at j + 0.5
        sublots = [
            (u0 + margin, v0 + margin, u1 - margin, j + 0.42),
            (u0 + margin, j + 0.58, u1 - margin, v1 - margin),
        ]
    else:  # Diagonal shortcut (k == 3 or 4): place buildings in the two opposite safe corners
        if k == 3:
            sublots = [
                (u0 + margin, (v0 + v1) * 0.52, (u0 + u1) * 0.46, v1 - margin),
                ((u0 + u1) * 0.54, v0 + margin, u1 - margin, (v0 + v1) * 0.48),
            ]
        else:
            sublots = [
                (u0 + margin, v0 + margin, (u0 + u1) * 0.46, (v0 + v1) * 0.48),
                ((u0 + u1) * 0.54, (v0 + v1) * 0.52, u1 - margin, v1 - margin),
            ]

    # Height profile: taller along Paulista (j<=3) and Centro core (9<=j<=14)
    is_paulista = j <= 3
    is_centro = 9 <= j <= 15
    for idx, (a0, b0, a1, b1) in enumerate(sublots):
        if a1 - a0 < 0.16 or b1 - b0 < 0.16:
            continue
        cx, cy = xy((a0 + a1) * 0.5, (b0 + b1) * 0.5)
        x0, y0 = xy(a0, b0)
        x1, y1 = xy(a1, b1)
        bw = max(8.0, min(36.0, abs(x1 - x0) * 0.86))
        bd = max(8.0, min(36.0, abs(y1 - y0) * 0.86))
        bz = level((b0 + b1) * 0.5)
        if is_paulista:
            floors = rng.randint(8, 22)
        elif is_centro:
            floors = rng.randint(5, 16)
        else:
            floors = rng.randint(3, 11)
        h = floors * 3.1
        pal = PALETTES[rng.randrange(len(PALETTES))]
        # Ground-floor commercial podium
        g.gloss = 1
        g.box((cx, cy, bz + 1.9), (bw * 0.96, bd * 0.96, 3.8), pal[2])
        # Canopy / marquise
        g.gloss = 8 if (idx + i + j) % 3 == 0 else 0
        g.box((cx, cy, bz + 3.95), (bw + 0.9, bd + 0.9, 0.42),
              AWNING_COLORS[(i * 7 + j * 3 + idx) % len(AWNING_COLORS)] if g.gloss == 8 else pal[1])
        # Main tower shaft with PBR facade material (Caixilho / Pastilha / Cortina / Reboco)
        g.gloss = 6 if (is_paulista and idx % 2 == 0) else pal[3]
        g.box((cx, cy, bz + 4.15 + h * 0.5), (bw, bd, h), pal[0])
        # Roof parapet + mechanical penthouse
        g.gloss = 0
        g.box((cx, cy, bz + 4.15 + h + 0.55), (bw + 0.35, bd + 0.35, 1.1), pal[1])
        g.box((cx, cy, bz + 4.15 + h + 2.2), (bw * 0.42, bd * 0.42, 2.4), '99948b')
        # Emissive commercial shop sign on street-facing side (~35% of buildings)
        if rng.random() < 0.38:
            sign_col = SIGN_COLORS[rng.randrange(len(SIGN_COLORS))]
            _emissive_sign(g, (cx, cy - bd * 0.5 - 0.18, bz + 4.8),
                           (min(bw * 0.55, 9.0), 0.22, 0.9), sign_col)
    # Sidewalk tree on corner of non-alley blocks
    if k == 0 and (i + j) % 2 == 0:
        tx, ty = xy(u0 + 0.04, v0 + 0.04)
        _foliage_tree(g, tx, ty, level(v0 + 0.04), rng.uniform(6.2, 8.8), rng.uniform(2.6, 3.6), rng)


def boundaries_and_skyline(g_bounds, g_skyline):
    """Permanent indestructible perimeter barriers (GDD 4.3) + distant São Paulo skyline."""
    rng = Random(991)
    # Perimeter concrete jersey barriers & construction gantries along edges i=0, i=W, j=0, j=H
    for i in range(W):
        for j_edge, side in ((0, -1), (H, 1)):
            p0 = xy(i, j_edge)
            p1 = xy(i + 1, j_edge)
            z0 = level(j_edge)
            mx, my = (p0[0] + p1[0]) * 0.5, (p0[1] + p1[1]) * 0.5 + side * (HW[j_edge] * 0.5 + 1.2)
            span = abs(p1[0] - p0[0])
            g_bounds.gloss = 0
            g_bounds.box((mx, my, z0 + 0.85), (span, 1.1, 1.7), '8c8982')
            g_bounds.gloss = 8
            g_bounds.box((mx, my - side * 0.58, z0 + 1.25), (span * 0.92, 0.12, 0.42), 'ffb72d')
            # Emissive warning beacons every 2 blocks
            if i % 2 == 0:
                _emissive_sign(g_bounds, (mx, my - side * 0.65, z0 + 1.85), (0.6, 0.35, 0.35), 'ff5424')
    for j in range(H):
        for i_edge, side in ((0, -1), (W, 1)):
            p0 = xy(i_edge, j)
            p1 = xy(i_edge, j + 1)
            z0 = level(j + 0.5)
            mx, my = (p0[0] + p1[0]) * 0.5 + side * (VW[i_edge] * 0.5 + 1.2), (p0[1] + p1[1]) * 0.5
            span = abs(p1[1] - p0[1])
            g_bounds.gloss = 0
            g_bounds.box((mx, my, z0 + 0.85), (1.1, span, 1.7), '8c8982')
            g_bounds.gloss = 8
            g_bounds.box((mx - side * 0.58, my, z0 + 1.25), (0.12, span * 0.92, 0.42), 'ffb72d')

    # Distant skyline silhouettes outside the playable perimeter (no physics, visual horizon)
    g_skyline.gloss = 0
    for ring_idx in range(64):
        a = ring_idx * tau / 64.0
        rx = cos(a) * 1020.0 + rng.uniform(-60, 60)
        ry = sin(a) * 1240.0 + rng.uniform(-60, 60)
        w = rng.uniform(34, 72)
        d = rng.uniform(34, 72)
        h = rng.uniform(38, 128)
        tint = rng.choice(['8e99a6', '9da4ad', '7e8b99', 'a8a299'])
        g_skyline.box((rx, ry, h * 0.5 - 6.0), (w, d, h), tint)
