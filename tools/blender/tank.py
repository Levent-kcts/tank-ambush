"""Oyuncak tank modeli (Blender, başsız). Kullanım:
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b -P tools/blender/tank.py -- <MUTLAK çıktı klasörü>
Çıktı: tank.fbx (Studio 3B içe aktarıcı), tank.blend, tank_preview.png (sahibinin onayı için).
Kurallar (rehber §7, §5.14-15):
  * 1 birim = 1 stud; ileri yön -Y (Blender) -> içe aktarınca oyun kodu çevirir (TankView).
  * Boyanacak parçalar (Body, Turret, Barrel) DOKUSUZ ve ayrı nesne: oyunda Color ile boyanır.
  * Paletler/tekerlekler koyu sabit renk; az üçgen (telefon).
Parçalar ve oyundaki kodla çizilen tankla aynı ölçüler: gövde 4.2 x 5.2, palet 6 uzunluk, kule ~3.1, namlu ~3.4.
"""
import math
import os
import sys

import bpy

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.abspath("assets/models")
os.makedirs(OUT, exist_ok=True)

MAIN = (1.0, 0.36, 0.36, 1)  # önizleme rengi (oyunda skin boyar)
ACCENT = (0.86, 0.24, 0.24, 1)
DARK = (0.24, 0.25, 0.29, 1)
METAL = (0.30, 0.31, 0.35, 1)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, roughness=0.45):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = roughness
    return mat


def finish(obj, name, mat, bevel=0.0, segments=3):
    obj.name = name
    obj.data.name = name
    obj.data.materials.append(mat)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.object.shade_smooth()
    return obj


def box(name, size, location, mat, bevel):
    bpy.ops.mesh.primitive_cube_add(size=1, location=location)
    obj = bpy.context.active_object
    obj.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(obj, name, mat, bevel)


def cylinder(name, radius, depth, location, rotation, mat, vertices=20, bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=vertices, location=location, rotation=rotation)
    return finish(bpy.context.active_object, name, mat, bevel)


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
    main = material("Main", MAIN)
    accent = material("Accent", ACCENT)
    dark = material("Dark", DARK, 0.7)
    metal = material("Metal", METAL, 0.35)

    # Gövde: tombul, kenarları yuvarlak (Blender: X genişlik, Y boy, Z yükseklik; ileri -Y)
    body = box("Body", (4.2, 5.2, 1.5), (0, 0, 1.55), main, 0.45)

    # Paletler: yuvarlak uçlu bant + 4 tekerlek (her yan tek nesne: az parça)
    for side, x in (("L", -2.55), ("R", 2.55)):
        pieces = [box(f"Band{side}", (1.3, 4.8, 1.5), (x, 0, 0.85), dark, 0.35)]
        for end in (-2.4, 2.4):
            pieces.append(cylinder(f"End{side}{end}", 0.75, 1.3, (x, end, 0.85), (0, math.radians(90), 0), dark, 20))
        for index in range(4):
            y = -1.8 + index * 1.2
            pieces.append(cylinder(f"Wheel{side}{index}", 0.52, 1.36, (x, y, 0.85), (0, math.radians(90), 0), metal, 16))
        join(pieces, f"Track{side}")

    # Kule: basık kubbe + üstte kapak
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.55, location=(0, 0.3, 2.45))
    dome = bpy.context.active_object
    dome.scale = (1.0, 1.0, 0.78)
    bpy.ops.object.transform_apply(scale=True)
    finish(dome, "Turret", main)
    cylinder("Hatch", 0.55, 0.22, (0, 0.55, 3.62), (0, 0, 0), accent, 18, 0.06)

    # Namlu: kalın tüp + ağız halkası (ileri -Y)
    barrel = cylinder("Barrel", 0.42, 3.4, (0, -2.3, 2.6), (math.radians(90), 0, 0), metal, 18, 0.05)
    muzzle = cylinder("Muzzle", 0.58, 0.5, (0, -4.05, 2.6), (math.radians(90), 0, 0), metal, 18, 0.08)
    join([barrel, muzzle], "Barrel")


def preview():
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in {e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items} else "BLENDER_EEVEE"
    scene.render.resolution_x = 900
    scene.render.resolution_y = 700
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"  # renkler soluklaşmasın (AgX/Filmic yıkıyordu)
    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.93, 0.95, 0.98, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.35
    bpy.ops.object.camera_add(location=(9.5, -11.5, 8.0))
    camera = bpy.context.active_object
    direction = camera.location.copy()
    direction.negate()
    direction.z += 1.6
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    camera.data.lens = 50
    scene.camera = camera
    for location, energy in (((6, -6, 10), 420), ((-8, -4, 6), 150), ((0, 8, 8), 160)):
        bpy.ops.object.light_add(type="AREA", location=location)
        light = bpy.context.active_object
        light.data.energy = energy
        light.data.size = 6
        direction = light.location.copy()
        direction.negate()
        light.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    # zemin gölgesi için düz yüzey
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    floor = bpy.context.active_object
    floor.data.materials.append(material("Floor", (0.85, 0.88, 0.93, 1), 0.9))
    floor.name = "PreviewFloor"
    scene.render.filepath = os.path.join(OUT, "tank_preview.png")
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(floor)


def export():
    bpy.ops.object.select_all(action="DESELECT")
    for name in ("Body", "TrackL", "TrackR", "Turret", "Hatch", "Barrel"):
        bpy.data.objects[name].select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT, "tank.fbx"),
        use_selection=True,
        apply_scale_options="FBX_SCALE_UNITS",
        axis_forward="-Z",
        axis_up="Y",
        mesh_smooth_type="FACE",
    )
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "tank.blend"))


clear()
build()
tris = 0
for obj in bpy.data.objects:
    if obj.type == "MESH":
        obj.data.calc_loop_triangles()
        tris += len(obj.data.loop_triangles)
print(f"[tank] triangles: {tris}")
preview()
export()
print(f"[tank] done -> {OUT}")
