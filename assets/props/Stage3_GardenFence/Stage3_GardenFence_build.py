"""Build the Texas Fair's reusable three-metre garden fence panel."""
from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parent
NAME = "Stage3_GardenFence"
PALETTE = (
    ("Iron", (0.135, 0.166, 0.145, 1)),
    ("RaisedIron", (0.209, 0.243, 0.192, 1)),
    ("Sandstone", (0.50, 0.412, 0.286, 1)),
)
vertices, faces, colors = [], [], []


def ring(x, y, height, half_width, half_depth):
    return [(x-half_width, y-half_depth, height), (x+half_width, y-half_depth, height),
            (x+half_width, y+half_depth, height), (x-half_width, y+half_depth, height)]


def prism(x, y, bottom, top, lower, upper, color):
    start = len(vertices)
    vertices.extend(ring(x, y, bottom, *lower) + ring(x, y, top, *upper))
    for face in ((3,2,1,0), (4,5,6,7), (0,1,5,4), (1,2,6,5), (2,3,7,6), (3,0,4,7)):
        faces.append(tuple(start + i for i in face))
        colors.append(color)


def box(x, height, width, depth, thickness, color):
    half_size = (width * .5, depth * .5)
    prism(x, 0, height, height + thickness, half_size, half_size, color)


def build():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    box(-1.36, 0, .28, .37, .15, 2)
    box(-1.36, .15, .17, .19, 1.54, 0)
    box(-1.36, 1.67, .23, .25, .07, 1)
    prism(-1.36, 0, 1.74, 1.91, (.11, .115), (.028, .028), 1)
    for height in (.39, 1.29):
        box(0, height, 3, .082, .088, 0)
    for index in range(11):
        x = -1.08 + index * .235
        box(x, .21, .049, .058, 1.36, 0)
        prism(x, 0, 1.54, 1.63, (.023, .029), (.048, .031), 1)
        prism(x, 0, 1.63, 1.77, (.048, .031), (.008, .008), 1)

    mesh = bpy.data.meshes.new(NAME)
    mesh.from_pydata(vertices, [], faces)
    assert not mesh.validate(clean_customdata=False)
    mesh.update()
    fence = bpy.data.objects.new(NAME, mesh)
    bpy.context.collection.objects.link(fence)
    attribute = mesh.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    for name, color in PALETTE:
        material = bpy.data.materials.new(name)
        material.diffuse_color = color
        material.use_nodes = True
        material.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = color
        material.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = .84
        fence.data.materials.append(material)
    for face, index in zip(mesh.polygons, colors):
        face.material_index = index
        for loop_index in face.loop_indices:
            attribute.data[loop_index].color = PALETTE[index][1]
    bpy.context.view_layer.objects.active = fence
    fence.select_set(True)
    bpy.context.scene.unit_settings.system = "METRIC"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.shading.color_type = "MATERIAL"
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / f"{NAME}.blend"))
    bpy.ops.export_scene.gltf(filepath=str(ROOT / f"{NAME}.glb"), export_format="GLB",
                              use_selection=True, export_vertex_color="NONE")


if __name__ == "__main__":
    build()
