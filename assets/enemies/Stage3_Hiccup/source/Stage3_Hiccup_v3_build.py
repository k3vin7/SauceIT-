"""Sauce IT! | Stage 3 Texas | Hiccup  -  Blender 5.2
Build: blender --background --factory-startup --python Stage3_Hiccup_v3_build.py
For the proof sheets and animation frames append -- <preview-directory> all
Modes: inspect, stress, proof, board, movie, all. Optionally append the first frame to render.
Movie output is a 30 fps PNG sequence; the identical final sample is omitted.
ffmpeg -framerate 30 -start_number 1 -i frames/take_%04d.png -c:v libx264 -pix_fmt yuv420p -crf 15 -movflags +faststart Hiccup.mp4
Coordinates are authored lengthwise, then baked into Z-up metres, facing -Y.
Palette and food construction after the project's Flap and JamRoll sources.
"""
import bpy,bmesh,sys,random,math
from pathlib import Path
from math import sin,cos,pi,sqrt,radians as rad
from mathutils import Vector as V, Matrix as M, Euler
from mathutils.bvhtree import BVHTree
base=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.file_preview_type='NONE'
bpy.context.preferences.filepaths.save_version=0
sc=bpy.context.scene
sc.unit_settings.system='METRIC'
sc.name='Texas | Hiccup'
sc.render.fps=30
sc.view_settings.view_transform='Standard'
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
preview=Path(args[0]).resolve() if args else None
if preview:preview.mkdir(exist_ok=True,parents=True)
from mathutils import Quaternion as Q
rng=random.Random(405)
meshparts={}; joints={}
S=.794
colors=dict(
    Crust='DC8436', Pit='2A0D21', Tart='631925', Gum='9A2D19', Shard='FFDF94', Toast='AE5927',
    Bloom='BBBD86', Mold='4D704B', Rot='263936', Cream='FFE7BA', Star='FFD034', Berry='E62736',
    Jam='9E2616', Coral='FF9223', Sear='8F1A17', Cheese='EFA51A', Relish='819837',
    Chili='A13916', Bean='66222A', Pip='F6D675', Ruby='D93423', Cherry='9E291E', Lava='F25519',
    Salsa='B12D13', Leaf='606A26', Peel='296138', Pea='91C744', Bun='CA7632', Bottom='CF813C',
    Pale='F5BD67', Sesame='FAD88C', Sauce='922419', Char='731E15', Root='6A1C21', Melty='FFBF36',
    CheeseDeep='B86309', Ivory='FFF3D5', Sugar='FFE2A5', Spore='77916A', Heart='385949', Stick='D89348',
    Red='C43724', Navy='244570', Milk='FFF2CB',Split='FFDB90',Crumb='FFE6AC',Glaze='CE6821',Baked='DE822C',Buttered='EFA044',Biscuit='F2B457',Soft='F7C875',Tan='B45822',
    Stew='C63516',Oil='E74917',Roast='962119',Rouge='B82A13',Kidney='79172A',
    Tomato='F54A24',Paprika='F96923',Glint='FF9A40',Onion='FFF0CF',Ripe='D92E11',
    Bark='58251B',Seared='71301F',Braised='893A23',Beef='9E4A2A',CookedOnion='E9B676',ChileFlake='FA8C37')
materials={}
for key,c in colors.items():
    m=bpy.data.materials.new('Hiccup.'+key)
    m.diffuse_color=tuple(((v/255+.055)/1.055)**2.4 if v>10 else v/3294.6 for v in bytes.fromhex(c))+(1.,)
    m.roughness=.54 if key in ('Stew','Cheese','Star','Coral','Berry','Jam') else .79
    materials[key]=m
def coord(p):
    return V((p[1],-p[0],p[2]))*S
def joint(name,parent,p):
    joints[name]=(parent,coord(p));part(name)
T=pi*2; X=V((1,0,0));Y=V((0,1,0));Z=V((0,0,1))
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
def tube(pts,rs,c,n=9):
    pts=list(map(V,pts));rings=[]
    for i,p in enumerate(pts):
        d=(pts[min(len(pts)-1,i+1)]-pts[max(0,i-1)]).normalized()
        u=d.orthogonal().normalized() if not i else (u-u.dot(d)*d).normalized()
        v=d.cross(u)
        r=rs[i] if isinstance(rs,list) else rs
        rings.append([p+r*(u*cos(j*T/n)+v*sin(j*T/n)) for j in range(n)])
    loft(rings,c)
def oval(p,sz,c,n=9,k=6):
    x,y,z=p;a,b,d=sz
    loft([[(x+a*cos(t)*cos(T*j/n),y+b*cos(t)*sin(T*j/n),z+d*sin(t)) for j in range(n)]
      for t in [-1.34+i*2.68/(k-1) for i in range(k)]],c)
def dice(p,r,c,a):
    u=V((cos(a),sin(a),0));v=Z.cross(u)
    loft([[V(p)+r*(s*(i*u+j*v)+h*Z) for i,j in [(-.8,-1),(.8,-1),(1,-.8),(1,.8),(.8,1),(-.8,1),(-1,.8),(-1,-.8)]]
        for h,s in [(-.9,.82),(-.65,1),(.55,1),(.79,.82)]],c)
def slices(L,r,n):
    for t in [-1.4,-1.08,-.72,-.36]:
        yield -L+r*(1+sin(t)),cos(t)
    for i in range(n+1):
        yield (L-r)*(2*i/n-1),1
    for t in [.36,.72,1.08,1.4]:
        yield L-r+r*sin(t),cos(t)
def raised(p,u,v,axis,rows,col,n=16):
    p=V(p)
    loft([[p+axis*h+f*(u*cos(i*T/n)+v*sin(i*T/n)) for i in range(n)] for h,f in rows],col)
def bend(p,r,c):
    tube(p,r,c,9)
    for q in [p[0],p[-1]]:oval(q,(r,r,r),c,9,5)
def bean(p,s,c,angle=0):
    m=M.Rotation(angle,3,'Z')
    rings=[]
    for x,f in slices(s,.68*s,4):
        rings.append([V(p)+m@V((x,.658*s*f*cos(k*T/9)+.29*x*x/s,.62*s*f*sin(k*T/9))) for k in range(9)])
    loft(rings,c)
def pepper(p,r,tilt,turn):
    m=M.Rotation(tilt,3,'X')@M.Rotation(turn,3,'Y')
    u,v,w=m@X*r,m@Y*r,m@Z*r
    raised(p,u,v,w,[(-.34,.86),(-.26,1),(.16,1),(.26,.89),(.26,.69),(.21,.63)],
        lambda j,i:['Peel','Peel','Leaf','Pea','Leaf','Mold'][max(0,j)],13)
    for j in range(3):
        a=2.09*j+.31
        q=V(p)+.37*(u*cos(a)+v*sin(a))+.22*w
        raised(q,.116*u,.19*v,w,[(-.04,.85),(.04,1),(.1,.55)],'Pip',7)

def sgnpow(x,ex):return math.copysign(abs(x)**ex,x)
def rim(u):
    return V((1.202*sgnpow(cos(u),.536),.656*sgnpow(sin(u),.717),0))
def low(u):return .198-.008*cos(u)+.014*sin(3*u+.66)+.013*cos(6*u-.21)
def top(u):return low(u)+.171*min(1,max(.04,.54+.81*cos(u)))+.011*cos(5*u-.42)
def ringloaf(profile,side):
    rings=[];n=72
    for r,z,c in profile:
        row=[]
        for i in range(n):
            u=T*i/n
            p=rim(u)*(r*(1+.008*cos(7*u)+.005*sin(12*u)))
            if side==0:h=low(u)*z
            else:h=top(u)+z
            row.append((p.x,p.y,h))
        rings.append(row)
    loft(rings,lambda j,i:profile[min(len(profile)-1,max(0,j))][2])
joint('Root',None,(0,0,0))
joint('Heel','Root',(0,0,.04))
ringloaf([(.46,0,'Toast'),(.69,.01,'Bottom'),(.82,.092,'Bottom'),(.926,.339,'Buttered'),(.971,.652,'Biscuit'),(.98,.86,'Soft'),(.967,.954,'Soft'),(.942,1,'Pale'),(.82,1.012,'Toast'),(.46,1.016,'Toast')],0)
ringloaf([(.58,.79,'Root'),(.891,.802,'Gum'),(.944,.921,'Root'),(.946,1.034,'Root'),(.91,1.126,'Tart'),(.79,1.134,'Pit'),(.51,1.14,'Pit')],0)
oval((.053,0,.305),(.985,.47,.171),'Pit',22,9)
oval((-.647,0,.272),(.496,.526,.121),'Tart',18,8)
def fang(u,sgn,h,w,spin,block=False):
    p=rim(u)*(.918 if sgn==1 else .927)
    p.z=(low(u) if sgn==1 else top(u))-.022*sgn
    e=(rim(u+.012)-rim(u-.012)).normalized()
    out=V((e.y,-e.x,0))
    rows=[]
    prof=[(-.03,.78),(.24,1),(.57,.95),(.88,.81),(1,.59)] if block else [(-.055,.69),(.18,1),(.425,.95),(.76,.52),(.98,.20),(1,.11)]
    for t,f in prof:
        center=p+sgn*h*t*Z+out*(.039*sin(t*2.43)+.007)+e*(spin*t)
        rows.append([center+e*(w*f*sgnpow(cos(a),.50 if block else .75))+out*(f*w*.676*sgnpow(sin(a),.62)) for a in [T*(j+.5)/8 for j in range(8)]])
    loft(rows,lambda j,i:'Pale' if j<1 else 'Sugar' if j==1 else 'Ivory')

for u,h,w,spin in [(-1.194,.139,.072,-.014),(-.335,.155,.08,.025),(.49,.124,.062,.01),(1.292,.125,.069,.023)]:
    fang(u,1,h,w,spin)
jawpivot=V((-.944,0,.268))
joint('Bread','Heel',jawpivot)
# Bridge and heel of the top-split bun. The central trough is lower than the two
# pillow-shaped sides, with a strip of pale crumb along each cut edge.
ringloaf([(.37,.039,'Pit'),(.804,.01,'Tart'),(.883,-.019,'Gum'),(.944,-.014,'Root'),(.969,.008,'Soft'),(.977,.055,'Biscuit'),(.938,.122,'Buttered'),(.831,.168,'Crumb'),(.57,.184,'Crumb'),(.27,.18,'Split')],1)
for u,h,w,spin,stub in [(-1.567,.123,.085,-.019,True),(-1.477,.131,.077,.001,True),(-.785,.147,.067,.019,False),(-.014,.156,.087,.012,False),(.929,.143,.07,.019,False),(1.506,.11,.071,-.018,True)]:
    fang(u,-1,h,w,spin,stub)
# A long oval profile with broad rounded end caps. The crust gets darker near
# the crown and is pale and floury down in the slot.
def loafside(s):
    # Distance from centre line, height, material facing next point.
    arc=[(.09,.43,'Split'),(.164,.58,'Crumb'),(.245,.724,'Crumb'),(.299,.874,'Crumb'),
        (.337,.962,'Split'),(.394,1.011,'Soft'),(.447,1.031,'Glaze'),(.527,1.016,'Glaze'),
        (.61,.953,'Baked'),(.681,.841,'Baked'),(.724,.722,'Buttered'),(.738,.593,'Buttered'),
        (.722,.493,'Biscuit'),(.689,.402,'Biscuit'),(.628,.347,'Soft'),(.528,.314,'Soft'),
        (.405,.32,'Split'),(.262,.369,'Split')]
    rows=[]
    for x0,f in slices(1.299,.333,22):
        x=x0-.018
        roll=.009*sin(6*x+s)+.01*sin(3*x+.8*s)
        mid=.389+.008*sin(4*x+1.917*s)
        row=[]
        for i,(y,z,c) in enumerate(arc):
            a=max(0,min(1,(z-.45)/.52))
            lift=roll+.016*cos(4*x+s)-.035*x*x+.009*cos(8*x+.54*s)
            zz=z+a*lift-(1-a)*.148*max(0,min(1,.51-x*1.2))
            taper=max(0,(abs(x0)-.91)/.389)
            dy=(y-.389)*(1+.029*sin(3*x+1.4*s))+.007*sin(x*6+i*.8+s)
            row.append((x+.012*s+.011*a*sin(4*x0+s),s*(mid+f*dy),(.567-.042*taper)*(1-f)+zz*f))
        rows.append(row)
    loft(rows,lambda j,i:arc[i][2] if 0<=j<len(rows)-1 else 'Buttered')
for side in [-1,1]:loafside(side)
# Rounded base of the trough, visible after the sauce has left.
loft([[(x,.285*f*cos(T*j/18),.559+.113*f*sin(T*j/18)-.036*max(0,-x)) for j in range(18)] for x,f in slices(1.239,.175,19)],
    lambda j,i:'Crumb' if i<9 else 'Soft')
crust=BVHTree.FromPolygons(*meshparts['Bread'][:2])
# Seeds on the toasted shoulders and a small spore spot on the outer crust.
def patch(p,r):
    for ofs,f,c in [(-.012,1,'Bloom'),(.002,.765,'Spore'),(.009,.46,'Heart')]:
        raised(p-Y*ofs,r*f*X,r*f*.82*Z,-Y,[(-.046,.61),(.0,1),(.009,.94),(.016,.65)],c,10)
    for j in range(4):
        center=p-Y*.023+r*.39*(cos(2.41*j)*X+sin(2.41*j)*Z)
        oval(center,(.014,.015,.013),'Bloom' if j!=1 else 'Rot',6,4)
patch(V((-.76,-.733,.597)),.089)
patch(V((-.912,-.727,.652)),.031)
for s in (-1,1):
    for x,b in [(-.954,.16),(-.732,.72),(-.662,.51),(-.513,.19),(-.484,.38),(-.125,.73),(-.043,.64),(.03,.53),(.107,.36),(.239,.45),(.394,.65),(.691,.22),(.786,.49),(.844,.68),(.917,.396)]:
        x=x*(1 if s==-1 else -.97)
        t=b*1.55
        y=.445+.297*sin(t)
        z=.631+.393*cos(t)-.035*x*x+.014*cos(4*x+s)
        n=V((0,s*sin(t),cos(t)))
        hit=crust.ray_cast(V((x,y*s,z))+n*.15,-n,.35)[0]
        if hit is None:continue
        p=hit-n*.004
        e=.039*X+rng.uniform(-.036,.031)*V((0,s*cos(t),-sin(t)))
        tube([p-e-n*.016,p-e*.44+n*.005,p+e*.44+n*.006,p+e-n*.012],[.009,.018,.016,.006],'Sesame',7)
# A little spill down the outside stays on the crust, clear of the empty trough.
for s,x,end,w in [(-1,-.366,.457,1),(-1,-.193,.802,.44),(-1,.762,.669,.65),(1,.151,.611,.88),(1,.289,.856,.5)]:
    edge=.043*abs(x)
    path=[(x+.046,s*.397,1.009-edge),(x+.032,s*.472,1.036-edge),(x-.001,s*.55,1.013-edge),
        (x-.019,s*.645,.923-edge),(x,s*.698,.831-edge)]
    if end<.8:
        path += [(x+.015,s*.735,.747),(x+.01,s*.75,end+.022)]
    rs=[r*w for r in [.078,.101,.092,.083,.063,.044,.058][:len(path)]]
    tube(path,rs,lambda j,i:'Roast' if i in [4,5,6] else 'Stew',11)
    oval(path[-1],(rs[-1],rs[-1],1.12*rs[-1]),'Stew',11,6)
# Seven independent heights across one continuous surface. Each pivot sits below
# the buttered cut so garnish and sauce can sink out of sight together.
base_z=.546
cols=[-1.14,-.76,-.38,0,.38,.76,1.14]
pools=['Chili.'+str(i+1) for i in range(len(cols))]
for k,x in zip(pools,cols):
    joint(k,'Bread',(x,0,base_z))
part(pools[0])
def bell(x,width):return math.exp(-(x/width)**2)
def cover(x):
    return sqrt(max(.02,1-(max(0,abs(x)-.939)/.286)**2))
def span(x):return .417+.025*sin(8*x+.52)+.019*cos(13*x+.1)
def saucepoint(x,t):
    f=cover(x);y=t*span(x)
    h=.273+.054*cos(x*7.4-1)+.041*sin(x*14-2*t)+.035*cos(8*t+8*x)
    h+=.134*bell(x+.41,.43)*bell(t-.1,.8)+.113*bell(x-.611,.31)*bell(t+.4,.8)
    h+=.078*bell(x+.875,.24)*bell(t+.54,.67)
    z=.974+f*(h-.175*t*t)-.17*(1-f)
    return V((x,f*y+.017*sin(6.3*x)*f,z))
rings=[]
for x,f in slices(1.225,.286,40):
    row=[saucepoint(x,i/7) for i in range(-7,8)]
    for w,h in [(1.016,.979),(.915,.861),(.698,.762),(.436,.645),(0,.608),(-.435,.645),(-.69,.762),(-.91,.861),(-1.014,.979)]:
        row.append((x,w*f*span(x)+.017*sin(6.3*x)*f,.783+(h-.783)*f))
    rings.append(row)
loft(rings,lambda j,i:'Rouge' if i in (0,13,14,23) else ('Roast' if i>=15 else 'Stew'))
# Distinct chunks, beans and onion diced into the sauce, plus a few scalloped
# folds on the edge. Toppings share the surface rig, including the jalapenos.
# Use a shared material coordinate for each topping so the height gradient
# of the sauce cannot shear diced onion and jalapeno slices into strands.
toppings=[]
def at(x):
    toppings.append((len(meshparts[pools[0]][0]),x))
for i,(x,t,r) in enumerate([(-1.05,-.35,.142),(-.906,.206,.15),(-.71,-.69,.129),(-.54,-.83,.16),
    (-.302,.503,.178),(-.156,-.58,.14),(.068,.062,.158),(.271,-.82,.163),(.404,.673,.125),(.573,-.281,.165),
    (.72,.502,.145),(.909,-.503,.168),(1.098,.035,.13)]):
    at(x)
    p=saucepoint(x,t)-Z*r*.324
    oval(p,(r*1.105,r,r*.829),['Rouge','Stew','Stew','Oil','Stew'][i%5],10,6)
for i,(x,t,a) in enumerate([(-1.094,-.39,-.39),(-.95,.58,.534),(-.779,-.81,.6),(-.66,.26,-.43),
    (-.45,-.65,-.33),(-.257,.01,-.51),(-.209,.8,.65),(-.037,-.765,.41),(.059,.274,-.22),
    (.285,-.39,-.84),(.371,.65,.027),(.543,-.853,.738),(.61,.18,.427),(.797,-.115,-.59),(.946,-.67,-.33),(1.085,.35,.68)]):
    r=.096+.021*cos(i*4.155)
    at(x)
    p=saucepoint(x,t)+Z*.018
    bean(p,r,['Kidney','Roast','Bean','Kidney','Jam'][i%5],a)
    if i%3==1:oval(p+V((-.019,-.011,.047)),(.026,.015,.012),'Tomato',6,4)
for i,(x,t) in enumerate([(-1.12,.147),(-.945,-.785),(-.805,.254),(-.564,-.012),(-.47,.51),
    (-.37,-.772),(-.26,-.581),(-.06,.455),(.08,-.673),(.189,.149),(.226,.533),(.372,-.887),
    (.535,.073),(.68,.612),(.793,-.788),(.911,.539),(1.107,-.462)]):
    p=saucepoint(x,t)+.02*Z
    at(x)
    dice(p,.041+.016*(i%3==1),'Onion' if i%4!=2 else 'Paprika',x*12.7)
    if i in (2,5,10,15):
        at(x+.081)
        dice(saucepoint(x+.081,t+.149)+.022*Z,.032,'Cream',x*4)
for x,t,a,b in [(-.733,-.268,.458,-.31),(-.16,.51,-.31,.182),(.407,-.35,.394,.114),(.884,.299,-.292,-.35)]:
    at(x)
    pepper(saucepoint(x,t)+.044*Z,.133,a,b)
for x,t,r in [(-.843,-.65,.059),(-.624,.56,.084),(-.373,.182,.07),(.004,-.4,.061),(.153,.72,.059),(.691,-.645,.073),(1.014,-.194,.064)]:
    at(x)
    p=saucepoint(x,t)
    oval(p,(r,r,r*.81),'Oil',9,5)
    oval(p+V((-.25*r,-.36*r,.68*r)),(.308*r,.23*r,.133*r),'Glint',6,4)
at(0)
topping_x={j:x for (start,x),(stop,_) in zip(toppings,toppings[1:]) for j in range(start,stop)}
# The nose of the wave is the actual payload. Nest it inside the sauce in bind.
seat=V((.737,.001,1.129))
joint('Dollop','Root',seat)
oval(seat,(.205,.192,.177),'Stew',14,8)
for i in range(20):
    u=i*2.399;h=-.833+1.677*i/19
    d=V((cos(u)*sqrt(1-h*h),sin(u)*sqrt(1-h*h),h))
    p=seat+.149*d
    r=.072+.016*sin(i*3.3)
    # Keep the same contact plane when the bare sauce hits the ground.
    depth=.07266213 if i==0 else r
    oval(p,(1.1*r,r,depth),['Stew','Rouge','Tomato','Stew','Stew'][i%5],9,5)

# The projectile spreads to nearly three times its width on impact. Embed
# small, irregular pieces of braised beef in its upper surface, with the
# seared edges carried by the geometry as well as the vertex palette.
pieces=random.Random(292)
surface=BVHTree.FromPolygons(*meshparts['Dollop'][:2])
def morsel(p,r,spice):
    turn=pieces.uniform(0,T)
    width=pieces.uniform(.52,.91)
    rot=M.Rotation(turn,3,'Z')
    sides=5 if spice else pieces.randint(6,8)
    shape=[]
    for j in range(sides):
        a=T*(j+pieces.uniform(-.19,.19))/sides
        edge=rot@V((sgnpow(cos(a),.68),width*sgnpow(sin(a),.68),0))
        shape.append(edge*pieces.uniform(.74,1.18))
    if spice:
        col=pieces.choice(['ChileFlake','CookedOnion','CookedOnion'])
        loft([[p+r*(s*v+h*Z) for v in shape] for s,h in [(.82,-1.2),(1,.4),(.74,.8)]],col)
    else:
        tip=pieces.choice(['Beef','Braised','Braised'])
        def meat_color(j,i):
            if j<=0:return 'Bark'
            if j==1:return pieces.choice(['Braised','Seared','Seared'])
            if j==2:return pieces.choice(['Braised','Beef',tip])
            return tip
        profile=[(.77,-1.22),(1.,-.1),(.9,.51),(.63,.79)]
        tilt=pieces.uniform(-.28,.28)
        loft([[p+r*(s*v+Z*(h+tilt*v.x)) for v in shape] for s,h in profile],meat_color)

occupied=[]
for count,lo,hi,garnish in [(21,.012,.021,False),(19,.006,.011,False),(19,.005,.011,True)]:
    for _ in range(count):
        r=pieces.uniform(lo,hi)
        for _ in range(64):
            xy=V((pieces.uniform(-.19,.19),pieces.uniform(-.175,.175),0))
            if xy.length>.192-r or any((xy-old).length<1.07*(r+s) for old,s in occupied):continue
            hit,normal,_,_=surface.ray_cast(seat+xy+.35*Z,-Z)
            if hit is None or normal.z<.42:continue
            occupied.append((xy,r))
            morsel(hit,r,garnish)
            break

# Texas midway paper sandwich pick. Folds in the paper catch light from both sides.
stake=V((-.833,-.526,.934))
joint('Pick','Bread',stake)
lean=V((-.167,-.164,.758))
tube([stake-.117*lean,stake+.972*lean,stake+1.026*lean,stake+1.092*lean],[.018,.017,.014,.003],'Stick',8)
def paper(t,h):
    return stake+lean*(.959-.335*h)+V((-.467*t,.048*sin(t*6.5)-.054*t,.029*sin(t*7.09)-.032*t))
loft([[paper(t,h)+Y*s*.009 for s,h in [(-1,0),(-1,.5),(-1,1),(1,1),(1,.5),(1,0)]]
    for t in [0,.16,.29,.36,.50,.64,.87,1]],lambda j,i:'Navy' if j<3 else 'Red' if i in [1,2,3] else 'Milk')
for d in (-1,1):
    stars=[]
    for s in [-.004,.013]:
        star=[]
        for j in range(10):
            a=T*j/10
            r=.061 if j%2==0 else .028
            star.append(paper(.18+r*sin(a)/.467,.51-r*cos(a)/.286)+Y*s*d)
        stars.append(star)
    loft(stars,'Ivory')
phase=args[1] if len(args)>1 else 'all'

def islands(label):
    allparts=[]
    for name,(vs,fs,_) in meshparts.items():
        parent=list(range(len(vs)))
        def find(i):
            while parent[i]!=i:
                parent[i]=parent[parent[i]]
                i=parent[i]
            return i
        for f in fs:
            u=find(f[0])
            for v in f:parent[find(v)]=u
        bodies={}
        for f in fs:bodies.setdefault(find(f[0]),[]).append(f)
        for k,faces in enumerate(bodies.values()):
            a=min(min(f) for f in faces);b=max(max(f) for f in faces)
            pts=vs[a:b+1]
            tree=BVHTree.FromPolygons(pts,[[v-a for v in face] for face in faces])
            allparts.append((tree,name,k,tuple(round(x,2) for x in pts[0])))
    edges=[set() for item in allparts]
    for i,t in enumerate(allparts):
        for j in range(i):
            if t[0].overlap(allparts[j][0]):
                edges[i].add(j); edges[j].add(i)
    unused=set(range(len(edges))); components=[]
    while unused:
        comp=set();stack=[unused.pop()]
        while stack:
            a=stack.pop();comp.add(a)
            stack.extend(edges[a]&unused)
            unused.difference_update(edges[a])
        components.append(comp)
    for c in sorted(components,key=len,reverse=True)[1:]:
        print(label,'island',len(c),allparts[min(c)][1:])

if phase=='inspect':islands('Inspection')
vertices=[];faces=[];mats=[];weights={}
for name,(vs,fs,cs) in meshparts.items():
    start=len(vertices)
    vertices.extend(map(coord,vs));mats.extend(cs)
    faces.extend([[i+start for i in f] for f in fs])
    weights[name]=list(range(start,len(vertices)))
mesh=bpy.data.meshes.new('Chili Dog')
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
obj=bpy.data.objects.new(mesh.name,mesh);sc.collection.objects.link(obj)
print('Geometry',len(mesh.vertices),len(mesh.loop_triangles),'triangles',len(used),'colors',flush=True)
def camera_rot(yaw,pitch):
    return M.Rotation(rad(-90+pitch),4,'X')@M.Rotation(rad(90-yaw),4,'Z')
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
        if title=='Hiccup' and release+5<f<159:
            bm=bmesh.new();bm.from_mesh(data);bm.verts.ensure_lookup_table()
            bmesh.ops.delete(bm,geom=[bm.verts[k] for k in weights['Dollop']],context='VERTS')
            bm.to_mesh(data);bm.free()
        pts=[rot@v.co for v in data.vertices]
        lo=V(tuple(min(p[a] for p in pts) for a in range(3)));hi=V(tuple(max(p[a] for p in pts) for a in range(3)))
        scale=min(w/(hi.x-lo.x),h/(hi.y-lo.y))/200
        origin=V(((x-W*.5)/200,(H*.5-y)/200,0))-(hi+lo)*(.5*scale)
        c=bpy.data.objects.new('Review',data);sc.collection.objects.link(c)
        c.matrix_world=M.Translation(origin)@rot@M.Scale(scale,4)
        if title=='Stress' and x>1200:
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
    sheet('Rest',1680,952,[(1,33,16,391,463,748,910),(1,0,0,988,166,421,298),(1,90,0,1438,166,403,298),
        (1,-90,0,1000,471,403,281),(1,180,0,1438,472,410,298),(1,0,90,984,794,410,292),(1,44,35,1438,794,422,299)])
    sys.exit(0)

# Bread and flag are rigid. The continuous chili has a row of weighted
# controls under its surface. The last surge separates as the airborne dollop.
import numpy as np
arm=bpy.data.armatures.new('Hiccup')
rig=bpy.data.objects.new('Hiccup',arm);sc.collection.objects.link(rig)
rig['root_motion']='In place / -Y forward / +Z up'
rig['performance']='Double hop > false start > wind up > release > empty > refill'
rig['fps']=30
rig.select_set(True);bpy.context.view_layer.objects.active=rig
bpy.ops.object.mode_set(mode='EDIT')
for name,(parent,p) in joints.items():
    bone=arm.edit_bones.new(name);bone.head=p;bone.tail=p+Y*(.223 if name in ('Heel','Bread') else .122)
    if parent:bone.parent=arm.edit_bones[parent]
    bone.use_deform=name!='Root'
bpy.ops.object.mode_set(mode='OBJECT')
arm.display_type='STICK'
obj.parent=rig
deform=obj.modifiers.new('Food rig','ARMATURE');deform.object=rig
groups={k:obj.vertex_groups.new(name=k) for k in joints if k!='Root'}
for k,ids in weights.items():
    if k==pools[0]:
        for idx in ids:
            x=topping_x.get(idx-ids[0],-vertices[idx].y/S)
            q=max(0,min(len(cols)-1,(x-cols[0])/.38))
            i=min(int(q),len(cols)-2)
            v=q-i
            mix=.68*v+.32*v*v*(3-2*v)
            if mix<1:groups[pools[i]].add([idx],1-mix,'REPLACE')
            if mix>0:groups[pools[i+1]].add([idx],mix,'REPLACE')
    elif ids:groups[k].add(ids,1,'REPLACE')
assert all(abs(sum(g.weight for g in v.groups)-1)<1e-5 for v in mesh.vertices)
bones=rig.pose.bones
for b in bones:b.rotation_mode='QUATERNION'
def pose(k,xyz=(0,0,0),rot=(0,0,0),scale=(1,1,1)):
    b=bones[k];p,r,y=rot
    b.location=coord(xyz);b.rotation_quaternion=Euler((-rad(p),rad(r),rad(y))).to_quaternion();b.scale=scale
def trans(k):return bones[k].matrix@arm.bones[k].matrix_local.inverted()
heel=np.array([vertices[i] for i in weights['Heel']],dtype='float32')
def adjust(rise=0):
    bpy.context.view_layer.update()
    m=trans('Heel')
    z=(heel@np.array(m[2][:3])).min()+m.translation.z
    bones['Heel'].location.z+=rise*S-z
    bpy.context.view_layer.update()
def pool(level):
    # Shrink the width only below the rim. Keep the individual peaks during
    # a refill and collapse them inside the bun while completely empty.
    for k,x,a in zip(pools,cols,level):
        assert .02<=a<=1.5
        f=max(0,min(1,(a-.13)/.87))
        short=1-.115*(1-f)
        pose(k,(x*(short-1),0,0),scale=(.45+.55*f,short,a))
def ball(size,x,z):
    m=trans('Bread')
    pos=m@coord((x,seat.y,z))
    b=bones['Dollop'];b.location=pos-coord(seat)
    b.rotation_quaternion=m.to_quaternion();b.scale=(size,size,size)
    bpy.context.view_layer.update()
    return pos
if phase=='stress':
    islands('Bind pose')
    studio()
    def test(p,r,gap,lev,shot,tilt=0):
        def run():
            pose('Heel',rot=(p,r,0))
            pose('Bread',rot=(gap,0,0))
            pool(lev)
            pose('Pick',rot=(tilt,0,0))
            adjust()
            ball(*shot)
        return run
    full=[1]*7;gone=[.04]*7
    rest=(1,seat.x,seat.z);none=(.006,.61,.548)
    sheet('Stress',1730,958,[(test(40,1,8,[.08,.08,.18,.34,.6,.82,1.01],(2.14,1.11,1.135)),22,16,292,242,532,442),
        (test(-2,-14,6,gone,none,-29),32,32,876,235,549,452),
        (test(0,0,0,full,rest),29,19,1444,234,554,443),
        (test(0,-8,3,[1.11,1.08,.91,.63,.27,.08,.04],none),33,38,297,715,566,451),
        (test(5,0,2,[1.25,1.16,1.24,1.04,.99,.92,1.02],rest),-134,28,883,712,546,433),
        (test(41,0,8,[.04,.04,.04,.04,.04,.34,.91],(2.26,1.46,1.18)),0,0,1444,716,556,449)])
    sys.exit(0)

# Motion study: the local Texas Stage3_Flap builder offsets the top filling
# during the two hops. R.E.P.O. describes physical interactions on its store
# page (https://store.steampowered.com/app/3241660/REPO/). Tumble Grab is
# described at https://www.pcgamer.com/games/horror/you-can-now-twerk-enemies-to-death-in-repo-thanks-to-the-big-new-monster-update-and-its-free-to-play-this-weekend-to-celebrate/
# and https://www.fallguys.com/news/fall-forever-update?lang=en-US discusses
# the difference between normal landings and collisions. Written references,
# not frame measurements. Original choice: heel contact -> failed wind-up ->
# squeeze a wave into the payload -> bare bun -> two pulses of sauce.
def ease(u):return u*u*(3-2*u)
def sample(t,rows):
    if t<=rows[0][0]:return rows[0][1:]
    # Monotone cubic Hermite: preserve momentum through passing poses and
    # zero just the component that actually changes direction.
    def d(j,k):
        if j==0 or j==len(rows)-1:return 0.
        l,m,r=rows[j-1:j+2]
        p=(m[k]-l[k])/(m[0]-l[0])
        q=(r[k]-m[k])/(r[0]-m[0])
        return (2*p*q/(p+q)) if p*q>0 else 0.
    for j,(a,b) in enumerate(zip(rows,rows[1:])):
        if t<=b[0]:
            dt=b[0]-a[0];u=(t-a[0])/dt;f=ease(u)
            return tuple(a[k]*(1-f)+b[k]*f+dt*u*(1-u)*((1-u)*d(j,k)-u*d(j+1,k)) for k in range(1,len(a)))
    return rows[-1][1:]
# Frame, lean, roll, yaw, height, lid opening, forward, sideways
body=[
(1,0,0,0,1,0,0,0),(5,-3,-6,-3,.842,.5,0,-.03),
(8,4,3,0,1.094,4,0,0),(11,0,10,6,1.012,5,0,.051),
(14,-5,5,5,.86,2,0,.067),(16,-1,2,3,.93,0,0,.066),
(19,7,-3,-3,1.09,2,0,.046),(23,1,-9,-6,1.025,7,0,-.045),
(26,-4,-5,-4,.838,1,0,-.068),(30,1,0,0,1.038,2,0,0),(33,0,0,0,1,0,0,0),
(39,-6,5,-2,.81,.2,.034,0),(43,17,3,0,1.052,6,-.03,0),
(47,20,2,3,1.033,7,-.057,0),(49,18,1,2,.99,7,-.043,0),
(52,-3,-5,1,.74,0,.066,0),(56,1,-1,0,.966,1,0,0),
(61,-3,3,-3,.8,0,.04,0),(68,23,2,-2,.973,4,-.042,0),
(74,34,1,-1,.994,6,-.132,0),(78,38,-1,0,.98,6,-.163,0),
(80,38.8,-.5,0,.942,6,-.161,0),(83,41,0,0,1.038,8,-.149,0),
(85,38,-3,0,.923,5,-.24,-.012),(89,16,-8,-3,.956,2,-.361,-.041),
(92,2,-9,-5,.978,1,-.414,-.064),(94,-1,-3,-5,.807,0,-.447,-.073),
(96,0,-1,-3,.722,.8,-.455,-.076),(100,3.5,3.8,-.5,1.025,6,-.414,-.041),
(104,.2,2,1,.968,4,-.337,.002),(108,0,-2,2,.914,2,-.317,.012),
(114,.6,-2,2,.995,1,-.313,.012),(122,0,0,1,.968,1,-.313,0),
(135,-1,0,1,.976,.5,-.313,0),(142,0,-3,1,1,1.3,-.313,0),
(153,0,-4,0,.948,1,-.313,0),(158,2,-8,1,1.026,3,-.151,0),
(163,0,-5,-1,.821,.5,-.015,0),(168,1,-9,-3,.987,4,0,0),
(176,0,-10,-3,.936,1,0,0),(182,-2,-8,-2,.887,.6,0,0),
(189,2,-6,-1,1.03,4,0,0),(195,.1,-5,0,.98,2,0,0),
(200,-1,-4,0,.921,1,0,0),(207,2,-1,1,1.035,4,0,0),
(213,0,1,1,.959,.7,0,0),(220,0,-.5,0,1.012,1,0,0),
(229,0,0,0,1,0,0,0),(241,0,0,0,1,0,0,0)]
whip=[(1,0),(7,-13),(12,5),(16,17),(21,-17),(27,12),(33,0),
    (40,-6),(44,16),(49,-8),(54,-19),(58,6),(62,-6),(68,24),(78,-5),(83,4),
    (86,-8),(92,-41),(96,-46),(102,-16),(108,-26),(114,6),(122,0),(147,1),(156,-6),(164,14),(169,-7),(177,1),(184,-5),(191,9),(197,-3),(204,-6),(211,9),(215,-4),(223,1),(229,0)]

hops=[(7,14,.161),(18,26,.205),(86,94,.135),(98,106,.082),(154,163,.112)]
# Full, gathering, traveling, settling and replenished.
release=83;land=135;range_m=9.2;gravity=9.81
flight=(land-release)/30
flight_size=2.26
contact=coord(seat).z-min(vertices[i].z for i in weights['Dollop'])
rig['range_m']=range_m;rig['flight_s']=flight
rig['initial_release_frame']=release;rig['impact_frame']=land
rig['refill_full_frame']=213
def levels(t):
    arr=[]
    for i,x in enumerate(cols):
        # A level of 1 is the resting profile. Undulations travel down the roll
        # with the first hiccup, fall short, and then gather on the second try.
        pulse=69+i*1.93
        arrives=[178,180,184,188,193,198,202][i]
        rows=[(1,1),(6,.956-.052*x),(9,1.023+.071*x),(14,1.059-.075*x),
            (17,.971+.061*x),(21,.974-.079*x),(25,1.067+.061*x),
            (29,.964-.034*x),(33,1),(39,1.021-.09*x),
            (44,.981-.103*x),(49,.888+.202*x),(52,.847+.149*x),
            (55,1.124+.013*x),(59,.994-.056*x),(62,1.01),
            (pulse-2.7,1.033-.083*x),(pulse,1.211-.022*x),
            (pulse+2.72,.646),(pulse+5.28,.04),
            (arrives,.04),(arrives+5,.648),(arrives+10,1.149),
            (arrives+15,.939),(arrives+20,1.031),(arrives+26,1),(241,1)]
        a=sample(t,rows)[0]
        arr.append(a)
    return arr
def posture(t):
    p,r,y,h,gap,x,side=sample(t,body)
    rise=sum(4*h0*(t-a)*(b-t)/(b-a)**2 for a,b,h0 in hops if a<t<b)
    tilt=sample(t,whip)[0]
    if 71<t<81:
        pressure=sin(pi*(t-71)/10)**2
        p+=.25*pressure*sin(1.73*t);r+=.4*pressure*cos(1.5*t)
    q=h**-.377
    pose('Heel',(x,side,0),(p,r,y),(q,q,h))
    pose('Bread',rot=(gap,0,0))
    pose('Pick',rot=(tilt,-.105*abs(tilt),0))
    pool(levels(t))
    adjust(rise)
def perform(t):
    global start,initial,v0
    posture(t)
    b=bones['Dollop']
    if t<=80:
        sw,x,z=sample(t,[(1,1,seat.x,seat.z),(34,1,seat.x,seat.z),(44,1.217,.841,1.041),
            (50,1.426,.961,1.131),(54,1.066,.801,1.067),(61,1,seat.x,seat.z),
            (71,1.1,.739,1.019),(75,1.441,.809,1.111),(78,1.87,.96,1.153),(80,2.053,1.096,1.177)])
        pos=ball(sw,x,z)
        if t==80:
            # Solve the last three launch frames and the incoming parabola
            # together. The filling already has launch velocity as it detaches.
            lead=2.07/30
            vz=(flight_size*contact-pos.z+.5*gravity*flight**2)/(flight+lead)
            v0=V((0,-range_m/flight,vz))
            start=pos+lead*v0
    elif t<=release:
        left=(1.677,1.,0.)[t-81]
        pos=start-v0*(left/30)
        b.location=pos-coord(seat)
        initial=trans('Bread').to_quaternion()
        b.rotation_quaternion=initial
        s=(2.135,2.217,flight_size)[t-81]
        b.scale=(s,s,s)
    elif t<=158:
        u=min(1,(t-release)/(land-release))
        pos=start-Y*(range_m*u)
        pos.z=(1-u)*start.z+u*contact*flight_size+.5*gravity*flight**2*u*(1-u)
        b.rotation_quaternion=initial.slerp(Q((1,0,0,0)),u)@Q(X,2*pi*u)
        b.scale=(flight_size,)*3
        if t>=land:
            sw,sz=sample(t,[(135,flight_size,flight_size),(136,3.781,1.01),(138,5.68,.365),(141,5.03,.562),
                (146,5.414,.414),(153,5.414,.414),(158,.006,.006)])
            b.scale=(sw*.96,sw,sz)
            pos.z=sz*contact
        b.location=pos-coord(seat)
    else:
        sw,x,z=sample(t,[(159,.006,.58,.559),(200,.006,.58,.559),(206,.336,.664,.878),
            (211,.913,seat.x,1.11),(216,1.031,seat.x,1.131),(223,1,seat.x,seat.z),(241,1,seat.x,seat.z)])
        ball(sw,x,z)
    bpy.context.view_layer.update()

# Reduce constant channels and collinear segments after direct pose sampling.
def thin(seq,eps=.00005):
    if len(seq)<3:return seq
    a,b=seq[0],seq[-1]
    err,at=max((max(abs(v-(x+(y-x)*(row[0]-a[0])/(b[0]-a[0]))) for v,x,y in zip(row[1],a[1],b[1])),i) for i,row in enumerate(seq) if i and i<len(seq)-1)
    if err<eps:return [a,b]
    return thin(seq[:at+1],eps)[:-1]+thin(seq[at:],eps)
rig.animation_data_create()
moves={'01 Waddle':(1,33,True),'02 Chili lob':(33,241,False),'03 Full take':(1,241,True)}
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
            wrap='Dollop' in curve.data_path and curve.data_path.endswith('.location') and abs(pt.co.x-(159-a))<.001
            pt.interpolation='CONSTANT' if wrap else 'LINEAR'
    for t,label in [(1,'Hop'),(33,'Set'),(47,'Hic!'),(75,'Aim'),(83,'Lob'),(95,'Belly flop'),(101,'Empty'),(135,'Splat'),(178,'First glug'),(198,'Second glug'),(213,'Full')]:
        if a<=t<=end:act.pose_markers.new(label).frame=t-a+1
    return act
for title,params in moves.items():action(title,*params)
sc.frame_start=1;sc.frame_end=241
sc.frame_set(1)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        space=area.spaces.active;space.overlay.show_overlays=False
        style(space.shading)
        space.region_3d.view_distance=3.47;space.region_3d.view_location=(0,0,.638)
        space.region_3d.view_rotation=camera_rot(33,24).inverted().to_quaternion()
        space.region_3d.view_perspective='ORTHO'
style(sc.display.shading)
filename=str(base/'Stage3_Hiccup_v3.blend')
bpy.ops.wm.save_as_mainfile(filepath=filename,compress=True)
bpy.ops.wm.open_mainfile(filepath=filename)
sc=bpy.context.scene;rig=bpy.data.objects['Hiccup'];obj=bpy.data.objects['Chili Dog']
mesh=obj.data;arm=rig.data;bones=rig.pose.bones
assert len(sc.objects)==2 and obj.parent==rig and obj.modifiers[0].object==rig
assert rig.animation_data.action.name=='03 Full take' and sc.frame_current==1 and sc.render.fps==30
assert all(m and m.diffuse_color[3]==1 for m in mesh.materials)
assert all(o.matrix_world==M.Identity(4) for o in [obj,rig])
assert min(v.co.z for v in mesh.vertices)==0
assert all((b.parent.name if b.parent else None)==joints[b.name][0] for b in arm.bones)
assert all(a.spaces.active.shading.color_type=='MATERIAL' for a in bpy.context.screen.areas if a.type=='VIEW_3D')
def check():
    deps=bpy.context.evaluated_depsgraph_get()
    buf=np.empty(len(mesh.vertices)*3,dtype=np.float32)
    for name,(a,e,loop) in moves.items():
        act=bpy.data.actions[name]
        assert act.use_fake_user and act.frame_range[:]==(1,e-a+1) and act['fps']==30
        rig.animation_data.action=act
        mins=[];bound=0;trajectory=[]
        def forest(group):
            i=weights[group][0]
            fs=[[n-i for n in f.vertices] for f in mesh.polygons if i<=f.vertices[0]<=weights[group][-1]]
            return lambda points: BVHTree.FromPolygons(points[weights[group]],fs)
        fs1,fs2=forest('Pick'),forest(pools[0])
        for t in range(a,e+1):
            sc.frame_set(t-a+1)
            ver=obj.evaluated_get(deps).data.vertices
            ver.foreach_get('co',buf)
            pts=buf.reshape(-1,3)
            if t==a:bind=pts.copy()
            assert np.isfinite(pts).all() and all(min(b.scale)>.004 for b in bones)
            assert bones['Root'].matrix_basis==M.Identity(4)
            if name=='03 Full take':assert not fs1(pts).overlap(fs2(pts)),('pick collision',t)
            if name=='03 Full take' and 80<=t<=land:
                trajectory.append(tuple(trans('Dollop')@coord(seat)))
            ground=pts[weights['Heel'],2].min()
            assert abs(ground-sum(4*h0*(t-u)*(v-t)/(v-u)**2*S for u,v,h0 in hops if u<t<v))<.0003
            mins.append((round(float(pts[:,2].min()),5),t))
            if t in (1,94,132,177,194,235):
                lift=np.array(trans('Bread').inverted()[2])
                z=(pts[weights[pools[0]]]@lift[:3]+lift[3])/S
                if t in (94,132,177):assert z.max()<.607
                if t in (1,235):assert z.max()>1.35
                if t==194:assert z.max()>1.1
                if name=='03 Full take':print('Sauce peak in bun coordinates',t,round(float(z.max()),3))
            if t==e and loop:assert np.max(np.abs(pts-bind))<.0003
            bound=max(bound,pts[:,2].max())
        if trajectory:
            path=np.array(trajectory)
            velocities=np.diff(path,axis=0)*30
            print("Velocity near release",np.round(velocities[:5],2))
            assert np.linalg.norm(velocities[2]-velocities[3])<.45
            print('Range (m)',round(float(np.linalg.norm(path[-1,:2]-path[3,:2])),4),'apex',round(float(path[:,2].max()),3))
            assert abs(np.linalg.norm(path[-1,:2]-path[3,:2])-range_m)<.0001
            assert np.max(np.abs(np.diff(velocities[3:],axis=0)*30+[0,0,gravity]))<.1
        print('Checked',name,'frames',e-a+1,'floor',min(mins),'highest',round(float(bound),3),flush=True)
        assert min(mins)[0]>-.00055
    sc.frame_set(1)
check()
if not preview:sys.exit(0)
studio()
if phase in ('proof','all'):
    sheet('Poses',1740,984,[(f,26,14,218+(i%4)*435,162+(i//4)*327,408,310) for i,f in enumerate([1,46,71,77,81,83,86,139,177,191,202,213])])
if phase in ('movie','all','board'):
    sheet('Hiccup',2020,1272,[(22,34,24,565,713,1028,831),(84,16,9,1580,232,542,347),(176,30,34,1580,650,722,318),(194,30,34,1580,1085,722,306)])

if phase in ('movie','all','lights'):
    # Preview-only sweep. No camera, set or projected shadows saved in the rig.
    def setmesh(name,verts,faces,swatches):
        data=bpy.data.meshes.new(name);data.from_pydata(verts,[],faces)
        for color in swatches:
            m=bpy.data.materials.new('Ink');m.diffuse_color=(*color,1)
            data.materials.append(m)
        for j,f in enumerate(data.polygons):f.material_index=min(j,len(swatches)-1)
        ob=bpy.data.objects.new(name,data);sc.collection.objects.link(ob)
        return ob
    ink=np.array((.222,.337,.422))
    floor=setmesh('Cyclorama',[(-50,-50,-.005),(50,-50,-.005),(50,50,-.005),(-50,50,-.005)],[(0,1,2,3)],[ink])
    # Subtle field ticks stay put while the camera pulls out. One metre pitch.
    strips=[];facets=[]
    for i in range(-4,16):
        q=.167 if i%5==0 else .093
        for y in (-1.38,1.38):
            j=len(strips)
            strips.extend([(y+v,-i+u,-.004) for v,u in [(-q,-.012),(q,-.012),(q,.012),(-q,.012)]])
            facets.append((j,j+1,j+2,j+3))
    setmesh('Pitch marks',strips,facets,[ink*1.24])
    def shad(name,power):
        pts=[];faces=[];swatches=[]
        for i in range(14):
            t=i/13;r=1-.049*i
            faces.append(list(range(len(pts),len(pts)+44)))
            pts.extend([(r*cos(a),r*sin(a),.000194*i) for a in [j*T/44 for j in range(44)]])
            swatches.append((1-power*(1-(1-t)**1.67))*ink)
        return setmesh(name,pts,faces,swatches)
    shadow=shad('Loaf',.66);mark=shad('Chili',.46)
    sc.display.shading.show_cavity=True
    sc.display.shading.cavity_valley_factor=.78
    sc.display.render_aa='8'
    sc.render.film_transparent=False
    sc.render.resolution_x=1536;sc.render.resolution_y=864
    sc.frame_end=240
    sc.render.filepath=str(preview/'frames'/'take_')
    frames=preview/'frames';frames.mkdir(exist_ok=True)
    # Pull back on the impulse. Hold the whole landing in a fixed wide view.
    deps=bpy.context.evaluated_depsgraph_get()
    temp=np.empty(len(mesh.vertices)*3,dtype='f')
    boxes=[];rotations=[]
    for f in range(1,241):
        sc.frame_set(f)
        yaw,pitch=sample(f,[(1,33,23),(53,29,19),(76,22,14),(104,9,8),(124,10,13),(154,10,13),(178,32,36),(202,32,34),(231,33,23),(240,33,23)])
        rot=camera_rot(yaw,pitch)
        rotations.append(rot)
        obj.evaluated_get(deps).data.vertices.foreach_get('co',temp)
        pts=temp.reshape(-1,3)@np.asarray(rot.to_3x3()).T
        if f in [158,159]:pts=np.delete(pts,weights['Dollop'],axis=0)
        lo,hi=pts.min(axis=0),pts.max(axis=0)
        boxes.append([lo[0],lo[1]-.035,hi[0],hi[1]])
        m=trans('Heel')
        near=temp.reshape(-1,3)[weights['Heel']]
        pressure=np.exp(-10*(near[:,2]-near[:,2].min()))
        touch=np.average(near,axis=0,weights=pressure)
        shadow.location=(touch[0],touch[1],-.0036)
        size=sample(f,[(1,1),(39,1),(47,.95),(56,1),(62,1),(76,.78),(84,.78),(92,1),(97,1.22),(114,1.057),(125,1.12),(133,1)])[0]
        alt=temp.reshape(-1,3)[weights['Heel'],2].min()
        shadow.scale=(.635*(1-.73*alt),1.107*size*(1-.69*alt),1)
        d=trans('Dollop')@coord(seat)
        s=sample(f,[(1,0),(83,0),(90,.172),(109,.12),(125,.154),(135,.364),(138,1.14),(153,1.09),(158,0)])[0]
        mark.location=(d.x,d.y,-.0032) if s>.001 else (0,0,-2)
        mark.scale=(max(.001,s),max(.001,s*1.08),1)
        for o in [shadow,mark]:
            o.keyframe_insert('location',frame=f);o.keyframe_insert('scale',frame=f)
    framing=[
        (1,-.057,.617,3.803),(18,-.07,.687,3.92),(33,-.05,.631,3.817),
        (46,-.085,.855,4.38),(55,0,.722,4.14),
        (69,-.117,1.045,4.89),(77,-.187,1.172,5.21),
        (83,.017,1.422,6.214),(90,.791,2.072,9.324),
        (102,2.457,2.531,12.158),(112,3.649,2.495,13.583),
        (126,4.221,1.95,14.227),(136,4.305,1.499,14.227),
        (152,4.305,1.499,14.227),(158,3.808,1.445,13.04),
        (168,.647,.707,5.763),(176,-.167,.42,3.942),(191,-.159,.448,3.948),(206,-.116,.51,3.944),(215,-.09,.549,3.926),(231,-.057,.617,3.803),(240,-.057,.617,3.803)]
    for i,rot in enumerate(rotations):
        x,y,w=sample(i+1,framing)
        camob.matrix_world=rot.inverted()@M.Translation((x,y,12))
        camob.keyframe_insert('location',frame=i+1)
        camob.keyframe_insert('rotation_euler',frame=i+1)
        cam.ortho_scale=w;cam.keyframe_insert('ortho_scale',frame=i+1)
        x0,y0,x1,y1=boxes[i]
        fill=max(x-x0,x1-x,(y-y0)*16/9,(y1-y)*16/9)/w
        assert fill<.481,('Framing',i+1,round(fill,3),np.round(boxes[i],2))
    if phase=='lights':
        for f in [1,81,83,104,139,177,195,206]:
            sc.frame_set(f)
            sc.render.filepath=str(preview/('take_%04d.png'%f))
            bpy.ops.render.render(write_still=True)
    else:
        if len(args)>2:sc.frame_start=max(1,min(sc.frame_end,int(args[2])))
        bpy.ops.render.render(animation=True)
