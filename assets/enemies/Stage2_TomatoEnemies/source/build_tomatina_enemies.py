"""Build the editable rigs and Godot GLBs with Blender 5.2.

blender --background --factory-startup --python-exit-code 1 --python build_tomatina_enemies.py

The supplied sheet sets the silhouettes. Slime Rancher 2's published 3D
material is a reference for elastic mass. The described head-bomb sequence
in Splatoon 3's Salmonid Field Guide informs the wind-up/release/recovery
beats. The low planted pull and ground-level ball handoff are original poses.
https://www.playstation.com/en-us/games/slime-rancher-2/
https://splatoonwiki.org/wiki/Steelhead
"""

from math import atan2, cos, exp, pi, sin, tau
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector


SOURCE = Path(__file__).resolve().parent
EXPORT = SOURCE.parent
FPS = 30
RED = "f63819"
SCARLET = "fb4924"
RIPE = "ec3014"
BROW = "502018"
IVORY = "fff0c7"
BLACK = "271214"
GREEN = "55ad26"
GOLD = "dca027"

# Height, half-width, front depth, back depth. Kept in unit-radius metres.
GRUNT = [(0.025, .46, .44, .54), (.10, .80, .70, .92), (.26, .98, .86, 1.10),
         (.45, 1.01, .96, 1.04), (.68, .96, .94, .94), (.91, .84, .81, .79),
         (1.10, .65, .63, .62), (1.23, .36, .34, .34), (1.26, 0, 0, 0)]
OVERRIPE = GRUNT[:3] + [(.43, .95, .93, 1.02), (.73, 1.0, .98, 1.0),
                       (.99, .96, .92, .92), (1.21, .83, .81, .80),
                       (1.36, .60, .57, .58), (1.43, .37, .37, .37),
                       (1.39, .21, .21, .21), (1.35, 0, 0, 0)]
BRUTE = [(.05, .43, .45, .47), (.17, .68, .66, .72), (.39, .91, .86, .91),
         (.68, .98, .94, 1.02), (.94, .96, .99, 1.05), (1.19, .88, .90, .98),
         (1.43, .76, .75, .82), (1.62, .54, .54, .59), (1.72, .28, .30, .34),
         (1.76, 0, 0, 0)]
BARREL = [(0, .76, .76, .76), (.055, .84, .84, .84), (.30, .88, .88, .88),
          (.85, .94, .94, .94), (1.42, .96, .96, .96), (1.75, .94, .94, .94),
          (1.82, .87, .87, .87)]
FRUIT_SEAT = (0, 0, 2.365)


def linear_rgb(hex_color, shade=1):
    values = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((v + .055) / 1.055) ** 2.4 * shade if v > .04045
                 else v / 12.92 * shade for v in values) + (1.0,)


def set_piece(obj, bone, color):
    obj["bone"] = bone
    obj.color = linear_rgb(color)
    tint = obj.data.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="POINT")
    for vertex in tint.data:
        vertex.color = obj.color
    return obj


def surface_point(ring, angle, lobes=0):
    z, width, front, back = ring
    wave = 1 + lobes * cos(angle * 5 + z * 2)
    depth = front if cos(angle) >= 0 else back
    return Vector((sin(angle) * width * wave, cos(angle) * depth * wave, z))


def ring_mesh(name, rings, bone, color, sides=24, lobes=0, bands=None):
    # Clockwise when viewed from above. Reverse the top and side winding.
    verts = [surface_point(ring, i * tau / sides, lobes) for ring in rings for i in range(sides)]
    faces = [tuple(range(sides))]
    for row in range(len(rings) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            a = row * sides
            faces.append((a + j, a + i, a + i + sides, a + j + sides))
    faces.append(tuple(reversed(range(len(verts) - sides, len(verts)))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    set_piece(obj, bone, color)
    if bands:
        for i, pigment in enumerate(mesh.color_attributes["Pigment"].data):
            pigment.color = linear_rgb(bands[(i % sides) // 2 % len(bands)])
    return obj


def blob(name, at, size, bone, color, tilt=0, length=0, segments=12, rings=8):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings)
    obj = bpy.context.object
    obj.name = name
    transform = Matrix.Rotation(tilt, 3, "Y") @ Matrix.Diagonal(Vector(size))
    transform = Matrix.Rotation(length, 3, "X") @ transform
    for vertex in obj.data.vertices:
        vertex.co = Vector(at) + transform @ vertex.co
    return set_piece(obj, bone, color)


def link(name, start, end, width, bone, color, segments=12, rings=8):
    a, b = Vector(start), Vector(end)
    obj = blob(name, (0, 0, 0), (width, width * .90, (b - a).length / 2 + width * .65),
               bone, color, segments=segments, rings=rings)
    basis = (b - a).to_track_quat("Z", "Y").to_matrix()
    for vertex in obj.data.vertices:
        vertex.co = (a + b) / 2 + basis @ vertex.co
    return obj


def leaf_crown(center, size, bone, color, curled=False, style=""):
    x, y, z = center
    leaves, twist, lift = GRUNT_STYLES.get(style, (5, .18, 0))
    for i in range(leaves):
        angle = i * tau / leaves + twist
        points = [(-.11, -.13, -.025), (.11, -.13, -.025), (.18, .20, .015),
                  (.095, .52, -.09), (0, .67, -.14), (-.115, .44, -.055),
                  (-.16, .17, .03), (0, .22, .115)]
        if curled:
            points = [(u * 1.24, v * 1.09, h + .06 * sin(7 * v) + (.085 if i % 2 and v > .6 else 0))
                      for u, v, h in points]
            if style:
                points = [(u * (5 / leaves), v, h + lift * max(v, 0) ** 2) for u, v, h in points]
        verts = [(x + size * (u * cos(angle) - v * sin(angle)),
                  y + size * (u * sin(angle) + v * cos(angle)), z + size * h)
                 for u, v, h in points]
        verts += [(a, b, c - .06 * size) for a, b, c in verts[:7]]
        faces = [(j, (j + 1) % 7, 7) for j in range(7)]
        faces += [(j + 8, (j + 1) % 7 + 8, (j + 1) % 7, j) for j in range(7)]
        faces.append(tuple(reversed(range(8, 15))))
        mesh = bpy.data.meshes.new("CalyxLeaf")
        mesh.from_pydata(verts, [], faces)
        mesh.update()
        obj = bpy.data.objects.new("CalyxLeaf", mesh)
        bpy.context.collection.objects.link(obj)
        set_piece(obj, bone, color)
    if curled:
        offsets = [(-.07, 0, .12), (.07, .01, .113), (.18, .038, .093),
                   (.27, .105, .082), (.34, .20, .06), (.36, .235, .023)]
        if style == "TomatoGruntFan":
            offsets = [(-.07, 0, .12), (.09, 0, .11), (.17, -.14, .09), (.19, -.33, .042)]
        elif style == "TomatoGruntRibbed":
            link("Fork", (0, 0, z + .09), (-.21, .03, z + .26), .072, bone, color)
        stem = ring_mesh("BentStem", [(z + h, r, r, r) for h, _, r in offsets],
                         bone, color, sides=9)
        for v in stem.data.vertices:
            v.co.x += offsets[v.index // 9][1]
        stem.data.update()
        return
    link("BentStem", (x, y, z - .06 * size), (x + .11 * size, y - .12 * size, z + .34 * size),
         size * .10, bone, color)


# Per-eye opening, outer corner rise, pupil size and horizontal glance.
EXPRESSIONS = {
    "": ((.78, .80), (.43, .43), .43, 0),
    "TomatoGruntFan": ((.65, .66), (.23, .23), .39, .05),
    "TomatoGruntPlum": ((.97, .87), (.31, .44), .45, -.06),
    "TomatoGruntLean": ((.64, 1.0), (.37, .08), .40, .13),
    "TomatoGruntRibbed": ((.74, .72), (.53, .53), .35, 0),
    "ripe": ((1.13, .99), (-.24, -.09), .29, .08),
    "brute": ((.58, .70), (.48, .43), .36, 0),
    "bowler": ((.55, .96), (.15, .34), .41, -.17),
}


def face(z, depth, bone="Head", wide=1.0, sizes=(.205, .225), expression=""):
    openings, rises, pupil, glance = EXPRESSIONS[expression]
    for i, side in enumerate((-1, 1)):
        x = side * .32 * wide
        y = depth - (0.03 if side == 1 else 0)
        h = z + (.035 if expression == "brute" and side == 1 else 0)
        s = sizes[i]
        opening, rise = openings[i], rises[i]
        startled = expression == "ripe"
        width = .97 if startled else 1.09
        for name, rim, color in [("Seat", .115, BROW), ("Eye", 0, IVORY)]:
            eye = blob(name, (x, y - .023 - .25 * rim, h),
                       (s * (width + rim), s * .62, s * (opening + rim)), bone, color, segments=16)
            for v in eye.data.vertices:
                # Tilt the lid more than the lower cheek, preserving a curved lower edge.
                top = max(0, (v.co.z - h) / s)
                v.co.z += side * (v.co.x - x) * rise * (.42 + .46 * top)
                if not startled:
                    v.co.z -= s * .32 * top ** 2
            eye.data.update()
        px = x + s * (glance - side * (.12 if startled else .24))
        ph = h - s * (.16 if not startled else .055)
        py = y - .023 + s * .545
        blob("Iris", (px, py, ph), (s * pupil, s * .219, s * pupil * 1.12), bone, BLACK)
        blob("Glint", (px + s * pupil * .30, py + s * .185, ph + s * pupil * .38),
             (s * .101, s * .074, s * .11), bone, "fff9da", segments=8, rings=5)
        thick = .38 if expression == "brute" else (.18 if startled else .25)
        level = opening * (.98 if startled else .61)
        brow = blob("Brow", (x, y + .067, h + s * level),
                    (s * 1.14, s * .39, s * thick), bone, BROW)
        for v in brow.data.vertices:
            t = side * (v.co.x - x) / (s * 1.14)
            dz = v.co.z - h - s * level
            v.co.z += s * (rise * t + .13 * (1 - t*t)) - .35 * t * dz
            v.co.y -= s * (.31 * t*t + .15 * t)
        brow.data.update()


def mouth(z, depth, brute=False):
    if not brute:
        for label, depth_offset, width, thickness, bone, pigment in [
                ("Split", .008, .44, .10, "Head", "981c0b"),
                ("InnerMouth", .038, .405, .073, "Jaw", BLACK)]:
            part = blob(label, (0, depth + depth_offset, z), (width, .092, thickness),
                        bone, pigment, segments=18)
            for v in part.data.vertices:
                t = v.co.x / width
                v.co.y -= .09 * t * t
                v.co.z += .046 * t * t + .018 * sin(5 * t)
            part.data.update()
        return
    width, offset, tilt = .48, .06, -.17
    blob("UpperLip", (offset, depth - .04, z + .053), (width, .144, .107),
         "Head", "821f17", tilt)
    blob("InnerMouth", (offset, depth + .020, z), (width * .91, .095, .105),
         "Head", BLACK, tilt)
    blob("LowerLip", (offset, depth - .018, z - .077), (width * .96, .115, .077),
         "Jaw", "c43426", tilt)
    for x, tooth_z in [(-.022, z + .078), (.147, z + .095)]:
        blob("Tooth", (x, depth + .091, tooth_z), (.069, .043, .064), "Head", IVORY)
    blob("Tongue", (.05, depth + .105, z - .068), (.12, .103, .155),
         "Jaw", "f46d5c", -.24, -.35)


BLISTERS = [(-.54, -.46, 1.13, .31), (.48, -.61, 1.05, .34),
            (.87, -.29, .68, .30), (-.85, .31, .85, .29), (.79, .43, .58, .28)]


def flowing_base(profile, name, color, brute=False):
    # Continue the mantle down to a scalloped contact patch. The heel tapers
    # into a low wake with no seam between the fruit and the dragged pulp.
    rings = [(.009, .74, .70, 1.23), (.055, .91, .85, 1.43),
             (.14, .96, .90, 1.31), (.24, .96, .89, 1.09)]
    if brute:
        rings = [(.009, .46, .40, 1.13), (.065, .56, .50, 1.39),
                 (.15, .64, .61, 1.23), (.26, .78, .75, 1.04)]
    sides = 36
    body = ring_mesh(name, rings + profile[3:-1] + [(profile[-1][0], .08, .08, .08)],
                     "Body", color, sides=sides, lobes=.0 if profile is OVERRIPE else .035)
    for v in body.data.vertices:
        row, col = divmod(v.index, sides)
        if profile is OVERRIPE:
            # Six fleshy shoulders converge into a recessed green calyx.
            a = col * tau / sides
            ridge = cos(6 * a)
            shoulder = min(1, max(0, (v.co.z - .72) / .60))
            spread = 1 + ridge * (.014 + .052 * shoulder)
            v.co.x *= spread
            v.co.y *= spread
            v.co.z += .045 * ridge * shoulder * min(1, abs(v.co.x) + abs(v.co.y))
            shade = ["ff7419", "ff5113", "db2a10", "be210d", "d8290d",
                     "ec3014", "fc3913", "ff4814", "ff5719", "f4390f", "c3240e", "9a240b"][row]
            body.data.color_attributes["Pigment"].data[v.index].color = linear_rgb(shade)
        if row >= len(rings):
            continue
        angle = col * tau / sides
        wave = (.5 + .5 * cos(6 * angle + .35)) ** 2
        spread = (1 + wave * [.26, .24, .13, .045][row])
        v.co.x *= spread
        v.co.y *= spread if v.co.y > 0 else 1 + wave * .055
        v.co.z += wave * [0, .011, .054, .045][row]
    body.data.update()
    return body


def pulp_point(angle, height, extra):
    for lower, upper in zip(GRUNT, GRUNT[1:]):
        if height <= upper[0]:
            t = (height - lower[0]) / (upper[0] - lower[0])
            section = [a + (b - a) * t for a, b in zip(lower, upper)]
            return surface_point(section, angle, .035) + Vector((sin(angle), cos(angle), 0)) * extra
    raise ValueError(height)


GRUNT_STYLES = {
    # Leaf count, radial offset and curl at the tip.
    "TomatoGruntFan": (7, .4, -.14),
    "TomatoGruntPlum": (4, .72, .79),
    "TomatoGruntLean": (5, -.46, .18),
    "TomatoGruntRibbed": (6, .52, .42),
}


def shape_grunt(skin, style):
    # Sculpt every layer together, including the eyes and embedded seeds.
    # Keep the sole planted and the shared tail anchors in place.
    for vertex in skin.data.vertices:
        x, y, z = vertex.co
        t = min(1, z / 1.26)
        if style == "TomatoGruntFan":
            x *= 1.09 + .13 * sin(pi * t)
            z *= .84
        elif style == "TomatoGruntPlum":
            x *= .99 - .28 * t
            y *= 1 - .16 * t
            z *= 1.13
        elif style == "TomatoGruntLean":
            z *= 1 - .21 * x
            x += .32 * t * t
            y -= .11 * t
        elif style == "TomatoGruntRibbed":
            ridge = cos(8 * atan2(x, y))
            bulge = (.11 + .102 * ridge) * min(1, abs(x) * 1.6)
            x *= 1 + bulge
            y *= 1 + bulge * .55
            z *= 1 - .13 * t + .18 * x * x * t
        vertex.co = x, y, z
    skin.data.update()


def smashed_grunt(body, style):
    # The folded lower rim runs into the same skinned silhouette as the tail.
    pigment = body.data.color_attributes["Pigment"]
    for v in body.data.vertices:
        row, col = divmod(v.index, 36)
        if row > 3:
            continue
        a = col * tau / 36
        lobe = (.5 + .5 * cos(6 * a + .35)) ** 2
        v.co.x *= [1.18, 1.12, 1.16, 1.01][row]
        v.co.y *= [1.23, 1.16, 1.03, .97][row] if v.co.y > 0 else 1
        v.co.z += [0, 0, .062, .102][row] * lobe
        pigment.data[v.index].color = linear_rgb(["ff721f", "ff571b", "ef2e14", "ce2715"][row])
    body.data.update()

    # A continuous sheet of exposed flesh with a rolled edge above the eyes.
    sides = 80
    drips = [(.12, .09, .08), (.78, .16, .09), (1.23, .28, .10),
             (1.95, .14, .12), (2.68, .23, .08), (3.42, .16, .13),
             (4.25, .28, .11), (5.16, .20, .11), (5.54, .13, .09)]
    phase = GRUNT_STYLES.get(style, (0, 0, 0))[1]
    pulp = ring_mesh("Pulp", [(i, 1, 1, 1) for i in range(6)], "Body", "ff641e", sides)
    colors = pulp.data.color_attributes["Pigment"]
    for v in pulp.data.vertices:
        row, col = divmod(v.index, sides)
        a = col * tau / sides
        rim = .96 + .046 * sin(7 * a + .6 + phase * 3) + .025 * cos(13 * a)
        if style:
            rim -= .17 * exp(-((a - (3 + 2 * phase)) / .53) ** 2)
        rim -= sum(depth * exp(-((a - center) / width) ** 2) for center, depth, width in drips)
        z = [rim + .04, rim, rim + .043, .54 * rim + .56, 1.176, 1.24][row]
        v.co = pulp_point(a, z, [-.065, .043, .089, .07, .063, -.052][row])
        colors.data[v.index].color = linear_rgb(
            ["be2615", "e94412", "ff701d", "ff5c19", "ff4715", "cf2a13"][row])
    pulp.data.update()
    for angle, z, radius in [(1.23, .699, .072), (2.68, .715, .057),
                             (4.25, .621, .076), (5.16, .747, .059)]:
        blob("HangingPulp", pulp_point(angle, z, .04), (radius, radius, .122),
             "Body", "ff6117", segments=9, rings=6)
    for angle, z in [(1.04, 1.05), (1.78, 1.125), (2.87, 1.03), (4.14, .97), (5.36, 1.08)]:
        angle += phase * .58
        blob("Seed", pulp_point(angle, z, .069), (.041, .043, .078),
             "Body", "ffcf65", .55 * cos(angle * 3), -.42 * cos(angle), 8, 5)
    for side, suffix in [(-1, "L"), (1, "R")]:
        bone = "Skirt." + suffix
        # Each folded cheek sinks into the skirt, with its own small seed.
        fold = ring_mesh("Fold", [(.012, .25, .23, .32), (.069, .34, .32, .44),
                                 (.16, .34, .31, .42), (.26, .27, .25, .37),
                                 (.33, .19, .17, .24), (.355, .09, .07, .13)],
                         bone, "ed3515", sides=16, lobes=.085)
        for vert in fold.data.vertices:
            x, y, z = vert.co
            vert.co.x = x + side * (.81 - .48 * z + .21 * y)
            vert.co.y = y + .56 - .46 * z
            vert.co.z += .11 * x * sin(9 * z)
            if z > .25:
                fold.data.color_attributes["Pigment"].data[vert.index].color = linear_rgb("ff501b")
        fold.data.update()
        blob("Seed", (side * .87, .495, .312), (.039, .047, .085), bone,
             "ffca52", side * .66, segments=8, rings=5)
    blob("Seed", (.02, 1.033, .143), (.082, .041, .032), "Body", "ffca52", -.2, segments=8, rings=5)


def split_peel(body, angles):
    # Follow the actual shoulder rings, narrowing the tear to a point at each end.
    verts, faces = [], []
    for i, angle in enumerate(angles):
        col = angle * 36 / tau % 36
        row = (8 - i) * 36
        a = body.data.vertices[row + int(col)].co
        b = body.data.vertices[row + (int(col) + 1) % 36].co
        center = a.lerp(b, col % 1)
        tangent = (b - a).normalized()
        normal = Vector((sin(angle), cos(angle), max(0, center.z - .8))).normalized()
        width = [.009, .041, .091, .025, .005][i] if i < len(angles)-1 else .005
        for dx, lift in [(-1, -.018), (-.73, .023), (.13, .039), (.68, .023), (1, -.018)]:
            verts.append(center + tangent * (width * dx) + normal * lift)
        if i:
            for k in range(i * 5, i * 5 + 4):
                faces.append((k - 5, k - 4, k + 1, k))
    mesh = bpy.data.meshes.new("TornSkin")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("TornSkin", mesh)
    bpy.context.collection.objects.link(obj)
    set_piece(obj, "Body", "a51b08")
    for i, color in enumerate(mesh.color_attributes["Pigment"].data):
        color.color = linear_rgb(["92180c", "ac210b", "ffb717", "b42506", "92180c"][i % 5])


def crawling_tomato(overripe, style=""):
    profile = OVERRIPE if overripe else GRUNT
    color = RIPE if overripe else RED
    body = flowing_base(profile, "Mantle", color)
    if overripe:
        leaf_crown((0, .01, 1.47), 1.20, "Crown", "66b925", curled=True)
        face(.735, .958, wide=1.05, sizes=(.237, .251), expression="ripe")
        mouth(.408, .919)
    else:
        smashed_grunt(body, style)
        leaf_crown((0, .01, 1.31), 1.04, "Crown", GREEN, curled=True, style=style)
        face(.56, .924, wide=1.06, sizes=(.239, .249), expression=style)
        for i in range(4):
            angle = .59 + .087 * i
            spot = surface_point((.51 + .042 * (i % 2), .96, .945, 1.02), angle, .044)
            blob("CheekSpeckle", spot, (.053 - .006 * i, .025, .041),
                 "Head", "ba2110", segments=8, rings=5)
    for side, suffix in [(-1, "L"), (1, "R")]:
        for j in range(2):
            blob("Spray", (side * (.88 + .075 * j), .12 - j * .16, .074 + .04 * j),
                 (.054, .085, .043), "Spray." + suffix, "ff591a", segments=8, rings=5)
    if overripe:
        for i, (x, y, z, r) in enumerate(BLISTERS):
            blob("Blister", (x, y, z), (r * .90, r, r * .88), f"Blister{i}",
                 ["fb4711", "ff5a12", "ef320a"][i % 3])
        for angles in [[.67, .85, .77, .96, .89], [-.72, -.88, -.73, -.94],
                       [1.42, 1.23, 1.37, 1.20, 1.29]]:
            split_peel(body, angles)
        for x, y, z in [(-.76, .54, .47), (.65, .68, .42), (-.42, .87, .25), (.94, -.18, .53)]:
            blob("AmberDrip", (x, y, z), (.055, .062, .20), "Body", "f86612", .12)
            blob("AmberDrop", (x + .015, y, z - .145), (.088, .09, .098),
                 "Body", "ff9418", segments=9, rings=6)
    return body


def brute_model():
    body = flowing_base(BRUTE, "HeavyMantle", "c82a17", True)
    face(1.06, .94, wide=1.08, sizes=(.257, .263), expression="brute")
    mouth(.625, .934, True)
    leaf_crown((-.025, -.025, 1.73), .94, "Crown", GOLD)
    for side, suffix in [(-1, "L"), (1, "R")]:
        shoulder = (side * .69, .23, 1.10)
        elbow = (side * 1.02, .46, .61)
        palm = (side * 1.07, .88, .30)
        blob("Deltoid", shoulder, (.46, .49, .49), "Upper." + suffix, SCARLET, side * .28)
        link("Bicep", shoulder, elbow, .355, "Upper." + suffix, RED)
        link("Forearm", elbow, palm, .330, "Fore." + suffix, "e6351c")
        blob("Palm", palm, (.438, .474, .301), "Palm." + suffix, SCARLET)
        for i in range(4):
            x = side * (.798 + i * .181)
            y = 1.13 - abs(i - 1.5) * .036
            blob("Knuckle", (x, y, .211), (.144, .301, .206),
                 "Palm." + suffix, "ed431f")
        blob("Thumb", (side * .77, .95, .19), (.184, .252, .162),
             "Palm." + suffix, "e4351b", side * .31)
    return body


def barrel_model():
    body = ring_mesh("OakStaves", BARREL, "Body", "a76b31", sides=24,
                     bands=["a96d34", "ba7e39", "9a5d29", "ae7332", "bc8241", "ab7031"])
    for z, r in [(.16, .88), (1.65, .987)]:
        ring_mesh("IronHoop", [(z - .114, r - .022, r - .022, r - .022),
                  (z - .09, r, r, r), (z + .095, r, r, r),
                  (z + .119, r - .018, r - .018, r - .018)], "Body", "56351f")
        for angle in [0.55, -.55, 1.65, -1.65, 2.65, -2.65]:
            point = surface_point((z, r, r, r), angle)
            blob("HoopRivet", point, (.036, .040, .038), "Body", "d1944c",
                 segments=8, rings=5)
    ring_mesh("OakLid", [(1.80, .90, .90, .90), (1.846, .91, .91, .91),
                        (1.872, .87, .87, .87)], "Body", "7e4c25")
    face(1.115, .925, "Body", .94, (.218, .218), "bowler")
    return body


def tomato_projectile(center, radius, bone):
    x, y, z = center
    fruit = blob("TomatoFruit", center, (radius, radius, .94 * radius), bone,
                 "ed381c", segments=24, rings=14)
    for vert in fruit.data.vertices:
        delta = vert.co - Vector(center)
        delta *= 1 + .045 * cos(atan2(delta.y, delta.x) * 5) * (abs(delta.z) / radius)
        vert.co = Vector(center) + delta
    leaf_crown((x, y, z + .94 * radius), radius * .83, bone, GREEN)
    return fruit


def make_material():
    mat = bpy.data.materials.new("TomatinaPigment")
    mat.diffuse_color = linear_rgb(RED)
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    node.layer_name = "Pigment"
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = .57
    mat.node_tree.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def join_pieces(parts, name, material):
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.data.materials.clear()
        part.data.materials.append(material)
        part.vertex_groups.new(name=part["bone"]).add(range(len(part.data.vertices)), 1, "REPLACE")
        for layer in list(part.data.uv_layers):
            part.data.uv_layers.remove(layer)
        for face_polygon in part.data.polygons:
            if not part.name.startswith(("Oak", "IronHoop", "CalyxLeaf", "BentStem")):
                face_polygon.use_smooth = True
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    obj.data.name = name
    del obj["bone"]
    return obj


def soften_mantle(mesh, mantle_vertex_count, brute):
    # The mantle is a continuous skin. Rigid eyes and lips follow its head.
    body = mesh.vertex_groups["Body"]
    head = mesh.vertex_groups["Head"]
    tail = mesh.vertex_groups.new(name="Tail")
    tip = mesh.vertex_groups.new(name="Wake")
    if not brute:
        skirts = [mesh.vertex_groups.get(name) or mesh.vertex_groups.new(name=name)
                  for name in ("Skirt.L", "Skirt.R")]
    for vertex in list(mesh.data.vertices)[:mantle_vertex_count]:
        x, forward, z = vertex.co
        low = max(0, min(1, (.53 - z) / .4))
        h = max(0.0, min(.98, (forward - .24) / .64)) * (1 - low)
        t = max(0.0, min(.96, (-forward - .32) / .65)) * low
        end = t * max(0, min(1, (-forward - .94) / .51))
        skirt = 0 if brute else low * (1 - t) * min(1, abs(x) * 1.35)
        if skirt:
            skirts[int(x > 0)].add([vertex.index], skirt, "REPLACE")
        body.add([vertex.index], 1 - h - t - skirt, "REPLACE")
        if h:
            head.add([vertex.index], h, "REPLACE")
        if t:
            tail.add([vertex.index], t - end, "REPLACE")
        if end:
            tip.add([vertex.index], end, "REPLACE")


def encode_rest_position(mesh):
    # Shader reconstructs the unposed position from the two UV sets.
    horizontal = mesh.data.uv_layers.new(name="RestHorizontal")
    vertical = mesh.data.uv_layers.new(name="RestVertical")
    for loop in mesh.data.loops:
        x, y, z = mesh.data.vertices[loop.vertex_index].co
        horizontal.data[loop.index].uv = ((x + 2) / 4, (-y + 3) / 6)
        vertical.data[loop.index].uv = (z / 4, 0)


def make_rig(name, variant):
    rig_data = bpy.data.armatures.new(name + "Skeleton")
    rig = bpy.data.objects.new(name + "Rig", rig_data)
    bpy.context.collection.objects.link(rig)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    bones = {}

    def bone(label, pivot, parent=None, end=None):
        new = rig_data.edit_bones.new(label)
        new.head = pivot
        new.tail = end or (pivot[0], pivot[1], pivot[2] + .24)
        if parent:
            new.parent = bones[parent]
        bones[label] = new

    bone("Root", (0, 0, 0))
    bones["Root"].use_deform = False
    bone("Body", (0, 0, 0), "Root")
    if variant == "BowlingTomato":
        bone("Payload", FRUIT_SEAT, "Root")
    else:
        brute = variant == "TomatoBrute"
        bone("Head", (0, .46, .58 if brute else .36), "Body")
        bone("Jaw", (0, .73, .61 if brute else .36), "Head")
        bone("Tail", (0, -.46, 0), "Body")
        bone("Wake", (0, -1, 0), "Tail")
        if variant == "OverripeGrunt":
            for i, (x, y, z, _) in enumerate(BLISTERS):
                bone(f"Blister{i}", (x, y, z), "Body")
        bone("Crown", (0, 0, 1.70 if brute else (1.38 if variant == "OverripeGrunt" else 1.24)), "Body")
        for side, suffix in [(-1, "L"), (1, "R")]:
            if brute:
                shoulder = (side * .69, .23, 1.10)
                elbow = (side * 1.02, .46, .61)
                palm = (side * 1.07, .88, .30)
                bone("Upper." + suffix, shoulder, "Body", elbow)
                bone("Fore." + suffix, elbow, "Upper." + suffix, palm)
                bone("Palm." + suffix, palm, "Fore." + suffix)
            else:
                bone("Skirt." + suffix, (side * .61, .13, 0), "Body")
                bone("Spray." + suffix, (side * .91, .05, .08), "Skirt." + suffix)
    bpy.ops.object.mode_set(mode="OBJECT")
    rig["Forward"] = "+Y Blender / -Z Godot"
    rig["Root motion"] = "In place. Godot drives body and launch velocity."
    rig["Animation FPS"] = FPS
    return rig


def set_pose(rig, label, move=(0, 0, 0), turn=(0, 0, 0), scale=(1, 1, 1)):
    pb = rig.pose.bones[label]
    axes = pb.bone.matrix_local.to_3x3()
    pb.location = axes.inverted() @ Vector(move)
    pb.rotation_quaternion = (axes.inverted() @ Matrix.Rotation(turn[2], 3, "Z")
                              @ Matrix.Rotation(turn[1], 3, "Y")
                              @ Matrix.Rotation(turn[0], 3, "X") @ axes).to_quaternion()
    # Scale channels use upright bone axes (bone local Y is world Z).
    pb.scale = (scale[0], scale[2], scale[1])


def author_action(rig, name, frames, loop=False):
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    action.use_frame_range = True
    action.frame_start = frames[0][0]
    action.frame_end = frames[-1][0]
    action.use_cyclic = loop
    action["FPS"] = FPS
    action["Loop"] = loop
    rig.animation_data.action = action
    for frame, pose in frames:
        for pb in rig.pose.bones:
            set_pose(rig, pb.name, *pose.get(pb.name, ()))
            for channel in ("location", "rotation_quaternion", "scale"):
                pb.keyframe_insert(channel, frame=frame, group=pb.name)
    return action


def crawl_actions(rig, ripe):
    idle = [
        (1, {}), (13, {"Body": ((0, 0, 0), (0, 0, 0), (1.018, 1.01, .97)),
                       "Crown": ((0, 0, 0), (.13, -.10, 0))}),
        (27, {"Body": ((0, 0, 0), (0, 0, 0), (.987, 1, 1.025))}), (37, {})]
    author_action(rig, "Idle", idle, True)
    crawl = []
    for i, (reach, stretch, squash, trail) in enumerate([
            (-.08, .94, 1.07, -.18), (.22, 1.09, .87, -.14),
            (.11, 1.19, .92, .01), (-.08, 1.03, 1.05, .24),
            (-.11, .86, 1.14, .02), (-.08, .94, 1.07, -.18)]):
        sway = [0, -.09, -.035, .09, .035, 0][i]
        pose = {
            "Body": ((0, 0, 0), (0, 0, 0), (1 + (1 - squash) * .25, stretch, squash)),
            "Head": ((sway * .24, reach * .54, 0), (sway, 0, sway * .6)),
            "Tail": ((-sway * .7, trail * .65, 0), (0, 0, sway)),
            "Crown": ((0, 0, 0), (-reach * 1.6, sway, 0)),
            "Wake": ((sway, -.36 * reach, 0), (0, 0, -sway), (1 + trail, 1 - trail, 1 + reach)),
        }
        for side, suffix in [(-1, "L"), (1, "R")]:
            push = side * sway
            pose["Skirt." + suffix] = ((side * .035, reach * .48 + push * 1.5, 0),
                                       (0, 0, sway), (1 + 1.5 * push, 1 - push, 1 - 2.6 * push))
            spray = max(0, push / .09)
            pose["Spray." + suffix] = ((side * spray * .33, -spray * .27, spray * .13),
                                       (0, 0, 0), (.1 + spray,) * 3)
        crawl.append(([1, 7, 12, 18, 25, 31][i], pose))
    author_action(rig, "Crawl", crawl, True)
    author_action(rig, "Contact", [(1, {"Head": ((0, .16, -.035), (.18, 0, 0)),
                                        "Body": ((0, 0, 0), (0, 0, 0), (1.04, 1.15, .87))}),
                                   (6, {"Body": ((0, 0, 0), (0, 0, 0), (1.1, .89, .93))}),
                                   (12, {})])
    if ripe:
        author_action(rig, "Fuse", [(1, {}), (7, {"Body": ((0, 0, 0), (0, 0, 0), (1.10, 1.11, .89)),
                                                 "Jaw": ((0, 0, 0), (-.19, 0, 0))}),
                                    (14, {"Body": ((0, 0, 0), (0, 0, 0), (1.16, 1.12, 1.12))}),
                                    (21, {"Body": ((0, 0, 0), (0, 0, 0), (1.27, 1.18, 1.22)),
                                          "Jaw": ((0, 0, 0), (-.34, 0, 0))})])


def brute_actions(rig):
    author_action(rig, "Idle", [(1, {}), (17, {"Head": ((0, 0, 0), (0, .055, -.11)),
                                              "Jaw": ((0, 0, 0), (-.12, 0, 0))}), (34, {})], True)
    for fast in (False, True):
        frames = []
        for i in range(9):
            phase = i * tau / 8
            drag = sin(phase * 2 - .7)
            pose = {"Head": ((0, 0, -.09 if fast else 0), (.14 if fast else .04, 0, .075 * sin(phase))),
                    "Body": ((0, 0, 0),
                             (0, 0, 0), (1, 1.06 if fast else 1, .86 if fast else .97)),
                    "Crown": ((0, 0, 0), (.26 if fast else .10, sin(phase) * .16, 0)),
                    "Tail": ((.09 * sin(phase), .10 * drag, 0), (0, 0, .15 * sin(phase))),
                    "Wake": ((.09 * cos(phase), -.10 * cos(phase * 2), 0), (0, 0, .10 * cos(phase)),
                             (1 + .12 * drag, 1 - .18 * drag, 1 + .26 * drag)),
                    "Jaw": ((0, 0, 0), (-.18 if fast else -.09, 0, 0))}
            for sign, suffix in [(1, "L"), (-1, "R")]:
                step = phase + (pi if sign < 0 else 0)
                paw = .36 * cos(step) * (1.25 if fast else 1)
                lift = max(0, sin(step))
                pose["Upper." + suffix] = ((0, paw * .18, 0), (.30 * cos(step), 0, 0))
                pose["Fore." + suffix] = ((0, paw * .22, 0), (-.32 * lift, 0, 0))
                pose["Palm." + suffix] = ((0, paw * .1, .12 * lift), (.21 * lift, 0, 0))
            frames.append((1 + i * (3 if fast else 5), pose))
        author_action(rig, "Charge" if fast else "Lumber", frames, True)
    author_action(rig, "Windup", [(1, {}), (10, {"Body": ((0, 0, 0), (0, 0, 0), (1.09, .92, .85)),
                                                  "Head": ((0, -.08, 0), (-.22, 0, 0)),
                                                  "Tail": ((0, -.21, 0), (0, 0, 0))}),
                                     (20, {"Body": ((0, 0, 0), (0, 0, 0), (1.03, 1.06, .82)),
                                           "Upper.L": ((0, .10, 0), (.18, 0, 0)),
                                           "Upper.R": ((0, .10, 0), (.18, 0, 0)),
                                           "Jaw": ((0, 0, 0), (-.26, 0, 0))})])
    author_action(rig, "Contact", [(1, {"Head": ((0, .12, 0), (.14, 0, 0)),
                                        "Upper.L": ((0, .13, 0), (.30, 0, 0)),
                                        "Upper.R": ((0, .10, 0), (.24, 0, 0))}), (11, {})])


def bowler_actions(rig):
    author_action(rig, "Idle", [(1, {}), (11, {}), (21, {})], True)
    # Final Roll centre and scale are exactly the pooled ball's launch pose.
    author_action(rig, "Roll", [
        (1, {}),
        (8, {"Body": ((0, 0, .125), (.15, 0, 0), (1.025, 1.025, .95)),
             "Payload": ((0, -.31, -.014), (.15, 0, 0), (.97, .97, 1.02))}),
        (12, {"Body": ((0, 0, .151), (-.18, 0, 0), (1.02, 1.02, .98)),
              "Payload": ((0, .56, .065), (.28, 0, 0), (1.02, 1.02, 1.02))}),
        (16, {"Body": ((0, 0, .175), (-.21, 0, 0), (1.025, 1.025, .88)),
              "Payload": ((0, 1.32, -.23), (.14, 0, 0), (1.32, 1.32, 1.32))}),
        (21, {"Body": ((0, 0, .076), (-.09, 0, 0), (1.035, 1.035, .92)),
              "Payload": ((0, 2.44047619, -1.24), (0, 0, 0), (2.06349, 2.06349, 2.06349))}),
    ])
    tiny = ((0, 0, -.52), (0, 0, 0), (.001, .001, .001))
    author_action(rig, "Regrow", [
        (1, {"Body": ((0, 0, .076), (-.09, 0, 0), (1.035, 1.035, .92)), "Payload": tiny}),
        (9, {"Body": ((0, 0, .07), (.083, 0, 0), (1.01, 1.01, 1.027)), "Payload": tiny}),
        (32, {"Payload": tiny}),
        (45, {"Payload": ((0, 0, -.325), (0, 0, 0), (.27, .27, .41))}),
        (61, {"Payload": ((0, 0, -.023), (0, 0, 0), (1.11, 1.11, .99))}),
        (75, {}),
    ])


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.render.fps = FPS


def model_variant(variant):
    if variant == "BowlingTomato":
        barrel_model()
        tomato_projectile(FRUIT_SEAT, .525, "Payload")
        mantle = None
    else:
        mantle = brute_model() if variant == "TomatoBrute" else crawling_tomato(
            variant == "OverripeGrunt", variant if variant in GRUNT_STYLES else "")
    pieces = list(bpy.context.collection.objects)
    if mantle:
        pieces.remove(mantle)
        pieces.insert(0, mantle)
    count = len(mantle.data.vertices) if mantle else 0
    pigment = make_material()
    payload = [p for p in pieces if p["bone"] == "Payload"]
    skin = join_pieces([p for p in pieces if p["bone"] != "Payload"], "Skin", pigment)
    if variant in GRUNT_STYLES:
        shape_grunt(skin, variant)
    encode_rest_position(skin)
    meshes = [skin]
    if mantle:
        soften_mantle(skin, count, variant == "TomatoBrute")
    else:
        meshes.append(join_pieces(payload, "PayloadFruit", pigment))
    return meshes


def export_file(path, animated=False):
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB",
                              export_animations=animated, export_animation_mode="ACTIONS",
                              export_vertex_color="MATERIAL", export_all_vertex_colors=False,
                              export_force_sampling=False, export_skins=animated)


def build(variant):
    reset_scene()
    meshes = model_variant(variant)
    rig = make_rig(variant, variant)
    for mesh in meshes:
        mesh.parent = rig
        mod = mesh.modifiers.new("Skin", "ARMATURE")
        mod.object = rig
    rig.animation_data_create()
    if variant == "BowlingTomato":
        bowler_actions(rig)
    elif variant == "TomatoBrute":
        brute_actions(rig)
    else:
        crawl_actions(rig, variant == "OverripeGrunt")
    rig["Actions"] = ", ".join(sorted(a.name for a in bpy.data.actions))
    scene = bpy.context.scene
    scene.frame_end = int(max(a.frame_end for a in bpy.data.actions))
    rig.animation_data.action = bpy.data.actions["Idle"]
    scene.frame_set(1)
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            area.spaces.active.shading.color_type = "MATERIAL"
            area.spaces.active.shading.type = "MATERIAL"
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / (variant + ".blend")))
    export_file(EXPORT / (variant + ".glb"), True)


def build_projectile():
    reset_scene()
    tomato_projectile((0, 0, 0), 1, "Root")
    join_pieces(list(bpy.context.collection.objects), "RollingTomatoSkin", make_material())
    export_file(EXPORT / "RollingTomato.glb")


if __name__ == "__main__":
    for enemy in ("TomatoGrunt", *GRUNT_STYLES, "OverripeGrunt", "TomatoBrute", "BowlingTomato"):
        build(enemy)
    build_projectile()
