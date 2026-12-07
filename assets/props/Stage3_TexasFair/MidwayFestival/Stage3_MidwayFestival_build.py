"""Build the additional Midway rides and dressing using the fair's art palette."""
from pathlib import Path
import math
import runpy

import bpy


HERE = Path(__file__).resolve().parent
ART = runpy.run_path(str(HERE.parent / "Stage3_TexasFair_build.py"))
district = ART["district"]
placement = ART["placement"]
box = ART["box"]
beam = ART["beam"]
column = ART["column"]
mesh = ART["mesh"]
gem = ART["gem"]
pennant_span = ART["pennant_span"]

BALLOON_COLORS = ("balloon_red", "balloon_blue", "balloon_gold", "flag_ivory")


def swing_ride(x, z):
    with district("MidwayRideSwing"), placement(x, z, .045, 18):
        column(0, 0, 0, 9.5, .46, "stone", 18)
        column(0, 0, .44, 1.1, 13.3, "roof_blue", 10)
        column(0, 0, .65, 2.05, 1.65, "maroon", 12)
        for i in range(12):
            angle = math.tau * i / 12
            turn = math.tau * (i + 1) / 12
            ax, az = math.cos(angle), math.sin(angle)
            bx, bz = math.cos(turn), math.sin(turn)
            mesh([(0, 0, 15.8), (8.4 * ax, 8.4 * az, 12.1), (8.4 * bx, 8.4 * bz, 12.1)],
                 [(0, 2, 1), (0, 1, 2)], ("flag_red", "flag_ivory")[i % 2])
            beam((8.4 * ax, 8.4 * az, 12.1), (8.4 * bx, 8.4 * bz, 12.1), .13, "gold", 5)
            gem(8.38 * ax, 8.38 * az, 11.94, .27, .27, .32, "festival_bulb")
            if i == 6:
                continue
            seat_y = 3.65 + (i % 3) * .25
            seat_x, seat_z = 6.55 * ax, 6.55 * az
            for side in (-1, 1):
                beam((6.0 * ax - az * side * .45, 6.0 * az + ax * side * .45, 12.24),
                     (seat_x - az * side * .45, seat_z + ax * side * .45, seat_y), .047, "iron", 4)
            box(seat_x, seat_z, seat_y, 1.14, .94, .23, ("teal", "gold", "brick")[i % 3])
            box(seat_x, seat_z - .34, seat_y + .17, 1.08, .18, .61, "cream")
        gem(0, 0, 15.9, 1.15, 1.15, 1.85, "gold")
        box(0, 0, 0, 3.5, 3.5, 2.3, None, "Solid")


def pirate_ship(x, z):
    with district("MidwayRideShip"), placement(x, z, .04, -13):
        box(0, 0, 0, 25, 11.2, .45, "stone")
        box(0, 0, 0, 23.0, 10.0, .45, None, "Solid")
        for side in (-1, 1):
            for foot in (-1, 1):
                beam((foot * 9, side * 4.5, .45), (0, side * 1.7, 14.0), .47, "roof_blue", 6)
                box(foot * 9, side * 4.5, .38, 1.5, 1.4, 1.0, "cream_dark")
            beam((0, side * 1.7, 13.8), (side * 5.0, side * 1.55, 3.7), .22, "steel", 6)
        beam((0, -2.4, 14), (0, 2.4, 14), .61, "gold", 8)
        stations = [(-10, 0, 3.7), (-7, 1.55, 2.95), (-3.6, 2.17, 2.24),
                    (3.5, 2.17, 2.57), (7.7, 1.53, 3.83), (10.9, 0, 5.23)]
        for (a, aw, ay), (b, bw, by) in zip(stations, stations[1:]):
            for side in (-1, 1):
                mesh([(a, aw * side, ay), (b, bw * side, by),
                      (b, bw * .55 * side, by - 1.03), (a, aw * .55 * side, ay - 1.03)],
                     [(0, 1, 2, 3), (3, 2, 1, 0)], "maroon")
                beam((a, aw * side, ay), (b, bw * side, by), .115, "gold", 5)
            mesh([(a, -aw, ay), (a, aw, ay), (b, bw, by), (b, -bw, by)],
                 [(0, 3, 2, 1)], "wood_dark")
        for i in range(7):
            seat = -5.3 + i * 1.7
            box(seat, 0, 2.9 + abs(seat) * .11, .29, 3.7, .22, "cream")
        gem(10.5, 0, 5.08, 1.65, 1.25, 1.28, "gold")
        box(0, 0, .45, 19, 4.6, 3.0, None, "Solid")


def balloons(x, z, height, phase):
    with district("MidwayFloatingBalloons"), placement(x, z, .12, phase * 35):
        for i, (dx, dz, rise) in enumerate(((-.57, .16, 0), (.62, .25, .48),
                                            (.10, -.48, 1.02), (.84, -.29, -.50))):
            top = height + rise
            mid = (dx * .4 - .18, dz * .5, top * .60)
            knot = (dx, dz, top - .56)
            beam((0, 0, .3), mid, .018, "wood_dark", 4)
            beam(mid, knot, .018, "wood_dark", 4)
            color = BALLOON_COLORS[(phase + i) % len(BALLOON_COLORS)]
            profile = [(-.56, .025), (-.37, .27), (-.04, .43), (.31, .38), (.51, .22), (.56, .012)]
            for (ay, ar), (by, br) in zip(profile, profile[1:]):
                beam((dx, dz, top + ay), (dx, dz, top + by), ar, color, 8, end_radius=br)


def torn_balloon(x, z, angle, color):
    with district("MidwayBalloonAftermath"), placement(x, z, .075, angle):
        silhouette = [(-.34, -.28, .012), (-.05, -.33, .021), (.25, -.30, .012),
                      (.47, -.13, .041), (.18, -.07, .018), (.39, .11, .065),
                      (.20, .12, .020), (.24, .32, .019), (-.10, .28, .028),
                      (-.35, .14, .019), (-.50, .045, .033)]
        vertices = [(0, 0, .053)] + silhouette
        faces = [(0, i, i % len(silhouette) + 1) for i in range(1, len(vertices))]
        mesh(vertices, faces + [tuple(reversed(face)) for face in faces], color)
        mesh([(-.09, -.22, .05), (.08, -.16, .063), (.18, -.21, .041)],
             [(0, 1, 2), (2, 1, 0)], "flag_ivory")
        mesh([(.42, -.12, .018), (.59, -.18, .024), (.66, -.27, .014), (.46, -.27, .022)],
             [(0, 1, 2, 3), (3, 2, 1, 0)], color)
        beam((-.48, .04, .035), (-.78, .19, .014), .013, "wood_dark", 4)
        beam((-.78, .19, .014), (-1.02, .08, .013), .013, "wood_dark", 4)
        beam((-1.02, .08, .013), (-1.24, .24, .013), .013, "wood_dark", 4)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    swing_ride(544, 182)
    pirate_ship(620, 302)
    for i, (x, z, h) in enumerate(((351, 154, 5.1), (472, 129, 5.8), (535, 169, 7.2),
                                   (553, 189, 6.3), (599, 299, 6.5), (635, 304, 8.1),
                                   (667, 280, 5.8), (707, 136, 6.4))):
        balloons(x, z, h, i)
    with district("MidwayRidePennants"):
        for i, (a, b) in enumerate((((529, 167), (554, 161)), ((548, 196), (570, 187)),
                                     ((603, 286), (634, 287)), ((602, 317), (639, 318)),
                                     ((348, 155), (375, 137)), ((680, 276), (699, 261)))):
            for x, z in (a, b):
                column(x, z, .04, .32, .35, "stone", 8)
                column(x, z, .38, .10, 6.8, "iron", 6)
            pennant_span((*a, 6.92), (*b, 7.12), ("flag_red", "flag_blue", "mustard")[i % 3], 920 + i)
    for i, (x, z) in enumerate(((365, 150), (391, 160), (484, 159), (531, 172), (549, 168),
                                 (559, 192), (572, 193), (597, 292), (603, 310), (637, 305),
                                 (647, 296), (666, 277), (710, 146), (702, 160))):
        torn_balloon(x, z, 23 + i * 77, BALLOON_COLORS[i % 3])
    materials = ART["material_library"]()
    art = bpy.data.collections.new("Midway festival scenery")
    proxies = bpy.data.collections.new("Godot collision proxies")
    bpy.context.scene.collection.children.link(art)
    bpy.context.scene.collection.children.link(proxies)
    for name, (vertices, faces, colors) in ART["BATCHES"].items():
        geometry = bpy.data.meshes.new(name)
        geometry.from_pydata(vertices, [], faces)
        assert not geometry.validate(clean_customdata=False), name
        slots = tuple(dict.fromkeys(colors))
        for material in slots:
            geometry.materials.append(materials[material])
        indices = {color: i for i, color in enumerate(slots)}
        geometry.polygons.foreach_set("material_index", [indices[color] for color in colors])
        if not name.startswith("Solid_"):
            layer = geometry.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
            for face, color in zip(geometry.polygons, colors):
                for loop in face.loop_indices:
                    layer.data[loop].color = materials[color].diffuse_color
        node = bpy.data.objects.new(name, geometry)
        (proxies if name.startswith("Solid_") else art).objects.link(node)
    bpy.context.scene.unit_settings.system = "METRIC"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.shading.color_type = "MATERIAL"
                area.spaces.active.region_3d.view_location = (536, -215, 0)
                area.spaces.active.region_3d.view_distance = 120
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    proxies.hide_viewport = True
    proxies.hide_render = True
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "Stage3_MidwayFestival.blend"))
    proxies.hide_viewport = False
    proxies.hide_render = False
    ART["bake_runtime_palette"](art.objects)
    path = HERE / "Stage3_MidwayFestival.glb"
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_vertex_color="NAME", export_vertex_color_name="FairTint",
                              export_all_vertex_colors=False)
    ART["pack_runtime_colors"](path)


if __name__ == "__main__":
    build()
