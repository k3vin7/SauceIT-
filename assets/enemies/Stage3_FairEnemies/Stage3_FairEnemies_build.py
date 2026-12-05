"""Build and photograph the Texas Fair enemy modeling studies in Blender 5.2."""
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parent
RENDER_ARGS = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
TOON = "--toon" in RENDER_ARGS
SCENE_NAME = "Stage3_FairEnemies_Toon" if TOON else "Stage3_FairEnemies"
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
materials = {}
collection = None


def toon_shader(material, pigment, glow):
    """Match the Press King's diffuse steps and the subtle grazing-angle tint."""
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()
    normal = nodes.new("ShaderNodeNewGeometry")
    facing = nodes.new("ShaderNodeVectorMath")
    facing.label = "Daylight direction"
    facing.operation = "DOT_PRODUCT"
    facing.inputs[1].default_value = (-.46,-.43,.78)
    links.new(normal.outputs["Normal"],facing.inputs[0])

    bands = nodes.new("ShaderNodeValToRGB")
    bands.label = "Sauce IT! shadow and three light bands"
    bands.color_ramp.interpolation = "CONSTANT"
    bands.color_ramp.elements.remove(bands.color_ramp.elements[1])
    palette = [(0,(.46,.51,.58)),(.08,(.64,.66,.68)),
               (.34,(.87,.85,.80)),(.67,(1.12,1.05,.92))]
    for i,(threshold,tone) in enumerate(palette):
        element = bands.color_ramp.elements.new(threshold) if i else bands.color_ramp.elements[0]
        element.color = (*tone,1)
    links.new(facing.outputs["Value"],bands.inputs["Fac"])

    colored = nodes.new("ShaderNodeMixRGB")
    colored.blend_type = "MULTIPLY"
    colored.inputs[0].default_value = 1
    colored.inputs[1].default_value = (*pigment,1)
    links.new(bands.outputs["Color"],colored.inputs[2])
    layer_weight = nodes.new("ShaderNodeLayerWeight")
    layer_weight.inputs["Blend"].default_value = .5
    edges = nodes.new("ShaderNodeMapRange")
    edges.label = "Pigment at grazing angles"
    edges.interpolation_type = "SMOOTHSTEP"
    for index,value in enumerate((.77,.97,1,.80),1):
        edges.inputs[index].default_value = value
    links.new(layer_weight.outputs["Facing"],edges.inputs[0])
    tinted = nodes.new("ShaderNodeMixRGB")
    tinted.blend_type = "MULTIPLY"
    tinted.inputs[0].default_value = 1
    links.new(colored.outputs[0],tinted.inputs[1])
    links.new(edges.outputs[0],tinted.inputs[2])

    emission = nodes.new("ShaderNodeEmission")
    emission.inputs["Strength"].default_value = glow
    links.new(tinted.outputs[0],emission.inputs["Color"])
    output = nodes.new("ShaderNodeOutputMaterial")
    links.new(emission.outputs[0],output.inputs["Surface"])
    for node,position in zip((normal,facing,bands,colored,layer_weight,edges,tinted,emission,output),
                             ((0,180),(200,180),(400,180),(690,180),(200,-150),(450,-150),
                              (890,180),(1090,180),(1290,180))):
        node.location = position


def mat(name, hex_color):
    rgb = [int(hex_color[i:i+2],16)/255 for i in (0,2,4)]
    color = tuple(c/12.92 if c<.04045 else ((c+.055)/1.055)**2.4 for c in rgb)
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color,1)
    material.use_nodes = True
    if TOON and name != "asphalt":
        toon_shader(material,color,1.45 if name in {"ember","hot"} else 1)
        materials[name] = material
        return

    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
    metal = name in {"iron","iron_blue","steel","silver","brass"}
    wet = name in {"pickle","rind","brine","glass","glass_dark","beer","pink","black"}
    roughness = .34 if wet else .42 if metal else .58
    shader.inputs["Metallic"].default_value = .58 if metal else 0
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Coat Weight"].default_value = .22 if wet else .075 if name=="red" else 0.0
    shader.inputs["Base Color"].default_value = (*color,1)
    if name in {"batter","toast","char","meat","fat","wood","wood_dark","wood_light","rubber","paper","iron_blue"}:
        noise = nodes.new("ShaderNodeTexNoise")
        coordinates = nodes.new("ShaderNodeTexCoord")
        links.new(coordinates.outputs["Generated"],noise.inputs["Vector"])
        noise.inputs["Scale"].default_value = 24 if name in {"batter","toast","char"} else 9
        noise.inputs["Detail"].default_value = 2.2
        ramp = nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = .18
        ramp.color_ramp.elements[0].color = tuple(c*.72 for c in color)+(1,)
        ramp.color_ramp.elements[1].position = .81
        ramp.color_ramp.elements[1].color = tuple(c*1.15 for c in color)+(1,)
        links.new(noise.outputs["Fac"],ramp.inputs["Fac"])
        links.new(ramp.outputs["Color"],shader.inputs["Base Color"])
        bump = nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = .24 if name in {"batter","char","rubber"} else .12
        bump.inputs["Distance"].default_value = .026
        links.new(noise.outputs["Fac"],bump.inputs["Height"])
        links.new(bump.outputs["Normal"],shader.inputs["Normal"])
    if name in {"ember","hot"}:
        shader.inputs["Emission Color"].default_value = (*color,1)
        shader.inputs["Emission Strength"].default_value = .85 if name=="ember" else 1.7
    materials[name] = material


for name, color in {
    "batter":"df8e32", "crumb":"f2b04f", "toast":"a75524", "sausage":"9b422b",
    "wood":"b18050", "wood_dark":"69422e", "wood_light":"d2a069",
    "olive":"67783b", "pickle":"839745", "rind":"536829", "brine":"bcce66",
    "glass":"a7cec1", "glass_dark":"598a80", "hose":"334c45", "rubber":"262e30",
    "iron":"343b40", "iron_blue":"435761", "steel":"788083", "silver":"b1b6aa",
    "red":"9c3330", "red_light":"bd4b36", "cream":"efe2b5", "paper":"d8c99d",
    "asphalt":"272e38", "black":"271e20", "pink":"bd7465", "meat":"663529",
    "char":"342522", "fat":"a46d46", "pop":"ffdea0", "fluff":"fff0c9",
    "beer":"be7a31", "brass":"b38846", "amber":"eea348", "coal":"772c25",
    "ember":"f46c25", "hot":"ffb842", "white":"fff7dc", "crust_inner":"eeb963",
    "pickle_seed":"c2cb7a", "soda_green":"4f885f", "enamel":"305060", "chrome_edge":"8aaca8",
    "mouth_shadow":"2e1416", "gum":"873630", "napkin":"e8d0a4", "check_red":"b9402d",
    "mustard_yellow":"ffcd31", "fat_cap":"edbb87", "steak_sear":"773b28",
    "hoof_dark":"544033",
    "brisket_lean":"965545", "brisket_grain":"ad6956", "pepper_bark":"352621",
    "cookie_crumb":"42261e", "roasted_skin":"9f4f25", "roast_glaze":"cc7439",
    "lemonade":"f3cd51", "lemon_pulp":"ffe789", "ice_blue":"cae6e8",
}.items():
    mat(name,color)


def finish(obj, name, tint):
    obj.name = name
    if collection is not None:
        for previous in list(obj.users_collection):
            previous.objects.unlink(obj)
        collection.objects.link(obj)
    obj.data.materials.append(materials[tint])
    return obj


def mesh(name, verts, faces, tint):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    assert not data.validate(verbose=False), name
    data.update()
    obj = bpy.data.objects.new(name,data)
    scene.collection.objects.link(obj)
    return finish(obj,name,tint)


def box(name, at, size, tint, bevel=.045, rotation=(0,0,0)):
    bpy.ops.mesh.primitive_cube_add(size=1,location=at)
    obj = finish(bpy.context.object,name,tint)
    for vert in obj.data.vertices:
        for i in range(3):
            vert.co[i] *= size[i]
    obj.rotation_euler = rotation
    if bevel:
        mod = obj.modifiers.new("Rounded casting edges","BEVEL")
        mod.width = bevel
        mod.segments = 4
        mod.harden_normals = True
        for face in obj.data.polygons:
            face.use_smooth = True
        obj.modifiers.new("Planar face normals","WEIGHTED_NORMAL")
    return obj


def oval(name, at, size, tint, rotation=(0,0,0), detail=2, smooth=True):
    if smooth:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=(12,24,32)[detail-1],
                                             ring_count=(7,14,20)[detail-1],radius=1,location=at)
    else:
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail,radius=1,location=at)
    obj = finish(bpy.context.object,name,tint)
    for vert in obj.data.vertices:
        for i in range(3):
            vert.co[i] *= size[i]
    obj.rotation_euler = rotation
    for face in obj.data.polygons:
        face.use_smooth = smooth
    return obj


def curve_sections(sections, subdivisions):
    """Cubic interpolation through the authored cross sections."""
    samples = []
    for i in range(len(sections)-1):
        a,b,c,d = (sections[j] for j in (max(0,i-1),i,i+1,min(i+2,len(sections)-1)))
        for step in range(subdivisions):
            t = step/subdivisions
            samples.append(tuple(.5*((2*q)+(-p+r)*t+(2*p-5*q+4*r-s)*t*t+
                                  (-p+3*q-3*r+s)*t*t*t) for p,q,r,s in zip(a,b,c,d)))
    return samples+[sections[-1]]


def tube(name, points, radii, tint, sides=10, rounded=False):
    """Closed circular sections following a bend from one endpoint to the other."""
    if rounded:
        sections = curve_sections([(*point,radius) for point,radius in zip(points,radii)],4)
        points = [section[:3] for section in sections]
        radii = [section[3] for section in sections]
    sides = max(sides,16)
    points = [Vector(point) for point in points]
    verts = []
    first = None
    for i,(point,radius) in enumerate(zip(points,radii)):
        tangent = (points[min(i+1,len(points)-1)]-points[max(i-1,0)]).normalized()
        projected = first-tangent*first.dot(tangent) if first is not None else Vector()
        if projected.length_squared<1e-6:
            ref = Vector((0,0,1)) if abs(tangent.z)<.9 else Vector((0,1,0))
            projected = tangent.cross(ref)
        first = projected.normalized()
        second = tangent.cross(first)
        verts.extend(point+radius*(first*math.cos(j*math.tau/sides)+second*math.sin(j*math.tau/sides))
                     for j in range(sides))
    faces = [tuple(reversed(range(sides)))]
    for row in range(len(points)-1):
        for j in range(sides):
            a,b = row*sides+j,row*sides+(j+1)%sides
            faces.append((a,b,b+sides,a+sides))
    faces.append(tuple(range(len(verts)-sides,len(verts))))
    obj = mesh(name,verts,faces,tint)
    for face in obj.data.polygons[1:-1]:
        face.use_smooth = True
    return obj


def loft(name, profiles, tint, sides=20, stripe=False, irregularity=0, rounded=False):
    if rounded:
        profiles = curve_sections(profiles,4)
    sides *= 2
    verts = []
    for row,(z,x,y,rx,ry) in enumerate(profiles):
        for i in range(sides):
            a = i*math.tau/sides
            phase = row * (.125 if rounded else .5)
            r = 1 + irregularity*(.63*math.sin(4*a+phase)+.37*math.cos(7*a-phase))
            verts.append((x+rx*r*math.cos(a), y+ry*r*math.sin(a), z))
    faces = [tuple(reversed(range(sides)))]
    for row in range(len(profiles)-1):
        for i in range(sides):
            j = (i+1)%sides
            faces.append((row*sides+i,row*sides+j,(row+1)*sides+j,(row+1)*sides+i))
    faces.append(tuple(range(len(verts)-sides,len(verts))))
    obj = mesh(name,verts,faces,tint)
    for face in obj.data.polygons[1:-1]:
        face.use_smooth = True
    if stripe:
        obj.data.materials.append(materials["cream"])
        for face in obj.data.polygons[1:-1]:
            face.material_index = ((face.index-1)%sides)//4 % 2
    return obj


def turned_part(name, center, axis, profile, tint, sides=32, flatten=1):
    """Build a closed profile around an axis, including the bore for hollow parts."""
    origin = Vector(center)
    axis = Vector(axis).normalized()
    reference = Vector((0,0,1)) if abs(axis.z)<.98 else Vector((0,1,0))
    right = reference.cross(axis).normalized()
    up = axis.cross(right)
    verts = [origin+depth*axis+radius*(right*math.cos(i*math.tau/sides)
             +flatten*up*math.sin(i*math.tau/sides)) for depth,radius in profile for i in range(sides)]
    faces = []
    for row in range(len(profile)):
        current,next_row = row*sides,((row+1)%len(profile))*sides
        for i in range(sides):
            j = (i+1)%sides
            faces.append((current+i,current+j,next_row+j,next_row+i))
    obj = mesh(name,verts,faces,tint)
    for face in obj.data.polygons:
        row = face.index//sides
        face.use_smooth = profile[row][0] != profile[(row+1)%len(profile)][0]
    return obj


def wheel(x,y,z,r):
    side = -1 if x<0 else 1
    width = .12 if r>.2 else .083
    turned_part("Rounded tire shoulders",(x,y,z),(1,0,0),
        [(-width,r*.68),(-width,r*.84),(-width*.88,r*.94),(-width*.54,r),
         (width*.54,r),(width*.88,r*.94),(width,r*.84),(width,r*.68)],"rubber")
    turned_part("Recessed stamped wheel rim",(x,y,z),(1,0,0),
        [(-width*.88,r*.19),(-width*.88,r*.71),(width*.88,r*.71),(width*.88,r*.19)],"iron_blue")
    tube("Raised axle hub",[(x,y,z),(x+side*(width+.028),y,z)],[r*.31,r*.28],"steel",20)
    fasteners = 8 if r>.2 else 5
    for i in range(fasteners):
        a = i*math.tau/fasteners
        bolt((x+side*width*.885,y+math.cos(a)*r*.48,z+math.sin(a)*r*.48),
             (side,0,0),r*.055)


def bolt(at, axis=(0,-1,0), size=.06):
    point = Vector(at)
    end = point+Vector(axis)*size*.54
    tube("Recessed fastener collar",[point,end],[size,size],"iron")
    tube("Steel fastener head",[end,end+Vector(axis)*size*.35],[size*.64,size*.64],"silver",6)


def brace(points, radius, tint):
    tube("Reinforcing seam", points,[radius]*len(points),tint,rounded=True)


def surface_line(shell, name, path, tint, radius):
    """Project a raised food detail onto the front of the supplied mesh."""
    bpy.context.view_layer.update()
    matrix = shell.matrix_world
    inverse = matrix.inverted()
    direction = inverse.to_3x3() @ Vector((0,1,0))
    points = []
    for x,z in path:
        hit,point,normal,_ = shell.ray_cast(inverse @ Vector((x,-3,z)),direction)
        if hit:
            world_normal = (inverse.to_3x3().transposed() @ normal).normalized()
            points.append(matrix @ point+world_normal*radius*.32)
    if len(points)>=2:
        radii = [radius]*len(points)
        radii[0] *= .47
        radii[-1] *= .57
        tube(name,points,radii,tint,24,rounded=True)


def food_feature(shell, name, x, z, width, height, tint, tilt=0, recess=.030, pupil=False):
    """Inlay a compact feature just inside the food surface."""
    bpy.context.view_layer.update()
    matrix = shell.matrix_world
    inverse = matrix.inverted()
    direction = inverse.to_3x3() @ Vector((0,1,0))
    hit,point,normal,_ = shell.ray_cast(inverse @ Vector((x,-4,z)),direction)
    if not hit:
        return
    normal = (inverse.to_3x3().transposed() @ normal).normalized()
    center = matrix @ point
    rotation = normal.to_track_quat("Y","Z").to_euler()
    rotation.rotate_axis("Y",tilt)
    cutter = oval("Temporary recess tool",center+normal*.025,
                  (width*1.15,recess+.038,height*1.14),"black",rotation,detail=2)
    bpy.context.view_layer.update()
    difference = shell.modifiers.new("Feature recessed into food","BOOLEAN")
    difference.operation = "DIFFERENCE"
    difference.solver = "EXACT"
    difference.object = cutter
    with bpy.context.temp_override(object=shell,active_object=shell):
        bpy.ops.object.modifier_apply(modifier=difference.name)
    bpy.data.objects.remove(cutter,do_unlink=True)
    oval(name,center-normal*(recess*.78),(width,recess*.73,height),tint,rotation,detail=2)
    if pupil:
        oval("Small pupil inset in food eye",center-normal*.006,(width*.27,.009,height*.70),
             "black",rotation,detail=2)


def pose_parts(parts, angle, anchor):
    transform = Matrix.Translation(Vector(anchor)) @ Matrix.Rotation(angle,4,"Y")
    bpy.context.view_layer.update()
    for obj in parts:
        obj.matrix_world = transform @ obj.matrix_world


def corndog():
    for side in (-1,1):
        existing = set(collection.objects)
        tall = side<0
        profile = [(.06,0,.01,.142,.134),(.17,-.015,0,.257,.219),
            (.38,-.009,-.008,.318,.275),(.68,.011,0,.342,.294),
            (1.005,.02,.008,.339,.302),(1.26,.012,.019,.308,.273)]
        if tall:
            profile += [(1.46,.021,.023,.248,.231),(1.60,.032,.023,.128,.126),
                        (1.64,.037,.023,.035,.043)]
        else:
            profile += [(1.401,.015,.023,.236,.211)]
        shell = loft("Golden battered corn dog",profile,"batter" if tall else "crumb",32,
                     irregularity=.096,rounded=True)
        shell.data.materials.append(materials["crust_inner"])
        for vertex in shell.data.vertices:
            if not tall and vertex.co.z>1.23:
                angle = math.atan2(vertex.co.y,vertex.co.x)
                vertex.co.z += (vertex.co.z-1.23)*(.41*math.sin(angle+1.2)+.22*math.sin(angle*5))
        for face in shell.data.polygons:
            if not tall and face.center.z>1.34:
                face.material_index = 1
        if not tall:
            loft("Sausage cross section inside torn coating",
                [(1.26,.016,.029,.159,.151),(1.415,.028,.031,.168,.156),
                 (1.472,.042,.022,.151,.148)],"sausage",28)
            oval("Pink cut center of sausage",(.048,.006,1.468),(.129,.127,.026),"pink",(0,-.13,0),3)
        for i in range(14):
            z = .27+i*.082
            angle = i*2.392
            if math.sin(angle)<-.58 and .55<z<1.12:
                continue
            radial = Vector((math.cos(angle),math.sin(angle),0))
            hit,point,normal,_ = shell.ray_cast(Vector((0,0,z))+radial,-radial)
            if hit:
                size = .024+.02*(.5+.5*math.sin(i*7.32))
                oval("Rough crisp cornmeal blister",point-normal*.014,(size*1.26,size,size*.62),
                    "crumb" if tall else "toast",normal.to_track_quat("Z","Y").to_euler(),detail=1)
        for eye_side in (-1,1):
            food_feature(shell,"Dark blister eye in cornmeal",eye_side*.107,1.005+eye_side*.016,
                         .052,.023,"black",tilt=eye_side*(.39 if tall else .26))
        surface_line(shell,"Fold in fried batter",[(-.112,.724),(-.039,.750),(.041,.757),(.111,.744)],
                     "toast",.017)
        surface_line(shell,"Fairground condiment ribbon",
            [(-.268+i*.036,.428+.059*math.sin(i*1.34)+side*i*.003) for i in range(15)],
            "mustard_yellow" if tall else "red",.033)
        lean = side*.32
        anchor = (side*.28,.099*side,.84 if tall else .71)
        pose_parts(set(collection.objects)-existing,lean,anchor)

        start = Vector(anchor)+Matrix.Rotation(lean,3,"Y")@Vector((0,.01,.21))
        tip = (-side*.418,-.214 if tall else .211,.064)
        tube("Crossed load-bearing wooden skewer",[start,(side*.19,anchor[1],.69),
             (-side*.16,tip[1]*.56,.30),tip],[.073,.068,.054,.041],"wood",24,rounded=True)
        oval("Flattened skewer end",tip,(.071,.117,.062),"wood_dark",(0,0,-side*.33))
    loft("Crimped paper wrap holding crossed sticks",[(.457,-.017,.01,.214,.135),
        (.52,-.008,.011,.230,.154),(.611,-.001,.025,.241,.163),(.652,.007,.023,.226,.155)],
        "paper",24,irregularity=.135)


def pickle_pump():
    shell = tube("Gently curled whole dill pickle",[
        (-.94,.94,.33),(-.78,.78,.378),(-.48,.58,.451),(-.17,.22,.493),
        (-.051,-.21,.603),(.004,-.63,.783),(.058,-.73,.99),(.124,-.655,1.275)],
        [.132,.252,.343,.410,.426,.421,.373,.265],"pickle",40,rounded=True)
    slick = loft("Thin brine trail hugging the pavement",[(.006,-.386,.103,.670,.968),
        (.023,-.386,.103,.730,1.009),(.065,-.355,.106,.676,.947)],
        "olive",32,irregularity=.157)
    for side in (-1,1):
        food_feature(shell,"Pale watchful eye cut into dill rind",.055+side*.126,1.04,
                     .077,.040,"pickle_seed",side*.33,pupil=True)
    surface_line(shell,"Natural crease in pickle skin",
                 [(-.169,.779),(-.082,.791),(.021,.791),(.119,.782),(.190,.775)],"rind",.014)
    rng = random.Random(203)
    for _ in range(30):
        z = rng.uniform(.24,1.26)
        theta = rng.uniform(0,math.tau)
        direction = Vector((math.cos(theta),math.sin(theta),0))
        if direction.y<-.55 and z>.68:
            continue
        hit,point,normal,_ = shell.ray_cast(Vector((0,0,z))+2*direction,-direction, distance=2.48)
        if hit:
            size = rng.uniform(.045,.096)
            oval("Dill rind wart",point-normal*size*.43,(size,size*.83,size*.71),"rind",
                 normal.to_track_quat("Z","Y").to_euler(),detail=1)

    # The jar has broken into a tilted shield carried on the creature's back.
    glass = turned_part("Jar lid strapped near the tail",(-.55,.55,.563),(-.52,.79,.34),
        [(-.09,.38),(-.09,.427),(-.047,.476),(.030,.488),(.052,.456),(.029,.385)],
        "glass_dark",48,flatten=.91)
    glass.data.materials.append(materials["glass"])
    for face in glass.data.polygons:
        if face.index//48==3:
            face.material_index = 1
    brace([(-.64,.68,.75),(-.58,.78,.58),(-.49,.72,.44)],.053,"iron_blue")
    tube("Curved brine pump hose",[(-.61,.55,.61),(.19,.54,.95),(.82,.47,.92),
         (1.13,.20,.62),(1.12,-.31,.47)],[.112,.132,.14,.152,.132],"hose",24,rounded=True)
    turned_part("Low brass brine nozzle",(1.12,-.30,.47),(.04,-.98,-.13),
        [(-.08,.084),(-.08,.159),(.10,.184),(.23,.166),(.34,.177),(.37,.105),(.27,.077)],
        "brass",40)
    tube("Low pump rear lever",[(-.492,.48,.77),(-.56,.72,1.03),(-.73,.68,1.21)],
         [.10,.077,.066],"steel",20)
    oval("Pump handle knob",(-.73,.68,1.21),(.19,.103,.093),"glass_dark",(0,.18,-.4))
    crest = Vector((.129,-.647,1.268))
    axis = Vector((.18,.205,.961)).normalized()
    chip = turned_part("Dill pickle cross section with green rind",crest,axis,
        [(-.085,.018),(-.070,.209),(-.035,.257),(.014,.259),(.029,.225),(.030,.016)],
        "rind",48)
    chip.data.materials.append(materials["brine"])
    for face in chip.data.polygons:
        face.material_index = int(face.index//48>=4)
    for i in range(6):
        angle = i*math.tau/6
        seed_offset = Vector((.096*math.cos(angle),.095*math.sin(angle),0))
        seed_offset -= axis*axis.dot(seed_offset)
        oval("Seed inside pale pickle flesh",crest+axis*.031+seed_offset,
             (.013,.024,.013),"pickle_seed",(0,0,angle),detail=1)
    bpy.context.view_layer.update()
    pose = Matrix.Rotation(math.radians(58),4,"Z")
    for part in collection.objects:
        if part!=slick:
            part.location.z -= .075
    bpy.context.view_layer.update()
    for part in collection.objects:
        part.matrix_world = pose @ part.matrix_world


def cloven_hoof(x, y, splay):
    """One closed hoof with two ground-bearing lobes and a deep front cleft."""
    right = [(.029,-.267),(.071,-.312),(.130,-.305),(.167,-.264),(.180,-.185),
             (.159,-.069),(.136,.031),(.095,.097)]
    outline = [(0,-.146)]+right+[(0,.121)]+[(-u,v) for u,v in reversed(right)]
    rows = [(0,.89,.88,0),(.028,1,1,0),(.090,1,.96,.008),
            (.163,.80,.68,.027),(.228,.59,.38,.045)]
    rotation = Matrix.Rotation(splay,3,"Z")
    origin = Vector((x,y,0))
    verts = [origin+rotation@Vector((u*width,v*length+shift,z))
             for z,width,length,shift in rows for u,v in outline]
    count = len(outline)
    faces = [tuple(reversed(range(count)))]
    for row in range(len(rows)-1):
        for i in range(count):
            j = (i+1)%count
            faces.append((row*count+i,row*count+j,(row+1)*count+j,(row+1)*count+i))
    faces.append(tuple(range(len(verts)-count,len(verts))))
    hoof = mesh("Cloven brisket hoof",verts,faces,"hoof_dark")
    hoof.data.materials.append(materials["char"])
    for face in hoof.data.polygons[1:-1]:
        face.use_smooth = True
        face.material_index = int(face.index>1+count*3)
    bevel = hoof.modifiers.new("Rounded hoof-wall edges","BEVEL")
    bevel.width = .012
    bevel.segments = 3
    bevel.harden_normals = True


def brisket_slice(x,y,z,width,height,depth,variation):
    """A tapered transverse cut with a thin smoke ring under the pepper bark."""
    outline = [(-1.20,-.245),(-1.25,-.153),(-1.242,-.025),(-1.11,.095),(-.91,.192),
               (-.68,.295),(-.39,.325),(-.169,.288),(.135,.236),(.392,.223),
               (.660,.153),(.914,.103),(1.087,.038),(1.10,-.094),(.986,-.191),
               (.756,-.249),(.482,-.269),(.173,-.292),(-.153,-.306),(-.443,-.286),
               (-.757,-.291),(-1.023,-.269)]
    # Break up the rectangular cut, retaining the straight grain and beveled edge.
    rim = []
    for i,(u,v) in enumerate(outline):
        end_u,end_v = outline[(i+1)%len(outline)]
        for step in range(3):
            t = step/3
            wobble = math.sin((i*3+step)*1.69+variation)
            rim.append((u+(end_u-u)*t+.014*wobble,v+(end_v-v)*t+.013*wobble))

    rings = [(.57,-.017),(.81,-.023),(.90,-.019),(.956,-.008),(.988,.023),
             (1.0,.074),(.978,depth-.054),(.894,depth)]
    verts = [(x+u*scale*width+.059*axis,
              y+axis+.017*math.sin(u*5.3+variation)*scale,
              z+v*scale*height+.021*axis) for scale,axis in rings for u,v in rim]
    n = len(rim)
    faces = [tuple(reversed(range(n)))]
    for row in range(len(rings)-1):
        for i in range(n):
            j = (i+1)%n
            faces.append((row*n+i,row*n+j,(row+1)*n+j,(row+1)*n+i))
    faces.append(tuple(range(len(verts)-n,len(verts))))
    slab = mesh("Flat cross-grain smoked brisket slice",verts,faces,"brisket_lean")
    slab.data.materials.append(materials["pink"])
    slab.data.materials.append(materials["pepper_bark"])
    slab.data.materials.append(materials["fat_cap"])
    for face in slab.data.polygons[1:-1]:
        row,column = divmod(face.index-1,n)
        face.use_smooth = row>=2
        face.material_index = 1 if row==2 else 2 if row>=3 else 0
        if row in (3,4) and 12<column<31:
            face.material_index = 3
    slab.data.polygons[-1].material_index = 2
    return slab


def brisket():
    shell = brisket_slice(0,-1.12,1.031,1.02,1.32,.42,.6)
    brisket_slice(-.029,-.743,1.146,1.04,1.31,.40,1.9)
    brisket_slice(.023,-.362,1.240,1.11,1.42,.37,3.1)
    point_cut = brisket_slice(.108,.002,1.288,1.105,1.48,.73,4.3)
    for side in (-1,1):
        food_feature(shell,"Narrow eye under smoked crust",-.10+side*.267,1.143+side*.017,
                     .090,.023,"amber",side*.37)
    surface_line(shell,"Closed split following the beef grain",
                 [(-.331,.912),(-.242,.934),(-.122,.921),(-.039,.928),(.073,.926),(.196,.938)],
                 "pepper_bark",.015)
    surface_line(shell,"Pale uneven brisket fat cap",
        [(-1.04,1.150),(-.90,1.224),(-.73,1.284),(-.54,1.334),
         (-.39,1.345),(-.22,1.316),(-.15,1.337),(.05,1.305)],
        "fat_cap",.047)
    for step in range(5):
        z = .853+step*.052
        surface_line(shell,"Visible meat grain",
            [(-.99+step*.013,z),(-.85,z+.019),(-.741,z+.010),(-.653,z+.025)],
            "brisket_grain",.009 if step%2 else .012)
        surface_line(shell,"Visible meat grain",
            [(.523,z-.022),(.683,z+.005),(.774,z+.024),(.91-step*.021,z+.017)],
            "brisket_grain",.009)
    rng = random.Random(188)
    for _ in range(26):
        x = rng.uniform(-1.08,1.18)
        y = rng.uniform(-.015,.68)
        direction = Vector((0,0,-1))
        point_origin = Vector((x,y,2.16))
        hit,point,normal,_ = point_cut.ray_cast(point_origin,direction)
        if hit:
            size = rng.uniform(.019,.046)
            oval("Cracked black pepper on bark",point-normal*.009,(size,size*.64,size*.62),
                 "char",detail=1)
    for side in (-1,1):
        for y in (-.63,.57):
            reach = 1.37 if y<0 else 1.24
            tube("Crouched bark leg",[(side*.68,y,.93),(side*1.01,y,.72),
                (side*reach,y-.17,.35),(side*reach,y-.29,.202),(side*reach,y-.313,.159)],
                [.210,.202,.136,.093,.083],"char",24,rounded=True)
            cloven_hoof(side*reach,y-.342,side*(.29 if y<0 else .18))


def popcorn_kernel(at, scale, hue, variation):
    grain = oval("Single sculpted popcorn kernel",at,(1,1,1),hue,
                 (variation*.28,.22-variation*.38,variation*math.tau),detail=2)
    lobes = [(Vector((math.cos(a),math.sin(a),z)).normalized(),weight)
             for a,z,weight in ((.2,.55,.61),(2.18,.82,.69),(4.08,.40,.59),(5.25,-.73,.34))]
    for vertex in grain.data.vertices:
        direction = vertex.co.normalized()
        spread = sum(weight*max(direction.dot(lobe),0)**8 for lobe,weight in lobes)
        radius = scale*(.52+spread)
        vertex.co = Vector((direction.x*radius,direction.y*radius*.88,direction.z*radius*.90))


def popcorn():
    # A folded cardboard concession carton carries the kernels and defines the silhouette.
    carton = turned_part("Open striped concession carton",(0,.09,0),(0,0,1),
        [(.283,.020),(.283,.460),(.37,.492),(1.12,.645),(1.55,.736),
         (1.582,.74),(1.582,.673),(1.52,.670),(.46,.438),(.351,.020)],
        "red",64,flatten=.85)
    carton.data.materials.append(materials["cream"])
    carton.data.materials.append(materials["paper"])
    for v in carton.data.vertices:
        x,y,z = v.co
        v.co.x = math.copysign(abs(x)**.57 * math.hypot(x,(y-.09)/.85)**.43,x)
        v.co.y = .09+math.copysign(abs(y-.09)**.57 * math.hypot(x,(y-.09)/.85)**.43*.9325,y-.09)
        v.co.x += .035*(z-.6)
    for polygon in carton.data.polygons:
        row,index = divmod(polygon.index,64)
        polygon.material_index = 2 if row>=5 else int((index+2)//4%2)
    for side in (-1,1):
        food_feature(carton,"Toasted kernel-shaped eye in carton",side*.19,.99,.075,.037,
                     "black",side*.31,.045)

    oval("Packed kernel bed",(0,.09,1.491),(.631,.557,.165),"pop")
    rng = random.Random(416)
    for i in range(43):
        theta = i*2.399963
        distance = math.sqrt(i/43)
        x = .616*distance*math.cos(theta)
        y = .09+.521*distance*math.sin(theta)
        z = 1.52+.24*(1-distance**2)+rng.uniform(-.045,.043)
        popcorn_kernel((x,y,z),rng.uniform(.142,.209),"fluff" if i%4 else "pop",rng.random())
    for x,y,z,scale in ((-.38,-.36,1.65,.213),(.27,-.43,1.58,.229),(.61,-.19,1.56,.220),
                        (-.12,-.07,1.86,.225),(.15,.03,1.83,.227),(-.31,.12,1.79,.202)):
        popcorn_kernel((x,y,z),scale,"fluff",rng.random())

    box("Low concession cart undercarriage",(0,.08,.29),(1.16,.89,.14),"iron_blue",.055)
    tube("Solid rear wheel axle",[(-.63,.19,.267),(.63,.19,.267)],[.071,.071],"steel",24)
    for side in (-1,1):
        wheel(side*.58,.19,.275,.275)
    wheel(0,-.372,.149,.149)
    tube("Front caster fork",[(0,-.29,.352),(0,-.37,.204),(0,-.372,.149)],
         [.087,.072,.052],"iron_blue",24)
    brace([(-.38,.465,.34),(-.47,.61,.52),(-.36,.694,.79),(.36,.694,.79),
           (.47,.61,.52),(.38,.465,.34)],.036,"iron_blue")


def foam_crawler():
    barrel = turned_part("Sideways cask shell",(0,.270,.743),(0,1,0),
        [(-.83,.54),(-.83,.65),(-.57,.738),(0,.762),(.66,.657),(.78,.561),
         (.78,.04),(.62,.04),(.56,.502),(-.05,.661),(-.63,.595)],
        "wood",64)
    barrel.data.materials.append(materials["wood_dark"])
    barrel.data.materials.append(materials["wood_light"])
    for face in barrel.data.polygons:
        row,column = divmod(face.index,64)
        if row in (1,2,3,4):
            face.material_index = 1 if column%4==0 else 2 if column//4%4==1 else 0
        face.use_smooth = row in (1,2,3,4)
    for y,r in ((-.45,.708),(.06,.754),(.79,.671)):
        turned_part("Whole iron hoop on cask",(0,y,.743),(0,1,0),
            [(-.067,r-.044),(-.067,r),(-.039,r+.028),(.039,r+.028),(.07,r),(.07,r-.044)],
            "iron_blue",56)
    shell = loft("Beer body rolling out of cask",[(.04,0,-.91,.54,.65),
        (.11,.07,-.94,.92,.87),(.26,.095,-.95,.96,.83),(.48,.071,-.94,.781,.704),
        (.77,.018,-.77,.59,.54),(1.03,-.017,-.59,.45,.42),(1.21,-.04,-.52,.22,.29)],
        "beer",36,irregularity=.119,rounded=True)
    for x in (-.142,.202):
        food_feature(shell,"Dark eye recessed in the beer spill",x,.571,.057,.024,
                     "wood_dark",.25 if x>0 else -.28,.024)
    # Intersecting lobes are fused as a single foam cap.
    lobes = [oval("Foam contour",(x,y,z),(r,r*.99,r*.72),"fluff")
        for x,y,z,r in ((-.44,-.80,.89,.34),(-.20,-.88,.99,.37),(.113,-.98,.962,.36),
            (.39,-.86,.85,.36),(.58,-.76,.64,.30),(.68,-.73,.45,.24),
            (.69,-.69,.27,.18),(-.44,-.51,1.03,.30),(-.14,-.58,1.16,.33),
            (.17,-.55,1.13,.32),(.39,-.56,1.02,.29),(-.54,-.66,.71,.21),
            (-.46,-1.07,.779,.148),(-.50,-1.15,.701,.144),(-.48,-1.20,.614,.108),
            (.47,-1.09,.71,.15),(.49,-1.166,.617,.137),(.48,-1.242,.494,.095))]
    bpy.ops.object.select_all(action="DESELECT")
    foam = lobes[0]
    bpy.context.view_layer.objects.active = foam
    for lobe in lobes:
        lobe.select_set(True)
    bpy.ops.object.join()
    foam.name = "Single foaming crest leaking from cask"
    foam.data.remesh_voxel_size = .027
    bpy.ops.object.voxel_remesh()
    smooth = foam.modifiers.new("Rounded foam transitions","SMOOTH")
    smooth.factor = .88
    smooth.iterations = 11
    bpy.ops.object.modifier_apply(modifier=smooth.name)
    for face in foam.data.polygons:
        face.use_smooth = True
    for x,z,size in ((.55,.363,.061),(.62,.456,.073),(.70,.335,.049),(.53,.289,.044),
                     (-.46,.321,.06),(-.535,.426,.053),(-.636,.295,.073),(.406,.244,.052)):
        hit,point,normal,_ = shell.ray_cast(Vector((x,-3,z)),Vector((0,1,0)))
        if hit:
            oval("Amber carbonation bubble",point-normal*size*.47,(size,size*.76,size*.81),
                 "amber",normal.to_track_quat("Z","Y").to_euler(),detail=2)
    tube("Rear cask tap",[(.22,1.005,.72),(.22,1.18,.72),(.23,1.24,.56)],
         [.12,.111,.096],"brass",26,rounded=True)
    tube("Cask tap lever",[(.22,1.17,.755),(.22,1.19,1.06)],[.052,.072],"iron",20)
    oval("Red tap handle",(.22,1.19,1.076),(.108,.09,.107),"red_light")


def griller():
    loft("Wide low kettle grill",[(.39,0,.13,.67,.58),(.56,0,.08,1.00,.75),
        (.84,0,.02,1.31,.90),(1.13,0,.025,1.53,1.00),(1.29,0,.029,1.54,.98)],
        "iron_blue",42,rounded=True)
    turned_part("Grill lower jaw and open rim",(0,.03,0),(0,0,1),
        [(1.23,1.41),(1.23,1.54),(1.29,1.59),(1.405,1.57),
         (1.44,1.51),(1.41,1.34),(1.29,1.37)],"steel",72,flatten=.64)
    oval("Bed of coals",(0,.04,1.326),(1.37,.84,.108),"char")
    rng = random.Random(495)
    for i in range(30):
        angle = rng.uniform(0,math.tau)
        r = math.sqrt(rng.random())
        a = rng.uniform(.087,.169)
        oval("Glowing coal in open jaw",(1.27*r*math.cos(angle),.04+.80*r*math.sin(angle),1.448),
            (a,a*.70,a*.66),"ember" if i%4 else "coal",detail=1,smooth=False)
    for i in range(9):
        x=(i-4)*.292
        half=.899*math.sqrt(1-(x/1.49)**2)
        tube("Rounded cooking grate",[(x,.026-half,1.522),(x,.026+half,1.522)],
             [.024,.024],"iron",16)
    for i in range(4):
        x = -.957+i*.209
        y = -.075-i*.045
        tube("Glazed barbecued rib",[(x-.10,y+.26,1.582),(x-.017,y+.096,1.671),
             (x+.105,y-.193,1.674),(x+.184,y-.380,1.622)],
             [.120,.148,.141,.100],"steak_sear",24,rounded=True)
        tube("Pale rib bone ends at grate front",[(x+.147,y-.31,1.623),(x+.204,y-.422,1.628),
             (x+.247,y-.485,1.639)],[.054,.051,.062],"fat_cap",20,rounded=True)
        for offset in (-.016,-.128,-.232):
            mark = Vector((x+.031-offset*.45,y+offset,1.782+offset*.034))
            tube("Black grill-mark on rib",[mark+Vector((-.063,-.014,0)),mark+Vector((.071,.047,0))],
                 [.014,.013],"char",16)
    tube("Grilled bratwurst",[(.18,-.53,1.59),(.34,-.526,1.624),(.61,-.55,1.63),
         (.85,-.488,1.61)],[.065,.113,.108,.048],"sausage",24,rounded=True)
    for x in (.34,.492,.646):
        tube("Burnt bratwurst grill mark",[(x-.044,-.592,1.704),(x+.025,-.493,1.715)],
             [.018,.014],"char",16)
    hinge = Vector((0,.73,1.66))
    before_lid = set(collection.objects)
    lid = oval("Open kettle lid as upper jaw",(0,.42,2.11),(1.50,.97,.292),"red_light",
               (.83,0,-.04),3)
    for side in (-1,1):
        food_feature(lid,"Hot vent aperture in the kettle lid",side*.388,2.005,.103,.037,
                     "ember",side*.24,.038)
    tube("Cast lower edge of grill lid",[(-1.10,-.032,1.96),(-.79,-.298,1.89),
          (0,-.443,1.86),(.82,-.262,1.91),(1.14,.02,1.96)],[.065,.089,.091,.086,.066],
          "iron_blue",24,rounded=True)
    tube("Kettle lid lifting grip",[(-.32,.40,2.39),(-.31,.36,2.59),(.31,.36,2.59),(.32,.40,2.39)],
         [.083,.057,.057,.087],"iron",24,rounded=True)
    for part in set(collection.objects)-before_lid:
        part.location += Vector((0,.097,.195))
    for side in (-1,1):
        tube("Oversized rear lid hinge",[(side*.91,.63,1.22),(side*.90,.84,1.54),
            tuple(hinge+Vector((side*.89,.14,.61)))],[.129,.137,.116],"iron_blue",24,rounded=True)
        bolt((side*.91,.871,1.59),(0,1,0),.10)
        wheel(side*1.105,.41,.358,.358)
        tube("Kettle wheel axle",[(side*.65,.42,.49),(side*1.11,.41,.359)],
             [.113,.105],"iron",24)
        tube("Low wraparound kettle handle",[(side*1.37,-.34,1.15),(side*1.69,-.25,1.12),
          (side*1.69,.28,1.10),(side*1.36,.48,1.14)],[.096,.095,.094,.097],
          "iron_blue",24,rounded=True)
    tube("Front rolling stand",[(0,-.31,.62),(0,-.65,.302),(0,-.72,.195)],
         [.151,.117,.093],"iron_blue",24,rounded=True)
    wheel(0,-.726,.196,.196)
    box("Kettle ash vent face",(0,-.738,.808),(.604,.15,.243),"iron",.07)
    for x in (-.192,-.096,0,.096,.192):
        box("Glowing vertical ash slot",(x,-.817,.80),(.055,.026,.133),"ember",.023)


def fried_pickle_chip():
    face_center = Vector((0,0,.326))
    outline = [(-.115,.015),(-.104,.192),(-.073,.258),(-.005,.289),
               (.059,.285),(.099,.251),(.119,.201),(.118,.015)]
    chip = turned_part("Craggy fried pickle coin",face_center,(0,-1,0),
                      outline,"batter",48,flatten=.86)
    chip.data.materials.append(materials["rind"])
    chip.data.materials.append(materials["brine"])
    for polygon in chip.data.polygons:
        row = polygon.index//48
        polygon.material_index = 1 if row==5 else 2 if row==6 else 0
    for vertex in chip.data.vertices:
        location = vertex.co-face_center
        theta = math.atan2(location.z,location.x)
        ripple = 1+.045*math.sin(theta*9)+.036*math.cos(theta*14)
        vertex.co.x *= ripple
        vertex.co.z = face_center.z+location.z*ripple

    for angle in (.24,1.54,2.83,4.12,5.52):
        oval("Pale dill seed inside fried coin",(.083*math.cos(angle),-.119,.326+.082*math.sin(angle)),
             (.016,.009,.025),"pickle_seed",(0,-angle+.3,0),detail=2)
    for side in (-1,1):
        food_feature(chip,"Small eye recessed below breaded rim",side*.104,.378,.033,.023,
                     "black",side*.30,.018)
        for i in range(2):
            y = -.030+i*.125
            end = (side*(.390-i*.036),y-.047,.046)
            tube("Crispy crust crawling limb",[(side*.192,y,.210),(side*.294,y+.018,.251),
                 (side*.354,y-.01,.147),end],[.057,.055,.040,.034],
                 "toast",18,rounded=True)
            oval("Squashed crust toe",end,(.061,.043,.045),"batter",detail=2)
    rng = random.Random(281)
    for i in range(24):
        theta = i*math.tau/24
        r = .259+rng.uniform(-.015,.014)
        size = rng.uniform(.018,.035)
        oval("Crumb embedded in fried rim",(r*math.cos(theta),-.065+rng.uniform(-.031,.049),
             .326+.86*r*math.sin(theta)),(size,size*.89,size*.78),"crumb" if i%3 else "toast",detail=1)


def churro_bite():
    points = [(-.387,.138,.139),(-.312,.087,.251),(-.199,.046,.417),
              (-.017,.007,.505),(.173,-.053,.474),(.304,-.092,.337),(.361,-.138,.142)]
    radii = [.100,.111,.120,.128,.118,.111,.100]
    dough = tube("Bent ridged churro dough",points,radii,"toast",48,rounded=True)
    dough.data.materials.append(materials["crumb"])
    for ring in range(len(dough.data.vertices)//48):
        vertices = [dough.data.vertices[ring*48+i] for i in range(48)]
        center = sum((v.co for v in vertices),Vector())/48
        for i,vertex in enumerate(vertices):
            multiplier = 1+.15*math.cos(i*math.tau/6)
            vertex.co = center+(vertex.co-center)*multiplier
    for face in dough.data.polygons[1:-1]:
        face.material_index = int((face.index-1)%48%6 in (0,1,5))
    for end,neighbor in ((points[0],points[1]),(points[-1],points[-2])):
        end = Vector(end)
        axis = (end-Vector(neighbor)).normalized()
        oval("Pale airy centre at broken churro end",end+axis*.004,(.084,.086,.018),
             "crust_inner",axis.to_track_quat("Z","Y").to_euler(),detail=2)

    # The arched pastry rests on its two folded ends.
    for x,y in ((-.387,.138),(.361,-.138)):
        oval("Churro end touching ground",(x,y,.085),(.105,.117,.084),"batter",detail=2)
    for side in (-1,1):
        food_feature(dough,"Dark cinnamon eye in dough",.172+side*.056,.438,.026,.018,
                     "black",side*.31,.015)
    rng = random.Random(82)
    for i in range(28):
        x = rng.uniform(-.328,.321)
        if .075<x<.252 and i%2:
            continue
        z = .43-.52*abs(x)
        hit,point,normal,_ = dough.ray_cast(Vector((x,-2,z)),Vector((0,1,0)))
        if hit:
            size = rng.uniform(.010,.018)
            box("Sugar crystal in churro crust",point-normal*.003,(size,size,size),"cream",
                .002,(i*.77,i*.43,i*.28))


def fried_cookie():
    shell = loft("Split fried cookie batter shell",[(.11,.02,0,.35,.20),
        (.20,.01,0,.51,.262),(.46,-.017,0,.59,.307),(.72,-.032,0,.57,.28),
        (.91,-.075,.031,.40,.23),(1.01,-.10,.04,.188,.139)],
        "batter",38,irregularity=.097,rounded=True)
    center = Vector((-.034,-.272,.595))
    turned_part("Exposed cocoa sandwich cookie",center,(0,-1,0),
        [(-.046,.038),(-.046,.374),(-.014,.441),(.071,.434),(.085,.400),(.081,.030)],
        "cookie_crumb",48,flatten=.75)
    oval("Vanilla filling in broken cookie",(-.031,-.347,.563),(.325,.021,.038),
         "cream",(0,-.093,0))
    for side in (-1,1):
        oval("Dark pore above cookie filling",(side*.146-.034,-.351,.692),(.033,.018,.036),
             "black",(0,side*.30,0))
        end = (side*.473,-.036,.081)
        tube("Short fried-cookie batter leg",[(side*.359,.081,.344),(side*.461,.152,.258),
             (side*.507,.075,.156),end],[.112,.102,.080,.064],"toast",22,rounded=True)
        oval("Flattened batter foot",end,(.128,.134,.08),"crumb",detail=2)
    rng = random.Random(764)
    for i in range(34):
        angle = i*2.399963
        radial = Vector((math.cos(angle),math.sin(angle),0))
        z = rng.uniform(.21,.96)
        if radial.y<-.53 and .31<z<.83:
            continue
        hit,point,normal,_ = shell.ray_cast(Vector((0,0,z))+radial,-radial)
        if hit:
            size = rng.uniform(.020,.052)
            oval("Powdered sugar embedded in fried batter",point-normal*.013,
                 (size,size*.78,size*.53),"white",normal.to_track_quat("Z","Y").to_euler(),detail=1)


def turkey_drumstick():
    shell = loft("Tapered smoked turkey drumstick",[(.51,-.37,.03,.24,.26),
        (.67,-.385,0,.55,.44),(1.01,-.305,.01,.679,.54),(1.36,-.158,.02,.614,.53),
        (1.62,.040,.04,.433,.395),(1.84,.278,.075,.277,.267),(2.03,.447,.103,.168,.167)],
        "roasted_skin",42,irregularity=.111,rounded=True)
    tube("Exposed turkey shank bone",[(.348,.091,1.86),(.477,.127,2.052),
         (.632,.157,2.167),(.774,.173,2.269)],[.144,.129,.104,.123],"fat_cap",28,rounded=True)
    for y,z in ((.057,2.295),(.252,2.265)):
        oval("Rounded knuckle on shank bone",(.823,y,z),(.183,.144,.157),"cream",(0,.34,.07))
    for side in (-1,1):
        for front in (-1,1):
            x = side*(.53 if front<0 else .39)-.15
            y = front*.34
            end = (x, y-.103,.084)
            tube("Low drumstick support leg",[(x*.80,y*.74,.821),(x+side*.134,y,.493),
                 (x+side*.077,y,.245),end],[.141,.124,.098,.078],
                 "steak_sear",24,rounded=True)
            oval("Flattened roast foot",end,(.135,.184,.083),"roasted_skin",detail=2)
    for side in (-1,1):
        food_feature(shell,"Roast eye below glazed skin",-.294+side*.161,1.22,
                     .077,.028,"black",side*.30,.026)
    surface_line(shell,"Split in smoked turkey skin",[(-.606,1.009),(-.449,.96),
                 (-.279,.975),(-.132,1.021)],"char",.017)
    for x,z in ((-.650,1.089),(-.651,1.30),(.039,1.376),(.119,1.48),(.236,1.69)):
        surface_line(shell,"Amber crease in drumstick glaze",
                     [(x-.04,z-.044),(x,z),(x+.004,z+.073)],"roast_glaze",.021)


def lemonade_cup():
    cup = loft("Flared paper lemonade cup",[(.294,0,0,.349,.356),(.36,0,0,.405,.399),
        (.74,-.019,0,.463,.458),(1.28,-.05,.037,.535,.507),(1.57,-.074,.054,.572,.527)],
        "lemonade",36,irregularity=.022,rounded=True)
    turned_part("Rolled paper rim on lemonade cup",(-.074,.054,1.56),(0,0,1),
        [(-.05,.531),(-.05,.553),(-.019,.589),(.035,.589),(.060,.557),(.052,.532)],
        "cream",64,flatten=.94)
    oval("Lemonade just inside cup opening",(-.074,.054,1.54),(.546,.502,.012),"lemon_pulp")
    tube("Bent striped lemonade straw",[(.144,.068,1.561),(.124,.065,1.84),
         (.136,.06,1.99),(.263,.013,2.092),(.412,-.05,2.185)],[.048]*5,"red",24,rounded=True)
    tube("Cream stripe wrapping across straw bend",[(.124,.036,1.833),(.128,.031,1.934),
         (.173,.023,2.002),(.254,-.026,2.066)],[.018,.020,.018,.014],"cream",16,rounded=True)
    for x,y,z in ((-.21,.27,1.579),(.077,.218,1.585),(-.255,-.114,1.570)):
        box("Ice cube at lemonade lid", (x,y,z),(.194,.159,.180),"ice_blue",.029,(.18,.13,x*2))
    wedge = turned_part("Bright lemon slice on cup rim",(-.423,-.232,1.626),(-.44,-.77,.44),
        [(-.033,.016),(-.033,.239),(.005,.247),(.032,.232),(.029,.016)],"mustard_yellow",48)
    wedge.data.materials.append(materials["lemon_pulp"])
    for polygon in wedge.data.polygons:
        if polygon.index//48==3:
            polygon.material_index = 1
    axis = Vector((-.44,-.77,.44)).normalized()
    center = Vector((-.423,-.232,1.626))+axis*.031
    right = Vector((0,0,1)).cross(axis).normalized()
    up = axis.cross(right)
    for i in range(7):
        a = i*math.tau/7
        ray = math.cos(a)*right+math.sin(a)*up
        tube("Pale lemon segment divider",[center+ray*.018,center+ray*.204],[.009,.006],"cream",12)
    for side in (-1,1):
        food_feature(cup,"Small eye set into lemonade cup",side*.168-.05,1.148,
                     .071,.043,"olive",side*.26,.026)
        end = (side*.571,-.150,.092)
        tube("Folded drink carrier leg",[(side*.283,.059,.48),(side*.44,.048,.33),
             (side*.58,-.105,.176),end],[.106,.105,.087,.078],"paper",20,rounded=True)
        oval("Wide cardboard carrier foot",end,(.141,.178,.09),"wood_light",detail=2)
    box("Cardboard holder under lemonade",(-.012,0,.341),(.834,.744,.185),"paper",.080)


designs = [
    ("CornDogTwin",corndog),("PicklePump",pickle_pump),("BrisketCharger",brisket),
    ("PopcornCart",popcorn),("FoamCrawler",foam_crawler),("HalftimeGriller",griller),
    ("FriedPickleChip",fried_pickle_chip),("ChurroBite",churro_bite),
    ("FriedCookie",fried_cookie),("TurkeyDrumstick",turkey_drumstick),("LemonadeCup",lemonade_cup),
]
built = []
for i,(name,build) in enumerate(designs):
    collection = bpy.data.collections.new(name)
    scene.collection.children.link(collection)
    build()
    bpy.context.view_layer.update()
    points = [obj.matrix_world @ Vector(corner) for obj in collection.objects for corner in obj.bound_box]
    low = Vector(tuple(min(p[i] for p in points) for i in range(3)))
    high = Vector(tuple(max(p[i] for p in points) for i in range(3)))
    if i<6:
        shift = Vector(((i%3-1)*5.4,(i//3)*5.6,-low.z))
    elif i<8:
        shift = Vector(((i-6.5)*2.3,9.7,-low.z))
    else:
        shift = Vector(((i-9)*4.2,13.1,-low.z))
    for obj in collection.objects:
        obj.location += shift
    built.append((collection,low+shift,high+shift))

collection = None
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 640
scene.render.resolution_y = 570
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.display.render_aa = "32"
style = scene.display.shading
style.light = "STUDIO"
style.studio_light = "paint.sl"
style.color_type = "MATERIAL"
style.show_shadows = True
style.show_cavity = True
style.cavity_type = "WORLD"
style.cavity_ridge_factor = .25
style.cavity_valley_factor = 1.15
style.show_specular_highlight = True
scene.world = bpy.data.worlds.new("Inspection backdrop")
scene.world.color = (.027,.040,.063)
scene.world.use_nodes = True
background = scene.world.node_tree.nodes.get("Background")
background.inputs["Color"].default_value = (.18,.22,.29,1)
background.inputs["Strength"].default_value = .38
scene.view_settings.view_transform = "AgX"
if TOON:
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 855
    background.inputs["Color"].default_value = (.34,.55,.71,1)
    floor = materials["asphalt"]
    floor.diffuse_color = (.47,.32,.19,1)
    floor_nodes = floor.node_tree.nodes
    floor_links = floor.node_tree.links
    floor_shader = next(node for node in floor_nodes if node.type == "BSDF_PRINCIPLED")
    floor_shader.inputs["Roughness"].default_value = 1
    floor_shader.inputs["Specular IOR Level"].default_value = 0
    floor_position = floor_nodes.new("ShaderNodeNewGeometry")
    brick = floor_nodes.new("ShaderNodeTexBrick")
    for key,value in {"Color1":(.57,.40,.25,1),"Color2":(.49,.33,.20,1),
                      "Mortar":(.39,.27,.18,1),"Scale":1,"Mortar Size":.009,
                      "Mortar Smooth":.008,"Brick Width":.52,"Row Height":.29}.items():
        brick.inputs[key].default_value = value
    floor_links.new(floor_position.outputs["Position"],brick.inputs["Vector"])
    floor_links.new(brick.outputs["Color"],floor_shader.inputs["Base Color"])
    floor_links.new(brick.outputs["Color"],floor_shader.inputs["Emission Color"])
    floor_shader.inputs["Emission Strength"].default_value = .25
bpy.ops.object.camera_add()
camera = bpy.context.object
camera.name = "Inspection camera"
camera.data.type = "ORTHO"
scene.camera = camera


def view(center, offset, width):
    camera.location = Vector(center)+Vector(offset)
    camera.rotation_euler = (Vector(center)-camera.location).to_track_quat("-Z","Y").to_euler()
    camera.data.ortho_scale = width


light_setup = [
    ("Warm key",(-3.5,-4,6),1350,5,(1,.84,.68)),
    ("Cool fill",(4,-1,3.5),830,4,(.67,.81,1)),
    ("Soft rim",(1,4,6),1670,3.5,(1,.86,.72)),
]
lights = []
for name,offset,power,size,color in light_setup:
    light = bpy.data.lights.new(name,"AREA")
    light.energy = power
    light.shape = "DISK"
    light.size = size
    light.color = color
    obj = bpy.data.objects.new(name,light)
    scene.collection.objects.link(obj)
    lights.append((obj,offset))

if TOON:
    for light,_ in lights:
        light.hide_render = True
    sun_data = bpy.data.lights.new("Texas daylight","SUN")
    sun_data.energy = 2.0
    sun_data.angle = math.radians(5)
    sun_data.color = (1,.91,.76)
    sun = bpy.data.objects.new("Texas daylight",sun_data)
    scene.collection.objects.link(sun)
    sun.rotation_euler = Vector((-.46,-.43,.78)).to_track_quat("Z","Y").to_euler()


def light_subject(center, rear=False):
    for light,(x,y,z) in lights:
        offset = (-x,-y,z) if rear else (x,y,z)
        light.location = Vector(center)+Vector(offset)
        light.rotation_euler = (Vector(center)-light.location).to_track_quat("-Z","Y").to_euler()


for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=="VIEW_3D":
            area.spaces.active.shading.color_type = "MATERIAL"
            region = area.spaces.active.region_3d
            region.view_distance = 23.0
            region.view_location = (0,6.0,1.5)
            region.view_rotation = Vector((.07,1,-.62)).to_track_quat("-Z","Y")
view((0,6.0,1.3),(1.3,-16,11),21)
light_subject((0,2.5,1.4))
bpy.context.preferences.filepaths.file_preview_type = "NONE"
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/(SCENE_NAME+".blend")))

render_output = next((argument for argument in RENDER_ARGS if argument != "--toon"),None)
if render_output:
    render_dir = Path(render_output)
    render_dir.mkdir(exist_ok=True)
    # Match ground contact, floor and background across inspection angles.
    stage = box("Render studio floor",(0,2,-.12),(200,200,.22),"asphalt",.01)
    for i,(current,low,high) in enumerate(built,1):
        for other in built:
            other[0].hide_render = other[0] != current
        center = (low+high)*.5
        width = max((high-low).length*1.07,3.35 if i<=6 else 1.38)
        for shot,offset in (("hero",(5,-10,4.5)),("rear",(-6,9,5))):
            view(center,offset,width)
            light_subject(center,rear=shot=="rear")
            scene.render.filepath = str(render_dir/f"{i:02d}_{shot}.png")
            bpy.ops.render.render(write_still=True)
    for other,_,_ in built:
        other.hide_render = True
    for index,x in ((6,-2.35),(7,-.95),(1,1.35)):
        subject,low,high = built[index]
        subject.hide_render = False
        center = (low+high)*.5
        for part in subject.objects:
            part.location += Vector((x-center.x,-center.y,-low.z))
    scene.render.resolution_x = 1200
    scene.render.resolution_y = 560
    view((-.1,0,.64),(0,-12,4.3),6.20)
    light_subject((0,0,.6))
    scene.render.filepath = str(render_dir/"small_enemies_scale.png")
    bpy.ops.render.render(write_still=True)
    print("FAIR_ENEMIES_RENDERED",len(built))
