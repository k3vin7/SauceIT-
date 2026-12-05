"""Rebuild the Texas fair art and the collision proxy export in Blender 5.2."""
import base64
import json
import math
from bisect import bisect_right
import random
import struct
import sys
import zlib
from collections import defaultdict
from contextlib import contextmanager, nullcontext
from pathlib import Path

import bpy
import numpy as np
from mathutils import Euler, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon

ROOT = Path(__file__).resolve().parent
RNG = random.Random(30126)
PALETTE = {
    "grass": "9f9d5d", "grass_dark": "8b864c", "grass_light": "b0aa68",
    "lawn": "839a53", "lawn_light": "8fa45a", "chalk": "eee1bb",
    "sedge_green": "748457", "sedge_lime": "879366", "sedge_dark": "5d6c45",
    "sedge_dry": "8b825c", "rock_dark": "8f8a72", "rock_warm": "ad9a76",
    "rock_pale": "beb191", "rock_moss": "7d8354",
    "woodland_grass": "687951", "woodland_shoot": "78875d", "woodland_dry": "878063",
    "wildflower_white": "f4e7bc", "wildflower_gold": "e9b33e", "wildflower_blue": "7779aa",
    "wildflower_center": "a36c40", "leaf_litter": "94744d", "leaf_litter_dark": "715b3c",
    "dust": "c69367", "dirt": "ad7d58", "asphalt": "91877d",
    "paving": "c7a486", "paving_light": "d4b39b", "paving_dark": "aa8c78",
    "cream": "ecd0a1", "cream_dark": "bda17d", "stone": "d9b993",
    "brick": "a7563a", "brick_dark": "874b3f", "roof": "535963",
    "roof_blue": "4c737d", "maroon": "954d47", "seat": "a95c50",
    "seat_light": "b86b59", "red": "b94b3b", "blue": "466f89",
    "teal": "418e9b", "water": "45aeb8", "foam": "a1dad6",
    "steel": "607079", "iron": "3f4c53", "black": "343137",
    "wood": "956947", "wood_dark": "634a3c", "box": "cb9257",
    "shipping_oak": "a7774d", "shipping_oak_dark": "886047",
    "shipping_oak_worn": "b68a5d", "shipping_tannin": "5b3f32",
    "gold": "dea944", "mustard": "ebad25", "ketchup": "a53f30",
    "leaf": "657a42", "leaf_dark": "475e3b", "leaf_light": "8b9857",
    "leaf_warm": "9b9659",
    "white": "f7e4c0", "glass": "557581", "skin": "ca855b",
    "skin_dark": "99614a", "denim": "385772", "denim_light": "52718b",
    "hair": "493132", "green": "667860", "green_dark": "4f6351",
    "guest_skin_light": "e2b995", "guest_skin_warm": "bd805a", "guest_skin_deep": "77482f",
    "guest_hair_blond": "a37d4a", "guest_hair_black": "2f2524", "guest_hair_gray": "877c73",
    "flag_red": "d54739", "flag_blue": "376992", "flag_ivory": "f4dbaf",
    "balloon_red": "e75e43", "balloon_blue": "569fbb", "balloon_gold": "e9b652",
    "festival_bulb": "ffcf7c",
    "bun_top": "d59443", "bun_cut": "e9b665", "fried_shell": "b87536",
    "bun_toast": "b9793c", "bun_torn": "f0c795", "sausage_cut": "b66c58",
    "bench_oak": "a3744e", "bench_oak_light": "b4865d", "bench_grain": "8b5b37",
    "fried_crumb": "edb75c", "sesame": "f7d894", "sausage_red": "a45238",
    "cheese": "f4c64b", "tomato": "c74b35", "patty": "694135",
    "lettuce": "72934d", "lettuce_tip": "acb957", "pickle": "657f3e",
    "pickle_flesh": "a5a85b", "pickle_cream": "b6c887", "ice_cream": "eee2bd",
    "cookie": "493635", "sugar": "f6e6cc", "popcorn": "f4dfa3",
    "tex_enamel": "c29272", "tex_enamel_shadow": "a77761", "tex_blush": "a45d52",
    "tex_ivory": "f4dfbb", "tex_ivory_shadow": "cdbc9e", "tex_hat_edge": "c0a785",
    "tex_eye_socket": "292129", "tex_lip": "713936", "tex_iris": "487e7b",
    "tex_hair": "46343a", "tex_age": "78594e", "tex_denim": "345872",
    "tex_leather": "533737", "tex_wear": "885d4a", "tex_shirt": "a63734",
    "tex_shirt_dark": "722b32", "tex_shirt_light": "c85a46", "tex_bandana": "d69a4a",
}
SHADE = ("paving", "paving", "paving", "paving_light", "paving_dark")
BATCHES = defaultdict(lambda: ([], [], []))
GRASS_WEIGHTS = defaultdict(list)
MARKERS = {}
PAINT_BOXES = []
PAINT_MESHES = []
FLOOR_SPLATS = []
SPLAT_POOL, SPLAT_FLECK, SPLAT_BEAD, SPLAT_STROKE = range(4)
VENDORS = []
FALLEN_GUESTS = []
GUEST_SITES = []
GUEST_ROLES = ("Man", "Woman", "Boy", "Girl", "Grandmother", "Grandfather", "Cook", "Vendor")
CHILD_GUEST_ROLES = ("Boy","Girl")
GUEST_POSES = ("Supine","Prone","Curled","Slumped","Twisted","Sprawled","SeatSide","SeatSlump")
# Chest width, hip width, shoulder-to-waist length, head width and head length.
# The three profiles for each role are separate shapes across all poses.
GUEST_BUILDS = {
    "Man": ((.389,.266,.487,.261,.300),(.302,.237,.535,.220,.313),(.431,.354,.505,.284,.276)),
    "Woman": ((.294,.286,.478,.225,.290),(.264,.236,.526,.204,.320),(.357,.338,.488,.262,.275)),
    "Boy": ((.248,.206,.407,.269,.276),(.266,.216,.448,.242,.292),(.303,.278,.425,.288,.268)),
    "Girl": ((.237,.214,.399,.252,.269),(.255,.233,.436,.231,.302),(.289,.256,.413,.276,.280)),
    "Grandmother": ((.284,.260,.441,.214,.315),(.358,.326,.469,.246,.274),(.300,.293,.408,.233,.293)),
    "Grandfather": ((.282,.238,.506,.223,.328),(.382,.320,.475,.272,.277),(.323,.272,.421,.244,.302)),
    "Cook": ((.412,.359,.474,.271,.281),(.322,.259,.517,.221,.313),(.374,.309,.499,.246,.299)),
    "Vendor": ((.329,.260,.485,.242,.297),(.281,.236,.517,.215,.318),(.381,.313,.460,.267,.278)),
}
GROUND_PROPS = []
# Menu name and bottled sauce index (mayo, mustard, ketchup).
FOOD_MENU = (
    ("HOT DOGS",1),("GARDEN SALAD",0),("KETTLE POPCORN",1),
    ("CINNAMON CHURROS",1),("FAIR BURGERS",2),("PIZZA SLICES",2),
    ("FRIED OREOS",0),("FRIED PICKLES",0),("PICKLE ICE CREAM",0),("COLD BEER",1),
    ("CORNY DOGS",1),("FUNNEL CAKES",0),
)
FOOD_SCALE = 1.0
FOOD_TILT = (1.0, 0.0)
FOOD_VARIANT = 0
DISTRICT = "Ground"
FRAME = (0, 0, 0, 0)
TREE_HEIGHT = 2.0
VERTICAL_SCALE = 1.0
ENTRANCE_GATE_Z = 398
ENTRANCE_MARKET_POCKETS = ((27.5,382),(27.5,367),(27.5,352),(27.5,337),
                           (38.6,324),(38.6,310),(27.5,293),(27.5,279),
                           (27.5,264),(27.5,249))
WEST_APPROACH = [(-57,126),(-131,145),(-203,146),(-262,116),(-321,113)]
ESPLANADE_GRADE = .05
STOCK_APPROACH = [(-28,67),(-70,-38),(-138,-101),(-126,-167),(-204,-241),(-232,-289)]
MIDWAY_APPROACH = [(60,125),(145,156),(208,155),(276,115),(362,147)]
CROSS_DISTRICT_PATHS = (
    ("ExhibitServiceWalk", ((-504,-52),(-488,-66),(-466,-77),(-410,-114),
                            (-353,-161),(-304,-230),(-232,-289)), 13),
    ("StockServiceWalk", ((-204,-241),(-150,-224),(-76,-219),(23,-227),
                          (121,-213),(197,-219),(238,-220),(253,-180)), 13),
    ("MidwayServiceWalk", ((253,-180),(312,-151),(362,-104),(400,-36),
                           (429,47),(422,102),(430,147)), 14),
    ("WestPicnicWalk", ((-20,236),(-83,249),(-136,236),(-184,204),(-203,146)), 11),
    ("EastPicnicWalk", ((20,236),(91,251),(148,254),(179,215),(208,155)), 11),
)
MISSION_WALKS = (
    ("WaterPumpLoop", ((-575,-108),(-599,-106),(-608,-125),(-588,-137),
                       (-558,-134),(-549,-116),(-556,-106),(-575,-108)), 6),
    ("WaterWestAccess", ((-635,-98),(-622,-102),(-599,-106)), 7),
    ("WaterEastAccess", ((-526,-93),(-550,-95),(-556,-106)), 7),
    ("StockPowerLoop", ((-139,-525),(-118,-525),(-110,-548),(-142,-551),
                        (-168,-542),(-173,-518),(-160,-514),(-139,-525)), 6),
    ("StockPenWalk", ((-173,-518),(-195,-509),(-195,-481),(-215,-469),
                      (-238,-462),(-250,-432),(-250,-386),(-232,-360)), 7),
    ("StockBarnThrough", ((-232,-360),(-213,-360),(-190,-360),(-190,-440),
                          (-190,-459),(-187,-471),(-195,-481)), 6),
    ("StockPenThrough", ((-195,-481),(-225,-486),(-263,-486),(-263,-521),
                         (-263,-541),(-212,-541),(-168,-542)), 6),
    ("StockEastWalk", ((-118,-525),(-122,-486),(-104,-464),(-100,-407),
                       (-102,-363),(-124,-365)), 7),
    ("MidwayRadioLoop", ((729,118),(741,117),(742,133),(731,137),
                         (721,135),(718,122),(729,118)), 5),
    ("MidwayRideAlley", ((718,122),(703,124),(688,143),(664,152),(638,157)), 6),
    ("MidwayVendorAlley", ((731,137),(735,153),(737,178),(731,196),
                           (714,197),(697,187)), 6),
)


def linear(value):
    return value / 12.92 if value < 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def rgba(code):
    return tuple(linear(int(code[i:i + 2], 16) / 255) for i in (0, 2, 4)) + (1,)


@contextmanager
def placement(x, z, y=0, angle=0):
    global FRAME
    before = FRAME
    FRAME = (x, z, y, math.radians(angle))
    try:
        yield
    finally:
        FRAME = before


@contextmanager
def district(name):
    global DISTRICT
    before = DISTRICT
    DISTRICT = name
    try:
        yield
    finally:
        DISTRICT = before


def world_point(x, z, y):
    tx, tz, ty, heading = FRAME
    c, s = math.cos(heading), math.sin(heading)
    tilt_cos, tilt_sin = FOOD_TILT
    z, y = z * tilt_cos + y * tilt_sin, y * tilt_cos - z * tilt_sin
    return (tx + (x*c - z*s)*FOOD_SCALE, tz + (x*s + z*c)*FOOD_SCALE,
            ty + y*FOOD_SCALE*VERTICAL_SCALE)


def local_placement(x,z,y,heading):
    return placement(*world_point(x,z,y),math.degrees(FRAME[3])+heading)


def marker(name, x, z, y=0):
    MARKERS[name] = world_point(x, z, y)


def mesh(vertices, faces, color, collision=None):
    transformed = [(x, -z, y) for x, z, y in (world_point(*v) for v in vertices)]
    by_vertices = {}
    materials = [color]*len(faces) if isinstance(color,str) or color is None else color
    for face,material in zip(faces,materials):
        by_vertices.setdefault(tuple(sorted(face)),[]).append((face,material))
    oriented_faces = []
    face_materials = []
    for panels in by_vertices.values():
        face,material=panels[0]
        if len(panels)==1:
            oriented_faces.append(face)
            face_materials.append(material)
            continue
        # The front and back of thin fabric must share a triangulation.
        # Triangulating warped quads independently makes the two sides cross.
        points=[transformed[i] for i in face]
        triangles=tessellate_polygon([[Vector(p) for p in points]]) if len(face)>3 else [(0,1,2)]
        oriented_faces.extend(tuple(face[i] for i in tri) for tri in triangles)
        face_materials.extend([material]*len(triangles))
        start=len(transformed)
        transformed.extend(points)
        oriented_faces.extend(tuple(start+i for i in reversed(tri)) for tri in triangles)
        face_materials.extend([panels[1][1]]*len(triangles))
    destinations = [(DISTRICT,face_materials)] if color is not None else []
    if collision:
        destinations.append((f"{collision}_{DISTRICT}",["cream"]*len(oriented_faces)))
    for name, materials in destinations:
        verts, polys, colors = BATCHES[name]
        start = len(verts)
        verts.extend(transformed)
        polys.extend(tuple(start+i for i in polygon) for polygon in oriented_faces)
        colors.extend(materials)


def box(x, z, y, w, d, h, color, collision=None, paint=False, paint_top=False):
    if (collision == "Solid" and color is not None) or paint:
        px,pz,py = world_point(x,z,y+h/2)
        PAINT_BOXES.append((px,py,pz,w,h,d,-FRAME[3],int(collision=="Solid")))
        collision = None
    x0, x1 = x-w/2, x+w/2
    z0, z1 = z-d/2, z+d/2
    if paint_top:
        polygon([(x0,z0),(x1,z0),(x1,z1),(x0,z1)],y+h,None,"PaintWalk")
    mesh([(x0,z0,y), (x1,z0,y), (x1,z1,y), (x0,z1,y),
          (x0,z0,y+h), (x1,z0,y+h), (x1,z1,y+h), (x0,z1,y+h)],
         [(0,1,2,3), (7,6,5,4), (4,5,1,0), (5,6,2,1), (6,7,3,2), (7,4,0,3)],
         color, collision)


def polygon(points, heights, color, collision=None):
    verts = [(x,z,heights if isinstance(heights,(float,int)) else heights[i])
             for i,(x,z) in enumerate(points)]
    # Point orders are clockwise in world XZ. Preserve upward-facing normals.
    area = sum(a[0]*b[1] - a[1]*b[0] for a,b in zip(points, points[1:]+points[:1]))
    order = list(range(len(points)))
    if area > 0:
        order.reverse()
    mesh(verts, [order], color, collision)


def route(points, width, color="paving", height=0.035):
    normals=[]
    for a,b in zip(points,points[1:]):
        dx, dz = b[0]-a[0], b[1]-a[1]
        length = math.hypot(dx,dz)
        normals.append(Vector((-dz/length,dx/length)))
    edges=[]
    closed=points[0]==points[-1]
    for i,(x,z) in enumerate(points):
        before=normals[i-1] if closed else normals[max(0,i-1)]
        after=normals[i%len(normals)] if closed else normals[min(i,len(normals)-1)]
        join=(before+after).normalized()
        if not join.length_squared:
            join=after
        sx,sz=join*(width*.5/max(.64,join.dot(after)))
        edges.append(((x+sx,z+sz),(x-sx,z-sz)))
    for (a,b),(c,d) in zip(edges,edges[1:]):
        polygon([a,c,d,b],height,color)


@contextmanager
def grounded_prop(x,z,y,reach=.18):
    vertices=BATCHES[DISTRICT][0]
    start=len(vertices)
    yield
    if len(vertices)>start:
        GROUND_PROPS.append((vertices,start,len(vertices),world_point(x,z,y),reach))


@contextmanager
def paint_mesh(solid=True):
    vertices,faces,_=BATCHES[DISTRICT]
    start=len(faces)
    yield
    if len(faces)>start:
        PAINT_MESHES.append((solid,vertices,faces,start,len(faces)))


def disk(x,z,y,rx,rz,color,n=24):
    polygon([(x+rx*math.cos(i*math.tau/n),z+rz*math.sin(i*math.tau/n))
             for i in range(n)], y, color)


def beam(start, end, radius, color, sides=6, collision=None, end_radius=None):
    p,q = Vector(start), Vector(end)
    axis = (q-p).normalized()
    u = axis.cross(Vector((0,1,0)))
    if u.length_squared < 0.001:
        u = axis.cross(Vector((1,0,0)))
    u.normalize()
    v = axis.cross(u)
    verts = []
    for center,r in ((p,radius),(q,end_radius if end_radius is not None else radius)):
        for i in range(sides):
            angle = i*math.tau/sides
            verts.append(tuple(center+r*(math.cos(angle)*u+math.sin(angle)*v)))
    faces = [tuple(range(sides)), tuple(reversed(range(sides,2*sides)))]
    faces.extend((i,i+sides,(i+1)%sides+sides,(i+1)%sides) for i in range(sides))
    if collision=="PaintSolid" or (collision=="Solid" and color is not None):
        with paint_mesh():
            mesh(verts,faces,color)
    else:
        mesh(verts, faces, color, collision)


def column(x,z,y,r,h,color,sides=10,collision=None):
    beam((x,z,y),(x,z,y+h),r,color,sides,collision)


def gem(x,z,y,w,d,h,color):
    mesh([(x-w*.5,z,y), (x,z-d*.5,y), (x+w*.5,z,y), (x,z+d*.5,y),
          (x,z,y+h*.6), (x,z,y-h*.4)],
         [(0,4,1),(1,4,2),(2,4,3),(3,4,0),(1,5,0),(2,5,1),(3,5,2),(0,5,3)],color)


def fence(points, h=2.9, color="steel", spacing=5, blocks=True):
    for a,b in zip(points,points[1:]):
        count = max(1, math.ceil(math.dist(a,b)/spacing))
        for i in range(count+1):
            x,z = (a[j]+(b[j]-a[j])*i/count for j in range(2))
            box(x,z,0,0.22,0.22,h,color)
        if blocks:
            beam((*a,h*.48),(*b,h*.48),h*.43,None,4,"Solid")
        for y in (h*.31,h*.92):
            beam((*a,y),(*b,y),0.07,color,5)


def lamp(x,z,y=0,h=7.8):
    column(x,z,y,0.42,0.8,"cream_dark",8)
    column(x,z,y+0.8,0.105,h-0.8,"iron",7)
    beam((x,z,y+h),(x+1.1,z,y+h),0.11,"iron",6)
    box(x+1.1,z,y+h-0.18,0.85,0.45,0.24,"white")


def tree_crown(x, z, y, width, depth, height, twist, sunlit):
    sides = 7
    verts = [(x-width*.10,z+depth*.07,y-height*.47)]
    for row, (level, radius) in enumerate(((-.29,.74),(-.03,1),(.29,.71))):
        for i in range(sides):
            angle = twist + math.tau*i/sides + row*.33
            irregular = 1+.16*math.sin(i*2.49+twist)+.10*math.cos(i*2.02-row)
            verts.append((x+math.cos(angle)*width*radius*irregular+level*width*.37,
                          z+math.sin(angle)*depth*radius*irregular-level*depth*.23,
                          y+(level+.12*math.cos(angle*2+row))*height))
    top=len(verts)
    verts.append((x+width*.25,z-depth*.13,y+height*.52))
    faces = defaultdict(list)
    for i in range(sides):
        j=(i+1)%sides
        a,b=i+1,j+1
        faces["leaf_dark" if i%3 else "leaf"].append((0,a,b))
        for row in range(2):
            lo=a+row*sides
            nxt=b+row*sides
            mottled=(i+row*3+int(twist*7))%9
            color=sunlit if mottled in (0,4,6) else "leaf"
            shade="leaf_dark" if mottled in (1,7) and row==0 else color
            faces[color].append((lo,lo+sides,nxt+sides))
            faces[shade].append((lo,nxt+sides,nxt))
        faces[sunlit if i%4 else "leaf"].append((a+2*sides,top,b+2*sides))
    for color, polygons in faces.items():
        used=sorted({i for face in polygons for i in face})
        remap={index: i for i,index in enumerate(used)}
        mesh([verts[i] for i in used],
             [tuple(remap[i] for i in face) for face in polygons],color)


def tree(x,z,scale=1,trunk_collision=False):
    global VERTICAL_SCALE
    previous=VERTICAL_SCALE
    VERTICAL_SCALE=TREE_HEIGHT
    try:
        tree_geometry(x,z,scale,trunk_collision)
    finally:
        VERTICAL_SCALE=previous


def tree_geometry(x,z,scale,trunk_collision):
    h = RNG.uniform(6,10)*scale
    spin = math.tau*((x*.3173+z*.1217) % 1)
    shape = int(((x*.0367-z*.179) % 1)*3)
    crown_spread = (.97,.76,1.17)[shape]+.13*math.sin(x*.139+z*.207)
    crown_tall = (.47,.59,.41)[shape]
    lean = h*(.10,.07,.17)[shape]
    lean_x, lean_z = lean*math.cos(spin), lean*math.sin(spin)
    fork = (x+lean_x*.5,z+lean_z*.48,h*(.43,.55,.39)[shape])
    trunk_top = (x+lean_x,z+lean_z,h*(.82,.91,.75)[shape])
    with paint_mesh():
        beam((x,z,-.06),fork,max(.14,h*.066),"wood_dark",7,end_radius=h*.038)
        beam(fork,trunk_top,h*.043,"wood_dark",7,end_radius=h*.017)
    bright = "leaf_warm" if math.cos(spin)>.68 else "leaf_light"
    lobes = (
        ((.06,.95,.96),(.28,.75,.88),(.20,.87,.96),(.32,.78,.78),(.20,1.01,.65)),
        ((.02,1.02,.92),(.16,.83,.90),(.25,.90,.76),(.19,.79,.79)),
        ((.11,.91,.88),(.32,.76,.96),(.24,.83,.91),(.39,.72,.78),(.23,.98,.69)),
    )[shape]
    for i,(reach,level,size) in enumerate(lobes):
        angle = spin+i*2.40
        xx = x+lean_x+math.cos(angle)*h*reach*crown_spread
        zz = z+lean_z+math.sin(angle)*h*reach*crown_spread
        if i:
            root = fork if i%2 else (trunk_top[0],trunk_top[1],h*.62)
            shoulder = ((root[0]+xx)*.5,(root[1]+zz)*.5,h*(level-.22))
            beam(root,shoulder,h*.029,"wood_dark",5,end_radius=h*.018)
            beam(shoulder,(xx,zz,h*(level-.02)),h*.018,"wood_dark",5,end_radius=h*.008)
        tree_crown(xx,zz,h*level,h*.28*size*crown_spread,h*.25*size,
                   h*crown_tall*size,angle,bright if i%3!=1 else "leaf")
    if trunk_collision:
        for i in range(3):
            angle = spin+i*math.tau/3
            beam((x,z,.51*h/10),(x+math.cos(angle)*h*.115,z+math.sin(angle)*h*.115,.07),
                 h*.031,"wood_dark",5,end_radius=h*.010)


def shrub(x,z,y,width,height,heading):
    for i,(side,depth,span,lift) in enumerate(((-.36,-.06,.47,.47),(.26,.10,.49,.51),
                                              (.02,-.23,.58,.64),(-.08,.31,.39,.41))):
        center_x=x+width*(side*math.cos(heading)-depth*math.sin(heading))
        center_z=z+width*(side*math.sin(heading)+depth*math.cos(heading))
        tree_crown(center_x,center_z,y+height*lift,width*span,width*span*.79,
                   height*(.87 if i==2 else .79),heading+i*1.7,
                   "leaf_light" if i%2==0 else "leaf_warm")


def landscape_rock(x,z,y,span,height,spin,solid=False):
    # Crushing and erosion leave asymmetric rings and different face colors.
    count=7
    vertices=[]
    for level,spread,shift in ((-.07,.76,0),(.30,1.0,.17),(.87,.63,.28)):
        for i in range(count):
            angle=spin+i*math.tau/count
            radius=span*spread*(.88+.21*math.sin(i*2.7+spin))
            vertices.append((x+math.cos(angle)*radius+span*shift,
                             z+math.sin(angle)*radius*.74,
                             y+height*(level+.11*math.sin(angle*3))))
    vertices.append((x+span*.22,z-span*.16,y+height*.98))
    with paint_mesh() if solid else nullcontext():
        for i in range(count):
            j=(i+1)%count
            base=(i+count,j+count,j,i)
            crown=(count*3,j+2*count,i+2*count)
            mesh([vertices[k] for k in base],[(0,1,2,3)],
                 "rock_dark" if i%2==0 else "rock_warm")
            mesa=(i+count,j+count,j+2*count,i+2*count)
            mesh([vertices[k] for k in mesa],[(2,1,0),(3,2,0)],
                 "rock_warm" if i%3 else "rock_moss")
            mesh([vertices[k] for k in crown],[(0,1,2)],"rock_pale")


def wind_mesh(vertices,faces,color,weights):
    mesh(vertices,faces,color)
    GRASS_WEIGHTS[DISTRICT].extend(weights)


def grass_tuft(x,z,y,scatter,scale,compact=False):
    palette=("woodland_grass","woodland_shoot","sedge_dark","woodland_dry") if compact else (
        "sedge_green","sedge_lime","sedge_dark","sedge_dry")
    hue=palette[scatter.randrange(4)]
    blades=scatter.randint(3,4) if compact else scatter.randint(3,6)
    for leaf in range(blades):
        direction=scatter.uniform(0,math.tau)
        dx,dz=math.cos(direction),math.sin(direction)
        height=scatter.uniform(.35,1.06)*scale
        width=scatter.uniform(.074,.143)*scale
        lean=scatter.uniform(.10,.43)*height
        px=x+scatter.uniform(-.22,.22)*scale
        pz=z+scatter.uniform(-.22,.22)*scale
        middle_x,middle_z=px+dx*lean*.27,pz+dz*lean*.27
        if compact:
            wind_mesh([(px-dz*width,pz+dx*width,y-.017),(px+dz*width,pz-dx*width,y-.017),
                       (middle_x+dz*width*.66,middle_z-dx*width*.66,y+height*.56),
                       (px+dx*lean,pz+dz*lean,y+height)],[(0,1,2),(0,2,3)],hue,
                      (0.0,0.0,.56,1.0))
            continue
        wind_mesh([(px-dz*width,pz+dx*width,y-.017),
                   (px+dz*width,pz-dx*width,y-.017),
                   (middle_x+dz*width*.59,middle_z-dx*width*.59,y+height*.51),
                   (middle_x-dz*width*.59,middle_z+dx*width*.59,y+height*.51),
                   (px+dx*lean,pz+dz*lean,y+height)],[(0,1,2,3),(3,2,4)],hue,
                  (0.0,0.0,.51,.51,1.0))


def grass_patch(x,z,y,rx,rz,count,seed,scale=1.0):
    scatter=random.Random(seed)
    with district("GrassBlades_"+DISTRICT):
        for tuft in range(count):
            angle=scatter.random()*math.tau
            radial=math.sqrt(scatter.random())
            center_x=x+math.cos(angle)*radial*rx
            center_z=z+math.sin(angle)*radial*rz
            grass_tuft(center_x,center_z,y,scatter,scale)


def wildflower(x,z,scatter,hue):
    height=scatter.uniform(.25,.56)
    direction=scatter.uniform(0,math.tau)
    dx,dz=math.cos(direction),math.sin(direction)
    crown=(x+dx*.11,z+dz*.11,height)
    for sx,sz in ((.018,0),(0,.018)):
        wind_mesh([(x-sx,z-sz,-.014),(x+sx,z+sz,-.014),crown],[(0,1,2)],
                  "woodland_grass",(0.,0.,1.))
    for side in (-1,1):
        wind_mesh([(x,z,height*.31),(x+side*dx*.13+dz*.027,z+side*dz*.13-dx*.027,height*.52),
                   (x+side*dx*.20,z+side*dz*.20,height*.64),(x+dx*.046,z+dz*.046,height*.48)],
                  [(0,1,2),(0,2,3)],"woodland_shoot",(.31,.52,.64,.48))
    xx,zz,top=crown
    petals=6 if hue=="wildflower_blue" else 5
    radius=scatter.uniform(.073,.135)
    for petal in range(petals):
        angle=direction+petal*math.tau/petals
        a,b=math.cos(angle),math.sin(angle)
        lift=.057 if hue=="wildflower_blue" else .023
        wind_mesh([(xx,zz,top),(xx+radius*(a-b*.43),zz+radius*(b+a*.43),top+lift*.64),
                   (xx+radius*a*1.19,zz+radius*b*1.19,top+lift),
                   (xx+radius*(a+b*.43),zz+radius*(b-a*.43),top+lift*.64)],
                  [(0,1,2,3)],hue,(1.,1.,1.,1.))
    disk_points=[(xx+math.cos(i*math.tau/6)*radius*.39,
                  zz+math.sin(i*math.tau/6)*radius*.39,top+.017) for i in range(6)]
    wind_mesh(disk_points,[(5,4,3,2,1,0)],"wildflower_center",(1.,)*6)


def floor_splat(x,z,y,sauce,brush=SPLAT_POOL,dx=0.0,dz=0.0):
    px,pz,py=world_point(x,z,y)
    tx,tz,_=world_point(x+dx,z+dz,y)
    FLOOR_SPLATS.append((px,py,pz,sauce,brush,tx-px,tz-pz))


def debris(x,z,y=0,amount=8):
    for index in range(amount):
        cx,cz=x+RNG.uniform(-7,7),z+RNG.uniform(-5,5)
        color=RNG.choice(("box","wood","cream_dark","red","white"))
        width,depth,height=RNG.uniform(.25,1.05),RNG.uniform(.25,.8),RNG.uniform(.13,.7)
        with grounded_prop(cx,cz,y), paint_mesh(False) if width>.48 else nullcontext():
            with local_placement(cx,cz,y,index*53+cx*7.1):
                if index%3==0:
                    # Crushed takeout carton, with a folded corner and a loose lid.
                    prism([(-.5*width,-.5*depth),(.5*width,-.5*depth),
                           (.5*width,.28*depth),(.28*width,.5*depth),(-.5*width,.5*depth)],
                          0,height*.52,color)
                    box(0,-depth*.02,height*.52,width*1.07,depth*1.05,.044,"cream")
                    box(-width*.12,depth*.503,height*.26,width*.48,.011,.042,"maroon")
                elif index%3==1:
                    # Torn paper tray, low enough to read as litter at eye level.
                    prism([(-.5*width,-.5*depth),(.5*width,-.43*depth),
                           (.39*width,.49*depth),(-.36*width,.54*depth)],0,.028,"box")
                    polygon([(-.5*width,-.5*depth),(-.36*width,.54*depth),
                             (-.26*width,.3*depth),(-.30*width,-.37*depth)],
                            [.13,.085,.029,.029],"cream")
                else:
                    # Broken shipping slats with metal staples.
                    box(0,0,0,width,depth*.32,.065,"wood")
                    prism([(-.42*width,-.15*depth),(.47*width,-.16*depth),
                           (.26*width,.30*depth),(-.31*width,.30*depth)],
                          .034,.077,"wood_dark")
                    for side in (-1,1):
                        box(side*width*.31,0,.063,.026,depth*.19,.013,"iron")
    for sauce,dx in ((1,-1.5),(2,1.4)):
        phase=[RNG.uniform(.45,1.7) for _ in range(9)]
        centre_x,centre_z=x+dx,z+2
        floor_splat(centre_x,centre_z,y+.055,sauce)
        tangent=(phase[0]-.82,phase[1]-.76)
        for i in range(1,4):
            floor_splat(centre_x+tangent[0]*i*.41,centre_z+tangent[1]*i*.41,
                        y+.055,sauce,SPLAT_STROKE,*tangent)
        for i in range(5,9):
            a=i*math.tau/9
            floor_splat(centre_x+math.cos(a)*phase[i]*.56,
                        centre_z+math.sin(a)*phase[i]*.52,y+.055,sauce,
                        SPLAT_BEAD if i%2 else SPLAT_FLECK)


def panel_slab(top,thickness,color):
    n=len(top)
    underside=[(x,z,y-thickness) for x,z,y in top]
    faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
    faces.extend((i,i+n,(i+1)%n+n,(i+1)%n) for i in range(n))
    mesh(underside+top,faces,color)


def awning(x,z,y,w,d,color,damaged=False):
    # Alternating fabric sewn over the frame. Missing panels expose the beams.
    with paint_mesh():
        for i in range(7):
            left=x-w/2+w*i/7
            right=left+w/7-.007
            if damaged and i in (2,5):
                continue
            tip=z+d/2
            if damaged and i in (1,3):
                tip-=d*.29
            fabric=color if i%2==0 else "white"
            top=[(left,z-d/2,y+.65),(right,z-d/2,y+.65),(right,tip,y),(left,tip,y)]
            panel_slab(top,.055,fabric)
            box((left+right)/2,tip,y-.26,(right-left)*.97,.09,.28,fabric)



def food_rings(x, z, y, profile, material, sides=14, cap=True, bottom=True):
    """One tapered shape with optional opening, in local stand coordinates."""
    verts = [(x+rx*math.cos(i*math.tau/sides),z+rz*math.sin(i*math.tau/sides),y+h)
             for h,rx,rz in profile for i in range(sides)]
    faces = [tuple(range(sides))] if bottom else []
    for row in range(len(profile)-1):
        for i in range(sides):
            a=row*sides+i
            b=row*sides+(i+1)%sides
            faces.append((a,a+sides,b+sides,b))
    if cap:
        faces.append(tuple(reversed(range(len(verts)-sides,len(verts)))))
    mesh(verts,faces,material)


def food_oval(x, z, y, w, d, height, material, sides=12):
    shape = ((0,.39),(.12,.72),(.27,.95),(.54,1),(.81,.85),(.96,.48),(1,.16))
    food_rings(x,z,y,[(height*h,w*r/2,d*r/2) for h,r in shape],material,sides)


def food_hot_dog():
    for side in (-1,1):
        food_oval(0,side*.145,0,1.10,.35,.27,"bun_top")
        food_oval(0,side*.086,.08,.98,.15,.17,"bun_cut")
    beam((-.43,0,.224),(.43,0,.224),.107,"sausage_red",12)
    for side in (-1,1):
        food_oval(side*.43,0,.116,.23,.212,.214,"sausage_red")
    for i in range(8):
        x=-.40+i*.10
        beam((x,(-1)**i*.034,.324),(x+.101,-(-1)**i*.034,.324),.023,
             ("mustard","ketchup","pickle")[FOOD_VARIANT],5)
        if FOOD_VARIANT==2 and i%2==0:
            gem(x,.084,.298,.102,.082,.075,"pickle_flesh")


def broken_food_piece(profile,skin,cut,phase):
    # Uneven lengthwise sections expose the torn crumb or sausage filling.
    sides=8
    vertices=[]
    for row,(x,z,y,width,height) in enumerate(profile):
        for i in range(sides):
            angle=i*math.tau/sides
            rough=math.sin(i*2.91+phase+row*.71)
            rim=.024*rough if row in (0,len(profile)-1) else 0.0
            vertices.append((x+rim,z+math.cos(angle)*width*(1+rough*.12),
                             max(0,y+math.sin(angle)*height*(1+rough*.15))))
    shell=[]
    for row in range(len(profile)-1):
        for i in range(sides):
            a=row*sides+i
            b=row*sides+(i+1)%sides
            shell.extend(((a,a+sides,b+sides),(a,b+sides,b)))
    mesh(vertices,shell,skin)
    for row,reverse in ((0,False),(len(profile)-1,True)):
        edge=vertices[row*sides:(row+1)*sides]
        x,z,y,_,_=profile[row]
        # Pull the center inward to make a ragged edge around the exposed end.
        center=(x+(-.013 if reverse else .015),z+.012,y+.006)
        faces=[(i,(i+1)%sides,sides) for i in range(sides)]
        if reverse:
            faces=[face[::-1] for face in faces]
        mesh(edge+[center],faces,cut)


def food_hot_dog_crushed():
    broken_food_piece(((-.57,-.155,.059,.083,.048),(-.40,-.185,.066,.164,.075),
                       (-.15,-.17,.074,.181,.079),(.10,-.21,.074,.145,.066)),
                      "bun_top","bun_torn",.9)
    broken_food_piece(((-.47,.18,.052,.132,.062),(-.22,.215,.082,.162,.082),
                       (.05,.25,.059,.151,.051),(.31,.28,.06,.123,.052)),
                      "bun_toast","bun_torn",3.7)
    broken_food_piece(((.29,-.39,.043,.093,.038),(.43,-.41,.053,.123,.043),
                       (.57,-.47,.048,.072,.04)),"bun_top","bun_cut",2.35)
    broken_food_piece(((-.53,-.01,.094,.084,.061),(-.39,.015,.088,.102,.075),
                       (-.19,.055,.066,.115,.061),(.075,.09,.059,.087,.051)),
                      "sausage_red","sausage_cut",1.77)
    broken_food_piece(((.21,.025,.061,.093,.058),(.36,-.024,.072,.095,.059),
                       (.59,-.12,.065,.083,.055),(.645,-.148,.059,.055,.043)),
                      "sausage_red","sausage_cut",4.4)
    for a,b,radius in (((-.43,.022,.159),(-.29,.039,.151),.016),
                       ((-.24,.066,.134),(-.12,.096,.126),.019),
                       ((.37,-.017,.129),(.46,-.083,.122),.014)):
        beam(a,b,radius,("mustard","ketchup","pickle")[FOOD_VARIANT],5)
    for i,(x,z) in enumerate(((-.63,.20),(-.28,.386),(.14,.17),(.169,-.284),(.24,-.40),
                              (.47,.294),(.54,-.025),(.71,-.19),(-.05,-.38))):
        size=.041+(i%4)*.022
        gem(x,z,0,size,size*.76,size*.42,"bun_torn" if i%3 else "bun_toast")


def food_salad():
    food_rings(0,0,0,[(0,.36,.35),(.06,.39,.38),(.24,.53,.49),(.28,.55,.51),
                       (.28,.50,.46),(.13,.36,.33)],"cream",16)
    for i in range(12):
        a=i*2.39996
        r=.14+.265*(i%5)/4
        x,z=math.cos(a)*r,math.sin(a)*r*.86
        dy=.23+.026*(i%3)
        points=[(x-.14,z-.04,dy),(x-.075,z-.13,dy+.068),(x+.09,z-.082,dy+.086),
                (x+.16,z+.01,dy+.025),(x+.026,z+.113,dy+.064),
                (x-.08,z+.084,dy+.08),(x,z,dy+.116)]
        faces=[(j,6,(j+1)%6) for j in range(6)]
        mesh(points,faces+[face[::-1] for face in faces],"lettuce_tip" if i%3 else "lettuce")
    for x,z,y in ((-.23,-.08,.29),(.24,.11,.30),(.05,-.32,.28),(-.09,.293,.30)):
        if FOOD_VARIANT==1:
            box(x,z,y,.125,.103,.09,"bun_toast")
        else:
            food_oval(x,z,y,.166,.168,.119,"tomato",9)
    for x,z in ((-.31,.11),(.18,-.19),(-.06,.1),(.32,-.04)):
        column(x,z,.30,.058,.045,"white" if FOOD_VARIANT==1 else "pickle_flesh",8)


def popcorn_carton(crushed=False):
    # The floor, striped walls, lip and liner form one shell. Only the mouth
    # admits a view into the carton. Every striped edge is shared with its neighbor.
    perimeter=[]
    for side in range(4):
        for stripe in range(5):
            t=-1+stripe*.4
            perimeter.append(((t,1),(1,-t),(-t,-1),(-1,t))[side])
    n=len(perimeter)
    vertices=[]
    for half,height,at_mouth in ((.25,0,False),(.35,.62,True),
                                 (.332,.62,True),(.239,.033,False)):
        for u,v in perimeter:
            x,z=u*half,v*half
            h=height
            if crushed and at_mouth:
                h+=.044*math.sin(u*.35*11+v*.35*8)
                x+=.049+.026*math.sin(v*.35*9)
                z*=.74
            vertices.append((x,z,h))
    vertices.extend(((0,0,0),(0,0,.033)))
    faces=[]
    colors=[]
    for i in range(n):
        j=(i+1)%n
        faces.extend(((i,j,j+n),(i,j+n,i+n),
                      (i+n,j+n,j+2*n),(i+n,j+2*n,i+2*n),
                      (i+2*n,j+2*n,j+3*n),(i+2*n,j+3*n,i+3*n),
                      (j,i,4*n),(i+3*n,j+3*n,4*n+1)))
        stripe="maroon" if i%5%2==0 else "cream"
        colors.extend((stripe,stripe,"cream","cream","cream_dark","cream_dark","maroon","cream_dark"))
    mesh(vertices,faces,colors)


def food_popcorn(fill=1):
    popcorn_carton()
    fill_base=.29+.21*fill
    box(0,0,fill_base,.55+.05*fill,.55+.05*fill,.097,"bun_cut")
    count=12+round(10*fill)
    for i in range(count):
        a=i*2.39996
        dr=.065+(.21+.04*fill)*math.sqrt(i/(count-1))
        x,z=dr*math.cos(a),dr*math.sin(a)
        height=fill_base+.05+.17*fill*(1-dr/.36)+.018*(i%3)
        flavors=(("popcorn","fried_crumb"),("bun_toast","fried_shell"),("cheese","popcorn"))
        gem(x,z,height,.144,.129,.123,flavors[FOOD_VARIANT][int(i%3==0)])
        if i%2==0:
            gem(x+.046,z-.016,height+.037,.091,.088,.079,("sugar","bun_top","cheese")[FOOD_VARIANT])


def popped_kernel(x,z,y,scale,turn,color):
    outline=((-1,-.27),(-.67,-.80),(-.13,-.56),(.48,-.79),
             (.94,-.24),(.61,.18),(.65,.66),(.08,.81),(-.22,.50),(-.70,.60))
    c,s=math.cos(math.radians(turn)),math.sin(math.radians(turn))
    vertices=[]
    for radius,height in ((.28,.008),(.55,.22),(.38,.48)):
        for index,(a,b) in enumerate(outline):
            top_fold=.14 if radius==.38 and index in (2,5,8) else 0
            vertices.append((x+(a*c-b*s)*radius*scale,z+(a*s+b*c)*radius*scale,
                             y+(height-top_fold)*scale))
    vertices.append((x,z,y+scale*.40))
    faces=[tuple(range(10))]
    for row in (0,10):
        for i in range(10):
            j=(i+1)%10
            faces.append((row+i,row+i+10,row+j+10,row+j))
    faces.extend((20+i,30,20+(i+1)%10) for i in range(10))
    mesh(vertices,faces,[color]*(len(faces)-10)+
         ["fried_crumb" if i in (4,5) else color for i in range(10)])


def food_popcorn_tipped():
    popcorn_carton(crushed=True)
    for index,(x,z,y) in enumerate(((-.14,-.15,.049),(.02,-.11,.051),(.16,-.13,.052),
                                    (-.08,-.19,.134),(.11,-.18,.147),(.17,-.16,.222))):
        popped_kernel(x,z,y,.105+index%3*.012,index*37,"popcorn")


def food_churros():
    box(0,0,.021,1.26,.74,.057,"cream")
    for i in range(3):
        z=(i-1)*.197
        x=-.47+.013*i
        height=.139
        beam((x,z,height),(x+.94,z+.06*(i-1),height),.071,
             ("fried_crumb","bun_toast","fried_shell")[FOOD_VARIANT],8)
        for ridge in range(7):
            a=ridge*math.tau/7
            dy=.071*math.sin(a)
            dz=.071*math.cos(a)
            beam((x,z+dz,height+dy),
                 (x+.94,z+dz+.06*(i-1),height+dy),.016,"fried_crumb",4)
        for salt in range(7):
            gem(x+.09+salt*.112,z+.018*(salt%3-1),.219,.028,.024,.025,
                ("sugar","bun_cut","cookie")[FOOD_VARIANT])
        if FOOD_VARIANT==2:
            beam((x+.73,z,.171),(x+.94,z+.06*(i-1),.171),.077,"cookie",8)


def food_burger():
    food_rings(0,0,0,[(0,.38,.34),(.04,.449,.409),(.125,.465,.422)],"bun_top",16)
    column(0,0,.126,.435,.036,"bun_cut",16)
    for n in range(10):
        a=math.tau*n/10
        x,z=math.cos(a)*.395,math.sin(a)*.37
        pts=[(x-.116,z-.082,.167),(x+.03,z-.079,.19),
             (x+.114,z+.056,.18),(x,z+.112,.248)]
        mesh(pts,[(0,1,2,3),(3,2,1,0)],"lettuce_tip" if n%3 else "lettuce")
    food_rings(0,0,.18,[(0,.39,.36),(.025,.437,.399),(.129,.433,.395),(.157,.398,.36)],
               "patty",14)
    polygon([(-.37,-.38),(.41,-.31),(.36,.36),(-.37,.37)],
            [.338,.338,.277,.337],"cheese")
    for x,z in ((-.19,-.105),(.19,.073),(-.08,.20)):
        column(x,z,.331,.183,.06,("tomato","pickle_flesh","patty")[FOOD_VARIANT],10)
    food_rings(0,0,.374,[(0,.443,.408),(.09,.452,.413),(.19,.385,.352),
                         (.262,.268,.231),(.287,.110,.091)],"bun_top",16)
    for i in range(14):
        a=i*2.39996
        r=.055+.239*math.sqrt(i/14)
        x,z=math.cos(a)*r,math.sin(a)*r
        h=.661-.088*(r/.33)**2
        beam((x-.025,z,h),(x+.022,z+.013,h-.006),.014,"sesame",5)


def food_pizza():
    shape=[(-.61,.20),(.47,-.47),(.609,-.29),(.69,-.077),
           (.72,.148),(.684,.372),(.575,.536),(.512,.566)]
    prism(shape,0,.089,"bun_cut")
    sauce=[(x*.89,z*.86+.009) for x,z in shape]
    polygon(sauce,.093,"tomato")
    cheese=[(x*.96,z*.935+.007) for x,z in sauce]
    polygon(cheese,.109,"cheese")
    for a,b in zip(shape[1:-1],shape[2:]):
        beam((*a,.124),(*b,.124),.072,"bun_top",8)
    for index,(x,z) in enumerate(((-.24,.16),(.006,.074),(.29,-.13),(.309,.267),(.493,.087))):
        if FOOD_VARIANT==0:
            column(x,z,.108,.077+index%2*.011,.028,"sausage_red",10)
        elif FOOD_VARIANT==1:
            food_rings(x,z,.107,[(0,.077,.064),(.029,.082,.067),(.028,.038,.031),
                                (.002,.036,.029)],"pickle",8)
        else:
            food_oval(x,z,.108,.15,.12,.063,"patty",8)
    for x,z in ((.182,.24),(.381,-.239),(.44,.242),(-.063,.13)):
        box(x,z,.108,.072,.038,.028,("pickle","tomato","bun_cut")[FOOD_VARIANT])


def food_fried_oreos():
    for i,(x,z,h) in enumerate(((-.29,.15,0),(.29,-.13,0),(.12,.49,0))):
        food_oval(x,z,h,.47,.432,.174,"fried_crumb" if i%2 else "fried_shell",13)
        for k in range(9):
            a=k*2.39996
            r=.028+.145*math.sqrt(k/8)
            gem(x+math.cos(a)*r,z+math.sin(a)*r,h+.165-.03*r,.041,.045,.04,
                ("sugar","bun_cut","cookie")[FOOD_VARIANT])
    # Cut sides reveal the cookie and cream inside the fried batter.
    filling=("sugar","bun_cut","sausage_cut")[FOOD_VARIANT]
    for yy,h,color in ((0,.08,"fried_crumb"),(.08,.037,"cookie"),
                       (.117,.033,filling),(.150,.036,"cookie"),(.186,.038,"fried_crumb")):
        box(.59,.155,yy,.23,.27,h,color)


def pickle_chip(x, z, y, size):
    food_rings(x,z,y,[(0,.196*size,.150*size),(.035,.225*size,.171*size),
                     (.104,.218*size,.168*size)],"fried_crumb",13)
    food_rings(x,z,y+.10,[(0,.177*size,.129*size),(.014,.172*size,.126*size)],
               "pickle",12)
    food_rings(x,z,y+.114,[(0,.151*size,.111*size),(.016,.146*size,.107*size)],
               "pickle_flesh",11)
    for k in range(4):
        a=k*2.32
        beam((x+math.cos(a)*.025*size,z+math.sin(a)*.021*size,y+.132),
             (x+math.cos(a)*.095*size,z+math.sin(a)*.074*size,y+.132),.012,"sesame",5)


def food_fried_pickles():
    for x,z,y,size in ((-.36,.12,0,1),(.21,-.18,0,1.18),(.36,.22,0,1.04),
                       (-.064,.43,0,.86),(-.18,-.22,0,.92)):
        pickle_chip(x,z,y,size)
        if FOOD_VARIANT>0:
            for offset in (-.045,.038):
                gem(x+offset,z+.01,.124,.052,.065,.035,
                    "sausage_cut" if FOOD_VARIANT==1 else "sugar")


def food_pickle_ice_cream():
    food_rings(0,0,0,[(0,.076,.076),(.10,.112,.111),(.45,.249,.247),(.49,.262,.26)],
               "bun_top",14)
    for j in range(12):
        a=j*math.tau/12
        cos,sin=math.cos(a),math.sin(a)
        beam((cos*.106,sin*.106,.127),(cos*.252,sin*.252,.446),.014,"fried_shell",5)
    for h,r in ((.192,.154),(.308,.199),(.420,.241)):
        for j in range(12):
            a,b=j*math.tau/12,(j+1)*math.tau/12
            beam((math.cos(a)*r,math.sin(a)*r,h),
                 (math.cos(b)*r,math.sin(b)*r,h),.012,"fried_shell",5)
    food_oval(0,0,.44,.63,.59,.41,("ice_cream","pickle_cream","sugar")[FOOD_VARIANT],14)
    food_oval(.09,-.025,.72,.49,.46,.34,("pickle_cream","ice_cream","bun_cut")[FOOD_VARIANT],13)
    beam((-.04,-.10,.84),(-.24,-.18,1.18),.064,"pickle",8)
    beam((-.023,-.063,.868),(-.211,-.156,1.2),.038,"pickle_flesh",7)


def food_beer():
    food_rings(0,0,0,[(0,.26,.25),(.05,.284,.27),(.64,.335,.319),
                       (.69,.351,.333)],("gold","fried_shell","wood_dark")[FOOD_VARIANT],14)
    food_oval(0,0,.65,.716,.68,.17,"sugar")
    for i in range(6):
        a=i*.39-.98
        b=a+.39
        beam((.35+math.cos(a)*.20,0,.325+math.sin(a)*.48),
             (.35+math.cos(b)*.20,0,.325+math.sin(b)*.48),.046,"cream",8)


def food_corny_dog():
    beam((-.71,.01,.085),(-.12,.01,.085),.035,"white",6)
    food_oval(.14,0,0,1.02,.37,.30,"fried_shell",12)
    for index in range(7):
        x=-.23+index*.107
        beam((x,.061*(-1)**index,.298-abs(x-.14)*.11),
             (x+.103,.061*(-1)**(index+1),.298-abs(x+.103-.14)*.11),.018,
             ("mustard","ketchup","sugar")[FOOD_VARIANT],5)
    for x,z in ((-.16,-.07),(-.04,.09),(.22,-.08),(.39,.055)):
        gem(x,z,.292-abs(x-.14)*.12,.095,.074,.034,"fried_crumb")


def food_funnel_cake():
    food_rings(0,0,0,[(0,.50,.42),(.026,.53,.45),(.07,.56,.48)],"white",14)
    for i in range(30):
        a=i*math.tau/30
        b=(i+1)*math.tau/30
        rai=.34+.088*math.sin(a*5)
        rbi=.34+.088*math.sin(b*5)
        beam((math.cos(a)*rai,math.sin(a)*rai,.147),
             (math.cos(b)*rbi,math.sin(b)*rbi,.147),.061,"fried_crumb",5)
        if i%2==0:
            gem(math.cos(a)*rai,math.sin(a)*rai,.181,.058,.036,.024,
                ("sugar","tomato","cookie")[FOOD_VARIANT])
        if i%4==1:
            beam((math.cos(a)*rai,math.sin(a)*rai,.128),
                 (-math.cos(a+.38)*rai,-math.sin(a+.38)*rai,.137),.045,"fried_shell",5)


FOOD_MODELS = (food_hot_dog,food_salad,food_popcorn,food_churros,food_burger,
               food_pizza,food_fried_oreos,food_fried_pickles,food_pickle_ice_cream,food_beer,
               food_corny_dog,food_funnel_cake)


def place_food(menu,x,z,y,scale=1.0,turn=0.0,fallen=False,fill=1):
    global FOOD_SCALE, FOOD_TILT, FOOD_VARIANT
    wx,wz,wy=world_point(x,z,y)
    vertices=BATCHES[DISTRICT][0]
    first=len(vertices)
    original_pose=FOOD_SCALE,FOOD_TILT,FOOD_VARIANT
    angle=math.degrees(FRAME[3])+turn
    FOOD_VARIANT=(round(wx*4171)^round(wz*1877)^round(angle*29))%3
    recipe=FOOD_MODELS[menu]
    if fallen and menu==0:
        recipe=food_hot_dog_crushed
    if not fallen and menu==2:
        recipe=lambda: food_popcorn(fill)
    if fallen and menu in (1,2,8,9):
        tilt=math.radians({1:74,2:90,8:81,9:88}[menu])
        FOOD_TILT=(math.cos(tilt),math.sin(tilt))
        if menu==2:
            recipe=food_popcorn_tipped
    with placement(wx,wz,wy,angle):
        FOOD_SCALE=scale
        try:
            recipe()
        finally:
            FOOD_SCALE,FOOD_TILT,FOOD_VARIANT=original_pose
    # The lowest point touches the shelf or ground even for tilted cones,
    # mugs and items whose outer recipe contains shallow protrusions.
    lowest=min(point[2] for point in vertices[first:])
    lift=wy-lowest
    if abs(lift)>.0001:
        vertices[first:]=[(xx,zz,high+lift) for xx,zz,high in vertices[first:]]
    if fallen:
        GROUND_PROPS.append((vertices,first,len(vertices),(wx,wz,wy),.14))


def present_food(menu,x,z,y,scale,turn,fill=1):
    with local_placement(x,z,y,turn):
        if menu==8:
            # The cone passes through the ring and sits on the base of the stand.
            # The ring opening is sized to the cone where its sides meet it.
            box(0,0,0,.64*scale,.59*scale,.068*scale,"wood_dark")
            for side in (-1,1):
                box(side*.207*scale,0,.068*scale,.087*scale,.244*scale,.257*scale,"steel")
            rim=[(.31,.246,.244),(.365,.253,.249),(.365,.192,.190),(.31,.179,.177)]
            food_rings(0,0,0,[(h*scale,r*scale,d*scale) for h,r,d in rim]+
                [(.31*scale,.246*scale,.244*scale)],"steel",14,cap=False,bottom=False)
            place_food(menu,0,0,.068*scale,scale)
        else:
            width=(1.66 if menu==2 else 1.45)*scale
            box(0,0,0,width,.98*scale,.052*scale,"cream_dark")
            for side in (-1,1):
                box(0,side*.47*scale,.042*scale,width,.038*scale,.055*scale,"cream")
                box(side*(width*.5-.019*scale),0,.042*scale,.038*scale,
                    .98*scale,.055*scale,"cream")
            place_food(menu,0,0,.052*scale,scale,fill=fill)


def counter_food(menu,left,right,depth,top,length,scale,bottle_x,seed):
    scatter=random.Random(seed)
    count=scatter.choice((1,2,2,3,3,4))
    occupied=[(bottle_x,.16)]
    front=depth+length*.5
    back=depth-length*.5
    focus=scatter.uniform(left+(right-left)*.22,right-(right-left)*.22)
    tray_width=.64 if menu==8 else (1.66 if menu==2 else 1.45)
    tray_depth=.59 if menu==8 else .98
    for _ in range(count):
        size=scale*scatter.uniform(.79,1.02)
        turn=scatter.uniform(-23,23)
        angle=math.radians(turn)
        c,s=abs(math.cos(angle)),abs(math.sin(angle))
        size=min(size,(length-.04)/(tray_width*s+tray_depth*c))
        half_width=(tray_width*c+tray_depth*s)*size*.5
        half_depth=(tray_width*s+tray_depth*c)*size*.5
        for attempt in range(24):
            x=(focus+scatter.uniform(-1.85,1.85)*scale if attempt<9 else
               scatter.uniform(left+half_width,right-half_width))
            if not left+half_width<=x<=right-half_width:
                continue
            if any(abs(x-other)<half_width+radius+.04 for other,radius in occupied):
                continue
            z=scatter.uniform(back+half_depth,front-half_depth)
            fill=scatter.choice((.38,.63,.83,1.0,1.10)) if menu==2 else 1
            present_food(menu,x,z,top,size,turn,fill)
            occupied.append((x,half_width))
            break


def spilled_popcorn(x,z,scale,turn,spread,seed,carton_required=False):
    scatter=random.Random(seed)
    has_carton=scatter.random()<.86 or carton_required
    if has_carton:
        place_food(2,x,z,-.020,scale,turn,fallen=True)
    with local_placement(x,z,-.019,turn), grounded_prop(0,.24,0):
        mouth=.65*scale if has_carton else 0
        drift=scatter.uniform(-.75,.75)
        clumps=[(scatter.uniform(-.11,.11),mouth+.14,scatter.randint(8,28),.20,.15)]
        for _ in range(scatter.choice((0,1,1,2,2,3))):
            distance=scatter.uniform(.43,1.86)*spread
            clumps.append((distance*drift+scatter.uniform(-.39,.39),mouth+distance,
                           scatter.randint(4,19),scatter.uniform(.13,.40),scatter.uniform(.13,.33)))
        for cx,cz,count,width,length in clumps:
            for _ in range(count):
                angle=scatter.uniform(0,math.tau)
                radius=scatter.random()**1.15
                px=cx+math.cos(angle)*width*radius
                pz=max(mouth,cz+math.sin(angle)*length*radius)
                popped_kernel(px,pz,.001,scatter.uniform(.051,.117),scatter.uniform(0,360),
                              scatter.choice(("popcorn","popcorn","popcorn","sugar")))
        for _ in range(scatter.randint(3,17)):
            distance=scatter.triangular(.14,2.8,.67)*spread
            px=distance*drift+scatter.uniform(-1.13,1.13)*spread
            pz=mouth+distance
            popped_kernel(px,pz,.001,scatter.uniform(.041,.103),scatter.uniform(0,360),"popcorn")


def food_spill(menu,x,z,y,spread,seed,carton_required=False):
    scatter=random.Random(seed)
    with placement(*world_point(x,z,y),math.degrees(FRAME[3])):
        direction=scatter.uniform(-1.16,1.16)
        materials=(
            ("sausage_red","bun_cut","mustard"),("lettuce","lettuce_tip","tomato"),
            ("popcorn","popcorn","fried_crumb"),("fried_crumb","fried_shell","sugar"),
            ("lettuce","cheese","patty"),("cheese","tomato","fried_shell"),
            ("cookie","fried_crumb","sugar"),("pickle_flesh","fried_crumb","pickle"),
            ("pickle_cream","ice_cream","fried_shell"),("gold","sugar","white"),
            ("fried_shell","fried_crumb","mustard"),("sugar","fried_shell","fried_crumb"),
        )[menu]
        center=(scatter.uniform(-.96,.96)*spread,scatter.uniform(-.30,1.02)*spread)
        if menu==2:
            spilled_popcorn(*center,scatter.uniform(.55,.97),scatter.uniform(-105,105),
                            spread*scatter.uniform(.55,1.38),seed*5+61,carton_required)
        else:
            portions=[]
            for _ in range(scatter.choice((1,1,2,2,3,4))):
                for _ in range(12):
                    px=center[0]+scatter.uniform(-1.4,1.4)*spread
                    pz=center[1]+scatter.triangular(-.25,1.80,.19)*spread
                    if all(math.hypot(px-x,pz-z)>.55 for x,z in portions):
                        place_food(menu,px,pz,-.024,scatter.uniform(.48,.99),
                                   scatter.uniform(0,360),fallen=True)
                        portions.append((px,pz))
                        break
            clumps=[center]
            for _ in range(scatter.choice((0,1,1,2))):
                clumps.append((center[0]+scatter.uniform(-1.6,1.6)*spread,
                               center[1]+scatter.uniform(.39,1.65)*spread))
            for cx,cz in clumps:
                radius=scatter.uniform(.18,.62)*spread
                for _ in range(scatter.randint(3,12)):
                    px=cx+scatter.triangular(-radius,radius,0)
                    pz=cz+scatter.uniform(-radius,radius)
                    size=scatter.uniform(.056,.27)
                    hue=scatter.choice(materials)
                    with placement(*world_point(px,pz,0),scatter.uniform(0,360)), grounded_prop(0,0,0):
                        if menu in (0,3,10,11) and hue!=materials[2]:
                            beam((-size*.72,0,size*.16),(size*.76,size*.16,size*.23),
                                 size*.23,hue,5)
                        elif menu in (1,4,5) and hue!=materials[2]:
                            polygon([(-size,-size*.46),(.4*size,-size*.67),(size,size*.38),
                                     (-size*.7,size*.61)],[.015,.027,.043,.021],hue)
                        else:
                            gem(0,0,0,size*1.31,size,size*scatter.uniform(.27,.64),hue)
        for _ in range(scatter.choice((0,1,1,2,3,4))):
            px=center[0]+scatter.uniform(-1.7,1.7)*spread
            pz=center[1]+scatter.uniform(-.62,2.2)*spread
            with placement(*world_point(px,pz,.003),scatter.uniform(0,360)), grounded_prop(0,0,0):
                paper=scatter.choice(("white","box","cream"))
                polygon([(-.34,-.18),(-.03,-.27),(.31,-.17),(.30,.13),(-.27,.24)],
                        [.028,.014,.065,.034,.018],paper)
                polygon([(-.34,-.18),(-.03,-.27),(-.08,-.20),(-.26,-.12)],
                        [.03,.016,.07,.081],"maroon")
        sauce=(1,2,0)[(seed+menu)%3]
        for index in range(1+scatter.randrange(3)):
            px=scatter.uniform(-.7,.7)*spread+direction*index*.54
            pz=index*.64+scatter.uniform(-.08,.38)
            floor_splat(px,pz,-.02,sauce)
            tangent=(direction*.64,1.0)
            for step in range(1,4):
                floor_splat(px+tangent[0]*step*.136,pz+step*.136,-.02,sauce,SPLAT_STROKE,*tangent)
            floor_splat(px-.21,pz+.32,-.02,sauce,SPLAT_FLECK)
            floor_splat(px+.25,pz+.17,-.02,sauce,SPLAT_BEAD)


def vendor_sign(menu,x,z,y,width,sign_z,sign_y,sign_width,color,sign_scale):
    px,pz,py=world_point(x,z,y)
    sx,sz,sy=world_point(x,sign_z+.105,sign_y)
    VENDORS.append((px,py,pz,-FRAME[3],width,FOOD_MENU[menu][1],menu,sx,sy,sz,sign_scale))
    box(x,sign_z,sign_y-.35,sign_width,.160,.70,color,paint=True)
    box(x,sign_z+.08,sign_y+.27,sign_width,.07,.082,"cream_dark")
    box(x,sign_z+.08,sign_y-.35,sign_width,.07,.082,"cream_dark")


def kiosk(x,z,angle=0,color="red",style=0,damaged=False,y=0,menu=None):
    menu = len(VENDORS)%9 if menu is None else menu
    with local_placement(x,z,y,angle):
        width = (6.3,8.5,5.8)[style]
        box(0,0,0,width,4.8,1.1,"wood", "Solid")
        box(0,-2,.95,width,.35,2.8,"wood_dark","Solid")
        box(0,2.42,1.02,width*1.06,.84,.22,"cream","Solid")
        box(0,2.47,.19,width*.81,.12,.59,color,paint=True)
        box(0,2.54,.19,width*.84,.11,.11,"wood_dark")
        box(0,2.54,.78,width*.84,.11,.085,"cream_dark")
        plank_count = max(5,round(width/.48))
        for i in range(1,plank_count):
            xx=width*(i/plank_count-.5)*.82
            box(xx,2.539,.30,.038,.045,.43,"wood_dark")
        for side in (-1,1):
            for zz in (-2.1,2.1):
                box(side*(width/2-.2),zz,0,.25,.25,4.12,"iron","Solid")
            beam((side*(width/2-.16),2.13,3.42),
                 (side*(width/2-.16),2.87,4.08),.055,"iron",5)
            beam((side*(width/2-.16),-2.87,4.72),
                 (side*(width/2-.16),2.87,4.08),.072,"iron",6)
        with paint_mesh():
            beam((-width/2,-2.88,4.72),(width/2,-2.88,4.72),.096,"iron")
            beam((-width/2,-.86,4.41),(width/2,-.86,4.41),.090,"iron")
            beam((-width/2,2.88,4.08),(width/2,2.88,4.08),.067,"iron",6)
        awning(0,0,4.06,width+.45,5.8,color,damaged)
        counter_food(menu,-width*.45,width*.45,2.42,1.24,.84,.70,-.69,len(VENDORS)*47+61)
        column(-.69,2.32,1.24,.086,.41,("cream","mustard","red")[FOOD_MENU[menu][1]],8)
        box(0,-.27,4.36,2.62,1.25,.29,"wood_dark")
        present_food(menu,0,-.29,4.65,2.08,0)
        for ix in (-width*.44,width*.44):
            beam((ix,2.13,3.89),(ix,2.91,3.93),.041,"iron",5)
        vendor_sign(menu,0,2.90,1.20,min(2.10,width*.37),2.91,3.72,width*.94,
                    color,min(.51,width/(.71*len(FOOD_MENU[menu][0]))))
        spill_x=(.58 if style%2 else -.52) if menu==2 else width*.19
        food_spill(menu,spill_x,4.10 if menu==2 else 3.43,.077,.72,len(VENDORS)*73+37,
                   carton_required=menu==2)
        if damaged:
            debris(3.8,4.2,0,5)
    return menu


def truck(x,z,angle=0,color="teal",sign="crate",y=0,menu=None):
    menu = len(VENDORS)%9 if menu is None else menu
    with placement(x,z,y,angle):
        box(0,0,.67,11.4,4.7,1.45,"cream", "Solid")
        # Build the serving bay as an actual recess. The roof and jamb carry
        # the awning frame, and the counter does not hide behind a flat wall.
        box(-1.25,-2.20,1.88,8.5,.20,3.24,color,"Solid")
        for xx in (-5.40,2.90):
            box(xx,0,1.88,.22,4.6,3.24,color,"Solid")
        box(-1.25,0,4.90,8.5,4.60,.27,color,"Solid")
        box(-1.25,0,5.12,8.61,4.70,.105,"cream_dark","Solid")
        box(-1.25,2.20,1.88,8.5,.21,.40,color,"Solid")
        box(-1.25,2.20,4.04,8.5,.21,.91,color,"Solid")
        for xx in (-5.04,2.49):
            box(xx,2.20,2.25,.93,.21,1.79,color,"Solid")
        box(-1.3,1.18,2.27,6.3,.17,1.79,"wood_dark","Solid")
        for xx in (-4.43,1.86):
            box(xx,2.31,2.24,.14,.18,1.82,"steel","Solid")
        box(3.78,0,1.78,3.95,4.28,2.91,color,"Solid")
        box(5.68,0,2.58,.11,3.89,1.45,"glass",paint=True)
        for side in (-1,1):
            box(4.32,side*2.16,2.81,2.34,.088,1.23,"glass",paint=True)
            box(3.53,side*2.22,2.58,.52,.065,.095,"steel")
            box(5.83,side*1.62,1.63,.16,.73,.37,"white")
        box(5.82,0,1.24,.18,2.2,.24,"black")
        box(5.79,0,.91,.27,4.15,.43,"steel")
        for xx in (-3.55,3.65):
            for side in (-1,1):
                with paint_mesh():
                    beam((xx,side*1.72,1.02),(xx,side*2.52,1.02),1.02,"black",12)
                    beam((xx,side*2.52,1.02),(xx,side*2.58,1.02),.45,"steel",10)
        box(-1.3,2.61,2.12,6.40,.91,.16,"white","Solid")
        y_bracket,z_back,z_front=4.97,2.21,4.21
        for xx in (-4.61,2.01):
            beam((xx,z_back,y_bracket),(xx,z_front,4.35),.075,"steel",6)
            beam((xx,2.27,3.70),(xx,z_front,4.35),.061,"steel",6)
        beam((-4.66,z_back,y_bracket),(2.06,z_back,y_bracket),.078,"steel",6)
        beam((-4.66,z_front,4.35),(2.06,z_front,4.35),.065,"steel",6)
        awning(-1.3,3.21,4.34,6.65,2.0,color,False)
        counter_food(menu,-4.19,1.56,2.61,2.28,.91,.76,1.37,len(VENDORS)*47+2047)
        column(1.37,2.56,2.28,.11,.48,("cream","mustard","red")[FOOD_MENU[menu][1]],9)
        for i in range(5):
            box(-3.76+i*1.14,1.54,3.56,.72,.34,.12,"wood")
            column(-3.76+i*1.14,1.54,3.68,.106,.38,"mustard" if i%2 else "red",7)
        if sign=="bbq":
            column(-4.43,-1.42,5.225,.16,.91,"iron",8)
            column(-4.43,-1.42,6.12,.26,.12,"steel",8)
        elif sign=="lemon":
            box(-4.31,-1.39,5.225,1.15,1.22,.39,"roof_blue")
        box(-1.27,-.53,5.225,3.38,1.54,.151,"cream_dark")
        present_food(menu,-1.27,-.53,5.376,2.48,0)
        vendor_sign(menu,-1.30,3.10,2.28,2.43,4.23,4.50,6.62,color,.49)
        food_spill(menu,1.21,3.95,.083,.80,len(VENDORS)*73+37)
        debris(-2.3,4.9,0,6)
    return menu


def cart(x,z,angle=0,color="red",y=0,menu=None):
    menu = len(VENDORS)%9 if menu is None else menu
    with local_placement(x,z,y,angle):
        box(0,0,.35,2.9,1.55,1.18,color,"Solid")
        box(0,0,1.55,3.13,1.75,.16,"cream","Solid")
        for side in (-1,1):
            beam((.74,side*.65,.53),(.74,side*.92,.53),.52,"black",12,"PaintSolid")
            box(-1.05,side*.51,.015,.14,.13,.35,"iron")
            for zz in (-.69,.69):
                box(side*1.31,zz,1.48,.075,.075,1.65,"iron","Solid")
        awning(0,0,3.12,3.34,1.92,color,True)
        counter_food(menu,-1.16,1.17,.12,1.71,1.12,.50,2,len(VENDORS)*47+4093)
        vendor_sign(menu,0,.89,1.65,1.16,.845,1.12,2.65,color,.27)
        food_spill(menu,.57,1.9,.076,.66,len(VENDORS)*73+37)
    return menu


def gable(x,z,y,w,d,h,rise,color,top,damaged=False):
    for half in (-1,1):
        left,right=(x-w/2,x) if half<0 else (x,x+w/2)
        yl,yr=(y,y+rise) if half<0 else (y+rise,y)
        for row in range(8):
            if damaged and half>0 and row in (2,3,5):
                continue
            near=z-d/2+d*row/8
            far=z-d/2+d*(row+1)/8
            with paint_mesh():
                panel_slab([(left,near,yl),(right,near,yr),(right,far,yr),(left,far,yl)],
                           .14,top if row%4 else "iron")
            beam((left,near,yl-.09),(right,near,yr-.09),.12,"wood_dark",5)
    for zz in (z-d/2+.08,z+d/2-.08):
        mesh([(x-w/2,zz,y-.05),(x+w/2,zz,y-.05),(x,zz,y+rise)],
             [(0,1,2),(2,1,0)],color)


def barn(x,z,w=48,d=79,damaged=False):
    with placement(x,z):
        h=11
        for side in (-1,1):
            box(side*w/2,0,0,.6,d,h,"brick","Solid")
            for zz in range(int(-d/2+8),int(d/2-5),13):
                box(side*(w/2+.31),zz,5.4,.12,3.7,2.9,"black")
            for zz in (-d/2,d/2):
                box(side*(w+11)/4,zz,0,(w-11)/2,.64,h,"brick","Solid")
        box(0,d/2,7.9,11,.69,3.1,"brick","Solid")
        box(0,-d/2,7.9,11,.69,3.1,"brick","Solid")
        box(0,0,-.02,w,d,.075,"dirt")
        gable(0,0,h,w+2,d+1.6,h,6,"brick","roof",damaged)
        for side in (-1,1):
            for zz in (-d/2,d/2):
                box(side*5.7,zz,.0,.78,.82,8.25,"white")
            for i in range(4):
                box(side*(w/2-4),-d/2+9+i*15,.1,2.8,2.3,1.55,"gold","Solid")
        if damaged:
            debris(w*.32,d/2+2,0,13)


def deco_hall(x,z,w,d,y=0,hub=False):
    with placement(x,z,y):
        h=13.5 if not hub else 17.5
        passage = 13 if hub else 9
        facade = d/2
        for side in (-1,1):
            span=(w-passage)/2
            for zz in (-facade,facade):
                box(side*(passage+span)/2,zz,0,span,.82,h,"cream","Solid")
            box(side*w/2,0,0,.86,d,h,"cream_dark","Solid")
            for j in range(4):
                xx=side*(passage/2+2+j*(span-4)/3)
                box(xx,facade+.55,0,1.42,1.43,h+.85,"stone","Solid")
                if j < 3:
                    box(xx+side*(span-4)/6,facade+.43,2.8,2.35,.105,6.9,"glass")
                    box(xx+side*(span-4)/6,facade+.49,5.98,2.3,.115,.2,"iron")
            box(side*w*.31,facade+.04,h,.31+span,1.74,.85,"cream_dark")
        box(0,0,h,w+1,d+1,1.25,"roof","Solid")
        box(0,facade,10.9,passage,1.05,h-10.9,"stone","Solid")
        box(0,-facade,10.9,passage,1.05,h-10.9,"stone","Solid")
        for i in range(-3,4):
            box(i*2.1,facade+.15,h-2,1.58,2.2,4.1+(3-abs(i))*1.09,"cream")
        box(0,facade+1.76,9.8,passage+1,4.1,.55,"cream_dark","Solid")
        for xx in (-w*.32,w*.31):
            box(xx,-4,h+1.25,4.7,3.6,1.07,"steel")
        if hub:
            # Draped canvas on the entrance, high enough to walk under it.
            mesh([(-6,facade+3.7,9.8),(0,facade+4.08,9.2),(6,facade+3.7,9.8),
                  (-6,facade+3.75,7.8),(0,facade+4.42,6.88),(6,facade+3.75,7.8)],
                 [(0,3,4,1),(1,4,5,2),(1,4,3,0),(2,5,4,1)],"blue")
            for xx,zz in ((-13,6),(13,5),(-9,-6),(9,-7)):
                for i in range(3):
                    box(xx,zz+i*1.63,.05,1.45,1.3,1.2,"box","Solid")
            marker("HubSign",0,facade+1.8,13.0)
            marker("HubSupply",8.6,8,2.15)


def pool(x,z,y,w,d):
    # The water clears the terrain mesh, and still sits below the coping.
    box(x,z,y-.04,w,d,.12,"teal","Solid")
    box(x,z,y+.082,w-.4,d-.4,.035,"water")
    for ss in (-1,1):
        box(x+ss*w/2,z,y-.15,.61,d+1,.72,"cream","Solid")
        box(x,z+ss*d/2,y-.15,w,.61,.72,"cream","Solid")
    for i in range(max(2,int(d/20))):
        zz=z-d*.37+i*d*.74/max(1,int(d/20)-1)
        disk(x,zz,y+.119,1.68,1.44,"foam",14)
        beam((x,zz,y+.11),(x+.13,zz,y+1.29),.21,"foam",7,end_radius=.08)


def pump(x,z,y=0):
    with placement(x,z,y):
        box(0,0,0,6.4,3.5,3.25,"green","Solid")
        box(0,1.8,1.13,3.5,.08,1.4,"green_dark")
        for i in range(7):
            box(-1.52+i*.29,1.87,1.21,.11,.075,1.07,"iron")
        box(1.35,1.92,1.81,.77,.16,.52,"iron")
        box(1.36,2.01,1.89,.54,.04,.27,"foam")


def food_box(x,z,y=0,color="box"):
    # Stock cartons also serve as spray targets. Keep the complete mesh and the
    # authored paint boxes together when seating loose cartons on the floor.
    start=len(PAINT_BOXES)
    with grounded_prop(x,z,y) if abs(y)<.12 else nullcontext():
        box(x,z,y,.89,.65,.43,color,paint=True)
        box(x,z,y+.43,.92,.67,.055,"white",paint=True)
        box(x,z+.331,y+.12,.65,.02,.086,"maroon")
        box(x,z-.331,y+.27,.38,.017,.049,"cream_dark")
    if abs(y)<.12:
        GROUND_PROPS[-1]+= (start,len(PAINT_BOXES))


def dropped_meal(menu,x,z,y,heading,seed,spread=.68):
    with placement(*world_point(x,z,y),math.degrees(FRAME[3])+heading):
        food_spill(menu,0,0,.026,spread,seed)


def fallen_guest(x,z,y,heading,menu,seed,seat=False,role=None):
    GUEST_SITES.append((DISTRICT,*world_point(x,z,y),math.degrees(FRAME[3])+heading,
                        menu,seed,seat,role))


def dress_fallen_guest(x,z,y,heading,menu,seed,seat,role):
    scatter=random.Random(seed)
    variation=random.Random(seed*29+713)
    # Prefer poses and face/body profiles that haven't just appeared nearby.
    nearby=sorted(((x-px)**2+(z-pz)**2,pose,look,other) for
                  px,pz,py,_,pose,look,_,other in FALLEN_GUESTS
                  if abs(py-y)<5 and (x-px)**2+(z-pz)**2<26**2)
    poses=list(range(6,8) if seat else range(6))
    looks=list(range(3))
    variation.shuffle(poses)
    variation.shuffle(looks)
    pose=min(poses,key=lambda key: sum((1-distance/676)/(i+1)
                                     for i,(distance,p,_,_) in enumerate(nearby) if p==key))
    used_looks={l for _,_,_,_,_,l,_,r in FALLEN_GUESTS if r==role}
    look=min(looks,key=lambda key: (key in used_looks,sum((1-distance/676)/(i+1)
                    for i,(distance,_,l,r) in enumerate(nearby) if l==key and r==role)))
    scale=variation.uniform(.87,.99) if seat else variation.uniform(.94,1.17)
    if role in CHILD_GUEST_ROLES:
        scale*=.66+(.075 if look==1 else 0)
    FALLEN_GUESTS.append((x,z,y,heading,pose,look,scale,role))
    # Place the food within reach but away from limbs. The seat row only has
    # room for compact items alongside the guest, so align them with the bench.
    with placement(x,z,y,heading):
        if role in ("Cook","Vendor"):
            food_box(1.57,.78,.008,"box" if role=="Cook" else "cream")
        if seat:
            place_food(menu,.14,1.55,.004,.55,8,fallen=True)
            place_food(9,-.25,2.47,.004,.46,-76,fallen=True)
            return
        side=scatter.choice((-1,1))
        dropped_meal(menu,side*scatter.uniform(1.38,1.75),scatter.uniform(-1.05,-.48),0,
                     -side*scatter.uniform(50,100),seed,scatter.uniform(.54,.85))
        if seed%3!=0:
            place_food(scatter.choice((5,6,7,9,10,11)),-side*1.62,.43,.003,
                       scatter.uniform(.39,.62),scatter.uniform(0,360),fallen=True)


def ground_fallen_guests():
    vertices,faces=[],[]
    natural_surfaces=("EntranceGrove","ParkHorizon","EntranceWoodlandFloor")
    for name,(points,polys,_) in BATCHES.items():
        if name.startswith(("Walk_","PaintWalk_","Solid_","GrassBlades_")) or name in natural_surfaces:
            continue
        remap={}
        for poly in polys:
            low=min(points[i][2] for i in poly)
            high=max(points[i][2] for i in poly)
            if low>6.1 or high<-.01:
                continue
            for i in poly:
                if i not in remap:
                    remap[i]=len(vertices)
                    vertices.append(points[i])
            faces.append(tuple(remap[i] for i in poly))
    surface=BVHTree.FromPolygons(vertices,faces)
    del vertices,faces

    def support(x,z,y,heading):
        c,s=math.cos(math.radians(heading)),math.sin(math.radians(heading))
        def point_at(dx,dz,height):
            return Vector((x+dx*c-dz*s,-(z+dx*s+dz*c),height))

        heights=[]
        for dx,dz in ((0,0),(0,-1.15),(0,1.15),(.70,0),(-.70,0),
                      (1.55,-.62),(-1.55,-.62),(2.50,-.62),(-2.50,-.62),
                      (1.62,.43),(-1.62,.43)):
            cast=point_at(dx,dz,y+1.34)
            point,normal,_,_=surface.ray_cast(cast,(0,0,-1),1.52)
            if point is None or abs(normal.z)<.78 or abs(point.z-y)>.15:
                return None
            heights.append(point.z)
        if max(heights)-min(heights)>=.09:
            return None
        ground=heights[0]
        # Level ground alone is insufficient beside a thin post. Trace the
        # head, arms and legs above the paving before accepting a placement.
        for depth,half_width,level in ((-1.09,.33,.23),(-.86,.36,.26),(-.64,.46,.22),
                                      (-.46,.69,.16),(-.22,.82,.15),(.02,.84,.14),
                                      (.27,.65,.13),(.57,.45,.15),(.86,.44,.11),
                                      (1.16,.42,.09),(1.35,.35,.09)):
            a=point_at(-half_width,depth,ground+level)
            b=point_at(half_width,depth,ground+level)
            if surface.ray_cast(a,(b-a).normalized(),(b-a).length)[0] is not None:
                return None
        return ground

    for name,x,z,y,heading,menu,seed,seat,role in GUEST_SITES:
        if role is None:
            roster=("Man","Woman","Child","Grandmother","Grandfather")
            if any(word in name for word in ("Food","Concession","Market","Truck")):
                roster+=("Cook","Vendor")
            role=random.Random(seed*17+90).choice(roster)
        if role=="Child":
            role=random.Random(seed*11+71).choice(CHILD_GUEST_ROLES)
        with district(name):
            if seat:
                dress_fallen_guest(x,z,y+.004,heading,menu,seed,True,role)
                continue
            heading_rad=math.radians(heading)
            offsets=((0,0),)+tuple((distance*math.cos(heading_rad+n*math.tau/8),
                                   distance*math.sin(heading_rad+n*math.tau/8))
                                   for distance in (1.30,2.55,4.25,5.60) for n in range(8))
            for dx,dz in offsets:
                px,pz=x+dx,z+dz
                if any(abs(py-y)<.30 and (ox-px)**2+(oz-pz)**2<3.45**2
                       for ox,oz,py,*_ in FALLEN_GUESTS):
                    continue
                height=support(px,pz,y,heading)
                if height is not None:
                    dress_fallen_guest(px,pz,height+.002,heading,menu,seed,False,role)
                    break
            else:
                # Tight booths can still show abandoned food in the aisle.
                dropped_meal(menu,x,z,y,heading,seed,.56)


def settle_loose_props():
    # Match the same visible ground and raised decks that receive sauce. The
    # short ray keeps ground props separate from any overhead surfaces.
    vertices,faces=[],[]
    for name,(points,polys,_) in BATCHES.items():
        if name!="PaintGroundSurface" and not name.startswith("PaintWalk_"):
            continue
        offset=len(vertices)
        vertices.extend(points)
        faces.extend(tuple(i+offset for i in face) for face in polys)
    surface=BVHTree.FromPolygons(vertices,faces)
    for verts,start,end,(x,z,y),reach,*paint in GROUND_PROPS:
        hit,_,_,_=surface.ray_cast(Vector((x,-z,y+reach)),Vector((0,0,-1)),reach+.32)
        if hit is None:
            continue
        bottom=min(p[2] for p in verts[start:end])
        delta=hit.z+.0015-bottom
        for i in range(start,end):
            vx,vz,vy=verts[i]
            verts[i]=(vx,vz,vy+delta)
        if paint:
            for i in range(*paint):
                px,py,*rest=PAINT_BOXES[i]
                PAINT_BOXES[i]=(px,py+delta,*rest)


def entrance_bunting(z, half_width, left_height, right_height, phase):
    def line_at(t):
        return (half_width*(2*t-1), z+1.5*t,
                (1-t)*left_height+t*right_height-2.45*4*t*(1-t))

    with district("EntranceFlagSupports"):
        for side,height in ((-1,left_height),(1,right_height)):
            pole_z = z if side<0 else z+1.5
            column(side*half_width,pole_z,0,.36,.88,"stone",8,"Solid")
            beam((side*half_width,pole_z,.86),(side*half_width,pole_z,height+.36),
                 .126,"iron",7)
        for i in range(20):
            beam(line_at(i/20),line_at((i+1)/20),.038,"wood_dark",5)

    with district("EntrancePennants"):
        colors = ("flag_red","flag_ivory","flag_blue","mustard","flag_ivory")
        count = max(9,round(half_width*.88))
        for i in range(count):
            if (i+phase)%13==0:
                continue
            start=line_at((i+.29)/count)
            end=line_at((i+.85)/count)
            tip=((start[0]+end[0])*.5+.18,start[1]+.42,
                 (start[2]+end[2])*.5-(1.25 if i%3 else 1.67))
            mesh([start,end,tip],[(0,1,2),(2,1,0)],colors[(phase+i)%len(colors)])


def balloon_cluster(x,z,height,spread):
    with district("EntranceBalloons"):
        for i,(dx,dz,dy) in enumerate(((-1.9,0,0),(.6,.75,1.0),(1.9,-.3,-.2),
                                      (-.3,-1.7,1.95),(-2.0,1.55,1.8))):
            xx,zz,yy=x+dx*spread,z+dz*spread,height+dy*spread
            knot=(xx,zz,yy-1.18)
            beam((x,z,.6),((x+xx)*.5,(z+zz)*.5+.54,yy*.55),.025,"wood_dark",4)
            beam(((x+xx)*.5,(z+zz)*.5+.54,yy*.55),knot,.025,"wood_dark",4)
            color=("balloon_red","balloon_blue","balloon_gold","flag_ivory","balloon_red")[i]
            rings=[(-1.18,.09),(-.72,.63),(0,.87),(.70,.71),(1.05,.34),(1.15,.02)]
            for (y0,r0),(y1,r1) in zip(rings,rings[1:]):
                beam((xx,zz,yy+y0),(xx,zz,yy+y1),r0,color,9,end_radius=r1)


def entrance_market():
    # Keep the entrance dressing's random choices independent of later districts.
    saved_seed = RNG.getstate()
    RNG.seed(30141)
    for index,z in enumerate((389,371,354,335,309,290,275,258,242,229)):
        width = 19 if z in (335,309) else (13,14,12.4)[index%3]
        entrance_bunting(z,width,8.6+index%3,10.4-index%2,index)
    for x,z,height,spread in ((-13,384,12.0,.9),(15,352,15.2,1.08),
                               (-23,315,14.0,1.12),(15,273,13.4,1.0),(17,233,16.2,1.15)):
        balloon_cluster(x,z,height,spread)
    with district("EntranceGrove"):
        for side in (-1,1):
            for row,offset in enumerate((48,65,82)):
                for i,z in enumerate(range(236+row*5,424,14)):
                    x=side*(offset+RNG.uniform(-3.4,3.4))
                    # Ticket buildings and the gap toward Midway stay clear.
                    if row==0 and (385<z<411 or i%4==1):
                        continue
                    tree(x,z+RNG.uniform(-4,4),RNG.uniform(1.48,2.05),True)
    RNG.setstate(saved_seed)



def roadside_stop(x, z, heading, vehicle, color, style, menu=None):
    if vehicle == "truck":
        menu = truck(x,z,heading,color,("bbq","lemon","crate")[style],menu=menu)
        stock_edge, stock_depth = 5.1, 2.5
    elif vehicle == "cart":
        menu = cart(x,z,heading,color,menu=menu)
        stock_edge, stock_depth = 2.0, 1.65
    else:
        menu = kiosk(x,z,heading,color,style,style!=2,menu=menu)
        stock_edge, stock_depth = 3.2, 2.5
    # Food stock by the service window, with loose cartons at the lane edge.
    with placement(x,z,0,heading):
        dock = -stock_edge if style%2 else stock_edge
        box(dock,stock_depth,.06,2.34,1.46,.15,"wood_dark")
        for index in range(3):
            xx = dock+(index-1)*.74
            food_box(xx,stock_depth,.21,("cream","box","red")[index])
            if index!=1:
                food_box(xx+.12,stock_depth+.08,.695,("red","cream","box")[index])
        if style==2:
            food_box(-1.69,3.8,.065,"cream")


def food_row_backing(side, outer_x, z_start, z_end):
    """A screened service edge behind the booths, with an open end at each court."""
    for z in range(z_start,z_end,5):
        if (z-z_start)//5%7==5:
            continue
        x=side*outer_x
        box(x,z,0,.29,4.91,3.08,"wood", "Solid")
        box(x-side*.23,z,1.96,.11,4.40,.34,"tex_wear")
        for offset in (-2.45,2.45):
            box(x,z+offset,0,.52,.32,3.84,"wood_dark")
        for slat in range(7):
            box(x-side*.19,z-2.18+slat*.72,.02,.075,.056,2.94,"wood_dark")


def food_street_arch(z, width, variant):
    # Tall arch markers and a usable 12 m minimum opening underneath.
    with district("FoodStreetArch"):
        for side in (-1,1):
            x=side*width*.5
            box(x,z,0,2.15,2.31,1.03,"stone","Solid")
            box(x,z,.9,1.39,1.45,6.53,"brick" if variant else "cream","Solid")
            box(x,z,6.5,1.80,1.79,.33,"cream_dark")
        box(0,z,6.38,width,.94,1.38,"wood_dark")
        box(0,z+.5,6.56,width-.68,.12,.93,"maroon" if variant else "blue")
        for side in (-1,1):
            box(side*(width*.5-1),z,7.7,1.82,1.29,.27,"stone")
            gem(side*(width*.5-1),z,8.36,.7,.7,.8,"festival_bulb")
        marker("TruckCourtSign" if variant else "FoodRowSign",0,z+.585,7.04)


def food_string_lights(z):
    with district("FoodStreetLights"):
        def cable(i):
            t=i/16
            return (-11.6+t*23.2,z+.62*t,7.9-3.10*t*(1-t))
        for side in (-1,1):
            beam((side*11.6,z+(0.62 if side>0 else 0),0),
                 (side*11.6,z+(0.62 if side>0 else 0),7.96),.085,"iron",5)
        for i in range(16):
            a,b=cable(i),cable(i+1)
            beam(a,b,.035,"wood_dark",5)
            xx,zz,h=b
            if i%5!=1:
                column(xx,zz,h-.24,.071,.26,"wood_dark",5)
                gem(xx,zz,h-.29,.28,.28,.40,"festival_bulb")


def truck_court():
    with district("EntranceTruckCourt"):
        box(0,316,-.024,63,34,.078,"paving_light")
        for x,z,heading,color,style,menu in (
            (-27,325,-93,"maroon",0,4),(-27,311,-85,"teal",1,8),
            (27,324,80,"gold",0,5),(27,310,93,"blue",2,1),
        ):
            roadside_stop(x,z,heading,"truck",color,style,menu)
        for x,z,angle,color in ((-10,324,-73,"red"),(10,312,74,"teal")):
            roadside_stop(x,z,angle,"cart",color,1)
        for side in (-1,1):
            for row,z in enumerate((328,322,315,307)):
                x=side*(16.2+1.8*(row%2))
                box(x,z,.97,4.26,1.54,.18,"wood", "Solid")
                for dx in (-1.51,1.51):
                    box(x+dx,z,.07,.20,1.41,.92,"wood_dark")
                for dz in (-1.18,1.18):
                    park_bench(x,z+dz,.055,4.30,.39,.605)
                food_box(x-1.14,z+.17,1.15,"cream" if row%2 else "box")
                present_food((row*2+(side>0))%9,x+.42,z+.17,1.15,.82,row*11)
            for z in (308,331):
                x=side*20
                column(x,z,.02,.095,5.61,"wood_dark",7)
                for dx,dz in ((2.9,0),(0,2.9),(-2.9,0),(0,-2.9)):
                    span=[(x,z,5.83),(x+dx,z+dz,4.71),(x-dz,z+dx,4.71)]
                    mesh(span,[(0,1,2),(2,1,0)],"teal" if side>0 else "maroon")
            for z in (302,333):
                for i in range(3):
                    food_box(side*(11.2+i*.87),z+i*.48,.045,"red" if i==1 else "cream")


def entrance_food_street():
    with district("EntranceRoadsideFood"):
        # Two staggered stretches of continuous stalls, with a truck court between.
        for side in (-1,1):
            for block,(start,count) in enumerate(((347,5),(240,7))):
                row_x=(12.7,13.1)[block]
                for i in range(count):
                    z=start+i*8.8+(.45 if (i+side)%3==0 else 0)
                    x=side*(row_x+(.70 if i%3==2 else -.32))
                    style=(i+block+(side>0))%3
                    heading=side*90+(i%3-1)*5
                    color=("maroon","teal","gold","red","blue")[(i+block+int(side>0))%5]
                    roadside_stop(x,z,heading,"kiosk",color,style)
                    if i in (1,4):
                        food_box(side*(abs(x)-5.5),z-2.8,.07,"cream")
                food_row_backing(side,19.2,start-3,round(start+(count-1)*8.8+4))
            for z in (345,297,268,235):
                debris(side*7.6,z,amount=7)
    truck_court()
    food_street_arch(391,17.6,False)
    food_street_arch(339,17.6,True)
    for z in (381,365,348,330,303,287,274,259,244):
        food_string_lights(z)


def roadside_food():
    entrance_food_street()
    with district("FairApproachFood"):
        for stop in (
            # Esplanade
            (-95,146,164,"kiosk","gold",0), (-169,135,-7,"truck","maroon",0),
            (-287,124,174,"cart","red",1),
            (-84,144,171,"kiosk","teal",1), (-108,151,166,"kiosk","red",2),
            # Livestock
            (-51,42,-64,"cart","gold",1), (-95,-81,119,"kiosk","teal",2),
            (-176,-189,-49,"truck","cream",0),
            (-86,-69,119,"kiosk","maroon",0), (-104,-92,118,"cart","gold",1),
            # Midway
            (103,152,159,"truck","red",0), (184,145,0,"kiosk","gold",1),
            (319,143,154,"cart","teal",2),
            (174,145,3,"kiosk","red",0), (194,145,-6,"kiosk","teal",2),
        ):
            roadside_stop(*stop)


def canopy(x,z,y,heading,width,depth,color,damaged=False):
    with local_placement(x,z,y,heading):
        for side in (-1,1):
            for end in (-1,1):
                xx,zz=side*(width*.5-.37),end*(depth*.5-.37)
                box(xx,zz,0,.47,.49,.23,"stone","Solid")
                box(xx,zz,.23,.13,.13,4.21,"iron","Solid")
                beam((xx,zz,3.66),(xx-side*.73,zz,4.31),.036,"steel")
            beam((side*(width*.5-.37),-depth*.5,4.65),
                 (side*(width*.5-.37),depth*.5,4.10),.069,"iron")
        with paint_mesh():
            for depth_fraction,high in ((-.492,4.69),(-.14,4.42),(.492,4.06)):
                zz=depth*depth_fraction
                beam((-width*.5,zz,high),(width*.5,zz,high),.061,"iron")
        awning(0,0,4.07,width,depth,color,damaged)
        for i in range(5):
            xx=(i-2)*width/5
            beam((xx,depth*.5-.23,4.13),(xx,depth*.5-.23,3.86),.019,"iron",4)
            gem(xx,depth*.5-.23,3.75,.16,.16,.21,"festival_bulb")


def bench_plank(x,z,y,length,width,height,index):
    corner=.035
    outline=((-length*.5+corner,-width*.5),(length*.5-corner,-width*.5),
             (length*.5,-width*.5+corner),(length*.5,width*.5-corner),
             (length*.5-corner,width*.5),(-length*.5+corner,width*.5),
             (-length*.5,width*.5-corner),(-length*.5,-width*.5+corner))
    # The edge bevel runs all around the board. The top is a separate tone
    # so the facets stay legible in raking light.
    verts=[(x+xx,z+zz,y+high) for high in (0,height-.013) for xx,zz in outline]
    verts.extend((x+xx*.996,z+zz*.90,y+height) for xx,zz in outline)
    faces=[tuple(range(8))]
    for row in (0,8):
        for i in range(8):
            j=(i+1)%8
            faces.append((row+i,row+i+8,row+j+8,row+j))
    oak="bench_oak_light" if index%3==0 else "bench_oak"
    mesh(verts,faces+[tuple(reversed(range(16,24)))],["bench_grain"]*len(faces)+[oak])
    for line in (0,1):
        start=(-.43+.085*line)*length
        end=(.39-.14*line)*length
        zz=z+width*(-.22+.34*line)
        polygon([(x+start,zz),(x+start+.30,zz-.007),(x+end,zz+.006),
                 (x+end-.27,zz+.011)],y+height+.001,"bench_grain")


def park_bench(x,z,y,length,depth,seat_top,heading=0,back=False):
    with local_placement(x,z,y,heading):
        frame_positions=(-length*.39,0,length*.39) if length>5 else (-length*.38,length*.38)
        seat_base=seat_top-.092
        for index in range(3):
            slat=depth/3
            zz=(index-1)*slat
            with paint_mesh():
                bench_plank(0,zz,seat_base,length,slat-.018,.092,index)
        for xx in frame_positions:
            box(xx,0,seat_base-.079,.14,depth+.025,.079,"iron")
            for side in (-1,1):
                root=side*depth*.41
                box(xx,root,.006,.24,.17,.044,"steel")
                beam((xx,root,.048),(xx,side*depth*.28,seat_base*.59),
                     .055,"iron",6)
                beam((xx,side*depth*.28,seat_base*.59),(xx,side*depth*.23,seat_base-.024),
                     .052,"iron",6)
                column(xx,side*depth*.31,seat_top,.023,.011,"steel",8)
        if back:
            setback=-depth*.57
            for xx in frame_positions:
                beam((xx,-depth*.29,seat_base-.06),(xx,setback,seat_top+.55),.061,"iron",6)
            with paint_mesh():
                for index in range(3):
                    high=seat_top+.12+index*.15
                    bench_plank(0,setback,high,length-.12,.089,.105,index+1)


def picnic(x,z,y,heading):
    with local_placement(x,z,y,heading):
        box(0,0,.91,3.9,1.49,.15,"wood","Solid")
        for side in (-1,1):
            for xx in (-1.34,1.34):
                beam((xx,0,.88),(xx,side*.94,.06),.085,"wood_dark",4)
            park_bench(0,side*1.09,.037,4.05,.34,.563)
        for xx in (-1.63,1.63):
            box(xx,0,.61,.18,2.41,.1,"iron")
        box(-.86,.06,1.06,.53,.34,.077,"box")
        present_food(10,.46,-.14,1.06,.57,17)


def bin_and_board(x,z,y,heading,color):
    with local_placement(x,z,y,heading):
        with paint_mesh():
            column(-.66,-.32,0,.39,.91,"green_dark",8)
            column(-.66,-.32,.87,.43,.10,"steel",8)
            column(-.66,-.32,.976,.24,.022,"black",8)
        with paint_mesh():
            for xx in (-.14,.69):
                beam((xx,.38,.07),(xx,.10,1.30),.042,"wood_dark",5)
                beam((xx,-.19,.04),(xx,.10,1.18),.035,"wood_dark",5)
            box(.27,.10,.24,.94,.086,.94,"wood")
            box(.27,.159,.31,.78,.032,.79,color)
            for index,span in enumerate((.55,.47,.54,.36)):
                box(.26,.179,.96-index*.134,span,.013,.026,"white")


def pennant_span(a,b,color,seed):
    scatter=random.Random(seed)
    dx,dz=b[0]-a[0],b[1]-a[1]
    heading=math.degrees(math.atan2(dz,dx))
    pieces=max(5,round(math.hypot(dx,dz)/1.52))
    def wire(t):
        return (a[0]+dx*t,a[1]+dz*t,a[2]+(b[2]-a[2])*t-2.7*t*(1-t))
    for index in range(pieces):
        left,right=wire(index/pieces),wire((index+1)/pieces)
        beam(left,right,.022,"iron",4)
        if scatter.random()<.13:
            continue
        xx,zz,high=wire((index+.23)/pieces)
        with placement(xx,zz,high,heading):
            mesh([(0,0,0),(.73,0,-.04),(.32,.18,-scatter.uniform(.40,.61))],
                 [(0,1,2),(2,1,0)],(color,"flag_ivory","flag_blue","flag_red")[index%4])
        if index%3==0:
            gem(xx,zz,high-.13,.145,.145,.17,"festival_bulb")


def festival_span(x,z,y,heading,span,color,index,balloons=False):
    dx=math.cos(math.radians(heading))*span/2
    dz=math.sin(math.radians(heading))*span/2
    for side in (-1,1):
        px,pz=x+side*dx,z+side*dz
        box(px,pz,y,.68,.68,.36,"stone","Solid")
        column(px,pz,y+.34,.095,6.7,"iron",6)
        if balloons and side==1:
            balloon_cluster(px+.37,pz,y+6.3,1.10)
    pennant_span((x-dx,z-dz,y+6.95),(x+dx,z+dz,y+6.95),color,index)


def midway_game(x,z,heading,color,mode):
    with placement(x,z,0,heading):
        box(0,0,0,6.9,4.65,.12,"wood","Solid")
        box(0,-1.96,.11,6.76,.35,3.20,color,"Solid")
        box(0,2.05,.1,6.73,.48,1.11,"wood_dark","Solid")
        box(0,2.09,1.13,6.99,.79,.15,"cream")
        for xx in (-3.21,3.21):
            box(xx,1.86,1.13,.19,.19,2.86,"steel","Solid")
            box(xx,-2.07,2.98,.19,.19,1.64,"steel")
            beam((xx,-2.40,4.61),(xx,2.45,3.97),.064,"iron")
        for zz,high in ((-2.43,4.57),(-.51,4.32),(2.44,3.94)):
            beam((-3.58,zz,high),(3.58,zz,high),.058,"iron")
        awning(0,0,3.96,7.1,4.97,color,mode%2==0)
        box(0,-1.37,2.84,6.20,.21,.16,"gold")
        for i in range(7):
            xx=(i-3)*.84
            hue=("balloon_red","balloon_blue","balloon_gold","cream")[i%4]
            if mode%3==0:
                gem(xx,-1.65,1.54+(i%2)*.41,.48,.26,.55,hue)
                beam((xx,-1.49,1.57),(xx+.11,-1.53,1.29),.018,"white",4)
            elif mode%3==1:
                column(xx,-1.33,.93,.125,.51,hue,7)
                column(xx,-1.33,1.41,.061,.16,"white",7)
            else:
                gem(xx,-1.47,1.31,.43,.31,.63,hue)
                for offset in (-.16,.16):
                    gem(xx+offset,-1.46,1.82,.17,.22,.32,hue)
            box(xx,2.08,1.29,.34,.33,.075,hue)
        for i in range(5):
            a=i*1.49
            food_oval(math.cos(a)*1.48,2.85+math.sin(a)*.54,.082,.27,.23,.18,
                      ("red","teal","mustard")[i%3],7)


def judging_station(x,z,heading,index):
    with placement(x,z,0,heading):
        for zz in (-1.8,.7):
            box(0,zz,.05,3.9,1.15,1.3,"gold","Solid")
            for xx in (-1.18,.95):
                box(xx,zz,.05,.054,1.17,1.31,"wood_dark")
            for i in range(9):
                xx=-1.8+i*.43
                beam((xx,zz+.59,.2+i%3*.21),(xx+.27,zz+.60,.57+i%3*.21),
                     .028,"fried_crumb",4)
        column(2.46,-1.30,.06,.095,3.76,"wood_dark",6)
        box(2.78,-1.29,2.01,.64,.06,1.38,("maroon","teal","brick")[index%3])
        for i in range(3):
            box(2.78,-1.249,3.13-i*.18,.41,.018,.065,"cream")
        food_spill(10,1.02,2.64,.088,.48,97*index+31)


def patio_cluster(x,z,y,heading,color,index,covered=True,menu=None):
    with placement(x,z,y,heading):
        box(0,0,.027,16,10,.043,"paving_light")
        if covered:
            canopy(-1.8,-.90,0,0,9.5,6.7,color,index%3!=1)
        picnic(-3.65,-.58,.07,90)
        picnic(.66,-.9,.07,90+index%3*5)
        bin_and_board(3.3,2.7,.072,7,color)
        food_spill((index*5+8)%len(FOOD_MENU),-.46,3.6,.084,.75,index*37+449)
        if menu is not None:
            kiosk(7.0,-.49,0,color,index%3,index%2==0,.07,menu)
        with district(DISTRICT+"Aftermath"):
            if index%3!=1:
                fallen_guest(-5.65,3.2,.07,75+index%6*12,
                             menu if menu is not None else (index*5+8)%len(FOOD_MENU),
                             15103+index*23)
            else:
                dropped_meal(index%len(FOOD_MENU),-5.65,3.45,.07,125,16101+index*109)


def fair_island(x,z,heading,index,color):
    with placement(x,z,0,heading):
        box(0,0,.048,8.55,4.14,.31,"stone","Solid")
        box(0,0,.36,7.98,3.55,.084,"grass_dark")
        for n,(px,pz) in enumerate(((-2.45,-.34),(.18,.39),(2.60,-.24))):
            shrub(px,pz,.40,1.12,1.10+(n+index)%3*.17,index*.62+n)
        for px,pz,angle in ((-1.26,.63,.88),(1.47,-.51,1.73),(2.23,.91,3.2)):
            landscape_rock(px,pz,.433,.37,.30,angle)
        grass_patch(0,0,.445,3.73,1.58,24,index+9703,.66)
        for zz in (-2.45,2.45):
            park_bench(0,zz,.055,6.42,.57,.70,180 if zz<0 else 0,back=True)
        food_spill((index+8)%len(FOOD_MENU),2.28,3.36,.084,.65,index*33+612)
        bin_and_board(-4.97,1.41,.06,8,color)


def fair_walk_stations(path,width,first_seed,color):
    for segment,(a,b) in enumerate(zip(path,path[1:])):
        dx,dz=b[0]-a[0],b[1]-a[1]
        distance=math.hypot(dx,dz)
        heading=math.degrees(math.atan2(dz,dx))
        edge_x,edge_z=-dz/distance,dx/distance
        count=max(1,round(distance/29))
        for index in range(count):
            t=(index+.53)/count
            # Keep the decorated edge away from the service lane and its truck fronts.
            seed=first_seed+segment*27+index
            side=(-1 if (index+segment)%2 else 1)
            offset=side*(width/2+10+seed%5)
            x,z=a[0]+dx*t+edge_x*offset,a[1]+dz*t+edge_z*offset
            if clear_crosswalk(x,z,7):
                continue
            with placement(x,z,0,heading+(180 if side>0 else 0)):
                bin_and_board(0,1.2,0,0,color)
                if seed%3!=0:
                    picnic(-4,-.15,0,12)
                if seed%4 in (0,1):
                    canopy(-3.51,-.48,0,0,6.4,4.9,color,seed%8==0)
                if seed%5==1:
                    cart(5.0,-.40,-12,color,menu=(seed*5)%len(FOOD_MENU))
                food_spill(seed%len(FOOD_MENU),.4,2.15,.081,.58,seed*1209)
                with district(DISTRICT+"Aftermath"):
                    if seed%3!=0:
                        fallen_guest(4.6,2.6,.005,67+seed%8*16,seed%len(FOOD_MENU),18000+seed*37)
                    else:
                        dropped_meal((seed+4)%len(FOOD_MENU),4.45,2.8,.005,36,18100+seed*43)
            if seed%3==1:
                festival_span(a[0]+dx*t,a[1]+dz*t,0,heading+90,width+5,color,seed,seed%2==0)


def service_case(x,z,y,heading,color,wide=1.65,tall=.88):
    with local_placement(x,z,y,heading):
        depth=1.08
        box(0,0,0,wide,depth,tall,color,"Solid")
        for high in (.05,tall-.13):
            box(0,0,high,wide+.045,depth+.044,.105,"steel")
        for xx in (-wide*.37,wide*.37):
            box(xx,depth/2+.027,.19,.16,.057,tall-.36,"iron")
            box(xx,depth/2+.06,tall*.52,.083,.04,.13,"cream_dark")
        box(-wide*.18,depth/2+.021,tall*.34,wide*.22,.034,.13,"white")


def pallet_trolley(x,z,heading):
    with placement(x,z,.064,heading):
        for xx in (-.95,.95):
            beam((xx,-1.0,.30),(xx,1.0,.30),.045,"steel")
            for zz in (-.73,.73):
                beam((xx-.085,zz,.18),(xx+.085,zz,.18),.18,"black",9)
                beam((xx-.099,zz,.18),(xx+.099,zz,.18),.073,"steel",8)
            beam((xx,-.91,.25),(xx,-.99,1.19),.065,"steel")
        beam((-.95,-.99,1.19),(.95,-.99,1.19),.068,"iron")
        box(0,0,.30,2.13,1.85,.19,"wood_dark","Solid")
        service_case(-.15,.08,.49,5,"teal",1.55,.68)


def service_screen(x,z,width,color):
    with placement(x,z,.055):
        for side in (-1,1):
            xx=side*(width*.5-.17)
            box(xx,0,0,.41,.74,.18,"stone")
            box(xx,0,.14,.13,.15,1.89,"iron","Solid")
        box(0,0,.23,width,.19,1.67,color,"Solid")
        for index in range(1,round(width/.42)):
            xx=index*.42-width*.5
            box(xx,-.105,.28,.052,.048,1.53,"wood_dark")
        for high in (.35,1.76):
            box(0,0,high,width+.13,.24,.11,"steel")


def esplanade_service_yard():
    # Back-of-house clusters sit behind the food aisle, with an open approach
    # to the lower hall's north door and room around the separate public path.
    with district("EsplanadeServiceYard"):
        for index,(x,width,color) in enumerate(((-615,12,"teal"),(-598,14,"maroon"),
                                                (-580,11,"teal"),(-551,12,"red"),
                                                (-534,12,"teal"))):
            service_screen(x,166+(index%2)*1.55,width,color)
            box(x,174.5,.049,width+.8,13.2,.032,"paving_dark")
        with placement(-604,175,.065,-8):
            for xx,zz in ((-3.38,-1.56),(1.77,-1.35),(-1.04,2.61)):
                box(xx,zz,0,3.32,2.33,.19,"wood_dark","Solid")
                for k in range(5):
                    box(xx,zz+(k-2)*.45,.17,3.28,.24,.074,"wood")
                service_case(xx-.65,zz,.244,7,"brick")
                service_case(xx+.83,zz+.17,.244,-8,"teal",1.16,.71)
                service_case(xx-.65,zz,.244+.88,14,"blue",1.46,.66)
            column(4.4,-1.1,0,.55,1.39,"green_dark",10,"Solid")
            for high in (.32,1.02):
                column(4.4,-1.1,high,.565,.092,"steel",10)
            column(4.4,-1.1,1.38,.557,.08,"iron",10)
        pallet_trolley(-613,170,-34)
        pallet_trolley(-591,179,31)

        canopy(-581,175,.068,0,12.2,7.15,"maroon")
        with placement(-581,175,.078):
            for side in (-1,1):
                xx=side*4.25
                for zz in (-1.61,1.54):
                    box(xx,zz,0,.22,.22,2.67,"iron","Solid")
                for high in (.46,1.37,2.28):
                    box(xx,0,high,2.2,3.61,.135,"wood","Solid")
                    for index in range(3):
                        zz=(index-1)*.95
                        hue=("teal","cream","red")[(index+int(high))%3]
                        beam((xx-.96,zz,high+.31),(xx+.99,zz,high+.31),.188,hue,10)
                        beam((xx+.96,zz,high+.31),(xx+1.01,zz,high+.31),.118,"wood_dark",9)
            box(.8,.16,.05,2.40,1.19,.78,"cream_dark","Solid")
            box(.8,.16,.79,2.51,1.27,.21,"teal")
            box(.8,-.474,.42,.53,.059,.18,"white")

        canopy(-542,175,.068,10,12.8,8,"teal")
        with placement(-542,175,.078,10):
            for xx,zz,high,hue in ((-4.1,-1.4,0,"green"),(-2.25,-1.7,0,"maroon"),
                                   (-2.25,-1.7,.88,"blue"),(.01,1.4,0,"red"),
                                   (2.17,.74,0,"teal"),(2.17,.74,.88,"brick")):
                service_case(xx,zz,high,3,hue)
            for xx in (3.95,4.76):
                beam((xx,-1.57,.08),(xx,-2.64,3.19),.085,"steel")
            for index in range(7):
                t=index/6
                beam((3.95,-1.57-1.07*t,.12+3.04*t),
                     (4.76,-1.57-1.07*t,.12+3.04*t),.071,"steel")
        pallet_trolley(-527,174,92)
        for x,z,index in ((-616,164,0),(-600,163,1),(-581,164,2),
                          (-552,164,3),(-531,162,4)):
            bin_and_board(x,z,.058,178,"teal")
            food_spill((index+5)%len(FOOD_MENU),x+1.1,z+.58,.085,.56,3149+index*19)
        # Hang the spare fair banners on the hall's service wall.
        for index,x in enumerate((-590,-576,-552,-540)):
            with placement(x,186.79,0):
                hue=("maroon","teal","blue","brick")[index]
                beam((-1.29,0,8.06),(1.29,0,8.06),.081,"steel")
                for xx in (-1.12,1.12):
                    beam((xx,.32,8.19),(xx,0,8.06),.055,"iron")
                panel=[(-1.12,0,7.98),(1.12,0,7.98),(1.12,-.19,5.31),
                       (.12,-.29,4.82),(-1.12,-.13,5.25)]
                mesh(panel,[(0,1,2,3,4),(4,3,2,1,0)],hue)
                box(0,-.055,7.42,1.78,.049,.13,"gold")
                box(0,-.092,5.87,1.81,.052,.12,"gold")
                star=[]
                for tip in range(10):
                    angle=math.pi*.5+tip*math.pi*.2
                    radius=.54 if tip%2==0 else .235
                    star.append((math.cos(angle)*radius,-.159,6.68+math.sin(angle)*radius))
                mesh(star,[tuple(range(10)),tuple(reversed(range(10)))],"flag_ivory")


def fair_dressing():
    with district("EsplanadeLowerFestival"):
        # Recurring vendor patios and exhibition displays leave cross aisles
        # along the pool and both pedestrian aisles.
        for index,(x,z,heading) in enumerate((
                (-620,144,0),(-605,141,0),(-530,153,0),(-495,136,12),
                (-467,135,-12),(-441,138,0),(-307,150,0),
                (-638,164,90),(-638,202,90),(-638,238,90),(-636,272,81),
                (-596,283,0),(-566,294,0),(-535,296,0),(-499,305,160),
                (-466,303,177),(-436,298,178),(-393,305,187),(-361,296,176),
                (-324,279,142),(-329,244,94),(-328,205,97))):
            patio_cluster(x,z,.061,heading,("red","teal","gold","maroon")[index%4],
                          index,index%4!=3,(10,5,11,1,0,2,7)[index%7] if index%2==0 else None)
            if index%3==0:
                festival_span(x,z+11,.06,heading,20,"flag_red",190+index,index%2==0)
        # Open exhibition stands frame the plaza's cross aisles.
        for index,x in enumerate((-604,-562,-535,-496)):
            with placement(x,116,0,0):
                canopy(0,1,0,0,14,7.5,"teal" if index%2 else "maroon",index%2==0)
                for side in (-1,1):
                    box(side*3.9,0,.06,2.8,1.26,1.02,"wood_dark","Solid")
                    box(side*3.9,.28,1.12,2.4,.14,1.29,"teal" if side==1 else "brick")
                    for stripe in range(3):
                        box(side*3.9,.364,2.06-stripe*.24,1.63-stripe*.2,.024,.063,"white")
                food_spill(11 if index%2 else 10,1.2,6.3,.081,.81,712+index)
        for index,z in enumerate(range(158,291,14)):
            for x in (-503,-455):
                bin_and_board(x,z,.061,90,"teal")
                if index%3!=0:
                    picnic(x+(2 if x>-480 else -2),z+5,.061,90)
        for index,(x,z,h) in enumerate((
                (-602,158,2),(-571,159,-12),(-542,153,10),(-518,159,38),
                (-441,160,81),(-441,185,90),(-440,207,90),(-444,230,103),
                (-444,257,91),(-391,164,96),(-385,192,83),(-378,232,101),
                (-374,265,92),(-400,272,15),(-419,281,17),(-511,272,127),
                (-522,217,90),(-522,244,87),(-609,240,90),(-609,207,90))):
            fair_island(x,z,h,index,"teal")
        for index,(x,z,h) in enumerate(((-428,153,0),(-434,194,0),(-422,231,0),
                                         (-421,260,0),(-565,151,0),(-505,146,0),
                                         (-487,292,0),(-384,276,18))):
            festival_span(x,z,0,h,28,"flag_red",302+index,True)
        # The food row has a service aisle and a separate exhibition aisle.
        for index,x in enumerate((-595,-586,-576,-567,-558,-548,-539,-530)):
            roadside_stop(x,142+(index%3)*.49,1-index%3*3,
                          "kiosk",("maroon","teal","gold","red")[index%4],index%3,
                          (10,11,5,6,7,2,0,8)[index])
        for index,x in enumerate((-620,-611,-600,-591,-569,-560,-542,-536,-528,-514)):
            with placement(x,128+(index%3)*.61,0,12-index%3*9):
                bin_and_board(-.54,.67,.06,0,"teal")
                box(1.13,-.28,.065,2.47,1.18,.91,"wood","Solid")
                box(1.13,-.28,.97,2.56,1.26,.14,"cream")
                if index%2==0:
                    present_food(10,1.18,-.29,1.11,.76,-13)
                food_spill((index+5)%len(FOOD_MENU),.43,1.57,.083,.56,24001+index*31)
        for index,x in enumerate((-605,-584,-562,-541,-521)):
            festival_span(x,137,0,90,20,"flag_blue",660+index,index%2==0)
    esplanade_service_yard()
    with district("EsplanadeNorthFestival"):
        for index,(x,z,heading) in enumerate((
                (-623,91,174),(-591,89,0),(-553,89,0),(-527,87,145),
                (-510,14,90),(-495,-12,0),(-462,-9,0),(-459,31,90),
                (-460,54,90),(-461,91,145),(-613,19,90),(-620,-12,90))):
            patio_cluster(x,z,ESPLANADE_GRADE,heading,("red","blue","teal")[index%3],index+51,index%3!=2,
                          (10,2,11,5)[index%4] if index in (0,3,5,9) else None)
        for x,z in ((-610,82),(-512,96),(-459,45),(-616,12)):
            festival_span(x,z,ESPLANADE_GRADE,5,14,"flag_red",int(abs(x)),True)
    with district("RefugeFairStreets"):
        for index,(x,z,heading) in enumerate((
                (-51,155,158),(-35,166,163),(-42,195,100),(-44,218,118),
                (42,166,-148),(48,191,-96),(45,218,-89),(-28,242,170),(29,243,189),
                (-68,104,90),(64,104,-90),(-64,82,91),(64,83,-93))):
            patio_cluster(x,z,.063,heading,("red","teal","blue","maroon")[index%4],index+88,
                          index%4!=2,(10,11,7,2,5)[index%5] if index%2==0 else None)
        for x,z,heading in ((0,232,0),(0,165,0),(-55,150,80),(54,150,100)):
            festival_span(x,z,0,heading,29,"flag_red",int(z),True)
    with district("BarnYardExhibits"):
        for index,(x,z) in enumerate((
                (-487,-319),(-465,-351),(-440,-319),(-423,-365),(-352,-335),
                (-323,-334),(-292,-343),(-271,-375),(-242,-409),(-236,-454),
                (-223,-476),(-195,-469),(-157,-473),(-126,-428),(-112,-389),
                (-342,-467),(-309,-473),(-266,-480),(-164,-496))):
            judging_station(x,z,((index%5)-2)*24,index)
            if index%3==0:
                canopy(x+4.9,z+5,0,12,8.8,6.7,"maroon",index%2==0)
                picnic(x+5,z+6,0,18)
            if index%4==1:
                festival_span(x,z-7,0,0,19,"flag_ivory",221+index,False)
        for index,(x,z,heading) in enumerate((
                (-214,-312,129),(-274,-317,170),(-307,-313,168),(-390,-322,147),
                (-169,-337,160),(-110,-336,77),(-151,-502,155))):
            patio_cluster(x,z,.064,heading,"maroon" if index%2 else "teal",index+113,
                          True,(10,11,0,1)[index%4])
    with district("MidwayGameRow"):
        for index,(x,z,heading) in enumerate((
                (356,178,-74),(362,201,-90),(350,223,-88),(361,262,-124),
                (393,287,137),(415,297,160),(454,307,187),(474,322,212),
                (509,274,87),(526,272,45),(534,229,90),(541,195,99),
                (537,164,10),(525,142,-35),(575,175,23),(590,200,-13),
                (593,229,69),(611,255,146),(644,249,145),(683,198,75))):
            midway_game(x,z,heading,("teal","red","gold","blue")[index%4],index)
            if index%2==0:
                food_spill((index+2)%len(FOOD_MENU),x+6,z+4,.081,.71,index*29+229)
            if index%4==1:
                festival_span(x,z+7,0,heading,15,"flag_blue",400+index,True)
        for index,(x,z,h) in enumerate(((460,187,12),(544,301,174),(585,269,110),(562,209,80),
                                         (611,117,190),(684,154,93),(681,296,147),(556,368,27))):
            patio_cluster(x,z,.063,h,"teal" if index%2 else "maroon",133+index,True,
                          (11,10,8,6)[index%4])
        for index,(x,z,h) in enumerate(((373,199,92),(373,231,105),(386,226,95),(397,151,0),
                                         (422,135,3),(443,156,13),(465,174,72),(508,182,82),
                                         (451,245,105),(423,263,3),(406,276,-38),(446,301,17),
                                         (489,324,0),(549,253,95),(572,220,41),(607,199,141),
                                         (653,218,158),(672,183,6),(613,323,48),(666,369,81))):
            fair_island(x,z,h,41+index,"maroon")
            if index%4==1:
                festival_span(x,z+7,0,h,19,"flag_blue",382+index,True)
        for index,x in enumerate((393,401,409,417,437,445,453,461)):
            midway_game(x,233+(index%2)*.55,(index%3-1)*6,
                        ("red","teal","gold")[index%3],index)
            if index%2==1:
                food_spill((10,11,2,8)[index//2],x,237.0,.084,.54,52101+index*44)
        for index,x in enumerate((389,409,433,457,478)):
            festival_span(x,244,0,90,17,"flag_red",691+index,True)
    with district("CottonBowlQueues"):
        for index,(x,z,heading) in enumerate((
                (362,-369,99),(343,-392,80),(337,-446,83),(348,-492,105),
                (386,-548,188),(422,-564,188),(464,-573,164),(494,-573,174),
                (543,-573,188),(584,-553,195),(630,-523,-126),(665,-472,-83),
                (666,-417,-79),(634,-370,-53),(607,-343,8),(575,-321,18))):
            patio_cluster(x,z,.063,heading,("blue","maroon","teal")[index%3],
                          index+155,index%3!=1,(10,9,4,11,5)[index%5] if index%2==0 else None)
            if index%3==0:
                festival_span(x,z+9,0,heading,18,"flag_ivory",532+index,True)
        for index,(x,z,h) in enumerate(((404,-323,160),(447,-302,35),(504,-306,147),
                                         (473,-299,169),(522,-311,178))):
            patio_cluster(x,z,.062,h,"maroon",index+191,True,10 if index%2 else 9)
    with district("WestPromenadeFestival"):
        fair_walk_stations(WEST_APPROACH,24,510,"teal")
    with district("StockPromenadeFestival"):
        fair_walk_stations(STOCK_APPROACH,23,710,"maroon")
    with district("MidwayPromenadeFestival"):
        fair_walk_stations(MIDWAY_APPROACH,24,840,"blue")
    with district("StadiumPromenadeFestival"):
        fair_walk_stations([(42,75),(100,10),(179,-90),(253,-180),(324,-266),(570,-337)],
                           47,980,"maroon")


def market_side_pocket(x,z,y,heading,seed):
    with placement(x,z,y,heading):
        tint=("maroon","teal","brick","blue")[seed%4]
        box(0,0,-.024,8.45,4.30,.072,"paving_dark")
        box(-1.93,-.24,.048,3.02,1.84,.16,"wood_dark","Solid")
        for row in range(4):
            box(-1.93,-.24+(row-1.5)*.42,.169,2.98,.26,.065,"wood")
        service_case(-2.53,-.32,.234,8,tint,1.30,.77)
        service_case(-2.47,-.32,1.004,1,"cream_dark",1.10,.66)
        food_box(-1.24,-.30,.234,"box")
        food_box(-1.26,-.30,.719,"cream")
        if seed%3==0:
            canopy(.79,-.10,0,0,6.62,4.86,tint,damaged=True)
            picnic(1.36,-.24,.048,0)
        else:
            box(1.10,-.57,.048,2.98,1.06,1.0,"wood_dark","Solid")
            box(1.10,-.57,1.048,3.07,1.14,.12,"cream",paint=True)
            present_food((seed+5)%len(FOOD_MENU),.57,-.54,1.168,.62,-7)
            food_box(1.75,-.59,1.168,tint)
        bin_and_board(3.21,1.27,.048,6,tint)
        food_spill(seed%len(FOOD_MENU),-.61,2.19,.077,.60,seed*73+281)
        with district(DISTRICT+"Aftermath"):
            if seed%4==1:
                fallen_guest(-2.05,3.65,0,71+seed%4*24,(seed+2)%len(FOOD_MENU),19001+seed*79)
            elif seed%4==3:
                dropped_meal((seed+4)%len(FOOD_MENU),1.80,2.61,0,20,19601+seed*17)


def fill_fair_side_spaces():
    with district("EntranceMarketSideSpaces"):
        for side in (-1,1):
            for index,(x,z) in enumerate(ENTRANCE_MARKET_POCKETS):
                market_side_pocket(side*x,z,.008,-side*90,index+61+int(side==1)*11)
    with district("EsplanadeSideSpaces"):
        for index,(x,z,heading) in enumerate((
                (-659,167,-90),(-659,196,-90),(-660,220,-91),(-656,254,-84),
                (-628,287,155),(-592,273,-4),(-572,275,3),(-545,278,6),
                (-516,185,90),(-512,210,94),(-512,239,91),(-511,261,90),
                (-450,173,-91),(-447,213,-90),(-447,244,-93),(-449,274,-87),
                (-398,156,166),(-376,183,-45),(-336,174,90),(-339,226,90),
                (-349,260,86),(-342,288,136))):
            market_side_pocket(x,z,.035,heading,index+110)
        for index,(x,z,heading) in enumerate((
                (-643,75,101),(-628,55,88),(-620,35,90),(-535,87,155),
                (-515,68,90),(-516,48,90),(-517,29,90),(-459,2,-92))):
            market_side_pocket(x,z,ESPLANADE_GRADE,heading,index+135)
    with district("MidwaySideSpaces"):
        for index,(x,z,heading) in enumerate((
                (343,152,158),(344,200,91),(352,250,83),(378,280,126),
                (414,315,150),(468,317,168),(506,320,-64),(534,343,-32),
                (570,388,180),(622,398,172),(686,381,212),(713,352,-146),
                (721,288,-112),(740,253,-98),(745,223,-102),(753,181,-93),
                (740,147,-87),(734,103,-73),(674,75,-55),(614,73,-24))):
            market_side_pocket(x,z,.032,heading,index+173)
    with district("BarnSideSpaces"):
        for index,(x,z,heading) in enumerate((
                (-486,-304,162),(-455,-307,165),(-421,-303,158),(-372,-313,148),
                (-333,-311,155),(-197,-297,145),(-154,-318,101),(-120,-355,87),
                (-114,-409,90),(-110,-449,87),(-113,-508,92),(-289,-553,170),
                (-341,-555,177),(-387,-546,165),(-504,-454,-90),(-504,-397,-84))):
            market_side_pocket(x,z,.03,heading,index+202)
    with district("StadiumSideSpaces"):
        for index,(x,z,heading) in enumerate((
                (352,-407,95),(346,-439,90),(355,-466,89),(363,-514,118),
                (411,-553,174),(448,-566,172),(510,-577,170),(562,-559,164),
                (610,-542,-137),(651,-507,-125),(682,-448,-96),(681,-404,-103),
                (666,-367,-65),(630,-339,-48),(588,-311,22),(545,-300,18))):
            market_side_pocket(x,z,.029,heading,index+228)
    for label,path,width,seed in (
            ("West",WEST_APPROACH,24,510),("Stock",STOCK_APPROACH,23,710),
            ("Midway",MIDWAY_APPROACH,24,840),
            ("Stadium",[(42,75),(100,10),(179,-90),(253,-180),(324,-266),(570,-337)],47,980)):
        with district(label+"PromenadeSideSpaces"):
            for segment,(a,b) in enumerate(zip(path,path[1:])):
                dx,dz=b[0]-a[0],b[1]-a[1]
                span=math.hypot(dx,dz)
                heading=math.degrees(math.atan2(dz,dx))
                count=max(1,round(span/29))
                for index in range(count):
                    side=(1 if (index+segment)%2 else -1)
                    t=(index+.51)/count
                    offset=side*(width/2+13.4)
                    x=a[0]+dx*t-dz/span*offset
                    z=a[1]+dz*t+dx/span*offset
                    # The older district-edge stalls must leave room for
                    # the newer service walks where the two promenades meet.
                    if not clear_crosswalk(x,z,6):
                        market_side_pocket(x,z,.016,heading+(180 if side>0 else 0),
                                           seed+segment*27+index+31)


def fair_aftermath():
    # Each row belongs to a circulation area, with the bodies off the primary
    # walking line. The food stays close to the person who dropped it.
    zones=(
        ("MainGate",.032,(0,2,10,11),(
            (-12,412,-5),(13,414,125),(-9,382,-38),(8,374,20),(-8,357,180),
            (6,347,-34),(-9.5,327,155),(20,318,67),(-21,304,-61),
            (7.6,295,26),(-6.8,280,153),(7.9,267,-4),(-6.4,254,149),(8.3,239,-56))),
        ("BigTexPlaza",.044,(4,5,8,10,2),(
            (-30,226,103),(28,228,-103),(-52,209,-45),(49,208,107),
            (-26,172,203),(30,178,65),(-28,135,-5),(38,143,133))),
        ("EsplanadeAisles",.056,(0,1,2,5,6,10),(
            (-603,151,-18),(-553,148,41),(-532,147,98),(-617,182,200),
            (-609,224,78),(-615,261,125),(-578,273,-38),(-538,282,-15),
            (-515,198,99),(-515,255,-84),(-457,180,11),(-451,219,20),
            (-457,263,163),(-404,171,-75),(-397,193,46),(-398,251,-55),
            (-373,285,143),(-353,210,160),(-349,268,-177))),
        ("EsplanadeNorth",ESPLANADE_GRADE,(1,2,7,11),(
            (-637,92,43),(-612,72,16),(-600,89,-41),(-519,16,-102),
            (-525,42,-38),(-527,73,135),(-471,80,28),(-457,51,74))),
        ("WaterService",.047,(1,10,7),((-611,-96,80),(-583,-104,17),(-530,-114,145))),
        ("LivestockYard",.045,(10,0,7,11,9),(
            (-502,-331,-41),(-462,-333,-62),(-403,-345,66),(-344,-354,113),
            (-311,-364,-39),(-258,-337,131),(-203,-336,121),(-158,-356,6),
            (-227,-387,12),(-253,-437,11),(-316,-464,122),(-463,-450,99),
            (-141,-489,19),(-150,-522,155),(-224,-558,165))),
        ("MidwayRides",.037,(2,8,10,11),(
            (381,186,-44),(398,195,25),(427,171,34),(451,203,-68),
            (408,218,63),(376,246,18),(414,260,-36),(434,272,82),
            (482,197,151),(510,257,-17),(492,234,110),(468,268,162))),
        ("MidwayFoodCourt",.053,(0,2,3,4,5,6,7,8,11),(
            (571,111,117),(617,111,41),(681,144,17),(702,183,-17),
            (677,207,66),(656,231,131),(607,213,-45),(589,250,42),
            (617,262,67),(668,273,142),(631,325,7),(582,350,-43),
            (614,356,61),(668,367,143),(687,335,-29))),
        ("CottonBowlPlaza",.038,(0,2,9,10),(
            (406,-293,-125),(428,-318,20),(460,-312,94),(484,-317,-25),
            (515,-312,-133),(551,-319,22),(602,-326,-88),(645,-357,129))),
    )
    for zone,(label,height,menus,sites) in enumerate(zones):
        with district(label+"Aftermath"):
            for index,(x,z,heading) in enumerate(sites):
                seed=21013+zone*4051+index*97
                fallen_guest(x,z,height,heading,menus[index%len(menus)],seed)
                if index%3==1:
                    dx,dz=3.8*math.cos(math.radians(heading)),3.8*math.sin(math.radians(heading))
                    dropped_meal(menus[(index+1)%len(menus)],x+dx,z+dz,height,heading+113,seed+43,.50)
    # Food workers land at service hatches and the ends of vendor rows.
    with district("FairFoodWorkersAftermath"):
        for index,(x,z,height,heading,menu,role) in enumerate((
                (-22,370,.02,76,10,"Vendor"),(22,329,.02,-47,0,"Cook"),
                (-563,155,.056,18,11,"Cook"),(-419,217,.056,-94,5,"Vendor"),
                (570,106,.035,89,10,"Cook"),(658,167,.035,-61,3,"Vendor"),
                (585,343,.049,22,4,"Cook"),(405,-350,.037,84,0,"Cook"),
                (446,-368,.037,-175,9,"Vendor"))):
            fallen_guest(x,z,height,heading,menu,47101+index*31,role=role)


def mascot_loft(rings, material, sides=16, accent=None):
    """Closed oval cross sections in statue-local X, depth and height."""
    vertices = []
    for height, x, z, width, depth in rings:
        for i in range(sides):
            angle = i * math.tau / sides
            vertices.append((x + width * math.cos(angle),
                             z + depth * math.sin(angle), height))
    surfaces = defaultdict(list)
    surfaces[material].append(tuple(range(sides)))
    cap = (len(rings) - 1) * sides
    surfaces[material].append(tuple(reversed(range(cap, cap + sides))))
    for row in range(len(rings) - 1):
        for side in range(sides):
            lo = row * sides
            nxt = (side + 1) % sides
            color = accent(row, side) if accent else material
            surfaces[color].append((lo+side, lo+side+sides, lo+nxt+sides, lo+nxt))
    # Remap by material, retaining shared vertices within each visible patch.
    for color, faces in surfaces.items():
        used = sorted({vertex for face in faces for vertex in face})
        indices = {vertex: index for index, vertex in enumerate(used)}
        mesh([vertices[index] for index in used],
             [tuple(indices[index] for index in face) for face in faces], color)


def mascot_oval(x, z, h, w, d, tall, material, sides=14):
    rings = [(h+t*tall, x, z, w*k, d*k)
             for t,k in ((-.5,.11),(-.42,.52),(-.25,.87),(0,1),(.25,.87),(.42,.52),(.5,.11))]
    mascot_loft(rings,material,sides)


def mascot_tooth(x, z, h, width, height, material):
    # Broad porcelain faces and small bevels read as teeth instead of beads.
    rings = [(h+t*height,x,z,width*scale,.074*scale)
             for t,scale in ((-.5,.76),(-.30,1),(.32,1),(.50,.84))]
    mascot_loft(rings,material,8)


def mascot_panel(points, material):
    order = tuple(range(len(points)))
    mesh(points,[order,order[::-1]],material)


def mascot_star(x, z, h, radius, material):
    points = []
    for i in range(10):
        a = i*math.pi/5
        r = radius if i%2==0 else radius*.44
        points.append((x+math.sin(a)*r,z,h+math.cos(a)*r))
    mascot_panel(points,material)


def mascot_boot(side):
    x=side*2.25
    mascot_loft([(0,x,.72,1.52,2.65),(.27,x,.82,1.66,2.76),
                 (.58,x,.79,1.64,2.73)],"black")
    mascot_loft([(.55,x,.80,1.59,2.67),(.94,x,1.02,1.57,2.48),
                 (1.52,x,.94,1.44,1.94),(2.17,x,.21,1.31,1.43),
                 (3.34,x,.05,1.40,1.18),(4.55,x-.14,.07,1.49,1.24)],
                "tex_leather",accent=lambda row,i: "tex_wear" if i in (2,3) and row<2 else "tex_leather")
    for offset in (-.66,.66):
        seam=[(x+offset*.78,2.91,1.02),(x+offset,1.51,1.84),
              (x+offset*.74,1.16,2.75),(x+offset*1.36,1.13,3.69)]
        for a,b in zip(seam,seam[1:]):
            beam(a,b,.065,"cream_dark",5)
    mascot_loft([(4.15,x-.07,.06,1.33,1.14),(5.1,x-.07,.15,1.28,1.23),
                 (7.02,x-.15,-.18,1.40,1.38),(8.77,x+.15,.13,1.42,1.31),
                 (9.8,x+.13,.21,1.51,1.53),(12.08,x-.19,-.04,1.68,1.71),
                 (14.74,x*.86,-.32,1.87,1.85)],
                "tex_denim",accent=lambda row,i: "denim_light" if i in (0,6,7) and row%3!=1 else "tex_denim")
    for a,b in zip((4.65,7.10,9.4,12.0),(7.10,9.4,12.0,14.1)):
        beam((x+side*1.31,.26,a),(x+side*1.45,.27,b),.052,"cream_dark",5)


def mascot_arm(shoulder, elbow, wrist, tilt):
    beam(shoulder,elbow,1.89,"tex_shirt",12,end_radius=1.28)
    mascot_oval(elbow[0],elbow[1],elbow[2],1.34,1.44,2.36,"tex_shirt_dark")
    beam(elbow,wrist,1.33,"tex_shirt",12,end_radius=.82)
    arm = Vector(wrist)-Vector(elbow)
    end=Vector(wrist)
    for offset,color,radius in ((.34,"tex_shirt_dark",.96),(.16,"tex_shirt_light",.91)):
        beam(tuple(end-arm.normalized()*(offset+.23)),
             tuple(end-arm.normalized()*offset),radius,color,12)
    knuckle=end+arm.normalized()*.5
    beam(wrist,tuple(knuckle),.55,"iron",10)
    px,pz,ph=knuckle
    mascot_oval(px+tilt*.41,pz+.05,ph-.23,.89,.55,1.76,"tex_enamel")
    for index in range(4):
        spread=(index-1.5)*.46
        start=(px+tilt*.65,pz+.12,ph+spread-.28)
        mid=(px+tilt*(1.41-.12*index),pz+.37+(index%2)*.13,ph+spread-.50)
        tip=(px+tilt*(1.86-.24*index),pz+.36,ph+spread-.72-index*.12)
        beam(start,mid,.223,"tex_enamel",8,end_radius=.176)
        beam(mid,tip,.18,"tex_enamel",8,end_radius=.115)
    beam((px-tilt*.06,pz+.30,ph+.36),(px+tilt*.43,pz+.67,ph+.77),
         .245,"tex_enamel",8,end_radius=.157)


def mascot_face():
    profile = [
        (27.18,.16,.36,.95,.94),(27.76,.18,.43,1.38,1.28),
        (28.20,.18,.51,1.91,1.62),(28.87,.26,.49,2.39,2.03),
        (29.76,.36,.35,2.81,2.35),(30.65,.46,.23,2.91,2.43),
        (31.62,.57,.18,2.81,2.36),(32.42,.68,.04,2.66,2.24),
        (33.34,.68,-.10,2.53,2.18),(34.13,.67,-.19,2.32,1.98),
        (34.45,.66,-.28,1.86,1.47),
    ]
    mascot_loft(profile,"tex_enamel",24,lambda row,i:
                "tex_enamel_shadow" if i in (0,1,10,11,12,13) and row<6 else "tex_enamel")

    def front(x,h,offset=0):
        for a,b in zip(profile,profile[1:]):
            if h<=b[0]:
                t=max(0,(h-a[0])/(b[0]-a[0]))
                cx,cz,rx,rz=(a[i]+(b[i]-a[i])*t for i in range(1,5))
                return cz+rz*math.sqrt(max(.035,1-((x-cx)/rx)**2))+offset
        return profile[-1][2]+offset

    for side in (-1,1):
        ex=.53+side*1.26
        eh=31.34+side*.18
        ez=front(ex,eh)
        mascot_oval(ex,ez-.04,eh,.91,.44,1.53,"tex_eye_socket")
        mascot_oval(ex-side*.08,ez+.27,eh-.04,.65,.37,1.19 if side<0 else 1.28,"tex_ivory")
        pupil_x=ex-side*.16-.12
        pupil_h=eh-.23
        mascot_oval(pupil_x,ez+.57,pupil_h,.34,.128,.61,"tex_iris")
        mascot_oval(pupil_x-.008,ez+.674,pupil_h-.025,.179,.047,.38,"tex_eye_socket")
        mascot_oval(pupil_x-.08,ez+.713,pupil_h+.092,.077,.020,.138,"white",10)
        brow=[(ex+side*.87,eh+.86),(ex+side*.26,eh+.91),(ex-side*.63,eh+.70)]
        for a,b in zip(brow,brow[1:]):
            beam((a[0],front(*a,.14),a[1]),(b[0],front(*b,.16),b[1]),
                 .16 if side<0 else .20,"tex_hair",7,end_radius=.13)
        mascot_oval(.53+side*2.78, .10,30.34,.42,.41,1.43,"tex_enamel_shadow")
        mascot_oval(.53+side*2.78, .39,30.34,.25,.15,.87,"tex_enamel")
        mascot_oval(.45+side*1.81,front(.45+side*1.81,29.84),29.84,.181,.026,.23,"tex_blush")

    mascot_loft([(29.89,.47,2.48,.55,.41),(30.01,.44,2.72,.68,.58),
                 (30.26,.39,2.87,.65,.77),(30.71,.47,2.61,.47,.62),
                 (31.30,.50,2.43,.30,.38),(31.76,.54,2.34,.22,.26)],"tex_enamel",16)
    for side in (-1,1):
        mascot_oval(.39+side*.41,3.075,30.02,.125,.083,.14,"tex_enamel_shadow",10)

    # A molded open smile with its own gum silhouette and individually shaped teeth.
    def lips(t):
        middle=28.92 + .80*t*t + .17*t
        inset=max(0.0,1.0-t*t)
        return middle+.42*inset, middle-.38*inset

    for material,extra,depth in (("tex_lip",.135,.15),("tex_eye_socket",0,.20)):
        upper,lower=[],[]
        for i in range(15):
            t=(-1+2*i/14)*.982
            x=.29+t*(2.02+extra*.7)
            hi,lo=lips(t)
            upper.append((x,front(x,hi+extra,depth),hi+extra))
            lower.append((x,front(x,lo-extra,depth),lo-extra))
        for i in range(14):
            mascot_panel([upper[i],upper[i+1],lower[i+1],lower[i]],material)
    for index in range(9):
        t=(index-4)*.186
        x=.29+t*2.03
        upper,lower=lips(t)
        h=upper-.16
        mascot_tooth(x,front(x,h,.227),h,.190,.257 if index!=7 else .16,"tex_ivory")
        if 0<index<8:
            h=lower+.088
            mascot_tooth(x,front(x,h,.213),h,.163,.15,"tex_ivory_shadow")
    # Thin seams in the painted shell and a pair of aged repair clips.
    for seam in (((-1.94,30.54),(-1.61,30.17),(-1.76,29.91),(-1.58,29.57)),
                 ((2.6,31.65),(2.37,31.43),(2.54,31.06),(2.42,30.72)),
                 ((.88,28.58),(1.08,28.33),(1.42,28.24))):
        for a,b in zip(seam,seam[1:]):
            beam((a[0],front(*a,.06),a[1]),(b[0],front(*b,.07),b[1]),.032,"tex_age",5)
    for x,h in ((-1.80,30.24),(-1.69,29.89)):
        z=front(x,h,.1)
        beam((x-.115,z,h-.061),(x+.109,z,h+.058),.048,"steel",6)
    for side in (-1,1):
        mascot_oval(.68+side*2.26,-.95,32.17,.48,.79,2.4,"tex_hair")


def mascot_hat():
    # Follow one section from the scalp, around the rolled brim and up the
    # crown. Connecting the corresponding rings closes the former air gaps.
    sections = [
        # height, width, depth, side roll, front dip, crown crease, material
        (33.41,2.34,1.94,.03,.11,0,"tex_hat_edge"),
        (33.51,3.27,2.76,.22,.28,0,"tex_hat_edge"),
        (33.77,4.82,3.51,.76,.49,0,"tex_hat_edge"),
        (34.00,5.93,3.97,1.26,.69,0,"tex_hat_edge"),
        (34.16,5.96,4.02,1.29,.69,0,"tex_ivory"),
        (34.15,4.78,3.39,.79,.49,0,"tex_ivory"),
        (34.16,3.19,2.69,.30,.23,0,"tex_ivory"),
        (34.39,2.99,2.38,.12,.11,0,"tex_ivory"),
        (34.54,2.94,2.27,.07,.07,0,"tex_leather"),
        (35.08,2.86,2.17,.06,.05,0,"tex_ivory"),
        (35.76,2.77,2.14,.04,.03,.11,"tex_ivory"),
        (37.12,2.60,1.99,0,0,.43,"tex_ivory"),
        (38.40,2.19,1.66,0,0,.68,"tex_hat_edge"),
        (38.18,1.43,1.04,0,0,.74,"tex_hat_edge"),
        (37.54,.64,.67,0,0,.28,"tex_hat_edge"),
    ]
    sides = 32
    rings = []
    for height,width,depth,curl,dip,crease,_ in sections:
        ring = []
        for i in range(sides):
            a = math.tau*i/sides
            across, forward = math.cos(a), math.sin(a)
            roll = curl*abs(across)**3*(1+.11*across)
            pinch = 1-.10*max(0,forward)*(crease/.68)
            ring.append((.68+across*width*pinch, -.14+forward*depth,
                         height+roll-dip*max(0,forward)-crease*forward**2))
        rings.append(ring)
    mesh(rings[0], [tuple(range(sides))], "tex_hat_edge")
    for row,(first,last) in enumerate(zip(rings,rings[1:])):
        faces = [(i,i+sides,(i+1)%sides+sides,(i+1)%sides) for i in range(sides)]
        mesh(first+last,faces,sections[row][-1])
    mesh(rings[-1], [tuple(reversed(range(sides)))], "tex_hat_edge")
    mascot_star(1.58,2.03,34.78,.26,"gold")


def big_tex_mascot():
    # Sculpted parts in meters above the pedestal, facing the park entrance.
    for side in (-1,1):
        mascot_boot(side)
    mascot_loft([(13.0,0,-.29,3.55,1.91),(14.85,0,-.30,4.22,2.28),
                 (15.55,0,-.27,4.19,2.26)],"tex_denim")
    mascot_loft([(14.76,0,-.21,4.23,2.34),(15.72,.05,-.21,4.17,2.38)],"tex_leather")
    mascot_oval(0,2.17,15.32,1.31,.24,1.18,"gold")
    mascot_oval(0,2.36,15.32,1.05,.093,.90,"tex_hat_edge")
    mascot_star(0,2.468,15.34,.42,"gold")
    mascot_loft([(15.60,.07,-.24,3.97,2.12),(17.08,.11,-.37,4.05,2.44),
                 (19.22,.19,-.32,4.50,2.62),(21.88,.19,-.22,4.84,2.73),
                 (23.78,.12,-.10,5.25,2.41),(24.73,.03,-.18,5.26,2.19),
                 (25.38,.04,-.20,4.43,1.90),(25.91,.16,-.19,2.07,1.51)],
                "tex_shirt",24,lambda row,i:
                "tex_shirt_dark" if (row in (1,4) and i%4<2) or i in (2,9,17,20)
                else "tex_shirt_light" if row in (2,5) and i%4==1 else "tex_shirt")
    for x in (-2.52,2.47):
        mascot_panel([(x-.87,2.16,21.34),(x+.77,2.26,21.35),
                      (x+.77,2.42,22.74),(x-.87,2.38,22.74)],"tex_shirt_dark")
        beam((x-.83,2.43,22.71),(x+.78,2.47,22.75),.067,"tex_shirt_light",5)
    # Tapered contrast yoke and piping follow the cut of a Western shirt.
    for side in (-1,1):
        yoke=[(side*1.62,1.68,25.33),(side*4.34,1.28,24.65),
              (side*4.56,1.13,23.53),(side*3.18,1.99,23.98),
              (side*2.67,2.17,23.15),(side*1.68,2.33,24.18)]
        mascot_panel(yoke,"tex_shirt_dark")
        for a,b in zip(yoke[2:5],yoke[3:6]):
            beam(a,b,.058,"tex_hat_edge",5)
    # Folded neckerchief rises from the shirt collar and wraps the neck joint.
    mascot_panel([(-2.54,1.16,25.56),(-.96,1.93,24.48),(-1.70,2.16,22.91),
                  (-3.05,1.55,24.59)],"tex_shirt_light")
    mascot_panel([(2.43,1.25,25.64),(.74,2.03,24.52),(1.65,2.31,23.21),
                  (2.92,1.52,24.86)],"tex_shirt_light")
    mascot_loft([(25.14,.05,-.20,1.87,1.58),(25.85,.08,-.09,1.85,1.56),
                 (26.49,.12,.04,1.78,1.49),(27.00,.15,.24,1.52,1.23)],
                "tex_bandana",14,lambda row,i:
                "tex_leather" if (row==0 and i>7) else "tex_bandana")
    left=(-1.55,1.65,26.14)
    right=(1.52,1.59,26.25)
    knot=(.17,1.89,25.56)
    tip=(.26,2.72,22.96)
    mascot_panel([left,knot,tip,(-.96,2.42,24.11)],"tex_bandana")
    mascot_panel([knot,right,(1.13,2.32,24.64),tip],"tex_wear")
    for a,b in ((left,(-.96,2.42,24.11)),((-.96,2.42,24.11),tip),
                (tip,(1.13,2.32,24.64))):
        beam(a,b,.055,"tex_hat_edge",5)
    mascot_oval(-.16,1.99,25.95,.49,.28,.53,"tex_bandana")
    for z,h in ((2.57,18.18),(2.55,19.76),(2.57,21.19)):
        mascot_oval(.13,z,h,.112,.077,.24,"cream_dark",9)
    mascot_star(-2.64,2.48,22.07,.62,"gold")
    mascot_arm((-4.66,-.15,23.85),(-8.16,.0,22.66),(-11.07,1.73,26.19),-1)
    mascot_arm((4.72,.04,23.30),(8.93,-.09,20.87),(12.26,1.59,20.68),1)
    mascot_loft([(24.95,.06,-.20,1.73,1.39),(26.04,.09,-.09,1.67,1.34),
                 (27.02,.13,.19,1.48,1.25),(27.83,.18,.33,1.37,1.17),
                 (28.37,.22,.43,1.16,1.08)],"tex_enamel_shadow")
    mascot_face()
    mascot_hat()
    # Broad, simple obstruction beneath the sculpture; detailed limbs are overhead.
    box(0,0,0,7.6,4.0,17.5,None,"Solid")


def entrance_and_hub():
    with district("Entrance"):
        gate=ENTRANCE_GATE_Z
        route([(0,545),(0,gate+1)],36,"asphalt",.038)
        route([(0,gate+39),(0,235)],33)
        route([(0,236),(0,125)],45,"paving",.036)
        for side in (-1,1):
            box(side*34,gate+10,0,3.0,35,.83,"cream_dark","Solid")
            box(side*33,gate,0,15,14,16.8,"cream","Solid")
            for i in range(3):
                box(side*33,gate,15+i*1.38,15-i*3.2,14-i*2.7,1.5,"stone","Solid")
            box(side*10.3,gate,0,2.05,4,11.8,"cream","Solid")
            box(side*46,gate,0,11,11,6.3,"stone","Solid")
        box(0,gate,11.32,63.3,5.3,2.8,"maroon","Solid")
        box(0,gate,14.12,61.2,4.6,.78,"stone")
        marker("GateSign",0,gate+3,12.63)
        marker("EntranceSpawn",0,gate+33)
        entrance_market()
    with district("BigTexPlaza"):
        disk(0,202,.044,66,49,"paving_light",36)
        disk(0,200,.057,25,23,"maroon",30)
        disk(0,200,.06,19,17,"paving_dark",28)
        for side in (-1,1):
            for zz in (174,228):
                box(side*36,zz,0,10.2,3.1,.9,"stone","Solid")
                lamp(side*49,zz)
        for xx,zz in ((-50,230),(50,230),(-56,190),(60,192)):
            debris(xx,zz,0,11)
    with district("BigTex"):
        with placement(0,200):
            column(0,0,0,9,1.0,"cream_dark",12,"Solid")
            column(0,0,1.0,7.4,1.1,"cream",12,"Solid")
            column(0,0,2.1,6.1,1.1,"stone",12,"Solid")
        with placement(0,200,3.2):
            big_tex_mascot()
        marker("BigTexFeet",0,200,3.2)
        marker("BigTexCrown",0,200,41.6)
    with district("Refuge"):
        route([(-62,128),(0,125),(61,128)],32)
        route([(-28,67),(-29,43),(-14,36),(18,36),(42,75)],13,"paving_light",.046)
        box(0,94,-.02,97,64,.075,"paving_light")
        deco_hall(0,91,80,48,hub=True)
        box(-42,116,0,10,4,.84,"cream_dark","Solid")
        box(42,116,0,10,4,.84,"cream_dark","Solid")


def esplanade():
    with district("WestApproach"):
        route(WEST_APPROACH,24)
        disk(-205,131,.044,24,24,"paving_light")
        truck(-211,116,-12,"gold","crate")
        cart(-251,126,-12,"teal")
        for x,z in ((-90,116),(-158,164),(-278,92)):
            lamp(x,z)
    with district("EsplanadeLower"):
        box(-494,205,-.025,344,219,.075,"paving")
        box(-497,216,-.02,154,176,.075,"paving_light")
        pool(-480,217,.07,29,131)
        deco_hall(-565,224,64,73)
        for i in range(5):
            kiosk(-405+i*10,213+7*(i%2),y=0,angle=-90+7*i,
                  color=("red","teal","gold","maroon","red")[i],style=i%3,damaged=i%2==0)
        truck(-412,282,-36,"maroon","bbq")
        for x,z in ((-447,150),(-446,267),(-535,187),(-520,278)):
            lamp(x,z)
        for x,z in ((-440,168),(-460,281),(-551,280),(-388,237)):
            debris(x,z,0,14)
    with district("EsplanadeNorth"):
        # Join the south plaza at its exact pavement edge (z = 95.5).
        polygon([(-666,-33),(-439,-33),(-439,95.5),(-666,95.5)],
                ESPLANADE_GRADE,"paving")
        deco_hall(-567,32,72,74,ESPLANADE_GRADE)
        pool(-489,52,ESPLANADE_GRADE,19,63)
        for i in range(12):
            zz=104-i*12
            kiosk(-652,zz,angle=-90,color="maroon" if i%3 else "red",
                  damaged=i%4!=1,style=1,y=ESPLANADE_GRADE)
        for x,z in ((-467,75),(-450,20),(-603,85),(-389,113)):
            lamp(x,z,ESPLANADE_GRADE)
    with district("EsplanadeConnections"):
        route([(-321,113),(-345,116),(-369,119),(-395,123)],18,"paving_light",.057)
        route([(-440,43),(-414,43),(-408,73),(-407,107),(-392,115)],9,"paving",.052)
        route([(-638,-33),(-638,-56)],12,"paving",ESPLANADE_GRADE)
        route([(-504,-33),(-504,-52)],9,"paving",ESPLANADE_GRADE)
        route([(-633,135),(-632,153),(-629,180),(-628,251),(-611,290)],9,"paving_light",.059)
        route([(-321,118),(-311,133),(-326,150),(-347,158),(-366,157)],
              13,"paving",.051)
    with district("WaterService"):
        box(-581,-110,-.03,158,103,.077,"dust")
        route([(-443,1),(-440,-36),(-465,-77),(-526,-93)],17,"paving_dark")
        route([(-630,-53),(-635,-98),(-605,-133)],18,"dirt",.052)
        fence([(-654,-86),(-654,-153),(-515,-153),(-515,-139)],3.4)
        pump(-575,-116)
        column(-565,-109,.05,.32,1.6,"red",10,"Solid")
        beam((-565.62,-109,1.22),(-564.38,-109,1.22),.21,"red",8)
        for i in range(6):
            food_box(-591+i*.92,-114,.05)
        marker("WaterObjective",-575,-111,2.05)
        debris(-632,-111,0,14)
        debris(-549,-138,0,9)


def livestock():
    with district("StockApproach"):
        route(STOCK_APPROACH,23)
        disk(-121,-161,.05,25,17,"paving_light")
        kiosk(-118,-166,150,"maroon",2,True)
        truck(-172,-225,-12,"cream","crate")
        for x,z in ((-53,2),(-146,-85),(-205,-215)):
            lamp(x,z)
    with district("Livestock"):
        box(-306,-443,-.035,443,310,.077,"dust")
        route([(-232,-292),(-232,-360),(-328,-381),(-328,-466),(-277,-536),
               (-145,-536),(-124,-476),(-124,-365),(-182,-329),(-232,-292)],18,"dirt",.055)
        for x,z,w,d,damaged in ((-380,-400,49,76,False),(-291,-403,52,83,False),
                                 (-190,-414,54,89,True)):
            barn(x,z,w,d,damaged)
        fence([(-266,-288),(-523,-288),(-523,-588),(-86,-588),(-86,-288),(-198,-288)],3.4)
        for i in range(3):
            xx=-361+i*45
            if i==2:
                # Both ends of the eastern sorting pen open to the service
                # aisles. The gap is offset from the trough and the hay.
                fence([(xx+3,-524),(xx-20,-524),(xx-20,-492),(xx+3,-492)],1.95,"wood",6)
                fence([(xx+13,-492),(xx+20,-492),(xx+20,-524),(xx+13,-524)],1.95,"wood",6)
                for zz in (-524,-492):
                    for dx in (3,13):
                        box(xx+dx,zz,.04,.28,.28,2.22,"wood","Solid")
            else:
                fence([(xx-20,-524),(xx-20,-492),(xx+20,-492),(xx+20,-524),
                       (xx-20,-524)],1.95,"wood",6)
            box(xx,-516,.04,4.9,1.65,.86,"wood_dark","Solid")
            for j in range(3):
                box(xx-11+j*2.6,-505,.05,2.1,1.6,1.35,"gold","Solid")
        # Open-sided judging ring with a broken roof and stepped viewing benches.
        with placement(-442,-513):
            box(0,0,-.016,121,83,.093,"dirt")
            fence([(-44,-30),(-44,29),(29,29)],1.65,"wood")
            fence([(40,29),(44,29),(44,-30),(-44,-30)],1.65,"wood")
            for sx in (-1,1):
                for zz in range(-35,38,14):
                    box(sx*57,zz,0,.74,.75,12.03,"steel","Solid")
                for i in range(4):
                    box(sx*(48+i*2.34),0,.05,2.2,62,.49+i*.53,"wood","Solid")
            gable(0,0,12.05,119,81,12,6.3,"brick","roof",True)
        pump(-139,-533)
        marker("PowerObjective",-139,-528,2.05)
        for xx in (-166,-148,-130):
            box(xx,-562,0,1.3,1.3,5.9,"wood_dark","Solid")
        box(-147,-562,6,56,14,.38,"maroon","Solid")
        truck(-253,-321,0,"cream","crate")
        cart(-187,-316,-24,"red")
        for xx,zz in ((-187,-316),(-112,-471),(-342,-340),(-495,-352)):
            debris(xx,zz,0,13)


def ferris(x,z):
    with placement(x,z):
        box(0,0,0,54,25,.86,"cream_dark","Solid")
        r, high = 22,30
        for side in (-1,1):
            for foot in (-1,1):
                beam((foot*12,side*8,.86),(0,side*3,high),.83,"roof_blue",7,"Solid")
            for i in range(20):
                a=i*math.tau/20
                b=(i+1)*math.tau/20
                start=(r*math.cos(a),side*2,high+r*math.sin(a))
                end=(r*math.cos(b),side*2,high+r*math.sin(b))
                beam(start,end,.31,"blue",6)
                beam((0,side*2,high),start,.16,"steel",6)
                if side<0:
                    xx,_,yy=start
                    box(xx,0,yy-2.75,3.2,3.2,2.37,"maroon" if i%2 else "blue")
                    box(xx,0,yy-.34,3.68,3.57,.34,"cream")
        beam((0,-5,high),(0,5,high),2.95,"gold",12)
        fence([(-27,-14),(-27,14),(27,14),(27,-14)],2.2)


def carousel(x,z,r=13):
    with placement(x,z):
        column(0,0,0,r,.53,"stone",24,"Solid")
        column(0,0,.52,1.34,8.56,"maroon",12,"Solid")
        for i in range(12):
            a=i*math.tau/12
            b=(i+1)*math.tau/12
            panel_slab([(0,0,10.65),(r*math.cos(a),r*math.sin(a),7.75),
                        (r*math.cos(b),r*math.sin(b),7.75)],.11,
                       "maroon" if i%2 else "white")
            xx,zz=math.cos(a)*r*.72,math.sin(a)*r*.72
            column(xx,zz,.57,.09,7.36,"gold",6)
            gem(xx,zz,2.13,2.34,1.52,1.76,"cream" if i%2 else "teal")


def midway():
    with district("MidwayApproach"):
        route(MIDWAY_APPROACH,24)
        disk(246,127,.043,25,24,"paving_light")
        truck(240,114,-12,"cream","crate")
        cart(297,132,14,"teal")
        for x,z in ((130,171),(212,169),(323,121)):
            lamp(x,z)
    with district("MidwayRides"):
        disk(430,212,.036,112,111,"paving",36)
        route([(362,147),(430,147),(487,189),(481,257),(425,280),(372,224),(362,147)],
              19,"paving_light",.048)
        ferris(427,207)
        carousel(490,285)
        carousel(493,147,9)
        for i,(x,z) in enumerate(((380,254),(382,171),(443,281),(464,112),(508,217),(532,245))):
            kiosk(x,z,i*33,("maroon","gold","red","blue","red","teal")[i],i%3,i%2==0)
        cart(457,255,-40,"maroon")
        debris(407,263,0,15)
    with district("MidwayFood"):
        polygon([(501,112),(577,63),(673,66),(738,126),(740,217),
                 (707,284),(665,316),(704,371),(663,398),(551,398),
                 (508,364),(519,302),(487,266)],.032,"paving_dark")
        route([(483,123),(583,84),(666,88),(715,140),(707,218),(665,289),
               (561,328),(474,304)],55,"paving")
        route([(582,45),(678,50),(741,113),(757,184),(733,259),(676,313)],17,"paving_dark")
        for i,(x,z,angle) in enumerate(((566,99,-20),(600,106,4),(625,99,8),(652,110,23),
                                      (679,126,44),(713,152,87),(713,178,89),(699,216,112),
                                      (681,243,111),(661,269,137),(611,282,151),(553,303,155),
                                      (607,150,190),(657,175,240))):
            kiosk(x,z,angle,("red","maroon","teal","gold","brick")[i%5],i%3,i%4!=1)
        for x,z,angle in ((620,179,0),(634,223,41),(568,244,63),(725,210,72),(576,130,169)):
            cart(x,z,angle,"red" if x%2 else "teal")
        box(729,127,0,7.5,6.9,4.6,"green","Solid")
        box(729,123.47,1.12,3.1,.078,1.71,"iron")
        box(729.00,122.27,1.22,1.6,.87,.14,"cream","Solid")
        box(728.85,121.96,1.36,.36,.36,.77,"black")
        beam((728.91,121.95,2.1),(729,122,2.84),.041,"steel",5)
        marker("RadioObjective",729,120.7,2.05)
        fence([(556,49),(680,45),(747,102),(773,157),(762,264),(713,304)],
              2.55,"steel",8)
        disk(601,355,.042,106,47,"paving_light",30)
        for x,z,angle,color,sign in ((563,357,13,"maroon","bbq"),(625,380,160,"teal","crate"),
                                    (672,350,198,"green","crate"),(597,315,15,"blue","lemon")):
            truck(x,z,angle,color,sign)
        for x,z in ((583,338),(605,346),(630,349),(648,329),(627,365)):
            box(x,z,.69,4.6,1.25,.16,"wood","Solid")
            for dx in (-1.6,1.6):
                box(x+dx,z,.04,.16,1.31,.68,"wood_dark")
            for side in (-1,1):
                park_bench(x,z+side*1.19,.053,4.8,.41,.557)
        for x,z in ((520,153),(590,82),(696,115),(724,246),(697,342),(531,334),(603,395)):
            lamp(x,z)
        for x,z in ((639,185),(678,231),(537,327),(669,331),(702,126),(580,275)):
            debris(x,z,0,15)

def ellipse(cx,cz,rx,rz,angle):
    return (cx+rx*math.cos(angle),cz+rz*math.sin(angle))


def stadium():
    cx,cz,rx,rz=497,-444,168,120
    n=64
    gate_low,gate_high=21,24
    gate_a=(gate_low+gate_high)*math.pi/n
    gx,gz=ellipse(cx,cz,rx,rz,gate_a)
    tangent=math.atan2(rx*math.sin(gate_a),-rz*math.cos(gate_a))
    approach=[(42,75),(100,10),(179,-90),(253,-180),(324,-266),(gx,gz)]
    occupied_rows={section:3+(j*7)%12 for j,section in enumerate(
        (1,4,7,10,13,17,19,26,29,34,37,41,45,49,53,57,61))}
    with district("CottonBowlApproach"):
        route(approach,47,"paving")
        # Low rails and carts frame the approach without crossing it.
        for side in (-1,1):
            pts=[(x+side*18,z+side*13) for x,z in approach]
            fence(pts[1:-1],1.36,"steel",12,False)
            for i,(x,z) in enumerate(pts[1:-1]):
                lamp(x+side*4,z+side*4)
                kiosk(x+side*7,z+side*7,side*82,("maroon","gold","teal")[i%3],
                      i%3,i%2==0)
        truck(180,-56,12,"maroon","bbq")
    with district("CottonBowlExterior"):
        disk(cx,cz,.037,rx+24,rz+24,"paving",72)
        for i in range(n):
            a,b=i*math.tau/n,(i+1)*math.tau/n
            outside_a,outside_b=ellipse(cx,cz,rx,rz,a),ellipse(cx,cz,rx,rz,b)
            inner_a,inner_b=ellipse(cx,cz,rx-3,rz-3,a),ellipse(cx,cz,rx-3,rz-3,b)
            if not gate_low <= i < gate_high:
                points=[outside_a,outside_b,inner_b,inner_a]
                prism(points,0,14,"cream","Solid")
                mx,mz=ellipse(cx,cz,rx+.65,rz+.65,a)
                box(mx,mz,.04,2.38,2.52,15.2,"stone","Solid")
                mx,mz=ellipse(cx,cz,rx+.07,rz+.07,(a+b)*.5)
                faded="cream_dark" if i%3==0 else "glass"
                beam((mx,mz,6.3),(mx,mz,10.65),1.3,faded,4)
            points=[ellipse(cx,cz,rx+1.35,rz+1.35,a),
                    ellipse(cx,cz,rx+1.35,rz+1.35,b),
                    ellipse(cx,cz,rx-3,rz-3,b),ellipse(cx,cz,rx-3,rz-3,a)]
            prism(points,14.0,15.75,"stone","Solid")
        heading=90-math.degrees(tangent)
        with placement(gx,gz,0,heading):
            for side in (-1,1):
                box(side*23.4,.4,0,4.7,6.6,19.2,"cream","Solid")
                box(side*23.4,.4,18.5,5.5,7.2,.84,"stone")
            box(0,0,12.1,46.5,5.5,4.75,"stone","Solid")
            # Animated Godot gate grows from this marker; +Z faces the forecourt.
            marker("StadiumGate",0,1.2,0)
            marker("StadiumSign",0,3.15,15)
        for a in (.15,1.87,3.46,5.13):
            xx,zz=ellipse(cx,cz,rx-1,rz-1,a)
            for k in (-1,1):
                beam((xx+k*1.7,zz,14),(xx+k*1.2,zz,35),.33,"steel",6)
            for j in range(6):
                beam((xx-1.7,zz,15.5+j*3.1),(xx+1.7,zz,18.4+j*3.1),.18,"steel",5)
            box(xx,zz,34.3,9.0,.79,4.7,"iron")
            for row in range(3):
                for col in range(7):
                    box(xx-3.69+col*1.23,zz+.46,34.65+row*1.34,
                        .95,.18,.96,"white")
    with district("CottonBowlBowl"):
        box(cx,cz,.018,140,81,.045,"lawn")
        for i in range(12):
            xx=cx-64+i*11.5
            box(xx,cz,.065,11.49,78.3,.014,"lawn_light" if i%2 else "lawn")
            box(xx-5.75,cz,.08,.27,78.3,.011,"chalk")
            for dz in (-11,11):
                box(xx-5.8,cz+dz,.078,.41,2.1,.016,"chalk")
        for zz in (cz-39.25,cz+39.25):
            box(cx,zz,.071,140,.26,.02,"chalk")
        for side in (-1,1):
            xx=cx+side*64
            beam((xx,cz,0),(xx,cz,6.65),.23,"gold",8)
            beam((xx,cz-4.7,6.65),(xx,cz+4.7,6.65),.18,"gold",8)
            for zz in (-4.7,4.7):
                beam((xx,cz+zz,6.65),(xx,cz+zz,12),.18,"gold",8)
        # Wide inner ring is a continuous accessible passage. Rows leave
        # a four-section service tunnel in the southwest.
        for i in range(n):
            if gate_low-1 <= i <= gate_high:
                continue
            a,b=i*math.tau/n,(i+1)*math.tau/n
            for row in range(17):
                ri,ro=1.9*row,1.9*(row+1)
                points=[ellipse(cx,cz,rx-44+ri,rz-40+ri,a),
                        ellipse(cx,cz,rx-44+ri,rz-40+ri,b),
                        ellipse(cx,cz,rx-44+ro,rz-40+ro,b),
                        ellipse(cx,cz,rx-44+ro,rz-40+ro,a)]
                top=1.10+row*.66
                prism(points,top-.67,top,
                      "paving_dark" if i%8==0 else ("seat" if row%3 else "seat_light"))
                polygon(points,top,None,"PaintWalk")
                if i%8 and occupied_rows.get(i)!=row:
                    # Narrow alternating row backs break up the solid tiers.
                    for seat in (0.17,0.39,0.61,0.83):
                        sa=a+(b-a)*(seat-.081)
                        sb=a+(b-a)*(seat+.081)
                        pa=ellipse(cx,cz,rx-43+ri,rz-39+ri,sa)
                        pb=ellipse(cx,cz,rx-43+ri,rz-39+ri,sb)
                        beam((*pa,top+.23),(*pb,top+.23),.21,
                             "maroon" if row%3==0 else "seat_light",4)
            slope=[ellipse(cx,cz,rx-45,rz-41,a),ellipse(cx,cz,rx-45,rz-41,b),
                   ellipse(cx,cz,rx-11.6,rz-7.6,b),ellipse(cx,cz,rx-11.6,rz-7.6,a)]
            polygon(slope,[.31,.31,11.86,11.86],None,"Walk")
            # Keep the proxy surface slightly below the tenth-step average.
            # Collision-only geometry is stripped from the rendered project.
            if i%8==0:
                entry=[ellipse(cx,cz,rx-49,rz-45,a),ellipse(cx,cz,rx-49,rz-45,b),
                       slope[1],slope[0]]
                polygon(entry,[.047,.047,.31,.31],"paving_dark","Walk")
                polygon(entry,[.047,.047,.31,.31],None,"PaintWalk")
    with district("CottonBowlFieldAftermath"):
        backup=random.Random(30167)
        positions=[]
        for i in range(34):
            xx,zz=cx+RNG.uniform(-60,60),cz+RNG.uniform(-34,34)
            heading=RNG.uniform(0,360)
            while any(math.hypot(xx-px,zz-pz)<4.9 for px,pz in positions):
                xx,zz=cx+backup.uniform(-59,59),cz+backup.uniform(-34,34)
            positions.append((xx,zz))
            fallen_guest(xx,zz,.079,heading,(0,9,2,10,4,5)[i%6],13101+i*31)
    with district("CottonBowlSeatsAftermath"):
        seating_rng=random.Random(30542)
        for i,(section,row) in enumerate(occupied_rows.items()):
            rad_x,rad_z=rx-44+(row+.5)*1.9,rz-40+(row+.5)*1.9
            a=(section+seating_rng.uniform(.38,.60))*math.tau/n
            xx,zz=ellipse(cx,cz,rad_x,rad_z,a)
            heading=math.degrees(math.atan2(rad_x*math.sin(a),rad_z*math.cos(a)))
            fallen_guest(xx,zz,1.10+row*.66,heading,(0,10,6)[i%3],13200+i*17,seat=True)
        # Retain the scenery generator's existing sequence after the stadium.
        for _ in range(15):
            RNG.randrange(2,12)
            RNG.randrange(9)
    # Set the concessions in the concourse beside the tunnel's exit. The
    # service gate and the path straight through it need the full clearance.
    concessions_offset = (45, -29)
    with district("CottonBowlConcessions"), placement(*concessions_offset):
        kiosk(400,-355,-29,"maroon",0,True,menu=0)
        kiosk(432,-355,20,"maroon",1,True,menu=9)
        cart(415,-369,18,"maroon",menu=0)
        cart(450,-359,-15,"teal",menu=9)
        # Open concourse canopy with art-deco piers frames the view to the field.
        box(403,-351,6.9,22,16.3,0.63,"cream_dark","Solid")
        box(403,-359,7.08,22,.54,1.35,"stone")
        box(403,-342.8,7.08,22,.54,1.35,"stone")
        for xx in (392.7,413.4):
            for zz in (-358.2,-343.3):
                box(xx,zz,0,1.48,1.48,6.92,"cream","Solid")
                box(xx,zz,5.8,1.82,1.82,.88,"stone")
        marker("HotDogSign",402,-342.48,7.82)
        marker("BeerSign",432,-351.60,4.48)
        for x,z,tag in ((400,-350,"StadiumHotDogs"),(432,-350,"StadiumDrinks"),
                        (450,-355,"StadiumCart")):
            box(x,z,.05,2.28,1.4,1.16,"maroon","Solid")
            box(x,z,.96,2.36,1.49,.24,"white")
            for i in range(3):
                food_box(x-1.62,z-1.25+i*.54,.05,"brick")
            marker(tag,x,z+1.4,1.93)
        for x,z in ((426,-361),(454,-371)):
            column(x,z,0,.67,1.04,"wood_dark",10)
            for h in (.21,.76):
                column(x,z,h,.69,.083,"iron",10)
        box(447,-356,.71,1.13,.7,.14,"wood_dark")
        for i in range(4):
            column(446.66+.195*i,-356.10,.85,.077,.24,"white",8)
        for i in range(3):
            beam((399.14+i*.44,-353,1.50),(399.47+i*.44,-353,1.50),.095,"brick_dark",8)
        debris(413,-358,0,16)
        debris(450,-356,0,13)
    marker("StadiumExit",gx-74*math.cos(gate_a),gz-65*math.sin(gate_a),2.02)
    with district("CottonBowlConcourseAftermath"), placement(*concessions_offset):
        for i,(x,z,heading,menu) in enumerate((
                (409,-355,147,0),(449,-372,51,9),(423,-364,83,2),(397,-347,-74,10),
                (438,-351,-27,9),(415,-379,122,0),(461,-364,57,2))):
            fallen_guest(x,z,.008,heading,menu,13400+i*29)


def prism(points,low,high,color,collision=None):
    # Input points are ordered in XZ. Derive a consistently oriented hull.
    area=sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(points,points[1:]+points[:1]))
    if area < 0:
        points=list(reversed(points))
    n=len(points)
    vertices=[(*p,low) for p in points]+[(*p,high) for p in points]
    faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
    faces.extend((i,i+n,(i+1)%n+n,(i+1)%n) for i in range(n))
    mesh(vertices,faces,color,collision)


def crate_cladding(width, depth, height, variant):
    oak = ("shipping_oak", "shipping_oak_dark", "shipping_oak_worn")
    for side in (-1, 1):
        for row in range(6):
            level = .18 + row * (height-.21)/6
            plank = (height-.21)/6-.018
            box(0,side*(depth/2-.06),level,width-.16,.12,plank,oak[(row+side+variant)%3])
            box(side*(width/2-.058),0,level,.12,depth-.12,plank,oak[(row*2+side+variant)%3])
        for end in (-1, 1):
            xx, zz = side*(width/2-.13), end*(depth/2-.12)
            box(xx,zz,.12,.225,.22,height-.09,"shipping_oak_dark")
            for level in (.37, height-.31):
                box(xx,zz+end*.12,level,.23,.032,.24,"iron")
                box(xx,zz+end*.145,level+.083,.051,.025,.051,"steel")
        beam((-width*.39,side*depth*.502,.28),(width*.39,side*depth*.502,height-.20),
             .105,"shipping_oak_worn",4)
        box(side*width*.5,0,1.27,.026,.43,.18,"shipping_tannin")
        box(side*width*.505,0,1.405,.03,.47,.068,"shipping_oak_worn")
    for runner in (-1, 0, 1):
        box(runner*width*.36,0,-.013,.244,depth,.20,"shipping_tannin")


def shipping_crate(tag, variant):
    width,depth,height = 3.85+.17*variant,2.98,2.41+.13*variant
    with district("AmbushCrateBody_"+tag):
        with paint_mesh():
            crate_cladding(width,depth,height,variant)
    with district("AmbushCrateLid_"+tag):
        with paint_mesh():
            box(0,0,height-.02,width+.10,depth+.12,.18,"shipping_tannin")
            for i in range(7):
                box((i-3)*width/7,0,height+.15,width/7-.021,depth+.08,.091,
                    ("shipping_oak","shipping_oak_worn","shipping_oak_dark")[(i+variant)%3])
            for side in (-1,1):
                box(0,side*depth*.33,height+.239,width+.089,.17,.098,"shipping_oak_dark")
            for side in (-1,1):
                box(side*width*.25,depth*.50,height+.018,.24,.084,.19,"iron")
    marker("AmbushLidPivot_"+tag,0,-depth*.5,height+.15)
    marker("AmbushInterior_"+tag,0,0,.20)
    marker("AmbushExit_"+tag,0,depth*.5+2.25,0)


def beer_barrel(tag, variant):
    height, radius = 2.88, 1.38+variant*.05
    rings = ((.04,.83),(.21,.89),(.72,.98),(1.44,1.0),(2.16,.97),(2.67,.89),(2.88,.82))
    staves = 16
    with district("AmbushBarrelBody_"+tag):
        with paint_mesh():
            for index in range(staves):
                angles = [(index+d)*math.tau/staves for d in (.025,.975)]
                pts = [(radius*r*math.cos(a),radius*r*math.sin(a),y*height/2.88)
                       for y,r in rings for a in angles]
                mesh(pts,[(i,i+2,i+3,i+1) for i in range(0,len(pts)-2,2)],
                     ("shipping_oak","shipping_oak_dark","shipping_oak_worn")[(index*7+variant)%3])
            # A dark backing closes the staves and leaves their shallow seams visible.
            food_rings(0,0,0,[(y,radius*r-.029,radius*r-.029) for y,r in rings],
                       "shipping_tannin",staves,cap=False)
            for y,r in ((.19,.892),(.66,.973),(2.10,.986),(2.65,.90)):
                rr=radius*r
                food_rings(0,0,y,[(level,ring,ring) for level,ring in
                           ((0,rr),(.025,rr+.046),(.125,rr+.046),(.149,rr-.013))],
                           "iron",staves,cap=False,bottom=False)
                for side in (-1,1):
                    beam((side*.34,rr*.95,y+.077),(side*.34,rr*.985+.057,y+.077),
                         .037,"steel",6)
            beam((0,1.02,.43),(0,1.36,.43),.107,"gold",9)
            beam((0,1.36,.43),(0,1.43,.29),.091,"iron",8)
            beam((0,1.30,.46),(0,1.30,.66),.043,"steel",6)
            beam((-.16,1.30,.66),(.16,1.30,.66),.044,"shipping_oak_dark",7)
    with district("AmbushBarrelLid_"+tag):
        with paint_mesh():
            lid_radius = radius*.83
            column(0,0,height-.095,lid_radius,.15,"shipping_oak_dark",staves)
            for i in range(-3,4):
                xx=i*lid_radius*.245
                length=2*math.sqrt((lid_radius-.06)**2-(abs(xx)+lid_radius*.115)**2)
                box(xx,0,height+.052,lid_radius*.229,length,.062,
                    ("shipping_oak","shipping_oak_worn","shipping_oak_dark")[(i+variant)%3])
            food_rings(0,0,height-.017,[(level,ring,ring) for level,ring in
                       ((.0,lid_radius+.033),(.079,lid_radius+.033),
                        (.102,lid_radius-.041),(.005,lid_radius-.041),(.0,lid_radius+.033))],
                       "iron",staves,cap=False,bottom=False)
    marker("AmbushLidPivot_"+tag,0,-radius*.82,height)
    marker("AmbushInterior_"+tag,0,0,.08)
    marker("AmbushExit_"+tag,0,radius+2.25,0)


def clear_crosswalk(x,z,margin):
    for _,path,width in CROSS_DISTRICT_PATHS:
        for (ax,az),(bx,bz) in zip(path,path[1:]):
            dx,dz = bx-ax,bz-az
            progress = max(0,min(1,((x-ax)*dx+(z-az)*dz)/(dx*dx+dz*dz)))
            if math.hypot(x-ax-progress*dx,z-az-progress*dz) < width/2+margin:
                return True
    return False


def mission_area_walks():
    for index,(name,path,width) in enumerate(MISSION_WALKS):
        color = "paving_light" if name.startswith("Midway") else "paving_dark"
        if name.startswith("Stock"):
            color = "dirt"
        with district(name):
            route(path,width,color,.103+index*.001)
            for i,(x,z) in enumerate(path):
                marker(f"{name}Waypoint{i:02}",x,z)


def cross_district_walks():
    for route_index,(name,path,width) in enumerate(CROSS_DISTRICT_PATHS):
        with district(name):
            route(path,width,"paving_light",.067+route_index*.007)
            for i,(x,z) in enumerate(path):
                marker(f"{name}Waypoint{i:02}",x,z)
            for i,((ax,az),(bx,bz)) in enumerate(zip(path,path[1:])):
                dx,dz=bx-ax,bz-az
                length=math.hypot(dx,dz)
                if length<45:
                    continue
                heading=math.degrees(math.atan2(dz,dx))
                count=max(1,round(length/37))
                for j in range(count):
                    phase=(j+.5)/count
                    side=(-1 if (j+i+route_index)%2 else 1)
                    offset=side*(width/2+8.8)
                    x,z=ax+dx*phase-dz/length*offset,az+dz*phase+dx/length*offset
                    if clear_crosswalk(x,z,4.0):
                        continue
                    seed=310+route_index*24+i*3+j
                    angle=heading+(180 if side>0 else 0)
                    if route_index>=3:
                        patio_cluster(x,z,.014,angle,"teal" if route_index==3 else "maroon",
                                      seed,True,11 if (i+j)%2 else None)
                        planting_bed(x-dz/length*side*10,z+dx/length*side*10,
                                     .015,5.7,4.4,seed+9600,1.08)
                    elif (i+j)%3:
                        market_side_pocket(x,z,.014,angle,seed)
                    else:
                        patio_cluster(x,z,.014,angle,"maroon" if route_index==1 else "teal",
                                      seed,True,(5,9,10)[route_index])
                    lamp(x+dz/length*side*2.9,z-dx/length*side*2.9,h=6.1)


def place_ambush_props():
    # These are closed scenery props. The interior and clear exit are authoring anchors.
    for tag,kind,x,z,y,heading in (
            ("EntryLoading","crate",-19,402,.035,-32),
            ("ExhibitLower","crate",-482,299,.050,19),
            ("ExhibitUpper","crate",-635,17,ESPLANADE_GRADE,91),
            ("WaterService","barrel",-543,-103,.045,6),
            ("StockTransfer","crate",-357,-454,.044,30),
            ("StockTack","crate",-205,-466,.044,105),
            ("StockService","barrel",-119,-229,.0,-13),
            ("MidwayDrinks","barrel",610,360,.041,-8),
            ("MidwayReceiving","crate",728,323,.0,-153),
            ("CottonBowlQueue","crate",441,-291,.0,-28),
            ("CottonBowlBeer","barrel",449,-382,.036,-119)):
        with placement(x,z,y,heading):
            if kind=="crate":
                shipping_crate(tag,0 if len(tag)%2 else 1)
            else:
                beer_barrel(tag,0 if len(tag)%2 else 1)


def landscape():
    with district("ParkHorizon"):
        polygon([(-2800,-2800),(2800,-2800),(2800,2800),(-2800,2800)],-.28,"grass")
    with district("ParkGround"):
        # The Godot material supplies nonrepeating grass variation.
        polygon([(-920,-670),(960,-670),(960,670),(-920,670)],0,"grass","Walk")
        route([(-902,-534),(-784,-380),(-778,-233),(-750,-50),(-740,371),
               (-625,485),(-400,530),(885,542),(910,354),(873,77),(865,-285),
               (842,-580),(677,-635),(-748,-627),(-902,-534)],16,"asphalt",.041)
        route([(-811,-626),(-922,-426),(-922,580),(925,580),(925,-630),(-811,-626)],
              18,"asphalt",.039)
        # Long connected space between the fair and the park boundary.
        for x in range(-871,886,22):
            for z in range(-624,556,22):
                if RNG.random()>.35:
                    continue
                if (-676<x<-313 and -170<z<329) or (-529<x<-79 and -597<z<-281):
                    continue
                if ((x-497)/193)**2+((z+444)/149)**2<1 or (x>320 and 38<z<410):
                    continue
                if abs(x)<55 and 67<z<552 or (-320<x<367 and 80<z<177):
                    continue
                if -250<x<18 and -295<z<73 and abs(x-.77*z)>140:
                    continue
                if abs(x+z*.81-94)<42 and -370<z<114:
                    continue
                if abs(z-538)<16 or abs(z+628)<17 or abs(x)>850:
                    continue
                xx,zz,scale=x+RNG.uniform(-4,4),z+RNG.uniform(-4,4),RNG.uniform(1.0,1.62)
                if clear_crosswalk(xx,zz,3.4):
                    # Keep the rest of the park's seeded placements stable.
                    RNG.uniform(6,10)
                    continue
                tree(xx,zz,scale)
        for x,z in ((-128,233),(-183,199),(-263,230),(102,247),(173,264),
                    (136,-205),(244,-164),(357,-227),(80,306),(-140,409)):
            tree(x,z,1.52)


def planting_bed(x,z,y,rx,rz,seed,tree_scale=0.0):
    scatter=random.Random(seed)
    points=[]
    for i in range(20):
        angle=i*math.tau/20
        irregular=scatter.uniform(.89,1.08)
        points.append((x+rx*math.cos(angle)*irregular,z+rz*math.sin(angle)*irregular))
    polygon(points,y+.017,"lawn" if seed%4 else "grass_dark")
    if tree_scale:
        with placement(0,0,y+.018):
            tree(x,z,tree_scale,True)
    for index in range(3):
        angle=index*2.46+seed*.73
        shrub(x+math.cos(angle)*rx*.53,z+math.sin(angle)*rz*.44,y+.022,
              scatter.uniform(.94,1.76),scatter.uniform(.93,1.69),angle)
    for index in range(4):
        angle=seed*.29+index*1.32
        landscape_rock(x+math.cos(angle)*rx*.75,z+math.sin(angle)*rz*.64,y+.021,
                       scatter.uniform(.26,.82),scatter.uniform(.20,.68),angle)
    grass_patch(x,z,y+.027,rx*.86,rz*.86,max(14,round(rx*rz*1.42)),seed*43+167)


def promenade_planting(path,width,seed):
    for segment,(start,end) in enumerate(zip(path,path[1:])):
        dx,dz=end[0]-start[0],end[1]-start[1]
        span=math.hypot(dx,dz)
        edge_x,edge_z=-dz/span,dx/span
        count=max(1,round(span/30))
        for index in range(count):
            t=(index+.5)/count
            for side in (-1,1):
                phase=seed+segment*60+index*2+int(side==1)
                offset=side*(width*.5+24+phase%7)
                x=start[0]+dx*t+edge_x*offset
                z=start[1]+dz*t+edge_z*offset
                planting_bed(x,z,.006,5.1+phase%4,4.0+phase%3,phase,
                             1.2+phase%4*.11 if phase%3 else 0)


def entrance_ground_open(x,z,margin=0.0):
    x=abs(x)
    if x<18.5+margin:
        return False
    if z<255 and (x/68)**2+((z-202)/51)**2<1.04+margin*.02:
        return False
    if 297-margin<z<336+margin and x<32+margin:
        return False
    if 390.2-margin<z<425.8+margin and 32.2-margin<x<35.8+margin:
        return False
    if any(abs(x-pocket_x)<2.5+margin and abs(z-pocket_z)<4.30+margin
           for pocket_x,pocket_z in ENTRANCE_MARKET_POCKETS):
        return False
    return not (390.3-margin<z<405.7+margin and 24.7-margin<x<52.1+margin)


def entrance_understory():
    # Denser on both sides of the gate and along the curb. Wider-spaced
    # bands continue behind the storefronts to the outer rows of trees.
    sections=(
        (19,57,389,439,.56),(57,91,389,439,1.43),
        (19,53,439,495,.86),(53,91,439,495,1.57),
        (21,48,335,389,.83),(48,89,335,389,1.44),
        (33,84,296,335,1.11),(21,85,235,296,1.22),
    )
    for side in (-1,1):
        side_name="East" if side==1 else "West"
        scatter=random.Random(605412+side*31)
        for section,(left,right,start,end,step) in enumerate(sections):
            with district(f"GrassBlades_EntranceUnderstory{side_name}{section}"):
                for ix in range(math.floor((right-left)/step)):
                    for iz in range(math.floor((end-start)/step)):
                        x=side*(left+(ix+scatter.uniform(.16,.84))*step)
                        z=start+(iz+scatter.uniform(.16,.84))*step
                        patch=math.sin(x*.37+z*.24)+.51*math.cos(x*.28-z*.41)
                        if scatter.random()> .97+patch*.055 or not entrance_ground_open(x,z,.25):
                            continue
                        scale=scatter.uniform(.47,.90) if section==0 else scatter.uniform(.60,1.08)
                        grass_tuft(x,z,.016,scatter,scale,compact=True)

        scatter.seed(84221+side*31)
        with district("EntranceWoodlandFloor"):
            for index,(x,z) in enumerate(((23,432),(26,422),(29,406),(38,421),(45,414),
                   (52,431),(61,419),(72,407),(83,426),(48,451),(37,462),(62,469),
                   (28,449),(25,481),(21,384),(37,373),(54,362),(67,348),(75,369),
                   (45,318),(63,306),(71,289),(41,289),(31,271),(53,251),(73,237))):
                center=side*x
                landscape_rock(center,z,.009,scatter.uniform(.48,1.07),
                               scatter.uniform(.28,.66),scatter.uniform(0,math.tau))
                landscape_rock(center+side*.84,z+.63,.006,.29,.18,index*.72)
                if index%3!=1:
                    shrub(center+side*.71,z+1.22,.03,1.06+(index%3)*.19,.74+index%4*.12,index*.95)
                for piece in range(19):
                    px=center+scatter.uniform(-2.22,2.22)
                    pz=z+scatter.uniform(-1.55,1.77)
                    if not entrance_ground_open(px,pz,.04):
                        continue
                    spin=scatter.uniform(0,math.tau)
                    sx,sz=math.cos(spin),math.sin(spin)
                    length=scatter.uniform(.056,.17)
                    polygon([(px-sx*length,pz-sz*length),
                             (px-sz*length*.45,pz+sx*length*.45),
                             (px+sx*length,pz+sz*length),
                             (px+sz*length*.41,pz-sx*length*.41)],
                            [.011,.022,.027,.015],"leaf_litter" if piece%3 else "leaf_litter_dark")
                with district(f"GrassBlades_EntranceUnderstoryFlowers{side_name}"):
                    for flower in range(8+index%7):
                        px=center+side*scatter.uniform(-1.97,1.83)
                        pz=z+scatter.uniform(-1.41,1.65)
                        if entrance_ground_open(px,pz,.22):
                            hue=("wildflower_white","wildflower_gold","wildflower_blue",
                                 "wildflower_white")[(index+flower//5)%4]
                            wildflower(px,pz,scatter,hue)


def entrance_boulders():
    with district("EntranceBoulders"):
        for side in (-1,1):
            for index,(x,z,span,height,spin) in enumerate((
                    (33,434,2.53,1.73,.38),(43,419,2.64,2.10,2.46),
                    (54,406,2.12,1.72,1.59),(64,440,3.30,2.65,.80),
                    (40,461,2.22,1.69,5.70),(74,397,3.08,2.37,2.33),
                    (43,372,2.48,2.00,4.11),(64,332,2.48,1.78,1.36),
                    (50,278,2.04,1.51,3.29))):
                zz=z+(1.7*math.sin(index) if side<0 else 0)
                landscape_rock(side*x,zz,.019,span,height,spin+side,solid=True)
                landscape_rock(side*(x+span*.85),zz+span*.57,.012,span*.40,height*.39,spin-.8)
                landscape_rock(side*(x-span*.62),zz-span*.92,.013,span*.29,height*.25,spin+1.9)


def fair_planting():
    with district("EntrancePlanting"):
        for side in (-1,1):
            for index,(x,z) in enumerate(((31,476),(29,445),(23,414),(35,379),(38,355),
                                         (43,331),(44,301),(36,275),(38,248))):
                planting_bed(side*x,z,.006,5.2,4.25,6100+index*2+int(side==1),
                             (1.48 if z>430 else 1.17) if index%2!=1 else 0)
    with district("EsplanadePlanting"):
        for index,(x,z,y,rx,rz) in enumerate((
                (-618,181,.063,5.0,3.6),(-608,193,.064,4.3,4.5),(-609,222,.063,4.3,5.9),
                (-523,187,.063,5.1,3.5),(-516,195,.063,4.1,4.7),(-513,250,.063,4.1,4.5),
                (-463,286,.063,5.1,3.7),(-389,227,.063,5.1,4.3),(-357,309,.063,5.8,5.8),
                (-658,147,.063,5.4,4.0),(-653,234,.063,5.4,5.1),(-643,306,.063,5.6,5.1),
                (-618,70,ESPLANADE_GRADE,4.8,4.6),(-609,52,ESPLANADE_GRADE,4.8,4.4),
                (-539,-13,ESPLANADE_GRADE,4.7,4.0),(-467,14,ESPLANADE_GRADE,4.0,3.4),
                (-465,75,ESPLANADE_GRADE,5.2,4.0),(-545,-79,.012,9,6))):
            planting_bed(x,z,y,rx,rz,7200+index*17,1.25+index%4*.09 if index%3!=2 else 0)
    with district("RefugePlanting"):
        for index,(x,z) in enumerate(((-56,181),(-63,202),(-54,234),(-66,209),(-32,232),
                                       (36,228),(64,207),(59,184),(67,230),(55,247),
                                       (-66,71),(64,63),(-52,50),(75,58))):
            planting_bed(x,z,.067,5.9,4.5,8200+index*2,1.21 if index%3==0 else 0)
    with district("WestPromenadePlanting"):
        promenade_planting(WEST_APPROACH,24,1040)
    with district("StockPromenadePlanting"):
        promenade_planting(STOCK_APPROACH,23,2070)
        for index,(x,z) in enumerate(((-538,-287),(-494,-278),(-420,-269),(-360,-274),
                                       (-278,-272),(-176,-264),(-125,-272),(-76,-311))):
            planting_bed(x,z,.014,6.8,5.1,8720+index,1.28)
    with district("MidwayPlanting"):
        promenade_planting(MIDWAY_APPROACH,24,3050)
        for index,(x,z) in enumerate(((333,186),(331,222),(343,270),(379,310),(415,330),
                                       (487,345),(515,388),(542,404),(579,412),(648,414),
                                       (706,407),(731,359),(751,310),(781,244),(788,181),
                                       (774,123),(741,85),(702,57),(622,34),(562,40))):
            planting_bed(x,z,.036,7.8,5.3,3900+index,1.38 if index%3!=1 else 0)
    with district("StadiumPlanting"):
        # The straight view from the approach to the Cotton Bowl stays clear.
        promenade_planting([(42,75),(100,10),(179,-90),(253,-180),(324,-266),(411,-296),
                            (504,-316)],47,4000)
        for index,(x,z) in enumerate(((329,-373),(320,-411),(322,-468),(341,-534),
                                        (390,-575),(459,-596),(533,-601),(586,-588),
                                        (637,-562),(698,-514),(715,-464),(711,-414),
                                        (691,-364),(661,-333),(607,-316))):
            planting_bed(x,z,.036,8.1,6.4,4300+index,1.27 if index%4!=1 else 0)
    entrance_understory()
    entrance_boulders()


def material_library():
    materials={}
    for name,code in PALETTE.items():
        mat=bpy.data.materials.get(name) or bpy.data.materials.new(name)
        mat.diffuse_color=rgba(code)
        mat.use_nodes=True
        shader=mat.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value=mat.diffuse_color
        shader.inputs["Roughness"].default_value=.94 if name!="water" else .36
        materials[name]=mat
    return materials


def ground_paint_surface():
    # Reuse visible pavement and turf heights so a ground stain can never
    # float up through a low prop. The exported mesh is hidden in Godot.
    ground_materials={"paving","paving_dark","paving_light","grass","grass_dark","grass_light",
                      "lawn","lawn_light","chalk","dust","dirt","asphalt","stone"}
    vertices,faces,colors=BATCHES["PaintGroundSurface"]
    for name,(points,polys,tints) in BATCHES.items():
        if name.startswith(("Paint","Walk_","Solid_","GrassBlades_")):
            continue
        for face,tint in zip(polys,tints):
            if tint not in ground_materials:
                continue
            surface=[points[i] for i in face]
            if min(p[2] for p in surface)>.20 or max(p[2] for p in surface)<0:
                continue
            area=sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(surface,surface[1:]+surface[:1]))
            if area<=.00001:
                continue
            clipped=[]
            for a,b in zip(surface,surface[1:]+surface[:1]):
                if a[2]<=.20:
                    clipped.append(a)
                if (a[2]<.20<b[2]) or (b[2]<.20<a[2]):
                    t=(.20-a[2])/(b[2]-a[2])
                    clipped.append((a[0]+t*(b[0]-a[0]),a[1]+t*(b[1]-a[1]),.20))
            if len(clipped)<3:
                continue
            start=len(vertices)
            vertices.extend(clipped)
            faces.append(tuple(range(start,start+len(clipped))))
            colors.append("cream")


def export_meadow_sites():
    # Ray-test the dressed map so strands never appear through paving,
    # tents, water, vehicles or stands. Keep the existing dense entrance art.
    vertices, faces, ground_types = [], [], []
    for name,(points,polygons,colors) in BATCHES.items():
        if name.startswith(("GrassBlades_","Paint","Walk_","Solid_")):
            continue
        offset = len(vertices)
        vertices.extend(points)
        for face, color in zip(polygons, colors):
            if min(points[i][2] for i in face)>14:
                continue
            faces.append(tuple(i+offset for i in face))
            ground_types.append(color)
    surface = BVHTree.FromPolygons(vertices, faces)
    scatter = random.Random(603117)
    tufts, flights = [], []
    step = 2.45
    flight_cells = {}
    for ix in range(math.ceil(1860/step)):
        for iz in range(math.ceil(1300/step)):
            x = -910+(ix+scatter.random())*step
            z = -650+(iz+scatter.random())*step
            if (abs(x)<72 and 264<z<496) or not (-910<x<950 and -650<z<650):
                continue
            hit,normal,face,_ = surface.ray_cast(Vector((x,-z,14)),Vector((0,0,-1)),14.1)
            if hit is None or normal.z<.75 or hit.z>.22:
                continue
            cover = ground_types[face]
            # Leave the stock yard's roads and pens usable while restoring
            # rough grass near the perimeter fence and between the paddocks.
            stock_verge = (-523<x<-86 and -588<z<-292 and
                           (x<-513 or x>-98 or z<-579 or -312<z<-294))
            if (cover not in {"grass","grass_dark","grass_light","lawn","lawn_light"}
                    and not (stock_verge and cover == "dust")):
                continue
            pitch = abs(x-497)<70 and abs(z+444)<40
            # Groups of short blades read as continuous turf on the pitch.
            tufts.append((x,hit.z+(.002 if pitch else .006),z))
            pitch_edge = pitch and (abs(x-497)>64 or abs(z+444)>35)
            if (not pitch or pitch_edge) and scatter.random()<(.35 if stock_verge else .18):
                cell = (math.floor(x/24),math.floor(z/24))
                flight_cells.setdefault(cell,(x,hit.z,z))
    # Use the existing planted islands in paved districts as additional
    # habitats, so the livestock and ride lanes also have nearby flight sites.
    for name,(points,_,_) in BATCHES.items():
        if not name.startswith("GrassBlades_") or name.startswith("GrassBlades_EntranceUnderstory"):
            continue
        for x,depth,y in points[::31]:
            if y>.62 or (abs(x)<72 and 264<-depth<496):
                continue
            cell = (math.floor(x/24),math.floor(-depth/24))
            flight_cells.setdefault(cell,(x,y,-depth))
    flights.extend(flight_cells.values())
    data = '[gd_resource type="Resource" format=3]\n\n[resource]\n'
    payload = np.asarray(tufts + flights,dtype="<f4").tobytes()
    data += f'metadata/tuft_count = {len(tufts)}\n'
    data += f'metadata/site_bytes = {len(payload)}\n'
    data += 'metadata/sites = "' + base64.b64encode(zlib.compress(payload,6)).decode("ascii") + '"\n'
    (ROOT/"Stage3_TexasFair_meadow.tres").write_text(data,encoding="utf-8")
    print(f"Meadow: {len(tufts)} grass tufts, {len(flights)} butterfly sites")


def split_render_batches(base_batches):
    # Cull dense scenery by its actual neighborhood. Assign whole polygons
    # intact, and keep large pavement faces out of the prop batches' bounds.
    for name,(vertices,faces,colors) in list(BATCHES.items()):
        if len(faces)<4000 or name.startswith(("Solid_","Walk_","Paint")) or name=="BigTex":
            continue
        extent=max(max(p[axis] for p in vertices)-min(p[axis] for p in vertices) for axis in (0,1))
        if extent<=144:
            continue
        cell=128 if name=="ParkGround" else 112
        groups=defaultdict(list)
        for face,color in zip(faces,colors):
            xs=[vertices[i][0] for i in face]
            ys=[vertices[i][1] for i in face]
            if max(max(xs)-min(xs),max(ys)-min(ys))>cell*.8:
                suffix="Wide"
            else:
                x=math.floor(sum(xs)/len(face)/cell)
                y=math.floor(sum(ys)/len(face)/cell)
                suffix=f"{'N' if x<0 else 'P'}{abs(x)}_{'N' if y<0 else 'P'}{abs(y)}"
            groups[suffix].append((face,color))
        if len(groups)<=1:
            continue
        wind=GRASS_WEIGHTS.pop(name,None)
        for suffix,polygons in groups.items():
            key=f"{name}__{suffix}"
            verts,polys,tints=BATCHES[key]
            remap={}
            for face,color in polygons:
                for index in face:
                    if index not in remap:
                        remap[index]=len(verts)
                        verts.append(vertices[index])
                polys.append(tuple(remap[index] for index in face))
                tints.append(color)
            if wind is not None:
                GRASS_WEIGHTS[key]=[wind[index] for index in remap]
            if name in base_batches:
                base_batches.add(key)
        base_batches.discard(name)
        del BATCHES[name]


def merge_local_render_batches(base_batches):
    # Merge small neighbors sharing the same runtime material and export.
    # Large scenery keeps its existing culling bounds.
    cells = defaultdict(list)
    cell_size = 64
    for name,(vertices,faces,_) in BATCHES.items():
        if not faces or len(faces)>6500 or name.startswith(
                ("Solid_","Walk_","Paint","GrassBlades_","EntranceBalloons","Ambush","BigTex")):
            continue
        low = tuple(min(vertex[axis] for vertex in vertices) for axis in (0,1))
        high = tuple(max(vertex[axis] for vertex in vertices) for axis in (0,1))
        cell = tuple(math.floor(value/cell_size) for value in low)
        if cell != tuple(math.floor(value/cell_size) for value in high):
            continue
        district_name = name.partition("__")[0]
        if district_name.endswith("Aftermath"):
            kind = "Aftermath"
        elif district_name.endswith("SideSpaces") or district_name=="EsplanadeLowerFestival":
            kind = "SideSpaces"
        else:
            kind = "Core" if name in base_batches else "Dressing"
        cells[kind,*cell].append(name)
    for (kind,x,y),names in cells.items():
        if len(names)<2:
            continue
        key = f"LocalMesh{kind}__{x}_{y}"
        vertices,faces,colors = BATCHES[key]
        for name in names:
            points,polygons,tints = BATCHES.pop(name)
            offset = len(vertices)
            vertices.extend(points)
            faces.extend(tuple(index+offset for index in face) for face in polygons)
            colors.extend(tints)
            base_batches.discard(name)
        if kind=="Core":
            base_batches.add(key)


def guest_oval(at, radii, color, sides=10):
    x,z,y = at
    width,depth,height = radii
    rings = []
    for row in range(1, 10):
        angle = math.pi * row / 10
        radius = math.sin(angle)
        rings.append((y-height*math.cos(angle), x, z, width*radius, depth*radius))
    mascot_loft(rings, color, max(16, sides*2))


def fitted_guest_shirt(chest, hip_width):
    return [
        (-.62,.114,.102),(-.55,chest*.54,.123),(-.44,chest*.91,.161),
        (-.30,chest*.96,.175),(-.16,chest*.89,.169),(-.01,chest*.83,.151),
        (.105,hip_width*.87,.126),(.18,hip_width*.81,.113),
    ]


def guest_shirt_front(x, z, rings):
    index = max(0, min(len(rings)-2, bisect_right(rings, z, key=lambda row: row[0])-1))
    low, high = rings[index:index+2]
    blend = max(0, min(1, (z-low[0])/(high[0]-low[0])))
    width, depth, center = (a+(b-a)*blend for a,b in zip(low[1:],high[1:]))
    return center + depth * math.sqrt(max(.08, 1-(x/width)**2))


def guest_fabric_panel(outline, front, tint, lift=.013, thickness=.018):
    """Give the fabric a closed hem and shape its inside against the shirt."""
    rows = []
    for start,end in zip(outline,outline[1:]):
        steps = max(1, math.ceil((end[0]-start[0])/.025))
        rows.extend(tuple(a+(b-a)*step/steps for a,b in zip(start,end)) for step in range(steps))
    rows.append(outline[-1])
    span = 8
    shell = [(left+(right-left)*i/span, z) for z,left,right in rows for i in range(span+1)]
    size = len(shell)
    vertices = [(x,z,front(x,z)+lift+offset) for offset in (0,-thickness) for x,z in shell]
    faces = []
    for row in range(len(rows)-1):
        for i in range(span):
            a = row*(span+1)+i
            face = (a,a+span+1,a+span+2,a+1)
            faces.extend((face,tuple(index+size for index in reversed(face))))
    border = (list(range(span+1))
              +[row*(span+1)+span for row in range(1,len(rows))]
              +list(range(size-2,size-span-2,-1))
              +[row*(span+1) for row in range(len(rows)-2,0,-1)])
    for a,b in zip(border,border[1:]+border[:1]):
        faces.append((a,b,b+size,a+size))
    mesh(vertices,faces,tint)


def guest_uniform(role, look, chest, shirt, accent, trousers, fitted=False, front=None):
    if front is None:
        hip = GUEST_BUILDS[role][look][1]
        shirt_rings = [(z,w,d,.211) for z,w,d in fitted_guest_shirt(chest,hip)]
        front = lambda x,z: guest_shirt_front(x,z,shirt_rings)
    if role=="Cook":
        guest_fabric_panel([(-.53,-.08,.08),(-.43,-.15,.15),(-.26,-.17,.17),
                            (-.08,-.16,.16),(.09,-.14,.14),(.19,-.13,.13)],front,"cream")
        guest_fabric_panel([(-.055,-.17,.17),(-.019,-.17,.17)],front,"white",.024)
        for side in (-1,1):
            for z in (-.39,-.28,-.17):
                x = side*.086
                guest_oval((x,z,front(x,z)+.019),(.018,.019,.009),"iron",7)
        guest_fabric_panel([(.035,.023,.118),(.118,.025,.125)],front,"cream_dark",.024)
    elif role=="Vendor":
        for side in (-1,1):
            left,right = sorted((side*.075,side*.103))
            guest_fabric_panel([(-.53,left,right),(-.43,left,right),(-.31,left,right)],
                               front,accent,.013)
        guest_fabric_panel([(-.34,-.108,.108),(-.22,-.116,.116),(-.08,-.146,.146),
                            (.035,-.158,.158),(.13,-.156,.156),(.183,-.144,.144)],front,accent)
        guest_fabric_panel([(.025,-.098,.017),(.104,-.103,.014)],front,"cream_dark",.024)
        guest_fabric_panel([(-.342,.048,.102),(-.30,.048,.102)],front,"flag_ivory",.024)
    elif role in ("Grandmother","Grandfather"):
        for side in (-1,1):
            outline = [(-.53,.051,chest*.47),(-.43,.070,chest*.71),(-.32,.064,chest*.73),
                       (-.20,.036,chest*.68),(-.04,.033,chest*.62),(.104,.035,chest*.53)]
            rows = outline if side == 1 else [(z,-right,-left) for z,left,right in outline]
            guest_fabric_panel(rows,front,accent)
        for z in (-.29,-.18,-.07,.04):
            guest_oval((.032,z,front(.032,z)+.013),(.014,.014,.007),"wood_dark",7)
    elif role in CHILD_GUEST_ROLES:
        for side in (-1,1):
            outline = [(-.49,chest*.38,chest*.56),(-.31,chest*.43,chest*.62),
                       (-.06,chest*.45,chest*.64),(.084,chest*.42,chest*.59)]
            rows = outline if side == 1 else [(z,-right,-left) for z,left,right in outline]
            guest_fabric_panel(rows,front,accent)
        guest_fabric_panel([(-.14,-.044,.044),(-.056,-.044,.044)],front,
                           "gold" if look==1 else "flag_ivory")
        if role=="Girl" and look!=1 and not fitted:
            guest_oval((0,.41,.204),(chest*1.19,.288,.142),trousers)
    elif role=="Woman" and look!=1 and not fitted:
        guest_oval((0,.42,.211),(chest*1.19,.33,.165),trousers)
        box(0,.21,.328,chest*1.62,.061,.024,accent)
    else:
        guest_fabric_panel([(-.29,.066,.135),(-.225,.064,.133)],front,accent)


def guest_cap(x, z, width, length, tint, trim, chef=False):
    # Crowns meet the skull above the brow. A short scalloped brim projects
    # toward the front, with no volume extending down over the eyes.
    edge = z - length*.43
    rings = [(edge+.008,x,.227,width*1.01,.213),
             (edge-.053,x,.225,width*1.05,.214),
             (edge-(.17 if chef else .121),x,.223,width*.88,.18),
             (edge-(.23 if chef else .161),x,.223,width*(.66 if chef else .58),.145),
             (edge-(.263 if chef else .203),x,.223,width*.27,.069)]
    count = 24
    vertices = [(cx+w*math.cos(i*math.tau/count), level, cy+d*math.sin(i*math.tau/count))
                for level,cx,cy,w,d in rings for i in range(count)]
    faces = [tuple(range(count))]
    for row in range(len(rings)-1):
        for i in range(count):
            a,b = row*count+i,row*count+(i+1)%count
            faces.append((b,a,a+count,b+count))
    faces.append(tuple(reversed(range(len(vertices)-count,len(vertices)))))
    mesh(vertices,faces,tint)
    if chef:
        return
    rows = [(edge-.041,x-width*.79,x+width*.79),
            (edge-.014,x-width*.90,x+width*.90)]
    guest_fabric_panel(rows,lambda dx,_: .387+.095*math.sqrt(max(0,1-((dx-x)/(width*.91))**2)),
                       trim,.0,.052)


def guest_bald_fringe(x, z, width, length, look, tint):
    count = 28
    vertices = []
    for edge, radius in ((0,.97), (0,1.05), (.36,1.04), (.62,.95)):
        for index in range(count):
            azimuth = math.pi-.10 + (math.pi+.20)*index/(count-1)
            latitude = 1.03 + edge - .17*min(0,math.sin(azimuth))
            radial = radius*math.sin(latitude)
            vertices.append((x+width*radial*math.cos(azimuth),
                             z-length*radius*math.cos(latitude),
                             .235+(.215+look*.009)*radial*math.sin(azimuth)))
    faces = [(a,a+1,a+count+1,a+count) for row in range(3)
             for a in range(row*count,(row+1)*count-1)]
    faces.extend((tuple(reversed(range(count))),tuple(range(3*count,4*count))))
    for i in (0,count-1):
        edge = tuple(i+row*count for row in range(4))
        faces.append(edge if i == 0 else tuple(reversed(edge)))
    mesh(vertices,faces,tint)


def guest_head(role, look, pose, skin, hair, accent, animated=False):
    child=role in CHILD_GUEST_ROLES
    width,length=GUEST_BUILDS[role][look][-2:]
    shift=(0,.055,.082,-.094,.071,-.043,.078,-.066)[pose]
    z=-.87 if child else -.96
    guest_oval((shift,z,.235),(width,length,.215+look*.009),skin,12)
    guest_oval((shift,z+.144,.207),(width*(.66,.58,.84)[look],.120,.161),skin,12)
    for side in (-1,1):
        if animated:
            guest_oval((shift+side*width*.92,z+.019,.229),(.052,.075,.069),skin,8)
        else:
            bob = role == "Woman" and look == 2
            guest_oval((shift+side*width*(.84 if bob else .91),z+.068,.212),
                       (.025,.057,.037) if bob else (.036,.057,.042),skin,8)
    if role=="Grandfather" and look==1:
        guest_bald_fringe(shift,z,width,length,look,hair)
    elif animated:
        guest_oval((shift,z-.137,.269),(width*1.01,.203,.238),hair,12)
    else:
        fallen_hair_cap(role, look, shift, z, width, length, hair)
    # Side locks hug the cheek. A bun, ponytail, hat or cap changes the outline.
    if role in ("Woman","Grandmother"):
        for side in (-1,1):
            guest_oval((shift+side*width*.82,z+.005,.288 if animated else .329),
                       (.060 if animated else .046,.187,.122),hair)
        if role=="Grandmother" and look==0:
            guest_oval((shift-.106,z-.298,.169),(.150,.157,.156),hair)
        elif role=="Grandmother" and look==1:
            for i in range(5):
                guest_oval((shift+(i-2)*.077,z-.245,.283),(.065,.112,.172),hair,8)
        elif look==0:
            guest_oval((shift-.22,z-.225,.107),(.102,.26,.095),hair)
            guest_oval((shift-.210,z-.142,.17),(.066,.045,.05),accent,8)
        elif look==1:
            for side in (-1,1):
                guest_oval((shift+side*.179,z+.109,.111),(.112,.243,.104),hair)
        else:
            guest_oval((shift-.143,z-.044,.235),(.116,.258,.192),hair)
    elif role=="Girl" and look!=1:
        for side in (-1,1):
            guest_oval((shift+side*.205,z-.05,.203),(.090,.153,.100),hair,9)
            guest_oval((shift+side*.237,z+.081,.120),(.065,.155,.068),hair,9)
            guest_oval((shift+side*.237,z+.024,.145),(.069,.040,.052),accent,8)
    elif child and look!=2:
        guest_cap(shift,z,width,length,accent,accent)
    elif role=="Cook":
        guest_cap(shift,z,width,length,"white","cream",chef=True)
    elif role=="Vendor" and look!=1:
        guest_cap(shift,z,width,length,accent,"cream_dark" if look==0 else accent)
    elif role=="Man" and look==2:
        guest_oval((shift,z+.153,.292),(width*.78,.111,.154),hair)
    def lid_depth(px,pz):
        return .235 + (.215+look*.009)*math.sqrt(max(.1,1-((px-shift)/width)**2-((pz-z)/length)**2))

    # Narrow, closed eyelids follow each cheek's curvature.
    for side in (-1,1):
        xx=shift+side*.091+(.021 if pose==2 else 0)
        if not animated:
            corners = [(xx-.041,z+.031),(xx-.017,z+.037),(xx+.017,z+.038),(xx+.041,z+.033)]
            for a,b in zip(corners,corners[1:]):
                beam((*a,lid_depth(*a)),(*b,lid_depth(*b)),.006,"wood_dark",6)
        if role in ("Grandmother","Grandfather") and look!=2:
            def rim_point(angle):
                offset = math.cos(angle)
                return (xx+.064*offset, z+.041+.047*math.sin(angle), .454-.020*side*offset)

            for i in range(8):
                a,b=i*math.tau/8,(i+1)*math.tau/8
                beam(rim_point(a),rim_point(b),.008,"iron",5)
            beam(rim_point(0 if side==1 else math.pi),(shift+side*width*.94,z+.047,.257),.006,"iron",6)
    if role in ("Grandmother","Grandfather") and look!=2:
        bridge = (shift,z+.033,.486)
        beam((shift-.029,z+.041,.475),bridge,.008,"iron",6)
        beam(bridge,(shift+.029,z+.041,.475),.008,"iron",6)
    guest_oval((shift+.022,z+.088,.433),((.049,.035,.066)[look],(.048,.061,.047)[look],.047),skin,9)
    if role=="Grandfather" and look!=1:
        guest_oval((shift,z+.162,.393),(.123,.083,.055),hair)
    elif not animated:
        beam((shift-.039,z+.167,.419),(shift+.042,z+.167,.419),.006,"sausage_cut",6)


def fallen_hair_cap(role, look, x, z, width, length, hair):
    segments, rows = 28, 9
    vertices = [(x,z-length-.020,.235)]
    for row in range(1, rows+2):
        for side in range(segments):
            azimuth = math.tau * side / segments
            front = math.sin(azimuth)
            side_cut = (1-front*front)**3
            edge = 1.70 - .36*front - .34*side_cut
            if role == "Woman" and look == 2:
                edge = 1.90 - .45*front
            elif role in ("Woman","Girl","Grandmother"):
                edge += .10 * (1-front*front)
            latitude = edge * min(row,rows) / rows
            rim = .94 if row > rows else 1
            radial = math.sin(latitude) * rim
            vertices.append((x+(width+.018)*radial*math.cos(azimuth),
                             z-(length+.020)*math.cos(latitude)*rim,
                             .235+(.232+look*.009)*radial*front))
    faces = []
    for side in range(segments):
        nxt = (side+1) % segments
        faces.append((0,1+nxt,1+side))
        for row in range(rows):
            start = 1+row*segments
            next_row = start+segments
            faces.append((start+side,start+nxt,next_row+nxt,next_row+side))
    mesh(vertices,faces,hair)


# Each pair is a bent elbow and wrist, or a bent knee and ankle, in
# body-local coordinates. For the curled poses both legs fold to one side.
GUEST_ARMS = (
    (((-.40,-.10,.102),(-.49,.30,.061)),((.58,-.34,.10),(.80,-.62,.062))),
    (((-.47,-.70,.090),(-.18,-.98,.064)),((.43,-.11,.090),(.24,.18,.064))),
    (((-.22,-.49,.093),(.02,-.81,.065)),((.43,-.48,.27),(.20,-.17,.235))),
    (((-.51,-.11,.093),(-.39,.24,.061)),((.54,-.13,.103),(.69,-.05,.061))),
    (((-.61,-.42,.092),(-.79,-.17,.061)),((.25,-.12,.132),(-.04,-.03,.306))),
    (((-.66,-.61,.104),(-.81,-.90,.062)),((.63,-.40,.095),(.88,-.24,.062))),
    (((-.32,-.49,.104),(-.14,-.78,.067)),((.41,-.18,.128),(.54,.03,.069))),
    (((-.46,-.24,.139),(-.29,.08,.104)),((.53,-.18,.108),(.67,.04,.068))),
)
GUEST_LEGS = (
    (((-.19,.73,.122),(-.25,1.17,.087)),((.24,.80,.114),(.28,1.27,.087))),
    (((-.24,.76,.101),(-.38,1.17,.076)),((.22,.64,.105),(.39,1.02,.087))),
    (((.20,.63,.116),(-.10,.92,.081)),((.46,.48,.238),(.23,.82,.151))),
    (((-.21,.59,.247),(-.26,1.02,.089)),((.26,.75,.237),(.27,1.12,.119))),
    (((.05,.75,.302),(.27,1.09,.111)),((.36,.76,.102),(.46,1.18,.088))),
    (((-.47,.75,.106),(-.68,1.14,.077)),((.48,.72,.102),(.69,1.06,.084))),
    (((.17,.58,.107),(.03,.96,.085)),((.34,.53,.204),(.29,.92,.123))),
    (((-.17,.60,.247),(-.24,.99,.088)),((.24,.63,.207),(.40,1.01,.088))),
)


def guest_colors(role,look):
    palette=(("blue","denim","guest_skin_warm","guest_hair_black","gold"),
             ("maroon","cream_dark","guest_skin_light","guest_hair_blond","teal"),
             ("green","roof","guest_skin_deep","hair","flag_ivory"))
    shirt,trousers,skin,hair,accent=palette[(look+GUEST_ROLES.index(role))%len(palette)]
    if role in ("Grandmother","Grandfather"):
        hair="guest_hair_gray" if look!=0 else "tex_ivory_shadow"
    if role=="Cook":
        shirt="white"
        trousers="wood_dark"
    return shirt,trousers,skin,hair,accent


def guest_torso(role,look,shirt,trousers,skin,accent,fitted=False,uniform=True):
    chest,hip_width,body_length,_,_=GUEST_BUILDS[role][look]
    if fitted:
        # Build the shirt from its neck to its hem. The trousers carry the hips.
        rings = fitted_guest_shirt(chest,hip_width)
        vertices = [(math.cos(i*math.tau/24)*width,z,.211+math.sin(i*math.tau/24)*height)
                    for z,width,height in rings for i in range(24)]
        faces = [tuple(reversed(range(24)))]
        for row in range(len(rings)-1):
            for i in range(24):
                a,b = row*24+i,row*24+(i+1)%24
                faces.append((a,b,b+24,a+24))
        faces.append(tuple(range(len(vertices)-24,len(vertices))))
        mesh(vertices,faces,shirt)
    else:
        guest_oval((0,-.15,.213),(chest,body_length,.197+chest*.049),shirt,12)
        guest_oval((0,.27,.175),(hip_width,.29,.170),trousers,12)
    if role in ("Grandmother","Grandfather") and look==2:
        guest_oval((0,-.40,.125),(chest*.91,.24,.143),shirt,12)
    guest_oval((0,-.628,.196),(.139,.19,.135),skin,12)
    if uniform:
        guest_uniform(role,look,chest,shirt,accent,trousers,fitted)


def fallen_trousers(role, pose, look, hip_width, body_point, reverse, trousers):
    count = 16
    vertices, faces = [], []

    def ring(centre, lateral, front, width, depth):
        start = len(vertices)
        for i in range(count):
            angle = math.tau*i/count
            vertices.append(Vector(centre)+lateral*(width*math.cos(angle))+front*(depth*math.sin(angle)))
        return list(range(start,start+count))

    def connect(a,b):
        for i in range(count):
            nxt=(i+1)%count
            faces.append((a[i],a[nxt],b[nxt],b[i]))

    waist_at = Vector(body_point((0,.19,.189)))
    lateral = Vector(body_point((1,.19,.189)))-waist_at
    front = Vector(body_point((0,.19,1.189)))-waist_at
    hip_at = Vector(body_point((0,.33,.176)))
    top = ring(waist_at,lateral,front,hip_width*.87,.119)
    hips = ring(hip_at,lateral,front,hip_width,.135)
    faces.append(tuple(reversed(top)))
    connect(top,hips)
    fork = {4:hips[4],12:hips[12]}
    for i in range(5,12):
        angle = i*math.tau/count
        fork[i]=len(vertices)
        vertices.append(Vector(body_point((0,.33-.119*math.cos(angle),
                                           .176+.135*math.sin(angle)))))

    child = role in CHILD_GUEST_ROLES
    stride = (1.04,1.12,1.08)[look] if child else (1.12,1.22,1.04)[look]
    feet = []
    for side in (-1,1):
        leg=GUEST_LEGS[pose][int(side*reverse>0)]
        knee,foot=(Vector((reverse*x,.28+(z-.28)*stride,y)) for x,z,y in leg)
        hip=Vector(body_point((side*hip_width*.63,.36,.166)))
        if side>0:
            rise=[fork.get(i,hips[i]) for i in range(count)]
        else:
            rise=[hips[i] if 4<=i<=12 else fork[(8-i)%count] for i in range(count)]
        upper = (knee-hip).normalized()
        lower = (foot-knee).normalized()
        last=rise
        for centre,direction,width,depth in (
            (hip.lerp(knee,.30),upper,hip_width*.46,.108),
            (hip.lerp(knee,.73),upper,hip_width*.39,.093),
            (knee,(upper+lower).normalized(),.081,.084),
            (knee.lerp(foot,.29),lower,.084,.082),
            (knee.lerp(foot,.73),lower,.070,.071),
            (foot,lower,.052,.060),
        ):
            across = Vector((1,0,0))-direction*direction.x
            if across.length_squared < .05:
                across = Vector((0,1,0))-direction*direction.y
            across.normalize()
            ring_front = across.cross(direction).normalized()
            current = ring(centre,across,ring_front,width,depth)
            connect(last,current)
            last=current
        faces.append(tuple(last))
        feet.append(foot)

    # The drawing coordinates reflect depth when they enter Blender.
    volume = sum(vertices[face[0]].dot(vertices[face[i]].cross(vertices[face[i+1]]))
                 for face in faces for i in range(1,len(face)-1))
    if volume > 0:
        faces = [tuple(reversed(face)) for face in faces]
    mesh(vertices,faces,trousers)
    return feet


def build_guest_variant(role, pose, look, materials):
    shirt,trousers,skin,hair,accent=guest_colors(role,look)
    child=role in CHILD_GUEST_ROLES
    chest,hip_width,_,_,_=GUEST_BUILDS[role][look]
    roll=(.04,math.pi,-1.33,.16,.55,-.15,-1.08,.46)[pose]
    pitch=(0,0,.04,-.30,-.065,0,-.08,-.195)[pose]
    pivot=Vector((0,.18,-.12))
    trunk_turn=Euler((pitch,0,roll),"XYZ").to_matrix()
    reverse=-1 if look==1 and pose not in (0,1) else 1

    def body_point(point):
        x,z,y=point
        rotated=trunk_turn @ (Vector((x,y,z))-pivot)+pivot
        return (rotated.x,rotated.z,rotated.y)

    section="_FallenGuestTemplate"
    with district(section):
        guest_torso(role,look,shirt,trousers,skin,accent,fitted=True)
        head_start=len(BATCHES[section][0])
        guest_head(role,look,pose,skin,hair,accent)
        vertices=BATCHES[section][0]
        yaw=math.radians((11,-33,-27,16,34,-23,-27,12)[pose])
        head_x=.04 if pose in (2,4,6) else 0
        for i in range(len(vertices)):
            x,world_z,y=vertices[i]
            z=-world_z
            if i>=head_start:
                dx,dz=x-head_x,z+.69
                x=head_x+dx*math.cos(yaw)-dz*math.sin(yaw)
                z=-.69+dx*math.sin(yaw)+dz*math.cos(yaw)
            px,pz,py=body_point((x,z,y))
            vertices[i]=(px,-pz,py)
        for side in (-1,1):
            arm=GUEST_ARMS[pose][int(side*reverse>0)]
            elbow,hand=((reverse*x,z,y) for x,z,y in arm)
            shoulder=body_point((side*chest*.78,-.43,.176))
            arm_width=.097 if child else .106+chest*.02
            beam(shoulder,elbow,arm_width*.94,shirt,14,end_radius=.076)
            guest_oval(elbow,(.082,.081,.078),shirt,9)
            beam(elbow,hand,.082,shirt if role in ("Cook","Grandmother","Grandfather") or look==2
                 else skin,14,end_radius=.053)
            guest_oval(hand,(.066,.090,.057),skin,9)
            guest_oval((hand[0]-side*.046,hand[1]+.039,.050),(.038,.058,.039),skin,8)
        for foot in fallen_trousers(role,pose,look,hip_width,body_point,reverse,trousers):
            shoe_width=(.085,.098,.108)[look] if child else (.103,.090,.123)[look]
            guest_oval((foot[0],foot[1]+.086,foot[2]),(shoe_width,.165,.080),"wood_dark")
            guest_oval((foot[0],foot[1]+.090,foot[2]-.062),(shoe_width*.96,.155,.019),"iron",9)
    vertices,faces,tints=BATCHES.pop(section)
    # A tucked elbow or a rolled shoulder can become the lowest point.
    contact=min(vertex[2] for vertex in vertices)
    vertices=[(x,y,z-contact+.002) for x,y,z in vertices]
    data=bpy.data.meshes.new(f"{role}_{GUEST_POSES[pose]}_{look+1}")
    data.from_pydata(vertices,[],faces)
    assert not data.validate(verbose=False)
    slots=list(dict.fromkeys(tints))
    for tint in slots:
        data.materials.append(materials[tint])
    colors=data.color_attributes.new(name="Color",type="BYTE_COLOR",domain="CORNER")
    for face,tint in zip(data.polygons,tints):
        face.material_index=slots.index(tint)
        face.use_smooth=tint not in {"iron","steel","wood_dark","gold","cream_dark"}
        for loop in face.loop_indices:
            colors.data[loop].color=materials[tint].diffuse_color
    data.update()
    return data


def build_fallen_guests(art,materials):
    variants={}
    guests=set()
    for index,(x,z,y,heading,pose,look,scale,role) in enumerate(FALLEN_GUESTS,1):
        key=(role,pose,look)
        if key not in variants:
            variants[key]=build_guest_variant(*key,materials)
        obj=bpy.data.objects.new(f"FairGuest_{index:03d}_{role}",variants[key])
        obj.location=(x,-z,y)
        obj.rotation_euler.z=-math.radians(heading)
        obj.scale=(scale,scale,scale)
        art.objects.link(obj)
        guests.add(obj.name)
    for role in GUEST_ROLES:
        assert {look for r,_,look in variants if r==role}=={0,1,2}, role
    assert {pose for _,pose,_ in variants}==set(range(len(GUEST_POSES)))
    return guests


def fair_surface_type(name):
    if name.startswith(("grass","lawn")):
        return 8
    if name=="dust":
        return 1
    if name.startswith("paving"):
        return 2
    if name=="water":
        return 3
    if name in ("cream","stone") or name.startswith("brick"):
        return 4
    if name.startswith("tex_enamel") or name=="tex_lip":
        return 5
    if name.startswith("leaf"):
        return 6
    if name=="festival_bulb":
        return 7
    return 0


def bake_runtime_palette(objects):
    # The editable file keeps its full palette. Runtime resources share one
    # surface, storing the original sRGB swatch and shading type on each corner.
    material=bpy.data.materials.new("FairTint")
    palette={name:tuple(int(code[i:i+2],16)/255 for i in (0,2,4))
             for name,code in PALETTE.items()}
    cooked=set()
    for obj in objects:
        if obj.type!="MESH" or obj.name.startswith(("Solid_","Walk_","Paint")):
            continue
        geometry=obj.data
        if geometry in cooked:
            continue
        cooked.add(geometry)
        roles=[material.name for material in geometry.materials]
        if obj.name.startswith("GrassBlades_"):
            # Alpha stores a palette flag, with the wind weight still in UV.x.
            kinds=[0 if name.startswith("wildflower") else 1 for name in roles]
        else:
            kinds=[0 if obj.name.startswith("EntranceBalloons") else fair_surface_type(name) for name in roles]
        tints=[palette[name]+(kind/255,) for name,kind in zip(roles,kinds)]
        previous=geometry.color_attributes.get("Color")
        if previous is not None:
            geometry.color_attributes.remove(previous)
        layer=geometry.color_attributes.new(name="FairTint",type="FLOAT_COLOR",domain="CORNER")
        geometry.color_attributes.active_color=layer
        # Encode the original 8-bit sRGB swatches directly. Godot packs vertex
        # colors to bytes; encoding linear first would lose dark shades.
        loop_colors=[0.0]*(len(geometry.loops)*4)
        for face in geometry.polygons:
            slot=face.material_index
            for index in face.loop_indices:
                loop_colors[index*4:index*4+4]=tints[slot]
        layer.data.foreach_set("color",loop_colors)
        geometry.materials.clear()
        geometry.materials.append(material)
        geometry.polygons.foreach_set("material_index",[0]*len(geometry.polygons))


def pack_runtime_colors(path):
    # Blender emits 16-bit colors. All of these swatches are originally 8-bit,
    # so narrow the tightly packed color views without changing their values.
    raw=path.read_bytes()
    json_size=struct.unpack_from("<I",raw,12)[0]
    scene=json.loads(raw[20:20+json_size])
    bin_start=28+json_size
    views=scene["bufferViews"]
    shade_views,unused_views=set(),set()
    processed=set()
    for model in scene["meshes"]:
        for primitive in model["primitives"]:
            attributes=primitive["attributes"]
            material=scene["materials"][primitive["material"]]["name"]
            uses_palette=material.startswith("FairTint")
            assert not uses_palette or "COLOR_0" in attributes
            if "COLOR_0" not in attributes:
                continue
            accessor=attributes["COLOR_0"]
            if accessor not in processed:
                processed.add(accessor)
                slot=scene["accessors"][accessor]
                if uses_palette:
                    assert slot["type"]=="VEC4" and slot["componentType"]==5123 and slot["normalized"]
                    shade_views.add(slot["bufferView"])
                    slot["componentType"]=5121
                else:
                    unused_views.add(slot.pop("bufferView"))
            if not uses_palette:
                del attributes["COLOR_0"]
    assert not shade_views & unused_views
    packed=bytearray()
    for index,view in enumerate(views):
        start=bin_start+view.get("byteOffset",0)
        end=start+view["byteLength"]
        payload=memoryview(raw)[start:end]
        if index in shade_views:
            assert "byteStride" not in view
            colors=np.frombuffer(payload,dtype="<u2")
            assert not np.any(colors%257)
            payload=(colors>>8).astype(np.uint8).tobytes()
        elif index in unused_views:
            payload=b"\0"*4
        view["byteOffset"]=len(packed)
        view["byteLength"]=len(payload)
        packed.extend(payload)
        packed.extend(b"\0"*(-len(packed)%4))
    scene["buffers"][0]["byteLength"]=len(packed)
    header=json.dumps(scene,separators=(",",":")).encode("utf8")
    header+=b" "*(-len(header)%4)
    with path.open("wb") as out:
        out.write(struct.pack("<4sII",b"glTF",2,28+len(header)+len(packed)))
        out.write(struct.pack("<I4s",len(header),b"JSON"))
        out.write(header)
        out.write(struct.pack("<I4s",len(packed),b"BIN\0"))
        out.write(packed)


def save(base_batches):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    master=bpy.context.scene.collection
    art=bpy.data.collections.new("Texas Fair • Modeled Districts")
    proxy=bpy.data.collections.new("Texas Fair • Collision Proxies")
    starts=bpy.data.collections.new("Texas Fair • Gameplay Markers")
    for coll in (art,proxy,starts):
        master.children.link(coll)
    materials=material_library()
    for name,(vertices,faces,colors) in BATCHES.items():
        is_proxy=name.startswith(("Solid_","Walk_","PaintWalk_")) or name=="PaintGroundSurface"
        geometry=bpy.data.meshes.new(name)
        geometry.from_pydata(vertices,[],faces)
        assert not geometry.validate(clean_customdata=False), f"Invalid mesh faces: {name}"
        if name in GRASS_WEIGHTS:
            weights = GRASS_WEIGHTS[name]
            assert len(weights)==len(vertices), f"Missing grass bend weights: {name}"
            bend = geometry.uv_layers.new(name="WindWeight")
            for loop in geometry.loops:
                bend.data[loop.index].uv = (weights[loop.vertex_index],0.0)
        used=list(dict.fromkeys(colors))
        for c in used:
            geometry.materials.append(materials[c])
        indices={c:i for i,c in enumerate(used)}
        for p,c in zip(geometry.polygons,colors):
            p.material_index=indices[c]
            p.use_smooth=name=="BigTex" and c in {
                "tex_enamel","tex_enamel_shadow","tex_iris","tex_eye_socket",
            }
        if not is_proxy:
            color_layer=geometry.color_attributes.new(name="Color",type="BYTE_COLOR",domain="CORNER")
            for p,c in zip(geometry.polygons,colors):
                tint=materials[c].diffuse_color
                for index in p.loop_indices:
                    color_layer.data[index].color=tint
        geometry.update()
        obj=bpy.data.objects.new(name,geometry)
        (proxy if is_proxy else art).objects.link(obj)
    for name,(x,z,y) in MARKERS.items():
        obj=bpy.data.objects.new(name,None)
        obj.location=(x,-z,y)
        obj.empty_display_size=2
        starts.objects.link(obj)
    guests=build_fallen_guests(art,materials)
    bpy.context.scene.unit_settings.system="METRIC"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                area.spaces.active.shading.color_type="MATERIAL"
                area.spaces.active.clip_end=7000
                view=area.spaces.active.region_3d
                view.view_distance=1830
                view.view_location=(20,10,0)
                view.view_rotation=Euler((math.radians(41),0,0),"XYZ").to_quaternion()
                view.view_perspective="ORTHO"
    bpy.context.preferences.filepaths.save_version=0
    bpy.context.preferences.filepaths.file_preview_type="NONE"
    proxy.hide_viewport=True
    proxy.hide_render=True
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"Stage3_TexasFair.blend"))
    proxy.hide_viewport=False
    proxy.hide_render=False
    bake_runtime_palette(art.objects)
    # Keep the editable scene together and export the side streets separately
    # from the core buildings and the main festival dressing.
    side_spaces={name for name in BATCHES if name.partition("__")[0].endswith("SideSpaces")
                 or name.partition("__")[0]=="EsplanadeLowerFestival"}
    aftermath={name for name in BATCHES if name.partition("__")[0].endswith("Aftermath")} | guests
    base_assets=(base_batches|MARKERS.keys())-side_spaces-aftermath
    dressing_assets=set(BATCHES)-base_assets-side_spaces-aftermath
    for filename,assets in (("Stage3_TexasFair.glb",base_assets),
                            ("Stage3_TexasFair_Dressing.glb",dressing_assets),
                            ("Stage3_TexasFair_SideSpaces.glb",side_spaces),
                            ("Stage3_TexasFair_Aftermath.glb",aftermath)):
        for obj in bpy.context.view_layer.objects:
            obj.select_set(obj.name in assets)
        path=ROOT/filename
        bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",
                                  use_selection=True,export_yup=True,export_apply=False,
                                  export_vertex_color="NAME",export_vertex_color_name="FairTint",
                                  export_all_vertex_colors=False)
        pack_runtime_colors(path)
    rows = [", ".join(f"{value:.6g}" for value in item) for item in PAINT_BOXES]
    mesh_values=[]
    for solid,vertices,faces,start,end in PAINT_MESHES:
        points=[]
        for face in faces[start:end]:
            # Use Blender's tessellation before converting to Godot's clockwise winding.
            corners=[vertices[i] for i in face]
            triangles=tessellate_polygon([[Vector(p) for p in corners]]) if len(face)>3 else [(0,1,2)]
            for a,b,c in triangles:
                for index in (a,c,b):
                    x,z,y=corners[index]
                    points.append((x,y,-z))
        mesh_values.extend((int(solid),len(points)))
        mesh_values.extend(value for point in points for value in point)
    mesh_payload=base64.b64encode(zlib.compress(np.asarray(mesh_values,dtype="<f4").tobytes())).decode("ascii")
    data = ('[gd_resource type="Resource" load_steps=2 format=3]\n\n'
            '[ext_resource type="Script" path="res://scripts/texas_fair_paint_data.gd" id="1"]\n\n'
            '[resource]\nscript = ExtResource("1")\nboxes = PackedFloat32Array(\n')
    vendors = [", ".join(f"{value:.7g}" for value in item) for item in VENDORS]
    floor_splats = [", ".join(f"{value:.7g}" for value in item) for item in FLOOR_SPLATS]
    menus = ", ".join(f'"{name}"' for name,_ in FOOD_MENU)
    (ROOT/"Stage3_TexasFair_paint.tres").write_text(
        data+",\n".join(rows)+f'\n)\nmesh_payload = "{mesh_payload}"\nvendors = PackedFloat32Array(\n'+
        ",\n".join(vendors)+f"\n)\nmenu_names = PackedStringArray({menus})\n"+
        "floor_splats = PackedFloat32Array(\n"+",\n".join(floor_splats)+"\n)\n",
        encoding="utf-8")
    assert abs(MARKERS["BigTexCrown"][2]-MARKERS["BigTexFeet"][2]-38.4)<1e-7
    print("Texas Fair: ",len(BATCHES),"meshes plus",len(MARKERS),"markers and",len(guests),"fallen guests")


def refresh_guest_export():
    """Update the existing fair scene and aftermath export in place."""
    blend = ROOT/"Stage3_TexasFair.blend"
    bpy.ops.wm.open_mainfile(filepath=str(blend))
    guests = [obj for obj in bpy.context.scene.objects if obj.name.startswith("FairGuest_")]
    assignments = [(obj, tuple(obj.data.name.split("_"))) for obj in guests]
    assert assignments and all(role in GUEST_ROLES and pose in GUEST_POSES
                               for _,(role,pose,_) in assignments)
    old_meshes = {obj.data for obj in guests}
    for old in old_meshes:
        old.name += "_Previous"
    materials = material_library()
    variants = {}
    for obj,key in assignments:
        if key not in variants:
            role,pose,look = key
            variants[key] = build_guest_variant(role,GUEST_POSES.index(pose),int(look)-1,materials)
        obj.data = variants[key]
    for old in old_meshes:
        if old.users == 0:
            bpy.data.meshes.remove(old)
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(blend))
    aftermath = [obj for obj in bpy.context.scene.objects if obj in guests
                 or obj.name.partition("__")[0].endswith("Aftermath")]
    bake_runtime_palette(aftermath)
    selected = {obj.name for obj in aftermath}
    for obj in bpy.context.view_layer.objects:
        obj.select_set(obj.name in selected)
    path = ROOT/"Stage3_TexasFair_Aftermath.glb"
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_selection=True,
                              export_vertex_color="NAME",export_vertex_color_name="FairTint",
                              export_all_vertex_colors=False)
    pack_runtime_colors(path)
    print(f"Updated {len(guests)} fair guests with {len(variants)} distinct meshes.")


if __name__=="__main__" and "--refresh-guests" in sys.argv:
    refresh_guest_export()
elif __name__=="__main__":
    landscape()
    entrance_and_hub()
    esplanade()
    livestock()
    midway()
    stadium()
    roadside_food()
    base_batches=set(BATCHES)
    fair_dressing()
    fill_fair_side_spaces()
    fair_planting()
    fair_aftermath()
    cross_district_walks()
    mission_area_walks()
    place_ambush_props()
    ground_fallen_guests()
    ground_paint_surface()
    settle_loose_props()
    export_meadow_sites()
    if "--meadow-only" not in sys.argv:
        base_batches.add("PaintGroundSurface")
        base_batches.update(name for name in BATCHES if name == "EntranceWoodlandFloor"
                            or name.startswith("GrassBlades_EntranceUnderstory"))
        split_render_batches(base_batches)
        merge_local_render_batches(base_batches)
        save(base_batches)


