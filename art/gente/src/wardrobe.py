"""Clothes, hair and accessories built around a Figure."""
import numpy as np
from shape import *
from figure import *
from sculpt import Piece

TORSO = ["hips", "spine", "chest", "armL", "armR"]
ARMS = ["armL", "foreL", "handL", "armR", "foreR", "handR"]
LEG = ["hips", "thighL", "shinL", "footL", "thighR", "shinR", "footR"]

# --- cloth paint -----------------------------------------------------------
def folds(ink, p, seed=0, amount=.22, scale=9.0, stretch=(1, .55, 1)):
    """Hand painted looking creases: thin dark valleys with a lighter side."""
    q = p * np.array(stretch, dtype=np.float32) * scale
    w = waves(q + .35 * waves(q * .7, seed + 9)[:, None], seed)
    valley = 1 - step(.0, .26, np.abs(w))
    ink.shade *= 1 - amount * valley + amount * .45 * step(.26, .7, w)

def creases(ink, p, at, radius, axis, amount=.3, count=5, seed=0, radial=True):
    """Rings of creases around a joint."""
    axis = unit(axis)
    q = p - at
    h = q @ axis
    out = norm(q - h[:, None] * axis) / (radius * 2.0)
    near = np.exp(-(h / radius) ** 2) * (np.exp(-out ** 4) if radial else 1)
    w = np.sin(h / radius * count * 1.6 + 1.3 * waves(p * 14, seed) + (q[:, 0] + q[:, 2]) * 9)
    ink.shade *= 1 - amount * near * step(.35, 1, w) + amount * .4 * near * step(.5, 1, -w)

def seam(ink, d, width=.0022, depth=.4):
    ink.shade *= 1 - depth * (1 - step(width * .5, width * 1.4, np.abs(d)))

def stitch(ink, d, along, width=.0018):
    ink.second = over(ink.second, .7 * (1 - step(width * .5, width * 1.4, np.abs(d))) * (np.sin(along * 700) > -.3))

def cylinder(fig, p):
    """Texture-like coordinates around the torso and sleeves, in metres."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    return np.where(np.abs(x) > .19 * fig.k, z + .3, x * (1 + .35 * np.abs(z) / .12)), y

def plaid(ink, p, size=.062):
    u, v = p[:, 0] + p[:, 2] * .92, p[:, 1]
    a, b = np.abs((u / size) % 1 - .5) < .24, np.abs((v / size) % 1 - .5) < .24
    ink.second = over(ink.second, .52 * a + .48 * b)
    thin = (np.abs((u / size + .5) % 1 - .5) < .035) | (np.abs((v / size + .5) % 1 - .5) < .035)
    ink.accent = over(ink.accent, .55 * thin)

def stripes(ink, p, size=.05, share=.45, upright=False):
    u = (p[:, 0] + p[:, 2] * .8 if upright else p[:, 1]) / size
    ink.second = over(ink.second, 1 - step(share / 2 - .04, share / 2 + .04, np.abs(u % 1 - .5)))

def flat_to(way, n):
    """In-surface components of a vector."""
    up = np.array([0, 1, 0]) - n * n[:, 1:2]
    up /= np.maximum(norm(up), 1e-3)[:, None]
    across = np.cross(up, n)
    return (way * across).sum(-1), (way * up).sum(-1), np.abs((way * n).sum(-1))

def flowers(ink, p, n, size=.085, seed=1, petals=5, leaves=True):
    """Blossoms and leaves scattered over the cloth."""
    d, e, who, way = cells(p / size, seed, True)
    x, y, off = flat_to(way, n)
    r, a = np.hypot(x, y), np.arctan2(y, x)
    r = r + np.maximum(0, off - .30)
    petal = .27 + .10 * np.cos(a * petals + who * 6.28)
    bloom = 1 - step(petal - .03, petal + .03, r)
    ink.second = over(ink.second, bloom)
    ink.accent = over(ink.accent, 1 - step(.07, .10, r))
    ink.shade *= 1 - .16 * bloom * step(.6, 1, np.cos(a * petals + who * 6.28 + np.pi)) * (r > .1)
    if leaves:
        d, e, who, way = cells(p / size + 3.7, seed + 7, True)
        x, y, off = flat_to(way, n)
        c, s_ = np.cos(who * 6.28), np.sin(who * 6.28)
        u, v = x * c + y * s_, y * c - x * s_
        leaf = (1 - step(.9, 1.1, np.sqrt((u / .34) ** 2 + (v / (.12 * np.maximum(.05, 1 - u * u * 6))) ** 2) + np.maximum(0, off - .3) * 4)) * (1 - bloom)
        ink.shade *= 1 - .34 * leaf

def palms(ink, p, n, size=.13, seed=2):
    """Broad leaves for a beach shirt."""
    d, e, who, way = cells(p / size, seed, True)
    x, y, off = flat_to(way, n)
    r, a = np.hypot(x, y), np.arctan2(y, x) + who * 6.28
    reach = .52 * np.abs(np.cos(a * 3.5)) ** .6 * (.75 + .25 * np.cos(a))
    leaf = (1 - step(-.03, .03, r - reach + np.maximum(0, off - .3)))
    ink.second = over(ink.second, leaf * (who > .35))
    ink.accent = over(ink.accent, leaf * (who <= .35))

def dots(ink, p, n, size=.045, seed=3, r=.26):
    d, e, who, way = cells(p / size, seed, True)
    x, y, off = flat_to(way, n)
    ink.second = over(ink.second, (1 - step(r - .05, r + .05, np.hypot(x, y))) * (off < .4))

def denim(ink, p, seed=4):
    ink.shade *= 1 + .10 * (value(p * np.array([420, 60, 420]), seed) - .5)
    ink.shade *= 1 + .12 * (value(p * 26, seed) - .5)

def knit(ink, p):
    ink.shade *= 1 - .10 * (np.sin(p[:, 1] * 900) > .2)

def logo(ink, fig, p, n, kind, size=.075, y=.68, x=0.0):
    """Original chest prints, only on the front."""
    k = fig.k
    u, v = (p[:, 0] - x * k) / (size * k), (p[:, 1] - fig.at(y)) / (size * k)
    f = (n[:, 2] > .1) * (p[:, 2] > 0)
    r = np.sqrt(u * u + v * v)
    if kind == "sun":
        ray = np.cos(np.arctan2(v, u) * 12) > .1
        m = (r < .5) | ((r < .95) & (r > .6) & ray)
        ink.second = over(ink.second, m * f)
        ink.accent = over(ink.accent, (r < .34) * f)
    elif kind == "bolt":
        m = (np.abs(u + .35 * v - .25 * np.sign(v)) < .30 - .22 * np.abs(v)) & (np.abs(v) < 1.1)
        ink.second = over(ink.second, (r < 1.05) * f)
        ink.accent = over(ink.accent, m * f)
    elif kind == "city":
        h = np.floor((u + 1.2) * 3.2)
        top = .1 + .75 * np.abs(np.sin(h * 2.7 + 1))
        m = (np.abs(u) < 1.15) & (v > -.75) & (v < top)
        win = ((u * 9.6) % 1 > .55) & ((v * 7) % 1 > .5)
        ink.second = over(ink.second, m * f)
        ink.accent = over(ink.accent, m * win * f)
    elif kind == "number":
        m = ((np.abs(np.abs(u - .45) - .22) < .09) & (np.abs(v) < .75)) | ((np.abs(np.abs(v) - .66) < .1) & (np.abs(u - .45) < .3)) | ((np.abs(u + .4) < .10) & (np.abs(v) < .75))
        ink.accent = over(ink.accent, m * f)
    elif kind == "waves":
        m = (np.abs(v - .16 * np.sin(u * 6) - np.round(v / .42) * .42) < .10) & (r < 1)
        ink.second = over(ink.second, m * f)
        ink.accent = over(ink.accent, (np.abs(r - 1.05) < .08) * f)

def elbows(ink, fig, p, amount=.26):
    for n, _ in SIDES:
        creases(ink, p, fig.J["fore" + n], .06 * fig.k, fig.J["hand" + n] - fig.J["arm" + n], amount, 5, 3)
        creases(ink, p, fig.J["arm" + n] + V(0, -.05, 0) * fig.k, .06 * fig.k, fig.J["fore" + n] - fig.J["arm" + n], amount * .8, 4, 5)

def knees(ink, fig, p, amount=.30):
    for n, _ in SIDES:
        side = np.exp(-((p[:, 0] - fig.J["shin" + n][0]) / (.11 * fig.k)) ** 4)
        back = Ink(len(p))
        creases(back, p, fig.J["shin" + n], .07 * fig.k, fig.J["foot" + n] - fig.J["thigh" + n], amount, 5, 7)
        creases(back, p, fig.J["foot" + n] + V(0, .04, 0), .06 * fig.k, fig.J["foot" + n] - fig.J["shin" + n], amount, 4, 8)
        ink.shade *= 1 + (back.shade - 1) * side

# --- garments --------------------------------------------------------------
def neckhole(fig, wide=.074, deep=.045, back=.0, v=0.0):
    """Tool that opens a collar; v pulls the front down to a point."""
    k = fig.k
    y = fig.shoulder_y + .055 * k
    def f(p):
        x, h, z = p[:, 0], p[:, 1] - y, p[:, 2] + .018 * k
        front = np.clip(z / (.09 * k), 0, 1)
        reach = deep * k * front + (back - .030) * k * (1 - front)
        point = v * k * front
        w = wide * k * np.clip(1 + (h + reach) / max(point, 1e-3), 0.02, 1) if v else wide * k
        r = np.sqrt(x * x + (z * .92) ** 2 * (np.abs(x) < 9)) if not v else np.abs(x) + np.maximum(0, -z - .06 * k)
        return np.maximum(r - w, -(h + reach + point))
    return f

def collar(fig, tall=.018, wide=.074, drop=.030):
    k = fig.k
    c = V(0, fig.shoulder_y + .066 * k, -.014 * k)
    band = ring(c, (0, 1, .30), wide * k, .012 * k, 1.0 + tall / .012)
    flaps = [box(c + V(m * .040, -.012, .066) * k, V(.026, .024, .006) * k, .004 * k, turn(x=-28, y=m * 24, z=m * 18)) for m in (1, -1)]
    return union(carve(.003, band, box(c + V(0, 0, .09) * k, V(.012, .08, .04) * k, .002)), *flaps)

def placket(ink, fig, p, n, low=-.2, high=1.2, buttons=True, tone="accent"):
    front = (n[:, 2] > .1) & (p[:, 1] > fig.at(low)) & (p[:, 1] < fig.at(high))
    seam(ink, np.where(front, np.abs(p[:, 0]) - .014 * fig.k, 9), .002, .35)
    if buttons:
        v = ((p[:, 1] - fig.at(.05)) / (.078 * fig.k) % 1 - .5) * .078 * fig.k
        dot = front * (1 - step(.004, .0062, np.hypot(p[:, 0], v)))
        setattr(ink, tone, over(getattr(ink, tone), dot))

def shirt(fig, off=.010, hem=-.06, sleeve=.75, flare=.012, hang=.8, wide=1.0, region=TOP, tris=860, paint=None, open=None,
          neck=(.074, .045), v=0.0, name="shirt", high=1.14, tilt=0.0, bust=1.0, ease=.012, extra=None):
    k = fig.k
    seat = fig.seat((off + .008) * k) + [fig.leg(n, (off + .014) * k, end=.3) for n, _ in SIDES] if hem < .06 and not fig.drop else []
    body = [*seat, fig.torso(off * k, low=hem - .1, high=high, hang=hang, hem=wide, bust=bust, ease=ease * k), *fig.yoke(off * k * .8)]
    if sleeve:
        body += [fig.sleeve(n, off * k * 1.05, end=sleeve, flare=flare * k) for n, _ in SIDES]
    f = smooth(.035 * k, *body)
    f = both(f, above(fig.at(hem), slope=tilt))
    if sleeve:
        j = fig.J
        cuts = []
        for n, _ in SIDES:
            a, b = ("arm", "fore") if sleeve <= 1 else ("fore", "hand")
            axis = unit(j[b + n] - j[a + n])
            end = j[a + n] + (j[b + n] - j[a + n]) * (sleeve if sleeve <= 1 else sleeve - 1)
            cuts.append((axis, end))
        g = f
        def f(p, g=g, cuts=cuts):
            d = g(p)
            for axis, end in cuts:
                h = (p - end) @ axis
                d = np.where(norm(p - end) < .16 * k + .05, np.maximum(d, h), d)
            return d
    tools = [neckhole(fig, *neck, v=v)]
    if open is not None:
        tools.append(open)
    f = carve(.004, f, *tools)
    if extra is not None:
        f = union(f, extra)
    bones = ["hips", "spine", "chest", "armL", "armR"] + (["foreL", "foreR"] if sleeve > .8 else [])
    def ink(i, p, n):
        folds(i, p, 2, .09, 6)
        folds(i, p, 5, .05, 13)
        creases(i, p, V(0, fig.at(.22), 0), .07 * k, (0, 1, .0), .13, 3, 2, False)
        elbows(i, fig, p)
        seam(i, p[:, 1] - fig.at(hem) - .018)
        if paint:
            paint(i, p, n)
    return Piece(name, f, region, bones, tris, .0055 * max(.75, k), ink, soft=.05 * k)

def zipper(fig, width=.0, curve_=.0, top=.95):
    """Front opening of a jacket: half width at the hem and extra flare upwards."""
    k = fig.k
    def f(p):
        u = (p[:, 1] - fig.hip_y) / fig.T
        w = (width + curve_ * np.clip(u, -.2, 1.1) ** 2) * k
        return np.maximum(np.abs(p[:, 0]) - w, -p[:, 2] + .0)
    return f

def trousers(fig, off=.007, end=1.98, wide=0.0, waist=.20, cuff=None, region=LEGS, tris=700, paint=None, name="trousers", kind="cloth", top=None):
    k = fig.k
    pelvis = fig.torso(off * k * .8, low=-.12, high=waist, bust=0)
    legs = [fig.leg(n, off * k, end=end, wide=wide * k, cuff=cuff) for n, _ in SIDES]
    f = smooth(.030 * k, pelvis, smooth(.012 * k, *legs), *fig.seat(off * k * .5))
    f = both(f, below(fig.at(waist)))
    j = fig.J
    def ink(i, p, n):
        folds(i, p, 11, .08, 7, (1, .7, 1))
        if end > 1.1:
            knees(i, fig, p)
        low = fig.at(.0)
        near = np.exp(-((p[:, 1] - low) / (.09 * k)) ** 2) * (n[:, 2] > -.2)
        fan = np.sin(np.arctan2(p[:, 1] - low - .02, np.abs(p[:, 0]) + .01) * 9)
        i.shade *= 1 - .20 * near * step(.3, 1, fan)
        seam(i, p[:, 1] - fig.at(waist) + .038 * k)
        front = n[:, 2] > .15
        seam(i, np.where(front & (p[:, 1] > low - .01) & (p[:, 1] < fig.at(waist) - .038 * k), p[:, 0], 9))
        if kind == "denim":
            denim(i, p)
            i.shade *= 1 + .30 * np.exp(-(norm((p - j["shinL"]) * V(1, .45, 0)) / (.05 * k)) ** 2) * front
            i.shade *= 1 + .30 * np.exp(-(norm((p - j["shinR"]) * V(1, .45, 0)) / (.05 * k)) ** 2) * front
            i.shade *= 1 + .22 * np.exp(-(norm((p - (j["thighL"] + (j["shinL"] - j["thighL"]) * .45)) * V(1, .35, 0)) / (.05 * k)) ** 2) * front
            i.shade *= 1 + .22 * np.exp(-(norm((p - (j["thighR"] + (j["shinR"] - j["thighR"]) * .45)) * V(1, .35, 0)) / (.05 * k)) ** 2) * front
            stitch(i, np.where(np.abs(n[:, 0]) > .6, p[:, 2] + .012 * k, 9), p[:, 1])
        pocket = np.abs(p[:, 0]) - (.075 + .55 * np.clip(fig.at(waist) - .05 * k - p[:, 1], 0, .09)) * k
        seam(i, np.where(front & (p[:, 1] < fig.at(waist) - .04 * k) & (p[:, 1] > fig.at(waist) - .14 * k), pocket, 9), .003)
        rear = (n[:, 2] < -.2)
        bx, by = np.abs(np.abs(p[:, 0]) - .075 * k) - .042 * k, np.abs(p[:, 1] - fig.at(.05)) - .048 * k
        seam(i, np.where(rear, np.maximum(bx, by), 9), .0026)
        if paint:
            paint(i, p, n)
    return Piece(name, f, region, LEG, tris, .0055 * max(.75, k), ink, soft=.06 * k)

def skirt(fig, hem=1.0, waist=.24, off=.012, flare=.10, region=LEGS, tris=420, paint=None, pleats=0, name="skirt"):
    """hem counts down the leg: 0 hip, 1 knee, 2 ankle."""
    k = fig.k
    j = fig.J
    y = j["thighL"][1] + (j["shinL"][1] - j["thighL"][1]) * min(hem, 1) + (j["footL"][1] - j["shinL"][1]) * max(0, hem - 1)
    top = fig.at(waist)
    def grown(c):
        def g(h):
            u = np.maximum((h - fig.hip_y) / fig.T, -.03)
            return c(u) + off * k + flare * k * np.clip((fig.hip_y - h) / .45 / k, 0, 2)
        return g
    f = loft(grown(fig.side), grown(fig.front), grown(fig.back), power=2.1, low=y, high=top)
    if pleats:
        g = f
        f = lambda p: g(p) + .010 * k * np.sin(np.arctan2(p[:, 2], p[:, 0]) * pleats) * np.clip((top - p[:, 1]) / (top - y), 0, 1)
    def ink(i, p, n):
        a = np.arctan2(p[:, 2], p[:, 0])
        t = np.clip((top - p[:, 1]) / (top - y), 0, 1)
        i.shade *= 1 - .22 * t * step(.2, 1, np.sin(a * (pleats or 9) + 2 * waves(p * 3, 4)))
        i.shade *= 1 + .10 * t * step(.2, 1, -np.sin(a * (pleats or 9) + 2 * waves(p * 3, 4)))
        seam(i, p[:, 1] - y - .016)
        if paint:
            paint(i, p, n)
    return Piece(name, f, region, ["hips", "thighL", "shinL", "thighR", "shinR"] if hem > 1 else ["hips", "thighL", "thighR"], tris, .006, ink, soft=.10 * k)

def skin_head(fig, tris=900):
    return Piece("head", smooth(.012, fig.skull(), fig.neck()), SKIN, ["head", "chest"], tris, .0036 * min(1, fig.hh / .238), fig.paint_head, density=2.6, soft=.05)

def skin_arms(fig, start=.55, tris=330, grip=.25, paint=None):
    parts = []
    for n, _ in SIDES:
        parts.append(smooth(.012, fig.sleeve(n, 0, start=start) if start < 1 else fig.sleeve(n, 0, start=.9), fig.hand(n, grip)))
    def ink(i, p, n):
        for m, _ in SIDES:
            d = unit(fig.J["hand" + m] - fig.J["fore" + m])
            h = (p - fig.J["hand" + m]) @ d / fig.k
            near = norm(p - fig.J["hand" + m]) < .25 * fig.k
            i.warm = over(i.warm, near * (.22 * step(.085, .10, h) + .28 * step(.15, .17, h)))
            i.warm = over(i.warm, .22 * np.exp(-(norm(p - fig.J["fore" + m]) / (.045 * fig.k)) ** 2))
        i.shade *= 1 - .06 * step(.0, .5, waves(p * 12, 2))
        if paint:
            paint(i, p, n)
    return Piece("arms", union(*parts), SKIN, ARMS, tris, .0036, ink, density=1.25, soft=.03 * fig.k)

def skin_legs(fig, start=.35, tris=240, end=2.0):
    f = union(*[fig.leg(n, 0, start=start, end=end) for n, _ in SIDES])
    def ink(i, p, n):
        for m, _ in SIDES:
            kn = fig.J["shin" + m]
            i.warm = over(i.warm, .26 * np.exp(-(norm(p - kn - V(0, 0, .04)) / (.05 * fig.k)) ** 2))
            i.shade *= 1 - .12 * np.exp(-(norm((p - kn) * V(1, 1, 0) + V(0, .055 * fig.k, 0)) / (.030 * fig.k)) ** 2) * (n[:, 2] > 0)
    return Piece("legs", f, SKIN, LEG, tris, .0045, ink, soft=.05 * fig.k)

def foot_frame(fig, n):
    m = 1 if n == "L" else -1
    a = fig.J["foot" + n]
    return turn(y=m * 9), V(a[0], a[1] - .085 * fig.k, a[2])

def shoes(fig, kind="sneaker", tris=360, high=False, paint=None):
    """The sole is the accent colour of the same piece."""
    k = fig.k * (0.92 if fig.sex == "f" else 1.0) * min(1.12, .238 / .238 * max(1, fig.hh / .238 / fig.k * .78))
    parts, soles = [], []
    for n, m in SIDES:
        rot, o = foot_frame(fig, n)
        w = lambda *v: tuple(o + rot @ (V(*v) * k))
        slim = {"sneaker": 1.0, "boot": 1.05, "social": .9, "flat": .84, "sandal": .92}[kind]
        up = [ell(w(0, .050, -.040), V(.037 * slim, .045, .046) * k, rot), cone(w(0, .052, -.02), w(0, .040, .085), .036 * slim * k, .038 * slim * k),
              ell(w(0, .036, .118), V(.047 * slim, .034, .068 if kind != "social" else .082) * k, rot)]
        if kind != "flat" and kind != "sandal":
            up.append(cone(w(0, .06, -.028), w(0, .125 if high or kind == "boot" else .084, -.022), .040 * k, .043 * k))
        top = smooth(.024 * k, *up)
        thick = {"sneaker": .026, "boot": .030, "social": .016, "flat": .010, "sandal": .018}[kind] * k
        base = smooth(.02 * k, cone(w(0, .02, -.040), w(0, .02, .02), .043 * slim * k, .040 * slim * k), cone(w(0, .02, .02), w(.003 * m, .02, .125), .040 * slim * k, .050 * slim * k))
        sole = both(lambda p, b=base: np.where(True, b(p * np.array([1, 0, 1], dtype=np.float32) + np.array([0, 1, 0], dtype=np.float32) * (o[1] + .02 * k)), 0), below(o[1] + thick), above(o[1]))
        parts.append(smooth(.004, both(top, above(o[1] + .004)), sole))
        soles.append((o, rot, thick))
    f = union(*parts)
    def ink(i, p, n):
        for (o, rot, thick), (_, m) in zip(soles, SIDES):
            mine = p[:, 0] * m > 0
            q = ((p - o) @ rot) / k
            low = p[:, 1] - o[1] - thick
            i.accent = np.where(mine, over(i.accent, 1 - step(-.002, .002, low)), i.accent)
            i.shade = np.where(mine, i.shade * (1 - .4 * (1 - step(.001, .004, np.abs(low)))), i.shade)
            if kind == "sneaker" or kind == "boot":
                tongue = (np.abs(q[:, 0]) < .017) & (q[:, 2] > -.0) & (q[:, 2] < .092) & (q[:, 1] > .045)
                lace = tongue & (np.sin(q[:, 2] * 330) > .1)
                i.accent = np.where(mine & lace, 1, i.accent)
                i.shade = np.where(mine & tongue & ~lace, i.shade * .7, i.shade)
                toe = q[:, 2] > .128 + .2 * np.abs(q[:, 0])
                i.accent = np.where(mine & toe & (q[:, 1] < .045) & (kind == "sneaker"), 1, i.accent)
                swoop = np.abs(q[:, 1] - .036 - .28 * np.clip(.045 - q[:, 2], 0, .09)) < .007
                i.second = np.where(mine & swoop & (np.abs(q[:, 0]) > .024) & (q[:, 2] < .07) & (q[:, 2] > -.05), 1, i.second)
            if kind == "sandal":
                strap = (np.abs(q[:, 2] - .075 + .55 * np.abs(q[:, 0])) < .011) & (q[:, 1] > .03)
                i.second = np.where(mine & (low > .002) & ~strap, 1, i.second)
                if True:
                    i.warm = np.where(mine & (low > .002) & ~strap, over(i.warm, .1 + .25 * (q[:, 2] > .15)), i.warm)
                    toes = (np.abs((q[:, 0] / .019) % 1 - .0) < .09) & (q[:, 2] > .135)
                    i.shade = np.where(mine & toes, i.shade * .6, i.shade)
        if paint:
            paint(i, p, n)
    return Piece("shoes", f, SHOES, ["footL", "footR"] + (["shinL", "shinR"] if high or kind == "boot" else []), tris, .0042, ink, density=1.1, soft=.03)

def socks(fig, top=1.55, tris=110, off=.005, paint=None):
    f = union(*[fig.leg(n, off, start=.9, end=2.0) for n, _ in SIDES])
    y = fig.J["shinL"][1] + (fig.J["footL"][1] - fig.J["shinL"][1]) * (top - 1)
    def ink(i, p, n):
        knit(i, p)
        band = np.abs(p[:, 1] - y + .03) < .006
        i.second = over(i.second, band | (np.abs(p[:, 1] - y + .05) < .006))
        if paint:
            paint(i, p, n)
    return Piece("socks", both(f, below(y)), EXTRA, ["shinL", "footL", "shinR", "footR"], tris, .005, ink, soft=.05)

# --- hair and hats (head coordinates) ---------------------------------------
def scalp(grow_=.03, line=.31, drop=.62, side=.0, nape=-.30, burn=-.02):
    """Shell over the skull with a hairline: line is the forehead height."""
    shell = smooth(.06, ell((0, .125, -.05), (.325 + grow_, .375 + grow_, .405 + grow_)), ell((0, -.09, -.10), (.262 + grow_, .27, .29 + grow_)))
    def f(p):
        x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        edge = line - .30 * np.clip(x - .15, 0, 1) - drop * 1.15 * np.clip(.19 - z, 0, 1) ** 1.2
        edge = np.maximum(edge, np.where(z > -.02, burn, nape + .9 * np.clip(z + .20, 0, 1)))
        return np.maximum(shell(p), (edge - y) * .75)
    return f

def strands(ink, q, scale=60, amount=.30, flow=(1, .12, 1), seed=1):
    w = value(q * np.array(flow) * scale, seed)
    ink.shade *= 1 - amount * step(.45, .1, w) + amount * .6 * step(.62, .95, w)

def hair(fig, f, tris=420, paint=None, voxel=.0042, bones=("head",), soft=.05, flow=(1, .12, 1), region=HAIR, name="hair", density=1.4):
    def ink(i, p, n):
        q = fig.local(p)
        strands(i, q, flow=flow)
        i.shade *= .92 + .22 * step(.1, .5, q[:, 1])
        if paint:
            paint(i, p, n)
    return Piece(name, fig.scaled(f), region, list(bones), tris, voxel, ink, density=density, soft=soft)

def cap(fig, back=False, tris=260, paint=None, deep=.10, brim=.30):
    s = -1 if back else 1
    dome = ell((0, .155, -.055), (.392, .400, .478))
    f = both(dome, above(deep + .01, slope=.10 * s))
    peak = ell((0, deep + .10, s * .36), (.27, .10, brim))
    f = smooth(.012, f, both(peak, grow(ell((0, deep + .075, s * .36), (.4, .10, .5)), 0), lambda p: -(grow(ell((0, deep + .045, s * .36), (.4, .10, .55)), 0))(p), lambda p: .24 - s * p[:, 2]))
    def ink(i, p, n):
        q = fig.local(p)
        a = np.arctan2(q[:, 0], q[:, 2])
        seam(i, np.where(q[:, 1] > .2, ((a / (np.pi / 3) + .5) % 1 - .5) * .1, 9), .0025, .3)
        under = (s * q[:, 2] > .30) & (n[:, 1] < -.2)
        i.shade *= 1 - .3 * under
        i.second = over(i.second, (s * q[:, 2] > .375) & (q[:, 1] < deep + .125))
        if paint:
            paint(i, p, n)
    return Piece("cap", fig.scaled(f), EXTRA, ["head"], tris, .0045, ink, density=1.2)

def glasses(fig, dark=False, tris=170, size=1.0, round_=False):
    parts = []
    for m in (1, -1):
        r = (.088 * size, .062 * size if not round_ else .082 * size)
        lens = lambda p, m=m, r=r: ((np.abs((p[:, 0] - m * .135) / r[0]) ** (2 if round_ else 3.2) + np.abs((p[:, 1] - .012) / r[1]) ** (2 if round_ else 3.2)) ** (1 / (2 if round_ else 3.2)) - 1) * min(r)
        z = lambda p: np.abs(p[:, 2] - .425 + .32 * p[:, 0] ** 2 * 4) - .012
        if dark:
            parts.append(lambda p, l=lens: np.maximum(l(p), z(p)))
        else:
            parts.append(lambda p, l=lens: np.maximum(np.abs(l(p)) - .012, z(p)))
        parts.append(cone((m * .215, .03, .36), (m * .335, .03, -.03), .014))
    parts.append(cone((-.05, .03, .43), (.05, .03, .43), .012))
    return Piece("glasses", fig.scaled(union(*parts)), GEAR, ["head"], tris, .0022, None, density=.8)

def drape(points, clothes, lift=.004, closed=False):
    """Lays a strap over the clothes: the path is pushed out until it rests on them."""
    f = union(*[c.shape for c in clothes])
    path = []
    for a, b in zip(points, points[1:]):
        path += [a + (b - a) * t for t in np.arange(5) / 5]
    path = np.array(path + [points[-1]], dtype=np.float32)
    ends = path[[0, -1]].copy()
    for _ in range(14):
        d = f(path)
        g = np.stack([f(path + e) - f(path - e) for e in np.eye(3, dtype=np.float32) * .004], -1)
        g /= np.maximum(norm(g), 1e-6)[:, None]
        path += g * np.clip(lift - d, -.004, .03)[:, None]
        path[1:-1] = path[1:-1] * .6 + (path[:-2] + path[2:]) * .2
        path[[0, -1]] = ends
    d = f(path)
    path[1:-1] += (g * np.maximum(0, lift - d)[:, None])[1:-1]
    return path

def strap(path, r):
    return union(*[cone(a, b, r) for a, b in zip(path, path[1:])])

# --- bags ------------------------------------------------------------------
def backpack(fig, clothes, tris=280, size=(.145, .20, .075), y=.60, paint=None, region=GEAR):
    k = fig.k
    back = np.array([[0, fig.at(y), -z] for z in np.arange(.02, .4, .004)], dtype=np.float32)
    skin = back[np.argmax(union(*[c.shape for c in clothes])(back) > .002)][2]
    c = V(0, fig.at(y), skin - size[2] * k)
    f = smooth(.02 * k, box(c, V(*size) * k, .045 * k), box(c + V(0, -.06, -size[2]) * k, V(size[0] * .8, size[1] * .5, .035) * k, .025 * k))
    straps = []
    for m in (1, -1):
        pts = [c + V(m * .080, size[1] * .85, size[2] * .8) * k, V(m * .095 * k, fig.shoulder_y + .10 * k, -.02 * k), V(m * .105 * k, fig.at(.78), .12 * k),
               V(m * .125 * k, fig.at(.52), .12 * k), V(m * .18 * k, fig.at(.40), .0), c + V(m * .10, -size[1] * .75, size[2] * .8) * k]
        straps.append(strap(drape(pts, clothes), .015 * k))
    f = union(f, *straps)
    def ink(i, p, n):
        rear = p[:, 2] < c[2] - .01
        seam(i, np.where(p[:, 2] < c[2] + size[2] * k, np.abs(p[:, 1] - c[1]) - size[1] * .55 * k, 9), .004)
        i.second = over(i.second, rear & (np.abs(p[:, 1] - c[1] + .06 * k) < size[1] * .42 * k) & (np.abs(p[:, 0]) < size[0] * .7 * k))
        if paint:
            paint(i, p, n)
    return Piece("backpack", f, region, ["chest", "spine"], tris, .006, ink, soft=.12)

def sling(fig, clothes, side=1, tris=190, size=(.05, .085, .11), y=.02):
    """Shoulder bag resting on the hip, strap across the chest."""
    k = fig.k
    row = np.array([[side * x, fig.at(y), .02] for x in np.arange(.02, .4, .004)], dtype=np.float32)
    hip = abs(row[np.argmax(union(*[c.shape for c in clothes])(row) > .002)][0])
    c = V(side * (hip + size[0] * k), fig.at(y), .02)
    pts = [c + V(0, size[1], .06) * k, V(side * .115 * k, fig.at(.36), .13 * k), V(0, fig.at(.72), .13 * k), V(-side * .10 * k, fig.shoulder_y + .10 * k, -.02),
           V(-side * .05 * k, fig.at(.78), -.13 * k), V(side * .10 * k, fig.at(.36), -.13 * k), c + V(0, size[1], -.06) * k]
    f = [box(c, V(*size) * k, .022 * k), strap(drape(pts, clothes, .003), .0085 * k)]
    def ink(i, p, n):
        seam(i, np.where(np.abs(p[:, 0]) > hip, p[:, 1] - c[1] - .01, 9), .004)
        i.accent = over(i.accent, norm(p - c - V(side * size[0], 0, 0)) < .016 * k)
    return Piece("bag", union(*f), GEAR, ["hips", "spine", "chest"], tris, .0055, ink, soft=.08)

def tote(fig, tris=170, size=(.045, .13, .13)):
    """Market bag hanging from the left hand; it swings on the prop bone."""
    k = fig.k
    h = fig.J["handL"] + unit(fig.J["handL"] - fig.J["foreL"]) * .085 * k
    fig.J["prop"] = h
    c = h + V(0, -(.16 + size[1]), 0) * k
    f = [box(c, V(*size) * k, .02 * k)]
    for z in (.07, -.07):
        f.append(cone(h + V(0, 0, z * .25) * k, c + V(0, size[1], z) * k, .007 * k))
    def ink(i, p, n_):
        stripes(i, p, .05 * k, .5)
        folds(i, p, 3, .2, 9)
    return Piece("tote", union(*f), GEAR, ["prop"], tris, .006, ink)
