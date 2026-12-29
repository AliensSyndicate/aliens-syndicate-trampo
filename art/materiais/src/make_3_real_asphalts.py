#!/usr/bin/env python3
"""TRAMPO — Baixa e calibra 3 asfaltos reais de fotogrametria CC0 (Poly Haven) para o estilo
Crazy Taxi: World Tour (cinza-carvão neutro, agregado mineral nítido, sem tom azul artificial).

Opções:
  1. asfalto_real_1_fino   <- Poly Haven `asphalt_track` (tarmac limpo de alta velocidade)
  2. asfalto_real_2_urbano <- Poly Haven `asphalt_04`    (asfalto urbano cinza médio seco + micro-trincas)
  3. asfalto_real_3_grosso <- Poly Haven `asphalt_01`    (asfalto de agregado grosso tátil)
"""
from __future__ import annotations

import json
import ssl
import urllib.request
from pathlib import Path

import certifi
import numpy as np
import OpenImageIO as oiio

REPO = Path(__file__).resolve().parents[3]
OUT_DIR = REPO / "world" / "materials" / "textures" / "asfalto"
SHEET = REPO / "art" / "materiais" / "pranchas" / "asfaltos_3_reais.png"
CACHE = Path("/Users/charlessantos/.gemini/antigravity/brain/48488303-a397-4c98-9b68-bad2b16557f6/scratch/raw_downloads")
SSL_CTX = ssl.create_default_context(cafile=certifi.where())
UA = {"User-Agent": "TRAMPO-MaterialPipeline/1.0"}
RES = 512

PICKS = [
    ("asfalto_real_1_fino", "asphalt_track", 0.34, 1.32, (0.50, 0.80)),
    ("asfalto_real_2_urbano", "asphalt_04", 0.37, 1.38, (0.56, 0.86)),
    ("asfalto_real_3_grosso", "asphalt_01", 0.36, 1.42, (0.58, 0.88)),
]


def http_get(url: str) -> bytes:
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, context=SSL_CTX, timeout=60) as r:
        return r.read()


def load_rgb(path: Path) -> np.ndarray:
    buf = oiio.ImageBuf(str(path))
    arr = np.asarray(buf.get_pixels(oiio.FLOAT), dtype=np.float32)
    if arr.ndim == 2:
        arr = np.repeat(arr[..., None], 3, axis=2)
    return arr[..., :3].copy()


def resize_np(arr: np.ndarray, size: int) -> np.ndarray:
    h, w, c = arr.shape
    bi = oiio.ImageBuf(oiio.ImageSpec(w, h, c, oiio.FLOAT))
    bi.set_pixels(oiio.ROI(0, w, 0, h, 0, 1, 0, c), arr.astype(np.float32))
    bo = oiio.ImageBufAlgo.resize(bi, roi=oiio.ROI(0, size, 0, size, 0, 1, 0, c))
    return np.asarray(bo.get_pixels(oiio.FLOAT), dtype=np.float32).copy()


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


def s2l(x: np.ndarray) -> np.ndarray:
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)


def l2s(x: np.ndarray) -> np.ndarray:
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * (x ** (1.0 / 2.4)) - 0.055)


def fetch_ph_1k(aid: str) -> dict[str, Path]:
    d = CACHE / f"ph_{aid}"
    d.mkdir(parents=True, exist_ok=True)
    info = json.loads(http_get(f"https://api.polyhaven.com/files/{aid}").decode("utf-8"))
    out = {}
    for mk, dk in (("Diffuse", "albedo"), ("nor_gl", "normal"), ("arm", "arm")):
        dest = d / f"{dk}.{'png' if dk == 'normal' else 'jpg'}"
        if not dest.exists():
            r1k = info[mk]["1k"]
            fmt = r1k.get("png") if dk == "normal" and "png" in r1k else (r1k.get("jpg") or r1k.get("png"))
            dest.write_bytes(http_get(fmt["url"]))
        out[dk] = dest
    return out


def normalize_normal(nor: np.ndarray, strength: float = 1.0) -> np.ndarray:
    v = nor * 2.0 - 1.0
    v[..., 0] *= strength
    v[..., 1] *= strength
    v[..., 2] = np.maximum(v[..., 2], 0.15)
    n = np.linalg.norm(v, axis=2, keepdims=True)
    return np.clip((v / np.maximum(n, 1e-6)) * 0.5 + 0.5, 0.0, 1.0)


def main():
    rows = []
    for out_id, ph_id, target_luma, contrast, (rlo, rhi) in PICKS:
        files = fetch_ph_1k(ph_id)
        alb_raw = resize_np(load_rgb(files["albedo"]), RES)
        nor_raw = resize_np(load_rgb(files["normal"]), RES)
        arm_raw = resize_np(load_rgb(files["arm"]), RES)

        # Keep real photogrammetry aggregate CRISP, neutralize excess brown/blue cast,
        # and calibrate to true sunlit Crazy Taxi World Tour medium-charcoal grey!
        luma_s = 0.2126 * alb_raw[..., 0] + 0.7152 * alb_raw[..., 1] + 0.0722 * alb_raw[..., 2]
        mean_l = float(np.mean(luma_s))
        # High-frequency contrast around mean (makes stone flecks crisp without dirty mud)
        neu = luma_s[..., None] * 0.78 + alb_raw * 0.22
        alb_s = target_luma + (neu - mean_l) * contrast
        alb_s = np.clip(alb_s, 0.08, 0.76)

        nor = normalize_normal(nor_raw, strength=1.15)
        ao = np.clip(0.50 + 0.50 * arm_raw[..., 0], 0.42, 1.0)
        p5, p95 = float(np.percentile(arm_raw[..., 1], 5)), float(np.percentile(arm_raw[..., 1], 95))
        rn = np.clip((arm_raw[..., 1] - p5) / max(p95 - p5, 0.04), 0.0, 1.0)
        rough = rlo + rn * (rhi - rlo)
        orm = np.stack([ao, rough, np.zeros_like(ao)], axis=-1)

        save_png(OUT_DIR / f"{out_id}_albedo.png", alb_s)
        save_png(OUT_DIR / f"{out_id}_normal.png", nor)
        save_png(OUT_DIR / f"{out_id}_orm.png", orm)
        print(f"OK {out_id:24s} <- PH {ph_id:14s} | mean_srgb={alb_s.mean():.3f} std={alb_s.std():.3f}")

        cell = 256
        a1 = resize_np(alb_s, cell)
        ah = resize_np(alb_s, cell // 2)
        a2 = np.concatenate([np.concatenate([ah, ah], axis=1), np.concatenate([ah, ah], axis=1)], axis=0)
        nm = resize_np(nor, cell)
        rg = np.repeat(resize_np(orm[..., 1:2], cell), 3, axis=2)
        gap = np.full((cell, 8, 3), 0.12, dtype=np.float32)
        rows.append(np.concatenate([gap, a1, gap, a2, gap, nm, gap, rg, gap], axis=1))

    hgap = np.full((10, rows[0].shape[1], 3), 0.12, dtype=np.float32)
    sheet = np.concatenate([hgap, rows[0], hgap, rows[1], hgap, rows[2], hgap], axis=0)
    save_png(SHEET, sheet)
    print(f"Prancha salva: {SHEET}")


if __name__ == "__main__":
    main()
