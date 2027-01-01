#!/usr/bin/env python3
"""Builds world/roads/dem_real.bin and world/roads/atlas.gd from docs/TRAMPO_Dados.zip.

Real 1:1 Centro layout (rotated 47°) + full Avenida Paulista at 61% scale (rotated 42°),
centered at (0, 0) in a 3 km² square (1732.05 x 1732.05 m). South boundary: Alameda Santos.
Topography: terreno_teste_m.npy (smoothed for driving, Y = h - 750.0).
"""
from __future__ import annotations

import ast
import collections
import csv
import io
import json
import math
import os
import struct
import zipfile
from typing import Dict, List, Optional, Tuple

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ZIP_PATH = os.path.join(ROOT, "docs", "TRAMPO_Dados.zip")
OUT_DEM = os.path.join(ROOT, "world", "roads", "dem_real.bin")
OUT_ATLAS = os.path.join(ROOT, "world", "roads", "atlas.gd")

HALF = 866.0254
RING = HALF - 11.0  # 855.0254 — outer sidewalk ends exactly on HALF
ZERO_ELEV = 750.0

DRIVABLE = {
    "motorway", "trunk", "primary", "secondary", "tertiary", "unclassified",
    "residential", "living_street", "motorway_link", "trunk_link",
    "primary_link", "secondary_link", "tertiary_link", "proposta",
}
STREET_CLASSES = DRIVABLE | {"pedestrian"}

Point = Tuple[float, float]


def dist(a: Point, b: Point) -> float:
    return math.hypot(a[0] - b[0], a[1] - b[1])


def poly_len(pts: List[Point]) -> float:
    return sum(dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def dp_simplify(pts: List[Point], eps: float) -> List[Point]:
    if len(pts) <= 2:
        return pts
    ax, ay = pts[0]
    bx, by = pts[-1]
    abx, aby = bx - ax, by - ay
    ab2 = abx * abx + aby * aby
    max_d = -1.0
    max_i = 0
    for i in range(1, len(pts) - 1):
        px, py = pts[i]
        if ab2 < 1e-9:
            d = math.hypot(px - ax, py - ay)
        else:
            t = max(0.0, min(1.0, ((px - ax) * abx + (py - ay) * aby) / ab2))
            d = math.hypot(px - (ax + t * abx), py - (ay + t * aby))
        if d > max_d:
            max_d = d
            max_i = i
    if max_d > eps:
        left = dp_simplify(pts[: max_i + 1], eps)
        right = dp_simplify(pts[max_i:], eps)
        return left[:-1] + right
    return [pts[0], pts[-1]]


def dedup_pts(pts: List[Point], min_d: float = 16.0) -> List[Point]:
    if len(pts) <= 2:
        return pts
    out = [pts[0]]
    for p in pts[1:-1]:
        if dist(p, out[-1]) >= min_d:
            out.append(p)
    if dist(pts[-1], out[-1]) >= 2.0:
        out.append(pts[-1])
    elif len(out) >= 2:
        out[-1] = pts[-1]
    return out


def clamp_box(pts: List[Point], lim: float = RING) -> List[Point]:
    return [(max(-lim, min(lim, x)), max(-lim, min(lim, z))) for x, z in pts]


def smoothstep(a: float, b: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def box_blur(grid: List[float], cols: int, rows: int, radius: int) -> List[float]:
    if radius <= 0:
        return grid
    tmp = [0.0] * (cols * rows)
    for j in range(rows):
        row = j * cols
        acc = 0.0
        for i in range(-radius, radius + 1):
            acc += grid[row + max(0, min(cols - 1, i))]
        w = 2 * radius + 1
        tmp[row] = acc / w
        for i in range(1, cols):
            add_i = min(cols - 1, i + radius)
            rem_i = max(0, i - radius - 1)
            acc += grid[row + add_i] - grid[row + rem_i]
            tmp[row + i] = acc / w
    out = [0.0] * (cols * rows)
    for i in range(cols):
        acc = 0.0
        for j in range(-radius, radius + 1):
            acc += tmp[max(0, min(rows - 1, j)) * cols + i]
        w = 2 * radius + 1
        out[i] = acc / w
        for j in range(1, rows):
            add_j = min(rows - 1, j + radius)
            rem_j = max(0, j - radius - 1)
            acc += tmp[add_j * cols + i] - tmp[rem_j * cols + i]
            out[j * cols + i] = acc / w
    return out


PAULISTA_Y = 34.0


def write_dem(zf: zipfile.ZipFile) -> None:
    # Base: superficie_estudo_m.npy (topografia REAL Skadi, sem a montanha-russa do
    # terreno_teste_m.npy). Aplicamos blur leve para remover ruído de prédios no Centro,
    # e nivelamos o espigão da Avenida Paulista em um platô plano real (PAULISTA_Y).
    raw_npy = zf.read("dados/superficie_estudo_m.npy")
    bio = io.BytesIO(raw_npy)
    bio.read(6)
    major, minor = struct.unpack("BB", bio.read(2))
    hlen = struct.unpack("<H" if major == 1 else "<I", bio.read(2 if major == 1 else 4))[0]
    hdr = ast.literal_eval(bio.read(hlen).decode("latin1").strip())
    rows, cols = hdr["shape"]
    raw = [v - ZERO_ELEV for v in struct.unpack(f"<{rows * cols}f", bio.read())]
    # Remove apenas ruído fino de telhados/edifícios no Centro (3 passes de radius=6).
    vals = box_blur(box_blur(box_blur(raw, cols, rows, 6), cols, rows, 6), cols, rows, 6)
    # Mistura suave do Centro real até o platô plano da Avenida Paulista (z >= 735..866).
    out: List[float] = [0.0] * len(vals)
    for j in range(rows):
        gz = (j / (rows - 1)) * (HALF * 2.0) - HALF
        t_plat = smoothstep(540.0, 735.0, gz)
        # Na faixa de transição sul (Martins Fontes -> Paulista), garante que nenhum
        # pico de prédio/espigão fique acima da Paulista plana.
        t_cap = smoothstep(480.0, 650.0, gz)
        for i in range(cols):
            gx = (i / (cols - 1)) * (HALF * 2.0) - HALF
            h_c = vals[j * cols + i]
            if t_cap > 0.0:
                h_c = h_c * (1.0 - t_cap) + min(h_c, 22.0) * t_cap
            h = h_c * (1.0 - t_plat) + PAULISTA_Y * t_plat
            # Mantém o platô da Avenida Paulista e Alameda Santos absolutamente plano.
            t_flat = smoothstep(730.0, 748.0, gz)
            h = h * (1.0 - t_flat) + PAULISTA_Y * t_flat
            # Escarpa do Mirante do MASP (lado norte do vão livre, z=680..704):
            # desnível real voltado para o vale da Av. Nove de Julho / Martins Fontes.
            if -205.0 <= gx <= -95.0 and 660.0 <= gz <= 712.0:
                mx = 1.0 - smoothstep(32.0, 52.0, abs(gx - (-151.5)))
                mz = 1.0 - smoothstep(690.0, 706.0, gz)
                mn = smoothstep(662.0, 678.0, gz)
                drop = mx * mz * mn * 10.5
                h -= drop
            out[j * cols + i] = h
    with open(OUT_DEM, "wb") as f:
        f.write(struct.pack("<iif", cols, rows, HALF))
        f.write(struct.pack(f"<{len(out)}f", *out))
    print(f"DEM: {OUT_DEM} ({cols}x{rows}, Y=[{min(out):.2f}, {max(out):.2f}], Paulista platô={PAULISTA_Y:.1f}m)")


def load_data(zf: zipfile.ZipFile):
    trows = list(csv.DictReader(io.TextIOWrapper(zf.open("dados/trechos.csv"), encoding="utf-8-sig"), delimiter=";"))
    pl = json.loads(zf.read("dados/planta_local.json").decode("utf-8"))
    eixos: Dict[int, List[Point]] = {
        tid: [(x - HALF, z - HALF) for x, z in pts] for tid, pts in pl["eixos"]
    }
    santos_rows = list(csv.DictReader(io.TextIOWrapper(zf.open("dados/limite_santos.csv"), encoding="utf-8-sig"), delimiter=";"))
    santos = [(float(r["X"]) - HALF, float(r["Z"]) - HALF) for r in santos_rows]
    return trows, eixos, santos


def bin_centerline(pts: List[Point], axis: str = "x", step: float = 120.0, eps: float = 4.0) -> List[Point]:
    buckets = collections.defaultdict(list)
    for x, z in pts:
        key = round((x if axis == "x" else z) / step)
        buckets[key].append((x, z))
    out: List[Point] = []
    for k in sorted(buckets):
        bp = buckets[k]
        out.append((sum(p[0] for p in bp) / len(bp), sum(p[1] for p in bp) / len(bp)))
    return dedup_pts(dp_simplify(out, eps))


def y_on_line(line: List[Point], x: float) -> float:
    for i in range(len(line) - 1):
        x0, z0 = line[i]
        x1, z1 = line[i + 1]
        if (x0 <= x <= x1) or (x1 <= x <= x0):
            span = x1 - x0
            t = (x - x0) / span if abs(span) > 1e-6 else 0.0
            return z0 + (z1 - z0) * t
    return line[0][1] if x < line[0][0] else line[-1][1]


def fmt_pts(pts: List[Point]) -> str:
    return "[" + ",".join(f"Vector2({x:.1f},{z:.1f})" for x, z in pts) + "]"


def fmt_opts(opts: dict) -> str:
    if not opts:
        return "{}"
    parts = []
    for k, v in opts.items():
        if isinstance(v, bool):
            parts.append(f'"{k}":{"true" if v else "false"}')
        elif isinstance(v, list):
            parts.append(f'"{k}":[{",".join(str(x) for x in v)}]')
        else:
            parts.append(f'"{k}":{v}')
    return "{" + ",".join(parts) + "}"


def build() -> None:
    with zipfile.ZipFile(ZIP_PATH) as zf:
        write_dem(zf)
        trows, eixos, santos = load_data(zf)

    def pts_of(name: str, sector: Optional[str] = "Centro", allow_ped: bool = False, classes: Optional[set] = None) -> List[Point]:
        cls = classes if classes is not None else (STREET_CLASSES if allow_ped else DRIVABLE)
        out: List[Point] = []
        for r in trows:
            if r["nome"] != name:
                continue
            if sector and r["setor"] != sector:
                continue
            if r["classe"] not in cls:
                continue
            out.extend(eixos[int(r["id"])])
        return out

    # --- 1. Avenida Paulista (eixo real limpo, escala 61%) ---
    paulista_pts = pts_of("Avenida Paulista", "Paulista", classes={"primary", "secondary"})
    paulista_mid = bin_centerline(paulista_pts, axis="x", step=160.0, eps=4.0)
    paulista_line = clamp_box([(-RING, paulista_mid[0][1])] + paulista_mid + [(RING, paulista_mid[-1][1])])

    # --- 2. Alameda Santos (borda sul real de limite_santos.csv) ---
    santos_d = dedup_pts(dp_simplify(sorted(santos, key=lambda p: p[0]), 6.0), 80.0)
    santos_line = clamp_box([(-RING, min(RING, santos_d[0][1]))] + [(x, min(RING, z)) for x, z in santos_d] + [(RING, min(RING, santos_d[-1][1]))])

    # Coletora de costura entre o Centro 1:1 e a faixa da Paulista (Z = 670..680)
    SEAM_Z = 676.0
    seam_line = [(-RING, SEAM_Z), (RING, SEAM_Z)]

    def avg_x_at_paulista(name: str) -> float:
        p = pts_of(name, "Paulista", allow_ped=True)
        return sum(pt[0] for pt in p) / len(p)

    streets: List[Tuple[str, str, List[Point], dict]] = []

    def add(name: str, kind: str, pts: List[Point], opts: Optional[dict] = None):
        pts = clamp_box(dedup_pts(pts, 16.0))
        if len(pts) >= 2 and poly_len(pts) >= 32.0:
            streets.append((name, kind, pts, opts or {}))

    # A) PERÍMETRO FECHADO (Alameda Santos no sul!)
    add("Rua do Limite Oeste", "ring", [(-RING, santos_line[0][1]), (-RING, -RING)])
    add("Rua do Limite Norte", "ring", [(-RING, -RING), (RING, -RING)])
    add("Rua do Limite Leste", "ring", [(RING, -RING), (RING, santos_line[-1][1])])
    add("Alameda Santos", "ring", santos_line, {"width": 12.0, "lanes": 4, "walk": 4.0})

    # B) AVENIDA PAULISTA (completa, escala 61%, 24 m / 6 faixas!)
    add("Avenida Paulista", "main", paulista_line, {"width": 24.0, "lanes": 6, "walk": 7.0})

    # C) TRAVESSAS REAIS DA PAULISTA (todas perpendiculares e limpas até Al. Santos!)
    x_con = avg_x_at_paulista("Rua da Consolação")
    x_bc  = avg_x_at_paulista("Rua Bela Cintra")
    x_hl  = avg_x_at_paulista("Rua Haddock Lobo")
    x_aug = avg_x_at_paulista("Rua Augusta")
    x_fc  = avg_x_at_paulista("Rua Frei Caneca")
    x_mra = avg_x_at_paulista("Alameda Ministro Rocha Azevedo")
    x_pg  = avg_x_at_paulista("Rua Peixoto Gomide")
    x_it  = avg_x_at_paulista("Rua Itapeva")
    x_pam = avg_x_at_paulista("Rua Pamplona")
    x_cam = avg_x_at_paulista("Alameda Campinas")
    x_jel = avg_x_at_paulista("Alameda Joaquim Eugênio de Lima")
    x_bri = avg_x_at_paulista("Avenida Brigadeiro Luís Antônio")
    x_mf  = avg_x_at_paulista("Rua Maria Figueiredo")
    x_ts  = avg_x_at_paulista("Rua Teixeira da Silva")
    x_lc  = avg_x_at_paulista("Rua Leôncio de Carvalho")
    x_13  = avg_x_at_paulista("Rua 13 de Maio")

    p_cross = [
        ("Rua da Consolação", "main", {"width": 16.0, "lanes": 4}, x_con, SEAM_Z, True),
        ("Rua Bela Cintra", "local", {}, x_bc, SEAM_Z, True),
        ("Rua Haddock Lobo", "cross", {}, x_hl, SEAM_Z, True),
        ("Rua Augusta", "secondary", {}, x_aug, SEAM_Z, True),
        ("Rua Frei Caneca", "local", {}, x_fc, SEAM_Z, False),
        ("Alameda Ministro Rocha Azevedo", "local", {}, x_mra, SEAM_Z, True),
        ("Rua Peixoto Gomide", "local", {}, x_pg, SEAM_Z, True),
        ("Rua Itapeva", "local", {}, x_it, SEAM_Z, False),
        ("Rua Pamplona", "local", {}, x_pam, SEAM_Z, True),
        ("Alameda Campinas", "local", {}, x_cam, SEAM_Z, True),
        ("Alameda Joaquim Eugênio de Lima", "local", {}, x_jel, SEAM_Z, True),
        ("Avenida Brigadeiro Luís Antônio", "main", {"width": 14.0, "lanes": 4}, x_bri, SEAM_Z, True),
        ("Rua Maria Figueiredo", "local", {}, x_mf, y_on_line(paulista_line, x_mf), True),
        ("Rua Teixeira da Silva", "local", {}, x_ts - 18.0, SEAM_Z, True),
        ("Rua Leôncio de Carvalho", "local", {}, x_lc, y_on_line(paulista_line, x_lc), True),
    ]
    for nm, kind, opts, xp, z_top, to_santos in p_cross:
        z_bot = y_on_line(santos_line, xp) if to_santos else y_on_line(paulista_line, xp)
        add(nm, kind, [(xp, z_top), (xp, z_bot)], opts)

    # D) COLETORA DA COSTURA (conecta o Centro 1:1 às ruas que descem da Paulista!)
    add("Rua Martins Fontes", "secondary", seam_line)

    # E) GRANDES CORREDORES DO CENTRO (coordenadas reais 1:1 limpas, sem ziguezagues nem sobreposições!)
    # 1. Norte / Mercado Municipal / Parque Dom Pedro II / Brás
    add("Avenida do Estado", "main", [(150.0, -RING), (210.0, -700.0), (410.0, -520.0), (590.0, -340.0), (RING, -340.0)], {"width": 17.5, "lanes": 5})
    add("Avenida Mercúrio", "main", [(210.0, -700.0), (460.0, -700.0), (680.0, -640.0), (RING, -640.0)], {"width": 15.0, "lanes": 4})
    add("Avenida Rangel Pestana", "main", [(RING, -490.0), (680.0, -490.0), (660.0, -200.0), (620.0, 50.0), (560.0, 140.0)], {"width": 15.0, "lanes": 4, "grade": 0.095})
    add("Rua da Cantareira", "cross", [(-20.0, -RING), (-20.0, -690.0), (65.0, -490.0)])
    add("Rua Barão de Duprat", "local", [(-160.0, -855.0), (-160.0, -690.0), (-90.0, -490.0), (40.0, -310.0)])
    add("Rua Vinte e Cinco de Março", "cross", [(65.0, -490.0), (145.0, -310.0), (380.0, -210.0), (590.0, -340.0)])
    add("Rua do Gasômetro", "secondary", [(460.0, -700.0), (460.0, -560.0), (680.0, -490.0)])
    add("Rua da Figueira", "secondary", [(380.0, -210.0), (540.0, -200.0), (660.0, -200.0)])
    add("Rua General Carneiro", "local", [(145.0, -310.0), (260.0, -100.0), (380.0, -210.0)])

    # 2. Eixo Central Norte-Sul (Prestes Maia / Senador Queirós / Cásper Líbero / Florêncio de Abreu)
    # Coordenadas reais de planta_local.json / trechos.csv (Vale do Anhangabaú fiel ao OSM & Street View).
    add("Avenida Prestes Maia", "main", [(-330.0, -RING), (-330.0, -670.0), (-320.0, -510.0), (-260.0, -320.0), (-202.0, -222.0)], {"width": 17.5, "lanes": 5})
    add("Avenida Senador Queirós", "main", [(-620.0, -510.0), (-470.0, -510.0), (-320.0, -510.0), (-90.0, -490.0), (65.0, -490.0), (210.0, -700.0)], {"width": 16.0, "lanes": 4})
    add("Avenida Cásper Líbero", "secondary", [(-620.0, -RING), (-620.0, -680.0), (-620.0, -510.0), (-490.0, -320.0), (-419.3, -261.8)], {"width": 13.0, "lanes": 4})
    add("Rua Paula Sousa", "local", [(-RING, -680.0), (-620.0, -680.0), (-330.0, -670.0), (-160.0, -690.0), (-20.0, -690.0), (210.0, -700.0)])
    add("Rua Florêncio de Abreu", "secondary", [(-330.0, -670.0), (-200.0, -580.0), (-110.0, -390.0), (-102.7, -271.0)], {})
    add("Rua Washington Luís", "cross", [(-470.0, -510.0), (-470.0, -390.0), (-110.0, -390.0)])
    add("Rua Aurora", "cross", [(-RING, -330.0), (-620.0, -330.0), (-490.0, -320.0), (-260.0, -320.0)])
    add("Rua dos Timbiras", "cross", [(-RING, -220.0), (-620.0, -220.0), (-419.3, -261.8)])
    add("Rua Santa Ifigênia", "local", [(-620.0, -510.0), (-620.0, -330.0), (-620.0, -220.0), (-620.0, -70.0)])
    add("Rua Brigadeiro Tobias", "local", [(-419.3, -261.8), (-420.0, -70.0)])
    add("Rua do Seminário", "cross", [(-419.3, -261.8), (-299.4, -184.0), (-202.0, -222.0)])

    # 3. Oeste / República / Anhangabaú / Praça Ramos / Consolação (traçados reais planta_local.json)
    add("Avenida Rio Branco", "main", [(-RING, -70.0), (-620.0, -70.0), (-420.0, -70.0)], {"width": 15.0, "lanes": 4})
    add("Avenida Ipiranga", "main", [(-620.0, -70.0), (-611.9, 59.7), (-616.0, 175.0), (-620.0, 290.0), (-620.0, 440.0), (-620.0, 560.0), (-620.0, SEAM_Z)], {"width": 16.0, "lanes": 4})
    add("Avenida São João", "main", [(-RING, 125.0), (-611.9, 59.7), (-438.1, 10.2), (-365.7, -10.5), (-179.3, -59.0), (-59.1, -100.2), (22.9, -105.9)], {"width": 14.0, "lanes": 4})
    add("Avenida Vieira de Carvalho", "cross", [(-RING, 290.0), (-620.0, 290.0)])
    add("Avenida São Luís", "main", [(-620.0, 440.0), (-450.0, 510.0), (-315.0, 575.0)], {"width": 14.0, "lanes": 4})
    add("Rua do Arouche", "cross", [(-RING, 440.0), (-620.0, 440.0)])
    add("Rua Bento Freitas", "local", [(-RING, 560.0), (-740.0, 560.0), (-620.0, 560.0)])
    add("Rua Araújo", "cross", [(-740.0, 560.0), (-740.0, SEAM_Z)])
    add("Rua Major Sertório", "local", [(-740.0, 440.0), (-740.0, 560.0)])
    add("Rua Vinte e Quatro de Maio", "shopping", [(-616.0, 175.0), (-435.0, 210.0), (-311.5, 117.7)])
    add("Rua Barão de Itapetininga", "shopping", [(-620.0, 290.0), (-435.0, 290.0), (-290.5, 230.9)])
    add("Rua Sete de Abril", "shopping", [(-620.0, 380.0), (-435.0, 380.0), (-168.6, 406.8)])
    add("Rua Dom José de Barros", "shopping", [(-438.1, 10.2), (-435.0, 210.0), (-435.0, 290.0), (-435.0, 380.0)])
    add("Rua Conselheiro Crispiniano", "secondary", [(-420.0, -70.0), (-365.7, -10.5), (-311.5, 117.7)])
    # Praça Ramos de Azevedo em volta do Theatro Municipal (-263.3, 171.5)
    add("Praça Ramos de Azevedo", "secondary", [(-148.4, 85.6), (-231.1, 102.2), (-311.5, 117.7), (-290.5, 230.9), (-220.3, 219.2)])
    # Rua Dr. Falcão Filho (real, logo ao sul do Viaduto do Chá / Shopping Light, entre Xavier de Toledo e Formosa)
    add("Rua Doutor Falcão Filho", "local", [(-215.9, 254.0), (-120.1, 237.8)])
    add("Rua Coronel Xavier de Toledo", "secondary", [(-220.3, 219.2), (-215.9, 254.0), (-168.6, 406.8), (-259.1, 555.7)])
    add("Rua da Consolação", "main", [(-315.0, 575.0), (-315.0, SEAM_Z)], {"width": 16.0, "lanes": 4})
    add("Rua Doutor Bráulio Gomes", "local", [(-315.0, 575.0), (-259.1, 555.7)])
    add("Rua Quirino de Andrade", "cross", [(-168.6, 406.8), (-145.0, 450.0), (-37.3, 436.1)])
    # Rua Formosa na borda oeste real do Vale do Anhangabaú (sob o Viaduto do Chá, lvl=1)
    add("Rua Formosa", "local", [(-179.3, -59.0), (-148.4, 85.6), (-127.9, 194.5), (-120.1, 237.8), (-94.6, 363.3), (-37.3, 436.1)])
    add("Avenida Nove de Julho", "main", [(-145.0, 450.0), (-145.0, 550.0)], {"width": 17.5, "lanes": 5})
    add("Rua Álvaro de Carvalho", "local", [(-259.1, 555.7), (-145.0, 550.0)])
    add("Rua Santo Antônio", "local", [(-37.3, 436.1), (-45.0, SEAM_Z)])

    # 4. Centro Histórico / São Bento / Patriarca / Sé / Liberdade / Bandeira / 23 de Maio
    add("Ladeira Porto Geral", "shopping", [(40.0, -310.0), (145.0, -310.0)], {"grade": 0.14})
    add("Rua Álvares Penteado", "shopping", [(25.0, 20.0), (120.0, -120.0)])
    add("Rua São Bento", "shopping", [(-102.7, -271.0), (-72.6, -225.6), (22.9, -105.9), (25.0, 20.0), (108.4, 138.7), (123.1, 180.3), (110.0, 310.0)])
    add("Rua Boa Vista", "secondary", [(22.9, -105.9), (120.0, -120.0), (260.0, -100.0), (420.0, 50.0)])
    # Rua Líbero Badaró na encosta leste real do Vale do Anhangabaú
    add("Rua Líbero Badaró", "secondary", [(-59.1, -100.2), (-19.3, 24.7), (33.4, 171.6), (48.0, 215.0), (110.0, 310.0)])
    add("Rua Quinze de Novembro", "shopping", [(25.0, 20.0), (240.0, 40.0), (420.0, 50.0)])
    add("Rua Direita", "shopping", [(123.1, 180.3), (240.0, 155.0), (420.0, 150.0)])
    add("Praça do Patriarca", "shopping", [(33.4, 171.6), (108.4, 138.7)])
    add("Rua José Bonifácio", "shopping", [(48.0, 215.0), (110.0, 225.0), (240.0, 240.0), (420.0, 245.0)])
    add("Rua Riachuelo", "cross", [(110.0, 310.0), (265.0, 345.0), (420.0, 345.0)])
    add("Rua São Francisco", "cross", [(110.0, 310.0), (15.0, 455.0)])
    add("Rua Benjamim Constant", "cross", [(265.0, 345.0), (420.0, 150.0)])
    add("Rua Roberto Simonsen", "cross", [(420.0, 50.0), (620.0, 50.0), (RING, 50.0)])
    add("Praça da Sé", "secondary", [(420.0, 50.0), (420.0, 150.0), (420.0, 245.0), (420.0, 345.0)])
    add("Praça Doutor João Mendes", "secondary", [(420.0, 345.0), (560.0, 345.0), (685.0, 340.0)])
    add("Praça Clóvis Beviláqua", "secondary", [(560.0, 140.0), (560.0, 245.0), (560.0, 345.0)])
    add("Rua Venceslau Brás", "cross", [(420.0, 150.0), (560.0, 140.0)])
    add("Rua Santa Teresa", "cross", [(560.0, 140.0), (RING, 140.0)])
    add("Rua Filipe de Oliveira", "cross", [(420.0, 245.0), (560.0, 245.0)])
    add("Rua Anita Garibaldi", "cross", [(560.0, 245.0), (685.0, 245.0), (RING, 245.0)])
    add("Rua Silveira Martins", "local", [(620.0, 50.0), (685.0, 245.0), (685.0, 340.0)])
    add("Rua dos Gusmões", "local", [(-RING, -510.0), (-620.0, -510.0)])
    add("Rua da Glória", "cross", [(685.0, 340.0), (775.0, 460.0), (RING, 460.0)])
    add("Rua Conselheiro Furtado", "secondary", [(685.0, 340.0), (685.0, 520.0), (685.0, SEAM_Z)])
    add("Rua Galvão Bueno", "cross", [(685.0, 520.0), (775.0, 540.0), (795.0, SEAM_Z)])
    add("Rua dos Estudantes", "local", [(775.0, 460.0), (805.0, 540.0), (RING, 540.0)])
    add("Avenida da Liberdade", "main", [(560.0, 345.0), (585.0, 520.0), (685.0, 520.0)], {"width": 15.0, "lanes": 4})
    add("Avenida Vinte e Três de Maio", "main", [(-37.3, 436.1), (15.0, 455.0), (240.0, 520.0), (415.0, 560.0), (535.0, SEAM_Z)], {"width": 21.0, "lanes": 6})
    add("Avenida Brigadeiro Luís Antônio", "main", [(415.0, 560.0), (415.0, SEAM_Z)], {"width": 14.0, "lanes": 4})
    add("Rua Maria Paula", "secondary", [(240.0, 520.0), (350.0, 450.0), (420.0, 345.0)])
    add("Rua Santo Amaro", "local", [(115.0, 485.0), (115.0, SEAM_Z)])

    # --- F) ESTRUTURAS EM DESNÍVEL (Túneis e Viadutos REAIS de planta_local.json!) ---
    structures: List[Tuple[str, str, List[Point], dict]] = [
        # Túnel São João Paulo II: corre sob o Vale do Anhangabaú, Av. São João e Viaduto do Chá!
        ("Túnel São João Paulo II", "tunnel", [(-202.0, -222.0), (-155.0, -35.0), (-105.0, 145.0), (-74.0, 230.0), (-37.3, 436.1)],
         {"open": [95.0, 85.0], "grade": 0.125}),
        ("Túnel Nove de Julho", "tunnel", [(-145.0, 550.0), (-145.0, 710.0), (-95.0, y_on_line(santos_line, -95.0))],
         {"open": [85.0, 38.0], "grade": 0.15}),
        # Viaduto do Chá (real OSM: conecta Praça Ramos / Xavier de Toledo à Praça do Patriarca / Líbero Badaró)
        ("Viaduto do Chá", "viaduct", [(-220.3, 219.2), (-158.7, 211.8), (4.6, 188.9), (33.4, 171.6)], {"width": 11.5, "lanes": 3}),
        # Viaduto Santa Ifigênia (real OSM: conecta Cásper Líbero / Brigadeiro Tobias ao Largo São Bento)
        ("Viaduto Santa Ifigênia", "viaduct", [(-419.3, -261.8), (-351.4, -266.1), (-115.5, -267.2), (-102.7, -271.0)], {"width": 8.0, "lanes": 2}),
    ]

    # Save SVG preview
    svg_dir = "/Users/charlessantos/.gemini/antigravity/brain/82cc3423-e297-4e43-8530-8fdb86b310a4/scratch"
    os.makedirs(svg_dir, exist_ok=True)
    svg_path = os.path.join(svg_dir, "real_atlas_preview.svg")
    with open(svg_path, "w", encoding="utf-8") as sf:
        sf.write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{-HALF} {-HALF} {HALF*2} {HALF*2}" width="900" height="900" style="background:#f6f6ef">\n')
        sf.write(f'<rect x="{-HALF}" y="{-HALF}" width="{HALF*2}" height="{HALF*2}" fill="#edf1ee" stroke="#223"/>\n')
        for nm, kind, pts, _ in streets:
            col = "#b42b52" if nm == "Alameda Santos" else ("#d35400" if nm == "Avenida Paulista" else ("#163345" if kind in ("main", "ring") else "#4a6b6e"))
            w = 9 if nm == "Avenida Paulista" else (5 if kind in ("main", "ring") else 3)
            d = "M " + " L ".join(f"{x:.1f},{z:.1f}" for x, z in pts)
            sf.write(f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="round"/>\n')
        for nm, kind, pts, _ in structures:
            col = "#7e22ce" if kind == "tunnel" else "#0f766e"
            d = "M " + " L ".join(f"{x:.1f},{z:.1f}" for x, z in pts)
            sf.write(f'<path d="{d}" fill="none" stroke="{col}" stroke-width="5" stroke-dasharray="10,6"/>\n')
        sf.write('</svg>\n')

    # Write atlas.gd
    lines = [
        "extends RefCounted",
        "# Generated from docs/TRAMPO_Dados.zip by tools/build_real_map.py.",
        "# Real layout: © OpenStreetMap contributors, ODbL 1.0 (openstreetmap.org/copyright).",
        "# Topography: Mapzen Terrain Tiles / Skadi (terreno_teste_m.npy, smoothed for driving).",
        "#",
        "# Frame: 1 unit = 1 m, X right, Z down, Y up, centered at (0, 0).",
        "# Square: 3 km² (1732.05 x 1732.05 m). Centro 1:1 (47°), Paulista 61% (42°).",
        "# South boundary: Alameda Santos.",
        f"const LIMIT := {HALF}",
        "const RING := LIMIT-11.0",
        f"const PAULISTA := {sum(p[1] for p in paulista_line)/len(paulista_line):.2f}",
        "",
        "const KINDS := {",
        '\t"main":["avenida principal",4,14.0,4.0,0.08,45.0,420.0],',
        '\t"secondary":["avenida secundária",4,12.0,3.5,0.10,35.0,320.0],',
        '\t"cross":["transversal",2,9.0,3.0,0.12,28.0,240.0],',
        '\t"local":["rua local",2,8.0,3.0,0.12,24.0,200.0],',
        '\t"residential":["rua residencial",2,7.5,3.0,0.12,24.0,200.0],',
        '\t"shopping":["rua comercial",2,7.0,3.5,0.14,22.0,200.0],',
        '\t"shortcut":["atalho",2,7.0,3.0,0.12,22.0,200.0],',
        '\t"ring":["via periférica",4,14.0,4.0,0.10,60.0,420.0],',
        '\t"ramp":["alça de acesso",4,14.0,2.5,0.12,60.0,220.0],',
        '\t"tunnel":["túnel",4,14.0,0.0,0.11,80.0,300.0],',
        '\t"viaduct":["viaduto",4,14.0,0.0,0.10,60.0,300.0],',
        "}",
        "",
        "const STREETS := [",
    ]
    for nm, kind, pts, opts in streets:
        lines.append(f'\t["{nm}","{kind}",{fmt_pts(pts)},{fmt_opts(opts)}],')
    lines.extend([
        "]",
        "",
        "const BROWS := []",
        "const BROW := 18.0",
        "const STEEP := 0.23",
        "const RUN := 14.0",
        "",
        "const DENSITIES := {",
        '\t"main":[1.0,0.7],"secondary":[0.8,0.6],"cross":[0.5,0.4],"local":[0.35,0.3],"residential":[0.25,0.2],"shopping":[0.3,1.0],',
        '\t"shortcut":[0.2,0.3],"ring":[0.9,0.4],"ramp":[0.8,0.0],"tunnel":[1.0,0.0],"viaduct":[1.0,0.1],',
        "}",
        'const CROWDED := {"Avenida Paulista":[1.0,1.6],"Rua Vinte e Cinco de Março":[0.4,2.0],"Praça da Sé":[0.6,1.0],"Rua Roberto Simonsen":[0.4,1.0],"Praça Clóvis Beviláqua":[0.6,1.0],"Praça Doutor João Mendes":[0.7,1.0]}',
        "",
        'const PACES := {"main":10.5,"secondary":9.5,"cross":8.5,"local":8.0,"residential":7.0,"shopping":5.0,"shortcut":7.0,"ring":10.5,"ramp":10.0,"tunnel":12.0,"viaduct":11.0}',
        'const SLOW := {"Rua Vinte e Cinco de Março":2.8,"Avenida Vinte e Três de Maio":12.0,"Praça da Sé":7.0}',
        "",
        "const STRUCTURES := [",
    ])
    for nm, kind, pts, opts in structures:
        lines.append(f'\t["{nm}","{kind}",{fmt_pts(pts)},{fmt_opts(opts)}],')
    lines.extend([
        "]",
        "",
        "const PASSAGES := []",
        "",
    ])

    with open(OUT_ATLAS, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))

    print(f"Wrote {OUT_ATLAS}: {len(streets)} streets, {len(structures)} structures")
    print(f"Preview SVG: {svg_path}")


if __name__ == "__main__":
    build()
