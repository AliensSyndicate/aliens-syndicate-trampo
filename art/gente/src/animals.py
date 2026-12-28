"""Dogs, cat and pigeon. Same tools and the same shader as the people."""
import numpy as np
from shape import *
from figure import *
from wardrobe import seam, strands
from sculpt import Piece

BEAST = ["hips", "chest", "neck", "head", "tail", "tail2", "armL", "foreL", "armR", "foreR", "thighL", "shinL", "hockL", "thighR", "shinR", "hockR"]
BIRD = ["hips", "neck", "head", "tail", "wingL", "tipL", "wingR", "tipR", "legL", "footL", "legR", "footR"]

def beast(k=1.0, long=1.0, leg=1.0, slim=1.0, head=1.0, muzzle=1.0, ears="flop", tail="up", fluffy=0.0, name="dog", collar=False, cat=False):
    y = .42 * k * leg
    w = .066 * k * slim
    j = dict(hips=V(0, y + .03 * k, -.20 * k * long), chest=V(0, y + .02 * k, .10 * k * long), neck=V(0, y + .06 * k, .22 * k * long), head=V(0, y + .19 * k, .33 * k * long))
    j["tail"] = V(0, y + .06 * k, -.285 * k * long)
    ends = {}
    for n, m in SIDES:
        j["arm" + n] = V(m * w, y - .02 * k, .16 * k * long); j["fore" + n] = V(m * w * 1.05, y * .58, .135 * k * long)
        ends["fore" + n] = V(m * w * 1.05, .02 * k, .165 * k * long)
        j["thigh" + n] = V(m * w, y, -.20 * k * long); j["shin" + n] = V(m * w * 1.15, y * .62, -.135 * k * long)
        j["hock" + n] = V(m * w * 1.15, y * .33, -.265 * k * long); ends["hock" + n] = V(m * w * 1.15, .02 * k, -.225 * k * long)
    r = k * slim
    h = j["head"]
    hk = k * head
    trunk = smooth(.05 * k, ell(j["chest"] + V(0, -.035, .06) * k, V(.105, .135, .15) * r), ell((j["hips"] + j["chest"]) / 2 + V(0, .0, 0), V(.090 * r, .098 * r, .19 * k * long)), ell(j["hips"] + V(0, -.02, 0) * k, V(.092, .110, .12) * r),
                   cone(j["neck"], h + V(0, -.01, -.01) * k, .078 * r, .058 * r))
    legs = []
    for n, m in SIDES:
        a, b, c = j["arm" + n], j["fore" + n], ends["fore" + n]
        legs.append(smooth(.015 * k, cone(a, b, .052 * r, .032 * r), cone(b, c + V(0, .02, 0) * k, .030 * r, .021 * r), ell(c + V(0, .008, .018) * k, V(.027, .022, .040) * r)))
        a, b, c, d = j["thigh" + n], j["shin" + n], j["hock" + n], ends["hock" + n]
        legs.append(smooth(.015 * k, cone(a, b, .072 * r, .042 * r), cone(b, c, .038 * r, .021 * r), cone(c, d + V(0, .02, 0) * k, .021 * r, .019 * r), ell(d + V(0, .008, .022) * k, V(.026, .022, .040) * r)))
    body = smooth(.02 * k, trunk, *legs)
    root = j["tail"]
    if tail == "up":
        pts = [root, root + V(0, .055, -.075) * k, root + V(0, .135, -.105) * k, root + V(0, .205, -.075) * k]
        rad = (.026, .024, .019, .012)
    elif tail == "long":
        pts = [root, root + V(0, .06, -.13) * k, root + V(0, .19, -.20) * k, root + V(0, .33, -.17) * k]
        rad = (.024, .021, .020, .015)
    else:
        pts = [root, root + V(0, .05, -.04) * k, root + V(0, .10, -.05) * k, root + V(0, .13, -.04) * k]
        rad = (.03, .035, .045, .05)
    j["tail2"] = pts[1]; ends["tail2"] = pts[3]
    body = smooth(.015 * k, body, *[cone(a, b, x * r, z * r) for a, b, x, z in zip(pts, pts[1:], rad, rad[1:])])
    face = smooth(.028 * hk, ell(h + V(0, .030, .035) * hk, V(.071, .066, .080) * hk), cone(h + V(0, .005, .09) * hk, h + V(0, -.008, .09 + .095 * muzzle) * hk, .044 * hk, (.031 if not cat else .034) * hk))
    face = smooth(.012 * hk, face, ell(h + V(0, .008, .105 + .110 * muzzle) * hk, V(.016, .013, .012) * hk), *[ell(h + V(m * .036, .045, .085) * hk, V(.017, .017, .017) * hk) for m in (1, -1)])
    parts = []
    for m in (1, -1):
        if ears == "flop":
            parts.append(smooth(.01 * hk, ell(h + V(m * .062, .068, .010) * hk, V(.032, .026, .030) * hk), ell(h + V(m * .082, .030, .022) * hk, V(.013, .050, .032) * hk, turn(z=m * 14))))
        elif ears == "point":
            parts.append(both(cone(h + V(m * .042, .070, .005) * hk, h + V(m * .060, .150, -.004) * hk, .034 * hk, .004 * hk), lambda p, z=h[2] + .012 * hk: np.abs(p[:, 2] - z + .008 * hk) - .012 * hk))
        else:
            parts.append(ell(h + V(m * .078, .020, .015) * hk, V(.026, .070, .040) * hk))
    face = smooth(.008 * hk, face, *parts)
    if fluffy:
        body = bumpy(body, fluffy, 15, 3)
        face = bumpy(face, fluffy * .8, 17, 4)
    f = smooth(.02 * k, body, face)
    j.update({"end:" + a: b for a, b in ends.items()})
    j["end:head"] = h + V(0, .02, .15) * hk
    j["end:tail"] = pts[1]; j["end:hips"] = (j["hips"] + j["chest"]) / 2; j["end:chest"] = j["neck"]; j["end:neck"] = h
    for n, _ in SIDES:
        j["end:arm" + n] = j["fore" + n]; j["end:thigh" + n] = j["shin" + n]; j["end:shin" + n] = j["hock" + n]
    def ink(i, p, n):
        strands(i, p, 220 / k if not fluffy else 90 / k, .22, (1, .5, .35))
        q = (p - h) / hk
        a = np.abs(q[:, 0])
        low = step(.10, -.35, n[:, 1]) * step(y + .0 * k, y - .08 * k, p[:, 1]) * (np.abs(p[:, 0]) < .06 * k)
        i.second = over(i.second, .8 * low)
        i.second = over(i.second, .85 * step(.03, -.01, q[:, 1]) * step(.03, .08, q[:, 2]))
        i.second = over(i.second, .9 * (p[:, 1] < .06 * k))
        for t in (0,):
            d, e, who = cells(p / (.16 * k), 6)
            patch = step(.02, .10, e - d) * (who > .55)
            i.accent = over(i.accent, patch * (q[:, 2] < .09))
        if cat:
            bands = np.sin(p[:, 2] / k * 62 + 2 * waves(p * 8 / k, 3)) > .35
            i.shade *= 1 - .30 * bands * (p[:, 1] > y - .10 * k) * (q[:, 2] < .05)
            i.accent *= 0
        eye = blob(a - .036, q[:, 1] - .047, .0135 if not cat else .0165, .0125 if not cat else .0145, .2) * (q[:, 2] > .07)
        if cat:
            i.accent = over(i.accent, eye); i.shade = np.where(eye > .5, 1.1, i.shade)
            i.shade *= 1 - .92 * eye * (np.abs(a - .036) < .0045)
        else:
            i.shade *= 1 - .90 * eye
            i.shade = i.shade + 1.2 * blob(a - .039, q[:, 1] - .052, .004, .004, .3) * (q[:, 2] > .07)
        nose = step(.100 + .110 * muzzle - .010, .100 + .110 * muzzle - .004, q[:, 2]) * (np.abs(q[:, 1] - .010) < .016) * (a < .018)
        i.shade *= 1 - (.88 if not cat else .45) * nose
        mouth = (1 - step(.0015, .004, np.abs(q[:, 1] + .014 + .10 * (.10 + .11 * muzzle - q[:, 2])))) * (q[:, 2] > .10) * (a < .034)
        i.shade *= 1 - .6 * mouth
        i.warm = over(i.warm, .5 * (q[:, 1] > .05) * (a > .045) * (n[:, 2] > .5) * (ears == "point"))
    pieces = [Piece("fur", f, SKIN, BEAST, 1500 if not cat else 1300, .0042 * max(.6, k) , ink, soft=.05 * k)]
    if collar:
        c = (j["neck"] * .45 + h * .55)
        pieces.append(Piece("collar", ring(c, h - j["neck"], .069 * r, .010 * k, 1.4), GEAR, ["neck"], 90, .004 * k, None))
    return j, BEAST, pieces

def coat(*rows):
    out = []
    for fur, light, patch, band in rows:
        row = [(fur, light, patch)] + [("808080",) * 3] * 7
        row[GEAR] = (band, band, band)
        out.append(row)
    return out

def dog():
    j, b, p = beast()
    return j, b, p, coat(("c88a45", "ecc998", "c88a45", "d8432f"), ("c07a35", "f0d9b0", "b06a2a", "2f7fd0"), ("2a2422", "c9a27a", "2a2422", "d8432f"), ("efe6d6", "fbf6ec", "8a5a36", "2f9e5f"), ("8a7f74", "d9d2c6", "5a524a", "f2c33c"))

def pup():
    j, b, p = beast(.56, long=.86, leg=.84, slim=1.16, head=1.28, muzzle=.62, ears="round", tail="puff", fluffy=.0055, collar=True)
    return j, b, p, coat(("f4ecdf", "fffaf0", "f4ecdf", "e0567a"), ("b98452", "e6c79a", "b98452", "3aa0a0"), ("3a3230", "8a7a70", "3a3230", "f2c33c"), ("d9d2c8", "fbf6ec", "9a8f86", "7a4fb5"))

def cat():
    j, b, p = beast(.62, long=1.0, leg=.86, slim=.82, head=1.18, muzzle=.34, ears="point", tail="long", cat=True)
    return j, b, p, coat(("d9853b", "fbe3c0", "7fbf4a", "ffffff"), ("26231f", "4a443c", "e8c93a", "ffffff"), ("8d8a86", "e9e6df", "8fc04a", "ffffff"), ("f1ebdf", "ffffff", "5aa6d8", "ffffff"), ("7a6247", "e0cba6", "b8c83a", "ffffff"))

def pigeon():
    """Modelled with open wings; the folded poses tuck them along the body."""
    j = dict(hips=V(0, .125, 0), neck=V(0, .150, .055), head=V(0, .205, .085), tail=V(0, .125, -.085))
    for n, m in SIDES:
        j["wing" + n] = V(m * .038, .150, .030); j["tip" + n] = V(m * .155, .150, .036)
        j["leg" + n] = V(m * .022, .085, .0); j["foot" + n] = V(m * .024, .012, .005)
        j["end:wing" + n] = j["tip" + n]; j["end:tip" + n] = V(m * .33, .15, .0)
        j["end:leg" + n] = j["foot" + n]; j["end:foot" + n] = V(m * .024, .005, .03)
    j["end:hips"] = V(0, .12, -.05); j["end:neck"] = j["head"]; j["end:head"] = V(0, .205, .13); j["end:tail"] = V(0, .115, -.19)
    body = smooth(.03, ell((0, .125, .005), (.052, .052, .095), turn(x=-14)), cone((0, .150, .055), (0, .200, .082), .034, .023), ell((0, .208, .088), (.0235, .0235, .028)))
    body = smooth(.02, body, box((0, .116, -.135), (.034, .007, .065), .006, turn(x=6)))
    body = smooth(.004, body, cone((0, .203, .110), (0, .198, .132), .007, .0035))
    def feathers(i, p, n):
        z, y = p[:, 2], p[:, 1]
        i.second = over(i.second, step(.150, .172, y + .3 * (z - .05)) * (z > .02))
        i.accent = over(i.accent, step(.150, .165, y + .3 * (z - .05)) * step(.196, .184, y) * (.5 + .5 * np.sin(y * 420)) * (z > .02))
        i.shade *= 1 - .55 * (z < -.165) - .12 * (np.sin(z * 260) > .4) * (z < .02)
        eye = np.hypot(z - .096, y - .211)
        i.accent = np.where((eye < .0075) & (np.abs(p[:, 0]) > .012), 0, i.accent); i.second = np.where((eye < .0075) & (np.abs(p[:, 0]) > .012), 0, i.second)
        i.warm = np.where((eye < .0075) & (np.abs(p[:, 0]) > .012), 1, i.warm); i.shade = np.where((eye < .0042) & (np.abs(p[:, 0]) > .012), .1, i.shade)
        i.shade *= 1 - .6 * (z > .119)
    wings = []
    for m in (1, -1):
        def wing(p, m=m):
            x = np.maximum(p[:, 0] * m, 0)
            t = np.clip((x - .03) / .30, 0, 1)
            front = .055 + .020 * np.sin(t * 3.1) - .060 * t ** 2
            back = -.070 - .010 * np.sin(t * 6) + .050 * t ** 3
            mid, half = (front + back) / 2, (front - back) / 2
            edge = np.maximum(np.abs(p[:, 2] - mid) - half, np.maximum(p[:, 0] * m - .33, .025 - p[:, 0] * m))
            return np.maximum(edge, np.abs(p[:, 1] - .150 - .012 * np.sin(t * 3.1)) - (.0055 - .003 * t)) * .8
        wings.append(wing)
    def plumes(i, p, n):
        x, z = np.abs(p[:, 0]), p[:, 2]
        i.shade *= 1 - .50 * (np.abs(z + .012 + .10 * (x - .1)) < .0085) * (x < .20) - .50 * (np.abs(z + .042 + .10 * (x - .1)) < .0085) * (x < .20)
        i.shade *= 1 - .45 * step(.23, .31, x) - .15 * (np.sin(x * 330) > .5) * (z < .0)
    legs = [union(cone(j["leg" + n], j["foot" + n], .0065, .0045), *[cone(j["foot" + n], j["foot" + n] + V(np.sin(a) * .026, -.007, np.cos(a) * .026), .0042, .0032) for a in (-.6, 0, .6, 3.14)]) for n, _ in SIDES]
    pieces = [Piece("body", body, SKIN, ["hips", "neck", "head", "tail"], 420, .0026, feathers, soft=.03),
              Piece("wings", union(*wings), SKIN, ["wingL", "tipL", "wingR", "tipR"], 180, .0022, plumes, soft=.03),
              Piece("legs", union(*legs), SHOES, ["legL", "footL", "legR", "footR"], 110, .0020, None, soft=.02)]
    looks = []
    for grey, neck, shine in (("9aa3b2", "4d5a6a", "4f9a7a"), ("6f7784", "39434f", "8a5aa8"), ("c9c4bd", "8a7a72", "a8708a"), ("eef0f2", "d5d9de", "c0c8d2")):
        row = [(grey, neck, shine)] + [("808080",) * 3] * 7
        row[SHOES] = ("e0654a", "e0654a", "e0654a")
        looks.append(row)
    return j, BIRD, pieces, looks

ANIMALS = dict(dog=dog, pup=pup, cat=cat, pigeon=pigeon)
