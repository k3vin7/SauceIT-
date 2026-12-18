"""Blender 5.2, --background --factory-startup --python <build.py>.
Pass -- <path.json> to hand the single vertex-colour mesh to bake_fair_counter.gd.
The two counters share a footprint with the fair route stalls. Front is -Y.
"""
import bpy
import json
import sys
from math import sin, cos, pi, tau
from mathutils import Vector
from pathlib import Path

INK, WOOD, OAK, BRASS, STEEL, LIP, CREAM, TEAL, RED, YELLOW, MAYO = range(11)
PALETTE = ["203637", "6D3925", "B66536", "E3A451", "738787", "CCD3C3",
           "FFE4AB", "167D78", "CF3228", "FFA709", "FFF2CD"]
verts, faces, colors = [], [], []


def rings(rows, tone):
    n, base = len(rows[0]), len(verts)
    for row in rows:
        verts.extend(row)
    faces.append(tuple(reversed(range(base, base+n))))
    for _ in rows[1:]:
        for i in range(n):
            a, b = base+i, base+(i+1)%n
            faces.append((a, b, b+n, a+n))
        base += n
    faces.append(tuple(range(base, base+n)))
    colors.extend([tone] * (2+n*(len(rows)-1)))


def box(x, y, z, w, d, h, tone, chamfer=0):
    a, b, c = w/2, d/2, chamfer
    corners = [(-a,-b),(a,-b),(a,b),(-a,b)]
    if c:
        corners = [(-a+c,-b),(a-c,-b),(a,-b+c),(a,b-c),(a-c,b),(-a+c,b),(-a,b-c),(-a,-b+c)]
    rings([[(x+u, y+v, k) for u,v in corners] for k in (z-h/2,z+h/2)], tone)


def rod(a, b, r, tone, sides=8):
    start, end = Vector(a), Vector(b)
    axis = (end-start).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    rim = [(u*cos(tau*i/sides)+v*sin(tau*i/sides))*r for i in range(sides)]
    rings([[tuple(p+offset) for offset in rim] for p in (start,end)], tone)


def lathe(x, y, profile, tone, sides=12):
    angles = [tau*(i+.5)/sides for i in range(sides)]
    rings([[(x+r*cos(t),y+r*sin(t),z) for t in angles] for z,r in profile], tone)


def kiosk(cloth):
    box(0,.42,.53,3.58,1.63,1.06,WOOD)
    for i in range(13):
        box((i-6)*.264,-.407,.55,.249,.03,.96,OAK if i%3 else WOOD)
    box(0,-.445,.18,3.54,.08,.13,INK)
    box(0,-.46,.67,2.64,.12,.56,BRASS,.045)
    box(0,-.53,.67,2.56,.036,.48,INK)
    box(0,-.64,1.14,3.95,1.28,.16,CREAM,.06)
    box(0,-.64,1.14,3.96,1.29,.062,STEEL,.06)
    for x in (-1.74,1.74):
        for y in (-.68,.94):
            box(x,y,1.6,.11,.11,3.2,INK)
            for z in (.12,1.38,2.88):
                box(x,y,z,.14,.14,.12,BRASS)
        rod((x,-.68,2.56),(x*.72,-.68,3.14),.046,INK)
    box(0,.03,3.19,4.10,2.67,.16,CREAM)
    for i in range(11):
        x = (i-5)*.374
        c = cloth if i%2==0 else CREAM
        box(x,.03,3.28,.374,2.69,.04,c)
        box(x,-1.338,3.14,.374,.06,.30,c)
        rod((x,-1.37,3.015),(x,-1.31,3.015),.185,c,10)
    box(0,-1.38,2.80,2.82,.11,.60,BRASS,.05)
    box(0,-1.445,2.80,2.73,.03,.51,INK)
    for x in (-1.23,1.23):
        rod((x,-1.45,2.8),(x,-1.48,2.8),.065,BRASS)
    # Drain board, raised perimeter and separated wells.
    box(0,-.69,1.25,2.45,1.06,.06,STEEL,.073)
    for x in (-.76,0,.76):
        box(x,-.72,1.29,.68,.86,.03,INK,.052)
        for i in range(7):
            box(x,-1.09+.058*i,1.312,.57,.027,.016,LIP)
    # Cups and a brushed metal napkin holder.
    for n in range(5):
        lathe(-1.46,-.94,[(1.22+.036*n,.093),(1.35+.036*n,.13)],CREAM,10)
        lathe(-1.46,-.94,[(1.35+.036*n,.14),(1.365+.036*n,.14)],LIP,10)
    box(1.46,-.98,1.385,.36,.35,.33,STEEL,.035)
    box(1.46,-.98,1.55,.38,.37,.04,LIP,.035)
    box(1.46,-.98,1.575,.27,.052,.02,INK)
    box(1.46,-.98,1.62,.22,.021,.095,MAYO)


def overhead():
    for x in (-1.13,1.13):
        rod((x,-.64,1.28),(x,-.64,2.405),.047,STEEL)
        for z in (1.325,2.39):
            rod((x,-.64,z-.05),(x,-.64,z+.05),.079,BRASS)
    rod((-1.18,-.64,2.405),(1.18,-.64,2.405),.052,LIP)
    for x,c in zip((-.76,0,.76),(MAYO,YELLOW,RED)):
        rod((x-.06,-.64,2.405),(x+.06,-.64,2.405),.071,BRASS)
        for s in (-1,1):
            rod((x,-.64,2.39),(x+s*.17,-.64,2.213),.016,INK)
        lathe(x,-.64,[(1.53,.042),(1.575,.063),(1.72,.068)],c)
        lathe(x,-.64,[(1.68,.105),(1.758,.105)],BRASS)
        lathe(x,-.64,[(1.75,.104),(1.89,.263),(2.125,.263),(2.19,.205)],c)
        lathe(x,-.64,[(2.18,.199),(2.237,.199)],INK)
        lathe(x,-.64,[(2.207,.202),(2.219,.202)],STEEL)
        lathe(x,-.64,[(1.916,.267),(2.084,.267)],CREAM)
        box(x,-.90,2.0,.46,.052,.151,INK,.02)


def pumps():
    for x,c in zip((-.76,0,.76),(MAYO,YELLOW,RED)):
        box(x,-.56,1.34,.55,.54,.075,INK,.065)
        box(x,-.56,1.65,.56,.55,.57,c,.082)
        box(x,-.56,1.93,.585,.57,.09,STEEL,.074)
        box(x,-.56,1.975,.54,.54,.036,LIP,.06)
        box(x,-.842,1.665,.464,.05,.156,CREAM,.023)
        box(x,-.874,1.665,.446,.026,.137,INK,.012)
        lathe(x,-.58,[(1.985,.14),(2.057,.124)],INK)
        rod((x,-.58,2.01),(x,-.58,2.19),.07,LIP)
        box(x,-.825,2.08,.139,.56,.11,LIP,.03)
        rod((x,-1.054,2.07),(x,-1.054,1.943),.058,STEEL)
        rod((x,-1.054,1.948),(x,-1.054,1.91),.044,c)
        rod((x,-.34,2.045),(x,-.65,2.241),.068,STEEL)
        box(x,-.81,2.248,.215,.44,.08,INK,.062)
        box(x,-.86,2.29,.185,.27,.022,c,.04)


def build(path, pump=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.scene.unit_settings.system = "METRIC"
    verts.clear()
    faces.clear()
    colors.clear()
    kiosk(RED if pump else TEAL)
    pumps() if pump else overhead()
    name = path.parent.name
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    assert not mesh.validate()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    attr = mesh.color_attributes.new(name="Color", type='BYTE_COLOR', domain='CORNER')
    used = sorted(set(colors))
    for k in used:
        mat = bpy.data.materials.new("Enamel_"+PALETTE[k])
        rgb = bytes.fromhex(PALETTE[k])
        mat.diffuse_color = [((v/255+.055)/1.055)**2.4 for v in rgb]+[1.]
        mat.roughness = .82
        mesh.materials.append(mat)
    for face,tone in zip(mesh.polygons,colors):
        face.material_index = used.index(tone)
        for i in face.loop_indices:
            attr.data[i].color = mesh.materials[face.material_index].diffuse_color
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=='VIEW_3D':
                area.spaces.active.shading.type = 'SOLID'
                area.spaces.active.shading.color_type = 'MATERIAL'
    if "--" in sys.argv:
        data = dict(name=name, palette=PALETTE, vertices=verts, faces=faces, colors=colors)
        Path(sys.argv[sys.argv.index("--")+1]).write_text(json.dumps(data))
    target = path.parent/(name+".blend")
    bpy.ops.wm.save_as_mainfile(filepath=str(target))
    bpy.ops.wm.open_mainfile(filepath=str(target))
    assert len(bpy.context.scene.objects)==1
    item = bpy.data.objects[name]
    assert item.matrix_world.is_identity and abs(item.dimensions.z-3.3)<.001
    assert min(v.co.z for v in item.data.vertices)>-.0001
    assert all(f.area>0 and f.normal.length>.99 for f in item.data.polygons)
    assert [f.material_index for f in item.data.polygons]==[used.index(i) for i in colors]
    assert len(item.data.materials)==len(used) and 'Color' in item.data.color_attributes
    assert all(a.spaces.active.shading.color_type=='MATERIAL' for s in bpy.data.screens for a in s.areas if a.type=='VIEW_3D')
    print("CHECKED",name,item.dimensions,len(item.data.loop_triangles))


if __name__ == "__main__":
    build(Path(__file__))
