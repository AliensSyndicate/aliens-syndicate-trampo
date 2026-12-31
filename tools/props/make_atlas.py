"""Generate the crisp stylized PBR texture set (2048x1024) for all street props.

Outputs:
  art/props/props_atlas.png   (Albedo — rich, vibrant, high-contrast stylized colors)
  art/props/props_normal.png  (Tangent-space normal map generated from tile heights)
  art/props/props_rough.png   (Roughness map — glossy bags/ceramic, satin metal, matte wood/stone)
  art/props/props_metal.png   (Metallic map — bronze, steel, hardware, transformer)

Uses Blender's built-in font + EEVEE to render razor-sharp 'Av. Paulista' typography
directly from /System/Library/Fonts/Supplemental/Arial Narrow Bold.ttf when run in Blender.
"""
import math
import os
import struct
import zlib

import numpy as np

W, H = 2048, 1024
TILE = 256  # 8 columns x 4 rows = 32 tiles
COLS, ROWS = W // TILE, H // TILE

TILES = {
    "concrete_pole":     (0, 0),
    "pole_posters":      (1, 0),
    "transformer":       (2, 0),
    "metal_silver":      (3, 0),
    "bronze":            (4, 0),
    "lantern_glow":      (5, 0),
    "yellow_metal":      (6, 0),
    "charcoal":          (7, 0),

    "wood_bench":        (0, 1),
    "wood_crate":        (1, 1),
    "wood_crossarm":     (2, 1),
    "ceramic_brown":     (3, 1),
    "bin_green":         (4, 1),
    "dumpster_blue":     (5, 1),
    "hazard_red_white":  (6, 1),
    "hydrant_red":       (7, 1),

    "sign_paulista":     (0, 2),
    "barricade_stripe":  (1, 2),
    "barricade_wood":    (2, 2),
    "bag_black":         (3, 2),
    "bottle_green":      (4, 2),
    "cardboard_closed":  (5, 2),
    "cardboard_open":    (6, 2),
    "cardboard_stack":   (7, 2),

    "cone_orange_white": (0, 3),
    "bark":              (1, 3),
    "stone_planter":     (2, 3),
    "soil":              (3, 3),
    "soil_petals":       (4, 3),
    "leaves_green":      (5, 3),
    "blossoms_purple":   (6, 3),
    "bronze_shield":     (7, 3),
}

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ART_DIR = os.path.join(ROOT, "art", "props")
SIGN_TMP = os.path.join(ROOT, "build", "props", "_sign_paulista.png")


def tile_uv_box(name, pad=0.008):
    c, r = TILES[name]
    u0 = (c + pad) / COLS
    u1 = (c + 1 - pad) / COLS
    v1 = 1.0 - (r + pad) / ROWS
    v0 = 1.0 - (r + 1 - pad) / ROWS
    return (u0, v0, u1, v1)


def write_png_rgb(path, rgb_u8):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    h, w, _ = rgb_u8.shape
    rows = b"".join(b"\x00" + rgb_u8[y].tobytes() for y in range(h))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def render_paulista_sign_png():
    """Render an ultra-crisp 512x200 royal-blue 'Av. Paulista' street sign using Blender + Arial Bold."""
    import bpy
    os.makedirs(os.path.dirname(SIGN_TMP), exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 512
    scene.render.resolution_y = 200
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"

    # Blue background plane
    world = bpy.data.worlds.new("W")
    scene.world = world
    world.color = (0.04, 0.21, 0.56)

    def flat_mat(name, col):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = (col[0], col[1], col[2], 1.0)
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        return m

    blue_mat = flat_mat("Blue", (0.032, 0.195, 0.57))
    white_mat = flat_mat("White", (0.97, 0.98, 1.0))

    # Sign plate
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(0, 0, -0.05))
    plate = bpy.context.active_object
    plate.scale = (5.12, 2.00, 1.0)
    plate.data.materials.append(blue_mat)

    # Outer crisp white rounded border (4 thin frame bars)
    def bar(loc, sc):
        bpy.ops.mesh.primitive_plane_add(size=1.0, location=(loc[0], loc[1], 0.0))
        o = bpy.context.active_object
        o.scale = (sc[0], sc[1], 1.0)
        o.data.materials.append(white_mat)

    bar((0, 0.84), (4.84, 0.085))
    bar((0, -0.84), (4.84, 0.085))
    bar((-2.38, 0), (0.085, 1.76))
    bar((2.38, 0), (0.085, 1.76))

    # Crisp TrueType text
    bpy.ops.object.text_add(location=(0, -0.04, 0.02))
    txt = bpy.context.active_object
    txt.data.body = "Av. Paulista"
    txt.data.align_x = "CENTER"
    txt.data.align_y = "CENTER"
    txt.data.size = 1.12
    txt.data.space_character = 0.96
    font_path = "/System/Library/Fonts/Supplemental/Arial Narrow Bold.ttf"
    if not os.path.exists(font_path):
        font_path = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"
    if os.path.exists(font_path):
        txt.data.font = bpy.data.fonts.load(font_path)
    txt.data.materials.append(white_mat)

    bpy.ops.object.camera_add(location=(0, 0, 5.0))
    cam = bpy.context.active_object
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 5.12
    scene.camera = cam

    scene.render.filepath = SIGN_TMP
    bpy.ops.render.render(write_still=True)

    # Load rendered PNG into numpy and resize cleanly to 256x256 tile
    img = bpy.data.images.load(SIGN_TMP)
    img.scale(TILE, TILE)
    px = np.array(img.pixels[:], dtype=np.float32).reshape(TILE, TILE, 4)[:, :, :3]
    # Flip vertically (Blender pixels start at bottom-left, our atlas rows start at top)
    return np.flipud(px).copy()


def _hash2(x, y, seed):
    n = np.sin(x * 127.1 + y * 311.7 + seed * 74.7) * 43758.5453123
    return n - np.floor(n)


def value_noise(h, w, scale, seed=0):
    ys = np.linspace(0, scale, h, endpoint=False)
    xs = np.linspace(0, scale, w, endpoint=False)
    xg, yg = np.meshgrid(xs, ys)
    xi, yi = np.floor(xg), np.floor(yg)
    xf, yf = xg - xi, yg - yi
    u = xf * xf * (3 - 2 * xf)
    v = yf * yf * (3 - 2 * yf)
    a = _hash2(xi, yi, seed)
    b = _hash2(xi + 1, yi, seed)
    c = _hash2(xi, yi + 1, seed)
    d = _hash2(xi + 1, yi + 1, seed)
    return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v


def fbm(h, w, base=4, octaves=4, seed=0):
    out = np.zeros((h, w), dtype=np.float32)
    amp, norm = 0.5, 0.0
    for i in range(octaves):
        out += amp * value_noise(h, w, base * (2 ** i), seed + i * 17)
        norm += amp
        amp *= 0.5
    return out / norm


def grid():
    y = np.linspace(0.0, 1.0, TILE, dtype=np.float32)
    x = np.linspace(0.0, 1.0, TILE, dtype=np.float32)
    return np.meshgrid(x, y)


def rgb(hex_str):
    s = hex_str.lstrip("#")
    return np.array([int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)], dtype=np.float32) / 255.0


def mix(a, b, t):
    t = np.clip(t, 0.0, 1.0)
    if t.ndim == 2:
        t = t[:, :, None]
    return a * (1.0 - t) + b * t


def draw_rect(img, x0, y0, x1, y1, color, alpha=1.0):
    ix0, iy0 = max(0, int(x0 * TILE)), max(0, int(y0 * TILE))
    ix1, iy1 = min(TILE, int(x1 * TILE)), min(TILE, int(y1 * TILE))
    img[iy0:iy1, ix0:ix1] = img[iy0:iy1, ix0:ix1] * (1 - alpha) + color * alpha


def draw_circle(img, cx, cy, r, color, feather=0.015, alpha=1.0):
    u, v = grid()
    d = np.sqrt((u - cx) ** 2 + (v - cy) ** 2)
    m = np.clip(1.0 - (d - r) / max(feather, 1e-4), 0.0, 1.0) * alpha
    img[:] = mix(img, color, m)


def draw_ellipse(img, cx, cy, rx, ry, color, rot=0.0, feather=0.02, alpha=1.0):
    u, v = grid()
    du, dv = u - cx, v - cy
    cr, sr = math.cos(rot), math.sin(rot)
    d = np.sqrt(((du * cr + dv * sr) / rx) ** 2 + ((-du * sr + dv * cr) / ry) ** 2)
    m = np.clip(1.0 - (d - 1.0) / max(feather, 1e-4), 0.0, 1.0) * alpha
    img[:] = mix(img, color, m)


def height_to_normal(height, strength=2.6):
    """Convert a (H, W) heightmap [0,1] into an OpenGL tangent-space normal map [0,1] RGB."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = dy  # Godot OpenGL Y+ up tangent normal
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    out = np.stack([(nx * inv_len) * 0.5 + 0.5, (ny * inv_len) * 0.5 + 0.5, (nz * inv_len) * 0.5 + 0.5], axis=2)
    return np.clip(out, 0.0, 1.0)


def make_tile(name, sign_rgb=None):
    """Return (albedo_rgb, height_f32, rough_f32, metal_f32)."""
    u, v = grid()
    n1 = fbm(TILE, TILE, 5, 4, seed=hash(name) % 997)
    n2 = fbm(TILE, TILE, 14, 3, seed=(hash(name) * 7 + 13) % 997)
    n3 = fbm(TILE, TILE, 28, 2, seed=(hash(name) * 13 + 37) % 997)
    alb = np.zeros((TILE, TILE, 3), dtype=np.float32)
    hgt = n1 * 0.5 + n2 * 0.5
    rgh = np.full((TILE, TILE), 0.72, dtype=np.float32)
    mtl = np.zeros((TILE, TILE), dtype=np.float32)
    nrm_str = 2.0

    if name == "concrete_pole":
        alb = mix(rgb("#6e5f52"), rgb("#b8a898"), n1 * 0.65 + 0.20)
        streaks = value_noise(TILE, TILE, 20, seed=31)
        alb = mix(alb, rgb("#52473d"), (1.0 - streaks) * 0.30)
        alb = mix(alb, rgb("#453b31"), np.clip((v - 0.62) / 0.38, 0.0, 1.0) * 0.55)
        seam = np.exp(-((v - 0.45) ** 2) / 0.0005)
        alb = mix(alb, rgb("#3d332a"), seam * 0.45)
        hgt = n2 * 0.7 + n3 * 0.3 - seam * 0.5
        rgh[:] = 0.88
        nrm_str = 3.2

    elif name == "pole_posters":
        alb, hgt, rgh, mtl = make_tile("concrete_pole")
        # Layered street flyers with borders, headlines & torn wear
        draw_rect(alb, 0.08, 0.14, 0.43, 0.56, rgb("#e6b635"), 0.97)
        draw_rect(alb, 0.10, 0.17, 0.41, 0.27, rgb("#b53724"), 0.92)
        draw_rect(alb, 0.12, 0.32, 0.38, 0.36, rgb("#3c3024"), 0.78)
        draw_rect(alb, 0.12, 0.40, 0.35, 0.43, rgb("#4d3f31"), 0.68)
        draw_rect(alb, 0.12, 0.47, 0.30, 0.50, rgb("#4d3f31"), 0.62)
        draw_rect(alb, 0.52, 0.28, 0.91, 0.78, rgb("#ebe0cc"), 0.96)
        draw_rect(alb, 0.55, 0.32, 0.88, 0.46, rgb("#d99418"), 0.94)
        draw_rect(alb, 0.56, 0.51, 0.85, 0.55, rgb("#2e2924"), 0.78)
        draw_rect(alb, 0.56, 0.59, 0.80, 0.63, rgb("#4a423a"), 0.65)
        draw_rect(alb, 0.56, 0.67, 0.74, 0.70, rgb("#4a423a"), 0.58)
        draw_rect(alb, 0.16, 0.65, 0.48, 0.92, rgb("#f0ebe1"), 0.92)
        draw_rect(alb, 0.19, 0.69, 0.45, 0.78, rgb("#c2382b"), 0.88)
        draw_rect(alb, 0.20, 0.82, 0.42, 0.85, rgb("#38322c"), 0.68)
        # Weathered grime / torn paper speckles
        wear = np.clip(n2 - 0.62, 0.0, 1.0) * 0.65
        alb = mix(alb, rgb("#736557"), wear)
        rgh = np.clip(0.84 + n2 * 0.12, 0.75, 0.96)
        nrm_str = 2.8

    elif name == "transformer":
        alb = mix(rgb("#485059"), rgb("#8f98a1"), n1 * 0.65 + 0.22)
        alb = mix(alb, rgb("#6b462f"), np.clip(n2 - 0.60, 0.0, 1.0) * 0.55)
        alb = mix(alb, rgb("#31373d"), np.clip((v - 0.72) / 0.28, 0.0, 1.0) * 0.42)
        hgt = n2 * 0.5 + n3 * 0.5
        rgh = np.clip(0.46 + n2 * 0.28, 0.35, 0.78)
        mtl[:] = 0.58
        nrm_str = 2.4

    elif name == "metal_silver":
        alb = mix(rgb("#525a64"), rgb("#9da6b0"), 0.38 + 0.45 * n1)
        alb = mix(alb, rgb("#b8c1cc"), np.exp(-((u - 0.35) ** 2) / 0.06) * 0.28)
        alb = mix(alb, rgb("#5c4a3a"), np.clip((v - 0.80) / 0.20, 0.0, 1.0) * 0.35 * n2)
        brush = value_noise(TILE, TILE, 42, seed=9)
        hgt = brush * 0.6 + n2 * 0.4
        rgh = np.clip(0.32 + n2 * 0.22, 0.22, 0.58)
        mtl[:] = 0.78
        nrm_str = 1.6

    elif name == "bronze":
        # Rich deep patinated antique bronze + subtle green verdigris
        alb = mix(rgb("#2b1c10"), rgb("#6e4924"), n1 * 0.70 + 0.15)
        alb = mix(alb, rgb("#9c6d36"), np.exp(-((u - 0.38) ** 2) / 0.09) * 0.38)
        alb = mix(alb, rgb("#2e5746"), np.clip(n2 - 0.66, 0.0, 1.0) * 0.52)
        hgt = n2 * 0.65 + n3 * 0.35
        rgh = np.clip(0.34 + n2 * 0.28, 0.22, 0.68)
        mtl[:] = 0.84
        nrm_str = 2.5

    elif name == "bronze_shield":
        alb, hgt, rgh, mtl = make_tile("bronze")
        draw_rect(alb, 0.08, 0.08, 0.92, 0.92, rgb("#a87a3d"), 0.45)
        draw_rect(alb, 0.14, 0.14, 0.86, 0.86, rgb("#3b2614"), 0.72)
        shield_m = (np.abs(u - 0.5) < 0.24 * (1.0 - np.clip((v - 0.48) / 0.38, 0.0, 1.0))) & (v > 0.20) & (v < 0.82)
        alb = mix(alb, rgb("#cc9849"), shield_m.astype(np.float32) * 0.95)
        inner = (np.abs(u - 0.5) < 0.17 * (1.0 - np.clip((v - 0.48) / 0.34, 0.0, 1.0))) & (v > 0.26) & (v < 0.74)
        alb = mix(alb, rgb("#5c3b1c"), inner.astype(np.float32) * 0.85)
        draw_circle(alb, 0.5, 0.46, 0.09, rgb("#e0b260"), 0.015)
        hgt = hgt * 0.4 + shield_m.astype(np.float32) * 0.6
        nrm_str = 4.2

    elif name == "lantern_glow":
        d = np.sqrt(((u - 0.5) * 1.1) ** 2 + ((v - 0.55) * 1.0) ** 2)
        alb = mix(rgb("#e89a2c"), rgb("#fff2bd"), np.clip(1.0 - d * 1.45, 0.0, 1.0))
        border = np.maximum(np.abs(u - 0.5), np.abs(v - 0.5))
        alb = mix(alb, rgb("#8c4f15"), np.clip((border - 0.42) / 0.08, 0.0, 1.0) * 0.90)
        rgh[:] = 0.18
        nrm_str = 0.6

    elif name == "yellow_metal":
        # Rich deep traffic safety golden yellow with subtle wear
        alb = mix(rgb("#b87508"), rgb("#f0ae14"), 0.45 + 0.35 * (1.0 - v) + (n1 - 0.5) * 0.28)
        alb = mix(alb, rgb("#70470c"), np.clip((v - 0.76) / 0.24, 0.0, 1.0) * 0.48 * n2)
        alb = mix(alb, rgb("#4f3818"), np.clip(n2 - 0.78, 0.0, 1.0) * 0.55)
        rgh = np.clip(0.30 + n2 * 0.24, 0.20, 0.60)
        mtl[:] = 0.25
        nrm_str = 1.8

    elif name == "charcoal":
        alb = mix(rgb("#16181c"), rgb("#30353d"), n1 * 0.6 + 0.18)
        alb = mix(alb, rgb("#454b54"), np.exp(-((u - 0.35) ** 2) / 0.08) * 0.22)
        rgh = np.clip(0.42 + n2 * 0.25, 0.30, 0.72)
        mtl[:] = 0.62
        nrm_str = 2.2

    elif name == "wood_bench":
        # Rich deep varnished mahogany/teak planks
        grain = np.sin(v * 52.0 + n1 * 3.5) * 0.5 + 0.5
        streak = fbm(TILE, TILE, 3, 3, seed=55)
        alb = mix(rgb("#52250e"), rgb("#a65622"), grain * 0.30 + streak * 0.60)
        alb = mix(alb, rgb("#c97634"), np.clip(streak - 0.58, 0.0, 1.0) * 0.52)
        alb = mix(alb, rgb("#361708"), np.clip(n2 - 0.72, 0.0, 1.0) * 0.42)
        hgt = grain * 0.45 + streak * 0.35 + n3 * 0.2
        rgh = np.clip(0.48 + n2 * 0.24, 0.36, 0.76)
        nrm_str = 3.2

    elif name == "wood_crate":
        grain = np.sin(v * 44.0 + n1 * 2.8) * 0.5 + 0.5
        streak = fbm(TILE, TILE, 4, 3, seed=61)
        alb = mix(rgb("#6e4018"), rgb("#b87b35"), grain * 0.28 + streak * 0.62)
        alb = mix(alb, rgb("#4d2b10"), np.clip(n2 - 0.68, 0.0, 1.0) * 0.42)
        edge = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v))
        alb = mix(alb, rgb("#4a2d14"), np.clip((0.08 - edge) / 0.08, 0.0, 1.0) * 0.35)
        for nx, ny in [(0.07, 0.22), (0.07, 0.78), (0.93, 0.22), (0.93, 0.78)]:
            draw_circle(alb, nx, ny, 0.024, rgb("#29211b"), 0.008)
        hgt = grain * 0.5 + n2 * 0.5
        rgh = np.clip(0.76 + n2 * 0.16, 0.68, 0.94)
        nrm_str = 3.6

    elif name == "wood_crossarm":
        grain = np.sin(v * 42.0 + n1 * 3.0) * 0.5 + 0.5
        alb = mix(rgb("#3d2514"), rgb("#6b4426"), grain * 0.32 + n1 * 0.58)
        hgt = grain * 0.55 + n3 * 0.45
        rgh[:] = 0.84
        nrm_str = 3.4

    elif name == "ceramic_brown":
        alb = mix(rgb("#4d1c10"), rgb("#963d22"), 0.35 + 0.55 * (1.0 - v))
        alb = mix(alb, rgb("#cc7852"), np.exp(-((u - 0.32) ** 2 + (v - 0.32) ** 2) / 0.04) * 0.55)
        rgh[:] = 0.18
        nrm_str = 0.8

    elif name == "bin_green":
        # Deep forest-green weathered powder-coated wire steel
        alb = mix(rgb("#143b1c"), rgb("#296934"), n1 * 0.55 + 0.28 * (1.0 - v))
        alb = mix(alb, rgb("#458749"), np.exp(-((u - 0.3) ** 2) / 0.09) * 0.22)
        alb = mix(alb, rgb("#383226"), np.clip((v - 0.78) / 0.22, 0.0, 1.0) * 0.40 * n2)
        rgh = np.clip(0.36 + n2 * 0.26, 0.26, 0.68)
        mtl[:] = 0.48
        nrm_str = 2.0

    elif name == "dumpster_blue":
        # Rich deep vibrant cobalt blue weathered plastic/metal
        alb = mix(rgb("#0e3278"), rgb("#1f5cc4"), n1 * 0.58 + 0.32 * (1.0 - v))
        alb = mix(alb, rgb("#0a2357"), np.clip((v - 0.66) / 0.34, 0.0, 1.0) * 0.50)
        alb = mix(alb, rgb("#6b4b32"), np.clip(n2 - 0.68, 0.0, 1.0) * np.clip((v - 0.35) / 0.65, 0.0, 1.0) * 0.78)
        rgh = np.clip(0.38 + n2 * 0.26, 0.28, 0.70)
        mtl[:] = 0.12
        nrm_str = 2.2

    elif name == "hazard_red_white":
        p = (u * 3.0 + v * 3.0) % 1.0
        is_red = (p < 0.5).astype(np.float32)
        alb = mix(rgb("#e8e4dc"), rgb("#c41f18"), is_red)
        alb *= (0.88 + 0.12 * n1[:, :, None])
        rgh[:] = 0.26
        nrm_str = 1.0

    elif name == "hydrant_red":
        # Deep glossy weathered crimson cast-iron
        alb = mix(rgb("#6e1410"), rgb("#bd271c"), 0.42 + 0.42 * (1.0 - v) + (n1 - 0.5) * 0.28)
        alb = mix(alb, rgb("#e0523c"), np.exp(-((u - 0.35) ** 2) / 0.08) * 0.22)
        alb = mix(alb, rgb("#451b15"), np.clip((v - 0.74) / 0.26, 0.0, 1.0) * 0.52 * n2)
        rgh = np.clip(0.34 + n2 * 0.28, 0.24, 0.68)
        mtl[:] = 0.35
        nrm_str = 2.8

    elif name == "sign_paulista":
        if sign_rgb is not None:
            alb = sign_rgb.copy()
        else:
            alb[:] = rgb("#0d3b8c")
        rgh[:] = 0.26
        mtl[:] = 0.18
        nrm_str = 0.5

    elif name == "barricade_stripe":
        p = (u * 3.0 - v * 0.42) % 1.0
        is_white = (p < 0.42).astype(np.float32)
        orange = mix(rgb("#b8430b"), rgb("#eb6b15"), n1 * 0.55 + 0.32)
        white = mix(rgb("#d9cfc0"), rgb("#f2ece2"), n1 * 0.4 + 0.48)
        alb = mix(orange, white, is_white)
        grain = np.sin(v * 42.0 + n2 * 2.5) * 0.5 + 0.5
        alb *= (0.90 + 0.12 * grain[:, :, None])
        hgt = grain * 0.5 + n2 * 0.5
        rgh = np.clip(0.54 + n2 * 0.26, 0.42, 0.84)
        nrm_str = 2.6

    elif name == "barricade_wood":
        grain = np.sin(v * 40.0 + n1 * 2.6) * 0.5 + 0.5
        alb = mix(rgb("#8a3910"), rgb("#cc681e"), grain * 0.30 + n1 * 0.58)
        alb = mix(alb, rgb("#57240c"), np.clip((v - 0.78) / 0.22, 0.0, 1.0) * 0.40)
        hgt = grain * 0.55 + n3 * 0.45
        rgh = np.clip(0.68 + n2 * 0.20, 0.56, 0.90)
        nrm_str = 3.2

    elif name == "bag_black":
        # Rich deep glossy obsidian-charcoal crinkled trash bag!
        alb = mix(rgb("#0c0d11"), rgb("#20242c"), 0.25 + 0.55 * (1.0 - v) + (n1 - 0.5) * 0.35)
        alb = mix(alb, rgb("#2e333e"), np.clip(n2 - 0.60, 0.0, 1.0) * 0.65)
        hgt = fbm(TILE, TILE, 7, 3, seed=88) * 0.7 + n3 * 0.3
        rgh = np.clip(0.16 + n2 * 0.14, 0.10, 0.34)
        mtl[:] = 0.05
        nrm_str = 3.6

    elif name == "bottle_green":
        alb = mix(rgb("#1a7d34"), rgb("#4fd46a"), 0.4 + 0.5 * (1.0 - v))
        rgh[:] = 0.16
        nrm_str = 0.8

    elif name == "cardboard_closed":
        alb = mix(rgb("#8a5c2c"), rgb("#bd884c"), n1 * 0.60 + 0.24 * (1.0 - v))
        alb = mix(alb, rgb("#6b441f"), np.clip(n2 - 0.60, 0.0, 1.0) * 0.42)
        tape = ((v > 0.43) & (v < 0.57)) | ((u > 0.43) & (u < 0.57))
        alb = mix(alb, rgb("#7d5024"), tape.astype(np.float32) * 0.82)
        draw_rect(alb, 0.485, 0.0, 0.515, 1.0, rgb("#5c3817"), 0.55)
        rgh = np.where(tape, 0.28, 0.86).astype(np.float32)
        hgt = n2 * 0.6 + n3 * 0.4 + tape.astype(np.float32) * 0.18
        nrm_str = 2.4

    elif name == "cardboard_open":
        alb = mix(rgb("#8f5f2e"), rgb("#c48f52"), n1 * 0.62 + 0.24 * (1.0 - v))
        alb = mix(alb, rgb("#694320"), np.clip(n2 - 0.62, 0.0, 1.0) * 0.40)
        edge = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v))
        alb = mix(alb, rgb("#5c3819"), np.clip((0.12 - edge) / 0.12, 0.0, 1.0) * 0.48)
        rgh[:] = 0.88
        nrm_str = 2.4

    elif name == "cardboard_stack":
        layers = 0.5 + 0.5 * np.sin(v * math.tau * 20.0)
        alb = mix(rgb("#523318"), rgb("#b88248"), layers * 0.72 + n1 * 0.25)
        draw_rect(alb, 0.46, 0.0, 0.54, 1.0, rgb("#e3d6c1"), 0.94)
        hgt = layers * 0.8 + n3 * 0.2
        rgh[:] = 0.88
        nrm_str = 4.0

    elif name == "cone_orange_white":
        orange = mix(rgb("#b8360b"), rgb("#f25a18"), n1 * 0.52 + 0.35 * (1.0 - v))
        orange = mix(orange, rgb("#7d270c"), np.clip(n2 - 0.66, 0.0, 1.0) * 0.48)
        alb = orange
        band1 = (v > 0.27) & (v < 0.42)
        band2 = (v > 0.55) & (v < 0.68)
        white = mix(rgb("#d4cec7"), rgb("#f5f2ed"), n1 * 0.38 + 0.50)
        alb = mix(alb, white, (band1 | band2).astype(np.float32))
        rgh = np.where(band1 | band2, 0.22, 0.48).astype(np.float32)
        nrm_str = 1.6

    elif name == "bark":
        furrow = np.sin(u * math.tau * 10.0 + n1 * 9.0 + n2 * 3.0) * 0.5 + 0.5
        alb = mix(rgb("#2e1a0d"), rgb("#734723"), furrow * 0.72 + n1 * 0.24)
        alb = mix(alb, rgb("#966134"), np.clip(furrow - 0.74, 0.0, 1.0) * 1.8)
        hgt = furrow * 0.75 + n3 * 0.25
        rgh[:] = 0.92
        nrm_str = 5.0

    elif name == "stone_planter":
        alb = mix(rgb("#786f66"), rgb("#b5aba0"), n1 * 0.62 + 0.20)
        joint = (np.abs((u * 3.0) % 1.0 - 0.5) > 0.46) | (v < 0.06) | (v > 0.94)
        alb = mix(alb, rgb("#4d463e"), joint.astype(np.float32) * 0.62)
        alb = mix(alb, rgb("#5c534a"), np.clip(n2 - 0.65, 0.0, 1.0) * 0.40)
        hgt = n2 * 0.5 + n3 * 0.3 - joint.astype(np.float32) * 0.65
        rgh[:] = 0.88
        nrm_str = 4.2

    elif name == "soil":
        alb = mix(rgb("#2e1d12"), rgb("#5c3d26"), n1 * 0.65 + n2 * 0.25)
        alb = mix(alb, rgb("#3e4d22"), np.clip(n2 - 0.72, 0.0, 1.0) * 0.55)
        hgt = n2 * 0.6 + n3 * 0.4
        rgh[:] = 0.95
        nrm_str = 4.0

    elif name == "soil_petals":
        alb, hgt, rgh, mtl = make_tile("soil")
        rng = np.random.default_rng(77)
        for _ in range(160):
            px, py = rng.uniform(0.04, 0.96), rng.uniform(0.04, 0.96)
            col = rgb("#cc45f0") if rng.random() > 0.38 else rgb("#8f24ba")
            draw_ellipse(alb, px, py, rng.uniform(0.010, 0.022), rng.uniform(0.008, 0.016), col, rot=rng.uniform(0, math.tau), feather=0.008, alpha=0.94)

    elif name == "leaves_green":
        # Rich deep emerald shadow -> lush sunlit lime-yellow leaf clusters
        alb = mix(rgb("#134216"), rgb("#367d22"), n1 * 0.65 + 0.18)
        hgt = n1 * 0.4
        rng = np.random.default_rng(42)
        for _ in range(520):
            px, py = rng.uniform(0.0, 1.0), rng.uniform(0.0, 1.0)
            t = rng.random()
            col = rgb("#1a5219") * (1 - t) + rgb("#9ecc29") * t
            rx = rng.uniform(0.018, 0.042)
            ry = rx * rng.uniform(0.55, 0.85)
            draw_ellipse(alb, px, py, rx, ry, col, rot=rng.uniform(0, math.tau), feather=0.18, alpha=0.92)
            hgt += (t * 0.02)
        rgh[:] = 0.66
        nrm_str = 3.2

    elif name == "blossoms_purple":
        # Deep royal violet shadow -> vibrant magenta -> bright lavender-pink petals
        alb = mix(rgb("#471370"), rgb("#912ec2"), n1 * 0.62 + 0.22)
        hgt = n1 * 0.35
        rng = np.random.default_rng(99)
        for _ in range(560):
            px, py = rng.uniform(0.0, 1.0), rng.uniform(0.0, 1.0)
            t = rng.random()
            if t < 0.36:
                col = rgb("#6b1ca8")
            elif t < 0.74:
                col = rgb("#c242e8")
            else:
                col = rgb("#f0a6ff")
            rx = rng.uniform(0.016, 0.036)
            draw_ellipse(alb, px, py, rx, rx * 0.80, col, rot=rng.uniform(0, math.tau), feather=0.20, alpha=0.92)
            hgt += (t * 0.018)
        rgh[:] = 0.64
        nrm_str = 3.0

    return np.clip(alb, 0.0, 1.0), hgt, np.clip(rgh, 0.08, 0.98), np.clip(mtl, 0.0, 1.0)


def main():
    sign_rgb = None
    try:
        sign_rgb = render_paulista_sign_png()
        print("Rendered crisp TrueType 'Av. Paulista' sign face.")
    except Exception as exc:
        print(f"Warning: could not render TrueType sign ({exc}); using fallback.")

    alb_atlas = np.zeros((H, W, 3), dtype=np.float32)
    nrm_atlas = np.zeros((H, W, 3), dtype=np.float32)
    rgh_atlas = np.zeros((H, W, 3), dtype=np.float32)
    mtl_atlas = np.zeros((H, W, 3), dtype=np.float32)

    for name, (c, r) in TILES.items():
        alb, hgt, rgh, mtl = make_tile(name, sign_rgb=sign_rgb if name == "sign_paulista" else None)
        strength = 3.6 if name in ("bark", "stone_planter", "wood_crate", "cardboard_stack", "bronze_shield") else 2.4
        nrm = height_to_normal(hgt, strength=strength)
        y0, y1 = r * TILE, (r + 1) * TILE
        x0, x1 = c * TILE, (c + 1) * TILE
        alb_atlas[y0:y1, x0:x1] = alb
        nrm_atlas[y0:y1, x0:x1] = nrm
        rgh_atlas[y0:y1, x0:x1] = rgh[:, :, None]
        mtl_atlas[y0:y1, x0:x1] = mtl[:, :, None]

    write_png_rgb(os.path.join(ART_DIR, "props_atlas.png"), np.round(alb_atlas * 255).astype(np.uint8))
    write_png_rgb(os.path.join(ART_DIR, "props_normal.png"), np.round(nrm_atlas * 255).astype(np.uint8))
    write_png_rgb(os.path.join(ART_DIR, "props_rough.png"), np.round(rgh_atlas * 255).astype(np.uint8))
    write_png_rgb(os.path.join(ART_DIR, "props_metal.png"), np.round(mtl_atlas * 255).astype(np.uint8))
    print(f"Wrote 4 PBR maps (2048x1024) into {ART_DIR}")


if __name__ == "__main__":
    main()
