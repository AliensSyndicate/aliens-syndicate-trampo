#!/usr/bin/env python3
"""TRAMPO Texture Library — Pipeline híbrido (IA + Blender Python / OpenImageIO / NumPy).

Gera a biblioteca original exclusiva do TRAMPO inspirada na linguagem visual de
Horizon Chase 2 (estudo em art/trampo_texture_library/ESTUDO_ARTISTICO_HC2.md):
  - 15 categorias obrigatórias, 58 materiais originais coesos
  - Seeds ilustradas geradas por IA (art/trampo_texture_library/seeds/) + síntese
    procedural estilizada (sem ruído fotográfico, sem sombras direcionais assadas)
  - Verificação matemática e correção seamless (edge delta + grade 3x3)
  - Mapas PBR seletivos: Albedo (sempre), Normal baixa frequência e ORM (apenas onde agregam)
  - Resoluções mobile padronizadas (512, 1024, 2048)
  - Texture Atlas urbano (2048x1024), Trim Sheet arquitetônico (2048x1024) e Atlas LOD (1024x1024)
  - Recursos StandardMaterial3D (.tres) e catalog.json prontos para Godot 4.8 Mobile
  - Pranchas de QA e painel comparativo ANTES (fotográfico CC0) vs. DEPOIS (TRAMPO HC2)

Uso:
  /Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13 \
      art/trampo_texture_library/src/build_trampo_library.py
"""
from __future__ import annotations

import json
import math
import os
from pathlib import Path
from typing import Any

import numpy as np
import OpenImageIO as oiio

REPO = Path(__file__).resolve().parents[3]
ART_DIR = REPO / "art" / "trampo_texture_library"
SEEDS_DIR = ART_DIR / "seeds"
PRANCHAS_DIR = ART_DIR / "pranchas"
OLD_TEX_DIR = REPO / "world" / "materials" / "textures"

OUT_ROOT = REPO / "world" / "materials" / "trampo_library"
OUT_TEX = OUT_ROOT / "textures"
OUT_ATLAS = OUT_ROOT / "atlases"
OUT_LIB = OUT_ROOT / "lib"

# ---------------------------------------------------------------------------
# Color & Image Helpers (sRGB float32 [0..1], shape HxWxC)
# ---------------------------------------------------------------------------
def hex_rgb(code: str) -> np.ndarray:
    c = code.lstrip("#")
    return np.array([int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16)], dtype=np.float32) / 255.0


def clamp01(a: np.ndarray) -> np.ndarray:
    return np.clip(a, 0.0, 1.0).astype(np.float32)


def luma(rgb: np.ndarray) -> np.ndarray:
    return (rgb[..., 0] * 0.2126 + rgb[..., 1] * 0.7152 + rgb[..., 2] * 0.0722).astype(np.float32)


def lerp(a: np.ndarray | float, b: np.ndarray | float, t: np.ndarray | float) -> np.ndarray:
    return (a * (1.0 - t) + b * t).astype(np.float32)


def adjust_hsv_simple(rgb: np.ndarray, sat: float = 1.0, val: float = 1.0, tint: tuple[float, float, float] = (1.0, 1.0, 1.0), hue_shift: float = 0.0) -> np.ndarray:
    out = rgb.copy()
    if abs(hue_shift) > 1e-4:
        # Rodrigues rotation around (1,1,1)/sqrt(3)
        ang = hue_shift * 2.0 * math.pi
        cos_a, sin_a = math.cos(ang), math.sin(ang)
        k = math.sqrt(1.0 / 3.0)
        dot = (out[..., 0] + out[..., 1] + out[..., 2]) * (1.0 / 3.0)
        cross0 = k * (out[..., 2] - out[..., 1])
        cross1 = k * (out[..., 0] - out[..., 2])
        cross2 = k * (out[..., 1] - out[..., 0])
        r = out[..., 0] * cos_a - cross0 * sin_a + dot * (1.0 - cos_a)
        g = out[..., 1] * cos_a - cross1 * sin_a + dot * (1.0 - cos_a)
        b = out[..., 2] * cos_a - cross2 * sin_a + dot * (1.0 - cos_a)
        out = np.stack([r, g, b], axis=-1)
    l = luma(out)[..., None]
    out = l + (out - l) * sat
    out = out * np.array(tint, dtype=np.float32)[None, None, :] * val
    return clamp01(out)


def read_image(path: Path) -> np.ndarray:
    inp = oiio.ImageInput.open(str(path))
    if inp is None:
        raise FileNotFoundError(f"Failed to read {path}")
    pixels = inp.read_image("float")
    inp.close()
    if pixels.ndim == 2:
        pixels = pixels[..., None]
    if pixels.shape[2] >= 3:
        return clamp01(pixels[..., :3])
    return np.repeat(clamp01(pixels[..., :1]), 3, axis=-1)


def write_png(path: Path, arr: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    data = np.clip(arr * 255.0 + 0.5, 0.0, 255.0).astype(np.uint8)
    h, w = data.shape[:2]
    ch = data.shape[2] if data.ndim == 3 else 1
    out = oiio.ImageOutput.create(str(path))
    spec = oiio.ImageSpec(w, h, ch, oiio.UINT8)
    spec.attribute("png:compressionLevel", 6)
    out.open(str(path), spec)
    out.write_image(np.ascontiguousarray(data))
    out.close()


def resize_img(arr: np.ndarray, w: int, h: int) -> np.ndarray:
    if arr.shape[0] == h and arr.shape[1] == w:
        return arr.astype(np.float32)
    ch = arr.shape[2] if arr.ndim == 3 else 1
    src = arr[..., None] if arr.ndim == 2 else arr
    spec = oiio.ImageSpec(src.shape[1], src.shape[0], ch, oiio.FLOAT)
    buf = oiio.ImageBuf(spec)
    buf.set_pixels(oiio.ROI.All, np.ascontiguousarray(src, dtype=np.float32))
    dst_roi = oiio.ROI(0, w, 0, h, 0, 1, 0, ch)
    dst = oiio.ImageBufAlgo.resize(buf, roi=dst_roi)
    out = dst.get_pixels(oiio.FLOAT).astype(np.float32)
    return out[..., 0] if arr.ndim == 2 else out


def periodic_blur(arr: np.ndarray, radius: int, passes: int = 2) -> np.ndarray:
    """Separable wrapped box blur — preserves seamless tiling."""
    if radius <= 0:
        return arr.astype(np.float32)
    a = arr.astype(np.float32)
    squeezed = False
    if a.ndim == 2:
        a = a[..., None]
        squeezed = True
    r = int(radius)
    w_len = 2 * r + 1
    for _ in range(passes):
        for axis in (0, 1):
            # Roll/pad periodically
            n = a.shape[axis]
            if r >= n:
                a = np.repeat(a.mean(axis=axis, keepdims=True), n, axis=axis)
                continue
            pad_before = np.take(a, np.arange(n - r - 1, n), axis=axis)
            pad_after = np.take(a, np.arange(0, r), axis=axis)
            padded = np.concatenate([pad_before, a, pad_after], axis=axis)
            cs = np.cumsum(padded, axis=axis, dtype=np.float64)
            hi = np.take(cs, np.arange(w_len, w_len + n), axis=axis)
            lo = np.take(cs, np.arange(0, n), axis=axis)
            a = ((hi - lo) / float(w_len)).astype(np.float32)
    return a[..., 0] if squeezed else a


def value_noise_periodic(h: int, w: int, cells_y: int, cells_x: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    grid = rng.random((cells_y, cells_x), dtype=np.float32)
    ty = (np.arange(h, dtype=np.float32) + 0.5) / h * cells_y
    tx = (np.arange(w, dtype=np.float32) + 0.5) / w * cells_x
    iy = np.floor(ty).astype(np.int32)
    ix = np.floor(tx).astype(np.int32)
    fy = ty - iy
    fx = tx - ix
    fy = fy * fy * (3.0 - 2.0 * fy)
    fx = fx * fx * (3.0 - 2.0 * fx)
    y0, y1 = iy % cells_y, (iy + 1) % cells_y
    x0, x1 = ix % cells_x, (ix + 1) % cells_x
    a = grid[y0[:, None], x0[None, :]]
    b = grid[y0[:, None], x1[None, :]]
    c = grid[y1[:, None], x0[None, :]]
    d = grid[y1[:, None], x1[None, :]]
    u = fx[None, :]
    v = fy[:, None]
    return ((a * (1.0 - u) + b * u) * (1.0 - v) + (c * (1.0 - u) + d * u) * v).astype(np.float32)


def fbm_periodic(h: int, w: int, octaves: list[tuple[int, int, float]], seed: int) -> np.ndarray:
    acc = np.zeros((h, w), dtype=np.float32)
    total = 0.0
    for i, (cy, cx, wt) in enumerate(octaves):
        acc += value_noise_periodic(h, w, cy, cx, seed + i * 97) * wt
        total += wt
    return acc / max(total, 1e-6)


def make_seamless_crossblend(img: np.ndarray, margin_frac: float = 0.16, axis_x: bool = True, axis_y: bool = True) -> np.ndarray:
    """Heals non-periodic seams cleanly while preserving interior AI brushwork."""
    h, w = img.shape[:2]
    out = img.copy()
    if axis_x:
        rolled = np.roll(out, w // 2, axis=1)
        x = np.linspace(0.0, 1.0, w, endpoint=False, dtype=np.float32)
        dist = np.minimum(x, 1.0 - x)
        t = np.clip(dist / max(margin_frac, 1e-3), 0.0, 1.0)
        # Smoothstep weight: 0 at edge (take rolled interior), 1 in center (take original)
        wt = (t * t * (3.0 - 2.0 * t))[None, :, None]
        out = out * wt + rolled * (1.0 - wt)
    if axis_y:
        rolled = np.roll(out, h // 2, axis=0)
        y = np.linspace(0.0, 1.0, h, endpoint=False, dtype=np.float32)
        dist = np.minimum(y, 1.0 - y)
        t = np.clip(dist / max(margin_frac, 1e-3), 0.0, 1.0)
        wt = (t * t * (3.0 - 2.0 * t))[:, None, None]
        out = out * wt + rolled * (1.0 - wt)
    return clamp01(out)


def edge_seam_score(img: np.ndarray) -> float:
    """Mean absolute seam difference across left-right and top-bottom wrap edges (0..255)."""
    lr = float(np.mean(np.abs(img[:, 0] - img[:, -1])) * 255.0)
    tb = float(np.mean(np.abs(img[0, :] - img[-1, :])) * 255.0)
    return round(0.5 * (lr + tb), 2)


def height_to_normal(height: np.ndarray, strength: float = 1.4, smooth_r: int = 1) -> np.ndarray:
    """HC2-style low-frequency OpenGL tangent normal map (+Y up)."""
    h_map = periodic_blur(height, smooth_r, passes=2) if smooth_r > 0 else height
    dx = (np.roll(h_map, -1, axis=1) - np.roll(h_map, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(h_map, -1, axis=0) - np.roll(h_map, 1, axis=0)) * 0.5 * strength
    # Note: image row 0 is top, so OpenGL +Y points UP (-dy)
    nx = -dx
    ny = dy
    nz = np.ones_like(nx)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    n = np.stack([nx * inv_len * 0.5 + 0.5, ny * inv_len * 0.5 + 0.5, nz * inv_len * 0.5 + 0.5], axis=-1)
    return clamp01(n)


def height_to_ao(height: np.ndarray, radius: int = 6, strength: float = 0.55) -> np.ndarray:
    blurred = periodic_blur(height, radius, passes=2)
    diff = np.clip(blurred - height, 0.0, 1.0)
    ao = 1.0 - np.clip(diff * strength * 3.5, 0.0, 0.42)
    return clamp01(ao)


def pack_orm(ao: np.ndarray, rough: np.ndarray, metal: np.ndarray) -> np.ndarray:
    return clamp01(np.stack([ao, rough, metal], axis=-1))


# ---------------------------------------------------------------------------
# Seed Cache (loads AI hand-painted seeds once)
# ---------------------------------------------------------------------------
_SEED_CACHE: dict[str, np.ndarray] = {}


def load_seed(name: str, size: int, heal: bool = True, heal_x: bool = True, heal_y: bool = True, margin: float = 0.14) -> np.ndarray:
    key = f"{name}_{size}_{heal}_{heal_x}_{heal_y}"
    if key in _SEED_CACHE:
        return _SEED_CACHE[key].copy()
    path = SEEDS_DIR / f"{name}.jpg"
    img = read_image(path)
    img = resize_img(img, size, size)
    if heal:
        img = make_seamless_crossblend(img, margin_frac=margin, axis_x=heal_x, axis_y=heal_y)
    _SEED_CACHE[key] = img
    return img.copy()


def painterly_grain(h: int, w: int, seed: int, scale: int = 8) -> np.ndarray:
    """Soft gouache brush-wash value variation (0..1), zero high-freq photo noise."""
    return fbm_periodic(h, w, [(scale, scale, 0.50), (scale * 2, scale * 2, 0.30), (scale * 4, scale * 4, 0.20)], seed)


# ---------------------------------------------------------------------------
# Specialized Procedural + Hybrid HC2 Texture Generators
# ---------------------------------------------------------------------------
def gen_paulista_wave(size: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Iconic Avenida Paulista wave pedra portuguesa: mathematically periodic,
    enriched with subtle AI stone brushwork transferred from the generated seed."""
    seed_img = load_seed("calcada_paulista", size, heal=False)
    # Extract soft monochrome painterly wash from AI seed (blurred/wrapped so no phase seam)
    brush = periodic_blur(luma(seed_img), max(1, size // 180), passes=1)
    brush = (brush - brush.mean()) * 0.18

    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    # Exact periodic 2x3 wave cycles across tile
    wave = 0.085 * np.sin(xx * 2.0 * math.pi * 2.0)
    phase_y = (yy + wave) * 3.0  # 3 full double-bands vertically
    band_f = phase_y - np.floor(phase_y)
    is_cream = (band_f < 0.5).astype(np.float32)
    # Soft band transition mask
    edge_dist = np.minimum(np.abs(band_f - 0.5), np.minimum(band_f, 1.0 - band_f))
    mortar_band = 1.0 - np.clip(edge_dist / 0.018, 0.0, 1.0)

    # Chunky rounded-square limestone stones aligned along wave
    cols, rows = 28.0, 24.0
    u = xx * cols
    v = (yy + wave) * rows
    row_id = np.floor(v).astype(np.int32)
    u_stagger = u + (row_id % 2) * 0.5
    col_id = np.floor(u_stagger).astype(np.int32)
    fu = np.abs((u_stagger - np.floor(u_stagger)) - 0.5) * 2.0
    fv = np.abs((v - np.floor(v)) - 0.5) * 2.0
    # Rounded square SDF
    r = 0.24
    qx = np.maximum(fu - (0.86 - r), 0.0)
    qy = np.maximum(fv - (0.84 - r), 0.0)
    sdf = np.sqrt(qx * qx + qy * qy) - r
    stone_mask = np.clip(0.5 - sdf / 0.09, 0.0, 1.0)
    stone_mask = stone_mask * (1.0 - mortar_band * 0.35)

    # Per-stone deterministic variation (warm/cool subtle shifts)
    h_val = np.sin(col_id * 127.1 + row_id * 311.7) * 43758.5453
    h_val = h_val - np.floor(h_val)
    h_col = np.sin(col_id * 41.3 + row_id * 17.9) * 9631.7
    h_col = h_col - np.floor(h_col)

    cream_base = lerp(hex_rgb("#cdc0ab"), hex_rgb("#e0d4be"), h_val[..., None])
    cream_base = adjust_hsv_simple(cream_base, sat=1.0, val=1.0, hue_shift=0.0) * (0.95 + 0.08 * h_col[..., None])
    dark_base = lerp(hex_rgb("#3e4452"), hex_rgb("#565d6e"), h_val[..., None]) * (0.94 + 0.10 * h_col[..., None])
    mortar_c = hex_rgb("#8e8374")

    stone_c = lerp(dark_base, cream_base, is_cream[..., None])
    stone_c = clamp01(stone_c + brush[..., None] * 0.35)
    # Soft top-bevel highlight inside each stone (ambient-only, no directional cast shadow)
    bevel = np.clip(-sdf / 0.24, 0.0, 1.0)
    stone_c = stone_c * (0.92 + 0.10 * bevel[..., None])

    alb = lerp(mortar_c, stone_c, stone_mask[..., None])
    height = clamp01(0.18 + 0.72 * stone_mask * (0.75 + 0.25 * bevel))
    rough = clamp01(lerp(0.92, 0.76 + 0.08 * (h_val - 0.5), stone_mask))
    return alb, height, rough


def gen_concrete_slabs(size: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    base = load_seed("reboco", size, heal=True, margin=0.18)
    base = adjust_hsv_simple(base, sat=0.38, val=0.84, tint=(0.98, 0.99, 1.03))
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    cols, rows = 4.0, 4.0
    v = yy * rows
    ri = np.floor(v).astype(np.int32)
    u = xx * cols + (ri % 2) * 0.5
    ci = np.floor(u).astype(np.int32)
    fu = np.minimum(u - np.floor(u), 1.0 - (u - np.floor(u)))
    fv = np.minimum(v - np.floor(v), 1.0 - (v - np.floor(v)))
    seam = np.maximum(1.0 - np.clip(fu / 0.022, 0.0, 1.0), 1.0 - np.clip(fv / 0.022, 0.0, 1.0))
    hv = np.sin(ci * 19.7 + ri * 73.1) * 4375.5
    hv = hv - np.floor(hv)
    slab = base * (0.90 + 0.16 * hv[..., None])
    alb = lerp(slab, hex_rgb("#6e6b68"), seam[..., None] * 0.72)
    height = clamp01(0.78 - seam * 0.55 + (luma(base) - 0.5) * 0.08)
    rough = clamp01(lerp(0.80, 0.93, seam))
    return alb, height, rough


def gen_tactile_yellow(size: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    base = load_seed("reboco", size, heal=True, margin=0.16)
    yellow = adjust_hsv_simple(base, sat=0.55, val=1.0, tint=(1.04, 0.84, 0.18))
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    # 6x6 tactile warning domes per tile
    n = 6.0
    fx = (xx * n) - np.floor(xx * n) - 0.5
    fy = (yy * n) - np.floor(yy * n) - 0.5
    d = np.sqrt(fx * fx + fy * fy)
    dome = np.clip((0.30 - d) / 0.08, 0.0, 1.0)
    dome_top = np.clip((0.24 - d) / 0.14, 0.0, 1.0)
    # Tile border seam (2x2 plates)
    px = np.minimum((xx * 2.0) % 1.0, 1.0 - ((xx * 2.0) % 1.0))
    py = np.minimum((yy * 2.0) % 1.0, 1.0 - ((yy * 2.0) % 1.0))
    seam = np.maximum(1.0 - np.clip(px / 0.025, 0.0, 1.0), 1.0 - np.clip(py / 0.025, 0.0, 1.0))
    alb = yellow * (0.94 + 0.14 * dome_top[..., None])
    alb = lerp(alb, hex_rgb("#9a7216"), seam[..., None] * 0.7)
    height = clamp01(0.45 + 0.45 * dome * (0.6 + 0.4 * dome_top) - seam * 0.35)
    rough = clamp01(0.56 - 0.10 * dome_top + 0.25 * seam)
    return alb, height, rough


def gen_concrete_blocks(size: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    conc = load_seed("concreto", size, heal=True, margin=0.14)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    cols, rows = 4.0, 8.0
    v = yy * rows
    ri = np.floor(v).astype(np.int32)
    u = xx * cols + (ri % 2) * 0.5
    ci = np.floor(u).astype(np.int32)
    fu = np.minimum(u - np.floor(u), 1.0 - (u - np.floor(u)))
    fv = np.minimum(v - np.floor(v), 1.0 - (v - np.floor(v)))
    mortar = np.maximum(1.0 - np.clip(fu / 0.032, 0.0, 1.0), 1.0 - np.clip(fv / 0.055, 0.0, 1.0))
    hv = np.sin(ci * 27.3 + ri * 91.7) * 9817.3
    hv = hv - np.floor(hv)
    block = adjust_hsv_simple(conc, sat=0.5, val=0.86 + 0.16 * hv.mean())
    block = block * (0.89 + 0.18 * hv[..., None])
    alb = lerp(block, hex_rgb("#78797d"), mortar[..., None] * 0.85)
    height = clamp01(0.75 - mortar * 0.55 + (luma(conc) - 0.5) * 0.06)
    rough = clamp01(lerp(0.84, 0.95, mortar))
    return alb, height, rough


def gen_facade_curtain_wall(size: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Avenida Paulista stylized corporate glass curtain-wall."""
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    cols, rows = 4.0, 4.0
    u, v = xx * cols, yy * rows
    ci, ri = np.floor(u).astype(np.int32), np.floor(v).astype(np.int32)
    fu, fv = u - ci, v - ri
    mullion = np.maximum(
        (fu < 0.06) | (fu > 0.94),
        (fv < 0.09) | (fv > 0.91)
    ).astype(np.float32)
    spandrel = (fv < 0.24).astype(np.float32)
    hv = np.sin(ci * 13.7 + ri * 53.3) * 4375.8
    hv = hv - np.floor(hv)
    # Sky gradient inside each pane + painted diagonal reflection streak
    pane_grad = np.clip((fv - 0.24) / 0.67, 0.0, 1.0)
    glass_dark = hex_rgb("#1e3f5b")
    glass_mid = hex_rgb("#346d91")
    glass_hi = hex_rgb("#5ea3c4")
    glass = lerp(glass_dark, glass_mid, pane_grad[..., None])
    glass = lerp(glass, glass_hi, (pane_grad * pane_grad * 0.75)[..., None])
    glass = glass * (0.90 + 0.18 * hv[..., None])
    streak_pos = (fu - (1.0 - fv) * 0.55)
    streak = np.clip(1.0 - np.abs(streak_pos - 0.18 - 0.25 * hv) / 0.11, 0.0, 1.0) * 0.22
    glass = clamp01(glass + np.array([0.85, 0.94, 1.0], dtype=np.float32) * streak[..., None])
    # Occasional warm interior blind hint
    has_blind = ((hv > 0.58) & (fv > 0.68)).astype(np.float32) * 0.48
    glass = lerp(glass, hex_rgb("#e2d4bc"), has_blind[..., None])

    mull_c = load_seed("metal_pintado", size, heal=True, margin=0.12)
    mull_c = adjust_hsv_simple(mull_c, sat=0.55, val=0.68, tint=(0.94, 0.98, 1.05))
    spand_c = adjust_hsv_simple(mull_c, sat=0.7, val=0.82, tint=(0.82, 0.95, 1.08))

    alb = glass
    alb = lerp(alb, spand_c, spandrel[..., None])
    alb = lerp(alb, mull_c, mullion[..., None])
    is_glass = (1.0 - mullion) * (1.0 - spandrel)
    height = clamp01(0.25 + 0.55 * mullion + 0.35 * spandrel)
    rough = clamp01(lerp(0.42, 0.12, is_glass))
    metal = clamp01(lerp(0.65, 0.22, is_glass))
    return alb, height, pack_orm(height_to_ao(height, 4, 0.45), rough, metal)


def gen_facade_pastilha_deco(size: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Centro Histórico / República mid-century ceramic pastilha + art deco windows."""
    stucco = load_seed("reboco", size, heal=True, margin=0.14)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    # Pastilha ceramic mosaic base
    tc, tr = 32.0, 32.0
    tu, tv = xx * tc, yy * tr
    ti, tj = np.floor(tu).astype(np.int32), np.floor(tv).astype(np.int32)
    tfu, tfv = tu - ti, tv - tj
    grout = ((tfu < 0.12) | (tfv < 0.12)).astype(np.float32)
    th = np.sin(ti * 12.9 + tj * 78.2) * 4375.5
    th = th - np.floor(th)
    c_ivory = hex_rgb("#e5dac5")
    c_teal = hex_rgb("#7ba9ad")
    c_sand = hex_rgb("#cbb797")
    tile = lerp(c_ivory, c_sand, np.clip((th - 0.35) * 2.5, 0.0, 1.0)[..., None])
    tile = lerp(tile, c_teal, (th > 0.78).astype(np.float32)[..., None])
    tile = tile * (0.94 + 0.10 * luma(stucco)[..., None])
    wall = lerp(tile, hex_rgb("#9e9383"), grout[..., None] * 0.75)

    # 2x2 Art Deco recessed windows
    wc, wr = 2.0, 2.0
    wu, wv = (xx * wc) % 1.0, (yy * wr) % 1.0
    frame_outer = ((wu > 0.18) & (wu < 0.82) & (wv > 0.14) & (wv < 0.86)).astype(np.float32)
    pane = ((wu > 0.25) & (wu < 0.75) & (wv > 0.22) & (wv < 0.78)).astype(np.float32)
    bar = ((np.abs(wu - 0.5) < 0.025) | (np.abs(wv - 0.52) < 0.022)).astype(np.float32) * pane
    glass_g = np.clip((wv - 0.22) / 0.56, 0.0, 1.0)
    glass = lerp(hex_rgb("#214358"), hex_rgb("#4d8ea8"), glass_g[..., None])
    alb = lerp(wall, hex_rgb("#efe6d3"), frame_outer[..., None])
    alb = lerp(alb, glass, pane[..., None])
    alb = lerp(alb, hex_rgb("#f0e9da"), bar[..., None])
    # Cornice band
    cornice = ((wv < 0.06) | (wv > 0.94)).astype(np.float32)
    alb = lerp(alb, hex_rgb("#dfd3be"), cornice[..., None])
    height = clamp01(0.55 + 0.18 * frame_outer + 0.20 * cornice - 0.42 * pane + 0.15 * bar - 0.05 * grout)
    rough = clamp01(lerp(0.62, 0.14, pane * (1.0 - bar)))
    metal = np.zeros_like(rough)
    return alb, height, pack_orm(height_to_ao(height, 5, 0.50), rough, metal)


def gen_facade_sobrado_bixiga(size: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Bixiga / Liberdade colorful hand-painted sobrado wall with shuttered windows."""
    stucco = load_seed("reboco", size, heal=True, margin=0.15)
    wall = adjust_hsv_simple(stucco, sat=1.35, val=0.96, tint=(1.04, 0.78, 0.46))
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    wu, wv = (xx * 2.0) % 1.0, (yy * 2.0) % 1.0
    # Lower cream wainscot band
    dado = (wv < 0.18).astype(np.float32)
    alb = lerp(wall, hex_rgb("#e9dec9"), dado[..., None])
    # Trim border
    trim = ((wu > 0.24) & (wu < 0.76) & (wv > 0.24) & (wv < 0.84)).astype(np.float32)
    pane = ((wu > 0.29) & (wu < 0.71) & (wv > 0.29) & (wv < 0.79)).astype(np.float32)
    shutter_l = ((wu > 0.13) & (wu <= 0.25) & (wv > 0.28) & (wv < 0.80)).astype(np.float32)
    shutter_r = ((wu >= 0.75) & (wu < 0.87) & (wv > 0.28) & (wv < 0.80)).astype(np.float32)
    shutter = np.maximum(shutter_l, shutter_r)
    louver = 0.84 + 0.16 * np.sin(wv * 130.0)
    shutter_c = hex_rgb("#2c6b66") * louver[..., None]
    glass = lerp(hex_rgb("#234963"), hex_rgb("#5ca0bc"), np.clip((wv - 0.29) / 0.5, 0.0, 1.0)[..., None])
    sill = ((wu > 0.20) & (wu < 0.80) & (wv > 0.20) & (wv <= 0.25)).astype(np.float32)
    alb = lerp(alb, hex_rgb("#f4ede0"), trim[..., None])
    alb = lerp(alb, glass, pane[..., None])
    alb = lerp(alb, shutter_c, shutter[..., None])
    alb = lerp(alb, hex_rgb("#f4ede0"), sill[..., None])
    # White cross bars
    bars = ((np.abs(wu - 0.5) < 0.018) | (np.abs(wv - 0.54) < 0.018)).astype(np.float32) * pane
    alb = lerp(alb, hex_rgb("#f4ede0"), bars[..., None])
    height = clamp01(0.55 + 0.14 * trim + 0.18 * shutter + 0.22 * sill - 0.36 * pane + 0.12 * bars)
    rough = clamp01(lerp(0.76, 0.14, pane * (1.0 - bars)))
    return alb, height, pack_orm(height_to_ao(height, 5, 0.52), rough, np.zeros_like(rough))


def gen_facade_comercio_porta(size: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Commercial ground-floor roll-up steel shutter (porta de aço) + shop sign band."""
    metal = load_seed("metal_pintado", size, heal=True, margin=0.14)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    slats = 0.85 + 0.15 * np.sin(yy * 2.0 * math.pi * 24.0)
    shutter = adjust_hsv_simple(metal, sat=0.35, val=1.08, tint=(0.98, 1.0, 1.04)) * slats[..., None]
    # Vertical pillars dividing 2 shop bays
    u = (xx * 2.0) % 1.0
    pillar = ((u < 0.08) | (u > 0.92)).astype(np.float32)
    header = (yy < 0.22).astype(np.float32)
    awning = ((yy >= 0.22) & (yy < 0.30)).astype(np.float32)
    stripe = (np.sin(xx * 2.0 * math.pi * 16.0) > 0.0).astype(np.float32)
    awning_c = lerp(hex_rgb("#d64232"), hex_rgb("#f4ebd8"), stripe[..., None])
    plaster = load_seed("reboco", size, heal=True, margin=0.14)
    sign_band = adjust_hsv_simple(plaster, sat=1.1, val=0.92, tint=(0.24, 0.56, 0.82))
    alb = shutter
    alb = lerp(alb, awning_c, awning[..., None])
    alb = lerp(alb, sign_band, header[..., None])
    alb = lerp(alb, hex_rgb("#dfd5c2"), pillar[..., None])
    is_shutter = (1.0 - pillar) * (1.0 - header) * (1.0 - awning)
    height = clamp01(0.45 + 0.08 * slats * is_shutter + 0.28 * pillar + 0.24 * header + 0.30 * awning)
    rough = clamp01(lerp(0.76, 0.36, is_shutter))
    met = clamp01(is_shutter * 0.65)
    return alb, height, pack_orm(height_to_ao(height, 5, 0.52), rough, met)


def gen_window_stylized(size: int, kind: str) -> tuple[np.ndarray, np.ndarray | None, np.ndarray | None]:
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    if kind == "corporativo":
        g = np.clip(yy, 0.0, 1.0)
        alb = lerp(hex_rgb("#214c6b"), hex_rgb("#68b0cf"), g[..., None])
        streak = np.clip(1.0 - np.abs((xx + yy * 0.6) - 0.82) / 0.14, 0.0, 1.0) * 0.28
        streak2 = np.clip(1.0 - np.abs((xx + yy * 0.6) - 0.56) / 0.05, 0.0, 1.0) * 0.16
        alb = clamp01(alb + (streak + streak2)[..., None])
        return alb, None, None
    elif kind == "residencial":
        alb = lerp(hex_rgb("#234257"), hex_rgb("#518ca8"), yy[..., None])
        curtain_l = (xx < 0.26).astype(np.float32)
        curtain_r = (xx > 0.74).astype(np.float32)
        curt = np.maximum(curtain_l, curtain_r)
        folds = 0.88 + 0.12 * np.sin(xx * 2.0 * math.pi * 14.0)
        alb = lerp(alb, hex_rgb("#ede2cd") * folds[..., None], curt[..., None])
        frame = ((xx < 0.07) | (xx > 0.93) | (yy < 0.07) | (yy > 0.93) | (np.abs(xx - 0.5) < 0.028) | (np.abs(yy - 0.45) < 0.025)).astype(np.float32)
        alb = lerp(alb, hex_rgb("#f4efe4"), frame[..., None])
        h = clamp01(0.25 + 0.55 * frame + 0.10 * curt)
        r = clamp01(lerp(0.12, 0.72, np.maximum(frame, curt)))
        return alb, h, pack_orm(height_to_ao(h, 4, 0.42), r, np.zeros_like(r))
    elif kind == "vitrine":
        # Dark interior + bright diagonal sky sheen + shelf silhouettes
        alb = lerp(hex_rgb("#1a2b3c"), hex_rgb("#2c516b"), yy[..., None])
        shelf = ((np.abs(yy - 0.68) < 0.02) | (np.abs(yy - 0.82) < 0.02)).astype(np.float32) * 0.45
        alb = lerp(alb, hex_rgb("#e5bb78"), shelf[..., None])
        streak = np.clip(1.0 - np.abs((xx + yy * 0.5) - 0.75) / 0.12, 0.0, 1.0) * 0.30
        alb = clamp01(alb + streak[..., None])
        frame = ((xx < 0.05) | (xx > 0.95) | (yy < 0.06) | (yy > 0.94)).astype(np.float32)
        alb = lerp(alb, hex_rgb("#394352"), frame[..., None])
        return alb, None, None
    else:  # cobogo_vidro
        n = 4.0
        u, v = (xx * n) % 1.0, (yy * n) % 1.0
        d = np.hypot(u - 0.5, v - 0.5)
        hole = (d < 0.30).astype(np.float32)
        block_c = lerp(hex_rgb("#d6cbb6"), hex_rgb("#ebe3d2"), painter_val := painterly_grain(size, size, 301, 6)[..., None])
        glass_c = lerp(hex_rgb("#4ea2b8"), hex_rgb("#2b667d"), np.clip(d / 0.30, 0.0, 1.0)[..., None])
        alb = lerp(block_c, glass_c, hole[..., None])
        h = clamp01(0.82 - hole * 0.55)
        r = clamp01(lerp(0.82, 0.18, hole))
        return alb, h, pack_orm(height_to_ao(h, 4, 0.5), r, np.zeros_like(r))


def gen_tire_tread(size: int, pattern: str = "tread") -> tuple[np.ndarray, np.ndarray]:
    g = painterly_grain(size, size, 512, 6)
    base = lerp(hex_rgb("#252a36"), hex_rgb("#343a49"), g[..., None])
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    if pattern == "tread":
        # Stylized chunky chevron tread grooves (HC2 matte blue-charcoal rubber)
        chevron = np.abs(xx - 0.5) * 2.0
        groove_v = np.sin((yy * 8.0 + chevron * 1.4) * 2.0 * math.pi)
        groove_c = ((np.abs(xx - 0.25) < 0.04) | (np.abs(xx - 0.75) < 0.04) | (np.abs(xx - 0.5) < 0.028)).astype(np.float32)
        cut = np.maximum((groove_v > 0.62).astype(np.float32), groove_c)
        alb = lerp(base, hex_rgb("#191d26"), cut[..., None] * 0.85)
        h = clamp01(0.82 - cut * 0.52)
        return alb, h
    elif pattern == "speedbump":
        # Periodic 4 full yellow/charcoal stripes across [0..1)
        ph = (xx * 4.0) % 1.0
        stripe = np.clip((0.5 - np.abs(ph - 0.5)) * 24.0 - 5.5, 0.0, 1.0)
        alb = lerp(base, hex_rgb("#e8b62c"), stripe[..., None] * 0.92)
        h = clamp01(0.65 + 0.14 * stripe + 0.05 * g)
        return alb, h


def gen_foliage_canopy(size: int, with_flowers: bool = False) -> tuple[np.ndarray, np.ndarray]:
    """Chunky overlapping stylized leaves painted in NumPy (zero photo noise)."""
    rng = np.random.default_rng(707 if not with_flowers else 808)
    bg = hex_rgb("#255638")
    alb = np.broadcast_to(bg, (size, size, 3)).copy()
    height = np.full((size, size), 0.25, dtype=np.float32)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    palette = [hex_rgb("#2d6c3d"), hex_rgb("#3e873f"), hex_rgb("#5ea342"), hex_rgb("#7dbe48"), hex_rgb("#94cc52")]
    n_leaves = 190
    for i in range(n_leaves):
        cx = rng.random()
        cy = rng.random()
        rx = rng.uniform(0.055, 0.105)
        ry = rx * rng.uniform(0.65, 0.92)
        ang = rng.uniform(0, math.pi * 2.0)
        dx = xx - cx
        dy = yy - cy
        dx = dx - np.round(dx)
        dy = dy - np.round(dy)
        ca, sa = math.cos(ang), math.sin(ang)
        ux = (dx * ca + dy * sa) / rx
        uy = (-dx * sa + dy * ca) / ry
        d = np.sqrt(ux * ux + uy * uy)
        m = np.clip((1.0 - d) / 0.16, 0.0, 1.0)
        layer = i / float(n_leaves)
        col = palette[min(len(palette) - 1, int(layer * len(palette) + rng.uniform(-0.4, 0.4)))]
        # Soft painted center highlight
        col = clamp01(col * (0.90 + 0.20 * np.clip(1.0 - d, 0.0, 1.0)[..., None]))
        alb = lerp(alb, col, m[..., None])
        height = lerp(height, 0.35 + 0.60 * layer, m)
    if with_flowers:
        f_cols = [hex_rgb("#f06fa0"), hex_rgb("#ffd146"), hex_rgb("#f58b4e"), hex_rgb("#ba7ce8")]
        for i in range(28):
            cx, cy = rng.random(), rng.random()
            r = rng.uniform(0.025, 0.042)
            dx, dy = xx - cx, yy - cy
            dx -= np.round(dx)
            dy -= np.round(dy)
            d = np.sqrt(dx * dx + dy * dy) / r
            m = np.clip((1.0 - d) / 0.25, 0.0, 1.0)
            col = f_cols[i % len(f_cols)]
            alb = lerp(alb, col, m[..., None])
            # Bright flower center
            mc = np.clip((0.35 - d) / 0.20, 0.0, 1.0)
            alb = lerp(alb, hex_rgb("#fff3c2"), mc[..., None])
            height = lerp(height, 0.96, m)
    return alb, height


def gen_cardboard_and_packaging(size: int, kind: str) -> tuple[np.ndarray, np.ndarray | None]:
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    g = painterly_grain(size, size, 910, 6)
    if kind == "kraft":
        flute = 0.95 + 0.05 * np.sin(yy * 2.0 * math.pi * 40.0)
        alb = lerp(hex_rgb("#ba8751"), hex_rgb("#d2a36c"), g[..., None]) * flute[..., None]
        h = clamp01(0.5 + 0.15 * np.sin(yy * 2.0 * math.pi * 40.0) + 0.12 * g)
        return alb, h
    elif kind == "delivery":
        base = lerp(hex_rgb("#d99a54"), hex_rgb("#e8b06c"), g[..., None])
        # Teal/yellow TRAMPO-style simplified packaging tape & band (no real logo text)
        band = ((np.abs(yy - 0.5) < 0.08) | (np.abs(xx - 0.5) < 0.055)).astype(np.float32)
        alb = lerp(base, hex_rgb("#1eb9a2"), band[..., None])
        stripe = (np.abs(yy - 0.5) < 0.02).astype(np.float32)
        alb = lerp(alb, hex_rgb("#ffd13b"), stripe[..., None])
        h = clamp01(0.52 + 0.08 * band + 0.05 * g)
        return alb, h
    elif kind == "fruit":
        # Stylized citrus peel (seamless vibrant orange-gold with soft painted dimples)
        d = fbm_periodic(size, size, [(10, 10, 0.55), (20, 20, 0.30), (40, 40, 0.15)], 930)
        alb = lerp(hex_rgb("#e67419"), hex_rgb("#f9b232"), d[..., None])
        return alb, clamp01(0.5 + 0.18 * d)
    else:  # wicker
        wx = xx * 8.0
        wy = yy * 8.0
        ci, ri = np.floor(wx).astype(np.int32), np.floor(wy).astype(np.int32)
        fu, fv = wx - ci, wy - ri
        parity = ((ci + ri) % 2).astype(np.float32)
        horz = np.sin(fv * math.pi)
        vert = np.sin(fu * math.pi)
        h = lerp(vert * 0.65 + 0.25, horz * 0.65 + 0.25, parity)
        c_a = hex_rgb("#cca058")
        c_b = hex_rgb("#9a672e")
        alb = lerp(c_b, c_a, np.clip(h, 0.0, 1.0)[..., None]) * (0.93 + 0.10 * g[..., None])
        return alb, clamp01(h)


def gen_signage_and_urban(size: int, kind: str) -> tuple[np.ndarray, np.ndarray | None, np.ndarray | None]:
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    g = painterly_grain(size, size, 1020, 5)
    if kind == "placa_sp":
        # Iconic São Paulo blue street sign with crisp white border (no baked bitmap clutter)
        alb = lerp(hex_rgb("#1c4d8f"), hex_rgb("#2660ad"), g[..., None])
        border = ((xx > 0.04) & (xx < 0.96) & (yy > 0.08) & (yy < 0.92)).astype(np.float32)
        inner = ((xx > 0.075) & (xx < 0.925) & (yy > 0.13) & (yy < 0.87)).astype(np.float32)
        alb = lerp(alb, hex_rgb("#f4f2eb"), (border - inner)[..., None])
        # Abstract crisp horizontal name bar graphic (clean reusable decal template)
        bar1 = ((xx > 0.18) & (xx < 0.82) & (yy > 0.36) & (yy < 0.50)).astype(np.float32)
        bar2 = ((xx > 0.28) & (xx < 0.72) & (yy > 0.58) & (yy < 0.66)).astype(np.float32)
        alb = lerp(alb, hex_rgb("#f4f2eb"), np.maximum(bar1, bar2)[..., None])
        return alb, None, None
    elif kind == "ciclofaixa":
        asph = load_seed("asfalto", size, heal=True, margin=0.14)
        red = lerp(hex_rgb("#b03234"), hex_rgb("#c74240"), luma(asph)[..., None] * 0.65)
        stripe = ((xx < 0.09) | (xx > 0.91)).astype(np.float32)
        dash = ((np.abs(xx - 0.5) < 0.032) & (((yy * 4.0) % 1.0) < 0.52)).astype(np.float32)
        alb = lerp(red, hex_rgb("#f2ead8"), np.maximum(stripe, dash)[..., None])
        h = clamp01(0.45 + 0.10 * luma(asph))
        return alb, h, None
    elif kind == "meio_fio":
        conc = load_seed("concreto", size, heal=True, margin=0.14)
        blk = ((xx * 2.0) % 1.0 < 0.5).astype(np.float32)
        yellow = adjust_hsv_simple(conc, sat=0.5, val=1.0, tint=(1.08, 0.88, 0.18))
        white = adjust_hsv_simple(conc, sat=0.12, val=1.18, tint=(1.02, 1.0, 0.96))
        alb = lerp(white, yellow, blk[..., None])
        seam = (np.minimum((xx * 4.0) % 1.0, 1.0 - ((xx * 4.0) % 1.0)) < 0.028).astype(np.float32)
        alb = lerp(alb, hex_rgb("#5d5e63"), seam[..., None] * 0.7)
        h = clamp01(0.76 - seam * 0.48)
        return alb, h, None
    else:  # grade_bueiro_ferro
        base = load_seed("metal_pintado", size, heal=True, margin=0.14)
        iron = adjust_hsv_simple(base, sat=0.4, val=0.68, tint=(0.95, 0.96, 1.02))
        frame = ((xx < 0.10) | (xx > 0.90) | (yy < 0.10) | (yy > 0.90)).astype(np.float32)
        slot_y = ((yy * 8.0) % 1.0)
        slot_x = ((xx * 2.0) % 1.0)
        slot = ((slot_y > 0.25) & (slot_y < 0.75) & (slot_x > 0.18) & (slot_x < 0.82)).astype(np.float32) * (1.0 - frame)
        alb = lerp(iron, hex_rgb("#1c222d"), slot[..., None])
        h = clamp01(0.78 - slot * 0.65)
        rough = clamp01(lerp(0.46, 0.92, slot))
        met = clamp01(lerp(0.78, 0.10, slot))
        return alb, h, pack_orm(height_to_ao(h, 4, 0.55), rough, met)


# ---------------------------------------------------------------------------
# Full 58-Material Library Definition across ALL 15 Categories
# ---------------------------------------------------------------------------
def build_all_materials() -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []

    def save_mat(cat: str, mid: str, nome_pt: str, size: int, albedo: np.ndarray,
                 height: np.ndarray | None = None, normal_strength: float = 1.2, normal_smooth: int = 1,
                 orm: np.ndarray | None = None, scalar_rough: float = 0.82, scalar_metal: float = 0.0,
                 seamless: bool = True, origem: str = "IA+Blender", uso_sp: str = "", clearcoat: float = 0.0):
        tex_dir = OUT_TEX / cat
        lib_dir = OUT_LIB / cat
        tex_dir.mkdir(parents=True, exist_ok=True)
        lib_dir.mkdir(parents=True, exist_ok=True)

        alb_path = tex_dir / f"{mid}_albedo.png"
        write_png(alb_path, albedo)
        maps = ["albedo"]

        nor_path = None
        if height is not None:
            nor = height_to_normal(height, strength=normal_strength, smooth_r=normal_smooth)
            nor_path = tex_dir / f"{mid}_normal.png"
            write_png(nor_path, nor)
            maps.append("normal")

        orm_path = None
        if orm is not None:
            orm_path = tex_dir / f"{mid}_orm.png"
            write_png(orm_path, orm)
            maps.append("orm")

        seam_val = edge_seam_score(albedo) if seamless else 0.0

        # Godot 4 StandardMaterial3D .tres
        tres_path = lib_dir / f"{mid}.tres"
        ext_lines = [f'[ext_resource type="Texture2D" path="res://world/materials/trampo_library/textures/{cat}/{mid}_albedo.png" id="1_alb"]']
        body_lines = [
            f'resource_name = "{mid}"',
            'albedo_texture = ExtResource("1_alb")',
        ]
        eid = 2
        if orm_path is not None:
            ext_lines.append(f'[ext_resource type="Texture2D" path="res://world/materials/trampo_library/textures/{cat}/{mid}_orm.png" id="{eid}_orm"]')
            body_lines += [
                'metallic = 1.0',
                f'metallic_texture = ExtResource("{eid}_orm")',
                'metallic_texture_channel = 2',
                f'roughness_texture = ExtResource("{eid}_orm")',
                'roughness_texture_channel = 1',
                'ao_enabled = true',
                'ao_light_affect = 0.42',
                f'ao_texture = ExtResource("{eid}_orm")',
            ]
            eid += 1
        else:
            body_lines += [
                f'metallic = {scalar_metal:.2f}',
                f'roughness = {scalar_rough:.2f}',
            ]
        if nor_path is not None:
            ext_lines.append(f'[ext_resource type="Texture2D" path="res://world/materials/trampo_library/textures/{cat}/{mid}_normal.png" id="{eid}_nor"]')
            body_lines += [
                'normal_enabled = true',
                f'normal_texture = ExtResource("{eid}_nor")',
                'normal_scale = 0.75',
            ]
        if clearcoat > 0.0:
            body_lines += [
                'clearcoat_enabled = true',
                f'clearcoat = {clearcoat:.2f}',
                'clearcoat_roughness = 0.18',
            ]
        body_lines.append('texture_filter = 5')
        tres_text = "[gd_resource type=\"StandardMaterial3D\" format=3]\n\n" + "\n".join(ext_lines) + "\n\n[resource]\n" + "\n".join(body_lines) + "\n"
        tres_path.write_text(tres_text, encoding="utf-8")

        rec = {
            "id": mid,
            "categoria": cat,
            "nome_pt": nome_pt,
            "resolucao": size,
            "mapas": maps,
            "seamless": seamless,
            "seam_delta": seam_val,
            "origem": origem,
            "uso_sp": uso_sp,
            "clearcoat": clearcoat,
            "roughness_padrao": scalar_rough,
            "metallic_padrao": scalar_metal,
            "albedo": f"res://world/materials/trampo_library/textures/{cat}/{mid}_albedo.png",
            "tres": f"res://world/materials/trampo_library/lib/{cat}/{mid}.tres",
        }
        records.append(rec)
        print(f"  [{cat:22s}] {mid:30s} {size:4d}px maps={','.join(maps):18s} seam={seam_val:5.2f}")

    # 1. ASFALTO (4 variações, 1024px)
    print("\n--- 1. Asfalto ---")
    asph = load_seed("asfalto", 1024, heal=True, margin=0.14)
    asph_h = periodic_blur(luma(asph), 2)
    # Novo: limpo, escuro azul-ardósia, mínimas marcas
    asph_novo = adjust_hsv_simple(lerp(asph, periodic_blur(asph, 12), 0.35), sat=0.95, val=0.88, tint=(0.94, 0.98, 1.06))
    save_mat("asfalto", "asf_novo", "Asfalto Novo", 1024, asph_novo, asph_h * 0.45, 0.65, 2,
             orm=None, scalar_rough=0.80, uso_sp="Avenida Paulista e vias recapeadas")
    # Antigo: levemente mais claro e morno
    asph_ant = adjust_hsv_simple(asph, sat=0.72, val=1.18, tint=(1.04, 1.01, 0.96))
    save_mat("asfalto", "asf_antigo", "Asfalto Antigo", 1024, asph_ant, asph_h, 0.95, 2,
             orm=pack_orm(height_to_ao(asph_h, 6, 0.35), clamp01(0.82 + (0.5 - luma(asph_ant)) * 0.18), np.zeros_like(asph_h)),
             uso_sp="Centro Histórico e ruas secundárias")
    # Desgastado: trilhas de pneu e manchas suaves estilizadas
    patch = fbm_periodic(1024, 1024, [(4, 4, 0.6), (8, 8, 0.4)], 111)
    asph_desg = adjust_hsv_simple(asph, sat=0.85, val=1.08, tint=(1.05, 0.99, 0.92))
    asph_desg = lerp(asph_desg, adjust_hsv_simple(asph_desg, val=0.76, tint=(0.96, 0.97, 1.02)), (patch > 0.56).astype(np.float32)[..., None] * 0.45)
    save_mat("asfalto", "asf_desgastado", "Asfalto Desgastado", 1024, asph_desg, asph_h, 1.15, 2,
             orm=pack_orm(height_to_ao(asph_h, 6, 0.40), clamp01(lerp(0.88, 0.72, patch)), np.zeros_like(asph_h)),
             uso_sp="Ruas do Brás, 25 de Março e ladeiras")
    # Molhado: poças amplas estilizadas com baixa rugosidade
    puddle = np.clip((fbm_periodic(1024, 1024, [(3, 3, 0.65), (6, 6, 0.35)], 123) - 0.48) / 0.16, 0.0, 1.0)
    asph_mol = adjust_hsv_simple(asph, sat=1.15, val=0.68, tint=(0.90, 0.96, 1.08))
    asph_mol = lerp(asph_mol, asph_mol * 0.78 + hex_rgb("#1c2b3d") * 0.18, puddle[..., None])
    save_mat("asfalto", "asf_molhado", "Asfalto Molhado", 1024, asph_mol, lerp(asph_h, 0.5, puddle * 0.85), 0.75, 2,
             orm=pack_orm(np.full_like(puddle, 0.96), clamp01(lerp(0.56, 0.11, puddle)), np.zeros_like(puddle)),
             uso_sp="Clima chuvoso (street_wet)", clearcoat=0.25)

    # 2. CONCRETO, CIMENTO E REBOCO (4 variações)
    print("\n--- 2. Concreto, Cimento e Reboco ---")
    conc = load_seed("concreto", 1024, heal=True, margin=0.14)
    conc_h = periodic_blur(luma(conc), 2)
    save_mat("concreto_reboco", "con_viaduto", "Concreto Arquitetônico Viaduto", 1024,
             adjust_hsv_simple(conc, sat=0.92, val=0.96, tint=(0.99, 1.0, 1.02)), conc_h, 0.95, 2,
             uso_sp="Viaduto do Chá, pilares e túneis")
    reb = load_seed("reboco", 512, heal=True, margin=0.16)
    reb_h = periodic_blur(luma(reb), 2)
    cim = adjust_hsv_simple(reb, sat=0.20, val=0.72, tint=(0.94, 0.97, 1.03))
    save_mat("concreto_reboco", "con_cimento_queimado", "Cimento Queimado Urbano", 512, cim, reb_h * 0.4, 0.6, 2,
             scalar_rough=0.68, uso_sp="Muros, pisos de galpão e praças modernas")
    save_mat("concreto_reboco", "reb_creme_neoclassico", "Reboco Creme Neoclássico", 512,
             adjust_hsv_simple(reb, sat=0.96, val=1.02, tint=(1.03, 0.99, 0.94)), reb_h * 0.4, 0.55, 2,
             scalar_rough=0.86, uso_sp="Theatro Municipal, Pátio do Colégio")
    save_mat("concreto_reboco", "reb_ocre_salmao_sp", "Reboco Salmão-Ocre Paulista", 512,
             adjust_hsv_simple(reb, sat=1.35, val=0.96, tint=(1.06, 0.80, 0.66)), reb_h * 0.4, 0.55, 2,
             scalar_rough=0.85, uso_sp="Edifício Martinelli e sobrados históricos")

    # 3. TIJOLOS E BLOCOS (4 variações, 512px)
    print("\n--- 3. Tijolos e Blocos ---")
    tij = load_seed("tijolo", 512, heal=True, margin=0.10)
    tij_h = periodic_blur(luma(tij), 1)
    save_mat("tijolos_blocos", "tij_terracota_historico", "Tijolo Terracota Histórico", 512,
             adjust_hsv_simple(tij, sat=1.08, val=1.02), tij_h, 1.35, 1,
             orm=pack_orm(height_to_ao(tij_h, 5, 0.50), clamp01(0.84 + (0.5 - tij_h) * 0.14), np.zeros_like(tij_h)),
             uso_sp="Mercado Municipal, Pinacoteca e Bixiga")
    save_mat("tijolos_blocos", "tij_pintado_branco", "Tijolo Pintado Branco-Creme", 512,
             adjust_hsv_simple(tij, sat=0.22, val=1.22, tint=(1.02, 1.0, 0.95)), tij_h, 1.15, 1,
             scalar_rough=0.82, uso_sp="Muros e fachadas comerciais reformadas")
    blk, blk_h, blk_r = gen_concrete_blocks(512)
    save_mat("tijolos_blocos", "blo_concreto_aparente", "Bloco de Concreto Aparente", 512, blk, blk_h, 1.30, 1,
             orm=pack_orm(height_to_ao(blk_h, 5, 0.50), blk_r, np.zeros_like(blk_h)),
             origem="IA+Procedural", uso_sp="Muros, estacionamentos e galpões")
    tij_desg = adjust_hsv_simple(tij, sat=0.88, val=0.90, tint=(0.98, 0.92, 0.86))
    save_mat("tijolos_blocos", "tij_desgastado_bixiga", "Tijolo Desgastado Bixiga", 512, tij_desg, tij_h, 1.35, 1,
             orm=pack_orm(height_to_ao(tij_h, 5, 0.56), clamp01(0.88 + (0.5 - tij_h) * 0.10), np.zeros_like(tij_h)),
             uso_sp="Casarões antigos e muros de viaduto")

    # 4. CALÇADAS E PEDRAS PORTUGUESAS (4 variações)
    print("\n--- 4. Calçadas e Pedras Portuguesas ---")
    pp_onda, pp_onda_h, pp_onda_r = gen_paulista_wave(1024)
    save_mat("calcadas_pedras", "cal_pedra_portuguesa_ondas", "Pedra Portuguesa Ondas (Paulista)", 1024, pp_onda, pp_onda_h, 1.25, 1,
             orm=pack_orm(height_to_ao(pp_onda_h, 5, 0.48), pp_onda_r, np.zeros_like(pp_onda_h)),
             origem="IA+Procedural", uso_sp="Calçadas da Avenida Paulista")
    pp_arco = load_seed("pedra_portuguesa_arcos", 1024, heal=True, margin=0.14)
    pp_arco_h = periodic_blur(luma(pp_arco), 1)
    save_mat("calcadas_pedras", "cal_pedra_portuguesa_arcos", "Pedra Portuguesa Arcos (Centro)", 1024, pp_arco, pp_arco_h, 1.20, 1,
             orm=pack_orm(height_to_ao(pp_arco_h, 5, 0.45), clamp01(0.80 + (0.5 - pp_arco_h) * 0.16), np.zeros_like(pp_arco_h)),
             uso_sp="Praça da Sé, Anhangabaú e Centro Histórico")
    pl_conc, pl_conc_h, pl_conc_r = gen_concrete_slabs(512)
    save_mat("calcadas_pedras", "cal_placas_concreto_sp", "Placas de Concreto SP", 512, pl_conc, pl_conc_h, 1.10, 1,
             orm=pack_orm(height_to_ao(pl_conc_h, 4, 0.42), pl_conc_r, np.zeros_like(pl_conc_h)),
             origem="IA+Procedural", uso_sp="Calçadas padrão São Paulo")
    tat, tat_h, tat_r = gen_tactile_yellow(512)
    save_mat("calcadas_pedras", "cal_piso_tatil_alerta", "Piso Tátil Alerta Amarelo", 512, tat, tat_h, 1.20, 1,
             orm=pack_orm(height_to_ao(tat_h, 4, 0.40), tat_r, np.zeros_like(tat_h)),
             origem="IA+Procedural", uso_sp="Bordas de calçada e faixas de pedestre")

    # 5. FACHADAS COMERCIAIS E RESIDENCIAIS (4 variações, 1024px)
    print("\n--- 5. Fachadas ---")
    f1, f1_h, f1_orm = gen_facade_curtain_wall(1024)
    save_mat("fachadas", "fac_paulista_vidro", "Fachada Vidro/Alumínio Paulista", 1024, f1, f1_h, 1.0, 1, orm=f1_orm,
             origem="IA+Procedural", uso_sp="Arranha-céus da Avenida Paulista")
    f2, f2_h, f2_orm = gen_facade_pastilha_deco(1024)
    save_mat("fachadas", "fac_centro_art_deco", "Fachada Pastilha Art Déco", 1024, f2, f2_h, 1.05, 1, orm=f2_orm,
             origem="IA+Procedural", uso_sp="República, Centro Histórico e Copan")
    f3, f3_h, f3_orm = gen_facade_sobrado_bixiga(1024)
    save_mat("fachadas", "fac_sobrado_bixiga", "Fachada Sobrado Colorido Bixiga", 1024, f3, f3_h, 1.1, 1, orm=f3_orm,
             origem="IA+Procedural", uso_sp="Bixiga, Liberdade e vilas")
    f4, f4_h, f4_orm = gen_facade_comercio_porta(1024)
    save_mat("fachadas", "fac_comercio_porta_aco", "Térreo Comercial Porta de Aço", 1024, f4, f4_h, 1.15, 1, orm=f4_orm,
             origem="IA+Procedural", uso_sp="Lojas, 25 de Março e galerias")

    # 6. VIDROS E JANELAS (4 variações, 512px)
    print("\n--- 6. Vidros e Janelas ---")
    v1, _, _ = gen_window_stylized(512, "corporativo")
    save_mat("vidros_janelas", "vid_corporativo_ciano", "Vidro Corporativo Azul-Ciano", 512, v1, None,
             scalar_rough=0.10, scalar_metal=0.25, clearcoat=0.35, origem="Procedural HC2", uso_sp="Peles de vidro e MASP")
    v2, v2_h, v2_orm = gen_window_stylized(512, "residencial")
    save_mat("vidros_janelas", "vid_janela_residencial", "Janela Residencial com Cortina", 512, v2, v2_h, 0.9, 1, orm=v2_orm,
             origem="Procedural HC2", uso_sp="Prédios residenciais e sobrados")
    v3, _, _ = gen_window_stylized(512, "vitrine")
    save_mat("vidros_janelas", "vid_vitrine_comercial", "Vitrine Comercial Estilizada", 512, v3, None,
             scalar_rough=0.12, scalar_metal=0.20, clearcoat=0.30, origem="Procedural HC2", uso_sp="Lojas térreas e Shopping Light")
    v4, v4_h, v4_orm = gen_window_stylized(512, "cobogo_vidro")
    save_mat("vidros_janelas", "vid_cobogo_vidro", "Cobogó com Vidro Canelado", 512, v4, v4_h, 1.1, 1, orm=v4_orm,
             origem="Procedural HC2", uso_sp="Varandas e fachadas modernistas")

    # 7. MADEIRA (4 variações, 512px)
    print("\n--- 7. Madeira ---")
    mad = load_seed("madeira", 512, heal=True, margin=0.14)
    mad_h = periodic_blur(luma(mad), 1)
    save_mat("madeira", "mad_tabuas_mel", "Madeira Tábuas Mel-Canela", 512, mad, mad_h, 1.0, 1,
             scalar_rough=0.72, uso_sp="Bancos, quiosques e decks de praça")
    save_mat("madeira", "mad_escura_verniz", "Madeira Escura Envernizada", 512,
             adjust_hsv_simple(mad, sat=0.95, val=0.58, tint=(0.98, 0.88, 0.80)), mad_h, 0.9, 1,
             scalar_rough=0.44, clearcoat=0.18, uso_sp="Portas antigas, janelas e marcos")
    save_mat("madeira", "mad_caixote_feira", "Madeira Caixote de Feira", 512,
             adjust_hsv_simple(mad, sat=0.80, val=1.18, tint=(1.08, 1.04, 0.88)), mad_h, 0.95, 1,
             scalar_rough=0.84, uso_sp="Caixotes, barracas de feira e carrinhos")
    # Tronco / casca estilizada derivada da madeira em vertical
    bark = np.rot90(adjust_hsv_simple(mad, sat=0.65, val=0.62, tint=(0.92, 0.84, 0.78)))
    bark_h = periodic_blur(luma(bark), 1)
    save_mat("madeira", "mad_casca_tronco", "Casca de Tronco Estilizada", 512, bark, bark_h, 1.25, 1,
             scalar_rough=0.90, uso_sp="Árvores urbanas e canteiros")

    # 8. METAIS PINTADOS E OXIDADOS (4 variações, 512px)
    print("\n--- 8. Metais ---")
    met = load_seed("metal_pintado", 512, heal=True, margin=0.14)
    met_h = periodic_blur(luma(met), 1)
    save_mat("metais", "met_aco_pintado_ardosia", "Aço Pintado Azul-Ardósia", 512, met, met_h * 0.5, 0.65, 2,
             orm=pack_orm(np.full_like(met_h, 0.95), np.full_like(met_h, 0.36), np.full_like(met_h, 0.68)),
             uso_sp="Postes, guarda-corpos e viadutos")
    save_mat("metais", "met_chapa_galvanizada", "Chapa Galvanizada / Alumínio", 512,
             adjust_hsv_simple(met, sat=0.22, val=1.34, tint=(0.98, 1.0, 1.04)), met_h * 0.4, 0.5, 2,
             scalar_rough=0.32, scalar_metal=0.82, uso_sp="Caixas elétricas, rufos e galpões")
    # Pátina verde-cobre (Catedral da Sé / Shopping Light) — painterly streaks + clean seams
    yy_p, xx_p = np.mgrid[0:512, 0:512].astype(np.float32) / 512.0
    pat_raw = fbm_periodic(512, 512, [(4, 8, 0.55), (8, 16, 0.30), (16, 32, 0.15)], 801)
    # Soft vertical rainwater patina wash feel (stylized HC2 painterly bands)
    pat_streak = fbm_periodic(512, 512, [(2, 14, 0.65), (4, 28, 0.35)], 803)
    pat_mask = np.clip((pat_raw * 0.55 + pat_streak * 0.45 - 0.30) / 0.34, 0.0, 1.0)
    seam_h = (np.minimum((yy_p * 4.0) % 1.0, 1.0 - ((yy_p * 4.0) % 1.0)) < 0.018).astype(np.float32)
    cobre_pat = lerp(hex_rgb("#785d3d"), hex_rgb("#3e9182"), pat_mask[..., None])
    cobre_pat = lerp(cobre_pat, hex_rgb("#58ad9c"), np.clip((pat_mask - 0.62) * 2.5, 0.0, 1.0)[..., None] * 0.55)
    cobre_pat = clamp01(cobre_pat * (0.88 + 0.24 * luma(met)[..., None]))
    cobre_pat = lerp(cobre_pat, hex_rgb("#2c4c48"), seam_h[..., None] * 0.55)
    save_mat("metais", "met_patina_verde_cobre", "Cobre com Pátina Verde (Sé)", 512, cobre_pat, clamp01(met_h * 0.5 - seam_h * 0.35), 0.70, 1,
             orm=pack_orm(np.full_like(met_h, 0.92), clamp01(lerp(0.36, 0.72, pat_mask)), clamp01(lerp(0.76, 0.24, pat_mask))),
             uso_sp="Cúpula da Sé, torres e bronze histórico")
    # Oxidado / ferrugem estilizada (panel seams + clean painterly rust wash)
    rust_raw = fbm_periodic(512, 512, [(3, 6, 0.55), (8, 12, 0.30), (16, 20, 0.15)], 812)
    seam_ox = np.clip(1.0 - np.minimum((yy_p * 4.0) % 1.0, 1.0 - ((yy_p * 4.0) % 1.0)) / 0.08, 0.0, 1.0)
    rust_m = np.clip((rust_raw * 0.75 + seam_ox * 0.45 - 0.46) / 0.28, 0.0, 1.0)
    ox = lerp(adjust_hsv_simple(met, val=0.88), hex_rgb("#a8552e"), rust_m[..., None])
    ox = lerp(ox, hex_rgb("#c2703d"), np.clip((rust_m - 0.6) * 2.2, 0.0, 1.0)[..., None] * 0.45)
    save_mat("metais", "met_oxidado_estilizado", "Metal Oxidado Estilizado", 512, ox, met_h * 0.65, 0.85, 2,
             orm=pack_orm(np.full_like(met_h, 0.90), clamp01(lerp(0.38, 0.84, rust_m)), clamp01(lerp(0.70, 0.14, rust_m))),
             uso_sp="Vigas antigas, caçambas e escadas")

    # 9. PINTURA AUTOMOTIVA (4 variações, 512px — "painted metal" HC2, sem normal desnecessário!)
    print("\n--- 9. Pintura Automotiva ---")
    car_brush = periodic_blur(luma(reb), 3) - 0.5
    for mid, nome, c_hex, sat_m, met_v, rgh_v, uso in [
        ("aut_taxi_marigold", "Pintura Táxi Amarelo Marigold", "#f2b71d", 1.0, 0.26, 0.24, "Táxis SP e hatch jogador"),
        ("aut_coupe_azul_metalico", "Pintura Azul-Ciano Metálico", "#1f7bb5", 1.0, 0.42, 0.22, "Sedã / cupê arcade"),
        ("aut_delivery_vermelho", "Pintura Vermelho Delivery", "#d63529", 1.0, 0.28, 0.25, "Vans de entrega e bombeiros"),
        ("aut_van_branco_perola", "Pintura Branco Pérola Van", "#edeae1", 1.0, 0.20, 0.28, "Vans comerciais e ônibus"),
    ]:
        base_c = hex_rgb(c_hex)
        # Subtle periodic brushed-metal sheen (seam-free!)
        grad = (0.98 + 0.03 * np.sin(np.linspace(0.0, 2.0 * math.pi, 512, endpoint=False, dtype=np.float32)))[:, None, None]
        alb = clamp01(base_c[None, None, :] * grad + car_brush[..., None] * 0.04)
        save_mat("pintura_automotiva", mid, nome, 512, alb, None, scalar_rough=rgh_v, scalar_metal=met_v,
                 clearcoat=0.45, origem="Procedural HC2", uso_sp=uso)

    # 10. PNEUS E BORRACHAS (3 variações, 512px)
    print("\n--- 10. Pneus e Borrachas ---")
    tr_alb, tr_h = gen_tire_tread(512, "tread")
    save_mat("pneus_borrachas", "pne_banda_fosca", "Borracha Pneu Banda Estilizada", 512, tr_alb, tr_h, 1.35, 1,
             scalar_rough=0.88, origem="Procedural HC2", uso_sp="Pneus da frota e motos")
    rub = lerp(hex_rgb("#262b36"), hex_rgb("#353c4a"), painterly_grain(512, 512, 520, 6)[..., None])
    save_mat("pneus_borrachas", "bor_parachoque_trim", "Borracha Para-choque e Frisos", 512, rub, None,
             scalar_rough=0.72, origem="Procedural HC2", uso_sp="Para-choques, guarnições e retrovisores")
    sb_alb, sb_h = gen_tire_tread(512, "speedbump")
    save_mat("pneus_borrachas", "bor_lombada_amarela", "Borracha Lombada Sinalizada", 512, sb_alb, sb_h, 0.9, 1,
             scalar_rough=0.78, origem="Procedural HC2", uso_sp="Lombadas e redutores de velocidade")

    # 11. TERRA, GRAMA E VEGETAÇÃO (4 variações, 512px)
    print("\n--- 11. Terra, Grama e Vegetação ---")
    grm = load_seed("grama", 512, heal=True, margin=0.14)
    grm_h = periodic_blur(luma(grm), 2)
    save_mat("terra_grama_vegetacao", "veg_grama_parque", "Grama Parque Vibrante", 512,
             adjust_hsv_simple(grm, sat=1.04, val=1.02), grm_h * 0.55, 0.65, 2,
             scalar_rough=0.90, uso_sp="Praças Sé, República e Anhangabaú")
    ter = load_seed("terra", 512, heal=True, margin=0.14)
    ter_h = periodic_blur(luma(ter), 2)
    save_mat("terra_grama_vegetacao", "veg_terra_roxa", "Terra Roxa Brasileira", 512, ter, ter_h, 0.95, 2,
             scalar_rough=0.94, uso_sp="Canteiros, parques e obras")
    fol_alb, fol_h = gen_foliage_canopy(512, with_flowers=False)
    save_mat("terra_grama_vegetacao", "veg_folhagem_copa", "Folhagem Copa Estilizada", 512, fol_alb, fol_h, 0.85, 2,
             scalar_rough=0.80, origem="Procedural HC2", uso_sp="Copas de árvores urbanas")
    flr_alb, flr_h = gen_foliage_canopy(512, with_flowers=True)
    save_mat("terra_grama_vegetacao", "veg_arbusto_flores", "Arbusto com Flores Urbanas", 512, flr_alb, flr_h, 0.85, 2,
             scalar_rough=0.78, origem="Procedural HC2", uso_sp="Jardineiras da Paulista e praças")

    # 12. PLÁSTICOS (3 variações, 512px — limpos, sem normal redundante)
    print("\n--- 12. Plásticos ---")
    pg = painterly_grain(512, 512, 601, 5)
    save_mat("plasticos", "pla_cone_laranja", "Plástico Cone/Barricada Laranja", 512,
             clamp01(lerp(hex_rgb("#e8601d"), hex_rgb("#f77d2e"), pg[..., None])), None,
             scalar_rough=0.40, origem="Procedural HC2", uso_sp="Cones e barreiras destrutíveis")
    save_mat("plasticos", "pla_lixeira_azul", "Plástico Lixeira Reciclagem Azul", 512,
             clamp01(lerp(hex_rgb("#1c58ad"), hex_rgb("#2e74cf"), pg[..., None])), None,
             scalar_rough=0.42, origem="Procedural HC2", uso_sp="Lixeiras e caçambas urbanas")
    save_mat("plasticos", "pla_abs_cinza", "Plástico ABS Urbano Cinza", 512,
             clamp01(lerp(hex_rgb("#656d7c"), hex_rgb("#7e8798"), pg[..., None])), None,
             scalar_rough=0.52, origem="Procedural HC2", uso_sp="Equipamentos, semáforos e mobiliário")

    # 13. TECIDOS E ROUPAS (4 variações, 512px) — periodic stripes using AI canvas grain!
    print("\n--- 13. Tecidos e Roupas ---")
    tol_raw = load_seed("tecido_toldo", 512, heal=True, margin=0.12)
    # Extract soft monochrome painted cloth weave from AI seed
    cloth_grain = periodic_blur(luma(tol_raw), 2)
    cloth_grain = 0.92 + 0.16 * (cloth_grain - cloth_grain.mean())
    yy_t, xx_t = np.mgrid[0:512, 0:512].astype(np.float32) / 512.0
    # Slight organic hand-painted wave wobble (periodic!)
    wob = 0.004 * np.sin(yy_t * 2.0 * math.pi * 3.0 + fbm_periodic(512, 512, [(4, 4, 1.0)], 631) * 2.0)
    ph_s = ((xx_t + wob) * 4.0) % 1.0
    stripe_m = np.clip((0.5 - np.abs(ph_s - 0.5)) * 40.0 - 9.5, 0.0, 1.0)
    # Fine woven canvas cross-threads
    weave_t = 0.96 + 0.04 * np.sin(yy_t * 2.0 * math.pi * 64.0) * np.sin(xx_t * 2.0 * math.pi * 64.0)
    tol_green = clamp01(lerp(hex_rgb("#efe6d2"), hex_rgb("#1f7e4e"), stripe_m[..., None]) * cloth_grain[..., None] * weave_t[..., None])
    tol_red = clamp01(lerp(hex_rgb("#efe6d2"), hex_rgb("#c83329"), stripe_m[..., None]) * cloth_grain[..., None] * weave_t[..., None])
    tol_h = periodic_blur(cloth_grain * weave_t, 1)
    save_mat("tecidos_roupas", "tec_toldo_verde_creme", "Toldo Listrado Verde e Creme", 512, tol_green, tol_h * 0.45, 0.5, 2,
             scalar_rough=0.84, uso_sp="Feira livre e lojas tradicionais")
    save_mat("tecidos_roupas", "tec_lona_vermelha_creme", "Toldo Listrado Vermelho e Creme", 512, tol_red, tol_h * 0.45, 0.5, 2,
             scalar_rough=0.84, uso_sp="Padarias, bares e barracas")
    weave = 0.94 + 0.06 * np.sin(np.mgrid[0:512, 0:512][0] * 1.4) * np.sin(np.mgrid[0:512, 0:512][1] * 1.4)
    jeans = clamp01(lerp(hex_rgb("#355680"), hex_rgb("#486e9e"), painterly_grain(512, 512, 650, 8)[..., None]) * weave[..., None])
    save_mat("tecidos_roupas", "tec_jeans_urbano", "Tecido Jeans / Algodão Urbano", 512, jeans, None,
             scalar_rough=0.90, origem="Procedural HC2", uso_sp="Roupas de NPCs e pedestres")
    lona_cam = clamp01(adjust_hsv_simple(reb, sat=0.95, val=0.82, tint=(0.94, 0.90, 0.78)) * weave[..., None])
    save_mat("tecidos_roupas", "tec_lona_caminhao", "Lona de Caminhão Bege", 512, lona_cam, reb_h * 0.5, 0.6, 2,
             scalar_rough=0.86, uso_sp="Caminhões VUC e barracas cobertas")

    # 14. ALIMENTOS E EMBALAGENS (4 variações, 512px)
    print("\n--- 14. Alimentos e Embalagens ---")
    kr_alb, kr_h = gen_cardboard_and_packaging(512, "kraft")
    save_mat("alimentos_embalagens", "emb_papelao_kraft", "Papelão Kraft Ondulado", 512, kr_alb, kr_h, 0.75, 1,
             scalar_rough=0.86, origem="Procedural HC2", uso_sp="Caixas e pilhas de entrega")
    dl_alb, dl_h = gen_cardboard_and_packaging(512, "delivery")
    save_mat("alimentos_embalagens", "emb_caixa_delivery", "Embalagem Delivery TRAMPO", 512, dl_alb, dl_h, 0.65, 1,
             scalar_rough=0.72, origem="Procedural HC2", uso_sp="Volumes de delivery e bag de moto")
    fr_alb, fr_h = gen_cardboard_and_packaging(512, "fruit")
    save_mat("alimentos_embalagens", "ali_casca_frutas_feira", "Casca Frutas Cítricas (Feira)", 512, fr_alb, fr_h, 0.6, 2,
             scalar_rough=0.42, origem="Procedural HC2", uso_sp="Frutas nas bancas de feira")
    wk_alb, wk_h = gen_cardboard_and_packaging(512, "wicker")
    save_mat("alimentos_embalagens", "emb_vime_cesta", "Vime / Cesta de Feira", 512, wk_alb, wk_h, 1.35, 1,
             scalar_rough=0.88, origem="Procedural HC2", uso_sp="Cestas e balaios de alimentos")

    # 15. SINALIZAÇÃO E MOBILIÁRIO URBANO (4 variações, 512px)
    print("\n--- 15. Sinalização e Mobiliário Urbano ---")
    sg1, _, _ = gen_signage_and_urban(512, "placa_sp")
    save_mat("sinalizacao_mobiliario", "sin_placa_rua_sp", "Placa de Rua SP (Azul)", 512, sg1, None,
             scalar_rough=0.38, scalar_metal=0.25, seamless=False, origem="Procedural HC2", uso_sp="Identificação de vias")
    sg2, sg2_h, _ = gen_signage_and_urban(512, "ciclofaixa")
    save_mat("sinalizacao_mobiliario", "sin_ciclofaixa_vermelha", "Ciclofaixa Vermelha SP", 512, sg2, sg2_h, 0.6, 2,
             scalar_rough=0.78, origem="IA+Procedural", uso_sp="Ciclofaixa central da Paulista")
    sg3, sg3_h, _ = gen_signage_and_urban(512, "meio_fio")
    save_mat("sinalizacao_mobiliario", "sin_meio_fio_amarelo", "Meio-Fio Pintado Amarelo/Branco", 512, sg3, sg3_h, 1.1, 1,
             scalar_rough=0.82, origem="IA+Procedural", uso_sp="Guias e esquinas de SP")
    sg4, sg4_h, sg4_orm = gen_signage_and_urban(512, "grade_bueiro_ferro")
    save_mat("sinalizacao_mobiliario", "mob_grade_bueiro_ferro", "Grade de Bueiro Ferro Fundido", 512, sg4, sg4_h, 1.35, 1, orm=sg4_orm,
             origem="IA+Procedural", uso_sp="Drenagem e bocas de lobo")

    return records


# ---------------------------------------------------------------------------
# Atlases & Trim Sheets (Mobile Draw-Call & VRAM Optimization)
# ---------------------------------------------------------------------------
def build_atlases_and_trims(records: list[dict[str, Any]]) -> dict[str, str]:
    print("\n--- Atlases e Trim Sheets ---")
    rec_map = {r["id"]: r for r in records}

    def load_alb_nor(mid: str, w: int, h: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        r = rec_map[mid]
        p_alb = REPO / r["albedo"].replace("res://", "")
        alb = resize_img(read_image(p_alb), w, h)
        p_nor = p_alb.with_name(f"{mid}_normal.png")
        nor = resize_img(read_image(p_nor), w, h) if p_nor.exists() else np.broadcast_to(np.array([0.5, 0.5, 1.0], np.float32), (h, w, 3)).copy()
        p_orm = p_alb.with_name(f"{mid}_orm.png")
        if p_orm.exists():
            orm = resize_img(read_image(p_orm), w, h)
        else:
            orm = np.broadcast_to(np.array([1.0, r["roughness_padrao"], r["metallic_padrao"]], np.float32), (h, w, 3)).copy()
        return alb, nor, orm

    # 1. Urban Props Texture Atlas (2048x1024, 8x4 = 32 cells of 256x256)
    prop_ids = [
        "mad_tabuas_mel", "mad_escura_verniz", "mad_caixote_feira", "mad_casca_tronco",
        "met_aco_pintado_ardosia", "met_chapa_galvanizada", "met_patina_verde_cobre", "met_oxidado_estilizado",
        "pla_cone_laranja", "pla_lixeira_azul", "pla_abs_cinza", "bor_parachoque_trim",
        "pne_banda_fosca", "bor_lombada_amarela", "emb_papelao_kraft", "emb_caixa_delivery",
        "ali_casca_frutas_feira", "emb_vime_cesta", "tec_toldo_verde_creme", "tec_lona_vermelha_creme",
        "tec_jeans_urbano", "tec_lona_caminhao", "sin_placa_rua_sp", "sin_ciclofaixa_vermelha",
        "sin_meio_fio_amarelo", "mob_grade_bueiro_ferro", "aut_taxi_marigold", "aut_coupe_azul_metalico",
        "aut_delivery_vermelho", "aut_van_branco_perola", "veg_folhagem_copa", "veg_arbusto_flores",
    ]
    cw, ch = 256, 256
    atl_alb = np.zeros((ch * 4, cw * 8, 3), np.float32)
    atl_nor = np.zeros((ch * 4, cw * 8, 3), np.float32)
    atl_orm = np.zeros((ch * 4, cw * 8, 3), np.float32)
    for idx, mid in enumerate(prop_ids):
        rr, cc = divmod(idx, 8)
        a, n, o = load_alb_nor(mid, cw, ch)
        atl_alb[rr * ch:(rr + 1) * ch, cc * cw:(cc + 1) * cw] = a
        atl_nor[rr * ch:(rr + 1) * ch, cc * cw:(cc + 1) * cw] = n
        atl_orm[rr * ch:(rr + 1) * ch, cc * cw:(cc + 1) * cw] = o
    write_png(OUT_ATLAS / "trampo_atlas_props_urban_albedo.png", atl_alb)
    write_png(OUT_ATLAS / "trampo_atlas_props_urban_normal.png", atl_nor)
    write_png(OUT_ATLAS / "trampo_atlas_props_urban_orm.png", atl_orm)
    print("  [atlas] trampo_atlas_props_urban (2048x1024, 32 cells)")

    # 2. Architecture Trim Sheet (2048x1024, 8 horizontal modular bands of 2048x128)
    trim_specs = [
        ("con_viaduto", "Concreto Viaduto / Cornija"),
        ("reb_creme_neoclassico", "Reboco Neoclássico / Moldura"),
        ("reb_ocre_salmao_sp", "Reboco Salmão-Ocre"),
        ("tij_terracota_historico", "Tijolo Histórico"),
        ("met_aco_pintado_ardosia", "Viga / Guarda-Corpo Aço"),
        ("met_patina_verde_cobre", "Rufo / Cúpula Cobre"),
        ("sin_meio_fio_amarelo", "Guia / Meio-Fio"),
        ("mad_tabuas_mel", "Marquise / Banco Madeira"),
    ]
    tr_alb = np.zeros((1024, 2048, 3), np.float32)
    tr_nor = np.zeros((1024, 2048, 3), np.float32)
    tr_orm = np.zeros((1024, 2048, 3), np.float32)
    band_h = 128
    for i, (mid, _) in enumerate(trim_specs):
        tile_a, tile_n, tile_o = load_alb_nor(mid, 512, band_h)
        # Repeat horizontally 4x for crisp seamless 2048px trim strip
        row_a = np.tile(tile_a, (1, 4, 1))
        row_n = np.tile(tile_n, (1, 4, 1))
        row_o = np.tile(tile_o, (1, 4, 1))
        # Subtle bevel framing at top/bottom edge of each trim strip
        bevel = np.ones((band_h, 1, 1), np.float32)
        bevel[:4] = 0.80
        bevel[-4:] = 0.78
        bevel[4:8] = 1.07
        tr_alb[i * band_h:(i + 1) * band_h] = clamp01(row_a * bevel)
        tr_nor[i * band_h:(i + 1) * band_h] = row_n
        tr_orm[i * band_h:(i + 1) * band_h] = row_o
    write_png(OUT_ATLAS / "trampo_trim_architecture_albedo.png", tr_alb)
    write_png(OUT_ATLAS / "trampo_trim_architecture_normal.png", tr_nor)
    write_png(OUT_ATLAS / "trampo_trim_architecture_orm.png", tr_orm)
    print("  [trim ] trampo_trim_architecture (2048x1024, 8 modular strips)")

    # 3. Ground & Distant LOD Atlas (1024x1024, 4x4 cells of 256x256)
    gnd_ids = [
        "asf_novo", "asf_antigo", "asf_desgastado", "asf_molhado",
        "cal_pedra_portuguesa_ondas", "cal_pedra_portuguesa_arcos", "cal_placas_concreto_sp", "cal_piso_tatil_alerta",
        "veg_grama_parque", "veg_terra_roxa", "con_viaduto", "con_cimento_queimado",
        "sin_ciclofaixa_vermelha", "sin_meio_fio_amarelo", "fac_paulista_vidro", "fac_centro_art_deco",
    ]
    gnd_alb = np.zeros((1024, 1024, 3), np.float32)
    for idx, mid in enumerate(gnd_ids):
        rr, cc = divmod(idx, 4)
        a, _, _ = load_alb_nor(mid, 256, 256)
        gnd_alb[rr * 256:(rr + 1) * 256, cc * 256:(cc + 1) * 256] = a
    write_png(OUT_ATLAS / "trampo_atlas_ground_sp_albedo.png", gnd_alb)
    print("  [atlas] trampo_atlas_ground_sp (1024x1024, 16 cells)")

    return {
        "props_urban": "res://world/materials/trampo_library/atlases/trampo_atlas_props_urban_albedo.png",
        "trim_architecture": "res://world/materials/trampo_library/atlases/trampo_trim_architecture_albedo.png",
        "ground_sp": "res://world/materials/trampo_library/atlases/trampo_atlas_ground_sp_albedo.png",
    }


# ---------------------------------------------------------------------------
# Crisp 5x7 Bitmap Font (zero external dependency!) for QA & Comparison Panels
# ---------------------------------------------------------------------------
FONT_5X7 = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    "G": ["01111", "10000", "10000", "10111", "10001", "10001", "01111"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
    "J": ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
    "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
    "W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
    "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
    "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    "Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
    "0": ["01110", "10011", "10101", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
    "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "10000", "11110", "00001", "00001", "11110"],
    "6": ["01110", "10000", "10000", "11110", "10001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "9": ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
    " ": ["00000"] * 7,
    "-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    "_": ["00000", "00000", "00000", "00000", "00000", "00000", "11111"],
    ".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
    ":": ["00000", "01100", "01100", "00000", "01100", "01100", "00000"],
    "/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
    "(": ["00010", "00100", "01000", "01000", "01000", "00100", "00010"],
    ")": ["01000", "00100", "00010", "00010", "00010", "00100", "01000"],
    "+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
    ">": ["10000", "01000", "00100", "00010", "00100", "01000", "10000"],
}


def draw_text(canvas: np.ndarray, text: str, x: int, y: int, color: tuple[float, float, float] = (0.96, 0.96, 0.96), scale: int = 2) -> None:
    h, w = canvas.shape[:2]
    col = np.array(color, dtype=np.float32)
    cx = x
    for ch in text.upper():
        glyph = FONT_5X7.get(ch, FONT_5X7[" "])
        for ry, row in enumerate(glyph):
            for rx, bit in enumerate(row):
                if bit == "1":
                    y0 = max(0, y + ry * scale)
                    y1 = min(h, y + (ry + 1) * scale)
                    x0 = max(0, cx + rx * scale)
                    x1 = min(w, cx + (rx + 1) * scale)
                    if y1 > y0 and x1 > x0:
                        canvas[y0:y1, x0:x1] = col
        cx += 6 * scale


# ---------------------------------------------------------------------------
# QA Contact Sheets & Before/After Comparative Panel
# ---------------------------------------------------------------------------
def build_qa_sheets(records: list[dict[str, Any]]) -> None:
    print("\n--- Pranchas de QA e Painel Comparativo ---")
    PRANCHAS_DIR.mkdir(parents=True, exist_ok=True)
    rec_map = {r["id"]: r for r in records}

    # 1. Full 58-material overview contact sheet (10 cols x 6 rows)
    cols, rows = 10, 6
    cell, pad, label_h = 180, 12, 26
    hdr_h = 74
    W = pad + cols * (cell + pad)
    H = hdr_h + pad + rows * (cell + label_h + pad)
    sheet = np.broadcast_to(hex_rgb("#1a1f2b"), (H, W, 3)).copy()
    draw_text(sheet, "TRAMPO TEXTURE LIBRARY - 58 MATERIAIS ORIGINAIS (15 CATEGORIAS)", 20, 18, (0.98, 0.80, 0.24), 2)
    draw_text(sheet, "ESTILO ILUSTRADO INSPIRADO EM HORIZON CHASE 2  /  IA + BLENDER  /  MOBILE 512-1024-2048", 20, 44, (0.76, 0.82, 0.90), 2)
    for i, r in enumerate(records):
        rr, cc = divmod(i, cols)
        x = pad + cc * (cell + pad)
        y = hdr_h + pad + rr * (cell + label_h + pad)
        p_alb = REPO / r["albedo"].replace("res://", "")
        img = resize_img(read_image(p_alb), cell, cell)
        sheet[y:y + cell, x:x + cell] = img
        # Thin resolution badge corner (amber for 1024, teal for 512)
        badge_c = hex_rgb("#f2b71d") if r["resolucao"] == 1024 else hex_rgb("#1eb9a2")
        sheet[y:y + 5, x:x + cell] = badge_c
        short = r["id"][:14]
        draw_text(sheet, short, x + 2, y + cell + 8, (0.90, 0.92, 0.96), 1)
    write_png(PRANCHAS_DIR / "01_biblioteca_completa_58.png", sheet)

    # 2. Comparative Panel: BEFORE (old photographic CC0) vs AFTER (new TRAMPO HC2)
    pairs = [
        ("asfalto/asfalto_real_2_urbano_albedo.png", "asf_novo", "ASFALTO NOVO"),
        ("asfalto/asf_avenida_limpo_albedo.png", "asf_desgastado", "ASFALTO DESGASTADO"),
        ("calcadas/cal_pedra_portuguesa_arcos_albedo.png", "cal_pedra_portuguesa_arcos", "PEDRA PORTUGUESA"),
        ("concreto/con_estrutural_viaduto_albedo.png", "con_viaduto", "CONCRETO VIADUTO"),
        ("tijolos/tij_aparente_terracota_albedo.png", "tij_terracota_historico", "TIJOLO HISTORICO"),
        ("grama/gra_parque_densa_albedo.png", "veg_grama_parque", "GRAMA PARQUE"),
        ("terra/ter_roxa_brasileira_albedo.png", "veg_terra_roxa", "TERRA ROXA"),
        ("metais/met_aco_escuro_albedo.png", "met_aco_pintado_ardosia", "ACO PINTADO"),
    ]
    # Keep only pairs whose old file exists
    valid_pairs = []
    for old_rel, new_id, title in pairs:
        op = OLD_TEX_DIR / old_rel
        if op.exists():
            valid_pairs.append((op, new_id, title))
        else:
            # Find any file in same folder
            folder = op.parent
            cands = sorted(folder.glob("*_albedo.png"))
            if cands:
                valid_pairs.append((cands[0], new_id, title))

    sz = 230
    gap = 18
    p_cols = 4
    p_rows = math.ceil(len(valid_pairs) / p_cols)
    PW = gap + p_cols * (sz * 2 + 8 + gap)
    PH = 86 + gap + p_rows * (sz + 36 + gap)
    comp = np.broadcast_to(hex_rgb("#161a24"), (PH, PW, 3)).copy()
    draw_text(comp, "PAINEL COMPARATIVO: ANTES (CC0 FOTOGRAFICO) VS. DEPOIS (TRAMPO HC2)", 22, 18, (0.98, 0.80, 0.24), 2)
    draw_text(comp, "ESQUERDA = TEXTURA ATUAL   |   DIREITA = NOVA TEXTURA EXCLUSIVA TRAMPO", 22, 46, (0.78, 0.84, 0.92), 2)
    for i, (old_p, new_id, title) in enumerate(valid_pairs):
        rr, cc = divmod(i, p_cols)
        x = gap + cc * (sz * 2 + 8 + gap)
        y = 86 + gap + rr * (sz + 36 + gap)
        old_im = resize_img(read_image(old_p), sz, sz)
        new_p = REPO / rec_map[new_id]["albedo"].replace("res://", "")
        new_im = resize_img(read_image(new_p), sz, sz)
        comp[y:y + sz, x:x + sz] = old_im
        comp[y:y + sz, x + sz + 8:x + sz * 2 + 8] = new_im
        comp[y:y + 4, x:x + sz] = hex_rgb("#9e4a4a")
        comp[y:y + 4, x + sz + 8:x + sz * 2 + 8] = hex_rgb("#1eb9a2")
        draw_text(comp, f"{title}  (ANTES > DEPOIS)", x + 4, y + sz + 10, (0.94, 0.95, 0.98), 1)
    write_png(PRANCHAS_DIR / "02_comparativo_antes_depois.png", comp)

    # 3. 3x3 Seamless Check + Normal/ORM Breakdown (6 key surfaces)
    check_ids = ["asf_novo", "cal_pedra_portuguesa_ondas", "cal_pedra_portuguesa_arcos", "con_viaduto", "tij_terracota_historico", "veg_grama_parque"]
    s_cell = 240
    SW = 20 + 3 * (s_cell + 14) + 14
    SH = 78 + len(check_ids) * (s_cell + 34) + 16
    s_sheet = np.broadcast_to(hex_rgb("#161a24"), (SH, SW, 3)).copy()
    draw_text(s_sheet, "CHECK SEAMLESS 3X3 + MAPAS PBR (HC2)", 20, 18, (0.98, 0.80, 0.24), 2)
    draw_text(s_sheet, "3X3 TILING        |  NORMAL (BAIXA FREQ)    |  ORM (AO/R/M)", 20, 46, (0.76, 0.82, 0.90), 2)
    for row_i, mid in enumerate(check_ids):
        r = rec_map[mid]
        y = 78 + row_i * (s_cell + 34)
        p_alb = REPO / r["albedo"].replace("res://", "")
        t = resize_img(read_image(p_alb), s_cell // 3, s_cell // 3)
        tiled = np.tile(t, (3, 3, 1))
        s_sheet[y:y + tiled.shape[0], 20:20 + tiled.shape[1]] = tiled
        p_nor = p_alb.with_name(f"{mid}_normal.png")
        nor = resize_img(read_image(p_nor), s_cell, s_cell) if p_nor.exists() else np.broadcast_to(np.array([0.5, 0.5, 1.0], np.float32), (s_cell, s_cell, 3))
        s_sheet[y:y + s_cell, 20 + s_cell + 14:20 + s_cell * 2 + 14] = nor
        p_orm = p_alb.with_name(f"{mid}_orm.png")
        if p_orm.exists():
            orm = resize_img(read_image(p_orm), s_cell, s_cell)
        else:
            orm = np.broadcast_to(np.array([1.0, r["roughness_padrao"], r["metallic_padrao"]], np.float32), (s_cell, s_cell, 3))
        s_sheet[y:y + s_cell, 20 + (s_cell + 14) * 2:20 + (s_cell + 14) * 2 + s_cell] = orm
        draw_text(s_sheet, f"{mid}   SEAM DELTA: {r['seam_delta']}", 20, y + s_cell + 10, (0.92, 0.94, 0.98), 2)
    write_png(PRANCHAS_DIR / "03_seamless_3x3_pbr.png", s_sheet)

    # 4. Atlases & Trim Sheet preview
    a_im = resize_img(read_image(OUT_ATLAS / "trampo_atlas_props_urban_albedo.png"), 1280, 640)
    t_im = resize_img(read_image(OUT_ATLAS / "trampo_trim_architecture_albedo.png"), 1280, 640)
    AW = 1320
    AH = 80 + 640 + 50 + 640 + 24
    ap = np.broadcast_to(hex_rgb("#161a24"), (AH, AW, 3)).copy()
    draw_text(ap, "ATLASES E TRIM SHEETS COMPARTILHADOS (OTIMIZACAO MOBILE)", 20, 18, (0.98, 0.80, 0.24), 2)
    draw_text(ap, "PROPS URBANOS ATLAS (2048X1024 - 32 CELULAS)", 20, 50, (0.85, 0.90, 0.96), 2)
    ap[76:76 + 640, 20:20 + 1280] = a_im
    draw_text(ap, "TRIM SHEET ARQUITETONICO (2048X1024 - 8 FAIXAS MODULARES)", 20, 738, (0.85, 0.90, 0.96), 2)
    ap[766:766 + 640, 20:20 + 1280] = t_im
    write_png(PRANCHAS_DIR / "04_atlases_e_trim_sheets.png", ap)


def write_gd_helper() -> None:
    gd = '''class_name TrampoTextureLibrary
extends RefCounted
## Central access helper for the original HC2-inspired TRAMPO Texture Library.
## Provides shared StandardMaterial3D resources, atlases, trim sheets and lightweight
## tinted variants without duplicating textures in mobile VRAM.

const CATALOG_PATH := "res://world/materials/trampo_library/catalog.json"

static var _loaded := false
static var _items: Dictionary[String, Dictionary] = {}
static var _by_category: Dictionary[String, Array] = {}
static var _cache: Dictionary[String, StandardMaterial3D] = {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var text := FileAccess.get_file_as_string(CATALOG_PATH)
	if text.is_empty():
		push_warning("TrampoTextureLibrary: catalog missing at %s" % CATALOG_PATH)
		return
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for entry: Dictionary in parsed.get("materials", []):
		var id: String = entry.get("id", "")
		var cat: String = entry.get("categoria", "")
		if id.is_empty():
			continue
		_items[id] = entry
		if not _by_category.has(cat):
			_by_category[cat] = []
		_by_category[cat].append(id)

static func ids() -> Array[String]:
	ensure_loaded()
	return _items.keys()

static func categories() -> Array[String]:
	ensure_loaded()
	return _by_category.keys()

static func ids_in(category: String) -> Array:
	ensure_loaded()
	return _by_category.get(category, []).duplicate()

static func meta(id: String) -> Dictionary:
	ensure_loaded()
	return _items.get(id, {})

static func get_material(id: String) -> StandardMaterial3D:
	ensure_loaded()
	if _cache.has(id):
		return _cache[id]
	var info := meta(id)
	if info.is_empty():
		return null
	var mat := load(info.tres) as StandardMaterial3D
	if mat:
		_cache[id] = mat
	return mat

static func make_variant(id: String, tint: Color, uv_scale := 1.0, roughness_override := -1.0) -> StandardMaterial3D:
	var base := get_material(id)
	if base == null:
		return null
	var v := base.duplicate(false) as StandardMaterial3D
	v.albedo_color = tint
	v.uv1_scale = Vector3(uv_scale, uv_scale, 1.0)
	if roughness_override >= 0.0:
		v.roughness = clampf(roughness_override, 0.05, 1.0)
	return v

static func clear_cache() -> void:
	_cache.clear()
'''
    (OUT_ROOT / "trampo_texture_library.gd").write_text(gd, encoding="utf-8")


def main() -> None:
    print("=== TRAMPO Texture Library Build ===")
    OUT_TEX.mkdir(parents=True, exist_ok=True)
    OUT_ATLAS.mkdir(parents=True, exist_ok=True)
    OUT_LIB.mkdir(parents=True, exist_ok=True)

    records = build_all_materials()
    atlases = build_atlases_and_trims(records)
    build_qa_sheets(records)
    write_gd_helper()

    # Estimate disk & ASTC/ETC2 mobile VRAM footprint
    total_png_bytes = sum(p.stat().st_size for p in OUT_ROOT.rglob("*.png"))
    total_pngs = sum(1 for _ in OUT_ROOT.rglob("*.png"))
    # Approximate ETC2/ASTC 6x6/8x8 (~0.5–0.8 byte/px + 1.33x mipmaps)
    est_pixels = 0
    for p in OUT_ROOT.rglob("*.png"):
        inp = oiio.ImageInput.open(str(p))
        if inp:
            s = inp.spec()
            est_pixels += s.width * s.height
            inp.close()
    est_vram_etc2_mb = round((est_pixels * 0.55 * 1.333) / (1024.0 * 1024.0), 1)
    est_vram_astc_mb = round((est_pixels * 0.44 * 1.333) / (1024.0 * 1024.0), 1)

    catalog = {
        "name": "TRAMPO Texture Library",
        "version": 1,
        "status": "pilot_pending_approval",
        "art_direction": "Horizon Chase 2 inspired — hand-painted illustrated, selective detail, low-freq normals, clean mobile R/O/M",
        "count": len(records),
        "categories": sorted({r["categoria"] for r in records}),
        "atlases": atlases,
        "stats": {
            "total_png_files": total_pngs,
            "total_png_mb": round(total_png_bytes / (1024.0 * 1024.0), 2),
            "est_vram_etc2_mips_mb": est_vram_etc2_mb,
            "est_vram_astc_mips_mb": est_vram_astc_mb,
        },
        "materials": records,
    }
    (OUT_ROOT / "catalog.json").write_text(json.dumps(catalog, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print("\n=== DONE ===")
    print(f"Materials: {len(records)} across {len(catalog['categories'])} categories")
    print(f"PNG files: {total_pngs} ({catalog['stats']['total_png_mb']} MB on disk)")
    print(f"Est. Mobile VRAM (mipmaps): ~{est_vram_astc_mb} MB (ASTC) / ~{est_vram_etc2_mb} MB (ETC2)")
    print(f"Catalog: {OUT_ROOT / 'catalog.json'}")
    print(f"QA Sheets: {PRANCHAS_DIR}")


if __name__ == "__main__":
    main()
