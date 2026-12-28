"""Movement of the animals: legs by inverse kinematics, tail, ears and wings by delayed waves."""
import numpy as np
from shape import turn, unit
from motion import FPS, SIDES, two_bones, frame, smooth, slow_in, overshoot, linear, Track

class Beast:
    PARENT = dict(hips=None, chest="hips", neck="chest", head="neck", tail="hips", tail2="tail")
    def __init__(s, joints, cat=False, stride=.72, paw=None, front=None):
        s.J = {k: np.asarray(v, dtype=np.float64) for k, v in joints.items()}
        s.cat, s.stride, s.misses = cat, stride, []
        s.k = s.J["thighL"][1] / .42
        s.paw, s.front = paw, front

    def solve(s, c):
        J, R, P = s.J, {}, {}
        g = lambda n: c.get(n, 0.0)
        R["hips"] = turn(g("rx"), g("ry"), g("rz")).astype(np.float64)
        P["hips"] = J["hips"] + np.array([g("px"), g("py"), g("pz")]) * s.k
        for b in ("chest", "neck", "head", "tail", "tail2"):
            p = s.PARENT[b]
            R[b] = R[p] @ turn(g(b + ".rx"), g(b + ".ry"), g(b + ".rz"))
            P[b] = P[p] + R[p] @ (J[b] - J[p])
        for n, m in SIDES:
            for a, b, e, hold, pole, key in (("arm", "fore", "end:fore", "chest", -1, "F"), ("thigh", "shin", "hock", "hips", 1, "H")):
                a, b, e = a + n, b + n, e + n
                paw = J["end:fore" + n] if key == "F" else J["end:hock" + n]
                target = paw + np.array([0, g(key + n + ".y"), g(key + n + ".z")]) * s.k
                pitch = turn(x=g(key + n + ".rx")).astype(np.float64)
                if key == "H" and s.paw is not None:
                    # Lifts the ankle just enough for the turned paw to stay on the floor.
                    reach_ = (pitch @ s.paw.T)[1].min() + paw[1] + g(key + n + ".y") * s.k
                    target = target - np.array([0, min(0, reach_), 0])
                goal = target if key == "F" else target + pitch @ (J["hock" + n] - paw)
                P[a] = P[hold] + R[hold] @ (J[a] - J[hold])
                bend = np.array([0, 0, float(pole)])
                mid, end, miss = two_bones(P[a], goal, np.linalg.norm(J[b] - J[a]), np.linalg.norm(J[e] - J[b]), bend)
                s.misses.append(miss)
                side = np.array([1.0, 0, 0])
                R[b] = frame(end - mid, side) @ frame(J[e] - J[b], side).T
                if key == "F" and s.front is not None:
                    # The front paw turns with the forearm: lift the wrist until the paw rests on the floor.
                    low = (R[b] @ s.front.T)[1].min() + end[1]
                    if low < 0:
                        mid, end, miss = two_bones(P[a], goal - np.array([0, low, 0]), np.linalg.norm(J[b] - J[a]), np.linalg.norm(J[e] - J[b]), bend)
                        R[b] = frame(end - mid, side) @ frame(J[e] - J[b], side).T
                R[a] = frame(mid - P[a], side) @ frame(J[b] - J[a], side).T
                P[b] = mid
                if key == "H":
                    R["hock" + n], P["hock" + n] = pitch, end
        return R, P

    def leg(s, p, reach, lift, stance):
        front, rear = reach / 2, -reach / 2
        if p < stance:
            u = p / stance
            return 0.0, front + (rear - front) * u, 26 * max(0, (u - .7) / .3)
        u = (p - stance) / (1 - stance)
        slope = -reach / stance * (1 - stance)
        z = (2 * u**3 - 3 * u**2 + 1) * rear + (u**3 - 2 * u**2 + u) * slope + (-2 * u**3 + 3 * u**2) * front + (u**3 - u**2) * slope
        return lift * np.sin(np.pi * u) ** 1.2, z, 26 * (1 - smooth(min(1, u / .7)))

    def bake(s, f, length, loop, fps):
        n = max(2, int(round(length * fps)))
        return [s.solve(f(t)) for t in (np.arange(n) / fps if loop else np.linspace(0, length, n))]

    def move(s, phases, length, stance, lift, gallop=False):
        stride = s.stride * (2.3 if gallop else 1.0)
        reach = stride * stance / s.k
        s.travel = stride
        def f(t):
            p = t / length; a = 2 * np.pi * p
            c = {}
            for leg, start in phases.items():
                y, z, r = s.leg((p + start) % 1, reach, lift, stance)
                c[leg + ".y"], c[leg + ".z"], c[leg + ".rx"] = y, z, r
            if gallop:
                c.update({"py": -.045 + .05 * np.sin(a + .9), "rx": 9 * np.sin(a + 2.4), "chest.rx": 13 * np.sin(a + 3.6), "neck.rx": -8 + 8 * np.sin(a + .3), "head.rx": 5 - 6 * np.sin(a + .1), "tail.rx": -38 + 15 * np.sin(a - .6), "tail2.rx": 20 * np.sin(a - 1.4)})
            else:
                c.update({"py": -.022 + .008 * np.cos(2 * a), "rz": 1.8 * np.sin(a), "ry": 2.5 * np.cos(a), "chest.ry": -4 * np.cos(a), "neck.rx": 3 * np.cos(2 * a - .6), "head.rx": -3 * np.cos(2 * a - 1.0), "tail.rx": -8, "tail.ry": (18 if not s.cat else 7) * np.sin(2 * a if not s.cat else a), "tail2.ry": (22 if not s.cat else 14) * np.sin((2 * a if not s.cat else a) - .9)})
            return c
        return s.bake(f, length, True, FPS)

    def stand(s):
        L = 2.0
        def f(t):
            a = 2 * np.pi * t / L
            return {"py": -.006 + .003 * np.sin(2 * a), "chest.rx": .8 * np.sin(4 * a), "neck.ry": 18 * np.sin(a), "head.ry": 14 * np.sin(a - .5), "head.rz": 7 * np.sin(a + 1), "head.rx": 1.5 * np.sin(8 * a), "tail.ry": 28 * np.sin(6 * a), "tail2.ry": 30 * np.sin(6 * a - .9)}
        return s.bake(f, L, True, 24)

    def sit(s):
        L = 3.0
        up = 34 if s.cat else 30
        def f(t):
            a = 2 * np.pi * t / L
            wag = np.sin(a) if s.cat else np.sin(6 * a)
            c = {"py": -.205 if not s.cat else -.165, "pz": .02, "rx": -up, "chest.rx": -6 + .8 * np.sin(2 * a), "neck.rx": up * .55, "head.rx": up * .55 + 3 * np.sin(a), "neck.ry": 14 * np.sin(a), "head.ry": 18 * np.sin(a - .4), "tail.rx": -58 if not s.cat else -34, "tail2.rx": -20 if not s.cat else -8, "tail.ry": 14 * wag, "tail2.ry": 30 * wag}
            for n in "LR":
                c["H" + n + ".z"] = .16; c["H" + n + ".rx"] = -58; c["H" + n + ".y"] = .0
                c["F" + n + ".z"] = -.055
            return c
        return s.bake(f, L, True, 24)

    def fright(s):
        still = {"py": 0, "rx": 0, "chest.rx": 0, "neck.rx": 0, "head.rx": 0, "tail.rx": 0, "FL.y": 0, "FR.y": 0, "FL.z": 0, "FR.z": 0}
        track = Track(.5, [(0, still, smooth), (.09, {"py": -.07, "neck.rx": 10}, slow_in), (.20, {"py": .045, "rx": -13, "chest.rx": -9, "neck.rx": -12, "head.rx": -9, "tail.rx": 26, "FL.y": .10, "FR.y": .12, "FL.z": .05, "FR.z": .03}, slow_in), (.34, {"py": -.05, "FL.y": 0, "FR.y": 0, "FL.z": 0, "FR.z": 0, "rx": 0}, linear), (.5, still, overshoot)], wave=0)
        return s.bake(lambda t: {k: track(t, k) for k in still}, .5, False, FPS)

    def bark(s):
        """Three barks: each one pulls the head back, snaps forward and rocks the body."""
        keys = [(0, {"neck.rx": 0, "head.rx": 0, "chest.rx": 0, "py": 0, "pz": 0}, smooth)]
        for i in range(3):
            t = .12 + i * .42
            keys += [(t, {"neck.rx": 8, "head.rx": 8, "chest.rx": 2, "py": -.02, "pz": -.02}, smooth), (t + .09, {"neck.rx": -15, "head.rx": -22, "chest.rx": -5, "py": .012, "pz": .03}, slow_in), (t + .24, {"neck.rx": -4, "head.rx": -6, "chest.rx": 0, "py": -.008, "pz": .01}, smooth)]
        keys.append((1.6, {"neck.rx": 0, "head.rx": 0, "chest.rx": 0, "py": 0, "pz": 0}, smooth))
        track = Track(1.6, keys, wave=0)
        return s.bake(lambda t: {**{k: track(t, k) for k in ("neck.rx", "head.rx", "chest.rx", "py", "pz")}, "tail.ry": 12 * np.sin(t * 26), "tail.rx": 10}, 1.6, False, FPS)

    def clips(s):
        out = dict(idle=(s.stand() if not s.cat else s.sit(), 24, True, 0))
        out["wait"] = (s.sit(), 24, True, 0)
        out["talk"] = out["wait"]
        f = s.move(dict(HL=0, FR=.04, HR=.5, FL=.54), .56 if not s.cat else .60, .56, .085); out["walk"] = (f, FPS, True, s.travel)
        f = s.move(dict(HL=0, HR=.10, FL=.52, FR=.62), .40 if not s.cat else .36, .34, .14, True); out["run"] = (f, FPS, True, s.travel)
        out["startle"] = (s.fright(), FPS, False, 0)
        out["leap"] = out["run"]
        out["angry"] = (s.bark(), FPS, False, 0) if not s.cat else (s.fright(), FPS, False, 0)
        out["scold"] = out["angry"]
        return out

class Bird:
    PARENT = dict(hips=None, neck="hips", head="neck", tail="hips", wingL="hips", tipL="wingL", wingR="hips", tipR="wingR", legL="hips", footL="legL", legR="hips", footR="legR")
    def __init__(s, joints):
        s.J = {k: np.asarray(v, dtype=np.float64) for k, v in joints.items()}
        s.misses = [0]

    def folded(s, m, inner=16, outer=2):
        def aim(down):
            r = np.radians(down)
            back = unit([m * -.02, -np.sin(r), -np.cos(r)]).astype(np.float64)
            out = np.array([m, .45, 0.0]); out -= back * (out @ back); out /= np.linalg.norm(out)
            return np.stack([back, out, np.cross(back, out)], 1) @ np.stack([[m, 0, 0], [0, 1, 0], [0, 0, m]], 1).T.astype(np.float64)
        # Feathers slide over each other: the folded wing is shorter and lies flat on the side.
        a, b = aim(inner), aim(outer)
        first = a @ np.diag([.62, .55, .62]); last = b @ np.diag([.62, .55, .50])
        return first, np.linalg.inv(first) @ last

    def solve(s, c):
        J, R, P = s.J, {}, {}
        g = lambda n: c.get(n, 0.0)
        R["hips"], P["hips"] = turn(g("rx"), g("ry"), g("rz")).astype(np.float64), J["hips"] + np.array([0, g("py"), 0])
        def child(b, local, shift=None):
            p = s.PARENT[b]
            R[b] = R[p] @ local
            P[b] = P[p] + R[p] @ (J[b] - J[p] + (np.zeros(3) if shift is None else shift))
        child("neck", turn(g("neck.rx"), 0, 0))
        child("head", turn(g("head.rx"), g("head.ry"), 0), np.array([0, 0, g("head.z")]))
        child("tail", turn(g("tail.rx"), 0, 0))
        for n, m in SIDES:
            if "flap" in c:
                child("wing" + n, turn(y=m * g("sweep"), z=m * g("flap")))
                child("tip" + n, turn(y=m * g("sweep") * 1.2, z=m * g("tip")))
            else:
                a, b = s.folded(m)
                child("wing" + n, a); child("tip" + n, b)
            child("leg" + n, turn(x=g("leg" + n)), np.array([0, g("up" + n), 0]))
            child("foot" + n, turn(x=-g("leg" + n) - g("rx") + g("toe" + n)))
        return R, P

    def bake(s, f, length, fps, loop=True):
        n = max(2, int(round(length * fps)))
        return [s.solve(f(t / fps / length)) for t in range(n)]

    def clips(s):
        def idle(p):
            a = 2 * np.pi * p
            return {"py": .001 * np.sin(2 * a), "head.ry": 38 * np.sign(np.sin(a)) * smooth(min(1, abs(np.sin(a)) * 3)), "head.rx": 6 * np.sin(3 * a), "tail.rx": 2 * np.sin(2 * a)}
        def peck(p):
            hit = max(0, np.sin(3 * 2 * np.pi * p)) ** .6 if p < .667 else 0
            down = smooth(min(1, p / .10)) * (1 - smooth(max(0, min(1, (p - .72) / .2))))
            return {"rx": 30 * down, "neck.rx": 42 * down + 16 * hit * down, "head.rx": 22 * down + 10 * hit * down, "tail.rx": -8 * down, "legL": -30 * down * 0, "py": -.006 * down}
        def walk(p, power=1.0):
            a = 2 * np.pi * p
            # The head stays still over the ground while the body catches up, then snaps forward.
            q = (2 * p) % 1
            tri = 2 * abs(2 * (p % 1) - 1) - 1
            bob = .022 * (1 - 2 * (q / .72)) if q < .72 else .022 * (-1 + 2 * slow_in((q - .72) / .28))
            return {"rx": 5 * power, "py": .004 * np.cos(2 * a), "rz": 4 * np.sin(a), "head.z": bob, "legL": 30 * power * -tri * -1, "legR": 30 * power * -tri, "upL": .016 * max(0, np.sin(a)), "upR": .016 * max(0, -np.sin(a)), "toeL": 26 * max(0, np.sin(a)), "toeR": 26 * max(0, -np.sin(a)), "tail.rx": 3 * np.sin(2 * a)}
        def fly(p):
            a = 2 * np.pi * p
            return {"rx": -12, "py": .09 + .012 * np.cos(a), "flap": 52 * np.sin(a) + 8, "tip": 34 * np.sin(a - .9), "sweep": -8 + 10 * np.cos(a), "legL": 70, "legR": 70, "neck.rx": 10, "tail.rx": 6}
        def glide(p):
            a = 2 * np.pi * p
            return {"rx": -4, "py": .09, "flap": 14 + 3 * np.sin(a), "tip": -8 + 3 * np.sin(a - .8), "sweep": -4, "legL": 72, "legR": 72}
        out = dict(idle=(s.bake(idle, 2.0, 24), 24, True, 0), wait=(s.bake(peck, 1.6, 24), 24, True, 0))
        out["talk"] = out["wait"]
        leg = s.J["legL"][1]
        out["walk"] = (s.bake(walk, .5, FPS), FPS, True, 4 * leg * np.sin(np.radians(30)))
        out["run"] = (s.bake(lambda p: walk(p, 1.35), .25, FPS), FPS, True, 4 * leg * np.sin(np.radians(40.5)))
        out["startle"] = (s.bake(fly, .1875, FPS), FPS, True, 0)
        out["leap"] = out["startle"]
        out["angry"] = (s.bake(glide, 1.0, 24), 24, True, 0)
        out["scold"] = out["angry"]
        return out
