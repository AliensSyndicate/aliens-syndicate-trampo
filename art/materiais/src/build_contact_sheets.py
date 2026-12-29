#!/usr/bin/env python3
"""Gera pranchas visuais de revisão (contact sheets) dos 100 materiais TRAMPO.

Produz:
  - art/materiais/pranchas/visao_geral_100.png (grade 10x10 de todos os materiais)
  - art/materiais/pranchas/centro_historico.png (15 materiais históricos em 2x2 tiled)
  - art/materiais/pranchas/modernos_comerciais.png (15 modernos + 10 comerciais)
  - art/materiais/pranchas/vias_infra_natureza.png (asfalto, calçadas, concreto, tijolos, vidros, metais, natureza, pedras)
  - art/materiais/pranchas/seams_pbr_check.png (amostra Albedo 2x2 | Normal | ORM para QA técnico)
"""
import json
from pathlib import Path

import numpy as np
import OpenImageIO as oiio

REPO = Path(__file__).resolve().parents[3]
ART_DIR = REPO / "art" / "materiais"
OUT_DIR = ART_DIR / "pranchas"
OUT_DIR.mkdir(parents=True, exist_ok=True)


def load_rgba(res_path: str, size: int) -> np.ndarray:
    p = REPO / res_path.replace("res://", "")
    buf = oiio.ImageBuf(str(p))
    arr = np.asarray(buf.get_pixels(oiio.FLOAT), dtype=np.float32)
    if arr.ndim == 2:
        arr = arr[..., None]
    if arr.shape[2] == 1:
        arr = np.repeat(arr, 3, axis=2)
    if arr.shape[2] == 3:
        arr = np.concatenate([arr, np.ones(arr.shape[:2] + (1,), dtype=np.float32)], axis=2)
    else:
        arr = arr[..., :4]
    h, w, c = arr.shape
    if h != size or w != size:
        spec = oiio.ImageSpec(w, h, c, oiio.FLOAT)
        bi = oiio.ImageBuf(spec)
        bi.set_pixels(oiio.ROI(0, w, 0, h, 0, 1, 0, c), arr)
        bo = oiio.ImageBufAlgo.resize(bi, roi=oiio.ROI(0, size, 0, size, 0, 1, 0, c))
        arr = np.asarray(bo.get_pixels(oiio.FLOAT), dtype=np.float32).copy()
    return np.clip(arr, 0.0, 1.0)


def over_checker(rgba: np.ndarray, cell: int = 16) -> np.ndarray:
    h, w, _ = rgba.shape
    yy, xx = np.indices((h, w))
    chk = ((yy // cell + xx // cell) % 2).astype(np.float32)
    bg = np.where(chk[..., None] > 0.5, 0.24, 0.34).astype(np.float32)
    bg = np.repeat(bg, 3, axis=2)
    a = rgba[..., 3:4]
    return rgba[..., :3] * a + bg * (1.0 - a)


def save_png(path: Path, rgb: np.ndarray) -> None:
    h, w, c = rgb.shape
    u8 = np.clip(np.round(rgb * 255.0), 0, 255).astype(np.uint8)
    spec = oiio.ImageSpec(w, h, c, oiio.UINT8)
    spec.attribute("png:compressionLevel", 6)
    out = oiio.ImageOutput.create(str(path))
    out.open(str(path), spec)
    out.write_image(u8)
    out.close()


def make_grid(items: list[dict], out_path: Path, cols: int = 10, cell: int = 160, tile2: bool = False):
    gap = 6
    rows = (len(items) + cols - 1) // cols
    W = cols * cell + (cols + 1) * gap
    H = rows * cell + (rows + 1) * gap
    canvas = np.full((H, W, 3), 0.11, dtype=np.float32)
    for i, rec in enumerate(items):
        r, c = i // cols, i % cols
        y0 = gap + r * (cell + gap)
        x0 = gap + c * (cell + gap)
        if tile2 and not rec.get("alpha_cutout", False):
            half = cell // 2
            sm = load_rgba(rec["arquivos"]["albedo"], half)
            rgb = over_checker(sm, 8)
            tile = np.concatenate([np.concatenate([rgb, rgb], axis=1), np.concatenate([rgb, rgb], axis=1)], axis=0)
            canvas[y0:y0 + half * 2, x0:x0 + half * 2] = tile
        else:
            rgba = load_rgba(rec["arquivos"]["albedo"], cell)
            canvas[y0:y0 + cell, x0:x0 + cell] = over_checker(rgba, 12)
    save_png(out_path, canvas)
    print(f"Prancha salva: {out_path} ({W}x{H}, {len(items)} itens)")


def make_pbr_check(items: list[dict], out_path: Path, cell: int = 160):
    gap = 8
    cols = 4  # Albedo 2x2 | Normal | Roughness (ORM.G) | AO (ORM.R)
    W = cols * cell + (cols + 1) * gap
    H = len(items) * cell + (len(items) + 1) * gap
    canvas = np.full((H, W, 3), 0.10, dtype=np.float32)
    for r, rec in enumerate(items):
        y0 = gap + r * (cell + gap)
        # Col 0: Albedo 2x2 (or single cutout)
        if rec.get("alpha_cutout", False):
            alb = over_checker(load_rgba(rec["arquivos"]["albedo"], cell), 12)
        else:
            half = cell // 2
            sm = over_checker(load_rgba(rec["arquivos"]["albedo"], half), 8)
            alb = np.concatenate([np.concatenate([sm, sm], axis=1), np.concatenate([sm, sm], axis=1)], axis=0)
        nor = load_rgba(rec["arquivos"]["normal"], cell)[..., :3]
        orm = load_rgba(rec["arquivos"]["orm"], cell)[..., :3]
        rough = np.repeat(orm[..., 1:2], 3, axis=2)
        ao = np.repeat(orm[..., 0:1], 3, axis=2)
        for c, img in enumerate((alb, nor, rough, ao)):
            x0 = gap + c * (cell + gap)
            canvas[y0:y0 + cell, x0:x0 + cell] = img
    save_png(out_path, canvas)
    print(f"Prancha PBR salva: {out_path} ({W}x{H}, {len(items)} linhas)")


def main():
    data = json.loads((ART_DIR / "catalogo_licencas.json").read_text(encoding="utf-8"))
    mats = data["materiais"]
    by_cat = {}
    for m in mats:
        by_cat.setdefault(m["categoria"], []).append(m)

    make_grid(mats, OUT_DIR / "visao_geral_100.png", cols=10, cell=144, tile2=False)
    make_grid(by_cat.get("fachadas_antigas", []), OUT_DIR / "centro_historico.png", cols=5, cell=220, tile2=True)
    make_grid(by_cat.get("fachadas_modernas", []) + by_cat.get("fachadas_comerciais", []),
              OUT_DIR / "modernos_comerciais.png", cols=5, cell=192, tile2=True)
    rest = []
    for k in ("asfalto", "calcadas", "concreto", "tijolos", "vidros", "metais", "grama", "troncos", "folhagens", "terra", "pedras_paralelepipedos"):
        rest.extend(by_cat.get(k, []))
    make_grid(rest, OUT_DIR / "vias_infra_natureza.png", cols=6, cell=168, tile2=True)

    # Representative PBR breakdown sheet (1 per key category)
    sample_ids = [
        "ant_reboco_rosa_martinelli", "ant_moldura_estuque_ornamento", "ant_granito_se_altino",
        "mod_torre_vidro_01", "com_porta_aco_pintada", "asf_urbano_escuro",
        "cal_xadrez_paulista", "cal_tatil_alerta", "con_aparente_liso",
        "tij_vermelho_mercadao", "vid_cortina_azul_espelhado", "met_bronze_dourado",
        "gra_parque_densa", "tro_palmeira_imperial", "fol_copa_verde_viva",
        "ter_roxa_brasileira", "ped_paralelepipedo_historico",
    ]
    by_id = {m["id"]: m for m in mats}
    sample = [by_id[i] for i in sample_ids if i in by_id]
    make_pbr_check(sample, OUT_DIR / "seams_pbr_check.png", cell=152)


if __name__ == "__main__":
    main()
