"""Build the central refuge's field kitchen and canned rations."""
from pathlib import Path
import math
import random
import runpy

import bpy

ROOT = Path(__file__).resolve().parent
ART = runpy.run_path(str(ROOT.parent / "Stage3_TexasFair_build.py"))
box, beam, mesh, disk, column = (ART[name] for name in ("box", "beam", "mesh", "disk", "column"))
district, placement = ART["district"], ART["placement"]
# Shorten just the straight wall. The lip, grips, contents and ladle move
# together with the rim, without flattening the bottom or the handles.
POT_RIM_HEIGHT = 1.50
POT_EXTENSION = POT_RIM_HEIGHT - 1.917
POT_WIDTH_SCALE = .82
POT_MESHES = {"Stockpot", "StewSurface", "StewGarnish"}
ART["PALETTE"].update({
    "kitchen_stainless": "b6bcb9", "kitchen_rim": "e2e3d9",
    "kitchen_shadow": "929b99", "kitchen_broth": "b46330",
    "kitchen_carrot": "d98836", "kitchen_potato": "dbb279",
    "kitchen_meat": "713f2f", "kitchen_herb": "697750",
})


def shell(profile, colors, sides):
    vertices = [(r * math.cos(i * math.tau / sides), r * math.sin(i * math.tau / sides), y)
                for y, r in profile for i in range(sides)]
    for row, color in enumerate(colors):
        for i in range(sides):
            start, following = row * sides + i, row * sides + (i + 1) % sides
            face_color = "kitchen_shadow" if color == "kitchen_stainless" and i in (2, 3, 10) else color
            mesh(vertices, [(start, start + sides, following + sides, following)], face_color)


def stockpot():
    with district("Stockpot"):
        shell(((0, .87), (.07, .93), (.19, .965), (1.77 + POT_EXTENSION, .965),
               (1.84 + POT_EXTENSION, .994), (1.91 + POT_EXTENSION, .994),
               (1.917 + POT_EXTENSION, .915), (1.87 + POT_EXTENSION, .885),
               (1.64 + POT_EXTENSION, .855)),
              ("kitchen_shadow", "kitchen_stainless", "kitchen_stainless", "kitchen_stainless",
               "kitchen_rim", "kitchen_rim", "kitchen_stainless", "kitchen_shadow"), 16)
        with placement(0, 0, POT_EXTENSION, 0):
            for side in (-1, 1):
                for z in (-.31, .31):
                    beam((side * .91, z, 1.63), (side * 1.23, z, 1.67), .067, "kitchen_stainless", 6)
                beam((side * 1.23, -.31, 1.67), (side * 1.23, .31, 1.67), .072, "iron", 6)
        # The lid leans against the side, with its lower edge resting on the floor.
        with placement(-1.04, -.55, -.23, -18):
            beam((-.19, 0, .82), (.07, 0, 1.04), .77, "kitchen_rim", 14, end_radius=.73)
            beam((.21, -.18, 1.07), (.21, .18, 1.07), .06, "iron", 6)
        # Ladle bowl sits in the stew; the wooden handle rests on the rim.
        with placement(0, 0, POT_EXTENSION, 0):
            disk(.26, -.35, 1.75, .17, .18, "kitchen_shadow", 10)
            beam((.25, -.34, 1.76), (.62, -.79, 1.99), .028, "kitchen_stainless", 6)
            beam((.62, -.79, 1.99), (.89, -1.16, 2.18), .051, "wood_dark", 6)
    with district("StewSurface"):
        disk(0, 0, 1.722 + POT_EXTENSION, .879, .879, "kitchen_broth", 16)
    with district("StewGarnish"):
        rng = random.Random(713)
        for index in range(34):
            angle = rng.uniform(0, math.tau)
            radius = math.sqrt(rng.random()) * .79
            x, z = radius * math.cos(angle), radius * math.sin(angle)
            if .04 < x < .55 and -.68 < z < -.28:
                continue
            with placement(x, z, 1.716 + POT_EXTENSION, rng.randrange(360)):
                side = rng.uniform(.046, .114)
                color = ("kitchen_carrot", "kitchen_potato", "kitchen_meat", "kitchen_herb")[index % 4]
                box(0, 0, 0, side, side * .72, side * .30, color)


def tin(x, z, y, label, turn):
    with placement(x, z, y, turn):
        shell(((0, .121), (.026, .126), (.252, .126), (.271, .123)),
              ("kitchen_rim", label, "kitchen_rim"), 10)
        disk(0, 0, .271, .123, .123, "kitchen_stainless", 10)
        column(0, 0, .271, .086, .005, "kitchen_shadow", 10)
        disk(.024, -.027, .282, .029, .049, "kitchen_rim", 8)
        box(0, .123, .077, .112, .018, .125, "chalk")
        box(0, .133, .11, .08, .009, .036,
            {"brick": "maroon", "teal": "lawn_dark", "mustard": "wood_dark"}.get(label, "brick"))


def rations():
    with district("CannedRations"):
        labels = ("brick", "teal", "mustard")
        for row in range(2):
            for index in range(6 - row):
                x, z = -1.45 + index * .36 + row * .09, .13 + row * .29
                tin(x, z, 0, labels[(index // 2 + row) % 3], (index * 13 + row * 16) % 70 - 25)
                if index in (1, 2, 4) and row == 0:
                    tin(x, z, .285, labels[index % 3], -8)
        box(1.37, -.06, .12, .96, .62, .21, "box")
        for i in range(3):
            tin(1.04 + i * .30, -.058, .34, labels[i], -19 + i * 14)
        for edge in (-1, 1):
            box(1.37 + edge * .44, -.06, .29, .07, .65, .27, "cream_dark")
            box(1.37, -.06 + edge * .29, .29, .95, .058, .27, "box")
    with district("ServingTrays"):
        for index in range(3):
            with placement(-.91 + index * .86, .06, 0, 3 - index * 7):
                for level in range(3 - index):
                    box(0, 0, .036 * level, .64, .46, .03, "kitchen_shadow")
                y = .036 * (2 - index) + .03
                box(0, 0, y, .68, .49, .04, "kitchen_stainless")
                for side in (-1, 1):
                    box(side * .322, 0, y + .04, .034, .47, .027, "kitchen_rim")
                    box(0, side * .23, y + .04, .64, .034, .027, "kitchen_rim")
                box(.09, 0, y + .05, .028, .43, .035, "kitchen_rim")
                box(.209, 0, y + .05, .22, .024, .031, "kitchen_rim")


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Used by one printed label and kept in the same palette as the existing fair.
    ART["PALETTE"]["lawn_dark"] = "485e46"
    stockpot()
    rations()
    materials = ART["material_library"]()
    models = bpy.data.collections.new("Refuge ration station")
    bpy.context.scene.collection.children.link(models)
    for name, (vertices, faces, colors) in ART["BATCHES"].items():
        if name in POT_MESHES:
            vertices = [(x * POT_WIDTH_SCALE, y * POT_WIDTH_SCALE, z) for x, y, z in vertices]
        geometry = bpy.data.meshes.new(name)
        geometry.from_pydata(vertices, [], faces)
        assert not geometry.validate(clean_customdata=False), name
        slots = tuple(dict.fromkeys(colors))
        for material in slots:
            geometry.materials.append(materials[material])
        indices = {color: i for i, color in enumerate(slots)}
        geometry.polygons.foreach_set("material_index", [indices[color] for color in colors])
        layer = geometry.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
        for face, color in zip(geometry.polygons, colors):
            for index in face.loop_indices:
                layer.data[index].color = materials[color].diffuse_color
        model = bpy.data.objects.new(name, geometry)
        models.objects.link(model)
        if name in ("CannedRations", "ServingTrays"):
            model.location.x = 3.8 if name == "CannedRations" else 7.1
    bpy.context.scene.unit_settings.system = "METRIC"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.shading.color_type = "MATERIAL"
                area.spaces.active.region_3d.view_location = (2.6, 0, .9)
                area.spaces.active.region_3d.view_distance = 10.5
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "Stage3_RationStation.blend"))
    for model in models.objects:
        model.location = (0, 0, 0)
    ART["bake_runtime_palette"](models.objects)
    path = ROOT / "Stage3_RationStation.glb"
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_vertex_color="NAME", export_vertex_color_name="FairTint",
                              export_all_vertex_colors=False)
    ART["pack_runtime_colors"](path)


if __name__ == "__main__":
    build()
