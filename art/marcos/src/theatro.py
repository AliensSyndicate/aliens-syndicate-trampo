"""Theatro Municipal de São Paulo no estilo das referências (2026-12-31), seguindo
Catedral da Sé (art/marcos/src/se.py) e o novo Vale do Anhangabaú: pedra bege quente,
colunas coríntias de mármore rosa, cúpula e telhados de cobre verdigris com óculos,
loggia lateral em arcos com lanternas, grupos escultóricos em bronze dourado/escuro,
inscrições MVSICA / THEATRO MUNICIPAL / DRAMA e frontão traseiro com lira dourada.
  python3 art/marcos/src/theatro.py
Escreve art/marcos/theatro.json, em metros, frente para +Z, y para cima.
O lote é de 35 x 30 m (world/city_plan.gd), com escala isotrópica (0.985) para
preservar a cúpula circular e os arcos sem distorção."""
import json, math
from pathlib import Path

LISO, GLASS, PEDRA = 0, 1, 22

# Paleta coesa com se.py e as referências estilizadas (o shader multiplica por ~0.88, 0.83, 0.77).
STONE   = 'f0dcc0'
TRIM    = 'fcedd4'
SHADE   = 'd4ba9c'
BASE    = 'd8c1a5'
STEP_A  = 'e8d4bc'
STEP_B  = 'cbb49c'

ROSE    = 'c97c84'
ROSE_L  = 'e09ca3'
ROSE_D  = '9f5a63'

GREEN   = '6bbf9c'
GREEN_D = '489477'
GREEN_L = '98dcbe'

GOLD    = 'e4bc54'
GOLD_D  = 'be9132'

BRONZE   = '3c524a'
BRONZE_L = '567066'
BRONZE_D = '283832'

WIN_AMBER = 'd98830'
WIN_DEEP  = '8c4d18'
WIN_DARK  = '2f4668'
IRON      = '232d2b'
WOOD      = '6b4228'
GLOW      = 'ffdc82'

points, index, tris, tones, palette = [], {}, [], [], {}

def tri(a, b, c, colour, kind, out):
    """Triângulo orientado com normal apontando para `out`."""
    u = (b[0]-a[0], b[1]-a[1], b[2]-a[2])
    v = (c[0]-a[0], c[1]-a[1], c[2]-a[2])
    n = (u[1]*v[2] - u[2]*v[1], u[2]*v[0] - u[0]*v[2], u[0]*v[1] - u[1]*v[0])
    if n[0]*n[0] + n[1]*n[1] + n[2]*n[2] < 1e-10:
        return
    if n[0]*out[0] + n[1]*out[1] + n[2]*out[2] < 0:
        b, c = c, b
    for p in (a, b, c):
        key = (round(p[0], 3), round(p[1], 3), round(p[2], 3))
        if key not in index:
            index[key] = len(points) // 3
            points.extend(key)
        tris.append(index[key])
    tones.append(palette.setdefault((colour, kind), len(palette)))

def quad(a, b, c, d, colour, kind, out):
    tri(a, b, c, colour, kind, out)
    tri(a, c, d, colour, kind, out)

def box(x0, x1, y0, y1, z0, z1, colour=STONE, kind=PEDRA, bottom=False):
    if x1 < x0: x0, x1 = x1, x0
    if y1 < y0: y0, y1 = y1, y0
    if z1 < z0: z0, z1 = z1, z0
    quad((x0,y0,z1), (x1,y0,z1), (x1,y1,z1), (x0,y1,z1), colour, kind, (0,0,1))
    quad((x1,y0,z0), (x0,y0,z0), (x0,y1,z0), (x1,y1,z0), colour, kind, (0,0,-1))
    quad((x1,y0,z1), (x1,y0,z0), (x1,y1,z0), (x1,y1,z1), colour, kind, (1,0,0))
    quad((x0,y0,z0), (x0,y0,z1), (x0,y1,z1), (x0,y1,z0), colour, kind, (-1,0,0))
    quad((x0,y1,z1), (x1,y1,z1), (x1,y1,z0), (x0,y1,z0), colour, kind, (0,1,0))
    if bottom:
        quad((x0,y0,z0), (x1,y0,z0), (x1,y0,z1), (x0,y0,z1), colour, kind, (0,-1,0))

def box_dir(p0, p1, r, colour, kind=LISO, n=6):
    """Prisma retangular/tubo de 4 ou 6 lados ao longo do segmento p0->p1."""
    d = (p1[0]-p0[0], p1[1]-p0[1], p1[2]-p0[2])
    L = math.sqrt(d[0]*d[0]+d[1]*d[1]+d[2]*d[2])
    if L < 1e-4: return
    dn = (d[0]/L, d[1]/L, d[2]/L)
    ref = (0, 1, 0) if abs(dn[1]) < 0.9 else (1, 0, 0)
    u = (dn[1]*ref[2]-dn[2]*ref[1], dn[2]*ref[0]-dn[0]*ref[2], dn[0]*ref[1]-dn[1]*ref[0])
    ul = math.sqrt(u[0]*u[0]+u[1]*u[1]+u[2]*u[2])
    u = (u[0]/ul, u[1]/ul, u[2]/ul)
    v = (dn[1]*u[2]-dn[2]*u[1], dn[2]*u[0]-dn[0]*u[2], dn[0]*u[1]-dn[1]*u[0])
    ring0, ring1 = [], []
    for i in range(n):
        a = i * math.tau / n
        c, s = math.cos(a), math.sin(a)
        o = (r*(c*u[0]+s*v[0]), r*(c*u[1]+s*v[1]), r*(c*u[2]+s*v[2]))
        ring0.append((p0[0]+o[0], p0[1]+o[1], p0[2]+o[2]))
        ring1.append((p1[0]+o[0], p1[1]+o[1], p1[2]+o[2]))
    for i in range(n):
        j = (i+1) % n
        mid = ((ring0[i][0]+ring0[j][0])*0.5 - p0[0],
               (ring0[i][1]+ring0[j][1])*0.5 - p0[1],
               (ring0[i][2]+ring0[j][2])*0.5 - p0[2])
        quad(ring0[i], ring0[j], ring1[j], ring1[i], colour, kind, mid)
    for i in range(1, n-1):
        tri(ring0[0], ring0[i+1], ring0[i], colour, kind, (-dn[0],-dn[1],-dn[2]))
        tri(ring1[0], ring1[i], ring1[i+1], colour, kind, dn)

def ring_xz(x, z, r, y, n, turn=0.0):
    return [(x + r*math.sin(turn + i*math.tau/n), y, z + r*math.cos(turn + i*math.tau/n)) for i in range(n)]

def frustum(x, z, r0, r1, y0, y1, n, colour, kind=LISO, turn=None, cap_top=True, cap_bot=False):
    if turn is None: turn = math.pi / n
    a, b = ring_xz(x, z, r0, y0, n, turn), ring_xz(x, z, r1, y1, n, turn)
    dy = max(abs(y1 - y0), 0.01)
    for i in range(n):
        j = (i+1) % n
        mx = (a[i][0] + a[j][0]) * 0.5 - x
        mz = (a[i][2] + a[j][2]) * 0.5 - z
        out = (mx, (r0 - r1) / dy * max(r0, r1, 0.05), mz)
        quad(a[i], a[j], b[j], b[i], colour, kind, out)
    if cap_top and r1 > 0.01:
        for i in range(1, n-1):
            tri(b[0], b[i], b[i+1], colour, kind, (0,1,0))
    if cap_bot and r0 > 0.01:
        for i in range(1, n-1):
            tri(a[0], a[i+1], a[i], colour, kind, (0,-1,0))

def sphere(cx, cy, cz, rx, ry, rz, colour, kind=LISO, seg=8, rings=5):
    for j in range(rings):
        t0 = -math.pi*0.5 + math.pi * j / rings
        t1 = -math.pi*0.5 + math.pi * (j+1) / rings
        y0, y1 = cy + ry*math.sin(t0), cy + ry*math.sin(t1)
        c0, c1 = math.cos(t0), math.cos(t1)
        for i in range(seg):
            a0 = i * math.tau / seg
            a1 = (i+1) * math.tau / seg
            p00 = (cx + rx*c0*math.sin(a0), y0, cz + rz*c0*math.cos(a0))
            p10 = (cx + rx*c0*math.sin(a1), y0, cz + rz*c0*math.cos(a1))
            p11 = (cx + rx*c1*math.sin(a1), y1, cz + rz*c1*math.cos(a1))
            p01 = (cx + rx*c1*math.sin(a0), y1, cz + rz*c1*math.cos(a0))
            am, tm = (a0+a1)*0.5, (t0+t1)*0.5
            out = (math.cos(tm)*math.sin(am)/max(rx,0.01),
                   math.sin(tm)/max(ry,0.01),
                   math.cos(tm)*math.cos(am)/max(rz,0.01))
            if j == 0:
                tri(p00, p11, p01, colour, kind, out)
            elif j == rings - 1:
                tri(p00, p10, p11, colour, kind, out)
            else:
                quad(p00, p10, p11, p01, colour, kind, out)

def frame_of(face, x, z):
    if face == '+z': return (lambda a, y, d: (x+a, y, z+d)), (0,0,1)
    if face == '-z': return (lambda a, y, d: (x-a, y, z-d)), (0,0,-1)
    if face == '+x': return (lambda a, y, d: (x+d, y, z-a)), (1,0,0)
    return (lambda a, y, d: (x-d, y, z+a)), (-1,0,0)

def box_f(F, a0, a1, y0, y1, d0, d1, colour, kind=LISO, bottom=False):
    pts = [F(a0,y0,d0), F(a1,y1,d1)]
    box(min(pts[0][0],pts[1][0]), max(pts[0][0],pts[1][0]),
        min(pts[0][1],pts[1][1]), max(pts[0][1],pts[1][1]),
        min(pts[0][2],pts[1][2]), max(pts[0][2],pts[1][2]),
        colour, kind, bottom)

def round_arch(w, h, n=10):
    """Contorno de arco pleno semicircular, da base esquerda à base direita."""
    r = w * 0.5
    spring = max(0.05, h - r)
    pts = [(-r, 0.0)]
    for i in range(n+1):
        a = math.pi - math.pi * i / n
        pts.append((r * math.cos(a), spring + r * math.sin(a)))
    pts.append((r, 0.0))
    return pts

def fill_poly(F, out, line, y, d, colour, kind):
    base = [F(a, y+b, d) for a, b in line]
    for i in range(1, len(base)-1):
        tri(base[0], base[i], base[i+1], colour, kind, out)

def arch_band(F, out, w, h, y, grow, d0, d1, colour=TRIM, kind=LISO, n=10):
    """Moldura de arco pleno projetada para fora."""
    r = w * 0.5
    ro = r + grow
    spring = max(0.05, h - r)
    inner = round_arch(w, h, n)
    outer = [(-ro, 0.0)] + [(ro*math.cos(math.pi - math.pi*i/n), spring + ro*math.sin(math.pi - math.pi*i/n)) for i in range(n+1)] + [(ro, 0.0)]
    for i in range(len(inner)-1):
        a, b, c, e = inner[i], inner[i+1], outer[i+1], outer[i]
        quad(F(a[0],y+a[1],d1), F(b[0],y+b[1],d1), F(c[0],y+c[1],d1), F(e[0],y+e[1],d1), colour, kind, out)
        # Borda externa e interna
        mid_o = F((c[0]+e[0])*0.5, y+(c[1]+e[1])*0.5, 0)
        centre = F(0, y+spring*0.5, 0)
        no = (mid_o[0]-centre[0], mid_o[1]-centre[1], mid_o[2]-centre[2])
        quad(F(e[0],y+e[1],d0), F(c[0],y+c[1],d0), F(c[0],y+c[1],d1), F(e[0],y+e[1],d1), colour, kind, no)
        ni = (-no[0], -no[1], -no[2])
        quad(F(a[0],y+a[1],d0), F(b[0],y+b[1],d0), F(b[0],y+b[1],d1), F(a[0],y+a[1],d1), SHADE, LISO, ni)

def keystone(face, x, y, z, s=1.0, gold_mask=True):
    F, out = frame_of(face, x, z)
    box_f(F, -0.26*s, 0.26*s, y-0.30*s, y+0.34*s, 0.0, 0.34*s, TRIM, LISO, True)
    box_f(F, -0.34*s, 0.34*s, y+0.28*s, y+0.42*s, 0.0, 0.40*s, TRIM, LISO, True)
    if gold_mask:
        p = F(0, y+0.02*s, 0.36*s)
        sphere(p[0], p[1], p[2], 0.20*s, 0.24*s, 0.14*s, GOLD, LISO, 5, 3)

def arched_window(face, x, y, z, w, h, mullions=True, sill=True, glass_top=WIN_AMBER, glass_bot=WIN_DEEP, key=True):
    F, out = frame_of(face, x, z)
    line = round_arch(w, h, 8)
    # Vidro em duas faixas (reflexo quente âmbar acima e tom profundo abaixo)
    fill_poly(F, out, line, y, 0.06, glass_top, GLASS)
    quad(F(-w*0.5, y, 0.075), F(w*0.5, y, 0.075), F(w*0.5, y+h*0.42, 0.075), F(-w*0.5, y+h*0.42, 0.075), glass_bot, GLASS, out)
    arch_band(F, out, w, h, y, 0.22, 0.0, 0.26, TRIM, LISO, 8)
    if mullions:
        spring = h - w*0.5
        # Montantes de madeira/bronze
        for dx in (-w*0.20, 0.0, w*0.20):
            top = spring + math.sqrt(max(0.0, (w*0.5)**2 - dx*dx))
            quad(F(dx-0.04, y, 0.11), F(dx+0.04, y, 0.11), F(dx+0.04, y+top, 0.11), F(dx-0.04, y+top, 0.11), WOOD, LISO, out)
        for fy in (0.28, 0.52, spring/h):
            yy = y + h * fy
            if yy < y + spring + 0.02:
                quad(F(-w*0.5, yy-0.045, 0.12), F(w*0.5, yy-0.045, 0.12), F(w*0.5, yy+0.045, 0.12), F(-w*0.5, yy+0.045, 0.12), WOOD, LISO, out)
    if sill:
        box_f(F, -w*0.5-0.28, w*0.5+0.28, y-0.24, y+0.04, 0.0, 0.34, TRIM, LISO, True)
    if key:
        keystone(face, x, y + h + 0.10, z, 0.88 if w >= 2.2 else 0.65, True)

def rect_window(face, x, y, z, w, h, pediment=False):
    F, out = frame_of(face, x, z)
    quad(F(-w*0.5, y, 0.06), F(w*0.5, y, 0.06), F(w*0.5, y+h, 0.06), F(-w*0.5, y+h, 0.06), WIN_DARK, GLASS, out)
    # Moldura perimetral
    box_f(F, -w*0.5-0.16, -w*0.5, y, y+h, 0.0, 0.18, TRIM, LISO)
    box_f(F, w*0.5, w*0.5+0.16, y, y+h, 0.0, 0.18, TRIM, LISO)
    box_f(F, -w*0.5-0.22, w*0.5+0.22, y-0.18, y+0.02, 0.0, 0.26, TRIM, LISO, True)
    box_f(F, -w*0.5-0.20, w*0.5+0.20, y+h, y+h+0.18, 0.0, 0.24, TRIM, LISO, True)
    # Cruz de esquadria
    quad(F(-0.035, y, 0.10), F(0.035, y, 0.10), F(0.035, y+h, 0.10), F(-0.035, y+h, 0.10), WOOD, LISO, out)
    quad(F(-w*0.5, y+h*0.52-0.035, 0.10), F(w*0.5, y+h*0.52-0.035, 0.10), F(w*0.5, y+h*0.52+0.035, 0.10), F(-w*0.5, y+h*0.52+0.035, 0.10), WOOD, LISO, out)
    if pediment:
        tri(F(-w*0.5-0.26, y+h+0.20, 0.28), F(w*0.5+0.26, y+h+0.20, 0.28), F(0, y+h+0.78, 0.28), TRIM, LISO, out)
        quad(F(-w*0.5-0.26, y+h+0.20, 0.28), F(0, y+h+0.78, 0.28), F(0, y+h+0.78, 0.0), F(-w*0.5-0.26, y+h+0.20, 0.0), SHADE, LISO, (0,1,0))
        quad(F(0, y+h+0.78, 0.28), F(w*0.5+0.26, y+h+0.20, 0.28), F(w*0.5+0.26, y+h+0.20, 0.0), F(0, y+h+0.78, 0.0), SHADE, LISO, (0,1,0))

def iron_portal(face, x, y, z, w, h, arched=True, key=True):
    """Porta monumental com grade de ferro forjado ornamental e bandeira em leque."""
    F, out = frame_of(face, x, z)
    if arched:
        line = round_arch(w, h, 8)
        fill_poly(F, out, line, y, 0.04, IRON, LISO)
        arch_band(F, out, w, h, y, 0.28, 0.0, 0.34, TRIM, LISO, 8)
        spring = h - w*0.5
        # Transom horizontal
        quad(F(-w*0.5, y+spring-0.06, 0.12), F(w*0.5, y+spring-0.06, 0.12), F(w*0.5, y+spring+0.06, 0.12), F(-w*0.5, y+spring+0.06, 0.12), BRONZE_L, LISO, out)
        # Barras verticais
        for k in range(-3, 4):
            bx = k * w * 0.13
            quad(F(bx-0.03, y, 0.10), F(bx+0.03, y, 0.10), F(bx+0.03, y+spring, 0.10), F(bx-0.03, y+spring, 0.10), BRONZE_L, LISO, out)
        # Raios do leque no arco
        for i in range(5):
            a = math.radians(30 + i*30)
            p0 = F(0, y+spring, 0.12)
            p1 = F(w*0.48*math.cos(a), y+spring+w*0.48*math.sin(a), 0.12)
            box_dir(p0, p1, 0.032, BRONZE_L, LISO, 4)
        if key:
            keystone(face, x, y+h+0.12, z, 0.85, True)
    else:
        quad(F(-w*0.5, y, 0.04), F(w*0.5, y, 0.04), F(w*0.5, y+h, 0.04), F(-w*0.5, y+h, 0.04), IRON, LISO, out)
        box_f(F, -w*0.5-0.18, -w*0.5, y, y+h, 0.0, 0.22, TRIM, LISO)
        box_f(F, w*0.5, w*0.5+0.18, y, y+h, 0.0, 0.22, TRIM, LISO)
        box_f(F, -w*0.5-0.24, w*0.5+0.24, y+h, y+h+0.26, 0.0, 0.28, TRIM, LISO, True)
        for k in range(-2, 3):
            bx = k * w * 0.17
            quad(F(bx-0.028, y, 0.10), F(bx+0.028, y, 0.10), F(bx+0.028, y+h, 0.10), F(bx-0.028, y+h, 0.10), BRONZE_L, LISO, out)
        for fy in (0.33, 0.66):
            yy = y + h * fy
            quad(F(-w*0.5, yy-0.035, 0.11), F(w*0.5, yy-0.035, 0.11), F(w*0.5, yy+0.035, 0.11), F(-w*0.5, yy+0.035, 0.11), BRONZE_L, LISO, out)

def balustrade(face, x, y, z, length, h=1.22, posts=True):
    F, out = frame_of(face, x, z)
    box_f(F, -length*0.5, length*0.5, y, y+0.20, -0.18, 0.18, TRIM, LISO, True)
    box_f(F, -length*0.5, length*0.5, y+h-0.18, y+h, -0.20, 0.20, TRIM, LISO, True)
    n = max(2, int(round(length / 0.62)))
    for i in range(n):
        a = -length*0.5 + length*(i+0.5)/n
        p = F(a, 0, 0)
        frustum(p[0], p[2], 0.065, 0.11, y+0.20, y+h*0.48, 4, TRIM, cap_top=False)
        frustum(p[0], p[2], 0.11, 0.060, y+h*0.48, y+h-0.18, 4, TRIM, cap_top=False)
    if posts:
        for s in (-1, 1):
            box_f(F, s*length*0.5-0.22, s*length*0.5+0.22, y, y+h+0.12, -0.24, 0.24, STONE, PEDRA, True)
            box_f(F, s*length*0.5-0.28, s*length*0.5+0.28, y+h+0.12, y+h+0.24, -0.30, 0.30, TRIM, LISO, True)

def corinthian_column(x, y0, y1, z, r=0.38, shaft_col=ROSE, capital_col=GOLD):
    """Coluna coríntia com base ática escalonada, fuste cilíndrico e capitel dourado."""
    segs = 10 if r >= 0.30 else 8
    # Plinto + base
    box(x-r*1.45, x+r*1.45, y0, y0+0.28, z-r*1.45, z+r*1.45, TRIM, LISO)
    frustum(x, z, r*1.32, r*1.08, y0+0.28, y0+0.58, segs, TRIM, LISO)
    # Fuste com sutil êntase
    shaft_a, shaft_b = y0+0.58, y1-0.95
    mid = (shaft_a + shaft_b) * 0.55
    frustum(x, z, r, r*0.97, shaft_a, mid, segs, shaft_col, LISO, cap_top=False)
    frustum(x, z, r*0.97, r*0.86, mid, shaft_b, segs, shaft_col, LISO, cap_top=False)
    # Colarinho dourado + folhas do capitel
    frustum(x, z, r*0.98, r*0.98, shaft_b, shaft_b+0.12, segs, GOLD_D, LISO)
    frustum(x, z, r*0.92, r*1.22, shaft_b+0.12, shaft_b+0.48, segs, capital_col, LISO)
    frustum(x, z, r*1.12, r*1.42, shaft_b+0.48, y1-0.18, 8, capital_col, LISO)
    box(x-r*1.48, x+r*1.48, y1-0.18, y1, z-r*1.48, z+r*1.48, TRIM, LISO, True)

def dentil_row(face, x, y, z, length, step=0.45):
    F, out = frame_of(face, x, z)
    n = max(2, int(length / step))
    for i in range(n):
        a = -length*0.5 + length*(i+0.5)/n
        box_f(F, a-0.11, a+0.11, y, y+0.20, 0.0, 0.22, TRIM, LISO, True)

def rosette(face, x, y, z, r=0.40, col=GOLD):
    F, out = frame_of(face, x, z)
    n = 10
    p0 = F(0, y, 0.14)
    for i in range(n):
        a0, a1 = i*math.tau/n, (i+1)*math.tau/n
        p1 = F(r*math.cos(a0), y+r*math.sin(a0), 0.05)
        p2 = F(r*math.cos(a1), y+r*math.sin(a1), 0.05)
        tri(p0, p1, p2, col if i%2==0 else GOLD_D, LISO, out)
    # Anel
    for i in range(n):
        a0, a1 = i*math.tau/n, (i+1)*math.tau/n
        quad(F(r*0.72*math.cos(a0), y+r*0.72*math.sin(a0), 0.11),
             F(r*math.cos(a0), y+r*math.sin(a0), 0.08),
             F(r*math.cos(a1), y+r*math.sin(a1), 0.08),
             F(r*0.72*math.cos(a1), y+r*0.72*math.sin(a1), 0.11), GOLD, LISO, out)

def urn_finial(x, y, z, s=1.0, col=GREEN_D, accent=GREEN):
    box(x-0.36*s, x+0.36*s, y, y+0.28*s, z-0.36*s, z+0.36*s, TRIM, LISO)
    frustum(x, z, 0.24*s, 0.14*s, y+0.28*s, y+0.48*s, 8, col, LISO)
    frustum(x, z, 0.14*s, 0.36*s, y+0.48*s, y+0.88*s, 8, accent, LISO)
    frustum(x, z, 0.36*s, 0.18*s, y+0.88*s, y+1.26*s, 8, col, LISO)
    frustum(x, z, 0.26*s, 0.05*s, y+1.26*s, y+1.52*s, 8, accent, LISO)

def lyre_relief(face, x, y, z, s=1.0):
    """Lira clássica dourada em relevo (frontão traseiro e estátua MVSICA)."""
    F, out = frame_of(face, x, z)
    # Base
    box_f(F, -0.58*s, 0.58*s, y-0.95*s, y-0.68*s, 0.0, 0.30*s, GOLD_D, LISO, True)
    box_f(F, -0.45*s, 0.45*s, y-0.68*s, y-0.46*s, 0.0, 0.36*s, GOLD, LISO, True)
    # Braços curvos da lira
    for side in (-1, 1):
        pts = [(0.32*side, -0.48), (0.72*side, -0.15), (0.86*side, 0.35), (0.64*side, 0.88), (0.36*side, 1.05)]
        for i in range(len(pts)-1):
            p0 = F(pts[i][0]*s, y+pts[i][1]*s, 0.20*s)
            p1 = F(pts[i+1][0]*s, y+pts[i+1][1]*s, 0.20*s)
            box_dir(p0, p1, 0.11*s, GOLD)
    # Barra superior + cordas
    box_dir(F(-0.50*s, y+0.96*s, 0.22*s), F(0.50*s, y+0.96*s, 0.22*s), 0.095*s, GOLD)
    for k in range(-2, 3):
        cx = k * 0.14 * s
        box_dir(F(cx, y-0.48*s, 0.18*s), F(cx, y+0.96*s, 0.18*s), 0.028*s, TRIM)

# --- Fonte vetorial 3D minimalista para as inscrições -------------------------
GLYPHS = {
    'A': [((0,0),(0.5,1)), ((0.5,1),(1,0)), ((0.2,0.35),(0.8,0.35))],
    'C': [((0.9,0.85),(0.25,1)), ((0.25,1),(0.05,0.5)), ((0.05,0.5),(0.25,0)), ((0.25,0),(0.9,0.15))],
    'D': [((0.1,0),(0.1,1)), ((0.1,1),(0.65,1)), ((0.65,1),(0.95,0.65)), ((0.95,0.65),(0.95,0.35)), ((0.95,0.35),(0.65,0)), ((0.65,0),(0.1,0))],
    'E': [((0.1,0),(0.1,1)), ((0.1,1),(0.9,1)), ((0.1,0.5),(0.75,0.5)), ((0.1,0),(0.9,0))],
    'H': [((0.1,0),(0.1,1)), ((0.9,0),(0.9,1)), ((0.1,0.5),(0.9,0.5))],
    'I': [((0.5,0),(0.5,1)), ((0.25,1),(0.75,1)), ((0.25,0),(0.75,0))],
    'L': [((0.15,1),(0.15,0)), ((0.15,0),(0.9,0))],
    'M': [((0.05,0),(0.05,1)), ((0.05,1),(0.5,0.35)), ((0.5,0.35),(0.95,1)), ((0.95,1),(0.95,0))],
    'N': [((0.1,0),(0.1,1)), ((0.1,1),(0.9,0)), ((0.9,0),(0.9,1))],
    'O': [((0.2,0),(0.8,0)), ((0.8,0),(0.95,0.5)), ((0.95,0.5),(0.8,1)), ((0.8,1),(0.2,1)), ((0.2,1),(0.05,0.5)), ((0.05,0.5),(0.2,0))],
    'P': [((0.1,0),(0.1,1)), ((0.1,1),(0.75,1)), ((0.75,1),(0.92,0.75)), ((0.92,0.75),(0.75,0.5)), ((0.75,0.5),(0.1,0.5))],
    'R': [((0.1,0),(0.1,1)), ((0.1,1),(0.75,1)), ((0.75,1),(0.92,0.76)), ((0.92,0.76),(0.75,0.52)), ((0.75,0.52),(0.1,0.52)), ((0.45,0.52),(0.92,0))],
    'S': [((0.88,0.88),(0.2,1)), ((0.2,1),(0.08,0.72)), ((0.08,0.72),(0.85,0.32)), ((0.85,0.32),(0.78,0.0)), ((0.78,0.0),(0.1,0.12))],
    'T': [((0.05,1),(0.95,1)), ((0.5,1),(0.5,0))],
    'U': [((0.1,1),(0.1,0.2)), ((0.1,0.2),(0.3,0)), ((0.3,0),(0.7,0)), ((0.7,0),(0.9,0.2)), ((0.9,0.2),(0.9,1))],
    'V': [((0.05,1),(0.5,0)), ((0.5,0),(0.95,1))],
    ' ': [],
}

def stroke_text(face, text, cx, cy, z, h=0.68, w_char=0.44, gap=0.14, thick=0.052, col=BRONZE_D):
    F, out = frame_of(face, cx, z)
    total = len(text)*w_char + max(0, len(text)-1)*gap
    x0 = -total * 0.5
    for idx, ch in enumerate(text):
        segs = GLYPHS.get(ch, [])
        gx = x0 + idx * (w_char + gap)
        for p0, p1 in segs:
            ax, ay = gx + p0[0]*w_char, cy - h*0.5 + p0[1]*h
            bx, by = gx + p1[0]*w_char, cy - h*0.5 + p1[1]*h
            dx, dy = bx - ax, by - ay
            L = math.sqrt(dx*dx + dy*dy)
            if L < 1e-4: continue
            nx, ny = -dy/L*thick, dx/L*thick
            quad(F(ax-nx, ay-ny, 0.09), F(bx-nx, by-ny, 0.09), F(bx+nx, by+ny, 0.09), F(ax+nx, ay+ny, 0.09), col, LISO, out)
            # Leve espessura 3D para sombra no friso
            quad(F(ax+nx, ay+ny, 0.02), F(bx+nx, by+ny, 0.02), F(bx+nx, by+ny, 0.09), F(ax+nx, ay+ny, 0.09), col, LISO, (0,1,0))

# --- Esculturas alegóricas em bronze no coroamento dos pavilhões --------------
def sculpture_group(x, y, z, kind='musica'):
    """Grupo escultórico alegórico heroico em bronze escuro/patina."""
    # Pedestal escalonado
    box(x-1.65, x+1.65, y, y+0.42, z-0.85, z+0.85, BRONZE_D, LISO)
    box(x-1.15, x+1.15, y+0.42, y+0.88, z-0.65, z+0.65, BRONZE, LISO)
    # Figura central sentada/drapeada
    sphere(x, y+1.35, z, 0.85, 0.72, 0.65, BRONZE_D, LISO, 8, 5)  # manto/saia ampla
    box_dir((x, y+1.45, z), (x, y+2.70, z+0.12), 0.36, BRONZE)   # torso
    sphere(x, y+3.02, z+0.16, 0.25, 0.30, 0.25, BRONZE_L, LISO, 8, 5)  # cabeça
    # Manto esvoaçante atrás
    box_dir((x, y+2.4, z-0.12), (x + (0.65 if kind=='musica' else -0.65), y+1.25, z-0.48), 0.32, BRONZE_D)

    if kind == 'musica':
        # Braço erguido segurando coroa de louros dourada-bronze
        sh = (x-0.28, y+2.58, z+0.12)
        hand = (x-0.42, y+3.72, z+0.20)
        box_dir(sh, hand, 0.12, BRONZE_L)
        # Coroa de louros circular vazada acima da cabeça
        wx, wy, wz, wr = hand[0]+0.05, hand[1]+0.46, hand[2], 0.48
        segs = 12
        for i in range(segs):
            a0, a1 = i*math.tau/segs, (i+1)*math.tau/segs
            box_dir((wx+wr*math.cos(a0), wy+wr*math.sin(a0), wz),
                    (wx+wr*math.cos(a1), wy+wr*math.sin(a1), wz), 0.085, BRONZE_L if i%2 else GOLD_D)
        # Braço esquerdo repousado
        box_dir((x+0.30, y+2.52, z+0.10), (x+0.62, y+1.98, z+0.28), 0.11, BRONZE)
        # Atendente direito segurando pequena lira
        ax = x + 1.18
        sphere(ax, y+0.95, z+0.05, 0.42, 0.50, 0.42, BRONZE_D, LISO, 7, 4)
        box_dir((ax, y+1.05, z+0.05), (ax+0.06, y+1.82, z+0.12), 0.24, BRONZE)
        sphere(ax+0.08, y+2.08, z+0.16, 0.19, 0.22, 0.19, BRONZE_L, LISO, 6, 4)
        # Lira erguida
        lx, ly, lz = ax+0.44, y+1.95, z+0.24
        box_dir((lx-0.18, ly-0.25, lz), (lx-0.26, ly+0.35, lz), 0.045, GOLD_D)
        box_dir((lx+0.18, ly-0.25, lz), (lx+0.26, ly+0.35, lz), 0.045, GOLD_D)
        box_dir((lx-0.26, ly+0.34, lz), (lx+0.26, ly+0.34, lz), 0.045, GOLD_D)
        # Atendente esquerdo ajoelhado
        bx = x - 1.25
        sphere(bx, y+0.88, z+0.02, 0.40, 0.46, 0.40, BRONZE_D, LISO, 7, 4)
        box_dir((bx, y+0.95, z+0.02), (bx-0.08, y+1.65, z+0.10), 0.22, BRONZE)
        sphere(bx-0.10, y+1.90, z+0.14, 0.18, 0.21, 0.18, BRONZE_L, LISO, 6, 4)
    else:
        # DRAMA: braço apontando trombeta heráldica longa para a frente/esquerda
        sh = (x-0.28, y+2.60, z+0.18)
        mouth = (x-0.38, y+3.02, z+0.55)
        bell = (x-1.72, y+3.36, z+0.95)
        box_dir(sh, mouth, 0.12, BRONZE_L)
        box_dir((x+0.30, y+2.54, z+0.12), (x+0.68, y+2.05, z+0.28), 0.11, BRONZE)
        # Trombeta em dois estágios + campânula
        box_dir((x-0.18, y+2.98, z+0.36), bell, 0.055, BRONZE_L)
        box_dir((bell[0]+0.24, bell[1]-0.06, bell[2]-0.07), bell, 0.135, GOLD_D)
        # Atendente esquerdo ajoelhado
        ax = x - 1.18
        sphere(ax, y+0.90, z+0.05, 0.42, 0.48, 0.42, BRONZE_D, LISO, 7, 4)
        box_dir((ax, y+1.0, z+0.05), (ax-0.08, y+1.72, z+0.12), 0.23, BRONZE)
        sphere(ax-0.10, y+1.98, z+0.15, 0.18, 0.21, 0.18, BRONZE_L, LISO, 6, 4)
        # Atendente direito segurando máscara teatral
        bx = x + 1.20
        sphere(bx, y+0.94, z+0.04, 0.42, 0.50, 0.42, BRONZE_D, LISO, 7, 4)
        box_dir((bx, y+1.04, z+0.04), (bx+0.08, y+1.78, z+0.14), 0.23, BRONZE)
        sphere(bx+0.10, y+2.04, z+0.16, 0.18, 0.21, 0.18, BRONZE_L, LISO, 6, 4)
        box_dir((bx+0.24, y+1.72, z+0.18), (bx+0.54, y+1.92, z+0.32), 0.08, BRONZE)
        sphere(bx+0.60, y+1.96, z+0.35, 0.15, 0.20, 0.10, GOLD_D, LISO, 6, 4)

def curved_pediment(x, y, z, w, h, depth=1.15):
    """Frontão curvo barroco/Beaux-Arts acima de cada pavilhão frontal."""
    half = w * 0.5
    segs = 12
    # Face frontal e traseira do tímpano
    pts = []
    for i in range(segs+1):
        t = i / segs
        a = -half + w * t
        yy = y + h * math.sin(math.pi * t) * 0.92
        pts.append((a, yy))
    # Volume do frontão
    for i in range(segs):
        a0, y0 = pts[i]
        a1, y1 = pts[i+1]
        quad((x+a0, y, z), (x+a1, y, z), (x+a1, y1, z), (x+a0, y0, z), STONE, PEDRA, (0,0,1))
        quad((x+a1, y, z-depth), (x+a0, y, z-depth), (x+a0, y0, z-depth), (x+a1, y1, z-depth), STONE, PEDRA, (0,0,-1))
        # Cornija curva saliente
        dx, dy = a1 - a0, y1 - y0
        nx, ny = -dy, dx
        nl = math.hypot(nx, ny) or 1.0
        nx, ny = nx/nl*0.36, ny/nl*0.36
        # Fita frontal
        quad((x+a0, y0-0.06, z+0.38), (x+a1, y1-0.06, z+0.38),
             (x+a1+nx, y1+ny, z+0.38), (x+a0+nx, y0+ny, z+0.38), TRIM, LISO, (0,0,1))
        # Topo
        quad((x+a0+nx, y0+ny, z+0.38), (x+a1+nx, y1+ny, z+0.38),
             (x+a1+nx, y1+ny, z-depth-0.1), (x+a0+nx, y0+ny, z-depth-0.1), TRIM, LISO, (0,1,0))
        # Parte inferior da cornija
        quad((x+a0, y0-0.06, z), (x+a1, y1-0.06, z),
             (x+a1, y1-0.06, z+0.38), (x+a0, y0-0.06, z+0.38), SHADE, LISO, (0,-1,0))
    # Cartucho/medalhão dourado central
    box(x-0.95, x+0.95, y+0.15, y+h*0.72, z-0.1, z+0.42, TRIM, LISO)
    sphere(x, y+h*0.42, z+0.48, 0.56, 0.68, 0.24, GOLD, LISO, 8, 5)
    rosette('+z', x, y+h*0.42, z+0.42, 0.88, GOLD_D)

# ==============================================================================
# CONSTRUÇÃO DO THEATRO MUNICIPAL (X: -17.5..17.5 | Z: -15.0..15.0 | Y: 0..27.4)
# ==============================================================================

H = 2.0  # Topo do embasamento / nível do andar térreo

# --- 1. Embasamento e Escadaria Monumental Frontal (+Z) -----------------------
# Base principal cobrindo corpo + pavilhões + asas baixas
box(-17.3, 17.3, 0.0, 0.45, -14.7, 11.4, BASE, PEDRA)
box(-17.1, 17.1, 0.45, H, -14.5, 11.2, BASE, PEDRA)
box(-17.35, 17.35, H-0.22, H+0.04, -14.75, 11.45, TRIM, LISO)

# Grande escadaria central frontal descendo de z=11.4 (y=2.0) até z=15.0 (y=0.0)
STEPS, Z0, Z1, SWIDE = 10, 11.4, 15.0, 11.8
for i in range(STEPS):
    top = H * (STEPS - i) / STEPS
    za = Z0 + (Z1 - Z0) * i / STEPS
    zb = Z0 + (Z1 - Z0) * (i + 1) / STEPS
    box(-SWIDE, SWIDE, 0.0, top, za, zb, STEP_A if i % 2 == 0 else STEP_B, LISO)

# Muretas / pedestais laterais da escadaria
for s in (-1, 1):
    px = s * (SWIDE + 0.52)
    box(px-0.52, px+0.52, 0.0, H+0.12, Z0, Z1, BASE, PEDRA)
    box(px-0.60, px+0.60, 0.0, 1.05, Z1-0.95, Z1+0.0, STONE, PEDRA)
    box(px-0.68, px+0.68, 1.05, 1.24, Z1-1.03, Z1+0.08, TRIM, LISO)

# --- 2. Corpo Principal, Nave e Galeria Lateral (-Z..+Z) ----------------------
# Térreo completo (-13.2..13.2)
box(-13.2, 13.2, H, 6.95, -7.8, 10.2, STONE, PEDRA)
# Pilares de canto / vãos de transição no pavimento nobre (deixando a loggia aberta!)
box(-13.2, 13.2, 6.95, 14.95, -7.8, -5.0, STONE, PEDRA)
box(-13.2, 13.2, 6.95, 14.95, 5.0, 10.2, STONE, PEDRA)
# Núcleo recuado entre z=-5.0 e z=+5.0 para abrir as duas loggias laterais de 5 arcos (1.75 m de profundidade!)
box(-11.45, 11.45, 6.95, 14.95, -5.0, 5.0, STONE, PEDRA)
# Ático e entablamento superior completo
box(-13.2, 13.2, 14.95, 16.25, -7.8, 10.2, STONE, PEDRA)
# Cornijas contínuas (para frente param em z=10.1 para não atravessar o friso central!)
for yy, hh, ext, col in [(2.0, 0.30, 0.25, TRIM), (6.55, 0.42, 0.38, TRIM),
                          (14.95, 0.36, 0.32, TRIM), (15.70, 0.56, 0.58, TRIM)]:
    box(-13.2-ext, 13.2+ext, yy, yy+hh, -7.8-ext, 10.1, col, LISO)

# Telhado mansarda de cobre verde do corpo principal
box(-12.7, 12.7, 16.32, 16.75, -7.4, 9.8, GREEN_D, LISO)
for s in (-1, 1):
    # Águas inclinadas laterais de cobre
    quad((s*13.6, 16.28, 10.3), (s*13.6, 16.28, -7.8), (s*10.4, 17.45, -7.6), (s*10.4, 17.45, 9.6), GREEN, LISO, (s, 2.2, 0))
    # Peças verdes ornamentais (acrotérios/urnas) no topo das laterais
    urn_finial(s*13.0, 16.32, 5.2, 0.85, GREEN_D, GREEN)
    urn_finial(s*13.0, 16.32, -5.2, 0.85, GREEN_D, GREEN)
# Laje superior escura/cobre sob a cúpula
box(-10.5, 10.5, 17.30, 17.48, -7.6, 9.6, GREEN_D, LISO)

# --- 3. Fachada Principal Central (3 arcos, z = +10.2) ----------------------
# Térreo: 3 portais em arco com grade de ferro + pilastras rusticadas
for bx in (-4.8, 0.0, 4.8):
    iron_portal('+z', bx, H, 10.2, 2.9, 4.2, True, True)
for px in (-7.2, -2.4, 2.4, 7.2):
    box(px-0.55, px+0.55, H, 6.6, 10.1, 10.58, STONE, PEDRA)
    for ry in (2.9, 4.1, 5.3):
        box(px-0.60, px+0.60, ry, ry+0.20, 10.1, 10.66, TRIM, LISO)

# Balcão saliente contínuo com cachorros e balaustrada
box(-7.5, 7.5, 6.55, 7.05, 10.15, 11.42, TRIM, LISO)
for i in range(15):
    cx = -6.8 + i * (13.6 / 14.0)
    box(cx-0.14, cx+0.14, 5.95, 6.58, 10.2, 11.15, SHADE, LISO)
balustrade('+z', 0.0, 7.05, 11.12, 14.4, 1.18, posts=False)
for px in (-2.4, 2.4):
    box(px-0.30, px+0.30, 7.05, 8.38, 10.85, 11.42, STONE, PEDRA)
    box(px-0.36, px+0.36, 8.38, 8.52, 10.78, 11.48, TRIM, LISO)

# Pavimento nobre: 3 grandes janelões em arco âmbar-dourado
for bx in (-4.8, 0.0, 4.8):
    arched_window('+z', bx, 7.25, 10.2, 3.05, 6.45, True, False, WIN_AMBER, WIN_DEEP, True)
    # Par de colunas delgadas rosa emoldurando cada arco
    for dx in (-1.92, 1.92):
        corinthian_column(bx+dx, 7.05, 14.25, 10.56, r=0.22, shaft_col=ROSE_L, capital_col=GOLD)

# Entablamento central com "THEATRO MUNICIPAL" e rosetas douradas (livre de cornijas!)
box(-7.5, 7.5, 14.95, 17.55, 10.15, 10.95, STONE, LISO)
box(-7.6, 7.6, 17.15, 17.68, 10.15, 11.42, TRIM, LISO)
dentil_row('+z', 0.0, 16.92, 10.95, 14.6, 0.48)
stroke_text('+z', 'THEATRO MUNICIPAL', 0.0, 16.12, 10.95, h=0.76, w_char=0.45, gap=0.14, thick=0.058, col=BRONZE_D)
rosette('+z', -6.35, 16.12, 10.95, 0.46, GOLD)
rosette('+z',  6.35, 16.12, 10.95, 0.46, GOLD)
# Friso inferior fino abaixo do texto para emoldurar
box(-7.55, 7.55, 15.10, 15.42, 10.15, 11.18, TRIM, LISO)
# Balaustrada central da cobertura
balustrade('+z', 0.0, 17.68, 10.82, 14.2, 1.32, posts=False)
for px in (-2.4, 2.4):
    box(px-0.36, px+0.36, 17.68, 19.12, 10.50, 11.16, STONE, PEDRA)
    box(px-0.44, px+0.44, 19.12, 19.28, 10.44, 11.22, TRIM, LISO)

# --- 4. Pavilhões Laterais Frontais (MVSICA à esquerda -X, DRAMA à direita +X) ---
for s in (-1, 1):
    px = s * 10.35
    x0, x1 = px - 2.95, px + 2.95
    z_back, z_front = 6.8, 11.45
    box(x0, x1, H, 17.8, z_back, z_front, STONE, PEDRA)
    # Molduras horizontais
    for yy, hh, ext in [(2.0, 0.34, 0.22), (6.55, 0.46, 0.34), (14.95, 0.38, 0.32), (17.20, 0.60, 0.56)]:
        box(x0-ext, x1+ext, yy, yy+hh, z_back-ext, z_front+ext, TRIM, LISO)
    # Rusticação nos cantos
    for cx in (x0, x1):
        box(cx-0.32, cx+0.32, H, 6.55, z_front-0.5, z_front+0.24, SHADE, PEDRA)
        box(cx-0.28, cx+0.28, 6.55, 14.95, z_front-0.4, z_front+0.20, STONE, PEDRA)
    # Portal térreo + janela nobre em arco âmbar
    iron_portal('+z', px, H, z_front, 2.45, 4.1, True, True)
    arched_window('+z', px, 7.25, z_front, 2.55, 6.1, True, False, WIN_AMBER, WIN_DEEP, True)
    # Balcão do pavilhão
    box(px-1.85, px+1.85, 6.55, 7.05, z_front-0.1, z_front+0.78, TRIM, LISO)
    balustrade('+z', px, 7.05, z_front+0.54, 3.1, 1.15, posts=True)
    # As 4 icônicas COLUNAS CORÍNTIAS DE MÁRMORE ROSA flanqueando os pavilhões
    for dx in (-2.02, 2.02):
        corinthian_column(px+dx, 7.05, 14.95, z_front+0.52, r=0.39, shaft_col=ROSE, capital_col=GOLD)
        # Pedestal de apoio abaixo de cada coluna rosa
        box(px+dx-0.52, px+dx+0.52, H, 7.05, z_front-0.1, z_front+1.02, STONE, PEDRA)
        box(px+dx-0.58, px+dx+0.58, 6.48, 7.05, z_front-0.1, z_front+1.08, TRIM, LISO)
    # Friso com inscrições clássicas (olhando de frente para +Z: esquerda = -X = MVSICA, direita = +X = DRAMA)
    box(x0+0.3, x1-0.3, 15.33, 17.20, z_front-0.02, z_front+0.28, STONE, LISO)
    dentil_row('+z', px, 16.95, z_front+0.28, 5.1, 0.46)
    label = 'MVSICA' if s < 0 else 'DRAMA'
    stroke_text('+z', label, px, 16.12, z_front+0.28, h=0.72, w_char=0.45, gap=0.14, thick=0.056, col=BRONZE_D)
    # Retorno lateral da fachada do pavilhão (+X para direita, -X para esquerda)
    side_f = '+x' if s > 0 else '-x'
    sx = x1 if s > 0 else x0
    arched_window(side_f, sx, 7.25, 9.15, 2.2, 5.8, True, True, WIN_AMBER, WIN_DEEP, True)
    iron_portal(side_f, sx, H, 9.15, 2.1, 3.85, True, False)
    # Pilastras de mármore rosa no retorno lateral
    for dz in (-1.62, 1.62):
        corinthian_column(sx + s*0.26, 7.05, 14.95, 9.15+dz, r=0.25, shaft_col=ROSE, capital_col=GOLD)
    # Frontão curvo + Grupo escultórico em bronze (assentado firme no frontão)
    curved_pediment(px, 17.80, z_front+0.12, 5.9, 2.45, 1.35)
    sculpture_group(px, 19.30, z_front-0.30, 'musica' if s < 0 else 'drama')
    # Pequena cobertura verde atrás do frontão do pavilhão
    box(x0+0.15, x1-0.15, 17.65, 18.25, z_back+0.2, z_front-1.2, GREEN_D, LISO)
    quad((x0+0.1, 18.25, z_front-1.2), (x1-0.1, 18.25, z_front-1.2), (x1-0.1, 17.55, z_back+0.2), (x0+0.1, 17.55, z_back+0.2), GREEN, LISO, (0,1,-0.3))

# --- 5. Asas Baixas Laterais com Portais de Grade (+-13.2..+-17.5) -------------
for s in (-1, 1):
    xa = min(s*13.2, s*17.5)
    xb = max(s*13.2, s*17.5)
    cx = s * 15.35
    box(xa, xb, H, 7.15, 6.8, 10.6, STONE, PEDRA)
    box(xa-0.18, xb+0.18, 6.85, 7.28, 6.62, 10.78, TRIM, LISO)
    iron_portal('+z', cx, H, 10.6, 2.4, 3.85, True, True)
    iron_portal('+x' if s > 0 else '-x', xb if s > 0 else xa, H, 8.7, 2.0, 3.55, True, False)
    balustrade('+z', cx, 7.28, 10.50, 3.6, 1.05, posts=True)
    # Telhadinho inclinado de cobre verde sobre a asa baixa (sem invadir a janela lateral)
    quad((xa+0.15, 7.28, 10.3), (xb-0.15, 7.28, 10.3), (xb-0.15, 7.62, 6.95), (xa+0.15, 7.62, 6.95), GREEN, LISO, (0, 1, 0.15))

# --- 6. Fachadas Laterais e Grande Loggia em Arcos (+X e -X) ------------------
for s in (-1, 1):
    face = '+x' if s > 0 else '-x'
    wx = s * 13.2
    # Loggia superior central de 5 arcos (z = -5.0..+5.0)
    LZ0, LZ1 = -5.0, 5.0
    n_arches = 5
    bay = (LZ1 - LZ0) / n_arches
    # Recuo escuro da galeria atrás da colunata (profundidade 1.75 m)
    rx = s * 11.45
    quad((rx, 6.95, LZ1), (rx, 6.95, LZ0), (rx, 14.95, LZ0), (rx, 14.95, LZ1), SHADE, PEDRA, (s,0,0))
    # Teto e piso da loggia
    box(min(rx, wx), max(rx, wx), 6.90, 7.05, LZ0, LZ1, TRIM, LISO)
    box(min(rx, wx), max(rx, wx), 14.70, 14.95, LZ0, LZ1, SHADE, LISO)
    # Tímpanos/paredes de enjuta acima dos arcos da loggia (y = 13.8..14.95) para emoldurar a colunata
    box(wx-s*0.18, wx+s*0.04, 13.75, 14.95, LZ0, LZ1, STONE, PEDRA)
    # Portas de madeira escuras e arcos + pendentes iluminados em cada vão
    for i in range(n_arches):
        zc = LZ0 + (i + 0.5) * bay
        # Porta retangular escura com bandeira âmbar no fundo da loggia
        F_in, out_in = frame_of(face, rx, zc)
        quad(F_in(-0.62, 7.05, 0.06), F_in(0.62, 7.05, 0.06), F_in(0.62, 11.1, 0.06), F_in(-0.62, 11.1, 0.06), WOOD, LISO, out_in)
        quad(F_in(-0.56, 11.1, 0.06), F_in(0.56, 11.1, 0.06), F_in(0.56, 12.2, 0.06), F_in(-0.56, 12.2, 0.06), WIN_AMBER, GLASS, out_in)
        # Vão térreo: porta alta com grade de ferro
        iron_portal(face, wx, H, zc, 1.35, 3.85, False, False)
        # Balaustrada inferior do arco
        balustrade(face, wx, 6.95, zc, bay-0.36, 1.15, posts=False)
        # Arco superior emoldurado + fecho + enjuta nos cantos do arco
        F_o, out_o = frame_of(face, wx, zc)
        arch_w = bay - 0.34
        arch_h = 4.05
        arch_y = 9.75
        arch_band(F_o, out_o, arch_w, arch_h, arch_y, 0.22, -0.45, 0.16, TRIM, LISO, 8)
        # Enjutas triangulares nos dois cantos acima do arco
        r_a = arch_w * 0.5
        sp_y = arch_y + arch_h - r_a
        for side_s in (-1, 1):
            tri(F_o(side_s*(r_a+0.16), sp_y, 0.02),
                F_o(side_s*(r_a+0.16), 13.85, 0.02),
                F_o(side_s*0.35, 13.85, 0.02), STONE, PEDRA, out_o)
            tri(F_o(side_s*(r_a+0.16), sp_y, -0.42),
                F_o(side_s*0.35, 13.85, -0.42),
                F_o(side_s*(r_a+0.16), 13.85, -0.42), SHADE, LISO, (-out_o[0],0,0))
        keystone(face, wx+s*0.08, 13.85, zc, 0.72, False)
        # Lâmpada pendente quente dentro do arco
        lx, ly, lz = s * 12.40, 11.75, zc
        box_dir((lx, 14.70, lz), (lx, ly+0.26, lz), 0.025, IRON, LISO, 4)
        sphere(lx, ly, lz, 0.28, 0.30, 0.28, GLOW, LISO, 6, 3)

    # Colunas duplas e pilastras entre os arcos da loggia
    for i in range(n_arches + 1):
        zp = LZ0 + i * bay
        # Pilar térreo
        box(wx-0.25, wx+0.25, H, 6.95, zp-0.28, zp+0.28, STONE, PEDRA)
        # Coluna dupla clássica creme/dourado na loggia
        for dz in (-0.16, 0.16):
            corinthian_column(wx-s*0.04, 7.05, 10.65, zp+dz, r=0.145, shaft_col=TRIM, capital_col=GOLD)
        # Entablamento vertical até a cornija
        box(wx-0.22, wx+0.22, 10.65, 14.95, zp-0.22, zp+0.22, STONE, PEDRA)

    # Vãos de transição ao lado da loggia (frente e fundo da lateral)
    for zc in (-6.4, 6.0):
        # Térreo: janela em arco baixa
        arched_window(face, wx, H+1.0, zc, 1.3, 2.7, False, True, WIN_DARK, WIN_DARK, False)
        # Nobre: janela retangular com frontão triangular
        rect_window(face, wx, 8.2, zc, 1.3, 3.0, pediment=True)
        # Ático: janelinha quadrada
        rect_window(face, wx, 13.0, zc, 1.0, 1.05, pediment=False)

# --- 7. Grande Cúpula de Cobre Verdigris + Tambor de Óculos -------------------
CX, CZ, DR = 0.0, -0.6, 9.15
# Base cilíndrica da cúpula
frustum(CX, CZ, DR+0.25, DR+0.25, 16.5, 17.55, 20, STONE, PEDRA)
frustum(CX, CZ, DR+0.50, DR+0.50, 17.35, 17.70, 20, TRIM, LISO)
# Casca achatada em 5 anéis + 20 nervuras radiais claras
prev_r, prev_y = DR, 17.65
for step in range(1, 6):
    t = step / 5.0 * math.radians(66)
    r = 4.6 + (DR - 4.6) * math.cos(t)
    y = 17.65 + 3.95 * math.sin(t)
    # Suavizar até o tambor superior
    if step == 5:
        r, y = 4.65, 21.40
    frustum(CX, CZ, prev_r, r, prev_y, y, 20, GREEN, LISO, turn=0.0, cap_top=(step==5))
    for k in range(20):
        a = k * math.tau / 20
        sa, ca = math.sin(a), math.cos(a)
        side = (ca * 0.065, -sa * 0.065)
        A = (CX + sa*(prev_r+0.045), prev_y+0.02, CZ + ca*(prev_r+0.045))
        B = (CX + sa*(r+0.045), y+0.02, CZ + ca*(r+0.045))
        quad((A[0]-side[0], A[1], A[2]-side[1]),
             (A[0]+side[0], A[1], A[2]+side[1]),
             (B[0]+side[0], B[1], B[2]+side[1]),
             (B[0]-side[0], B[1], B[2]-side[1]), GREEN_L, LISO, (sa, 0.7, ca))
    prev_r, prev_y = r, y

# Tambor cilíndrico com 8 óculos circulares/ovais emoldurados
DRUM_R, DRUM_Y0, DRUM_Y1 = 4.75, 21.10, 23.35
frustum(CX, CZ, DRUM_R+0.25, DRUM_R+0.25, DRUM_Y0, DRUM_Y0+0.32, 24, TRIM, LISO, turn=0.0)
frustum(CX, CZ, DRUM_R, DRUM_R, DRUM_Y0+0.32, DRUM_Y1-0.25, 24, STONE, PEDRA, turn=0.0)
frustum(CX, CZ, DRUM_R+0.34, DRUM_R+0.34, DRUM_Y1-0.25, DRUM_Y1+0.12, 24, TRIM, LISO, turn=0.0)

for i in range(8):
    a = i * math.tau / 8 + math.pi / 8
    nx, nz = math.sin(a), math.cos(a)
    tx, tz = math.cos(a), -math.sin(a)
    ox, oz = CX + nx*(DRUM_R+0.06), CZ + nz*(DRUM_R+0.06)
    oy = (DRUM_Y0 + DRUM_Y1) * 0.5 + 0.05
    F_oc = lambda u, v, d, _ox=ox, _oz=oz, _oy=oy, _tx=tx, _tz=tz, _nx=nx, _nz=nz: (_ox+_tx*u+_nx*d, _oy+v, _oz+_tz*u+_nz*d)
    # Vidro oval escuro
    n_oc = 10
    for k in range(n_oc):
        p0, p1 = k*math.tau/n_oc, (k+1)*math.tau/n_oc
        tri(F_oc(0,0,0.05), F_oc(0.62*math.cos(p0), 0.50*math.sin(p0), 0.05),
            F_oc(0.62*math.cos(p1), 0.50*math.sin(p1), 0.05), WIN_DARK, GLASS, (nx,0,nz))
        # Anel de pedra creme em volta do óculo
        quad(F_oc(0.62*math.cos(p0), 0.50*math.sin(p0), 0.16),
             F_oc(0.84*math.cos(p0), 0.70*math.sin(p0), 0.16),
             F_oc(0.84*math.cos(p1), 0.70*math.sin(p1), 0.16),
             F_oc(0.62*math.cos(p1), 0.50*math.sin(p1), 0.16), TRIM, LISO, (nx,0,nz))

# Lanterna / cupulim superior + pináculo dourado
frustum(CX, CZ, DRUM_R+0.18, 2.25, DRUM_Y1+0.12, 24.48, 16, GREEN, LISO, turn=0.0, cap_top=True)
frustum(CX, CZ, 2.20, 2.20, 24.48, 25.42, 16, STONE, LISO, turn=0.0)
for i in range(8):
    a = i * math.tau / 8
    px, pz = CX + math.sin(a)*2.28, CZ + math.cos(a)*2.28
    box(px-0.12, px+0.12, 24.52, 25.38, pz-0.12, pz+0.12, TRIM, LISO)
frustum(CX, CZ, 2.40, 2.40, 25.42, 25.64, 16, TRIM, LISO, turn=0.0)
frustum(CX, CZ, 2.28, 0.35, 25.64, 26.35, 16, GREEN, LISO, turn=0.0)
frustum(CX, CZ, 0.28, 0.06, 26.35, 27.38, 10, GOLD, LISO, turn=0.0)
sphere(CX, 26.78, CZ, 0.22, 0.22, 0.22, GOLD, LISO, 8, 4)

# --- 8. Torre de Palco e Frontão Traseiro com Lira (-Z, Praça Ramos de Azevedo) ---
TX, TZ0, TZ1, TH = 12.6, -14.6, -7.2, 22.4
box(-TX, TX, H, TH, TZ0, TZ1, STONE, PEDRA)
for yy, hh, ext in [(2.0, 0.34, 0.22), (6.55, 0.44, 0.34), (15.5, 0.42, 0.38), (TH-0.55, 0.65, 0.56)]:
    box(-TX-ext, TX+ext, yy, yy+hh, TZ0-ext, TZ1+ext, TRIM, LISO)

# Pilastras e janelas na face traseira (-Z) — sem parede lisa!
for px in (-12.2, -5.8, 5.8, 12.2):
    box(px-0.55, px+0.55, H, TH, TZ0-0.32, TZ0+0.15, STONE, PEDRA)
for bx in (-8.9, 0.0, 8.9):
    iron_portal('-z', bx, H, TZ0, 2.6, 4.1, True, True)
    rect_window('-z', bx, 8.3, TZ0, 2.1, 4.2, pediment=True)
    rect_window('-z', bx, 17.0, TZ0, 1.5, 2.4, pediment=False)

# Laterais da torre de palco (+X e -X)
for s in (-1, 1):
    face = '+x' if s > 0 else '-x'
    sx = s * TX
    for zc in (-12.2, -9.4):
        rect_window(face, sx, 8.3, zc, 1.5, 3.4, pediment=True)
        rect_window(face, sx, 17.0, zc, 1.2, 2.1, pediment=False)
    urn_finial(s*(TX-0.1), TH+0.10, TZ0+0.2, 1.05, TRIM, SHADE)
    urn_finial(s*(TX-0.1), TH+0.10, TZ1-0.2, 0.90, TRIM, SHADE)

# Grande frontão triangular traseiro com Lira Dourada e telhado de cobre verde
APEX = 26.8
tri((-TX, TH, TZ0), (TX, TH, TZ0), (0, APEX, TZ0), STONE, PEDRA, (0,0,-1))
tri((-TX, TH, TZ1), (TX, TH, TZ1), (0, APEX, TZ1), STONE, PEDRA, (0,0,1))
# Cimalhas inclinadas do frontão traseiro e cobertura verde de duas águas
for s in (-1, 1):
    quad((s*(TX+0.55), TH, TZ0-0.28), (0, APEX+0.48, TZ0-0.28),
         (0, APEX+0.48, TZ1+0.38), (s*(TX+0.55), TH, TZ1+0.38), GREEN, LISO, (s*0.35, 1.0, 0))
    # Cornija inclinada sólida de pedra creme à frente da borda do cobre
    box_dir((s*(TX+0.45), TH-0.02, TZ0-0.36), (0, APEX+0.26, TZ0-0.36), 0.28, TRIM, LISO, 4)
# Nervuras discretas no telhado de cobre traseiro
for k in range(1, 6):
    zz = TZ0 + (TZ1 - TZ0) * k / 6.0
    for s in (-1, 1):
        quad((s*(TX+0.50), TH+0.06, zz-0.06), (0, APEX+0.54, zz-0.06),
             (0, APEX+0.54, zz+0.06), (s*(TX+0.50), TH+0.06, zz+0.06), GREEN_L, LISO, (s*0.35, 1.0, 0))
# Acrotério/pináculo no vértice traseiro
box(-0.42, 0.42, APEX+0.15, APEX+0.90, TZ0-0.30, TZ0+0.45, GREEN_D, LISO)
lyre_relief('-z', 0.0, 24.15, TZ0-0.06, 1.42)

# ==============================================================================
out = Path(__file__).resolve().parents[1] / 'theatro.json'
names = sorted(palette, key=palette.get)
out.write_text(json.dumps({
    'points': points,
    'triangles': tris,
    'tones': tones,
    'palette': [[c, k] for c, k in names],
}, separators=(',', ':')))

xs, ys, zs = points[0::3], points[1::3], points[2::3]
print('THEATRO', len(tones), 'triângulos |', len(points)//3, 'vértices | cores:', len(names))
print('  X:', round(min(xs), 3), '..', round(max(xs), 3), f'({round(max(xs)-min(xs), 2)} m)')
print('  Y:', round(min(ys), 3), '..', round(max(ys), 3), f'({round(max(ys)-min(ys), 2)} m)')
print('  Z:', round(min(zs), 3), '..', round(max(zs), 3), f'({round(max(zs)-min(zs), 2)} m)')
