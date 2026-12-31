# The flatbed tow truck, after the reference sheet of the Accelo 815, with its bed
# always lowered: the tail rests on the road and the bed is a ramp up to the cab.
#   Blender -b -P tools/vehicles/tow.py
# The bed, with its guard, winch and beacons, is the node "bed", turning on its hinge.
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *  # noqa: E402,F403

HEIGHT = 2.75
FRAME = (34, 37, 44)
STEEL = (120, 126, 136)
PLATE = (62, 67, 76)


def Z(px):
    return (px - 517) / 120.0


def Y(py):
    return (338 - py) / 120.0


NOSE, END = Z(30), Z(1005)
CAB_BACK = Z(250)
AXLE_F, AXLE_R = Z(211), Z(583)
R = 0.40
# The ramp: from the tip on the road up to the guard behind the cab.
TIP_Z, TIP_Y = END, 0.015
HEAD_Z, HEAD_Y = -1.72, 1.68
SLOPE = math.atan2(HEAD_Y - TIP_Y, TIP_Z - HEAD_Z)
BED = math.hypot(HEAD_Y - TIP_Y, TIP_Z - HEAD_Z)
BED_HALF = 1.17
HINGE_D = (TIP_Z - 0.9) / math.cos(SLOPE)


def deck(x, h, d):
    """`d` along the bed from the tip, `h` above its surface."""
    return Vector((x, TIP_Y + d * math.sin(SLOPE) + h * math.cos(SLOPE),
                   TIP_Z - d * math.cos(SLOPE) + h * math.sin(SLOPE)))


def slab(m, x0, x1, h0, h1, d0, d1, colour, role=FIXED):
    v = [deck(x, h, d) for x in (x0, x1) for h in (h0, h1) for d in (d0, d1)]
    centre = sum(v, Vector()) / 8
    for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        pts = [v[i] for i in q]
        m.face(pts, colour, role, sum(pts, Vector()) / 4 - centre)


CAB = Hull(
    NOSE, CAB_BACK,
    top=[(NOSE, 1.45), (NOSE + 0.08, 1.60), (Z(72), 2.20), (Z(105), 2.40), (Z(160), 2.47), (CAB_BACK, 2.47)],
    bottom=[(NOSE, 0.45), (NOSE + 0.1, 0.36), (CAB_BACK, 0.42)],
    wide=[(NOSE, 0.95), (NOSE + 0.08, 1.04), (NOSE + 0.3, 1.075), (CAB_BACK - 0.1, 1.075), (CAB_BACK, 1.04)],
    belt=[(NOSE, 1.30), (Z(70), 1.58), (CAB_BACK, 1.60)],
    roof_wide=[(NOSE, 0.88), (CAB_BACK, 0.96)],
    arches=[(AXLE_F, R + 0.02, 0.49)], tumble=0.04, soft=0.11, shoulder=1.1, step=0.18)


def paint(z, y, n):
    if n.y < -0.55:
        return DARK, TRIM
    return WHITE, PAINT


def cab(level):
    m = CAB.mesh(level, paint)
    skin = Skin(m)
    step = (0.12, 0.3, 0.9)[level]

    def draw(view, pts, colour, role=FIXED, lift=0.008):
        skin.draw(m, view, pts, colour, role, lift, step)

    glass = (44, 62, 78)
    for side in ("left", "right"):
        window = [(Z(98), Y(142)), (Z(122), Y(68)), (Z(208), Y(60)), (Z(208), Y(138))]
        draw(side, window, glass, GLASS, 0.022)
        draw(side, rounded(Z(40), Y(233), Z(84), Y(220), 0.03, 2), AMBER, BLINK, 0.016)
        draw(side, rounded(Z(195), Y(200), Z(218), Y(174), 0.03, 2), DARK, TRIM, 0.016)
        draw(side, rounded(Z(203), Y(220), Z(222), Y(212), 0.02, 2), AMBER, BLINK, 0.016)
        draw(side, rounded(Z(36), Y(295), Z(56), Y(268), 0.04, 2), LAMP, HEAD, 0.014)
        if level == 2:
            continue
        skin.line(m, side, window + [window[0]], 0.035, BLACK, TRIM, 0.015, step)
        skin.line(m, side, [(Z(92), Y(150)), (Z(88), Y(225)), (Z(92), Y(268))], 0.012, (90, 96, 106), FIXED, 0.012,
                  step)
        skin.line(m, side, [(Z(225), Y(52)), (Z(225), Y(215))], 0.012, (90, 96, 106), FIXED, 0.012, step)
        skin.line(m, side, [(Z(90), Y(200)), (Z(180), Y(168)), (Z(244), Y(112))], 0.012, (160, 166, 176), FIXED,
                  0.012, step)
        skin.text(m, side, "815", Z(106), Y(222), 0.12, (22, 24, 30), bold=0.05, shear=0.3, lift=0.016)
    draw("front", [(-0.92, 1.62), (-0.90, 2.05), (-0.80, 2.28), (0.80, 2.28), (0.90, 2.05), (0.92, 1.62)], glass,
         GLASS, 0.026)
    draw("front", [(-0.62, 1.12), (-0.56, 1.40), (0.56, 1.40), (0.62, 1.12), (0.45, 1.02), (-0.45, 1.02)], BLACK, TRIM,
         0.014)
    draw("front", rounded(-0.55, 0.55, 0.55, 0.70, 0.04, 2), BLACK, TRIM, 0.012)
    draw("front", rounded(-0.55, 0.40, 0.55, 0.50, 0.03, 2), BLACK, TRIM, 0.012)
    for side in (-1, 1):
        draw("front", rounded(side * 0.80 - 0.21, 1.04, side * 0.80 + 0.21, 1.27, 0.09, 3), DARK, TRIM, 0.014)
        for dx in (-0.09, 0.09):
            draw("front", disc(side * 0.80 + dx, 1.155, 0.078, 12), LAMP, HEAD, 0.022)
        draw("front", rounded(side * 0.82 - 0.19, 0.91, side * 0.82 + 0.19, 0.985, 0.02, 2), AMBER, BLINK, 0.018)
        draw("front", disc(side * 0.72, 0.60, 0.06, 10), LAMP, HEAD, 0.018)
        if level < 2:
            skin.line(m, "front", [(side * 0.66, 1.66), (side * 0.06, 1.76)], 0.03, BLACK, TRIM, 0.03, step)
    if level < 2:
        ring = disc(0.0, 1.20, 0.15, 24)
        skin.line(m, "front", ring + [ring[0]], 0.022, CHROME, RIM, 0.024, step)
        for a in (90, 210, 330):
            skin.line(m, "front", [(0.0, 1.20), (0.14 * math.cos(math.radians(a)), 1.20 + 0.14 * math.sin(math.radians(a)))],
                      0.024, CHROME, RIM, 0.024, step)
        skin.text(m, "front", "ACCELO", 0.55, 1.50, 0.085, (22, 24, 30), bold=0.04, shear=0.3, lift=0.016)
        skin.line(m, "front", [(-1.0, 0.82), (1.0, 0.82)], 0.012, (150, 156, 166), FIXED, 0.012, step)
    m.box((0, 2.50, -2.85), (0.7, 0.07, 0.45), WHITE, PAINT, 0.03)
    m.box((0, 2.33, NOSE + 0.40), (1.9, 0.05, 0.22), WHITE, PAINT, 0.02)
    for side in (-1, 1):
        m.tube([(side * 1.0, 2.05, Z(95)), (side * 1.27, 2.08, Z(75)), (side * 1.27, 1.55, Z(75))], 0.022, BLACK, TRIM,
               6)
        m.box((side * 1.28, 1.80, Z(75)), (0.13, 0.46, 0.17), BLACK, TRIM, 0.05)
    return m


def chassis(level):
    m = Mesh()
    for x in (-0.45, 0.45):
        m.box((x, 0.68, (NOSE + 0.5 + 1.15) / 2), (0.10, 0.20, 1.15 - NOSE - 0.5), FRAME, TRIM)
    for k in range(6 if level < 2 else 2):
        m.box((0, 0.68, -2.4 + k * (3.4 / (5 if level < 2 else 1))), (0.90, 0.09, 0.10), FRAME, TRIM)
    # Tanks, battery box, exhaust, mud guards and the tail with its lamps.
    m.tube([(-0.80, 0.55, Z(322)), (-0.80, 0.55, Z(440))], 0.22, (52, 56, 64), TRIM, 12 if level == 0 else 8)
    m.box((-0.80, 0.55, Z(296)), (0.42, 0.44, 0.34), (46, 50, 58), TRIM, 0.07)
    m.box((0.78, 0.55, Z(365)), (0.40, 0.40, 0.45), (46, 50, 58), TRIM, 0.05)
    m.tube([(0.72, 0.45, -1.3), (0.72, 0.45, -0.4)], 0.11, STEEL, RIM, 8)
    for side in (-1, 1):
        if level < 2:
            for az in (AXLE_F, AXLE_R):
                k = 8 if level == 0 else 4
                pts = [(side * 0.99, R + 0.53 * math.sin(a), az + 0.53 * math.cos(a)) for a in
                       [math.radians(20 + 140 * i / k) for i in range(k + 1)]]
                m.tube(pts, 0.035, BLACK, TRIM, 5)
    m.box((0, 0.50, 1.20), (1.9, 0.11, 0.09), FRAME, TRIM)
    for side in (-1, 1):
        m.box((side * 0.66, 0.63, 1.20), (0.40, 0.13, 0.07), DARK, TRIM)
        for dx, colour, role in ((-0.11, AMBER, BLINK), (0.01, RED, TAIL), (0.12, LAMP, REVERSE)):
            m.box((side * 0.66 + side * -dx, 0.63, 1.24), (0.10, 0.09, 0.012), colour, role)
    return m


def pistons(level):
    m = Mesh()
    for x in (-0.30, 0.30):
        low, high = Vector((x, 0.78, Z(305))), deck(x, -0.17, (TIP_Z - Z(408)) / math.cos(SLOPE))
        middle = low.lerp(high, 0.6)
        m.tube([low, middle], 0.075, (50, 54, 62), TRIM, 8)
        m.tube([middle, high], 0.045, CHROME, RIM, 8)
    return m


def bed(level):
    m = Mesh()
    thick = 0.13
    # The non-slip floor, with a low leading edge at the tail.
    slab(m, -BED_HALF + 0.09, BED_HALF - 0.09, -0.06, 0.0, 0.25, BED, PLATE, FIXED)
    top = [deck(-BED_HALF + 0.09, 0.0, 0.25), deck(BED_HALF - 0.09, 0.0, 0.25), deck(BED_HALF - 0.09, -0.012, 0.0),
           deck(-BED_HALF + 0.09, -0.012, 0.0)]
    m.face(top, STEEL, RIM, (0, 1, 0))
    # White side beams, tapering to the road.
    for side in (-1, 1):
        x0, x1 = sorted((side * (BED_HALF - 0.09), side * BED_HALF))
        slab(m, x0, x1, -thick, 0.05, 0.55, BED, WHITE, PAINT)
        for x, out in ((x0, -1), (x1, 1)):
            pts = [deck(x, -0.012, 0.0), deck(x, 0.05, 0.55), deck(x, -thick, 0.55)]
            m.face(pts, WHITE, PAINT, (out, 0, 0))
        m.face([deck(x0, -0.012, 0.0), deck(x1, -0.012, 0.0), deck(x1, 0.05, 0.55), deck(x0, 0.05, 0.55)], WHITE,
               PAINT, (0, 1, 0))
        # Reflective stripes.
        for k in range(8 if level < 2 else 4):
            d = 0.7 + k * (BED - 1.0) / (7 if level < 2 else 3)
            for j, (colour, role) in enumerate(((RED, TAIL), (LAMP, REVERSE))):
                slab(m, side * BED_HALF - 0.006, side * BED_HALF + 0.006, -0.055, 0.01, d + j * 0.13,
                     d + j * 0.13 + 0.13, colour, role)
    if level < 2:
        for k in range(12 if level == 0 else 5):
            d = 0.6 + k * (BED - 1.1) / (11 if level == 0 else 4)
            for x in (-0.78, -0.26, 0.26, 0.78):
                m.face([deck(x - 0.035, 0.003, d - 0.035), deck(x + 0.035, 0.003, d - 0.035),
                        deck(x + 0.035, 0.003, d + 0.035), deck(x - 0.035, 0.003, d + 0.035)], (28, 31, 38), FIXED,
                       (0, 1, 0))
    # Cross members under the floor.
    for k in range(5 if level < 2 else 2):
        d = 0.9 + k * (BED - 1.2) / (4 if level < 2 else 1)
        slab(m, -BED_HALF + 0.1, BED_HALF - 0.1, -thick, -0.06, d, d + 0.09, FRAME, TRIM)
    for x in (-0.45, 0.45):
        slab(m, x - 0.05, x + 0.05, -0.20, -0.06, 0.8, BED - 0.1, FRAME, TRIM)
    # The guard behind the cab, with the amber beacons on top.
    for side in (-1, 1):
        x0, x1 = sorted((side * 0.80, side * 0.98))
        slab(m, x0, x1, 0.0, 1.02, BED - 0.20, BED - 0.02, WHITE, PAINT)
    for h0, h1 in ((0.44, 0.56), (0.70, 0.80), (0.92, 1.02)):
        slab(m, -0.82, 0.82, h0, h1, BED - 0.17, BED - 0.05, WHITE, PAINT)
    slab(m, -BED_HALF, BED_HALF, -thick, 0.06, BED - 0.02, BED + 0.10, WHITE, PAINT)
    for side in (-1, 1):
        slab(m, side * 0.66 - 0.20, side * 0.66 + 0.20, 1.02, 1.11, BED - 0.20, BED - 0.03, AMBER, BLINK)
    slab(m, -0.44, 0.44, 1.02, 1.09, BED - 0.18, BED - 0.05, SILVER, RIM)
    # The winch and its hook, hard against the guard.
    for side in (-1, 1):
        slab(m, side * 0.30 - 0.04, side * 0.30 + 0.04, 0.0, 0.24, BED - 0.50, BED - 0.24, STEEL, RIM)
    m.tube([deck(-0.28, 0.14, BED - 0.37), deck(0.28, 0.14, BED - 0.37)], 0.10, (70, 74, 82), TRIM, 10)
    if level < 2:
        m.tube([deck(0.12, 0.14, BED - 0.47), deck(0.18, 0.03, BED - 0.66), deck(0.24, 0.03, BED - 0.70)], 0.022,
               (240, 190, 30), FIXED, 5)
    return m


def build(level):
    hinge = deck(0.0, 0.0, HINGE_D)
    nodes = {"body": Node(cab(level)), "chassis": Node(chassis(level)), "piston": Node(pistons(level)),
             "bed": Node(bed(level), hinge)}
    tyre = wheel(R, 0.25, 0.27, level, spokes=6, deep=0.08)
    inner = wheel(R, 0.23, 0.27, 2 if level else 1)
    nodes["wheel_fl"] = Node(tyre, (-0.92, R, AXLE_F))
    nodes["wheel_fr"] = Node(tyre, (0.92, R, AXLE_F))
    nodes["wheel_rl"] = Node(tyre, (-0.93, R, AXLE_R))
    nodes["wheel_rr"] = Node(tyre, (0.93, R, AXLE_R))
    nodes["wheel_rl2"] = Node(inner, (-0.67, R, AXLE_R))
    nodes["wheel_rr2"] = Node(inner, (0.67, R, AXLE_R))
    return nodes


hinge = deck(0.0, 0.0, HINGE_D)
publish("guincho_accelo", build, HEIGHT, {
    "axles": [AXLE_F, AXLE_R], "radius": R, "tip": [TIP_Y, TIP_Z], "head": [HEAD_Y, HEAD_Z],
    "hinge": [hinge.y, hinge.z], "slope": math.degrees(SLOPE), "cab_top": 2.54, "cab_back": CAB_BACK})
