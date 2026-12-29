"""TRAMPO — Gera a biblioteca de materiais PBR do Blender (TRAMPO_Materiais_SP.blend).

Cada um dos 100 materiais é criado com Principled BSDF compatível com glTF/Godot 4:
  - Base Color (sRGB) -> Base Color (+ Alpha para folhagens cutout)
  - Normal Map (Non-Color, OpenGL +Y) -> Normal
  - ORM (Non-Color: R=AO, G=Roughness, B=Metallic) -> Separate Color -> Roughness / Metallic / glTF Occlusion
  - Clearcoat para vidros, mármores, pastilhas e granito polido
  - Marcado como Asset do Blender (asset_mark) com tags de categoria e marcos de São Paulo

Execução:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \\
      --python-exit-code 1 --python art/materiais/src/build_blend_library.py
"""
import json
import sys
from pathlib import Path

import bpy

REPO = Path(__file__).resolve().parents[3]
ART_DIR = REPO / "art" / "materiais"
CATALOG_PATH = ART_DIR / "catalogo_licencas.json"
OUT_BLEND = ART_DIR / "TRAMPO_Materiais_SP.blend"


def res_to_path(res_path: str) -> Path:
    return REPO / res_path.replace("res://", "")


def get_gltf_ao_group():
    grp = bpy.data.node_groups.get("glTF Material Output")
    if grp is None:
        grp = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        if hasattr(grp, "interface"):
            grp.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
        else:
            grp.inputs.new("NodeSocketFloat", "Occlusion")
    return grp


def set_coat(bs, weight: float, rough: float = 0.12):
    for name in ("Coat Weight", "Clearcoat"):
        if name in bs.inputs:
            bs.inputs[name].default_value = weight
            break
    for name in ("Coat Roughness", "Clearcoat Roughness"):
        if name in bs.inputs:
            bs.inputs[name].default_value = rough
            break


def load_image(path: Path, colorspace: str):
    im = bpy.data.images.load(str(path), check_existing=True)
    im.colorspace_settings.name = colorspace
    return im


def make_material(rec: dict, ao_group):
    mid = rec["id"]
    mat = bpy.data.materials.new(name=mid)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()

    out = nodes.new("ShaderNodeOutputMaterial")
    out.location = (420, 0)

    bs = nodes.new("ShaderNodeBsdfPrincipled")
    bs.location = (80, 0)
    links.new(bs.outputs["BSDF"], out.inputs["Surface"])

    # UV Mapping in metric scale
    tex_coord = nodes.new("ShaderNodeTexCoord")
    tex_coord.location = (-980, 0)
    mapping = nodes.new("ShaderNodeMapping")
    mapping.location = (-780, 0)
    scale = 1.0 / max(float(rec.get("escala_m", 3.0)), 0.1)
    mapping.inputs["Scale"].default_value = (scale, scale, 1.0)
    links.new(tex_coord.outputs["UV"], mapping.inputs["Vector"])

    # Albedo (sRGB)
    alb_node = nodes.new("ShaderNodeTexImage")
    alb_node.location = (-480, 280)
    alb_node.image = load_image(res_to_path(rec["arquivos"]["albedo"]), "sRGB")
    links.new(mapping.outputs["Vector"], alb_node.inputs["Vector"])
    links.new(alb_node.outputs["Color"], bs.inputs["Base Color"])

    if rec.get("alpha_cutout", False):
        links.new(alb_node.outputs["Alpha"], bs.inputs["Alpha"])
        mat.use_backface_culling = False
        if hasattr(mat, "blend_method"):
            mat.blend_method = "CLIP"
        if hasattr(mat, "alpha_threshold"):
            mat.alpha_threshold = 0.45
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "DITHERED"

    # ORM (R=AO, G=Roughness, B=Metallic)
    orm_node = nodes.new("ShaderNodeTexImage")
    orm_node.location = (-480, -20)
    orm_node.image = load_image(res_to_path(rec["arquivos"]["orm"]), "Non-Color")
    links.new(mapping.outputs["Vector"], orm_node.inputs["Vector"])

    sep = nodes.new("ShaderNodeSeparateColor")
    sep.location = (-200, -20)
    links.new(orm_node.outputs["Color"], sep.inputs["Color"])
    links.new(sep.outputs["Green"], bs.inputs["Roughness"])
    links.new(sep.outputs["Blue"], bs.inputs["Metallic"])

    gltf_ao = nodes.new("ShaderNodeGroup")
    gltf_ao.node_tree = ao_group
    gltf_ao.location = (80, -340)
    links.new(sep.outputs["Red"], gltf_ao.inputs["Occlusion"])

    # Normal Map (OpenGL +Y)
    nor_node = nodes.new("ShaderNodeTexImage")
    nor_node.location = (-480, -340)
    nor_node.image = load_image(res_to_path(rec["arquivos"]["normal"]), "Non-Color")
    links.new(mapping.outputs["Vector"], nor_node.inputs["Vector"])

    nor_map = nodes.new("ShaderNodeNormalMap")
    nor_map.location = (-200, -340)
    nor_map.inputs["Strength"].default_value = 1.0
    links.new(nor_node.outputs["Color"], nor_map.inputs["Color"])
    links.new(nor_map.outputs["Normal"], bs.inputs["Normal"])

    # Clearcoat for glass, marble, tiles, polished granite
    coat = float(rec.get("clearcoat", 0.0))
    if coat > 0.0:
        set_coat(bs, coat, 0.12)

    # Custom metadata for pipeline
    mat["trampo_nome_pt"] = rec["nome_pt"]
    mat["trampo_categoria"] = rec["categoria"]
    mat["trampo_biblioteca"] = rec["biblioteca"]
    mat["trampo_licenca"] = rec["licenca"]
    mat["trampo_url"] = rec["url_original"]
    mat["trampo_escala_m"] = float(rec["escala_m"])
    mat["trampo_marcos"] = ", ".join(rec.get("marcos_sp", []))

    # Mark as Blender Asset
    mat.asset_mark()
    mat.asset_data.description = f"{rec['nome_pt']} ({rec['categoria']}) | {rec['biblioteca']} {rec['licenca']} | Escala {rec['escala_m']}m"
    mat.asset_data.author = rec["autor"]
    mat.asset_data.copyright = rec["licenca"]
    mat.asset_data.tags.new(rec["categoria"])
    for tag in rec.get("tags", [])[:6]:
        mat.asset_data.tags.new(tag)

    return mat


def main():
    if not CATALOG_PATH.exists():
        print(f"ERRO: {CATALOG_PATH} não encontrado.")
        sys.exit(1)
    data = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    materiais = data["materiais"]

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.name = "TRAMPO • Biblioteca de Materiais SP"

    ao_group = get_gltf_ao_group()

    # Create organized grid of sample quads so opening the .blend shows all 100 materials visually
    cols = 10
    step = 2.6
    for idx, rec in enumerate(materiais):
        mat = make_material(rec, ao_group)
        r = idx // cols
        c = idx % cols
        bpy.ops.mesh.primitive_plane_add(size=2.0, location=(c * step, -r * step, 0.0))
        obj = bpy.context.active_object
        obj.name = f"Swatch_{rec['id']}"
        obj.data.name = f"Mesh_{rec['id']}"
        # Scale swatch UV to match escala_m so each 2m swatch displays 1 full tile
        esc = float(rec.get("escala_m", 3.0))
        uv_layer = obj.data.uv_layers.active
        if uv_layer:
            for loop in uv_layer.data:
                loop.uv.x *= esc
                loop.uv.y *= esc
        obj.data.materials.append(mat)

    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))
    print(f"Biblioteca Blender salva: {OUT_BLEND} ({len(materiais)} materiais marcados como Assets)")


if __name__ == "__main__":
    main()
