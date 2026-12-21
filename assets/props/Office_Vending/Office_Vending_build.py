"""Office milk bar and its four matching, hand-held products. Blender 5.2.
Run in background with --factory-startup. Shelf samples use the same profiles
as the bottles you get. Front is -Y in Blender, +Z once imported into Godot.
"""
from math import cos, sin, tau, pi
from pathlib import Path
import bpy
from mathutils import Vector

DIR = Path(__file__).resolve().parent
NAMES = ("Office_BananaMilk", "Office_PlainMilk", "Office_StrawberryMilk", "Office_Yakult")
PALETTE = dict(
    ink="182d37", graphite="354750", steel="6f888b", chrome="c1dddd", light="ecffff",
    teal="105b60", pine="0c746e", mint="49c6af", foam="a0ecd3", surf="69d9c5",
    biscuit="dfbd87", ivory="ffefd1", white="fffef3", butter="ffdd73", amber="ffa32d",
    gold="da7a21", cocoa="794127", lemon="ffeb83", banana="ffe16a", leaf="108242",
    lime="74c941", emerald="166b39", blue="1669bb", sky="6bd6ff", snow="f5fbff",
    ruby="aa1b40", pink="ff9fb8", berry="ed3658", blush="ffcad0", cream="ffe0ad",
    coral="ff663f", brick="c33025", red="fa3628", coffee="a55127", frost="d6f4ef")
verts, faces, paints = [], [], []


def face(ids, color):
    faces.append(tuple(ids))
    paints.append(color)


def solid(rings, color):
    n, first = len(rings[0]), len(verts)
    for ring in rings:
        verts.extend(ring)
    colors = [color]*(len(rings)-1) if isinstance(color, str) else color
    for j, tint in enumerate(colors):
        for i in range(n):
            a, b = first+j*n+i, first+j*n+(i+1)%n
            face((a,b,b+n,a+n), tint)
    face(reversed(range(first,first+n)),colors[0])
    end = first+n*(len(rings)-1)
    face(range(end,end+n), colors[-1])


def box(x,y,z,w,d,h,c,bevel=0):
    """Cabinet parts. Chamfer the front silhouette, keep the flat top."""
    a, b = w/2, h/2
    t = min(bevel,a*.95,b*.95)
    outline = [(-a+t,-b),(a-t,-b),(a,-b+t),(a,b-t),
               (a-t,b),(-a+t,b),(-a,b-t),(-a,-b+t)] if t else [(-a,-b),(a,-b),(a,b),(-a,b)]
    solid([[(x+u,y-v,z+h0) for u,h0 in outline] for v in (-d/2,d/2)], c)


def roundel(x,y,z,r,d,c,n=16):
    solid([[(x+r*cos(i*tau/n),y-v,z+r*sin(i*tau/n)) for i in range(n)] for v in (-d/2,d/2)],c)


def lathe(profile,tints,steps):
    solid([[(r*cos(i*tau/steps),r*sin(i*tau/steps),h) for i in range(steps)]
           for h,r in profile],tints)


def label(x,z,y,w,h,c,points=12):
    start = len(verts)
    verts.extend([(x+w*cos(i*tau/points),-y,z+h*sin(i*tau/points)) for i in range(points)])
    face(range(start,start+points), c)


def print_shape(points,y,c):
    start = len(verts)
    verts.extend((x,-y,z) for x,z in points)
    face(range(start,start+len(points)), c)


def badge(flavor):
    # Printed emblems on a raised oval sticker, legible without brand lettering.
    tone = ("leaf","blue","ruby")[flavor]
    label(0,.235,.184,.119,.097,tone,16)
    label(0,.235,.185,.11,.089,"white",16)
    if flavor==0:
        print_shape([(-.079,.259),(-.046,.201),(.0,.178),(.052,.192),(.082,.238),
                     (.082,.281),(.061,.284),(.047,.254),(.011,.233),(-.034,.237)],.186,"gold")
        print_shape([(-.078,.261),(-.041,.211),(.0,.196),(.044,.205),(.071,.242),
                     (.068,.274),(.047,.254),(.011,.233),(-.034,.237)],.187,"banana")
        print_shape([(.056,.274),(.067,.294),(.087,.291),(.082,.274)],.188,"emerald")
        label(-.075,.257,.188,.009,.009,"cocoa",6)
    elif flavor==1:
        for x in (-.064,.064):
            label(x,.255,.186,.025,.022,"ink",8)
        label(0,.236,.187,.064,.061,"ink",12)
        label(0,.236,.188,.058,.055,"white",12)
        label(.033,.263,.189,.023,.023,"ink",9)
        for side in (-1,1):
            label(side*.028,.24,.19,.007,.011,"ink",7)
        label(0,.212,.191,.049,.028,"pink",10)
        for side in (-1,1):
            label(side*.014,.216,.192,.005,.007,"ruby",6)
    else:
        print_shape([(-.06,.243),(-.02,.183),(0,.174),(.02,.183),(.06,.243),
                     (.054,.265),(.025,.278),(-.025,.278),(-.054,.265)],.186,"berry")
        print_shape([(-.063,.282),(-.018,.282),(0,.308),(.018,.282),(.063,.282),
                     (.03,.263),(.036,.247),(0,.26),(-.028,.245),(-.026,.263)],.187,"leaf")
        for x,z in ((-.029,.239),(.018,.235),(.0,.202),(-.017,.22),(.035,.25)):
            label(x,z,.188,.004,.007,"lemon",5)


def jar(i, n):
    tint = ("banana","snow","pink")[i]
    dark = ("leaf","blue","ruby")[i]
    bright = ("lime","sky","berry")[i]
    lathe([(0,.111),(.014,.128),(.058,.143),(.12,.158),(.19,.176),(.206,.18),
           (.214,.182),(.24,.182),(.248,.18),(.30,.165),(.381,.137),(.402,.119),
           (.409,.102),(.418,.102),(.418,.087),(.398,.086),(.394,.081)],
          [tint,tint,tint,tint,tint,dark,bright,dark,tint,tint,tint,"white",
           tint,"white","biscuit",tint],n)
    lathe([(.126,.162),(.139,.165)],dark,n)
    lathe([(.321,.16),(.331,.157)],dark,n)
    lathe([(.419,.112),(.431,.12),(.452,.12),(.461,.112),(.463,.096),(.464,.084)],
          [dark,dark,bright,"white",bright],n)
    lathe([(.464,.074),(.466,.073)],dark,n)
    box(.083,-.083,.448,.067,.069,.007,bright,.003)
    badge(i)


def cultured(n):
    lathe([(0,.099),(.01,.118),(.034,.121),(.049,.113),(.061,.116),
           (.176,.116),(.193,.121),(.217,.114),(.25,.082),(.289,.079),
           (.311,.094),(.328,.114),(.358,.114),(.385,.075),(.398,.075),
           (.398,.063),(.377,.063),(.374,.059)],
          ["cream","cream","ivory","cream","cream","ivory","cream","cream",
           "cream","ivory","cream","cream","cream","ivory","white","biscuit","cream"],n)
    for height,r,hue in ((.056,.119,"red"),(.074,.119,"brick"),(.167,.119,"brick"),
                         (.186,.123,"red"),(.34,.116,"red"),(.355,.116,"red")):
        lathe([(height-.005,r),(height+.005,r)],hue,n)
    lathe([(.399,.082),(.408,.092),(.425,.092),(.434,.084),(.436,.058)],
          ["brick","red","coral","red"],n)
    label(0,.121,.119,.089,.044,"brick",16)
    label(0,.121,.12,.082,.038,"white",16)
    for j in (-1,0,1):
        label(j*.035,.121,.121,.015,.023 if j==0 else .015,"red",8)


def product(i, x=0, y=0, z=0, scale=1.0, sample=False):
    first = len(verts)
    n = 12 if sample else 20
    if i==3:
        cultured(n)
    else:
        jar(i,n)
    for j in range(first,len(verts)):
        a,b,c = verts[j]
        verts[j] = (x+scale*a,y+scale*b,z+scale*c)


# The front is a single folded surface with two recessed openings. Its only
# lettering is the pair of localized 3D labels in the authored office scene.
PALETTE.update(
    porcelain="faf9ef", shade="e4e7df", seam="aebbb7", spruce="183939",
    deep="102828", bay="285051", led="ddfff5", button="e5f1eb", trim="809895")


def silhouette(x,z,w,h,r,steps=3):
    """Quarter circles on the front elevation, counterclockwise from bottom right."""
    r = min(r, .495*w, .495*h)
    for corner,(u,v) in enumerate(((1,-1),(1,1),(-1,1),(-1,-1))):
        for j in range(steps+1):
            a = (corner-1 + j/steps) * pi/2
            yield (x+u*(w/2-r)+r*cos(a), z+v*(h/2-r)+r*sin(a))


def plate(x,z,w,h,r,d,c,steps=3):
    print_shape(list(silhouette(x,z,w,h,r,steps)),d,c)


def loop(path,depth):
    start = len(verts)
    verts.extend((x,-depth,z) for x,z in path)
    return list(range(start,len(verts)))


def bridge(a,b,tint):
    for j in range(len(a)):
        k = (j+1)%len(a)
        side = (a[j],a[k],b[k],b[j])
        face(dict.fromkeys(side),tint)


def shell():
    # One continuous ivory front, tangent to the curved edge of the box.
    steps = 5
    def outline(w,h,r,d):
        return loop(silhouette(0,1.578,w,h,r,steps),d)

    back = outline(2.13,2.944,.142,-.56)
    face(reversed(back),"shade")
    shoulder = outline(2.13,2.944,.142,.37)
    bridge(back,shoulder,"shade")
    joint = outline(2.13,2.944,.142,.381)
    bridge(shoulder,joint,"seam")
    edge = outline(2.13,2.944,.142,.8)
    bridge(joint,edge,"porcelain")
    bevel = outline(2.108,2.922,.131,.831)
    bridge(edge,bevel,"porcelain")
    rim = outline(2.058,2.872,.106,.846)
    bridge(bevel,rim,"porcelain")

    # A shared horizontal edge joins the two halves of the fascia.
    mid = loop([(-1.029,1.173),(1.029,1.173)],.846)
    left, right = ([i]*(steps+1) for i in mid)
    top = right + rim[steps+1:3*(steps+1)] + left
    base = rim[:steps+1] + right + left + rim[-(steps+1):]
    for outer,z,w,h,r,depth in ((top,2.03,1.88,1.056,.088,.441),
                                (base,.72,1.524,.33,.066,.607)):
        lip = loop(silhouette(0,z,w,h,r,steps),.846)
        bridge(outer,lip,"porcelain")
        edge = loop(silhouette(0,z,w-.032,h-.032,r-.016,steps),.829)
        bridge(lip,edge,"trim")
        well = loop(silhouette(0,z,w-.032,h-.032,r-.016,steps),depth)
        bridge(edge,well,"spruce")
        face(well,"deep")
    box(0,-.124,.054,1.889,1.156,.108,"deep",.016)


def cabinet():
    shell()
    # Chilled shelf. One overhead light and no vertical dividers.
    plate(0,2.147,1.813,.728,.053,.446,"bay",4)
    box(0,-.663,2.498,1.648,.266,.018,"led",.007)
    box(0,-.647,1.841,1.844,.387,.039,"trim",.009)
    box(0,-.663,1.86,1.824,.351,.009,"porcelain")
    box(0,-.643,1.679,1.839,.392,.288,"spruce",.023)
    for i in range(4):
        # 45 cm button spacing and the front plane match office_vending.gd.
        x = (i-1.5)*.45
        product(i,x,-.65,1.865,.966 if i!=3 else 1.009,True)
        box(x,-.841,1.68,.285,.026,.095,"trim",.019)
        plate(x,1.688,.285,.085,.02,.858,"button")
    # A single flush payment reader. Leave the centre of the door clear.
    plate(.692,1.279,.376,.155,.042,.851,"spruce")
    plate(.663,1.28,.204,.021,.009,.856,"trim")
    label(.819,1.28,.858,.014,.014,"foam",12)
    # Keep the animated delivery light at depth .707 visible above the flap.
    box(0,-.646,.778,1.391,.095,.118,"spruce",.014)
    plate(0,.755,1.311,.008,.003,.699,"trim")
    box(0,-.719,.586,1.355,.193,.026,"trim",.012)


def linear(value):
    rgb = [v/255 for v in bytes.fromhex(value)]
    return [((v+.055)/1.055)**2.4 if v>.04045 else v/12.92 for v in rgb]+[1.0]


def build(name):
    verts.clear()
    faces.clear()
    paints.clear()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.scene.unit_settings.system = "METRIC"
    if name in NAMES:
        product(NAMES.index(name))
    else:
        cabinet()
    root = DIR.parent/name
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    assert not mesh.validate(clean_customdata=False)
    mesh.update()
    obj = bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    attr = mesh.color_attributes.new(name="Color",type="BYTE_COLOR",domain="CORNER")
    keys = sorted(set(paints))
    for key in keys:
        mat = bpy.data.materials.new(name+"_"+key)
        mat.diffuse_color = linear(PALETTE[key])
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = mat.diffuse_color
        bsdf.inputs["Roughness"].default_value = .6
        mesh.materials.append(mat)
    for poly,key in zip(mesh.polygons,paints,strict=True):
        poly.material_index = keys.index(key)
        for idx in poly.loop_indices:
            attr.data[idx].color = mesh.materials[poly.material_index].diffuse_color
    h = obj.dimensions.z
    for scr in bpy.data.screens:
        for area in scr.areas:
            if area.type=="VIEW_3D":
                space=area.spaces.active
                space.shading.type="SOLID"
                space.shading.color_type="MATERIAL"
                space.overlay.show_overlays=False
                space.region_3d.view_location=(0,0,h*.5)
                space.region_3d.view_distance=h*1.92
                space.region_3d.view_rotation=Vector((.22,1,-.19)).to_track_quat('-Z','Y')
    bpy.ops.wm.save_as_mainfile(filepath=str(root/(name+".blend")),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(root/(name+".glb")),export_format="GLB",
        use_selection=True,export_materials="NONE",export_vertex_color="ACTIVE",
        export_all_vertex_colors=True,export_texcoords=False,export_animations=False)
    bpy.ops.wm.open_mainfile(filepath=str(root/(name+".blend")))
    obj = bpy.data.objects[name]
    mesh = obj.data
    assert len(bpy.context.scene.objects)==1 and obj.matrix_world.is_identity
    assert abs(min(v.co.z for v in mesh.vertices))<1e-6
    assert len(mesh.materials)==len(keys) and {p.material_index for p in mesh.polygons}==set(range(len(keys)))
    assert all(p.normal.length>.999 and p.area>1e-8 for p in mesh.polygons)
    for p in mesh.polygons:
        col = mesh.color_attributes["Color"].data[p.loop_start].color
        assert max(abs(a-b) for a,b in zip(col,mesh.materials[p.material_index].diffuse_color))<.01
    assert all(a.spaces.active.shading.color_type=="MATERIAL" for s in bpy.data.screens
               for a in s.areas if a.type=="VIEW_3D")
    print("VENDING_OK",name,obj.dimensions,len(mesh.polygons),"faces",len(keys),"materials")


if __name__=="__main__":
    build("Office_Vending")
    for item in NAMES:
        build(item)
