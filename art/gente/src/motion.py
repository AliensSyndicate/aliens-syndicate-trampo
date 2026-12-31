"""Skeleton and movement: resting loops, key poses, timing curves, inverse
kinematics, anticipation, the wave that runs through the body after a jolt and
spring physics for loose parts. Everything is baked into matrices per frame."""
import numpy as np
import mocap
from shape import turn, unit, V, curve

FPS = 48
CALM = 30
PARENT = dict(hips=None, spine="hips", chest="spine", head="chest", armL="chest", foreL="armL", handL="foreL", armR="chest", foreR="armR", handR="foreR",
              thighL="hips", shinL="thighL", footL="shinL", thighR="hips", shinR="thighR", footR="shinR", prop="handR", wheelL="hips", wheelR="hips")
SIDES = (("L", 1), ("R", -1))
# The arm that holds a phone in front of the chest.
PHONE = {"armR.fwd": 34, "armR.out": 3, "armR.turn": 2, "foreR.flex": 74, "foreR.twist": 0, "handR.rx": 0, "handR.rz": 0}
# How late each part answers a jolt, in seconds: the wave starts at the feet.
DELAY = dict(hips=0, spine=.025, chest=.05, head=.085, armL=.06, armR=.06, foreL=.095, foreR=.095, handL=.13, handR=.13, prop=.13)

# --- timing curves -----------------------------------------------------------
def smooth(t): return t * t * (3 - 2 * t)
def slow_in(t): return 1 - (1 - t) ** 3          # fast start, soft arrival
def slow_out(t): return t ** 3                    # gathers speed
def snap(t): return 1 - (1 - t) ** 5
def overshoot(t): return 1 + 2.4 * (t - 1) ** 3 + 1.4 * (t - 1) ** 2
def linear(t): return t

def spin(axis, degrees):
    a = np.radians(degrees); k = unit(axis).astype(np.float64)
    m = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + np.sin(a) * m + (1 - np.cos(a)) * m @ m

def between(a, b, t):
    """Shortest turn from one orientation to the other."""
    d = a.T @ b
    angle = np.arccos(np.clip((np.trace(d) - 1) / 2, -1, 1))
    if angle < 1e-6:
        return b
    axis = np.array([d[2, 1] - d[1, 2], d[0, 2] - d[2, 0], d[1, 0] - d[0, 1]])
    return a @ spin(axis, np.degrees(angle) * t)

def frame(d, n):
    d = d / np.linalg.norm(d)
    n = n - d * (n @ d); n = n / np.linalg.norm(n)
    return np.stack([d, n, np.cross(d, n)], 1)

def two_bones(root, target, a, b, bend):
    """Classic two bone solution. Returns the middle joint and how far the target was out of reach."""
    v = target - root
    dist = np.linalg.norm(v)
    miss = max(0, dist - (a + b) * .9995)
    d = min(dist, (a + b) * .9995)
    d = max(d, abs(a - b) * 1.001 + 1e-6)
    way = v / max(dist, 1e-9)
    x = (a * a - b * b + d * d) / (2 * d)
    h = np.sqrt(max(0, a * a - x * x))
    side = bend - way * (bend @ way)
    side = side / max(np.linalg.norm(side), 1e-9)
    return root + way * x + side * h, root + way * d, miss

class Track:
    """Pose to pose animation: keys are (time, {channel: value}, curve towards it)."""
    def __init__(s, length, keys, loop=False, wave=1.0):
        s.length, s.keys, s.loop, s.wave = length, keys, loop, wave
    def __call__(s, t, channel):
        t = t - DELAY.get(channel.split(".")[0], 0) * s.wave
        t = t % s.length if s.loop else min(max(t, 0), s.length)
        before, after = None, None
        for key in s.keys:
            if channel in key[1]:
                if key[0] <= t:
                    before = key
                elif after is None:
                    after = key
        if before is None and after is None:
            return 0.0
        if s.loop:
            own = [k for k in s.keys if channel in k[1]]
            if before is None:
                before = (own[-1][0] - s.length, own[-1][1], own[-1][2])
            if after is None:
                after = (own[0][0] + s.length, own[0][1], own[0][2])
        if before is None:
            return after[1][channel]
        if after is None:
            return before[1][channel]
        u = (t - before[0]) / max(1e-6, after[0] - before[0])
        return before[1][channel] + (after[1][channel] - before[1][channel]) * after[2](min(max(u, 0), 1))

def spring(values, dt, freq, damp, response, loop):
    """Second order dynamics (follow through, overshoot, and with response < 0 anticipation)."""
    k1, k2, k3 = damp / (np.pi * freq), 1 / (2 * np.pi * freq) ** 2, response * damp / (2 * np.pi * freq)
    x = np.concatenate([values] * 4) if loop else values
    y, v = x[0].copy(), np.zeros_like(x[0])
    out = np.empty_like(x)
    k2 = max(k2, 1.1 * (dt * dt / 4 + dt * k1 / 2))
    before = x[0]
    for i, now in enumerate(x):
        speed = (now - before) / dt
        before = now
        y = y + dt * v
        v = v + dt * (now + k3 * speed - y - k1 * v) / k2
        out[i] = y
    return out[-len(values):]

class Person:
    """Rest joints plus a personal style of moving."""
    CHANNELS = ["hips.px", "hips.py", "hips.pz", "hips.rx", "hips.ry", "hips.rz"] + [f"{b}.{a}" for b in ("spine", "chest", "head") for a in ("rx", "ry", "rz")] + \
               [f"{b}{n}.{a}" for n in "LR" for b, axes in (("arm", ("fwd", "out", "turn")), ("fore", ("flex", "twist")), ("hand", ("rx", "rz")), ("foot", ("px", "py", "pz", "rx", "ry"))) for a in axes] + ["prop.rx", "prop.rz", "prop.free"]
    LOOSE = {"head.rx": (3.2, .55, .6), "head.rz": (3.0, .5, .6), "foreL.flex": (3.4, .5, .4), "foreR.flex": (3.4, .5, .4), "handL.rx": (3.6, .4, 0), "handR.rx": (3.6, .4, 0), "prop.rx": (1.5, .22, 0), "prop.rz": (1.4, .25, 0)}

    def __init__(s, joints, height, sole=None, staff=None, stoop=0.0, stride=1.36, pace=1.0, bounce=1.0, swing=1.0, cane=False, bag=False, broom=False, seated=False, width=0.0, kid=False, lively=1.0, tumbles=False):
        s.J = {k: np.asarray(v, dtype=np.float64) for k, v in joints.items()}
        s.k = height / 1.78
        s.stoop, s.stride, s.pace, s.bounce, s.swing = stoop, stride * s.k ** .8, pace, bounce, swing
        s.cane, s.bag, s.broom, s.seated, s.width, s.kid, s.lively = cane, bag, broom, seated, width, kid, lively
        s.rest_out = 35.5
        s.tumbles = tumbles
        s.sole = sole
        s.name = ""
        s.misses = []
        s.staff = staff
        s.learn(sole)
        if s.bag:
            s.parent = dict(PARENT, prop="handL")
        else:
            s.parent = PARENT
        s.base = {"spine.rx": stoop * .5, "chest.rx": stoop * .6, "head.rx": -stoop * .85, "armL.out": 9 + width, "armR.out": 9 + width, "foreL.flex": 16, "foreR.flex": 16, "armL.fwd": stoop * .5, "armR.fwd": stoop * .5}
        if cane:
            s.base.update({"armR.fwd": 26, "armR.out": 13, "foreR.flex": 34})
        if broom:
            s.base.update({"armR.fwd": 24, "armR.out": 20, "foreR.flex": 52})
        if bag:
            s.base.update({"armL.out": 15 + width, "foreL.flex": 8})

    # --- contact with the ground ----------------------------------------------
    def learn(s, sole):
        """Reads from the real shoe how high the ankle is, and where it touches, at each foot pitch."""
        s.angles = np.arange(-60, 91, 1.0)
        ankle = s.J["footL"][1]
        if sole is None:
            sole = np.array([[0, -ankle, .135], [0, -ankle, -.055]])
        r = np.radians(s.angles)[:, None]
        y = sole[None, :, 1] * np.cos(r) - sole[None, :, 2] * np.sin(r)
        z = sole[None, :, 1] * np.sin(r) + sole[None, :, 2] * np.cos(r)
        low = y.argmin(1)
        at = np.arange(len(r))
        s.rise = -y[at, low] - ankle
        flat = np.abs(s.angles) < .5
        s.rise -= s.rise[flat][0]
        # Rolling without slipping: advance equals the integral of the contact height.
        height = -y[at, low]
        roll = np.concatenate([[0], np.cumsum((height[1:] + height[:-1]) / 2 * np.radians(1.0))])
        s.roll = roll - roll[flat][0]

    def plant(s, pitch):
        """(rise, advance) of the ankle that keep the shoe rolling on the floor, in body units."""
        return np.interp(pitch, s.angles, s.rise) / s.k, np.interp(pitch, s.angles, s.roll) / s.k

    # --- from channels to matrices ------------------------------------------
    def solve(s, c, wheel=0.0, reach=None):
        g = lambda name: s.base.get(name, 0) + c.get(name, 0)
        J, R, P = s.J, {}, {}
        def child(b, local):
            p = s.parent[b]
            R[b] = R[p] @ local
            P[b] = P[p] + R[p] @ (J[b] - J[p])
        R["hips"] = turn(g("hips.rx"), g("hips.ry"), g("hips.rz")).astype(np.float64)
        P["hips"] = J["hips"] + np.array([g("hips.px"), g("hips.py"), g("hips.pz")]) * s.k
        for b in ("spine", "chest", "head"):
            child(b, turn(g(b + ".rx"), g(b + ".ry"), g(b + ".rz")))
        for n, m in SIDES:
            arm, fore, hand = "arm" + n, "fore" + n, "hand" + n
            d = unit(J[fore] - J[arm]).astype(np.float64)
            hinge = np.cross(d, [0, 0, 1])
            child(arm, turn(y=m * g(arm + ".turn")) @ turn(x=-g(arm + ".fwd")) @ turn(z=m * (g(arm + ".out") - s.rest_out)))
            child(fore, spin(d, m * g(fore + ".twist")) @ spin(hinge, g(fore + ".flex")))
            child(hand, turn(-g(hand + ".rx"), 0, m * g(hand + ".rz")))
            if reach and n in reach:
                # The hand follows a target (cane, broom, wheel rim) and the elbow points back and out.
                a, b = np.linalg.norm(J[fore] - J[arm]), np.linalg.norm(J[hand] - J[fore])
                mid, end, miss = two_bones(P[arm], reach[n], a, b, np.array([m * .55, -.35, -.85]))
                s.misses.append(miss)
                plane = np.cross(end - P[arm], mid - P[arm])
                rest = np.cross(J[hand] - J[arm], np.array([0, 0, -1.0]))
                if np.linalg.norm(plane) > 1e-7:
                    R[arm] = frame(mid - P[arm], plane) @ frame(J[fore] - J[arm], rest).T
                    R[fore] = frame(end - mid, plane) @ frame(J[hand] - J[fore], rest).T
                    P[fore], P[hand] = mid, end
                    R[hand] = R[fore] @ turn(-g(hand + ".rx"), 0, m * g(hand + ".rz"))
            thigh, shin, foot = "thigh" + n, "shin" + n, "foot" + n
            P[thigh] = P["hips"] + R["hips"] @ (J[thigh] - J["hips"])
            if s.seated:
                R[thigh] = R["hips"]; R[shin] = R["hips"]; R[foot] = R["hips"]
                P[shin] = P["hips"] + R["hips"] @ (J[shin] - J["hips"]); P[foot] = P["hips"] + R["hips"] @ (J[foot] - J["hips"])
                continue
            target = J[foot] + np.array([m * g(foot + ".px"), max(g(foot + ".py"), s.plant(g(foot + ".rx"))[0]), g(foot + ".pz")]) * s.k
            a, b = np.linalg.norm(J[shin] - J[thigh]), np.linalg.norm(J[foot] - J[shin])
            pole = R["hips"] @ np.array([m * .10, 0.0, 1.0])
            mid, end, miss = two_bones(P[thigh], target, a, b, pole)
            s.misses.append(miss)
            rest = np.cross(J[foot] - J[thigh], np.array([0, 0, 1.0]))
            plane = np.cross(end - P[thigh], pole)
            R[thigh] = frame(mid - P[thigh], plane) @ frame(J[shin] - J[thigh], rest).T
            R[shin] = frame(end - mid, plane) @ frame(J[foot] - J[shin], rest).T
            P[shin], P[foot] = mid, end
            R[foot] = turn(g(foot + ".rx"), m * g(foot + ".ry"), 0).astype(np.float64)
        p = s.parent["prop"]
        P["prop"] = P[p] + R[p] @ (J["prop"] - J[p])
        free = c.get("prop.free", 0)
        level = turn(g("prop.rx"), 0, g("prop.rz")).astype(np.float64)
        if s.staff is not None:
            # A stick longer than the hand is high leans outwards instead of entering the floor.
            for _ in range(24):
                if P["prop"][1] + (level @ s.staff.T)[1].min() >= -.002:
                    break
                level = spin([.35, 0, -1], 2.5) @ level
        R["prop"] = between(level, R[p] @ turn(x=-60), free) if free > 0 else level
        for n, m in SIDES:
            b = "wheel" + n
            P[b] = P["hips"] + R["hips"] @ (J[b] - J["hips"]) if s.seated else J[b]
            R[b] = R["hips"] @ turn(x=wheel) if s.seated else np.eye(3)
        if not s.seated:
            # Without a chair those two bones hold what people use: a phone and a parcel.
            # Nobody sees them in the movements that do not need them.
            for b in ("wheelL", "wheelR"):
                R[b], P[b] = np.zeros((3, 3)), P["hand" + ("R" if b == "wheelL" else "L")].copy()
        return R, P

    # --- things in the hands ----------------------------------------------------
    def with_phone(s, frames):
        """The phone in the right hand, its screen towards the eyes."""
        for R, P in frames:
            palm = unit(s.J["handR"] - s.J["foreR"]).astype(np.float64) * .075
            at = P["handR"] + R["handR"] @ palm
            eyes = P["head"] + R["head"] @ (np.array([0, .13, .10]) * s.k)
            look = unit(eyes - at).astype(np.float64)
            up = R["foreR"] @ unit(s.J["handR"] - s.J["foreR"]).astype(np.float64)
            up = up - look * (up @ look); up = up / np.linalg.norm(up)
            R["wheelL"] = np.stack([np.cross(up, look), up, look], 1)
            P["wheelL"] = at + look * .022
        return frames

    def with_parcel(s, frames, size=lambda u: 1.0, both=False):
        """The parcel hanging from the left hand, or between both hands."""
        for i, (R, P) in enumerate(frames):
            u = i / max(1, len(frames) - 1)
            palm = lambda n: P["hand" + n] + R["hand" + n] @ (unit(s.J["hand" + n] - s.J["fore" + n]).astype(np.float64) * .075)
            yaw = np.degrees(np.arctan2(R["chest"][0, 2], R["chest"][2, 2]))
            level = turn(0, yaw, 0).astype(np.float64)
            if both:
                R["wheelR"] = level * size(u)
                P["wheelR"] = (palm("L") + palm("R")) / 2 + level @ np.array([0, .19 * size(u), .02])
            else:
                swing = np.degrees(np.arctan2(R["armL"][1, 2], R["armL"][2, 2])) * .15
                R["wheelR"] = level @ turn(x=swing) @ turn(y=90) * size(u)
                P["wheelR"] = palm("L")
        return frames

    def bake(s, channels, length, loop, fps, extra=None, springs=True, drop=None):
        """channels(t, name) -> value. extra(t) -> (wheel angle, hand targets)."""
        count = max(2, int(round(length * fps)))
        ts = np.arange(count) / fps if loop else np.linspace(0, length, count)
        table = np.array([[channels(t, c) for c in s.CHANNELS] for t in ts], dtype=np.float64)
        if springs:
            for name, (f, z, r) in s.LOOSE.items():
                i = s.CHANNELS.index(name)
                if np.ptp(table[:, i]) > 1e-6:
                    table[:, i] = spring(table[:, i], 1 / fps, f, z, r, loop)
            if s.bag:
                # The bag hangs from the hand and is dragged by the arm swing.
                i, j = s.CHANNELS.index("prop.rx"), s.CHANNELS.index("armL.fwd")
                table[:, i] = spring(table[:, i] + table[:, j] * .55, 1 / fps, 1.3, .22, 0, loop)
        frames = []
        for t, row in zip(ts, table):
            c = dict(zip(s.CHANNELS, row))
            wheel, reach = extra(t, c) if extra else (0, None)
            frames.append(s.solve(c, wheel, reach))
        return frames

    # --- resting ("parados") --------------------------------------------------
    def grip(s, z=.20, x=None, lift=0.0):
        """Where the hand must be for the cane or broom to stand on the ground."""
        rest = s.J["prop"] - s.J["handR"]
        low = -s.staff[:, 1].min() + .002
        return np.array([-(x or .27) * s.k, low + lift, z * s.k]) - np.array([rest[0], rest[1], rest[2]]) * np.array([1, 0, 1])

    def hold(s, t, c):
        if s.cane:
            return 0, {"R": s.grip(.20) + np.array([0, .004 * np.sin(t * 3), 0])}
        if s.broom:
            return 0, {"R": s.grip(.22, .30)}
        return 0, None

    def idle(s):
        L = 4.0
        look = Track(L, [(0, {"head.ry": 0, "chest.ry": 0}, smooth), (.8, {"head.ry": 26, "chest.ry": 5}, smooth), (1.7, {"head.ry": 22, "chest.ry": 5}, smooth), (2.4, {"head.ry": -24, "chest.ry": -6}, smooth), (3.3, {"head.ry": -20, "chest.ry": -5}, smooth)], True)
        def f(t, c):
            a = 2 * np.pi * t / L
            v = look(t, c)
            v += {"hips.px": .020 * np.sin(a), "hips.rz": 2.2 * np.sin(a), "spine.rz": -1.8 * np.sin(a), "hips.py": -.012 - .004 * np.cos(2 * a), "chest.rx": 1.3 * np.sin(2 * a), "head.rx": -1.0 * np.sin(2 * a - .5),
                  "armL.out": 1.2 * np.sin(2 * a), "armR.out": 1.2 * np.sin(2 * a), "footL.px": .015, "footR.px": .025, "footR.pz": .03, "footL.ry": 9, "footR.ry": 13, "foreL.flex": 3 * np.sin(a + 1), "foreR.flex": 3 * np.sin(a)}.get(c, 0)
            return v
        return s.bake(f, L, True, 24, s.hold)

    def wait(s):
        """Hand on the hip, one foot tapping."""
        L = 3.0
        def f(t, c):
            a = 2 * np.pi * t / L
            tap = max(0, np.sin(4 * a)) * (np.sin(a) > -.2)
            hip = {} if s.bag or s.cane or s.broom else {"armL.out": 38, "armL.fwd": -16, "foreL.flex": 98, "foreL.twist": -62, "handL.rz": -10}
            return {**hip, "hips.px": .034, "hips.rz": 3.5, "spine.rz": -3.5, "hips.py": -.014, "chest.rx": 1.2 * np.sin(2 * a), "head.ry": 20 * np.sin(a), "head.rz": 3 * np.sin(a + 1), "footR.pz": .07, "footR.px": .05, "footR.ry": 20, "footR.rx": -15 * tap, "footL.ry": 6}.get(c, 0)
        return s.bake(f, L, True, 24, s.hold)

    def talk(s):
        L = 4.0
        both = [(0, {"armR.fwd": 12, "armR.out": 2, "foreR.flex": 48, "handR.rx": 0, "head.ry": 0, "head.rx": 0, "head.rz": 0, "chest.ry": 0}, smooth),
                (.45, {"armR.fwd": 30, "armR.out": 14, "foreR.flex": 82, "handR.rx": 22, "head.rx": 5, "chest.ry": 5}, slow_in),
                (.75, {"armR.fwd": 24, "armR.out": 9, "foreR.flex": 56, "handR.rx": -18, "head.rx": -3}, overshoot),
                (1.15, {"armR.fwd": 36, "armR.out": 20, "foreR.flex": 78, "handR.rx": 25, "head.rx": 6, "head.rz": 6, "chest.ry": -4}, slow_in),
                (1.9, {"armR.fwd": 8, "armR.out": 2, "foreR.flex": 26, "handR.rx": 0, "head.rx": 0, "head.rz": 0, "chest.ry": 0}, smooth),
                (2.3, {"head.rx": 7, "head.ry": 0}, smooth), (2.55, {"head.rx": -2}, smooth), (2.8, {"head.rx": 6, "head.ry": -9}, smooth), (3.3, {"head.rx": 0, "head.ry": 8, "foreR.flex": 34}, smooth)]
        left = [(0, {"armL.fwd": 6, "foreL.flex": 30, "handL.rx": 0}, smooth), (2.0, {"armL.fwd": 6, "foreL.flex": 30, "handL.rx": 0}, smooth), (2.4, {"armL.fwd": 26, "armL.out": 16, "foreL.flex": 74, "handL.rx": 20}, slow_in), (2.75, {"armL.fwd": 20, "armL.out": 9, "foreL.flex": 52, "handL.rx": -14}, overshoot), (3.4, {"armL.fwd": 6, "armL.out": 0, "foreL.flex": 30, "handL.rx": 0}, smooth)]
        keys = sorted(both + ([] if s.bag else left), key=lambda k: k[0])
        track = Track(L, keys, True)
        def f(t, c):
            a = 2 * np.pi * t / L
            if (s.cane or s.broom) and c[:4] in ("armR", "fore") and c.startswith(("armR", "foreR")):
                return 0
            return track(t, c) + {"hips.px": .016 * np.sin(a), "hips.rz": 2 * np.sin(a), "hips.py": -.012, "chest.rx": 1.2 * np.sin(2 * a), "footL.px": .02, "footR.px": .03, "footL.ry": 9, "footR.ry": 14, "footR.pz": .02}.get(c, 0)
        return s.bake(f, L, True, 24, s.hold)

    # --- walking and running --------------------------------------------------
    def step_path(s, p, reach, lift, stance, heel, toe, back=.52):
        """Ankle offset and foot pitch over one cycle; the ground part moves at constant speed."""
        front, rear = reach * (1 - back), -reach * back
        if p < stance:
            u = p / stance
            strike = max(0, 1 - u / .16)
            off = np.clip((u - .60) / .40, 0, 1)
            pitch = -heel * strike ** 1.5 + toe * off ** 1.6
            y, z = s.plant(pitch)
            return y, front + (rear - front) * u + z, pitch
        u = (p - stance) / (1 - stance)
        y0, z0 = s.plant(toe); z0 += rear
        y1, z1 = s.plant(-heel); z1 += front
        # Leaves and lands at ground speed so the foot never skids.
        slope = -reach / stance * (1 - stance)
        h00, h10, h01, h11 = 2 * u**3 - 3 * u**2 + 1, u**3 - 2 * u**2 + u, -2 * u**3 + 3 * u**2, u**3 - u**2
        z = h00 * z0 + h10 * slope + h01 * z1 + h11 * slope
        pitch = toe * (1 - smooth(min(1, u / .62))) - heel * smooth(max(0, (u - .55) / .45))
        y = y0 * (1 - smooth(min(1, u * 1.15))) + y1 * smooth(u) + lift * np.sin(np.pi * u) ** 1.3
        return max(y, s.plant(pitch)[0] + .006 * np.sin(np.pi * u)), z, pitch

    def hips_height(s, path, stance, count=96):
        """Highest smooth hip curve that both planted legs can reach: straight supporting leg, no stretching."""
        leg = (s.J["thighL"][1] - s.J["footL"][1]) / s.k
        limit = np.full(count, np.inf)
        for i in range(count):
            for shift in (0, .5):
                p = (i / count + shift) % 1
                y, z, _ = path(p)
                if p < stance:
                    limit[i] = min(limit[i], y - leg + np.sqrt(max(.01, (leg * .994) ** 2 - z ** 2)))
        known = np.isfinite(limit)
        limit = np.interp(np.arange(count), np.where(known)[0], limit[known], period=count)
        w = np.exp(-.5 * (np.arange(-count // 2, count // 2) / (count * .055)) ** 2); w /= w.sum()
        soft = np.real(np.fft.ifft(np.fft.fft(limit) * np.fft.fft(np.fft.ifftshift(w))))
        soft -= max(0, (soft - limit).max() * .8)
        return lambda p: np.interp((p % 1) * count, np.arange(count), soft, period=count)

    def gait(s, run=False, hands=None):
        k = s.k
        if run:
            stride = s.stride * (1.15 if s.cane or s.stoop > 10 else 1.78)
            shuffle = s.cane or s.stoop > 10
            stance = .52 if shuffle else .36
            length, lift, heel, toe = (.62 if shuffle else .62), (.07 if shuffle else .20), 8, (30 if shuffle else 52)
            lean, swing, flex, bob = (6 if shuffle else 11), (18 if shuffle else 46), (30 if shuffle else 78), (.012 if shuffle else .034)
        else:
            stride, stance, length = s.stride * .95, .60, 1.04 / s.pace
            lift, heel, toe, lean, swing, flex, bob = .055 * s.bounce, 17, 38, 1.5, 24 * s.swing, 12, .016 * s.bounce
        reach = stride * stance / k
        back = .60 if run else .54
        path = lambda p: s.step_path(p, reach, lift, stance, heel, toe, back)
        height = s.hips_height(path, stance)
        if run:
            low = min(height(p) for p in np.linspace(0, 1, 24)) + .012
            height = lambda p: low - bob * np.cos(4 * np.pi * (p - stance * .5)) - bob * .4
        def f(t, c):
            p = (t / length) % 1
            a = 2 * np.pi * p
            if c.startswith("foot"):
                n = c[4]
                y, z, pitch = path(p if n == "L" else (p + .5) % 1)
                return {"px": -.028 if run else -.012, "py": y, "pz": z, "rx": pitch, "ry": 4}[c[6:]]
            loose = {"hips.py": height(p), "hips.pz": 0.0, "hips.px": .022 * np.sin(a - .3) * (1 if not run else .4),
                     "hips.ry": (-6 if not run else -9) * np.cos(a), "hips.rz": -3.2 * np.sin(a - .4), "hips.rx": lean * .4,
                     "spine.rx": lean * .4, "spine.rz": 2.6 * np.sin(a - .4), "chest.rx": lean * .35 + 1.5 * np.cos(2 * a), "chest.ry": (11 if not run else 17) * np.cos(a - .12), "chest.rz": 1.0 * np.sin(a),
                     "head.rx": -lean * .8 - 1.4 * np.cos(2 * a - .7), "head.ry": -4.5 * np.cos(a - .2),
                     "armL.fwd": -swing * np.cos(a - .10) + (6 if run else 0), "armR.fwd": swing * np.cos(a - .10) + (6 if run else 0),
                     "foreL.flex": flex + (12 if not run else 16) * (1 - np.cos(a - .5)) * .7, "foreR.flex": flex + (12 if not run else 16) * (1 + np.cos(a - .5)) * .7,
                     "armL.out": 4 if run else 0, "armR.out": 4 if run else 0, "handL.rx": 6 * np.cos(a - .9), "handR.rx": -6 * np.cos(a - .9)}
            v = loose.get(c, 0)
            if s.bag and c.startswith(("armL", "foreL")):
                v *= .35
            if hands == "phone":
                # The arm of the phone goes along with the body, and so does the look.
                if c in PHONE:
                    return PHONE[c] + 1.6 * np.cos(2 * a - .4) * (c in ("armR.fwd", "foreR.flex"))
                if c == "head.rx":
                    return 24 - lean * .8 - 1.0 * np.cos(2 * a - .7)
                if c in ("chest.ry", "hips.ry", "head.ry"):
                    return v * .55
            if hands == "parcel" and c.startswith(("armL", "foreL")):
                v = v * .35 + {"armL.out": 7, "foreL.flex": -7}.get(c, 0)
            return v
        def carry(t, c):
            p = (t / length) % 1
            if s.cane:
                # The cane moves with the opposite foot and stands still while planted.
                y, z, _ = s.step_path(p, reach, .10, stance, 0, 0, .54)
                return 0, {"R": s.grip(.12, .29) + np.array([0, y, z]) * k}
            if s.broom:
                return 0, {"R": s.grip(.16, .30, .22) + np.array([0, .02 * np.cos(4 * np.pi * p), .05 * np.cos(2 * np.pi * p)])}
            return 0, None
        s.travel = stride
        frames = s.bake(f, length, True, FPS, carry)
        return s.with_phone(frames) if hands == "phone" else s.with_parcel(frames) if hands == "parcel" else frames

    # --- key poses: fright, leap, complaint ------------------------------------
    def startle(s):
        """Fright: a tiny dip announces the jump, then everything opens and trembles."""
        keys = [(0, {"hips.py": 0, "chest.rx": 0, "head.rx": 0, "armL.out": 0, "armR.out": 0, "armL.fwd": 0, "armR.fwd": 0, "foreL.flex": 0, "foreR.flex": 0, "handL.rx": 0, "handR.rx": 0, "footL.py": 0, "footR.py": 0, "footL.px": 0, "footR.px": 0, "footL.rx": 0, "footR.rx": 0}, smooth),
                (.09, {"hips.py": -.055, "chest.rx": 9, "head.rx": 9, "armL.out": -2, "armR.out": -2, "footL.rx": 0, "footR.rx": 0, "footL.py": 0, "footR.py": 0}, slow_in),
                (.20, {"hips.py": .055, "chest.rx": -13, "head.rx": -12, "armL.out": 44, "armR.out": 44, "armL.fwd": 44, "armR.fwd": 44, "foreL.flex": 88, "foreR.flex": 88, "handL.rx": -40, "handR.rx": -40, "footL.py": .035, "footR.py": .045, "footL.rx": 16, "footR.rx": 16, "footL.px": .04, "footR.px": .04}, snap),
                (.34, {"hips.py": -.045, "footL.py": 0, "footR.py": 0, "footL.rx": 0, "footR.rx": 0, "footL.px": .06, "footR.px": .06}, slow_out),
                (.60, {"hips.py": -.02, "chest.rx": -5, "head.rx": -3, "armL.out": 32, "armR.out": 32, "armL.fwd": 38, "armR.fwd": 38, "foreL.flex": 78, "foreR.flex": 78, "handL.rx": -28, "handR.rx": -28}, overshoot)]
        return s.bake(s.soften(Track(.60, keys)), .60, False, FPS, None if not (s.cane or s.broom) else s.hold)

    def soften(s, track):
        """Older people move less far; children further."""
        def f(t, c):
            v = track(t, c)
            if c.startswith("foot") or c == "hips.py":
                return v * (.45 if s.cane or s.stoop > 10 else 1)
            return v * s.lively * (.35 if s.bag and c.startswith(("armL", "foreL")) else 1)
        return f

    def leap(s):
        """Jump to safety: crouch, stretch, tuck, landing shock that climbs the body, recovery."""
        still = {"hips.py": 0, "hips.rx": 0, "spine.rx": 0, "chest.rx": 0, "head.rx": 0, "armL.fwd": 0, "armR.fwd": 0, "armL.out": 0, "armR.out": 0, "foreL.flex": 0, "foreR.flex": 0, "footL.pz": 0, "footR.pz": 0, "footL.py": 0, "footR.py": 0, "footL.rx": 0, "footR.rx": 0, "footL.px": 0, "footR.px": 0, "handL.rx": 0, "handR.rx": 0}
        keys = [(0, still, smooth),
                (.10, {"hips.py": -.17, "hips.rx": 8, "spine.rx": 9, "chest.rx": 12, "head.rx": -14, "armL.fwd": -46, "armR.fwd": -46, "armL.out": 10, "armR.out": 10, "foreL.flex": 24, "foreR.flex": 24, "footL.pz": .05, "footR.pz": -.10, "footL.py": 0, "footR.py": .02, "footR.rx": 14, "footL.rx": 0}, slow_in),
                (.24, {"hips.py": .10, "hips.rx": 10, "spine.rx": 2, "chest.rx": -6, "head.rx": -8, "armL.fwd": 128, "armR.fwd": 138, "armL.out": 26, "armR.out": 26, "foreL.flex": 26, "foreR.flex": 22, "footL.pz": .22, "footL.py": .24, "footR.pz": -.34, "footR.py": .16, "footR.rx": 58, "footL.rx": -6}, snap),
                (.42, {"hips.py": .16, "hips.rx": 6, "spine.rx": 6, "chest.rx": 4, "head.rx": -8, "armL.fwd": 104, "armR.fwd": 112, "armL.out": 50, "armR.out": 50, "footL.pz": .30, "footL.py": .30, "footR.pz": -.10, "footR.py": .34, "footR.rx": 30, "footL.rx": -14}, linear),
                (.58, {"hips.py": -.02, "footL.pz": .24, "footL.py": 0, "footR.pz": .02, "footR.py": .05, "footL.rx": 0, "footR.rx": 10}, slow_out),
                (.68, {"hips.py": -.20, "hips.rx": 10, "spine.rx": 14, "chest.rx": 17, "head.rx": 12, "armL.fwd": 30, "armR.fwd": 34, "armL.out": 34, "armR.out": 34, "foreL.flex": 40, "foreR.flex": 40, "handL.rx": -20, "handR.rx": -20, "footL.pz": .18, "footR.pz": -.04, "footR.py": 0, "footR.rx": 0}, slow_in),
                (.98, {**still, "hips.py": -.012, "footL.pz": .05, "footR.pz": -.02}, overshoot)]
        return s.bake(s.soften(Track(.98, keys, wave=1.0)), .98, False, FPS, None)

    def angry(s):
        """Leans in and shakes a fist (or the cane), then opens the arms."""
        side, other = ("R", "L")
        if s.bag:
            side, other = "R", "L"
        A, F, H = "arm" + side, "fore" + side, "hand" + side
        B, G = "arm" + other, "fore" + other
        rest = {"hips.py": 0, "spine.rx": 0, "chest.rx": 0, "chest.ry": 0, "head.rx": 0, "head.ry": 0, "head.rz": 0, A + ".fwd": 0, A + ".out": 0, A + ".turn": 0, F + ".flex": 0, H + ".rx": 0, B + ".fwd": 0, B + ".out": 0, G + ".flex": 0, "footL.pz": 0, "footR.pz": 0, "footL.py": 0}
        base = 84 - s.base.get(A + ".fwd", 0)
        up = {A + ".fwd": base, A + ".out": 34, A + ".turn": 24, "spine.rx": 5, "chest.rx": 7, "head.rx": -8, "chest.ry": 12}
        flex = 84 - s.base.get(F + ".flex", 0)
        keys = [(0, rest, smooth), (.16, {A + ".fwd": -26, A + ".out": 6, F + ".flex": 12, "chest.rx": -6, "chest.ry": -13, "head.rx": -5, "hips.py": -.02}, slow_in),
                (.38, {**up, F + ".flex": flex, H + ".rx": 12, "footL.pz": .10, "footL.py": 0, "hips.py": -.012, B + ".out": 12, B + ".fwd": -10}, overshoot)]
        for i in range(4):
            keys.append((.50 + .20 * i, {F + ".flex": flex - 34, H + ".rx": -14, "head.rx": -2, "chest.rx": 10}, slow_in))
            keys.append((.60 + .20 * i, {F + ".flex": flex + 4, H + ".rx": 16, "head.rx": -9, "chest.rx": 6}, smooth))
        keys += [(1.42, {A + ".fwd": 14, A + ".out": 6, A + ".turn": 0, F + ".flex": 30, B + ".fwd": 12, B + ".out": 4, G + ".flex": 30, "chest.ry": 0, "chest.rx": 6}, smooth),
                 (1.62, {A + ".fwd": 34, A + ".out": 46, F + ".flex": 52, H + ".rx": 34, B + ".fwd": 34, B + ".out": 46, G + ".flex": 52, "head.rx": -7, "head.rz": 8, "chest.rx": -4}, overshoot),
                 (2.05, {A + ".fwd": 30, A + ".out": 42, F + ".flex": 48, B + ".fwd": 30, B + ".out": 42, G + ".flex": 48, "head.rz": -7, "head.ry": 12}, smooth),
                 (2.60, {**rest, "footL.pz": .02}, smooth)]
        track = Track(2.6, sorted(keys, key=lambda k: k[0]))
        def f(t, c):
            if c == "prop.free":
                return smooth(np.clip((t - .10) / .22, 0, 1)) * (1 - smooth(np.clip((t - 1.32) / .26, 0, 1))) if s.cane else 0.0
            return s.soften(track)(t, c)
        return s.bake(f, 2.6, False, CALM)

    def scold(s):
        """Both hands to the head, shakes it, then waves the driver away."""
        rest = {"hips.py": 0, "chest.rx": 0, "chest.ry": 0, "head.rx": 0, "head.ry": 0, "head.rz": 0, "armL.fwd": 0, "armR.fwd": 0, "armL.out": 0, "armR.out": 0, "foreL.flex": 0, "foreR.flex": 0, "handR.rx": 0, "foreL.twist": 0, "foreR.twist": 0}
        hold = {"armL.fwd": 78, "armR.fwd": 78 - s.base.get("armR.fwd", 0) * .6, "armL.out": 52, "armR.out": 52, "foreL.flex": 116, "foreR.flex": 116 - s.base.get("foreR.flex", 0) * .6}
        keys = [(0, rest, smooth), (.14, {"hips.py": -.05, "chest.rx": 10, "head.rx": 10, "armL.fwd": -8, "armR.fwd": -8}, slow_in), (.42, {**hold, "hips.py": .01, "chest.rx": -9, "head.rx": -10}, overshoot),
                (.62, {"head.ry": 20, "head.rx": -4}, smooth), (.84, {"head.ry": -20}, smooth), (1.04, {"head.ry": 16}, smooth), (1.24, {"head.ry": 0, **hold}, smooth),
                (1.44, {"armL.fwd": 0, "armL.out": 2, "foreL.flex": 20, "armR.fwd": 26, "armR.out": 4, "foreR.flex": 104, "chest.ry": 10, "handR.rx": 30, "chest.rx": 2}, smooth),
                (1.64, {"armR.fwd": 82, "armR.out": 22, "foreR.flex": 14, "chest.ry": -12, "chest.rx": 7, "handR.rx": -26, "head.rx": 4}, overshoot),
                (1.84, {"armR.fwd": 60, "foreR.flex": 78, "handR.rx": 24, "chest.ry": -2}, smooth), (2.02, {"armR.fwd": 82, "foreR.flex": 14, "handR.rx": -26, "chest.ry": -12}, overshoot), (2.6, rest, smooth)]
        track = Track(2.6, keys)
        return s.bake(s.soften(track), 2.6, False, CALM)

    # --- using things, and falls that nobody causes -----------------------------
    def phone(s):
        """Reads the screen, scrolls with the thumb and looks up now and then."""
        L = 3.0
        look = Track(L, [(0, {"head.rx": 24, "head.ry": 0}, smooth), (1.55, {"head.rx": 25, "head.ry": 0}, smooth), (1.85, {"head.rx": 2, "head.ry": 16}, smooth), (2.35, {"head.rx": 1, "head.ry": 20}, smooth), (2.70, {"head.rx": 24, "head.ry": 0}, smooth)], True)
        def f(t, c):
            a = 2 * np.pi * t / L
            if c in PHONE:
                return PHONE[c] + (3.0 * max(0, np.sin(4 * a)) * (t < 1.6) if c == "handR.rx" else 1.0 * np.sin(a) * (c == "armR.fwd"))
            return look(t, c) + {"hips.px": .024, "hips.rz": 2.6, "spine.rz": -2.4, "hips.py": -.012, "chest.rx": 4 + 1.0 * np.sin(2 * a), "footL.px": .015, "footR.px": .03, "footR.pz": .05, "footL.ry": 8, "footR.ry": 15, "foreL.flex": 4}.get(c, 0)
        return s.with_phone(s.bake(f, L, True, 24, None, springs=False))

    def give(s, parcel=True):
        """Holds something out with both hands; backwards, takes it."""
        L = 1.1
        near = {"armL.fwd": 16, "armR.fwd": 16 - s.base.get("armR.fwd", 0) * .8, "armL.out": -3, "armR.out": -3, "foreL.flex": 74, "foreR.flex": 74 - s.base.get("foreR.flex", 0) * .7, "chest.rx": 0, "head.rx": 8, "hips.py": -.012, "footL.pz": 0, "hips.pz": 0}
        far = {"armL.fwd": 62, "armR.fwd": 62 - s.base.get("armR.fwd", 0) * .8, "foreL.flex": 26, "foreR.flex": 26 - s.base.get("foreR.flex", 0) * .7, "chest.rx": 11, "head.rx": -4, "hips.py": -.035, "footL.pz": .16, "hips.pz": .07}
        rest = {k: 0 for k in near}
        keys = [(0, near, smooth), (.12, {"chest.rx": -3, "armL.fwd": 10, "armR.fwd": 10 - s.base.get("armR.fwd", 0) * .8}, slow_in), (.45, far, overshoot), (.70, far, smooth), (L, rest, smooth)]
        frames = s.bake(Track(L, keys), L, False, CALM, None if not s.broom else s.hold, springs=False)
        return frames if not parcel else s.with_parcel(frames, lambda u: 1 - smooth(np.clip((u * L - .60) / .12, 0, 1)), True)

    def board(s):
        """Into a car: a hand on the roof, one foot in, ducks and sits. Backwards, gets out."""
        L = .80
        still = {c: 0 for c in ("hips.py", "hips.pz", "hips.rx", "hips.ry", "spine.rx", "chest.rx", "head.rx", "armL.fwd", "armR.fwd", "armR.out", "foreL.flex", "foreR.flex", "footL.py", "footL.pz", "footL.rx", "footR.py", "footR.pz", "footR.rx")}
        keys = [(0, still, smooth),
                (.18, {"armR.fwd": 92 - s.base.get("armR.fwd", 0), "armR.out": 12, "foreR.flex": 30, "footL.py": .20, "footL.pz": .16, "footL.rx": 10, "hips.py": -.04, "head.rx": 10}, slow_in),
                (.40, {"hips.py": -.26, "hips.rx": 14, "hips.pz": .16, "spine.rx": 18, "chest.rx": 16, "head.rx": 14, "footL.py": .16, "footL.pz": .40, "footL.rx": 0, "armL.fwd": 30, "foreL.flex": 50, "footR.py": 0, "footR.rx": 24}, smooth),
                (.62, {"hips.py": -.40, "hips.rx": 4, "hips.pz": .22, "spine.rx": 6, "chest.rx": 4, "head.rx": -4, "footR.py": .18, "footR.pz": .24, "footR.rx": 16, "armR.fwd": 46, "foreR.flex": 60}, smooth),
                (L, {"hips.py": -.42, "footR.py": .16, "footR.pz": .42, "footR.rx": 0, "footL.pz": .42, "hips.rx": -4, "armR.fwd": 34, "armR.out": 0, "foreR.flex": 62, "armL.fwd": 34, "foreL.flex": 62}, slow_in)]
        return s.bake(Track(L, keys, wave=.4), L, False, FPS, None if not (s.cane or s.broom) else s.hold, springs=False)

    def hop(s):
        """A jump for joy: both arms up."""
        L = .90
        still = {c: 0 for c in ("hips.py", "hips.rx", "spine.rx", "chest.rx", "head.rx", "armL.fwd", "armR.fwd", "armL.out", "armR.out", "foreL.flex", "foreR.flex", "footL.py", "footR.py", "footL.pz", "footR.pz", "footL.rx", "footR.rx")}
        keys = [(0, still, smooth), (.16, {"hips.py": -.15, "hips.rx": 6, "spine.rx": 9, "chest.rx": 10, "head.rx": -6, "armL.fwd": -34, "armR.fwd": -34, "footL.py": 0, "footR.py": 0, "footL.rx": 0, "footR.rx": 0}, slow_in),
                (.36, {"hips.py": .22, "hips.rx": 0, "spine.rx": -4, "chest.rx": -8, "head.rx": -10, "armL.fwd": 150, "armR.fwd": 158, "armL.out": 14, "armR.out": 14, "foreL.flex": 10, "foreR.flex": 10, "footL.py": .24, "footR.py": .27, "footL.pz": -.10, "footR.pz": -.16, "footL.rx": 40, "footR.rx": 46}, snap),
                (.54, {"hips.py": -.02, "footL.py": 0, "footR.py": 0, "footL.pz": 0, "footR.pz": 0, "footL.rx": 0, "footR.rx": 0}, slow_out),
                (.64, {"hips.py": -.13, "spine.rx": 8, "chest.rx": 8, "head.rx": 4, "armL.fwd": 40, "armR.fwd": 40, "armL.out": 20, "armR.out": 20, "foreL.flex": 30, "foreR.flex": 30}, slow_in), (L, still, smooth)]
        return s.bake(s.soften(Track(L, keys)), L, False, FPS, None)

    # How far the body goes in the falls, in metres for somebody 1.78 m tall. The game
    # moves them the same way, see lunge() in crowd.gd.
    TRIP, TUMBLE = .75, 1.9

    @staticmethod
    def lunge(u):
        return 1 - (1 - u) ** 2

    def trip(s):
        """A foot catches: the body goes ahead, the arms open and quick steps save the day."""
        L, D = 1.0, s.TRIP
        # Feet by their place on the ground, from which the way of the body is taken away.
        keys = [(0, {"L": .10, "R": -.25, "Ly": 0, "Ry": .02, "Rr": 24, "Lr": 0, "hips.py": -.012, "hips.rx": 0, "spine.rx": 0, "chest.rx": 0, "head.rx": 0, "armL.fwd": 0, "armR.fwd": 0, "armL.out": 0, "armR.out": 0, "foreL.flex": 0, "foreR.flex": 0}, smooth),
                (.12, {"R": -.14, "Ry": .05, "Rr": 34, "L": .10, "Ly": 0, "Lr": 6}, linear),
                (.28, {"R": .42, "Ry": .12, "Rr": -4, "L": .10, "Ly": .02, "Lr": 34, "hips.py": -.05, "hips.rx": 14, "spine.rx": 15, "chest.rx": 13, "head.rx": -22, "armL.fwd": 58, "armR.fwd": 40, "armL.out": 40, "armR.out": 48, "foreL.flex": 30, "foreR.flex": 26}, smooth),
                (.38, {"R": .60, "Ry": 0, "Rr": 0, "L": .22, "Ly": .10, "Lr": 40}, linear),
                (.56, {"R": .60, "Ry": 0, "Rr": 10, "L": .82, "Ly": 0, "Lr": 0, "hips.py": -.09, "hips.rx": 10, "spine.rx": 12, "chest.rx": 8, "head.rx": -8, "armL.fwd": 30, "armR.fwd": 50, "armL.out": 34, "armR.out": 30}, smooth),
                (.76, {"R": .74, "Ry": .06, "Rr": 10, "L": .82, "hips.py": -.03, "hips.rx": 2}, smooth),
                (L, {"R": .74, "Ry": 0, "Rr": 0, "L": .78, "Ly": 0, "Lr": 0, "hips.py": -.012, "hips.rx": 0, "spine.rx": 0, "chest.rx": 0, "head.rx": 0, "armL.fwd": 0, "armR.fwd": 0, "armL.out": 0, "armR.out": 0, "foreL.flex": 0, "foreR.flex": 0}, smooth)]
        track = Track(L, keys)
        def f(t, c):
            if c.startswith("foot"):
                n = c[4]
                return {"pz": track(t, n) - D * s.lunge(t / L), "py": track(t, n + "y"), "rx": track(t, n + "r")}.get(c[6:], 0)
            return track(t, c) * (1 if c.startswith("hips") else s.lively)
        return s.bake(f, L, False, FPS, None, springs=False)

    def tumble(s):
        """Trips, falls ahead, rolls over the shoulders, sits up, stands and dusts the clothes."""
        L, D = 2.8, s.TUMBLE
        leg = (s.J["thighL"][1] - s.J["footL"][1]) / s.k
        high = s.J["hips"][1] / s.k
        body = Track(L, [(0, {"angle": 0, "down": 0, "tuck": 0, "spine": 0, "arms": 0, "flex": 0, "open": 0}, smooth), (.22, {"angle": 26, "down": -.10, "spine": 18, "arms": 70, "flex": 20, "open": 24, "tuck": 0}, slow_in),
                         (.52, {"angle": 96, "down": -.66, "spine": 26, "arms": 66, "flex": 96, "open": 26, "tuck": .55}, slow_out), (.80, {"angle": 205, "down": -.72, "spine": 34, "arms": 52, "flex": 104, "open": 10, "tuck": .95}, linear),
                         (1.12, {"angle": 335, "down": -.70, "spine": 24, "arms": 50, "flex": 60, "open": 6, "tuck": .75}, linear), (1.36, {"angle": 372, "down": -.58, "spine": 14, "arms": 36, "flex": 50, "open": 10, "tuck": .35}, slow_in),
                         (1.80, {"angle": 366, "down": -.16, "spine": 16, "arms": 20, "flex": 30, "open": 4, "tuck": 0}, smooth), (2.02, {"angle": 360, "down": -.02, "spine": 12, "arms": 14, "flex": 34}, smooth), (L, {"angle": 360, "down": -.012, "spine": 0, "arms": 0, "flex": 0, "open": 0}, smooth)], wave=0)
        stand = lambda t: 1 - smooth(np.clip((t - .20) / .24, 0, 1)) + smooth(np.clip((t - 1.16) / .24, 0, 1))
        def foot(t, m):
            """Where a foot goes with the body: folded under the hips and turning with them."""
            a, tuck = np.radians(body(t, "angle")), body(t, "tuck")
            far = leg * (1 - .52 * tuck)
            y, z = -far * np.cos(tuck * .9), far * np.sin(tuck * .9)
            down = high + body(t, "down") - (high - (s.J["thighL"][1] - s.J["footL"][1]) / s.k - s.J["footL"][1] / s.k)
            hip = high + body(t, "down")
            py = hip + y * np.cos(a) - z * np.sin(a) - s.J["footL"][1] / s.k - (high - s.J["thighL"][1] / s.k)
            return max(0, py), y * np.sin(a) + z * np.cos(a)
        def f(t, c):
            dust = np.clip((t - 1.95) / .15, 0, 1) * np.clip((L - t) / .25, 0, 1)
            pat = np.sin((t - 1.95) * 26) * dust
            if c.startswith("foot"):
                m = 1 if c[4] == "L" else -1
                py, pz = foot(t, m)
                w = np.clip(stand(t), 0, 1)
                # Standing: one foot a little ahead of the other, still on the ground.
                first = .10 * m if t > .7 else (.12 * m - D * s.lunge(t / L) * (t < .7))
                last = .10 * m + D * (1 - s.lunge(t / L)) * 0
                still = first if t < .7 else last
                return {"py": py * (1 - w), "pz": pz * (1 - w) + still * w, "rx": ((body(t, "angle") + 180) % 360 - 180) * (1 - w) * .8 + 30 * w * (1 - w), "px": .02}.get(c[6:], 0)
            sp = body(t, "spine")
            arms, flex, wide = body(t, "arms"), body(t, "flex"), body(t, "open")
            return {"hips.py": body(t, "down"), "hips.rx": body(t, "angle"), "spine.rx": sp, "chest.rx": sp * .8, "head.rx": sp * (1.0 if .45 < t < 1.2 else -.3) + 10 * dust,
                    "armL.fwd": arms - 6 * pat, "armR.fwd": arms + 6 * pat, "armL.out": wide, "armR.out": wide, "foreL.flex": flex + 14 * pat, "foreR.flex": flex - 14 * pat}.get(c, 0)
        frames = s.bake(f, L, False, CALM, None, springs=False)
        # Nothing of the body goes into the ground: it rolls over what is lowest.
        round_ = [("head", (0, .13, .02), .17), ("chest", (0, .18, -.02), .19), ("chest", (0, .02, -.02), .18), ("hips", (0, .02, -.02), .17), ("foreL", (0, 0, 0), .05), ("foreR", (0, 0, 0), .05), ("handL", (0, 0, 0), .03), ("handR", (0, 0, 0), .03), ("shinL", (0, 0, 0), .07), ("shinR", (0, 0, 0), .07)]
        need = np.array([max(0, -min((P[b] + R[b] @ (np.array(at) * s.k))[1] - r * s.k for b, at, r in round_)) for R, P in frames])
        need = np.array([need[max(0, i - 2):i + 3].max() for i in range(len(need))])
        need = np.convolve(np.pad(need, 2, "edge"), np.array([1, 2, 3, 2, 1]) / 9, "valid")
        for (R, P), up in zip(frames, need):
            for b in P:
                P[b] = P[b] + np.array([0, up, 0])
        return frames

    def sweep(s):
        L = 1.6
        def f(t, c):
            a = 2 * np.pi * t / L
            return {"hips.py": -.02, "spine.rx": 9, "chest.rx": 9, "head.rx": 8, "chest.ry": 9 * np.sin(a), "hips.px": .02 * np.sin(a), "footL.pz": .10, "footR.pz": -.06, "footL.px": .03, "footR.px": .03, "armL.fwd": 46, "armL.out": 4, "foreL.flex": 58, "foreL.twist": -20}.get(c, 0)
        def carry(t, c):
            a = 2 * np.pi * t / L
            back = max(0, np.cos(a))
            return 0, {"R": s.grip(.30 + .09 * np.sin(a), .20 - .09 * np.sin(a), .02 + .04 * back)}
        return s.bake(lambda t, c: f(t, c) if c != "prop.rz" else 10 * np.sin(2 * np.pi * t / L), L, True, FPS, carry, springs=False)

    # --- wheelchair -----------------------------------------------------------
    def rim(s, m, degrees, out=0.0):
        hub = s.J["wheelL" if m > 0 else "wheelR"]
        a = np.radians(degrees)
        hand = unit(s.J["handL"] - s.J["foreL"]) * .07
        return hub + np.array([m * (.035 + out), np.cos(a) * (.245 + out * .8) + .055, np.sin(a) * (.245 + out * .8)])

    def seat_idle(s, talk=False):
        L = 4.0
        look = Track(L, [(0, {"head.ry": 0}, smooth), (.9, {"head.ry": 28}, smooth), (1.8, {"head.ry": 22}, smooth), (2.6, {"head.ry": -26}, smooth), (3.4, {"head.ry": -20}, smooth)], True)
        beat = Track(L, [(0, {"armR.fwd": 20, "armR.out": 16, "foreR.flex": 60, "head.rx": 0, "handR.rx": 0}, smooth), (.5, {"armR.fwd": 40, "armR.out": 26, "foreR.flex": 92, "handR.rx": 24, "head.rx": 5}, slow_in), (.8, {"armR.fwd": 32, "armR.out": 22, "foreR.flex": 62, "handR.rx": -16, "head.rx": -3}, overshoot),
                         (1.3, {"armR.fwd": 44, "armR.out": 32, "foreR.flex": 84, "handR.rx": 24, "head.rx": 5}, slow_in), (2.1, {"armR.fwd": 20, "armR.out": 16, "foreR.flex": 60, "handR.rx": 0, "head.rx": 0}, smooth), (2.6, {"head.rx": 7}, smooth), (2.9, {"head.rx": -2}, smooth)], True)
        def f(t, c):
            a = 2 * np.pi * t / L
            return (beat(t, c) if talk else look(t, c)) + {"spine.rx": -4 + 1.0 * np.sin(2 * a), "chest.rx": 1.2 * np.sin(2 * a)}.get(c, 0)
        def hands(t, c):
            spots = {"L": s.rim(1, 6)}
            if not talk:
                spots["R"] = s.rim(-1, 6)
            return 0, spots
        return s.bake(f, L, True, 24, hands)

    def push(s, fast=False):
        """Hands drive the rims through the first part of the cycle, then swing back."""
        turnover = 225.0 if not fast else 270.0
        s.travel = np.radians(turnover) * .304
        L = 1.15 if not fast else .62
        grip = .46
        lean = 4 if not fast else 13
        def f(t, c):
            p = t / L
            a = 2 * np.pi * p
            work = np.sin(np.pi * min(1, p / grip)) if p < grip else 0
            return {"spine.rx": lean + 5 * np.sin(a - .6), "chest.rx": lean * .6 + 6 * np.sin(a - .9), "head.rx": -lean * 1.2 - 5 * np.sin(a - 1.1), "handL.rx": -10 * work, "handR.rx": -10 * work}.get(c, 0)
        first, last = -42.0, 58.0
        def hands(t, c):
            p = t / L
            if p < grip:
                # While gripping, the hand turns exactly with the wheel at the end of the push.
                u = p / grip
                deg, out = first + (last - first) * (u * .75 + .25 * u * u), 0.0
            else:
                u = (p - grip) / (1 - grip)
                deg, out = last + (first - last) * smooth(u), .075 * np.sin(np.pi * u)
            return turnover * p, {"L": s.rim(1, deg, out), "R": s.rim(-1, deg, out)}
        return s.bake(f, L, True, FPS, hands)

    def seat_startle(s):
        keys = [(0, {"spine.rx": 0, "chest.rx": 0, "head.rx": 0, "hips.rx": 0, "armL.out": 10, "armR.out": 10, "foreL.flex": 40, "foreR.flex": 40, "armL.fwd": 10, "armR.fwd": 10}, smooth), (.09, {"spine.rx": 9, "chest.rx": 6, "head.rx": 8}, slow_in),
                (.21, {"spine.rx": -9, "chest.rx": -10, "head.rx": -12, "armL.out": 46, "armR.out": 46, "armL.fwd": 46, "armR.fwd": 46, "foreL.flex": 86, "foreR.flex": 86, "handL.rx": -34, "handR.rx": -34}, snap),
                (.6, {"spine.rx": 0, "chest.rx": 0, "head.rx": 0, "armL.out": 26, "armR.out": 26, "armL.fwd": 26, "armR.fwd": 26, "foreL.flex": 60, "foreR.flex": 60, "handL.rx": 0, "handR.rx": 0}, overshoot)]
        return s.bake(Track(.6, keys), .6, False, FPS)

    def dash(s):
        """Emergency shove on the rims: chair and trunk lunge, small wheels lift and touch down again."""
        L = .98
        keys = [(0, {"spine.rx": 0, "chest.rx": 0, "head.rx": 0, "hips.rx": 0}, smooth), (.10, {"spine.rx": -7, "chest.rx": -5, "head.rx": -4, "hips.rx": 0}, slow_in), (.32, {"spine.rx": 20, "chest.rx": 15, "head.rx": -24, "hips.rx": -7}, snap),
                (.60, {"hips.rx": 0, "spine.rx": 15, "chest.rx": 10, "head.rx": -12}, slow_out), (.70, {"spine.rx": 21, "chest.rx": 14, "head.rx": 0}, slow_in), (L, {"spine.rx": 0, "chest.rx": 0, "head.rx": 0, "hips.rx": 0}, overshoot)]
        track = Track(L, keys)
        way = Track(L, [(0, {"a": 0}, smooth), (.10, {"a": -45}, slow_in), (.36, {"a": 60}, slow_in), (.62, {"a": -30}, smooth), (.80, {"a": 40}, slow_in), (L, {"a": 6}, smooth)])
        out = Track(L, [(0, {"a": 0}, smooth), (.36, {"a": 0}, linear), (.48, {"a": 1}, smooth), (.60, {"a": 0}, smooth), (L, {"a": 0}, linear)])
        return s.bake(track, L, False, FPS, lambda t, c: (0.0, {"L": s.rim(1, way(t, "a"), .07 * out(t, "a")), "R": s.rim(-1, way(t, "a"), .07 * out(t, "a"))}))

    def seat_angry(s, both=False):
        keys = Track(2.6, [(0, {"armR.fwd": 10, "armR.out": 14, "foreR.flex": 50, "chest.rx": 0, "head.rx": 0, "chest.ry": 0}, smooth), (.16, {"armR.fwd": -10, "chest.rx": -7, "chest.ry": -12}, slow_in), (.38, {"armR.fwd": 108, "armR.out": 30, "foreR.flex": 84, "chest.rx": 12, "chest.ry": 12, "head.rx": -10}, overshoot)] +
                     [(.50 + .1 * i, {"foreR.flex": 48 if i % 2 == 0 else 88, "handR.rx": -12 if i % 2 == 0 else 14, "head.rx": -4 if i % 2 == 0 else -11}, smooth) for i in range(8)] +
                     [(1.55, {"armR.fwd": 36, "armR.out": 50, "foreR.flex": 50, "handR.rx": 30, "chest.ry": 0, "chest.rx": -3, "head.rx": -6}, overshoot), (2.0, {"armR.fwd": 34, "armR.out": 48, "foreR.flex": 48, "head.ry": 12}, smooth), (2.6, {"armR.fwd": 10, "armR.out": 14, "foreR.flex": 50, "handR.rx": 0, "chest.rx": 0, "head.rx": 0, "head.ry": 0}, smooth)])
        if both:
            old = keys
            keys = lambda t, c: old(t, c.replace("L.", "R.")) if c.startswith(("armL", "foreL", "handL")) else old(t, c)
            return s.bake(keys, 2.6, False, CALM)
        return s.bake(keys, 2.6, False, CALM, lambda t, c: (0, {"L": s.rim(1, 6)}))

    def clips(s):
        """name -> (frames, fps, loop, metres per cycle)"""
        out = {}
        if s.seated:
            out["idle"] = (s.seat_idle(), 24, True, 0)
            out["wait"] = out["idle"]
            out["talk"] = (s.seat_idle(True), 24, True, 0)
            f = s.push(); out["walk"] = (f, FPS, True, s.travel)
            f = s.push(True); out["run"] = (f, FPS, True, s.travel)
            out["startle"] = (s.seat_startle(), FPS, False, 0)
            out["leap"] = (s.dash(), FPS, False, 0)
            out["angry"] = (s.seat_angry(), CALM, False, 0)
            out["scold"] = (s.seat_angry(True), CALM, False, 0)
            out["give"] = out["hand"] = out["idle"]
            out["board"] = out["leap"]
            return out
        out["idle"] = (s.idle(), 24, True, 0)
        out["wait"] = (s.sweep(), FPS, True, 0) if s.broom else (s.wait(), 24, True, 0)
        out["talk"] = (s.talk(), 24, True, 0)
        f = s.gait(); out["walk"] = (f, FPS, True, s.travel)
        f = s.gait(True); out["run"] = (f, FPS, True, s.travel)
        out["startle"] = (s.startle(), FPS, False, 0)
        out["leap"] = (s.leap(), FPS, False, 0)
        out["angry"] = (s.angry(), CALM, False, 0)
        out["scold"] = (s.scold(), CALM, False, 0) if not s.broom else out["angry"]
        out["give"] = (s.give(), CALM, False, 0)
        out["hand"] = (s.give(False), CALM, False, 0)
        out["board"] = (s.board(), FPS, False, 0)
        if s.cane or s.broom:
            return out
        old = s.stoop > 10
        if not old:
            out["phone"] = (s.phone(), 24, True, 0)
            f = s.gait(hands="phone"); out["text"] = (f, FPS, True, s.travel)
            out["trip"] = (s.trip(), FPS, False, 0)
            out["hop"] = (s.hop(), FPS, False, 0)
        if not s.bag:
            f = s.gait(hands="parcel"); out["carry"] = (f, FPS, True, s.travel)
        if s.tumbles:
            out["tumble"] = (s.tumble(), CALM, False, 0)
        # The movements from Mixamo take the place of these wherever they fit.
        return mocap.apply(s, out)

STYLE = dict(tourist=dict(pace=.9, swing=.9), cook=dict(swing=1.15, bounce=1.2), clerk=dict(pace=1.15, stride=1.44), director=dict(pace=1.12, swing=.8, stride=1.30), grandpa=dict(stoop=17, stride=.86, pace=.86, swing=.5, bounce=.6, cane=True, lively=.8),
             grandma=dict(stoop=13, stride=.84, pace=.88, swing=.5, bounce=.6, bag=True, lively=.85), skater=dict(tumbles=True, stoop=6, pace=.95, swing=1.1, bounce=1.35), student=dict(tumbles=True, pace=1.05, bounce=1.2), boy=dict(tumbles=True, pace=1.25, bounce=1.5, swing=1.25, kid=True, lively=1.15),
             girl=dict(pace=1.25, bounce=1.6, swing=1.3, kid=True, lively=1.15), wheels=dict(seated=True), sweeper=dict(broom=True, pace=.92), police=dict(width=4, pace=.94, swing=.8, bounce=.8), policewoman=dict(width=3, pace=.96, swing=.85, bounce=.85), fan=dict(tumbles=True, pace=1.02, swing=1.1, bounce=1.3, lively=1.2), fanwoman=dict(pace=1.05, swing=1.15, bounce=1.35, lively=1.2), uncle=dict(width=7, pace=.88, swing=.85, bounce=.9), courier=dict(tumbles=True, pace=1.2, stride=1.44), runner=dict(bag=True, pace=1.08), musician=dict(tumbles=True, stride=1.46, pace=.9, bounce=1.25),
             bigman=dict(width=7, pace=.86, swing=.85, bounce=.8), bigwoman=dict(width=6, pace=.9, swing=.9, bounce=.9), neighbor=dict(tumbles=True), neighborwoman=dict(pace=1.05, swing=1.1, bounce=1.2))
HEIGHT = dict(tourist=1.80, cook=1.68, clerk=1.76, director=1.67, grandpa=1.69, grandma=1.58, skater=1.70, student=1.62, boy=1.24, girl=1.18, wheels=1.74, sweeper=1.72, police=1.76, policewoman=1.67, fan=1.76, fanwoman=1.66, uncle=1.74, courier=1.75, runner=1.66, musician=1.86,
              bigman=1.76, bigwoman=1.65, neighbor=1.78, neighborwoman=1.66)
