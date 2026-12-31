"""Terminal de Ônibus Bandeira (São Paulo) — versão viva (2026-12-31):
- Lote expandido para 48 x 38 m em (-250, 105), encaixado com folga em BLK 53 ao sul da Praça da Bandeira
- 3 vias internas com DUAS faixas completas (7,2 m cada: faixa de parada/embarque + faixa de passagem)
- 4 plataformas paralelas (A, B, C, D) com pisos de concreto, meios-fios e faixas táteis amarelas
- Pé-direito alto (beiral 4,50 m, cumeeira 6,10 m, passarela >= 5,10 m) para o ônibus real bus_eletrico.glb (3,48 m)
- Passarela transversal central coberta e passarela curva elevada em concreto bege com guarda-corpo verde
- SEM ônibus estáticos: os ônibus reais e os passageiros vivos entram por world/bandeira/terminal.gd,
  junto com os acessos (entradas e saídas) para a Rua São Francisco e a Av. 23 de Maio.
  python3 art/marcos/src/bandeira.py
As alturas são codificadas para SHELTERS['Terminal Bandeira'] = 0.56 / PLATFORM = 0.08
em world/roads/landmarks.gd."""
import json, math
from pathlib import Path

LISO, GLASS, PEDRA = 0, 1, 22

SHELTER_TOP = 0.56
PLATFORM_H = 0.08

def gy(y):
    """Converte altura desejada no mundo (m) para altura no arquivo JSON."""
    if y < PLATFORM_H:
        return y * (SHELTER_TOP / PLATFORM_H)
    return y + (SHELTER_TOP - PLATFORM_H)

# Paleta estilizada coerente com as referências, se.py e theatro.py
ASPHALT      = '3e4450'
MARK_WHITE   = 'f0f2f4'
MARK_YELLOW  = 'f8c828'
TACTILE_YEL  = 'ffd83d'
CHEVRON_BLK  = '262a32'

CONC_LIGHT   = 'ded6c8'
CONC_MID     = 'c2bab0'
CONC_DECK    = 'b3aba0'
CONC_PILLAR  = '9a9690'
CONC_DARK    = '686c74'

CANOPY_GLASS = '7da4d2'
CANOPY_RIB   = 'c5d2e2'
CANOPY_TRIM  = '7a8899'
STEEL_DARK   = '4b5868'
SP_BLUE      = '1c56a8'
RAIL_GREEN   = '1d7c54'
RAIL_GREEN_L = '2d9a6a'

GLOW_WARM    = 'ffe07a'
GLOW_AMBER   = 'ffba28'

FLAG_GREEN   = '1d8f44'
FLAG_YELLOW  = 'f5d226'
FLAG_BLUE    = '1d468c'
POLE_METAL   = 'b8c2ce'

BENCH_STONE  = '7a7e86'
BENCH_WOOD   = 'a87444'

points, index, tris, tones, palette = [], {}, [], [], {}

def _norm(v):
    l = math.sqrt(v[0]*v[0] + v[1]*v[1] + v[2]*v[2])
    return (v[0]/l, v[1]/l, v[2]/l) if l > 1e-9 else (0.0, 1.0, 0.0)

def _sub(a, b): return (a[0]-b[0], a[1]-b[1], a[2]-b[2])
def _add(a, b): return (a[0]+b[0], a[1]+b[1], a[2]+b[2])
def _mul(a, s): return (a[0]*s, a[1]*s, a[2]*s)
def _cross(a, b): return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])

def tri_raw(a, b, c, colour, kind, out):
    u, v = _sub(b, a), _sub(c, a)
    n = _cross(u, v)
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

def tri(a, b, c, colour, kind, out):
    tri_raw((a[0], gy(a[1]), a[2]), (b[0], gy(b[1]), b[2]), (c[0], gy(c[1]), c[2]), colour, kind, out)

def quad(a, b, c, d, colour, kind, out):
    tri(a, b, c, colour, kind, out)
    tri(a, c, d, colour, kind, out)

def box(x0, x1, y0, y1, z0, z1, colour, kind=LISO, bottom=False, top=True, sides=True):
    if sides:
        quad((x0,y0,z1), (x1,y0,z1), (x1,y1,z1), (x0,y1,z1), colour, kind, (0,0,1))
        quad((x1,y0,z0), (x0,y0,z0), (x0,y1,z0), (x1,y1,z0), colour, kind, (0,0,-1))
        quad((x1,y0,z1), (x1,y0,z0), (x1,y1,z0), (x1,y1,z1), colour, kind, (1,0,0))
        quad((x0,y0,z0), (x0,y0,z1), (x0,y1,z1), (x0,y1,z0), colour, kind, (-1,0,0))
    if top:
        quad((x0,y1,z1), (x1,y1,z1), (x1,y1,z0), (x0,y1,z0), colour, kind, (0,1,0))
    if bottom:
        quad((x0,y0,z0), (x1,y0,z0), (x1,y0,z1), (x0,y0,z1), colour, kind, (0,-1,0))

def cyl(cx, cz, r0, r1, y0, y1, segs, colour, kind=LISO, cap_top=True, cap_bot=False):
    for i in range(segs):
        a0 = i * math.tau / segs
        a1 = (i + 1) * math.tau / segs
        c0, s0 = math.cos(a0), math.sin(a0)
        c1, s1 = math.cos(a1), math.sin(a1)
        p0 = (cx + r0*c0, y0, cz + r0*s0)
        p1 = (cx + r0*c1, y0, cz + r0*s1)
        q0 = (cx + r1*c0, y1, cz + r1*s0)
        q1 = (cx + r1*c1, y1, cz + r1*s1)
        am = (a0 + a1) * 0.5
        out = (math.cos(am), (r0 - r1) / max(y1 - y0, 0.01), math.sin(am))
        quad(p0, p1, q1, q0, colour, kind, out)
        if cap_top and r1 > 0.005:
            tri((cx, y1, cz), q0, q1, colour, kind, (0, 1, 0))
        if cap_bot and r0 > 0.005:
            tri((cx, y0, cz), p1, p0, colour, kind, (0, -1, 0))

def flat_grid(x0, x1, z0, z1, y, nx, nz, colour, kind=LISO):
    for ix in range(nx):
        xa = x0 + (x1 - x0) * ix / nx
        xb = x0 + (x1 - x0) * (ix + 1) / nx
        for iz in range(nz):
            za = z0 + (z1 - z0) * iz / nz
            zb = z0 + (z1 - z0) * (iz + 1) / nz
            quad((xa,y,zb), (xb,y,zb), (xb,y,za), (xa,y,za), colour, kind, (0,1,0))

def arrow_x(cx, cz, dir_x, y=0.036, col=MARK_WHITE):
    """Seta horizontal de fluxo na pista apontando em dir_x (+1 leste, -1 oeste)."""
    shaft_x0 = cx - dir_x * 1.15
    shaft_x1 = cx + dir_x * 0.25
    xa, xb = min(shaft_x0, shaft_x1), max(shaft_x0, shaft_x1)
    box(xa, xb, 0.02, y, cz - 0.16, cz + 0.16, col, LISO)
    tip = (cx + dir_x * 1.25, y, cz)
    bl = (cx + dir_x * 0.15, y, cz - 0.48)
    br = (cx + dir_x * 0.15, y, cz + 0.48)
    tri(tip, bl, br, col, LISO, (0, 1, 0))

LETTERS = {
    'A': ["01110","10001","10001","11111","10001","10001","10001"],
    'B': ["11110","10001","10001","11110","10001","10001","11110"],
    'C': ["01111","10000","10000","10000","10000","10000","01111"],
    'D': ["11110","10001","10001","10001","10001","10001","11110"],
    'E': ["11111","10000","10000","11110","10000","10000","11111"],
    'I': ["111","010","010","010","010","010","111"],
    'N': ["10001","11001","10101","10011","10001","10001","10001"],
    'R': ["11110","10001","10001","11110","10100","10010","10001"],
}

def draw_text_z(text, cx, cy, z, facing, px_w, px_h, colour=MARK_WHITE, depth=0.025):
    rows, gap = 7, 1
    total_cols = sum(len(LETTERS[ch][0]) for ch in text) + gap * max(0, len(text) - 1)
    start_x = -total_cols * px_w * 0.5
    col_off = 0
    for ch in text:
        pat = LETTERS[ch]
        w = len(pat[0])
        for r, row in enumerate(pat):
            for c, bit in enumerate(row):
                if bit != '1':
                    continue
                lx = start_x + (col_off + c) * px_w
                ly = cy + (rows * 0.5 - r - 1) * px_h
                if facing > 0:
                    x0, x1 = cx + lx, cx + lx + px_w
                    zf = z + depth
                else:
                    x0, x1 = cx - lx - px_w, cx - lx
                    zf = z - depth
                quad((x0, ly, zf), (x1, ly, zf), (x1, ly + px_h, zf), (x0, ly + px_h, zf),
                     colour, LISO, (0, 0, facing))
        col_off += w + gap

def draw_text_x(text, x, cy, cz, facing, px_w, px_h, colour=MARK_WHITE, depth=0.025):
    rows, gap = 7, 1
    total_cols = sum(len(LETTERS[ch][0]) for ch in text) + gap * max(0, len(text) - 1)
    start_u = -total_cols * px_w * 0.5
    col_off = 0
    for ch in text:
        pat = LETTERS[ch]
        w = len(pat[0])
        for r, row in enumerate(pat):
            for c, bit in enumerate(row):
                if bit != '1':
                    continue
                lu = start_u + (col_off + c) * px_w
                ly = cy + (rows * 0.5 - r - 1) * px_h
                if facing > 0:
                    za, zb = cz - lu - px_w, cz - lu
                    xa = x + depth
                else:
                    za, zb = cz + lu, cz + lu + px_w
                    xa = x - depth
                quad((xa, ly, zb if facing > 0 else za),
                     (xa, ly, za if facing > 0 else zb),
                     (xa, ly + px_h, za if facing > 0 else zb),
                     (xa, ly + px_h, zb if facing > 0 else za),
                     colour, LISO, (facing, 0, 0))
        col_off += w + gap

# --- Geometria principal (lote 48 x 38 m -> x:-24..24, z:-19..19) ------------
PLAT_X0, PLAT_X1 = -15.2, 17.6
# 4 plataformas (z_center, largura, direção da via logo ao sul)
BAYS = [
    ('A', -16.2, 2.4),
    ('B', -6.4,  2.4),
    ('C',  3.4,  2.4),
    ('D', 13.1,  2.2),
]
# 3 vias internas com DUAS faixas completas (7,2 m cada: parada + passagem!)
ROADWAYS = [
    # (z_norte, z_sul, dir_x_fluxo, z_baia_parada, z_faixa_passagem)
    (-14.9, -7.7,  1, -13.1, -9.5),   # Via 1 (Leste -> Rua São Francisco)
    (-5.1,   2.1, -1,  -3.3,  0.3),   # Via 2 (Oeste <- da Rua São Francisco p/ Av. 23 de Maio)
    (4.7,   11.9,  1,   6.5, 10.1),   # Via 3 (Leste -> Rua São Francisco)
]
PILLAR_XS = [-12.6, -5.0, 2.6, 10.2, 15.8]

# --- 1. Asfalto liso e sinalização de duas faixas ------------------------------
def ground_and_markings():
    flat_grid(-23.8, 23.8, -18.8, 18.8, 0.015, 10, 8, ASPHALT, LISO)

    # Calçada norte de ligação com a Praça da Bandeira
    box(-23.8, 23.8, 0.015, 0.075, -18.8, -17.5, CONC_LIGHT, PEDRA)
    box(-23.8, 23.8, 0.015, 0.082, -17.55, -17.32, MARK_YELLOW, LISO)

    # Sinalização das 3 vias de DUAS faixas (parada/manobra + passagem)
    for zn, zs, dx, z_stop, z_pass in ROADWAYS:
        z_mid = (zn + zs) * 0.5
        # Linha tracejada central separando faixa de parada da faixa de passagem
        x = -14.8
        while x < 17.0:
            box(x, min(x + 2.1, 17.4), 0.02, 0.032, z_mid - 0.08, z_mid + 0.08, MARK_WHITE, LISO)
            x += 3.9
        # Demarcação amarela de baia de parada/embarque (com área reservada p/ ônibus 13 m)
        bx0, bx1 = -6.8, 6.8
        box(bx0, bx1, 0.02, 0.034, z_stop + 1.50, z_stop + 1.66, MARK_YELLOW, LISO)
        for ex in (bx0, bx1):
            box(ex - 0.09, ex + 0.09, 0.02, 0.034, zn + 0.15, z_stop + 1.66, MARK_YELLOW, LISO)
        # Setas direcionais brancas na faixa de passagem (mostram fluxo contínuo)
        for ax in (-10.8, 0.0, 11.4):
            arrow_x(ax, z_pass, dx)
        # Setas de entrada/saída nas duas pontas da via
        arrow_x(-19.5 if dx > 0 else 20.5, z_pass, dx)
        arrow_x(20.5 if dx > 0 else -19.5, z_stop, dx)

    # Faixa tracejada na pista sul frontal (acesso para SW/SE -> Av. 23 de Maio)
    x = -15.5
    while x < 18.0:
        box(x, min(x + 2.2, 18.4), 0.02, 0.032, 16.4, 16.56, MARK_WHITE, LISO)
        x += 4.2

    # Faixa de pedestres sudoeste (totalmente separada da ilha chevron!)
    for k in range(5):
        zz = 14.5 + k * 0.78
        box(-22.4, -19.4, 0.02, 0.035, zz, zz + 0.42, MARK_WHITE, LISO)

    # Ilha guia curva amarela/preta na curva SW (baixa: y <= 0.15 < SHIN=0.45)
    for k in range(7):
        a0 = math.radians(102 + k * 10)
        a1 = math.radians(102 + (k + 1) * 10)
        col = MARK_YELLOW if k % 2 == 0 else CHEVRON_BLK
        ri, ro = 3.5, 4.0
        cx_i, cz_i = -13.5, 14.4
        p0 = (cx_i + ri * math.cos(a0), 0.145, cz_i + ri * math.sin(a0))
        p1 = (cx_i + ri * math.cos(a1), 0.145, cz_i + ri * math.sin(a1))
        q0 = (cx_i + ro * math.cos(a0), 0.145, cz_i + ro * math.sin(a0))
        q1 = (cx_i + ro * math.cos(a1), 0.145, cz_i + ro * math.sin(a1))
        quad(p0, p1, q1, q0, col, LISO, (0, 1, 0))
        quad((q0[0], 0.015, q0[2]), (q1[0], 0.015, q1[2]), q1, q0, col, LISO,
             (math.cos((a0 + a1) * 0.5), 0, math.sin((a0 + a1) * 0.5)))

# --- 2. Plataformas, meios-fios amarelos, bancos, pilares e placas A–D -------
def platforms():
    for label, cz, pw in BAYS:
        z0, z1 = cz - pw * 0.5, cz + pw * 0.5
        flat_grid(PLAT_X0, PLAT_X1, z0 + 0.22, z1 - 0.22, 0.125, 8, 1, CONC_LIGHT, PEDRA)
        box(PLAT_X0, PLAT_X1, 0.015, 0.135, z0, z0 + 0.22, MARK_YELLOW, LISO)
        box(PLAT_X0, PLAT_X1, 0.015, 0.135, z1 - 0.22, z1, MARK_YELLOW, LISO)
        # Pontas chanfradas em amarelo
        for sx, ex in ((-1, PLAT_X0), (1, PLAT_X1)):
            tip = ex + sx * 1.1
            hw = pw * 0.5
            for iz_s in (-1, 1):
                ze = cz + iz_s * hw
                zm = cz + iz_s * (hw - 0.36)
                if sx < 0:
                    tri((ex, 0.135, ze), (ex, 0.135, cz), (tip, 0.135, zm), MARK_YELLOW, LISO, (0, 1, 0))
                    quad((ex, 0.015, ze), (tip, 0.015, zm), (tip, 0.135, zm), (ex, 0.135, ze), MARK_YELLOW, LISO, (sx, 0, iz_s))
                else:
                    tri((ex, 0.135, cz), (ex, 0.135, ze), (tip, 0.135, zm), MARK_YELLOW, LISO, (0, 1, 0))
                    quad((tip, 0.015, zm), (ex, 0.015, ze), (ex, 0.135, ze), (tip, 0.135, zm), MARK_YELLOW, LISO, (sx, 0, iz_s))
            if sx < 0:
                quad((tip, 0.015, cz - (hw - 0.36)), (tip, 0.015, cz + (hw - 0.36)),
                     (tip, 0.135, cz + (hw - 0.36)), (tip, 0.135, cz - (hw - 0.36)), MARK_YELLOW, LISO, (-1, 0, 0))
                quad((ex, 0.135, cz - (hw - 0.36)), (tip, 0.135, cz - (hw - 0.36)),
                     (tip, 0.135, cz + (hw - 0.36)), (ex, 0.135, cz + (hw - 0.36)), MARK_YELLOW, LISO, (0, 1, 0))
            else:
                quad((tip, 0.015, cz + (hw - 0.36)), (tip, 0.015, cz - (hw - 0.36)),
                     (tip, 0.135, cz - (hw - 0.36)), (tip, 0.135, cz + (hw - 0.36)), MARK_YELLOW, LISO, (1, 0, 0))
                quad((tip, 0.135, cz - (hw - 0.36)), (ex, 0.135, cz - (hw - 0.36)),
                     (ex, 0.135, cz + (hw - 0.36)), (tip, 0.135, cz + (hw - 0.36)), MARK_YELLOW, LISO, (0, 1, 0))

        # Faixas táteis amarelas internas
        box(PLAT_X0 + 0.3, PLAT_X1 - 0.3, 0.125, 0.145, z0 + 0.36, z0 + 0.58, TACTILE_YEL, LISO)
        box(PLAT_X0 + 0.3, PLAT_X1 - 0.3, 0.125, 0.145, z1 - 0.58, z1 - 0.36, TACTILE_YEL, LISO)

        # Bancos baixos entre pilares (< SHIN=0.45 -> não prende carros!)
        for bx in (-8.8, -1.2, 6.4, 13.0):
            box(bx - 1.05, bx + 1.05, 0.125, 0.34, cz - 0.32, cz + 0.32, BENCH_STONE, PEDRA)
            box(bx - 1.08, bx + 1.08, 0.34, 0.42, cz - 0.36, cz + 0.36, BENCH_WOOD, LISO)

        # Pilares altos até 4.38 m (SEPARADOS do teto em 4.46 m -> sem colisor gigante!)
        for idx, px in enumerate(PILLAR_XS):
            box(px - 0.22, px + 0.22, 0.18, 4.38, cz - 0.20, cz + 0.20, CONC_PILLAR, PEDRA, bottom=True, top=True)
            box(px - 0.26, px + 0.26, 0.18, 0.56, cz - 0.24, cz + 0.24, CONC_DARK, PEDRA, bottom=True, top=True)
            if idx in (0, 2, 4):
                sy0, sy1 = 2.85, 3.55
                for side_z in (-1, 1):
                    sz = cz + side_z * 0.21
                    sz_out = sz + side_z * 0.06
                    box(px - 0.34, px + 0.34, sy0, sy1, min(sz, sz_out), max(sz, sz_out), SP_BLUE, LISO)
                    draw_text_z(label, px, (sy0 + sy1) * 0.5, sz_out + side_z * 0.005, side_z, 0.078, 0.072, MARK_WHITE, 0.015)

# --- 3. Coberturas abobadadas altas (beiral 4.50 m > bus_eletrico 3.48 m!) ---
ROOF_X0, ROOF_X1 = -15.6, 18.0
ROOF_HALF_W = 1.88
ROOF_EAVE_Y = 4.50
ROOF_RISE = 1.48
ARCH_SEGS = 12

def _arch_yz(cz, t):
    u = t * 2.0 - 1.0
    z = cz + u * ROOF_HALF_W
    base = ROOF_RISE * math.sqrt(0.12)
    y = ROOF_EAVE_Y + (ROOF_RISE * math.sqrt(max(0.0, 1.0 - 0.88 * u * u)) - base) / (1.0 - math.sqrt(0.12))
    return y, z

def arched_canopies():
    n_bays = 10
    bay_len = (ROOF_X1 - ROOF_X0) / n_bays
    for label, cz, _pw in BAYS:
        for ib in range(n_bays):
            xa = ROOF_X0 + ib * bay_len
            xb = xa + bay_len
            col = CANOPY_GLASS if ib % 2 == 0 else CANOPY_RIB
            kind = GLASS if ib % 2 == 0 else LISO
            for s in range(ARCH_SEGS):
                y0, z0 = _arch_yz(cz, s / ARCH_SEGS)
                y1, z1 = _arch_yz(cz, (s + 1) / ARCH_SEGS)
                n_out = _norm((0.0, z1 - z0, -(y1 - y0)))
                n_in = (-n_out[0], -n_out[1], -n_out[2])
                quad((xa, y0 + 0.08, z0), (xb, y0 + 0.08, z0), (xb, y1 + 0.08, z1), (xa, y1 + 0.08, z1), col, kind, n_out)
                quad((xa, y0, z0), (xa, y1, z1), (xb, y1, z1), (xb, y0, z0), CANOPY_RIB if kind == LISO else col, kind, n_in)

        for side_z in (-1, 1):
            ze = cz + side_z * ROOF_HALF_W
            box(ROOF_X0, ROOF_X1, ROOF_EAVE_Y - 0.16, ROOF_EAVE_Y + 0.18,
                min(ze, ze + side_z * 0.14), max(ze, ze + side_z * 0.14), CANOPY_TRIM, LISO, bottom=True)
            box(ROOF_X0, ROOF_X1, ROOF_EAVE_Y - 0.02, ROOF_EAVE_Y + 0.12,
                ze + side_z * 0.135 if side_z > 0 else ze - 0.16,
                ze + side_z * 0.16 if side_z > 0 else ze - 0.135, SP_BLUE, LISO)

        for ib in range(n_bays + 1):
            rx = ROOF_X0 + ib * bay_len
            rw = 0.09 if ib in (0, n_bays) else 0.065
            for s in range(ARCH_SEGS):
                y0, z0 = _arch_yz(cz, s / ARCH_SEGS)
                y1, z1 = _arch_yz(cz, (s + 1) / ARCH_SEGS)
                dx0, dx1 = rx - rw, rx + rw
                dy0, dy1 = -0.15, 0.02
                n_side = _norm((0.0, z1 - z0, -(y1 - y0)))
                quad((dx0, y0 + dy0, z0), (dx1, y0 + dy0, z0), (dx1, y1 + dy0, z1), (dx0, y1 + dy0, z1),
                     STEEL_DARK, LISO, (-n_side[0], -n_side[1], -n_side[2]))
                quad((dx0, y0 + dy0, z0), (dx0, y1 + dy0, z1), (dx0, y1 + dy1, z1), (dx0, y0 + dy1, z0), STEEL_DARK, LISO, (-1, 0, 0))
                quad((dx1, y0 + dy1, z0), (dx1, y1 + dy1, z1), (dx1, y1 + dy0, z1), (dx1, y0 + dy0, z0), STEEL_DARK, LISO, (1, 0, 0))

        # Viga longitudinal central (acima do topo dos pilares em y=4.38!)
        box(ROOF_X0 + 0.1, ROOF_X1 - 0.1, 4.46, 4.68, cz - 0.24, cz + 0.24, STEEL_DARK, LISO, bottom=True)
        for px in PILLAR_XS:
            box(px - 0.12, px + 0.12, 4.46, 4.60, cz - ROOF_HALF_W + 0.08, cz + ROOF_HALF_W - 0.08, STEEL_DARK, LISO, bottom=True)
        for lx in (-10.0, -3.0, 4.0, 11.0, 15.0):
            box(lx - 0.45, lx + 0.45, 4.41, 4.46, cz - 0.16, cz + 0.16, GLOW_WARM, LISO, bottom=True)

        for ex, facing in ((ROOF_X0, -1), (ROOF_X1, 1)):
            for s in range(ARCH_SEGS):
                y0, z0 = _arch_yz(cz, s / ARCH_SEGS)
                y1, z1 = _arch_yz(cz, (s + 1) / ARCH_SEGS)
                tri((ex, ROOF_EAVE_Y + 0.06, cz), (ex, y0 + 0.06, z0), (ex, y1 + 0.06, z1), CANOPY_TRIM, LISO, (facing, 0, 0))
            if facing < 0:
                box(ex - 0.14, ex - 0.02, ROOF_EAVE_Y + 0.24, ROOF_EAVE_Y + 0.80, cz - 0.42, cz + 0.42, SP_BLUE, LISO)
                draw_text_x(label, ex - 0.14, ROOF_EAVE_Y + 0.52, cz, -1, 0.068, 0.062, MARK_WHITE, 0.015)

    # Placa frontal "BANDEIRA" no beiral sul da Plataforma D
    box(-3.6, 4.4, ROOF_EAVE_Y - 0.04, ROOF_EAVE_Y + 0.62, 13.1 + ROOF_HALF_W + 0.16, 13.1 + ROOF_HALF_W + 0.28, SP_BLUE, LISO)
    draw_text_z('BANDEIRA', 0.4, ROOF_EAVE_Y + 0.29, 13.1 + ROOF_HALF_W + 0.28, 1, 0.125, 0.068, GLOW_AMBER, 0.02)

# --- 4. Passarela transversal central coberta (y >= 6.08 > HIP) ---------------
def transverse_skybridge():
    cx = 2.6
    hw = 1.65
    z0, z1 = -17.6, 15.2
    y_bot, y_eave, y_top = 6.08, 7.12, 7.88
    box(cx - hw, cx + hw, y_bot, y_bot + 0.28, z0, z1, CONC_LIGHT, PEDRA, bottom=True)
    for sx in (-1, 1):
        wx = cx + sx * (hw - 0.06)
        quad((wx, y_bot + 0.28, z0), (wx, y_bot + 0.28, z1), (wx, y_eave, z1), (wx, y_eave, z0), CANOPY_GLASS, GLASS, (sx, 0, 0))
        quad((wx - sx * 0.06, y_bot + 0.28, z1), (wx - sx * 0.06, y_bot + 0.28, z0),
             (wx - sx * 0.06, y_eave, z0), (wx - sx * 0.06, y_eave, z1), CANOPY_GLASS, GLASS, (-sx, 0, 0))
        box(wx - 0.08, wx + 0.08, y_bot + 0.22, y_bot + 0.62, z0, z1, CONC_MID, PEDRA)
        z = z0
        while z <= z1 + 0.05:
            box(wx - 0.09, wx + 0.09, y_bot + 0.26, y_eave + 0.06, z - 0.06, z + 0.06, STEEL_DARK, LISO)
            z += 3.64
    n_z, n_a = 8, 8
    for iz in range(n_z):
        za = z0 + (z1 - z0) * iz / n_z
        zb = z0 + (z1 - z0) * (iz + 1) / n_z
        col = CANOPY_RIB if iz % 2 == 0 else CANOPY_GLASS
        kind = LISO if iz % 2 == 0 else GLASS
        for ia in range(n_a):
            u0 = (ia / n_a) * 2.0 - 1.0
            u1 = ((ia + 1) / n_a) * 2.0 - 1.0
            x0, x1 = cx + u0 * (hw + 0.22), cx + u1 * (hw + 0.22)
            yy0 = y_eave + (y_top - y_eave) * (1.0 - u0 * u0)
            yy1 = y_eave + (y_top - y_eave) * (1.0 - u1 * u1)
            n_out = _norm((-(yy1 - yy0), x1 - x0, 0.0))
            quad((x0, yy0 + 0.07, za), (x1, yy1 + 0.07, za), (x1, yy1 + 0.07, zb), (x0, yy0 + 0.07, zb), col, kind, n_out)
            quad((x0, yy0, zb), (x1, yy1, zb), (x1, yy1, za), (x0, yy0, za), col, kind, (-n_out[0], -n_out[1], -n_out[2]))
    for ez, fz in ((z0, -1), (z1, 1)):
        for ia in range(n_a):
            u0 = (ia / n_a) * 2.0 - 1.0
            u1 = ((ia + 1) / n_a) * 2.0 - 1.0
            x0, x1 = cx + u0 * (hw + 0.22), cx + u1 * (hw + 0.22)
            yy0 = y_eave + (y_top - y_eave) * (1.0 - u0 * u0)
            yy1 = y_eave + (y_top - y_eave) * (1.0 - u1 * u1)
            tri((cx, y_eave, ez), (x0, yy0 + 0.07, ez), (x1, yy1 + 0.07, ez), CANOPY_TRIM, LISO, (0, 0, fz))
    for lz in (-11.3, -1.5, 8.3):
        box(cx - 0.35, cx + 0.35, y_bot - 0.05, y_bot, lz - 0.45, lz + 0.45, GLOW_WARM, LISO, bottom=True)

# --- 5. Passarela curva elevada (soffit >= 5.10 m, livre para bus_eletrico!) --
def _catmull(pts, samples_per_seg=4):
    out = []
    n = len(pts)
    for i in range(n - 1):
        p0 = pts[max(0, i - 1)]
        p1 = pts[i]
        p2 = pts[i + 1]
        p3 = pts[min(n - 1, i + 2)]
        steps = samples_per_seg if i < n - 2 else samples_per_seg + 1
        for k in range(steps):
            t = k / samples_per_seg
            t2, t3 = t * t, t * t * t
            res = []
            for d in range(3):
                res.append(0.5 * (
                    2*p1[d]
                    + (-p0[d] + p2[d]) * t
                    + (2*p0[d] - 5*p1[d] + 4*p2[d] - p3[d]) * t2
                    + (-p0[d] + 3*p1[d] - 3*p2[d] + p3[d]) * t3
                ))
            out.append(tuple(res))
    return out

PASSARELA_CTRL = [
    (-22.0, 5.65, -14.8),
    (-21.8, 6.05, -6.5),
    (-20.4, 6.45,  3.2),
    (-16.8, 6.60, 12.2),
    (-8.2,  6.55, 16.4),
    (2.6,   6.12, 16.4),
    (13.0,  5.90, 16.6),
    (20.6,  5.65, 16.8),
]

def curved_passarela():
    path = _catmull(PASSARELA_CTRL, samples_per_seg=4)
    half_w = 1.15
    thick = 0.50

    left_top, right_top, left_bot, right_bot, side_n = [], [], [], [], []
    for i, p in enumerate(path):
        p_prev = path[max(0, i - 1)]
        p_next = path[min(len(path) - 1, i + 1)]
        tx, tz = p_next[0] - p_prev[0], p_next[2] - p_prev[2]
        tl = math.hypot(tx, tz) or 1.0
        tx, tz = tx / tl, tz / tl
        nx, nz = -tz, tx
        left_top.append((p[0] - nx * half_w, p[1], p[2] - nz * half_w))
        right_top.append((p[0] + nx * half_w, p[1], p[2] + nz * half_w))
        left_bot.append((p[0] - nx * (half_w - 0.14), p[1] - thick, p[2] - nz * (half_w - 0.14)))
        right_bot.append((p[0] + nx * (half_w - 0.14), p[1] - thick, p[2] + nz * (half_w - 0.14)))
        side_n.append((nx, 0.0, nz))

    for i in range(len(path) - 1):
        quad(left_top[i], right_top[i], right_top[i+1], left_top[i+1], CONC_DECK, PEDRA, (0, 1, 0))
        quad(right_bot[i], left_bot[i], left_bot[i+1], right_bot[i+1], CONC_LIGHT, PEDRA, (0, -1, 0))
        nl = (-side_n[i][0], -0.22, -side_n[i][2])
        nr = (side_n[i][0], -0.22, side_n[i][2])
        quad(left_bot[i], left_top[i], left_top[i+1], left_bot[i+1], CONC_LIGHT, PEDRA, nl)
        quad(right_top[i], right_bot[i], right_bot[i+1], right_top[i+1], CONC_LIGHT, PEDRA, nr)
        for arr, sgn in ((left_top, -1), (right_top, 1)):
            mx_seg = (arr[i][0] + arr[i+1][0]) * 0.5
            mz_seg = (arr[i][2] + arr[i+1][2]) * 0.5
            if sgn < 0 and 1.0 <= mx_seg <= 4.2 and 14.0 <= mz_seg <= 16.4:
                continue
            for h_rail, rad in ((1.02, 0.045), (0.56, 0.03)):
                a0 = (arr[i][0], arr[i][1] + h_rail, arr[i][2])
                a1 = (arr[i+1][0], arr[i+1][1] + h_rail, arr[i+1][2])
                dx, dz = side_n[i][0] * rad, side_n[i][2] * rad
                quad((a0[0]+dx, a0[1]-rad, a0[2]+dz), (a1[0]+dx, a1[1]-rad, a1[2]+dz),
                     (a1[0]+dx, a1[1]+rad, a1[2]+dz), (a0[0]+dx, a0[1]+rad, a0[2]+dz), RAIL_GREEN_L, LISO, (side_n[i][0], 0, side_n[i][2]))
                quad((a1[0]-dx, a1[1]-rad, a1[2]-dz), (a0[0]-dx, a0[1]-rad, a0[2]-dz),
                     (a0[0]-dx, a0[1]+rad, a0[2]-dz), (a1[0]-dx, a1[1]+rad, a1[2]-dz), RAIL_GREEN, LISO, (-side_n[i][0], 0, -side_n[i][2]))
                quad((a0[0]-dx, a0[1]+rad, a0[2]-dz), (a1[0]-dx, a1[1]+rad, a1[2]-dz),
                     (a1[0]+dx, a1[1]+rad, a1[2]+dz), (a0[0]+dx, a0[1]+rad, a0[2]+dz), RAIL_GREEN_L, LISO, (0, 1, 0))
                quad((a0[0]+dx, a0[1]-rad, a0[2]+dz), (a1[0]+dx, a1[1]-rad, a1[2]+dz),
                     (a1[0]-dx, a1[1]-rad, a1[2]-dz), (a0[0]-dx, a0[1]-rad, a0[2]-dz), RAIL_GREEN, LISO, (0, -1, 0))
            p_b = arr[i]
            box(p_b[0] - 0.032, p_b[0] + 0.032, p_b[1] + 0.01, p_b[1] + 1.04, p_b[2] - 0.032, p_b[2] + 0.032, RAIL_GREEN, LISO)
        if i % 2 == 1:
            pm = _mul(_add(left_bot[i], right_bot[i]), 0.5)
            box(pm[0] - 0.28, pm[0] + 0.28, pm[1] - 0.04, pm[1], pm[2] - 0.22, pm[2] + 0.22, GLOW_WARM, LISO, bottom=True)

    quad(left_bot[0], right_bot[0], right_top[0], left_top[0], CONC_MID, PEDRA, (0, 0, -1))
    quad(right_bot[-1], left_bot[-1], left_top[-1], right_top[-1], CONC_MID, PEDRA, (1, 0, 0))

    # Conector ligando a passarela curva à passarela transversal (x=2.6)
    box(1.0, 4.2, 5.75, 6.12, 15.22, 16.0, CONC_DECK, PEDRA, bottom=True)
    for sx in (-1, 1):
        wx = 2.6 + sx * 1.55
        box(wx - 0.04, wx + 0.04, 6.12, 7.12, 15.22, 16.0, RAIL_GREEN, LISO)

    # Pilares em Y esculpidos (capitel separado acima de HIP=2.2 -> colisor só no fuste!)
    # Posicionados cuidadosamente FORA das 3 vias de ônibus para nunca bloquear a passagem!
    pier_spots = [
        (-22.2, 6.02, -7.2),   # borda oeste (alinhado com Plataforma B)
        (-19.8, 6.48,  3.8),   # borda oeste (alinhado com Plataforma C)
        (-8.6,  6.55, 16.5),   # borda sul (fora das rampas SW e SE)
        (13.2,  5.90, 16.6),   # borda sul (alinhado ao lado da rampa SE)
    ]
    for px, py, pz in pier_spots:
        cap_y = py - thick - 0.06
        cyl(px, pz, 0.32, 0.42, 0.08, cap_y - 0.69, 8, CONC_PILLAR, PEDRA, cap_top=True, cap_bot=True)
        cyl(px, pz, 0.42, 0.88, cap_y - 0.65, cap_y, 8, CONC_LIGHT, PEDRA, cap_top=True, cap_bot=True)

    # Torres de escada compactas nos cantos NW e SE (bem fora das pistas!)
    _stair_tower(-23.5, -20.5, -18.2, -15.2, 5.62, 'south')
    _stair_tower(20.6, 23.4, 15.4, 18.2, 5.62, 'west')

def _stair_tower(x0, x1, z0, z1, h, exit_dir):
    box(x0, x1, 0.08, h - 0.35, z0, z1, CONC_LIGHT, PEDRA, bottom=True)
    box(x0 - 0.08, x1 + 0.08, h - 0.35, h, z0 - 0.08, z1 + 0.08, CONC_MID, PEDRA, bottom=True)
    box(x0 + 0.35, x1 - 0.35, 0.85, h - 0.85, z0 - 0.04, z1 + 0.04, CANOPY_GLASS, GLASS, top=False)
    box(x0 - 0.04, x1 + 0.04, 0.85, h - 0.85, z0 + 0.35, z1 - 0.35, CANOPY_GLASS, GLASS, top=False)
    for edge in ((x0, x1, z0, z0 + 0.08), (x0, x1, z1 - 0.08, z1), (x0, x0 + 0.08, z0, z1), (x1 - 0.08, x1, z0, z1)):
        if exit_dir == 'south' and edge[2] > z1 - 0.2:
            continue
        if exit_dir == 'west' and edge[1] < x0 + 0.2:
            continue
        box(edge[0], edge[1], h, h + 1.0, edge[2], edge[3], RAIL_GREEN, LISO)
    for s in range(9):
        sy = 0.22 + (h - 0.35) * s / 9
        if exit_dir == 'south':
            box(x0 + 0.3, x1 - 0.3, sy, sy + 0.14, z0 + 0.2 + s * 0.26, z0 + 0.46 + s * 0.26, CONC_DARK, PEDRA)
        else:
            box(x0 + 0.2 + s * 0.26, x0 + 0.46 + s * 0.26, sy, sy + 0.14, z0 + 0.3, z1 - 0.3, CONC_DARK, PEDRA)

# --- 6. Mastro e Bandeira do Brasil -------------------------------------------
def brazil_flag():
    fx, fz = -17.0, -17.8
    cyl(fx, fz, 0.40, 0.34, 0.08, 0.42, 8, CONC_DARK, PEDRA, cap_top=True, cap_bot=True)
    cyl(fx, fz, 0.09, 0.06, 0.42, 10.6, 8, POLE_METAL, LISO, cap_top=True)
    cyl(fx, fz, 0.14, 0.14, 10.6, 10.85, 8, FLAG_YELLOW, LISO, cap_top=True)
    segs, length = 6, 2.8
    y0, y1 = 8.75, 10.35
    ym = (y0 + y1) * 0.5
    def _wave(u): return fz + 0.22 * math.sin(u * math.tau * 0.85)
    for i in range(segs):
        u0, u1 = i / segs, (i + 1) / segs
        xa, xb = fx + 0.08 + u0 * length, fx + 0.08 + u1 * length
        za, zb = _wave(u0), _wave(u1)
        quad((xa, y0, za), (xb, y0, zb), (xb, y1, zb), (xa, y1, za), FLAG_GREEN, LISO, (0, 0, 1))
        quad((xb, y0, zb - 0.015), (xa, y0, za - 0.015), (xa, y1, za - 0.015), (xb, y1, zb - 0.015), FLAG_GREEN, LISO, (0, 0, -1))
    l_pts = [
        (fx + 0.08 + 0.22 * length, ym),
        (fx + 0.08 + 0.50 * length, y1 - 0.16),
        (fx + 0.08 + 0.78 * length, ym),
        (fx + 0.08 + 0.50 * length, y0 + 0.16),
    ]
    def _u(x): return (x - (fx + 0.08)) / length
    for off, nz in ((0.02, 1), (-0.035, -1)):
        p = [(x, y, _wave(_u(x)) + off) for x, y in l_pts]
        quad(p[0], p[1], p[2], p[3], FLAG_YELLOW, LISO, (0, 0, nz))
    cx_f, r_g = fx + 0.08 + 0.50 * length, 0.42
    for off, nz in ((0.035, 1), (-0.05, -1)):
        cz_f = _wave(0.5) + off
        for k in range(8):
            a0, a1 = k * math.tau / 8, (k + 1) * math.tau / 8
            tri((cx_f, ym, cz_f),
                (cx_f + r_g * math.cos(a0), ym + r_g * math.sin(a0), cz_f),
                (cx_f + r_g * math.cos(a1), ym + r_g * math.sin(a1), cz_f),
                FLAG_BLUE, LISO, (0, 0, nz))

# --- 7. Guarita de controle compacta (noroeste, fora das vias) ----------------
def control_booth():
    x0, x1, z0, z1 = 18.8, 22.0, -18.2, -15.4
    box(x0, x1, 0.06, 0.92, z0, z1, CONC_DARK, PEDRA, bottom=True)
    box(x0 + 0.12, x1 - 0.12, 0.92, 2.86, z0 + 0.12, z1 - 0.12, '182c44', LISO)
    for cx in (x0 + 0.12, x1 - 0.12):
        for cz in (z0 + 0.12, z1 - 0.12):
            box(cx - 0.08, cx + 0.08, 0.92, 2.88, cz - 0.08, cz + 0.08, STEEL_DARK, LISO)
    box(x0 - 0.22, x1 + 0.22, 2.86, 3.16, z0 - 0.22, z1 + 0.22, CONC_LIGHT, LISO, bottom=True)
    box(x0 - 0.26, x1 + 0.26, 2.98, 3.18, z0 - 0.26, z1 + 0.26, SP_BLUE, LISO)

def build():
    ground_and_markings()
    platforms()
    arched_canopies()
    transverse_skybridge()
    curved_passarela()
    brazil_flag()
    control_booth()

build()

out_path = Path(__file__).resolve().parent.parent / 'bandeira.json'
payload = {
    'points': points,
    'triangles': tris,
    'tones': tones,
    'palette': [[c, k] for (c, k) in palette.keys()],
}
out_path.write_text(json.dumps(payload, separators=(',', ':')))

xs, ys, zs = points[0::3], points[1::3], points[2::3]
print(f"bandeira.json: verts={len(xs)} tris={len(tones)} palette={len(palette)}")
print(f"  bbox x=[{min(xs):.2f}, {max(xs):.2f}] y=[{min(ys):.2f}, {max(ys):.2f}] z=[{min(zs):.2f}, {max(zs):.2f}]")
