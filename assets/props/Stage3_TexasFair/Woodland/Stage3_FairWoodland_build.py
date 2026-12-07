"""Build palette-compatible close, middle, and distant fair-tree meshes."""
from pathlib import Path
import math
import runpy

import bpy


ROOT = Path(__file__).resolve().parent
art = runpy.run_path(str(ROOT.parent / "Stage3_TexasFair_build.py"))
beam = art["beam"]
mesh = art["mesh"]


def crown(x, z, y, width, depth, height, turn):
    sides = 5
    vertices = [(x - width * .15, z, y - height * .56)]
    for level, spread in ((-.24, .69), (.11, 1.0), (.37, .56)):
        for i in range(sides):
            angle = turn + math.tau * i / sides
            wobble = 1.0 + .12 * math.cos(angle * 3 + turn)
            vertices.append((x + width * math.cos(angle) * spread * wobble,
                             z + depth * math.sin(angle) * spread * wobble,
                             y + height * (level + .055 * math.cos(angle * 2))))
    vertices.append((x + width * .21, z - depth * .14, y + height * .58))
    for i in range(sides):
        a, b = i + 1, (i + 1) % sides + 1
        mesh(vertices, [(0, a, b), (a, a + 5, b + 5, b)], "leaf_dark" if i % 2 else "leaf")
        mesh(vertices, [(a + 5, a + 10, b + 10, b + 5), (a + 10, 16, b + 10)],
             "leaf_light" if i % 3 else "leaf")


def model(name, variant, lod):
    with art["district"](name):
        if lod == 0:
            x, z = (0, 0) if variant == 0 else (6, 1)
            art["RNG"].seed(2894 + variant * 47)
            state = art["RNG"].getstate()
            height = art["RNG"].uniform(6, 10)
            art["RNG"].setstate(state)
            with art["placement"](-x, -z):
                art["tree"](x, z)
            vertices, faces, colors = art["BATCHES"][name]
            art["BATCHES"][name] = ([tuple(value / height for value in point)
                                      for point in vertices], faces, colors)
            return
        lean = .12 if variant == 0 else .06
        beam((0, 0, -.012), (lean, .02, 1.79), .067, "wood_dark", 4, end_radius=.026)
        if lod == 1:
            spread = .36 if variant == 0 else .27
            crown(-.08, -.12, 1.52, spread, spread * .89, .84, 1.1)
            crown(lean + .11, .12, 1.92, spread * .82, spread, .91, 2.0)
        else:
            spread = .38 if variant == 0 else .29
            crown(lean, 0, 1.71, spread, spread * .97, 1.15, .8)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for variant in range(2):
        for lod in range(3):
            model(f"FairTree{variant}LOD{lod}", variant, lod)
    with art["district"]("MidwayTreePlanter"):
        art["disk"](0, 0, .165, 2.04, 2.04, "dirt", 10)
        for index in range(10):
            a, b = (index + .5) * math.tau / 10, (index + 1.5) * math.tau / 10
            segment = [(r * math.cos(t), r * math.sin(t), y)
                       for r, y in ((2.24, .025), (2.14, .19), (1.98, .19), (1.97, .12))
                       for t in (a, b)]
            mesh(segment, [(0, 2, 3, 1), (2, 4, 5, 3), (4, 6, 7, 5)], "stone")
    materials = art["material_library"]()
    collection = bpy.data.collections.new("Fair tree LODs")
    bpy.context.scene.collection.children.link(collection)
    for name, (vertices, faces, colors) in art["BATCHES"].items():
        geometry = bpy.data.meshes.new(name)
        geometry.from_pydata(vertices, [], faces)
        assert not geometry.validate(clean_customdata=False), name
        slots = tuple(dict.fromkeys(colors))
        for material in slots:
            geometry.materials.append(materials[material])
        indices = {color: index for index, color in enumerate(slots)}
        geometry.polygons.foreach_set("material_index", [indices[color] for color in colors])
        layer = geometry.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
        for face, color in zip(geometry.polygons, colors):
            for loop in face.loop_indices:
                layer.data[loop].color = materials[color].diffuse_color
        obj = bpy.data.objects.new(name, geometry)
        collection.objects.link(obj)
        # Arrange the editable file as a lineup while keeping each GLB pivot at its root.
        if name.startswith("FairTree"):
            obj.location.x = int(name[8]) * 3.4
            obj.location.y = int(name[-1]) * 2.7
        else:
            obj.location.x = 7
    bpy.context.scene.unit_settings.system = "METRIC"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.shading.color_type = "MATERIAL"
                area.spaces.active.region_3d.view_location = (1.7, 2.7, 1)
                area.spaces.active.region_3d.view_distance = 9.5
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"Stage3_FairWoodland.blend"))
    for node in collection.objects:
        node.location = (0, 0, 0)
    art["bake_runtime_palette"](collection.objects)
    path = ROOT/"Stage3_FairWoodland.glb"
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_vertex_color="NAME", export_vertex_color_name="FairTint",
                              export_all_vertex_colors=False)
    art["pack_runtime_colors"](path)


if __name__ == "__main__":
    build()
