"""Office fittings. Blender 5.2 --background --factory-startup --python Office_Bathhouse_build.py

Origin beneath the centre of the room. Blender (u,d,h) -> office (-9-d,h,15-u).
The tiled shell, pool walls, interactive shower, water and text live in maps/command.tscn.
"""
from pathlib import Path
import math
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parent
NAME = "Office_Bathhouse"
POOL_EXTENSION = 3.6
PI, TAU, cos, sin = math.pi, math.tau, math.cos, math.sin
COLORS = dict(iron="334751", steel="819da4", silver="c0d5d5", chrome="e7f2ee",
              shade="2a3939", walnut="603927", cedar="b56536", slat="d9904e",
              blond="f1b66b", trim="ffda85", ivory="ffefcc", milk="fff8e6",
              jade="135a55", lagoon="298778", mint="87d3b4", frost="bce4da",
              marine="1d557c", blue="3697c1", sky="9bdbed", ochre="d27322",
              mango="ffae23", yellow="ffd74c", wine="952e27", poppy="ed4932",
              coral="ff8460", mauve="d77964", pink="ffb798", soap="f7e6ad",
              gold="d79c4b", leaf="61954a", lime="a2bf4e", pine="277152",
              ceramic="e4c79d", glass="80acb5", gleam="d9ece5", glow="fff5c7")
verts, faces, paint = [], [], []


def face(indices, color):
    faces.append(tuple(indices))
    paint.append(color)


def loft(rings, color, caps=True):
    """Connect successive CCW profiles. Striped profiles also define hollow pots."""
    n, first = len(rings[0]), len(verts)
    for ring in rings:
        verts.extend(ring)
    colors = [color] * (len(rings)-1) if isinstance(color, str) else color
    for j, tint in enumerate(colors):
        for i in range(n):
            a, b = first+j*n+i, first+j*n+(i+1)%n
            face((a,b,b+n,a+n), tint)
    if caps:
        face(reversed(range(first,first+n)),colors[0])
        end = first+n*(len(rings)-1)
        face(range(end,end+n),colors[-1])


def box(x,y,z,w,d,h,c,cut=0.0):
    a,b = w/2,d/2
    if cut:
        p = min(cut, a*.95, b*.95)
        outline = [(-a+p,-b),(a-p,-b),(a,-b+p),(a,b-p),
                   (a-p,b),(-a+p,b),(-a,b-p),(-a,-b+p)]
    else:
        outline = [(-a,-b),(a,-b),(a,b),(-a,b)]
    loft([[(x+u,y+v,z+t) for u,v in outline] for t in (-h/2,h/2)],c)


def lathe(x,y,z,profile,c,sides=12):
    loft([[(x+r*cos(i*TAU/sides),y+r*sin(i*TAU/sides),z+h)
           for i in range(sides)] for r,h in profile],c)


def disc(x,y,z,r,h,c,n=12):
    lathe(x,y,z,[(r,-h/2),(r,h/2)],c,n)


def pipe(points,r,c,n=8):
    """Rings normal to the tangent for the bends in the rails and the hoses."""
    pts = list(map(Vector,points))
    rings, u = [], None
    for i,p in enumerate(pts):
        f = (pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized()
        if u is None:
            u = Vector((1,0,0)) if abs(f.x)<.85 else Vector((0,1,0))
        v = f.cross(u).normalized()
        u = v.cross(f)
        rings.append([p+r*(u*cos(k*TAU/n)+v*sin(k*TAU/n)) for k in range(n)])
    loft(rings,c)


def ring(x,y,z,r,wire,c):
    pipe([(x+r*cos(i*TAU/32),y,z+r*sin(i*TAU/32)) for i in range(33)],wire,c)


def basin(x,y,z,r,c,edge):
    lathe(x,y,z,[(r*a,r*b) for a,b in
          [(.69,0),(.78,.06),(.97,.59),(1.04,.62),(1.04,.71),(.93,.71),(.88,.63),(.70,.13)]],
          [c,c,c,edge,edge,c,c],20)
    disc(x,y,z+r*.14,r*.64,.008,edge,16)


def pump(x,y,z,h,c,button="ivory"):
    lathe(x,y,z,[(h*a,h*b) for a,b in
          [(.17,0),(.2,.06),(.2,.62),(.115,.74),(.115,.81)]],[c,c,c,button],10)
    disc(x,y,z+h*.4,h*.205,h*.26,"milk",10)
    disc(x,y,z+h*.86,h*.06,h*.16,"iron",8)
    box(x-h*.053,y,z+h*.96,h*.38,h*.14,h*.09,button,.02)


def towel(x,y,z,w,d,c):
    box(x,y,z+.049,w,d,.098,c,.046)
    for side in (-1,1):
        box(x+side*(w/2-.067),y,z+.052,.021,d+.004,.1,"milk")


def stool(x,y,c,rim):
    # Broad flared feet and a cut-out on each side, like a moulded bath stool.
    for a in (-1,1):
        for b in (-1,1):
            rings = []
            for h,k,l in [(.008,.198,.08),(.26,.137,.079),(.33,.137,.106)]:
                rings.append([(x+a*k+dx*l,y+b*k+dy*l,h)
                              for dx,dy in [(-1,-1),(1,-1),(1,1),(-1,1)]])
            loft(rings,c)
            box(x+a*.199,y+b*.199,.021,.16,.16,.038,rim,.02)
    box(x,y,.291,.487,.487,.12,c,.05)
    box(x,y,.362,.53,.53,.095,rim,.087)
    box(x,y,.412,.47,.47,.018,c,.072)
    box(x,y,.423,.12,.043,.007,rim,.021)


def wash_station(y, warm):
    c, rim = ("poppy","coral") if warm else ("mango","yellow")
    # Pale blue mirrors with rounded shoulders; only the original vanity reflects.
    for x,r,m in [(4.737,.536,"jade"),(4.708,.502,"gold"),(4.679,.473,"glass")]:
        pipe([(x+.013,y,2.08),(x-.014,y,2.08)],r,m,24)
        box(x,y,1.72,.027,2*r,.745,m)
    for a,b,h,length in [(-.27,-.02,2.03,.32),(-.21,-.076,1.93,.168)]:
        pipe([(4.654,y+a,h),(4.654,y+b,h+length)],.023,"gleam",6)
    box(4.625,y,1.32,.264,1.12,.067,"ivory",.026)
    box(4.617,y,1.27,.233,1.07,.035,"jade")
    for i in (-1,1):
        v=y+i*.148
        pipe([(4.763,v,1.08),(4.604,v,1.08)],.083,"steel")
        pipe([(4.611,v,1.08),(4.507,v,1.08)],.072,"chrome",10)
        pipe([(4.508,v,1.08),(4.492,v,1.08)],.045,"poppy" if i==1 else "blue")
    pipe([(4.68,y-.155,1.08),(4.68,y+.155,1.08)],.058,"silver")
    pipe([(4.673,y,1.08),(4.43,y,1.08),(4.36,y,1.056),(4.335,y,.985)],.04,"chrome")
    disc(4.335,y,.991,.045,.04,"steel")
    # A looped hand spray and an enamel soap dish.
    v=y+.59
    lift = .172 if warm else 0.0
    pipe([(4.638,y+.19,1.081),(4.56,y+.29,.845+lift*.78),(4.52,v-.18,.746+lift),
          (4.47,v,.785+lift),(4.47,v+.064,.89+lift),(4.49,v+.07,1.30),(4.585,v,1.831)],.022,"iron",6)
    box(4.64,v,1.75,.209,.107,.099,"steel")
    pipe([(4.55,v,1.644),(4.549,v,1.966),(4.485,v,2.062)],.048,"chrome")
    pipe([(4.532,v,2.032),(4.424,v,1.979)],.116,"silver",12)
    pipe([(4.422,v,1.977),(4.406,v,1.969)],.09,"iron",12)
    for a in [-.042,0,.042]:
        pipe([(4.407,v+a,1.975),(4.39,v+a,1.964)],.011,"chrome",5)
    basin(4.36,y,.56,.298,"mango" if warm else "mint","yellow" if warm else "frost")
    pump(4.58,y-.39,1.357,.313,"lagoon" if warm else "coral")
    box(4.575,y+.274,1.37,.155,.231,.031,"jade",.025)
    box(4.572,y+.274,1.409,.108,.175,.054,"pink" if warm else "soap",.043)
    stool(3.55 if warm else 3.41,-2.16 if warm else -3.196,c,rim)
    for h in [2.91,3.11]:
        box(4.707,y,h,.127,1.045,.052,"gold",.022)
    box(4.733,y,3.01,.123,.993,.183,"glow",.026)


def handrail(x):
    for y,z in [(-.474,.21),(.658,.84),(1.794,.21)]:
        disc(x,y,z+.019,.104,.037,"steel")
        disc(x,y,z+.046,.073,.024,"chrome")
    pipe([(x,-.474,.25),(x,-.474,1.061),(x,-.447,1.164),(x,-.392,1.236),
          (x,.39,1.716),(x,.478,1.753),(x,.856,1.753),(x,.96,1.714),
          (x,1.709,1.221),(x,1.774,1.148),(x,1.794,1.044),(x,1.794,.238)],.045,"silver",10)
    pipe([(x,.658,.88),(x,.658,1.75)],.042,"steel")


def spillway(x,hot):
    c="wine" if hot else "marine"
    edge="poppy" if hot else "blue"
    # The spout lips are the origin of the falling water in the scene.
    d = POOL_EXTENSION
    box(x,d+3.683,1.213,.955,.171,.31,"iron",.026)
    box(x,d+3.553,1.18,.855,.446,.118,"silver",.031)
    box(x,d+3.544,1.248,.687,.439,.023,"sky")
    for dx in (-.396,.396):
        box(x+dx,d+3.541,1.247,.077,.452,.151,"chrome",.018)
    box(x,d+3.321,1.155,.752,.023,.033,"chrome")
    # Enamel name panels with cream pinstripe and rivets.
    for w,h,y,color in [(2.285,.613,3.705,"iron"),(2.225,.56,3.663,"ivory"),
                        (2.163,.51,3.641,c),(2.123,.475,3.625,edge)]:
        box(x,d+y,1.703,w,.023,h,color)
    for dx in [-1.015,1.015]:
        pipe([(x+dx,d+3.615,1.703),(x+dx,d+3.594,1.703)],.029,"ivory",8)
    box(x+.274,d+3.604,1.703,.015,.02,.312,"ivory")


def steam_badge(x,y,z,k):
    # Raised Korean bathhouse sign on the shower front, no font dependency.
    for i,(r,m) in enumerate([(.552,"walnut"),(.528,"gold"),(.49,"ivory")]):
        d=y-.016*i
        pipe([(x,d+.026,z),(x,d-.019,z)],r*k,m,40)
    y-=.077
    ring(x,y,z,k*.439,k*.012,"poppy")
    arc=[(x+.336*k*cos(i*TAU/32),y,z-.177*k+.134*k*sin(i*TAU/32))
         for i in range(13,36)]
    pipe(arc,k*.031,"poppy")
    for i in [-1,0,1]:
        pipe([(x+(i*.155+.036*sin(j*TAU/14))*k,y,z+(-.124+j*.026+(i==0)*.035)*k)
              for j in range(15)],k*.033,"poppy")


def greenery(x,y,z):
    lathe(x,y,z,[(.153,0),(.213,.29),(.236,.294),(.236,.362),(.187,.362),(.187,.32)],
          ["jade","mint","lagoon","frost","walnut"],12)
    for i in range(12):
        a=i*2.4
        w=Vector((cos(a),sin(a),0))
        side=Vector((-sin(a),cos(a),0))
        start=Vector((x,y,z+.308))
        apex=start+w*(.124+.065*(i%4))+Vector((0,0,.296+.091*(i%5)))
        mid=start.lerp(apex,.6)+Vector((0,0,.137))
        t=len(verts)
        verts.extend([start,mid-side*.076,apex,mid+side*.076,mid+w*.049])
        for j in range(4):
            face([t+j,t+(j+1)%4,t+4],["leaf","pine","lime"][(i+j//2)%3])


def vanity():
    # Mirror at u = -4.719. Keep the reflective rectangle unobstructed.
    for z in (1.372,2.626):
        box(-4.678,-2.4,z,.088,2.09,.085,"slat")
    for y in (-3.408,-1.392):
        box(-4.678,y,2,.088,.084,1.305,"slat")
    box(-4.635,-2.4,2.845,.209,1.613,.16,"walnut")
    box(-4.504,-2.4,2.842,.092,1.511,.113,"glow",.035)
    pump(-4.445,-2.979,.913,.38,"poppy")
    pump(-4.436,-3.186,.913,.294,"mint","iron")
    for i in range(3):
        towel(-4.411,-1.647,.912+i*.105,.476,.44,["pink","ivory","mint"][i])
    pipe([(-4.677,-2.4,1.178),(-4.607,-2.4,1.254),(-4.434,-2.4,1.254),
          (-4.384,-2.4,1.218),(-4.384,-2.4,1.158)],.034,"chrome")
    # Low wooden towel bench and a stack of spare linens by the entrance.
    for i in range(4):
        box(-2.666,-3.665+i*.147,.54,1.97,.125,.096,"slat" if i%2 else "cedar",.023)
    for i in range(3):
        towel(-2.145,-3.477,.59+.102*i,.636,.405,["milk","mint","ivory"][i])
    greenery(-3.322,-3.47,.59)
    for i in range(4):
        x=-3.397+i*.49
        pipe([(x,-3.715,2.044),(x,-3.562,2.044)],.045,"gold")
        for h in (1.318,1.373):
            box(x,-3.569,h,.355,.027,.024,"ivory" if i!=1 else "jade")
    # Round drain at world (-8.6,15).
    for k in range(-3,4):
        span = 2*math.sqrt(.185**2-(k*.047)**2)
        box(k*.047,-.4,.023,.021,span,.009,"silver")
    # Slim jamb at the mirror end. The sliding curtain hangs from the recessed
    # track in ShowerBooth, keeping the folded fabric clear of the opening.
    for k in range(9):
        box(-4.75+k*.065,.712,1.61,.052,.035,3.217,"cedar" if k%3 else "slat")
    for h in (.11,3.155):
        box(-4.49,.674,h,.578,.064,.074,"walnut")
    steam_badge(-4.49,.631,1.813,.467)


def ceiling_lamp(x,y):
    box(x,y,4.677,1.76,.785,.172,"walnut",.036)
    box(x,y,4.567,1.662,.688,.072,"ivory",.038)
    box(x,y,4.512,1.59,.606,.051,"glow",.053)
    for a in (-.675,.675):
        box(x+a,y,4.516,.038,.662,.096,"gold")


def pool_wing():
    # Continue the timber and frosted glazing into the narrower bay past the shower.
    d = POOL_EXTENSION
    mid = 3.77 + d*.5
    for i in range(15):
        box(1.537,3.77+(i+.5)*d/15,4.886,6.47,d/15-.02,.103,["cedar","slat","slat"][i%3])
    for x in (-1.596,1.597,4.657):
        box(x,mid,4.733,.166,d+.04,.213,"walnut")
        box(x,mid,4.625,.092,d+.04,.02,"slat")
    box(1.537,d+3.66,4.648,6.47,.18,.228,"walnut")
    box(1.537,d+3.66,4.52,6.47,.18,.043,"gold")
    for x in (.047,3.12):
        ceiling_lamp(x,mid)
    for x,side in [(-1.618,1),(4.696,-1)]:
        box(x,mid,3.879,.088,d-.19,1.241,"walnut")
        box(x+side*.062,mid,3.879,.067,d-.31,1.082,"gleam")
        for i in range(6):
            y=mid+(i-2.5)*.545
            box(x+side*.104,y,3.895,.012,.52,.987,"frost" if i%2 else "sky")
            box(x+side*.126,y+.26,3.88,.039,.039,1.104,"cedar")
        for h in (3.369,4.109,4.4):
            box(x+side*.134,mid,h,.038,d-.306,.037,"cedar")
    for x in (-1.605,4.563):
        box(x,d+3.633,3.022,.187,.19,.944,"walnut",.028)
        box(x,d+3.522,3.022,.145,.157,.811,"glow",.042)
        for z in (2.644,3.398):
            box(x,d+3.505,z,.189,.172,.053,"gold")


def room():
    # Timber lattice, inset milky glass, rounded corners and a cypress ceiling.
    for i in range(31):
        box(0,-3.682+i*.245,4.886,9.56,.223,.103,["cedar","slat","slat"][i%3])
    for x in (-4.657,-1.868,1.597,4.657):
        box(x,0,4.733,.166,7.594,.213,"walnut")
        box(x,0,4.625,.092,7.586,.02,"slat")
    for y in (-3.66,3.66):
        box(0,y,4.648,9.528,.18,.228,"walnut")
        box(0,y,4.52,9.54,.18,.043,"gold")
    for x in (-3.276,.047,3.12):
        for y in (-2.16,1.881):
            ceiling_lamp(x,y)
    # Frosted panes over the sinks, shower and squatting wash stations.
    for sign in (-1,1):
        x=4.696*sign
        box(x,0,3.879,.088,7.396,1.241,"walnut")
        box(x-sign*.062,0,3.879,.067,7.208,1.082,"gleam")
        for i in range(12):
            y=-3.322+i*.604
            box(x-sign*.104,y,3.895,.012,.581,.987,"frost" if i%2 else "sky")
            box(x-sign*.126,y+.295,3.88,.039,.039,1.104,"cedar")
        for h in (3.369,4.109,4.4):
            box(x-sign*.134,0,h,.038,7.256,.037,"cedar")
    for i in range(5):
        for j in range(3):
            box(-4.457+i*.543,3.689,2.954+j*.51,.511,.078,.474,"frost" if (i+j)%3 else "gleam",.024)
    pool_wing()
    # Bright edges along the steps; rails run down into the water too.
    for x,width in [(.15,1.8),(3.31,1.7)]:
        for side in (-1,1):
            for i in range(3):
                d=.66+side*(.17+.375*(3-i)-.041)
                box(x,d,.21*(i+1)+.004,width-.05,.039,.007,"ivory")
                box(x,d-side*.044,.21*(i+1)+.004,width-.05,.013,.007,"jade")
        for d,z in ((2.33,0),(2.705,-.2)):
            box(x,d-.041,z+.004,width-.05,.039,.007,"ivory")
            box(x,d-.085,z+.004,width-.05,.013,.007,"jade")
    handrail(-.68)
    handrail(2.543)
    spillway(.15,True)
    spillway(3.31,False)
    wash_station(-1.825,True)
    wash_station(-3.172,False)
    # Nesting washbasins and a folded green scrub mitt with dark woven bands.
    for i in range(3):
        basin(4.348,-1.251,.56+i*.069,.218,["jade","mango","poppy"][i],
              ["mint","yellow","coral"][i])
    box(4.125,-2.436,.575,.317,.24,.03,"lime",.015)
    box(3.971,-2.436,.41,.033,.24,.35,"lime")
    for z in (.275,.312,.476,.513):
        box(3.951,-2.436,z,.012,.24,.017,"jade")
    # The same raised emblem on the hall lightbox and the stall.
    box(0,-4.276,3.62,3.315,.084,.852,"walnut",.028)
    box(0,-4.323,3.62,3.218,.036,.775,"gold",.012)
    box(0,-4.351,3.62,3.159,.035,.716,"jade",.01)
    steam_badge(-1.159,-4.385,3.62,.577)
    for x in (-1.444,1.444):
        for h in (3.32,3.92):
            pipe([(x,-4.362,h),(x,-4.387,h)],.021,"trim")
    for x in (-1.51,1.51):
        box(x,-4.282,1.496,.061,.045,2.965,"slat")
    box(0,-4.285,3.05,3.226,.05,.067,"blond")
    vanity()


def linear(value):
    srgb = [v/255 for v in bytes.fromhex(value)]
    return [((v+.055)/1.055)**2.4 if v>.04045 else v/12.92 for v in srgb]+[1.0]


def build():
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    room()
    mesh = bpy.data.meshes.new(NAME)
    mesh.from_pydata(verts,[],faces)
    assert not mesh.validate(clean_customdata=False)
    mesh.update()
    obj = bpy.data.objects.new(NAME,mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    attr = mesh.color_attributes.new(name="Color",type="BYTE_COLOR",domain="CORNER")
    keys = sorted(set(paint))
    for key in keys:
        mat = bpy.data.materials.new(NAME+"_"+key)
        mat.diffuse_color = linear(COLORS[key])
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = mat.diffuse_color
        bsdf.inputs["Roughness"].default_value = .79
        mesh.materials.append(mat)
    for poly,key in zip(mesh.polygons,paint,strict=True):
        poly.material_index = keys.index(key)
        for idx in poly.loop_indices:
            attr.data[idx].color = mesh.materials[poly.material_index].diffuse_color
    for scr in bpy.data.screens:
        for area in scr.areas:
            if area.type=="VIEW_3D":
                space=area.spaces.active
                space.shading.type="SOLID"
                space.shading.color_type="MATERIAL"
                space.overlay.show_overlays=False
                space.region_3d.view_location=(0,POOL_EXTENSION*.5,2.2)
                space.region_3d.view_distance=13.6
                space.region_3d.view_rotation=Vector((.056,1,-.27)).to_track_quat('-Z','Y')
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/(NAME+".blend")),compress=True)
    # One draw surface in Godot. The Blender master retains the editable material slots.
    bpy.ops.export_scene.gltf(filepath=str(ROOT/(NAME+".glb")),export_format="GLB",
                              use_selection=True,export_materials="NONE",export_vertex_color="ACTIVE",
                              export_all_vertex_colors=True,export_texcoords=False,export_animations=False)
    bpy.ops.wm.open_mainfile(filepath=str(ROOT/(NAME+".blend")))
    obj=bpy.data.objects[NAME]
    mesh=obj.data
    assert len(bpy.context.scene.objects)==1 and obj.matrix_world.is_identity
    assert 9.4<obj.dimensions.x<9.71 and 8.2<obj.dimensions.y-POOL_EXTENSION<8.35, obj.dimensions
    # The last tread now has its edge strip 20 cm below the lobby floor.
    assert -.201<min(v.co.z for v in mesh.vertices)<-.195 and 4.9<max(v.co.z for v in mesh.vertices)<5.01
    assert len(mesh.materials)==len(keys) and {p.material_index for p in mesh.polygons}==set(range(len(keys)))
    assert all(p.normal.length>.999 and p.area>1e-7 for p in mesh.polygons)
    for p in mesh.polygons:
        col=mesh.color_attributes["Color"].data[p.loop_start].color
        ref=mesh.materials[p.material_index].diffuse_color
        assert max(abs(a-b) for a,b in zip(col,ref))<.01
    assert all(a.spaces.active.shading.color_type=="MATERIAL" for s in bpy.data.screens
               for a in s.areas if a.type=="VIEW_3D")
    print("BATHHOUSE_OK",obj.dimensions,len(mesh.polygons),"faces",len(keys),"materials")


if __name__=="__main__":
    build()
