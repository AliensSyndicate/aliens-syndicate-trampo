"""A parametric person: joints, skin, head, hair and clothes as distance shapes."""
import numpy as np
from shape import *

BONES = ["hips", "spine", "chest", "head", "armL", "foreL", "handL", "armR", "foreR", "handR",
         "thighL", "shinL", "footL", "thighR", "shinR", "footR", "prop", "wheelL", "wheelR"]
SKIN, HAIR, TOP, COAT, LEGS, SHOES, EXTRA, GEAR = range(8)
SIDES = [("L", 1), ("R", -1)]

class Ink:
    """Paint for the texels of one piece. shade 1 is neutral; the others are 0..1 masks."""
    def __init__(s, n):
        s.shade = np.ones(n, dtype=np.float32)
        s.second = np.zeros(n, dtype=np.float32)
        s.accent = np.zeros(n, dtype=np.float32)
        s.warm = np.zeros(n, dtype=np.float32)

def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def blob(x, y, w, h, soft=0.25):
    return 1 - step(1 - soft, 1 + soft, np.sqrt((x / w) ** 2 + (y / h) ** 2))

def over(mask, by):
    return np.maximum(mask, by)

# Middle of the eyes in the space of the head, which is about 1 high: the faces are drawn
# as in an anime, with the eyes low, tall and wide apart.
EYE = (.142, -.004)

class Figure:
    def __init__(s, height=1.78, sex="m", head=1.0, shoulders=1.0, chest=1.0, waist=1.0, hips=1.0,
                 belly=0.0, bust=0.0, arm=1.0, leg=1.0, legs=0.515, neck=1.0, seated=False, face=None):
        s.H, s.sex, s.k = height, sex, height / 1.78
        k = s.k
        s.face = dict(age=0, brow=1.0, lips=0.4, beard=0.0, moustache=0.0, eye=1.0, jaw=1.0, nose=1.0, lash=0.0, smile=0.0, glasses=None)
        s.face.update(face or {})
        s.arm_k, s.leg_k = arm * k, leg * k
        # A little larger than in life, as in an anime.
        s.hh = 0.254 * head
        s.drop = 0.46 * k if seated else 0.0
        top = height
        s.center = V(0, top - s.hh / 2, 0.018 * k)
        chin = top - s.hh
        s.shoulder_y = chin - 0.105 * k * neck
        s.hip_y = height * legs
        s.T = s.shoulder_y - s.hip_y
        f = sex == "f"
        w = (0.158 if f else 0.176) * shoulders * k
        j = s.J = {}
        j["hips"] = V(0, s.hip_y + 0.03 * k, 0)
        j["spine"] = V(0, s.at(0.22), 0)
        j["chest"] = V(0, s.at(0.55), -0.005)
        j["head"] = V(0, chin + 0.012, -0.012 * k)
        out = 0.62
        for n, m in SIDES:
            d = unit([m * np.sin(out), -np.cos(out), 0.03])
            a = V(m * w, s.shoulder_y, -0.014 * k)
            e = a + d * 0.283 * k
            h = e + unit([d[0], d[1], 0.09]) * 0.25 * k
            j["arm" + n], j["fore" + n], j["hand" + n] = a, e, h
            hx = m * (0.096 if f else 0.092) * hips * k
            hip = V(hx, s.hip_y, 0)
            if seated:
                knee = hip + V(m * 0.02, 0.01, 0.42 * k)
                ankle = knee + V(0, -0.40 * k, 0.05)
            else:
                knee = V(hx * 1.02, s.hip_y * 0.535, 0.012 * k)
                ankle = V(hx * 1.05, 0.085 * k, -0.018 * k)
            j["thigh" + n], j["shin" + n], j["foot" + n] = hip, knee, ankle
        j["prop"] = j["handR"].copy()
        j["wheelL"] = V(0, 0, 0)
        j["wheelR"] = V(0, 0, 0)
        # Torso silhouettes as curves of the 0..1 height between hips and shoulders.
        if f:
            side = curve((-.2, .155), (-.03, .176), (.12, .160), (.33, .124), (.6, .140), (.8, .150), (.95, .135), (1.06, .075), (1.2, .05))
            front = curve((-.2, .085), (0, .10), (.3, .088), (.6, .098), (.8, .098), (.95, .075), (1.08, .052), (1.2, .046))
            back = curve((-.2, .105), (-.02, .125), (.28, .080), (.6, .092), (.85, .092), (1.0, .072), (1.1, .05), (1.2, .046))
        else:
            side = curve((-.2, .150), (-.03, .165), (.2, .150), (.33, .147), (.6, .166), (.8, .180), (.93, .168), (1.05, .09), (1.2, .06))
            front = curve((-.2, .085), (0, .10), (.28, .098), (.6, .118), (.8, .120), (.94, .092), (1.06, .062), (1.2, .055))
            back = curve((-.2, .10), (-.02, .118), (.22, .092), (.6, .108), (.85, .110), (1.0, .082), (1.1, .06), (1.2, .055))
        wide = curve((-.1, hips), (.3, waist), (.75, chest), (1.02, (chest + 1) / 2), (1.1, 1))
        s.side = lambda u: side(u) * wide(u) * k
        s.front = lambda u: (front(u) * wide(u) + belly * np.exp(-((u - .27) / .24) ** 2)) * k
        s.back = lambda u: back(u) * wide(u) * k
        s.bust, s.bust_k = bust, k

    def at(s, u):
        return s.hip_y + u * s.T

    def u(s, p):
        return (p[:, 1] - s.hip_y) / s.T

    # --- bare shapes -------------------------------------------------------
    def torso(s, off=0.0, low=-0.2, high=1.25, hang=0.0, hem=None, bust=1.0, ease=0.0):
        """hang > 0 lets cloth fall straight from the chest instead of hugging the waist."""
        q = lambda y: (y - s.hip_y) / s.T
        hem = 1.0 if hem is None else hem
        def cloth(c, keep=0.62):
            def g(y):
                u = q(y)
                body = c(u)
                if hang:
                    drop = c(np.full_like(u, keep)) * (1 + (hem - 1) * np.clip((keep - u) / 0.8, 0, 1.5))
                    body = np.where(u < keep, np.maximum(body, body + (drop - body) * hang), body)
                return body + off + ease * np.clip((keep - u) / 0.8, 0, 1)
            return g
        f = loft(cloth(s.side), cloth(s.front), cloth(s.back), power=2.25, low=s.at(low), high=s.at(high))
        parts = [f]
        if s.bust and bust:
            k = s.bust_k
            for m in (1, -1):
                parts.append(ell((m * 0.068 * k, s.at(.69), 0.072 * k), (V(.062, .066, .066) * s.bust * k + off)))
        return smooth(0.045, *parts) if len(parts) > 1 else f

    def yoke(s, off=0.0):
        j, k = s.J, s.k
        thick = (0.050 if s.sex == "f" else 0.060) * k + off
        return [cone((m * 0.045 * k, s.shoulder_y + 0.030 * k, -0.020 * k), j["arm" + n] + V(0, -.004 * k, 0), thick * .80, thick) for n, m in SIDES]

    def sleeve(s, n, off=0.0, end=2.0, flare=0.0, start=0.0):
        """End counts 0..1 along the upper arm and 1..2 along the forearm."""
        j, a = s.J, s.arm_k * (0.86 if s.sex == "f" else 1)
        up = curve((0, .046 * a + off), (.12, .056 * a + off), (.3, .054 * a + off), (.8, .044 * a + off), (1, .043 * a + off))
        lo = curve((0, .043 * a + off), (.25, .044 * a + off), (.75, .031 * a + off), (1, .026 * a + off))
        puff = lambda c, z: (lambda t: c(t) + flare * step(z - .5, z, t))
        parts = [limb(j["arm" + n], j["fore" + n], puff(up, min(end, 1.0)) if end <= 1 else up, start=start, end=min(end, 1.02))]
        if end > 1:
            parts.append(limb(j["fore" + n], j["hand" + n], puff(lo, end - 1), start=-0.02, end=end - 1))
        return smooth(0.005, *parts) if len(parts) > 1 else parts[0]

    def leg(s, n, off=0.0, end=2.0, wide=0.0, start=-0.1, cuff=None):
        j, l = s.J, s.leg_k
        g = 1.04 if s.sex == "f" else 1.0
        up = curve((0, .086 * l * g), (.3, .080 * l * g), (.8, .059 * l), (1, .054 * l))
        lo = curve((0, .054 * l), (.28, .056 * l), (.55, .049 * l), (.85, .036 * l), (1, .036 * l))
        def upper(t):
            return up(t) + off + wide * step(0.1, 1, t) * 0.5
        def lower(t):
            r = lo(t) + off
            if wide:
                r = np.maximum(r, (.054 * l + off + wide * 0.5) * (1 - t) + (.050 * l + off + wide) * t)
            return r if cuff is None else r + (cuff - r) * step(0.8, 0.97, t)
        parts = [limb(j["thigh" + n], j["shin" + n], upper, start=start, end=min(end, 1.02))]
        if end > 1:
            calf = curve((0, 0), (.3, -.010 * l), (.7, -.004 * l), (1, 0))
            parts.append(limb(j["shin" + n], j["foot" + n], lower, start=-0.02, end=end - 1, shift=calf))
        return smooth(0.005, *parts) if len(parts) > 1 else parts[0]

    def hand(s, n, grip=0.25):
        j, k = s.J, s.k * (0.9 if s.sex == "f" else 1.0) * min(1.15, s.arm_k / s.k)
        m = 1 if n == "L" else -1
        d = unit(j["hand" + n] - j["fore" + n])
        palm = unit(np.cross(V(0, 0, 1), d)) * m      # towards the thigh
        palm = palm if palm[0] * m < 0 else -palm
        front = unit(np.cross(d, palm))
        front = front if front[2] > 0 else -front
        w = j["hand" + n]
        rot = np.stack([palm, d, front], axis=1)
        parts = [cone(w - d * 0.01 * k, w + d * 0.03 * k, .025 * k, .028 * k), box(w + d * 0.052 * k, V(.0145, .044, .040) * k, .013 * k, rot)]
        for i, z in enumerate((-.029, -.0095, .010, .029)):
            long = (.060, .072, .075, .066)[i] * k
            a = w + d * 0.090 * k + front * z * k
            b = a + (d + palm * grip) * long * 0.5
            c = b + (d + palm * grip * 3.2) * long * 0.45
            parts.append(union(cone(a, b, .0102 * k, .0095 * k), cone(b, c, .0095 * k, .0075 * k)))
        t0 = w + d * 0.025 * k + front * 0.026 * k
        t1 = t0 + (d * 0.75 + front * 0.62 + palm * 0.25) * 0.042 * k
        parts.append(union(cone(t0, t1, .015 * k, .0115 * k), cone(t1, t1 + (d + front * 0.15 + palm * 0.2) * 0.034 * k, .0115 * k, .0085 * k)))
        return smooth(0.008, *parts)

    def seat(s, off=0.0):
        k = s.k
        return [ell((m * .066 * k, s.hip_y - .015 * k, -.050 * k), (.088 * k + off, .098 * k + off, .080 * k + off)) for m in (1, -1)]

    # --- head --------------------------------------------------------------
    def local(s, p):
        """Head coordinates: height 1, chin at -0.5, crown at 0.5, front +z."""
        q = (p - s.center) / s.hh
        if s.face.get("kid"):
            # Children: features sit lower, the face is rounder and the skull larger.
            y = q[:, 1]
            q = np.stack([q[:, 0] * (.95 - .05 * np.exp(-((y + .18) / .2) ** 2)), y + .085 * np.exp(-((y + .06) / .27) ** 2), q[:, 2] * .97], -1)
        return q

    def scaled(s, f):
        return lambda p: f(s.local(p)) * s.hh

    def skull(s):
        f, j = s.sex == "f", s.face["jaw"]
        nose, age = s.face["nose"], s.face["age"]
        kid = s.face.get("kid", 0)
        jx, r = (.150 if f or kid else .186) * j, (.070 if f or kid else .086) * j
        parts = [ell((0, .13, -.045), (.325, .37, .405)), ell((0, -.08, .10), (.262, .37, .272))]
        for m in (1, -1):
            parts.append(cone((m * jx, -.20 - .03 * j, .0), (m * (.034 if f or kid else .050) * j, -.425, .235), r, .060 * (1 if f or kid else 1.18)))
            parts.append(ell((m * .165, -.075, .235), (.095, .075, .08)))
        parts.append(ell((0, -.422, .272), (.082 * (0.85 if f else 1.1), .066, .066)))
        face = smooth(.085, *parts)
        brow = cone((-.15, .105, .310), (.15, .105, .310), .034 if f or kid else .042)
        face = smooth(.07, face, brow)
        face = carve(.05, face, *[ell((m * EYE[0], EYE[1], .430), (.100, .080, .072)) for m in (1, -1)])
        face = smooth(.018, face, *[ell((m * EYE[0], EYE[1], .262), (.090, .092, .084)) for m in (1, -1)])
        n = nose * .66
        top = .0 if kid else .055
        face = smooth(.035, face, cone((0, top, .318), (0, -.100, .392 + .022 * n), .024, .037 * n))
        face = smooth(.022, face, ell((0, -.122, .392 + .022 * n), (.047 * n, .040, .046)), *[ell((m * .044 * n, -.136, .362), (.030 * n, .027, .038)) for m in (1, -1)])
        full = .8 + .6 * s.face["lips"]
        face = smooth(.02, face, ell((0, -.242, .346), (.074, .014 * full, .040)), ell((0, -.280, .342), (.064, .018 * full, .042)))
        if age:
            face = carve(.05, face, *[cone((m * .10, -.13, .40), (m * .145, -.26, .355), .012) for m in (1, -1)])
        for m in (1, -1):
            ear = ell((m * .325, -.005, -.045), (.028, .098, .062), turn(y=m * -22, z=m * 8))
            face = smooth(.02, face, ear)
        return s.scaled(face)

    def neck(s):
        j, k = s.J, s.k
        r = (.047 if s.sex == "f" else .057) * k * min(1.15, s.arm_k / k)
        base = V(0, s.shoulder_y + 0.0 * k, -.010 * k)
        up = s.center + V(0, -.25, -.10) * s.hh
        return smooth(0.012 * k, cone(base, up, r * 1.02, r), s.torso(-.012 * k, low=.88, high=1.2), *s.yoke(-.016 * k))

    # --- paint -------------------------------------------------------------
    def paint_head(s, ink, p, n):
        q = s.local(p)
        x, y, z = q[:, 0], q[:, 1], q[:, 2]
        a, f = np.abs(x), s.face
        front = step(.05, .14, z)
        woman = s.sex == "f"
        # Soft colour: cheeks, nose and ears are warmer, temples and jaw a bit darker.
        ink.warm = over(ink.warm, .40 * blob(a - .185, y + .115, .085, .055, .8) * front)
        ink.warm = over(ink.warm, .16 * blob(x, y + .125, .05, .045, .8) * front)
        ink.warm = over(ink.warm, .35 * step(.29, .34, a) * (np.abs(y) < .13))
        ink.shade *= 1 - .07 * blob(a - .135, y - .075, .115, .05, .8) * front
        # The nose is a small shade below its tip, and a light on it.
        ink.shade *= 1 - .34 * blob(x, y + .150, .030, .011, .5) * front
        ink.shade *= 1 + .12 * blob(x, y + .10, .016, .035, .8) * front
        ink.shade *= 1 - .14 * blob(x, y + .322, .06, .014, .9) * front
        ink.shade *= 1 - .45 * blob(a - .335, y + .0, .02, .055, .7) * (z < .03) * (z > -.09)
        # Eyes: tall, with a large iris that gets lighter downwards and two glints. The
        # line above is thick and the one below only a hint.
        e = f["eye"] ** .6
        big = 1.0 if woman or f.get("kid") else .84
        ex, ey = a - EYE[0], y - EYE[1]
        tilt = ey - ex * (.16 if woman else .08)
        w, h = .083 * e ** .5, .062 * e * big
        lid = np.sqrt(np.maximum(0, 1 - np.abs(ex / w) ** 2.4))
        up, lo = h * lid * (1.0 - .22 * f["age"]), -h * .92 * lid
        inside = step(-.004, .004, np.minimum(up - tilt, tilt - lo)) * (np.abs(ex) < w) * front
        ink.accent = over(ink.accent, inside)
        ink.shade = np.where(inside > .5, 1.10 - .40 * step(h * .25, h, tilt), ink.shade)
        ink.warm *= 1 - inside
        r = np.sqrt(((ex + .004) / .74) ** 2 + (tilt - .002) ** 2) / (h * .93)
        iris = (1 - step(.93, 1.03, r)) * inside
        ink.accent *= 1 - iris
        ink.second = over(ink.second, iris * .85)
        glow = step(h * .35, -h * .75, tilt)
        ink.shade = ink.shade * (1 - iris) + iris * (.62 + 1.25 * glow)
        ink.shade *= 1 - .45 * (step(.76, .90, r) * iris)
        ink.shade *= 1 - (1 - step(.34, .46, r)) * inside * .82
        ink.shade *= 1 - .45 * step(h * .30, h * .95, tilt) * inside
        for gx, gy, size in ((.014, h * .40, h * .27), (-.017, -h * .44, h * .13)):
            glint = (1 - step(size * .75, size * 1.15, np.hypot(ex - gx, tilt - gy))) * inside
            ink.shade = ink.shade * (1 - glint) + 1.9 * glint
            ink.accent = over(ink.accent, glint)
        line = ((.0135 if woman else .0105) + .004 * f["lash"]) * (.7 + .6 * np.clip(ex / w, 0, 1))
        lash = (1 - step(line * .7, line * 1.4, np.abs(tilt - up - .003))) * (np.abs(ex) < w * 1.05) * front
        wing = (1 - step(.005, .012, np.abs(tilt - .008 - (ex - w) * .75))) * (ex > w * .82) * (ex < w * (1.24 if woman else 1.08)) * front
        dark = np.maximum(lash, wing)
        ink.shade *= 1 - .90 * dark
        ink.accent *= 1 - dark
        ink.shade *= 1 - .42 * (1 - step(.002, .008, np.abs(tilt - lo))) * step(-w * .2, w * .7, ex) * (np.abs(ex) < w) * front
        ink.shade *= 1 - .22 * (1 - step(.002, .008, np.abs(tilt - up - .024))) * (np.abs(ex) < w * .9) * front
        # Brows use the hair colour.
        b = f["brow"]
        bx = (a - .060) / .180
        arch = .118 + .030 * np.sin(np.clip(bx, 0, 1) * 2.4) - .020 * np.clip(bx - .6, 0, 1) - f.get("frown", 0) * .03 * (1 - np.clip(bx, 0, 1))
        thick = (.0095 if woman else .0165) * b * (1 - .75 * np.clip(bx, 0, 1) ** 2)
        brow = (1 - step(thick * .75, thick * 1.15, np.abs(y - arch))) * step(-.03, .05, bx) * (1 - step(.94, 1.02, bx)) * front
        ink.second = over(ink.second, brow * .95)
        # Mouth: a line that thins out to the sides, and a touch of colour below it.
        smile = f["smile"]
        m = y + .262 - smile * 1.7 * x * x
        half = .070 + .016 * smile
        side = np.sqrt(np.maximum(0, 1 - (x / half) ** 2))
        lips = step(-.004, .008, np.minimum(.014 * side * (.5 + .7 * f["lips"]) - m, m + .026 * side * (.5 + .7 * f["lips"]))) * (a < half) * front
        ink.warm = over(ink.warm, lips * (.22 + .55 * f["lips"]))
        ink.shade *= 1 - .74 * (1 - step(.0025, .0025 + .0065 * (.35 + .65 * side), np.abs(m))) * (a < half * 1.04) * front
        # Beard shadow, beard and moustache.
        chin = step(-.13, -.24, y) * (1 - lips)
        jaw = np.maximum(chin * step(-.02, .05, z), step(-.02, -.12, y) * step(.20, .24, a) * step(-.10, -.02, z))
        if f["beard"]:
            edge = .5 + .5 * value(q * 60, 3)
            ink.second = over(ink.second, np.clip(jaw * f["beard"] * (.75 + .5 * edge), 0, 1) * (1 - lips) * step(-.56, -.49, y + .35 * z))
        if f["moustache"]:
            lip = blob(x, y + .205 + .5 * x * x, .135, .032, .35) * front * (1 - lips)
            ink.second = over(ink.second, lip * f["moustache"])
        # Age.
        if f["age"]:
            g = f["age"]
            fold = 1 - step(.004, .014, np.abs(a - (.085 + .30 * np.clip(-.12 - y, 0, .2))))
            ink.shade *= 1 - .38 * g * fold * (y < -.12) * (y > -.29) * front
            for i, h0 in enumerate((.205, .245, .285)):
                ink.shade *= 1 - .20 * g * (1 - step(.003, .010, np.abs(y - h0 - .012 * np.sin(x * 22 + i)))) * (a < .17) * front
            ink.shade *= 1 - .25 * g * (1 - step(.003, .011, np.abs(tilt - lo + .022))) * (np.abs(ex) < w * .85) * front
            for i in (-1, 0, 1):
                ink.shade *= 1 - .28 * g * (1 - step(.002, .008, np.abs(y - .02 - i * .6 * (a - .215)))) * step(.215, .23, a) * (a < .275) * front
        if f.get("freckles"):
            d, _, who = cells(q * 34, 5)
            ink.shade *= 1 - .28 * (d < .28) * (who > .45) * blob(a - .12, y + .07, .16, .07, .5) * front
        # Hair painted on the scalp under the hair piece hides any gap.
        scalp = f.get("scalp")
        if scalp:
            line = .315 - .55 * np.maximum(0, .12 - z) + .06 * a
            top = step(-.02, .03, y - np.maximum(line, -.30 + 1.1 * np.maximum(0, z + .02)))
            top = np.maximum(top, step(.02, -.05, z) * step(-.33, -.27, y) * (a < .30))
            ink.second = over(ink.second, np.clip(top * scalp, 0, 1))
        ink.shade *= 1 - .28 * step(-.40, -.52, y) * step(.2, .0, z)
