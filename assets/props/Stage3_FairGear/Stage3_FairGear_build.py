"""Texas midway boundary and shelter stores, in metres, with -Y facing the visitor.

Blender 5.2 --background --factory-startup --python Stage3_FairGear_build.py
Then run tools/Invoke-GodotCheck.ps1 -Script res://tools/bake_fair_counter.gd -ScriptArgs gear.
Each reusable piece is a separate mesh with its origin at the base.
"""
from math import cos, sin, pi, tau
from pathlib import Path
import json

import bpy
from mathutils import Vector


HERE = Path(__file__).resolve().parent
NAME = HERE.name
PALETTE = ["a65b33", "c68244", "71402a", "ffe5b0",
           "254961", "eda738", "354346", "aabcbc", "d2dacf", "c24130", "fff2d3",
           "1f8884", "e8ad49", "ffcf71", "bb7835", "805030", "ffbf59"]
(CEDAR, OAK, WALNUT, CREAM, BLUE, GOLD, IRON, METAL, SILVER,
 CHERRY, WHITE, TEAL, GRAIN, STRAW, SHADE, LEATHER, LIGHT) = range(len(PALETTE))
verts, faces, inks = [], [], []


def solid(rows, tint):
    """Loft equal-size convex rims, wound counterclockwise toward the end."""
    start, n = len(verts), len(rows[0])
    for row in rows:
        verts.extend(row)
    faces.append(tuple(reversed(range(start, start + n))))
    for _ in rows[1:]:
        for i in range(n):
            a, b = start + i, start + (i + 1) % n
            faces.append((a, b, b + n, a + n))
        start += n
    faces.append(tuple(range(start, start + n)))
    inks.extend([tint] * (2 + n * (len(rows) - 1)))


def box(x, y, z, width, depth, height, ink, bevel=0):
    a, b, c = width / 2, depth / 2, bevel
    rim = [(-a, -b), (a, -b), (a, b), (-a, b)]
    if c:
        rim = [(-a+c,-b), (a-c,-b), (a,-b+c), (a,b-c), (a-c,b), (-a+c,b), (-a,b-c), (-a,-b+c)]
    solid([[(x+u, y+v, k) for u, v in rim] for k in (z-height/2, z+height/2)], ink)


def faceplate(outline, front, thickness, ink):
    solid([[(x, y, z) for x, z in outline] for y in (front + thickness, front)], ink)


def round_plate(x, z, radius, front, ink, n=10):
    faceplate([(x + radius*cos(tau*i/n), z + radius*sin(tau*i/n)) for i in range(n)],
              front, .018, ink)


def lathe(x, y, levels, ink, n=12):
    angles = [tau * (i + .5) / n for i in range(n)]
    solid([[(x + r*cos(t), y + r*sin(t), z) for t in angles] for z, r in levels], ink)


def rail():
    # Same 3.0 m bay as the garden fence. Dimensions from the block model in cm.
    for side in (-1, 1):
        for x, h, front, w, height, depth, tone in [
            (142, 123, 0, 15, 246, 26, WALNUT),
            (142, 14, 0, 16, 28, 30, IRON),
            (142, 236, 0, 16, 7, 29, GOLD),
            (142, 247, 0, 16, 9, 30, BLUE),
        ]:
            box(side*x*.01, -front*.01, h*.01, w*.01, depth*.01, height*.01, tone)
        for z in (.14, 1.28, 2.13):
            box(side*1.29, -.11, z, .23, .06, .10, IRON)
            box(side*1.23, -.155, z, .06, .03, .06, GOLD)
    box(0, 0, .14, 2.70, .14, .23, CEDAR)
    box(0, 0, 1.28, 2.70, .16, .28, OAK)
    box(0, .03, 1.75, 2.70, .13, .28, CEDAR)
    box(0, 0, 2.13, 2.70, .18, .39, OAK)
    box(0, 0, 2.29, 2.70, .20, .07, CREAM)


def braces():
    # Crossed ranch rails, fitted between the uprights without a solid wall.
    for side in (-1, 1):
        left, right = (.0, .94) if side > 0 else (.94, .0)
        faceplate([(-1.33, left), (1.33, right), (1.33, right+.15), (-1.33, left+.15)],
                  side*.09 - .045, .09, CEDAR if side > 0 else OAK)


def bale():
    # Broad facets, two lashings and a few broken ridges of straw.
    w, h = 1.304, 1.116
    profile = [(-w+.088, 0), (w-.08, 0), (w, .074), (w, h-.12), (w-.10, h),
               (-w+.11, h), (-w, h-.096), (-w, .074)]
    faceplate(profile, -.556, 1.112, GRAIN)
    for s in (-1, 1):
        box(s*.75, 0, h/2+.008, .091, 1.135, h+.016, LEATHER)
        box(s*.75, -.574, .57, .124, .025, .108, IRON)
    for i, (x, z, width) in enumerate([(-1.04,.87,.29),(-.95,.28,.19),(-.38,.79,.43),
                                        (-.49,.45,.21),(.04,.22,.58),(.30,.70,.39),
                                        (.51,.51,.19),(.92,.81,.18),(1.08,.35,.34)]):
        box(x, -.56, z, width, .014, .04, SHADE if i % 3 == 0 else STRAW)
    for i in range(5):
        box(-.39 + .19*i, -.18 + (i%3)*.22, h+.003, .172, .04, .012, STRAW)


def star():
    # Inset star, cut as a fan so each triangle survives the runtime handoff.
    r = .49
    for radius, depth, ink in [(r, -.028, GOLD), (.432, -.044, BLUE)]:
        round_plate(0, r, radius, depth, ink, 12)
    rim = []
    for i in range(10):
        t = pi/2 + tau*i/10
        k = .358 if i%2 == 0 else .158
        rim.append((cos(t)*k, r + sin(t)*k))
    for i in range(10):
        faceplate([(0, r), rim[i], rim[(i+1)%10]], -.064, .023, WHITE)


def bunting():
    # Half-round tricolour swags echo the ones around Big Tex.
    top = .94
    for i, (radius, ink) in enumerate([(.94, CHERRY), (.73, CREAM), (.52, BLUE), (.17, GOLD)]):
        edge = [(radius*cos(t*pi/12), top + radius*sin(t*pi/12)) for t in range(12, 25)]
        faceplate(edge, -.018*(i+1), .018, ink)
    box(0, -.043, top+.018, 1.96, .092, .09, CREAM)
    for x in (-.865, .865):
        round_plate(x, top+.01, .04, -.105, IRON, 8)


def chests():
    # Closed insulated chests. The broad white lids have carry handles on both ends.
    for x, z, ink in [(-.675, 0, TEAL), (.675, 0, BLUE), (-.675, .776, BLUE)]:
        box(x, 0, z+.076, 1.18, 1.11, .152, IRON, .085)
        box(x, 0, z+.358, 1.22, 1.14, .556, ink, .084)
        box(x, 0, z+.589, 1.227, 1.16, .052, IRON, .087)
        box(x, 0, z+.686, 1.265, 1.185, .162, WHITE, .091)
        box(x, 0, z+.76, 1.155, 1.082, .032, SILVER, .081)
        for side in (-1, 1):
            for offset in (-.36, .36):
                box(x+offset, side*.589, z+.579, .096, .057, .182, IRON)
                box(x+offset, side*.622, z+.532, .083, .028, .063, METAL)
            box(x, side*.573, z+.362, .34, .018, .135, CREAM)
            box(x, side*.586, z+.365, .23, .016, .055, GOLD)
            box(x+side*.614, 0, z+.37, .047, .416, .22, IRON)
            box(x+side*.633, 0, z+.426, .068, .34, .076, SILVER, .014)


def kegs():
    # Stagger the pair to fill the existing aisle footprint with round barrels.
    for x, y, h, r in [(-.45, .315, 1.25, .51), (.45, -.315, 1.06, .445)]:
        def band(low, high, radius, tint):
            lathe(x, y, [(h*low, r*radius), (h*high, r*radius)], tint)
        lathe(x, y, [(0, r*.85), (.46*h, r), (.55*h, r), (h, r*.85)], OAK)
        for start, width in [(.028, .90),(.222,.96),(.704,.96),(.915,.90)]:
            band(start, start+.076, width, IRON)
        band(.986, 1.002, .808, WALNUT)
        lathe(x+.16, y, [(h, .077), (h+.026, .077)], GOLD, 8)
        round_plate(x, h*.49, r*.22, y-r*.99, GOLD)


def lamp():
    # Freestanding amber camping lamp.
    lathe(0, 0, [(0,.22), (.105,.21), (.15,.16)], BLUE, 8)
    lathe(0, 0, [(.146,.138),(.19,.178),(.433,.178),(.478,.127)], LIGHT, 8)
    lathe(0, 0, [(.468,.224),(.51,.224),(.576,.106),(.625,.106)], BLUE, 8)
    lathe(0, 0, [(.623,.087),(.65,.087)], GOLD, 8)
    for side in (-1, 1):
        box(side*.174, 0, .29, .026, .043, .401, IRON)


def build_part(piece, fn, offset):
    verts.clear()
    faces.clear()
    inks.clear()
    fn()
    name = "Stage3_" + piece
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    assert not mesh.validate() and len(mesh.polygons) == len(inks)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = offset
    bpy.context.collection.objects.link(obj)
    attr = mesh.color_attributes.new(name="Color", type='BYTE_COLOR', domain='CORNER')
    palette = sorted(set(inks))
    for k in palette:
        key = PALETTE[k]
        mat = bpy.data.materials.get(key) or bpy.data.materials.new(key)
        mat.diffuse_color = [((v / 255.+.055) / 1.055)**2.4 for v in bytes.fromhex(key)] + [1.]
        mat.roughness = .87
        mesh.materials.append(mat)
    for poly, tone in zip(mesh.polygons, inks):
        poly.material_index = palette.index(tone)
        for i in poly.loop_indices:
            attr.data[i].color = mesh.materials[poly.material_index].diffuse_color
    mesh.update()
    return dict(name=name, vertices=verts.copy(), faces=faces.copy(), colors=inks.copy(), palette=PALETTE)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.scene.unit_settings.system = 'METRIC'
    pieces = [
        ("FairRail", rail, (-3.1, 0, 0)),
        ("FairBraces", braces, (-3.1, 0, .15)),
        ("FairBale", bale, (0, -.70, 0)),
        ("FairBadge", star, (-3.1, -.1, 1.32)),
        ("FairBunting", bunting, (0, -.1, 1.26)),
        ("ShelterCoolers", chests, (3.2, 0, 0)),
        ("ShelterKegs", kegs, (0, 1.55, 0)),
        ("ShelterLamp", lamp, (3.88, 0, .776)),
    ]
    outputs = [build_part(*item) for item in pieces]
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == 'VIEW_3D':
                space = area.spaces.active
                space.shading.type = 'SOLID'
                space.shading.color_type = 'MATERIAL'
                space.region_3d.view_rotation = Vector((-.25, 1., -.34)).to_track_quat('-Z', 'Y')
                space.region_3d.view_distance = 11.
                space.region_3d.view_location = (0., 0., 1.)
    target = HERE / (NAME + ".blend")
    bpy.ops.wm.save_as_mainfile(filepath=str(target))
    bpy.ops.wm.open_mainfile(filepath=str(target))
    assert len(bpy.context.scene.objects) == len(outputs)
    for data in outputs:
        item = bpy.data.objects[data['name']]
        mesh = item.data
        assert item.type == 'MESH' and item.matrix_world.to_3x3().is_identity
        assert abs(min(v.co.z for v in mesh.vertices)) < .00001
        assert all(f.area > 0 and f.normal.length > .99 for f in mesh.polygons)
        assert [p.material_index for p in mesh.polygons] == [
            sorted(set(data['colors'])).index(i) for i in data['colors']]
        assert len(mesh.materials) == len(set(data['colors']))
        attr = mesh.color_attributes['Color']
        assert len(attr.data) == len(mesh.loops)
        for face, ink in zip(mesh.polygons, data["colors"]):
            assert mesh.materials[face.material_index].name == PALETTE[ink]
        print("CHECKED", item.name, item.dimensions, len(mesh.loop_triangles))
    assert all(a.spaces.active.shading.color_type == 'MATERIAL'
               for s in bpy.data.screens for a in s.areas if a.type == 'VIEW_3D')
    directory = HERE.parents[3] / "outputs"
    directory.mkdir(exist_ok=True)
    (directory / (NAME + ".json")).write_text(json.dumps(outputs), encoding='utf-8')


if __name__ == '__main__':
    build()
