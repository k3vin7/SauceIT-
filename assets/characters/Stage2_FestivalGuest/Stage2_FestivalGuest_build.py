"""Build the shared Tomatina / Texas Fair cast in Blender 5.2.

Run with --background --factory-startup --python Stage2_FestivalGuest_build.py
and append -- Woman 2, another role and 1-based look, or -- Ines. Default Man 1
is the editable sample. The firefighter builder also uses the shared rig.
"""
import importlib.util
import math
import sys
from pathlib import Path

import bpy
import bmesh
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
chest,hip,_,head_width,head_length = fair.GUEST_BUILDS[PROFILE][LOOK]
child = PROFILE in fair.CHILD_GUEST_ROLES
elder = PROFILE in ("Grandmother", "Grandfather")
crew = bool(globals().get("uniform_builder"))
cap = (PROFILE, LOOK) in {("Boy", 0), ("Boy", 1), ("Vendor", 0), ("Vendor", 2), ("Girl", 1)}
chef = PROFILE == "Cook"
hair_style = {
    "Man": ("crop", "quiff", "buzz"), "Woman": ("pony", "wave", "bob"),
    "Boy": ("crop", "crop", "curls"), "Girl": ("tails", "pony", "buns"),
    "Grandmother": ("bun", "curls", "bob"), "Grandfather": ("part", "bald", "wave"),
    "Cook": ("crop", "bun", "crop"), "Vendor": ("crop", "part", "pony")
}[PROFILE][LOOK]
if crew or IS_INES:
    hair_style = "crop" if crew else "part"
hw = head_width * .93
hd = (.215 + LOOK*.009) * 1.13
hh = head_length * 1.04
eye_x = hw * (.398, .421, .374)[LOOK]
eye_z = 1.937 if child else 1.95 if elder else 1.942
shoulder_x = .422 if crew else chest * .86
elbow_x = .548 if crew else max(chest, .295) + .106
wrist_x = .587 if crew else elbow_x + .036
hip_x = .21 if crew else .084 + hip * .304
ankle_x = .245 if crew else hip_x + .035


def face_space(point, joint):
    x,y,z = point
    if joint.startswith(("Eye.", "Pupil.", "Brow.")):
        xx = x * eye_x / .182
        zz = eye_z + (z-2.056) * (.66 if child else .56)
        radial = math.sqrt(max(.1, 1-(xx/hw)**2-((zz-1.96)/hh)**2))
        return xx, -hd*radial + (y+.412)*.39, zz
    # Wrap the corners into the cheeks. The mouth bone scales around the lips.
    xx = x * hw * (1.13 if child else 1.23)
    zz = 1.822 + (z-1.83)*.405
    radial = math.sqrt(max(.15, 1-(xx/hw)**2-((zz-1.96)/hh)**2))
    return xx, -hd*radial + (y+.43)*.29, zz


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
    # Keep each costume in the fair palette family while breaking repeated colour pairs.
    "Shirt": {
        "Man": ("396787","9a4939","566349"), "Woman": ("a24246","367567","385681"),
        "Boy": ("688344","325d90","b65d36"), "Girl": ("327584","91465b","688044"),
        "Grandmother": ("99424a","536944","385578"), "Grandfather": ("396653","395a73","7f3e38"),
        "Vendor": ("a44438","505f46","285b75"), "Cook": ("f1dfbe","e7d4ae","f2e7d4")
    }[PROFILE][LOOK],
    "Frame": "392d31",
    "Shoes": (("b04d37","28566c","d19537") if child else
              ("382722","222733","502b25") if chef or elder else
              ("673c2a","314755","423333"))[LOOK],
    "Sole": "efe0bb" if child or PROFILE=="Woman" else ("ac7649","1a2029","845b3b")[LOOK],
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
    shoulder, elbow, wrist = ((sign * shoulder_x, 0, 1.47), (sign * elbow_x, 0, 1.16),
                              (sign * wrist_x, -.012, .91))
    hip_joint, knee, ankle = ((sign * hip_x, 0, .92), (sign * (hip_x+.016), .015, .52),
                        (sign * ankle_x, 0, .17))
    bone("Upper." + side, shoulder, elbow, "Body")
    bone("Fore." + side, elbow, wrist, "Upper." + side, True)
    bone("Hand." + side, wrist, (wrist[0], -.03, .75), "Fore." + side, True)
    bone("Thigh." + side, hip_joint, knee, "Root")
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
        polygon.use_smooth = name not in hard and name not in {"Hair","Shoes","Scarf","Shirt"}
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
oval("Neck", (0, .018, 1.674), (.113, .109, .155), "Skin", "Body")


def guest_head():
    # Shape the crown, jaw and temples separately. The eyes and lip rim follow
    # the same cheek section, so even the narrow faces keep their expressions.
    jaw = (.96, .87, 1.09)[LOOK] if not child else 1.04
    profiles = []
    for i in range(1, 18):
        a = math.pi*i/18
        t = -math.cos(a)
        r = math.sin(a)
        width = hw*r*(1+(jaw-1)*max(0, -t-.30)*1.55)
        profiles.append((1.96+hh*t, width, hd*r, 0))
    rings("Cheeks and jaw", profiles, "Skin", "Head", 24)
    for sign in (-1,1):
        oval("Ear", (sign*hw*(.90 if hair_style=="bob" else .96),.013,1.90), (.036,.039,.056), "Skin","Head")
    nose = (.042,.032,.052)[LOOK] * (.76 if child else 1)
    oval("Nose", (0,-hd+.011,1.883), (nose,.045 if not child else .032,nose*.92), "Skin","Head")
    # Contoured hairline continues beneath the cap, down into the nape.
    style = hair_style
    loops = []
    for step in range(0 if style=="bald" else 12):
        loop = []
        for i in range(24):
            a = math.tau*i/24
            x,front = math.cos(a),-math.sin(a)
            edge = 1.61 - .44*front - .20*x**6
            if style in ("part","quiff","wave","pony"):
                edge += front**2 * (.20*x - .10)
            if style == "bob":
                edge += .77*(1-max(0,front)**2)
            angle = max(.065,edge)*(1-.96*max(0,step-1)/10)
            r = .91 if step==0 else 1.0
            thick = .012 if style=="buzz" or cap or chef else .026
            loop.append(((hw+thick)*math.sin(angle)*x*r,
                         -(hd+thick)*math.sin(angle)*front*r,
                         1.96+(hh+thick)*math.cos(angle)*r))
        loops.append(loop)
    if style=="bald":
        # Open crown with a continuous horseshoe of hair behind the ears.
        for sign in (-1,1):
            oval("Silver temple", (sign*hw*.935,.050,1.998), (.035,.094,.096),"Hair","Head")
        oval("Nape", (0,.176,1.975), (hw*.86,.096,.137),"Hair","Head")
    else:
        loft("Hairline",loops,"Hair","Head")
    if style in ("pony","bun","wave") and not chef:
        for sign in (-1,1):
            oval("Temple curl",(sign*hw*.886,-.069,1.989),(.042,.065,.118),"Hair","Head",sign*.12)
    if style == "bun":
        oval("Bun",(-.039,.223,2.106 if not chef else 1.953),(.13,.113,.125),"Hair","Head")
    elif style == "pony":
        oval("Tie",(-hw*.73,.17,2.076),(.075,.071,.068),"Scarf","Head")
        oval("Ponytail",(-hw*1.15,.19,1.985),(.098,.086,.199),"Hair","Head",.54)
    elif style in ("tails","buns"):
        for sign in (-1,1):
            puffs = style=="buns"
            oval("Tie",(sign*hw*.85,.101,2.04),(.066,.066,.073),"Scarf","Head")
            oval("Pigtail",(sign*(hw+.037),.113,2.112 if puffs else 1.961),
                 (.098,.110,.112 if puffs else .164),"Hair","Head",-.46*sign)
    elif style=="curls":
        for i in range(9):
            a = i*math.tau/9
            oval("Curl",(.79*hw*math.cos(a),hd*.72*math.sin(a),2.125+.026*math.cos(3*a)),
                 (.097,.109,.111),"Hair","Head",a)
    elif style in ("wave","quiff","part"):
        oval("Swept fringe",(.028,-hd*.52,2.168), (hw*.87,.117,.097),"Hair","Head",.26)
        if style=="wave":
            for sign in (-1,1):
                oval("Side wave",(sign*hw*.86,.070,1.975),(.068,.137,.19),"Hair","Head",sign*.14)
    if PROFILE=="Man" and LOOK==2:
        rings("Beard",[(1.682,.104,.109,-.066),(1.735,.188,.165,-.049),
                        (1.798,.225,.205,-.032),(1.862,.244,.154,-.015)],"Hair","Head",18)
    if PROFILE=="Grandfather" and LOOK!=1 or PROFILE=="Cook" and LOOK==0:
        for sign in (-1,1):
            oval("Moustache",(sign*.044,-hd*.968,1.852),(.051,.022,.022),"Hair","Head",sign*.26)
    if elder and LOOK!=2 or PROFILE=="Man" and LOOK==1:
        for sign in (-1,1):
            bpy.ops.mesh.primitive_torus_add(major_segments=12,minor_segments=5,major_radius=1,minor_radius=.083)
            rim=bpy.context.object
            for v in rim.data.vertices:
                x,z,d=v.co
                v.co=(sign*eye_x+x*.068,-hd-.022+d*.070+sign*x*.018,eye_z+z*(.045 if LOOK else .056))
            skin(rim,"Frame","Head")
            start = Vector((sign*(eye_x+.068),-hd-.004,eye_z))
            end = Vector((sign*hw,.027,1.939))
            bar = oval("Temple arm",(0,0,0),(.007,.007,(end-start).length*.51),"Frame","Head")
            rotation = Vector((0,0,1)).rotation_difference(end-start)
            for v in bar.data.vertices:
                v.co = rotation @ v.co + (start+end)*.5
        oval("Bridge",(0,-hd-.039,eye_z+.004), (eye_x-.056,.009,.009),"Frame","Head")
    if chef or cap:
        headwear(chef)


def headwear(toque):
    # One fitted band for every skull. The visor starts inside the front arc.
    w,d = hw+.025,hd+.024
    z = 1.96+hh*.39
    if toque:
        rings("Toque band", [(z,w,d,0),(z+.095,w*1.02,d*1.02,0),
                              (z+.151,w*.97,d*.96,0)], "Eyes","Head",20)
        rings("Toque piping",[(z+.017,w+.004,d+.004,0),(z+.031,w+.004,d+.004,0)],"Scarf","Head",20)
        h = (.33,.277,.365)[LOOK]
        loops = []
        for height,r in ((.089,.98),(.131,1.12),(h-.079,1.19),(h-.022,1.03),(h,.67)):
            loop = ellipse(z+height,w*r,d*r,.025,32)
            loops.append([(x*(1+.05*(i%2)),y*(1+.05*(i%2)),a) for i,(x,y,a) in enumerate(loop)])
        loft("Pleated toque",loops,"Shirt","Head")
    else:
        rings("Cap",[(z,w,d,0),(z+.067,w,d,.002),(z+hh*.55,w*.79,d*.79,.006),
                     (z+hh*.73,w*.43,d*.42,.008),(z+hh*.77,w*.12,d*.12,.008)],"Scarf","Head",20)
        oval("Top button",(0,.008,z+hh*.77),(.031,.032,.016),"Badge","Head")
        brim=[]
        for dz in (0,.023):
            row=[]
            for i in range(20):
                a=math.tau*i/20
                row.append((w*.88*math.cos(a),-d*.89+.131*math.sin(a),
                            z+dz+.029-.047*math.cos(a)**2+.018*math.sin(a)))
            brim.append(row)
        loft("Curved visor",brim,"Scarf" if LOOK else "Badge","Head")
        oval("Cap patch",(0,-d+.009,z+.081),(.048,.024,.038),"Badge","Head")


guest_head()

arm_width=.097 if child else .087+chest*.083
leg_width=.073+hip*.233
shoe_width = .115 if child else .128 + (hip-.27)*.15
waist_width = hip_x + leg_width + .012
shirt_profile = [
    (.994, waist_width * .952, .164, .010),
    (1.059, waist_width * .966, .169, .007),
    (1.13, (chest + waist_width) * .46, .162, .010),
    (1.27, chest * (.84 if PROFILE=="Woman" else .92), .176, .013),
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
if (PROFILE, LOOK) in {("Man",2),("Grandfather",1),("Cook",0)}:
    shirt_profile[1:4] = [(1.065,waist_width*1.04,.195,-.012),
                          (1.176,chest*1.02,.235,-.022),
                          (1.297,chest*1.01,.219,-.011)]
rings("Tailored coat" if IS_INES else "Tailored shirt", shirt_profile, "Shirt", "Body", segments=24)

if not IS_INES:
    rings("Collar",[(1.577,chest*.695,.148,.009),(1.606,chest*.55,.134,.007),
                    (1.645,.123,.112,.008)],"Scarf","Body",20)
    cloth_rings = [(height,width,depth,-center) for height,width,depth,center in shirt_profile]

    def cloth_front(x, z):
        # The fair's authored length becomes negative Blender Y in fair.mesh().
        xx, _, height = outfit_proportions((x, -z, .213))
        _, depth_scale, _ = outfit_proportions((x, -z, 1.213))
        front = fair.guest_shirt_front(xx, height, cloth_rings)
        return .213 - front / depth_scale

    def outfit():
        if PROFILE not in ("Woman", "Man") or (PROFILE=="Man" and LOOK==2):
            fair.guest_uniform(PROFILE,LOOK,chest,shirt,accent,trousers,True,cloth_front)
            return
        panel = fair.guest_fabric_panel
        if PROFILE=="Woman" and LOOK==0:
            panel([(-.516,-.123,.123),(-.457,-.143,.14),(-.35,-.055,.075),
                   (-.296,-.006,.015)],cloth_front,accent)
            for z in (-.25,-.16,-.07):
                fair.guest_oval((0,z,cloth_front(0,z)+.011),(.014,.014,.008),"flag_ivory",8)
        elif PROFILE=="Woman" and LOOK==2:
            # Rugby stripe and a narrow second welt.
            for z, height in ((-.345,.073),(-.248,.019)):
                panel([(z,-.271,.271),(z+height,-.268,.268)],cloth_front,accent)
        elif LOOK==1:
            # Narrow V-neck with a contrast placket, or a wrap shirt.
            if PROFILE=="Man":
                panel([(-.525,-.092,.092),(-.45,-.125,.125),(-.27,-.012,.012)],
                      cloth_front,"flag_ivory")
                panel([(-.49,-.025,.025),(-.416,-.019,.019),(-.3,-.01,.01)],cloth_front,accent,.026)
                for z in (-.21,-.095,.02):
                    fair.guest_oval((0,z,cloth_front(0,z)+.012),(.012,.012,.009),"wood_dark",8)
            else:
                panel([(-.507,-.123,-.069),(-.393,-.02,.033),(-.24,.096,.14),
                       (-.068,.165,.195)],cloth_front,accent)
        else:
            for sign in (-1,1):
                rows = [(-.508,.12,.162),(-.409,.182,.232),(-.275,.171,.225),(.049,.132,.191)]
                panel([(z,a,b) if sign==1 else (z,-b,-a) for z,a,b in rows],cloth_front,accent)
            panel([(-.34,.032,.123),(-.294,.032,.123)],cloth_front,"flag_ivory")
    approved_part("Fitted festival uniform","Body",outfit,outfit_proportions)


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

    waist = ring(.918, waist_width, .165, 0, .012, {"Body": 1})
    belt = ring(.992, waist_width*.966, .157, 0, .012, {"Body": 1})
    top = ring(1.067, waist_width*.90, .149, 0, .010, {"Body": 1})
    connect(waist, belt)
    connect(belt, top)
    faces.append(tuple(top))

    # Each thigh shares half of the waist and both share the fabric seam
    # from the front rise, under the crotch, to the back rise.
    fork = {4: waist[4], 12: waist[12]}
    for i in range(5, 12):
        angle = i * math.tau / count
        fork[i] = len(vertices)
        vertices.append((0, .012 + .165 * math.sin(angle), .918 + .094 * math.cos(angle)))
        follow = .37 * min(1, (12-i)/3)
        weights.append({"Body": 1-2*follow, "Thigh.L": follow, "Thigh.R": follow})

    profiles = [
        (.143,.65,.65,.035,.002,1), (.198,.732,.73,.034,.004,1), (.228,.818,.83,.033,.006,1),
        (.337,.91,.94,.027,.013,1), (.458,.855,.896,.019,.017,.985),
        (.52,.865,.925,.016,.015,.5), (.58,.909,.948,.014,.012,.025),
        (.701,.988,1.04,.009,.009,0), (.762,1.045,1.08,.004,.008,0),
    ]
    for side, sign in (("L", 1), ("R", -1)):
        thigh, shin = "Thigh." + side, "Shin." + side
        last = None
        for z, width, depth, x, y, bend in profiles:
            current = ring(z, width * leg_width, depth * leg_width, sign * (hip_x+x), y,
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
        # Intermediate contour eases the thigh into the shared saddle.
        contour = []
        for below, above in zip(last, rise):
            contour.append(len(vertices))
            p = Vector(vertices[below]).lerp(Vector(vertices[above]),.51)
            p.y *= 1.061
            if abs(p.x) < hip_x:
                p.z -= .012 * abs(p.x)/hip_x
            vertices.append(tuple(p))
            weights.append({thigh:.72,"Body":.28})
        connect(last, contour)
        connect(contour, rise)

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
rings("Waistband",[(.962,waist_width*.99,.169,.012),(.998,waist_width*.975,.172,.009),
                   (1.012,waist_width*.971,.173,.008)],"Trim","Body",24)

for side, sign in (("L", 1), ("R", -1)):
    oval("Inset eyelid rim." + side, (sign*.182,-.400,2.056), (.106,.059,.068), "Skin", "Eye."+side, .10*sign)
    oval("Recessed eye." + side, (sign*.182,-.423,2.056), (.090,.047,.055), "Eyes", "Eye."+side, .10*sign)
    oval("Pupil." + side, (sign*.177,-.470,2.055), (.044,.015,.041), "Pupils", "Pupil."+side)
    oval("Eye glint." + side, (sign*.177-.009,-.484,2.066), (.010,.008,.010), "Eyes", "Pupil."+side)
    oval("Brow." + side, (sign*.176,-.421,2.205), (.098,.041,.023), "Hair", "Brow."+side, .13*sign)
    upper, fore, hand, foot = (prefix+"."+side for prefix in ("Upper","Fore","Hand","Foot"))
    long = IS_INES or PROFILE in ("Cook","Grandmother","Grandfather") or LOOK==2
    r = arm_width
    def arm_x(z):
        if z < 1.16:
            return sign*(elbow_x+(wrist_x-elbow_x)*min(1,(1.16-z)/.25))
        return sign*(elbow_x+(shoulder_x-elbow_x)*min(1,(z-1.16)/.31))

    # Ease into the elbow on both sides of the pivot, then narrow at the wrist.
    rows = [(.886,.51,1),(.95,.67,1),(1.054,.90,1),(1.113,.91,.94),
            (1.16,.85,.5),(1.211,.93,.06),(1.292,1.01,0),(1.367,.96,0)]
    limb("Arm."+side,[(z,w*r,w*r,arm_x(z),-.012*max(0,(1.16-z)/.25),bend)
                       for z,w,bend in rows], "Shirt" if long else "Skin",upper,fore)
    sleeve = [(1.254,1.09),(1.296,1.16),(1.417,1.32),(1.487,1.19),(1.539,.78),(1.558,.35)]
    loft("Shoulder seam."+side,
         [ellipse(z,w*r,w*r*1.03,0,16,arm_x(z)) for z,w in sleeve],"Shirt",upper)
    edge = .908 if long else 1.257
    radius = r*(.789 if long else 1.19)
    loft("Rolled hem."+side,[ellipse(z,radius,radius,-.012 if long else 0,16,arm_x(z))
                             for z in (edge-.009,edge+.03)],
         "Lapel" if IS_INES else "Scarf" if child or chef or elder else "Shirt",fore if long else upper)
    x = sign*wrist_x
    loft("Palm."+side,[ellipse(z,w,d,y,12,x) for z,w,d,y in [
        (.745,.039,.037,-.051),(.774,.072,.058,-.048),(.835,.081,.067,-.032),
        (.882,.069,.058,-.018),(.924,.051,.047,-.014)]],"Skin",hand)
    oval("Thumb."+side,(x-sign*.054,-.074,.853),(.035,.041,.064),"Skin",hand,.28*sign)
    # Flat tread and shaped heel under the ankle, continuous through a flexed knee.
    x = sign*ankle_x
    for name,mat,profiles in [
        ("Tread","Sole",[(0,.94,.203,-.071),(.026,1,.212,-.072),(.05,1,.208,-.071)]),
        ("Boot","Shoes",[(.043,.985,.206,-.071),(.092,.985,.208,-.075),
                         (.124,.95,.187,-.058),(.165,.91,.138,-.019),(.201,.945,.12,.002)])]:
        loft(name+"."+side,[ellipse(z,shoe_width*w,d,y,16,x) for z,w,d,y in profiles],mat,foot)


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
    obj.location.x = -wrist_x*.94

helmet_start = len(parts)
w, d = hw+.047, hd+.048
rings("Helmet dome", [(2.065,w,d,0),(2.137,w,d,0),(2.245,w*.84,d*.84,.01),
                      (2.313,w*.56,d*.54,.018),(2.337,w*.21,d*.21,.018)],"Helmet","Head",20)
rings("Helmet brim",[(2.059,w+.04,d+.055,-.021),(2.076,w+.049,d+.063,-.02),
                     (2.095,w+.036,d+.04,-.015)],"Helmet","Head",20)
rings("Helmet band",[(2.095,w+.003,d+.003,0),(2.126,w+.004,d+.004,0)],"Visor","Head",20)
oval("Helmet badge",(0,-d+.008,2.154),(.051,.023,.049),"Badge","Head")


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
# The head and the fabric panels come from different coordinate conventions.
# Unify winding before export so Godot can cull the insides consistently.
bm = bmesh.new()
bm.from_mesh(body.data)
bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
assert all(e.is_manifold for e in bm.edges), PROFILE
bm.to_mesh(body.data)
bm.free()
body.data.update()
mug = join(parts[cup_start:helmet_start], "BeerMug")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
helmet = join(parts[helmet_start:], "FireHelmet")

# Team17's Overcooked! 2 material describes readable tosses between players.
# Double Fine's Gang Beasts material describes physics-driven throwing and
# falling. The poses here use an original late arm snap, held recoil, wiping
# hand, split-second freeze on the reveal and a one-sided backward glance.
EXPRESSIONS = {
    # mouth width, opening, eye opening, brow lift, outside brow roll, pupil size
    "rest": (.84,.21,.88,.001,0,1.03),
    "shut": (.84,.21,.067,-.01,-3,1.03),
    "say": (.81,.78,.97,.012,5,1),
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


# At 1.5x playback a planted foot travels back about .16 m per frame.
# Solve in the sagittal plane for a short support phase and a tucked recovery.
# The hip and ankle keep their existing lateral offsets and the root stays in place.
def leg_pose(y, height, lift, pitch=0):
    thigh = Vector(sculpt((0,.015,.52))) - Vector(sculpt((0,0,.92)))
    shin = Vector(sculpt((0,0,.17))) - Vector(sculpt((0,.015,.52)))
    a,b = thigh.length,shin.length
    down = -thigh.z-shin.z + lift-height
    r = min(a+b-.0001, math.hypot(y,down))
    theta = math.atan2(y,down) - math.acos((a*a+r*r-b*b)/(2*a*r))
    flex = math.acos((r*r-a*a-b*b)/(2*a*b))
    upper = math.degrees(theta-math.atan2(thigh.y,-thigh.z))
    lower = math.degrees(theta+flex-math.atan2(shin.y,-shin.z))
    return upper, lower-upper, pitch-lower


def planted(angle_map, lift):
    for side in ("L","R"):
        for joint, angle in zip(("Thigh.","Shin.","Foot."),leg_pose(0,0,lift)):
            angle_map[joint+side] = (angle,0,0)
    return angle_map


def pose(frame, lift=0, expression="smile", gaze=(0, 0), **angles):
    if lift < 0 and rig.animation_data.action.name in {"Startle","TomatoHit","Throw-loop"}:
        planted(angles,lift)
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
            offset = Vector((0, raised * .45, raised * .68))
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
                                 (23,-48,-121,-2), (40,-48,-121,-2), (57,-21,-39,0), (70,-21,-39,0)]:
    pose(frame, expression="sip" if 13 <= frame <= 40 else "smile",
         Head=(head,0,0), **{"Upper.R":(upper,0,16), "Fore.R":(fore,-8,9),
                                 "Hand.R":(36,0,0), "Fore.L":(-17,0,0)})

# Solve the held pose against the foam edge and lips. The tilted cup still
# follows the hand, so the lift into this pose can be edited as regular keys.
shoulder, rest_elbow, rest_wrist = [
    rig.data.bones[name].head_local for name in ("Upper.R", "Fore.R", "Hand.R")]
wrist = Vector(sculpt((-.181, -hd-.041, 1.707)))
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
# Contact, compression, toe-off, tucked passing leg, reach, next contact.
steps = [(-.40,0,0),(-.24,0,0),(-.08,0,0),(.08,0,0),(.24,0,0),(.40,0,0),
         (.53,.086,15),(.59,.185,28),(.61,.288,42),(.57,.385,51),
         (.49,.433,55),(.33,.416,51),(.10,.357,40),(-.14,.28,25),
         (-.34,.22,12),(-.50,.17,2),(-.57,.12,-5),(-.53,.064,-6)]
for f in range(19):
    lift = (-.093,-.116,-.136,-.132,-.105,-.091,-.042,-.009,-.036)[f%9]
    swing = math.cos(math.tau*f/18)
    turn = 35+19*math.cos(math.tau*f/18-.4)
    joints = {}
    for side,phase,s in (("L",f%18,1),("R",(f+9)%18,-1)):
        y,h,pitch = steps[phase]
        for joint,angle in zip(("Thigh.","Shin.","Foot."),leg_pose(y,h,lift,pitch)):
            joints[joint+side] = (angle,0,0)
        joints["Upper."+side] = (-8+s*39*swing,-s*16,0)
        joints["Fore."+side] = (-77-s*13*swing,0,0)
    pose(f,lift,"fear",(-.8,.25),Body=(12,4*swing,7*swing),Head=(-9,5,turn),**joints)

action("Hit", 25)
pose(0, expression="fear", **{"Fore.L":(-24,0,0), "Fore.R":(-24,0,0)})
pose(5,.13, "fear", Body=(20,0,12), Head=(18,0,-9), **{"Upper.L":(-113,-49,0), "Upper.R":(-123,55,0)})
pose(11,.28, "squint", Body=(44,0,-19), Head=(-16,0,4),
     **{"Upper.L":(-165,-36,0), "Upper.R":(-153,47,0), "Thigh.L":(-47,0,0), "Thigh.R":(28,0,0)})
pose(25, expression="closed", Body=(12,0,-13), Head=(12,0,14),
     **{"Upper.L":(-105,-50,0), "Upper.R":(-66,35,0), "Thigh.L":(-27,0,0), "Shin.L":(48,0,0)})

# Pose references (gameplay screenshot descriptions, no frame timings):
# PEAK campfire group https://gnn.gamer.com.tw/detail.php?sn=287348
# Seated scouts hold their hands out in front with the hips anchored.
# New Horizons plaza https://www.actugaming.net/animal-crossing-new-horizons-happy-home-440415/
# The raised arms read separately from the torso even in a crowd.
# Original timing: eyes lead the turn, chest follows, then hold and settle.
# A reply anticipates with a small dip, opens one arm and trails off at the wrist.
# The adult seat is .71 above the floor, the hip is .86. Keep soles level.
def shelter_actions():
    handed = 1 if elder or (LOOK + fair.GUEST_ROLES.index(PROFILE)) % 2 else -1
    energy = 1.24 if child else .72 if elder else 1
    for seated in (False,True):
        for reply in (False,True):
            name = ("SeatedTalk" if seated else "Talk") if reply else ("Seated" if seated else "Idle")
            clip = action(name, 60 if reply else 128, True)
            if name=="Idle":
                preview = clip
            # Frame, breath, focus, emphasis, expression. Quiet beats separate blinks.
            beats = [
                (0,0,0,0,"rest"),(12,.68,0,0,"rest"),(22,1,.12,0,"rest"),
                (25,.92,.36,0,"shut"),(28,.82,.72,0,"rest"),(36,.3,1,.18,"rest"),
                (53,-.86,.97,.13,"rest"),(65,-.1,.75,.05,"rest"),
                (76,.79,-.12,0,"rest"),(90,.63,-.42,0,"rest"),(103,-.47,-.39,0,"rest"),
                (116,-.82,-.06,0,"rest"),(128,0,0,0,"rest")
            ] if not reply else [
                (0,0,0,0,"rest"),(5,-.76,.1,-.10,"shut"),(9,.23,.25,.36,"smile"),
                (13,.88,.19,.82,"rest"),(17,1,.09,1,"say"),(21,.4,0,.93,"rest"),
                (26,-.12,-.16,.8,"smile"),(31,.43,-.23,.64,"rest"),
                (36,.64,-.23,.73,"say"),(41,-.27,-.17,.43,"rest"),
                (46,.21,.02,.24,"smile"),(51,-.33,.04,.05,"rest"),(60,0,0,0,"rest")
            ]
            for f,breath,turn,gesture,expression in beats:
                joints = {}
                for side,s in (("L",1),("R",-1)):
                    if seated:
                        bend = 77.1 if not child else 82 + s*4*breath
                        joints["Thigh."+side] = (-bend,0,0)
                        joints["Shin."+side] = (bend,0,0)
                    wave = gesture*energy if s==handed else .11*gesture
                    # The mug in the seated elders' right hand stays upright.
                    hold = seated and elder and s==-1
                    if hold:
                        wave = 0
                    elbow = -65 if hold else -43 if seated else (-17,-31,-11)[LOOK]
                    angle = (-10 if seated else (-4,-7,0)[LOOK]) - s*2 - 1.25*breath
                    if not seated and s != handed and (child or chef or elder):
                        elbow -= 18
                        angle -= 7
                    joints["Upper."+side] = (angle-27*wave,-s*(2+14*wave),-s*3)
                    joints["Fore."+side] = (elbow-41*wave-3*breath,0,-s*(6 if hold else 28 if seated else 9))
                    joints["Hand."+side] = ((81+3*breath) if hold else 9*wave, s*wave*21,0)
                lean = (-6 if seated else (6 if elder else 0)) + (-5 if seated and elder else -1)
                pose(f,expression=expression,gaze=(handed*turn*.77,.24*breath),
                     Body=(lean+breath*1.65,handed*(breath*1.1+turn*1.65),handed*turn*4),
                     Head=(-lean*.65+breath*(5 if reply else 1.8),-handed*(2+gesture*5),
                           handed*turn*16*energy), **joints)
    return preview


if not uniform and not IS_INES:
    idle = shelter_actions()

if uniform:
    idle = uniform.actions(globals())
rig.animation_data.action = idle
scene.frame_end = int(idle.frame_end)
rig["actions"] = ", ".join(a.name for a in bpy.data.actions)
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
