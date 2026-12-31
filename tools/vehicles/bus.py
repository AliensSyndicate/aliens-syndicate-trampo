# The city bus: the electric low floor bus of the reference sheet. Length, height and
# wheelbase from the SPTrans drawing 0357692 (entre-eixos 6,555 m).
#   Blender -b -P tools/vehicles/bus.py
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *  # noqa: E402,F403

HEIGHT = 3.42
LENGTH, WIDTH = 12.7, 2.55
NOSE, END = -LENGTH / 2, LENGTH / 2
# Overhangs: 2,85 m ahead of the front axle and 3,30 m behind the rear one.
AXLE_F = NOSE + 2.85
AXLE_R = AXLE_F + 6.555
R = 0.49
LIME = (86, 214, 22)
NIGHT = (16, 18, 22)
PANE = (44, 58, 74)
BLUE = (40, 150, 232)
YELLOW = (240, 196, 30)

# The first side view of the sheet (its left side, nose at the left): px 33..1112.
def Z(px):
    return NOSE + (px - 33) / 1079.0 * LENGTH


def Y(py):
    return (336 - py) / 91.0


HULL = Hull(
    NOSE, END,
    top=[(NOSE, 3.05), (NOSE + 0.10, 3.22), (NOSE + 0.5, 3.36), (NOSE + 1.0, 3.40), (END - 0.9, 3.40),
         (END - 0.3, 3.33), (END, 3.12)],
    bottom=[(NOSE, 0.42), (NOSE + 0.4, 0.34), (END - 0.5, 0.34), (END, 0.46)],
    wide=[(NOSE, 1.215), (NOSE + 0.06, 1.255), (NOSE + 0.2, 1.272), (NOSE + 0.8, 1.275), (END - 0.6, 1.275),
          (END - 0.2, 1.25), (END, 1.16)],
    belt=[(NOSE, 2.78), (END, 2.78)],
    roof_wide=[(NOSE, 1.02), (NOSE + 0.6, 1.14), (END - 0.4, 1.14), (END, 1.02)],
    arches=[(AXLE_F, R, 0.60), (AXLE_R, R, 0.60)], tumble=0.02, soft=0.16, shoulder=1.5, step=0.55)


def paint(z, y, n):
    if n.y < -0.55:
        return DARK, TRIM
    return LIME, PAINT


def body(level):
    m = HULL.mesh(level, paint)
    skin = Skin(m)
    step = (0.62, 1.3, 3.0)[level]

    def draw(view, pts, colour, role=FIXED, lift=0.008):
        skin.draw(m, view, pts, colour, role, lift, step)

    def panel(view, z0, y0, z1, y1, colour, role=FIXED, lift=0.008, r=0.06):
        draw(view, rounded(z0, y0, z1, y1, r, 2 if level else 3), colour, role, lift)

    # ---- the two sides. z of the left side is read off the first view of the sheet,
    # that of the right side off the second, whose nose is at the right.
    def right_z(px):
        return NOSE + (1112 - px) / 1083.0 * LENGTH

    doors = {"left": [(Z(394), Z(501)), (Z(676), Z(783))],
             "right": [(right_z(470), right_z(365)), (right_z(1058), right_z(953))]}
    windows = {
        "left": [(Z(80), Z(118)), (Z(122), Z(172)), (Z(210), Z(292)), (Z(296), Z(380)), (Z(515), Z(590)),
                 (Z(594), Z(668)), (Z(800), Z(892)), (Z(896), Z(985)), (Z(990), Z(1076))],
        "right": [(right_z(132), right_z(70)), (right_z(232), right_z(136)), (right_z(348), right_z(242)),
                  (right_z(560), right_z(478)), (right_z(650), right_z(566)), (right_z(740), right_z(656)),
                  (right_z(830), right_z(746)), (right_z(938), right_z(840))]}
    for side in ("left", "right"):
        # The black band of the windows, from the windscreen pillar to the tail.
        draw(side, [(NOSE + 0.14, 1.02), (NOSE + 1.9, 1.12), (NOSE + 2.3, 1.5), (END - 1.7, 1.5), (END - 0.3, 2.0),
                    (END - 0.02, 2.2), (END - 0.02, 2.95), (NOSE + 0.45, 2.98), (NOSE + 0.14, 2.7)], NIGHT, TRIM,
             0.014)
        for a, b in windows[side]:
            a, b = sorted((a, b))
            panel(side, a + 0.03, 1.62, b - 0.03, 2.50, PANE, GLASS, 0.020, 0.09)
            if level == 0:
                # What shows through: the backs of the seats and the rails.
                for k in range(int((b - a - 0.15) / 0.42)):
                    z = a + 0.12 + 0.42 * k
                    panel(side, z, 1.66, z + 0.24, 1.98, (36, 62, 120), FIXED, 0.024, 0.07)
                skin.line(m, side, [(a + 0.06, 2.34), (b - 0.06, 2.34)], 0.028, YELLOW, FIXED, 0.028, step)
                skin.line(m, side, [((a + b) / 2, 1.66), ((a + b) / 2, 2.34)], 0.028, YELLOW, FIXED, 0.028, step)
        for a, b in doors[side]:
            a, b = sorted((a, b))
            panel(side, a - 0.04, 0.40, b + 0.04, 2.66, NIGHT, TRIM, 0.014, 0.05)
            middle = (a + b) / 2
            for x0, x1 in ((a + 0.05, middle - 0.04), (middle + 0.04, b - 0.05)):
                panel(side, x0, 0.52, x1, 2.55, PANE, GLASS, 0.020, 0.04)
                if level == 0:
                    skin.line(m, side, [(x0 + 0.04, 1.15), (x1 - 0.04, 1.75)], 0.035, YELLOW, FIXED, 0.030, step)
            if level < 2:
                panel(side, a, 0.40, b, 0.47, YELLOW, FIXED, 0.022, 0.01)
                panel(side, a + 0.1, 0.52, a + 0.4, 0.57, RED, TAIL, 0.026, 0.01)
        if level < 2:
            # Lamps along the skirt and the hatches of the batteries.
            for k in range(9):
                z = NOSE + 0.9 + k * 1.34
                if all(abs(z - az) > 0.75 for az in (AXLE_F, AXLE_R)):
                    panel(side, z, 0.72, z + 0.16, 0.79, AMBER, BLINK, 0.016, 0.02)
            for z in (NOSE + 0.3, NOSE + 1.3, END - 2.55, END - 1.55, END - 0.75):
                skin.line(m, side, [(z, 0.45), (z, 1.05)], 0.012, (52, 150, 12), FIXED, 0.012, step)
            skin.line(m, side, [(NOSE + 0.2, 1.06), (AXLE_F - 0.75, 1.06)], 0.012, (52, 150, 12), FIXED, 0.012, step)
            skin.line(m, side, [(AXLE_F + 0.75, 1.06), (AXLE_R - 0.75, 1.06)], 0.012, (52, 150, 12), FIXED, 0.012,
                      step)
            for az in (AXLE_F, AXLE_R):
                arch = [(az + 0.66 * math.cos(a), R + 0.66 * math.sin(a)) for a in
                        [math.radians(8 + 164 * i / 12) for i in range(13)]]
                skin.line(m, side, arch, 0.07, NIGHT, TRIM, 0.016, step)
        # The lime swoosh behind the front half and the lettering.
        base = Z(655) if side == "left" else right_z(490)
        way = 1 if side == "left" else -1
        swoosh = [(0.0, 3.02), (-0.28, 2.86), (-0.42, 2.55), (-0.36, 2.2), (-0.05, 1.82), (0.05, 2.02),
                  (-0.02, 2.3), (-0.05, 2.55), (0.06, 2.82), (0.34, 2.98), (0.8, 3.05)]
        draw(side, [(base + way * dz, y) for dz, y in swoosh], LIME, PAINT, 0.024)
        if level == 2:
            continue
        title = Z(889) if side == "left" else right_z(250)
        slogan = Z(890) if side == "left" else right_z(606)
        skin.text(m, side, "ÔNIBUS 100% ELÉTRICO", title, 2.84, 0.21, (244, 246, 248), width=3.0, shear=0.25,
                  lift=0.03)
        skin.text(m, side, "+ PROTEÇÃO", slogan - 0.1 * way, 2.36, 0.20, (244, 246, 248), width=1.6, shear=0.25,
                  lift=0.03)
        skin.text(m, side, "AMBIENTAL", slogan + 0.05 * way, 2.10, 0.20, (244, 246, 248), width=1.6, shear=0.25,
                  lift=0.03)
        skin.text(m, side, "+ SAÚDE", slogan + 0.35 * way, 1.76, 0.20, (244, 246, 248), width=1.4, shear=0.25,
                  lift=0.03)

    # ---- the nose: one great windscreen, the destination sign and the blue line.
    draw("front", [(-1.10, 1.22), (-1.17, 1.45), (-1.16, 2.62), (-1.05, 2.72), (1.05, 2.72), (1.16, 2.62),
                   (1.17, 1.45), (1.10, 1.22), (0.55, 1.12), (-0.55, 1.12)], PANE, GLASS, 0.010)
    panel("front", -1.12, 2.66, 1.12, 3.10, NIGHT, TRIM, 0.014, 0.12)
    draw("front", [(-1.12, 1.22), (-0.6, 1.06), (0.6, 1.06), (1.12, 1.22), (0.9, 0.98), (-0.9, 0.98)], NIGHT, TRIM,
         0.016)
    skin.line(m, "front", [(-0.92, 0.98), (-0.45, 0.90), (0.45, 0.90), (0.92, 0.98)], 0.055, BLUE, FIXED, 0.022, step)
    panel("front", -1.0, 0.36, 1.0, 0.50, NIGHT, TRIM, 0.012)
    for side in (-1, 1):
        draw("front", [(side * 0.66, 0.84), (side * 1.14, 1.04), (side * 1.12, 0.88), (side * 0.72, 0.74)], NIGHT,
             TRIM, 0.018)
        draw("front", [(side * 0.72, 0.83), (side * 1.08, 0.97), (side * 1.06, 0.91), (side * 0.75, 0.79)], LAMP,
             HEAD, 0.026)
        panel("front", side * 1.0 - 0.06, 0.56, side * 1.0 + 0.06, 0.66, AMBER, BLINK, 0.018, 0.04)
    if level < 2:
        skin.text(m, "front", "100% ELÉTRICO", 0.0, 2.88, 0.22, (255, 255, 255), lift=0.022, width=1.9)
        for x in (-0.42, 0.42):
            skin.line(m, "front", [(x * 1.05, 1.22), (x * 0.45, 1.95)], 0.03, NIGHT, TRIM, 0.020, step)
        panel("front", -0.14, 1.36, 0.14, 1.64, (24, 92, 200), FIXED, 0.020, 0.03)
        ring = disc(0.0, 1.46, 0.075, 12)
        skin.line(m, "front", ring[6:12], 0.022, (255, 255, 255), FIXED, 0.026, step)
        skin.line(m, "front", [(0.0, 1.60), (0.0, 1.50), (0.07, 1.50), (0.09, 1.43)], 0.022, (255, 255, 255), FIXED,
                  0.026, step)
        draw("front", disc(0.0, 0.66, 0.09, 14), CHROME, RIM, 0.020)
        skin.line(m, "front", [(-0.11, 0.60), (0.11, 0.72)], 0.018, (90, 100, 110), FIXED, 0.028, step)

    # ---- the tail.
    panel("rear", -1.02, 1.95, 1.02, 3.05, NIGHT, TRIM, 0.010, 0.18)
    panel("rear", -0.86, 2.22, 0.86, 2.80, PANE, GLASS, 0.016, 0.08)
    for side in (-1, 1):
        panel("rear", side * 1.08 - 0.05, 0.95, side * 1.08 + 0.05, 2.0, NIGHT, TRIM, 0.014, 0.04)
        panel("rear", side * 1.08 - 0.022, 1.0, side * 1.08 + 0.022, 1.95, RED, TAIL, 0.022, 0.02)
        panel("rear", side * 0.95 - 0.11, 2.90, side * 0.95 + 0.11, 2.96, RED, TAIL, 0.018, 0.02)
        panel("rear", side * 1.1 - 0.05, 0.62, side * 1.1 + 0.05, 0.72, AMBER, BLINK, 0.016, 0.04)
        panel("rear", side * 0.72 - 0.16, 0.62, side * 0.72 + 0.16, 0.69, (232, 234, 238), REVERSE, 0.016, 0.01)
    if level < 2:
        skin.line(m, "rear", [(-0.95, 1.85), (0.95, 1.85), (0.95, 0.85), (-0.95, 0.85), (-0.95, 1.85)], 0.014,
                  (52, 150, 12), FIXED, 0.012, step)
        for y in (1.58, 1.65, 1.72):
            panel("rear", 0.3, y, 0.82, y + 0.035, NIGHT, TRIM, 0.018, 0.01)
            panel("rear", -0.82, y - 0.55, -0.42, y - 0.515, NIGHT, TRIM, 0.018, 0.01)
        draw("rear", disc(0.0, 1.22, 0.09, 14), CHROME, RIM, 0.020)
        skin.line(m, "rear", [(-0.11, 1.16), (0.11, 1.28)], 0.018, (90, 100, 110), FIXED, 0.028, step)

    # ---- the roof: the lime fairing and the white covers of the equipment.
    m.box((0, 3.42 - 0.04, 0.15), (1.95, 0.10, 9.9), (232, 235, 238), FIXED, 0.04)
    if level < 2:
        for k in range(-3, 4):
            m.box((0, 3.433, 0.15 + k * 1.4), (1.9, 0.008, 0.02), (170, 176, 186), FIXED)
        for z in (-1.0, 3.0):
            m.box((0, 3.44, z), (1.6, 0.05, 1.45), (222, 226, 232), FIXED, 0.02)
            for dz in (-0.35, 0.35):
                m.revolve_top(0.0, 3.47, z + dz, 0.27, (56, 60, 70))
    # ---- the mirrors, on their arms.
    for side in (-1, 1):
        m.tube([(side * 1.12, 2.75, NOSE + 0.25), (side * 1.34, 2.82, NOSE - 0.12), (side * 1.38, 2.55, NOSE - 0.18)],
               0.035, NIGHT, TRIM, 6)
        m.box((side * 1.39, 2.28, NOSE - 0.18), (0.16, 0.52, 0.12), NIGHT, TRIM, 0.05)
        m.box((side * 1.39, 2.28, NOSE - 0.115), (0.12, 0.44, 0.008), (70, 90, 112), GLASS)
    return m


def revolve_top(self, x, y, z, r, colour):
    """A round grille lying flat."""
    ring = [(x + r * math.cos(math.tau * i / 12), y, z + r * math.sin(math.tau * i / 12)) for i in range(12)]
    self.face(ring, colour, TRIM, (0, 1, 0))
    hub = [(x + r * 0.3 * math.cos(math.tau * i / 8), y + 0.008, z + r * 0.3 * math.sin(math.tau * i / 8))
           for i in range(8)]
    self.face(hub, (150, 156, 168), RIM, (0, 1, 0))


Mesh.revolve_top = revolve_top


def build(level):
    nodes = {"body": Node(body(level))}
    tyre = wheel(R, 0.30, 0.31, level, spokes=8, deep=0.09)
    inner = wheel(R, 0.28, 0.31, 2 if level else 1, spokes=8)
    track = 1.09
    nodes["wheel_fl"] = Node(tyre, (-track, R, AXLE_F))
    nodes["wheel_fr"] = Node(tyre, (track, R, AXLE_F))
    nodes["wheel_rl"] = Node(tyre, (-track, R, AXLE_R))
    nodes["wheel_rr"] = Node(tyre, (track, R, AXLE_R))
    # Twin tyres behind.
    nodes["wheel_rl2"] = Node(inner, (-track + 0.31, R, AXLE_R))
    nodes["wheel_rr2"] = Node(inner, (track - 0.31, R, AXLE_R))
    return nodes


publish("bus_eletrico", build, HEIGHT, {"axles": [AXLE_F, AXLE_R], "radius": R})
