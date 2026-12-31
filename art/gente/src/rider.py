"""The movements of whoever rides a motorbike: the seat of each model and the fall from
it (Mixamo, see capture.py). It adds nothing to cast.res; the people are the same.
  <blender python> -I art/gente/src/rider.py build/vroid/elenco build/rider
  tools/godot --headless -s art/gente/src/rider_importer.gd -- build/rider"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import act, mocap

# Grown-ups only: no children, no animals, and nobody who needs a cane, a broom or a chair.
WHO = "tourist cook clerk director skater student police fan fanwoman uncle courier runner musician".split()
ROWS, STEP = 2048, 57
# Where the hips, a hand and an ankle go on each model, as (x, height, forward) of the
# rider, taken from tools/vehicles/motos.py.
SEATS = {"moto_scooter": dict(hips=(0, .94, -.24), hand=(.29, 1.06, .37), foot=(.155, .46, .22), lean=14),
         "moto_street": dict(hips=(0, .97, -.22), hand=(.295, 1.085, .325), foot=(.21, .43, .02), lean=24)}
# Name -> Mixamo file, the part of it in seconds and how long it lasts in the game.
FALLS = dict(roll=("dive-roll", .75, 1.95, .8), down=("fall-over", .15, 2.0, 1.3), up=("getting-up", .3, 7.4, 2.8))
FPS = 30

def ride(who, seat):
    """Sitting astride, leaning as far as the handlebar asks for."""
    J = who.J
    hips = np.array(seat["hips"], dtype=np.float64)
    for lean in range(seat["lean"], 62, 2):
        c = {"hips.px": 0, "hips.py": (hips[1] - J["hips"][1]) / who.k, "hips.pz": (hips[2] - J["hips"][2]) / who.k,
             "hips.rx": lean * .35, "spine.rx": lean * .35 - who.base.get("spine.rx", 0),
             "chest.rx": lean * .3 - who.base.get("chest.rx", 0), "head.rx": -lean * .8 - who.base.get("head.rx", 0)}
        reach = {n: np.array(seat["hand"]) * [m, 1, 1] for n, m in mocap.SIDES}
        before = len(who.misses)
        R, P = who.solve(c, reach=reach)
        # The arms are the first thing solve() reaches for on each side.
        short = max(np.linalg.norm(P["hand" + n] - reach[n]) for n, _ in mocap.SIDES)
        del who.misses[before:]
        if short < .02:
            break
    feet = {n: np.array(seat["foot"]) * [m, 1, 1] for n, m in mocap.SIDES}
    mocap.keep_feet(who, R, P, feet)
    for n, _ in mocap.SIDES:
        R["foot" + n] = np.eye(3)
    return (R, P), lean, short

def main():
    src, out = sys.argv[1:3]
    os.makedirs(out, exist_ok=True)
    have = mocap.table()["clips"]
    blocks, info, first = [], [], 0
    for name in WHO:
        d = act.load(src, name)
        joints = {k: np.asarray(v, dtype=np.float64) for k, v in d["joints"].items()}
        who = act.performer(name, d)
        rows, clips = [], {}

        def add(clip, frames, fps):
            clips[clip] = [first + len(rows), len(frames), fps]
            rows.extend(act.matrices(p, joints, d["bones"]) for p in frames)

        for model, seat in SEATS.items():
            pose, lean, short = ride(who, seat)
            add(model, [pose], 1)
            print("%-9s %-13s lean %2d short %.1f cm" % (name, model, lean, short * 100))
        for clip, (file, start, end, lasts) in FALLS.items():
            seconds = np.linspace(start, end, int(lasts * FPS))
            frames = mocap.ground(who, mocap.bake(who, have[file], seconds), False)
            add(clip, frames, FPS)
        wide = np.zeros((len(rows), STEP, 4), dtype=np.float16)
        flat = np.array(rows, dtype=np.float16).reshape(len(rows), -1, 4)
        wide[:, :flat.shape[1]] = flat
        blocks.append(wide)
        # The number of corners says whether the model here is the one in cast.res.
        info.append(dict(name=name, corners=len(d["levels"][0]["p"]), clips=clips))
        first += len(rows)
    every = np.concatenate(blocks)
    columns = -(-len(every) // ROWS)
    sheet = np.zeros((ROWS, columns * STEP, 4), dtype=np.float16)
    for c in range(columns):
        part = every[c * ROWS:(c + 1) * ROWS]
        sheet[:len(part), c * STEP:(c + 1) * STEP] = part
    open(f"{out}/rider.bin", "wb").write(sheet.tobytes())
    json.dump(dict(width=columns * STEP, height=ROWS, riders=info), open(f"{out}/rider.json", "w"))
    print("frames", len(every))

main()
