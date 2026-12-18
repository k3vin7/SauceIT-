# Blender 5.2 | Texas fair: spoiled fairground double cheeseburger | faces -Y | metres
# blender --background --factory-startup --python Stage3_Flop_build.py
import bpy,bmesh,sys,math,random,json
from pathlib import Path
from math import sin,cos,pi,radians,acos,atan2,sqrt
from mathutils import Vector as V, Quaternion as Q, Euler, Matrix
base=Path(__file__).resolve().parent
mode=sys.argv[-1]
check=mode in ('review','stress','clip')
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.file_preview_type='NONE'
bpy.context.preferences.filepaths.save_version=0
sc=bpy.context.scene
sc.unit_settings.system='METRIC'
sc.render.fps=30
sc.frame_start=1
sc.frame_end=21
rnd=random.Random(56)
T=2*pi
colors={'Bun':'DC8136','Bottom':'E59B4A','Pale':'FFCF7B','Seed':'FFE2A1','Beef':'72372A','Sear':'5E2B20','Sauce':'BD2512','Tomato':'F04321','Cheese':'FFB918','Melty':'FFCF37','Toasted':'D87B10','Leaf':'81BB38','Leaf2':'B7D548','Pickle':'527E24','Dill':'97B334','Bacon':'A53720','Fat':'F09D74','Onion':'A34573','White':'FFE7C3'}
variant=2
colors.update(Bun=['BF773A','C08C46','B57D42'][variant],Bottom='C48348',Seed='DFBF7E',Pale='E0B971',Beef='532724',Sear='412125',Sauce='8F271B',Tomato='B83921',Cheese='EFA51A',Melty='FFBF36',Leaf='606A26',Leaf2='949634',Pickle='596D1F',Dill='928D2B',Onion='87384E',White='CBAB71',Fat='D1895D',Damp='907045',Stain='655235',Bloom='BBBD86',Fuzz='DBD9A6',Spore='77916A',Heart='385949',Sludge='87832C')
mats={}
def linear(v): return ((v+.055)/1.055)**2.4 if v>.04045 else v/12.92
for n,c in colors.items():
    m=bpy.data.materials.new('Flop.'+n)
    m.diffuse_color=tuple(linear(i/255) for i in bytes.fromhex(c))+(1,)
    m.roughness=.54 if n in ('Tomato','Cheese','Sauce','Melty','Pickle') else .79
    mats[n]=m
# Local coordinate arrays are built around actual articulation landmarks.
parts={}; joints={}
def joint(n,p,xyz):
    global current
    current=n; joints[n]=(p,V(xyz));parts[n]=[[],[],[]]
def use(n):
    global current
    current=n
def loft(rings,col):
    vs,fs,cs=parts[current]; k=len(vs); n=len(rings[0])
    for r in rings: vs.extend([tuple(p) for p in r])
    fs.append(list(range(k,k+n))[::-1]); cs.append(col if type(col)==str else col(-1,0))
    for j in range(len(rings)-1):
        for i in range(n):
            a=k+i;b=k+(i+1)%n
            fs.append([a,b,b+n,a+n]);cs.append(col if type(col)==str else col(j,i))
        k+=n
    fs.append(list(range(k,k+n)));cs.append(col if type(col)==str else col(len(rings),0))
def hull(rows,col,n=12,rough=0,offset=0):
    R=[]
    for z,x,y,rx,ry in rows:
        r=[]
        for i in range(n):
            a=T*(i+.5)/n+offset;f=1+rough*rnd.uniform(-1,1)
            r.append((x+rx*sin(a)*f,y-ry*cos(a)*f,z))
        R.append(r)
    loft(R,col)
def oval(p,d,c,n=9,s=5,rough=0):
    x,y,z=p;w,l,h=d
    hull([(z+h*sin(a),x,y,w*cos(a),l*cos(a)) for a in [-1.29+j*2.58/(s-1) for j in range(s)]],c,n,rough)
def link(a,b,radii,c,n=8):
    a=V(a); b=V(b); v=b-a; u=v.orthogonal().normalized();w=v.normalized().cross(u)
    loft([[a+f*v+r*(u*cos(T*i/n)+w*sin(T*i/n)) for i in range(n)] for f,r in radii],c)
def shaft(a,b,r,h,c,n=8):
    link(a,b,[(-.08,.57*r),(.08,r),(.55,(r+h)*.46),(.95,h),(1.06,.55*h)],c,n)

joint('Root',None,(0,0,0))
joint('Loaf','Root',(0,0,0))
# Rolled edges keep the burger legible from the very low gameplay camera.
def disc(z,rx,ry,h,c,x=0,y=0,wobble=0,n=44,tilt=0,phase=0):
    R=[]
    for a,f in [(-1,.75),(-.965,.912),(-.795,.973),(-.425,.998),(.18,1),(.68,.989),(.904,.956),(.988,.878),(1,.65)]:
        row=[]
        for i in range(n):
            t=T*i/n
            w=wobble*(.7*cos(7*t+phase)+.52*sin(13*t-phase)+.27*cos(19*t+2*a))
            row.append((x+rx*(1+w)*f*sin(t),y-ry*(1+w)*f*cos(t),z+h*a+tilt*sin(t)*f+wobble*f*(.45*sin(5*t+phase)+.16*cos(11*t))))
        R.append(row)
    loft(R,c)
def cheddar(z,phase,col,rx=.886):
    R=[]
    for r,h in [(.45,-.034),(.82,-.032),(.972,-.028),(.996,-.014),(1,.001),(.987,.021),(.948,.03),(.8,.031),(.36,.034)]:
        row=[]
        for i in range(80):
            t=T*i/80
            q=(abs(sin(t-phase))**7+abs(cos(t-phase))**7)**(-1/7)
            corner=(q-1)*3.5
            stretch=rx+.115*corner+.012*cos(6*t)
            drop=(.177+.036*sin(3*t))*corner**1.6+.014*cos(7*t)
            row.append((stretch*r*sin(t),-stretch*r*cos(t),z+h-drop*r**12))
        R.append(row)
    loft(R,col)
def greens(z,r,c,shift):
    R=[]
    for frac,dh in [(.45,-.029),(.81,-.028),(.962,-.023),(.993,-.016),(1,0),(.987,.015),(.944,.023),(.77,.028),(.46,.027)]:
        row=[]
        for i in range(96):
            a=T*i/96; t=a+shift
            radius=frac*(r+.056+.062*sin(4*t+variant)+.034*sin(9*t)+.029*sin(15*t)+.016*sin(22*t))
            ripple=.049*cos(9*t+.7)+.027*sin(17*t)+.015*cos(24*t)
            row.append((radius*sin(a),-radius*cos(a),z+dh+ripple*frac**4-(.12+.13*sin(5*a+variant*3+.8))*(.5+.5*sin(3*a+variant))*frac**7))
        R.append(row)
    loft(R,c)
def drip(a,r,z,length,w,c):
    # The lip of each drip curls back under the adjacent ingredient.
    R=[]
    for down,radius,width,depth in [(-.016,r-.103,1.52,.068),(.08,r-.061,1.22,.081),(.23,r-.014,.99,.052),(.52,r+.015,.50,.037),(.755,r+.02,.54,.046),(.864,r+.019,.52,.046),(.965,r+.016,.38,.031),(1,r+.014,.085,.008)]:
        R.append([((radius+depth*cos(t))*sin(a)+w*width*sin(t)*cos(a),-(radius+depth*cos(t))*cos(a)+w*width*sin(t)*sin(a),z-length*down)for t in [T*i/12 for i in range(12)]])
    loft(R,c)
# Lower jaw made up entirely of bread, ketchup, a griddled patty and melted cheese.
hull([(0,0,0,.55,.55),(.006,0,0,.664,.663),(.034,0,0,.746,.74),(.092,0,0,.804,.801),(.19,0,0,.844,.845),(.24,0,0,.838,.83),(.26,0,0,.799,.791)],'Bottom',36)
disc(.247,.839,.834,.039,'Pale')
disc(.28,.849,.861,.049,'Sauce',wobble=.014)
for a,d in [(-.54+.04*variant,.223),(1.43,.18),(2.82,.125),(-2.1,.164)]:
    drip(a,.861,.303,d,.097,'Sauce')
disc(.391,.847,.845,.124,'Beef',wobble=.019,n=48)
cheddar(.525,-.42,'Cheese')
for a,d in [(-1.31,.183),(.7,.296),(1.61,.128),(2.63,.192)]:
    drip(a,.884,.509,d,.079,'Cheese')
disc(.543,.791,.775,.045,'Melty',wobble=.013)
# Upper patty tips up to part the two cheese layers at the front.
joint('Filling','Loaf',(0,.735,.566))
disc(.585,.78,.779,.052,'Cheese',wobble=.011)
disc(.689,.849,.851,.121,'Sear',wobble=.019,n=48,phase=2.)
cheddar(.827,.55,'Cheese',.886)
for a,d in [(-.598,.273),(-1.61,.218),(1.22,.196),(2.82,.211)]:
    drip(a,.887,.816,d,.098,'Cheese')
# Uneven strips of bacon folded over the patties
for j in range(2):
    R=[]; angle=[-.40,.63][j]; offset=[-.266,.124][j]
    for i in range(26):
        t=i/25; x=(t-.5)*(2.055-.06*j)
        row=[]
        for a,b in [(-1,-.5),(-.93,-1),(0,-1),(.91,-1),(1,-.6),(1,.4),(.91,1),(.43,1),(.14,1),(-.46,1),(-.71,1),(-.95,.9),(-1,.53)]:
            y=offset+a*.146
            row.append((x*cos(angle)-y*sin(angle),y*cos(angle)+x*sin(angle),.85+j*.035+.019*b+.038*sin(7*pi*t+a*.65)+.01*a-.259*(2*t-1)**8))
        R.append(row)
    loft(R,lambda j,i:'Fat' if i in (7,9) else 'Bacon')
greens(.912,.929,'Leaf',.2)
greens(.941,.911,'Leaf2',.54)
for j in range(3):
    a=.25+j*T/3
    disc(1.002+.014*j,.497,.475,.074,'Tomato',.419*sin(a),-.427*cos(a),.005,28,.023*(-1)**j)
for j in range(3):
    a=-.61+j*2.18+variant*.44
    x=.712*sin(a);y=-.71*cos(a)
    disc(1.074,.259,.25,.052,'Pickle',x,y,.013,24,.052)
    disc(1.107,.226,.216,.025,'Dill',x,y,.011,24,.045)
for a,d in [(-.91+.36*variant,.253),(.84+.29*variant,.187),(2.71,.23)]:
    drip(a,.964,1.006,d+.081,.106,'Sludge')
disc(1.108,.804,.8,.049,'Onion',wobble=.012,n=40)
disc(1.132,.813,.815,.032,'White',wobble=.008)
joint('Brioche','Filling',(0,.027,1.128))
disc(1.162,.86,.86,.05,'Pale')
hull([(1.16,.018,.008,.748,.762),(1.169,.018,.008,.828,.832),(1.205,.021,.008,.873,.87),(1.277,.022,.008,.889,.888),(1.389,.027,.011,.86,.865),(1.507,.029,.011,.778,.789),(1.603,.022,.008,.63,.646),(1.68,.01,.004,.454,.465),(1.723,0,0,.224,.231),(1.73,0,0,.082,.084)],'Bun',40)
from mathutils.bvhtree import BVHTree
bun=BVHTree.FromPolygons(parts[current][0],parts[current][1])
for i in range(28):
    a=2.39996*i;r=.794*sqrt((i+.38)/28)
    x=r*sin(a);y=r*.91*cos(a)
    p,n,_,_=bun.ray_cast(V((x+.018,y-.015,2.5)),V((0,0,-1)))
    p+=n*.004
    d=V((cos(a*.37),sin(a*.37),0))
    u=(d-d.dot(n)*n).normalized();v=u.cross(n)
    loft([[p+u*l*1.17+w*1.1*(v*cos(T*j/8)+n*.85*sin(T*j/8)) for j in range(8)] for l,w in [(-.044,.005),(-.026,.017),(.01,.021),(.037,.012),(.044,.003)]],'Seed')
# Wet fillings, bruised crust and unevenly compressed crumb. Keep the seams
# at the eight cheese pulls intact so existing animation can be shared.
def sat(x): return max(0,min(1,x))
def smooth(x):
    x=sat(x);return x*x*(3-2*x)
def decay(p,kind):
    x,y,z=p
    a=atan2(x,-y); r=sqrt(x*x+y*y)
    phase=variant*2.389
    edge=smooth((r-.655)/.192)
    high=smooth((z-.614)/.562)
    dome=smooth((z-1.167)/.437)
    low=smooth(z/.195)*smooth((.526-z)/.195)
    drift=[.147,-.139,.078][variant]
    lean=[-.123,.104,-.057][variant]
    scale=1+edge*(.038*sin(3*a+phase+z*3)+.029*cos(5*a+phase-z)+.013*cos(11*a+1.3+z*7))
    # Rot collapsed one side and wrinkled the opposite one.
    u,v=[(.414,-.427),(-.384,-.439),(-.232,-.548)][variant]
    bruise=math.exp(-((x-u)**2+(y-v)**2)/.079)
    notch=math.exp(-((x+u*.84)**2+(y+.50)**2)/.044)
    slump=.193*bruise+.102*notch+.045*sin(5*x+3*y+phase)+.028*sin(10*y+phase)*cos(7*x)
    xx=x*scale+drift*high+lean*.41*low-.077*bruise*high+.030*dome*sin(6*y+phase)
    yy=y*scale+high*[-.065,.035,-.129][variant]+dome*.032*sin(7*x+phase)+high*bruise*.095
    zz=z+lean*high*x-.036*high*cos(4*y+phase)+low*(.023*sin(6*x+phase)+.028*y)
    zz+=edge*smooth(z/.23)*(.033*cos(4*a+phase)+.018*sin(7*a-z*6))
    zz-=slump*dome
    if kind=='Filling' and z>.747:
        t=[.116,-.238,.301][variant]*smooth((z-.747)/.099)
        xx,yy=xx*cos(t)-yy*sin(t),xx*sin(t)+yy*cos(t)
    return (xx,yy,zz)
for kind in ['Loaf','Filling','Brioche']:
    parts[kind][0]=[decay(pt,kind) for pt in parts[kind][0]]
# Matt, irregular blooms projected on the actual bent roll. No spherical spots.
bread_tris=[f for f,c in zip(parts[current][1],parts[current][2]) if c=='Bun']
surface=BVHTree.FromPolygons(parts[current][0],bread_tris)
def bloom(x,y,r,seed,shade):
    rand=random.Random(seed)
    v=V((x,y,1.315 if y<-.88 else 1.63))
    p,n,f,d=surface.find_nearest(v)
    if n.z<0:n=-n
    t1=n.orthogonal().normalized();t2=n.cross(t1)
    def sample(p):
        hit,normal,_,_=surface.find_nearest(p)
        if normal.dot(n)<0:normal=-normal
        return hit,normal
    def patch(start,radius,typ,pad):
        rings=[]
        directions=14 if radius>.055 else 9
        theta=rand.random()*T
        for fac,h in [(.73,-.008),(1,.002),(.91,.005),(.75,.008),(.58,.011),(.31,.014)]:
            row=[]
            for i in range(directions):
                a=T*i/directions
                b=radius*fac*(1+.127*sin(a*3+theta)+.114*sin(5*a-.56*theta))
                pos,no=sample(start+(t1*cos(a)+t2*sin(a))*b)
                row.append(pos+no*(h+pad))
            rings.append(row)
        shades=[['Damp','Damp','Bloom','Bloom','Spore','Heart','Heart'],['Bloom','Bloom','Fuzz','Fuzz','Spore','Spore','Spore'],['Damp','Damp','Damp','Stain','Stain','Stain','Stain']][typ]
        loft(rings,lambda j,i:shades[min(6,max(0,j+1))])
    patch(p,r,shade,0)
    for j in range(6):
        a=T*j/6+rand.random()*.46
        f=rand.uniform(.83,1.64)
        q,_=sample(p+r*f*(t1*cos(a)+t2*sin(a)))
        patch(q,r*rand.uniform(.12,.414),rand.choice([0,1,2]),.001+j*.00074)
sites=[[(.49,-.663,.151),(-.388,-.59,.102),(-.211,.237,.117),(.613,.276,.132)],
       [(-.594,-.523,.154),(.252,-.62,.138),(.099,.197,.093),(-.561,.53,.11)],
       [(-.198,-.703,.186),(.624,-.413,.118),(.087,.235,.133),(.551,.38,.091)]][variant]
sites.append([(.062,-1.02,.084),(-.671,-.971,.097),(.462,-.992,.124)][variant])
for j,(x,y,r) in enumerate(sites):
    bloom(x,y,r,871+21*variant+j,[0,1,0,2,0][j])
# Each cheese pull is tethered from the bottom patty to the top, with a
# tapered waist. Its frame follows the two attachment points, not the ground.
strands=[]
for i,(x,y,w) in enumerate([(-.55,-.39,.142),(-.426,-.526,.048),(.293,-.624,.077),(.508,-.362,.139),(-.013,.255,.329),(-.33,.124,.164),(.445,.123,.191),(-.523,.214,.124)]):
    n='Cheddar_%02d'%i
    start=V((x,y,.535));end=V((x,y,.605))
    joint(n,'Loaf',start)
    hull([(.535+.07*f,x+(.022 if i%2 else -.031)*sin(f*pi),y+.036*sin(f*pi),r*w,r*w*.76)for f,r in [(0,1.4),(.18,1.44),(.246,1.08),(.305,.69),(.43,.402),(.603,.312),(.725,.476),(.795,.78),(.856,1.19),(.91,1.375),(1,1.36)]],'Toasted' if i>=4 else ('Melty' if i%2 else 'Cheese'),12)
    strands.append((n,start,end))
# Size is baked into the vertices and rest bones (not an unapplied rig scale).
S=.38
for k,(parent,loc) in list(joints.items()):
    joints[k]=(parent,loc*S)
    parts[k][0]=[tuple(V(p)*S) for p in parts[k][0]]
strands=[(name,lo*S,hi*S) for name,lo,hi in strands]
verts=[];faces=[];cols=[];groups={}
for name,(vs,fs,cs) in parts.items():
    k=len(verts);verts.extend(vs);faces.extend([[i+k for i in f] for f in fs]);cols.extend(cs)
    groups[name]=list(range(k,len(verts)))
mesh=bpy.data.meshes.new('Flop.Shell')
mesh.from_pydata(verts,[],faces)
for m in mats.values(): mesh.materials.append(m)
for f,cn in zip(mesh.polygons,cols):f.material_index=list(mats).index(cn)
bm=bmesh.new();bm.from_mesh(mesh)
bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
assert all(e.is_manifold for e in bm.edges)
assert min(f.calc_area() for f in bm.faces)>1e-8
bm.to_mesh(mesh);bm.free();mesh.update()
obj=bpy.data.objects.new('Flop',mesh);sc.collection.objects.link(obj)
for f in mesh.polygons:f.use_smooth=True
mesh.update()
mesh.calc_loop_triangles()
# Soft local contact occlusion. Keep the display colors independent of the scene lights.
from mathutils.bvhtree import BVHTree
def contact(v):
    n=v.normal.normalized()
    if n.length<.1: return 1.
    tangent=n.orthogonal().normalized(); bit=n.cross(tangent)
    o=v.co+.002*n
    occluded=0.
    for i in range(20):
        z=sqrt((i+.5)/20)
        d=n*z+(tangent*cos(2.4*i)+bit*sin(2.4*i))*sqrt(1-z*z)
        dist=tree.ray_cast(o,d,.163)[3]
        if dist is not None:occluded+=(1-dist/.163)**1.2
    return round(max(.36,1.-.93*occluded/20),3)
tree=BVHTree.FromPolygons([v.co for v in mesh.vertices],[tuple(f.vertices) for f in mesh.polygons])
contacts=[max(.91 if v.co.z>.716 else (.77 if .273<v.co.z<.377 else .47),contact(v)) for v in mesh.vertices]
ao=mesh.attributes.new('FlopAO','FLOAT','POINT')
ao.data.foreach_set('value',contacts)
for n,m in mats.items():
    m.use_nodes=True
    nt=m.node_tree
    atr=nt.nodes.new('ShaderNodeAttribute');atr.attribute_name='FlopAO';atr.location=(-625,-40)
    mul=nt.nodes.new('ShaderNodeMixRGB');mul.blend_type='MULTIPLY';mul.inputs[0].default_value=1
    mul.inputs[1].default_value=m.diffuse_color;mul.location=(-390,0)
    nt.links.new(atr.outputs['Color'],mul.inputs[2])
    bsdf=nt.nodes.get('Principled BSDF')
    nt.links.new(mul.outputs[0],bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value=m.roughness

print('Mesh',len(mesh.vertices),len(mesh.loop_triangles),'triangles')
lookup={i:name for name,ids in groups.items() for i in ids}
data={name:[] for name in parts if groups[name]}
for tri in mesh.loop_triangles:
    a,b,c=tri.vertices
    data[lookup[a]].append([[*mesh.vertices[i].co,*mesh.vertices[i].normal,contacts[i]] for i in (a,c,b)]+[list(colors)[tri.material_index]])
out=dict(palette=colors,geo=data,frames=[])
def send():
    (base.parent/'Flop_frames.json').write_text(json.dumps(out,separators=(',',':')))
if mode=='review':
    send()
else:
    arm=bpy.data.armatures.new('Flop.Skeleton')
    rig=bpy.data.objects.new('Flop.Rig',arm);sc.collection.objects.link(rig)
    bpy.context.view_layer.objects.active=rig; rig.select_set(True)
    arm.display_type='STICK'
    bpy.ops.object.mode_set(mode='EDIT')
    for k,(parent,pt) in joints.items():
        b=arm.edit_bones.new(k);b.head=pt;b.tail=pt+V((0,.078,0))
        if parent:b.parent=arm.edit_bones[parent]
        b.use_deform=bool(groups[k])
    bpy.ops.object.mode_set(mode='OBJECT')
    obj.parent=rig
    for k,ids in groups.items():
        if ids:obj.vertex_groups.new(name=k).add(ids,1,'REPLACE')
    mod=obj.modifiers.new('Flop.Segments','ARMATURE');mod.object=rig
    assert all(len(v.groups)==1 and v.groups[0].weight==1 for v in mesh.vertices)
    bones=rig.pose.bones
    def turn(k,x=0,y=0,z=0):
        bones[k].rotation_quaternion=Euler(tuple(map(radians,(x,y,z))),'XYZ').to_quaternion()
    def capture():
        bpy.context.view_layer.update()
        pose={}
        for k in data:
            m=bones[k].matrix @ arm.bones[k].matrix_local.inverted()
            pose[k]=[list(x)[:3] for x in m.col]
        out['frames'].append(pose)
    # Motion references, text descriptions only, not video or sampled poses:
    # R.E.P.O. repeated bites, https://www.destructoid.com/how-to-beat-every-monster-in-r-e-p-o/
    # 3D clam opening and closing, https://www.mariowiki.com/Clam
    # Original staging: planted squish, low skipping arc, both halves fan
    # apart around the heel, fast slap before contact, delayed bun settle.
    # Each 20-frame loop travels 1.64 m in the game. Alternate a heavier
    # slap with a smaller one. Rush fits a third snap into the same time.
    STRIDE=1.64
    def smooth(x):
        t=min(1,max(0,x))
        return t*t*(3-2*t)
    def phase(u,charge):
        beats=3 if charge else 2
        n=(u%1)*beats
        return beats,int(n),n-int(n)
    def pose(u,charge=False,stress=False):
        beats,beat,t=phase(u,charge)
        push=.226 if charge else .245
        f=max(0,(t-push)/(1-push))
        arc=4*f*(1-f)
        sign=[-1,1,-.58][beat]
        energy=([1.,.76,.93] if charge else [1.,.81])[beat]
        crush=sin(pi*t/push)**2 if t<push else 0.
        # Quick outward pop, a readable open silhouette and a much quicker clap.
        jaw=smooth((t-.13)/.37)*(1.-smooth((t-.62)/.265))
        if stress:jaw=(1.-cos(T*u))*.5;energy=1.05
        tilt=(52 if charge else 43)*jaw*energy
        sy=STRIDE/beats*(t-push*.5-smooth(f))
        # Floor contact is stationary in world space while the base compresses.
        # Tilt the lower heel up in flight. At closure the burger pitches forward.
        pitch=radians(arc*(17*jaw*energy-5.0*(1.-f)))
        roll=radians(arc*sign*(6.5-3*f))
        yaw=radians(arc*sign*(8.-11*f))
        lift=(.131 if charge else .155)*arc*energy
        loaf=bones['Loaf']
        loaf.location=(.026*sign*arc,sy,lift)
        loaf.rotation_quaternion=Euler((pitch,roll,yaw)).to_quaternion()
        h=1.-crush*(.187 if charge else .16)+.055*jaw*arc
        loaf.scale=(1/sqrt(h),1/sqrt(h),h)
        b=bones['Filling']
        b.location=V((.014*jaw*sign,-.038*jaw,.054*jaw))*S
        turn('Filling',-tilt,2.5*sign*jaw,2.3*sign*jaw)
        p=joints['Filling'][1]
        # Top bread lags behind the patty, then catches up just after the snap.
        follow=sin(T*(t-.10))*arc
        turn('Brioche',3.7*follow,2.2*sign*arc,-3.6*sign*follow)
        bones['Brioche'].location=V((.022*sign*arc,.036*follow,-.012-.032*crush))*S
        for n,lo,hi in strands:
            tip=p+b.rotation_quaternion@(hi-p)+b.location
            axis=tip-lo
            r=axis.length/(hi-lo).length
            q=V((0,0,1)).rotation_difference(axis)
            bones[n].rotation_quaternion=q
            width=max(.69,min(1.03,r**(-.2))) if n<'Cheddar_04' else 1.0
            bones[n].scale=(width,width,r)
    if mode=='stress':
        for i in range(17):
            pose(i/16,True,True);capture()
        send()
    else:
        import numpy as np
        coords={k:np.array([mesh.vertices[idx].co[:] for idx in ids]) for k,ids in groups.items() if ids}
        print('rest height',max(c[:,2].max() for c in coords.values()))
        rig['forward']='-Y';rig['fps']=30;rig['root_motion']='in place, linear travel cancelled in stance'
        rig['actions']='Flutter, SnapRush';rig['stride_m']=STRIDE;rig['loop_playback']='1 <= frame < 21'
        rig.animation_data_create()
        for charge in (False,True):
            nm='SnapRush' if charge else 'Flutter'
            action=bpy.data.actions.new(nm);action.use_fake_user=True
            action.use_frame_range=True;action.frame_start=1;action.frame_end=21
            action.use_cyclic=True;action['loop']=True;action['fps']=30
            rig.animation_data.action=action
            action['claps_per_cycle']=3 if charge else 2
            for j in range(81):
                pose(j/80,charge)
                for b in bones:
                    if b.name!='Root':
                        for prop in ['rotation_quaternion','location','scale']:
                            b.keyframe_insert(prop,frame=1+j*.25,group=b.name)
            start=len(out['frames']);bottoms=[];highs=[];slide=[];tether=[]
            for j in range(161):
                sc.frame_set(1+j//8,subframe=(j%8)*.125);bpy.context.view_layer.update()
                if j%2==0:capture()
                def deform(key):return bones[key].matrix @ arm.bones[key].matrix_local.inverted()
                m=deform('Loaf'); head=deform('Filling')
                heights=[]
                for key,points in coords.items():
                    row=np.array(deform(key)[2])
                    heights.append((points*row[:3]).sum(axis=1)+row[3])
                bottoms.append(min(a.min() for a in heights));highs.append(max(a.max() for a in heights))
                for n,lo,hi in strands:
                    linkmat=deform(n)
                    tether += [((linkmat@lo)-(m@lo)).length,((linkmat@hi)-(head@hi)).length]
                beats,beat,t=phase(j/160,charge);push=.226 if charge else .245
                if t<push:slide.append(abs(m.translation.y-STRIDE/beats*(t-push*.5)))
            err=max(abs(u-v) for k in data for c,d in zip(out['frames'][start][k],out['frames'][-1][k]) for u,v in zip(c,d))
            assert max(highs)<1.3
            print(nm,'max height',round(max(highs),4),'ground min',round(min(bottoms),4),'drift',round(max(slide),4),'seam',round(err,5),'tether',round(max(tether),4))
            assert min(bottoms)>-.004 and max(slide)<.015 and max(tether)<.016 and err<1e-5
        rig.animation_data.action=bpy.data.actions['Flutter'];sc.frame_set(1)
        for a in bpy.context.screen.areas:
            if a.type=='VIEW_3D':
                a.spaces.active.shading.color_type='MATERIAL'
                a.spaces.active.overlay.show_overlays=False
                a.spaces.active.region_3d.view_location=(0,0,.375)
                a.spaces.active.region_3d.view_distance=1.84
                a.spaces.active.region_3d.view_rotation=Euler((radians(82),0,radians(20))).to_quaternion()
        if check:send()
        dest=str(base/'Stage3_Flop.blend')
        bpy.ops.wm.save_as_mainfile(filepath=dest)
        bpy.ops.wm.open_mainfile(filepath=dest)
        r=bpy.data.objects['Flop.Rig']
        assert r.animation_data.action.name=='Flutter' and bpy.context.scene.frame_current==1
        assert len(bpy.data.armatures)==1 and len(bpy.data.objects['Flop'].data.materials)==len(colors)
        for a in bpy.data.actions:
            print(a.name,a.frame_range[:],a.use_fake_user,len(r.data.bones))
            assert a.use_fake_user and tuple(a.frame_range)==(1.,21.)
