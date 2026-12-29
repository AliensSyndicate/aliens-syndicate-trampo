"""A phone and a shopping bag, on the two bones that only wheelchairs use otherwise.
Movements that do not need them shrink them to nothing inside the hand: see
with_phone() and with_parcel() in motion.py."""
import numpy as np
from sculpt import raster

SKIN, TOP = 0, 2

def box(low, high):
    low, high = np.array(low, float), np.array(high, float)
    p, n, t = [], [], []
    for axis in range(3):
        for side in (0, 1):
            normal = np.zeros(3); normal[axis] = 1 if side else -1
            u, v = np.zeros(3), np.zeros(3)
            u[(axis + 1) % 3], v[(axis + 2) % 3] = 1, 1
            at = len(p)
            for a, b in ((0, 0), (1, 0), (1, 1), (0, 1)):
                q = low.copy()
                q[axis] = (low, high)[side][axis]
                q += (high - low) * (u * a + v * b)
                p.append(q); n.append(normal)
            # The game wants clockwise faces.
            t += [[at, at + 2, at + 1], [at, at + 3, at + 2]] if side else [[at, at + 1, at + 2], [at, at + 2, at + 3]]
    return p, n, t

def blank(page, used, dabs):
    """Small spots of plain paint in the emptiest places of the page. Returns their middles."""
    size, out = page.shape[0], []
    margin = 13
    count = np.pad(np.cumsum(np.cumsum(used, 0), 1), ((1, 0), (1, 0)))
    half = 4 + margin
    ys, xs = np.mgrid[half:size - half:4, half:size - half:4]
    full = count[ys + half, xs + half] - count[ys - half, xs + half] - count[ys + half, xs - half] + count[ys - half, xs - half]
    spots = [(int(y), int(x)) for y, x in zip(ys[full == 0], xs[full == 0])]
    for dab in dabs:
        y, x = next(s for s in spots if all(max(abs(s[0] - o[0]), abs(s[1] - o[1])) > 26 for o in out))
        page[y - 4:y + 4, x - 4:x + 4] = dab
        out.append((y, x))
    return [np.array([(x + .0) / size, (y + .0) / size]) for y, x in out]

def add(levels, page, bones, k):
    fine = levels[0]
    size = page.shape[0]
    used = raster(fine["t"], fine["uv"][fine["t"]], size)[0] >= 0
    # Light, second colour, accent, warmth.
    dark, screen, cloth, strap = blank(page, used, [(.05, 0, 0, 0), (.52, 0, 1, 0), (.5, 1, 0, 0), (.33, 1, 0, 0)])
    w, h, d = .036, .074, .005
    phone = [(box((-w, -h, -d), (w, h, d)), dark, SKIN, "wheelL"), (box((-w * .9, -h * .92, d), (w * .9, h * .92, d + .0006)), screen, SKIN, "wheelL")]
    bag = [(box((-.13 * k, -.40 * k, -.055 * k), (.13 * k, -.11 * k, .055 * k)), cloth, TOP, "wheelR")]
    loops = [(box((x * k - .006, -.115 * k, z * k - .003), (x * k + .006, .0, z * k + .003)), strap, TOP, "wheelR") for x in (-.05, .05) for z in (-.03, .03)]
    # The handles meet in the hand.
    loops = [(([q * (np.array([.2, 1, .2]) if q[1] > -.05 else 1) for q in p], n, t), *rest) for (p, n, t), *rest in loops]
    for i, level in enumerate(levels):
        for (p, n, t), uv, region, bone in (phone + bag + loops if i == 0 else phone[:1] + bag + loops[:2] if i == 1 else bag):
            at = len(level["p"])
            many = len(p)
            index = bones.index(bone)
            level["p"] = np.concatenate([level["p"], np.array(p, dtype=np.float32)])
            level["n"] = np.concatenate([level["n"], np.array(n, dtype=np.float32)])
            level["uv"] = np.concatenate([level["uv"], np.tile(uv, (many, 1)).astype(level["uv"].dtype)])
            level["ids"] = np.concatenate([level["ids"], np.full((many, 2), index, dtype=level["ids"].dtype)])
            level["w"] = np.concatenate([level["w"], np.ones(many, dtype=level["w"].dtype)])
            level["region"] = np.concatenate([level["region"], np.full(many, region, dtype=level["region"].dtype)])
            level["t"] = np.concatenate([level["t"], np.array(t, dtype=level["t"].dtype) + at])
