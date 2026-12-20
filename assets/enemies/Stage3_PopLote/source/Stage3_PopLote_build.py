"""Sauce IT! • Stage 3 • PopLote / 옥수수 털기 / Kernel Shake.
Blender 5.2, -Y forward, Z up, metres. Run blender -b --factory-startup --python Stage3_PopLote_build.py
Add -- <absolute proof folder> inspect | stress | proof for review.
Shake timing, arcs and deformation are original. Written motion references:
https://www.pcgamer.com/games/adventure/coconuts-will-now-bonk-scouts-peaks-latest-update-makes-fruit-even-deadlier-but-has-spared-other-items-from-the-same-treatment/
(PEAK, fruit dislodged by impact).
https://bulbapedia.bulbagarden.net/wiki/Berry_Tree
(shaking intensity and batches of falling items in 3D).
The grounded windup, lateral reversals, late lime, bounce heights, delayed final
kernel and the bare-cob follow-through are an original performance. One unit = one metre, 30 fps.
Walk cycle references (written descriptions, no frame tracing):
https://bigbossbattle.com/party-animals-review/ (physics party brawler tone).
https://primagames.com/eguides/super-mario-3d-world-eguide/how-to-play/enemies
(guide describes a waddling approach after detection).
The 11-frame foot plant and 9-frame swing, comic collapse just after impact, opposite
twist of the crown and delayed side leaves are authored here for these husks.
"""
import bpy,bmesh,sys,random,math
from pathlib import Path
from math import sin,cos,pi,sqrt,radians as rad
from mathutils import Vector as V, Matrix as M, Euler
from mathutils.bvhtree import BVHTree
if not bpy.app.background:raise SystemExit("Use Blender background mode")
base=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.file_preview_type='NONE'
bpy.context.preferences.filepaths.save_version=0
sc=bpy.context.scene
sc.unit_settings.system='METRIC'
sc.name='Texas | PopLote'
sc.render.fps=30
sc.view_settings.view_transform='Standard'
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
preview=Path(args[0]).resolve() if args else None
if preview:preview.mkdir(exist_ok=True,parents=True)
from mathutils import Quaternion as Q
rng=random.Random(405)
meshparts={}; joints={}
phase=args[1] if len(args)>1 else "build"
colors=dict(Pit='271527',Wine='561D20',Roast='96441D',Char='77331D',Butter='FFDF61',Cream='FFF1C4',Juice='F7B926',
    Gold='F6AC25',Honey='E88616',Toast='C97117',Corn='FFD23C',Sunny='FFC12C',White='FFFDEF',Pop='FFE3A1',
    Deep='3F531B',Spine='ABBA37',Leaf='829532',Peel='638022',Lime='54891B',Pith='E8EAA1',Granny='AAC831',
    Zest='CDE447',Paprika='CB3719',Chip='E94816',Rust='8B2B13',Pink='F96D58',Blush='C0372A',Crumb='F1BD69',Cob='F5CA83',Silk='FFE4A6',Hull='DCA25D',Germ='AC683B')
materials={}
for key,c in colors.items():
    m=bpy.data.materials.new('PopLote.'+key)
    m.diffuse_color=tuple(((v/255+.055)/1.055)**2.4 if v>10 else v/3294.6 for v in bytes.fromhex(c))+(1.,)
    m.roughness=.54 if key in ('Sunny','Corn','White','Pit','Lime','Pink') else .79
    materials[key]=m
def coord(p):return V(p)
def joint(name,parent,p):
    joints[name]=(parent,coord(p));part(name)
T=pi*2; Y=V((0,1,0));Z=V((0,0,1))
def part(name):
    global key
    key=name
    meshparts.setdefault(name, [[],[],[]])
def loft(rings,color):
    vs,fs,cs=meshparts[key]; start=len(vs);n=len(rings[0])
    def face(indices,j,i):
        fs.append(indices);cs.append(color(j,i) if callable(color) else color)
    for row in rings:
        assert len(row)==n
        vs.extend(map(tuple,row))
    face(list(range(start,start+n))[::-1],-1,0)
    for j in range(len(rings)-1):
        for i in range(n):
            a=start+i;b=start+(i+1)%n
            face([a,b,b+n,a+n],j,i)
        start+=n
    face(list(range(start,start+n)),len(rings)-1,0)
def oval(p,sz,c,n=9,k=6):
    x,y,z=p;a,b,d=sz
    loft([[(x+a*cos(t)*cos(T*j/n),y+b*cos(t)*sin(T*j/n),z+d*sin(t)) for j in range(n)]
      for t in [-1.34+i*2.68/(k-1) for i in range(k)]],c)

def sp(v,p=.59):return math.copysign(abs(v)**p,v)
def D(a):return V((sin(a),-cos(a),0))
def nug(p,w,h,d,c,a=0,tilt=0):
    # Soft rectangular kernel, broad at its crown and tapered into the cob.
    p=V(p);dr=D(a);u=D(a+pi*.5)*cos(tilt)+Z*sin(tilt);v=dr.cross(u)
    rows=[]
    for b,s in [(-1,.68),(-.26,1.),(.56,.99),(.91,.83),(1.,.56)]:
        rows.append([p+dr*(d*b)+s*(u*w*sp(cos(t)) + v*h*sp(sin(t))) for t in [(i+.5)*T/12 for i in range(12)]])
    loft(rows,c)
def lerp(t,keys):
    for (a,u),(b,v) in zip(keys,keys[1:]):
        if t<=b:return u+(v-u)*max(0,(t-a)/(b-a))
    return keys[-1][-1]
def radat(z):
    return lerp(z,[(.16,.224),(.32,.43),(.51,.52),(.81,.564),(1.05,.569),(1.38,.553),(1.6,.537),(1.91,.502),(2.09,.46),(2.22,.36),(2.31,.18)])
def center(z):return V((.018*sin(z*3.3)-.046*max(z-1.1,0)**2, .06*(z-1.15)**2,z))
def basept(z,a,d=0):return center(z)+D(a)*(radat(z)+d)
joint('Root',None,(0,0,0))
joint('Base','Root',(0,0,.14))
# Base with short stem. Three grouped husks end in broad, folded, planted tips.
oval((0,.01,.183),(.446,.406,.183),'Peel',14,8)
def husk(a,profile,k):
    u=D(a+pi/2);d=D(a)
    rows=[]
    for i,(r,z,w,t) in enumerate(profile):
        a0=profile[max(i-1,0)];b0=profile[min(i+1,len(profile)-1)]
        tangent=(d*(b0[0]-a0[0])+Z*(b0[1]-a0[1])).normalized()
        n=tangent.cross(u)
        row=[]
        for off,y in [(-1,0),(-.57,.66),(-.10,1),(.10,1),(.57,.66),(1,0),(.58,-.62),(0,-.8),(-.58,-.62)]:
            row.append(r*d+Z*z+w*off*u+t*n*y+u*(k*.06*r*r))
        rows.append(row)
    loft(rows,lambda j,i: ('Spine' if i==2 else 'Leaf' if i in (0,1,3,4) else 'Peel' if i in (5,6,7) else 'Deep'))
sides={-1:'R',1:'L'}
for side in [-1,1]:
    suffix=sides[side]
    joint('Foot.'+suffix,'Root',(.44*side,-.06,.094))
    husk(.91*side,[(.11,.33,.152,.064),(.33,.199,.255,.102),(.54,.092,.252,.079),(.72,.082,.207,.069),(.862,.122,.113,.034),(.934,.232,.014,.009)],side)
    joint('Frond.'+suffix,'Base',(.24*side,.062,.207))
    husk(1.84*side,[(.144,.165,.127,.066),(.43,.24,.21,.064),(.677,.356,.226,.054),(.865,.538,.172,.045),(.921,.71,.099,.04),(.89,.897+side*.056,.018,.008)],-side)
    part('Foot.'+suffix)
    husk(2.64*side,[(.10,.21,.163,.073),(.32,.154,.251,.087),(.55,.095,.207,.081),(.75,.105,.149,.057),(.858,.18,.053,.038),(.928,.27,.012,.009)],-side)
joint('Cob','Base',(0,.01,.282))
angles=[T*i/44 for i in range(44)]
# An actual notch wraps almost 135 degrees around the front; a tapered inner wall
# leaves the jaw rim, tongue, and tooth roots visible at grazing angles.
spec=[(.178,.23),(.32,.43),(.515,.52),(.82,.56),(.93,.574),(.99,.574),(1.025,.544),(1.04,.34),(1.13,.244),(1.27,.252),(1.32,.376),(1.355,.551),(1.40,.566),(1.54,.54),(1.83,.51),(2.08,.46),(2.225,.325),(2.313,.14)]
rows=[]
for j,(z,r) in enumerate(spec):
    row=[]
    for a in angles:
        aperture=max(0,min(1,(cos(a)-.38)*2.7))
        zz=z
        if 4<=j<=12:zz+=(1.185-z)*(1-cos(a))*.67 + .04*sin(a)
        rr=r if not 6<=j<=11 else .55+(r-.55)*aperture
        row.append(center(zz)+D(a)*rr)
    rows.append(row)
loft(rows,lambda j,i: ('Pit' if j in [7,8,9] else 'Wine' if j in [6,10] else 'Crumb' if j in [5,11] else 'Cob') if cos(angles[i])>.30 else 'Cob')
# Bake shallow pits into the outer pith silhouette. Project each seat to the
# actual mesh to keep the dimples attached at the irregular shoulder.
core=BVHTree.FromPolygons([p for row in rows for p in row],[
    [i*44+j,i*44+(j+1)%44,(i+1)*44+(j+1)%44,(i+1)*44+j]
    for i in range(len(rows)-1) for j in range(44)])
def pit(a,z,w,h):
    rings=[]
    for scale,depth in [(1,-.015),(.96,.008),(.66,.019),(.45,.005)]:
        ring=[]
        for i in range(8):
            t=(i+.5)*T/8
            zz=z+scale*h*sp(sin(t))
            d=D(a+w*scale*sp(cos(t)))
            p=core.ray_cast(center(zz)+d*1.5,-d)[0]
            ring.append(p+depth*d)
        rings.append(ring)
    loft(rings,lambda j,i: 'Silk' if j==1 else 'Germ' if j==3 else 'Hull')
for row,z in enumerate([.41,.618,.83,1.043,1.264,1.49,1.708,1.92,2.108,2.223]):
    for k in range(-7,8):
        if abs(k)<=3 and row in (3,4):continue
        if abs(k)<=2 and row in (5,6):continue
        if row==9 and k%2:continue
        angle=(k+.09*cos(k+.7*row))*T/15
        pit(angle,z+.014*sin(k*3+row*.87),.139,.077 if row<8 else .057)
# A raised socket under the lime keeps its rind seated after the crema comes off.
oval((-.088,-.024,2.298),(.243,.182,.099),'Cob',14,6)
# Rounded, hand-graded rows follow the taper and bulge at the cheeks.
# Each eruption originates in an individual surface kernel. Two sides are
# deliberately asymmetric. Three big belly kernels join the last shake.
cues=[]
for side,beats in [(1,[24,41,56,71]),(-1,[32,49,63,78])]:
    groups0=[[(6,3),(4,4),(2,2),(5,5)],[(3,3),(6,4),(2,5),(5,2)],
             [(5,3),(1,3),(4,5),(6,2)],[(3,5),(2,4),(6,5),(4,3)]]
    for mid,seq in zip(beats,groups0):
        for offset,(row,column) in zip((-2,-1,0,1),seq):
            cues.append((mid+offset,row,side*column))
cues.extend([(84,-1,-1),(86,-1,1),(88,-1,0),(110,9,2)])
cues.sort()
sources={(row,column):i for i,(_,row,column) in enumerate(cues) if row>=0}
skinname={}
step=T/15
# Nearby kernels share a release, so the entire ear is stripped clean
# over 36 beats with a modest bone count. Keep the original launch pivots.
for (row,col),i in sources.items():
    skinname[i]='Kernel.%02d'%i
    joint(skinname[i],'Cob',(0,0,0))
for row,z in enumerate([.385,.61,.835,1.058,1.28,1.501,1.72,1.934,2.118,2.246]):
    for k in range(-7,8):
        if abs(k)<=1 and row in (1,2):continue
        if abs(k)<=2 and row in (3,4):continue
        if abs(k)<=1 and row in (5,6):continue
        a=step*(k+.09*sin(k+row*.57))+.009*sin(row+k*27)
        zp=z+.012*sin(k*4.12+row*.88)
        w=radat(zp)*.242
        col=rng.choice(['Gold','Sunny','Corn','Sunny','Corn','Juice','Butter'])
        char=rng.random()<.081
        if (row,k) in sources:
            i=sources[(row,k)]
            joints[skinname[i]]=('Cob',basept(zp,a,.034))
        else:
            seat=min((s for s in sources if s[0]!=9),key=lambda p: (row-p[0])**2+1.4*(k-p[1])**2)
            i=sources[seat]
        part(skinname[i])
        nug(basept(zp,a,.034),w,.126 if row<7 else .116,.097,lambda j,i:'Toast' if j<0 else 'Honey' if j==0 else ('Roast' if j==3 else 'Char') if char and j>=3 else col,a,.04*sin(3*k+row))
        if not char and rng.random()<.21:
            oval(basept(zp+.047,a-.10,.126),(.028,.022,.019),'Butter',6,4)
        part('Cob')
# The grin has a lower tongue with a curved, buried heel.
oval((.085,-.411,1.059),(.214,.139,.059),'Blush',12,6)
oval((.117,-.481,1.074),(.158,.116,.051),'Pink',11,6)
for a,z,w,h in [(-.69,1.28,.065,.076),(-.16,1.308,.085,.105),(.129,1.331,.074,.084),(.735,1.32,.052,.061)]:
    nug(basept(z,a,-.052),w,h,.059,'Cream',a,.04+.19*a)
for a in [-.666,.617]:
    p=basept(1.021+.04*sin(a),a,-.038)
    loft([[p+Z*h+D(j*T/7)*r for j in range(7)] for h,r in [(-.04,.051),(.024,.061),(.103,.019),(.116,.006)]],'Cream')
# Staggered sockets and very small, slightly cross-eyed pupils.
for side in (-1,1):
    z=1.619+.038*side; a=.333*side; r=.199 if side<0 else .172
    p=basept(z,a,.042)
    oval(p,(r*1.243,r*.67,r*1.195),'Honey',14,8)
    oval(p+D(a)*.049,(r*1.095,r*.665,r*1.08),'Roast',14,8)
    q=p+D(a)*.095
    oval(q,(r,r*.782,r*1.029),'White',16,10)
    g=q+V((-.026*side,-.758*r,-.026-.032*side))
    joint('Look.'+str(side),'Cob',q)
    oval(g,(.046,.024,.058),'Pit',11,7)
    oval(g+V((-.014,-.019,.023)),(.013,.009,.013),'White',7,4)
    part('Cob')
# Pith behind three unusually large kernels.
stations=[(-.44,.702,.147),(.448,.707,.152),(0,.711,.174)]
joint('Crema','Cob',(-.043,.0,2.08))
# Crema, a crown of cotija and paprika.
def top(a):
    return 2.029+.052*sin(3*a-.6)+.032*cos(7*a+.51)+.025*sin(11*a)
drips=[(-2.84,.244),(-1.76,.398),(-1.14,.124),(-.54,.157),(.57,.209),(1.22,.44),(2.25,.235)]
angles=[T*i/52 for i in range(52)]
def fringe(a):
    return top(a)-sum(length*max(0,1-(math.remainder(a-b,T)/.196)**2)**.6 for b,length in drips)
rows=[]
for f,r in [(0,.066),(.006,.139),(.091,.165),(.29,.163),(.52,.151),(.77,.136),(1,.107)]:
    row=[]
    for a in angles:
        z=fringe(a)*(1-f)+2.245*f
        row.append(basept(z,a,r+.012*sin(a*8)))
    rows.append(row)
for z,r in [(2.299,.343),(2.336,.239),(2.359,.13),(2.364,.043)]:
    rows.append([center(z)+D(a)*(r+.007*sin(a*6))+Z*(.011*sin(3*a)) for a in angles])
# Hide the lower closing face inside the cob.
rows.insert(0,[center(2.122)+D(a)*.254 for a in angles])
loft(rows,lambda j,i:'Cream' if j<=2 else 'White')
skin=BVHTree.FromPolygons([p for row in rows for p in row],[[i*52+j,i*52+(j+1)%52,(i+1)*52+(j+1)%52,(i+1)*52+j] for i in range(1,len(rows)-1) for j in range(52)])
for i in range(68):
    a=rng.random()*T
    z=rng.uniform(2.044,2.362)
    if z<fringe(a)+.01:continue
    r=lerp(z,[(2.044, .621),(2.139,.568),(2.239,.415),(2.295,.341),(2.336,.234),(2.362,.067)])
    s=rng.uniform(.014,.044)
    c=rng.choice(['Paprika','Rust','Paprika','Chip','Cream','Crumb','White'])
    spot=skin.find_nearest(center(z)+D(a)*r)[0]
    oval(spot,(s,s,s*.83),c,6,4)
# A small, thick fresh lime wedge is tucked into the dressing.
pivot=V((-.138,-.026,2.345))
u=V((.89,.405,.206)).normalized();v=V((-.21,.015,1)).normalized();n=v.cross(u).normalized()
joint('Lime','Cob',pivot)
def lime(x,h,t):return pivot+u*x+v*h+n*t
def wedge(a,b,lo,hi,thick,c,steps):
    curve=[a+(b-a)*i/steps for i in range(steps+1)]
    loft([[lime(r*cos(t),r*sin(t)-.011,h) for r,h in [(lo,-thick),(hi,-thick),(hi,thick),(lo,thick)]] for t in curve],c)
wedge(.01,pi-.01,.008,.318,.084,'Pith',20)
wedge(.01,pi-.01,.303,.345,.09,'Lime',20)
for i in range(6):
    a=i*pi/6
    wedge(a+.041,a+pi/6-.041,.04,.278,.09,'Granny' if i%2 else 'Zest',4)
# Three release controls are stowed just inside their own kernels until the snap.
names=['Outer.R','Outer.L','Heart']
for i,(a,z,r) in enumerate(stations):
    p=basept(z,a,.076)
    joint('Seed.'+names[i],'Cob',p)
    nug(p,r,.207,.125,lambda j,k:'Honey' if j<=0 else ('Sunny' if i!=2 else 'Corn'),a)
    oval(p+D(a)*.118+Z*.086-D(a+pi/2)*.046,(.036,.024,.027),'Butter',7,4)
for i,(f,row,col) in enumerate(cues):
    if row==-1:skinname[i]='Seed.'+names[{-1:0,1:1,0:2}[col]]
# Author one reusable popcorn mesh, stored as a standalone data block.
part('Popcorn')
p=V((0,0,0))
i=6
oval(p,(.125,.122,.106),'Butter',8,5)
for j in range(5):
    a=T*(j/5+.08*sin(i+j))
    r=.103+.014*sin(i*2+j)
    pt=p+r*D(a)+Z*(.032+.05*cos(2.1*j+i))
    h=.107+.014*cos(i+2*j)
    oval(pt,(h,h*.95,h*1.15),'White' if (i+j)%3 else 'Cream',7,5)
oval(p+Z*.099,(.118,.114,.108),'White',8,5)
oval(p-Z*.077,(.085,.096,.089),'Crumb',7,5)
oval(p-Z*.135,(.047,.045,.04),'Roast',6,4)

def make_mesh(name,vertices,faces,mats):
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(vertices,[],faces)
    assert not mesh.validate()
    used=list(dict.fromkeys(mats))
    for k in used:mesh.materials.append(materials[k])
    for f,c in zip(mesh.polygons,mats):f.material_index=used.index(c)
    bm=bmesh.new();bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    assert all(e.is_manifold and e.is_contiguous for e in bm.edges)
    assert all(f.calc_area()>1e-10 for f in bm.faces)
    bm.to_mesh(mesh);bm.free();mesh.update()
    return mesh
pellet=make_mesh('Popcorn',*meshparts.pop('Popcorn'))
pellet.use_fake_user=True
vertices=[];faces=[];mats=[];weights={}
for name,(vs,fs,cs) in meshparts.items():
    start=len(vertices)
    vertices.extend(map(coord,vs));mats.extend(cs)
    faces.extend([[i+start for i in f] for f in fs])
    weights[name]=list(range(start,len(vertices)))
floor_z=min(v.z for v in vertices)
for p in vertices:p.z-=floor_z
for _,p in joints.values():p.z-=floor_z
joints['Root'][1].z=0
mesh=make_mesh('PopLote',vertices,faces,mats)
obj=bpy.data.objects.new(mesh.name,mesh);sc.collection.objects.link(obj)
print('Geometry',len(mesh.vertices),len(mesh.loop_triangles),'triangles',len(mesh.materials),'colors',flush=True)
def camera_rot(yaw,pitch):
    return M.Rotation(rad(-90+pitch),4,'X')@M.Rotation(rad(-yaw),4,'Z')
def style(sh):
    sh.light='STUDIO';sh.studio_light='paint.sl';sh.color_type='MATERIAL'
    sh.show_specular_highlight=True;sh.show_object_outline=False
    sh.show_cavity=True;sh.cavity_type='WORLD';sh.cavity_ridge_factor=.21;sh.cavity_valley_factor=1.28
def studio():
    global cam,camob
    sc.render.engine='BLENDER_WORKBENCH';sc.render.film_transparent=True
    sc.render.image_settings.file_format='PNG';sc.render.image_settings.color_mode='RGBA'
    sc.render.resolution_percentage=100;sc.display.render_aa='8'
    style(sc.display.shading)
    cam=bpy.data.cameras.new('Review');cam.type='ORTHO'
    camob=bpy.data.objects.new('Review',cam);sc.collection.objects.link(camob);camob.location=(0,0,40);sc.camera=camob
def sheet(title,W,H,cells):
    copies=[];cam.ortho_scale=W/200
    sc.render.resolution_x=W;sc.render.resolution_y=H
    obj.hide_render=True
    for f,yaw,pitch,x,y,w,h in cells:
        if callable(f):f()
        else:sc.frame_set(f)
        rot=camera_rot(yaw,pitch)
        obj_ev=obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
        data=bpy.data.meshes.new_from_object(obj_ev)
        pts=[rot@v.co for v in data.vertices]
        lo=V(tuple(min(p[a] for p in pts) for a in range(3)));hi=V(tuple(max(p[a] for p in pts) for a in range(3)))
        scale=min(w/(hi.x-lo.x),h/(hi.y-lo.y))/200
        origin=V(((x-W*.5)/200,(H*.5-y)/200,0))-(hi+lo)*(.5*scale)
        c=bpy.data.objects.new('Review',data);sc.collection.objects.link(c)
        c.matrix_world=M.Translation(origin)@rot@M.Scale(scale,4)
        if title=='Rest' and x>1380:
            wire=bpy.data.objects.new('Cage',data);sc.collection.objects.link(wire)
            wire.matrix_world=c.matrix_world
            wiremat=bpy.data.materials.new('Cage');wiremat.diffuse_color=(.025,.01,.02,1)
            data.materials.append(wiremat)
            wf=wire.modifiers.new('Cage','WIREFRAME');wf.thickness=.0017;wf.offset=1;wf.material_offset=len(data.materials)-1
        copies.append(c)
    sc.render.filepath=str(preview/(title+'.png'))
    bpy.ops.render.render(write_still=True)
    for c in copies:bpy.data.meshes.remove(c.data,do_unlink=True)
    obj.hide_render=False

if phase=='inspect':
    studio()
    sheet('Rest',1670,940,[(1,23,11,325,452,617,864),(1,0,0,760,204,228,375),(1,90,0,1010,204,243,375),(1,180,8,1274,204,245,375),
        (1,-34,13,783,663,285,456),(1,0,90,1076,659,273,351),(1,31,37,1312,680,230,388),(1,26,10,1534,377,248,547)])
    sys.exit(0)

import numpy as np
print('Rig',flush=True)
arm=bpy.data.armatures.new('PopLote')
rig=bpy.data.objects.new('PopLote Rig',arm)
sc.collection.objects.link(rig)
rig['front']='-Y';rig['root_motion']=False
rig['description']='Shake once, then pursue with the bare cob'
rig['fps']=30
rig.select_set(True);bpy.context.view_layer.objects.active=rig
bpy.ops.object.mode_set(mode='EDIT')
for name,(parent,p) in joints.items():
    bone=arm.edit_bones.new(name);bone.head=p;bone.tail=p+Y*(.223 if name in ('Root','Cob') else .122)
    if parent:bone.parent=arm.edit_bones[parent]
    bone.use_deform=name!='Root'
bpy.ops.object.mode_set(mode='OBJECT')
arm.display_type='STICK'
obj.parent=rig
deform=obj.modifiers.new('Food rig','ARMATURE');deform.object=rig
groups={k:obj.vertex_groups.new(name=k) for k in joints if k!='Root'}
for k,ids in weights.items():
    if k.startswith('Foot.'):
        # Each leaf is two blended root rings and a planted sole.
        for j,idx in enumerate(ids):
            row=(j//9)%6
            amount=[0,.35,.96,1,1,1][row]
            if amount:groups[k].add([idx],amount,'REPLACE')
            if amount<1:groups['Base'].add([idx],1-amount,'REPLACE')
    elif ids:groups[k].add(ids,1,'REPLACE')
assert all(abs(sum(g.weight for g in v.groups)-1)<1e-5 for v in mesh.vertices)
bones=rig.pose.bones
for b in bones:b.rotation_mode='QUATERNION'
def pose(k,xyz=(0,0,0),rot=(0,0,0),scale=(1,1,1)):
    b=bones[k];p,r,y=rot
    b.location=coord(xyz);b.rotation_quaternion=Euler((rad(p),rad(r),rad(y))).to_quaternion();b.scale=scale
def trans(k):return bones[k].matrix@arm.bones[k].matrix_local.inverted()

def ease(x):
    x=max(0,min(1,x))
    return x*x*(3-2*x)
def sample(t,rows):
    for a,b in zip(rows,rows[1:]):
        if t<=b[0]:
            q=ease((t-a[0])/(b[0]-a[0]))
            return [x+(y-x)*q for x,y in zip(a[1:],b[1:])]
    return rows[-1][1:]
# Rigid husk tips move exactly against the travelling ground during contact.
speed=1.65
feet={side:'Foot.'+label for side,label in sides.items()}
soles={n:[vertices[j] for j in weights[n] if (j-weights[n][0])//9%6>=2] for n in feet.values()}
def walk(f):
    phase=f%20
    q=phase*pi/10
    rise=.5-.5*cos(2*q-1.14)
    sw=sin(q-.14)
    high=.05+.109*rise
    pose('Base',(.116*sw,.028*sin(2*q-.78),high))
    h=.934+.102*rise
    pose('Cob',rot=(6.5+4.5*cos(2*q-1.6),9.6*sin(q-1.04),-11*cos(q-.25)),scale=(h**-.44,h**-.44,h))
    for i in (-1,1):
        pose('Look.'+str(i),rot=(4*cos(2*q-1.8),0,7.2*cos(q-.2)))
    for side,name in feet.items():
        age=(phase+(0 if side==1 else 10))%20
        u=max(0,(age-11)/9)
        height=sin(pi*u)**1.55
        dy=speed*(age-5.5)/30-1.1*ease(u)
        pitch=sin(2*pi*u)*11.5-4*height
        rot=(pitch,side*5*height,side*11*height)
        mat=Euler(tuple(map(rad,rot))).to_matrix()
        ref=joints[name][1]
        zmin=min((mat@(v-ref)).z+ref.z for v in soles[name])
        pose(name,(side*.119*height,dy,.221*height-zmin),rot)
        pose('Frond.'+sides[side],rot=(side*18*cos(q-.83),side*(10-6.2*sin(2*q-1.35)),-11*cos(q-.86)))
    pose('Lime')
    bpy.context.view_layer.update()
# Kernel Shake / in-place. Frames are authored at 30 Hz.
# Pitch, bank, twist, axial squash, eye rise, eye sweep.
beats=[(1,0,0,0,1,0,0),(6,-5,3,3,1.044,5,-1),(13,9,-7,0,.837,-9,-5),
       (17,10,-10,-8,.769,-12,5),(19,8,-9,-8,.774,-11,5),
       (24,0,20,12,.947,-4,-12),(32,4,-22,-14,.91,3,11),
       (41,-5,22,12,.995,5,-11),(49,6,-23,-11,.91,-4,15),
       (56,1,20,16,.981,2,-11),(63,-6,-21,-12,.94,7,10),
       (71,1,23,12,.97,4,-12),(78,6,-22,-13,.89,-2,11),
       (82,11,-3,-3,.744,-10,-3),(83,10,0,-1,.751,-8,-4),
       (87,-13,4,6,1.129,10,-1),(90,-11,7,3,1.073,4,-1),(96,16,6,0,.786,-10,-8),
       (102,11,4,1,.852,-7,-9),(107,12,3,-1,.818,-10,-6),
       (109,11,1,-1,.8,-9,-2),(112,-8,-8,2,1.032,12,9),(115,-4,-9,2,.984,12,10),
       (120,3,-5,-1,.93,6,9),(128,9,-1,8,.899,-2,10),(134,12,2,7,.855,-7,8),
       (139,2,4,1,1.058,-7,3),(144,5,-2,-2,.953,-3,-1),(150,-1,1,0,1.011,1,0),(157,0,0,0,1,0,0)]
def stance(f):
    p,r,y,h,look,drift=sample(f,beats)
    lag=sample(f-1.55,beats)[1]
    lead=sample(f+1.35,beats)[1]
    if f in (1,157):lead=lag=r
    # Faster spring through the middle; the crown and leaves overshoot.
    h+=.073*min(1,abs(lead-lag)/31)
    bank=r/23
    pose('Base')
    pose('Cob',(.042*bank,0,.03*bank*bank),(p,r,y),(h**-.4,h**-.4,h))
    pose('Lime',rot=(.52*(sample(f-2.5,beats)[0]-p) if f<157 else 0,1.17*(lag-r),.29*(lead-r)))
    for side,label in sides.items():
        pose('Foot.'+label)
        pose('Frond.'+label,rot=(side*.9*y,side*(9*min(1,abs(r)*.195))+r*.39+lag*.33,-.66*lag))
        pose('Look.'+str(side),rot=(-look,0,drift))
    bpy.context.view_layer.update()
# Sample the actual deformed kernel at each direction change.
spray=random.Random(1729)
showers=[]
for i,(f,row,col) in enumerate(cues):
    stance(f)
    b=skinname[i]
    m=trans('Cob')
    direction=D(col*T/15 if row>=0 else col*.45)
    n=m.to_3x3()@direction
    n.z=0;n.normalize()
    origin=m@(joints[b][1]+direction*.152)
    if row==9:origin.z+=.145
    amp=spray.uniform(.62,.95) if row>=0 else (1.24 if col else 1.46)
    if row==9:amp=1.04
    for _ in range(3):spray.random() # Skip the three spin samples of the original choreography.
    # Pick a modest travel distance. Separate consecutive landings when
    # possible and leave the central face visible throughout the shakes.
    def trial():
        if row<0:az=col*.72+.065
        elif row==9:az=1.29
        else:az=math.atan2(n.x,-n.y)+spray.uniform(-.62,.62)
        ray=D(az)
        span=spray.uniform(.66,1.76) if row>=0 else (1.49 if col else 1.76)
        if row==9:span=1.24
        land=origin+ray*span
        land.z=0
        score=min([.81]+[(land-it['to']).length for it in showers if f-it['start']<41])
        score-=6*max(0,land.length-2.65)+6*max(0,1.32-land.length)
        return (score,land,ray)
    _,land,_ray=max((trial() for _ in range(25)),key=lambda x:x[0])
    # Original first contact time. The game owns the independent mines.
    g=.0129
    lift=spray.uniform(.046,.102)
    if row<0:lift=.099 if col else .072
    if row==9:lift=.078
    flight=round((lift+sqrt(lift**2+2*g*max(0,origin.z-.205*amp)))/g)
    if row!=9:spray.randrange(12,25) # Keep the authored scatter sequence stable.
    showers.append(dict(start=f,origin=origin,to=land,amp=amp,duration=flight))
def godot_vec(p):
    return "Vector3(%.6f, %.6f, %.6f)"%(-p.x,p.z,p.y)
def write_scatter(target):
    lines=['# Generated from the Shake release poses by Stage3_PopLote_build.py.',
           '# Seconds, local origin, local floor contact, flight seconds, popcorn radius (m).',
           'const DROPS := [']
    for item in showers:
        lines.append("\t[%.8f, %s, %s, %.8f, %.6f],"%(
            (item['start']-1)/30,godot_vec(item['origin']),godot_vec(item['to']),
            item['duration']/30,item['amp']*.2))
    assert len(showers)==36
    target.write_text("\n".join(lines)+ "\n]\n",encoding='utf-8')

# The rig never refills. Every group contracts into the opaque interior and
# remains there during the walk, including all the crema and pepper specks.
def perform(t):
    walking=t<201
    if walking:
        walk(t-1)
        f=157
    else:
        f=t-300
        stance(f)
    for i,(release,row,col) in enumerate(cues):
        bone=skinname[i]
        if f>=release:
            p=joints[bone][1]
            pose(bone,V((0,.01,1.73))-p,scale=(.015,)*3)
        else:
            u=ease((f-release+5)/4)
            pose(bone,D(col*T/15 if row>=0 else col*.45)*(.024*u),scale=(1+.072*u,)*3)
    u=ease((f-77)/6)
    pose('Crema',-Z*(.34*u),scale=(1-.97*u,)*3)
    bpy.context.view_layer.update()
if phase=='stress':
    studio()
    sheet('Stress',1550,860,[(lambda f=f:perform(f),a,b,194+387*(i%4),215+430*(i//4),375,402)
        for i,(f,a,b) in enumerate([(317,15,17),(324,0,10),(349,-15,12),(371,20,19),(388,10,17),(412,12,18),(6,15,18),(15,83,18)])])
    sys.exit(0)
def thin(seq,eps=.00005):
    if len(seq)<3:return seq
    a,b=seq[0],seq[-1]
    err,at=max((max(abs(v-(x+(y-x)*(row[0]-a[0])/(b[0]-a[0]))) for v,x,y in zip(row[1],a[1],b[1])),i) for i,row in enumerate(seq) if i and i<len(seq)-1)
    if err<eps:return [a,b]
    return thin(seq[:at+1],eps)[:-1]+thin(seq[at:],eps)
rig.animation_data_create()
moves={'Waddle':(1,21,True),'Shake':(301,457,False)}
rig['actions']='Shake (once), Waddle (loop)'
rig['walk_speed_m_s']=speed
props=['location','rotation_quaternion','scale']
def action(name,a,end,loop):
    act=bpy.data.actions.new(name);act.use_fake_user=True;act.use_frame_range=True
    act.frame_start=1;act.frame_end=end-a+1;act.use_cyclic=loop
    act['loop']=loop;act['fps']=30;act['in_place']=True
    act['playback']='Omit terminal sample on repeat' if loop else 'Hold last frame'
    rig.animation_data.action=act
    traces={(b.name,p):[] for b in bones if b.name!='Root' for p in props}
    for t in range(a,end+1):
        perform(t)
        for (k,p),trace in traces.items():
            val=tuple(getattr(bones[k],p))
            if p=='rotation_quaternion' and trace and Q(val).dot(Q(trace[-1][1]))<0:val=tuple(-v for v in val)
            trace.append((t-a+1,val))
    for (k,p),trace in traces.items():
        for f,v in thin(trace):
            setattr(bones[k],p,v)
            bones[k].keyframe_insert(p,frame=f,group=k)
    for curve in act.layers[0].strips[0].channelbags[0].fcurves:
        for pt in curve.keyframe_points:
            pt.interpolation='LINEAR'
    if name=='Waddle':
        act['speed_m_s']=speed
        for f,label in [(1,'Plant L'),(3,'Squish'),(7,'Pass R'),(11,'Plant R'),(13,'Squish'),(17,'Pass L')]:
            act.pose_markers.new(label).frame=f
    if name=='Shake':
        act['pop_count']=len(cues)
        for f,label in [(1,'Ready'),(17,'Load'),(24,'Shake A'),(49,'Shake B'),(71,'Shake C'),(87,'Triplet'),(96,'Spent'),(110,'Last one'),(138,'Recover')]:
            act.pose_markers.new(label).frame=f
            sc.timeline_markers.new(label,frame=f)
    return act
for title,params in moves.items():action(title,*params)
sc.frame_start=1;sc.frame_end=157
sc.frame_set(1)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        space=area.spaces.active;space.overlay.show_overlays=False
        style(space.shading)
        space.region_3d.view_distance=4.64;space.region_3d.view_location=(0,0,1.285)
        space.region_3d.view_rotation=camera_rot(24,13).inverted().to_quaternion()
        space.region_3d.view_perspective='ORTHO'
style(sc.display.shading)
rig.select_set(False);obj.select_set(True);bpy.context.view_layer.objects.active=obj
filename=str(base/'Stage3_PopLote.blend')
bpy.ops.wm.save_as_mainfile(filepath=filename,compress=True)
bpy.ops.wm.open_mainfile(filepath=filename)
sc=bpy.context.scene;rig=bpy.data.objects['PopLote Rig'];obj=bpy.data.objects['PopLote']
mesh=obj.data;arm=rig.data;bones=rig.pose.bones
assert len(sc.objects)==2 and obj.parent==rig and obj.modifiers[0].object==rig
assert rig.animation_data.action.name=='Shake' and sc.frame_current==1 and sc.render.fps==30
assert all(m and m.diffuse_color[3]==1 for m in mesh.materials)
assert all(o.matrix_world==M.Identity(4) for o in [obj,rig])
assert min(v.co.z for v in mesh.vertices)==0
assert all((b.parent.name if b.parent else None)==joints[b.name][0] for b in arm.bones)
assert all(a.spaces.active.shading.color_type=='MATERIAL' for a in bpy.context.screen.areas if a.type=='VIEW_3D')
coords=np.empty(len(mesh.vertices)*3,dtype='f')
for name,(a,end,loop) in moves.items():
    act=bpy.data.actions[name]
    rig.animation_data.action=act
    for step in range(2*(end-a)+1):
        f=1+step*.5
        sc.frame_set(int(f),subframe=f%1)
        ev=obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
        ev.data.vertices.foreach_get('co',coords)
        assert np.isfinite(coords).all()
        assert abs(coords[2::3].min())<.001,(act.name,f,coords[2::3].min())
        if f==1:first=coords.copy()
        if loop or f>=110:
            assert all(bones[k].scale.x<.02 for k in skinname.values())
            assert bones['Crema'].scale.x<.04
        if name=='Waddle':
            for side,k in feet.items():
                u=(f-1+(0 if side==1 else 10))%20
                if u<=11:
                    v=bones[k].location
                    assert abs(v.y-(u-5.5)*speed/30)<.0001 and abs(v.x)<.0001
                    assert abs(coords[2::3][weights[k]].min())<.0001
    if loop:assert np.max(np.abs(first-coords))<.001
    else:assert np.max(np.abs(first-coords))>.2
    print('Pose and contact verified after reopen',name,end-a+1,flush=True)
sc.frame_set(1)
write_scatter(base.parent/'scatter.gd')
print('Lime top',max(v.co.z for v in mesh.vertices),'Highest other vertex',max(v.co.z for v in mesh.vertices if v.index not in weights['Lime']))
if phase=='proof':
    studio()
    sheet('Spent',1640,780,[(1,22,14,236,390,448,696),(56,10,13,640,381,354,647),
              (157,22,14,1058,385,450,706),(157,-146,12,1451,190,206,334),(157,85,12,1451,571,210,336)])
