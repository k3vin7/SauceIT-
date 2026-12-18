# Blender 5.2 | Texas fair: fermented jam doughnut | faces -Y | metres
# blender --background --factory-startup --python Stage3_JamRoll_build.py
import bpy,bmesh,sys,math,random,json
from pathlib import Path
from math import sin,cos,pi,radians,acos,atan2,sqrt
from mathutils import Vector as V, Quaternion as Q, Euler, Matrix
base=Path(__file__).resolve().parent
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
mode=args[-1] if args else 'build'
flavour=args[0] if len(args)>1 else 'berry'
model={'berry':'JamRoll','cookie':'CookieRoll','maple':'MapleRoll'}[flavour]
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
colors=dict(Crust='DE7929',FryLine='FFBF68',Dark='9C3C18',Honey='E88B32',Lip='B6224B',Glaze='E84676',Blush='FE8694',Pit='2A0D21',Tart='58122B',Gum='A62247',Ooze='D01941',Shard='FFDF94',Toast='B96022',Bloom='AEAF67',Mold='4D704B',Rot='263936',Sour='D3CB8D',Cream='FFF0C5',Mint='45E5BC',Star='FFD034',Berry='E62736',Sky='44CDEC',Cocoa='662238',Jam='871632',Shine='FFD9D7')
colors.update(Skin='DA2859',Flush='EF2754',Coral='FA4661',Custard='FFDEE4')
if flavour=='cookie':
    colors.update(Glaze='592A28',Lip='321821',Crust='C2612B',FryLine='FFE7B1',Honey='9A4228',
        Jam='E1BB8E',Ooze='F6D6AF',Skin='74332A',Flush='9F4432',Coral='BC6148',Blush='C18566',
        Custard='FFDCC2',Gum='522233',Tart='311B27',Pit='160F1A',Toast='9A452A',
        Biscuit='281724',Crumb='462335',Filling='FFF2C9',Berry='FFBC76')
elif flavour=='maple':
    colors.update(Glaze='F9AC35',Lip='B54C19',Crust='A5441B',FryLine='FFC562',Honey='C9531D',
        Jam='9E2616',Ooze='D45713',Skin='EF7714',Flush='EB5011',Coral='FF9223',Blush='FFBA4A',
        Custard='FFF9C5',Gum='9A2D19',Tart='631925',Toast='B74819',Berry='FFCA44',
        Bacon='B12621',Fat='FFB478',Crisp='731728',Meat='DC4222')
mats={}
def linear(v): return ((v+.055)/1.055)**2.4 if v>.04045 else v/12.92
for n,c in colors.items():
    m=bpy.data.materials.new('JamRoll.'+n)
    m.diffuse_color=tuple(linear(i/255) for i in bytes.fromhex(c))+(1,)
    m.roughness=.54 if n in ('Glaze','Jam','Berry','Blush') else .79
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
joint("Root",None,(0,0,0))
joint("Hub","Root",(0,0,.62))
joint("Pastry","Hub",(0,0,.62))
joint("Jaw","Pastry",(0,-.014448,.59554))
joint("Split","Pastry",(0,-.014448,.59554))
use("Pastry")
# X is the axle. Both the radial bite and the split in the tread must
# read at speed, even if the camera sees just the narrow rolling edge.
def span(a,b):
    return atan2(sin(a-b),cos(a-b))

def radial(a):return V((0,sin(a),cos(a)))
def tangent(a):return V((0,cos(a),-sin(a)))
X=V((1,0,0));C=V((0,0,.60))
def polar(a,r,x):return C+radial(a)*r+X*x
def pulse(a,mid,w):return math.exp(-(span(a,mid)/w)**2)
def lip(a):return .268+.015*sin(3*a+.7)+.013*sin(6*a)+.008*cos(11*a)
def seam(a):return .020*sin(3*a)+.017*sin(8*a-.4)
def width(a):return .089+.015*sin(5*a)+.009*sin(11*a+1)
def fold(a,side):
    return .016*cos(5*a+side)+.008*sin(11*a)+.022*sin(3*a-side)+.009*sin(8*a)
def crust(a,s):
    # Each row goes from the split, around the icing, to the center.
    o=.596+.006*sin(6*a+1)+.004*sin(13*a)
    l=lip(a); f=fold(a,s);mid=seam(a);w=width(a)
    run=(.075*pulse(a,.55+s*.24,.15)+.06*pulse(a,1.62+s*.2,.17)+.082*pulse(a,4.98-s*.34,.103)+.05*pulse(a,3.5,.24))
    crack=.056*pulse(a,.18+s*.12,.08)+.038*pulse(a,4.37-s*.12,.12)
    rows=[(o-.082,mid,'Pit'),(o-.068,mid+s*w*.74,'Tart'),(o-.037,mid+s*w*.98,'Jam'),
          (o-.018,mid+s*w,'Gum'),(o-.001,mid+s*(w+.022),'FryLine'),(o-.005,mid+s*(w+.046),'Honey'),
          (o-.035,s*(.169+f*.46),'Crust'),(o-.056,s*(.19+f*.32),'Crust'),
          (o-.05+run*.54-crack,s*(.172+f*.42-run*.67+crack*.4),'Lip'),
          (o-.036+run*.49-crack,s*(.173+f*.42-run*.6+crack*.49),'Glaze'),
          (o-.044+run*.41-crack,s*(.193+f*.47-run*.34+crack*.45),'Glaze'),
          (.514+run*.23-crack*.8,s*(.220+f*.68),'Glaze'),
          (.466-crack*.3,s*(.233+f*.96),'Glaze'),
          (.412+f*.24,s*(.237+f),'Glaze'),
          (.366+f*.32,s*(.225+f*.81),'Glaze'),
          (l+.070,s*(.207+f*.53),'Glaze'),(l+.046,s*(.199+f*.44),'Lip'),
          (l+.034,s*(.172+f*.38),'Crust'),(l+.022,s*(.157+f*.25),'Honey'),
          (l+.002,s*(.15+f*.26),'Gum'),(l-.009,s*(.132+f*.23),'Jam'),
          (l+.012,s*.091,'Tart'),(l+.037,s*.046,'Pit'),(l+.042,0,'Pit')]
    return [(polar(a,r,x),c) for r,x,c in rows]
vs,fs,cs=parts[current]
N=96
for i in range(N):
    a=T*i/N
    plus=crust(a,1);minus=crust(a,-1)
    loop=plus+minus[-2:0:-1];m=len(loop)
    for j,(p,col) in enumerate(loop):
        vs.append(tuple(p))
        if j>=len(plus)-1:col=minus[m-j-1][1]
        fs.append([u%N*m+v%m for u,v in ((i,j),(i+1,j),(i+1,j+1),(i,j+1))])
        cs.append(col)
def stripe(knots,radii,color,n=7):
    rings=[]
    for k,(p,r) in enumerate(zip(knots,radii)):
        axis=(knots[min(k+1,len(knots)-1)]-knots[max(k-1,0)]).normalized()
        u=axis.orthogonal().normalized() if k==0 else (u-axis*axis.dot(u)).normalized()
        v=axis.cross(u)
        rings.append([p+r*(u*cos(T*j/n)+v*sin(T*j/n)) for j in range(n)])
    loft(rings,color)
anchors={}
def shard(p,along,wide,thick,w,d,bend):
    # Rounded caramel base and chipped, crooked wedge. Never thin planes.
    rings=[]
    for t,r in [(0,.67),(.19,1),(.42,.93),(.79,.42),(1,.105)]:
        ctr=p+t*along+ bend*t*t
        rings.append([ctr+r*(wide*w*cos(T*j/7)+thick*d*sin(T*j/7)) for j in range(7)])
    loft(rings,lambda j,i:'Toast' if j<1 else 'Shard' if j==1 else 'Cream')
for s in (-1,1):
    for i in range(15):
        a=T*(i+.105*s+rnd.uniform(-.105,.105))/15
        r=lip(a);w=rnd.uniform(.037,.054)
        length=rnd.uniform(.084,.139)+(.059 if i in [1,5,8,12] else 0.)
        p=polar(a,r+.032,.126*s)
        shard(p,-radial(a)*length,tangent(a),X,w,.034,tangent(a)*rnd.uniform(-.036,.037)-X*s*.031)
        if i%3!=2:
            oval(p-X*s*.016-radial(a)*.004,(.044,w,w),'Gum',8,4,.13)
    # The outer seam has its own shorter interlocking sugar fragments.
    for i in range(23):
        a=T*(i+(.48 if s>0 else 0)+rnd.uniform(-.13,.13))/23
        p=polar(a,.561,seam(a)+s*(width(a)+.024))
        shard(p,-X*s*rnd.uniform(.086,.152),tangent(a),radial(a),rnd.uniform(.034,.063),.024,radial(a)*.016+tangent(a)*.018)
    def top(a,r):
        return polar(a,r,s*(.239+fold(a,s)-1.85*(r-.433)**2))
    # Toppings use a separate seed so they never affect the pastry rig.
    topping=random.Random(138+s)
    if flavour=='cookie':
        # Stacked half-cookies with a cream seam and chipped embossed wafers.
        for a,r,sz in [(.21,.43,.085),(.49,.404,.054),(1.91,.44,.077),(2.84,.417,.057),
                        (3.26,.415,.097),(3.54,.473,.049),(4.94,.402,.093),(5.26,.455,.058)]:
            first=len(vs)
            p=top(a,r)-X*s*.038
            ring=[]
            for j in range(12):
                b=T*j/12
                u,v=cos(b),sin(b)
                u=min(u,.46 if j!=0 else .27)
                ring.append((tangent(a)*u+radial(a)*v)*sz)
            rows=[(0,.86),(.017,1.),(.034,1.),(.036,.91),(.051,.91),(.053,1.),(.07,1.),(.076,.87)]
            loft([[p+X*s*h+vec*w for vec in ring] for h,w in rows],
                lambda j,i:'Filling' if j==3 else 'Crumb' if j in (0,5) else 'Biscuit')
            for j in [3,5,7,9]:
                oval(p+X*s*.074+ring[j]*.63,(.009,sz*.12,sz*.12),'Crumb',6,3)
            for k in range(first,len(vs)):anchors[k]=r
        for a in [.80,2.39,3.88,5.63]:
            for off in (-.075,.055):
                knots=[top(a+off+.21*sin(j*.21-.9),.33+j*.012)-X*s*.003 for j in range(18)]
                knots[0]-=X*s*.028;knots[-1]-=X*s*.025
                stripe(knots,[.015]*18,'Filling')
    elif flavour=='maple':
        # Solid wavy strips with marbled fat and seared edges.
        for a,tilt,length in [(.37,1,.35),(.88,-1,.23),(1.85,-1,.5),(2.87,1,.46),(3.33,1,.32),
                              (4.02,-1,.28),(4.91,1,.38),(5.45,-1,.32),(6.02,-1,.23)]:
            rings=[]
            for j in range(13):
                q=j/12-.5
                angle=a+length*q
                r=.429+tilt*.156*q+.012*sin(j*.83)
                h=.009+.018*sin(j*1.27+a)-.041*abs(2*q)**6
                axis=(radial(angle)-tangent(angle)*tilt*.69).normalized()
                w=.048+.008*sin(j*1.88)
                p=top(angle,r)+X*s*h
                rings.append([p+axis*w*u+X*s*v for u,v in
                    [(-1,-.017),(-1,.009),(-.87,.015),(-.55,.017),(-.23,.018),(.38,.017),(.58,.016),(.88,.015),(1,.01),(1,-.017)]])
            bands=['Crisp','Bacon','Meat','Fat','Bacon','Fat','Meat','Bacon','Crisp','Bacon']
            loft(rings,lambda j,i:bands[i])
    placed=[]
    for _ in range(320):
        a=rnd.random()*T;r=rnd.uniform(.368,.516)
        if abs(span(a,3.26))<.38 or abs(span(a,1.04))<.4 or abs(span(a,4.48))<.43 or abs(span(a,5.9))<.35:continue
        p=top(a,r)-X*s*.003
        if any((p-q).length<.081 for q in placed):continue
        placed.append(p)
        t=rnd.random()*T
        if flavour!='berry':
            color=topping.choice(['Filling','Crumb','Biscuit'] if flavour=='cookie' else ['Cream','Honey','Toast'])
            oval(p-X*s*.008,(.029,.021,.016),color,5,4,.22)
            if len(placed)>=15:break
            continue
        v=(tangent(a)*cos(t)+radial(a)*sin(t))*rnd.uniform(.021,.041)
        link(p-v,p+v,[(0,.008),(.13,.016),(.86,.016),(1,.008)],rnd.choice(['Cream','Mint','Star','Berry','Sky','Cocoa']),7)
        if len(placed)>=29:break
    # Broken icing, wet pockets and a spreading, irregular bloom of mould.
    for a,r,sz in [(4.51,.412,.072),(4.66,.435,.035),(4.37,.37,.033),(.07,.458,.046),(2.63,.43,.03)]:
        p=top(a,r)
        oval(p-X*s*.018,(.029,sz*1.16,sz),'Bloom',10,4,.21)
        oval(p-X*s*.006,(.025,sz*.86,sz*.83),'Mold',10,4,.16)
        for j in range(5):
            q=p+X*.012*s+radial(a+j*2.4)*sz*.53
            oval(q,(.014,.013,.011),'Sour' if j==2 else 'Rot',6,3,.17)
    for off in ([-.158,.012,.159] if flavour=='berry' else []):
        knots=[top(3.17+off+.18*sin(j*.24),.347+j*.012) for j in range(16)]
        knots[0]-=X*s*.027;knots[-1]-=X*s*.019
        stripe(knots,[.014]*len(knots),'Cream')
    for a in [1.13,1.29,5.83]:
        knots=[top(a+.034*sin(j*.94),.46-j*.019)-X*s*(.003+.013*(j/6)**2) for j in range(7)]
        knots.extend([polar(a,lip(a)+.021,s*.167),polar(a,lip(a)-.006,s*.127)])
        stripe(knots,[.015,.029,.024,.013,.012,.012,.019,.019,.024],'Jam')
# Uncooked strands stretched across the hole with a bright jam drop at the pinch.
for a,b,x,w in [(.72,2.18,.045,.012),(1.05,2.08,.029,.008),(-.53,-2.58,-.017,.009),(-.77,-2.37,-.012,.016)]:
    start=polar(a,lip(a)+.084,x);end=polar(b,lip(b)+.084,x)
    knots=[start.lerp(end,j/10)+V((.021*sin(pi*j/10),.013*sin(pi*j/10),-.026*sin(pi*j/10))) for j in range(11)]
    stripe(knots,[w*(.62+3*abs(j/5-1)**4) for j in range(11)],'Ooze')
    oval(knots[6],(w*1.2,w*1.27,w*1.96),'Berry',7,4)
# Preserve the pastry envelope and swell the blisters along the axle.
limits=[(-.29280153,.29492593),(-.61363709,.58474088),(0.,1.19107985)]
bounds=[(min(p[k] for p in vs), max(p[k] for p in vs)) for k in range(3)]
def remap(p):
    return V(tuple(lo+(p[k]-mn)*(hi-lo)/(mx-mn) for k,((lo,hi),(mn,mx)) in enumerate(zip(limits,bounds))))
vs[:]=[tuple(remap(p)) for p in vs]
bulges={}
# Wide, asymmetric domes melt into the frosting at their buried skirts.
# Each row is a rest radius/depth, inflated radius/depth and icing band.
profile=[(.67,-.91,.82,-.91,'Glaze'),(1.,-.30,1.49,-.34,'Glaze'),
         (.96,.04,1.67,.09,'Glaze'),(.94,.12,1.68,.39,'Skin'),
         (.84,.24,1.63,.91,'Flush'),(.74,.34,1.49,1.38,'Flush'),
         (.57,.44,1.23,1.76,'Flush'),(.42,.51,.90,2.04,'Coral'),
         (.24,.56,.52,2.19,'Coral'),(.085,.58,.18,2.26,'Coral')]
def blister(a,r,s,sz,stage):
    a+={'berry':0.,'cookie':.19,'maple':-.24}[flavour]*s
    p=remap(polar(a,r,s*(.237+fold(a,s)-1.85*(r-.433)**2)))
    p.x=s*min(abs(p.x),.292-.48*sz)
    rings=[];targets=[]
    n=16 if sz>.07 else 10
    for i,(w,h,ripe,end,_) in enumerate(profile):
        ring=[]
        for j in range(n):
            theta=T*j/n
            wobble=1+.065*sin(3*theta+2*a)+.025*cos(5*theta-a)
            def point(full):
                if full:
                    axial=end*(1.+.095*sin(4*a+s))
                    lateral=ripe
                    radial_width=ripe*min(.94,.122/(1.68*sz))
                else:
                    axial=h*.82
                    lateral=.68*w
                    radial_width=.94*lateral
                across=tangent(a)*(1.04*lateral*cos(theta))+radial(a)*(radial_width*sin(theta))
                drift=tangent(a)*(.19*axial*sin(3*a+s))-radial(a)*(.09*axial)
                return p+sz*(across*wobble+X*s*axial+drift)
            ring.append(point(0))
            targets.append(point(1))
        rings.append(ring)
    start=len(vs)
    # Two irregular flecks in the glaze, off centre on the upper curve.
    def tint(i,j):
        if sz>.08 and (i,j) in [(6,2),(7,2),(7,3),(6,5)]:return 'Custard'
        col=profile[min(max(i,0),len(profile)-1)][4]
        if sz<.065 and col=='Coral':return 'Blush'
        return col
    loft(rings,tint)
    for i,goal in enumerate(targets,start):
        bulges[i]=(goal-V(vs[i]),stage)
        anchors[i]=math.hypot(p.z-.59554,p.y+.014448)
# Offset clusters along the axle so a head-on rush reads as a lopsided boil.
for a,r,sz,stage in [(1.12,.427,.139,0),(.63,.455,.071,1),(1.59,.365,.055,2),
                     (5.72,.403,.103,1),(6.07,.461,.045,2),(4.24,.427,.063,2),
                     (2.30,.423,.085,1),(2.61,.375,.047,2),(3.79,.415,.043,2)]:
    blister(a,r,1,sz,stage)
for a,r,sz,stage in [(.18,.395,.064,1),(.47,.443,.039,2),(1.25,.436,.084,2),
                     (2.08,.404,.048,2),(2.46,.427,.069,1),(3.96,.416,.131,0),
                     (3.48,.449,.068,2),(4.35,.38,.049,1),(5.85,.438,.089,1)]:
    blister(a,r,-1,sz,stage)
assert max(abs(vs[i][0]) for i in bulges)<.2928
verts=[];faces=[];cols=[];groups={}
for name,(vs,fs,cs) in parts.items():
    k=len(verts);verts.extend(vs);faces.extend([[i+k for i in f] for f in fs]);cols.extend(cs)
    groups[name]=list(range(k,len(verts)))
mesh=bpy.data.meshes.new('JamRoll.Shell')
mesh.from_pydata(verts,[],faces)
for m in mats.values(): mesh.materials.append(m)
for f,cn in zip(mesh.polygons,cols):f.material_index=list(mats).index(cn)
bm=bmesh.new();bm.from_mesh(mesh)
bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
assert all(e.is_manifold for e in bm.edges)
assert min(f.calc_area() for f in bm.faces)>1e-8
bm.to_mesh(mesh);bm.free();mesh.update()
obj=bpy.data.objects.new('JamRoll',mesh);sc.collection.objects.link(obj)
for f in mesh.polygons:f.use_smooth=True
mesh.update()
mesh.calc_loop_triangles()
# QA: check the overlap graph of the solid pastry and all of its toppings.
from mathutils.bvhtree import BVHTree
def audit(co):
    edges=list(range(len(co)))
    def root(k):
        while k!=edges[k]:
            edges[k]=edges[edges[k]];k=edges[k]
        return k
    triangles=[tuple(f.vertices) for f in mesh.loop_triangles]
    for a,b,c in triangles:
        edges[root(b)]=root(a);edges[root(c)]=root(a)
    ids=[root(i) for i in range(len(co))]
    tree=BVHTree.FromPolygons(co,triangles,all_triangles=True)
    for a,b in tree.overlap(tree):
        i=triangles[a][0]; j=triangles[b][0]
        if ids[i]!=ids[j]:edges[root(j)]=root(i)
    loose=sorted(set(ids[i] for i in range(len(co)) if root(i)!=root(0)))
    for k in loose[:16]:
        print("loose",k,tuple(round(v,3) for v in co[k]),cols[next(j for j,f in enumerate(faces) if k in f)])
    print('Disconnected parts',len(loose))
    assert not loose
audit([v.co[:] for v in mesh.vertices])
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
contacts=[max(.60,contact(v)) for v in mesh.vertices]
ao=mesh.attributes.new('JamRollAO','FLOAT','POINT')
ao.data.foreach_set('value',contacts)
for n,m in mats.items():
    m.use_nodes=True
    nt=m.node_tree
    atr=nt.nodes.new('ShaderNodeAttribute');atr.attribute_name='JamRollAO';atr.location=(-625,-40)
    mul=nt.nodes.new('ShaderNodeMixRGB');mul.blend_type='MULTIPLY';mul.inputs[0].default_value=1
    mul.inputs[1].default_value=m.diffuse_color;mul.location=(-390,0)
    nt.links.new(atr.outputs['Color'],mul.inputs[2])
    bsdf=nt.nodes.get('Principled BSDF')
    nt.links.new(mul.outputs[0],bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value=m.roughness

print('Mesh',len(mesh.vertices),len(mesh.loop_triangles),'triangles')
lookup={i:name for name,ids in groups.items() for i in ids}
data={name:[] for name in parts if groups[name]}
# Record the fully rounded normals for the real-time shader as well.
ripe_mesh=mesh.copy()
for i,(delta,_) in bulges.items():
    ripe_mesh.vertices[i].co+=delta
ripe_mesh.update()
samples=[]
for i,v in enumerate(mesh.vertices):
    delta,stage=bulges.get(i,((0.,0.,0.),0))
    samples.append([*v.co,*v.normal,contacts[i],*delta,stage,*ripe_mesh.vertices[i].normal,anchors.get(i,0.)])
bpy.data.meshes.remove(ripe_mesh)
for tri in mesh.loop_triangles:
    a,b,c=tri.vertices
    data[lookup[a]].append([samples[i] for i in (a,c,b)]+[list(colors)[tri.material_index]])
out=dict(palette=colors,geo=data,frames=[])
def send():
    (base.parent/(model+'_frames.json')).write_text(json.dumps(out,separators=(',',':')))
if mode=='review':
    send()
else:
    arm=bpy.data.armatures.new('JamRoll.Skeleton')
    rig=bpy.data.objects.new('JamRoll.Rig',arm);sc.collection.objects.link(rig)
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
    mod=obj.modifiers.new('JamRoll.Segments','ARMATURE');mod.object=rig
    assert all(len(v.groups)==1 and v.groups[0].weight==1 for v in mesh.vertices)
    # Shape keys run before the armature. Only blister vertices have deltas.
    obj.shape_key_add(name="Basis")
    for stage in range(3):
        key=obj.shape_key_add(name="Blisters."+str(stage),from_mix=False)
        for i,(d,band) in bulges.items():
            if band==stage:key.data[i].co+=d
        prop='pressure_'+str(stage)
        rig[prop]=0.
        drv=key.driver_add("value").driver
        drv.type='AVERAGE'
        var=drv.variables.new()
        var.targets[0].id=rig
        var.targets[0].data_path='["'+prop+'"]'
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
    # Text references only. Spin as propulsion and a readable explosive rush:
    # https://sonic.sega.jp/SonicFrontiers/information/230624.html
    # https://www.fantime-horror.com/repo/monsters/banger/
    # Original timing: tilt to show the icing, preload against the road,
    # skid in place with rising angular speed, release straight, crush at impact.
    # The burst replaces the pastry with separate ballistic jam and crumb FX in Godot.
    import numpy as np
    xyz=np.array([v.co[:] for v in mesh.vertices])
    # The inner ring bites down. The outer jam seam parts at the same time.
    # Two complementary bands leave the fried dough between them unscaled.
    jaw=bones['Jaw'];split=bones['Split']
    vg=obj.vertex_groups["Pastry"]
    for group,inner in [('Jaw',True),('Split',False)]:
        arm.bones[group].use_deform=True
        g=obj.vertex_groups.new(name=group)
        for v in mesh.vertices:
            r=anchors.get(v.index,math.hypot(v.co.z-.59554,v.co.y+.014448))
            u=(.432-r)/.18 if inner else (r-.446)/.105
            if u<=0: continue
            u=min(u,1.)
            w=u*(2.-u)
            g.add([v.index],w,'REPLACE')
            if w>=1.:vg.remove([v.index])
            else:vg.add([v.index],1.-w,'REPLACE')
    assert all(abs(sum(g.weight for g in v.groups)-1.)<1e-5 for v in mesh.vertices)
    split_xyz=xyz.copy()
    radius=np.hypot(xyz[:,2]-.59554,xyz[:,1]+.014448)
    for i,r in anchors.items():radius[i]=r
    t=np.clip((radius-.446)/.105,0.,1.)
    split_xyz[:,0]=xyz[:,0]*.27*t*t*(3.-2.*t)
    split_xyz[:,1:]=0
    def bite(name,t):
        if name=='Windup':return sin(pi*t)**2*(.5-.5*cos(3*T*t))
        if name=='Roll':return sin(pi*t)**2
        return sin(pi*t)**2
    hub=bones['Hub']; wheel=bones['Pastry']
    wheel.rotation_mode='XYZ'
    def pose(name,t):
        s=sin(pi*t)**2
        scale=1.; angle=0.; lean=0.; yaw=0.
        if name=='Windup':
            scale=1-.16*s
            lean=sin(pi*t)**2*(.11*sin(6*T*t)+.23)
            yaw=-.94*(1-t)**2
            angle=2*T*t*t
        elif name=='Roll':
            angle=T*t
            lean=.044*sin(T*t)
        elif name=='Pop':
            scale=1.
            lean=.065*sin(pi*t)
        for stage in range(3):
            u=max(0.,min(1.,(t-.09*stage)/(.68+.07*stage))) if name=='InflateRush' else float(name=='Pop')
            rig['pressure_'+str(stage)]=u*(2.-u)
        if name=='InflateRush':
            angle=19.*t/.62
            lean=.044*sin(angle)
        snap=sin(angle*.5)**2 if name=='InflateRush' else bite(name,t)
        jaw.scale=(1.,1.,1.-.57*snap)
        split.scale=(1.+.27*snap,1.,1.)
        hub.scale=(1./sqrt(scale),1./sqrt(scale),scale)
        hub.rotation_quaternion=Euler((0,lean,yaw)).to_quaternion()
        wheel.rotation_euler=(angle,0,0)
        hub.location=(0,0,0)
        bpy.context.view_layer.update()
        def matrix():return wheel.matrix@arm.bones['Pastry'].matrix_local.inverted()
        hub.location.z=-float(((xyz+snap*split_xyz)@np.array(matrix()[2][:3])).min()+matrix()[2][3])
        bpy.context.view_layer.update()
        assert min(hub.scale)>.77 and matrix().to_3x3().determinant()>.98
    for name in ('Windup','Roll','InflateRush','Pop'):
        for j in range(25):pose(name,j/24)
    rig['forward']='-Y';rig['fps']=30;rig['actions']='Windup, Roll, InflateRush, Pop'
    rig['root_motion']='in place; one Roll cycle per circumference, exclude final repeated frame'
    rig['radius_m']=.62
    assert len(arm.bones)==5
    rig.animation_data_create()
    for name,steps in [('Windup',21),('Roll',7),('InflateRush',34),('Pop',3)]:
        ac=bpy.data.actions.new(name);ac.use_fake_user=True
        ac.use_frame_range=True;ac.frame_start=1;ac.frame_end=1+steps
        ac.use_cyclic=name=='Roll';ac['loop']=ac.use_cyclic;ac['fps']=30
        rig.animation_data.action=ac
        for j in range(steps*4+1):
            pose(name,j/(steps*4))
            for stage in range(3):rig.keyframe_insert(data_path='["pressure_%d"]'%stage,frame=1+j/4,group="Blisters")
            for prop in ['rotation_quaternion','scale','location']:hub.keyframe_insert(prop,frame=1+j/4,group='Hub')
            for ctl in [jaw,split]:ctl.keyframe_insert('scale',frame=1+j/4,group=ctl.name)
            wheel.keyframe_insert('rotation_euler',frame=1+j/4,group='Pastry')
        first=None;ground=[]
        for j in range(steps*8+1):
            sc.frame_set(1+j//8,subframe=j%8/8)
            bpy.context.view_layer.update()
            m=wheel.matrix@arm.bones['Pastry'].matrix_local.inverted()
            evaluated=obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
            co=np.empty(len(mesh.vertices)*3,dtype=np.float32)
            evaluated.vertices.foreach_get('co',co)
            assert np.isfinite(co).all()
            if name=='InflateRush' and j in (steps*2,steps*4,steps*6):audit(co.reshape(-1,3).tolist())
            if j==steps*4 and name=='Roll':audit(co.reshape(-1,3).tolist())
            ground.append(float(co[2::3].min()))
            if j%4==0:capture()
            if first is None:first=m.copy()
        if name=='InflateRush':
            print("Full inflation: height",co[2::3].max(),"width",np.ptp(co[::3]))
            assert 1.15<co[2::3].max()<1.24 and np.ptp(co[::3])>.99
            audit(co.reshape(-1,3).tolist())
        print(name,'ground limits',min(ground),max(ground),flush=True)
        assert min(ground)>-.016 and max(ground)<.016
        if name=='Roll':assert max(abs(v) for row in m-first for v in row)<1e-5
    rig.animation_data.action=bpy.data.actions['InflateRush'];sc.frame_end=35;sc.frame_set(1)
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.overlay.show_overlays=False;space.shading.color_type='MATERIAL'
            space.region_3d.view_location=(0,0,.6)
            space.region_3d.view_distance=2.25
            space.region_3d.view_rotation=Euler((radians(78),0,radians(60))).to_quaternion()
    if check:send()
    dest=str(base/('Stage3_'+model+'.blend'))
    bpy.ops.wm.save_as_mainfile(filepath=dest)
    bpy.ops.wm.open_mainfile(filepath=dest)
    assert len(bpy.data.armatures)==1 and bpy.data.objects['JamRoll.Rig'].animation_data.action.name=='InflateRush'
    assert bpy.context.scene.frame_current==1 and len(bpy.data.objects['JamRoll'].data.materials)==len(colors)
    assert {a.name:int(a.frame_end) for a in bpy.data.actions if a.use_fake_user}=={'Windup':22,'Roll':8,'InflateRush':35,'Pop':4}
