"""Güç kutusu: klasik ahşap kasa (Blender, başsız). Kullanım:
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b -P tools/blender/crate.py -- <MUTLAK çıktı klasörü>
Çıktı: crate.fbx (Studio 3B içe aktarıcı), crate.blend, crate_preview.png.
1 birim = 1 stud. Kenar 3.4. Parçalar oyunda Color ile boyanır (dokusuz):
  * Body  : kapak tahtaları (açık ahşap)
  * Frame : kenar kirişleri + yüzlerde çapraz destek (koyu ahşap)
  * Metal : köşe pirinç plakaları
"""
import math
import os
import sys

import bpy

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.abspath("assets/models")
os.makedirs(OUT, exist_ok=True)

SIZE = 3.4
BEAM = 0.42  # kenar kirişi kalınlığı
LIGHT = (0.86, 0.6, 0.32, 1)
DARK = (0.48, 0.28, 0.13, 1)
BRASS = (0.95, 0.75, 0.3, 1)


def material(name, color, roughness=0.6, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat


def finish(obj, name, mat, bevel=0.0):
    obj.name = name
    obj.data.name = name
    obj.data.materials.append(mat)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def box(name, size, location, mat, bevel=0.04, rotation=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.scale = size
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    return finish(obj, name, mat, bevel)


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    obj.data.name = name
    return obj


def build():
    light = material("Light", LIGHT)
    dark = material("Dark", DARK, 0.7)
    brass = material("Brass", BRASS, 0.35, 0.8)
    half = SIZE / 2
    # Yüzeyler ARASINDA hep belirgin pay var (sahibinin ekran görüntüsü, 2026-10-23: aynı düzlemdeki yüzler titriyordu):
    #   kiriş dış yüzü = half; çapraz destek dış yüzü = half - 0.03; tahta yüzü = half - 0.08
    PLANK_IN = 0.08  # tahtalar kiriş yüzünden bu kadar içeride
    BRACE_T = 0.1  # destek kalınlığı
    BRACE_C = half - 0.03 - BRACE_T / 2  # destek merkezi (tahtanın 0.02 üstünde, kirişin 0.03 altında)
    span = SIZE - 2 * BEAM  # kirişlerin arasındaki açıklık

    # Gövde: yatay tahtalar (aralarında ince yarık), içi dolu çekirdek; hepsi kirişlerden içeride
    body_size = SIZE - 2 * PLANK_IN
    planks = [box("Core", (SIZE - 2 * BEAM, SIZE - 2 * BEAM, SIZE - 2 * BEAM), (0, 0, 0), light, 0.0)]
    count = 4
    gap = 0.06
    height = (body_size - gap * (count - 1)) / count
    for index in range(count):
        z = -body_size / 2 + height / 2 + index * (height + gap)
        planks.append(box(f"Plank{index}", (body_size, body_size, height), (0, 0, z), light, 0.03))
    join(planks, "Body")

    # Çerçeve: 12 kenar kirişi, birbirinin içinden GEÇMEZ (X boydan boya, Y ve Z aralarına oturur)
    beams = []
    off = half - BEAM / 2
    for a in (-1, 1):
        for b in (-1, 1):
            beams.append(box("BX", (SIZE, BEAM, BEAM), (0, a * off, b * off), dark))
            beams.append(box("BY", (BEAM, span, BEAM), (a * off, 0, b * off), dark))
            beams.append(box("BZ", (BEAM, BEAM, span), (a * off, b * off, 0), dark))
    # Yüzlerde çapraz destek (klasik kasa): uçları kirişlerin altına girer, yüzü kirişten içeride
    length = math.sqrt(2) * span + BEAM
    for axis, sign in (("x", 1), ("x", -1), ("y", 1), ("y", -1)):
        if axis == "x":
            location = (sign * BRACE_C, 0, 0)
            rotation = (math.radians(45), 0, 0)
            size = (BRACE_T, BEAM * 0.8, length)
        else:
            location = (0, sign * BRACE_C, 0)
            rotation = (0, math.radians(45), 0)
            size = (BEAM * 0.8, BRACE_T, length)
        beams.append(box("Brace", size, location, dark, 0.02, rotation))
    # Üstte ve altta da çapraz (kameradan çoğunlukla üst görünür)
    for sign in (1, -1):
        beams.append(box("BraceTop", (BEAM * 0.8, length, BRACE_T), (0, 0, sign * BRACE_C), dark, 0.02, (0, 0, math.radians(45))))
    join(beams, "Frame")

    # Köşe plakaları (pirinç)
    corners = []
    for x in (-1, 1):
        for y in (-1, 1):
            for z in (-1, 1):
                corners.append(box("Corner", (0.6, 0.6, 0.6), (x * (half - 0.22), y * (half - 0.22), z * (half - 0.22)), brass, 0.08))
    join(corners, "Metal")


def preview():
    scene = bpy.context.scene
    engines = {e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items}
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    scene.render.resolution_x = 700
    scene.render.resolution_y = 700
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.93, 0.95, 0.98, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.4
    bpy.ops.object.camera_add(location=(6.5, -7.5, 5.5))
    camera = bpy.context.active_object
    direction = camera.location.copy()
    direction.negate()
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    for location, energy in (((5, -5, 8), 300), ((-6, -3, 4), 120), ((0, 6, 6), 120)):
        bpy.ops.object.light_add(type="AREA", location=location)
        light = bpy.context.active_object
        light.data.energy = energy
        light.data.size = 5
        direction = light.location.copy()
        direction.negate()
        light.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(OUT, "crate_preview.png")
    bpy.ops.render.render(write_still=True)


def export():
    bpy.ops.object.select_all(action="DESELECT")
    for name in ("Body", "Frame", "Metal"):
        bpy.data.objects[name].select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT, "crate.fbx"),
        use_selection=True,
        apply_scale_options="FBX_SCALE_UNITS",
        axis_forward="-Z",
        axis_up="Y",
        mesh_smooth_type="FACE",
    )
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "crate.blend"))


bpy.ops.wm.read_factory_settings(use_empty=True)
build()
tris = 0
for obj in bpy.data.objects:
    if obj.type == "MESH":
        obj.data.calc_loop_triangles()
        tris += len(obj.data.loop_triangles)
print(f"[crate] triangles: {tris}")
preview()
export()
print(f"[crate] done -> {OUT}")
