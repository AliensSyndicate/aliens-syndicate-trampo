# The urban cargo truck: a compact forward cab with a refrigerated box, after the
# reference sheet of the K2500 VUC. Cab, chassis, box, cooling unit, rear doors and
# wheels are parts of their own.
#   Blender -b -P tools/vehicles/bongo.py
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *  # noqa: E402,F403

HEIGHT = 2.62
NOSE, END = -2.70, 2.70
SILVERY = (178, 184, 194)
FRAME = (34, 37, 44)
R = 0.355


def Z(px):
    """Along the side view of the sheet, nose at the left: px 95..935."""
    return NOSE + (px - 95) / 840.0 * (END - NOSE)


def Y(py):
    return (402 - py) / 157.0


AXLE_F, AXLE_R = Z(292), Z(724)
CAB_BACK = Z(392)
BOX0, BOX1 = Z(402), END
BOX_LOW, BOX_TOP, BOX_HALF = Y(278), Y(14), 0.985

CAB = Hull(
    NOSE, CAB_BACK,
    top=[(NOSE, 1.06), (NOSE + 0.07, 1.22), (Z(135), 1.40), (Z(175), 1.64), (Z(232), 1.99), (Z(262), 2.05),
         (CAB_BACK, 2.04)],
    bottom=[(NOSE, 0.46), (NOSE + 0.2, 0.40), (CAB_BACK, 0.44)],
    wide=[(NOSE, 0.74), (NOSE + 0.08, 0.83), (NOSE + 0.3, 0.87), (CAB_BACK - 0.08, 0.87), (CAB_BACK, 0.84)],
    belt=[(NOSE, 0.92), (Z(150), 1.22), (Z(200), 1.33), (CAB_BACK, 1.34)],
    roof_wide=[(NOSE, 0.68), (CAB_BACK, 0.76)],
    arches=[(AXLE_F, R, 0.42)], tumble=0.05, soft=0.09, shoulder=0.9, step=0.16)


def paint(z, y, n):
    if n.y < -0.55:
        return DARK, TRIM
    return WHITE, PAINT


def cab(level):
    m = CAB.mesh(level, paint)
    skin = Skin(m)
    step = (0.11, 0.26, 0.8)[level]

    def draw(view, pts, colour, role=FIXED, lift=0.008):
        skin.draw(m, view, pts, colour, role, lift, step)

    glass = (44, 62, 78)
    for side in ("left", "right"):
        window = [(Z(150), Y(196)), (Z(208), Y(126)), (Z(248), Y(100)), (Z(352), Y(100)), (Z(360), Y(180)),
                  (Z(345), Y(192))]
        draw(side, window, glass, GLASS, 0.022)
        draw(side, rounded(Z(108), Y(318), Z(176), Y(345), 0.03, 2), DARK, TRIM, 0.01)
        draw(side, rounded(Z(120), Y(272), Z(160), Y(212), 0.08, 3), LAMP, HEAD, 0.016)
        if level == 2:
            continue
        skin.line(m, side, window + [window[0]], 0.03, BLACK, TRIM, 0.015, step)
        skin.line(m, side, [(Z(176), Y(195)), (Z(174), Y(300)), (Z(230), Y(318)), (Z(368), Y(318)),
                            (Z(370), Y(95)), (Z(230), Y(95))], 0.01, (90, 96, 106), FIXED, 0.012, step)
        draw(side, rounded(Z(348), Y(236), Z(362), Y(206), 0.02, 2), DARK, TRIM, 0.016)
        skin.text(m, side, "K2500", Z(322) if side == "left" else Z(322), Y(222), 0.075, (30, 32, 40), lift=0.016)
        skin.text(m, side, "BONGO", Z(322), Y(238), 0.06, (30, 32, 40), lift=0.016)
    draw("front", [(-0.72, 1.34), (-0.70, 1.55), (-0.62, 1.92), (-0.5, 1.96), (0.5, 1.96), (0.62, 1.92),
                   (0.70, 1.55), (0.72, 1.34)], glass, GLASS, 0.024)
    draw("front", rounded(-0.42, 0.50, 0.42, 0.60, 0.04, 2), BLACK, TRIM, 0.012)
    for side in (-1, 1):
        draw("front", rounded(side * 0.68 - 0.12, 0.83, side * 0.68 + 0.12, 1.19, 0.09, 3), LAMP, HEAD, 0.016)
        draw("front", rounded(side * 0.68 - 0.08, 1.06, side * 0.68 + 0.08, 1.14, 0.03, 2), AMBER, BLINK, 0.022)
        draw("front", rounded(side * 0.60 - 0.12, 0.48, side * 0.60 + 0.12, 0.60, 0.05, 2), BLACK, TRIM, 0.012)
        if level < 2:
            draw("front", disc(side * 0.68, 0.94, 0.07, 12), CHROME, RIM, 0.022)
            skin.line(m, "front", [(side * 0.58, 1.38), (side * 0.06, 1.46)], 0.025, BLACK, TRIM, 0.022, step)
    if level < 2:
        draw("front", rounded(-0.22, 0.66, 0.22, 0.79, 0.02, 2), (232, 234, 238), FIXED, 0.014)
        skin.line(m, "front", [(-0.8, 0.74), (0.8, 0.74)], 0.012, (150, 156, 166), FIXED, 0.012, step)
        skin.line(m, "front", [(-0.66, 1.27), (0.66, 1.27)], 0.01, (150, 156, 166), FIXED, 0.012, step)
    for side in (-1, 1):
        m.tube([(side * 0.82, 1.42, Z(160)), (side * 1.04, 1.45, Z(150)), (side * 1.06, 1.25, Z(150))], 0.022,
               BLACK, TRIM, 6)
        m.box((side * 1.07, 1.52, Z(150)), (0.10, 0.34, 0.14), BLACK, TRIM, 0.04)
    return m


def box(level):
    m = Mesh()
    mid_z, long = (BOX0 + BOX1) / 2, BOX1 - BOX0
    m.box((0, (BOX_LOW + BOX_TOP) / 2, mid_z), (BOX_HALF * 2 - 0.02, BOX_TOP - BOX_LOW - 0.02, long - 0.02),
          WHITE, FIXED, 0.025 if level < 2 else 0)
    # The metal frame on every edge.
    t = 0.055
    for x in (-BOX_HALF + t / 2, BOX_HALF - t / 2):
        for y in (BOX_LOW + t / 2, BOX_TOP - t / 2):
            m.box((x, y, mid_z), (t, t, long), SILVERY, RIM)
        for z in (BOX0 + t / 2, BOX1 - t / 2):
            m.box((x, (BOX_LOW + BOX_TOP) / 2, z), (t, BOX_TOP - BOX_LOW, t), SILVERY, RIM)
    if level < 2:
        for y in (BOX_LOW + t / 2, BOX_TOP - t / 2):
            for z in (BOX0 + t / 2, BOX1 - t / 2):
                m.box((0, y, z), (BOX_HALF * 2, t, t), SILVERY, RIM)
    skin = Skin(m)
    step = (0.5, 1.0, 3.0)[level]
    for side in ("left", "right"):
        # A stripe whose colour changes from one truck to another.
        skin.draw(m, side, [(BOX0 + 0.1, BOX_LOW + 0.19), (BOX1 - 0.1, BOX_LOW + 0.19), (BOX1 - 0.1, BOX_LOW + 0.26),
                            (BOX0 + 0.1, BOX_LOW + 0.26)], WHITE, ACCENT, 0.006, step)
        for k in range(4 if level < 2 else 2):
            z = BOX0 + 0.25 + k * (long - 0.5) / (3 if level < 2 else 1)
            skin.draw(m, side, rounded(z - 0.11, BOX_LOW + 0.07, z + 0.11, BOX_LOW + 0.12, 0.01, 1), RED, TAIL,
                      0.008, step)
        if level < 2:
            # Near the back on both sides.
            z = BOX1 - 0.52 if side == "left" else BOX1 - 0.62
            skin.text(m, side, "VUC", z, BOX_LOW + 0.62, 0.27, (20, 22, 28), bold=0.06, lift=0.006)
            skin.text(m, side, "VEÍCULO URBANO DE CARGA", z, BOX_LOW + 0.40, 0.075, (20, 22, 28), width=0.85,
                      lift=0.006)
    for y in (BOX_TOP - 0.1,):
        for x in (-0.78, 0.78):
            skin.draw(m, "rear", rounded(x - 0.1, y - 0.025, x + 0.1, y + 0.025, 0.01, 1), RED, TAIL, 0.008, step)
    return m


def doors(level):
    """The twin rear doors with their bars, locks and hinges."""
    m = Mesh()
    z = END + 0.008
    low, high = BOX_LOW + 0.08, BOX_TOP - 0.10
    mid = (low + high) / 2
    for side in (-1, 1):
        m.box((side * 0.44, mid, z), (0.86, high - low, 0.016), WHITE, FIXED)
        if level == 2:
            continue
        x = side * 0.13
        m.box((x, mid, z + 0.028), (0.032, high - low + 0.08, 0.032), SILVERY, RIM)
        for y in (low + 0.05, mid, high - 0.05):
            m.box((x, y, z + 0.035), (0.09, 0.06, 0.03), SILVERY, RIM)
        m.box((x + side * 0.12, low + 0.45, z + 0.04), (0.28, 0.035, 0.03), SILVERY, RIM)
        for y in (low + 0.18, mid, high - 0.18):
            m.box((side * 0.89, y, z + 0.02), (0.15, 0.07, 0.03), SILVERY, RIM)
    if level < 2:
        m.box((0, mid, z + 0.012), (0.02, high - low, 0.008), (90, 96, 106), FIXED)
    return m


def cooler(level):
    m = Mesh()
    z0, z1 = Z(292), BOX0
    y0, y1 = Y(66), Y(17)
    m.box((0, (y0 + y1) / 2, (z0 + z1) / 2), (1.14, y1 - y0, z1 - z0), WHITE, FIXED, 0.08 if level < 2 else 0)
    for k in range(3 if level < 2 else 1):
        m.box((0, y0 + 0.08 + k * 0.075, z0 - 0.004), (0.66, 0.035, 0.012), BLACK, TRIM)
        for side in (-1, 1):
            m.box((side * 0.573, y0 + 0.08 + k * 0.075, z0 + 0.22), (0.012, 0.035, 0.28), BLACK, TRIM)
    for x in (-0.4, 0.4):
        m.tube([(x, y0, z1 - 0.05), (x, 2.08, z1 - 0.22)], 0.03, DARK, TRIM, 6)
    return m


def chassis(level):
    m = Mesh()
    for x in (-0.42, 0.42):
        m.box((x, 0.56, (NOSE + 0.5 + END - 0.1) / 2), (0.09, 0.17, END - NOSE - 0.6), FRAME, TRIM)
    for k in range(5 if level < 2 else 2):
        m.box((0, 0.56, -1.0 + k * (3.3 / (4 if level < 2 else 1))), (0.84, 0.08, 0.09), FRAME, TRIM)
    m.box((0, BOX_LOW - 0.04, (BOX0 + BOX1) / 2), (1.5, 0.09, BOX1 - BOX0 - 0.1), FRAME, TRIM)
    # Tank, battery, rear bumper with its striped plate and the lamps.
    m.box((-0.66, 0.52, Z(505)), (0.34, 0.30, 0.55), (40, 43, 50), TRIM, 0.06)
    m.box((0.66, 0.52, Z(540)), (0.30, 0.28, 0.34), (40, 43, 50), TRIM, 0.05)
    m.box((0, 0.46, END - 0.06), (1.86, 0.11, 0.07), FRAME, TRIM)
    if level < 2:
        for k in range(12):
            x = -0.84 + k * 0.153
            m.box((x, 0.46, END - 0.02), (0.075, 0.09, 0.012), RED if k % 2 else LAMP, TAIL if k % 2 else REVERSE)
    for side in (-1, 1):
        m.box((side * 0.70, 0.66, END - 0.05), (0.34, 0.13, 0.06), DARK, TRIM)
        m.box((side * 0.64, 0.66, END - 0.012), (0.14, 0.09, 0.012), RED, TAIL)
        m.box((side * 0.81, 0.66, END - 0.012), (0.09, 0.09, 0.012), AMBER, BLINK)
        if level < 2:
            # Mud flaps and guards.
            m.box((side * 0.82, 0.44, AXLE_R + 0.48), (0.30, 0.42, 0.025), BLACK, TRIM)
            m.box((side * 0.82, 0.80, AXLE_R), (0.34, 0.05, 0.92), BLACK, TRIM)
    return m


def build(level):
    nodes = {"body": Node(cab(level)), "box": Node(box(level)), "doors": Node(doors(level)),
             "cooler": Node(cooler(level)), "chassis": Node(chassis(level))}
    tyre = wheel(R, 0.20, 0.23, level, spokes=5, deep=0.05)
    nodes["wheel_fl"] = Node(tyre, (-0.74, R, AXLE_F))
    nodes["wheel_fr"] = Node(tyre, (0.74, R, AXLE_F))
    nodes["wheel_rl"] = Node(tyre, (-0.80, R, AXLE_R))
    nodes["wheel_rr"] = Node(tyre, (0.80, R, AXLE_R))
    inner = wheel(R, 0.18, 0.23, 2 if level else 1)
    nodes["wheel_rl2"] = Node(inner, (-0.60, R, AXLE_R))
    nodes["wheel_rr2"] = Node(inner, (0.60, R, AXLE_R))
    return nodes


publish("vuc_bongo", build, HEIGHT, {"axles": [AXLE_F, AXLE_R], "radius": R})
