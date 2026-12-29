#!/usr/bin/env python3
"""TRAMPO — Gera 3 texturas PBR originais e seamless de asfalto (512x512).

Direção: Crazy Taxi: World Tour + Stylized Urban Realism (leitura rápida em mobile).
  1. asfalto_opcao_1_novo      — Asfalto novo limpo cinza-ardósia (Av. Paulista revitalizada)
  2. asfalto_opcao_2_remendado — Asfalto urbano SP com remendos sutis e trincas seladas
  3. asfalto_opcao_3_arcade    — Asfalto azul-ardósia acetinado com faixas sutis de desgaste

Saídas:
  - world/materials/textures/asfalto/<id>_{albedo,normal,orm}.png
  - art/materiais/pranchas/asfaltos_3_opcoes.png (Albedo 1x | Tiled 2x2 | Normal | Roughness)
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
import OpenImageIO as oiio

REPO = Path(__file__).resolve().parents[3]
OUT_DIR = REPO / "world" / "materials" / "textures" / "asfalto"
SHEET_PATH = REPO / "art" / "materiais" / "pranchas" / "asfaltos_3_opcoes.png"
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


def periodic_stipple(seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return rng.uniform(0.0, 1.0, (N, N)).astype(np.float32)


def smooth_periodic(arr: np.ndarray, passes: int = 1) -> np.ndarray:
    out = arr
    for _ in range(passes):
        out = (
            out * 0.40
            + (np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1)) * 0.15
        )
    return out


def fbm(seed: int) -> np.ndarray:
    return (
        0.45 * periodic_noise(4, seed)
        + 0.30 * periodic_noise(10, seed + 13)
        + 0.15 * periodic_noise(24, seed + 37)
        + 0.10 * periodic_noise(56, seed + 71)
    )


def hex_rgb(h: str) -> np.ndarray:
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float32)


def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / max(e1 - e0, 1e-6), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def height_to_normal(h: np.ndarray, strength: float = 3.0) -> np.ndarray:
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


def make_opcao_1_novo() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Asfalto novo limpo (cinza-ardósia refinado com agregado mineral fino)."""
    macro = fbm(101)
    fine = smooth_periodic(periodic_stipple(202), 1)
    grit = periodic_stipple(303)
    # Sparse subtle mineral quartz flecks (gives crisp close-up texture without noise)
    specks = smoothstep(0.84, 0.96, grit) * 0.22

    c_dark = hex_rgb("2d343e")
    c_mid = hex_rgb("3b434f")
    c_speck = hex_rgb("646d7a")

    alb = c_dark[None, None, :] * (1.0 - macro[..., None]) + c_mid[None, None, :] * macro[..., None]
    alb *= (0.90 + 0.20 * fine[..., None])
    alb = alb * (1.0 - specks[..., None]) + c_speck[None, None, :] * specks[..., None]

    height = 0.35 * macro + 0.50 * fine + 0.15 * specks
    normal = height_to_normal(height, strength=3.4)
    ao = np.clip(0.84 + 0.16 * fine, 0.70, 1.0)
    rough = np.clip(0.66 + 0.16 * (1.0 - fine) + 0.08 * (macro - 0.5) - 0.06 * specks, 0.52, 0.90)
    orm = np.stack([ao, rough, np.zeros_like(ao)], axis=-1)
    return alb, normal, orm


def make_opcao_2_remendado() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Asfalto urbano paulistano com agregado mais áspero e trincas seladas orgânicas (sem retângulo repetitivo)."""
    macro = fbm(404)
    mid = periodic_noise(8, 455)
    fine = smooth_periodic(periodic_stipple(505), 1)
    warp = fbm(606) * 0.14

    # Organic branched sealed tar cracks (low-density so tiling stays natural)
    d1 = np.abs(np.sin(math.tau * (X * 1.0 + Y * 1.0 + warp)))
    d2 = np.abs(np.sin(math.tau * (X * 1.0 - Y * 1.0 - warp * 0.9)))
    d3 = np.abs(np.sin(math.tau * (X * 2.0 + warp * 1.3)))
    m_patch = smoothstep(0.56, 0.72, mid)
    c1 = np.exp(-((d1 / 0.022) ** 2)) * smoothstep(0.46, 0.74, fbm(707))
    c2 = np.exp(-((d2 / 0.020) ** 2)) * smoothstep(0.54, 0.80, fbm(808))
    c3 = np.exp(-((d3 / 0.018) ** 2)) * smoothstep(0.62, 0.84, fbm(818))
    tar = np.clip(np.maximum(np.maximum(c1, c2), c3 * 0.85), 0.0, 1.0)

    c_base = hex_rgb("404650")
    c_worn = hex_rgb("525964")
    c_dark_zone = hex_rgb("30363f")
    c_tar = hex_rgb("1b1f25")

    alb = c_base[None, None, :] * (1.0 - macro[..., None]) + c_worn[None, None, :] * macro[..., None]
    alb *= (0.87 + 0.24 * fine[..., None])
    # Organic darker resurfaced zones instead of a repeating hard rectangle
    alb = alb * (1.0 - 0.35 * m_patch[..., None]) + c_dark_zone[None, None, :] * (0.35 * m_patch[..., None])
    alb = alb * (1.0 - tar[..., None]) + c_tar[None, None, :] * tar[..., None]

    height = 0.48 * fine + 0.32 * macro - 0.24 * tar + 0.06 * m_patch
    normal = height_to_normal(height, strength=4.2)
    ao = np.clip(0.82 + 0.18 * fine - 0.32 * tar, 0.42, 1.0)
    rough = np.clip(0.76 + 0.16 * (1.0 - fine) - 0.10 * m_patch - 0.38 * tar, 0.32, 0.94)
    orm = np.stack([ao, rough, np.zeros_like(ao)], axis=-1)
    return alb, normal, orm


def make_opcao_3_arcade() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Asfalto estilizado Crazy Taxi World Tour (azul-ardósia com faixas sutis de rolagem)."""
    macro = fbm(909)
    fine = smooth_periodic(periodic_stipple(1010), 2)
    # Subtle longitudinal tire-wear & speed streaks (100% periodic)
    wear = 0.5 + 0.5 * np.sin(math.tau * X * 2.0)
    wear_sharp = np.power(wear, 1.6)
    streak = periodic_noise(24, 1111)
    streak_y = smooth_periodic(np.mean(streak, axis=0, keepdims=True) * 0.45 + streak * 0.55, 1)
    # Tiny crisp aggregate highlight dots
    dots = smoothstep(0.86, 0.97, periodic_stipple(1212)) * 0.16

    c_deep = hex_rgb("263140")
    c_mid = hex_rgb("354356")
    c_lane = hex_rgb("425166")

    alb = c_deep[None, None, :] * (1.0 - macro[..., None]) + c_mid[None, None, :] * macro[..., None]
    alb = alb * (1.0 - 0.32 * wear_sharp[..., None]) + c_lane[None, None, :] * (0.32 * wear_sharp[..., None])
    alb *= (0.92 + 0.16 * fine[..., None] + 0.08 * (streak_y[..., None] - 0.5))
    alb = np.clip(alb + dots[..., None] * np.array([0.42, 0.48, 0.58], dtype=np.float32), 0.0, 1.0)

    height = 0.45 * fine + 0.30 * macro + 0.15 * streak_y + 0.10 * dots
    normal = height_to_normal(height, strength=2.6)
    ao = np.clip(0.86 + 0.14 * fine, 0.72, 1.0)
    # Tire tracks reflect sky softly (classic arcade wet/satin road readability!)
    rough = np.clip(0.72 - 0.22 * wear_sharp + 0.10 * (1.0 - fine), 0.42, 0.88)
    orm = np.stack([ao, rough, np.zeros_like(ao)], axis=-1)
    return alb, normal, orm


def resize_np(arr: np.ndarray, size: int) -> np.ndarray:
    h, w, c = arr.shape
    bi = oiio.ImageBuf(oiio.ImageSpec(w, h, c, oiio.FLOAT))
    bi.set_pixels(oiio.ROI(0, w, 0, h, 0, 1, 0, c), arr.astype(np.float32))
    bo = oiio.ImageBufAlgo.resize(bi, roi=oiio.ROI(0, size, 0, size, 0, 1, 0, c))
    return np.asarray(bo.get_pixels(oiio.FLOAT), dtype=np.float32).copy()


def main():
    specs = [
        ("asfalto_opcao_1_novo", make_opcao_1_novo),
        ("asfalto_opcao_2_remendado", make_opcao_2_remendado),
        ("asfalto_opcao_3_arcade", make_opcao_3_arcade),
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

        cell = 256
        a1 = resize_np(alb, cell)
        ah = resize_np(alb, cell // 2)
        a2 = np.concatenate([np.concatenate([ah, ah], axis=1), np.concatenate([ah, ah], axis=1)], axis=0)
        nm = resize_np(nor, cell)
        rg = np.repeat(resize_np(orm[..., 1:2], cell), 3, axis=2)
        gap = np.full((cell, 8, 3), 0.12, dtype=np.float32)
        rows.append(np.concatenate([gap, a1, gap, a2, gap, nm, gap, rg, gap], axis=1))

    hgap = np.full((10, rows[0].shape[1], 3), 0.12, dtype=np.float32)
    sheet = np.concatenate([hgap, rows[0], hgap, rows[1], hgap, rows[2], hgap], axis=0)
    save_png(SHEET_PATH, sheet)
    print(f"Prancha comparativa salva: {SHEET_PATH} ({sheet.shape[1]}x{sheet.shape[0]})")


if __name__ == "__main__":
    main()
