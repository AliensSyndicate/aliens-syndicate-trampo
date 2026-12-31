"""The people of the city. Each entry returns (figure, pieces, looks).

All of them are original characters: the reference picture only sets the style
(natural proportions, strong colours, printed cloth, painted shading)."""
import numpy as np
from shape import *
from figure import *
from wardrobe import *
from sculpt import Piece, assemble

# Half of the city is brown or black, as in the centre of Sao Paulo.
SKINS = ["f0c4a0", "845233", "dfa67d", "633d28", "c78a60", "6e4530", "d59b72", "a66d47"]
HAIRS = ["17120f", "2b1b12", "4a2d1b", "17120f", "6b4427", "201815", "8a5a2e", "17120f"]
GREYS = ["e9e6df", "cfcac2", "f4f1ec", "bdb8b0"]

def looks(count, hairs=HAIRS, skins=SKINS, shift=0, **regions):
    """Colour triples per region; lists cycle at their own pace."""
    out = []
    for i in range(count):
        skin, hair = skins[(i * 3 + shift) % len(skins)], hairs[(i + shift) % len(hairs)]
        if int(skin[:2], 16) < 0xb0 and hairs is not GREYS:
            hair = ("17120f", "201815")[i % 2]
        row = [(skin, hair, "f7f2ea"), (hair, hair, "d94a7a")]
        for name in ("top", "coat", "legs", "shoes", "extra", "gear"):
            options = regions.get(name, ["808080 ffffff 202020"])
            row.append(tuple(options[(i + (i // len(options))) % len(options)].split()))
        out.append(row)
    return out

# --- extra parts ------------------------------------------------------------
def afro(size=.60, seed=2):
    f = smooth(.08, ell((0, .22, -.09), (size * .92, size * .86, size * .88)), ell((0, .0, -.18), (size * .80, size * .62, size * .62)))
    f = carve(.05, f, ell((0, -.12, .48), (.31, .46, .42)), ell((0, -.62, .1), (.45, .30, .5)))
    return bumpy(f, .035, 3.6, seed)

def curls(line=.32, size=.055, seed=3, top=.05):
    base = smooth(.06, scalp(.045, line, drop=.70), ell((0, .40, .04), (.33 , .16 + top, .34)))
    return bumpy(base, size, 4.4, seed)

def bob(length=-.42):
    f = smooth(.06, scalp(.05, .33, drop=.55), ell((0, .10, -.10), (.41, .42, .44)))
    side = both(ell((0, -.08, -.10), (.43, .55, .44)), lambda p: length - p[:, 1])
    f = smooth(.05, f, side)
    return carve(.03, f, ell((0, -.14, .42), (.285, .47, .42)), ell((0, -.62, .02), (.30, .32, .34)))

def long(length=-1.05):
    f = smooth(.06, scalp(.045, .33, drop=.55), ell((0, .12, -.08), (.39, .41, .44)))
    fall = cone((0, -.05, -.24), (0, length, -.33), .34, .22)
    fall = lambda p, g=fall: np.maximum(g(p * np.array([.86, 1, 1.0], dtype=np.float32)), np.abs(p[:, 2] + .30) - .17)
    f = smooth(.08, f, fall, ell((0, -.05, -.15), (.40, .46, .36)))
    return carve(.03, f, ell((0, -.14, .42), (.285, .47, .44)), cone((0, -.40, -.02), (0, -1.2, -.02), .24, .26))

def tail(high=.18, length=-.55):
    knot = V(0, high, -.50)
    return smooth(.05, scalp(.03, .275, drop=.60), ell(knot, (.075, .075, .08)),
                  smooth(.05, cone(knot, knot + V(0, .03, -.13), .07, .10), cone(knot + V(0, .02, -.14), V(0, length, -.60), .11, .045)))

def bun(high=.34, size=.15):
    return smooth(.04, scalp(.035, .275, drop=.62), bumpy(ell((0, high, -.42), size), .012, 7, 5))

def pigtails():
    parts = [scalp(.04, .275, drop=.62)]
    for m in (1, -1):
        a = V(m * .39, .13, -.12)
        parts += [ell(a, .06), smooth(.04, cone(a, a + V(m * .12, -.02, 0), .06, .10), cone(a + V(m * .12, -.03, 0), a + V(m * .16, -.42, .02), .115, .04))]
    return smooth(.03, *parts)

def dreads(count=17):
    parts = [scalp(.06, .33, drop=.60)]
    rng = np.random.default_rng(4)
    for i in range(count):
        a = np.radians(75 + (i + .5) * 210 / count + 0)
        x, z = np.cos(a), -np.sin(a)
        x, z = np.sin(np.radians(-105 + 210 * (i + .5) / count)), -np.cos(np.radians(-105 + 210 * (i + .5) / count))
        top = V(x * .33, .18 + rng.uniform(-.05, .10), -.06 + z * .36)
        low = V(x * .43, -.62 + rng.uniform(-.14, .10), -.06 + z * .42)
        parts.append(cone(top, low, .062, .045))
    return smooth(.018, *parts)

def beret(fig, region=EXTRA):
    f = smooth(.05, ell((.05, .36, .00), (.43, .13, .45), turn(x=10, z=-9)), both(ell((0, .16, -.03), (.37, .36, .42)), above(.24, slope=-.10)))
    def ink(i, p, n):
        folds(i, p, 5, .12, 20)
    return Piece("beret", fig.scaled(f), region, ["head"], 190, .0045, ink, density=1.1)

def straw(fig, region=EXTRA):
    f = smooth(.03, both(ell((0, .22, -.02), (.37, .40, .42)), above(.19), below(.56)), disc((0, .21, 0), (0, 1, .06), .66, .025, .02))
    def ink(i, p, n):
        q = fig.local(p)
        i.shade *= 1 - .16 * (np.sin(np.hypot(q[:, 0], q[:, 2]) * 130) > .2) - .10 * (np.sin(q[:, 1] * 160) > .3)
        i.second = over(i.second, (q[:, 1] > .25) & (q[:, 1] < .34))
    return Piece("straw", fig.scaled(f), region, ["head"], 260, .0045, ink, density=1.0)

def beanie(fig, region=EXTRA):
    f = smooth(.03, both(ell((0, .17, -.04), (.375, .41, .45)), above(.20, slope=-.18)), both(ell((0, .17, -.04), (.40, .43, .475)), above(.18, slope=-.18), below(.33, slope=-.18)))
    def ink(i, p, n):
        q = fig.local(p)
        a = np.arctan2(q[:, 0], q[:, 2])
        i.shade *= 1 - .20 * (np.sin(a * 46) > .3)
        i.second = over(i.second, (np.abs(q[:, 1] + .18 * q[:, 2] - .255) < .025))
    return Piece("beanie", fig.scaled(f), region, ["head"], 220, .0045, ink, density=1.1)

def helmet(fig, region=EXTRA):
    shell = carve(.02, ell((0, .06, .0), (.47, .54, .58)), ell((0, .0, .52), (.36, .22, .36)))
    shell = both(shell, above(-.40))
    def ink(i, p, n):
        q = fig.local(p)
        i.second = over(i.second, (np.abs(q[:, 0]) < .09) & (q[:, 1] > .1))
        i.accent = over(i.accent, (np.abs(q[:, 1] + .22) < .03) & (q[:, 2] < .25))
    return Piece("helmet", fig.scaled(shell), region, ["head"], 300, .0045, ink, density=1.0)

def headphones(fig, on=True, region=GEAR):
    if on:
        f = union(both(ring((0, .10, -.03), (0, 0, 1), .405, .030, 1.4), above(.08)), *[disc((m * .385, -.01, -.04), (1, 0, 0), .115, .055, .03) for m in (1, -1)])
        return Piece("phones", fig.scaled(f), region, ["head"], 190, .0045, lambda i, p, n: setattr(i, "second", over(i.second, np.abs(p[:, 0]) > .41 * fig.hh)), density=.8)
    k = fig.k
    c = V(0, fig.shoulder_y + .070 * k, .005 * k)
    f = union(ring(c, (0, 1, .35), .092 * k, .011 * k, 1.5), *[disc(c + V(m * .062, -.022, .075) * k, (m * .4, .2, 1), .032 * k, .014 * k, .006) for m in (1, -1)])
    return Piece("phones", f, region, ["chest"], 190, .005, None, density=.8)

def tie(fig, clothes, region=EXTRA):
    k = fig.k
    path = drape([V(0, fig.shoulder_y + .038 * k, .10 * k), V(0, fig.at(.62), .14 * k), V(0, fig.at(.22), .14 * k)], clothes, .004)
    path[0] = path[1] + V(0, .035 * k, -.006 * k)
    wide = np.linspace(.011, .022, len(path)) * k
    f = union(box(path[0], V(.016, .016, .010) * k, .006 * k), *[cone(a, b, r) for a, b, r in zip(path, path[1:], wide)])
    f = both(f, above(fig.at(.20), side=.9))
    return Piece("tie", f, region, ["chest", "spine"], 90, .004, lambda i, p, n: stripes(i, p @ turn(z=35).T, .03 * k, .35), density=1.2)

def badge(fig, region=GEAR):
    k = fig.k
    fr = lambda u: fig.front(np.array([u]))[0] + .020 * k
    a = V(0, fig.at(.50), fr(.50))
    f = union(box(a, V(.030, .040, .004) * k, .003), *[cone(a + V(0, .04, 0) * k, (m * .070 * k, fig.shoulder_y + .055 * k, .02), .0045 * k) for m in (1, -1)])
    return Piece("badge", f, region, ["chest", "spine"], 60, .004, lambda i, p, n: setattr(i, "accent", over(i.accent, (np.abs(p[:, 0]) < .024 * k) & (np.abs(p[:, 1] - a[1]) < .034 * k))), density=1.2)

def belt(fig, waist=.17, off=.014, region=GEAR, buckle=True):
    k = fig.k
    f = both(fig.torso(off * k, low=waist - .1, high=waist + .1, bust=0), below(fig.at(waist) + .018 * k), above(fig.at(waist) - .018 * k))
    return Piece("belt", f, region, ["hips", "spine"], 80, .005, lambda i, p, n: setattr(i, "accent", over(i.accent, (np.abs(p[:, 0]) < .024 * k) & (p[:, 2] > 0) & buckle)))

def hood(fig, region=COAT):
    k = fig.k
    c = V(0, fig.shoulder_y + .040 * k, -.045 * k)
    return smooth(.03 * k, ring(c, (0, 1, .45), .088 * k, .030 * k, 1.1), ell(c + V(0, -.045, -.085) * k, V(.115, .10, .055) * k))

def cane(fig, region=GEAR):
    k = fig.k
    h = fig.J["handR"] + unit(fig.J["handR"] - fig.J["foreR"]) * .075 * k
    long_ = .80 * k
    f = union(cone(h, h + V(0, -long_, 0), .0115, .010), smooth(.01, cone(h + V(0, 0, -.03), h + V(0, .0, .055), .013), cone(h, h + V(0, -.03, 0), .013)))
    return Piece("cane", f, region, ["prop"], 90, .004, lambda i, p, n: setattr(i, "second", over(i.second, p[:, 1] < h[1] - long_ + .04)), density=.7)

def broom(fig, region=GEAR):
    k = fig.k
    h = fig.J["handR"] + unit(fig.J["handR"] - fig.J["foreR"]) * .075 * k
    f = union(cone(h + V(0, .42, 0), h + V(0, -.74, 0), .013), box(h + V(0, -.80, 0), (.14, .055, .025), .015), cone(h + V(0, -.72, 0), h + V(0, -.78, 0), .02, .06))
    return Piece("broom", f, region, ["prop"], 110, .005, lambda i, p, n: (setattr(i, "second", over(i.second, p[:, 1] < h[1] - .76)), strands(i, p, 400, .5)), density=.7)

def guitar(fig, clothes, region=GEAR):
    k = fig.k
    b = -fig.back(np.array([.55]))[0] - .02
    c = V(.0, fig.at(.36), b - .075)
    r = turn(z=-12)
    q = lambda v: tuple(c + r @ V(*v))
    case = smooth(.04, ell(q((0, -.13, 0)), (.185, .175, .085), r), ell(q((0, .12, 0)), (.140, .130, .08), r), cone(q((0, .22, 0)), q((0, .72, 0)), .055, .062))
    case = both(case, box(tuple(c), (.5, 1.2, .062), .02))
    pts = [q((.0, .30, .06)), V(-.09 * k, fig.shoulder_y + .10 * k, -.01), V(.02, fig.at(.7), .13), V(.17 * k, fig.at(.36), .05), q((.12, -.16, .06))]
    belt_ = strap(drape([V(*x) for x in pts], clothes), .014)
    def ink(i, p, n):
        rear = n[:, 2] < -.5
        o = norm((p - c - r @ V(0, -.02, 0)) * V(1, 1, 0))
        i.second = over(i.second, rear & (np.abs(o - .055) < .010))
        seam(i, np.where(np.abs(n[:, 2]) < .5, p[:, 2] - c[2], 9), .004)
    return Piece("guitar", union(case, belt_), region, ["chest"], 300, .007, ink, density=.9)

def crate(fig, clothes, region=GEAR):
    """Delivery box carried on the back."""
    k = fig.k
    b = -fig.back(np.array([.6]))[0] - .02
    c = V(0, fig.at(.62), b - .20)
    f = [box(c, (.215, .225, .19), .02)]
    fr = lambda u: fig.front(np.array([u]))[0] + .020 * k
    for m in (1, -1):
        pts = [c + V(m * .10, .18, .18), V(m * .095 * k, fig.shoulder_y + .10 * k, -.02), V(m * .10 * k, fig.at(.8), fr(.8)), V(m * .17 * k, fig.at(.45), .06), c + V(m * .12, -.18, .18)]
        f.append(strap(drape(pts, clothes), .016))
    def ink(i, p, n):
        q = p - c
        far = p[:, 2] < c[2] + .18
        edge = (np.max(np.abs(q) / np.array([.215, .225, .19]), axis=-1) > .97) & (np.sort(np.abs(q) / np.array([.215, .225, .19]), axis=-1)[:, 1] > .90)
        i.second = over(i.second, edge & far)
        r = np.hypot(q[:, 0], q[:, 1])
        face = n[:, 2] < -.7
        i.accent = over(i.accent, face & (((r < .10) & (r > .072) & (q[:, 1] < .02)) | ((np.abs(q[:, 0]) < .012) & (q[:, 1] > -.03) & (q[:, 1] < .09)) | ((np.abs(q[:, 1] - .03) < .012) & (np.abs(q[:, 0]) < .085))))
    return Piece("crate", union(*f), region, ["chest", "spine"], 180, .007, ink, density=.8, soft=.2)

def wheelchair(fig):
    """Frame, wheels and pushing rims; wheels turn with their own bones."""
    j = fig.J
    hub = V(0, .305, -.02)
    seat = fig.hip_y - .115
    w = .275
    pieces = []
    for n, m in SIDES:
        c = V(m * w, hub[1], hub[2])
        fig.J["wheel" + n] = c
        spokes = [cone(c, c + V(0, np.cos(a), np.sin(a)) * .285, .0045) for a in np.arange(8) * np.pi / 4]
        f = union(ring(c, (1, 0, 0), .285, .019), ring(c + V(m * .035, 0, 0), (1, 0, 0), .245, .009), disc(c, (1, 0, 0), .040, .025), *spokes)
        def ink(i, p, n_, c=c):
            r = norm((p - c) * V(0, 1, 1))
            i.second = over(i.second, r < .262)
        pieces.append(Piece("wheel" + n, f, GEAR, ["wheel" + n], 300, .0055, ink, density=.6))
    g = [box((0, seat, .06), (.215, .022, .215), .015), box((0, seat + .24, -.165), (.215, .20, .018), .014, turn(x=-8)), cone((-w, hub[1], hub[2]), (w, hub[1], hub[2]), .016)]
    for n, m in SIDES:
        foot = j["foot" + n]
        g += [cone((m * .222, .16, -.10), (m * .222, seat + .46, -.19), .013), cone((m * .222, seat + .46, -.19), (m * .222, seat + .47, -.28), .017),
              cone((m * .222, seat, -.14), (m * .222, seat, .27), .014), cone((m * .222, seat, .27), (m * .170, .12, .42), .013), cone((m * .222, .17, -.10), (m * .222, .17, .24), .012),
              box((foot[0], foot[1] - .100, foot[2] + .055), (.062, .008, .095), .006), cone((m * .170, .12, .42), (foot[0], foot[1] - .10, foot[2]), .010),
              box((m * .235, seat + .19, .02), (.022, .014, .13), .010), cone((m * .235, seat + .19, .12), (m * .222, seat, .14), .010),
              disc((m * .215, .065, .27), (1, 0, 0), .065, .014, .01), cone((m * .215, .065, .27), (m * .222, .18, .25), .010)]
    def ink(i, p, n):
        cloth = (np.abs(p[:, 0]) < .205) & (p[:, 1] > seat - .03) & (p[:, 2] < .27)
        i.accent = over(i.accent, cloth)
        i.second = over(i.second, ~cloth)
    pieces.append(Piece("chair", union(*g), GEAR, ["hips"], 620, .0055, ink, density=.6))
    return pieces

FULL = dict(scalp=1.0)

# --- the cast ---------------------------------------------------------------
def tourist():
    f = Figure(1.80, "m", belly=.02, face=dict(moustache=1, beard=.25, smile=.6, nose=1.1, **FULL))
    return f, [skin_head(f), skin_arms(f), skin_legs(f, .75), shirt(f, .013, -.12, .92, paint=lambda i, p, n: (palms(i, p, n), placket(i, f, p, n)), extra=collar(f)),
               trousers(f, end=.88, wide=.030, waist=.15, tris=420), shoes(f, "sandal"), straw(f), hair(f, scalp(.025, .29), 180)], looks(6, shift=1,
        top=["1f9e8f f7e6a8 f0793a", "f2b233 2f7d59 ffffff", "2456a6 f4f0df f6c23b", "ef6f5e 2d5fa8 fff1cf"], legs=["e9dcc0 ffffff 333333", "4b5a4a ffffff 333333", "2f3e5c ffffff 333333"],
        shoes=["6b4a33 d8a077 2a2019", "23262e b87b54 17191f"], extra=["e9cf94 a8432f ffffff", "f3e6c4 24344f ffffff"])

def cook():
    """Large curls, wide jeans and a small bag."""
    f = Figure(1.68, "f", bust=1.0, hips=1.08, waist=1.02, face=dict(lips=.9, lash=.7, smile=.8, jaw=1.0, **FULL))
    worn = [shirt(f, .006, .24, 0, hang=.15, ease=0, neck=(.100, .085), paint=lambda i, p, n: stripes(i, p, .042, .4), tris=480), trousers(f, waist=.36, wide=.055, kind="denim", tris=760)]
    return f, [skin_head(f), skin_arms(f, .12), *worn, shoes(f), hair(f, afro(), 620, flow=(1, 1, 1), voxel=.0055), sling(f, worn)], looks(7, shift=3, skins=["845233", "633d28", "a66d47", "c78a60"], hairs=["17120f", "2b1b12", "4a2d1b", "7b3a1d"],
        top=["f6b51e fff4da 222222", "e4447a ffd9e6 222222", "35a7a0 e9fbf4 222222", "f4f0e6 d8432f 222222", "7a4fb5 e9d8ff 222222"], legs=["41608c d9a24a ffffff", "8fb0cf e0b060 ffffff", "2b3345 c08a3e ffffff"],
        shoes=["f4f0e8 d8432f ffffff", "e94f37 ffffff ffffff", "2a2d36 f2b233 f1ece0"], gear=["b5482e 7a2e1d f3c457", "2b2f3a 111111 d9d4c8", "f2c14e a87a1e ffffff"])

def clerk():
    f = Figure(1.76, "m", face=dict(beard=.0, smile=.2, **FULL))
    side = smooth(.06, scalp(.03, .285), ell((.08, .44, .10), (.27, .11, .30)))
    worn = [shirt(f, .009, .10, 1.92, hang=.7, extra=collar(f), paint=lambda i, p, n: placket(i, f, p, n)), trousers(f, waist=.22)]
    return f, [skin_head(f), skin_arms(f, 1.9, 200), *worn, belt(f, .20, .016), tie(f, worn), shoes(f, "social"), hair(f, side, 330), glasses(f), backpack(f, worn, y=.55, size=(.13, .19, .06))], looks(7,
        top=["dfe9f5 ffffff 9fb4cc", "f7f4ee ffffff b9b2a4", "b9d3ea ffffff 7fa2c4", "f2d9dc ffffff c89aa0"], legs=["2d3448 111111 ffffff", "4a4a50 111111 ffffff", "6a5a48 111111 ffffff"], shoes=["2a1c15 111111 15100d", "17181c 111111 0c0c0e"],
        extra=["a8283a f0d9a8 ffffff", "1f4e8c d8e4f2 ffffff", "2e6b52 f2e6c2 ffffff"], gear=["2a2f3d 1b1f2a f4f4f4", "3b3b40 26262a f4f4f4", "5a4433 3d2d21 f4f4f4"])

def director():
    """Blazer, narrow trousers and a bob."""
    f = Figure(1.67, "f", bust=.85, face=dict(lips=.8, lash=.5, smile=.2, **FULL))
    blazer = shirt(f, .017, -.10, 1.88, region=COAT, name="blazer", hang=.45, ease=.010, open=zipper(f, .010, .072), neck=(.082, .02), tris=820,
                   paint=lambda i, p, n: (seam(i, np.where(n[:, 2] > 0, np.abs(p[:, 0]) - (.012 + .115 * np.clip((p[:, 1] - f.hip_y) / f.T, 0, 1) ** 2) * f.k - .022 * f.k, 9), .003, .45),
                                          setattr(i, "accent", over(i.accent, (n[:, 2] > 0) * (np.hypot(p[:, 0] - .025 * f.k, p[:, 1] - f.at(.28)) < .0085)))))
    worn = [shirt(f, .004, .12, 0, hang=.1, ease=0, neck=(.085, .06), tris=330), blazer]
    return f, [skin_head(f), skin_arms(f, 1.86, 200), skin_legs(f, 1.0, 100), *worn, trousers(f, waist=.30, end=1.86), shoes(f, "flat"), hair(f, bob(), 420), sling(f, worn, 1, y=.10)], looks(7, shift=2, hairs=["17120f", "3a2115", "b98a4b", "5b2f1c"],
        top=["fbf6ec ffffff ffffff", "f2c9b8 ffffff ffffff", "20222b ffffff ffffff"], coat=["c93f52 8a2435 f3d27a", "2c5f8a 1c3f5e e8e0cc", "e6b13c a97a1d 3a2a10", "f0e7d8 c9bca4 5a4a34", "3e7c68 28574a f0dfa9"],
        legs=["23262f 111111 ffffff", "e9e2d3 111111 ffffff", "3b4257 111111 ffffff"], shoes=["17181c 111111 0f0f12", "a8432f 111111 5b2017"], gear=["6b3f2a 3e2418 e8c56a", "1d1f27 101116 e8c56a"])

def grandpa():
    f = Figure(1.69, "m", belly=.030, shoulders=.94, arm=.94, face=dict(age=1.0, moustache=1.0, brow=1.35, nose=1.18, eye=.88, lips=.2, smile=.3))
    ring_ = both(scalp(.022, .40, drop=.95, burn=.0), below(.24))
    vest = shirt(f, .018, -.02, 0, region=COAT, name="vest", hang=.9, open=zipper(f, .012, .060), neck=(.10, .04), tris=430, paint=lambda i, p, n: (knit(i, p), stripes(i, p, .11, .12)))
    return f, [skin_head(f), skin_arms(f, 1.9, 240, grip=.7), shirt(f, .010, .06, 1.9, hang=.8, extra=collar(f), paint=lambda i, p, n: (plaid(i, p, .05), placket(i, f, p, n))), vest,
               trousers(f, waist=.30, wide=.030, off=.012), shoes(f, "social"), hair(f, ring_, 160), beret(f), glasses(f, round_=True), cane(f)], looks(6, hairs=GREYS,
        top=["f1ead9 7a9cc0 c0533e", "dfe8e2 5d8a6a e0b04a", "f5e8d0 b56a4a 3d5a80"], coat=["7a5a3e e0cfa9 ffffff", "3f5a48 d8cfa8 ffffff", "8a2f35 e8d0a0 ffffff", "5a6474 cfd6e0 ffffff"], legs=["6e6250 111111 ffffff", "4a4c55 111111 ffffff", "8a7a62 111111 ffffff"],
        shoes=["3a261a 111111 1c130e"], extra=["5a4a3a 111111 ffffff", "39424f 111111 ffffff", "6a2e2e 111111 ffffff"], gear=["6b4226 1c1410 c9a86a", "3a2a20 111111 d8d8d8"])

def grandma():
    f = Figure(1.58, "f", bust=1.05, waist=1.28, hips=1.10, belly=.022, arm=1.08, face=dict(age=.9, lips=.55, eye=.9, smile=.7, jaw=1.08))
    cardigan = shirt(f, .020, -.10, 1.85, region=COAT, name="cardigan", hang=.9, open=zipper(f, .030, .050), neck=(.092, .03), tris=780, paint=lambda i, p, n: knit(i, p))
    return f, [skin_head(f), skin_arms(f, 1.8, 220, grip=.6), skin_legs(f, 1.0, 180), shirt(f, .008, .10, 0, hang=.7, neck=(.088, .05), tris=360, region=LEGS, paint=lambda i, p, n: flowers(i, p, n, .070, 3)),
               skirt(f, 1.25, waist=.28, flare=.07, paint=lambda i, p, n: flowers(i, p, n, .070, 3)), cardigan, shoes(f, "flat"), hair(f, bun(.40, .15), 330), glasses(f, round_=True), tote(f)], looks(7, hairs=GREYS, shift=2,
        coat=["d98a9a ffffff ffffff", "8fb3a4 ffffff ffffff", "e6d3a8 ffffff ffffff", "7d6aa8 ffffff ffffff"], legs=["2f5f8a f7dfe4 f2c14e", "a83a4a fbe9d0 f0b83c", "f3ead6 c8506a 5d9a6a", "3b6b58 f6e2b8 e86a4a"],
        shoes=["5a3a2c 111111 2a1b14", "2b2d36 111111 15161b"], gear=["e8b23a c8432f 333333", "3aa0a0 f4f0e0 333333", "d95a8a fbe6b0 333333"])

def skater():
    """Teenager: hoodie, cargo trousers, headphones."""
    f = Figure(1.70, "m", shoulders=.95, chest=.92, waist=.92, arm=.90, leg=.92, head=.98, face=dict(eye=1.10, brow=.9, jaw=.92, smile=.35, **FULL))
    hoodie = shirt(f, .024, -.14, 1.93, region=COAT, name="hoodie", hang=.95, ease=.006, flare=0, neck=(.080, .03), tris=880, extra=hood(f),
                   paint=lambda i, p, n: (logo(i, f, p, n, "bolt", .085, .60), seam(i, np.where(n[:, 2] > .2, np.maximum(np.abs(p[:, 0]) - .115 * f.k - .3 * (f.at(.12) - p[:, 1]), np.abs(p[:, 1] - f.at(.10)) - .055 * f.k), 9), .004)))
    cargo = lambda i, p, n: seam(i, np.where(np.abs(n[:, 0]) > .5, np.maximum(np.abs(p[:, 2]) - .05, np.abs(p[:, 1] - f.J["shinL"][1] - .10) - .07), 9), .004)
    return f, [skin_head(f), skin_arms(f, 1.92, 200), hoodie, trousers(f, waist=.12, wide=.034, off=.014, cuff=.050, paint=cargo), shoes(f, high=True), hair(f, curls(), 560, flow=(1, 1, 1), voxel=.005), headphones(f, False), backpack(f, [hoodie])], looks(7, shift=4,
        coat=["6b4fc9 f6c933 ffffff", "e4572e fff2d8 2b2b2b", "2b2f3a 39d0c0 ffffff", "8fc63f 1f3a2a ffffff", "f0b429 2a2a33 ffffff"], legs=["7a7355 111111 ffffff", "2a2d38 111111 ffffff", "8a8f98 111111 ffffff"],
        shoes=["f4f0e8 2a2a2a ffffff", "1d1f27 e4572e f5f1e8", "3a6ea5 ffffff ffffff"], gear=["2a2d38 e4572e f0f0f0", "3aa0a0 1f2a38 f0f0f0", "c8432f 2a2a33 f0f0f0"])

def student():
    """Teenager: oversized print, denim shorts, long socks."""
    f = Figure(1.62, "f", bust=.6, shoulders=.95, waist=.98, hips=.95, leg=.93, arm=.9, face=dict(eye=1.14, lash=.9, lips=.6, smile=.6, freckles=1, jaw=.94, **FULL))
    dip = lambda i, p, n: setattr(i, "second", 0 * i.second) or setattr(i, "accent", over(i.accent, step(-.35, -.75, f.local(p)[:, 1])))
    tee = shirt(f, .018, -.13, 1.0, hang=1.0, ease=.004, paint=lambda i, p, n: logo(i, f, p, n, "sun", .095, .58))
    return f, [skin_head(f), skin_arms(f, .8), skin_legs(f, .25), tee,
               trousers(f, end=.42, wide=.030, waist=.26, kind="denim", tris=360), socks(f, 1.35), shoes(f, high=True), hair(f, long(), 560, paint=dip, bones=("head", "chest"), soft=.16), backpack(f, [tee], size=(.13, .18, .07))], looks(8, shift=5, hairs=["17120f", "2b1b12", "6b4427", "17120f", "b06a2c"],
        top=["f7f2e6 f2a21e e4572e", "2a2d38 f0569a ffe27a", "7fd0c0 fff8e0 f07a4a", "f0b7c8 7a3fb0 ffffff"], legs=["7fa3c8 e0b060 ffffff", "33405a c08a3e ffffff", "c8d6e6 e0b060 ffffff"],
        shoes=["d8432f ffffff ffffff", "23262e ffffff f4f0e8", "f2c33c 2a2a2a ffffff"], extra=["fbf8f0 d8432f ffffff", "fbf8f0 2f6fb0 ffffff", "23262e f0569a ffffff"], gear=["7a4fb5 f2c33c ffffff", "e4572e 2a2d38 ffffff", "2f9e8f f7f2e6 ffffff"])

def uniform_shirt(fig):
    """White school shirt with a navy band and collar line, with no crest."""
    def paint(i, p, n):
        placket(i, fig, p, n, buttons=False)
        i.second = over(i.second, (np.abs(p[:, 1] - fig.at(.74)) < .022) * 1.0)
        i.accent = over(i.accent, (np.abs(p[:, 1] - fig.at(.69)) < .006) * 1.0)
    return paint

SCHOOL = ["f4f5f7 111c46 d8dde8"]
SCHOOL_SHORTS = ["151c34 1e479b 151c34"]

def boy():
    f = Figure(1.24, "m", head=.95, legs=.465, shoulders=.95, chest=1.0, waist=1.10, belly=.012, arm=1.0, leg=1.04, neck=.72, face=dict(kid=1, eye=1.42, nose=.72, brow=.75, jaw=.92, smile=1.0, lips=.4, **FULL))
    tee = shirt(f, .014, -.12, .85, hang=1.0, paint=uniform_shirt(f))
    return f, [skin_head(f), skin_arms(f, .75, 280), skin_legs(f, .7), tee, trousers(f, end=.85, wide=.030, waist=.16, tris=340),
               socks(f, 1.72, 90), shoes(f), hair(f, scalp(.035, .30), 200), cap(f)], looks(7, shift=1,
        top=SCHOOL, legs=SCHOOL_SHORTS, shoes=["f4f0e8 2f7fd0 ffffff", "d8432f ffffff ffffff"],
        extra=["2f7fd0 f2c33c ffffff", "d8432f f7f2e6 ffffff", "2a2d38 3ad0a0 ffffff"], gear=["3aa86a f2c33c ffffff", "7a4fb5 f0b7c8 ffffff", "f07a2e 2a2d38 ffffff"])

def girl():
    f = Figure(1.18, "f", head=.94, legs=.465, shoulders=1.02, chest=1.12, waist=1.34, hips=.98, arm=1.08, leg=1.05, neck=.72, face=dict(kid=1, eye=1.48, lash=.6, nose=.66, brow=.7, jaw=.95, smile=1.0, lips=.5, **FULL))
    return f, [skin_head(f), skin_arms(f, .6, 280), skin_legs(f, .5), shirt(f, .012, -.10, .62, hang=.9, paint=uniform_shirt(f)), skirt(f, .72, waist=.24, flare=.11, pleats=9, off=.018),
               socks(f, 1.55, 90), shoes(f), hair(f, pigtails(), 420)], looks(7, shift=3,
        top=SCHOOL, legs=SCHOOL_SHORTS, shoes=["f0569a ffffff ffffff", "f4f0e8 8a5fc0 ffffff", "f2c33c ffffff ffffff"],
        extra=["fbf8f0 f0569a ffffff", "fbf8f0 2f9e8f ffffff"])

def wheels():
    """Wheelchair user, sporty jacket."""
    f = Figure(1.74, "m", seated=True, shoulders=1.06, chest=1.02, arm=1.10, leg=.86, face=dict(beard=.9, moustache=.9, smile=.6, **FULL))
    drop = f.J["footL"][1] - .175
    for key in f.J:
        f.J[key] = f.J[key] - V(0, drop, 0)
    f.center = f.center - V(0, drop, 0); f.hip_y -= drop; f.shoulder_y -= drop
    jacket = shirt(f, .018, -.04, 1.9, region=COAT, name="jacket", hang=.7, open=zipper(f, .022, .050), neck=(.086, .02), tris=840, paint=lambda i, p, n: setattr(i, "second", over(i.second, (np.abs(p[:, 0]) > .20) * (np.abs(n[:, 2]) < .35) * 1.0)))
    top = smooth(.07, scalp(.03, .285), ell((0, .47, -.02), (.25, .12, .30)))
    lower = trousers(f, waist=.18)
    lower.shape = smooth(.03, both(f.torso(.008, low=-.14, high=.18, bust=0), below(f.at(.18))), *[f.leg(n, .010, end=1.96, start=-.05) for n, _ in SIDES], *f.seat(.004))
    return f, [skin_head(f), skin_arms(f, 1.85, 280, grip=.6), shirt(f, .006, .0, .3, hang=.5, ease=0, tris=300, paint=lambda i, p, n: logo(i, f, p, n, "waves", .075, .62)), jacket, lower, shoes(f), hair(f, top, 330), *wheelchair(f)], looks(6, shift=2,
        top=["f7f2e6 2f7fd0 e4572e", "23262e f2c33c ffffff"], coat=["2f7fd0 f7f2e6 ffffff", "3aa86a f2e6c2 ffffff", "d8432f f7f2e6 ffffff", "f0a030 23262e ffffff"], legs=["2f3a50 111111 ffffff", "5a5f68 111111 ffffff", "4f7fb8 111111 ffffff"],
        shoes=["f4f0e8 d8432f ffffff", "1d1f27 3ad0a0 f4f0e8"], gear=["17191f aeb6c2 2a2d38", "17191f d8432f 2a2d38", "17191f 2f7fd0 2a2d38"])

def sweeper():
    """Street cleaner in the orange uniform seen all over the city."""
    f = Figure(1.72, "m", waist=1.05, belly=.012, face=dict(beard=.35, smile=.7, nose=1.1, brow=1.1, **FULL))
    def strips(i, p, n):
        placket(i, f, p, n, buttons=False)
        i.accent = over(i.accent, (np.abs(p[:, 1] - f.at(.30)) < .024) | ((np.abs(np.abs(p[:, 0]) - .085 * f.k) < .020) & (p[:, 1] > f.at(.30)) & (np.abs(p[:, 0]) < .13)))
        i.second = over(i.second, (np.abs(np.abs(p[:, 1] - f.at(.30)) - .031) < .007) * 1.0)
    bands = lambda i, p, n: setattr(i, "accent", over(i.accent, np.abs(p[:, 1] - f.J["shinL"][1] + .10) < .024))
    return f, [skin_head(f), skin_arms(f, 1.86, 260, grip=.8), shirt(f, .016, -.10, 1.88, hang=.9, extra=collar(f), paint=strips), trousers(f, wide=.022, off=.012, paint=bands), shoes(f, "boot"), hair(f, scalp(.022, .29), 170), cap(f), broom(f)], looks(5, shift=4,
        top=["f2701c e8e23a f1f0e4", "f2701c e8e23a f1f0e4", "3f9a4a e8e23a f1f0e4"], legs=["f2701c e8e23a f1f0e4", "f2701c e8e23a f1f0e4", "3f9a4a e8e23a f1f0e4"], shoes=["2a2019 111111 15110e"], extra=["f2701c f1f0e4 ffffff", "f2701c f1f0e4 ffffff", "3f9a4a f1f0e4 ffffff"], gear=["b98a4b 4a8a3a ffffff", "7a5a3a d8b04a ffffff"])

def police():
    """Male officer on foot in the Sao Paulo tactical uniform (beret, vest, cargo pants, boots)."""
    f = Figure(1.76, "m", chest=1.04, face=dict(beard=.15, smile=.3, jaw=1.08, brow=1.15, **FULL))
    return f, [skin_head(f), skin_arms(f, .60, 260, grip=.8), shirt(f, .012, -.06, .62, hang=.85, extra=collar(f)), trousers(f, wide=.012, off=.008), shoes(f, "boot"), hair(f, scalp(.022, .29), 170)], looks(6, shift=1,
        top=["595d6e 34333a e8eaf0"], legs=["55596a 26262c e8eaf0"], shoes=["242429 141418 141418"], extra=["6e7898 1c1c22 ffffff"])

def policewoman():
    """Female officer on foot in the Sao Paulo tactical uniform (beret, vest, cargo pants, boots)."""
    f = Figure(1.67, "f", bust=.9, hips=1.04, face=dict(eye=1.08, lash=.6, lips=.55, smile=.35, jaw=.96, **FULL))
    return f, [skin_head(f), skin_arms(f, .60, 260, grip=.8), shirt(f, .012, -.06, .62, hang=.85, extra=collar(f)), trousers(f, wide=.012, off=.008), shoes(f, "boot"), hair(f, bob(), 380)], looks(6, shift=3,
        top=["595d6e 34333a e8eaf0"], legs=["55596a 26262c e8eaf0"], shoes=["242429 141418 141418"], extra=["6e7898 1c1c22 ffffff"])

# Supporters of the four clubs: the colours only, with no crest, sponsor or lettering.
# The order of the looks is the order of the clubs: see CLUBS in world/crowd/crowd.gd.
JERSEYS = ["1b1b20 f4f4f2 f4f4f2", "f4f4f2 1b1b20 1b1b20", "f4f4f2 d12a2f 1b1b20", "1f7a45 f4f4f2 f4f4f2"]

def jersey(fig):
    def paint(i, p, n):
        i.second = over(i.second, (np.abs(p[:, 1] - fig.at(.70)) < .048) * 1.0)
        i.accent = over(i.accent, (np.abs(np.abs(p[:, 1] - fig.at(.70)) - .062) < .010) * 1.0)
    return paint

def clubs(**regions):
    out = looks(8, shift=2, **regions)
    # Look number n wears the colours of club n % 4: the gathering counts on it.
    for n, row in enumerate(out):
        row[2] = tuple(JERSEYS[n % 4].split())
    return out

def fan():
    f = Figure(1.76, "m", chest=1.02, face=dict(beard=.4, smile=1.0, **FULL))
    return f, [skin_head(f), skin_arms(f, .60, 260, grip=.6), skin_legs(f, .75), shirt(f, .014, -.12, .66, hang=.9, paint=jersey(f)), trousers(f, end=.88, wide=.028, waist=.16, tris=420), socks(f, 1.72, 90), shoes(f), hair(f, scalp(.03, .29), 200), cap(f)], clubs(
        legs=["1d1f27 ffffff ffffff", "33405a c08a3e ffffff", "4b5563 ffffff ffffff"], shoes=["f4f0e8 23262e ffffff", "23262e ffffff f4f0e8"], extra=["1b1b20 f4f4f2 ffffff", "f4f4f2 1b1b20 ffffff", "d12a2f f4f4f2 ffffff", "1f7a45 f4f4f2 ffffff"])

def fanwoman():
    f = Figure(1.66, "f", bust=.9, hips=1.04, face=dict(eye=1.1, lash=.7, lips=.6, smile=1.0, jaw=.96, **FULL))
    return f, [skin_head(f), skin_arms(f, .60), skin_legs(f, .5), shirt(f, .012, -.10, .62, hang=.85, neck=(.090, .07), paint=jersey(f)), trousers(f, end=.55, waist=.24, kind="denim", tris=380), shoes(f), hair(f, tail(), 420, bones=("head", "chest"), soft=.10)], clubs(
        legs=["7fa3c8 e0b060 ffffff", "33405a c08a3e ffffff"], shoes=["f4f0e8 23262e ffffff", "23262e ffffff f4f0e8"])

def uncle():
    """Big belly, sleeveless shirt, waist pouch."""
    f = Figure(1.74, "m", belly=.085, waist=1.22, chest=1.10, hips=1.08, arm=1.18, leg=1.06, neck=.85, face=dict(moustache=1.0, beard=.30, jaw=1.18, nose=1.2, brow=1.3, smile=.5, age=.35))
    k = f.k
    pouch = Piece("pouch", union(both(f.torso(.020, low=.0, high=.3, bust=0), below(f.at(.115)), above(f.at(.045))), box((.05, f.at(.07), f.front(np.array([.07]))[0] + .035), (.095, .055, .035), .02)), GEAR, ["hips", "spine"], 170, .0055,
                  lambda i, p, n: (seam(i, np.where(p[:, 2] > .12, p[:, 1] - f.at(.095), 9), .004), setattr(i, "second", over(i.second, p[:, 1] > f.at(.10)))))
    return f, [skin_head(f), skin_arms(f, .02, 420), skin_legs(f, .8), shirt(f, .012, -.10, 0, hang=.9, neck=(.105, .085), tris=560, paint=lambda i, p, n: (logo(i, f, p, n, "number", .10, .60), stripes(i, p + V(0, .02, 0), .60, .16))),
               trousers(f, end=.95, wide=.035, waist=.10, off=.012, tris=420), shoes(f, "sandal"), hair(f, both(scalp(.022, .40, drop=.95, burn=.0), below(.26)), 150), pouch, glasses(f, dark=True)], looks(6, shift=6,
        top=["f4d03f 2a7a4b 2456a6", "f7f4ec 2f7fd0 d8432f", "3a7bd5 f7f2e6 f2c33c", "e4572e 23262e f7f2e6"], legs=["2456a6 ffffff ffffff", "3b3f4a ffffff ffffff", "8a7a52 ffffff ffffff"], shoes=["f4f0e8 dfa67d 2456a6", "23262e a66d47 17191f"], gear=["17191f 2a2d38 e8c56a", "5a3a2c 3a251c e8c56a"])

def courier():
    f = Figure(1.75, "m", face=dict(beard=.5, smile=.1, **FULL))
    jacket = shirt(f, .020, -.08, 1.92, region=COAT, name="jacket", hang=.85, neck=(.084, .015), tris=860, extra=collar(f, .022, .080),
                   paint=lambda i, p, n: (placket(i, f, p, n, buttons=False), setattr(i, "second", over(i.second, (np.abs(p[:, 1] - f.at(.70)) < .030) * 1.0)), setattr(i, "accent", over(i.accent, (np.abs(np.abs(p[:, 1] - f.at(.70)) - .038) < .007) * 1.0))))
    return f, [skin_head(f), skin_arms(f, 1.9, 200), jacket, trousers(f, kind="denim"), shoes(f, "sneaker"), helmet(f), crate(f, [jacket])], looks(6, shift=3,
        coat=["23262e e4572e f4f0e8", "2f3a50 f2c33c f4f0e8", "4a4f5a 3ad0a0 f4f0e8"], legs=["33405a c08a3e ffffff", "23262e 555555 ffffff", "5a6474 c08a3e ffffff"], shoes=["23262e e4572e f4f0e8", "f4f0e8 23262e ffffff"], extra=["d8432f f7f2e6 23262e", "f2c33c 23262e ffffff", "f4f0e8 2f7fd0 23262e"],
        gear=["f0562e 2a2d38 fff2d8", "2f9e5f 1f3a2a fff2d8", "f2b822 2a2d38 d8432f"])

def runner():
    """Leggings, long top and ponytail."""
    f = Figure(1.66, "f", bust=1.05, hips=1.13, waist=1.20, leg=1.08, arm=1.05, belly=.008, face=dict(lips=.7, lash=.4, smile=.5, jaw=1.04, **FULL))
    return f, [skin_head(f), skin_arms(f, .55), shirt(f, .010, -.10, .55, hang=.80, neck=(.092, .075), tris=700, paint=lambda i, p, n: logo(i, f, p, n, "city", .085, .62)), trousers(f, waist=.24, off=.003, end=1.86, paint=lambda i, p, n: setattr(i, "second", over(i.second, (np.abs(p[:, 2] + .015) < .016) * (np.abs(n[:, 0]) > .6)))),
               shoes(f), hair(f, tail(), 420, bones=("head", "chest"), soft=.10), tote(f)], looks(7, shift=6, hairs=["2b1b12", "17120f", "8a5a2e", "c49a5a"],
        top=["e0567a 2a2d38 ffe27a", "2f9e8f f7f2e6 f2c33c", "f7f2e6 4f7fb8 f2c33c", "f0a030 7a2e4a fff2d8"], legs=["2a2d38 f0569a ffffff", "33405a 3ad0a0 ffffff", "4a2f5a f2c33c ffffff"], shoes=["f0569a ffffff ffffff", "3ad0a0 23262e ffffff", "f4f0e8 e4572e ffffff"],
        gear=["f7f2e6 3aa86a ffffff", "f2c33c 23262e ffffff", "4f7fb8 f7f2e6 ffffff"])

def musician():
    """Dreadlocks, open waistcoat and a guitar case."""
    f = Figure(1.86, "m", chest=.95, waist=.93, arm=.95, leg=.95, face=dict(beard=.8, moustache=.6, smile=.6, jaw=.98, **FULL))
    zig = lambda i, p, n: setattr(i, "second", over(i.second, (np.abs((p[:, 1] - .018 * np.abs(((p[:, 0] + p[:, 2]) / .03) % 2 - 1)) / .085 % 1 - .5) < .16) * 1.0)) or setattr(i, "accent", over(i.accent, (np.abs((p[:, 1] + .04) / .085 % 1 - .5) < .05) * 1.0))
    vest = shirt(f, .017, -.02, 0, region=COAT, name="vest", hang=.75, open=zipper(f, .045, .045), neck=(.10, .03), tris=430, paint=zig)
    tee = shirt(f, .009, -.08, .85, hang=.8, neck=(.084, .06), tris=720)
    return f, [skin_head(f), skin_arms(f, .75), tee, vest, trousers(f, waist=.12, wide=.020, off=.012), shoes(f, "boot"), hair(f, dreads(), 640, bones=("head", "chest"), soft=.12, flow=(1, .3, 1)), guitar(f, [tee, vest])], looks(6, shift=4, skins=["845233", "633d28", "a66d47", "c78a60"], hairs=["17120f", "2b1b12", "3a2115"],
        top=["f7f0dc ffffff ffffff", "2a2d38 ffffff ffffff", "c8503a ffffff ffffff"], coat=["b5482e f2c33c 2f6f5f", "2f6f8f f0dfa9 e4572e", "6a4a8a f2c33c 3ad0a0"], legs=["b8a27a ffffff ffffff", "4a4438 ffffff ffffff", "5a6a78 ffffff ffffff"], shoes=["7a4a2a 111111 3a2416", "2a2019 111111 15110e"],
        gear=["2a2420 d8a04a ffffff", "5a2a24 e8d0a0 ffffff"])

# Mixes of loose pieces (modular.py): no accessories, only their colours.
def bigman():
    f = Figure(1.76, "m", face=dict(**FULL))
    return f, [], looks(8, shift=2, top=["f7f2e6 2f7fd0 ffffff", "2456a6 f4f0df ffffff", "c8503a ffffff ffffff", "3f7a5a f7f2e6 ffffff"],
        legs=["33405a c08a3e ffffff", "23262e 555555 ffffff", "b8a27a ffffff ffffff"], shoes=["23262e e4572e f4f0e8", "f4f0e8 23262e ffffff"])

def bigwoman():
    f = Figure(1.65, "f", face=dict(**FULL))
    return f, [], looks(8, shift=5, top=["e0567a ffd9e6 ffffff", "7a4fb5 e9d8ff ffffff", "f6b51e fff4da ffffff", "2f9e8f f7f2e6 ffffff"],
        legs=["2a2d38 ffffff ffffff", "41608c d9a24a ffffff", "e9dcc0 ffffff ffffff"], shoes=["f4f0e8 e4572e ffffff", "7a4a2a 111111 ffffff"])

def neighbor():
    f = Figure(1.76, "m", face=dict(**FULL))
    return f, [], looks(8, shift=4, top=["35a7a0 e9fbf4 ffffff", "f2b233 2f7d59 ffffff", "2a2d38 ffffff ffffff", "d8432f f7f2e6 ffffff"],
        legs=["4b5a4a ffffff ffffff", "2f3e5c ffffff ffffff", "5a5f68 ffffff ffffff"], shoes=["f4f0e8 2f7fd0 ffffff", "2a2019 111111 ffffff"])

def neighborwoman():
    f = Figure(1.66, "f", face=dict(**FULL))
    return f, [], looks(8, shift=1, top=["ef6f5e 2d5fa8 ffffff", "4f7fb8 f7f2e6 ffffff", "f4f0e6 d8432f ffffff", "8a5fc0 f0b7c8 ffffff"],
        legs=["8fb0cf e0b060 ffffff", "2b3345 c08a3e ffffff", "d8c8a8 ffffff ffffff"], shoes=["f0569a ffffff ffffff", "23262e f2c33c ffffff"])

CAST = dict(tourist=tourist, cook=cook, clerk=clerk, director=director, grandpa=grandpa, grandma=grandma, skater=skater, student=student, boy=boy, girl=girl,
            wheels=wheels, sweeper=sweeper, police=police, policewoman=policewoman, fan=fan, fanwoman=fanwoman, uncle=uncle, courier=courier, runner=runner, musician=musician,
            bigman=bigman, bigwoman=bigwoman, neighbor=neighbor, neighborwoman=neighborwoman)
