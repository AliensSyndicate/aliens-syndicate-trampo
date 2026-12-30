"""Puts the Mixamo movements (read by capture.py) on a member of the cast.

People with a cane, a broom or a wheelchair keep the movements of motion.py, and so do
startle and leap, whose timing is part of the dodge. Animals never use this."""
import os, pickle
import numpy as np

TABLE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mixamo", "mocap.pickle")
SIDES = (("L", 1), ("R", -1))
CHAIN = ("spine", "chest", "head", "armL", "foreL", "handL", "armR", "foreR", "handR",
         "thighL", "shinL", "footL", "thighR", "shinR", "footR")
# Bone -> the joint it points to, to line up our rest pose with the T pose of Mixamo.
AIM = {f"{a}{n}": f"{b}{n}" for n in "LR" for a, b in (("arm", "fore"), ("fore", "hand"), ("thigh", "shin"), ("shin", "foot"))}
# Name in the game -> Mixamo file.
LOOPS = dict(idle=("breathing-idle", 6.0), wait=("looking-around", 6.0), talk=("talking", 6.0),
             cheer=("cheering", 4.0), clap=("clapping", 3.0), dance=("hip-hop-dancing", 6.0),
             argue=("standing-arguing", 6.0), fight=("boxing", 4.0), wave=("waving", 3.0), phone=("texting-while-standing", 5.0))
# Cycles that follow the distance covered.
GAITS = dict(walk="walking", run="running", text="texting-and-walking", carry="holding-walk")
# Movements that happen once. They last what the old ones did, because the game counts
# on it; this is how much faster than life their most lively stretch is played.
ONCE = dict(angry=("angry-gesture", 1.3), scold=("angry-point", 1.3), give=("receive", 1.6), hand=("taking-item", 1.6),
            board=("entering-car", None), hop=("joyful-jump", None), trip=("stumbling", None), tumble=("sprinting-forward-roll", None))
# Stances too wide for these trousers: the legs come from another movement.
LEGS = dict(fight="breathing-idle")
LEG_BONES = ("hips", "thighL", "shinL", "footL", "thighR", "shinR", "footR")
OLD = dict(walk="old-man-walk", idle="old-man-idle")
# The rest of the library, as other ways of doing the same things. Each one is baked
# for one or two people, which keeps the table of bones small; the game takes turns.
VARIANTS = dict(
    idle="idle happy-idle neutral-idle sad-idle standing-idle standing-w-briefcase-idle arm-stretching neck-stretching picking-at-shirt praying disappointed defeat crying",
    wait="look-around look-over-shoulder nervously-look-around counting button-pushing rummaging carrying box-idle",
    talk="talking-at-watercooler telling-a-secret pointing pointing-forward pointing-gesture waving standing-greeting beckoning quick-informal-bow salute shaking-hands-1 shaking-hands-2 surprised",
    phone="talking-on-phone talking-on-a-cell-phone talking-phone-pacing texting",
    cheer="standing-cheering excited happy rallying fist-pump standing-fist-pump standing-thumbs-up jumping-jacks",
    clap="standing-clap",
    dance="samba-dancing dancing silly-dancing gangnam-style twist-dance dancing-running-man capoeira",
    argue="standing-yell angry taunt reacting terrified scared",
    fight="bouncing-fight-idle fight-idle punching punch-combo combo-punch jab-cross body-jab-cross hook-punch lead-jab kicking mma-kick roundhouse-kick kick-soccerball soccer-penalty-kick",
    walk="strut-walking",
    run="fast-run medium-run standard-run running-tired goofy-running",
    carry="jogging-with-box",
    give="putting-down tender-placement lifting lifting-object throw-object",
    hand="pick-up-item picking-up picking-up-object gathering-objects opening-a-lid closing-a-lid",
    hop="jump jumping jumping-up jumping-down jump-over forward-jump running-jump hard-landing running-slide",
    trip="tripping jogging-stumble slipping stumble-backwards falling-from-losing-balance",
    tumble="running-dive-roll dive-roll stand-to-roll quick-roll-to-run falling-to-roll",
    leap="dodging dodging-back dodging-right standing-dodge-left standing-dodge-right standing-dodge-backward jump-away",
    board="exiting-car")
# Clips whose own legs are too wide for the trousers. Kicks keep theirs.
OWN_LEGS = ("kicking", "mma-kick", "roundhouse-kick", "kick-soccerball", "soccer-penalty-kick")
EVERYBODY = "tourist cook clerk director skater student boy girl police fan fanwoman uncle courier runner musician".split()
ONLY = dict(cheer=["fan", "fanwoman"], clap=["fan", "fanwoman"], hop=["boy", "girl"], tumble="skater student boy fan courier musician".split())
CALM_ONES = ("idle", "wait", "talk", "phone")
# Lowest points of a body that is not standing: bone, place on it, radius.
ROUND = [("head", (0, .13, .02), .17), ("chest", (0, .18, -.02), .19), ("hips", (0, .02, -.02), .17), ("foreL", (0, 0, 0), .05),
         ("foreR", (0, 0, 0), .05), ("handL", (0, 0, 0), .03), ("handR", (0, 0, 0), .03), ("shinL", (0, 0, 0), .07), ("shinR", (0, 0, 0), .07)]
_table = None

def table():
    global _table
    if _table is None:
        with open(TABLE, "rb") as f:
            _table = pickle.load(f)
    return _table

def unit(v):
    return v / max(np.linalg.norm(v), 1e-9)

def align(a, b):
    """Shortest turn that takes direction a to direction b."""
    a, b = unit(a), unit(b)
    v, c = np.cross(a, b), a @ b
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / max(1 + c, 1e-6)

def blend(a, b, t):
    u, _, v = np.linalg.svd(a * (1 - t) + b * t)
    return u @ v

def sample(clip, seconds):
    """Turns and hips at those moments of a clip."""
    turns, hips = clip["turns"].astype(np.float64), clip["hips"].astype(np.float64)
    at = np.clip(np.asarray(seconds) * clip["rate"], 0, len(turns) - 1)
    lo = np.floor(at).astype(int)
    hi = np.minimum(lo + 1, len(turns) - 1)
    f = at - lo
    out = [[blend(turns[i, b], turns[j, b], t) for b in range(turns.shape[1])] for i, j, t in zip(lo, hi, f)]
    return out, hips[lo] * (1 - f[:, None]) + hips[hi] * f[:, None]

def liveliest(clip, length):
    """Where the stretch of that length with the most movement begins."""
    turns = clip["turns"].astype(np.float64)
    step = np.abs(np.diff(turns, axis=0)).sum((1, 2, 3))
    n = int(length * clip["rate"])
    if n >= len(step):
        return 0.0
    total = np.convolve(step, np.ones(n), "valid")
    return float(total.argmax()) / clip["rate"]

def pose(who, clip, turns, hips):
    """One frame of the capture on our bones: (R, P) like Person.solve."""
    J, names, rest = who.J, table()["bones"], clip["rest"]
    D = dict(zip(names, turns))
    R, P = {}, {}
    ratio = J["hips"][1] / rest["hips"][1]
    R["hips"] = D["hips"]
    P["hips"] = np.array([J["hips"][0] + hips[0] * ratio, hips[1] * ratio, J["hips"][2] + hips[2] * ratio])
    for b in CHAIN:
        p = who.parent[b]
        fix = np.eye(3)
        if b in AIM:
            fix = align(J[AIM[b]] - J[b], rest[AIM[b]] - rest[b])
        elif b.startswith("hand"):
            n = b[-1]
            fix = align(J[b] - J["fore" + n], rest[b] - rest["fore" + n])
        R[b] = D[b] @ fix
        if b.startswith("arm") and who.width:
            # Wide bodies hold the arms a little further out, so the hands stay outside.
            R[b] = align(np.array([0, -1.0, 0]), np.array([(1 if b[-1] == "L" else -1) * np.sin(np.radians(who.width)), -np.cos(np.radians(who.width)), 0])) @ R[b]
        P[b] = P[p] + R[p] @ (J[b] - J[p])
    p = who.parent["prop"]
    P["prop"] = P[p] + R[p] @ (J["prop"] - J[p])
    yaw = np.arctan2(R["chest"][0, 2], R["chest"][2, 2])
    R["prop"] = np.array([[np.cos(yaw), 0, np.sin(yaw)], [0, 1.0, 0], [-np.sin(yaw), 0, np.cos(yaw)]])
    for b in ("wheelL", "wheelR"):
        # Phone and parcel, hidden until with_phone or with_parcel places them.
        R[b], P[b] = np.zeros((3, 3)), P["hand" + ("R" if b == "wheelL" else "L")].copy()
    return R, P

def ground(who, frames, stuck):
    """Keeps the soles on the floor. stuck: the lowest sole always touches it."""
    sole = who.sole
    if sole is None:
        sole = np.array([[0, -who.J["footL"][1], .135], [0, -who.J["footL"][1], -.055]])
    low = []
    for R, P in frames:
        y = min((P["foot" + n] + sole @ R["foot" + n].T)[:, 1].min() for n, _ in SIDES)
        if not stuck:
            y = min(y, min((P[b] + R[b] @ (np.array(at) * who.k))[1] - r * who.k for b, at, r in ROUND))
        low.append(y)
    up = -np.array(low)
    if not stuck:
        up = np.maximum(up, 0)
    for (R, P), d in zip(frames, up):
        for b in P:
            P[b] = P[b] + np.array([0, d, 0])
    return frames

def bake(who, clip, seconds, travels=False, legs=None):
    turns, hips = sample(clip, seconds)
    if legs:
        under, hips = sample(legs, seconds)
        names = table()["bones"]
        for row, low in zip(turns, under):
            for b in LEG_BONES:
                row[names.index(b)] = low[names.index(b)]
    # The game moves people, so the movement itself stays in its place.
    way = hips[:, [0, 2]].copy()
    if travels:
        along = np.linspace(0, 1, len(hips))
        line = way[0] + (way[-1] - way[0]) * along[:, None]
        way = way - line
        way -= way.mean(0)
    else:
        way[:] = 0
    hips = hips.copy()
    hips[:, 0], hips[:, 2] = way[:, 0], way[:, 1]
    return [pose(who, clip, t, h) for t, h in zip(turns, hips)]

def close(frames, count):
    """Joins the end of a loop to its beginning."""
    body, tail = frames[:-count], frames[-count:]
    for i, (R, P) in enumerate(tail):
        t = 1 - (i + 1) / (count + 1)
        # The first frames come in from the movement that was still going on at the end.
        r0, p0 = body[i]
        for b in r0:
            if b not in ("wheelL", "wheelR"):
                r0[b] = blend(r0[b], R[b], t)
            p0[b] = p0[b] * (1 - t) + P[b] * t
    return body

# --- into and out of a car, onto and off a bench -----------------------------
# The game counts on these: see ENTER, LEAVE, ABEAM and AHEAD in world/crowd/crowd.gd.
ENTER, LEAVE = 1.5, 1.6
ABEAM = 1.0     # metres from the seat to where one stands beside the car
AHEAD = .44     # metres from the seat to where one stands in front of a bench
CAR_HIPS, BENCH_HIPS = .62, .61
SIT = ["sitting", "sitting-talking", "sitting-laughing", "sitting-clap", "sitting-disbelief", "sitting-angry",
       "sitting-disapproval", "sitting-thumbs-up", "sitting-fist-pump", "sitting-victory", "sitting-yell"]

def turned(degrees):
    a = np.radians(degrees)
    return np.array([[np.cos(a), 0, np.sin(a)], [0, 1.0, 0], [-np.sin(a), 0, np.cos(a)]])

def heading(R):
    return np.degrees(np.arctan2(R["hips"][0, 2], R["hips"][2, 2]))

def shifted(frames, moves, turns):
    """Moves each frame over the floor, after turning it around its own hips."""
    out = []
    for (R, P), move, angle in zip(frames, moves, turns):
        T, hub = turned(angle), np.array([P["hips"][0], 0, P["hips"][2]])
        at = hub + np.array([move[0], 0, move[1]])
        out.append(({b: T @ R[b] for b in R}, {b: T @ (P[b] - hub) + at for b in P}))
    return out

def mirrored(who, frames):
    """The same movement to the other side."""
    M = np.diag([-1.0, 1, 1])
    other = lambda b: b if b.startswith("wheel") or b[-1] not in "LR" else b[:-1] + ("R" if b[-1] == "L" else "L")
    out = []
    for R, P in frames:
        r = {other(b): M @ R[b] @ M for b in R}
        p = {other(b): M @ P[b] for b in P}
        parent = who.parent["prop"]
        p["prop"] = p[parent] + r[parent] @ (who.J["prop"] - who.J[parent])
        out.append((r, p))
    return out

def keep_feet(who, R, P, feet):
    """After the hips have moved: the ankles go back to where they were."""
    from motion import two_bones, frame
    J = who.J
    for n, m in SIDES:
        thigh, shin, foot = "thigh" + n, "shin" + n, "foot" + n
        a, b = np.linalg.norm(J[shin] - J[thigh]), np.linalg.norm(J[foot] - J[shin])
        pole = R["hips"] @ np.array([m * .10, 0.0, 1.0])
        mid, end, _ = two_bones(P[thigh], feet[n], a, b, pole)
        rest = np.cross(J[foot] - J[thigh], np.array([0, 0, 1.0]))
        plane = np.cross(end - P[thigh], pole)
        R[thigh] = frame(mid - P[thigh], plane) @ frame(J[shin] - J[thigh], rest).T
        R[shin] = frame(end - mid, plane) @ frame(J[foot] - J[shin], rest).T
        P[shin], P[foot] = mid, end

def on_seat(who, frames, height, amounts, floor=True):
    """Raises or lowers the body to the seat, by how much it is already sitting."""
    low = min(frames, key=lambda f: f[1]["hips"][1])[1]["hips"][1]
    for (R, P), w in zip(frames, amounts):
        rise = np.array([0, (height * who.k - low) * w, 0])
        feet = {n: P["foot" + n].copy() for n, _ in SIDES}
        for b in P:
            P[b] = P[b] + rise
        if floor:
            keep_feet(who, R, P, feet)
    return frames

def stretch(who, file, first, last, seconds, fps=30):
    """A piece of a clip with its way over the floor: frames and, for each, where it is."""
    clip = table()["clips"][file]
    at = np.linspace(first, last, max(8, int(seconds * fps)))
    turns, hips = sample(clip, at)
    ratio = who.J["hips"][1] / clip["rest"]["hips"][1]
    frames = [pose(who, clip, t, np.array([0.0, h[1], 0.0])) for t, h in zip(turns, hips)]
    ground(who, frames, True)
    return frames, hips[:, [0, 2]].astype(np.float64) * ratio

def cars(who, out):
    have = table()["clips"]
    for side in ("l", "r"):
        # Getting in: from beside the door, turning, to sitting and facing ahead.
        frames, way = stretch(who, "entering-car", 1.4, 3.6, ENTER)
        frames = shifted(frames, [(0, 0)] * len(frames), [0] * len(frames))
        spin = -heading(frames[-1][0])
        T = turned(spin)[np.ix_([0, 2], [0, 2])]
        way = (way - way[-1]) @ T.T
        u = np.linspace(0, 1, len(way))[:, None]
        # Ends on the seat and starts exactly ABEAM to the side, whatever the capture did.
        way = way + (np.array([ABEAM, 0.0]) - way[0]) * (1 - u)
        frames = shifted(frames, way, [spin] * len(frames))
        sat = [float(np.clip((t - .45) / .45, 0, 1)) for t in np.linspace(0, 1, len(frames))]
        frames = on_seat(who, frames, CAR_HIPS, sat, False)
        out["enter_" + side] = (frames if side == "l" else mirrored(who, frames), 30, False, 0)
        # Getting out: from the seat to standing ABEAM, facing away from the car.
        frames, way = stretch(who, "exiting-car", .6, 3.3, LEAVE)
        start = -heading(frames[0][0])
        T = turned(start)[np.ix_([0, 2], [0, 2])]
        way = (way - way[0]) @ T.T
        u = np.linspace(0, 1, len(way))[:, None]
        way = way + (np.array([ABEAM, 0.0]) - way[-1]) * u
        end = (90 - heading(frames[-1][0]) - start + 180) % 360 - 180
        turns = start + end * u[:, 0] ** 2
        frames = shifted(frames, way, turns)
        sat = [float(np.clip(1 - t / .55, 0, 1)) for t in u[:, 0]]
        frames = on_seat(who, frames, CAR_HIPS, sat, False)
        out["exit_" + side] = (frames if side == "l" else mirrored(who, frames), 30, False, 0)

def benches(who, out):
    have = table()["clips"]
    def rest(file):
        clip = have[file]
        fps = 12
        length = min(4.0, (len(clip["turns"]) - 1) / clip["rate"])
        frames = ground(who, close(bake(who, clip, np.arange(int(length * fps)) / fps), 4), True)
        return (on_seat(who, frames, BENCH_HIPS, [1] * len(frames)), fps, True, 0)
    out["sit"] = rest("sitting-idle")
    n = 0
    for i, file in enumerate(SIT):
        hosts = (EVERYBODY[i % len(EVERYBODY)], EVERYBODY[(i + 5) % len(EVERYBODY)], EVERYBODY[(i + 10) % len(EVERYBODY)])
        if who.name in hosts:
            out[f"sit~{n}"] = rest(file)
            n += 1
    for name, file, first, last in (("sitdown", "stand-to-sit", .2, 1.9), ("standup", "sit-to-stand", .6, 2.0)):
        frames, way = stretch(who, file, first, last, 1.4, 24)
        u = np.linspace(0, 1, len(way))[:, None]
        a, b = (AHEAD, 0.0) if name == "sitdown" else (0.0, AHEAD)
        way = way - way[0]
        way = way + np.array([0, a]) + (np.array([0, b - a]) - way[-1]) * u
        way[:, 0] = 0
        frames = shifted(frames, way, [0] * len(frames))
        tall = max(f[1]["hips"][1] for f in frames)
        low = min(f[1]["hips"][1] for f in frames)
        sat = [float(np.clip((tall - f[1]["hips"][1]) / max(tall - low, .01), 0, 1)) for f in frames]
        out[name] = (on_seat(who, frames, BENCH_HIPS, sat), 24, False, 0)

def apply(who, out):
    """Replaces and adds clips in the dictionary of motion.Person.clips()."""
    if who.seated or who.cane or who.broom or not os.path.exists(TABLE):
        return out
    old = who.stoop > 10
    have = table()["clips"]
    for name, (file, longest) in LOOPS.items():
        if name == "phone" and name not in out:
            continue
        if old and name in ("cheer", "dance", "fight"):
            continue
        clip = have[OLD.get(name, file) if old else file]
        fps = 20
        length = min(longest, (len(clip["turns"]) - 1) / clip["rate"])
        fade = int(.4 * fps)
        seconds = np.arange(int(length * fps)) / fps
        frames = ground(who, close(bake(who, clip, seconds, legs=have[LEGS[name]] if name in LEGS else None), fade), True)
        if name == "phone":
            who.with_phone(frames)
        out[name] = (frames, fps, True, 0)
    for name, file in GAITS.items():
        if name not in out:
            continue
        clip = have[OLD.get(name, file) if old else file]
        length = (len(clip["turns"]) - 1) / clip["rate"]
        fps = 30
        seconds = np.linspace(0, length, max(12, int(length * fps)) + 1)
        frames = bake(who, clip, seconds, True)[:-1]
        ratio = who.J["hips"][1] / clip["rest"]["hips"][1]
        travel = float(clip["hips"][-1, 2] - clip["hips"][0, 2]) * ratio
        ground(who, frames, name != "run")
        if name == "text":
            who.with_phone(frames)
        if name == "carry":
            who.with_parcel(frames, both=True)
        out[name] = (frames, out[name][1], True, travel)
    for name, (file, speed) in ONCE.items():
        if name not in out:
            continue
        was, fps = out[name][0], out[name][1]
        clip = have[file]
        whole = (len(clip["turns"]) - 1) / clip["rate"]
        count = len(was)
        if speed is None:
            # The whole story in the time there is: cut the waiting at both ends.
            start, length = 0.0, whole
            if name == "board":
                start, length = liveliest(clip, min(whole, 3.0)), min(whole, 3.0)
        else:
            length = min(whole, count / fps * speed)
            start = liveliest(clip, length)
        frames = ground(who, bake(who, clip, start + np.linspace(0, length, count)), name not in ("hop", "tumble"))
        if name == "trip":
            ground(who, frames, False)
        if name == "give":
            who.with_parcel(frames, lambda u: 1 - float(np.clip((u - .55) / .15, 0, 1)), True)
        out[name] = (frames, fps, False, 0)
    cars(who, out)
    benches(who, out)
    return variants(who, out)

def looped(who, name, file):
    have = table()["clips"]
    clip = have[file]
    fps = 12
    length = min(3.0, (len(clip["turns"]) - 1) / clip["rate"])
    legs = have["breathing-idle"] if name == "fight" and file not in OWN_LEGS else None
    frames = ground(who, close(bake(who, clip, np.arange(max(8, int(length * fps))) / fps, legs=legs), 4), True)
    if name == "phone":
        who.with_phone(frames)
    if file in ("carrying", "box-idle"):
        who.with_parcel(frames, both=True)
    return (frames, fps, True, 0)

def gait(who, name, file, fps):
    clip = table()["clips"][file]
    length = (len(clip["turns"]) - 1) / clip["rate"]
    ratio = who.J["hips"][1] / clip["rest"]["hips"][1]
    travel = float(clip["hips"][-1, 2] - clip["hips"][0, 2]) * ratio
    if travel < .4:
        return None
    frames = bake(who, clip, np.linspace(0, length, max(12, int(length * 24)) + 1), True)[:-1]
    ground(who, frames, name != "run")
    if name == "carry":
        who.with_parcel(frames, both=True)
    return (frames, fps, True, travel)

def once(who, name, file, was, fps):
    """As long as the movement it takes turns with."""
    clip = table()["clips"][file]
    whole = (len(clip["turns"]) - 1) / clip["rate"]
    count = len(was)
    length = min(whole, max(count / fps * 1.5, 1.2))
    seconds = liveliest(clip, length) + np.linspace(0, length, count)
    frames = ground(who, bake(who, clip, seconds), name not in ("hop", "tumble", "leap"))
    if name == "trip":
        # Some stumbles go nearly to the ground: nothing of the body may go into it.
        ground(who, frames, False)
    if file == "exiting-car":
        # Boarding played backwards is getting out, so this one is stored backwards too.
        frames = frames[::-1]
    if name == "give":
        who.with_parcel(frames, lambda u: 1 - float(np.clip((u - .55) / .15, 0, 1)), True)
    return (frames, fps, False, 0)

def variants(who, out):
    for name, files in VARIANTS.items():
        if name not in out:
            continue
        hosts = ONLY.get(name, EVERYBODY + (["grandma"] if name in CALM_ONES else []))
        n = 0
        for i, file in enumerate(files.split()):
            if who.name not in (hosts[i % len(hosts)], hosts[(i + len(hosts) // 2) % len(hosts)]):
                continue
            was, fps, loop, travel = out[name]
            if name in ("walk", "run", "carry"):
                made = gait(who, name, file, fps)
            elif loop:
                made = looped(who, name, file)
            else:
                made = once(who, name, file, was, fps)
            if made:
                out[f"{name}~{n}"] = made
                n += 1
    return out
