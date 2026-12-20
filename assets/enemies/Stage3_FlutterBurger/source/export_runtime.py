"""Blender --background --factory-startup --python export_runtime.py -- <staging folder>"""
from pathlib import Path
import sys

import bpy


def export(name, output):
    src = Path(__file__).resolve().parent / f"Stage3_{name}" / f"Stage3_{name}.blend"
    bpy.ops.wm.open_mainfile(filepath=str(src))
    body = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    mesh = body.data
    # One surface for the entire skinned burger. Keep hard palette boundaries.
    color = mesh.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="CORNER")
    for face in mesh.polygons:
        pigment = mesh.materials[face.material_index].diffuse_color
        for loop in face.loop_indices:
            color.data[loop].color = pigment
    mesh.materials.clear()
    mesh.materials.append(bpy.data.materials.new("Burger"))
    mesh.materials[0].diffuse_color = (1, 1, 1, 1)
    bpy.ops.export_scene.gltf(
        filepath=str(output / f"{name}.glb"), export_format="GLB",
        export_vertex_color="ACTIVE", export_animations=True, export_animation_mode="ACTIONS",
        export_frame_range=True, export_force_sampling=True, export_yup=True,
    )


for variant in ("Flap", "Flip", "Flop"):
    export(variant, Path(sys.argv[-1]))
