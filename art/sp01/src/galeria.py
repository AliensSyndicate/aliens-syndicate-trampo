"""Galeria do Sol | fachada principal voltada para -Y, medidas em metros."""
from math import cos, pi, sin

STONE = "edc687"
IVORY = "fff1c7"
SAND = "d19860"
CLAY = "a8573c"
BASE = "794338"
SHADOW = "503330"
IRON = "12363c"
BRASS = "e5a639"
PATINA = "36887c"
SEAM = "5aa698"
ROOF = "205759"
GLASS = ("256170", "428792", "307787", "235562")
LITES = ("eda23d", "ffc765", "6ec9b3", "d57545", "408e9d", "fdc455")


class Wall:
    """Sistema local de fachada. u cresce para a direita, d para fora."""
    def __init__(self, g, side, depth, xy=(0, 0)):
        self.g = g
        self.side = side
        self.cx, self.cy = xy
        self.dx, self.dy = ((1, 0), (0, 1), (-1, 0), (0, -1))[side]
        self.depth = depth

    def pt(self, u, z, d):
        return (self.cx + self.dx*u + self.dy*(d+self.depth),
                self.cy + self.dy*u - self.dx*(d+self.depth), z)

    def box(self, u, z, d, w, h, t, col):
        dims = (w, t, h) if self.side % 2 == 0 else (t, w, h)
        self.g.box(self.pt(u, z, d), dims, col)

    def face(self, points, d, col):
        self.g.quad([self.pt(x, z, d) for x, z in points], col)

    def rect(self, x, z, d, w, h, col):
        a, b = w/2, h/2
        self.face(((x-a, z-b), (x+a, z-b), (x+a, z+b), (x-a, z+b)), d, col)

    def ring(self, x, z, d, inner, outer, start, end, col):
        self.face([(x + r*cos(a), z + r*sin(a))
                   for a, r in [(start, inner), (start, outer),
                                (end, outer), (end, inner)]], d, col)


def _bay(f, x, pitch, index, front):
    """Caixilho alto, bandeira em leque, aduelas e porta de ferro."""
    r = pitch * 0.354
    spring = 9.30
    sill = 4.68
    h = spring - sill
    f.rect(x, (spring + sill)/2, 0.025, 2*r, h, IRON)
    # Vitrais com divisórias escuras formadas pelo fundo do vão.
    for i in range(5):
        u = x + (i-2)*2*r/5
        for j, (y, dy) in enumerate(((5.42, 1.30), (7.39, 2.43), (8.98, 0.49))):
            color = GLASS[(index+i+j) % 4] if j != 2 else LITES[(i+index) % 6]
            f.rect(u, y, 0.046, 2*r/5 - 0.095, dy, color)
    for s in (-1, 1):
        f.box(x+s*(r+0.15), (spring+sill)/2, 0.13, 0.32, h, 0.28, STONE)
        f.box(x+s*(r+0.15), spring-0.1, 0.17, 0.51, 0.23, 0.38, IVORY)
    # Vitral e moldura em planos diferentes, com intradorso de alvenaria.
    for k in range(12):
        a, b = pi*k/12, pi*(k+1)/12
        f.ring(x, spring, 0.025, 0.035, r+0.03, a, b, IRON)
        f.ring(x, spring, 0.046, r*0.32, r-0.075, a+0.021, b-0.021,
               LITES[min(k, 11-k)])
        f.ring(x, spring, 0.056, 0.035, r*0.27, a, b, BRASS)
        f.ring(x, spring, 0.275, r, r+0.33, a, b, IVORY if k%3 else STONE)
        aa, bb = x+r*cos(a), x+r*cos(b)
        za, zb = spring+r*sin(a), spring+r*sin(b)
        f.g.quad([f.pt(aa, za, 0.275), f.pt(bb, zb, 0.275),
                  f.pt(bb, zb, 0.02), f.pt(aa, za, 0.02)], SAND)
    f.box(x, spring+r+0.145, 0.19, 0.42, 0.56, 0.42, IVORY)
    f.box(x, sill-0.11, 0.19, 2*r+0.90, 0.23, 0.44, IVORY)
    f.rect(x, 1.93, 0.185, 2*r+0.25, 3.86, IRON)
    for i in range(4):
        u = x + (i-1.5)*r/2
        f.rect(u, 1.71, 0.204, r/2-0.08, 2.39, GLASS[(i+index+3) % 4])
        f.rect(u, 3.30, 0.205, r/2-0.08, 0.56, "e8af62")
    if front:
        _stall(f, x, index, r)


def _stall(f, x, idx, r):
    # Lona listrada, bambinela e três caixotes com pirâmides de frutas.
    w = 2*r + 0.72
    for i in range(9):
        a = x + w*(i/9-0.5)
        b = a + w/9
        shade = IVORY if i % 2 else "147366"
        f.g.quad([f.pt(a, 3.03, 1.26), f.pt(b, 3.03, 1.26),
                  f.pt(b, 3.83, 0.20), f.pt(a, 3.83, 0.20)], shade)
        f.rect((a+b)/2, 2.90, 1.26, w/9, 0.26, shade)
    f.box(x, 0.53, 0.79, 3.46, 1.06, 0.84, "76412b")
    f.box(x, 1.05, 0.79, 3.54, 0.12, 0.95, "e5ac65")
    for i in range(3):
        u = x + (i-1)*1.14
        f.rect(u, 0.52, 1.23, 1.05, 0.77, "b6683a")
        f.rect(u, 0.62, 1.24, 0.49, 0.24, "fff2bf")
        fruit = ("ffb322", "b1cc47", "eb4332", "f58916")[(i+idx) % 4]
        for j in range(4):
            at = u+(j-1.5)*0.255
            # Pencas facetadas de cada fruta. Uma fileira alta ao fundo.
            for depth, height in ((0.99, 1.23), (0.68, 1.41)):
                for k in range(5):
                    a, b = 2*pi*k/5, 2*pi*(k+1)/5
                    p = [(at + r*cos(t), height+z, depth+r*sin(t))
                         for t, r, z in ((a,0.055,-0.12), (b,0.055,-0.12),
                                         (b,0.137,0), (a,0.137,0),
                                         (a,0.053,0.123), (b,0.053,0.123))]
                    for order in ((3,2,1,0), (4,5,2,3)):
                        f.g.quad([f.pt(*p[q]) for q in order], fruit)
                f.g.quad([f.pt(at+du,height+0.123,depth+dv)
                          for du,dv in ((-0.048,0.048), (0.048,0.048),
                                        (0.048,-0.048), (-0.048,-0.048))], fruit)


def _facade(g, side, width, depth, n):
    f = Wall(g, side, depth)
    pitch = (width-1.1)/n
    for i in range(n):
        if side == 0 and i == n//2:
            continue
        _bay(f, pitch*(i-(n-1)/2), pitch, i, side==0)
    for i in range(n+1):
        x = (i-n/2)*pitch
        f.box(x, 6.05, 0.155, 0.63, 12.10, 0.36, STONE)
        f.box(x, 0.62, 0.245, 0.84, 1.24, 0.50, BASE)
        f.box(x, 11.92, 0.225, 0.90, 0.39, 0.52, IVORY)
    for z, h, t, color in [(4.15, 0.28, 0.48, STONE), (12.20, 0.18, 0.57, IVORY),
                            (12.63, 0.28, 0.47, SAND), (12.92, 0.24, 0.72, IVORY)]:
        f.box(0, z, t/2-0.03, width+0.04, h, t, color)


def _roof(g):
    # Telhado em quatro águas sobre planta retangular, com lanternim.
    for z0, z1, a, b, c, d in [(13, 16.45, 14.7, 9.68, 11.7, 3.0),
                                (17.69, 18.83, 11.91, 3.24, 9.85, 0.14)]:
        for s in [-1, 1]:
            g.quad([(-s*a,-s*b,z0), (s*a,-s*b,z0),
                    (s*c,-s*d,z1), (-s*c,-s*d,z1)], PATINA)
            g.quad([(s*a,-s*b,z0), (s*a,s*b,z0),
                    (s*c,s*d,z1), (s*c,-s*d,z1)], ROOF)
            for i in range(-9, 10):
                x = i*1.07
                g.quad([(x-s*0.035,-s*b,z0+0.025), (x+s*0.035,-s*b,z0+0.025),
                        (x+s*0.035,-s*d,z1+0.025), (x-s*0.035,-s*d,z1+0.025)], SEAM)
    g.box((0, 0, 17.03), (23.4, 6.0, 1.22), IRON)
    for side in (0, 2):
        f = Wall(g, side, 3.0)
        for j in range(-10, 11):
            f.rect(j*1.09, 17.04, 0.02, 0.98, 0.94, GLASS[(j+1)%4])
    g.box((0, 0, 17.68), (23.81, 6.48, 0.16), ROOF)
    g.box((0, 0, 18.85), (19.74, 0.32, 0.16), SEAM)


def _clock(f):
    z = 16.75
    for k in range(24):
        a, b = k*pi/12, (k+1)*pi/12
        f.ring(0, z, 0.08, 0.02, 1.82, a, b, IVORY)
        f.ring(0, z, 0.10, 1.82, 2.04, a, b, IRON)
        f.ring(0, z, 0.12, 2.04, 2.15, a, b, BRASS)
        if k%2==0:
            f.ring(0, z, 0.14, 1.41, 1.72, a-0.043, a+0.043, IRON)
    for angle, length, thick, depth in [(pi/6, 1.29, 0.07, 0.165), (pi*0.84, 1.03, 0.11, 0.18)]:
        f.face([(r*cos(angle)-t*sin(angle), z+r*sin(angle)+t*cos(angle))
                for r,t in [(-0.18,-thick), (length,-thick),
                            (length,thick), (-0.18,thick)]], depth, IRON)


def _tower(g):
    y = -6.86
    g.box((0, y, 9.39), (5.74, 5.74, 20.78), STONE)
    for z,w,h,col in [(12.12,6.05,0.24,CLAY), (13.15,6.18,0.29,IVORY),
                      (19.41,6.13,0.18,CLAY), (19.74,6.28,0.32,IVORY)]:
        g.box((0,y,z), (w,w,h), col)
    for i in range(4):
        f = Wall(g, i, 2.87, (0,y))
        if i!=2:
            _clock(f)
        else:
            for x in (-1.7, -0.85, 0.0, 0.85, 1.7):
                f.rect(x, 18.68, 0.08, 0.56, 0.92, ROOF)
        for s in [-1, 1]:
            f.box(s*2.50, 16.3, 0.083, 0.27, 6.01, 0.22, IVORY)
    f = Wall(g, 0, 2.87, (0,y))
    f.rect(0, 5.92, 0.05, 4.59, 11.84, IRON)
    for s in [-1, 1]:
        f.box(s*2.54, 6.01, 0.19, 0.48, 12.02, 0.42, IVORY)
        f.box(s*2.54, 0.7, 0.2, 0.58, 1.4, 0.51, BASE)
    for i in range(6):
        x = (i-2.5)*0.73
        f.rect(x, 2.36, 0.08, 0.63, 4.49, GLASS[(i+2)%4])
        f.rect(x, 8.89, 0.08, 0.63, 5.31, LITES[i])
    f.box(0, 5.49, 0.30, 5.76, 1.18, 0.46, ROOF)
    f.box(0, 4.83, 0.46, 6.13, 0.17, 1.14, BRASS)
    g.text("GALERIA DO SOL", f.pt(0, 5.51, 0.56), 5.25, 0.60, IVORY)
    for i in range(4):
        f = Wall(g, i, 0, (0,y))
        g.quad([f.pt(-3.19,19.9,3.19), f.pt(3.19,19.9,3.19),
                f.pt(0.73,22.98,0.73), f.pt(-0.73,22.98,0.73)], PATINA if i%2==0 else ROOF)
    g.box((0,y,23.05), (1.53,1.53,0.2), SEAM)
    g.cyl((0,y,23.51), 0.35, 0.75, BRASS, sides=8)
    g.cyl((0,y,24.35), 0.08, 1.30, BRASS, sides=8)


def build(g):
    g.box((0, 0, 6.0), (29, 19, 14), CLAY)
    g.box((0, 0, 1.47), (29.13, 19.13, 4.94), BASE)
    for i in range(4):
        if i%2:
            _facade(g, i, 19, 14.5, 3)
        else:
            _facade(g, i, 29, 9.5, 5)
    _roof(g)
    _tower(g)
