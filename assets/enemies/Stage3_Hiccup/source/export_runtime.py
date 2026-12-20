"""Blender 5.2 --background --factory-startup --python export_runtime.py -- <staging folder>"""
from pathlib import Path
import sys

import bpy
from mathutils import Matrix
from mathutils.bvhtree import BVHTree


def export_projectile(body, rig, path):
    """Extract just the payload at its authored flight size, centred on its pivot."""
    scene = bpy.context.scene
    scene.frame_set(rig["initial_release_frame"])
    pivot = rig.pose.bones["Dollop"]
    scale = pivot.scale.x
    assert scale > 1 and pivot.scale.y == scale and pivot.scale.z == scale
    group = body.vertex_groups[pivot.name].index
    indices = [v.index for v in body.data.vertices if any(g.group == group for g in v.groups)]
    lookup = {index: i for i, index in enumerate(indices)}
    # The rig rotates by PI in Godot. Bake the same yaw into the static projectile.
    transform = Matrix.Diagonal((-scale, -scale, scale, 1.0)) @ Matrix.Translation(-pivot.bone.head_local)
    positions = [transform @ body.data.vertices[i].co for i in indices]
    faces = [f for f in body.data.polygons if f.vertices[0] in lookup]
    mesh = bpy.data.meshes.new("Chili")
    mesh.from_pydata(positions, [], [[lookup[i] for i in f.vertices] for f in faces])
    mesh.materials.append(body.data.materials[0])
    color = mesh.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="CORNER")
    source = body.data.color_attributes["Pigment"]
    for old, new in zip(faces, mesh.polygons):
        for src, dst in zip(old.loop_indices, new.loop_indices):
            color.data[dst].color = source.data[src].color
    # The live splash compresses the sauce vertically. Store each topping's
    # exposed height in U to retain its thickness without moving its base.
    base_faces = []
    for face in mesh.polygons:
        red, green, *_ = color.data[face.loop_start].color
        if red >= .4 and green < .18:
            base_faces.append(tuple(face.vertices))
    sauce = BVHTree.FromPolygons(positions, base_faces)
    height = mesh.uv_layers.new(name="Relief")
    exposed = {}
    for loop in mesh.loops:
        index = loop.vertex_index
        if index not in exposed:
            x, y, z = positions[index]
            top = sauce.ray_cast((x, y, 1.), (0., 0., -1.))[0]
            exposed[index] = min(.045, max(0., z - top.z)) if top else 0.
        height.data[loop.index].uv = (exposed[index], 0.)
    assert not mesh.validate()
    pellet = bpy.data.objects.new("Chili", mesh)
    scene.collection.objects.link(pellet)
    bpy.ops.object.select_all(action="DESELECT")
    pellet.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(path / "Chili.glb"), export_format="GLB", use_selection=True,
        export_vertex_color="ACTIVE", export_animations=False, export_yup=True,
    )
    bpy.data.objects.remove(pellet, do_unlink=True)


def export(path):
    path.mkdir(exist_ok=True, parents=True)
    bpy.ops.wm.open_mainfile(filepath=str(Path(__file__).with_name("Stage3_Hiccup_v3.blend")))
    rig = bpy.data.objects["Hiccup"]
    body = bpy.data.objects["Chili Dog"]
    mesh = body.data
    # One surface with linear corner colours, matching the Texas burger palette workflow.
    pigment = mesh.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="CORNER")
    for face in mesh.polygons:
        color = mesh.materials[face.material_index].diffuse_color
        for loop in face.loop_indices:
            pigment.data[loop].color = color
    mesh.materials.clear()
    mesh.materials.append(bpy.data.materials.new("ChiliDog"))
    mesh.materials[0].diffuse_color = (1, 1, 1, 1)
    export_projectile(body, rig, path)
    bpy.context.scene.frame_set(1)
    rig.animation_data.action = bpy.data.actions["01 Waddle"]
    bpy.data.actions.remove(bpy.data.actions["03 Full take"])
    bpy.data.actions["01 Waddle"].name = "Waddle"
    bpy.data.actions["02 Chili lob"].name = "ChiliLob"
    bpy.ops.export_scene.gltf(
        filepath=str(path / "Hiccup.glb"), export_format="GLB", export_vertex_color="ACTIVE",
        export_animations=True, export_animation_mode="ACTIONS", export_frame_range=True,
        export_force_sampling=True, export_yup=True, export_optimize_animation_size=False,
    )


if __name__ == "__main__":
    export(Path(sys.argv[-1]).resolve())
