#!/usr/bin/env python3
"""Configura os arquivos .import de world/materials/trampo_library/ para Mobile (ETC2/ASTC + mipmaps)."""
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
LIB_DIR = REPO / "world" / "materials" / "trampo_library"


def patch_import(path: Path) -> bool:
    txt = path.read_text(encoding="utf-8")
    name = path.name
    is_normal = "_normal.png.import" in name
    is_orm = "_orm.png.import" in name

    lines = txt.splitlines()
    out = []
    in_params = False
    for line in lines:
        if line.strip() == "[params]":
            in_params = True
            out.append(line)
            continue
        if in_params and line.startswith("["):
            in_params = False
        if in_params:
            if line.startswith("compress/mode="):
                out.append("compress/mode=2")  # VRAM Compressed (ETC2/ASTC)
                continue
            if line.startswith("compress/normal_map="):
                out.append(f"compress/normal_map={1 if is_normal else 0}")
                continue
            if line.startswith("mipmaps/generate="):
                out.append("mipmaps/generate=true")
                continue
            if line.startswith("process/fix_alpha_border="):
                out.append(f"process/fix_alpha_border={'false' if (is_normal or is_orm) else 'true'}")
                continue
            if line.startswith("roughness/mode="):
                out.append("roughness/mode=0")
                continue
            if line.startswith("detect_3d/compress_to="):
                out.append("detect_3d/compress_to=0")
                continue
            if line.startswith("compress/high_quality="):
                out.append(f"compress/high_quality={'true' if is_normal else 'false'}")
                continue
        out.append(line)
    new_txt = "\n".join(out) + "\n"
    if new_txt != txt:
        path.write_text(new_txt, encoding="utf-8")
        return True
    return False


def main() -> None:
    files = sorted(LIB_DIR.rglob("*.import"))
    changed = sum(1 for f in files if patch_import(f))
    print(f"Imports verificados: {len(files)} | atualizados para ETC2/ASTC + mipmaps: {changed}")


if __name__ == "__main__":
    main()
