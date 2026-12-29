"""The pieces that all fronts of the city are made of. Run with Blender in background:
  Blender --background --factory-startup --python art/fachadas/src/kit.py [-- piece ...]
Writes world/materials/facades/cor.png (colour, and how much of the house's own colour
shows) and relevo.png (relief, roughness, glass). With names, only pictures to look at.

Upper pieces: 2 windows by 2 storeys, 7.2 x 6.2 m. Ground pieces: 2 x 2 shops of
4.8 x 4.2 m. The order is the number of the layer: see world/roads/fronts.gd."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
from paint import *

OUT = ROOT / 'world/materials/facades'
BAY, STOREY = 3.6, 3.1
SHOP, GROUND = 4.8, 4.2
WHITE, CREAM, STONE, IRON = 'f3efe4', 'e9dcc0', 'c9c0b0', '26302f'
WOOD, DARKWOOD, GREEN = '8a5432', '553222', '2f5b4c'
PANES = ['27465a', '2f5468', '1f3a4e', '35607a', '294c5c']
CLOTH = ['efe6d2', 'd9c39b', 'c9d6d6', 'e6b9a0', 'f4efe2']

def upper(seed): return Piece(BAY * 2, STOREY * 2, seed)
def cells():
    for j in range(2):
        for i in range(2):
            yield i, j, i * BAY, j * STOREY

def pane(p, m, x0, y0, x1, y1, z=-.16, curtain=None):
    """Glass: dark below, sky above, and one slanted streak of light."""
    k = np.clip((p.y - y0) / max(.1, y1 - y0), 0, 1)[..., None]
    base = rgb(PANES[p.rng.integers(len(PANES))])
    c = base * (.72 + .75 * k)
    slant = (p.x - x0) - (p.y - y0) * .55
    w = x1 - x0
    at = p.rng.uniform(.1, .5) * w
    streak = np.clip(1 - np.abs(slant - at) / (.13 * w + .05) * 1.0, 0, 1) ** .4 * (np.abs(slant - at) < .13 * w + .05)
    c = c + np.array([.13, .17, .19], np.float32) * streak[..., None]
    p.put(m, np.clip(c, 0, 1), z=z, rough=.12, glass=1)
    if curtain is None: curtain = p.rng.random() < .55
    if curtain:
        cloth = rgb(CLOTH[p.rng.integers(len(CLOTH))])
        kind = p.rng.integers(3)
        if kind == 0:   # a blind, part of the way down
            low = y1 - (y1 - y0) * p.rng.uniform(.25, .8)
            q = m * p.rect(x0, low, x1, y1)
            ribs = .93 + .07 * np.sign(np.sin(p.y * 60))
            p.put(q, cloth * ribs[..., None] * .88, rough=.4, glass=.45)
        else:           # curtains at the sides
            for a, b in ((x0, x0 + w * p.rng.uniform(.18, .42)), (x1 - w * p.rng.uniform(.1, .34), x1)):
                q = m * p.rect(a, y0, b, y1)
                folds = .86 + .12 * np.sin(p.x * 55 + p.seed)
                p.put(q, cloth * folds[..., None], rough=.45, glass=.4)

def bars(p, x0, y0, x1, y1, across, up, colour=WHITE, t=.05, z=-.08, tint=0.0):
    """Frame and glazing bars."""
    for a, b, c, d in ((x0, y0, x0 + t, y1), (x1 - t, y0, x1, y1), (x0, y0, x1, y0 + t), (x0, y1 - t, x1, y1)):
        p.put(p.rect(a, b, c, d), colour, z=z + .02, tint=tint, rough=.55)
    for i in range(1, across):
        x = x0 + (x1 - x0) * i / across
        p.put(p.rect(x - t * .4, y0, x + t * .4, y1), colour, z=z, tint=tint, rough=.55)
    for y in up:
        p.put(p.rect(x0, y - t * .4, x1, y + t * .4), colour, z=z, tint=tint, rough=.55)

def shutter(p, x0, y0, x1, y1, colour, z=.05):
    p.put(p.rect(x0, y0, x1, y1), colour, z=z, rough=.6)
    inner = p.rect(x0 + .05, y0 + .07, x1 - .05, y1 - .07)
    saw = (p.y * 11) % 1
    p.z = p.z - inner * (.012 + .03 * saw)
    p.c = p.c * (1 - .16 * inner * saw)[..., None]

def cooler(p, x, y):
    """The air conditioner that every old front has."""
    p.put(p.rect(x - .42, y, x + .42, y + .52, .03), 'd8d5cb', z=.32, rough=.5)
    p.put(p.oval(x - .1, y + .26, .2), '8f918c', z=.30, rough=.6)
    p.put(p.oval(x - .1, y + .26, .05), 'c9c8c0', z=.31)
    p.put(p.rect(x + .18, y + .1, x + .36, y + .42), 'b9b8b0', z=.31)

def rail(p, x0, x1, y, h, colour=IRON, z=.3, gap=.13, curl=False):
    p.put(p.rect(x0, y + h - .05, x1, y + h), colour, z=z, rough=.45)
    p.put(p.rect(x0, y, x1, y + .04), colour, z=z, rough=.45)
    n = int(round((x1 - x0) / gap))
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        p.put(p.rect(x - .014, y, x + .014, y + h), colour, z=z, rough=.45)
    if curl:
        for i in range(0, n, 3):
            x = x0 + (x1 - x0) * (i + 1.5) / n
            ring = np.clip(p.oval(x, y + h * .5, gap * 1.2, h * .33) - p.oval(x, y + h * .5, gap * 1.2 - .03, h * .33 - .03), 0, 1)
            p.put(ring, colour, z=z, rough=.45)

# --- upper storeys ----------------------------------------------------------
def estuque():
    p = upper(11); p.grain('fachadas_antigas/ant_reboco_bege', 1, .4)
    for i, j, x, y in cells():
        for k in range(5):  # plaster drawn as courses of stone
            p.put(p.rect(x, y + k * .62 - .014, x + BAY, y + k * .62 + .014), by=-.02)
        a, b = x + 1.08, x + 2.52
        p.put(p.arch(a - .20, y + .52, b + .20, y + 2.72, .52), WHITE, z=.07, tint=.25)
        p.put(p.arch(a - .05, y + .62, b + .05, y + 2.58, .45), WHITE, z=.02, tint=.15)
        m = p.arch(a, y + .66, b, y + 2.52, .42); p.put(m, WHITE, z=-.1)
        pane(p, m, a, y + .66, b, y + 2.52)
        bars(p, a, y + .66, b, y + 2.0, 2, [y + 1.35], WHITE)
        p.put(p.rect(a, y + 1.98, b, y + 2.06), WHITE, z=-.05)
        p.put(p.rect(a - .32, y + .44, b + .32, y + .58), WHITE, z=.18, tint=.2)
        p.put(p.poly([(x + 1.62, y + 2.62), (x + 1.98, y + 2.62), (x + 2.06, y + 2.95), (x + 1.54, y + 2.95)]), WHITE, z=.15, tint=.2)
        for s in (a - .2, b + .1): p.put(p.rect(s, y + .28, s + .12, y + .45), WHITE, z=.12, tint=.3)
    for j in range(2): p.put(p.rect(0, j * STOREY - .09, 7.2, j * STOREY + .09), WHITE, z=.16, tint=.3)
    return p.finish()

def balcao():
    p = upper(12); p.grain('fachadas_antigas/ant_reboco_bege', 1, .35)
    for i, j, x, y in cells():
        a, b = x + 1.0, x + 2.6
        p.put(p.rect(a - .16, y + .1, b + .16, y + 2.62), CREAM, z=.06, tint=.2)
        m = p.rect(a, y + .1, b, y + 2.48); p.put(m, WHITE, z=-.12)
        pane(p, m, a, y + .1, b, y + 2.48, -.2)
        if p.rng.random() < .6:
            for s in ((a - .74, a - .04), (b + .04, b + .74)): shutter(p, s[0], y + .12, s[1], y + 2.46, GREEN if p.seed % 2 else WOOD)
            bars(p, a, y + .1, b, y + 2.48, 2, [y + .8, y + 1.9], GREEN, .07)
        else:
            shutter(p, a + .02, y + .12, x + 1.78, y + 2.46, GREEN, -.06); shutter(p, x + 1.82, y + .12, b - .02, y + 2.46, GREEN, -.06)
        p.put(p.rect(a - .3, y + 2.62, b + .3, y + 2.78), CREAM, z=.2, tint=.2)
        p.put(p.rect(x + .55, y - .06, x + 3.05, y + .1), WHITE, z=.42, tint=.2)
        rail(p, x + .58, x + 3.02, y + .1, .86, IRON, .4, .12, True)
        for s in (x + .75, x + 2.6): p.put(p.rect(s, y - .3, s + .2, y - .05), WHITE, z=.24, tint=.3)
    return p.finish()

def deco():
    p = upper(13); p.grain('fachadas_antigas/ant_granito_se_altino', 1, .25)
    for i, j, x, y in cells():
        for k in range(2):
            a = x + .42 + k * 1.52
            p.put(p.rect(a, y, a + 1.24, y + STOREY), by=-.14)
            m = p.rect(a + .1, y + .95, a + 1.14, y + 2.75); p.put(m, IRON, z=-.2)
            pane(p, m, a + .1, y + .95, a + 1.14, y + 2.75, -.26)
            bars(p, a + .1, y + .95, a + 1.14, y + 2.75, 2, [y + 1.5, y + 2.25], '3b4644', .045, -.2)
            # Below each window, a panel with a fan of rays.
            p.put(p.rect(a + .1, y + .16, a + 1.14, y + .8), by=.05)
            for q in range(-3, 4):
                p.put(p.line((a + .62, y + .2), (a + .62 + q * .15, y + .72 - abs(q) * .05), .022), by=.045)
        for s, w in ((x - .18, .36), (x + 1.72, .16)):
            p.put(p.rect(s, y, s + w, y + STOREY), by=.10)
            p.put(p.rect(s + w * .35, y, s + w * .65, y + STOREY), by=.06)
    return p.finish()

def tijolo():
    p = upper(14)
    p.put(np.ones((N, N), np.float32), 'dedad2', tint=1); p.grain('tijolos/tij_vermelho_mercadao', 5, .75, relief=.010)
    for i, j, x, y in cells():
        a, b = x + 1.05, x + 2.55
        p.put(p.arch(a - .16, y + .78, b + .16, y + 2.62, .3), CREAM, z=.05, tint=.1)
        m = p.arch(a, y + .86, b, y + 2.46, .22); pane(p, m, a, y + .86, b, y + 2.46, -.14)
        bars(p, a, y + .86, b, y + 2.3, 2, [y + 1.9], WHITE, .07)
        p.put(p.rect(a - .28, y + .7, b + .28, y + .84), CREAM, z=.14, tint=.1)
        if p.rng.random() < .5:
            rail(p, a, b, y + .84, .62, '3c4a44', .1, .15)
        elif p.rng.random() < .6:
            for q in range(7):  # pots on the sill
                p.put(p.oval(a + .2 + q * .18, y + 1.0 + p.rng.uniform(0, .1), .14), ['4f8a45', '6aa552', '3d7440'][q % 3], z=.24)
                if q % 2: p.put(p.oval(a + .2 + q * .18, y + 1.09, .045), ['e2574c', 'f2b84b'][q % 4 // 2], z=.28)
    for j in range(2): p.put(p.rect(0, j * STOREY + .02, 7.2, j * STOREY + .22), CREAM, z=.06, tint=.15)
    return p.finish()

def pastilha():
    p = upper(15); p.grain('fachadas_comerciais/com_pastilha_ceramica_02', 3, .55, relief=.006)
    for i, j, x, y in cells():
        a, b = x + .22, x + BAY - .22
        p.put(p.rect(a - .08, y + 1.0, b + .08, y + 2.62), WHITE, z=.05, tint=.1)
        m = p.rect(a, y + 1.06, b, y + 2.56); pane(p, m, a, y + 1.06, b, y + 2.56, -.12)
        if p.rng.random() < .7:
            low = y + 2.56 - p.rng.uniform(.3, 1.2)
            q = p.rect(a, low, a + (b - a) / 2 if p.rng.random() < .5 else b, y + 2.56)
            p.put(q, 'ddd8ca', z=-.05, rough=.5); p.z = p.z - q * .02 * ((p.y * 14) % 1)
        bars(p, a, y + 1.06, b, y + 2.56, 4, [], 'c8ccca', .06, -.08)
        p.put(p.rect(a - .14, y + .92, b + .14, y + 1.02), WHITE, z=.12, tint=.15)
        if p.rng.random() < .55: cooler(p, x + p.rng.uniform(.9, 2.7), y + .36)
    for j in range(2): p.put(p.rect(0, j * STOREY + 2.78, 7.2, j * STOREY + 2.98), WHITE, z=.05, tint=.35)
    return p.finish()

def sacada():
    p = upper(16); p.grain('concreto/con_cinza_claro', 1, .25)
    for i, j, x, y in cells():
        wide = p.rect(x + .3, y + .12, x + BAY - .3, y + 2.78)
        p.put(wide, 'b9b2a4', z=-.75, tint=.45)
        a, b = x + .55, x + 2.5
        m = p.rect(a, y + .12, b, y + 2.4); pane(p, m, a, y + .12, b, y + 2.4, -.85)
        bars(p, a, y + .12, b, y + 2.4, 2, [], 'e6e6e0', .07, -.8)
        # Somebody's plants, or washing.
        if p.rng.random() < .6:
            for q in range(9): p.put(p.oval(x + 2.9 + p.rng.uniform(-.25, .25), y + .95 + p.rng.uniform(0, .6), .15), ['3f7a44', '5c9a4c', '2f6a48'][q % 3], z=-.35)
        else:
            for q in range(4): p.put(p.rect(x + 1.0 + q * .5, y + 1.45, x + 1.36 + q * .5, y + 2.05), ['e8e4da', 'd2574a', '4c86b0', 'e6b54a'][(q + i + j) % 4], z=-.4)
        p.put(p.rect(x + .1, y - .1, x + BAY - .1, y + .14), WHITE, z=.12, tint=.3)
        if (i + j) % 2: p.put(p.rect(x + .3, y + .14, x + BAY - .3, y + 1.12), 'a9c4c6', z=.08, rough=.2, glass=.6)
        else: rail(p, x + .3, x + BAY - .3, y + .14, .98, 'e9e7df', .08, .14)
        p.put(p.rect(x + .28, y + 1.08, x + BAY - .28, y + 1.16), 'dcdcd6', z=.12)
    return p.finish()

def brise():
    p = upper(17); p.grain('concreto/con_aparente_liso', 1, .25)
    p.put(np.ones((N, N), np.float32), by=-.5)
    for i, j, x, y in cells():
        for k in range(2):
            a = x + k * BAY / 2
            m = p.rect(a, y, a + BAY / 2, y + STOREY); pane(p, m, a, y, a + BAY / 2, y + STOREY, -.6)
            p.put(p.rect(a - .04, y, a + .04, y + STOREY), 'cfd0c8', z=-.52)
        p.put(p.rect(x, y + .0, x + BAY, y + .72), 'c4c3b8', z=-.5, tint=.4)
    for k in range(6):
        y = k * 6.2 / 6
        m = p.rect(0, y - .02, 7.2, y + .36); p.put(m, 'efece2', z=.02, tint=.75)
        p.grain('concreto/con_aparente_liso', 2, .3, m)
        p.put(p.rect(0, y + .30, 7.2, y + .37), 'fbf8ee', z=.06, tint=.75)
    return p.finish(relief=.8)

def grelha():
    p = upper(18); p.grain('concreto/con_cinza_claro', 1, .3)
    for i, j, x, y in cells():
        for k in range(2):
            a = x + .11 + k * BAY / 2; b = a + BAY / 2 - .22
            p.put(p.rect(a, y + .16, b, y + 2.94), 'b9b6ab', z=-.42, tint=.4)
            m = p.rect(a + .02, y + .95, b - .02, y + 2.9); pane(p, m, a, y + .95, b, y + 2.9, -.5)
            p.put(p.rect(a, y + .16, b, y + .9), 'd8d5ca', z=-.46, tint=.85)
            bars(p, a + .02, y + .95, b - .02, y + 2.9, 1, [y + 1.45], 'dddfda', .05, -.46)
            if p.rng.random() < .22: cooler(p, (a + b) / 2, y + .3)
    return p.finish()

def curtain(seed, tint, frame, deep):
    p = upper(seed)
    p.put(np.ones((N, N), np.float32), frame, z=0, tint=.25, rough=.4)
    for i, j, x, y in cells():
        for k in range(2):
            a = x + k * BAY / 2 + .035; b = a + BAY / 2 - .07
            m = p.rect(a, y + .86, b, y + 3.04); pane(p, m, a, y + .86, b, y + 3.04, -deep, p.rng.random() < .3)
            p.c = p.c * (1 - m[..., None]) + p.c * rgb(tint) * 1.5 * m[..., None]
            q = p.rect(a, y + .05, b, y + .82); p.put(q, rgb(tint) * .62 + .08, z=-deep, tint=.3, rough=.22, glass=.75)
            p.put(p.rect(a, y + 2.2, b, y + 2.24), frame, z=-.02, tint=.25)
    return p

def vidro():
    return curtain(19, 'a9d4e6', 'c3ccd0', .07).finish(.03)

def granito():
    p = curtain(20, '9fb0b4', '4c5356', .1)
    for j in range(2):
        m = p.rect(0, j * STOREY, 7.2, j * STOREY + 1.12); p.put(m, 'dcd6cc', z=.1, tint=.9, rough=.42)
        p.grain('fachadas_antigas/ant_granito_se_altino', 2, .5, m)
        for k in range(5): p.put(p.rect(k * 1.8 - .012, j * STOREY, k * 1.8 + .012, j * STOREY + 1.12), by=-.03)
        p.put(p.rect(0, j * STOREY + .54, 7.2, j * STOREY + .56), by=-.03)
    return p.finish(.05)

def cobogo():
    p = upper(21); p.grain('fachadas_antigas/ant_reboco_bege', 1, .3)
    for i, j, x, y in cells():
        a, b = x + .3, x + 1.62
        p.put(p.rect(a, y + .35, b, y + 2.75), '6d685e', z=-.3, tint=.3)
        for u in range(6):
            for v in range(11):
                cx, cy = a + (u + .5) * .22, y + .35 + (v + .5) * .218
                ring = np.clip(p.rect(cx - .11, cy - .109, cx + .11, cy + .109) - p.oval(cx, cy, .078), 0, 1)
                p.put(ring, 'efe4cc', z=.0, tint=.6)
        c, d = x + 2.15, x + 3.2
        p.put(p.rect(c - .07, y + 1.2, d + .07, y + 2.4), WHITE, z=.04, tint=.2)
        m = p.rect(c, y + 1.26, d, y + 2.34); pane(p, m, c, y + 1.26, d, y + 2.34, -.1)
        bars(p, c, y + 1.26, d, y + 2.34, 1, [y + 1.26 + k * .27 for k in range(1, 4)], 'd4d6d0', .05, -.05)
        if (i + j) % 2: cooler(p, x + 2.7, y + .5)
    return p.finish()

def empena():
    """The blind side of a tower: paint, rain and hardly a window."""
    p = upper(22); p.grain('fachadas_antigas/ant_reboco_bege', 1, .55)
    stain = np.clip(noise(12, 3) * 1.4 - .55, 0, 1) * (.6 + .4 * noise(40, 4))
    p.c = p.c * (1 - .17 * stain)[..., None]
    for j in range(2): p.put(p.rect(0, j * STOREY - .02, 7.2, j * STOREY + .02), by=-.02)
    for x, y in ((2.9, 1.7),):
        m = p.rect(x, y, x + .62, y + .7); p.put(p.rect(x - .06, y - .06, x + .68, y + .76), 'ddd9cd', z=.03, tint=.4)
        pane(p, m, x, y, x + .62, y + .7, -.08, False); bars(p, x, y, x + .62, y + .7, 1, [y + .24, y + .47], 'c9ccc6', .04, -.04)
        p.c = p.c * (1 - .12 * p.rect(x + .05, y - 1.3, x + .55, y - .06))[..., None]
    return p.finish(.12)

# --- ground floors ----------------------------------------------------------
def ground(seed): return Piece(SHOP * 2, GROUND * 2, seed)
def fronts():
    for j in range(2):
        for i in range(2):
            yield j * 2 + i, i * SHOP, j * GROUND

def goods(p, x0, x1, y, h, colours, size=.3, z=-.32):
    x = x0
    while x < x1 - .08:
        w = size * p.rng.uniform(.6, 1.15); t = h * p.rng.uniform(.55, 1)
        p.put(p.rect(x, y, min(x + w, x1) - .02, y + t, .02), colours[p.rng.integers(len(colours))], z=z, rough=.6)
        x += w + .02

def shopfront(p, x, y, name, board, letters, kind, colours, jamb='d9d2c2'):
    """One shop: jambs, the shutter's box, a board, and the shop itself, open."""
    a, b = x + .26, x + SHOP - .26
    p.put(p.rect(x, y, x + SHOP, y + GROUND), jamb, z=.02, tint=.75); p.grain('fachadas_antigas/ant_reboco_bege', 1, .3, p.rect(x, y, x + SHOP, y + GROUND))
    p.put(p.rect(a, y, b, y + 2.86), '3a332c', z=-.7, rough=.8)
    inside = p.rect(a, y, b, y + 2.86)
    light = np.clip(1.25 - np.abs(p.y - y - 2.3) * .42, .35, 1.2)
    warm = rgb('f1c98d') if kind != 'cool' else rgb('d9ecf0')
    p.c = p.c * (1 - inside[..., None]) + (warm * .62 * light[..., None]) * inside[..., None]
    p.put(p.rect(a, y, b, y + .1), '8b8478', z=-.55)
    if kind in ('shelves', 'cool'):
        for k in range(4):
            yy = y + .32 + k * .56
            p.put(p.rect(a + .1, yy - .05, b - 1.45, yy), 'cdb48c' if kind == 'shelves' else 'dfe6e6', z=-.45)
            goods(p, a + .14, b - 1.5, yy, .44, colours)
    elif kind == 'counter':
        for k in range(2):
            p.put(p.rect(a + .1, y + 1.55 + k * .52, b - .1, y + 1.6 + k * .52), 'b98f5c', z=-.6)
            goods(p, a + .15, b - .15, y + 1.6 + k * .52, .38, colours, .2, -.58)
        p.put(p.rect(a + .1, y + .1, b - 1.4, y + 1.12), board, z=-.3, rough=.4)
        for q in range(0, 14): p.put(p.rect(a + .1 + q * .22, y + .2, a + .2 + q * .22, y + 1.0), WHITE, z=-.29, rough=.4) if a + .2 + q * .22 < b - 1.4 else None
        p.put(p.rect(a + .05, y + 1.12, b - 1.35, y + 1.2), 'e8e2d4', z=-.2, rough=.3)
        for q in range(4): p.put(p.oval(a + .4 + q * .72, y + .72, .16, .06), 'c5432f', z=-.1); p.put(p.rect(a + .37 + q * .72, y + .1, a + .43 + q * .72, y + .7), 'b8bcbc', z=-.12, rough=.3)
    elif kind == 'clothes':
        for row in range(2):
            yy = y + 2.5 - row * 1.12
            p.put(p.rect(a + .1, yy, b - .1, yy + .04), 'c9ccca', z=-.3, rough=.3)
            q = a + .16
            while q < b - .3:
                c = colours[p.rng.integers(len(colours))]; w = p.rng.uniform(.3, .42)
                if q + w > b - .1: break
                p.put(p.rect(q, yy - .82, q + w, yy - .06, .05), c, z=-.26)
                p.put(p.rect(q - .05, yy - .36, q + w + .05, yy - .08, .06), c, z=-.27)
                q += w + .1
    elif kind == 'glass':
        m = p.rect(a + .05, y + .5, b - 1.35, y + 2.7); pane(p, m, a, y + .5, b - 1.35, y + 2.7, -.12, False)
        goods(p, a + .25, b - 1.5, y + .55, .8, colours, .42, -.1)
        p.put(p.rect(a, y + .1, b - 1.3, y + .5), board, z=0, rough=.4)
        bars(p, a, y + .5, b - 1.3, y + 2.76, 2, [], 'e2e2dc', .06, -.04)
    # The box of the steel shutter, and the board over it.
    p.put(p.rect(a - .04, y + 2.78, b + .04, y + 3.02), 'a9aaa4', z=.06, rough=.45)
    p.put(p.rect(x + .14, y + 3.06, x + SHOP - .14, y + 3.86, .04), board, z=.16, rough=.45)
    p.put(np.clip(p.rect(x + .14, y + 3.06, x + SHOP - .14, y + 3.86, .04) - p.rect(x + .2, y + 3.12, x + SHOP - .2, y + 3.8, .03), 0, 1), letters, z=.18, rough=.4)
    p.text(name, x + SHOP / 2, y + 3.46, min(4.1, .33 * len(name) + .3), .38, letters, .02)
    for s in (x + .04, x + SHOP - .22): p.put(p.rect(s, y, s + .18, y + .42), '9a9488', z=.05, tint=.3)

def shops(seed, list_):
    p = ground(seed)
    for (n, x, y), args in zip(fronts(), list_): shopfront(p, x, y, *args)
    return p.finish(.07)

FRUIT = ['e2572f', 'f0a92e', '6b9b3a', 'c93a34', 'f3d04c', '7c4a2a']
MIX = ['d8493f', '2f7fb5', 'f0b93a', '3e9a63', 'e8e2d2', '7c4e9a', 'ef7f3c']
PALE = ['eef2f2', '8ec7d6', 'f3f1e6', '5fa7c0', 'f2c7c0', 'c9e2d2']
def lojas_a():
    return shops(31, [('PADARIA AURORA', 'b5442c', 'fff1cf', 'counter', ['d39a52', 'b87434', 'e8c07a', '8e5228']),
                      ('MODAS IRACEMA', '7b2d52', 'ffe9dc', 'clothes', MIX),
                      ('DROGARIA BEM-TE-VI', 'f4f3ea', '2c8a5a', 'cool', PALE),
                      ('LANCHES DO ZECA', 'e2a322', '7a1f18', 'counter', FRUIT)])
def lojas_b():
    return shops(32, [('PAPELARIA ARCO-ÍRIS', '235f8f', 'fff6df', 'shelves', MIX),
                      ('ÓTICA MIRANTE', '1f3440', 'e9efe9', 'glass', PALE),
                      ('CAFÉ CORETO', '3f2a20', 'f0d9a8', 'glass', ['7a4a2a', 'd9b37a', 'efe4cc', 'a8452f']),
                      ('CALÇADOS VALSA', 'c2502e', 'fff3dc', 'shelves', ['3a2a22', '8a4b2c', 'd8b27a', 'c93a34', '2d3b4a'])])
def lojas_c():
    return shops(33, [('BAZAR PIÃO', 'e8c22c', 'a02222', 'clothes', MIX),
                      ('ARMARINHO DALVA', 'c94f7c', 'fff5ea', 'shelves', MIX),
                      ('TECIDOS JAÇANÃ', '2b6b58', 'fbe9b8', 'clothes', ['d8493f', '2f7fb5', 'f0b93a', '3e9a63', 'c86aa0', 'efe7d6']),
                      ('FESTAS & CIA', '6a3fa0', 'ffe36a', 'shelves', MIX)])

def steel(p, x0, y0, x1, y1, colour):
    m = p.rect(x0, y0, x1, y1); p.put(m, colour, z=-.1, rough=.45)
    wave = np.sin(p.y * 2 * np.pi / .11)
    p.z = p.z + m * wave * .014; p.c = p.c * (1 + m * wave * .07)[..., None]
    p.put(p.rect(x0, y0, x1, y0 + .1), '6f716c', z=-.06)

def fechadas():
    p = ground(34)
    for n, x, y in fronts():
        p.put(p.rect(x, y, x + SHOP, y + GROUND), 'd9d2c2', z=.02, tint=.85); p.grain('fachadas_antigas/ant_reboco_bege', 1, .35, p.rect(x, y, x + SHOP, y + GROUND))
        steel(p, x + .3, y, x + SHOP - .3, y + 2.95, ['b7bab4', '5f7f86', 'a9b0ae', '8c5548'][n])
        p.put(p.rect(x + .22, y + 2.92, x + SHOP - .22, y + 3.16), '9b9d97', z=.08, rough=.45)
        door = p.rect(x + .3, y, x + SHOP - .3, y + 2.9)
        if n in (0, 3):  # painted over: round letters that say nothing, or a sun
            r = np.random.default_rng(90 + n)
            tones = [['f2c230', 'e2572f', '2b7fae', 'f6efe0'], ['3aa28c', 'f07fa0', '3b3a78', 'fbe7a0']][n == 3]
            for q in range(5):
                cx, cy = x + .85 + q * .78, y + 1.45 + r.uniform(-.2, .2)
                k = p.oval(cx, cy, .52, .74) * door; p.put(k, '20242c', rough=.5)
                k = p.oval(cx, cy, .44, .66) * door; p.put(k, tones[q % 3], rough=.5)
                k = p.oval(cx + r.uniform(-.1, .1), cy + r.uniform(-.2, .2), .15, .22) * door; p.put(k, '20242c' if q % 2 else tones[3], rough=.5)
            for q in range(3): p.put(p.line((x + .5, y + .42 + q * .16), (x + 4.3, y + .62 + q * .12), .035) * door, tones[3], rough=.5)
        for s in (x + .1, x + SHOP - .2): p.put(p.rect(s, y, s + .1, y + GROUND), by=.03)
        p.put(p.rect(x + .5, y + 3.3, x + SHOP - .5, y + 3.85, .03), 'e6dfcd', z=.08, tint=.4)
    return p.finish(.12)

def terreo_antigo():
    p = ground(35)
    p.put(np.ones((N, N), np.float32), 'd8cfbd', tint=.7); p.grain('fachadas_antigas/ant_granito_se_altino', 2, .3)
    for n, x, y in fronts():
        for k in range(7):
            p.put(p.rect(x, y + k * .6 - .03, x + SHOP, y + k * .6 + .03), by=-.05)
            for q in range(4): p.put(p.rect(x + (q + .5 * (k % 2)) * 1.2 - .025, y + k * .6, x + (q + .5 * (k % 2)) * 1.2 + .025, y + k * .6 + .6), by=-.05)
        a, b = x + 1.0, x + SHOP - 1.0
        p.put(p.arch(a - .28, y, b + .28, y + 3.72), CREAM, z=.1, tint=.35)
        m = p.arch(a, y, b, y + 3.44); p.put(m, '2a2320', z=-.3)
        if n in (0, 3):
            for s in (a, (a + b) / 2):
                q = p.rect(s + .03, y, s + (b - a) / 2 - .03, y + 2.1); p.put(q, WOOD if n else GREEN, z=-.18, rough=.55)
                for u in range(3): p.put(p.rect(s + .18, y + .18 + u * .64, s + (b - a) / 2 - .18, y + .68 + u * .64), by=.03)
            top = m * p.rect(a, y + 2.16, b, y + 3.5); pane(p, top, a, y + 2.16, b, y + 3.44, -.25, False)
            for u in range(1, 6): t = np.pi * u / 6; p.put(p.line(((a + b) / 2, y + 2.1), ((a + b) / 2 + np.cos(t) * 1.4, y + 2.1 + np.sin(t) * 1.34), .03) * m, CREAM, z=-.2)
        else:
            pane(p, m, a, y, b, y + 3.44, -.25, False)
            q = m * p.rect(a, y, b, y + .6); p.put(q, DARKWOOD, z=-.16)
            bars(p, a, y + .6, b, y + 2.1, 3, [y + 1.4], DARKWOOD, .07, -.18)
        p.put(p.poly([(x + 2.2, y + 3.3), (x + 2.6, y + 3.3), (x + 2.72, y + 3.86), (x + 2.08, y + 3.86)]), CREAM, z=.2, tint=.3)
        p.put(p.rect(x, y + 3.92, x + SHOP, y + 4.2), CREAM, z=.18, tint=.4)
    return p.finish()

def terreo_novo():
    p = ground(36)
    for n, x, y in fronts():
        whole = p.rect(x, y, x + SHOP, y + GROUND)
        p.put(whole, 'd6d2c8', z=0, tint=.6, rough=.35); p.grain('fachadas_antigas/ant_marmore_claro_moldura', 1, .5, whole)
        for q in (1.6, 3.2): p.put(p.rect(x + q - .012, y, x + q + .012, y + GROUND), by=-.02)
        if n in (0, 1):      # the lobby of an office tower
            m = p.rect(x + .3, y + .05, x + SHOP - .3, y + 3.3); pane(p, m, x + .3, y, x + SHOP - .3, y + 3.3, -.35, False)
            for q in range(3): p.put(m * p.oval(x + 1.2 + q * 1.2, y + 2.85, .16, .07), 'ffe9b8', glass=.2)
            bars(p, x + .3, y + .05, x + SHOP - .3, y + 3.3, 4, [y + 2.4], '3d4446', .07, -.28)
            p.put(p.rect(x + .1, y + 3.4, x + SHOP - .1, y + 3.62), '4c5356', z=.3, rough=.3)
        elif n == 2:         # a residential gate, and the porter's window
            p.put(p.rect(x + .3, y, x + 2.9, y + 2.8), '6d665a', z=-.5)
            p.put(p.rect(x + .5, y, x + 2.7, y + 2.5), rgb('e2b878') * .6, z=-.6)
            rail(p, x + .3, x + 2.9, y, 2.75, '2f3b3a', -.05, .16)
            m = p.rect(x + 3.3, y + 1.0, x + 4.4, y + 2.1); pane(p, m, x + 3.3, y + 1.0, x + 4.4, y + 2.1, -.1); bars(p, x + 3.3, y + 1.0, x + 4.4, y + 2.1, 2, [], WHITE)
            p.text('EDIFÍCIO JACARANDÁ', x + 2.4, y + 3.35, 3.6, .3, '3a4446', .03)
        else:                # a garage
            m = p.rect(x + .35, y, x + SHOP - .35, y + 2.9); p.put(m, 'c5c8c2', z=-.15, rough=.45)
            for q in range(5): p.put(p.rect(x + .45, y + .08 + q * .56, x + SHOP - .45, y + .54 + q * .56, .02), by=.04)
            p.put(p.rect(x + .3, y + 3.05, x + SHOP - .3, y + 3.5), 'd8a92c', z=.08); p.text('GARAGEM', x + 2.4, y + 3.27, 2.0, .26, '23282a', .02)
    return p.finish(.06)

# --- roofs, plain surfaces, pictures ----------------------------------------
def laje():
    p = Piece(8, 8, 41); p.put(np.ones((N, N), np.float32), 'b7b2a8', tint=.35, rough=.9); p.grain('concreto/con_cinza_medio', 2, .5)
    stain = np.clip(noise(7, 8) * 1.6 - .7, 0, 1); p.c = p.c * (1 - .28 * stain)[..., None]
    for q in range(4):
        p.put(p.rect(q * 2 - .03, 0, q * 2 + .03, 8), '8a867e', by=.01, tint=.2)
    p.put(p.rect(0, -.03, 8, .03), '8a867e', tint=.2)
    return p.finish(.12)

def telha():
    p = Piece(4, 4, 42); p.put(np.ones((N, N), np.float32), 'e4dcd2', tint=1, rough=.8)
    wave = np.abs(np.sin(p.x * np.pi / .25)); step = (p.y / .4) % 1
    p.z = wave * .07 - step * .05
    tone = noise(16, 12); p.c = p.c * (.86 + .26 * tone)[..., None]
    return p.finish(.18)

def liso():
    p = Piece(4, 4, 43); p.grain('fachadas_antigas/ant_reboco_bege', 1, .35)
    return p.finish(.06)

def vidro_liso():
    p = Piece(4, 4, 44)
    m = np.ones((N, N), np.float32); p.put(m, 'e8eef0', tint=1, rough=.12, glass=1)
    for at, w in ((.6, .5), (1.4, .16), (3.0, .3)):
        s = ((p.x - p.y) - at) % 4
        k = np.clip(1 - np.abs(s - w) / w, 0, 1) ** .35 * (np.abs(s - w) < w); p.c = p.c * (1 + .16 * k)[..., None]
    p.c = np.clip(p.c * .86, 0, 1)
    return p.finish(.0)

def pedra():
    p = Piece(4, 4, 45); p.put(np.ones((N, N), np.float32), 'e6e2d8', tint=1); p.grain('fachadas_antigas/ant_granito_se_altino', 1, .4)
    for k in range(8):
        p.put(p.rect(0, k * .5 - .014, 4, k * .5 + .014), by=-.03)
        for q in range(4):
            x = q + .5 * (k % 2); p.put(p.rect(x - .012, k * .5, x + .012, k * .5 + .5), by=-.03)
            tone = 1 + p.rng.uniform(-.09, .07); p.c = p.c * (1 + (tone - 1) * p.rect(x, k * .5, x + 1, k * .5 + .5))[..., None]
    return p.finish(.08)

def tijolinho():
    p = Piece(4, 4, 46); p.put(np.ones((N, N), np.float32), 'dedad2', tint=1); p.grain('tijolos/tij_vermelho_mercadao', 3, .75, relief=.010)
    return p.finish(.06)

def leaf(p, x, y, long_, wide, angle, colour, vein):
    a = np.radians(angle); u = np.array([np.cos(a), np.sin(a)]); v = np.array([-u[1], u[0]])
    left = [(k / 10, np.sin(np.pi * (k / 10) ** .8) * wide) for k in range(11)]
    pts = [tuple(np.array([x, y]) + u * t * long_ + v * w) for t, w in left] + [tuple(np.array([x, y]) + u * t * long_ - v * w) for t, w in left[::-1][1:-1]]
    p.put(p.poly(pts), colour, rough=.7)
    end = np.array([x, y]) + u * long_ * .93
    p.put(p.line((x, y), tuple(end), .05), vein, rough=.7)
    for k in range(2, 9):
        q = np.array([x, y]) + u * long_ * k / 10
        for s in (1, -1): p.put(p.line(tuple(q), tuple(q + (u * .55 + v * s) * wide * .55 * np.sin(np.pi * k / 10)), .028), vein, rough=.7)

def mural_a():
    """An own drawing: a bird of the Atlantic forest over leaves and a low sun."""
    p = Piece(14, 14, 47); p.wraps = False; p.put(np.ones((N, N), np.float32), '1f5a66', rough=.8)
    p.put(p.oval(9.6, 9.4, 4.0), 'f0a43a'); p.put(p.oval(9.6, 9.4, 3.3), 'f7c65a'); p.put(p.oval(9.6, 9.4, 2.5), 'fbdc8c')
    for k in range(7): p.put(p.rect(0, 4.4 + k * .5, 14, 4.52 + k * .5) * p.oval(9.6, 9.4, 4.0), '1f5a66')
    for x, y, l, w, a, c, v in ((1, 0, 7, 1.2, 62, '2f8a5b', 'a9d98a'), (13, 0, 7.5, 1.3, 118, '3f9f5f', 'c4e68f'), (4, -.3, 6, 1.1, 85, '17706a', '6fc0a0'), (10, -.4, 6, 1.1, 98, '1d7d58', '8fd08a'), (7, -.5, 5, 1.0, 100, '62b257', 'd8ee9b'), (.2, 6, 5, .8, 20, '2a7d62', '8fd0a0'), (13.9, 5, 4.6, .8, 150, '2a7d62', '8fd0a0')): leaf(p, x, y, l, w, a, c, v)
    # The bird.
    p.put(p.poly([(3.0, 4.0), (4.4, 6.6), (5.4, 7.4), (4.6, 4.8)]), '4b3326')
    p.put(p.oval(5.6, 7.6, 1.9, 1.5), '6b4a35'); p.put(p.oval(6.2, 7.1, 1.45, 1.2), 'e2672c'); p.put(p.oval(6.6, 6.7, .9, .7), 'f08a3c')
    p.put(p.oval(7.2, 9.2, 1.05), '6b4a35'); p.put(p.poly([(8.05, 9.5), (9.3, 9.15), (8.05, 8.85)]), 'f2c14a')
    p.put(p.oval(7.5, 9.42, .26), 'f7efd9'); p.put(p.oval(7.55, 9.42, .15), '15191c'); p.put(p.oval(7.6, 9.5, .05), 'ffffff')
    p.put(p.oval(4.9, 7.8, 1.3, .75), '4b3326')
    for k in range(3): p.put(p.line((3.8 + k * .3, 7.5 + k * .22), (5.6 + k * .2, 7.7 + k * .2), .05), '8a6248')
    for q in (5.7, 6.4): p.put(p.line((q, 6.1), (q + .1, 5.2), .07), 'c98a3a')
    p.put(p.line((2.5, 5.0), (9.0, 5.3), .16), '3a2a22')
    return p.finish(.10, 0, 0)

def mural_b():
    """An own drawing: towers, viaducts and waves in flat colours."""
    p = Piece(14, 14, 48); p.wraps = False; p.put(np.ones((N, N), np.float32), 'f2dcb0', rough=.8)
    p.put(p.oval(4.2, 10.2, 2.5), 'e4573d')
    rng = np.random.default_rng(3); tones = ['27506b', '3a7a8c', 'e9a23b', 'd8573f', '1e3a4c', '6aa58f']
    x = 0.0; k = 0
    while x < 14:
        w = rng.uniform(1.0, 1.9); h = rng.uniform(3.6, 8.6); c = tones[k % 6]
        p.put(p.rect(x, 2.5, min(14, x + w), 2.5 + h), c)
        for u in range(int(w / .42)):
            for v in range(int(h / .6)):
                if rng.random() < .72: p.put(p.rect(x + .12 + u * .42, 2.8 + v * .6, x + .36 + u * .42, 3.15 + v * .6), ['f8ecc8', 'f2c25a'][rng.random() < .3])
        x += w; k += 1
    for q in range(3):
        for u in range(5): p.put(p.oval(u * 3.5 + q * 1.2, 1.9 - q * .75, 1.75, 1.35), ['1e3a4c', '2f7f8c', '7cc0b0'][q])
        for u in range(5): p.put(np.clip(p.oval(u * 3.5 + q * 1.2, 1.9 - q * .75, 1.45, 1.05) - p.oval(u * 3.5 + q * 1.2, 1.9 - q * .75, 1.3, .9), 0, 1), 'f2dcb0')
    p.put(p.rect(0, 5.0, 14, 5.35), 'f7f1e0')
    for u in range(4): p.put(np.clip(p.arch(u * 3.5 + .2, 2.4, u * 3.5 + 3.3, 5.0) - p.arch(u * 3.5 + .5, 2.4, u * 3.5 + 3.0, 4.7), 0, 1), 'f7f1e0')
    return p.finish(.10, 0, 0)

AWN = ['c8452f', 'e0a526', '2f6f8f', '3d7a4a', '7a4a86', 'd8703a', '2b8a86', 'b03a5a']
def toldos():
    """Eight awnings, each a strip of one metre by its eighth of the height."""
    p = Piece(8, 8, 49)
    for k, c in enumerate(AWN):
        p.put(p.rect(0, k, 8, k + 1), c, rough=.75)
        if k % 4 != 3:
            for q in range(8): p.put(p.rect(q, k, q + .5, k + 1), 'f6efdf', rough=.75)
        p.put(p.rect(0, k, 8, k + .16), rgb(c) * .72, rough=.75)
    return p.finish(.05)

SIGNS = [('HOTEL', '7a1f2c', 'ffe7b0'), ('SUCOS', '3d8a3f', 'fff3c8'), ('CHAVEIRO', 'e2b22c', '23282a'), ('ÓTICA', '1f3f6a', 'f3f6f6'),
         ('SEBO', '5a3424', 'f3ddb0'), ('RESTAURANTE', 'b0392a', 'fff2d8'), ('FARMÁCIA', 'f3f4ee', '2c8a5a'), ('CÓPIAS', '2f6f9f', 'ffffff'),
         ('TATUAGEM', '20242a', 'f2c23a'), ('BARBEARIA', 'f0ece0', 'a02a2a'), ('BIJUTERIAS', 'a03a7a', 'ffeaf2'), ('DENTISTA', 'e9f3f6', '2a6f9a'),
         ('CORTINAS', '6a4a8a', 'ffeeda'), ('LAVANDERIA', '2b8a96', 'f6fbfb'), ('CONSERTOS', 'd8703a', '2a1c14'), ('GRÁFICA', '2d2f3a', '8fe0d0')]
def placas():
    """Sixteen boards, two by eight."""
    p = Piece(8, 8, 50)
    for k, (word, back, ink) in enumerate(SIGNS):
        x, y = (k % 2) * 4, k // 2
        p.put(p.rect(x, y, x + 4, y + 1), back, rough=.4)
        p.put(np.clip(p.rect(x + .06, y + .06, x + 3.94, y + .94) - p.rect(x + .12, y + .12, x + 3.88, y + .88), 0, 1), ink, rough=.4)
        p.text(word, x + 2, y + .5, min(3.5, .42 * len(word)), .5, ink)
    return p.finish(.03, 0, 0)

# --- four more upper storeys --------------------------------------------------
def azulejo():
    """A house of the coffee years: tiles from top to bottom, stone around the windows."""
    p = upper(23); p.put(np.ones((N, N), np.float32), 'eef2f2', tint=.35, rough=.3)
    s = .3
    for u in range(24):
        for v in range(int(round(6.2 / s)) + 1):
            x, y = (u + .5) * s, (v + .5) * 6.2 / 21
            if v > 20: continue
            p.put(p.oval(x, y, .105), '3f6fa8', rough=.3); p.put(p.oval(x, y, .06), 'f2efe2', rough=.3)
            p.put(p.oval(x + s / 2, y + 6.2 / 42, .05), 'd9a53c', rough=.3)
    for u in range(25): p.put(p.rect(u * s - .006, 0, u * s + .006, 6.2), by=-.01)
    for i, j, x, y in cells():
        a, b = x + 1.1, x + 2.5
        p.put(p.rect(a - .22, y + .3, b + .22, y + 2.75), WHITE, z=.09, tint=.1)
        m = p.arch(a, y + .42, b, y + 2.6, .35); p.put(m, WHITE, z=-.1); pane(p, m, a, y + .42, b, y + 2.6)
        bars(p, a, y + .42, b, y + 2.2, 2, [y + 1.1, y + 1.7], '7a2f2a', .06)
        p.put(p.rect(a - .32, y + 2.75, b + .32, y + 2.88), WHITE, z=.18, tint=.1); p.put(p.rect(a - .3, y + .2, b + .3, y + .32), WHITE, z=.16, tint=.1)
        rail(p, a, b, y + .42, .7, IRON, .1, .12, True)
    for j in range(2): p.put(p.rect(0, j * STOREY - .08, 7.2, j * STOREY + .08), WHITE, z=.12, tint=.2)
    return p.finish(.06)

def galpao():
    """A warehouse by the railway: brick piers and wide steel windows."""
    p = upper(24); p.put(np.ones((N, N), np.float32), 'dcd7cd', tint=1); p.grain('tijolos/tij_vermelho_mercadao', 5, .7, relief=.010)
    for i, j, x, y in cells():
        a, b = x + .42, x + BAY - .42
        p.put(p.arch(a - .12, y + .5, b + .12, y + 2.8, .5), CREAM, z=.05, tint=.3)
        m = p.arch(a, y + .58, b, y + 2.68, .42); pane(p, m, a, y + .58, b, y + 2.68, -.18, False)
        for k in range(1, 6): p.put(p.rect(a + (b - a) * k / 6 - .02, y + .58, a + (b - a) * k / 6 + .02, y + 2.68) * m, IRON, z=-.12)
        for k in range(1, 5): p.put(p.rect(a, y + .58 + k * .44 - .02, b, y + .58 + k * .44 + .02) * m, IRON, z=-.12)
        for q in range(3): p.put(p.rect(a + (b - a) * p.rng.integers(6) / 6 + .02, y + .6 + p.rng.integers(3) * .44, a + (b - a) / 6 + (b - a) * p.rng.integers(6) / 6, y + 1.0) * m, 'b9c9c4', glass=.4, rough=.4)
        p.put(p.rect(x - .2, y, x + .2, y + STOREY), 'd2ccc0', z=.14, tint=1); p.grain('tijolos/tij_vermelho_mercadao', 5, .5, p.rect(x - .2, y, x + .2, y + STOREY))
        p.put(p.rect(a - .1, y + .42, b + .1, y + .54), CREAM, z=.12, tint=.2)
    for j in range(2): p.put(p.rect(0, j * STOREY - .1, 7.2, j * STOREY + .1), CREAM, z=.1, tint=.4)
    return p.finish(.12)

def painel():
    """The sixties: a frame of concrete, and panels in the colour of the house."""
    p = upper(25); p.put(np.ones((N, N), np.float32), 'eeebe2', tint=.12); p.grain('concreto/con_cinza_claro', 1, .25)
    for i, j, x, y in cells():
        a, b = x + .14, x + BAY - .14
        p.put(p.rect(a, y + .14, b, y + 1.08), 'ffffff', z=-.1, tint=1, rough=.45)
        for k in range(3): p.put(p.rect(a + k * (b - a) / 3 - .012, y + .14, a + k * (b - a) / 3 + .012, y + 1.08), by=-.03)
        m = p.rect(a, y + 1.12, b, y + 2.92); pane(p, m, a, y + 1.12, b, y + 2.92, -.2)
        bars(p, a, y + 1.12, b, y + 2.92, 3, [y + 2.4], 'd9dcd8', .06, -.14)
        if (i * 2 + j) % 3 == 0:
            q = p.rect(a + (b - a) / 3, y + 1.12, b, y + 2.38); p.put(q, 'ffffff', z=-.12, tint=.8, rough=.5); p.z = p.z - q * .025 * ((p.y * 10) % 1)
        if p.rng.random() < .3: cooler(p, x + 1.1, y + .3)
    return p.finish(.06)

def ecletico():
    """Pilasters, garlands and round windows: a small palace."""
    p = upper(26); p.grain('fachadas_antigas/ant_reboco_bege', 1, .3)
    for i, j, x, y in cells():
        for s in (x, ):
            p.put(p.rect(s - .26, y, s + .26, y + STOREY), WHITE, z=.12, tint=.25)
            for k in (-.13, 0, .13): p.put(p.rect(s + k - .025, y + .3, s + k + .025, y + 2.6), by=-.04)
            p.put(p.rect(s - .36, y + 2.66, s + .36, y + 2.92), WHITE, z=.2, tint=.2); p.put(p.oval(s - .24, y + 2.72, .1), WHITE, z=.24, tint=.2); p.put(p.oval(s + .24, y + 2.72, .1), WHITE, z=.24, tint=.2)
        a, b = x + 1.05, x + 2.55
        if j:
            p.put(p.arch(a - .16, y + .5, b + .16, y + 2.62), WHITE, z=.1, tint=.15)
            m = p.arch(a, y + .6, b, y + 2.46); pane(p, m, a, y + .6, b, y + 2.46)
            bars(p, a, y + .6, b, y + 1.7, 2, [], WHITE, .06); p.put(p.rect(x + 1.77, y + .6, x + 1.83, y + 2.46) * m, WHITE, z=-.06)
        else:
            p.put(p.rect(a - .16, y + .34, b + .16, y + 2.4), WHITE, z=.1, tint=.15)
            m = p.rect(a, y + .44, b, y + 2.28); pane(p, m, a, y + .44, b, y + 2.28); bars(p, a, y + .44, b, y + 2.28, 2, [y + 1.7], WHITE, .06)
            p.put(p.poly([(a - .3, y + 2.42), (b + .3, y + 2.42), (x + 1.8, y + 2.84)]), WHITE, z=.18, tint=.15); p.put(p.oval(x + 1.8, y + 2.54, .1), CREAM, z=.24, tint=.4)
        for q in range(5): p.put(p.oval(a + .15 + q * .3, y + .26 - .05 * abs(q - 2) * -1, .085), WHITE, z=.13, tint=.35)
    for j in range(2): p.put(p.rect(0, j * STOREY - .1, 7.2, j * STOREY + .1), WHITE, z=.2, tint=.2)
    return p.finish()

# --- the ground of the squares ---------------------------------------------------
def stones(p, much=.55):
    p.grain('calcadas/cal_pedra_pequena_cinza', 4, much, relief=.01)

def mosaico_a():
    """Small stones, an own design: linked lozenges with a heart of red stone."""
    p = Piece(8, 8, 51); p.put(np.ones((N, N), np.float32), 'd9d2c1', tint=0, rough=.8)
    def lozenge(x, y, r):
        dx, dy = p._wrap(x, y); return p._edge((np.abs(dx) + np.abs(dy) - r) * .7071)
    for u in range(2):
        for v in range(2):
            for s in (0, 2):
                x, y = u * 4 + s, v * 4 + s
                p.put(lozenge(x, y, 1.72), '4b4a4a'); p.put(lozenge(x, y, 1.34), 'd9d2c1'); p.put(lozenge(x, y, .92), '4b4a4a'); p.put(lozenge(x, y, .5), 'a4513f')
                p.put(lozenge(x + 2, y, .34), 'a4513f')
    stones(p)
    return p.finish(.08, .5, .6)

def mosaico_b():
    """Steps going up and down, in black, cream and ochre."""
    p = Piece(8, 8, 52); p.put(np.ones((N, N), np.float32), 'd9d2c1', tint=0, rough=.8)
    tri = np.abs(((p.x / 2) % 1) - .5) * 2
    stair = np.floor(tri * 4) / 4 * 1.0
    phase = ((p.y - stair) / 2) % 1
    p.put(((phase < .30)).astype(np.float32), '4b4a4a'); p.put(((phase > .42) & (phase < .50)).astype(np.float32), 'b98a4a')
    stones(p)
    return p.finish(.08, .5, .6)

def placas_piso():
    """Large slabs with a band of dark stone."""
    p = Piece(8, 8, 53); p.put(np.ones((N, N), np.float32), 'cbc4b6', tint=0, rough=.75); p.grain('fachadas_antigas/ant_granito_se_altino', 2, .35)
    for u in range(8):
        for v in range(8):
            tone = 1 + p.rng.uniform(-.08, .06); p.c = p.c * (1 + (tone - 1) * p.rect(u, v, u + 1, v + 1))[..., None]
    for k in range(8):
        p.put(p.rect(k - .012, 0, k + .012, 8), by=-.02); p.put(p.rect(0, k - .012, 8, k + .012), by=-.02)
    for k in (0, 4):
        for m in (p.rect(k - .2, 0, k + .2, 8), p.rect(0, k - .2, 8, k + .2)): p.put(m, '6f665e')
    return p.finish(.10, .6, .7)

PIECES = [estuque, balcao, deco, tijolo, pastilha, sacada, brise, grelha, vidro, granito, cobogo, empena,
          lojas_a, lojas_b, lojas_c, fechadas, terreo_antigo, terreo_novo,
          laje, telha, liso, vidro_liso, pedra, tijolinho, mural_a, mural_b, toldos, placas,
          azulejo, galpao, painel, ecletico, mosaico_a, mosaico_b, placas_piso]
ACROSS = 7

if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    if args and args[0] == 'folha':
        # A sheet to look at: colour as in the game, with a colour of its own for each.
        list_ = [f for f in PIECES if f.__name__ in args[2:]] or PIECES
        cols = min(4, len(list_)); rows = -(-len(list_) // cols)
        sheet = np.ones((rows * SIDE, cols * SIDE, 4), np.float32)
        for k, f in enumerate(list_):
            one, two = f()
            house = rgb(['e8c79a', 'a9c4c0', 'e6d9bd', 'd98a6a'][k % 4])
            c = one[..., :3] * (1 + (house - 1) * one[..., 3:])
            n = two[..., :2] * 2 - 1
            lit = np.clip(.86 + n[..., 0] * -.35 + n[..., 1] * .45, .3, 1.5)
            r, q = rows - 1 - k // cols, k % cols
            sheet[r * SIDE:(r + 1) * SIDE, q * SIDE:(q + 1) * SIDE, :3] = np.clip(c * lit[..., None], 0, 1)
        save(args[1], sheet)
    else:
        rows = -(-len(PIECES) // ACROSS)
        cor = np.zeros((rows * SIDE, ACROSS * SIDE, 4), np.float32); rel = cor.copy()
        for k, f in enumerate(PIECES):
            one, two = f()
            r, q = rows - 1 - k // ACROSS, k % ACROSS
            for sheet, a in ((cor, one), (rel, two)): sheet[r * SIDE:(r + 1) * SIDE, q * SIDE:(q + 1) * SIDE] = a
        OUT.mkdir(parents=True, exist_ok=True)
        save(OUT / 'cor.png', cor); save(OUT / 'relevo.png', rel)
        print('PIECES', ' '.join(f.__name__ for f in PIECES))
