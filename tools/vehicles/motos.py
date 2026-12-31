# The two motorbikes, each with its own rider: the 160 cc scooter and the 160 cc street
# bike of the reference sheets. Painted panels take the colour of the instance.
#   Blender -b -P tools/vehicles/motos.py
# The front wheel, fork, handlebar, mirrors, fender and lamp hang from the node "steer".
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *  # noqa: E402,F403

SEAT = (26, 27, 32)
ENGINE = (96, 102, 112)
ENGINE_DARK = (52, 56, 64)
SKIN = (198, 140, 104)
JEANS = (44, 62, 96)
BOOT = (34, 30, 30)
VISOR = (30, 44, 60)


def moto_wheel(radius, tyre_wide, rim, level, spokes, front=True):
    m = Mesh()
    n = (18, 12, 8)[level]
    h = tyre_wide / 2
    tube = radius - rim
    m.revolve([(-h * 0.55, rim), (-h, rim + tube * 0.45), (-h * 0.6, radius - tube * 0.08), (0.0, radius),
               (h * 0.6, radius - tube * 0.08), (h, rim + tube * 0.45), (h * 0.55, rim)],
              lambda i: ((26, 27, 31), TYRE), n)
    for s in (-1, 1):
        m.revolve([(s * h * 0.55, rim), (s * h * 0.42, rim - 0.022), (s * h * 0.2, rim - 0.022)][::s],
                  lambda i: (DARK, RIM), n)
    if level == 2:
        m.revolve([(0.0, rim - 0.01), (0.001, 0.001)], lambda i: (DARK, TRIM), n)
        return m
    for k in range(spokes):
        a = math.tau * k / spokes
        for off in (-0.09, 0.09):
            b = a + off
            m.tube([(0, 0.035 * math.cos(a), 0.035 * math.sin(a)),
                    (0, (rim - 0.02) * math.cos(b), (rim - 0.02) * math.sin(b))], 0.011, ENGINE_DARK, RIM, 4,
                   caps=False)
    m.tube([(-h * 0.7, 0, 0), (h * 0.7, 0, 0)], 0.04, ENGINE, RIM, 8)
    # The brake disc and its holes' ring.
    x = -h * 0.62
    disc_r = rim * 0.68
    m.revolve([(x - 0.004, disc_r), (x - 0.004, disc_r * 0.62)], lambda i: (SILVER, RIM), n)
    m.revolve([(x + 0.004, disc_r * 0.62), (x + 0.004, disc_r)], lambda i: (SILVER, RIM), n)
    return m


def rider(level, hips, shoulder, hand, knee, foot, jacket_role=ACCENT):
    """A rider with a closed helmet, seated: the points of the right half."""
    m = Mesh()
    sides = (8, 6, 4)[level]
    hips, shoulder = Vector(hips), Vector(shoulder)
    spine = [hips, hips.lerp(shoulder, 0.5) + Vector((0, 0, -0.01)), shoulder]
    m.tube(spine, [0.135, 0.14, 0.17], (220, 222, 228), jacket_role, sides)
    m.ball(hips + Vector((0, -0.01, 0)), (0.165, 0.11, 0.14), JEANS, FIXED, sides)
    for s in (-1, 1):
        def p(q):
            return Vector((s * q[0], q[1], q[2]))

        sh = shoulder + Vector((s * 0.17, -0.02, 0))
        hd = p(hand)
        elbow = sh.lerp(hd, 0.5) + Vector((s * 0.07, -0.08, 0.04))
        m.tube([sh, elbow, hd], [0.072, 0.052, 0.04], (220, 222, 228), jacket_role, sides)
        m.ball(hd, (0.045, 0.04, 0.05), BOOT, FIXED, 6)
        hip = hips + Vector((s * 0.09, -0.02, -0.02))
        kn, ft = p(knee), p(foot)
        m.tube([hip, kn], [0.098, 0.07], JEANS, FIXED, sides)
        m.tube([kn, ft + Vector((0, 0.04, 0.02))], [0.07, 0.052], JEANS, FIXED, sides)
        m.tube([ft + Vector((0, 0.02, 0.05)), ft + Vector((0, 0, -0.09))], [0.058, 0.048], BOOT, FIXED, sides)
    head = shoulder + Vector((0, 0.215, -0.02))
    n = (14, 10, 6)[level]
    m.tube([shoulder, head], 0.055, SKIN, FIXED, sides)
    m.ball(head, (0.14, 0.145, 0.155), (220, 222, 228), jacket_role, n)
    m.pillow([(head.z - 0.17, head.y - 0.02), (head.z - 0.165, head.y + 0.055), (head.z - 0.085, head.y + 0.085),
              (head.z - 0.07, head.y - 0.03)], 0.108, VISOR, GLASS, 0.015)
    return m


def mirrors(m, x, y, z, level):
    for s in (-1, 1):
        m.tube([(s * 0.16, y - 0.14, z), (s * x, y, z - 0.02)], 0.009, BLACK, TRIM, 5)
        m.box((s * (x + 0.02), y + 0.015, z - 0.02), (0.10, 0.058, 0.026), BLACK, TRIM, 0.02)


def bars(m, y, z, half, level):
    m.tube([(-half, y, z + 0.05), (-half * 0.45, y + 0.015, z), (half * 0.45, y + 0.015, z), (half, y, z + 0.05)],
           0.014, BLACK, TRIM, 6)
    for s in (-1, 1):
        m.tube([(s * half, y, z + 0.05), (s * (half - 0.11), y + 0.004, z + 0.028)], 0.021, (20, 21, 24), TRIM, 7)
        if level < 2:
            m.tube([(s * (half - 0.10), y + 0.02, z - 0.02), (s * (half - 0.01), y + 0.015, z)], 0.008, SILVER, RIM,
                   4)


def fender(m, axle, radius, start, end, half, level, role=PAINT, colour=WHITE):
    k = (8, 5, 3)[level]
    outer, inner = [], []
    for i in range(k + 1):
        a = math.radians(start + (end - start) * i / k)
        for out, r in ((outer, radius + 0.055), (inner, radius + 0.03)):
            out.append((axle[1] + r * math.cos(a), axle[0] + r * math.sin(a)))
    m.pillow(outer + inner[::-1], half, colour, role, 0.008, 0.7)


def scooter(level):
    front, rear = (0.242, -0.67), (0.256, 0.67)  # (height of the axle, z)
    head = Vector((0, 0.82, -0.46))
    body, steer = Mesh(), Mesh()

    def both(m, outline, x, half, colour, role, inset=0.025):
        for s in (-1, 1):
            m.pillow(outline, half, colour, role, inset, 0.7, s * x)

    # ---- the steered nose.
    axle = Vector((0, front[0], front[1]))
    for s in (-1, 1):
        x = Vector((s * 0.085, 0, 0))
        steer.tube([axle + x, axle.lerp(head, 0.45) + x], 0.026, ENGINE_DARK, TRIM, 7)
        steer.tube([axle.lerp(head, 0.45) + x, head + x], 0.019, CHROME, RIM, 7)
    fender(steer, front, front[0], 42, 148, 0.075, level)
    steer.pillow([(-0.70, 0.80), (-0.63, 0.90), (-0.52, 0.99), (-0.42, 1.01), (-0.40, 0.92), (-0.55, 0.80)], 0.15,
                 WHITE, PAINT, 0.035)
    steer.pillow([(-0.745, 0.80), (-0.70, 0.885), (-0.645, 0.875), (-0.66, 0.80)], 0.125, LAMP, HEAD, 0.018)
    steer.pillow([(-0.60, 0.985), (-0.45, 1.21), (-0.425, 1.205), (-0.53, 0.985)], 0.12, VISOR, GLASS, 0.012)
    both(steer, [(-0.64, 0.83), (-0.55, 0.90), (-0.52, 0.86), (-0.62, 0.80)], 0.165, 0.014, AMBER, BLINK, 0.006)
    bars(steer, 1.02, -0.43, 0.355, level)
    steer.box((0, 1.035, -0.40), (0.16, 0.045, 0.10), BLACK, TRIM, 0.015)
    mirrors(steer, 0.34, 1.17, -0.46, level)

    # ---- the body: front shield, floor, side tail panels.
    body.pillow([(-0.56, 0.78), (-0.44, 0.86), (-0.30, 0.66), (-0.20, 0.42), (-0.34, 0.33), (-0.47, 0.55)], 0.17,
                WHITE, PAINT, 0.045)
    body.pillow([(-0.30, 0.30), (-0.22, 0.40), (0.24, 0.38), (0.30, 0.27), (0.10, 0.20), (-0.22, 0.21)], 0.17,
                ENGINE_DARK, TRIM, 0.03)
    both(body, [(-0.28, 0.36), (-0.20, 0.41), (0.18, 0.40), (0.14, 0.34), (-0.22, 0.33)], 0.20, 0.035, BLACK, TRIM,
         0.01)
    body.pillow([(-0.20, 0.42), (-0.05, 0.66), (0.14, 0.72), (0.20, 0.55), (0.16, 0.38), (-0.15, 0.38)], 0.085,
                ENGINE_DARK, TRIM, 0.03)
    both(body, [(0.02, 0.62), (0.16, 0.735), (0.50, 0.77), (0.80, 0.84), (0.955, 0.90), (0.80, 0.70), (0.50, 0.55),
                (0.22, 0.42), (0.14, 0.50)], 0.135, 0.045, WHITE, PAINT)
    body.pillow([(0.20, 0.60), (0.70, 0.74), (0.90, 0.86), (0.66, 0.60), (0.30, 0.50)], 0.11, BLACK, TRIM, 0.02)
    body.pillow([(-0.06, 0.745), (0.05, 0.785), (0.22, 0.765), (0.33, 0.80), (0.40, 0.875), (0.68, 0.895),
                 (0.76, 0.865), (0.60, 0.79), (0.30, 0.72), (0.08, 0.70)], 0.13, SEAT, FIXED, 0.035)
    body.pillow([(0.88, 0.855), (0.965, 0.90), (0.97, 0.87), (0.90, 0.82)], 0.075, RED, TAIL, 0.012)
    both(body, [(0.86, 0.80), (0.94, 0.84), (0.95, 0.80), (0.88, 0.78)], 0.14, 0.016, AMBER, BLINK, 0.006)
    for s in (-1, 1):
        body.tube([(s * 0.11, 0.875, 0.66), (s * 0.12, 0.94, 0.80), (s * 0.05, 0.945, 0.93), (0, 0.945, 0.945)],
                  0.016, ENGINE_DARK, TRIM, 6)
    fender(body, rear, rear[0], 28, 100, 0.075, level, TRIM, BLACK)
    body.pillow([(0.86, 0.66), (0.93, 0.62), (0.985, 0.40), (0.95, 0.39), (0.90, 0.58), (0.83, 0.62)], 0.05, BLACK,
                TRIM, 0.008)
    body.pillow([(0.952, 0.47), (0.975, 0.47), (0.988, 0.40), (0.962, 0.40)], 0.07, (232, 234, 238), REVERSE, 0.004)
    # Transmission on the left, muffler on the right.
    body.pillow([(0.06, 0.34), (0.22, 0.40), (0.55, 0.36), (0.74, 0.31), (0.72, 0.20), (0.45, 0.19), (0.16, 0.22)],
                0.055, ENGINE_DARK, TRIM, 0.02, 0.75, -0.11)
    for z, r in ((0.20, 0.07), (0.62, 0.055)):
        body.tube([(-0.175, 0.29, z), (-0.16, 0.29, z)], r, ENGINE, RIM, 12)
    body.tube([(0.12, 0.26, 0.10), (0.17, 0.24, 0.40), (0.18, 0.30, 0.55)], 0.028, ENGINE, RIM, 7)
    body.tube([(0.19, 0.31, 0.52), (0.20, 0.42, 0.86), (0.20, 0.45, 0.94)], [0.062, 0.075, 0.055], (34, 36, 42), TRIM,
              10)
    if level < 2:
        body.tube([(0.262, 0.36, 0.60), (0.272, 0.43, 0.86)], 0.022, SILVER, RIM, 6)
    for s in (-1, 1):
        body.tube([(s * 0.10, 0.27, 0.66), (s * 0.12, 0.70, 0.50)], 0.022, ENGINE_DARK, TRIM, 6)
        if level < 2:
            body.tube([(s * 0.10, 0.36, 0.64), (s * 0.115, 0.55, 0.57)], 0.038, BLACK, TRIM, 8)

    seated = rider(level, (0, 0.895, 0.24), (0, 1.34, 0.12), (0.29, 1.045, -0.37), (0.17, 0.82, -0.17),
                   (0.155, 0.45, -0.22))
    nodes = {"body": Node(body), "steer": Node(steer, head), "rider": Node(seated),
             "wheel_f": Node(moto_wheel(front[0], 0.11, 0.165, level, 5), (0, front[0], front[1]), "steer"),
             "wheel_r": Node(moto_wheel(rear[0], 0.13, 0.165, level, 5, False), (0, rear[0], rear[1]))}
    return nodes


def street(level):
    front, rear = (0.293, -0.655), (0.309, 0.655)
    head = Vector((0, 0.90, -0.40))
    body, steer = Mesh(), Mesh()

    def both(m, outline, x, half, colour, role, inset=0.022):
        for s in (-1, 1):
            m.pillow(outline, half, colour, role, inset, 0.7, s * x)

    axle = Vector((0, front[0], front[1]))
    for s in (-1, 1):
        x = Vector((s * 0.082, 0, 0))
        steer.tube([axle + x, axle.lerp(head, 0.5) + x], 0.028, ENGINE_DARK, TRIM, 7)
        steer.tube([axle.lerp(head, 0.5) + x, head.lerp(axle, -0.18) + x], 0.019, CHROME, RIM, 7)
    fender(steer, front, front[0], 48, 140, 0.068, level)
    steer.pillow([(-0.655, 0.80), (-0.60, 0.945), (-0.50, 1.04), (-0.43, 1.02), (-0.45, 0.88), (-0.54, 0.78)], 0.13,
                 WHITE, PAINT, 0.035)
    steer.pillow([(-0.70, 0.83), (-0.66, 0.945), (-0.595, 0.935), (-0.61, 0.82)], 0.095, LAMP, HEAD, 0.02)
    steer.pillow([(-0.56, 1.03), (-0.475, 1.125), (-0.455, 1.11), (-0.50, 1.035)], 0.085, VISOR, GLASS, 0.008)
    both(steer, [(-0.57, 0.855), (-0.49, 0.875), (-0.47, 0.83), (-0.55, 0.815)], 0.17, 0.02, AMBER, BLINK, 0.007)
    bars(steer, 1.045, -0.38, 0.36, level)
    steer.box((0, 1.05, -0.40), (0.13, 0.05, 0.09), BLACK, TRIM, 0.015)
    mirrors(steer, 0.335, 1.20, -0.41, level)

    # Tank and its scoops.
    body.pillow([(-0.36, 0.86), (-0.27, 0.975), (-0.12, 1.02), (0.06, 0.965), (0.12, 0.855), (0.02, 0.76),
                 (-0.26, 0.74)], 0.13, WHITE, PAINT, 0.055)
    both(body, [(-0.45, 0.88), (-0.30, 0.90), (-0.06, 0.74), (-0.20, 0.64), (-0.34, 0.70)], 0.135, 0.028, WHITE,
         PAINT, 0.02)
    both(body, [(-0.34, 0.70), (-0.20, 0.64), (-0.26, 0.54), (-0.38, 0.62)], 0.12, 0.022, BLACK, TRIM, 0.015)
    # Seat, side covers and tail.
    body.pillow([(0.05, 0.84), (0.14, 0.815), (0.42, 0.835), (0.66, 0.885), (0.70, 0.855), (0.45, 0.76),
                 (0.10, 0.755)], 0.11, SEAT, FIXED, 0.03)
    both(body, [(0.02, 0.76), (0.45, 0.775), (0.70, 0.86), (0.96, 0.93), (0.75, 0.76), (0.44, 0.66), (0.14, 0.58)],
         0.105, 0.035, WHITE, PAINT)
    body.pillow([(0.88, 0.89), (0.975, 0.935), (0.955, 0.885), (0.89, 0.85)], 0.07, RED, TAIL, 0.01)
    both(body, [(0.86, 0.80), (0.93, 0.82), (0.93, 0.78), (0.87, 0.77)], 0.15, 0.018, AMBER, BLINK, 0.006)
    for s in (-1, 1):
        body.tube([(s * 0.10, 0.86, 0.60), (s * 0.135, 0.93, 0.78), (s * 0.07, 0.96, 0.93), (0, 0.962, 0.945)], 0.015,
                  BLACK, TRIM, 6)
    body.pillow([(0.80, 0.78), (0.87, 0.76), (0.99, 0.55), (0.955, 0.54), (0.85, 0.71), (0.78, 0.74)], 0.045, BLACK,
                TRIM, 0.008)
    body.pillow([(0.962, 0.61), (0.985, 0.61), (1.0, 0.54), (0.975, 0.54)], 0.065, (232, 234, 238), REVERSE, 0.004)
    fender(body, rear, rear[0], 30, 98, 0.065, level, TRIM, BLACK)
    # The bare engine: cylinder with its fins, cases, frame and pipes.
    body.tube([(0, 0.86, -0.38), (0, 0.45, -0.27), (0, 0.27, -0.02)], 0.026, BLACK, TRIM, 7)
    body.tube([(0, 0.88, -0.36), (0, 0.80, 0.10), (0, 0.60, 0.20), (0, 0.33, 0.20)], 0.026, BLACK, TRIM, 7)
    body.pillow([(-0.23, 0.36), (-0.16, 0.47), (0.10, 0.46), (0.20, 0.37), (0.14, 0.24), (-0.14, 0.23)], 0.115,
                ENGINE_DARK, TRIM, 0.035)
    for s in (-1, 1):
        body.tube([(s * 0.115, 0.34, -0.06), (s * 0.145, 0.34, -0.06)], 0.085, ENGINE, RIM, 12)
    for k in range(6 if level < 2 else 1):
        y = 0.485 + k * 0.038
        body.box((0, y, -0.135 - k * 0.012), (0.19, 0.022 if level < 2 else 0.2, 0.19), ENGINE, RIM, 0.008)
    body.box((0, 0.72, -0.21), (0.14, 0.07, 0.13), ENGINE_DARK, TRIM, 0.02)
    body.tube([(0.07, 0.62, -0.24), (0.13, 0.42, -0.34), (0.15, 0.22, -0.18), (0.16, 0.23, 0.20), (0.17, 0.30, 0.45)],
              0.024, ENGINE, RIM, 7)
    body.tube([(0.17, 0.30, 0.42), (0.18, 0.40, 0.80), (0.18, 0.44, 0.90)], [0.045, 0.062, 0.045], (30, 32, 38), TRIM,
              10)
    if level < 2:
        body.tube([(0.235, 0.36, 0.55), (0.245, 0.42, 0.82)], 0.018, SILVER, RIM, 6)
    # Chain and sprockets on the left.
    body.tube([(-0.12, 0.335, 0.04), (-0.095, rear[0] + 0.072, rear[1])], 0.012, BLACK, TRIM, 4)
    body.tube([(-0.12, 0.265, 0.04), (-0.095, rear[0] - 0.072, rear[1])], 0.012, BLACK, TRIM, 4)
    body.tube([(-0.10, rear[0], rear[1]), (-0.085, rear[0], rear[1])], 0.08, ENGINE_DARK, RIM, 12)
    for s in (-1, 1):
        body.tube([(s * 0.09, 0.34, 0.14), (s * 0.095, rear[0], rear[1])], 0.028, BLACK, TRIM, 6)
        body.tube([(s * 0.115, rear[0] + 0.02, rear[1]), (s * 0.13, 0.76, 0.50)], 0.018, CHROME, RIM, 6)
        if level < 2:
            body.tube([(s * 0.118, 0.43, 0.62), (s * 0.128, 0.69, 0.53)], 0.035, BLACK, TRIM, 8)
        body.tube([(s * 0.06, 0.30, -0.02), (s * 0.22, 0.31, -0.01)], 0.016, BLACK, TRIM, 6)
        body.tube([(s * 0.10, 0.62, 0.28), (s * 0.19, 0.42, 0.34), (s * 0.22, 0.40, 0.34)], 0.014, BLACK, TRIM, 6)

    seated = rider(level, (0, 0.935, 0.22), (0, 1.35, 0.01), (0.295, 1.07, -0.325), (0.19, 0.83, -0.20),
                   (0.20, 0.375, -0.02))
    nodes = {"body": Node(body), "steer": Node(steer, head), "rider": Node(seated),
             "wheel_f": Node(moto_wheel(front[0], 0.08, 0.229, level, 6), (0, front[0], front[1]), "steer"),
             "wheel_r": Node(moto_wheel(rear[0], 0.10, 0.229, level, 6, False), (0, rear[0], rear[1]))}
    return nodes


publish("moto_scooter", scooter, 1.75, {"radius": [0.242, 0.256], "head": [0.82, -0.46]})
publish("moto_street", street, 1.75, {"radius": [0.293, 0.309], "head": [0.90, -0.40]})
