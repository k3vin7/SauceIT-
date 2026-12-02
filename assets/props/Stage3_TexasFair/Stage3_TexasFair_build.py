"""Rebuild the Texas fair art and the collision proxy export in Blender 5.2."""
import math
import random
from collections import defaultdict
from contextlib import contextmanager
from pathlib import Path

import bpy
from mathutils import Euler, Vector

ROOT = Path(__file__).resolve().parent
RNG = random.Random(30126)
PALETTE = {
    "grass": "b7a65f", "grass_dark": "a4914e", "grass_light": "c0ad66",
    "lawn": "839a53", "lawn_light": "8fa45a", "chalk": "eee1bb",
    "dust": "c69367", "dirt": "ad7d58", "asphalt": "91877d",
    "paving": "c7a486", "paving_light": "d4b39b", "paving_dark": "aa8c78",
    "cream": "ecd0a1", "cream_dark": "bda17d", "stone": "d9b993",
    "brick": "a7563a", "brick_dark": "874b3f", "roof": "535963",
    "roof_blue": "4c737d", "maroon": "954d47", "seat": "a95c50",
    "seat_light": "b86b59", "red": "b94b3b", "blue": "466f89",
    "teal": "418e9b", "water": "45aeb8", "foam": "a1dad6",
    "steel": "607079", "iron": "3f4c53", "black": "343137",
    "wood": "956947", "wood_dark": "634a3c", "box": "cb9257",
    "gold": "dea944", "mustard": "ebad25", "ketchup": "a53f30",
    "leaf": "657a42", "leaf_dark": "475e3b", "leaf_light": "8b9857",
    "leaf_warm": "9b9659",
    "white": "f7e4c0", "glass": "557581", "skin": "ca855b",
    "skin_dark": "99614a", "denim": "385772", "denim_light": "52718b",
    "hair": "493132", "green": "667860", "green_dark": "4f6351",
    "flag_red": "d54739", "flag_blue": "376992", "flag_ivory": "f4dbaf",
    "balloon_red": "e75e43", "balloon_blue": "569fbb", "balloon_gold": "e9b652",
    "festival_bulb": "ffcf7c",
    "bun_top": "d59443", "bun_cut": "e9b665", "fried_shell": "b87536",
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
MARKERS = {}
PAINT_BOXES = []
VENDORS = []
# Menu name and bottled sauce index (mayo, mustard, ketchup).
FOOD_MENU = (
    ("HOT DOGS",1),("GARDEN SALAD",0),("KETTLE POPCORN",1),
    ("CINNAMON CHURROS",1),("FAIR BURGERS",2),("PIZZA SLICES",2),
    ("FRIED OREOS",0),("FRIED PICKLES",0),("PICKLE ICE CREAM",0),("COLD BEER",1),
)
FOOD_SCALE = 1.0
FOOD_TILT = (1.0, 0.0)
DISTRICT = "Ground"
FRAME = (0, 0, 0, 0)
ENTRANCE_GATE_Z = 398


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
            ty + y*FOOD_SCALE)


def marker(name, x, z, y=0):
    MARKERS[name] = world_point(x, z, y)


def mesh(vertices, faces, color, collision=None):
    transformed = [(x, -z, y) for x, z, y in (world_point(*v) for v in vertices)]
    unique_faces = set()
    oriented_faces = []
    for face in faces:
        key = tuple(sorted(face))
        if key not in unique_faces:
            unique_faces.add(key)
            oriented_faces.append(face)
            continue
        # Render both sides of fabric and other open panels. Separate vertex
        # indices prevent Blender from treating them as duplicate polygons.
        start = len(transformed)
        transformed.extend([transformed[index] for index in face])
        oriented_faces.append(tuple(range(start, start + len(face))))
    destinations = [(DISTRICT, color)] if color is not None else []
    if collision:
        destinations.append((f"{collision}_{DISTRICT}", "cream"))
    for name, material in destinations:
        verts, polys, colors = BATCHES[name]
        start = len(verts)
        verts.extend(transformed)
        polys.extend(tuple(start+i for i in polygon) for polygon in oriented_faces)
        colors.extend([material] * len(oriented_faces))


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
    for (a,b) in zip(points, points[1:]):
        dx, dz = b[0]-a[0], b[1]-a[1]
        length = math.hypot(dx,dz)
        sx, sz = -dz/length*width/2, dx/length*width/2
        polygon([(a[0]+sx,a[1]+sz), (b[0]+sx,b[1]+sz),
                 (b[0]-sx,b[1]-sz),(a[0]-sx,a[1]-sz)], height, color)
    for x,z in points:
        disk(x,z,height,width/2,width/2,color,18)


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
    h = RNG.uniform(6,10)*scale
    spin = math.tau*((x*.3173+z*.1217) % 1)
    shape = int(((x*.0367-z*.179) % 1)*3)
    crown_spread = (.97,.76,1.17)[shape]+.13*math.sin(x*.139+z*.207)
    crown_tall = (.47,.59,.41)[shape]
    lean = h*(.10,.07,.17)[shape]
    lean_x, lean_z = lean*math.cos(spin), lean*math.sin(spin)
    fork = (x+lean_x*.5,z+lean_z*.48,h*(.43,.55,.39)[shape])
    trunk_top = (x+lean_x,z+lean_z,h*(.82,.91,.75)[shape])
    beam((x,z,-.06),fork,max(.14,h*.066),"wood_dark",7,
         "Solid" if trunk_collision else None,end_radius=h*.038)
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


def debris(x,z,y=0,amount=8):
    for _ in range(amount):
        cx,cz=x+RNG.uniform(-7,7),z+RNG.uniform(-5,5)
        color=RNG.choice(("box","wood","cream_dark","red","white"))
        box(cx,cz,y+0.055,RNG.uniform(.25,1.05),RNG.uniform(.25,.8),
            RNG.uniform(.13,.7),color)
    for color,dx in (("mustard",-1.5),("ketchup",1.4)):
        pts=[]
        for i in range(9):
            a=i*math.tau/9
            k=RNG.uniform(.45,1.7)
            pts.append((x+dx+math.cos(a)*k,z+2+math.sin(a)*k*.63))
        polygon(pts,y+0.075,color)


def awning(x,z,y,w,d,color,damaged=False):
    # Alternating fabric sewn over the frame. Missing panels expose the beams.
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
        bottom=[(xx,zz,h-.055) for xx,zz,h in top]
        mesh(bottom+top,[(0,1,2,3),(7,6,5,4),(4,5,1,0),(5,6,2,1),
                         (6,7,3,2),(7,4,0,3)],fabric)
        box((left+right)/2,tip,y-.26,(right-left)*.97,.09,.28,fabric)



def food_rings(x, z, y, profile, material, sides=14, cap=True):
    """One tapered shape with optional opening, in local stand coordinates."""
    verts = [(x+rx*math.cos(i*math.tau/sides),z+rz*math.sin(i*math.tau/sides),y+h)
             for h,rx,rz in profile for i in range(sides)]
    faces = [tuple(range(sides))]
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
        beam((x,(-1)**i*.034,.324),(x+.101,-(-1)**i*.034,.324),.023,"mustard",5)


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
    for x,z,y in ((-.23,-.08,.30),(.24,.11,.31),(.05,-.32,.289),(-.09,.293,.31)):
        food_oval(x,z,y,.166,.168,.119,"tomato",9)
    for x,z in ((-.31,.11),(.18,-.19),(-.06,.1),(.32,-.04)):
        column(x,z,.348,.048,.034,"pickle_flesh",8)


def food_popcorn():
    # Trapezoid paper carton and a dark inner rim under the irregular heap.
    for turn in range(4):
        a=turn*math.pi/2
        c,s=math.cos(a),math.sin(a)
        for stripe in range(5):
            t0,t1=-1+stripe*.4,-1+(stripe+1)*.4
            face=[]
            for h,half,t in ((0,.25,t0),(0,.25,t1),(.62,.35,t1),(.62,.35,t0)):
                px,pz=t*half,half
                face.append((px*c-pz*s,px*s+pz*c,h))
            mesh(face,[(0,1,2,3),(3,2,1,0)],"maroon" if stripe%2==0 else "cream")
    box(0,0,.50,.60,.60,.097,"bun_cut")
    for i in range(22):
        a=i*2.39996
        dr=.073+.25*math.sqrt(i/21)
        x,z=dr*math.cos(a),dr*math.sin(a)
        height=.55 + .17*(1-dr/.36) + .018*(i%3)
        gem(x,z,height,.144,.129,.123,"popcorn" if i%3 else "fried_crumb")
        if i%2==0:
            gem(x+.046,z-.016,height+.037,.091,.088,.079,"sugar")
    for x,z in ((.45,.22),(.51,-.14),(.68,.05),(.57,.41),(.86,.23)):
        gem(x,z,.039,.105,.098,.104,"popcorn")


def food_churros():
    box(0,0,.021,1.26,.74,.057,"cream")
    for i in range(3):
        z=(i-1)*.197
        x=-.47+.013*i
        height=.139
        beam((x,z,height),(x+.94,z+.06*(i-1),height),.071,
             "fried_shell" if i%2 else "fried_crumb",8)
        for ridge in range(7):
            a=ridge*math.tau/7
            dy=.071*math.sin(a)
            dz=.071*math.cos(a)
            beam((x,z+dz,height+dy),
                 (x+.94,z+dz+.06*(i-1),height+dy),.016,"fried_crumb",4)
        for salt in range(7):
            gem(x+.09+salt*.112,z+.018*(salt%3-1),.219,.028,.024,.025,"sugar",)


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
        column(x,z,.331,.183,.06,"tomato",10)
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
        column(x,z,.113,.077+index%2*.011,.023,"sausage_red",10)
    for x,z in ((.182,.24),(.381,-.239),(.44,.242),(-.063,.13)):
        box(x,z,.114,.072,.038,.028,"pickle")


def food_fried_oreos():
    for i,(x,z,h) in enumerate(((-.29,.15,0),(.29,-.13,.012),(.08,.24,.087))):
        food_oval(x,z,h,.47,.432,.174,"fried_crumb" if i%2 else "fried_shell",13)
        for k in range(9):
            a=k*2.39996
            r=.028+.145*math.sqrt(k/8)
            gem(x+math.cos(a)*r,z+math.sin(a)*r,h+.165-.03*r,.041,.045,.04,"sugar")
    # Cut sides reveal the cookie and cream inside the fried batter.
    for yy,h,color in ((.01,.08,"fried_crumb"),(.08,.037,"cookie"),
                       (.117,.033,"sugar"),(.150,.036,"cookie"),(.186,.038,"fried_crumb")):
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
    for x,z,y,size in ((-.36,.12,0,1),(.21,-.18,.012,1.18),(.36,.22,0,1.04),
                       (-.075,.27,.093,.86),(-.18,-.22,.022,.92)):
        pickle_chip(x,z,y,size)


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
    food_oval(0,0,.44,.63,.59,.41,"ice_cream",14)
    food_oval(.09,-.025,.72,.49,.46,.34,"pickle_cream",13)
    beam((-.04,-.10,.84),(-.24,-.18,1.18),.064,"pickle",8)
    beam((-.023,-.063,.868),(-.211,-.156,1.2),.038,"pickle_flesh",7)


def food_beer():
    food_rings(0,0,0,[(0,.26,.25),(.05,.284,.27),(.64,.335,.319),
                       (.69,.351,.333)],"gold",14)
    food_oval(0,0,.65,.716,.68,.17,"sugar")
    for i in range(6):
        a=i*.39-.98
        b=a+.39
        beam((.35+math.cos(a)*.20,0,.325+math.sin(a)*.48),
             (.35+math.cos(b)*.20,0,.325+math.sin(b)*.48),.046,"cream",8)


FOOD_MODELS = (food_hot_dog,food_salad,food_popcorn,food_churros,food_burger,
               food_pizza,food_fried_oreos,food_fried_pickles,food_pickle_ice_cream,food_beer)


def place_food(menu,x,z,y,scale=1.0,turn=0.0,fallen=False):
    global FOOD_SCALE, FOOD_TILT
    wx,wz,wy=world_point(x,z,y)
    original_pose=FOOD_SCALE,FOOD_TILT
    angle=math.degrees(FRAME[3])+turn
    if fallen and menu==8:
        tilt=math.radians(81)
        FOOD_TILT=(math.cos(tilt),math.sin(tilt))
        wy+=.246*scale
    with placement(wx,wz,wy,angle):
        FOOD_SCALE=scale
        try:
            FOOD_MODELS[menu]()
        finally:
            FOOD_SCALE,FOOD_TILT=original_pose


def vendor_sign(menu,x,z,y,width,sign_z,sign_y,sign_width,color,sign_scale):
    px,pz,py=world_point(x,z,y)
    sx,sz,sy=world_point(x,sign_z+.105,sign_y)
    VENDORS.append((px,py,pz,-FRAME[3],width,FOOD_MENU[menu][1],menu,sx,sy,sz,sign_scale))
    box(x,sign_z,sign_y-.35,sign_width,.160,.70,color,paint=True)
    box(x,sign_z+.08,sign_y+.27,sign_width,.07,.082,"cream_dark")
    box(x,sign_z+.08,sign_y-.35,sign_width,.07,.082,"cream_dark")


def kiosk(x,z,angle=0,color="red",style=0,damaged=False,y=0,menu=None):
    menu = len(VENDORS)%9 if menu is None else menu
    with placement(x,z,y,angle):
        width = (6.3,8.5,5.8)[style]
        box(0,0,0,width,4.8,1.1,"wood", "Solid")
        box(0,-2,.95,width,.35,2.8,"wood_dark","Solid")
        box(0,2.42,1.02,width*1.06,.84,.22,"cream",paint=True)
        box(0,2.47,.19,width*.81,.12,.59,color,paint=True)
        box(0,2.54,.19,width*.84,.11,.11,"wood_dark")
        box(0,2.54,.78,width*.84,.11,.085,"cream_dark")
        plank_count = max(5,round(width/.48))
        for i in range(1,plank_count):
            xx=width*(i/plank_count-.5)*.82
            box(xx,2.539,.30,.038,.045,.43,"wood_dark")
        for side in (-1,1):
            for zz in (-2.1,2.1):
                box(side*(width/2-.2),zz,0,.25,.25,4.12,"iron",paint=True)
            beam((side*(width/2-.16),2.13,3.42),
                 (side*(width/2-.16),2.87,4.08),.055,"iron",5)
            beam((side*(width/2-.16),-2.87,4.72),
                 (side*(width/2-.16),2.87,4.08),.072,"iron",6)
        beam((-width/2,-2.88,4.72),(width/2,-2.88,4.72),.096,"iron")
        beam((-width/2,2.88,4.08),(width/2,2.88,4.08),.067,"iron",6)
        awning(0,0,4.06,width+.45,5.8,color,damaged)
        for ix in (-1.53,.10,1.72):
            place_food(menu,ix,2.29,1.24,.67,ix*29)
        column(-.69,2.32,1.24,.086,.41,("cream","mustard","red")[FOOD_MENU[menu][1]],8)
        box(0,-.27,4.36,2.62,1.25,.29,"wood_dark")
        place_food(menu,0,-.29,4.65,2.08,0)
        for ix in (-width*.44,width*.44):
            beam((ix,2.13,3.89),(ix,2.91,3.93),.041,"iron",5)
        vendor_sign(menu,0,2.90,1.20,min(2.10,width*.37),2.91,3.72,width*.94,
                    color,min(.51,width/(.71*len(FOOD_MENU[menu][0]))))
        place_food(menu,width*.30,3.48,.060,.73,-26,fallen=True)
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
        box(-1.25,0,5.12,8.61,4.70,.105,"cream_dark",paint=True)
        box(-1.25,2.20,1.88,8.5,.21,.40,color,"Solid")
        box(-1.25,2.20,4.04,8.5,.21,.91,color,"Solid")
        for xx in (-5.04,2.49):
            box(xx,2.20,2.25,.93,.21,1.79,color,"Solid")
        box(-1.3,1.18,2.27,6.3,.17,1.79,"wood_dark","Solid")
        for xx in (-4.43,1.86):
            box(xx,2.31,2.24,.14,.18,1.82,"steel",paint=True)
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
        for i in range(3):
            place_food(menu,-3.0+i*1.34,2.57,2.28,.72,i*32)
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
        place_food(menu,-1.27,-.53,5.376,2.48,0)
        vendor_sign(menu,-1.30,3.10,2.28,2.43,4.23,4.50,6.62,color,.49)
        place_food(menu,1.21,3.88,.06,.77,32,fallen=True)
        debris(-2.3,4.9,0,6)
    return menu


def cart(x,z,angle=0,color="red",y=0,menu=None):
    menu = len(VENDORS)%9 if menu is None else menu
    with placement(x,z,y,angle):
        box(0,0,.35,2.9,1.55,1.18,color,"Solid")
        box(0,0,1.55,3.13,1.75,.16,"cream")
        for side in (-1,1):
            beam((.74,side*.65,.53),(.74,side*.92,.53),.52,"black",12)
            for zz in (-.69,.69):
                box(side*1.31,zz,1.48,.075,.075,1.65,"iron")
        awning(0,0,3.12,3.34,1.92,color,True)
        for xx in (-.78,.02,.8):
            place_food(menu,xx,.23,1.71,.46,xx*80)
        vendor_sign(menu,0,.89,1.65,1.16,.845,1.12,2.65,color,.27)
    return menu


def gable(x,z,y,w,d,h,rise,color,top,damaged=False):
    for half in (-1,1):
        left,right=(x-w/2,x) if half<0 else (x,x+w/2)
        yl,yr=(y,y+rise) if half<0 else (y+rise,y)
        for row in range(8):
            if damaged and half>0 and row in (2,3,5):
                continue
            near=z-d/2+d*row/8
            far=near+d/8+.038
            polygon([(left,near),(right,near),(right,far),(left,far)],
                    [yl,yr,yr,yl],top if row%4 else "iron")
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


def ramp(x,z,start,end,width,length,heading=0):
    with placement(x,z,0,heading):
        z0,z1=-length/2,length/2
        polygon([(-width/2,z0),(width/2,z0),(width/2,z1),(-width/2,z1)],
                [start,start,end,end],"paving_light","Walk")
        polygon([(-width/2,z0),(width/2,z0),(width/2,z1),(-width/2,z1)],
                [start,start,end,end],None,"PaintWalk")
        for side in (-1,1):
            xx=side*width/2
            mesh([(xx,z0,0),(xx,z1,0),(xx,z1,end),(xx,z0,start)],
                 [(0,1,2,3),(3,2,1,0)],"cream_dark","Solid")


def steps(x,z,start,end,w,direction=0):
    height = end-start
    count = max(1,math.ceil(abs(height)/.154))
    run = count*.57
    with placement(x,z,0,direction):
        # Low bevel-free steps render sharply. A single sloped collision hull
        # keeps the shared Godot controller on the stairs in both directions.
        for j in range(count):
            top=start+(j+1)*height/count
            box(0,-run/2+(j+.5)*.57,-.055,w,.574,top+.055,
                "paving_light" if j%3 else "stone",paint_top=True)
        polygon([(-w/2,-run/2),(w/2,-run/2),(w/2,run/2),(-w/2,run/2)],
                [start,start,end,end],None,"Walk")
    return run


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
    box(x,z,y,.89,.65,.43,color,paint=True)
    box(x,z,y+.43,.92,.67,.055,"white",paint=True)
    box(x,z+.331,y+.12,.65,.02,.086,"maroon")


def fallen(x,z,y,angle,top="blue",trousers="denim",side=False):
    with placement(x,z,y,angle):
        gem(0,-.07,.27,.67,.94,.43,top)
        gem(.035,-.62,.19,.35,.39,.34,"skin")
        gem(.06,-.72,.25,.31,.27,.26,"hair")
        gem(.02,.31,.22,.59,.54,.39,trousers)
        for sign in (-1,1):
            elbow=(sign*(.65 if not side else .4),-.22,.12)
            beam((sign*.26,-.31,.24),elbow,.109,top,6)
            hand=(elbow[0]+sign*.31,elbow[1]-.13,.11)
            beam(elbow,hand,.081,"skin",6)
            knee=(sign*(.24 if not side else .39),.80,.145)
            foot=(sign*(.24 if sign<0 else .38),1.16,.11)
            beam((sign*.17,.41,.21),knee,.136,trousers,6)
            beam(knee,foot,.104,trousers,6)
            gem(foot[0],foot[1]+.13,.09,.22,.37,.17,"black")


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
                food_box(xx+.12,stock_depth+.08,.70,("red","cream","box")[index])
        food_box(-1.69,3.8,.06,"cream")
        place_food(menu,.6,4.7,.065,.89,style*51+20,fallen=True)
        place_food(menu,2.1,5.2,.068,.64,-31,fallen=True)
        box(0,3.9,.065,.7,.46,.071,"white")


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
                    box(x,z+dz,.49,4.30,.39,.17,"wood_dark","Solid")
                    box(x-1.41,z+dz,.08,.23,.32,.42,"wood")
                    box(x+1.41,z+dz,.08,.23,.32,.42,"wood")
                food_box(x-1.14,z+.17,1.15,"cream" if row%2 else "box")
                place_food((row*2+(side>0))%9,x+.42,z+.17,1.15,.82,row*32)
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
        box(0,94,-.02,97,64,.075,"paving_light")
        deco_hall(0,91,80,48,hub=True)
        box(-42,116,0,10,4,.84,"cream_dark","Solid")
        box(42,116,0,10,4,.84,"cream_dark","Solid")


def esplanade():
    with district("WestApproach"):
        route([(-57,126),(-131,145),(-203,146),(-262,116),(-321,113)],24)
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
    with district("EsplanadeTerrace"):
        box(-552,42,0,226,135,4.5,"cream_dark","Walk")
        box(-552,42,4.5,226,135,.12,"paving_light",paint_top=True)
        deco_hall(-567,32,72,74,4.61)
        pool(-489,52,4.62,19,63)
        # The bridge crosses a north-south lower service passage.
        box(-444,128,3.98,105,16,.58,"stone","Walk",paint_top=True)
        for zz in (120.1,135.9):
            box(-444,zz,4.53,105,.47,1.3,"cream","Solid")
        for xx in (-489,-464,-415,-393):
            box(xx,128,0,1.84,6.67,4.05,"stone","Solid")
        box(-367,119,0,40,37,4.56,"stone","Walk",paint_top=True)
        ramp(-335,118,4.56,0,15,24,-90)
        steps(-367,147,4.56,0,28)
        ramp(-411,175,4.56,0,12,79)
        for i in range(12):
            zz=104-i*12
            kiosk(-652,zz,angle=-90,color="maroon" if i%3 else "red",
                  damaged=i%4!=1,style=1,y=4.62 if zz>=-25 else 0)
        for x,z in ((-467,75),(-450,20),(-603,85),(-389,122)):
            lamp(x,z,4.63)
        ramp(-637,-44,0,4.5,16,37)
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
        route([(-28,67),(-70,-38),(-138,-101),(-126,-167),(-204,-241),
               (-232,-289)],23)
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
            polygon([(0,0),(r*math.cos(a),r*math.sin(a)),
                     (r*math.cos(b),r*math.sin(b))],[10.65,7.75,7.75],
                    "maroon" if i%2 else "white")
            xx,zz=math.cos(a)*r*.72,math.sin(a)*r*.72
            column(xx,zz,.57,.09,7.36,"gold",6)
            gem(xx,zz,2.13,2.34,1.52,1.76,"cream" if i%2 else "teal")


def midway():
    with district("MidwayApproach"):
        route([(60,125),(145,156),(208,155),(276,115),(362,147)],24)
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
                box(x,z+side*1.19,.43,4.8,.41,.18,"wood","Solid")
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
                if i%8:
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
        for i in range(34):
            xx,zz=cx+RNG.uniform(-62,62),cz+RNG.uniform(-34,34)
            fallen(xx,zz,.086,RNG.uniform(0,360),
                   ("blue","maroon","cream","green","gold","brick")[i%6],
                   ("denim","wood_dark","cream_dark")[i%3],i%4==0)
        for i in range(15):
            step=RNG.randrange(2,12)
            a=RNG.choice((.1,.6,1.16,1.72,2.58,3.19,4.02,4.64,5.4))
            xx,zz=ellipse(cx,cz,rx-43+step*1.9,rz-39+step*1.9,a)
            fallen(xx,zz,1.14+step*.66,-math.degrees(a)+82,
                   ("denim_light","brick","gold","cream","green")[i%5], "denim",i%3==0)
    with district("CottonBowlConcessions"):
        # Both supply points sit at the field-side end of the service tunnel.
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
        fallen(409,-355,.07,147,"cream","maroon",True)
        fallen(449,-372,.076,51,"teal")
        debris(413,-358,0,16)
        debris(450,-356,0,13)
        marker("StadiumExit",gx-74*math.cos(gate_a),gz-65*math.sin(gate_a),2.02)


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
                tree(x+RNG.uniform(-4,4),z+RNG.uniform(-4,4),RNG.uniform(1.0,1.62))
        for x,z in ((-128,233),(-183,199),(-263,230),(102,247),(173,264),
                    (136,-205),(244,-164),(357,-227),(80,306),(-140,409)):
            tree(x,z,1.52)


def material_library():
    materials={}
    for name,code in PALETTE.items():
        mat=bpy.data.materials.new(name)
        mat.diffuse_color=rgba(code)
        mat.use_nodes=True
        shader=mat.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value=mat.diffuse_color
        shader.inputs["Roughness"].default_value=.94 if name!="water" else .36
        materials[name]=mat
    return materials


def save():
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
        is_proxy=name.startswith(("Solid_","Walk_","PaintWalk_"))
        geometry=bpy.data.meshes.new(name)
        geometry.from_pydata(vertices,[],faces)
        assert not geometry.validate(clean_customdata=False), f"Invalid mesh faces: {name}"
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
    bpy.ops.export_scene.gltf(filepath=str(ROOT/"Stage3_TexasFair.glb"),export_format="GLB",
                              export_yup=True,export_apply=False,export_vertex_color="NONE")
    rows = [", ".join(f"{value:.6g}" for value in item) for item in PAINT_BOXES]
    data = ('[gd_resource type="Resource" load_steps=2 format=3]\n\n'
            '[ext_resource type="Script" path="res://scripts/texas_fair_paint_data.gd" id="1"]\n\n'
            '[resource]\nscript = ExtResource("1")\nboxes = PackedFloat32Array(\n')
    vendors = [", ".join(f"{value:.7g}" for value in item) for item in VENDORS]
    menus = ", ".join(f'"{name}"' for name,_ in FOOD_MENU)
    (ROOT/"Stage3_TexasFair_paint.tres").write_text(
        data+",\n".join(rows)+"\n)\nvendors = PackedFloat32Array(\n"+
        ",\n".join(vendors)+f"\n)\nmenu_names = PackedStringArray({menus})\n",
        encoding="utf-8")
    assert abs(MARKERS["BigTexCrown"][2]-MARKERS["BigTexFeet"][2]-38.4)<1e-7
    print("Texas Fair: ",len(BATCHES),"meshes plus",len(MARKERS),"markers")


landscape()
entrance_and_hub()
esplanade()
livestock()
midway()
stadium()
roadside_food()
save()


