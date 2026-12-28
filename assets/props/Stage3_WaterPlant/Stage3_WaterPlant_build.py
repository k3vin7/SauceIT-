"""Texas water park. Metric templates and working parts for the fair.
Blender 5.2 --background --factory-startup --python Stage3_WaterPlant_build.py
Then run tools/Invoke-GodotCheck.ps1 -Script res://tools/bake_texas_water_plant.gd.
Local axes below are Godot's (+Y up and +Z front). Y-axis fittings have
their origin at their centre so the same joint works on vertical pipes.
"""
from contextlib import contextmanager
from math import cos, pi, sin, tau
from pathlib import Path
import json

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
NAME = HERE.name
OUT = HERE.parents[3] / "outputs" / "texas_pipeworks"

# Shader classes are stored in the first component of the Finish UV map.
# Type 1 takes the placement's paint colour. Hardware retains its own finish.
PALETTE = {
    'coat': (1, '277ebe'), 'teal': (0, '168589'), 'navy': (0, '17405a'),
    'lagoon': (0, '38c9c5'), 'cream': (0, 'fff0cd'), 'coral': (0, 'e24d31'),
    'blue': (0, '247ebe'), 'sun': (0, 'ffb526'), 'iron': (2, '486073'),
    'steel': (2, '9eb5c1'), 'chrome': (2, 'd5e3e6'), 'bronze': (3, 'cf8132'),
    'brass': (3, 'f6b541'), 'gasket': (4, '162936'), 'black': (4, '0d1b26'),
    'rubber': (4, '314956'), 'ivory': (5, 'fff2d7'), 'float': (5, '2accc3'),
    'yolk': (5, 'ffbd32'), 'berry': (5, 'f15037'), 'lens': (6, '44e4f1'),
    'cast': (7, '93c2ce'), 'tick': (4, '173447'), 'go': (0, '39c083'),
    'warning': (0, 'ff7352'), 'shade': (2, '354359'), 'ceramic': (4, 'fff1cf'),
    'aqua': (0, '26afcd'), 'sleeve': (8, '30bdbc'),
    'lemon': (5, 'ffd029'), 'wing': (5, 'ffb31a'), 'bill': (5, 'ff6926'),
    'mouth': (4, 'a83923'), 'orange': (5, 'ff9023'), 'boot': (4, '88492e'),
    'hide': (4, 'c37a3a'), 'bead': (4, '102337'), 'pearl': (5, 'fffff5'),
}
X, Y, Z = Vector((1,0,0)), Vector((0,1,0)), Vector((0,0,1))
ZERO = (0,0,0)
def rx(a): return Matrix.Rotation(a, 3, 'X')
def ry(a): return Matrix.Rotation(a, 3, 'Y')
def rz(a): return Matrix.Rotation(a, 3, 'Z')
FRONT = rx(pi/2)
SIDE = rz(-pi/2)
at = Vector(ZERO)
rot = Matrix.Identity(3)
parts = {}
verts, polys, inks, corner_normals, shades = [], [], [], [], []
index = {}


@contextmanager
def frame(pos=ZERO, basis=None):
    global at, rot
    loc, orientation = at, rot
    at = loc + orientation @ Vector(pos)
    if basis is not None:
        rot = orientation @ basis
    try:
        yield
    finally:
        at, rot = loc, orientation


def point(v):
    xyz = tuple(round(a,6) for a in (at + rot @ Vector(v)))
    if xyz not in index:
        index[xyz] = len(verts)
        verts.append(xyz)
    return index[xyz]


def face(vertices, pigment, normals=None, ao=1.):
    assert len(set(vertices)) == len(vertices)
    a,b,c = (Vector(verts[i]) for i in vertices[:3])
    normal = (b-a).cross(c-a)
    assert normal.length > 1e-8
    normal.normalize()
    if normals is None:
        ns = [tuple(normal)]*len(vertices)
    else:
        ns = [tuple(round(k,6) for k in (rot @ Vector(v)).normalized()) for v in normals]
        assert all(normal.dot(Vector(n)) > -.001 for n in ns), (vertices, pigment, normal, ns)
    polys.append(vertices)
    inks.append(pigment)
    corner_normals.extend(ns)
    shades.extend(ao if isinstance(ao,(list,tuple)) else [ao]*len(vertices))


def finish(key):
    assert key not in parts and verts and len(inks)==len(polys)
    parts[key] = dict(name=key, vertices=list(verts), faces=list(polys), inks=list(inks),
                      normals=list(corner_normals), ao=list(shades))
    for data in (verts, polys, inks, corner_normals, shades, index):
        data.clear()


def turn(profile, tint, n=16, *, caps=True, flat=False, span=tau, start=0., ao=None, closed=False, smooth=False):
    """Sweep a radius/height profile, retaining crisp lathe steps and rounded sides."""
    angles = [start+span*i/n for i in range(n+1)]
    axis = [Vector((cos(t),0,-sin(t))) for t in angles]
    rows = [[point(r*u + h*Y) for u in axis] for r,h in profile]
    complete = abs(span-tau)<.00001
    if complete:
        for row in rows:
            row[-1]=row[0]
    if closed:
        rows[-1]=rows[0]
    if ao is None:
        ao = [1.]*len(profile)
    def slope(a,b):
        dr,dy=profile[b][0]-profile[a][0],profile[b][1]-profile[a][1]
        return [u*dy - Y*dr for u in axis]
    for k, (row,next_row) in enumerate(zip(rows, rows[1:])):
        ns = slope(max(0,k-1) if smooth else k,k+1)
        top = slope(k,min(len(profile)-1,k+2)) if smooth else ns
        for i in range(n):
            paint = tint(k,i) if callable(tint) else (tint[k] if isinstance(tint,list) else tint)
            face([row[i],row[i+1],next_row[i+1],next_row[i]],paint,
                 None if flat else [ns[i],ns[i+1],top[i+1],top[i]],
                 [ao[k],ao[k],ao[k+1],ao[k+1]])
    if caps:
        assert complete and not closed
        base = tint(0,0) if callable(tint) else (tint[0] if isinstance(tint,list) else tint)
        end = tint(len(rows)-2,0) if callable(tint) else (tint[-1] if isinstance(tint,list) else tint)
        face(list(reversed(rows[0][:-1])),base,ao=ao[0])
        face(rows[-1][:-1],end,ao=ao[-1])


def cyl(pos, radius, length, ink, n=14, basis=None, bevel=0., flat=False):
    half = length/2
    profile=[(radius,-half),(radius,half)]
    if bevel:
        assert 0<bevel<min(radius,half)
        profile=[(radius-bevel,-half),(radius,-half+bevel),(radius,half-bevel),(radius-bevel,half)]
    with frame(pos,basis):
        turn(profile,ink,n,flat=flat)


def bar(a,b,r,ink,n=10):
    d=Vector(b)-Vector(a)
    cyl(Vector(a)+d*.5,r,d.length,ink,n,Y.rotation_difference(d.normalized()).to_matrix())


def hoop(r,w,ink,n=32,m=8,*,h=0.,span=tau,angle=0.,rise=1.,ao=1.):
    rows, normals, shadow=[],[],[]
    for j in range(m+1):
        cs,sn=cos(tau*j/m),sin(tau*j/m)
        ring,ns=[],[]
        for i in range(n+1):
            t=angle+span*i/n
            axis=Vector((cos(t),0,-sin(t)))
            ring.append(point(axis*(r+w*cs)+Y*(h+sn*w*rise)))
            ns.append(axis*cs+Y*(sn/rise))
        if abs(span-tau)<.00001:
            ring[-1]=ring[0]
        rows.append(ring)
        normals.append(ns)
        shadow.append(ao*(.87 + .13*sn))
    rows[-1]=rows[0]
    for j in range(m):
        for i in range(n):
            corners=[(j,i),(j,i+1),(j+1,i+1),(j+1,i)]
            face([rows[v][u] for v,u in corners],ink(i) if callable(ink) else ink,
                 [normals[v][u] for v,u in corners],[shadow[v] for v,u in corners])


def plate(pos,size,ink,cut=.0,edge=0.,basis=None,side=None):
    """Bevelled rectangular face, looking along local +Z."""
    a,b,c=(v*.5 for v in size)
    assert 0<=cut<min(a,b) and edge<min(a,b,c)
    def rim(z,e):
        x,y=a-e,b-e
        d=max(cut-e*.5,0.)
        outline=[(-x,-y),(x,-y),(x,y),(-x,y)] if not cut else [
            (-x+d,-y),(x-d,-y),(x,-y+d),(x,y-d),(x-d,y),(-x+d,y),(-x,y-d),(-x,-y+d)]
        return [point((u,v,z)) for u,v in outline]
    with frame(pos,basis):
        rows=[rim(-c,0.),rim(c-edge,0.)]
        if edge: rows.append(rim(c,edge))
        face(list(reversed(rows[0])),ink)
        for k,(a0,b0) in enumerate(zip(rows,rows[1:])):
            for i in range(len(a0)):
                j=(i+1)%len(a0)
                face([a0[i],a0[j],b0[j],b0[i]],side if side and k==0 else ink)
        face(rows[-1],ink)


def loft(rings, ink, n=20, ao=None):
    """Smooth oval cross-sections with individual depths and fore/aft offsets."""
    def ellipse(ring,t):
        y,xr,zr,z=ring
        return Vector((xr*cos(t),y,z-zr*sin(t)))
    rows,normals=[],[]
    for k,ring in enumerate(rings):
        p,q=rings[max(0,k-1)],rings[min(len(rings)-1,k+1)]
        row,ns=[],[]
        for j in range(n):
            t=j*tau/n
            row.append(point(ellipse(ring,t)))
            circum=Vector((-ring[1]*sin(t),0,-ring[2]*cos(t)))
            ns.append(circum.cross(ellipse(q,t)-ellipse(p,t)).normalized())
        rows.append(row)
        normals.append(ns)
    for i in range(len(rings)-1):
        for j in range(n):
            k=(j+1)%n
            corners=((i,j),(i,k),(i+1,k),(i+1,j))
            face([rows[a][b] for a,b in corners],ink(j) if callable(ink) else ink,
                 [normals[a][b] for a,b in corners], [ao[a] for a,b in corners] if ao else 1.)
    for cap in [list(reversed(rows[0])),rows[-1]]:
        face(cap,ink(0) if callable(ink) else ink)


def oval(pos, radii, ink, n=14, m=7, basis=None):
    with frame(pos,basis):
        a,b,c=radii
        angles=[(j/m-.5)*(pi-.18) for j in range(m+1)]
        loft([(b*sin(t),a*cos(t),c*cos(t),0) for t in angles],ink,n)


def bolts(radius, height, count, size, depth, pigment='chrome', phase=0.):
    for i in range(count):
        t=phase+i*tau/count
        cyl((cos(t)*radius,height,-sin(t)*radius),size,depth,pigment,6,ry(t),flat=True)


def pipe_parts():
    # The straight sections and tangent arcs use the same 16-sample cross section.
    turn([(1.,-.5),(1.,.5)],'coat',16,caps=False)
    finish('Pipe')
    hoop(2.1,1.,'coat',10,16,span=pi/2)
    finish('Elbow')
    # Split compression fitting. Inset black gaskets leave a thin dark join.
    turn([(1.013,-.66),(1.075,-.62),(1.075,-.49),(1.225,-.45),(1.28,-.36),
          (1.28,-.14),(1.19,-.10),(1.19,.10),(1.28,.14),(1.28,.36),
          (1.225,.45),(1.075,.49),(1.075,.62),(1.013,.66)],
         ['gasket','iron','steel','chrome','coat','bronze','gasket','bronze','coat',
          'chrome','steel','iron','gasket'],16,caps=False,
         ao=[.56,.78,.83,.94,1,1,.81,.65,.92,1,1,.85,.75,.57])
    for side in (-1,1):
        bolts(1.143,side*.497,6,.094,.166,'iron',pi/6)
    finish('Union')
    # Half flange used at wall penetrations, taps and the ends of valves.
    turn([(1.02,-.57),(1.32,-.48),(1.32,-.28),(1.50,-.28),(1.50,-.08),
          (1.39,0.),(1.15,0.),(1.07,.13),(1.07,.33),(1.01,.41)],
         ['gasket','gasket','iron','steel','chrome','iron','steel','coat','gasket'],16,caps=False,
         ao=[.65,.68,.72,1,1.,.94,.92,.72,.8,.74])
    bolts(1.278,.05,8,.096,.122,'brass',pi/8)
    finish('Port')
    turn([(1.01,-.235),(1.105,-.18),(1.105,.18),(1.01,.235)],
         ['iron','coat','chrome'],16,caps=False,ao=[.7,1.,1.,.7])
    finish('Band')
    # Saddles at the elbows sit inside the original post footprint.
    turn([(.34,.015),(.37,.046),(.37,.29),(.292,.41),(.292,.77),(.253,.84),
          (.17,.84),(.16,4.68),(.247,4.73),(.247,5.03),(.31,5.07),(.31,5.36)],
         ['iron','navy','steel','iron','chrome','gasket','steel','iron','sun','iron','steel'],12)
    for y in [.54,.714]:
        cyl((0,y,0),.302,.056,'sun',12)
    bolts(.312,.322,6,.044,.079,'iron')
    finish('Strut')
    # A cast saddle clamps the valve stem to the horizontal trunk.
    with frame(ZERO,SIDE):
        turn([(.444,-.749),(.502,-.697),(.502,-.607),(.474,-.566),(.474,.566),
              (.502,.607),(.502,.697),(.444,.749)],
             ['iron','steel','iron','blue','iron','steel','iron'],20,caps=False,
             ao=[.74,1.,.99,.73,.89,1.,.98,.73])
    turn([(.442,-.406),(.491,-.362),(.453,-.242),(.421,-.083)],
         ['iron','blue','blue'],20,caps=False)
    for side in [-1,1]:
        plate((.594*side,.004,.483),(.165,.197,.068),'iron',.037,.012)
        cyl((.594*side,.004,.523),.057,.064,'brass',6,FRONT,flat=True)
    finish('Tee')
    # The outlet pivot is at the actual water surface, even when dry.
    turn([(1.03,-1.39),(1.12,-1.29),(1.12,-1.01),(1.03,-.95),(.99,-.39),
          (1.13,-.36),(1.13,-.19),(1.03,-.06),(.92,-.06),(.91,-.01),(.86,0.)],
         ['iron','brass','iron','steel','iron','navy','chrome','steel','rubber','black'],16)
    finish('Nozzle')
    # Blind end of a header. The front is recessed around a hex plug.
    turn([(.89,-1.),(1.,-.84),(1.,-.51),(.965,-.47),(.965,.38),
          (1.06,.41),(1.06,.63),(.985,.71),(.855,.71),(.814,.643),(.77,.624)],
         ['iron','steel','iron','coat','gasket','steel','chrome','steel','iron','navy'],16)
    cyl((0,.709,0),.426,.211,'bronze',12,bevel=.04)
    cyl((0,.851,0),.307,.191,'brass',6,bevel=.038,flat=True)
    bolts(.69,.717,6,.071,.153,'chrome')
    finish('Plug')
    # Paint a pair of chevrons on each lower quadrant. These sit below
    # the highlight band so pedestrians can see them from either side.
    for center in (.757,pi-.757):
        for y in [-.365,.28]:
            for i in range(-3,3):
                strip=[]
                for j in (i,i+1):
                    t=center + j*.155
                    pos=y+.276-.184*abs(j)
                    strip.append([point((1.015*cos(t),pos+offset,-1.015*sin(t))) for offset in (-.135,.135)])
                face([strip[0][0],strip[1][0],strip[1][1],strip[0][1]],'ivory')
    finish('Arrow')


def valve_parts():
    # Socketed base with anchor nuts, a rolled pipe, and bolted bonnet.
    turn([(.61,.05),(.67,.115),(.67,.22),(.64,.27),(.455,.27),(.405,.38),
          (.405,.585),(.425,.64),(.425,.735),(.385,.765),(.385,4.70),
          (.43,4.75),(.43,4.99),(.50,5.05),(.50,5.23),(.43,5.31),(.43,5.61)],
         ['iron','navy','steel','iron','steel','navy','bronze','sun','gasket','blue','iron',
          'steel','gasket','sun','steel','blue'],20,ao=[.45,.58,.85,1,1,.69,.88,.91,1,.66,
          .94,.84,1,.76,1,.94,.85])
    bolts(.535,.314,8,.072,.105,'chrome')
    for y in [1.02,2.63,3.4,4.47]:
        cyl((0,y,0),.423,.12,'iron',18,bevel=.025)
    # All stand elements use the pipe axis. The handwheel origin is 0.7 m in front.
    with frame((0,1.77,0),FRONT):
        turn([(.406,-.51),(.54,-.437),(.54,.079),(.675,.178),(.759,.188),
              (.798,.216),(.964,.232),(.995,.27),(.995,.374),(.953,.413),
              (.953,.456),(.89,.504),(.874,.529),(.715,.529),(.675,.493),
              (.65,.441),(.54,.441),(.41,.53),(.286,.53),(.286,.65)],
             ['iron','teal','navy','steel','iron','chrome','steel','navy','steel',
              'gasket','brass','brass','bronze','iron','gasket','shade','iron','steel','gasket'],32,
             ao=[.52,.7,.92,.79,.62,.88,1.,1.,1.,1.,.62,1.,1.,.98,.69,.62,.71,.62,.78,.72])
        bolts(.81,.553,8,.069,.071,'chrome',pi/8)
        hoop(.575,.033,'steel',24,6,h=.448)
    # A tapped union plugs the valve gauge into the riser. The bezel is
    # centred 0.523 m in front of the pipe axis.
    with frame((0,3.56,0),FRONT):
        cyl((0,.358,0),.234,.23,'brass',6,bevel=.026,flat=True)
        cyl((0,.419,0),.30,.093,'iron',16,bevel=.018)
    finish('Pedestal')
    # The handwheel rotates about the original +Z hub, inside the sauce target.
    with frame(ZERO,FRONT):
        hoop(.905,.139,'cast',42,10)
        for i in range(6):
            with frame(ZERO,ry(tau*i/6)):
                # Cast a tapered spoke with a raised rib. Axis is radial.
                with frame((.543,0,0),SIDE):
                    turn([(.117,-.321),(.115,-.261),(.074,.137),(.115,.263),(.138,.314)],
                         'cast',8,caps=False,ao=[.62,.77,1.,.84,.62])
                bar((.273,.096,0),(.84,.079,0),.03,'cast',7)
        turn([(.294,-.17),(.352,-.118),(.352,.077),(.299,.13),(.269,.138),
              (.269,.165),(.25,.183),(.17,.183),(.17,.196)],
             ['iron','cast','cast','cast','iron','chrome','steel','gasket'],20,
             ao=[.71,.73,1,1.,.83,.87,1.,.84,.59])
        cyl((0,.209,0),.157,.079,'brass',6,bevel=.014,flat=True)
        cyl((0,.246,0),.071,.027,'iron',12,bevel=.006)
        bolts(.301,.104,6,.036,.066,'steel',pi/6)
    finish('Handwheel')


def tank_parts():
    # Nominal Ø4 m x 8 m shell. Only the cylindrical vessel scales. Fittings
    # have their own frames so fasteners and sight glass stay the same size.
    rings=[(2.039,.006,.54),(2.098,.105,.75),(2.098,.315,.91),(2.044,.4,1.),
           (2.003,.41,.63),(2.,.56,.81),(2.,.71,1.)]
    paints=['iron','navy','steel','iron','gasket','coat']
    for y in (2.35,6.44,7.83):
        rings.extend([(2.,y-.215,.96),(2.,y-.121,.66),(2.043,y-.111,.91),
                      (2.075,y-.071,1.),(2.075,y+.051,.98),(2.049,y+.092,1.),
                      (2.005,y+.115,.84),(2.,y+.116,.63),(2.,y+.214,1.)])
        paints.extend(['coat','coat','iron','steel','steel','chrome','steel','iron','coat'])
    rings.extend([(1.927,8.112,.94),(1.663,8.284,1.),(1.251,8.43,1.),(.723,8.509,.92),(.69,8.512,.65)])
    paints.extend(['coat','coat','coat','coat','iron'])
    turn([(r,h) for r,h,_ in rings],paints,32,ao=[a for _,_,a in rings])
    # Painted hazard stripe and fine seam below the top hoop.
    turn([(2.007,6.802),(2.007,6.89),(2.007,6.955),(2.007,7.285)],
         ['cream','coat','sun'],32,caps=False)
    for y in (2.343,6.438):
        for i in range(12):
            with frame(ZERO,ry(tau*(i+.5)/12)):
                plate((0,y,2.062),(.158,.206,.067),'iron',.024,.012)
                cyl((0,y,2.11),.047,.049,'chrome',6,FRONT,flat=True)
    turn([(.69,8.489),(.69,8.58),(.753,8.58),(.753,8.665),(.695,8.709),(.58,8.709),(.5,8.793)],
         ['iron','gasket','steel','chrome','iron','navy'],20)
    bolts(.629,8.729,8,.04,.055)
    bar((-.241,8.78,0),(-.241,8.94,0),.045,'iron')
    bar((.241,8.78,0),(.241,8.94,0),.045,'iron')
    bar((-.26,8.935,0),(.26,8.935,0),.05,'brass')
    finish('Reservoir')
    # Precision glass tube and graduated backing plate on the tank wall.
    plate((0,0,.041),(.622,3.545,.203),'navy',.119,.03)
    plate((0,0,.14),(.57,3.47,.064),'steel',.108,.02)
    plate((0,0,.178),(.484,3.37,.066),'gasket',.077,.025)
    cyl((-.066,.985,.26),.1,1.02,'iron',16)
    cyl((-.066,-.462,.26),.103,1.90,'lens',16)
    cyl((-.066,.486,.26),.117,.085,'sun',16,bevel=.018)
    cyl((-.066,.556,.26),.093,.018,'chrome',16)
    for i in range(19):
        y=(i-9)*.146
        plate((.143 if i%3 else .115,y,.213),(.104 if i%3 else .162,.033,.023),
              'ceramic' if i<17 else 'warning')
    for sign in (-1,1):
        y=sign*1.476
        cyl((-.066,y,.264),.158,.232,'brass',10,bevel=.026,flat=True)
        cyl((-.066,y-sign*.143,.264),.131,.064,'steel',14)
        cyl((-.066,y+sign*.104,.129),.101,.296,'iron',10,FRONT)
        plate((-.066,y+sign*.116,.259),(.254,.137,.227),'steel',.031,.022)
        for x in (-.217,.217):
            cyl((x,1.64*sign,.18),.036,.05,'chrome',6,FRONT,flat=True)
    finish('Sight')
    # Lone-star enamel seal. The recessed field sits on a rolled metal edge.
    with frame(ZERO,FRONT):
        turn([(.428,-.104),(.521,-.023),(.532,.045),(.503,.079),(.454,.079),
              (.421,.061),(.411,.063)],['navy','iron','brass','brass','iron','navy'],28)
        outline=[]
        for i in range(10):
            t=pi/2+i*pi/5
            r=.354 if i%2==0 else .161
            outline.append(point((cos(t)*r,.068,-sin(t)*r)))
        pct=point((0,.131,0))
        for i in range(10):
            face([outline[i],outline[(i+1)%10],pct],'cream' if i%2 else 'ceramic')
    finish('Badge')
    # Flat feet and yellow handrails sit clear of the rolled hoops.
    for x in [-.44,.44]:
        cyl((x,4.42,.21),.062,8.45,'sun',10,bevel=.021)
        for y in (.42,2.37,4.7,6.42,7.88):
            cyl((x,y,.055),.052,.419,'iron',8,FRONT)
            cyl((x,y,.187),.078,.153,'steel',10)
            cyl((x,y,.27),.043,.047,'iron',6,FRONT,flat=True)
    for i in range(20):
        cyl((0,.557+i*.404,.216),.043,.891,'steel',8,SIDE)
    finish('Ladder')


def pump_parts():
    # A rolled jacket for the pair of fixed pump tanks, fitted over the
    # original vessel. The footprint and the buried foundation stay put.
    rings=[(3.687,.056),(3.687,.306),(3.634,.357)]
    ink=['iron','steel']
    for y in (.44,2.43,5.78,8.03):
        if y>.5:
            rings.extend([(3.53,y-.265),(3.53,y-.132)])
            ink+=['coat','coat']
        rings.extend([(3.565,y-.106),(3.593,y-.066),(3.593,y+.072),(3.564,y+.115),
                      (3.534,y+.118),(3.53,y+.236)])
        ink+=['iron','chrome','steel','steel','iron','coat']
    rings.extend([(3.58,8.285),(3.58,8.361),(3.441,8.512),(2.64,8.83),
                  (1.59,9.04),(1.217,9.048),(1.217,9.193),(1.142,9.265)])
    ink+=['iron','steel','coat','coat','coat','steel','iron','navy']
    turn(rings,ink,40)
    turn([(3.539,6.1),(3.539,6.19),(3.539,6.25),(3.539,6.66)],
         ['cream','coat','sun'],40,caps=False)
    for x in [-.49,.49]:
        cyl((x,4.435,3.555),.074,8.88,'sun',10,bevel=.023)
        for y in (.44,2.43,5.78,8.03):
            cyl((x,y,3.555),.095,.21,'iron',10,bevel=.024)
    for i in range(22):
        cyl((0,.456+.39*i,3.56),.082,1.,'steel',10,SIDE)
    finish('Jacket')
    # Relief valve to the pool. The spray exits the centre of the dark bore.
    with frame((0,.95,5.55),FRONT):
        turn([(.628,-2.3),(.816,-2.02),(.816,-1.904),(.651,-1.847),(.611,-1.735),
              (.611,1.655),(.708,1.74),(.708,1.95),(.622,2.049),(.618,2.611)],
             ['iron','steel','iron','chrome','teal','gasket','brass','steel','teal'],20)
        bolts(.729,-1.874,8,.045,.078,'brass')
    cyl((0,1.943,8),.648,2.32,'teal',20,bevel=.089)
    for y in [1.51,2.63]:
        turn([(.653,y-.151),(.743,y-.105),(.743,y+.094),(.665,y+.137)],
             ['iron','steel','chrome'],20,caps=False)
    with frame((0,3.05,8),FRONT):
        turn([(.458,-.68),(.652,-.53),(.681,.55),(.681,.665),(.763,.742),(.763,.903),
              (.704,.983),(.775,1.028),(.775,1.163),(.716,1.227),(.489,1.227),
              (.44,1.197),(.418,1.09)],
             ['steel','teal','iron','chrome','steel','gasket','iron','brass','brass',
              'bronze','gasket','black'],24)
        # The existing jet emerges between these lips.
        cyl((0,1.248,0),.518,.05,'black',24)
        hoop(.501,.045,'chrome',24,6,h=1.275)
        bolts(.632,1.252,8,.067,.069,'chrome',pi/8)
    finish('PumpElbow')
    # The central pumps count five working attractions. A local instrument
    # has four intervals matching the amount of oil on that single valve.
    pressure_gauge('Manometer',5)
    pressure_gauge('ValveGauge',4)
    plate((0,.258,0),(.104,1.048,.053),'coral',.044,.012)
    cyl((0,0,.033),.166,.082,'iron',18,FRONT,bevel=.019)
    cyl((0,0,.079),.086,.026,'brass',6,FRONT,flat=True)
    finish('Needle')


def pressure_gauge(name,intervals):
    with frame(ZERO,FRONT):
        turn([(.843,-.24),(1.034,-.181),(1.065,.093),(1.11,.107),(1.11,.184),
              (1.075,.239),(.978,.239),(.939,.191),(.908,.167),(.885,.167)],
             ['iron','navy','gasket','steel','chrome','steel','iron','gasket','ceramic'],40)
        hoop(.928,.026,'brass',40,6,h=.198)
        # On the front of this part +Y local points to the camera.
        # The pointer only enters green on the final step.
        ends=.23+1.34/intervals
        for a,span,swatch in [(.18,ends-.18,'go'),(ends+.018,pi-2*ends-.036,'sun'),
                              (pi-ends,ends-.18,'warning')]:
            turn([(.872,.18),(.705,.18)],swatch,16,span=span,start=a,caps=False)
        for i in range(21):
            major=i%(20//intervals)==0
            a=-1.34+2.68*i/20.
            with frame(ZERO,ry(a)):
                plate((0,.19,-(.606 if major else .649)),(.053 if major else .024,.031,
                      .159 if major else .084),'tick')
        # A blue enamel drop and two fine rules label the water gauge.
        for side in (-1,1):
            plate((side*.321,.185,.508),(.251,.018,.021),'tick')
            plate((side*.277,.185,.567),(.165,.018,.013),'tick')
        cyl((0,.182,.561),.12,.019,'blue',22)
        face([point((-.108,.193,.512)),point((.108,.193,.512)),point((0,.193,.31))],'blue')
        cyl((-.047,.195,.585),.024,.008,'ivory',10)
        bolts(1.022,.249,6,.032,.04,'iron',pi/6)
    finish(name)


def sun_sail():
    # Dimensions in metres, relative to the corner of the coping. A high
    # diagonal edge keeps the fabric clear of the overhead feed and elbows.
    posts = [Vector(p) for p in [(0.,4.87,0.),(9.04,7.09,0.),(0.,6.55,14.48)]]
    center=sum(posts,Vector(ZERO))/3.
    anchors=[]
    for top in posts:
        foot=Vector((top.x,0,top.z))
        cyl(foot+Y*.044,.207,.088,'iron',12,bevel=.019)
        cyl(foot+Y*.183,.156,.266,'steel',12,bevel=.017)
        bar(foot+Y*.206,top+Y*.16,.108,'navy',12)
        cyl(top,.128,.132,'steel',12,bevel=.013)
        cyl(top+Y*.177,.119,.099,'chrome',12,bevel=.019)
        direction=(center-top).normalized()
        tip=top+direction*.504
        bar(top,tip,.036,'steel',8)
        bar(top+direction*.165,top+direction*.335,.066,'chrome',8)
        cyl(foot+Y*.347,.118,.069,'brass',12)
        anchors.append(tip)
    a,b,c=anchors
    # Triangulated, slightly scalloped tension fabric. The underside must
    # be visible from the pool and the upper surface on the paper map.
    def cloth(u,v):
        w=1-u-v
        edge=(u*v+v*w+w*u)
        p=a*w+b*u+c*v
        p+=(center-p)*(.56*edge)
        p.y-=1.62*edge
        return p
    def patch(points):
        face([point(p+Y*.009) for p in points],'sleeve')
        face([point(p-Y*.009) for p in reversed(points)],'sleeve',ao=.95)
    steps=8
    for i in range(steps):
        for j in range(steps-i):
            p=cloth(i/steps,j/steps)
            q=cloth((i+1)/steps,j/steps)
            r=cloth(i/steps,(j+1)/steps)
            patch([p,r,q])
            if i+j+1<steps:
                patch([q,r,cloth((i+1)/steps,(j+1)/steps)])
    for i in range(steps):
        t,t1=i/steps,(i+1)/steps
        for p,q in [(cloth(t,0),cloth(t1,0)),(cloth(0,t),cloth(0,t1)),(cloth(t,1-t),cloth(t1,1-t1))]:
            bar(p,q,.041,'ivory',6)
    finish('SunSail')


def pool_steps():
    # Tubular stainless entry rails turn back into the pool. The two rubber
    # bumpers sit below the common waterline rather than over the walkway.
    for x in [-.553,.553]:
        with frame((x,0,0)):
            cyl((0,.024,0),.173,.048,'iron',14,bevel=.011)
            cyl((0,.073,0),.122,.082,'steel',14,bevel=.016)
            bar((0,.076,0),(0,.658,0),.064,'chrome')
            with frame((0,.658,-.453),ry(-pi/2) @ FRONT):
                hoop(.453,.064,'chrome',14,10,span=pi)
            bar((0,.658,-.906),(0,-.553,-.906),.064,'chrome')
            for z in [0.,-.906]:
                cyl((0,.344,z),.072,.408,'teal',12,bevel=.007)
            cyl((0,-.518,-.906),.083,.106,'rubber',10,bevel=.015)
    for y in [-.041,-.387]:
        plate((0,y,-.904),(1.14,.083,.286),'steel',.019,.014)
        for z in [-.984,-.904,-.824]:
            plate((0,y+.043,z),(.938,.015,.04),'navy')
    finish('PoolSteps')


def pool_caution():
    # A low, weighted caution sign on the deck. The crossed-out diver is
    # painted on both faces; no lettering, emissive material or billboard.
    plate((0,.048,0),(.84,.096,.424),'rubber',.042,.016)
    plate((0,.106,0),(.78,.065,.347),'iron',.023,.012)
    for x in [-.211,.211]:
        plate((x,.219,0),(.126,.23,.154),'black',.018,.013)
        plate((x,1.32,0),(.079,.171,.098),'black',.014,.013)
    bar((-.238,1.378,0),(.238,1.378,0),.048,'rubber')
    plate((0,.769,0),(.788,1.061,.12),'black',.081,.019)
    for angle in [0,pi]:
        with frame(ZERO,ry(angle)):
            plate((0,.769,.063),(.719,.99,.025),'sun',.052,.01)
            for j in range(5):
                plate(((j-2)*.117,1.183,.079),(.067,.092,.012),'navy',basis=rz(-.532))
            with frame((0,.782,.078)):
                cyl(ZERO,.315,.012,'ivory',32,FRONT)
                def line(path,width=.02):
                    for a,b in zip(path,path[1:]):
                        bar((*a,.015),(*b,.015),width,'tick',6)
                line([(-.208,.084),(-.082,.144),(.018,.073)],.029)
                line([(-.176,.017),(-.071,.123)])
                line([(.015,.069),(.068,-.039),(.199,-.099)],.022)
                cyl((.111,.038,.016),.047,.017,'tick',16,FRONT)
                line([(i*.048,-.163+.019*(i%2)) for i in range(-4,5)],.016)
                with frame((0,0,.04),FRONT):
                    turn([(.323,0),(.268,0)],'coral',36,caps=False)
                plate((0,0,.042),(.603,.051,.01),'coral',basis=rz(pi/4))
            plate((0,.369,.079),(.451,.045,.012),'navy')
    finish('PoolCaution')


def wave_tiles():
    # A Texas pool-house frieze built as a single slab. Only the coloured
    # front faces need seams. The mortar sits behind them, clear of the eave.
    repeat=[
        'SSOSSSSSSSSSSSOS',
        'SSSSSSWWWWWWSSSS',
        'SSSSWWTTTTWWWWSS',
        'SSSWWTBBBBBWWWWS',
        'SSWWTBBBBWWSSWWS',
        'SWWTBBBBWSSSSSSS',
        'WWTBBBBBWSSSSSSW',
        'TTBBBBBBBWWSSWWT',
        'BBBBBBBBBAWWWWAA',
        'BBBBAAAAAAATTAAB',
    ]
    palette={'S':'sun','O':'coral','W':'ivory','T':'lagoon','A':'aqua','B':'coat'}
    pitch=.15
    plate((0,0,0),(9.62,1.52,.39),'cream',edge=.016)
    for y,row in enumerate(repeat):
        assert len(row)==16
        for x,letter in enumerate(row*4):
            dx,dy=(x-31.5)*pitch,(4.5-y)*pitch
            face([point((dx+a*.072,dy+b*.072,.207)) for a,b in
                  [(-1,-1),(1,-1),(1,1),(-1,1)]],palette[letter])
    finish('WaveTile')


def pool_parts():
    sun_sail()
    pool_steps()
    pool_caution()
    wave_tiles()
    # Life rings share a 4:1 radius/tube ratio. Local tint applies only to vinyl.
    hoop(1.,.254,lambda i: 'ivory' if (i+1)%10<3 else 'sleeve',40,10,rise=.98)
    finish('LifeRing')
    # Turned fountain riser, water manifold and rolled edge.
    turn([(.44,.18),(.44,.49),(.39,.54),(.311,.54),(.29,.66),
          (.277,2.44),(.304,2.49),(.304,2.664),(.394,2.716),(.415,2.868),
          (.728,2.902),(.977,2.989),(1.448,3.041),(1.574,3.049),
          (1.662,3.092),(1.68,3.164),(1.647,3.204),(1.58,3.238)],
         ['navy','steel','chrome','lagoon','cream','brass','teal','steel','navy',
          'iron','cream','ivory','ivory','berry','ivory','ivory','coral'],40,
         ao=[.63,.62,.96,.91,1.,.69,.84,.92,.76,.68,.72,.86,.78,.84,1.,1.,1.,.83])
    bolts(.36,.564,8,.033,.063,'steel')
    # Low, curved scarlet dome. Spots follow the curvature rather than
    # lying on separate tilted discs with lifted edges.
    dome=[(1.643*cos(t),3.148+.826*sin(t)) for t in (.063,.28,.506,.729,.941,1.12,1.33)]
    turn(dome,'coral',40,smooth=True)
    def shell(theta,latitude):
        vec=Vector((cos(theta)*cos(latitude),sin(latitude),-sin(theta)*cos(latitude)))
        normal=Vector((vec.x/1.643,vec.y/.826,vec.z/1.643)).normalized()
        return point((vec.x*1.654,3.148+vec.y*.834,vec.z*1.654)),normal
    for j in range(10):
        t=tau*j/10
        lat=.633 if j%2 else .527
        rad=.202 if j%2 else .16
        center,nc=shell(t,lat)
        circle=[]
        for k in range(14):
            a=tau*k/14
            circle.append(shell(t+rad*cos(a)/(1.64*cos(lat)),lat+rad*sin(a)/1.181))
        for k in range(14):
            a,na=circle[k]
            b,nb=circle[(k+1)%14]
            face([center,a,b],'ivory',[nc,na,nb])
    turn([(.45,3.911),(.462,3.978),(.418,4.044),(.333,4.063),(.326,4.162),(.266,4.217),
          (.25,4.222),(.25,4.323)],['gasket','sun','brass','brass','bronze','iron','chrome'],24)
    bolts(.38,4.065,8,.036,.052,'chrome')
    for i in range(9):
        with frame(ZERO,ry(-tau*i/9)):
            with frame((1.517,3.019,0),rz(.414)):
                cyl((0,.014,0),.108,.102,'iron',12,bevel=.016)
                cyl((0,-.041,0),.086,.039,'brass',12,bevel=.01)
                cyl((0,-.058,0),.064,.018,'black',12)
    finish('Mushroom')
    # The barrier is one curved tube, with a broad ivory stripe per quadrant.
    hoop(2.38,.134,lambda i: 'cream' if (i+3)%14<2 else 'sun',56,9)
    finish('DunkRail')
    turn([(2.298,.28),(2.408,.355),(2.419,.518),(2.415,.743),(2.416,1.433),
          (2.415,1.569),(2.415,1.774),(2.378,1.88),(2.267,1.884)],
         ['steel','navy','navy','blue','cream','blue','steel','teal'],36,
         ao=[.44,.64,.74,.86,1.,1.,.77,.91,.67])
    for i in range(12):
        with frame(ZERO,ry(tau*i/12)):
            plate((0,.99,2.413),(.115,1.597,.072),'steel',.033,.012)
            for y in (.77,1.641):
                cyl((0,y,2.468),.042,.049,'iron',6,FRONT,flat=True)
    finish('DunkBase')


def bucket_and_arch():
    # Spun bucket with a dark liner. The inside is as visible as the
    # outside when the barrel tips. Wind the return of the profile inward.
    turn([(.99,-1.158),(1.099,-1.139),(1.149,-1.062),(1.154,-1.018),(1.147,-.963),
          (1.484,.734),(1.559,.998),(1.618,1.044),(1.635,1.142),(1.604,1.191),
          (1.501,1.197),(1.452,1.128),(1.421,.954),(1.006,-.91),(.95,-1.033)],
         ['coral','chrome','steel','iron','coral','coral','iron','cream','chrome',
          'steel','chrome','navy','navy','gasket'],32,ao=[.6,.95,1.,1.,.8,1.,.76,.91,1.,1.,1.,1.,.8,.58,.51])
    for y in [-.339,.351]:
        r=1.345+.2*y
        turn([(r-.031,y-.106),(r+.023,y-.044),(r+.042,y+.066),(r+.03,y+.109)],
             ['iron','cream','chrome'],32,caps=False)
    for side in (-1,1):
        cyl((1.393*side,0,0),.439,.323,'iron',20,SIDE,bevel=.055)
        cyl((1.553*side,0,0),.311,.184,'brass',16,SIDE,bevel=.033)
        cyl((1.659*side,0,0),.177,.114,'steel',8,SIDE,bevel=.029,flat=True)
    finish('Bucket')
    with frame((0,2.28,0),FRONT):
        hoop(2.23,.201,lambda i: 'cream' if i%12 in (4,5,6) else 'coat',36,12,span=pi)
    for x in [-2.23,2.23]:
        with frame((x,0,0)):
            turn([(.346,.06),(.392,.109),(.392,.247),(.323,.298),(.323,.59),
                  (.237,.741),(.206,.747),(.201,2.29)],
                 ['navy','steel','chrome','cream','cream','iron','coat'],16)
            bolts(.318,.28,6,.034,.07,'iron')
            for y in (1.32,2.19):
                cyl((0,y,0),.265,.226,'steel',16,bevel=.045)
                cyl((-.217 if x>0 else .217,y,0),.107,.211,'brass',12,SIDE,bevel=.018)
                cyl((-.322 if x>0 else .322,y,0),.073,.037,'iron',12,SIDE)
    finish('Arch')


def toys():
    # The head and tail are offset in opposite directions. Reuse the toy at
    # two scales, with the hat attached only to the Texas dunk tank version.
    loft([(-.074,.28,.321,-.03),(.007,.455,.524,-.031),(.17,.552,.641,-.049),
          (.334,.581,.684,-.056),(.478,.534,.615,-.082),(.595,.409,.456,-.086),
          (.645,.23,.226,-.071)],'lemon',22,[.62,.81,.97,1.,1.,.92,.78])
    loft([(.413,.289,.23,-.433),(.526,.236,.214,-.528),(.626,.169,.158,-.591),
          (.735,.082,.088,-.677),(.781,.044,.045,-.714)],'lemon',14)
    oval((0,.846,.299),(.434,.422,.438),'lemon',24,12)
    for sign in (-1,1):
        with frame((sign*.494,.363,-.082),rx(.28)):
            oval((0,0,0),(.13,.207,.366),'wing',16,8)
            for j in range(2):
                oval((sign*.084,.041-.087*j,-.121+.056*j),(.042,.057,.182),'yolk',10,5)
        with frame((.211*sign,.93,.672),ry(sign*.499)):
            oval(ZERO,(.058,.068,.043),'bead',12,6)
            oval((-.015,.026,.039),(.017,.017,.011),'pearl',8,4)
    # Two soft lips with a fine smile between them.
    oval((0,.685,.781),(.239,.074,.16),'bill',18,6)
    oval((0,.716,.792),(.261,.032,.168),'mouth',18,5)
    oval((0,.77,.78),(.281,.067,.196),'orange',20,7)
    for sign in (-1,1):
        oval((sign*.082,.825,.832),(.019,.009,.031),'bill',8,4)
    finish('Duck')

    # Curled felt brim, leather band and a five-pointed pin.
    rows=[]
    for r,y in ((.32,-.053),(.552,-.046),(.571,-.022),(.552,.008),(.32,.017)):
        row=[]
        for i in range(28):
            t=i*tau/28
            row.append(point((r*cos(t),y+(r-.32)*.703*cos(t)**4,-r*.891*sin(t))))
        rows.append(row)
    for j in range(4):
        for i in range(28):
            k=(i+1)%28
            face([rows[j][i],rows[j][k],rows[j+1][k],rows[j+1][i]],
                 ['boot','hide','hide','hide'][j])
    turn([(.364,-.023),(.37,.057),(.346,.092),(.312,.218),(.269,.282),
          (.234,.298),(.194,.265)],['hide','boot','hide','hide','hide','boot'],20)
    cyl((0,.067,0),.366,.097,'boot',20,bevel=.009)
    cyl((0,.078,.363),.084,.019,'navy',16,FRONT)
    center=point((0,.078,.397))
    pin=[]
    for i in range(10):
        t=pi/2+i*pi/5
        r=.073 if i%2==0 else .036
        pin.append(point((r*cos(t),.078+r*sin(t),.378)))
    for i in range(10):
        face([pin[i],pin[(i+1)%10],center],'brass')
    finish('Hat')

    panels=('yolk','ivory','float','ivory','berry','ivory')
    oval(ZERO,(.5,.5,.5),lambda i: panels[i//4],24,12)
    for side in (-1,1):
        cyl((0,.49*side,0),.122,.023,'ivory',16,bevel=.008)
        cyl((0,.499*side,0),.067,.011,'float',14)
    finish('BeachBall')


def wheel_parts():
    # A riveted paddle wheel. Shallow, angled buckets catch the flow
    # between two rims, leaving the indoor attraction open in silhouette.
    with frame(ZERO,FRONT):
        turn([(.451,-.989),(.588,-.845),(.559,-.423),(.514,-.357),
              (.514,.357),(.559,.423),(.588,.845),(.451,.989)],
             ['iron','brass','steel','sun','steel','brass','iron'],22)
        for side in (-1,1):
            hoop(2.368,.139,'teal',48,8,h=.677*side)
            hoop(2.368,.035,'brass',48,6,h=.809*side)
            bolts(.487,side*.929,8,.048,.074,'iron',pi/8)
    for i in range(12):
        with frame(ZERO,rz(tau*i/12)):
            plate((0,1.444,0),(.19,2.064,.353),'hide',.061,.03,side='boot')
            plate((0,2.314,0),(.291,.213,1.424),'iron',.039,.025)
            with frame((0,2.626,0),rz(.145)):
                tint='coral' if i%2==0 else 'sun'
                plate((0,-.101,0),(.859,.127,1.63),tint,.032,.024)
                plate((-.39,.033,0),(.11,.301,1.63),tint,.025,.017)
                for side in (-1,1):
                    plate((0,.006,.788*side),(.855,.325,.098),tint,.083,.024)
                    plate((0,.11,.839*side),(.674,.044,.023),'cream',.008)
                    cyl((0,-.047,.841*side),.046,.031,'iron',8,FRONT)
            for side in (-1,1):
                cyl((0,2.369,side*.811),.098,.083,'steel',10,FRONT,bevel=.012)
                cyl((0,2.369,side*.86),.056,.034,'brass',6,FRONT,flat=True)
    finish('PaddleWheel')
    turn([(.303,.27),(.42,.41),(.42,.919),(.341,1.031),(.224,1.051),
          (.211,2.97),(.299,3.085),(.303,3.498),(.227,3.832)],
         ['iron','navy','steel','gasket','blue','iron','steel','navy'],14)
    with frame((0,3.765,0),FRONT):
        turn([(.312,-.29),(.393,-.27),(.393,.223),(.444,.263),(.444,.357),
              (.347,.411),(.322,.419),(.268,.432),(.239,.471)],
             ['gasket','navy','iron','steel','chrome','steel','gasket','iron'],20)
        bolts(.367,.414,8,.039,.05,'brass',pi/8)
        cyl((0,.487,0),.185,.087,'brass',8,bevel=.011,flat=True)
    finish('Bearing')
    # Recessed shooting targets share their original coloured lane.
    with frame(ZERO,FRONT):
        turn([(.912,-.076),(1.,-.018),(1.,.041),(.961,.092),
              (.846,.092),(.818,.117),(.657,.117),(.636,.143),
              (.444,.143),(.416,.168),(.261,.168),(.237,.192),(.201,.192)],
             ['iron','navy','steel','navy','navy','cream','iron','coat',
              'navy','cream','bronze','coral'],28)
        bolts(.902,.103,6,.023,.032,'steel',pi/6)
    finish('Target')


def small_parts():
    # The race guns follow the box-out of Stage3_WaterBlaster, with a
    # turned brass tip and a folded metal case around the grip.
    plate((0,0,-.04),(.446,.311,.664),'coat',.073,.04)
    plate((0,.231,-.213),(.079,.165,.114),'sun',.017,.011)
    cyl((0,.247,.157),.131,.511,'cream',12,FRONT,bevel=.032)
    cyl((0,.247,.423),.119,.095,'brass',12,FRONT,bevel=.012)
    plate((0,-.228,.188),(.186,.232,.16),'rubber',.03,.025,rx(-.21))
    plate((0,-.208,.044),(.078,.108,.075),'coral',.012,.007)
    plate((0,-.228,-.118),(.223,.176,.17),'iron',.019,.014)
    for sign in (-1,1):
        with frame((sign*.228,0,-.045),ry(pi/2*sign)):
            plate(ZERO,(.425,.16,.038),'cream',.032,.013)
            for i in [-1,0,1]:
                plate((i*.071,0,.021),(.033,.095,.016),'navy',.008,.004)
    with frame((0,.05,0),rx(-pi/2)):
        turn([(.149,.258),(.149,.401),(.13,.462),(.104,.465),(.104,.727),
              (.148,.738),(.148,.844),(.116,.884),(.08,.889),(.08,.918),(.062,.928)],
             ['iron','steel','gasket','cream','bronze','brass','sun','iron','chrome','black'],14)
        for y in (.526,.665):
            cyl((0,y,0),.113,.035,'steel',14)
    finish('Blaster')
    # Colour-banded indicator and spray nozzle used on the other rides.
    turn([(1.,-.5),(1.,.5)],'coat',16)
    finish('Bar')
    turn([(.985,-.5),(1.,-.405),(1.,.394),(.98,.5)],
         ['steel','coat','chrome'],14)
    finish('Cap')
    turn([(.73,-.51),(.922,-.475),(1.,-.351),(1.,.351),(.922,.475),(.73,.51)],
         'sleeve',14,ao=[.79,.94,1.,1.,.94,.79])
    finish('Float')


def xyz(v):
    return v[0],-v[2],v[1]


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.scene.unit_settings.system = "METRIC"
    pipe_parts()
    valve_parts()
    tank_parts()
    pump_parts()
    pool_parts()
    bucket_and_arch()
    small_parts()
    toys()
    wheel_parts()
    materials = {}
    for name,(kind,code) in PALETTE.items():
        m = bpy.data.materials.new(name)
        rgb = [float(c)/255. for c in bytes.fromhex(code)]
        m.diffuse_color = tuple(((c+.055)/1.055)**2.4 if c>.04045 else c/12.92 for c in rgb)+(1.,)
        m.metallic = .83 if kind in (2,3,7) else (.27 if kind in (0,1) else .02)
        m.roughness = {2:.24,3:.31,4:.89,5:.31,6:.22,7:.27}.get(kind,.37)
        materials[name]=m

    # Catalogue layout only. The Godot export always uses the original
    # attachment pivots rather than the presentation positions in Blender.
    left,back,deepest=-15.,-5.,0.
    for key,data in parts.items():
        label='Stage3_'+key
        mesh=bpy.data.meshes.new(label)
        mesh.from_pydata([xyz(v) for v in data['vertices']],[],data['faces'])
        assert not mesh.validate(),key
        obj=bpy.data.objects.new(label,mesh)
        bpy.context.collection.objects.link(obj)
        w,d,_=obj.dimensions
        if left+w>15.:
            left=-15.
            back+=deepest+1.
            deepest=0.
        obj.location=(left-min(v.co.x for v in mesh.vertices),
                      back-min(v.co.y for v in mesh.vertices),-min(v.co.z for v in mesh.vertices))
        deepest=max(deepest,d)
        left+=w+1.
        used=sorted(set(data['inks']))
        for ink in used:
            mesh.materials.append(materials[ink])
        attr=mesh.color_attributes.new(name="Color",type='BYTE_COLOR',domain='CORNER')
        uv=mesh.uv_layers.new(name="Finish")
        for polygon,ink in zip(mesh.polygons,data['inks']):
            polygon.material_index=used.index(ink)
            polygon.use_smooth=True
            for i in polygon.loop_indices:
                attr.data[i].color=materials[ink].diffuse_color
                uv.data[i].uv=(PALETTE[ink][0],data['ao'][i])
        mesh.normals_split_custom_set([xyz(v) for v in data['normals']])
        mesh.update()

    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=='VIEW_3D':
                space=area.spaces.active
                space.shading.type='SOLID'
                space.shading.color_type='MATERIAL'
                space.region_3d.view_rotation=Vector((.41,1.,-.67)).to_track_quat('-Z','Y')
                space.region_3d.view_distance=39.
                space.region_3d.view_location=(0.,back*.47,1.8)
    target=HERE / (NAME+'.blend')
    bpy.ops.wm.save_as_mainfile(filepath=str(target))
    bpy.ops.wm.open_mainfile(filepath=str(target))
    assert len(bpy.context.scene.objects)==len(parts)
    for key,data in parts.items():
        obj=bpy.data.objects['Stage3_'+key]
        mesh=obj.data
        assert obj.type=='MESH' and obj.matrix_world.to_3x3().is_identity
        assert abs(min(v.co.z for v in mesh.vertices)+obj.location.z)<.00001
        assert len(mesh.vertices)==len(data['vertices']) and len(mesh.polygons)==len(data['faces'])
        assert len(mesh.loops)==len(data['ao'])==len(data['normals'])
        assert all(f.area>0 and f.normal.length>.99 for f in mesh.polygons),key
        assert [mesh.materials[p.material_index].name for p in mesh.polygons]==data['inks']
        assert mesh.color_attributes.active_color.name=='Color'
        assert len(mesh.color_attributes['Color'].data)==len(mesh.loops)
        assert mesh.has_custom_normals and mesh.uv_layers[0].name=='Finish'
        for p in mesh.polygons:
            k=p.loop_start
            m=mesh.materials[p.material_index]
            assert max(abs(a-b) for a,b in zip(mesh.color_attributes['Color'].data[k].color,
                                                  m.diffuse_color))<.008
        print('Checked',key,len(mesh.loop_triangles),'triangles')
    assert all(a.spaces.active.shading.color_type=='MATERIAL'
               for s in bpy.data.screens for a in s.areas if a.type=='VIEW_3D')
    OUT.mkdir(exist_ok=True, parents=True)
    (OUT / (NAME+'.json')).write_text(json.dumps(dict(palette=PALETTE,parts=list(parts.values())),
                                               separators=(',',':')),encoding='utf-8')
    print('WATER_PLANT_OK',len(parts))


if __name__ == '__main__':
    build()
