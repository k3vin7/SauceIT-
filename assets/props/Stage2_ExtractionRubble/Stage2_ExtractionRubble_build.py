"""Collapsed village at the extraction bay. +X across the road, -Y towards the plaza."""
import math
import random
from pathlib import Path

import bpy
from mathutils import Euler, Vector

OUT = Path(__file__).resolve().parent
NAME = "Stage2_ExtractionRubble"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.file_preview_type = "NONE"
bpy.context.preferences.filepaths.save_version = 0
bpy.context.scene.unit_settings.system = "METRIC"
rng = random.Random(71241)
u, pick = rng.uniform, rng.choice
colors = {
    "void":"433539", "dust":"877363", "mortar":"B6A48D", "chalk":"E6CA9E",
    "clay":"AA5037", "tile":"D77951", "rust":"7D392D", "ochre":"CE9954",
    "peach":"D79471", "sage":"8EAA92", "azure":"80A6AE", "cream":"EACBA6",
    "fir":"674338", "oak":"936040", "split":"D09B66", "coal":"39353B",
    "steel":"58646B", "edge":"8B9492", "teal":"306763", "wine":"773F43"
}
materials = {}
for key, rgb in colors.items():
    mat = bpy.data.materials.new(key)
    mat.diffuse_color = tuple((int(rgb[i:i+2],16)/255)**2.2 for i in (0,2,4)) + (1,)
    materials[key] = mat

verts, faces, pigments = [], [], []
def prism(outline, center, depth, tint, rot=(0,0,0), cut=None):
    # Outline is CCW as seen from the street. Extrude through the wall.
    matrix = Euler(rot).to_matrix()
    start = len(verts)
    n = len(outline)
    for y in (-depth/2, depth/2):
        for x,z in outline:
            verts.append(Vector(center) + matrix @ Vector((x,y,z)))
    faces.extend([tuple(range(start,start+n)),tuple(reversed(range(start+n,start+2*n)))])
    pigments.extend([tint,tint])
    for i in range(n):
        a,b = start+i, start+(i+1)%n
        faces.append((a,a+n,b+n,b))
        pigments.append(cut or tint)

def block(center, size, tint, rot=(0,0,0), cut=None):
    w,d,h = size
    prism([(-w/2,-h/2),(w/2,-h/2),(w/2,h/2),(-w/2,h/2)],center,d,tint,rot,cut)

def shard(center,w,d,h,tint,rot=(0,0,0),cut="dust"):
    prism([(-w*.51,-h*.21),(-w*.26,-h*.52),(w*.39,-h*.38),
           (w*.52,h*.09),(w*.24,h*.45),(-w*.35,h*.37)],center,d,tint,rot,cut)

def component(origin, rot):
    matrix = Euler(rot).to_matrix()
    def part(local,size,tint,cut=None):
        block(Vector(origin)+matrix@Vector(local),size,tint,rot,cut)
    return part

def finish(group, i):
    # Each part gets its own centre of mass and one vertex-coloured surface in Godot.
    lo = Vector([min(p[j] for p in verts) for j in range(3)])
    hi = Vector([max(p[j] for p in verts) for j in range(3)])
    center = (hi+lo)*.5
    name = f"{group}_{i:02d}"
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(p-center) for p in verts],[],faces)
    assert not mesh.validate(), name
    palette = list(dict.fromkeys(pigments))
    for key in palette:
        mesh.materials.append(materials[key])
    color = mesh.color_attributes.new(name="Color",type="BYTE_COLOR",domain="CORNER")
    for face,tint in zip(mesh.polygons,pigments):
        assert face.area > .000001, name
        face.material_index = palette.index(tint)
        face.use_smooth = False
        for loop in face.loop_indices:
            color.data[loop].color = materials[tint].diffuse_color
    mesh.color_attributes.active_color = color
    obj = bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = center
    verts.clear()
    faces.clear()
    pigments.clear()

def beam(center,length,r,angle,metal=False):
    part = component(center,(u(-.27,.27),angle,u(-.28,.28)))
    if metal:
        part((0,0,0),(length,r*.32,r*1.34),"steel")
        for side in (-1,1):
            part((0,0,side*r*.69),(length,r*1.17,r*.22),"coal","edge")
    else:
        part((0,0,0),(length,r,r),pick(["fir","oak","coal"]),"fir")
        part((length*.51,0,r*.19),(r*.88,r*.84,r*.46),"split")
        if r>.17:
            part((-.32*length,0,0),(.13,r+.03,r+.03),"steel")

def window(origin,angle):
    part = component(origin,(u(-.32,.25),angle,u(-.16,.16)))
    part((0,0,0),(1.74,.21,1.63),"void")
    for side in (-1,1):
        part((side*.87,-.11,0),(.16,.24,1.95),"chalk")
        part((0,-.13,side*.88),(2.01,.27,.17),"mortar")
    part((.19,-.17,0),(.09,.12,1.65),"oak")
    part((0,-.19,.29),(1.64,.12,.09),"oak")
    shutter = pick(["teal","wine"])
    for i in range(7):
        part((-.43,-.26,.69-i*.215),(.74,.12,.175),shutter,"coal")

def roof(origin,angle):
    part = component(origin,(u(-.7,-.3),angle,u(-.17,.17)))
    part((0,0,0),(3.02,.24,1.59),"fir")
    for row in range(3):
        for col in range(7):
            if col in (0,6) and rng.random()<.36:
                continue
            x = (col-3)*.424
            z = .52-row*.52
            part((x,-.155,z),(.41,.10,.495),pick(["clay","tile","rust"]),"rust")
            part((x-.16,-.217,z),(.094,.082,.495),"tile","clay")
    part((0,-.19,-.85),(3.32,.22,.18),"chalk","dust")

def rail(origin,angle):
    part = component(origin,(.25,angle,.13))
    for h in (-.46,.46):
        part((0,0,h),(3.04,.12,.09),"coal")
    for j in range(10):
        part(((j-4.5)*.315,0,0),(.055,.06,.92),"steel")
    part((0,.04,-.61),(3.18,.49,.23),"mortar","dust")

# Three staggered courses of broken load-bearing masonry. All contain the
# plane Y=1.45 with a 20 cm lap on every edge, even at the jagged shoulders.
span = 31.648
step = span/9
crests = [8.65,7.85,7.32,8.08,7.45,7.12,7.84,8.91,8.25]
for i in range(9):
    x = (i-4)*step
    finish_color = ["sage","sage","cream","ochre","peach","peach","azure","cream","cream"][i]
    levels = [-.18,u(1.88,2.69),u(4.51,5.25),crests[i]]
    for j in range(3):
        lo,hi = levels[j]-.12,levels[j+1]+.11
        w = step*.5+.16
        front = u(.32,1.04)
        back = u(2.11,2.48)
        prism([(-w,lo),(w,lo),(w,hi),(w*.53,hi+u(.13,.61)),
               (-w*.25,hi+u(.07,.4)),(-w,hi)],(x,(front+back)*.5,0),
              back-front,pick(["dust","void","fir"]),(0,0,0),"dust")
        shard((x,front-.21,(lo+hi)*.5),step*1.27,.82,hi-lo+.69,finish_color,
              (u(-.18,.18),u(-.4,.4),u(-.16,.16)),"mortar")
        for k in range(7):
            shard((x+u(-1.77,1.77),front-.59,u(lo+.34,hi)),u(.43,1.3),u(.3,.68),
                  u(.32,.93),pick(["dust","clay","mortar",finish_color]),
                  (u(-.45,.45),u(-.85,.85),u(-.35,.35)))
        if j==2:
            for k in range(3):
                beam((x+u(-1,1),front-.28,hi-.48),u(2.2,4.05),u(.13,.27),
                     u(-1.27,1.27),k==0)
        finish("Masonry",i*3+j)

    # Sloping front apron of bricks, broken eaves, splintered joists and balcony iron.
    for j in range(3):
        h = (1.03,3.06,5.57)[j]+u(-.33,.36)
        y = (-1.28,-.77,-.24)[j]
        a = pick([-1,1])*u(.23,.86)
        shard((x,y,h),4.1,1.73,2.65, pick(["dust","mortar",finish_color]),(.16,a,.11))
        for k in range(12):
            r = u(.27,.76)
            shard((x+u(-1.85,1.85),y-u(.43,1.26),max(.19,h+u(-1.21,1.07))),
                  r*u(1.3,2.3),r*1.42,r*1.22,pick(["dust","mortar","clay","rust","chalk",finish_color]),
                  (u(-.58,.58),u(-1.5,1.5),u(-.5,.5)))
        if j==0:
            for k in range(13):
                r = u(.15,.51)
                shard((x+u(-1.85,1.85),-u(2.36,3.37),r*.43),r*1.76,r*1.55,r,
                      pick(["clay","mortar","dust","rust"]),(.12,u(-.36,.36),.18))
        if j>0:
            feature = (i+2*j)%5
            at = (x+u(-.52,.52),y-1.08,h+.32)
            if feature==0:
                window(at,a)
            elif feature==1:
                roof(at,a)
            elif feature==2:
                rail(at,a)
            else:
                wall = component(at,(.27,a,-.16))
                wall((0,0,0),(2.17,.34,1.27),"dust")
                for row in range(4):
                    for col in range(4-row//2):
                        wall(((col-1.5)*.57+.23*(row%2),-.18,(row-1.5)*.31),
                             (.538,.16,.28),pick(["rust","clay","tile"]),"rust")
        for k in range(4 if j<2 else 3):
            beam((x+u(-.73,.73),y-u(.85,1.48),max(.61,h+u(-.88,.82))),
                 u(2.32,4.88),u(.105,.24),u(-1.03,1.03),k==0)
        finish("Apron",i*3+j)

for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=="VIEW_3D":
            area.spaces.active.shading.color_type="MATERIAL"
            area.spaces.active.region_3d.view_location=(0,0,4)
            area.spaces.active.region_3d.view_distance=30
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/(NAME+".blend")))
for obj in bpy.context.scene.objects:
    obj.data.materials.clear()
bpy.ops.export_scene.gltf(filepath=str(OUT/(NAME+".glb")),export_materials="NONE",
                          export_vertex_color="ACTIVE",export_animations=False)
bpy.ops.wm.open_mainfile(filepath=str(OUT/(NAME+".blend")))
assert len(bpy.context.scene.objects)==54
for obj in bpy.context.scene.objects:
    assert obj.data.color_attributes.active_color.name=="Color"
    assert len(obj.data.materials)>1 and all(p.material_index<len(obj.data.materials) for p in obj.data.polygons)
assert all(a.spaces.active.shading.color_type=="MATERIAL" for s in bpy.data.screens for a in s.areas if a.type=="VIEW_3D")
print("EXTRACTION_RUBBLE_OK")
