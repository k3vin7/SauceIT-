"""Build the La Tomatina environment kit and its Godot mesh library."""
import math
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.file_preview_type = "NONE"
bpy.context.preferences.filepaths.save_version = 0
bpy.context.scene.unit_settings.system = "METRIC"
bpy.context.scene.render.engine = "BLENDER_EEVEE"
bpy.context.scene.view_settings.view_transform = "Standard"

palette = {
    "Cream": "E8CDA8", "Lime": "F1DFC0", "Peach": "DDAA87", "Sand": "CEB395",
    "Stone": "A8998C", "Slate": "63737F", "Grout": "83786C", "Ochre": "D6A660",
    "Terracotta": "B85737", "RoofLight": "D77952", "RoofDark": "943F30",
    "Door": "754432", "Wood": "93623F", "Glass": "416071", "Shade": "323944",
    "Red": "B72B29", "Scarlet": "E5412F", "Canvas": "F2DAB3", "CanvasDark": "B98963",
    "Leaf": "758D49", "LeafLight": "9DAC64", "LeafDark": "576A3B",
    "Flame": "FF8328", "Gold": "FFD163", "Rubber": "30343D",
    "Chrome": "B7BFC2", "Blue": "566D88", "White": "FFF2D1",
    "PlasterSage": "B2BE92", "PlasterBlue": "9CB9BD", "PlasterHoney": "DEBA73",
    "RoofSlate": "7798AE", "RoofSage": "7F9B84", "RoofUmber": "B78A61",
    "RoofWine": "A86E7A", "RoofCopper": "B77856", "ShutterTeal": "3E716F",
    "ShutterWine": "8B4C51",
    "FlowerPink": "DA777B", "FlowerGold": "F0B957",
}


def linear(channel):
    return channel / 12.92 if channel <= .04045 else ((channel + .055) / 1.055) ** 2.4


def toon_material(name, color):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = color
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    output = tree.nodes.new("ShaderNodeOutputMaterial")
    emission = tree.nodes.new("ShaderNodeEmission")
    tint = tree.nodes.new("ShaderNodeMixRGB")
    tint.blend_type = "MULTIPLY"
    tint.inputs[0].default_value = 1
    tint.inputs[1].default_value = color
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "CONSTANT"
    ramp.color_ramp.elements.remove(ramp.color_ramp.elements[1])
    ramp.color_ramp.elements[0].color = (.46, .42, .47, 1)
    for at, shade in [(0.22, (.71, .67, .70, 1)), (0.52, (1, .96, .87, 1))]:
        ramp.color_ramp.elements.new(at).color = shade
    light = tree.nodes.new("ShaderNodeShaderToRGB")
    diffuse = tree.nodes.new("ShaderNodeBsdfDiffuse")
    tree.links.new(diffuse.outputs[0], light.inputs[0])
    tree.links.new(light.outputs[0], ramp.inputs[0])
    tree.links.new(ramp.outputs[0], tint.inputs[2])
    tree.links.new(tint.outputs[0], emission.inputs[0])
    tree.links.new(emission.outputs[0], output.inputs[0])
    return mat


materials = {
    name: toon_material(name, tuple(linear(int(hex_color[i:i + 2], 16) / 255)
                                    for i in (0, 2, 4)) + (1,))
    for name, hex_color in palette.items()
}
parts = []
models = []
ZFIGHT_PLANE_EPSILON = .001
ZFIGHT_SURFACE_GAP = .003


def paint(obj, color):
    obj.data.materials.append(materials[color])
    parts.append(obj)
    return obj


def box(at, size, color, tilt=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    obj = bpy.context.object
    obj.dimensions = size
    obj.rotation_euler.x = tilt
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return paint(obj, color)


def cone(at, lower, upper, height, color, sides=8, rotate=0):
    bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=lower, radius2=upper,
                                   depth=height, location=at, rotation=(rotate, 0, 0))
    return paint(bpy.context.object, color)


def gem(at, scale, color, subdivisions=2):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdivisions, radius=1, location=at)
    obj = bpy.context.object
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return paint(obj, color)


def gable(width, depth, base, rise, color):
    x, y = width / 2, depth / 2
    vertices = [(-x, -y, base), (x, -y, base), (0, -y, base + rise),
                (-x, y, base), (x, y, base), (0, y, base + rise)]
    mesh = bpy.data.meshes.new("Gable")
    mesh.from_pydata(vertices, [], [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (0, 2, 5, 3), (2, 1, 4, 5)])
    obj = bpy.data.objects.new("Gable", mesh)
    bpy.context.collection.objects.link(obj)
    return paint(obj, color)


def separate_coplanar_parts(model_name):
    """Push coincident outward faces apart before joining primitive parts.

    The kit is deliberately assembled from simple boxes.  When two decorative
    parts land on the same plane Blender exports both faces and Godot alternates
    between them at distance.  Extending the later face by three millimetres is
    visually imperceptible, keeps the silhouette intact, and gives the depth
    buffer an unambiguous winner.
    """
    bpy.context.view_layer.update()
    records = []
    for part_index, obj in enumerate(parts):
        world = obj.matrix_world
        normal_matrix = world.to_3x3().inverted().transposed()
        for face in obj.data.polygons:
            normal = (normal_matrix @ face.normal).normalized()
            centre = world @ face.center
            axis = max(range(3), key=lambda index: abs(normal[index]))
            keep = [index for index in range(3) if index != axis]
            coordinates = [world @ obj.data.vertices[index].co for index in face.vertices]
            bounds = (
                min(co[keep[0]] for co in coordinates), max(co[keep[0]] for co in coordinates),
                min(co[keep[1]] for co in coordinates), max(co[keep[1]] for co in coordinates),
            )
            records.append((part_index, obj, face, normal, normal.dot(centre), axis, bounds))

    move_faces = {}
    for left_index, left in enumerate(records):
        for right in records[left_index + 1:]:
            if left[0] == right[0] or left[5] != right[5]:
                continue
            if left[3].dot(right[3]) < .99999:
                continue
            if abs(left[4] - right[4]) > ZFIGHT_PLANE_EPSILON:
                continue
            a, b = left[6], right[6]
            overlap_u = min(a[1], b[1]) - max(a[0], b[0])
            overlap_v = min(a[3], b[3]) - max(a[2], b[2])
            if overlap_u <= .000001 or overlap_v <= .000001:
                continue
            target = right if right[0] >= left[0] else left
            move_faces[(target[0], target[2].index)] = target[3]

    vertex_deltas = {}
    for (part_index, face_index), world_normal in move_faces.items():
        obj = parts[part_index]
        local_delta = obj.matrix_world.inverted().to_3x3() @ (world_normal * ZFIGHT_SURFACE_GAP)
        face = obj.data.polygons[face_index]
        for vertex_index in face.vertices:
            key = (part_index, vertex_index)
            vertex_deltas[key] = vertex_deltas.get(key, Vector()) + local_delta
    for (part_index, vertex_index), delta in vertex_deltas.items():
        parts[part_index].data.vertices[vertex_index].co += delta
    for part_index in {key[0] for key in vertex_deltas}:
        parts[part_index].data.update()
    return len(move_faces)


def finish(name):
    fixed_faces = 0
    for _pass in range(12):
        fixed = separate_coplanar_parts(name)
        fixed_faces += fixed
        if fixed == 0:
            break
    if fixed_faces:
        print(f"ZFIGHT_FIXED {name} {fixed_faces} face passes")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.data.transform(obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    obj.name = obj.data.name = name
    colors = obj.data.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    for face in obj.data.polygons:
        face.use_smooth = False
        color = obj.data.materials[face.material_index].diffuse_color
        for loop in face.loop_indices:
            colors.data[loop].color = color
    obj.data.color_attributes.active_color = colors
    models.append(obj)
    parts.clear()
    return obj


def disc(x, y, z, r, color, depth=.06, sides=12):
    return cone((x,y,z),r,r,depth,color,sides,math.pi/2)


def fruit_badge(x,y,z,r):
    disc(x,y,z,r,"Cream")
    disc(x,y-.044,z,r*.78,"Scarlet")
    for sign in (-1,1):
        leaf=box((x+sign*.23*r,y-.09,z+.65*r),(.64*r,.035,.24*r),"LeafDark")
        leaf.rotation_euler.y=-sign*.43
    disc(x-.34*r,y-.093,z+.18*r,r*.135,"White",.025,6)


def rail(x,y,z,width):
    box((x,y+.24,z),(width,.68,.15),"Sand")
    for dz in (.19,.84):
        box((x,y,z+dz),(width,.075,.075),"Shade")
    for i in range(9):
        box((x+width*(i-4)*.12,y,z+.46),(.048,.048,.78),"Shade")


def window(x, y, z):
    box((x, y, z), (.91, .16, 1.03), "Wood")
    box((x, y - .09, z), (.65, .04, .76), "Glass")
    box((x, y - .12, z), (.07, .05, .78), "CanvasDark")
    box((x, y - .10, z - .52), (1.12, .39, .13), "Lime")


def house(name, height, body, roof, shutters, flowers):
    box((0, 0, .38), (7.8, 6.1, .76), "Stone")
    box((0, 0, height / 2), (7.65, 6, height), body)
    box((0, 0, height - .12), (7.93, 6.22, .26), "Lime")
    if name in ("HouseBlue","HousePeach"):
        box((0,0,height+.17),(8.4,6.7,.34),roof)
        box((1.22,.44,height+1.1),(3.8,4.1,1.7),body)
        box((1.22,.44,height+2.03),(4.05,4.3,.24),"Lime")
        window(1.22,-1.63,height+1.14)
        rail(0,-3.23,height+.35,7.8)
        for x in (-3.68,3.68):
            cone((x,-2.72,height+.71),.24,.35,.7,"Terracotta")
            gem((x,-2.72,height+1.39),(.46,.46,.73),"Leaf",1)
    else:
        gable(8.4,6.7,height,2.05,roof)
        box((0,0,height+2.06),(.28,6.75,.18),"RoofDark")
        for side in (-1,1):
            box((side*4.11,0,height+.04),(.21,6.73,.21),roof)
            rake=box((side*2.06,-3.35,height+1.01),(4.66,.13,.16),"Lime")
            rake.rotation_euler.y=side*.455
        x=-2.1 if name=="HouseSage" else 2.1
        box((x,.97,height+1.37),(.6,.68,1.74),"Door")
        box((x,.97,height+2.17),(.81,.87,.18),"Sand")
        disc(0,-3.375,height+.76,.46,"Cream")
        disc(0,-3.419,height+.76,.32,"Glass")
        box((0,-3.464,height+.76),(.06,.05,.65),"Wood")
    if name in ("HouseLime","HouseHoney"):
        rail(2.09,-3.71,height-2.18,3.1)
    box((-.8, -3.06, 1.22), (1.45, .24, 2.44), "Door")
    box((-.8, -3.2, 2.45), (1.75, .43, .16), "Sand")
    for x in (-2.8, 1.35, 2.95):
        window(x, -3.06, height - 1.5)
        for side in (-1, 1):
            box((x + side * .62, -3.16, height - 1.5), (.29, .13, .94), shutters)
    window(2.2, -3.06, 1.62)
    flower_box(-2.8, -3.32, height - 2.14, flowers)
    finish(name)


def flower_box(x, y, z, blooms):
    box((x, y, z + .13), (1.10, .37, .26), "Terracotta")
    box((x, y, z + .25), (1.14, .41, .08), "RoofUmber")
    for i in range(5):
        at = x + (i - 2) * .20
        rise = z + .36 + (i % 2) * .08
        gem((at, y, rise), (.15, .14, .15), ("Leaf", "LeafDark")[i % 2], subdivisions=1)
        gem((at, y - .08, rise + .12), (.084, .07, .08), blooms, subdivisions=1)


house("HouseCream", 6.1, "Cream", "Terracotta", "ShutterTeal", "FlowerPink")
house("HousePeach", 5.3, "Peach", "RoofWine", "Wood", "FlowerGold")
house("HouseLime", 7.0, "Lime", "RoofUmber", "ShutterWine", "FlowerPink")
house("HouseSage", 6.6, "PlasterSage", "RoofSage", "Wood", "FlowerGold")
house("HouseBlue", 6.0, "PlasterBlue", "RoofSlate", "ShutterTeal", "FlowerPink")
house("HouseHoney", 5.6, "PlasterHoney", "RoofCopper", "ShutterWine", "FlowerGold")

# Baked door panels are 2.25 x 2.72 x .16. Model in metres, then
# convert to their local unit space so existing edits remain authoritative.
def shop_front(name,color,kind):
    box((0,0,0),(2.25,.16,2.72),color)
    for x in (-.99,.99):
        box((x,-.11,0),(.15,.1,2.65),"Door")
    for x in (-.46,.46):
        box((x,-.1,.22),(.81,.09,1.69),"Shade")
        box((x,-.16,.29),(.72,.05,1.41),"Glass")
        box((x,-.21,.69),(.81,.06,.07),"CanvasDark")
        box((x,-.15,-.94),(.72,.07,.43),"Door")
        box((x,-.20,-.94),(.61,.04,.32),color)
        box((x*.32,-.22,-.29),(.055,.09,.24),"Gold")
    if kind==0:
        for i in range(7):
            box((0,-.25,.95-i*.175),(1.87,.075,.158),"ShutterTeal")
        box((0,-.28,-.24),(1.87,.09,.09),"Chrome")
    else:
        for i in range(9):
            x=(i-4)*.313
            cloth=color if i%2==0 else "White"
            box((x,-.44,1.37),(.313,.99,.08),cloth,.36)
            box((x,-.89,1.11),(.313,.08,.19),cloth)
            disc(x,-.89,1.02,.155,cloth,.078,8)
        box((0,-.22,1.74),(1.75,.14,.44),"Door")
        for x in (-.61,.61):
            box((x,-.31,1.74),(.35,.04,.05),"Gold")
        if kind==1:
            fruit_badge(0,-.32,1.74,.34)
            box((-.46,-.29,-.42),(.99,.38,.17),"Wood")
            for i in range(4):
                gem((-.82+i*.24,-.31,-.25),(.14,.14,.14),"Scarlet" if i%2 else "Flame",1)
        elif kind==2:
            disc(.24,-.32,1.76,.125,"Cream")
            disc(.24,-.36,1.76,.072,"Door")
            cone((0,-.38,1.74),.17,.24,.26,"White")
            box((0,-.39,1.58),(.61,.18,.046),"Gold")
        else:
            for i in range(3):
                roll=gem(((i-1)*.21,-.32,1.73),(.101,.1,.22),"Gold",1)
                roll.rotation_euler.y=.42
    obj=finish(name)
    obj.data.transform(Matrix.Diagonal((1/2.25,1/.16,1/2.72,1)))


shop_front("ShopShutter","ShutterTeal",0)
shop_front("ShopProduce","Scarlet",1)
shop_front("ShopCafe","ShutterTeal",2)
shop_front("ShopBakery","Ochre",3)

# Street-facing accents fit against the masonry boundary on the town kit.
window(0, -.03, .74)
for side in (-1, 1):
    box((side * .68, -.12, .74), (.36, .12, 1.03), "ShutterTeal")
    for lift in (.47, .73, .99):
        box((side * .68, -.19, lift), (.33, .05, .055), "Glass")
flower_box(0, -.31, .06, "FlowerPink")
box((0,-.16,1.34),(1.83,.35,.09),"Terracotta")
box((0,-.21,.99),(.67,.045,.06),"Cream")
finish("FacadeWindow")

box((0, 0, .69), (.17, .09, .34), "Rubber")
box((0, -.21, .82), (.09, .42, .09), "Rubber")
box((0, -.38, .40), (.27, .25, .47), "FlowerGold")
for x in (-.14, .14):
    for y in (-.52, -.24):
        box((x, y, .40), (.035, .035, .49), "Rubber")
box((0, -.38, .15), (.33, .31, .09), "Rubber")
cone((0, -.38, .72), .23, .065, .19, "Rubber", sides=4)
cone((0,-.38,.09),.045,.14,.12,"Gold")
box((0,-.53,.37),(.31,.03,.046),"Door")
finish("FacadeLantern")

for x, y, height, color in [(-.29, -.26, .44, "Terracotta"), (.28, -.23, .35, "ShutterTeal")]:
    cone((x, y, height * .50), .16, .23, height, color)
    cone((x, y, height - .03), .23, .23, .08, color)
    gem((x, y, height + .14), (.20, .20, .23), "LeafDark", subdivisions=1)
    gem((x + .09, y - .10, height + .27), (.11, .10, .12), "LeafLight", subdivisions=1)
    cone((x,y,height*.61),.215,.22,.038,"Cream")
    for dx in (-.12,.06):
        gem((x+dx,y-.11,height+.32),(.078,.08,.09),"FlowerGold",1)
finish("FacadePots")

box((0, 0, .38), (8.0, 2.6, .76), "Stone")
box((0, 0, 1.02), (7.8, 2.45, .72), "Sand")
box((0, 0, 1.48), (8.05, 2.7, .24), "Cream")
for x in (-2.8, -.7, 1.4, 3.3):
    box((x, -1.25, .82), (.9, .12, .43), "Grout")
finish("LowWall")

box((0, .3, 3.05), (12.0, 7.9, 6.1), "Cream")
gable(12.65, 8.55, 6.1, 2.5, "Terracotta")
box((0, -3.7, 4.15), (5.0, 1.4, 8.3), "Lime")
box((0, -3.6, 8.8), (3.4, 1.75, 2.9), "Lime")
for z, width in [(10.3, 3.7), (10.7, 2.8), (11.05, 1.8)]:
    box((0, -3.6, z), (width, 1.9, .34), "Cream")
box((0, -4.46, 1.33), (2.1, .16, 2.66), "Door")
cone((0, -4.49, 2.52), 1.05, 1.05, .2, "Door", 16, math.pi / 2)
# Carved portal, a petalled rose window and a bell crown.
for side in (-1,1):
    box((side*1.27,-4.53,1.25),(.34,.38,2.5),"Sand")
    for z in (.23,2.44):
        box((side*1.27,-4.56,z),(.49,.44,.24),"Cream")
    for z in (.62,1.93):
        box((side*.58,-4.57,z),(.86,.08,.11),"Shade")
    disc(side*.17,-4.62,1.24,.09,"Gold")
    for x in (2.9,5.54):
        box((side*x,-3.81,2.92),(.39,.5,5.84),"Sand")
    x=side*4.2
    box((x,-3.72,2.94),(1.42,.23,3.14),"Door")
    disc(x,-3.72,4.51,.71,"Door",.23)
    box((x,-3.86,2.94),(1.12,.09,2.94),"ShutterTeal")
    disc(x,-3.86,4.41,.56,"ShutterTeal",.09)
    box((x,-3.94,3.12),(.1,.1,3.7),"Gold")
    box((x,-3.94,3.45),(1.14,.1,.12),"Gold")
    box((side*1.38,-4.51,8.78),(.29,.27,2.95),"Sand")
for i in range(13):
    a=math.pi*i/12
    key=box((1.27*math.cos(a),-4.56,2.54+1.27*math.sin(a)),(.39,.32,.29),"Cream" if i%2 else "Sand")
    key.rotation_euler.y=-a
for y,r,col in [(-4.48,1.36,"Sand"),(-4.57,1.19,"Door"),(-4.65,1.04,"Glass")]:
    disc(0,y,5.71,r,col,.16,20)
for i in range(10):
    a=math.tau*i/10
    disc(.72*math.cos(a),-4.76,5.71+.72*math.sin(a),.19,"Gold" if i%2 else "PlasterBlue",.07,8)
fruit_badge(0,-4.77,5.71,.44)
box((0,-4.52,8.76),(1.86,.22,1.73),"Shade")
disc(0,-4.54,9.51,.92,"Shade",.19)
cone((0,-4.79,8.87),.54,.26,.87,"Gold")
cone((0,-4.79,8.42),.63,.56,.14,"Ochre")
gem((0,-4.8,8.25),(.17,.17,.2),"Door",1)
cone((0,-3.6,11.86),1.13,.09,1.46,"ShutterTeal",8)
gem((0,-3.6,12.69),(.21,.21,.24),"Gold",1)
finish("Church")

for z, radius, height, color in [(.16, 2.4, .32, "Stone"), (.43, 1.95, .24, "Sand"),
                                 (.7, 1.55, .34, "Cream"), (2.1, .35, 2.7, "Sand"),
                                 (3.5, .49, .3, "Lime")]:
    cone((0, 0, z), radius, radius, height, color, sides=8)
gem((0, 0, 3.9), (.43, .43, .55), "Gold")
finish("FestivalColumn")

for x in (-1.95, 1.95):
    for y in (-1.12, 1.12):
        box((x, y, 1.47), (.16, .16, 2.94), "Wood")
for i in range(8):
    x = (i - 3.5) * .56
    color = "Scarlet" if i % 2 == 0 else "Canvas"
    box((x, -.73, 2.99), (.56, 1.59, .11), color, .20)
    box((x, -1.5, 2.77), (.56, .09, .33), color)
box((0, .38, 1.0), (4.05, .94, .21), "Wood")
box((0, .49, .57), (3.74, .66, .76), "Door")
for i in range(4):
    x=(i-1.5)*.96
    box((x,.38,1.17),(.89,.84,.18),"CanvasDark")
    for j in range(5):
        gem((x+(j%3-1)*.255,.21+(j//3)*.32,1.33),(.155,.16,.15),
            ("Scarlet","FlowerGold","Leaf","Red")[i],1)
    box((x,-.08,1.09),(.42,.052,.26),"Cream",.15)
    box((x,-.12,1.11),(.26,.03,.06),"Door")
fruit_badge(0,-1.56,2.75,.36)
finish("MarketStall")

gable(4.85, 3.1, .055, 2.4, "Canvas")
box((0, -1.57, .54), (.73, .11, 1.06), "CanvasDark")
for x in (-2.32, 2.32):
    box((x, 0, .09), (.16, 3.23, .18), "Wood")
finish("RefugeTent")

for i in range(8):
    angle = i * math.tau / 8
    gem((.62 * math.cos(angle), .62 * math.sin(angle), .17), (.25, .24, .17), "Stone")
cone((0, 0, .28), .44, .25, .28, "Door")
for i in range(5):
    a=i*math.tau/5
    gem((.25*math.cos(a),.25*math.sin(a),.4),(.14,.14,.09),"Flame",1)
finish("Brazier")

# An open hearth with a cut-out arch, inset logs and a stepped stone chimney.
box((0, -.04, .16), (4.0, 1.88, .32), "Stone")
box((0, .55, 1.42), (3.5, .55, 2.52), "Grout")
for side in (-1, 1):
    for course, z in enumerate((.55, .96, 1.37, 1.78)):
        color = "Sand" if (course + int(side > 0)) % 2 == 0 else "Stone"
        box((side * 1.48, -.07, z), (.72, 1.42, .40), color)
    box((side * 1.09, -.55, 1.15), (.16, .52, 1.62), "Stone")
for index in range(9):
    angle = (index + .5) * math.pi / 9
    stone = box((1.21 * math.cos(angle), -.52, 1.45 + 1.21 * math.sin(angle)),
                (.46, .57, .45), "Cream" if index % 2 else "Sand")
    stone.rotation_euler.y = math.pi / 2 - angle
box((0, .21, 2.63), (3.42, 1.20, .46), "Stone")
box((0, .09, 2.88), (3.76, 1.62, .25), "Cream")
box((0, .25, 3.19), (2.63, 1.06, .42), "Sand")
box((0, .29, 3.73), (1.78, 1.04, .75), "Stone")
box((0, .29, 4.17), (1.97, 1.2, .21), "Grout")
box((0, .29, 4.32), (2.15, 1.35, .14), "Sand")
for x, y, yaw in [(-.16, -.31, -.23), (.20, -.02, .29), (-.11, .20, -.11)]:
    log = cone((x, y, .48), .15, .17, 1.52, "Door", sides=7)
    log.rotation_euler = (0, math.pi / 2, yaw)
finish("RefugeFireplace")

for name, bars in [("BannerWater", 1), ("BannerMarket", 2), ("BannerFestival", 3)]:
    for x in (-1.6, 1.6):
        box((x, 0, 1.85), (.21, .27, 3.7), "Wood")
        box((x, 0, 3.72), (.35, .36, .22), "Sand")
    box((0, 0, 3.4), (3.3, .18, .15), "Wood")
    box((0, -.02, 2.35), (2.76, .13, 1.9), "Red")
    for i in range(bars):
        box(((i - (bars - 1) / 2) * .32, -.102, 2.32), (.19, .045, .72), "Canvas")
    box((0, -.04, 1.43), (2.76, .15, .13), "Gold")
    finish(name)

box((0, 0, .31), (2.35, 2.35, .62), "Sand")
box((0, 0, .59), (1.98, 1.98, .08), "Door")
cone((0, 0, 1.43), .24, .16, 1.7, "Wood", sides=7)
for at, size, color in [((0, 0, 2.65), (1.0, 1.0, 1.15), "Leaf"),
                        ((.66, .17, 2.75), (.75, .72, .78), "LeafLight"),
                        ((-.58, .18, 2.51), (.68, .63, .71), "LeafDark")]:
    gem(at, size, color)
for i in range(11):
    a=i*2.4
    gem((1.06*math.cos(a),.89*math.sin(a),2.42+.28*(i%3)),(.14,.14,.15),"Flame",1)
for z in (.13,.56):
    box((0,0,z),(2.39,2.39,.094),"Terracotta")
finish("PlanterTree")

def tomato(at, radius, index, stem=False):
    color = ("Scarlet", "Red", "Flame", "Scarlet")[index % 4]
    gem(at, (radius, radius, radius * .94), color, 2 if radius >= .23 else 1)
    if stem:
        cone((at[0], at[1], at[2] + radius * .96), radius * .22,
             radius * .11, radius * .35, "LeafDark", sides=5)


def cargo_tomatoes():
    box((0, .64, 1.11), (2.1, 3.37, .22), "Wood")
    for x in (-.99, .99):
        for z in (1.30, 1.56):
            box((x, .64, z), (.15, 3.4, .22), "CanvasDark")
        for y in (-.97, .3, 1.55, 2.29):
            box((x, y, 1.46), (.21, .14, .74), "Door")
    box((0, 2.33, 1.39), (2.1, .13, .53), "Wood")
    for row in range(6):
        for column in range(4):
            index = row * 4 + column
            tomato(((column - 1.5) * .43, -.79 + row * .50,
                    1.53 + .09 * (index % 3)), .25 + .018 * (index % 4), index, index % 3 == 0)
    for index, (x, y) in enumerate([(-.49, -.34), (.12, -.02), (.4, .55),
                                     (-.33, .89), (.12, 1.23), (-.43, 1.59), (.44, 1.78)]):
        tomato((x, y, 1.89), .27, index + 8, True)


def truck_wheel(x, y):
    tire = cone((x, y, .48), .48, .48, .34, "Rubber", 12)
    tire.rotation_euler.y = math.pi / 2
    hub = cone((x * 1.022, y, .48), .245, .245, .34, "Slate", 10)
    hub.rotation_euler.y = math.pi / 2
    cap = cone((x * 1.047, y, .48), .13, .13, .33, "Chrome", 8)
    cap.rotation_euler.y = math.pi / 2
    ring=cone((x*1.01,y,.48),.326,.326,.34,"Canvas",12)
    ring.rotation_euler.y=math.pi/2


def truck_cab(body, emergency=False):
    profile = [(-2.44, .78), (-2.61, .98), (-2.60, 1.56), (-2.48, 1.72),
               (-2.18, 2.30), (-2.05, 2.40), (-1.21, 2.40), (-1.04, 2.26), (-1.04, .78)]
    vertices = [(x, y, z) for x in (-1.02, 1.02) for y, z in profile]
    n = len(profile)
    faces = [tuple(range(n)), tuple(reversed(range(n, n * 2)))]
    faces.extend((i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n))
    shell = bpy.data.meshes.new("CabShell")
    shell.from_pydata(vertices, [], faces)
    obj = bpy.data.objects.new("CabShell", shell)
    bpy.context.collection.objects.link(obj)
    paint(obj, body)
    tilt = math.radians(-27)
    for x in (-.425, .425):
        box((x, -2.351, 2.008), (.77, .047, .57), "Glass", tilt=tilt)
    for side in (-1, 1):
        box((side * 1.032, -1.73, 1.98), (.04, .65, .41), "Glass", tilt=math.radians(-4))
        box((side * 1.095, -2.10, 1.87), (.17, .09, .09), "Shade")
        box((side * 1.16, -2.14, 1.96), (.09, .13, .21), "Shade")
        box((side * 1.042, -1.44, 1.61), (.055, .21, .063), "Chrome")
        box((side * .74, -2.63, 1.23), (.32, .092, .21), "White")
        box((side * .74, -2.61, 1.04), (.21, .087, .076), "Gold")
    box((0, -2.565, .91), (2.17, .21, .19), "Shade")
    box((0, -2.623, 1.23), (.86, .073, .28), "Shade")
    for z in (1.15, 1.23, 1.31):
        box((0, -2.671, z), (.76, .031, .022), "Chrome")
    box((0, -2.678, .91), (.40, .032, .105), "White")
    if emergency:
        box((0, -1.87, 2.52), (1.20, .24, .12), "Chrome")
        for x in (-.36, .36):
            box((x, -1.87, 2.61), (.25, .22, .14), "Blue")


def closed_truck_body(body, stripe):
    box((0, .645, 1.64), (2.08, 3.39, 1.66), body)
    box((0, .645, 2.52), (2.04, 3.36, .16), "Canvas")
    for side in (-1, 1):
        box((side * .49, 2.378, 1.68), (.94, .10, 1.46), body)
        box((side * .49, 2.435, 1.98), (.66, .047, .45), "Glass")
        box((side * .15, 2.468, 1.56), (.12, .046, .073), "Chrome")
        box((side * .86, 2.43, .99), (.16, .055, .22), "Red")
        box((side * 1.049, .65, 1.42), (.039, 3.23, .13), stripe)
        box((side * 1.052, .76, 1.86), (.048, 1.24, .63), body)
        box((side * 1.083, .34, 1.71), (.045, .20, .065), "Chrome")
    box((0, 2.41, .79), (2.16, .21, .16), "Shade")


def fire_engine_body():
    box((0, .58, 1.61), (2.08, 3.52, 1.61), "Scarlet")
    box((0, .58, 2.47), (2.11, 3.55, .12), "White")
    for x in (-1.045, 1.045):
        for y in (-.35, .55, 1.45):
            box((x, y, 1.54), (.065, .72, .92), "Chrome")
            box((x * 1.006, y, 1.54), (.07, .62, .75), "Shade")
        box((x, .62, 2.23), (.07, 3.25, .12), "White")
    # Ladder and hose lockers give the long rear body a recognisable purpose.
    for x in (-.43, .43):
        box((x, .63, 2.66), (.09, 3.20, .10), "Chrome")
    for y in (-.76, -.24, .28, .80, 1.32, 1.84):
        box((0, y, 2.66), (.94, .08, .08), "Chrome")
    box((0, 2.38, 1.76), (1.72, .07, .86), "Shade")
    for x in (-.57, 0, .57):
        box((x, 2.43, 1.78), (.30, .05, .09), "White")


for name, body, stripe in [("FireEngine", "Scarlet", "White"), ("SauceVan", "Ochre", "Red"),
                           ("TomatoTruck", "Blue", "Canvas"),
                           ("OverturnedTomatoTruck", "Red", "Canvas"),
                           ("FestivalMinibus", "PlasterBlue", "ShutterTeal"),
                           ("FestivalServicePickup", "PlasterSage", "Door")]:
    box((0, -.02, .74), (1.92, 4.90, .26), "Shade")
    carries_tomatoes = name.endswith("TomatoTruck")
    if carries_tomatoes:
        cargo_tomatoes()
    elif name == "FireEngine":
        fire_engine_body()
    elif name == "FestivalMinibus":
        box((0, .56, 1.59), (2.04, 3.48, 1.62), body)
        box((0, .51, 2.48), (2, 3.6, .20), "Lime")
        for side in (-1, 1):
            box((side * 1.027, .53, 1.35), (.043, 3.32, .16), stripe)
            for y in (-.63, .45, 1.54):
                box((side * 1.027, y, 1.95), (.052, .8, .52), "Glass")
            box((side * .51, 2.33, 1.97), (.79, .08, .54), "Glass")
            box((side * .84, 2.34, 1.10), (.18, .09, .26), "Red")
        box((0, 2.33, .82), (2.14, .18, .15), "Shade")
    elif name == "FestivalServicePickup":
        box((0, .62, 1.02), (2.07, 3.35, .31), body)
        for side in (-1, 1):
            box((side * .97, .61, 1.29), (.17, 3.37, .45), body)
            box((side * .97, .61, 1.50), (.20, 3.39, .075), "Shade")
        box((0, 2.28, 1.29), (1.91, .14, .44), body)
        box((0, 2.35, .88), (2.13, .18, .16), "Shade")
        for side in (-1, 1):
            box((side * .86, 2.38, 1.27), (.19, .08, .23), "Red")
        box((0, -.49, 1.24), (1.75, .55, .42), "Slate")
        box((0, -.49, 1.47), (1.77, .56, .075), "Chrome")
    else:
        closed_truck_body(body, stripe)
    truck_cab(body, name == "FireEngine")
    # Sun visor, enamel brow, wipers and inset destination lamps.
    box((0,-2.21,2.39),(2.08,.46,.094),stripe,.09)
    for side in (-1,1):
        wiper=box((side*.45,-2.505,1.82),(.57,.055,.038),"Rubber")
        wiper.rotation_euler.y=side*.14
        disc(side*.744,-2.689,1.24,.134,"Chrome",.056,10)
        disc(side*.744,-2.725,1.24,.102,"White",.042,10)
        box((side*1.067,-1.73,1.33),(.066,1.04,.12),stripe)
        box((side*1.11,-1.76,.81),(.22,1.04,.095),"Chrome")
        if carries_tomatoes:
            cone((side*.72,-1.71,2.46),.14,.14,.085,"Shade")
            cone((side*.72,-1.71,2.59),.124,.089,.185,"Flame")
            for y in (-.91,.32,1.56,2.24):
                box((side*1.102,y,1.49),(.068,.072,.74),"ShutterTeal")
            box((side*1.115,.55,1.45),(.078,1.33,.46),"Cream")
            gem((side*1.16,.55,1.45),(.058,.24,.2),"Scarlet",1)
            box((side*1.18,.55,1.65),(.052,.22,.06),"Leaf")
        elif name=="SauceVan":
            for j in range(5):
                box((side*1.066,.60+.27*j,1.38-.04*(j%3)),(.047,.18,.34+.08*(j%3)),"Red")
            gem((side*1.092,.66,1.86),(.058,.64,.53),"Cream")
            box((side*1.16,.66,1.82),(.06,.36,.55),"Scarlet")
            box((side*1.16,.66,2.16),(.06,.19,.2),"Red")
            box((side*1.20,.66,1.83),(.035,.37,.18),"White")
        elif name=="FestivalMinibus":
            for y in (-.63,.45,1.54):
                box((side*1.07,y,2.21),(.12,.86,.075),"White")
                box((side*1.065,y-.28,1.94),(.042,.128,.46),"Gold")
            box((side*.74,.58,2.65),(.06,3.13,.11),"Shade")
        elif name=="FestivalServicePickup":
            box((side*.54,.77,1.32),(.86,1.73,.57),"CanvasDark")
            for y in (.14,1.38):
                box((side*.54,y,1.62),(.84,.085,.07),"Shade")
    if name=="FestivalMinibus":
        for i in range(3):
            box((0,.35+i*.36,2.74),(1.46,.32,.29),("ShutterWine","Ochre","Blue")[i])
        box((0,-1.84,2.56),(1.54,.25,.29),"Shade")
        for i in range(5):
            box(((i-2)*.22,-1.98,2.55),(.13,.045,.108),"Gold")
    if name=="FestivalServicePickup":
        for x in (-.74,.74):
            box((x,.49,1.86),(.09,2.96,.09),"Chrome")
            for y in (-.91,1.89):
                box((x,y,1.52),(.09,.09,.68),"Slate")
        for i in range(7):
            box((0,-.72+i*.4,1.86),(1.46,.062,.075),"Chrome")
    if carries_tomatoes:
        for i in range(4):
            tomato((.13*(-1)**i,-.11+i*.47,2.14),.264,i,True)
        for x in (-.87,.87):
            box((x,2.422,1.31),(.17,.065,.22),"Red")
        disc(0,2.432,1.44,.22,"Cream")

    for x in (-1.08, 1.08):
        for y in (-1.60, 1.58):
            truck_wheel(x, y)
    # Small mudguards visually attach the wheels to the body without hiding
    # their round silhouette, unlike the former floating black cylinders.
    for x in (-1.075, 1.075):
        for y in (-1.60, 1.58):
            box((x, y, 1.01), (.21, 1.14, .12), body)
    truck = finish(name)
    if name == "OverturnedTomatoTruck":
        truck.data.transform(Matrix.Rotation(math.radians(98), 4, "Y"))
        ground = min(vertex.co.z for vertex in truck.data.vertices)
        truck.data.transform(Matrix.Translation((0, 0, -ground)))


# The plaza wreck uses one detached cab and one rear box with an axle.
closed_truck_body("Blue", "Canvas")
box((0, .65, .66), (1.86, 3.44, .25), "Shade")
for side in (-1, 1):
    truck_wheel(side * 1.08, 1.48)
    box((side * .66, -.76, .28), (.26, .68, .56), "Slate", tilt=.10 * side)
    box((side * .63, -1.04, .96), (.38, .12, .50), "Terracotta", tilt=.25 * side)
for x in (-.74,.74):
    box((x,2.41,1.32),(.28,.09,.24),"Red",.14)
wreck = finish("WreckBody")
for vertex in wreck.data.vertices:
    vertex.co.y += .85 if vertex.co.y > .65 else -.85
wreck.data.update()

for name, paint_name in [("WreckCab", "Blue"), ("AmbushTruckCab", "PlasterSage")]:
    truck_cab(paint_name)
    box((0,-2.19,2.38),(2.08,.42,.085),"Canvas",.13)
    for x in (-.76,.76):
        cone((x,-1.61,2.45),.11,.08,.16,"Flame")
    for side in (-1, 1):
        truck_wheel(side * 1.08, -2.02)
    if name == "WreckCab":
        # The torn frame rests on the pavement behind the front axle.
        box((0, -1.11, .23), (1.66, .41, .46), "Shade", tilt=.13)
        box((0, -1.21, .70), (1.91, .36, .54), "Shade")
        for side in (-1, 1):
            box((side * .68, -2.54, .56), (.22, .24, .31), "Slate", tilt=.16 * side)
    finish(name)


for level, offset in [(0, -.67), (0, .67), (1, -.61)]:
    z = level * .69
    box((offset, 0, z + .09), (1.29, 1.38, .18), "Door")
    for side in (-1, 1):
        for rail in (.26, .47, .63):
            box((offset, side * .65, z + rail), (1.29, .078, .135), "Wood")
            box((offset + side * .606, 0, z + rail), (.078, 1.38, .135), "CanvasDark")
        for end in (-1, 1):
            box((offset + side * .56, end * .60, z + .35), (.13, .13, .70), "Door")
    for index in range(9):
        tomato((offset + (index % 3 - 1) * .36, (index // 3 - 1) * .38,
                z + .57 - .035 * (index % 2)), .18 + .011 * (index % 3),
               index + level, index % 2 == 0)
    box((offset,-.707,z+.46),(.61,.04,.29),"Cream")
    disc(offset,-.744,z+.46,.122,"Scarlet")
finish("TomatoCrateStack")

def extruded_fragment(outline, height, location, angle, top, sides):
    count = len(outline)
    vertices = [(x, y, 0) for x, y in outline]
    vertices += [(x, y, height + (0.025 if index % 3 == 0 else 0))
                 for index, (x, y) in enumerate(outline)]
    faces = [tuple(reversed(range(count))), tuple(range(count, count * 2))]
    for index in range(count):
        following = (index + 1) % count
        faces.append((index, following, following + count, index + count))
    mesh = bpy.data.meshes.new("Fragment")
    mesh.from_pydata(vertices, [], faces)
    obj = bpy.data.objects.new("Fragment", mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler.z = angle
    paint(obj, top)
    mesh.materials.append(materials[sides])
    for face in mesh.polygons:
        if face.index != 1:
            face.material_index = 1
    return obj


for index, (x, y, radius) in enumerate([
        (-1.00, .16, .25), (-.70, -.34, .24), (-.56, .30, .18), (-.24, -.08, .32),
        (.10, .28, .17), (.34, -.37, .20), (.46, .12, .27), (.84, -.09, .22),
        (1.09, .22, .14), (-.19, .54, .13), (.18, -.56, .14)]):
    if index % 3 != 1:
        tomato((x, y, radius * .94), radius, index, index % 2 == 0)
        continue
    outline = []
    for k in range(8):
        angle = k * math.tau / 8
        edge = radius * (0.70 + 0.25 * ((index * 5 + k * 3) % 7) / 6)
        outline.append((math.cos(angle) * edge, math.sin(angle) * edge * .62))
    extruded_fragment(outline, .024, (x, y, .004), index * 1.43,
                       "Scarlet" if index % 3 else "Red", "Red")
    for seed in range(1):
        gem((x - .07 + seed * .065, y + .036, .055), (.021, .012, .007),
            "Gold", subdivisions=1)
for i in range(3):
    box((.21,.09,.043),(.26,.058,.021),"LeafDark").rotation_euler.z=i*1.05
finish("CrushedTomatoes")

for x, y, length, width, angle in [
        (-.38, -.18, 1.57, .21, .13), (.49, .29, 1.19, .27, -.50),
        (-.27, .52, .72, .19, .52), (.26, -.56, .89, .15, -.33),
        (1.00, .09, .43, .09, .77), (-1.10, .31, .38, .08, -.19)]:
    half = length * .5
    edge = width * .5
    outline = [(-half, -edge * .6), (-half * .79, -edge), (half * .72, -edge),
               (half, -edge * .49), (half * .78, -.015), (half, edge * .40),
               (half * .67, edge), (-half * .91, edge), (-half * .74, .006)]
    extruded_fragment(outline, .059, (x, y, 0), angle, "Wood", "Door")
    stripe = box((x, y, .074), (length * .66, .016, .012), "CanvasDark")
    stripe.rotation_euler.z = angle
    cone((x - math.cos(angle) * length * .27, y - math.sin(angle) * length * .27, .08),
                .017, .017, .017, "Slate", sides=6)
box((.26,-.02,.093),(.38,.11,.033),"ShutterTeal").rotation_euler.z=.48
finish("BrokenBoards")

# Cups, napkins, a bottle and a cracked serving tray left after the crowd.
for index, (x, y, angle) in enumerate([
        (-.78, -.22, .18), (-.43, .31, -.42), (-.08, -.13, .63),
        (.26, .34, -.18), (.58, -.28, .38), (.82, .16, -.61)]):
    color = ("Canvas", "White", "Gold")[index % 3]
    scrap = extruded_fragment([(-.16, -.10), (.13, -.12), (.18, .04),
                                (.05, .13), (-.14, .08)],
                               .012, (x, y, .008), angle, color, "CanvasDark")
    scrap.rotation_euler.z = angle
for x, y, angle in [(-.56, .04, .28), (.15, -.35, -.34), (.66, .38, .51)]:
    cup = cone((x, y, .10), .09, .065, .20, "White", sides=8)
    cup.rotation_euler.x = math.pi / 2 - .18
    cup.rotation_euler.z = angle
bottle = box((.03, .10, .055), (.38, .095, .09), "Glass")
bottle.rotation_euler.z = -.58
box((-.92, .25, .035), (.42, .31, .055), "Slate", .04).rotation_euler.z = .31
box((-.91,.24,.07),(.31,.22,.022),"Cream").rotation_euler.z=.31
disc(-.91,.24,.09,.082,"Red",.02,6).rotation_euler.x=0
finish("FestivalTrashPile")

# A split produce basket with tomatoes rolling away from it.
box((-.42, .02, .09), (.82, .72, .14), "Door", .12).rotation_euler.z = -.21
for rail in range(4):
    y = -.25 + rail * .17
    slat = box((-.42, y, .25 + rail * .035), (.86, .09, .11),
               "Wood" if rail % 2 else "CanvasDark", .16)
    slat.rotation_euler.z = -.21
for x in (-.80, -.05):
    post = box((x, .02, .31), (.10, .76, .52), "Door", .12)
    post.rotation_euler.z = -.21
for index, (x, y, radius) in enumerate([
        (.04, -.30, .18), (.27, -.09, .16), (.49, .18, .19), (.72, -.22, .15),
        (.93, .13, .17), (.32, .39, .14), (.67, .43, .16), (1.02, -.42, .13)]):
    tomato((x, y, radius * .94), radius, index, index % 3 == 0)
for y in (-.31,.31):
    box((-.42,y,.19),(.71,.063,.081),"ShutterTeal")
finish("TomatoBasketSpill")

# Snapped bunting rope with bright triangular pennants tangled on the road.
for index, (x, y, length, angle) in enumerate([
        (-.36, -.20, 1.35, .18), (.28, .18, 1.20, -.34), (.58, -.27, .82, .57)]):
    rope = box((x, y, .035 + index * .012), (length, .026, .026), "Door")
    rope.rotation_euler.z = angle
for index, (x, y, angle) in enumerate([
        (-.82, -.25, .12), (-.47, -.12, -.20), (-.10, .11, .31),
        (.22, .27, -.43), (.52, -.12, .56), (.83, -.31, -.19)]):
    color = ("Scarlet", "Gold", "Canvas", "Red")[index % 4]
    flag = extruded_fragment([(-.17, -.07), (.17, -.07), (0, .24)], .018,
                             (x, y, .045 + .006 * (index % 2)), angle, color, "CanvasDark")
    flag.rotation_euler.z = angle
for i in range(4):
    box((-.42+i*.24,-.15,.079),(.11,.066,.02),"ShutterTeal").rotation_euler.z=i*.77
finish("TornBuntingHeap")

for x, radius, height in [(-.59, .43, 1.02), (.47, .49, 1.19)]:
    cone((x, 0, height * .5), radius * .86, radius, height, "Wood", sides=10)
    for z in (height * .19, height * .75):
        cone((x, 0, z), radius * .98, radius * .98, .10, "Slate", sides=10)
    cone((x, 0, height), radius, radius * .96, .075, "CanvasDark", sides=10)
    cone((x,0,height+.053),radius*.81,radius*.81,.04,"Door",10)
    cone((x+.16,0,height+.09),.08,.08,.055,"Ochre")
    disc(x,-radius*.98,height*.49,.13,"Gold")
finish("MarketBarrels")

for at, scale in [((-.36, .0, .31), (.57, .49, .44)), ((.37, .24, .33), (.51, .4, .44)),
                  ((.18, -.31, .19), (.51, .33, .29))]:
    gem(at, scale, "Stone" if at[0] < 0 else "Sand")
for i in range(3):
    box((-.46+i*.27,-.47,.14),(.22,.34,.19),"RoofLight",.2*i).rotation_euler.z=.5*i
finish("Rubble")

def beam(a, b, width, depth, color):
    a, b = Vector(a), Vector(b)
    delta = b - a
    obj = box(tuple((a + b) * .5), (width, depth, delta.length), color)
    obj.rotation_euler = Vector((0, 0, 1)).rotation_difference(delta).to_euler()
    return obj


# Static festival casualties.  These are intentionally bloodless environment
# meshes: clothing, hair and relaxed silhouettes communicate what happened
# without adding animated skeletons or graphic detail.
def victim_head(at, hair="Door"):
    x, y, z = at
    gem((x, y, z), (.24, .25, .22), "Peach", subdivisions=1)
    gem((x, y + .015, z + .13), (.245, .22, .105), hair, subdivisions=1)


# Face-down, one arm caught beneath the torso.
box((0, -.02, .20), (.64, .84, .26), "PlasterBlue", .03).rotation_euler.z = -.08
box((0, .42, .18), (.59, .24, .22), "Slate").rotation_euler.z = -.08
victim_head((-.08, -.63, .20), "Door")
beam((-.28, -.24, .18), (-.83, -.58, .13), .17, .16, "Peach")
beam((.27, -.22, .15), (.48, .17, .11), .17, .15, "PlasterBlue")
beam((-.17, .48, .16), (-.42, 1.10, .13), .21, .20, "RoofWine")
beam((.17, .48, .16), (.44, 1.04, .12), .21, .20, "RoofWine")
box((-.47, 1.15, .12), (.27, .40, .18), "Shade", .04)
box((.50, 1.08, .11), (.27, .38, .18), "Shade", -.05)
finish("FestivalVictimProne")

# Face-up with limbs spread after being knocked into the street.
box((0, -.04, .20), (.70, .88, .25), "Gold", -.02).rotation_euler.z = .05
box((0, .44, .18), (.62, .25, .22), "CanvasDark").rotation_euler.z = .05
victim_head((.05, -.68, .22), "RoofUmber")
beam((-.31, -.24, .17), (-.91, -.05, .13), .17, .16, "Peach")
beam((.31, -.24, .17), (.88, -.54, .14), .17, .16, "Peach")
beam((-.18, .49, .16), (-.59, 1.10, .12), .22, .20, "Blue")
beam((.18, .49, .16), (.62, 1.03, .13), .22, .20, "Blue")
box((-.67, 1.16, .11), (.28, .39, .18), "Rubber", .06)
box((.70, 1.08, .12), (.28, .39, .18), "Rubber", -.04)
finish("FestivalVictimSprawled")

# Curled on one side beside a wall or abandoned stall.
torso = box((-.08, -.03, .24), (.62, .83, .29), "Terracotta", .08)
torso.rotation_euler.z = -.28
box((.02, .38, .20), (.55, .23, .22), "Shade").rotation_euler.z = -.28
victim_head((-.35, -.58, .27), "CanvasDark")
beam((-.31, -.20, .22), (-.70, .05, .16), .17, .16, "Peach")
beam((.16, -.22, .20), (.50, -.48, .14), .17, .16, "Peach")
beam((-.12, .48, .18), (-.42, .82, .14), .22, .20, "RoofSage")
beam((-.42, .82, .14), (-.13, 1.18, .12), .21, .19, "RoofSage")
beam((.15, .44, .18), (.43, .72, .14), .22, .20, "RoofSage")
beam((.43, .72, .14), (.72, .96, .12), .21, .19, "RoofSage")
box((-.08, 1.23, .11), (.28, .38, .17), "Rubber", .03).rotation_euler.z = -.22
box((.78, 1.00, .11), (.28, .38, .17), "Rubber", -.03).rotation_euler.z = -.36
finish("FestivalVictimSide")


# A buckled stall frame and a torn striped canopy slumped off its ridge.
for x, base in [(-2.0, .08), (1.94, .14)]:
    beam((x, .60, base), (x * .92, .20, 1.63 if x < 0 else 1.14), .19, .20, "Door")
    beam((x, -.68, .10), (x * .73, -.12, .68), .17, .18, "Wood")
beam((-1.84, .20, 1.63), (1.79, .20, 1.14), .19, .20, "Door")
beam((-2.05, -.83, .17), (1.58, -.19, .60), .16, .19, "Wood")
for index in range(8):
    x = (index - 3.5) * .51
    color = "Scarlet" if index % 2 == 0 else "Canvas"
    low = .29 + (index % 3) * .13
    high = 1.53 - index * .067
    strip = box((x, -.31, (high + low) / 2), (.51, math.hypot(1.28, high - low), .045),
                color, math.atan2(high - low, 1.28))
    strip.rotation_euler.z = (index % 3 - 1) * .045
    if index in (0, 2, 5, 7):
        fray = extruded_fragment([(-.22, -.19), (.21, -.21), (.15, .16), (-.13, .07)],
                                  .023, (x, -1.11, low * .56), .18 * index, color, "CanvasDark")
        fray.rotation_euler.x = .46
box((.48, .84, .30), (2.0, .69, .16), "Wood", .32)
beam((-1.75, -.96, .13), (-.74, -1.23, .34), .16, .12, "Wood")
beam((.32, -1.15, .09), (1.80, -.94, .18), .17, .12, "Door")
for i in range(6):
    gem((-.83+i*.29,-.94,.134),(.156,.14,.14),"FlowerGold" if i%2 else "Red",1)
box((1.16,-.83,.33),(.79,.07,.44),"ShutterTeal",.47)
box((1.14,-.91,.39),(.51,.035,.057),"White",.47)
finish("CollapsedStall")

# A produce handcart on its side, with its wheel spokes and split bed exposed.
box((0, .11, .69), (1.50, 2.15, .16), "Door")
for index in range(6):
    x = (index - 2.5) * .24
    box((x, .1 + .13 * (index % 3), .80), (.21, 1.96 - .17 * (index % 2), .09),
        "Wood" if index % 2 else "CanvasDark")
for x in (-.73, .73):
    beam((x, -1.75, .55), (x, 1.08, .80), .12, .14, "Door")
    beam((x, -.87, .88), (x * .95, .88, 1.09), .13, .12, "Wood")
    wheel = cone((x, .03, .50), .47, .47, .17, "Door", sides=12)
    wheel.rotation_euler.y = math.pi / 2
    hub = cone((x * 1.12, .03, .50), .18, .18, .19, "Slate", sides=8)
    hub.rotation_euler.y = math.pi / 2
    for spoke in range(5):
        angle = spoke * math.tau / 5
        beam((x * 1.15, .03, .50),
             (x * 1.15, .03 + math.cos(angle) * .36, .50 + math.sin(angle) * .36),
             .058, .06, "CanvasDark")
for i in range(5):
    tomato((-.53+i*.26,-.73,.17),.16,i,True)
cart = finish("OverturnedHandcart")
cart.data.transform(Matrix.Rotation(math.radians(104), 4, "Y"))
cart.data.transform(Matrix.Translation((0, 0, -min(v.co.z for v in cart.data.vertices))))

# Three ragged courses of masonry and loose blocks from the fallen end.
for row, columns in enumerate([5, 4, 2]):
    for index in range(columns):
        x = (index - 2) * .62 + row * .17
        stone = box((x, .06 * (index % 3 - 1), .18 + row * .36),
                    (.59, .58 + .05 * (index % 2), .36),
                    ("Stone", "Grout", "Sand")[(row + index) % 3])
        stone.rotation_euler.z = (index % 3 - 1) * .10
for index, (x, y, size) in enumerate([
        (-1.8, -.45, .32), (-1.25, -.61, .23), (-.65, -.71, .22),
        (.23, -.68, .29), (.88, -.45, .26), (1.52, .26, .34), (1.66, -.44, .18)]):
    gem((x, y, size * .47), (size * 1.25, size, size * .52),
        ("Stone", "Sand", "Grout")[index % 3], subdivisions=1)
beam((-1.42, -.22, .73), (.56, -.71, .18), .17, .21, "Wood")
for x in (-.62,.54):
    beam((x,-.34,.14),(x+.46,-.63,.52),.43,.17,"Terracotta")
finish("CollapsedStoneWall")

# The remnants of a festival barricade, with snapped posts and torn pennants.
beam((-1.45, -.03, .08), (-1.21, .03, 1.50), .22, .23, "Door")
beam((1.34, -.21, .04), (.80, -.03, 1.03), .21, .23, "Wood")
beam((-1.28, -.02, 1.17), (.38, .06, .95), .25, .19, "Canvas")
beam((-1.17, -.11, .75), (.82, .16, .48), .20, .17, "Scarlet")
beam((.37, .11, .95), (1.48, .42, .24), .23, .19, "CanvasDark")
beam((-1.69, -.38, .08), (-.38, -.63, .22), .16, .12, "Wood")
for x, z, color in [(-1.04, .99, "Scarlet"), (-.58, .91, "Gold"), (.17, .83, "Scarlet")]:
    panel = extruded_fragment([(-.14, -.06), (.13, -.05), (.04, .24), (-.03, .16), (-.15, .25)],
                              .02, (x, -.15, z), 0, color, "CanvasDark")
    panel.rotation_euler.x = -math.pi / 2
disc(-1.04,-.24,.99,.114,"Gold")
finish("BrokenFestivalBarrier")

# Freestanding festival crowd barrier with timber feet and a painted warning rail.
for side in (-1, 1):
    x = side * 1.035
    box((x, 0, .09), (.36, 1.36, .18), "Door")
    beam((x, -.34, .16), (x, 0, 1.18), .16, .16, "Wood")
    beam((x, .38, .18), (x, 0, 1.04), .13, .13, "CanvasDark")
    for z in (.62, 1.07):
        box((x, -.175, z), (.10, .06, .10), "Slate")
box((0, -.10, .62), (2.75, .16, .22), "Wood")
for i in range(7):
    box(((i - 3) * .38, -.12, 1.095), (.375, .20, .37),
        "Scarlet" if i % 2 == 0 else "Canvas")
for x in (-1.035,1.035):
    disc(x,-.245,1.09,.128,"Shade")
    disc(x,-.284,1.09,.086,"Gold")
finish("FestivalTimberBarricade")

# Temporary water storage in a bolted metal cage on a short pallet.
box((0, 0, .13), (1.65, 1.48, .14), "Wood")
for x in (-.62, 0, .62):
    box((x, 0, .033), (.18, 1.42, .076), "Door")
box((0, 0, .745), (1.40, 1.10, 1.04), "Lime")
box((0, 0, 1.265), (1.36, 1.06, .10), "Lime")
cone((-.28, .19, 1.36), .14, .14, .14, "ShutterTeal", sides=10)
for x in (-.74, .74):
    for y in (-.62, .62):
        box((x, y, .74), (.07, .07, 1.11), "Slate")
    for z in (.32, .66, .99, 1.22):
        box((x, 0, z), (.055, 1.26, .055), "Chrome")
for y in (-.62, .62):
    for z in (.32, .66, .99, 1.22):
        box((0, y, z), (1.47, .055, .055), "Chrome")
    for x in (-.31, .31):
        box((x, y, .76), (.046, .046, .91), "Slate")
cone((0, -.639, .37), .11, .08, .19, "ShutterTeal", sides=8, rotate=math.pi / 2)
box((0,-.68,.81),(.6,.042,.48),"Blue")
for w,h in ((.33,.08),(.08,.33)):
    box((0,-.716,.81),(w,.038,h),"White")
finish("FestivalWaterTank")

def supply_crate(name, width, depth, height, columns, rows):
    box((0, 0, .08), (width, depth, .16), "Door")
    rim = height - .18
    for side in (-1, 1):
        for z in (rim * .31, rim * .74):
            box((0, side * (depth / 2 - .047), z), (width, .094, rim * .37), "Wood")
            box((side * (width / 2 - .047), 0, z), (.094, depth, rim * .37), "CanvasDark")
        for end in (-1, 1):
            box((side * (width / 2 - .068), end * (depth / 2 - .068), rim / 2),
                (.136, .136, rim), "Door")
    step_x = (width - .22) / columns
    step_y = (depth - .22) / rows
    for row in range(rows):
        for col in range(columns):
            index = row * columns + col
            radius = min(step_x, step_y) * (.47 + .025 * (index % 3))
            x = (col - (columns - 1) / 2) * step_x + (.015 if row % 2 else -.015)
            y = (row - (rows - 1) / 2) * step_y
            z = height - radius - .07 - .025 * (index % 3)
            for lower_z in ((.49,) if height > 1.0 else (.33,)):
                gem((x, y, lower_z), (radius, radius, radius * .94), "Red", subdivisions=1)
            gem((x, y, z), (radius, radius, radius * .94),
                ("Scarlet", "Red", "Scarlet")[index % 3])
            crown = z + radius * .89
            for leaf in range(5):
                angle = leaf * math.tau / 5 + index
                tip = (x + math.cos(angle) * radius * .45,
                       y + math.sin(angle) * radius * .45, crown - radius * .12)
                beam((x, y, crown), tip, radius * .15, .023, "LeafDark")
            cone((x, y, crown + .035), .028, .019, .07, "Leaf", sides=5)
    for side in (-1,1):
        box((0,side*(depth*.5+.02),rim*.7),(.62,.046,.28),"Cream")
        disc(0,side*(depth*.5+.06),rim*.7,.114,"Scarlet")
    finish(name)


supply_crate("TomatoCrate", 2.6, 1.1, 1.2, 5, 2)
supply_crate("TomatoCrateRefuge", 2.2, 1.15, 1.2, 4, 2)
supply_crate("TomatoCrateWreck", 1, 1, .9, 2, 2)

# A freestanding beach rinse station. The drain and nozzle share an origin.
box((0, 0, .028), (1.8, 1.8, .056), "Slate")
for i in range(-4, 5):
    box((0, i * .18, .067), (1.61, .12, .032), "Wood")
box((0, 1.04, .115), (.53, .45, .23), "Stone")
cone((0, 1.04, 1.55), .064, .064, 2.72, "Chrome", sides=10)
beam((0, 1.04, 2.91), (0, 0, 2.91), .11, .11, "Chrome")
cone((0, 0, 2.8), .19, .09, .14, "Chrome", sides=12)
cone((0, 0, 2.72), .17, .17, .045, "Shade", sides=12)
box((0, 1.04, 1.83), (.56, .13, .49), "Blue")
box((0, .964, 1.83), (.11, .03, .32), "White")
box((0, .964, 1.83), (.32, .03, .11), "White")
cone((0, .93, 1.15), .12, .12, .08, "Gold", sides=8, rotate=math.pi / 2)
for i in range(3):
    cone((0,1.04,.45+i*.12),.095,.095,.067,"ShutterTeal")
disc(0,.858,1.15,.065,"Scarlet")
finish("RefugeShower")

for index, obj in enumerate(models):
    obj.location = ((index % 5) * 16, (index // 5) * 13, 0)
    assert obj.type == "MESH" and obj.data.color_attributes.active_color, obj.name
    assert all(not face.use_smooth for face in obj.data.polygons)

for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            area.spaces.active.shading.color_type = "MATERIAL"
            area.spaces.active.region_3d.view_location = Vector((31, 26, 1))
            area.spaces.active.region_3d.view_distance = 90

bpy.ops.object.select_all(action="DESELECT")
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "Stage2_TomatinaVillage.blend"))
# Collapse material boundaries for the runtime. Godot shades the same Color layer.
for obj in models:
    obj.data.materials.clear()
bpy.ops.export_scene.gltf(filepath=str(ROOT / "Stage2_TomatinaVillage.glb"),
                         export_format="GLB", export_materials="NONE",
                         export_vertex_color="ACTIVE", export_normals=True)
print(f"TOMATINA_KIT_OK {len(models)} mesh modules")
