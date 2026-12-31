# The taxi: a seven seat family car modelled after the reference sheet of the Spin.
#   Blender -b -P tools/vehicles/spin.py
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *  # noqa: E402,F403

HEIGHT = 1.682
NOSE, END = -2.208, 2.208
AXLE_F, AXLE_R = -1.306, 1.314
TRACK_F, TRACK_R = 1.506, 1.509
R = 0.33


def Z(px):
    """Along the side view of the sheet, whose nose is at the left."""
    return (px - 514) / 216.0


def Y(py):
    return (413 - py) / 216.0


def S(px, py):
    return (Z(px), Y(py))


def F(px, py):
    """The front view of the sheet: the left of the picture is the car's right."""
    return ((275 - px) / 227.0, (1217 - py) / 227.0)


def B(px, py):
    """The rear view."""
    return ((px - 750) / 232.0, (1217 - py) / 227.0)


def rect(f, x0, y0, x1, y1, r=8):
    a, b = f(x0, y0), f(x1, y1)
    k = abs(f(r, 0)[0] - f(0, 0)[0])
    return rounded(min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1]), k, 3)


HULL = Hull(
    NOSE, END,
    top=[(NOSE, Y(232)), (Z(45), Y(212)), (Z(75), Y(198)), (Z(140), Y(172)), (Z(225), Y(153)), (Z(285), Y(134)),
         (Z(345), Y(97)), (Z(400), Y(68)), (Z(470), Y(54)), (Z(600), Y(47)), (Z(760), Y(50)), (Z(870), Y(57)),
         (Z(925), Y(72)), (Z(950), Y(115)), (Z(968), Y(160)), (Z(982), Y(215)), (END, Y(262))],
    bottom=[(NOSE, Y(343)), (Z(55), Y(360)), (Z(150), Y(368)), (Z(300), Y(362)), (Z(730), Y(362)),
            (Z(880), Y(357)), (Z(960), Y(350)), (END, Y(338))],
    wide=[(NOSE, 0.66), (NOSE + 0.07, 0.75), (NOSE + 0.22, 0.815), (-1.45, 0.855), (-0.7, 0.8675), (0.9, 0.8675),
          (1.6, 0.855), (END - 0.2, 0.815), (END - 0.06, 0.77), (END, 0.69)],
    belt=[(NOSE, 0.80), (Z(170), 0.93), (Z(275), Y(175)), (Z(420), Y(167)), (Z(700), Y(162)), (Z(900), Y(137)),
          (END, Y(150))],
    roof_wide=[(NOSE, 0.55), (-1.2, 0.68), (-0.6, 0.66), (0.3, 0.655), (1.6, 0.63), (END, 0.66)],
    arches=[(AXLE_F, R - 0.005, 0.385), (AXLE_R, R - 0.005, 0.385)], shoulder=0.66)


def paint(z, y, n):
    if n.y < -0.55:
        return DARK, TRIM
    return WHITE, PAINT


# Windows of the side view.
WINDOWS = [
    [S(277, 172), S(330, 125), S(405, 76), S(455, 66), S(536, 63), S(534, 165)],
    [S(555, 63), S(735, 62), S(748, 100), S(757, 155), S(556, 163)],
    [S(752, 64), S(866, 70), S(893, 98), S(909, 133), S(882, 146), S(800, 153), S(786, 140)],
]
SURROUND = [S(268, 176), S(400, 68), S(470, 56), S(740, 55), S(870, 62), S(918, 134), S(884, 154), S(760, 162),
            S(540, 172), S(300, 180)]


def body(level):
    m = HULL.mesh(level, paint)
    skin = Skin(m)
    step = (0.13, 0.26, 0.6)[level]

    def draw(view, pts, colour, role=FIXED, lift=0.006):
        skin.draw(m, view, pts, colour, role, lift, step)

    for side in ("left", "right"):
        for w in WINDOWS:
            draw(side, w, (44, 62, 78), GLASS, 0.008)
        draw(side, [S(535, 62), S(556, 62), S(558, 166), S(533, 167)], BLACK, TRIM, 0.009)
        # Sill, wheel arches and the dark lower skirt.
        draw(side, [S(295, 345), S(728, 345), S(728, 362), S(295, 362)], DARK, TRIM, 0.006)
        # Headlamp and tail lamp, round the corners.
        draw(side, [S(58, 232), S(88, 210), S(168, 197), S(150, 212), S(105, 232), S(66, 245)], LAMP, HEAD, 0.012)
        draw(side, [S(906, 172), S(940, 166), S(978, 170), S(980, 213), S(928, 214), S(912, 195)], RED, TAIL, 0.012)
        if level == 2:
            continue
        for w in WINDOWS:
            skin.line(m, side, w + [w[0]], 0.022, BLACK, TRIM, 0.011, step)
        draw(side, [S(960, 215), S(982, 215), S(983, 228), S(962, 228)], (220, 224, 230), REVERSE, 0.012)
        # Shut lines of the doors.
        for line in ([S(305, 178), S(303, 260), S(318, 345)], [S(545, 172), S(540, 345)],
                     [S(764, 165), S(762, 220), S(742, 275), S(712, 318), S(712, 345)]):
            skin.line(m, side, line, 0.008, (90, 96, 106), FIXED, 0.009, step)
        skin.line(m, side, [S(150, 300), S(230, 272)], 0.006, (150, 156, 166), FIXED, 0.009, step)
        skin.line(m, side, [S(345, 312), S(540, 318), S(705, 300)], 0.008, (158, 164, 174), FIXED, 0.009, step)
        for x in (480, 727):
            draw(side, rounded(Z(x), Y(207), Z(x + 42), Y(194), 0.025, 3), (204, 208, 214), PAINT, 0.02)
        draw(side, rounded(Z(72), Y(333), Z(96), Y(303), 0.04, 3), LAMP, HEAD, 0.014)
    # The fuel door is on the right.
    if level == 0:
        circle = disc(Z(848), Y(232), 0.085, 18)
        skin.line(m, "right", circle + [circle[0]], 0.007, (90, 96, 106), FIXED, 0.009, step)

    # Windscreen and rear window.
    screen = [(-0.60, Y(72)), (0.60, Y(72)), (0.735, Y(150)), (-0.735, Y(150))]
    draw("top", [(Z(232), -0.71), (Z(232), 0.71), (Z(300), 0.69), (Z(392), 0.60), (Z(392), -0.60), (Z(300), -0.69)],
         (44, 62, 78), GLASS, 0.008)
    draw("rear", [B(618, 884), B(882, 884), B(903, 950), B(880, 968), B(620, 968), B(597, 950)], (44, 62, 78),
         GLASS, 0.008)
    if level < 2:
        skin.line(m, "top", [(Z(232), -0.71), (Z(232), 0.71), (Z(392), 0.60), (Z(392), -0.60), (Z(232), -0.71)],
                  0.035, BLACK, TRIM, 0.011, step)
    # Grille, lamps and intakes of the nose.
    draw("front", [F(170, 1032), F(380, 1032), F(386, 1052), F(372, 1092), F(348, 1096), F(202, 1096), F(178, 1092),
                   F(164, 1052)], BLACK, TRIM, 0.012)
    draw("front", [F(150, 1130), F(400, 1130), F(408, 1148), F(385, 1162), F(165, 1162), F(142, 1148)], BLACK, TRIM,
         0.012)
    for flip in (False, True):
        def G(px, py, flip=flip):
            x, y = F(px, py)
            return (-x, y) if flip else (x, y)

        draw("front", [G(84, 1006), G(136, 1020), G(170, 1038), G(162, 1068), G(98, 1062), G(84, 1042)], DARK, TRIM,
             0.012)
        draw("front", [G(90, 1018), G(130, 1028), G(150, 1038), G(146, 1052), G(102, 1048), G(92, 1038)], LAMP, HEAD,
             0.018)
        draw("front", [G(132, 1040), G(160, 1046), G(156, 1058), G(134, 1055)], AMBER, BLINK, 0.02)
        draw("front", [G(88, 1108), G(132, 1112), G(130, 1140), G(112, 1150), G(92, 1140)], BLACK, TRIM, 0.012)
        if level < 2:
            draw("front", disc(*G(110, 1128), 0.05, 12), LAMP, HEAD, 0.018)
    if level < 2:
        skin.line(m, "front", [F(168, 1044), F(382, 1044)], 0.014, CHROME, RIM, 0.018, step)
        skin.line(m, "front", [F(176, 1068), F(374, 1068)], 0.008, DARK, TRIM, 0.018, step)
        skin.line(m, "front", [F(186, 1082), F(364, 1082)], 0.008, DARK, TRIM, 0.018, step)
        draw("front", disc(*F(275, 1052), 0.055, 14), (214, 170, 62), FIXED, 0.022)
        draw("front", rect(F, 226, 1104, 326, 1138), (232, 234, 238), FIXED, 0.016)
        # Hood creases.
        for x in (0.42, -0.42):
            skin.line(m, "top", [(Z(70), x * 0.9), (Z(225), x * 1.25)], 0.008, (176, 182, 192), FIXED, 0.009, step)
    # Tail.
    for flip in (False, True):
        def H(px, py, flip=flip):
            x, y = B(px, py)
            return (-x, y) if flip else (x, y)

        draw("rear", [H(560, 982), H(590, 978), H(652, 996), H(655, 1024), H(600, 1030), H(562, 1028)], RED, TAIL,
             0.012)
        if level < 2:
            draw("rear", [H(578, 1004), H(636, 1008), H(636, 1018), H(578, 1018)], (226, 230, 236), REVERSE, 0.016)
        draw("rear", [H(578, 1132), H(622, 1132), H(622, 1141), H(578, 1141)], RED, TAIL, 0.012)
    draw("rear", [B(570, 1145), B(930, 1145), B(925, 1168), B(575, 1168)], DARK, TRIM, 0.008)
    if level < 2:
        draw("rear", rect(B, 697, 1018, 806, 1056), (232, 234, 238), FIXED, 0.012)
        skin.line(m, "rear", [B(630, 975), B(632, 1060), B(652, 1092), B(848, 1092), B(868, 1060), B(870, 975)],
                  0.007, (90, 96, 106), FIXED, 0.009, step)
        skin.line(m, "rear", [B(668, 958), B(755, 962)], 0.016, BLACK, TRIM, 0.016, step)
        draw("rear", disc(*B(752, 993), 0.048, 14), (214, 170, 62), FIXED, 0.016)
        skin.text(m, "rear", "SPIN", *B(634, 1064), 0.038, (110, 116, 126))
    # Third brake light.
    m.box((0, Y(62), Z(940)), (0.26, 0.028, 0.05), RED, TAIL)

    # Mirrors.
    for side in (-1, 1):
        m.tube([(side * 0.80, 1.19, Z(330)), (side * 0.90, 1.215, Z(345))], 0.035, DARK, TRIM, 6)
        m.box((side * 0.945, 1.232, Z(350)), (0.115, 0.155, 0.20), WHITE, PAINT, 0.05)
        m.box((side * 0.945, 1.232, Z(350) + 0.102), (0.085, 0.12, 0.006), (60, 80, 100), GLASS)
    if level < 2:
        for side in (-1, 1):
            path = [(side * 0.555, Y(66), Z(428)), (side * 0.56, Y(40), Z(470)), (side * 0.565, Y(33), Z(620)),
                    (side * 0.565, Y(34), Z(760)), (side * 0.56, Y(40), Z(850)), (side * 0.55, Y(60), Z(890))]
            m.tube(path, 0.022, BLACK, TRIM, 6)
        # Roof ribs.
        for x in (-0.36, -0.18, 0.18, 0.36):
            m.box((x, pchip(HULL.top, 0.5) - 0.004, 0.55), (0.035, 0.014, 1.7), WHITE, PAINT)
        m.box((0.16, 0.30, END - 0.10), (0.06, 0.05, 0.14), DARK, TRIM)
    return m


def sign(level):
    """The taxi sign, a part of its own: without it this is a family car."""
    m = Mesh()
    z = Z(500)
    roof = pchip(HULL.top, z)
    w, d = 0.21, 0.085
    low = [(x, roof - 0.02, z + dz) for x, dz in ((-w, -d), (w, -d), (w, d), (-w, d))]
    high = [(x, roof + 0.125, z + dz) for x, dz in ((-w * 0.78, -d * 0.55), (w * 0.78, -d * 0.55),
                                                     (w * 0.78, d * 0.55), (-w * 0.78, d * 0.55))]
    m.bridge(low, high, (246, 247, 249), FIXED)
    m.face(high, (246, 247, 249), FIXED, (0, 1, 0))
    skin = Skin(m)
    if level < 2:
        for view in ("front", "rear"):
            skin.text(m, view, "TAXI", 0.0, roof + 0.052, 0.068, (14, 112, 58), lift=0.004, bold=0.04)
    return m


def build(level):
    nodes = {"body": Node(body(level)), "sign": Node(sign(level))}
    hubs = {"fl": (-TRACK_F / 2, R, AXLE_F), "fr": (TRACK_F / 2, R, AXLE_F),
            "rl": (-TRACK_R / 2, R, AXLE_R), "rr": (TRACK_R / 2, R, AXLE_R)}
    tyre = wheel(R, 0.205, 0.215, level, spokes=10)
    for key, at in hubs.items():
        nodes["wheel_" + key] = Node(tyre, at)
    return nodes


publish("spin_taxi", build, HEIGHT)
