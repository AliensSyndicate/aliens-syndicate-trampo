#!/usr/bin/env python3
"""TRAMPO — Gera 3 texturas PBR originais e seamless de calçadas paulistanas (512x512).

Opções criadas na direção artística Stylized Urban Realism (Ananta + Crazy Taxi World Tour):
  1. calcada_opcao_1_paulista   — Placas modulares de concreto bege-cinza claro (Av. Paulista moderna)
  2. calcada_opcao_2_portuguesa — Pedra portuguesa clássica em ondas P&B/creme (Centro Histórico)
  3. calcada_opcao_3_geometrica — Mosaico geométrico paulista estilizado (Copan / Consolação / Jardins)

Saídas:
  - world/materials/textures/calcadas/<id>_{albedo,normal,orm}.png
  - art/materiais/pranchas/calcadas_3_opcoes.png (comparativo 2x2 tiled + normal + roughness)
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
import OpenImageIO as oiio

REPO = Path(__file__).resolve().parents[3]
OUT_DIR = REPO / "world" / "materials" / "textures" / "calcadas"
SHEET_PATH = REPO / "art" / "materiais" / "pranchas" / "calcadas_3_opcoes.png"
N = 512

Y, X = np.indices((N, N), dtype=np.float32) / N


def periodic_noise(freq: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    grid = rng.uniform(0.0, 1.0, (freq, freq)).astype(np.float32)
    u, v = X * freq, Y * freq
    i, j = np.floor(u).astype(np.int32) % freq, np.floor(v).astype(np.int32) % freq
    fx, fy = u - np.floor(u), v - np.floor(v)
    sx, sy = fx * fx * (3.0 - 2.0 * fx), fy * fy * (3.0 - 2.0 * fy)
    a = grid[j, i]
    b = grid[j, (i + 1) % freq]
    c = grid[(j + 1) % freq, i]
    d = grid[(j + 1) % freq, (i + 1) % freq]
    return (a * (1.0 - sx) + b * sx) * (1.0 - sy) + (c * (1.0 - sx) + d * sx) * sy


def fbm(seed: int) -> np.ndarray:
    return (
        0.50 * periodic_noise(6, seed)
        + 0.28 * periodic_noise(14, seed + 17)
        + 0.14 * periodic_noise(32, seed + 41)
        + 0.08 * periodic_noise(64, seed + 73)
    )


def cell_hash(ix: np.ndarray, iy: np.ndarray, seed: int) -> np.ndarray:
    h = np.sin(ix * 127.1 + iy * 311.7 + seed * 74.7) * 43758.5453
    return h - np.floor(h)


def height_to_normal(h: np.ndarray, strength: float = 3.2) -> np.ndarray:
    # OpenGL +Y normal (periodic wrap)
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    nx, ny, nz = -dx, dy, np.ones_like(h)
    inv = 1.0 / np.maximum(np.sqrt(nx * nx + ny * ny + nz * nz), 1e-6)
    return np.clip(np.stack([nx * inv, ny * inv, nz * inv], axis=-1) * 0.5 + 0.5, 0.0, 1.0)


def save_png(path: Path, arr01: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    h, w, c = arr01.shape
    u8 = np.clip(np.round(arr01 * 255.0), 0, 255).astype(np.uint8)
    spec = oiio.ImageSpec(w, h, c, oiio.UINT8)
    spec.attribute("png:compressionLevel", 7)
    out = oiio.ImageOutput.create(str(path))
    out.open(str(path), spec)
    out.write_image(u8)
    out.close()


def hex_rgb(h: str) -> np.ndarray:
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float32)


def smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / max(edge1 - edge0, 1e-6), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def make_opcao_1_paulista() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Placas modulares de concreto arquitetônico (Av. Paulista contemporânea)."""
    cols, rows = 4, 8
    ry = np.floor(Y * rows)
    offset = (ry % 2) * 0.5
    u = X * cols + offset
    v = Y * rows
    ix = np.floor(u) % cols
    iy = ry % rows
    fx = u - np.floor(u)
    fy = v - np.floor(v)

    # Distance to joint in normalized UV space (calibrated for square aspect)
    dx = np.minimum(fx, 1.0 - fx) * (1.0 / cols)
    dy = np.minimum(fy, 1.0 - fy) * (1.0 / rows)
    edge = np.minimum(dx, dy)

    grout_w = 0.0042
    bevel_w = 0.0110
    is_slab = smoothstep(grout_w, bevel_w, edge)
    grout_mask = 1.0 - smoothstep(0.0, grout_w * 1.15, edge)

    tone_id = cell_hash(ix, iy, 11)
    warm_id = cell_hash(ix, iy, 29)
    noise = fbm(101)
    micro = periodic_noise(96, 211)

    c_light = hex_rgb("d8d3c8")
    c_mid = hex_rgb("beb9ae")
    c_warm = hex_rgb("cfc6b6")
    c_grout = hex_rgb("605e59")

    slab = c_mid[None, None, :] * (1.0 - tone_id[..., None]) + c_light[None, None, :] * tone_id[..., None]
    slab = slab * (1.0 - 0.35 * warm_id[..., None]) + c_warm[None, None, :] * (0.35 * warm_id[..., None])
    # Clean stylized mineral grain (no noisy photo grit)
    slab *= (0.93 + 0.13 * noise[..., None] + 0.04 * (micro[..., None] - 0.5))

    # Subtle accent band of lighter brushed strip inside every 4th slab row for urban rhythm
    accent = (iy == 0).astype(np.float32) * (0.5 + 0.5 * np.sin(Y * math.tau * rows * 4.0) * 0.25)
    slab = slab * (1.0 - 0.08 * accent[..., None]) + hex_rgb("e5e0d4")[None, None, :] * (0.08 * accent[..., None])

    albedo = slab * (1.0 - grout_mask[..., None]) + c_grout[None, None, :] * grout_mask[..., None]

    # Subtle chamfered slab bevel height
    height = 0.12 + 0.72 * is_slab + 0.10 * noise + 0.03 * micro
    normal = height_to_normal(height, strength=4.2)

    ao = np.clip(0.56 + 0.44 * is_slab - 0.06 * (1.0 - noise), 0.42, 1.0)
    rough = np.clip(0.66 + 0.14 * (1.0 - tone_id) + 0.12 * grout_mask + 0.08 * (noise - 0.5), 0.52, 0.94)
    metal = np.zeros_like(ao)
    orm = np.stack([ao, rough, metal], axis=-1)
    return albedo, normal, orm


def make_opcao_2_portuguesa() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Pedra portuguesa clássica paulistana em ondas (basalto + calcário creme)."""
    # Voronoi-like hand-laid stone mosaic grid (24 x 24 stones per tile)
    cells = 24
    ux = X * cells
    uy = Y * cells
    ix0 = np.floor(ux).astype(np.int32)
    iy0 = np.floor(uy).astype(np.int32)

    d1 = np.full((N, N), 99.0, dtype=np.float32)
    d2 = np.full((N, N), 99.0, dtype=np.float32)
    best_cx = np.zeros((N, N), dtype=np.float32)
    best_cy = np.zeros((N, N), dtype=np.float32)
    best_id = np.zeros((N, N), dtype=np.float32)

    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            cx = (ix0 + ox) % cells
            cy = (iy0 + oy) % cells
            jx = cell_hash(cx.astype(np.float32), cy.astype(np.float32), 7) * 0.42 + 0.29
            jy = cell_hash(cx.astype(np.float32), cy.astype(np.float32), 19) * 0.42 + 0.29
            px = (ix0 + ox) + jx
            py = (iy0 + oy) + jy
            dx = ux - px
            dy = uy - py
            dist = np.sqrt(dx * dx + dy * dy)
            closer = dist < d1
            d2 = np.where(closer, d1, np.minimum(d2, dist))
            d1 = np.where(closer, dist, d1)
            best_cx = np.where(closer, (cx + jx) / cells, best_cx)
            best_cy = np.where(closer, (cy + jy) / cells, best_cy)
            best_id = np.where(closer, cell_hash(cx.astype(np.float32), cy.astype(np.float32), 43), best_id)

    # Edge distance between adjacent stones
    border = d2 - d1
    is_stone = smoothstep(0.055, 0.165, border)
    grout_mask = 1.0 - smoothstep(0.025, 0.085, border)

    # Evaluate iconic Brazilian wave mosaic using stone center (prevents half-cut stones!)
    wave = np.sin(best_cx * math.tau * 2.0) * 0.13
    band = ((best_cy + wave) * 2.0) % 1.0
    is_white = (band < 0.50).astype(np.float32)

    noise = fbm(202)
    c_white = hex_rgb("e7dfd0")
    c_white_alt = hex_rgb("d6cbb9")
    c_black = hex_rgb("31363d")
    c_black_alt = hex_rgb("424852")
    c_mortar = hex_rgb("8c8578")

    w_col = c_white[None, None, :] * (1.0 - best_id[..., None]) + c_white_alt[None, None, :] * best_id[..., None]
    b_col = c_black[None, None, :] * (1.0 - best_id[..., None]) + c_black_alt[None, None, :] * best_id[..., None]
    stone_col = b_col * (1.0 - is_white[..., None]) + w_col * is_white[..., None]
    stone_col *= (0.92 + 0.14 * noise[..., None])

    albedo = stone_col * (1.0 - grout_mask[..., None]) + c_mortar[None, None, :] * grout_mask[..., None]

    # Dome-like stone relief
    dome = np.clip(1.0 - d1 * 1.15, 0.0, 1.0)
    height = 0.08 + 0.65 * is_stone + 0.20 * dome + 0.07 * noise
    normal = height_to_normal(height, strength=4.8)

    ao = np.clip(0.50 + 0.50 * is_stone, 0.38, 1.0)
    rough = np.clip(0.62 + 0.18 * (1.0 - is_white) * 0.35 + 0.22 * grout_mask + 0.08 * (noise - 0.5), 0.50, 0.94)
    metal = np.zeros_like(ao)
    orm = np.stack([ao, rough, metal], axis=-1)
    return albedo, normal, orm


def make_opcao_3_geometrica() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Mosaico geométrico paulista estilizado (inspirado no ícone gráfico de SP / Copan)."""
    # Crisp architectural stone tile grid (16x16 subtle sub-joints) with bold geometric SP motif
    u2 = (X * 2.0) % 1.0
    v2 = (Y * 2.0) % 1.0

    # Iconic crisp angular São Paulo graphic pattern (symmetrical & seamless 2x2)
    du = np.abs(u2 - 0.5)
    dv = np.abs(v2 - 0.5)
    diamond = du + dv
    # Clean bold black-and-ivory stripes with central diamond frame
    ring_outer = ((diamond > 0.36) & (diamond < 0.56)).astype(np.float32)
    ring_inner = (diamond < 0.17).astype(np.float32)
    corner_l = ((du > 0.36) | (dv > 0.36)).astype(np.float32) * (diamond > 0.66).astype(np.float32)
    cross_band = (((np.abs(u2 - 0.5) < 0.055) | (np.abs(v2 - 0.5) < 0.055)) & (diamond > 0.24)).astype(np.float32)
    is_dark = np.clip(np.maximum(np.maximum(ring_outer, ring_inner), np.maximum(corner_l, cross_band)), 0.0, 1.0)

    # Subtle 12x12 paving joints underneath for realistic material scale
    sub = 12
    sx, sy = X * sub, Y * sub
    fx, fy = sx - np.floor(sx), sy - np.floor(sy)
    ix, iy = np.floor(sx), np.floor(sy)
    edge = np.minimum(np.minimum(fx, 1.0 - fx), np.minimum(fy, 1.0 - fy))
    joint = 1.0 - smoothstep(0.025, 0.075, edge)
    bevel = smoothstep(0.025, 0.11, edge)

    tone_id = cell_hash(ix, iy, 61)
    noise = fbm(303)

    c_ivory = hex_rgb("ebe3d2")
    c_slate = hex_rgb("2d343d")
    c_warm_accent = hex_rgb("c88b4b")  # subtle SP amber-terracotta accent in center diamond
    c_grout = hex_rgb("6f6b64")

    # Small warm accent inside the tiny central square for Ananta/Brazilian flair
    is_center_gem = (diamond < 0.085).astype(np.float32)

    base = c_ivory[None, None, :] * (1.0 - is_dark[..., None]) + c_slate[None, None, :] * is_dark[..., None]
    base = base * (1.0 - is_center_gem[..., None]) + c_warm_accent[None, None, :] * is_center_gem[..., None]
    base *= (0.94 + 0.08 * (tone_id[..., None] - 0.5) + 0.09 * noise[..., None])

    albedo = base * (1.0 - joint[..., None] * 0.72) + c_grout[None, None, :] * (joint[..., None] * 0.72)

    height = 0.15 + 0.70 * bevel + 0.09 * noise + 0.04 * (1.0 - is_dark)
    normal = height_to_normal(height, strength=3.8)

    ao = np.clip(0.62 + 0.38 * bevel, 0.45, 1.0)
    rough = np.clip(0.58 + 0.12 * is_dark + 0.20 * joint + 0.08 * (noise - 0.5), 0.46, 0.92)
    metal = np.zeros_like(ao)
    orm = np.stack([ao, rough, metal], axis=-1)
    return albedo, normal, orm


def resize_np(arr: np.ndarray, size: int) -> np.ndarray:
    h, w, c = arr.shape
    bi = oiio.ImageBuf(oiio.ImageSpec(w, h, c, oiio.FLOAT))
    bi.set_pixels(oiio.ROI(0, w, 0, h, 0, 1, 0, c), arr.astype(np.float32))
    bo = oiio.ImageBufAlgo.resize(bi, roi=oiio.ROI(0, size, 0, size, 0, 1, 0, c))
    return np.asarray(bo.get_pixels(oiio.FLOAT), dtype=np.float32).copy()


def main():
    specs = [
        ("calcada_opcao_1_paulista", make_opcao_1_paulista),
        ("calcada_opcao_2_portuguesa", make_opcao_2_portuguesa),
        ("calcada_opcao_3_geometrica", make_opcao_3_geometrica),
    ]
    rows = []
    for name, fn in specs:
        alb, nor, orm = fn()
        save_png(OUT_DIR / f"{name}_albedo.png", alb)
        save_png(OUT_DIR / f"{name}_normal.png", nor)
        save_png(OUT_DIR / f"{name}_orm.png", orm)
        dh = float(np.mean(np.abs(alb[:, 0] - alb[:, -1])))
        dv = float(np.mean(np.abs(alb[0, :] - alb[-1, :])))
        print(f"OK {name:28s} | seam H={dh:.4f} V={dv:.4f}")

        # Build contact sheet row: Albedo 1x | Albedo 2x2 tiled | Normal | Roughness
        cell = 256
        a1 = resize_np(alb, cell)
        ah = resize_np(alb, cell // 2)
        a2 = np.concatenate([np.concatenate([ah, ah], axis=1), np.concatenate([ah, ah], axis=1)], axis=0)
        nm = resize_np(nor, cell)
        rg = np.repeat(resize_np(orm[..., 1:2], cell), 3, axis=2)
        gap = np.full((cell, 8, 3), 0.12, dtype=np.float32)
        row = np.concatenate([gap, a1, gap, a2, gap, nm, gap, rg, gap], axis=1)
        rows.append(row)

    hgap = np.full((10, rows[0].shape[1], 3), 0.12, dtype=np.float32)
    sheet = np.concatenate([hgap, rows[0], hgap, rows[1], hgap, rows[2], hgap], axis=0)
    save_png(SHEET_PATH, sheet)
    print(f"Prancha comparativa salva: {SHEET_PATH} ({sheet.shape[1]}x{sheet.shape[0]})")


if __name__ == "__main__":
    main()
