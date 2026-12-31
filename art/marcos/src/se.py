"""Catedral da Sé no estilo das referências (2026-12-31): pedra bege, telhados e cúpula de
cobre verde, duas torres com sinos, rosácea, portal, contrafortes.
  python3 art/marcos/src/se.py
Escreve art/marcos/se.json, em metros, frente para +Z, y para cima. O lote é de 36 x 40 m
(world/city_plan.gd) e o y=0 é o nível da rua, no pé da escada."""
import json, math
from pathlib import Path

LISO, GLASS, PEDRA = 0, 1, 22
STONE, TRIM, SHADE, BASE = 'f0dcc0', 'fbeed4', 'd3b99c', 'dcc5a8'
GREEN, GREEN_D, GREEN_L = '72c49c', '4c9c7c', 'a0ddbc'
WINDOW, WINDOW_L, DOOR, GOLD, BELL, DARK = '31486e', '5a78a8', '6a4128', 'e3bb52', '9a7b3a', '3a2f2c'

points, index, tris, tones, palette = [], {}, [], [], {}

def tri(a, b, c, colour, kind, out):
    """Um triângulo cuja frente olha para `out` (ordem anti-horária vista de fora)."""
    u = [b[i] - a[i] for i in range(3)]; v = [c[i] - a[i] for i in range(3)]
    n = (u[1]*v[2] - u[2]*v[1], u[2]*v[0] - u[0]*v[2], u[0]*v[1] - u[1]*v[0])
    if sum(x*x for x in n) < 1e-10: return
    if sum(n[i]*out[i] for i in range(3)) < 0: b, c = c, b
    for p in (a, b, c):
        key = tuple(round(x, 3) for x in p)
        if key not in index: index[key] = len(points) // 3; points.extend(key)
        tris.append(index[key])
    tones.append(palette.setdefault((colour, kind), len(palette)))

def quad(a, b, c, d, colour, kind, out):
    tri(a, b, c, colour, kind, out); tri(a, c, d, colour, kind, out)

def box(x0, x1, y0, y1, z0, z1, colour=STONE, kind=PEDRA, bottom=False):
    P = lambda x, y, z: (x, y, z)
    quad(P(x0,y0,z1), P(x1,y0,z1), P(x1,y1,z1), P(x0,y1,z1), colour, kind, (0,0,1))
    quad(P(x1,y0,z0), P(x0,y0,z0), P(x0,y1,z0), P(x1,y1,z0), colour, kind, (0,0,-1))
    quad(P(x1,y0,z1), P(x1,y0,z0), P(x1,y1,z0), P(x1,y1,z1), colour, kind, (1,0,0))
    quad(P(x0,y0,z0), P(x0,y0,z1), P(x0,y1,z1), P(x0,y1,z0), colour, kind, (-1,0,0))
    quad(P(x0,y1,z1), P(x1,y1,z1), P(x1,y1,z0), P(x0,y1,z0), colour, kind, (0,1,0))
    if bottom: quad(P(x0,y0,z0), P(x1,y0,z0), P(x1,y0,z1), P(x0,y0,z1), colour, kind, (0,-1,0))

def ring(x, z, r, y, n, turn=None):
    turn = math.pi / n if turn is None else turn
    return [(x + r*math.sin(turn + i*math.tau/n), y, z + r*math.cos(turn + i*math.tau/n)) for i in range(n)]

def frustum(x, z, r0, r1, y0, y1, n, colour, kind=LISO, turn=None, cap=True):
    a, b = ring(x, z, r0, y0, n, turn), ring(x, z, r1, y1, n, turn)
    for i in range(n):
        j = (i + 1) % n
        mid = [(a[i][k] + a[j][k]) / 2 for k in range(3)]
        out = (mid[0] - x, (r0 - r1) / max(y1 - y0, .01) * max(r0, .01), mid[2] - z)
        quad(a[i], a[j], b[j], b[i], colour, kind, out)
    if cap and r1 > .01:
        for i in range(1, n - 1): tri(b[0], b[i], b[i+1], colour, kind, (0,1,0))

def cross(x, y, z, size=1.0):
    box(x-.09*size, x+.09*size, y, y+1.6*size, z-.09*size, z+.09*size, GOLD, LISO)
    box(x-.5*size, x+.5*size, y+.95*size, y+1.13*size, z-.08*size, z+.08*size, GOLD, LISO, True)

def pinnacle(x, y, z, size=1.0, high=1.0):
    frustum(x, z, .55*size, .55*size, y, y+1.3*size*high, 4, TRIM, PEDRA)
    frustum(x, z, .72*size, .72*size, y+1.3*size*high, y+1.55*size*high, 4, STONE, PEDRA)
    frustum(x, z, .5*size, 0, y+1.55*size*high, y+3.4*size*high, 4, TRIM, LISO)
    frustum(x, z, .14*size, .14*size, y+3.2*size*high, y+3.6*size*high, 4, TRIM, LISO)

def frame_of(face, x, z):
    """Coordenadas de uma parede: (a, y, avanço) -> mundo. face: '+z','-z','+x','-x'."""
    if face == '+z': return (lambda a, y, d: (x+a, y, z+d)), (0,0,1)
    if face == '-z': return (lambda a, y, d: (x-a, y, z-d)), (0,0,-1)
    if face == '+x': return (lambda a, y, d: (x+d, y, z-a)), (1,0,0)
    return (lambda a, y, d: (x-d, y, z+a)), (-1,0,0)

def arch_line(w, h, n=5):
    """Contorno de um arco ogival, da base esquerda à base direita."""
    half, spring = w/2, h - w*.75
    R = w*.8125  # arco que chega à ponta a 0,75 w acima do arranque
    left = []
    for i in range(n+1):
        cx = -half + R
        a1 = math.pi - math.asin(min(1.0, w*.75/R))
        a = math.pi + (a1 - math.pi)*i/n
        left.append((cx + R*math.cos(a), spring + R*math.sin(a)))
    pts = [(-half, 0)] + left[:-1] + [(0, h)]
    return pts + [(-a, y) for a, y in reversed(pts[:-1])]

def fill(F, out, line, y, d, colour, kind):
    base = [F(a, y+b, d) for a, b in line]
    for i in range(1, len(base)-1): tri(base[0], base[i], base[i+1], colour, kind, out)

def band(F, out, inner, y, grow, d0, d1, colour=TRIM, kind=LISO):
    """Moldura em volta de um arco: frente em d1 e lados até d0."""
    half = max(abs(a) for a, _ in inner); high = max(b for _, b in inner)
    outer = [(a*(half+grow)/half, b*(high+grow)/high) for a, b in inner]
    for i in range(len(inner)-1):
        a, b, c, e = inner[i], inner[i+1], outer[i+1], outer[i]
        quad(F(a[0],y+a[1],d1), F(b[0],y+b[1],d1), F(c[0],y+c[1],d1), F(e[0],y+e[1],d1), colour, kind, out)
        mid = F((c[0]+e[0])/2, y+(c[1]+e[1])/2, 0); centre = F(0, y+high*.45, 0)
        quad(F(e[0],y+e[1],d0), F(c[0],y+c[1],d0), F(c[0],y+c[1],d1), F(e[0],y+e[1],d1), colour, kind,
             tuple(mid[k]-centre[k] for k in range(3)))

def window(face, x, y, z, w, h, mullion=True, sill=True, glass=WINDOW):
    F, out = frame_of(face, x, z)
    line = arch_line(w, h)
    fill(F, out, line, y, .05, glass, GLASS)
    band(F, out, line, y, .24, 0, .3)
    if mullion:
        for a, b, c, e in [(-.055, .055, 0, h - w*.35)] + [(-w/2, w/2, h*.42, h*.42+.1)]:
            quad(F(a,y+c,.12), F(b,y+c,.12), F(b,y+e,.12), F(a,y+e,.12), TRIM, LISO, out)
    if sill:
        quad(F(-w/2-.3,y-.25,.4), F(w/2+.3,y-.25,.4), F(w/2+.3,y,.4), F(-w/2-.3,y,.4), TRIM, LISO, out)
        quad(F(-w/2-.3,y,.4), F(w/2+.3,y,.4), F(w/2+.3,y,0), F(-w/2-.3,y,0), TRIM, LISO, (0,1,0))

def disc(F, out, y, r0, r1, d, colour, kind, n=20):
    P = lambda r, i: F(r*math.cos(i*math.tau/n), y + r*math.sin(i*math.tau/n), d)
    for i in range(n):
        if r0 <= 0: tri(F(0,y,d), P(r1,i), P(r1,i+1), colour, kind, out)
        else: quad(P(r0,i), P(r1,i), P(r1,i+1), P(r0,i+1), colour, kind, out)

def rose(x, y, z, r):
    F, out = frame_of('+z', x, z)
    disc(F, out, y, 0, r, .1, WINDOW, GLASS)
    disc(F, out, y, r, r+.55, .4, TRIM, LISO)
    disc(F, out, y, r+.55, r+.8, .25, SHADE, LISO)
    for i in range(12):
        a = i*math.tau/12
        c, s = math.cos(a), math.sin(a)
        P = lambda rr, side: F(rr*c - side*s, y + rr*s + side*c, .2)
        quad(P(r*.22,-.07), P(r,-.07), P(r,.07), P(r*.22,.07), TRIM, LISO, out)
        b = a + math.pi/12
        dot = lambda da, rr: F(r*.72*math.cos(b) + rr*math.cos(da), y + r*.72*math.sin(b) + rr*math.sin(da), .17)
        for k in range(6): tri(dot(0,0), dot(k*math.tau/6,r*.1), dot((k+1)*math.tau/6,r*.1), WINDOW_L, GLASS, out)
    disc(F, out, y, r*.55, r*.62, .2, TRIM, LISO)
    disc(F, out, y, 0, r*.24, .24, TRIM, LISO, 10)

def gable(x, z, half, y0, y1, depth, colour=STONE, coping=TRIM):
    """Frontão triangular virado para +z, com cimalha."""
    tri((x-half,y0,z), (x+half,y0,z), (x,y1,z), colour, PEDRA, (0,0,1))
    for s in (-1, 1):
        a, b = (x+s*half, y0, z), (x, y1, z)
        quad((a[0],a[1],z+.35), (b[0],b[1],z+.35), (b[0],b[1]+.45,z+.35), (a[0]+s*.25,a[1]+.45,z+.35), coping, LISO, (0,0,1))
        quad((a[0]+s*.25,a[1]+.45,z+.35), (b[0],b[1]+.45,z+.35), (b[0],b[1]+.45,z-depth), (a[0]+s*.25,a[1]+.45,z-depth), coping, LISO, (s,1,0))
        quad((a[0],a[1],z+.35), (b[0],b[1],z+.35), (b[0],b[1],z), (a[0],a[1],z), coping, LISO, (-s,-1,0))

def statue(x, y, z, size=1.0):
    frustum(x, z, .3*size, .18*size, y, y+1.25*size, 6, TRIM, LISO)
    frustum(x, z, .17*size, .12*size, y+1.25*size, y+1.62*size, 6, TRIM, LISO)

# --- o embasamento e a escadaria ----------------------------------------------
# O pé da escada fica no nível da rua (world/roads/landmarks.gd assenta o y=0 no terreno da
# frente). O terreno sobe para os fundos até quase a altura do piso, então o embasamento é
# reto e só aparece inteiro na frente.
H = 2.4                       # piso da igreja
FRONT = 14.0                  # plano da fachada
STEPS, Z0, Z1, WIDE = 12, FRONT+1.5, 20.5, 9.6
BACK = -23.0
box(-18.0, 18.0, -1.0, .06, BACK, Z1, 'c7a6a8')
box(-17.6, 17.6, -1.0, 1.0, -22.6, FRONT+1.6, BASE)
box(-17.2, 17.2, 1.0, H, -22.2, FRONT+1.4, BASE)
box(-17.4, 17.4, H-.2, H+.05, -22.4, FRONT+1.5, TRIM, LISO)
run = (Z1-Z0)/STEPS
for i in range(STEPS):
    top = H*(STEPS-i)/STEPS
    box(-WIDE, WIDE, -1.0, top, Z0+run*i, Z0+run*(i+1), TRIM if i % 2 else STONE, LISO)
# as muretas dos lados da escada, com pilaretes e corrimão
for s in (-1, 1):
    x = s*(WIDE+.55)
    for i in range(STEPS):
        foot = H*(1-(i+.5)/STEPS)
        z = Z0+run*(i+.5)
        box(x-.5, x+.5, -1.0, foot+.28, z-run/2, z+run/2, BASE)
        box(x-.14, x+.14, foot+.28, foot+.95, z-.11, z+.11, TRIM, LISO)
        box(x-.3, x+.3, foot+.95, foot+1.15, z-run/2, z+run/2, TRIM, LISO)
    box(x-.6, x+.6, -1.0, 1.5, Z1-.5, Z1+.4, STONE)
    box(x-.7, x+.7, 1.5, 1.75, Z1-.6, Z1+.5, TRIM, LISO)
    box(x-.6, x+.6, H, H+1.3, Z0-.7, Z0+.2, STONE)
    box(x-.7, x+.7, H+1.3, H+1.55, Z0-.8, Z0+.3, TRIM, LISO)

# --- as torres -----------------------------------------------------------------
TW, TZ = 3.1, FRONT - 3.1
for s in (-1, 1):
    x = s*9.3
    box(x-TW, x+TW, H, 24.0, TZ-TW, TZ+TW)
    for y, deep in [(H, .35), (10.6, .3), (18.0, .3), (23.6, .5)]:
        box(x-TW-deep, x+TW+deep, y, y+.55, TZ-TW-deep, TZ+TW+deep, TRIM, LISO)
    # contrafortes dos cantos, em degraus
    for cx in (-1, 1):
        for cz in (-1, 1):
            px, pz = x+cx*TW, TZ+cz*TW
            box(px-.55, px+.55, H, 11, pz-.55, pz+.55, STONE)
            box(px-.45, px+.45, 11, 18.4, pz-.45, pz+.45, STONE)
            box(px-.36, px+.36, 18.4, 24.2, pz-.36, pz+.36, STONE)
            pinnacle(px, 24.0, pz, .9, 1.15)
    window('+z', x, 12.0, TZ+TW, 1.9, 5.2)
    window('+z', x, 19.3, TZ+TW, 1.7, 3.6, False)
    window(('+x' if s > 0 else '-x'), x+s*TW, 12.0, TZ, 1.9, 5.2)
    window(('+x' if s > 0 else '-x'), x+s*TW, 4.4, TZ, 1.7, 4.6)
    window(('+x' if s > 0 else '-x'), x+s*TW, 19.3, TZ, 1.7, 3.6, False)
    # porta lateral
    F, out = frame_of('+z', x, TZ+TW)
    door = arch_line(2.6, 5.4)
    fill(F, out, door, H, .08, DOOR, LISO)
    band(F, out, door, H, .35, 0, .5, SHADE)
    band(F, out, arch_line(3.3, 5.75), H, .35, 0, .3)
    gable(x, TZ+TW+.45, 2.1, H+5.9, H+8.4, .4)
    # o campanário, aberto, com o sino
    base, top = 24.0, 32.0
    for cx in (-1, 1):
        for cz in (-1, 1):
            box(x+cx*2.45-.5, x+cx*2.45+.5, base, top, TZ+cz*2.45-.5, TZ+cz*2.45+.5)
    box(x-2.95, x+2.95, top-1.5, top, TZ-2.95, TZ+2.95)
    box(x-3.3, x+3.3, top, top+.55, TZ-3.3, TZ+3.3, TRIM, LISO)
    box(x-2.9, x+2.9, base, base+1.2, TZ-2.9, TZ+2.9)
    box(x-.18, x+.18, base+1.2, top-1.5, TZ-.18, TZ+.18, DARK, LISO)
    frustum(x, TZ, 1.15, .55, 26.0, 28.0, 10, BELL)
    frustum(x, TZ, .55, .15, 28.0, 28.7, 10, BELL)
    for face, fx, fz in [('+z', x, TZ+2.95), ('-z', x, TZ-2.95), ('+x', x+2.95, TZ), ('-x', x-2.95, TZ)]:
        F, out = frame_of(face, fx, fz)
        for a in (-.98, .98):
            line = [(p+a, q) for p, q in arch_line(1.75, 5.1)]
            for i in range(len(line)-1):
                quad(F(line[i][0], 25.3+line[i][1], .05), F(line[i+1][0], 25.3+line[i+1][1], .05),
                     F(line[i+1][0]*1.0, 25.5+line[i+1][1], .2), F(line[i][0], 25.5+line[i][1], .2), TRIM, LISO, out)
        box_a, box_b = F(-.12, 25.2, -.1), F(.12, 30.4, .2)
        box(min(box_a[0],box_b[0]), max(box_a[0],box_b[0]), 25.2, 30.4, min(box_a[2],box_b[2]), max(box_a[2],box_b[2]), TRIM, LISO)
    # frontões em cada face e a flecha verde
    gable(x, TZ+2.95, 2.5, top+.55, top+4.2, .4)
    for cx in (-1, 1):
        for cz in (-1, 1):
            pinnacle(x+cx*2.85, top+.55, TZ+cz*2.85, 1.0, 1.25)
    frustum(x, TZ, 3.0, 2.5, top+.55, top+2.0, 8, GREEN_D)
    frustum(x, TZ, 2.5, .12, top+2.0, 47.0, 8, GREEN, cap=False)
    for i, a in enumerate(ring(x, TZ, 2.55, top+2.0, 8)):
        # nervuras claras da flecha
        t = (x, 47.05, TZ); d = ((a[0]-x)*.05, 0, (a[2]-TZ)*.05)
        side = (-(a[2]-TZ)*.035, 0, (a[0]-x)*.035)
        quad((a[0]-side[0]+d[0], a[1], a[2]-side[2]+d[2]), (a[0]+side[0]+d[0], a[1], a[2]+side[2]+d[2]), t, t, GREEN_L, LISO, (a[0]-x, .3, a[2]-TZ))
    frustum(x, TZ, .35, .35, 46.6, 47.2, 8, GOLD)
    cross(x, 47.2, TZ, 1.35)

# --- o corpo central da fachada -------------------------------------------------
box(-6.2, 6.2, H, 22.0, 7.0, FRONT-.6)
for y, deep in [(10.6, .25), (21.6, .4)]:
    box(-6.2, 6.2, y, y+.55, FRONT-.6, FRONT-.6+deep, TRIM, LISO)
gable(0, FRONT-.6, 6.2, 22.0, 29.2, 1.0)
cross(0, 29.5, FRONT-.4, 1.2)
for s in (-1, 1):
    pinnacle(s*5.9, 22.0, FRONT-.5, 1.0, 1.3)
    for k in (1, 2):
        pinnacle(s*(6.2 - k*2.1), 22.2 + k*2.4, FRONT-.55, .45)
F, out = frame_of('+z', 0, FRONT-.6)
for i, (w, h, d, col) in enumerate([(7.2, 9.8, .25, TRIM), (6.0, 8.8, .55, SHADE), (4.8, 7.8, .85, TRIM)]):
    band(F, out, arch_line(w, h, 8), H, .5, 0, d, col)
fill(F, out, arch_line(4.8, 7.8, 8), H, .12, SHADE, LISO)
# tímpano e portas
for a, b in [(-2.2, -.12), (.12, 2.2)]:
    quad(F(a,H,.2), F(b,H,.2), F(b,H+4.3,.2), F(a,H+4.3,.2), DOOR, LISO, out)
    for y in (H+.5, H+2.4):
        quad(F(a+.35,y,.24), F(b-.35,y,.24), F(b-.35,y+1.4,.24), F(a+.35,y+1.4,.24), '7d5033', LISO, out)
quad(F(-2.4,H+4.3,.5), F(2.4,H+4.3,.5), F(2.4,H+4.75,.5), F(-2.4,H+4.75,.5), TRIM, LISO, out)
for i in range(-2, 3):
    statue(i*.8, H+4.8, FRONT-.25, .8 if i else 1.2)
gable(0, FRONT+.15, 4.2, H+9.4, H+13.2, .5)
cross(0, H+13.4, FRONT+.35, .7)
rose(0, 18.2, FRONT-.6, 2.7)
# nichos com santos ao lado do portal e galeria acima
for s in (-1, 1):
    for y in (3.6, 6.6):
        window('+z', s*5.1, y, FRONT-.6, .95, 2.4, False, True, SHADE)
        statue(s*5.1, y, FRONT-.35, .95)
    for y in (12.6,):
        window('+z', s*4.7, y, FRONT-.6, 1.2, 4.4, True)
for i in range(-5, 6):
    window('+z', i*1.02, 22.3, FRONT-.6, .5, 1.3, False, False)

# --- a nave e as naves laterais -------------------------------------------------
NZ0, NZ1, NH, RIDGE, AH = -8.0, 7.8, 19.0, 26.0, 11.0
box(-7.2, 7.2, H, NH, NZ0, NZ1)
for s in (-1, 1):
    box(min(s*12.6,s*7.2), max(s*12.6,s*7.2), H, AH, NZ0, NZ1)
    box(min(s*12.95,s*7.2), max(s*12.95,s*7.2), AH-.2, AH+.3, NZ0, NZ1, TRIM, LISO)
    box(min(s*7.55,s*6.9), max(s*7.55,s*6.9), NH-.3, NH+.3, NZ0, NZ1+.3, TRIM, LISO)
    # telhados verdes
    quad((s*12.8, AH+.3, NZ1), (s*12.8, AH+.3, NZ0), (s*7.2, AH+2.6, NZ0), (s*7.2, AH+2.6, NZ1), GREEN, LISO, (s,1.6,0))
    quad((s*7.7, NH+.25, NZ1+.3), (s*7.7, NH+.25, NZ0), (0, RIDGE, NZ0), (0, RIDGE, NZ1+.3), GREEN, LISO, (s,1,0))
    for k in range(9):
        z = NZ0 + (NZ1-NZ0)*(k+.5)/9
        quad((s*7.72, NH+.33, z+.09), (s*7.72, NH+.33, z-.09), (0, RIDGE+.08, z-.09), (0, RIDGE+.08, z+.09), GREEN_D, LISO, (s,1,0))
    bays = 4
    face = '+x' if s > 0 else '-x'
    for k in range(bays+1):
        z = NZ0 + .5 + (NZ1-NZ0-1.0)*k/bays
        box(min(s*14.0,s*12.6), max(s*14.0,s*12.6), H, 8.0, z-.5, z+.5)
        box(min(s*13.6,s*12.6), max(s*13.6,s*12.6), 8.0, 12.4, z-.42, z+.42)
        box(min(s*14.15,s*12.6), max(s*14.15,s*12.6), 7.8, 8.15, z-.6, z+.6, TRIM, LISO)
        pinnacle(s*13.1, 12.4, z, .95, 1.1)
        # arcobotante até a parede da nave
        a, b = (s*13.0, 13.4), (s*7.2, 17.4)
        for dz, o in ((.2, 1), (-.2, -1)):
            quad((a[0],a[1],z+dz), (b[0],b[1],z+dz), (b[0],b[1]+.7,z+dz), (a[0],a[1]+.7,z+dz), STONE, PEDRA, (0,0,o))
        quad((a[0],a[1]+.7,z+.2), (b[0],b[1]+.7,z+.2), (b[0],b[1]+.7,z-.2), (a[0],a[1]+.7,z-.2), TRIM, LISO, (s,2,0))
        quad((a[0],a[1],z+.2), (b[0],b[1],z+.2), (b[0],b[1],z-.2), (a[0],a[1],z-.2), SHADE, LISO, (-s,-2,0))
        box(min(s*7.65,s*7.2), max(s*7.65,s*7.2), AH, NH, z-.35, z+.35)
        pinnacle(s*7.35, NH+.2, z, .7)
    for k in range(bays):
        z = NZ0 + .5 + (NZ1-NZ0-1.0)*(k+.5)/bays
        window(face, s*12.6, 3.8, z, 2.0, 6.0)
        window(face, s*7.2, 13.6, z, 1.9, 4.8)

# --- o transepto ---------------------------------------------------------------
TZ0, TZ1 = -16.0, -8.0
box(-15.6, 15.6, H, NH, TZ0, TZ1)
box(-15.95, 15.95, NH-.3, NH+.3, TZ0-.35, TZ1+.35, TRIM, LISO)
for s in (-1, 1):
    face = '+x' if s > 0 else '-x'
    quad((s*15.9, NH+.3, TZ0), (s*15.9, NH+.3, TZ1), (s*15.9, 25.0, (TZ0+TZ1)/2), (s*15.9, 25.0, (TZ0+TZ1)/2), STONE, PEDRA, (s,0,0))
    for zz, o in ((TZ1+.3, 1), (TZ0-.3, -1)):
        quad((s*16.1, NH+.25, zz), (s*5, NH+.25, zz), (s*5, 25.2, (TZ0+TZ1)/2), (s*16.1, 25.2, (TZ0+TZ1)/2), GREEN, LISO, (0,1,o))
    window(face, s*15.6, 7.0, -12, 3.0, 9.0)
    for z in (TZ0+.2, TZ1-.2):
        box(min(s*16.4,s*15), max(s*16.4,s*15), H, NH, z-.55, z+.55)
        pinnacle(s*15.9, NH+.3, z, 1.1, 1.2)
    cross(s*15.9, 25.1, -12, .9)
    for x in (13.0,):
        window('+z', s*x, 12.0, TZ1, 1.7, 4.8)

# --- a abside ------------------------------------------------------------------
for x, z, r, high in [(0, -16.5, 6.2, 17.0)]:
    frustum(x, z, r, r, H, high, 10, STONE, PEDRA)
    frustum(x, z, r+.35, r+.35, high-.2, high+.35, 10, TRIM)
    frustum(x, z, r+.1, 0, high+.3, high+6.0, 10, GREEN, cap=False)
    for i, p in enumerate(ring(x, z, r+.25, H, 10)):
        if p[2] > z-.5: continue
        box(p[0]-.38, p[0]+.38, H, high+.2, p[2]-.38, p[2]+.38)
        pinnacle(p[0], high+.2, p[2], .8)
    for face, fx, fz in [('-z', 0, z - r*math.cos(math.pi/10)-.02)]:
        window(face, fx, 6.0, fz, 1.6, 7.6)
for s in (-1, 1):
    # capelas baixas ao lado da abside
    frustum(s*10.5, -17.5, 4.0, 4.0, H, 10.0, 8, STONE, PEDRA)
    frustum(s*10.5, -17.5, 4.3, 4.3, 9.8, 10.3, 8, TRIM)
    frustum(s*10.5, -17.5, 4.1, 0, 10.2, 14.0, 8, GREEN, cap=False)
    pinnacle(s*10.5, 13.4, -17.5, .5)
    window('-z', s*10.5, 4.2, -17.5-4*math.cos(math.pi/8)-.02, 1.2, 4.2)
    window('+x' if s > 0 else '-x', s*(10.5+4*math.cos(math.pi/8)+.02), 4.2, -17.5, 1.2, 4.2)

# --- a cúpula ------------------------------------------------------------------
CX, CZ, R = 0.0, -12.0, 8.2
frustum(CX, CZ, R+.8, R+.8, NH, 22.5, 8, STONE, PEDRA)
frustum(CX, CZ, R+1.2, R+1.2, 22.3, 23.0, 8, TRIM)
frustum(CX, CZ, R, R, 23.0, 29.4, 16, STONE, PEDRA)
frustum(CX, CZ, R+.5, R+.5, 29.2, 30.0, 16, TRIM)
for i in range(16):
    a = math.pi/16 + i*math.tau/16
    mid = a + math.pi/16
    n = (math.sin(mid), math.cos(mid))
    d = R*math.cos(math.pi/16) + .04
    centre = (CX + n[0]*d, CZ + n[1]*d)
    tang = (n[1], -n[0])
    F = lambda p, y, o, c=centre, t=tang, m=n: (c[0]+t[0]*p+m[0]*o, y, c[1]+t[1]*p+m[1]*o)
    line = arch_line(1.5, 4.4)
    fill(F, (n[0],0,n[1]), line, 23.8, .05, WINDOW, GLASS)
    band(F, (n[0],0,n[1]), line, 23.8, .22, 0, .25)
    px, pz = CX + math.sin(a)*(R+.25), CZ + math.cos(a)*(R+.25)
    box(px-.28, px+.28, 23.0, 30.0, pz-.28, pz+.28, TRIM)
    pinnacle(px, 30.0, pz, .62, 1.1)
for i, p in enumerate(ring(CX, CZ, R+1.0, 23.0, 8)):
    pinnacle(p[0], 23.0, p[2], 1.25, 1.2)
prev_r, prev_y = R-.1, 30.0
for i in range(1, 9):
    t = i/8*math.radians(80)
    r, y = (R-.1)*math.cos(t), 30.0 + 9.8*math.sin(t)
    frustum(CX, CZ, prev_r, r, prev_y, y, 16, GREEN, cap=(i == 8))
    for k in range(16):
        a = math.pi/16 + k*math.tau/16
        s, c = math.sin(a), math.cos(a)
        side = (c*.11, -s*.11)
        A = (CX+s*(prev_r+.06), prev_y+.03, CZ+c*(prev_r+.06)); B = (CX+s*(r+.06), y+.03, CZ+c*(r+.06))
        quad((A[0]-side[0],A[1],A[2]-side[1]), (A[0]+side[0],A[1],A[2]+side[1]), (B[0]+side[0],B[1],B[2]+side[1]), (B[0]-side[0],B[1],B[2]-side[1]), GREEN_L, LISO, (s,.6,c))
    prev_r, prev_y = r, y
top = prev_y
frustum(CX, CZ, 2.1, 2.1, top-.3, top+.5, 8, TRIM)
for p in ring(CX, CZ, 1.5, top+.5, 8):
    box(p[0]-.17, p[0]+.17, top+.5, top+3.2, p[2]-.17, p[2]+.17, TRIM)
frustum(CX, CZ, 1.0, 1.0, top+.5, top+3.2, 8, WINDOW, GLASS)
frustum(CX, CZ, 2.0, 2.0, top+3.2, top+3.6, 8, TRIM)
frustum(CX, CZ, 1.8, 1.1, top+3.6, top+4.7, 8, GREEN, cap=False)
frustum(CX, CZ, 1.1, .1, top+4.7, top+5.9, 8, GREEN)
cross(CX, top+5.9, CZ, 1.5)

out = Path(__file__).resolve().parents[1] / 'se.json'
names = sorted(palette, key=palette.get)
out.write_text(json.dumps({'points': points, 'triangles': tris, 'tones': tones, 'palette': [[c, k] for c, k in names]}, separators=(',', ':')))
xs, ys, zs = points[0::3], points[1::3], points[2::3]
print('SE', len(tones), 'triângulos', [min(xs), max(xs)], [min(ys), max(ys)], [min(zs), max(zs)])
