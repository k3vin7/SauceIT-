"""Export the approved human meshes for Tomatina's town and cutscenes.

Run with Blender 5.2 in background mode and factory startup. Rebuild the
approved Texas Fair appearances and ground poses with rounder silhouettes
for Tomatina. The Texas Fair assets supply the palette and variant list.
"""
import importlib.util
import sys
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parents[1] / "props" / "Stage3_TexasFair" / "Stage3_TexasFair.blend"
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("fair", SOURCE.with_name("Stage3_TexasFair_build.py"))
fair = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fair)
GROUND_POSES = ("Supine","Prone","Curled","Slumped","Twisted","Sprawled")


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.file_preview_type = "NONE"
with bpy.data.libraries.load(str(SOURCE), link=False) as (available, target):
    variants = [name.split("_") for name in available.meshes
                if name.split("_")[0] in fair.GUEST_ROLES and name.split("_")[1] in GROUND_POSES]
    target.materials = [name for name in available.materials if name in fair.PALETTE]
materials = {material.name: material for material in target.materials}
assert len(variants) >= 100
assert {role for role, _, _ in variants} == set(fair.GUEST_ROLES)
for role, pose, look in variants:
    mesh = fair.build_guest_variant(role, fair.GUEST_POSES.index(pose), int(look) - 1, materials)
    factor = (.69 if mesh.name.endswith("_2") else .64) if role in ("Boy","Girl") else 1.0
    floor = min(vertex.co.z for vertex in mesh.vertices)
    for vertex in mesh.vertices:
        vertex.co.x *= .92 * factor
        vertex.co.y *= 1.12 * factor
        vertex.co.z = .002 + (vertex.co.z - floor) * .93 * factor
    mesh.update()
    model = bpy.data.objects.new("Fallen"+mesh.name, mesh)
    bpy.context.scene.collection.objects.link(model)
bpy.ops.export_scene.gltf(filepath=str(HERE / "Stage2_FestivalGuest_Fallen.glb"),
                          export_animations=False, export_vertex_color="NONE")
print("TOMATINA FACES", len(variants), "ground pose and appearance combinations")
