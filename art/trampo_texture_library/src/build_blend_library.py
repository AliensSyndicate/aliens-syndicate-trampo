"""Gera o arquivo mestre art/trampo_texture_library/TRAMPO_Texture_Library.blend no Blender 5.3.1.

Monta uma grade organizada com esferas PBR estilizadas (shader Principled BSDF)
para todos os materiais do catalog.json, facilitando autoria e revisão artística no Blender.

Uso:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
      --python art/trampo_texture_library/src/build_blend_library.py
"""
import json
import math
from pathlib import Path
import bpy

REPO = Path(__file__).resolve().parents[3]
CATALOG = REPO / "world" / "materials" / "trampo_library" / "catalog.json"
OUT_BLEND = REPO / "art" / "trampo_texture_library" / "TRAMPO_Texture_Library.blend"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(entry: dict):
    mid = entry["id"]
    mat = bpy.data.materials.new(name=mid)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (520, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (180, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    # Albedo
    alb_path = REPO / entry["albedo"].replace("res://", "")
    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.location = (-360, 260)
    tex_alb.image = bpy.data.images.load(str(alb_path), check_existing=True)
    tex_alb.image.colorspace_settings.name = "sRGB"
    nt.links.new(tex_alb.outputs["Color"], bsdf.inputs["Base Color"])

    # ORM (optional)
    orm_path = alb_path.with_name(f"{mid}_orm.png")
    if orm_path.exists():
        tex_orm = nt.nodes.new("ShaderNodeTexImage")
        tex_orm.location = (-360, -20)
        tex_orm.image = bpy.data.images.load(str(orm_path), check_existing=True)
        tex_orm.image.colorspace_settings.name = "Non-Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        sep.location = (-80, -20)
        nt.links.new(tex_orm.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    else:
        bsdf.inputs["Roughness"].default_value = float(entry.get("roughness_padrao", 0.82))
        bsdf.inputs["Metallic"].default_value = float(entry.get("metallic_padrao", 0.0))

    # Normal (optional, low-freq HC2 style)
    nor_path = alb_path.with_name(f"{mid}_normal.png")
    if nor_path.exists():
        tex_nor = nt.nodes.new("ShaderNodeTexImage")
        tex_nor.location = (-360, -320)
        tex_nor.image = bpy.data.images.load(str(nor_path), check_existing=True)
        tex_nor.image.colorspace_settings.name = "Non-Color"
        nrm = nt.nodes.new("ShaderNodeNormalMap")
        nrm.location = (-80, -320)
        nrm.inputs["Strength"].default_value = 0.75
        nt.links.new(tex_nor.outputs["Color"], nrm.inputs["Color"])
        nt.links.new(nrm.outputs["Normal"], bsdf.inputs["Normal"])

    cc = float(entry.get("clearcoat", 0.0))
    if cc > 0.0 and "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = cc
        bsdf.inputs["Coat Roughness"].default_value = 0.18

    mat["categoria"] = entry["categoria"]
    mat["nome_pt"] = entry["nome_pt"]
    mat["resolucao"] = entry["resolucao"]
    mat["seamless"] = entry["seamless"]
    return mat


def main():
    clear_scene()
    data = json.loads(CATALOG.read_text(encoding="utf-8"))
    mats = data["materials"]

    col_root = bpy.data.collections.new("TRAMPO_Texture_Library")
    bpy.context.scene.collection.children.link(col_root)

    cols = 10
    spacing = 2.6
    for i, entry in enumerate(mats):
        rr, cc = divmod(i, cols)
        x = cc * spacing
        y = -rr * spacing
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.9, location=(x, y, 0.9))
        obj = bpy.context.active_object
        obj.name = f"swatch_{entry['id']}"
        bpy.ops.object.shade_smooth()
        mat = make_material(entry)
        obj.data.materials.append(mat)
        for c in list(obj.users_collection):
            c.objects.unlink(obj)
        col_root.objects.link(obj)

    # Flat reference tile row behind spheres (for quick UV check)
    bpy.ops.object.light_add(type="SUN", location=(12, 8, 18), rotation=(math.radians(48), math.radians(-18), math.radians(28)))
    bpy.context.active_object.data.energy = 3.2

    OUT_BLEND.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))
    print(f"Saved Blender master library: {OUT_BLEND} ({len(mats)} materials)")


if __name__ == "__main__":
    main()
