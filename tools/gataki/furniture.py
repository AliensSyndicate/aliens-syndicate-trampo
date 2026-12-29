"""Extract the furniture from the free Blender gallery for furniture.gd."""

import json
from pathlib import Path

import bpy


def extract(obj):
    mesh = obj.data
    uv = mesh.uv_layers.active.data
    normals = mesh.corner_normals
    lo, hi = obj.bound_box[0], obj.bound_box[6]
    cx, cy = (lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2
    # Local space omits the gallery positions. Blender -Y faces the street.
    # Keep split normals and palette coordinates at seams when indexing.
    vertices = {}
    indices = []
    for triangle in mesh.loop_triangles:
        a, b, c = triangle.loops
        for corner in (a, c, b):  # Godot fronts are clockwise.
            x, y, z = mesh.vertices[mesh.loops[corner].vertex_index].co
            nx, ny, nz = normals[corner].vector
            u, v = uv[corner].uv
            key = (x - cx, z - lo[2], cy - y, nx, nz, -ny, u, 1 - v)
            indices.append(vertices.setdefault(key, len(vertices)))
    return {"vertices": list(vertices), "indices": indices}


def main():
    output = Path(bpy.data.filepath).parent.parent / "furniture.json"
    props = {}
    for obj in bpy.data.objects:
        if not obj.name.startswith("M"):
            continue
        name, level = obj.name.rsplit("_LOD", 1)
        code = name.split("_", 1)[0]
        nodes = obj.active_material.node_tree.nodes
        texture, = (n.image.name for n in nodes if n.type == "TEX_IMAGE")
        prop = props.setdefault(code, {"texture": texture, "levels": [None] * 4})
        if prop["texture"] != texture or prop["levels"][int(level)] is not None:
            raise ValueError(f"Unexpected material or duplicate LOD for {obj.name}")
        prop["levels"][int(level)] = extract(obj)
    for code, prop in props.items():
        if not all(prop["levels"]):
            raise ValueError(f"Missing LOD for {code}")
    output.write_text(json.dumps(props, separators=(",", ":")), encoding="utf-8")
    print(f"{len(props)} props written to {output}")


if __name__ == "__main__":
    main()
