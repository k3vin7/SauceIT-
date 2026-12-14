"""Rig the approved Texas Fair character surfaces for Tomatina.

Existing Tomatina action timing, attachment sockets and bone names are the
reference for this reskin. The same approved face, hair and clothing meshes
are built upright and are paired with jointed limbs and a moving mouth.
"""
import importlib.util
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Quaternion, Vector


OUT = Path(__file__).resolve().parent
NAME = "Stage2_FestivalGuest"
FPS = 24
arguments = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
IS_INES = arguments == ["Ines"]
PROFILE = "Woman" if IS_INES else arguments[0] if arguments else "Man"
LOOK = 1 if IS_INES else int(arguments[1]) - 1 if len(arguments) > 1 else 0
sys.dont_write_bytecode = True
source = OUT.parents[1] / "props" / "Stage3_TexasFair" / "Stage3_TexasFair_build.py"
spec = importlib.util.spec_from_file_location("approved_fair_characters", source)
fair = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fair)
APPROVED_COLORS = dict(zip(("Shirt","Trousers","Skin","Hair","Scarf"),fair.guest_colors(PROFILE,LOOK)))
FRINGED_BOB = PROFILE == "Woman" and LOOK == 2


def round_guest_surface(at, radii, color, sides=10):
    # The previous hips and skirt were closed ovals. The rigged trousers
    # provide the lower silhouette, including the narrow fabric fork.
    if at in ((0, -.15, .213), (0, .27, .175), (0, .41, .204), (0, .42, .211)):
        return
    x, z, y = at
    width, depth, height = radii
    if IS_INES and depth in (.187, .243):
        return
    if radii == (.052, .075, .069):
        # The ear meets the side of the head below the hairline.
        x *= .91 if FRINGED_BOB else .99
        z += .049
        y -= .017
        width, depth, height = (.025, .057, .037) if FRINGED_BOB else (.036, .057, .042)
    elif depth == .203 and height == .238:
        hair_cap(z + .137, color)
        return
    elif depth == .187 and height == .122:
        # Keep the side lock in front of the ear instead of across it.
        y += .041
        width *= .76
    rings = []
    for row in range(1, 16):
        angle = math.pi * row / 16
        radius = math.sin(angle)
        rings.append((y - height * math.cos(angle), x, z, width * radius, depth * radius))
    fair.mascot_loft(rings, color, max(20, sides * 2))


def hair_cap(head_center, color):
    """Follow the skull from its crown to the temple and nape."""
    head_width, head_length = fair.GUEST_BUILDS[PROFILE][LOOK][-2:]
    front_volume = .215 + LOOK * .009
    segments, layers = 40, 12
    vertices = [(0, head_center - head_length - .020, .235)]
    faces = []
    for layer in range(1, layers + 2):
        for side in range(segments):
            azimuth = math.tau * side / segments
            front = math.sin(azimuth)
            side_cut = (1.0 - front * front) ** 3
            edge = 1.70 - .36 * front - .34 * side_cut
            if IS_INES:
                sweep = math.cos(azimuth)
                edge = 1.78 - .46 * front - .27 * side_cut + .21 * max(0, front) * sweep
            elif FRINGED_BOB:
                edge = 1.90 - .45 * front
            elif PROFILE in ("Woman", "Girl", "Grandmother"):
                edge += .10 * (1.0 - front * front)
            latitude = edge * min(layer, layers) / layers
            rim = .94 if layer > layers else 1.0
            radial = math.sin(latitude) * rim
            vertices.append(((head_width + .018) * radial * math.cos(azimuth),
                             head_center - (head_length + .020) * math.cos(latitude) * rim,
                             .235 + (front_volume + .017) * radial * front))
    for side in range(segments):
        nxt = (side + 1) % segments
        faces.append((0, 1 + nxt, 1 + side))
        for layer in range(layers):
            a = 1 + layer * segments
            b = a + segments
            faces.append((a + side, a + nxt, b + nxt, b + side))
    fair.mesh(vertices, faces, color)


fair.guest_oval = round_guest_surface


def face_space(point, joint):
    x,y,z=point
    if joint.startswith(("Eye.", "Pupil.", "Brow.")):
        width, length = fair.GUEST_BUILDS[PROFILE][LOOK][-2:]
        xx = x*.49
        zz = 1.92+(z-2.056)*.51
        # Wrap the eyelid and iris to the same surface used by the head mesh.
        radial = math.sqrt(max(.13, 1-(xx/(width*.93))**2-((zz-1.96)/(length*1.04))**2))
        return (xx, -(.215+LOOK*.009)*1.13*radial + (y+.401)*.43+.007, zz)
    if IS_INES:
        return (x*.45, (y+.397)*.44-.200, 1.92+(z-2.056)*.51)
    return (x*.49, (y+.397)*.46-.215, 1.92+(z-2.056)*.51)


def sculpt(point):
    """Lengthen the legs and torso in bind space, including their joints."""
    x,y,z = point
    if z <= .92:
        return (x*.94,y,z*(1.26/.92))
    if z <= 1.58:
        return (x*.94,y,1.26+(z-.92)*(0.77/.66))
    return (x*.94,y,2.03+(z-1.58)*.90)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.file_preview_type = "NONE"
scene = bpy.context.scene
scene.render.fps = FPS
scene.unit_settings.system = "METRIC"


def material(name, hex_color):
    color = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    color = tuple(c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4 for c in color)
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Roughness"].default_value = .64
    return mat


palette = {name: material(name, color) for name, color in {
    **{role:fair.PALETTE[tint] for role,tint in APPROVED_COLORS.items()},
    "Shoes": fair.PALETTE["wood_dark"],
    "Eyes": "fff9ea", "Pupils": "201916", "Mouth": "3d1824", "Lip": "a65e48",
    "Tongue": "d64c5f", "Trim": "81654b",
    "Beer": "c57b24", "Foam": "fff1ce", "Cup": "854523",
    "Helmet": "cba032", "Visor": "58422c", "Badge": "f2dca1",
    **({
        "Shirt": "48263d", "Trousers": "302237", "Shoes": "2b1b26",
        "Hair": "382820", "Lapel": "734153", "Fur": "875834",
        "FurShade": "593724", "FurHighlight": "98683f", "FurGuard": "774b2d", "Brass": "b79756",
        "Pearl": "f2dbb9", "Garnet": "842c4f",
    } if IS_INES else {}),
}.items()}
arm = bpy.data.armatures.new(NAME)
rig = bpy.data.objects.new(NAME, arm)
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
rig.show_in_front = True
bpy.ops.object.mode_set(mode="EDIT")


def bone(name, head, tail, parent=None, connected=False):
    item = arm.edit_bones.new(name)
    if name.startswith(("Mouth","Eye.","Pupil.","Brow.")):
        mapped = face_space(head, name)
        # Keep the facial controls' vertical axis independent of the skin's curvature.
        head,tail=mapped,(mapped[0],mapped[1],mapped[2]+(tail[2]-head[2])*.51)
    item.head, item.tail = sculpt(head), sculpt(tail)
    if parent:
        item.parent = arm.edit_bones[parent]
        item.use_connect = connected


bone("Root", (0, 0, 0), (0, 0, .24))
bone("Body", (0, 0, .91), (0, 0, 1.57), "Root")
bone("Head", (0, 0, 1.59), (0, 0, 2.20), "Body")
bone("Mouth", (0, -.431, 1.83), (0, -.431, 1.98), "Head")
for side, sign in (("L", 1), ("R", -1)):
    shoulder, elbow, wrist = ((sign * .422, 0, 1.47), (sign * .548, 0, 1.16),
                              (sign * .587, -.012, .91))
    hip, knee, ankle = ((sign * .21, 0, .92), (sign * .22, .015, .52),
                        (sign * .245, 0, .17))
    bone("Upper." + side, shoulder, elbow, "Body")
    bone("Fore." + side, elbow, wrist, "Upper." + side, True)
    bone("Hand." + side, wrist, (wrist[0], -.03, .75), "Fore." + side, True)
    bone("Thigh." + side, hip, knee, "Root")
    bone("Shin." + side, knee, ankle, "Thigh." + side, True)
    bone("Foot." + side, ankle, (ankle[0], -.23, .12), "Shin." + side, True)
    eye = (sign * .182, -.388, 2.056)
    bone("Eye." + side, eye, (eye[0], eye[1], eye[2] + .12), "Head")
    bone("Pupil." + side, eye, (eye[0], eye[1], eye[2] + .1), "Eye." + side)
    brow = (sign * .176, -.372, 2.226)
    bone("Brow." + side, brow, (brow[0], brow[1], brow[2] + .095), "Head")
bpy.ops.object.mode_set(mode="OBJECT")
rig["forward"] = "-Y"
rig["fps"] = FPS
rig["root_motion"] = "In place. Godot moves each performer through the shot."

parts = []


def skin(obj, color, joint):
    if color:
        obj.data.materials.append(palette[color])
    hard = {"Trim","Helmet","Visor","Badge","Beer","Cup","iron","steel","gold","cream_dark"}
    for polygon in obj.data.polygons:
        name = obj.data.materials[polygon.material_index].name
        polygon.use_smooth = name not in hard
    layer = obj.data.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="POINT")
    colors=[(1,1,1,1)]*len(obj.data.vertices)
    for polygon in obj.data.polygons:
        tint=obj.data.materials[polygon.material_index].diffuse_color
        for vertex in polygon.vertices:
            colors[vertex]=tuple(tint)
    layer.data.foreach_set("color", [value for tint in colors for value in tint])
    obj.vertex_groups.new(name=joint).add(list(range(len(obj.data.vertices))), 1, "REPLACE")
    modifier = obj.modifiers.new("Festival rig", "ARMATURE")
    modifier.object = rig
    obj.parent = rig
    parts.append(obj)
    return obj


def loft(name, loops, color, joint):
    segments = len(loops[0])
    verts = [vertex for section in loops for vertex in section]
    faces = [tuple(reversed(range(segments)))]
    for row in range(len(loops) - 1):
        for i in range(segments):
            a, b = row * segments + i, row * segments + (i + 1) % segments
            faces.append((a, b, b + segments, a + segments))
    faces.append(tuple(range(len(verts) - segments, len(verts))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    return skin(obj, color, joint)


def ellipse(z, width, depth, y, segments, x=0):
    return [(x + math.cos(i * math.tau / segments) * width,
             y + math.sin(i * math.tau / segments) * depth, z) for i in range(segments)]


def rings(name, profiles, color, joint, segments=14):
    """(height, half width, half depth, forward/back centre) from bottom to top."""
    return loft(name, [ellipse(*profile, segments) for profile in profiles], color, joint)


def limb(name, sections, color, upper, lower):
    """Skin a continuous limb with a short transition around the bend."""
    count = 16
    obj = loft(name, [ellipse(z, width, depth, y, count, x)
                      for z, width, depth, x, y, _ in sections], color, upper)
    upper_weights = obj.vertex_groups[upper]
    lower_weights = obj.vertex_groups.new(name=lower)
    for row, section in enumerate(sections):
        weight = section[-1]
        indices = list(range(row * count, (row + 1) * count))
        if weight:
            upper_weights.add(indices, 1 - weight, "REPLACE")
            lower_weights.add(indices, weight, "REPLACE")


def oval(name, at, size, color, joint, angle=0, segments=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=12)
    obj = bpy.context.object
    obj.name = name
    rotation = Euler((0, angle, 0)).to_matrix()
    for vert in obj.data.vertices:
        vert.co = Vector(at) + rotation @ Vector([vert.co[i] * size[i] for i in range(3)])
    return skin(obj, color, joint)


def approved_part(name, joint, build, transform):
    with fair.district(name):
        build()
    vertices, faces, colors = fair.BATCHES.pop(name)
    data = bpy.data.meshes.new(name)
    data.from_pydata([transform(point) for point in vertices], [], faces)
    assert not data.validate(verbose=False)
    slots = list(dict.fromkeys(colors))
    for color in slots:
        role = next((role for role, tint in APPROVED_COLORS.items() if tint==color), None)
        if role is not None:
            data.materials.append(palette[role])
        else:
            data.materials.append(bpy.data.materials.get(color) or material(color,fair.PALETTE[color]))
    for polygon,color in zip(data.polygons,colors):
        polygon.material_index=slots.index(color)
    data.update()
    obj=bpy.data.objects.new(name,data)
    scene.collection.objects.link(obj)
    skin(obj,None,joint)


def outfit_proportions(point):
    x, length, depth = point
    hip_blend = min(1.0, max(0.0, (.18 - length) / .59))
    return (x * (1.01 - hip_blend * .16), -(depth - .213) * (.97 - hip_blend * .12),
            max(1.04, 1.23 + (length - .15) * .96))


shirt,trousers,skin_tint,hair,accent=fair.guest_colors(PROFILE,LOOK)
if IS_INES:
    oval("Neck", (0, .02, 1.695), (.116, .105, .146), "Skin", "Body")
else:
    approved_part("Approved fair outfit","Body",
                  lambda:fair.guest_torso(PROFILE,LOOK,shirt,trousers,skin_tint,accent,uniform=False),
                  outfit_proportions)
head_center=.87 if PROFILE in fair.CHILD_GUEST_ROLES else .96


def head_proportions(point):
    x, length, depth = point
    z = 1.96 + (length - head_center) * 1.04
    if IS_INES:
        z -= .36 * max(0, z - 2.045)
    return (x * .93, -(depth - .235) * 1.13, z)


approved_part("Approved fair head","Head",
              lambda:fair.guest_head(PROFILE,LOOK,0,skin_tint,hair,accent,animated=True),
              head_proportions)

chest,hip,_,_,_=fair.GUEST_BUILDS[PROFILE][LOOK]
child=PROFILE in fair.CHILD_GUEST_ROLES
arm_width=.097 if child else .106+chest*.02
leg_width=hip*.51
shoe_width=(.085,.098,.108)[LOOK] if child else (.103,.090,.123)[LOOK]
waist_width = .225 + hip * .39
shirt_profile = [
    (1.025, waist_width * .79, .113, .010),
    (1.065, waist_width * .86, .129, .007),
    (1.13, chest * .83, .150, .010),
    (1.27, chest * .92, .176, .013),
    (1.43, chest, .183, .009),
    (1.53, chest * .86, .151, .013),
    (1.605, chest * .53, .115, .009),
    (1.635, .112, .098, .008),
]
if IS_INES:
    shirt_profile[0:4] = [
        (1.025, waist_width * .96, .139, .010),
        (1.08, waist_width, .143, .010),
        (1.18, chest * .74, .145, .010),
        (1.29, chest * .86, .171, .010),
    ]
rings("Tailored coat" if IS_INES else "Tailored shirt", shirt_profile, "Shirt", "Body", segments=24)

if not IS_INES:
    cloth_rings = [(height,width,depth,-center) for height,width,depth,center in shirt_profile]

    def cloth_front(x, z):
        # The fair's authored length becomes negative Blender Y in fair.mesh().
        xx, _, height = outfit_proportions((x, -z, .213))
        _, depth_scale, _ = outfit_proportions((x, -z, 1.213))
        front = fair.guest_shirt_front(xx, height, cloth_rings)
        if PROFILE in ("Cook","Vendor"):
            # The hem sits over the trousers even when the hips fold into a seat.
            front += .034 * min(1.0,max(0.0,(z-.077)/.10))
        return .213 - front / depth_scale

    approved_part("Fitted festival uniform", "Body",
                  lambda:fair.guest_uniform(PROFILE,LOOK,chest,shirt,accent,trousers,True,cloth_front),
                  outfit_proportions)


def trousers_mesh():
    count = 16
    vertices, faces, weights = [], [], []

    def ring(z, width, depth, x, y, group_weights):
        start = len(vertices)
        vertices.extend(ellipse(z, width, depth, y, count, x))
        weights.extend([group_weights] * count)
        return list(range(start, start + count))

    def connect(lower, upper):
        for i in range(count):
            nxt = (i + 1) % count
            faces.append((lower[i], lower[nxt], upper[nxt], upper[i]))

    waist = ring(.93, waist_width, .129, 0, .012, {"Body": 1})
    top = ring(1.075, waist_width * .86, .117, 0, .010, {"Body": 1})
    connect(waist, top)
    faces.append(tuple(top))

    # Each thigh shares half of the waist and both share the fabric seam
    # from the front rise, under the crotch, to the back rise.
    fork = {4: waist[4], 12: waist[12]}
    for i in range(5, 12):
        angle = i * math.tau / count
        fork[i] = len(vertices)
        vertices.append((0, .012 + .129 * math.sin(angle), .93 + .112 * math.cos(angle)))
        weights.append({"Body": .42, "Thigh.L": .29, "Thigh.R": .29})

    profiles = [
        (.194, .66, .72, .244, .004, 1), (.242, .85, .85, .241, .006, 1),
        (.34, .95, .96, .235, .009, 1), (.443, .94, .98, .226, .012, .94),
        (.521, .97, 1.0, .22, .015, .52), (.589, .99, 1.04, .218, .02, .1),
        (.68, 1.06, 1.08, .214, .022, 0), (.773, 1.04, 1.06, .212, .024, 0),
    ]
    for side, sign in (("L", 1), ("R", -1)):
        thigh, shin = "Thigh." + side, "Shin." + side
        last = None
        for z, width, depth, x, y, bend in profiles:
            current = ring(z, width * leg_width, depth * leg_width, sign * x, y,
                           {thigh: 1 - bend, shin: bend})
            if last is None:
                faces.append(tuple(reversed(current)))
            else:
                connect(last, current)
            last = current
        if sign > 0:
            rise = [fork.get(i, waist[i]) for i in range(count)]
        else:
            rise = [waist[i] if 4 <= i <= 12 else fork[(8 - i) % count] for i in range(count)]
        connect(last, rise)

    mesh = bpy.data.meshes.new("Cut and sewn trousers")
    mesh.from_pydata(vertices, [], faces)
    assert not mesh.validate(verbose=False)
    mesh.update()
    obj = bpy.data.objects.new("Cut and sewn trousers", mesh)
    scene.collection.objects.link(obj)
    skin(obj, "Trousers", "Body")
    obj.vertex_groups["Body"].remove(list(range(len(vertices))))
    groups = {"Body": obj.vertex_groups["Body"]}
    for side in ("L", "R"):
        for joint in ("Thigh.", "Shin."):
            groups[joint + side] = obj.vertex_groups.new(name=joint + side)
    for index, influences in enumerate(weights):
        for joint, weight in influences.items():
            if weight:
                groups[joint].add([index], weight, "REPLACE")


trousers_mesh()

for side, sign in (("L", 1), ("R", -1)):
    oval("Inset eyelid rim." + side, (sign*.182,-.400,2.056), (.106,.059,.068), "Skin", "Eye."+side, .10*sign)
    oval("Recessed eye." + side, (sign*.182,-.423,2.056), (.090,.047,.055), "Eyes", "Eye."+side, .10*sign)
    oval("Pupil." + side, (sign*.177,-.470,2.055), (.029,.011,.029), "Pupils", "Pupil."+side)
    oval("Eye glint." + side, (sign*.177-.009,-.479,2.066), (.007,.005,.007), "Eyes", "Pupil."+side)
    oval("Brow." + side, (sign*.176,-.362,2.226), (.106,.042,.024), "Hair", "Brow."+side, .13*sign)
    if IS_INES:
        oval("Set-in coat shoulder." + side, (sign*.307,.009,1.407), (.124,.104,.102),
             "Shirt", "Upper."+side, -.42*sign)
    else:
        oval("Sleeve." + side, (sign*.367,.009,1.373), (arm_width*1.13,arm_width*1.09,.164),
             "Shirt", "Upper."+side, -.30*sign)
    arm_sections = [
        (.842,.079,.079,sign*.595,-.015,1), (.911,.11,.112,sign*.586,-.012,1),
        (1.03,.128,.123,sign*.57,-.009,1), (1.11,.133,.125,sign*.558,-.003,.91),
        (1.16,.131,.125,sign*.548,0,.48), (1.216,.134,.13,sign*.526,0,.1),
        (1.3,.146,.142,sign*.491,0,0), (1.401,.139,.136,sign*.45,.002,0),
        (1.466,.089,.092,sign*.423,0,0),
    ]
    limb("Continuous arm." + side,
         [(z,w*arm_width/.145,d*arm_width/.145,x-sign*.085*max(0,(z-1.16)/.306),y,weight)
          for z,w,d,x,y,weight in arm_sections],
         "Shirt" if IS_INES or PROFILE in ("Cook","Grandmother","Grandfather") or LOOK==2 else "Skin",
         "Upper."+side, "Fore."+side)
    if IS_INES:
        loft("Satin coat cuff." + side, [
            ellipse(.877, .071, .074, -.014, 20, sign * .592),
            ellipse(.894, .081, .082, -.014, 20, sign * .589),
            ellipse(.936, .093, .095, -.013, 20, sign * .583),
        ], "Lapel", "Fore." + side)
    oval("Hand." + side, (sign*.59,-.025,.858), (.070,.059,.097), "Skin", "Hand."+side)
    oval("Thumb." + side, (sign*.547,-.060,.898), (.035,.036,.056), "Skin", "Hand."+side)
    oval("Shoe sole." + side, (sign*.247,-.08,.046),
         (shoe_width*.94,.157,.045), "Trim", "Foot."+side)
    oval("Shoe." + side, (sign*.247,-.076,.125),
         (shoe_width*.94,.166,.095), "Shoes", "Foot."+side)


def mouth():
    # The front edge follows the cheek curve. Rings turn inward to form a
    # dark concave cavity whose inner wall holds the teeth and tongue.
    count = 20
    profile = [(1.12,-.401), (1.04,-.482), (.92,-.515), (.77,-.505),
               (.58,-.489), (.21,-.473), (.045,-.466)]
    verts, faces = [], []
    for size, depth in profile:
        for i in range(count):
            angle = i * math.tau / count
            across = math.cos(angle)
            curve = (size * across) ** 2
            verts.append((.254*size*across, depth + .042*curve,
                          1.83 + .114*size*math.sin(angle) + .021*curve))
    for row in range(len(profile)-1):
        for i in range(count):
            a, b = count*row+i, count*row+(i+1)%count
            faces.append((a, b, b+count, a+count))
    faces.append(tuple(range(len(verts)-count, len(verts))))
    faces.append(tuple(reversed(range(count))))
    mesh = bpy.data.meshes.new("Mouth with inner wall")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("Mouth with inner wall", mesh)
    scene.collection.objects.link(obj)
    skin(obj, "Lip", "Mouth")
    mesh.materials.append(palette["Mouth"])
    for polygon in mesh.polygons[count*2:-1]:
        polygon.material_index = 1
    colors = mesh.color_attributes["Color"].data
    for index in range(count*3, len(verts)):
        colors[index].color = palette["Mouth"].diffuse_color


mouth()
teeth = oval("Upper tooth row", (0,-.491,1.892), (.154,.026,.031), "Eyes", "Mouth")
tongue = oval("Tongue seated in lower jaw", (0,-.486,1.775), (.125,.029,.027), "Tongue", "Mouth")
for interior in (teeth, tongue):
    group = interior.vertex_groups.new(name="FallenMouthInterior")
    group.add(list(range(len(interior.data.vertices))), 1.0, "REPLACE")


def make_ines_wardrobe():
    oval("Low chignon", (-.072, .217, 1.918), (.123, .114, .110), "Hair", "Head", -.26)
    oval("Chignon clasp", (-.127, .308, 1.929), (.067, .018, .018), "Brass", "Head", -.3)
    head_width = fair.GUEST_BUILDS[PROFILE][LOOK][-2]
    for sign in (-1, 1):
        ear_x = sign * (head_width * .92 * .99 + .017) * .93
        oval("Pearl stud", (ear_x, -.014, 1.866), (.018, .016, .018), "Pearl", "Head")
        loft("Satin lapel", [
            ellipse(1.293, .011, .017, -.156, 16, sign * .031),
            ellipse(1.425, .039, .026, -.160, 16, sign * .095),
            ellipse(1.501, .058, .026, -.134, 16, sign * .149),
            ellipse(1.547, .031, .019, -.116, 16, sign * .108),
        ], "Lapel", "Body")
        for z, y in ((1.097, -.136), (1.158, -.139), (1.219, -.150), (1.273, -.154)):
            oval("Antique brass coat button", (sign * .075, y, z),
                 (.017, .010, .017), "Brass", "Body", segments=12)

    # The undercoat follows the neck. Three continuous color bands define
    # the lighter guard hairs along the visible rim.
    sections, sides = 48, 16
    vertices, faces = [], []
    for section in range(sections):
        around = math.tau * section / sections
        x, y = math.cos(around), math.sin(around)
        bulk = 1.0 + .049 * math.sin(5 * around) + .042 * math.cos(9 * around)
        for side in range(sides):
            angle = math.tau * side / sides
            rib = bulk * (1.0 + .078 * math.sin(4 * angle + 5 * around)
                         + .055 * math.sin(11 * around - 2 * angle))
            radius = .061 * rib * math.cos(angle)
            vertices.append((x * (.164 + radius), .015 + y * (.127 + radius),
                             1.622 + .052 * y + .079 * rib * math.sin(angle)))
        previous = section * sides
        following = ((section + 1) % sections) * sides
        for side in range(sides):
            adjacent = (side + 1) % sides
            faces.append((previous + side, following + side, following + adjacent, previous + adjacent))
    mesh = bpy.data.meshes.new("Wrapped marten fur")
    mesh.from_pydata(vertices, [], faces)
    for tint in ("Fur", "FurShade", "FurHighlight"):
        mesh.materials.append(palette[tint])
    for polygon in mesh.polygons:
        cross_section = polygon.index % sides
        polygon.material_index = 1 if cross_section in (10, 11, 12, 13) else 2 if cross_section in (1, 2) else 0
    mesh.update()
    wrap = bpy.data.objects.new("Wrapped marten fur", mesh)
    scene.collection.objects.link(wrap)
    skin(wrap, None, "Body")

    # The pelt's overlapping locks trail from the shoulders to the clasp.
    for index in range(23):
        around = .20 - math.pi * 1.13 * index / 22
        x, y = math.cos(around), math.sin(around)
        length = .031 + .016 * (1.0 + math.sin(index * 2.4))
        z = 1.614 + .052 * y + .010 * math.cos(index * 1.7)
        tint = "FurGuard" if index % 4 == 0 else "FurHighlight" if index % 3 == 0 else "Fur"
        loft("Overlapping pelt lock", [
            ellipse(z-length, .004, .004, .015 + .174 * y, 8, .201*x*.91),
            ellipse(z-length*.48, .019, .015, .015 + .178 * y, 8, .215*x),
            ellipse(z+.011, .024, .018, .015 + .166 * y, 8, .202*x),
            ellipse(z+.039, .014, .013, .015 + .150 * y, 8, .194*x),
        ], tint, "Body")
    rings("Tapered marten tail", [
        (1.285,.016,.019,-.205), (1.318,.045,.037,-.215),
        (1.37,.061,.034,-.211), (1.45,.075,.035,-.195),
        (1.522,.077,.040,-.177), (1.58,.065,.039,-.159),
    ], "Fur", "Body", 24)
    oval("Dark tail tip", (0, -.207, 1.312), (.034, .028, .033), "FurShade", "Body")
    oval("Brooch setting", (.044, -.218, 1.527), (.034, .014, .036), "Brass", "Body")
    oval("Brooch cabochon", (.044, -.229, 1.527), (.021, .010, .023), "Garnet", "Body")


if IS_INES:
    make_ines_wardrobe()

# Optional uniform builder uses the same facial rig and authored clips.
uniform = globals().get("uniform_builder")
if uniform:
    uniform.dress(globals())

# Equipment stays separate so the same guest rig can work in both shots.
cup_start = len(parts)
for obj in [
    rings("Beer mug", [(.79,.095,.084,-.149), (.82,.112,.103,-.149),
        (1.005,.124,.109,-.149), (1.035,.118,.106,-.149)], "Beer", "Hand.R"),
    oval("Beer foam", (0,-.149,1.03), (.117,.103,.039), "Foam", "Hand.R"),
    rings("Beer base", [(.786,.095,.087,-.149), (.828,.113,.104,-.149)], "Cup", "Hand.R"),
]:
    obj.location.x = -.59

helmet_start = len(parts)
rings("Helmet dome", [(2.24,.502,.433,.028), (2.33,.472,.403,.028),
    (2.47,.369,.326,.036), (2.535,.234,.198,.04), (2.57,.092,.084,.04)], "Helmet", "Head")
rings("Helmet brim", [(2.219,.495,.436,-.008), (2.246,.549,.496,-.018),
    (2.279,.503,.452,-.009)], "Visor", "Head")
oval("Helmet badge", (0,-.375,2.366), (.087,.059,.086), "Badge", "Head")


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    bpy.context.object.name = name
    return bpy.context.object


for part in parts:
    joint = part.vertex_groups[0].name
    for vertex in part.data.vertices:
        point = vertex.co
        if joint.startswith(("Mouth", "Eye.", "Pupil.", "Brow.")):
            point = face_space(point,joint)
        vertex.co = sculpt(point)

body = join(parts[:cup_start], "GuestBody")
mug = join(parts[cup_start:helmet_start], "BeerMug")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
helmet = join(parts[helmet_start:], "FireHelmet")

# Team17's Overcooked! 2 material describes readable tosses between players.
# Double Fine's Gang Beasts material describes physics-driven throwing and
# falling. The poses here use an original late arm snap, held recoil, wiping
# hand, split-second freeze on the reveal and a one-sided backward glance.
EXPRESSIONS = {
    # mouth width, opening, eye opening, brow lift, outside brow roll, pupil size
    "smile": (1, .57, .95, .005, 0, 1),
    "laugh": (1.08, .92, .63, .013, -9, 1),
    "blink": (1, .52, .09, -.012, -4, 1),
    "aim": (.80, .43, .75, -.014, -15, 1.02),
    "sip": (.48, .38, .75, -.02, -4, 1),
    "squint": (.79, .46, .12, -.023, -21, .93),
    "gasp": (.76, 1.11, 1.15, .047, 19, .77),
    "fear": (.80, 1.42, 1.25, .065, 23, .65),
    "closed": (.77, .45, .065, -.014, 6, .93),
    "fallen": (.66, .075, .048, -.025, 0, 1),
}


def pose(frame, lift=0, expression="smile", gaze=(0, 0), **angles):
    width, opening, eyelids, raised, brow_roll, pupil_size = EXPRESSIONS[expression]
    for joint in rig.pose.bones:
        joint.rotation_mode = "QUATERNION"
        orient = joint.bone.matrix_local.to_quaternion()
        rotation = angles.get(joint.name, (0, 0, 0))
        offset = Vector((0, 0, lift if joint.name == "Root" else 0))
        scale = (1, 1, 1)
        if joint.name == "Mouth":
            scale = (width, opening, 1)
        elif joint.name.startswith("Eye."):
            scale = (1, eyelids, 1)
        elif joint.name.startswith("Pupil."):
            offset = Vector((gaze[0] * .009, 0, gaze[1] * .005))
            scale = (pupil_size, pupil_size, 1)
        elif joint.name.startswith("Brow."):
            side = 1 if joint.name.endswith(".L") else -1
            rotation = (0, side * brow_roll, 0)
            offset = Vector((0, raised * .59, raised))
        euler = Euler(tuple(math.radians(a) for a in rotation))
        joint.rotation_quaternion = orient.inverted() @ euler.to_quaternion() @ orient
        joint.location = orient.inverted() @ offset
        joint.scale = scale
        joint.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=joint.name)
        joint.keyframe_insert(data_path="location", frame=frame, group=joint.name)
        if joint.name == "Mouth" or joint.name.startswith(("Eye.", "Pupil.")):
            joint.keyframe_insert(data_path="scale", frame=frame, group=joint.name)


def action(name, end, loop=False):
    data = rig.animation_data_create()
    data.action = bpy.data.actions.new(name + ("-loop" if loop else ""))
    data.action.use_fake_user = True
    data.action.use_frame_range = True
    data.action.frame_start, data.action.frame_end = 0, end
    data.action["fps"] = FPS
    data.action["loop"] = loop
    return data.action


idle = action("Cheer", 40, True)
for frame, lift, lean, yaw, arm, face in ((0,0,0,-4,-34,"smile"), (8,.05,12,6,-63,"laugh"),
        (13,.13,-15,5,-106,"laugh"), (18,0,9,-2,-48,"blink"),
        (23,.09,-12,-7,-89,"laugh"), (32,0,3,-6,-42,"smile"), (40,0,0,-4,-34,"smile")):
    pose(frame, lift, face, (.45, 0), Body=(lean,-6,yaw), Head=(-lean*.68,3,-yaw*.7),
         **{"Upper.R":(arm,22,-6), "Upper.L":(arm+28,-19,8),
            "Fore.R":(-33,0,0), "Fore.L":(-58,0,0)})

action("Throw", 34, True)
for frame, torso, arm_angle, fore, lift, face in [(0,0,-18,-37,0,"smile"),
        (8,26,73,-88,-.06,"aim"), (12,19,87,-104,-.04,"aim"),
        (14,-16,-108,-31,.07,"gasp"), (18,-31,-72,-6,.015,"laugh"),
        (25,-8,-34,-28,0,"smile"), (34,0,-18,-37,0,"smile")]:
    pose(frame, lift, face, (.24, .17), Body=(torso*.44,torso*.17,torso), Head=(torso*-.25,0,-torso*.75),
         **{"Upper.R":(arm_angle,22,0), "Fore.R":(fore,0,0), "Hand.R":(torso*.6,0,0),
            "Upper.L":(-30-torso*.82,-19,0), "Fore.L":(-40,0,0),
            "Thigh.L":(-11-torso*.12,0,-6), "Shin.L":(9+max(0,torso*.47),0,0)})

action("Sip", 70, True)
for frame, upper, fore, head in [(0,-21,-39,0), (13,-37,-87,4),
                                 (23,-48,-121,-6), (40,-48,-121,-6), (57,-21,-39,0), (70,-21,-39,0)]:
    pose(frame, expression="sip" if 13 <= frame <= 40 else "smile",
         Head=(head,0,0), **{"Upper.R":(upper,0,16), "Fore.R":(fore,-8,9),
                                 "Hand.R":(36,0,0), "Fore.L":(-17,0,0)})

# Solve the held pose against the foam edge and lips. The tilted cup still
# follows the hand, so the lift into this pose can be edited as regular keys.
shoulder, rest_elbow, rest_wrist = [
    rig.data.bones[name].head_local for name in ("Upper.R", "Fore.R", "Hand.R")]
wrist = Vector(sculpt((-.190, -.343, 1.655)))
upper_length = (rest_elbow - shoulder).length
fore_length = (rest_wrist - rest_elbow).length
reach = wrist - shoulder
reach = reach.normalized() * min(reach.length, upper_length + fore_length - .006)
wrist = shoulder + reach
along = (upper_length**2 - fore_length**2 + reach.length_squared) / (2 * reach.length)
heading = reach.normalized()
bend = Vector((-.65, 0, -.8))
bend = (bend - heading * bend.dot(heading)).normalized()
elbow = shoulder + heading * along + bend * math.sqrt(max(0.0, upper_length**2 - along**2))
upper_aim = (rest_elbow - shoulder).rotation_difference(elbow - shoulder)
lower_aim = (upper_aim @ (rest_wrist - rest_elbow)).rotation_difference(wrist - elbow) @ upper_aim
cup_tilt = Euler((math.radians(16), 0, math.radians(75))).to_quaternion()
for frame in (23, 40):
    for name, before, target in [("Upper.R", Quaternion(), upper_aim),
                                 ("Fore.R", upper_aim, lower_aim),
                                 ("Hand.R", lower_aim, cup_tilt)]:
        joint = rig.pose.bones[name]
        rest = joint.bone.matrix_local.to_quaternion()
        joint.rotation_quaternion = rest.inverted() @ before.inverted() @ target @ rest
        joint.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=name)

action("Hose", 32, True)
for frame, angle in ((0,0), (16,12), (32,0)):
    pose(frame, expression="laugh" if frame == 16 else "smile", gaze=(.35,.15),
         Body=(9,0,angle), Head=(-7,0,-angle*.35),
         **{"Upper.L":(-54,-25,0), "Fore.L":(-33,0,0),
            "Upper.R":(-48,17,0), "Fore.R":(-38,0,0),
            "Thigh.R":(-16,0,0), "Shin.R":(21,0,0)})

action("TomatoHit", 33)
pose(0, expression="gasp", gaze=(-.8,.15), Head=(0,0,13), **{"Fore.R":(-29,0,0)})
pose(2, -.075, "squint", Body=(18,-13,8), Head=(20,-16,20),
     **{"Upper.R":(-87,22,-18), "Fore.R":(-79,0,0), "Upper.L":(-55,-35,9)})
pose(8, -.08, "squint", Body=(4,-6,2), Head=(12,2,-9),
     **{"Upper.R":(-61,-7,-12), "Fore.R":(-95,-19,13), "Upper.L":(-21,-25,0)})
pose(15, -.025, "blink", Body=(9,-5,-10), Head=(1,15,-16),
     **{"Upper.R":(-55,-23,11), "Fore.R":(-107,-15,0), "Upper.L":(-18,-22,0)})
pose(22, .035, "laugh", (.6,.1), Body=(-14,6,-12), Head=(-13,-9,18),
     **{"Upper.R":(-42,31,11), "Fore.R":(-56,0,0), "Upper.L":(-67,-22,0)})
pose(33, 0, "smile", (.36,0), Head=(1,0,8), **{"Fore.R":(-23,0,0)})

action("Startle", 19)
pose(0, expression="aim", **{"Fore.L":(-22,0,0), "Fore.R":(-21,0,0)})
pose(4, -.06, "gasp", (-.79,.38), Body=(11,6,-14), Head=(-5,3,42),
     **{"Upper.L":(-60,-41,0), "Upper.R":(-52,47,0), "Fore.L":(-28,0,0), "Fore.R":(-57,0,0)})
pose(10, -.11, "fear", (-.92,.42), Body=(17,10,3), Head=(-17,-6,37),
     **{"Upper.L":(-87,-43,0), "Upper.R":(-65,25,0), "Fore.R":(-68,0,0),
        "Thigh.L":(-25,0,0), "Shin.L":(38,0,0), "Shin.R":(23,0,0)})
pose(19, -.03, "fear", (-.8,.32), Body=(-10,2,-17), Head=(2,4,63),
     **{"Upper.L":(-32,-30,0), "Upper.R":(-82,17,0), "Fore.R":(-65,0,0), "Thigh.R":(-28,0,0)})

action("Stumble", 18)
pose(0, expression="fear", Body=(-16,9,7), Head=(-4,-6,-40),
     **{"Upper.L":(-81,-35,-8), "Upper.R":(-33,40,7), "Thigh.R":(-35,0,0)})
pose(5, -.22, "squint", Body=(-37,-19,11), Head=(25,7,-18),
     **{"Upper.L":(-98,-39,0), "Fore.L":(-36,0,0), "Upper.R":(-93,34,-6),
        "Thigh.L":(-27,0,0), "Shin.L":(75,0,0), "Thigh.R":(31,0,0)})
pose(10, -.19, "fear", (-.9,.1), Body=(-35,15,14), Head=(23,-17,53),
     **{"Upper.L":(-114,-37,0), "Upper.R":(-32,33,0), "Thigh.L":(-14,0,0),
        "Shin.L":(30,0,0), "Thigh.R":(-36,0,0), "Shin.R":(23,0,0)})
pose(18, 0, "fear", (-.7,.05), Body=(-17,1,-9), Head=(-1,4,62),
     **{"Upper.L":(-17,-17,0), "Upper.R":(-88,20,0), "Fore.R":(-76,0,0)})

action("Panic", 18, True)
for frame, stride, lift, turn in [(0,49,.015,64), (4,14,.12,71), (8,-48,.023,37),
                                  (13,-9,.16,27), (16,22,.09,51), (18,49,.015,64)]:
    pose(frame, lift, "fear", (-.8,.25), Body=(-21,stride*.12,-turn*.18), Head=(13,7,turn),
         **{"Thigh.L":(-stride,0,-4), "Thigh.R":(stride*.91,0,4),
            "Shin.L":(11+max(0,stride)*1.22,0,0), "Shin.R":(8+max(0,-stride)*1.08,0,0),
            "Upper.R":(-55+stride*.72,22,0), "Upper.L":(-54-stride*.65,-18,0),
            "Fore.R":(-77,0,0), "Fore.L":(-73,0,0)})

action("Hit", 25)
pose(0, expression="fear", **{"Fore.L":(-24,0,0), "Fore.R":(-24,0,0)})
pose(5,.13, "fear", Body=(20,0,12), Head=(18,0,-9), **{"Upper.L":(-113,-49,0), "Upper.R":(-123,55,0)})
pose(11,.28, "squint", Body=(44,0,-19), Head=(-16,0,4),
     **{"Upper.L":(-165,-36,0), "Upper.R":(-153,47,0), "Thigh.L":(-47,0,0), "Thigh.R":(28,0,0)})
pose(25, expression="closed", Body=(12,0,-13), Head=(12,0,14),
     **{"Upper.L":(-105,-50,0), "Upper.R":(-66,35,0), "Thigh.L":(-27,0,0), "Shin.L":(48,0,0)})

if uniform:
    idle = uniform.actions(globals())
rig.animation_data.action = idle
scene.frame_set(0)
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
bpy.context.view_layer.objects.active = body
for equipment in (mug, helmet):
    equipment.hide_set(True)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            area.spaces.active.shading.color_type = "MATERIAL"
            area.spaces.active.region_3d.view_distance = 4.7
            area.spaces.active.region_3d.view_location = (0, 0, 1.2)
bpy.context.preferences.filepaths.save_version = 0
suffix = "" if PROFILE=="Man" and LOOK==0 else "_"+PROFILE+("_"+str(LOOK+1) if LOOK>0 else "")
export_path = OUT / (NAME + suffix)
if IS_INES:
    export_path = OUT.parent / "Stage2_Ines" / "Stage2_Ines"
    export_path.parent.mkdir(exist_ok=True)
if uniform:
    export_path = uniform.destination(PROFILE)
    for equipment in (mug, helmet):
        bpy.data.objects.remove(equipment, do_unlink=True)
if IS_INES or not suffix or uniform:
    bpy.ops.wm.save_as_mainfile(filepath=str(export_path.with_suffix(".blend")))
if not uniform:
    for equipment in (mug, helmet):
        equipment.hide_set(False)
bpy.ops.export_scene.gltf(filepath=str(export_path.with_suffix(".glb")),
                          export_animation_mode="ACTIONS",
                          export_vertex_color="NONE")
