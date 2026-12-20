"""Blender 5.2 --background --factory-startup --python export_runtime.py -- <staging folder>"""
from pathlib import Path
import sys
import bpy


def pigment(mesh):
    # Convert viewport palette to the vertex pigment used by EnemyInk.
    color = mesh.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="CORNER")
    for face in mesh.polygons:
        rgba = mesh.materials[face.material_index].diffuse_color
        for i in face.loop_indices:
            color.data[i].color = rgba
    mesh.materials.clear()
    mesh.materials.append(bpy.data.materials.new(mesh.name))
    mesh.materials[0].diffuse_color = (1, 1, 1, 1)


def export(path):
    path.mkdir(exist_ok=True, parents=True)
    bpy.ops.wm.open_mainfile(filepath=str(Path(__file__).with_name("Stage3_PopLote.blend")))
    body = bpy.data.objects["PopLote"]
    popcorn = bpy.data.meshes["Popcorn"]
    pigment(body.data)
    pigment(popcorn)
    piece = bpy.data.objects.new("Popcorn", popcorn)
    bpy.context.scene.collection.objects.link(piece)
    bpy.ops.object.select_all(action="DESELECT")
    piece.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(path / "Popcorn.glb"), export_format="GLB", use_selection=True,
        export_vertex_color="ACTIVE", export_animations=False, export_yup=True,
    )
    bpy.data.objects.remove(piece, do_unlink=True)
    bpy.context.scene.frame_set(1)
    rig = bpy.data.objects["PopLote Rig"]
    rig.animation_data.action = bpy.data.actions["Shake"]
    bpy.ops.export_scene.gltf(
        filepath=str(path / "PopLote.glb"), export_format="GLB", export_vertex_color="ACTIVE",
        export_animations=True, export_animation_mode="ACTIONS", export_frame_range=True,
        export_force_sampling=True, export_yup=True, export_optimize_animation_size=False,
    )


if __name__ == "__main__":
    if not bpy.app.background:
        raise SystemExit("Use --background --factory-startup")
    export(Path(sys.argv[-1]).resolve())
