"""Rütbe rozetleri (sadece görsel, yazısız): Bronze, Silver, Gold, Platinum, Diamond, Master. Kullanım:
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b -P tools/blender/ranks.py -- <MUTLAK çıktı klasörü>
Çıktı: rank_<Ad>.png (256x256, saydam arka plan). Rütbe yükseldikçe süs artar:
  Bronze kalkan+yıldız, Silver +yan çubuklar, Gold +kanat, Platinum mücevher+kanat, Diamond büyük elmas+kanat, Master +taç.
"""
import math
import os
import sys

import bmesh
import bpy

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.abspath("assets/icons/ranks")
os.makedirs(OUT, exist_ok=True)

# (ad, ana renk, koyu kenar, süs rengi, mücevher rengi)
RANKS = [
    ("Bronze", (0.80, 0.45, 0.20, 1), (0.40, 0.20, 0.08, 1), (1.0, 0.82, 0.55, 1), None),
    ("Silver", (0.62, 0.67, 0.76, 1), (0.36, 0.40, 0.48, 1), (1.0, 1.0, 1.0, 1), None),
    ("Gold", (1.0, 0.76, 0.15, 1), (0.55, 0.33, 0.04, 1), (1.0, 0.95, 0.6, 1), None),
    ("Platinum", (0.30, 0.85, 0.78, 1), (0.08, 0.38, 0.40, 1), (0.85, 1.0, 0.97, 1), (0.6, 1.0, 0.95, 1)),
    ("Diamond", (0.35, 0.60, 1.0, 1), (0.10, 0.20, 0.55, 1), (0.85, 0.93, 1.0, 1), (0.75, 0.92, 1.0, 1)),
    ("Master", (0.70, 0.30, 1.0, 1), (0.30, 0.08, 0.50, 1), (1.0, 0.82, 0.25, 1), (1.0, 0.45, 0.85, 1)),
]


def material(name, color, metallic=0.6, roughness=0.3, emission=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission > 0:
        bsdf.inputs["Emission Color"].default_value = color
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def prism(name, points, depth, y, mat, bevel=0.06):
    """XZ düzleminde çokgen (ön yüz -Y), Y boyunca depth kalınlık."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    front = [bm.verts.new((x, y - depth / 2, z)) for x, z in points]
    back = [bm.verts.new((x, y + depth / 2, z)) for x, z in points]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    count = len(points)
    for i in range(count):
        j = (i + 1) % count
        bm.faces.new((front[i], front[j], back[j], back[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        mod.limit_method = "ANGLE"
    return obj


def shield_points(scale):
    """Klasik kalkan: üst kenar hafif kavisli, yanlar yarıya kadar dik, sonra sivri uca kavisle iner."""
    right = []
    for i in range(9):
        t = i / 8
        right.append((0.5 * t * 1.9, 1.15 + 0.1 * math.cos(t * math.pi / 2)))
    for i in range(1, 15):
        t = i / 14
        z = 1.15 - 2.6 * t
        x = 0.95 if t < 0.35 else 0.95 * math.sqrt(max(0.0, 1 - ((t - 0.35) / 0.65) ** 2))
        right.append((x, z))
    left = [(-x, z) for x, z in reversed(right[1:-1])]
    pts = right + left
    return [(x * scale, z * scale) for x, z in pts]


def star_points(outer, inner, count=5, cz=0.0):
    pts = []
    for i in range(count * 2):
        angle = math.pi / 2 + i * math.pi / count
        r = outer if i % 2 == 0 else inner
        pts.append((math.cos(angle) * r, cz + math.sin(angle) * r))
    return pts


def gem(name, size, cz, mat):
    """Sekizyüzlü mücevher (önden elmas görünür)."""
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=size, depth=size * 0.8, location=(0, -0.35, cz + size * 0.4))
    top = bpy.context.active_object
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=size, depth=size * 1.4, location=(0, -0.35, cz - size * 0.7), rotation=(math.pi, 0, 0))
    bottom = bpy.context.active_object
    for obj in (top, bottom):
        obj.rotation_euler.z += math.pi / 4
        obj.data.materials.append(mat)
    return [top, bottom]


def wing(side, mat):
    objs = []
    for index, (length, angle) in enumerate(((1.25, 18), (1.05, 0), (0.85, -18))):
        width = 0.42
        cz = 0.6 - index * 0.42
        pts = [(-0.35, -width / 2), (length, -width * 0.3), (length + 0.2, 0), (length, width * 0.3), (-0.35, width / 2)]
        rad = math.radians(angle)
        rotated = [(x * math.cos(rad) - z * math.sin(rad), x * math.sin(rad) + z * math.cos(rad)) for x, z in pts]
        placed = [(side * (0.85 + x), cz + z) for x, z in rotated]
        if side < 0:
            placed.reverse()
        objs.append(prism(f"Wing{side}{index}", placed, 0.18, 0.12, mat, 0.04))
    return objs


def crown(mat, gem_mat):
    pts = [(-0.75, 1.35), (0.75, 1.35), (0.85, 2.05), (0.42, 1.7), (0.0, 2.2), (-0.42, 1.7), (-0.85, 2.05)]
    objs = [prism("Crown", pts, 0.3, -0.1, mat, 0.05)]
    for x, z in ((-0.85, 2.1), (0.0, 2.27), (0.85, 2.1)):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.13, location=(x, -0.25, z))
        ball = bpy.context.active_object
        ball.data.materials.append(gem_mat)
        objs.append(ball)
    return objs


def setup_scene():
    scene = bpy.context.scene
    engines = {e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items}
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    scene.render.resolution_x = 256
    scene.render.resolution_y = 256
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (1, 1, 1, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.25
    bpy.ops.object.camera_add(location=(0, -10, 0.3), rotation=(math.radians(90), 0, 0))
    camera = bpy.context.active_object
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 4.9
    scene.camera = camera
    for location, energy in (((2, -6, 4), 430), ((-4, -5, -1), 150), ((0, -3, 6), 130)):
        bpy.ops.object.light_add(type="AREA", location=location)
        light = bpy.context.active_object
        light.data.energy = energy
        light.data.size = 4
        direction = light.location.copy()
        direction.negate()
        light.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def clear_badge():
    for obj in list(bpy.data.objects):
        if obj.type == "MESH":
            bpy.data.objects.remove(obj)


def render(index, rank):
    name, main, dark, trim, gem_color = rank
    main_mat = material(name + "Main", main, 0.7, 0.28)
    dark_mat = material(name + "Dark", dark, 0.6, 0.4)
    trim_mat = material(name + "Trim", trim, 0.8, 0.2)
    gem_mat = material(name + "Gem", gem_color or trim, 0.1, 0.05, 0.25) if gem_color else trim_mat

    prism("Rim", shield_points(1.0), 0.3, 0.1, dark_mat, 0.05)
    prism("Face", shield_points(0.82), 0.3, -0.05, main_mat, 0.08)
    if index >= 2:  # Gold+ kanatlı
        wing(1, dark_mat)
        wing(-1, dark_mat)
    if index == 1:  # Silver: yan çubuklar
        for side in (1, -1):
            prism(f"Bar{side}", [(side * 1.0, 0.7), (side * 1.45, 0.55), (side * 1.45, 0.25), (side * 1.0, 0.4)][:: side], 0.15, 0.1, trim_mat, 0.03)
    if index <= 2:
        prism("Star", star_points(0.62, 0.27, 5, 0.1), 0.2, -0.3, trim_mat, 0.04)
    else:
        gem("Gem", 0.45 if index < 4 else 0.62, 0.15, gem_mat)
    if index == 5:
        crown(trim_mat, gem_mat)
    bpy.context.scene.render.filepath = os.path.join(OUT, f"rank_{name}.png")
    bpy.ops.render.render(write_still=True)
    clear_badge()


bpy.ops.wm.read_factory_settings(use_empty=True)
setup_scene()
for index, rank in enumerate(RANKS):
    render(index, rank)
    print(f"[ranks] {rank[0]}")
print(f"[ranks] done -> {OUT}")
