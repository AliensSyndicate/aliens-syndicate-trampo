"""Contact sheets rendered by Blender, only to judge the models."""
import bpy, numpy as np

def image(name, rgb):
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(name, w, h, float_buffer=True)
    out = np.ones((h, w, 4), dtype=np.float32)
    out[..., :3] = rgb
    img.pixels.foreach_set(out.ravel())
    img.update()
    img.pack()
    return img

def linear(c):
    c = np.asarray(c, dtype=np.float32)
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)

def hexa(h):
    return linear([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])

def tint(page, region, look):
    """The same formula as the game shader."""
    a, b, c = (look[region][..., i, :] for i in range(3))
    s, m, n, w = (page[..., i:i + 1] for i in range(4))
    base = a + (b - a) * m
    base = base + (c - base) * n
    base = base * (1 + (np.array([1.0, .50, .42]) - 1) * w)
    return np.clip(base * s * 2, 0, 1)

def show(items, path, size=(1400, 900), distance=None, target=(0, .9, 0), angle=20, lens=70, lift=.25, spacing=.85, turnings=(0,)):
    scene = bpy.context.scene
    for ob in list(scene.objects):
        bpy.data.objects.remove(ob)
    x = 0
    total = len(items) * len(turnings)
    for item in items:
        for yaw in turnings:
            level, rgb = item
            mesh = bpy.data.meshes.new("m")
            v = level["p"] @ np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], dtype=np.float32)
            n = level["n"] @ np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], dtype=np.float32)
            t = level["t"][:, ::-1]
            mesh.from_pydata(v.tolist(), [], t.tolist())
            uv = mesh.uv_layers.new(name="uv")
            uv.data.foreach_set("uv", level["uv"][t.ravel()].astype(np.float32).ravel())
            mesh.polygons.foreach_set("use_smooth", np.ones(len(t), dtype=bool))
            mesh.normals_split_custom_set_from_vertices(n.tolist())
            mat = bpy.data.materials.new("m")
            mat.use_nodes = True
            tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
            tex.image = image("i", rgb)
            tex.image.colorspace_settings.name = "Non-Color"
            bsdf = next(k for k in mat.node_tree.nodes if k.type == "BSDF_PRINCIPLED")
            bsdf.inputs["Roughness"].default_value = .75
            mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
            mesh.materials.append(mat)
            ob = bpy.data.objects.new("m", mesh)
            ob.location.x = (x - (total - 1) / 2) * spacing
            ob.rotation_euler.z = np.radians(yaw)
            scene.collection.objects.link(ob)
            x += 1
    floor = bpy.data.meshes.new("f")
    floor.from_pydata([(-30, -30, 0), (30, -30, 0), (30, 30, 0), (-30, 30, 0)], [], [(0, 1, 2, 3)])
    scene.collection.objects.link(bpy.data.objects.new("f", floor))
    sun = bpy.data.lights.new("s", "SUN"); sun.energy = 3.6; sun.angle = .02; sun.color = (1, .95, .86)
    so = bpy.data.objects.new("s", sun); so.rotation_euler = (np.radians(48), 0, np.radians(-35)); scene.collection.objects.link(so)
    scene.world = scene.world or bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    bg = next((k for k in scene.world.node_tree.nodes if k.type == "BACKGROUND"), None)
    bg.inputs[0].default_value = (.62, .74, .92, 1); bg.inputs[1].default_value = .75
    cam = bpy.data.cameras.new("c"); cam.lens = lens
    co = bpy.data.objects.new("c", cam)
    d = distance or max(3.2, total * spacing * 2.1)
    from mathutils import Vector
    aim = Vector((target[0], -target[2], target[1]))
    co.location = aim + Vector((np.sin(np.radians(angle)) * d, -np.cos(np.radians(angle)) * d, d * lift))
    co.rotation_euler = (aim - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(co)
    scene.camera = co
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
