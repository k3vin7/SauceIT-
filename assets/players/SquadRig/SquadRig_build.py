"""Blender 5.2 --background --factory-startup -P SquadRig_build.py
Rest meshes only. Godot owns the performance. Coordinates below are Godot Y-up.
"""
import bpy as b, bmesh, math, sys
from math import sin,cos,pi,tau,sqrt
from mathutils import Vector
from pathlib import Path
out=Path(__file__).parent
def xyz(p): return (p[0],-p[2],p[1])
def polar(x,p): return math.copysign(abs(x)**p,x)
def mat(name):
    if name not in mats:
        m=b.data.materials.new(name)
        h=colors.get(name,name)
        rgb=[((int(h[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4)]+[1]
        m.diffuse_color=rgb
        m.use_nodes=True
        bs=m.node_tree.nodes.get('Principled BSDF')
        bs.inputs['Base Color'].default_value=rgb
        bs.inputs['Roughness'].default_value=.21 if name in ['Gloss','Tongue','Dew','Gold'] else .62
        bs.inputs['Metallic'].default_value=.75 if name=='Gold' else 0
        mats[name]=m
    return mats[name]
def bone(name,pos,parent='Body'):
    joints[name]=(pos,parent)
    return name
def mesh(rings,c,j,cap=True):
    n=len(rings[0])
    pts=[xyz(p) for row in rings for p in row]
    faces=[(a+i,a+(i+1)%n,a+n+(i+1)%n,a+n+i) for a in range(0,len(pts)-n,n) for i in range(n)]
    if cap: faces.extend([tuple(reversed(range(n))),tuple(range(len(pts)-n,len(pts)))])
    data=b.data.meshes.new(c)
    data.from_pydata(pts,[],faces)
    o=b.data.objects.new(c,data)
    b.context.collection.objects.link(o)
    data.materials.append(mat(c))
    bm=bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(data)
    bm.free()
    for p in data.polygons: p.use_smooth=len(p.vertices)==4
    groups={}
    for i in range(len(rings)):
        w=j[i] if type(j)==list else j
        if type(w)==str: w={w:1}
        for k,v in w.items():
            if k not in groups: groups[k]=o.vertex_groups.new(name=k)
            groups[k].add(list(range(n*i,n*(i+1))),v,'REPLACE')
    parts[group].append(o)
    return o
def loft(c,j,rows,n=24,p=1):
    return mesh([[(x+a*polar(sin(t*tau/n),p),y,z+d*polar(cos(t*tau/n),p)) for t in range(n)] for x,y,z,a,d in rows],c,j)
def oval(c,j,x,y,z,a,h,d,p=1,n=16):
    return loft(c,j,[(x,y+h*polar(sin(t),p),z,a*cos(t)**p,d*cos(t)**p) for t in [-1.565+i*3.13/(n//2) for i in range(n//2+1)]],n,p)
def cord(c,j,path,n=10):
    rings=[]
    axis=Vector((0,0,1))
    for i,pt in enumerate(path):
        v=Vector(pt[:3])
        tang=(Vector(path[min(i+1,len(path)-1)][:3])-Vector(path[max(0,i-1)][:3])).normalized()
        if abs(axis.dot(tang))>.98: axis=Vector((0,1,0))
        u=axis.cross(tang).normalized()
        axis=tang.cross(u).normalized()
        rings.append([v+u*(pt[3]*cos(k*tau/n))+axis*((pt[4] if len(pt)>4 else pt[3])*sin(k*tau/n)) for k in range(n)])
    return mesh(rings,c,j)
def ellipse(c,j,x,y,z,a,d,r,p=1):
    cord(c,j,[(x+a*polar(sin(i*tau/36),p),y,z+d*polar(cos(i*tau/36),p),r) for i in range(37)],8)
def build_body():
    global W,D,E,Y,M,profile
    W,D,E,Y,M=[(.75,.57,.72,1.514,1.243),(.513,.46,1,2.06,1.81),(.75,.62,1,1.83,1.47),(.95,.79,1,2.016,1.515)][i]
    profile=[
    [(1,.81),(1.25,.96),(1.52,1),(1.83,.985),(2.02,.90),(2.15,.71),(2.23,.4),(2.26,.04)],
    [(1,1),(1.45,.91),(1.95,.85),(2.19,.81),(2.34,.71),(2.46,.54),(2.54,.29),(2.56,.04)],
    [(1,.99),(1.45,1),(1.78,.9),(2.03,.74),(2.25,.52),(2.38,.31),(2.42,.04)],
    [(1,.93),(1.45,1),(1.76,.99),(2.01,.92),(2.21,.8),(2.38,.61),(2.49,.37),(2.54,.04)]][i]
    # Cubic profile interpolation keeps cheek lighting continuous around sockets.
    original=profile
    profile=[]
    for k in range(len(original)-1):
        a,b1,c,d=[original[min(max(k+j,0),len(original)-1)] for j in (-1,0,1,2)]
        for l in range(7):
            t=l/7
            profile.append(tuple(.5*(2*y+(z-x)*t+(2*x-5*y+4*z-w)*t*t+(3*y-x-3*z+w)*t**3) for x,y,z,w in zip(a,b1,c,d)))
    profile.append(original[-1])
    head=loft('Skin',H,[(0,y,0,W*r,D*r) for y,r in profile],72,E)
    # Carve a real oral cavity. Interior faces receive a separate enamel-dark material.
    a,h=[(.145,.07),(.25,.045),(.15,.055),(.474,.323)][i]
    z=front(0,M)
    cutter=oval('Mouth',H,0,M,z,a,h,.20 if i!=3 else .40,.88,36)
    if i==1:
        for v in cutter.data.vertices: v.co.z+=.105*(v.co.x/a)**2
    head.data.materials.append(mat('Mouth'))
    mod=head.modifiers.new('Recess','BOOLEAN')
    mod.operation='DIFFERENCE'
    mod.object=cutter
    mod.material_mode='TRANSFER'
    b.context.view_layer.objects.active=head
    b.ops.object.modifier_apply(modifier=mod.name)
    for poly in head.data.polygons: poly.use_smooth=True
    bm=bmesh.new()
    bm.from_mesh(head.data)
    for edge in bm.edges:
        if len({f.material_index for f in edge.link_faces})>1:
            edge.smooth=False
    bm.to_mesh(head.data)
    bm.free()
    parts[group].remove(cutter)
    b.data.objects.remove(cutter,do_unlink=True)
    head.vertex_groups[H].add(list(range(len(head.data.vertices))),1,'REPLACE')
    bone('Oral',(0,M,z),H)
    bone('Crown',(0,profile[-1][0],0),H)
    for s in (-1,1):
        x=s*[.267,.156,.195,.535][i]
        r=[.184,.103,.201,.246][i]
        z1=front(x,Y)-.021
        eye=bone('Eye'+str(s),(x,Y,z1),H)
        oval('Pearl',eye,x,Y,z1,r,r,r,n=24)
        # Upper eyelid dome rotates about the eyeball centre.
        lid=bone('Lid'+str(s),(x,Y,z1),eye)
        lid_obj=mesh([[(x+r*1.065*cos(t)*sin(u*tau/24),Y+r*1.065*sin(t),z1+r*1.065*cos(t)*cos(u*tau/24)) for u in range(24)] for t in [0,.065,.35,.65,.95,1.28,1.55]],'Skin',lid)
        from mathutils import Matrix
        pivot=Vector(xyz((x,Y,z1)))
        angle=[-.37,-1.26,-.14,-1.33][i]
        for v in lid_obj.data.vertices:
            v.co=pivot+Matrix.Rotation(angle,3,'X')@(v.co-pivot)
        pupil=bone('Look'+str(s),(x,Y,z1),eye)
        dx=[0,-.009,-.069,.112][i]*s
        dy=[0,0,.018,.079][i]
        pz=z1+sqrt(r*r-dx*dx-dy*dy)
        pr=[.047,.039,.044,.067][i]
        oval('Gloss',pupil,x+dx,Y+dy,pz,pr,pr,pr*.32)
        oval('Pearl',pupil,x+dx-.014,Y+dy+.015,pz+pr*.31,.012,.012,.008,n=8)
        if i in (0,2):
            cord('Hair',H,[(s*t,y,front(s*t,y)+.015,u) for t,y,u in ([(.125,1.816,.015),(.20,1.845,.029),(.326,1.845,.024),(.40,1.803,.006)] if i==0 else [(.046,2.158,.037),(.11,2.15,.056),(.27,2.065,.055),(.32,2.014,.027)])])
        if i==0:
            cord('Gloss',lid,[(x+s*.16,Y+.056,z1+.104,.013),(x+s*.21,Y+.055,z1+.08,.009),(x+s*.237,Y+.078,z1+.067,.002)])
            for a1,b1 in ((.397,1.31),(.454,1.28),(.46,1.34)):
                oval('C86439',H,s*a1,b1,front(a1,b1),.014,.014,.012,n=8)
            oval('Pearl',H,s*.051,1.214,z+.017,.049,.06,.047,.4)
        if i==2:
            oval('DB684F',H,x,Y-.114,z1-.016,.228,.132,.125)
            for k in range(15):
                xx=.15+(k%5)*.065+sin(k*3)*.018
                yy=1.542-(k//5)*.064+sin(k*2)*.019
                oval('673122',H,s*xx,yy,front(xx,yy),.009,.019,.011,n=8)
    if i==2: oval('D84537',H,0,1.71,front(0,1.71)+.05,.138,.129,.143,n=20)
    if i!=1: secondary(z)
def front(x,y):
    for (a,u),(b1,v) in zip(profile,profile[1:]):
        if y<=b1:
            q=u+(v-u)*(y-a)/(b1-a)
            return D*q*max(.001,1-abs(x/(W*q))**(2/E))**(E/2)
    return 0

def chain(name,c,path,parent,breaks,n=14):
    joints=[]
    for k,t in enumerate(breaks):
        parent=bone(name+str(k),path[t][:3],parent)
        joints.append(parent)
    weights=[]
    for k in range(len(path)):
        a=sum(t<=k for t in breaks)-1
        if a>0 and k==breaks[a]: weights.append({joints[a-1]:.45,joints[a]:.55})
        else: weights.append(joints[a])
    # Catmull-Rom centre line with interpolated joint influences.
    points=[]
    skin=[]
    for j in range(len(path)-1):
        a,b1,c1,d=[path[min(len(path)-1,max(0,j+k))] for k in (-1,0,1,2)]
        for step in range(4):
            t=step/4
            points.append(tuple(.5*(2*y+(z-x)*t+(2*x-5*y+4*z-w)*t*t+(3*y-x-3*z+w)*t**3) for x,y,z,w in zip(a,b1,c1,d)))
            w={}
            for v,k in [(weights[j],1-t),(weights[j+1],t)]:
                for key,f in (v if type(v)==dict else {v:1}).items():
                    if f*k: w[key]=w.get(key,0)+f*k
            skin.append(w)
    body=cord(c,skin+[weights[-1]],points+[path[-1]],n)
    if name=='Tongue':
        for v in body.data.vertices:
            u=v.index%n
            if u in (n//4,n*3//4):
                mid=Vector(xyz((points+[path[-1]])[v.index//n][:3]))
                v.co=mid+(v.co-mid)*.84
    if name=='Pony':
        for v in body.data.vertices:
            mid=Vector(xyz((points+[path[-1]])[v.index//n][:3]))
            v.co=mid+(v.co-mid)*(1+.10*cos(v.index*tau*5/n+.042*v.index/n))
def secondary(z):
    global group
    if i==0:
        chain('Drip','Dew',[(.103,1.235,z-.045,.014),(.128,1.203,z+.052,.018),(.14,1.15,z+.092,.012),(.14,1.06,z+.106,.009),(.14,.981,z+.114,.012),(.14,.931,z+.114,.031),(.14,.912,z+.114,.026),(.14,.902,z+.114,.009)],H,[0,2,4])
         # Scalloped swept hairline and sculpted locks
        group='HairCap'
        rows=[]
        for step in range(21):
            row=[]
            for k in range(112):
                u=k*tau/112
                root=1.476+.54*cos(u)-.034*cos(5*u)
                t=step/20
                h=root+(2.38-root)*sin(t*pi/2)
                # Follow the skull profile directly and arch above the crown.
                r=front(0,min(h,2.105))/D
                if h>2.105:
                    r*=sqrt(max(.0001,1-(h-2.105)/.276))
                swell=(.5+.5*cos(12*u+1.55*sin(t*3)))**.54
                extra=(.028+.054*swell)*min(1,.47+6*t)
                row.append(((W+extra)*r*polar(sin(u),E),h,(D+extra)*r*polar(cos(u),E)))
            rows.append(row)
        rows.insert(0,[(x*.88,y+.02,d*.88) for x,y,d in rows[0]])
        mesh(rows,'Hair',H)
        group='Ponytail'
        oval('Red',H,.06,2.397,0,.146,.076,.14)
        chain('Pony','Hair',[(.06,2.35,0,.102),(.085,2.45,-.02,.116),(.191,2.546,-.05,.17),(.36,2.59,-.08,.221),(.51,2.50,-.10,.174),(.718,2.32,-.11,.164),(.832,2.246,-.13,.105),(.942,2.236,-.14,.053),(1.05,2.31,-.15,.005)],H,[0,2,4,6],40)
        group='Body'
    else:
        # Fold over the lip, then hang vertically under gravity. The narrow
        # transition at the lip leaves clearance for the beard and collar.
        shape=[
            (.045,.012,-.1,.069,.036),(.062,.01,.025,.094,.047),
            (.09,.036,.115,.116,.055),(.105,.113,.166,.124,.06),
            (.112,.212,.171,.117,.058),(.113,.313,.17,.1,.05),
            (.114,.369,.165,.071,.039),(.114,.392,.162,.034,.021),
            (.114,.398,.16,.006,.004)
        ] if i==2 else [
            (0,.15,-.21,.22,.082),(0,.159,-.015,.255,.102),
            (-.024,.192,.135,.268,.107),(-.05,.292,.232,.263,.114),
            (-.062,.502,.252,.246,.105),(-.066,.687,.242,.212,.099),
            (-.069,.781,.235,.166,.083),(-.07,.834,.227,.102,.055),
            (-.07,.855,.222,.05,.027),(-.07,.862,.22,.006,.004)]
        path=[(x,M-drop,z+depth,width,height) for x,drop,depth,width,height in shape]
        chain('Tongue','Tongue',path,H,[0,2,3,5],32)
def clothes():
    pants=['Red','78432B','637032','356194'][i]
    edge=['Pearl','9E6343','848349','779BC3'][i]
    w=W*[.84,1.095,.914,.924][i]
    d=D*.889
    loft(pants,'Body',[(0,y,0,w*r,d*r) for y,r in [(.367,.52),(.458,.86),(.51,.973),(.56,1),(.63,.987),(.675,.88)]],32,.78)
    ellipse(edge,'Body',0,.635,0,w*.985,d*.985,.013,.78)
    top=[1.035,1.519,1.36,1.19][i]
    tw=[.737,.536,.807,.995][i]
    td=[.6,.492,.689,.823][i]
    # Tailored tubular pattern. All piping, hems, placket and embroidery use
    # the same coordinates as the cloth, including the folds and neckline.
    def cloth(t,v,offset=0):
        side=abs(sin(t))
        fore=max(0,cos(t))
        y0=.607+.026*sin(3*t+.8)+.013*cos(5*t)+(.06*abs(sin(2*t)) if i>=2 else 0)
        y1=top+(.279 if i==0 else .156)*side**2+.044*(1-cos(t))
        if i>=2: y1-=.105*fore**16
        y=y0+(y1-y0)*v
        fold=.012*sin(8*t+1.1*v)+.007*cos(13*t-3*v)
        fold+=.015*sin(27*v+4*cos(3*t))*side**2*(1-v)**2
        fold+=.032*sin(17*t-3*v)*side**3*sin(pi*v)
        radial=fold+.035*sin(pi*v)+.014*math.exp(-((v-.06)/.046)**2)
        rx=(w+.023)*(1-v)+tw*v+radial+offset
        rz=(d+.026)*(1-v)+td*v+radial+offset
        return (rx*polar(sin(t),E),y,rz*polar(cos(t),E))
    n=80
    panels=[[cloth(t*tau/n,v,o) for t in range(n)] for v,o in [(0,-.05),(0,-.009)]+[(k/23,0) for k in range(24)]+[(1,-.075)]]
    panels.append([(x*.69,.898,z*.69) for x,y,z in panels[-1]])
    mesh(panels,'Canvas','Body')
    for v,c,r in [(1,'Red' if i==0 else 'Hem',.02),(.04,'Hem',.009),(.09,'Hem',.005)]:
        cord(c,'Body',[(*cloth(t*tau/n,v,.002),r) for t in range(n+1)],8)
    for k in range(36):
        t=(k-18)*.079
        cord('B79674','Body',[(*cloth(t+.05*j,.066,.004),.0032) for j in range(2)],6)
    if i==0:
        # A shallow curved inlay, clipped exactly to the top and bottom bands.
        def stripe(t,k):
            return cloth((t-.50)*1.56+(k-.50)*.32,t,.018)
        mesh([[stripe(t/30,k) for k in [0,.2,.4,.6,.8,1]]+[(x,y,z-.014) for x,y,z in [stripe(t/30,k) for k in [1,.8,.6,.4,.2,0]]] for t in range(31)],'Red','Body')
    if i==1:
        for k in range(32):
            t=k*tau/32
            v=Vector((.62*sin(t),1.604-.256*max(0,cos(t))**2,.566*cos(t)))
            u=Vector((.62*cos(t),.512*sin(t)*max(0,cos(t)),-.566*sin(t))).normalized()
            out=Vector((sin(t),0,cos(t)))
            side=(out*(.36 if k%2 else -.66)+u.cross(out)*.8).normalized()
            cord('Gold','Body',[(*(v+.086*u*cos(j*tau/16)+.048*side*sin(j*tau/16)),.022) for j in range(17)],10)
    if i>=2:
        for s in [-1,1]:
            # Folded collars taper to points over the front panels.
            rows=[]
            for t in range(17):
                a=t/16
                q=.086+.99*a
                width=.34*max(.02,1-abs(a-.28)*(.98 if a>.28 else 3.55))*(1-a**3)
                rows.append([cloth(q*s,1.015-width*k,h) for k,h in [(0,.012),(.04,.048),(.72,.069),(1,.047),(1,.026),(.76,.031),(.02,.009)]])
            mesh(rows,'Hem','Body')
            cord('B99B76','Body',[(*r[3],.005) for r in rows],7)
        for t in [-.06,.064]:
            cord('Hem','Body',[(*cloth(t,k/20,.005),.011) for k in range(21)])
        for v in [.19,.53,.84][:3 if i==2 else 2]:
            x,y,z=cloth(0,v,.01)
            oval('D4B68B','Body',0,y,z,.038,.038,.019,n=16)
            for s in [-1,1]: oval('885A39','Body',.011*s,y,z+.018,.0045,.007,.003,n=8)
        # Pocket curves with the belly instead of floating in front.
        mesh([[cloth(-.63+k*.042,.27+v,.018) for k in range(9)]+[cloth(-.63+k*.042,.27+v,-.014) for k in range(8,-1,-1)] for v in [0,.10,.24,.31]],'Hem','Body')
        for v in [.28,.55,.59]:
            cord('B99B76','Body',[(*cloth(-.63+k*.042,v,.022),.006) for k in range(9)])
    for s in [-1,1]:
        name='mixamorig_'+('Left' if s>0 else 'Right')
        x=w*.505*s
        thigh=bone(name+'UpLeg',(x,.519,0))
        knee=bone(name+'Leg',(x,.309,.052),thigh)
        foot=bone(name+'Foot',(x,.128,0),knee)
        bare_foot(x,s,foot,knee,thigh)
        thigh=bone(name+'Cuff',(x,.519,0))
        loft(pants,thigh,[(x,y,0,w*.477*r,d*.896*r) for y,r in [(.233,.84),(.246,.913),(.282,.928),(.316,.917),(.36,.932),(.396,.977),(.49,.986),(.545,.925),(.589,.795)]],24,.77)
        ellipse(edge,thigh,x,.284,0,w*.441,d*.83,.043 if i==3 else .012,.77)
        if i in [1,2]:
            oval(pants,thigh,x*1.615,.389,d*.616,.108,.133,.111,.36)
            oval(edge,thigh,x*1.638,.461,d*.673,.114,.05,.107,.38)
        ellipse(edge,thigh,x,.314,0,w*.438,d*.822,.005,.77)
        if i==0:
            for k in range(2):
                t=.79-k*.19
                cord('Pearl',thigh,[(x+s*w*.485*polar(sin(t),.77),yy,d*.875*polar(cos(t),.77),.016) for yy in [.312,.425,.531,.571]])
        if i in [1,2]:
            oval('BB9152',thigh,x*1.638,.448,d*.673+.106,.016,.016,.007,n=10)
        arm(name,s,tw,top)

def bare_foot(x,s,foot,knee,thigh):
    # Rounded, single toe box like the mitten hands. Cross sections flow
    # from a flat contact patch through the instep into the moving calf.
    width=(.231,.226,.246,.258)[i]
    length=(.46,.442,.48,.512)[i]
    rings,weights=[],[]
    # Height, heel extent, front extent, breadth, ankle influence.
    for y,back,front,r,k in [
        (0,-.125,.77,.67,0),(.004,-.15,.846,.80,0),
        (.016,-.172,.923,.91,0),(.039,-.188,.973,.972,0),
        (.073,-.197,1,1,0),(.108,-.198,.995,1,0),
        (.139,-.194,.959,.975,0),(.164,-.185,.891,.935,0),
        (.185,-.172,.777,.87,.025),(.202,-.162,.619,.794,.09),
        (.221,-.149,.496,.726,.21),(.249,-.135,.445,.686,.47),
        (.284,-.114,.439,.651,.82),(.31,-.101,.439,.64,1),
        (.355,-.11,.405,.655,1),(.422,-.136,.368,.67,1),
        (.50,-.15,.31,.64,1)]:
        ring=[]
        for j in range(36):
            a=tau*j/36
            v=polar(cos(a),.79)
            z=back+(length*front-back)*(.5+.5*v)
            # Slim heel, subtly flared ball and a slight outward stance.
            flare=min(1,max(0,(z+.09)/.38))
            dx=width*r*polar(sin(a),.82)*(.78+.25*flare)
            turn=.155*max(0,z-.04)*(1-k)
            ring.append((x+dx+s*turn,y,z))
        rings.append(ring)
        if y>.31:
            t=min(1,(y-.31)/.18)
            weights.append({knee:1-t,thigh:t} if t<1 else thigh)
        else:
            weights.append({foot:1-k,knee:k} if 0<k<1 else knee if k else foot)
    mesh(rings,'Skin',weights)

def arm(name,s,w,y):
    global group
    group='ArmSkin'
    x=w*.893
    y+=[.18,-.035,.014,.012][i]
    a=bone(name+'Arm',(s*x,y,0))
    f=bone(name+'ForeArm',(s*(x+.263),y-.31,.01),a)
    h=bone(name+'Hand',(s*(x+.335),y-.625,.108),f)
    path=[(s*(x+t),y+v,z,r) for t,v,z,r in [(-.086,.042,0,.078),(0,0,0,.14),(.101,-.063,0,.162),(.205,-.177,0,.138),(.254,-.276,.006,.121),(.263,-.31,.01,.123),(.28,-.352,.02,.128),(.314,-.462,.058,.128),(.334,-.59,.098,.101),(.335,-.625,.108,.096),(.335,-.676,.126,.096)]]
    # Continuous shoulder-to-palm surface. The guide rings turn on a rounded
    # bend, avoiding a cap, overlapping ball or material seam at either joint.
    elbow=bone(name+'ElbowEnd',joints[f][0],a)
    wrist=bone(name+'WristEnd',joints[h][0],f)
    def blend(lo,hi,t): return {lo:1-t,hi:t}
    points=[(*q[:3],q[3]) for q in path[:3]]
    weights=[a,a,blend(a,elbow,.23)]
    def rounded(label,lo,pivot,hi,span0,span1,radii,parent0,parent1):
        mid=Vector(joints[pivot][0])
        start=mid+(Vector(joints[lo][0])-mid).normalized()*span0
        end=mid+(Vector(hi)-mid).normalized()*span1
        for k,r in enumerate(radii):
            t=k/(len(radii)-1)
            center=start*(1-t)**2+mid*2*(1-t)*t+end*t*t
            points.append((*center,r))
            weights.append(bone(name+label+str(k),tuple(center),parent0 if t<.5 else parent1))
    rounded('Bend',a,f,joints[h][0],.174,.159,
            [.147,.142,.137,.134,.133,.134,.136,.137,.136],a,f)
    rounded('Carpal',f,h,(s*(x+.335),y-.78,.129),.119,.101,
            [.128,.121,.114,.108,.107,.111,.117],f,h)
    # User's mitten reference: one rounded four-finger pad continuous with
    # the wrist. Two weighted bends cup it against the independent thumb.
    px,py=x+.335,y-.625
    pad=bone(name+'Mitten',(s*px,py-.155,.129),h)
    end=bone(name+'MittenTip',(s*(px-.032),py-.249,.129),pad)
    for u,v,r,w,weight in [
        (0,.122,.102,.134,h),
        (0,.144,.096,.15,blend(h,pad,.30)),
        (.002,.169,.088,.157,blend(h,pad,.67)),
        (.001,.193,.081,.16,blend(h,pad,.93)),
        (-.006,.217,.075,.16,pad),
        (-.018,.239,.071,.157,blend(pad,end,.29)),
        (-.035,.257,.067,.15,blend(pad,end,.61)),
        (-.057,.271,.063,.14,blend(pad,end,.87)),
        (-.081,.279,.058,.126,end),
        (-.103,.282,.051,.106,end),
        (-.124,.282,.04,.081,end),
        (-.14,.281,.026,.052,end),
        (-.148,.28,.012,.023,end),
        (-.151,.279,.002,.004,end)]:
        points.append((s*(px+u),py-v,.129,r,w))
        weights.append(weight)
    skin=cord('Skin',weights,points,24)
    assert len(skin.data.polygons)==(len(points)-1)*24+2

    if i==0:
        cord('Red',wrist,[(s*(x+.33+.036*t),y-.563-.128*t,.088+.04*t,r) for t,r in [(-.43,.128),(-.36,.15),(-.21,.15),(0,.142),(.18,.143),(.32,.148),(.44,.136)]],22)
    else:
        cord('Canvas',[a,a,blend(a,elbow,.23),blend(a,elbow,.62)],[(px,py,pz,r+.051) for px,py,pz,r in path[:4]],18)
        cord('Hem',blend(a,elbow,.62),[(path[3][0]-s*.036,path[3][1]+.044,0,.188),(*path[3][:3],.188)],18)
    x+=.335
    y-=.625
    thumb=bone(name+'Thumb',(s*(x-.051),y-.078,.215),h)
    pad=bone(name+'ThumbPad',(s*(x-.123),y-.143,.24),thumb)
    arc=[(-.004,.014,.145,.003),(.002,.022,.151,.031),(.012,.032,.163,.052),(.034,.064,.189,.067),(.061,.087,.218,.068),
         (.093,.115,.234,.061),(.123,.143,.24,.056),(.154,.164,.24,.054),
         (.187,.174,.235,.051),(.211,.173,.231,.043),(.227,.171,.228,.032),
         (.235,.17,.225,.019),(.238,.169,.224,.004)]
    cord('Skin',[thumb]*5+[blend(thumb,pad,.2),blend(thumb,pad,.5),blend(thumb,pad,.85)]+[pad]*5,
         [(s*(x-u),y-v,z,r) for u,v,z,r in arc],22)
    group='Body'

def bake_ambient(objects):
    # Short range hemispherical visibility, baked in neutral pose. Only local
    # contacts so a ponytail or arm cannot cast a permanent shadow on the torso.
    from mathutils.bvhtree import BVHTree
    verts=[]
    faces=[]
    for ob in objects:
        off=len(verts)
        verts.extend([v.co.copy() for v in ob.data.vertices])
        faces.extend([[off+j for j in p.vertices] for p in ob.data.polygons])
    tree=BVHTree.FromPolygons(verts,faces)
    directions=[]
    for k in range(32):
        t=k*2.399963
        z=sqrt((k+.5)/32)
        r=sqrt(1-z*z)
        directions.append(Vector((cos(t)*r,sin(t)*r,z)))
    for ob in objects:
        data=ob.data
        attr=data.color_attributes.new(name="Contact",type="FLOAT_COLOR",domain="POINT")
        data.color_attributes.active_color=attr
        for v in data.vertices:
            normal=v.normal
            if normal.length_squared<.01:
                attr.data[v.index].color=(1,1,1,1)
                continue
            q=normal.to_track_quat('Z','Y')
            start=v.co+.003*normal
            shadow=0
            for ray in directions:
                dist=tree.ray_cast(start,q@ray,.21)[3]
                if dist is not None: shadow+=(1-dist/.21)
            occl=max(.53,1-.57*shadow/32) if ob.name!="ArmSkin" else max(.79,1-.23*shadow/32)
            # Soft pigmentation around cheeks, nose and lower eyelids.
            x,z,y=v.co
            blush=0
            if ob.name=='Body' and z<-.22 and i!=1:
                blush=math.exp(-((abs(x)-[.414,.238,.235,.6][i])/.178)**2-((y-Y+.148)/.114)**2)
            attr.data[v.index].color=(occl,1-.28*blush,1,1)
        # Suppress sharp polygon streaks on broad curved surfaces.
        neighbors=[[] for _ in data.vertices]
        for edge in data.edges:
            u,v=edge.vertices
            neighbors[u].append(v)
            neighbors[v].append(u)
        for iteration in range(2):
            light=[c.color[0] for c in attr.data]
            for k,row in enumerate(neighbors):
                if row: attr.data[k].color[0]=.42*light[k]+.58*sum(light[j] for j in row)/len(row)

def bind():
    b.ops.object.armature_add(enter_editmode=True)
    rig=b.context.object
    rig.name='Runner'+str(i+1)
    ed=rig.data.edit_bones
    ed.remove(ed[0])
    for key,(pos,parent) in joints.items():
        j=ed.new(key)
        j.head=xyz(pos)
        j.tail=j.head+Vector((0,0,.092))
        j.align_roll(Vector((0,-1,0)))
        if parent: j.parent=ed[parent]
    b.ops.object.mode_set(mode='OBJECT')
    for key,items in parts.items():
        if not items: continue
        b.ops.object.select_all(action='DESELECT')
        for o in items: o.select_set(True)
        b.context.view_layer.objects.active=items[0]
        if len(items)>1: b.ops.object.join()
        obj=items[0]
        obj.name=key
        obj.data.name=key
        obj.parent=rig
        obj.modifiers.new('Rig','ARMATURE').object=rig
        assert all(abs(sum(g.weight for g in v.groups)-1)<.001 for v in obj.data.vertices)
    b.ops.object.select_all(action='DESELECT')
    rig.select_set(True)
    b.context.view_layer.objects.active=rig
    bake_ambient(list(rig.children))
    dest=out/rig.name
    b.ops.wm.save_as_mainfile(filepath=str(dest)+'.blend')
    b.ops.export_scene.gltf(filepath=str(dest)+'.glb',export_vertex_color="ACTIVE",export_animations=False,export_yup=True,export_apply=False,export_cameras=False,export_lights=False)
    b.ops.wm.open_mainfile(filepath=str(dest)+'.blend')
    assert len(b.data.armatures)==1 and len(b.data.armatures[0].bones)==len(joints)
for i in range(4):
    if '--tongues' in sys.argv and i < 2:
        continue
    b.ops.wm.read_factory_settings(use_empty=True)
    b.context.preferences.filepaths.file_preview_type='NONE'
    b.context.preferences.filepaths.save_version=0
    colors=dict(Skin=['FFB57D','FFA974','F69F69','FFA35E'][i],Hair='75361F',Dew='90DEEA',Gloss='241820',Pearl='FFFBEE',Mouth='410F19',Tongue='ED3953',Red='D8232B',Canvas='FFF1D8',Hem='F6DEC2',Gold='FFB926')
    group='Body'
    parts={n:[] for n in ('Body','ArmSkin','HairCap','Ponytail')}
    joints={}
    mats={}
    bone('Root',(0,0,0),None)
    bone('Body',(0,.53,0),'Root')
    H=bone('mixamorig_Head',(0,1.11,0))
    build_body()
    clothes()
    socket=bone('SauceTubeSocket',(0,.96,D+.024),'Root')
    bone('SauceTubeMuzzle',(0,.96,D+1.074),socket)
    if '--review' in sys.argv:
        b.ops.wm.save_as_mainfile(filepath=str(out/f'check{i}.blend'))
    else: bind()
