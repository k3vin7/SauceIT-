"""Export the Texas Fair roster from the saved Blender file into one batched GLB."""

from pathlib import Path

import bpy
from mathutils import Matrix, Vector


scene = bpy.context.scene
sources = list(scene.collection.children)
depsgraph = bpy.context.evaluated_depsgraph_get()
output = bpy.data.collections.new("Runtime")
scene.collection.children.link(output)
pigment = bpy.data.materials.new("FairEnemyPigment")
pigment.use_nodes = True
shader = next(node for node in pigment.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
colors = pigment.node_tree.nodes.new("ShaderNodeVertexColor")
colors.layer_name = "Pigment"
pigment.node_tree.links.new(colors.outputs["Color"], shader.inputs["Base Color"])

for collection in sources:
    yaw = 122 if collection.name == "PicklePump" else 180
    rotate = Matrix.Rotation(yaw * 3.141592653589793 / 180, 3, "Z")
    vertices, polygons, normals, corner_colors = [], [], [], []
    for original in collection.objects:
        if original.type != "MESH":
            continue
        evaluated = original.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        mesh.calc_loop_triangles()
        normal_transform = rotate @ evaluated.matrix_world.to_3x3().inverted().transposed()
        start = len(vertices)
        vertices.extend(rotate @ (evaluated.matrix_world @ vertex.co) for vertex in mesh.vertices)
        for triangle in mesh.loop_triangles:
            polygons.append(tuple(start + index for index in triangle.vertices))
            tint = mesh.materials[triangle.material_index].diffuse_color
            for loop in triangle.loops:
                normals.append((normal_transform @ mesh.corner_normals[loop].vector).normalized())
                corner_colors.append(tint[:])
        evaluated.to_mesh_clear()
    low = Vector(tuple(min(v[i] for v in vertices) for i in range(3)))
    high = Vector(tuple(max(v[i] for v in vertices) for i in range(3)))
    origin = (low + high) * .5
    origin.z = low.z
    baked = bpy.data.meshes.new(collection.name)
    baked.from_pydata([v-origin for v in vertices], [], polygons)
    baked.update()
    attribute = baked.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="CORNER")
    for entry, color in zip(attribute.data, corner_colors):
        entry.color = color
    for face in baked.polygons:
        face.use_smooth = True
    baked.normals_split_custom_set(normals)
    baked.materials.append(pigment)
    entity = bpy.data.objects.new(collection.name, baked)
    output.objects.link(entity)

bpy.ops.object.select_all(action="DESELECT")
for entity in output.objects:
    entity.select_set(True)
assert len(output.objects) == 11
bpy.ops.export_scene.gltf(
    filepath=str(Path(__file__).resolve().with_name("TexasFairEnemies.glb")),
    export_format="GLB", use_selection=True, export_animations=False,
    export_vertex_color="MATERIAL",
)
