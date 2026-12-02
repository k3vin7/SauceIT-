"""Original Texas Fair livestock models, rigid skinning and in-place actions.

Motion reference: GIANTS Software's FS25 animal animation feature
https://www.farming-simulator.com/newsArticle.php?country=sk&lang=en&news_id=575
The species-specific locomotion brief informed the contrast between soft
quadruped weight transfer and sharper bird head movement. The timing, foot
phases and feeding gestures below are authored for these models.
"""

import math
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parent
FPS = 24
SWATCHES = {
    "cream": "e8d8ad", "hide": "a45a3a", "hide_dark": "723f2e",
    "hoof": "493733", "nose": "a46e69", "inner": "ce8d82", "horn": "c9a276",
    "eye": "302725", "shine": "f7e4c9", "pig": "cd867f", "pig_back": "ad6b66",
    "pig_snout": "d98786", "buff": "ca8543", "feather": "e0a95c",
    "feather_dark": "8c502f", "comb": "a54841", "beak": "e6a13d",
}


def swatch(name, code):
    def channel(index):
        value = int(code[index:index+2], 16)/255
        return value/12.92 if value <= .04045 else ((value+.055)/1.055)**2.4
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*[channel(i) for i in (0,2,4)],1)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = material.diffuse_color
    shader.inputs["Roughness"].default_value = .88
    return material


class Model:
    def __init__(self, name, collection, materials):
        self.name = name
        self.collection = collection
        self.materials = materials
        self.points, self.faces, self.colors, self.weights = [], [], [], []
        self.joints = {}

    def joint(self, name, at, parent=None):
        self.joints[name] = (Vector(at), parent)

    def loft(self, start, end, profiles, color, joint, sides=10, patch=None):
        start, end = Vector(start), Vector(end)
        axis = (end-start).normalized()
        horizontal = Vector((1,0,0))
        if abs(horizontal.dot(axis))>.94:
            horizontal = Vector((0,0,1))
        horizontal = (horizontal-axis*horizontal.dot(axis)).normalized()
        lateral = axis.cross(horizontal)
        first = len(self.points)
        for t, a, b in profiles:
            center = start.lerp(end, t)
            for index in range(sides):
                angle = index*math.tau/sides
                self.points.append(center+horizontal*(a*math.cos(angle))+lateral*(b*math.sin(angle)))
                self.weights.append(joint)
        def add(face, tint):
            self.faces.append(tuple(first+i for i in face))
            self.colors.append(tint)
        add(reversed(range(sides)), color)
        for row in range(len(profiles)-1):
            for edge in range(sides):
                low = row*sides+edge
                following = row*sides+(edge+1)%sides
                add((low,following,following+sides,low+sides),
                    patch(row,edge) if patch else color)
        add(range((len(profiles)-1)*sides,len(profiles)*sides), color)

    def oval(self, at, radii, color, joint, sides=12, slope=0):
        x,y,z = at
        a,b,c = radii
        self.loft((x,y-slope,z-c),(x,y+slope,z+c),
                  [(t,a*k,b*k) for t,k in ((0,.21),(.13,.65),(.29,.91),(.52,1),
                                           (.75,.89),(.91,.60),(1,.20))],
                  color,joint,sides)

    def taper(self, start, end, radius, tip, color, joint, sides=8):
        self.loft(start,end,((0,radius,radius),(.15,radius*1.02,radius),
                            (.83,tip*1.04,tip),(1,tip,tip)),color,joint,sides)

    def build(self):
        mesh = bpy.data.meshes.new(self.name+"Hide")
        mesh.from_pydata(self.points,[],self.faces)
        assert not mesh.validate(verbose=False)
        slots = list(dict.fromkeys(self.colors))
        for material in slots:
            mesh.materials.append(self.materials[material])
        color = mesh.color_attributes.new(name="Color",type="BYTE_COLOR",domain="CORNER")
        for face,tint in zip(mesh.polygons,self.colors):
            face.material_index = slots.index(tint)
            for loop in face.loop_indices:
                color.data[loop].color = self.materials[tint].diffuse_color
        mesh.update()
        animal = bpy.data.objects.new(self.name+"Mesh",mesh)
        self.collection.objects.link(animal)
        skeleton = bpy.data.armatures.new(self.name+"Skeleton")
        rig = bpy.data.objects.new(self.name+"Rig",skeleton)
        self.collection.objects.link(rig)
        bpy.context.view_layer.objects.active=rig
        rig.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        for name,(at,parent) in self.joints.items():
            bone = skeleton.edit_bones.new(name)
            bone.head = at
            bone.tail = at+Vector((0,0,.25))
            if parent:
                bone.parent = skeleton.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        for name in self.joints:
            indices = [index for index,weight in enumerate(self.weights) if weight==name]
            if indices:
                animal.vertex_groups.new(name=name).add(indices,1.0,"REPLACE")
        deform = animal.modifiers.new("LivestockSkin","ARMATURE")
        deform.object = rig
        animal.parent = rig
        for bone in rig.pose.bones:
            bone.rotation_mode="XYZ"
        return animal,rig


def eye(model, at, joint, size):
    side = math.copysign(1,at[0])
    model.oval(at,(size*.70,size,size*.81),"eye",joint,10)
    model.oval((at[0]+side*size*.55,at[1]-.018,at[2]+size*.21),
               (size*.20,size*.18,size*.19),"shine",joint,8)


def quadruped(model, cow):
    body_tint = "cream" if cow else "pig"
    back_tint = "hide" if cow else "pig_back"
    model.joint("Root",(0,0,0))
    shoulder = 1.46 if cow else .91
    length = 1.42 if cow else 1.06
    width = .55 if cow else .48
    model.joint("Head",(0,-length*.63,shoulder),"Root")
    model.joint("Tail",(0,length*.77,shoulder+.11),"Root")
    def pattern(row,edge):
        if cow:
            return "hide" if (row in (0,1,4) and edge in (0,1,2,6,7,11)) or (row==2 and edge in (3,4,5)) else "cream"
        return "pig_back" if edge in (2,3,4,5,6,7) else "pig"
    model.loft((0,length*.92,shoulder-.08),(0,-length*.90,shoulder+.04),
               ((0,width*.36,.24),(.11,width*.88,.43),(.28,width,.49),
                (.48,width*1.02,.52),(.70,width*.96,.48),(.87,width*.77,.38),
                (1,width*.49,.22)),body_tint,"Root",12,pattern)
    if cow:
        model.oval((0,.64,1.00),(.32,.30,.19),"inner","Root")
    leg_side = .38 if cow else .32
    limb = shoulder-(.10 if cow else .16)
    for end,depth in (("Front",-length*.61),("Hind",length*.56)):
        for side,sign in (("L",1),("R",-1)):
            x=sign*leg_side
            top=(x,depth,limb)
            knee=(x*.96,depth+(.12 if end=="Hind" else -.06),limb*.48)
            foot=(x,depth,.11)
            thigh=end+side
            shin=thigh+"Shin"
            model.joint(thigh,top,"Root")
            model.joint(shin,knee,thigh)
            model.taper((x*.63,depth,limb+.26),knee,.20 if cow else .17,.125,body_tint,thigh)
            model.taper((knee[0],knee[1],knee[2]+.09),foot,.127,.078,back_tint,shin)
            for toe in (-1,1):
                model.oval((x+toe*.056,depth-.04,.086),(.066,.145,.086),"hoof",shin,8)
    if cow:
        model.taper((0,-.78,1.43),(0,-1.48,1.71),.40,.30,"hide","Head",12)
        model.oval((0,-1.56,1.71),(.36,.46,.39),"cream","Head",slope=.14)
        model.oval((0,-1.92,1.51),(.38,.23,.19),"nose","Head")
        for sign in (-1,1):
            eye(model,(sign*.307,-1.68,1.83),"Head",.075)
            model.oval((sign*.158,-2.115,1.57),(.061,.033,.041),"hide_dark","Head",8)
            model.taper((sign*.22,-1.52,1.99),(sign*.41,-1.50,2.12),.105,.062,"horn","Head")
            model.taper((sign*.38,-1.50,2.10),(sign*.53,-1.53,2.27),.065,.017,"horn","Head")
            model.taper((sign*.22,-1.38,1.90),(sign*.62,-1.27,1.86),.14,.053,"hide","Head")
            model.taper((sign*.35,-1.434,1.906),(sign*.575,-1.320,1.875),.074,.027,"inner","Head")
        model.taper((0,1.10,1.60),(0,1.48,1.27),.089,.057,"hide","Tail")
        model.taper((0,1.46,1.30),(.11,1.50,.84),.060,.041,"hide","Tail")
        model.oval((.11,1.50,.80),(.089,.075,.14),"hoof","Tail",8)
    else:
        model.oval((0,-.96,.94),(.38,.49,.36),"pig","Head")
        model.loft((0,-1.15,.90),(0,-1.55,.81),
                   ((0,.25,.19),(.75,.23,.15),(1,.205,.14)),"pig_snout","Head",12)
        for sign in (-1,1):
            eye(model,(sign*.304,-1.12,1.065),"Head",.055)
            model.oval((sign*.084,-1.553,.824),(.040,.026,.041),"pig_back","Head",8)
            model.taper((sign*.18,-.91,1.15),(sign*.32,-.82,1.46),.147,.032,"pig_back","Head")
            model.taper((sign*.207,-.969,1.21),(sign*.308,-.866,1.415),.082,.021,"pig_snout","Head")
        tail = [(0,.93,1.05)]
        for i in range(12):
            t=i*math.tau/9
            tail.append((.095*math.sin(t),1.02+i*.019,1.14+.095*math.cos(t)))
        for a,b in zip(tail,tail[1:]):
            model.taper(a,b,.036,.029,"pig_back","Tail",7)


def chicken(model):
    model.joint("Root",(0,0,0))
    model.joint("Head",(0,-.24,.71),"Root")
    model.joint("Tail",(0,.30,.70),"Root")
    model.oval((0,.02,.58),(.31,.42,.28),"buff","Root",14)
    for sign,side in ((-1,"R"),(1,"L")):
        x=sign*.133
        model.joint("Front"+side,(x,.035,.47),"Root")
        model.joint("Front"+side+"Shin",(x,-.015,.19),"Front"+side)
        model.taper((x,.035,.50),(x,-.015,.14),.071,.041,"beak","Front"+side)
        model.taper((x,-.012,.22),(x,.017,.052),.046,.029,"beak","Front"+side+"Shin")
        for toe in (-1,0,1):
            model.taper((x,.021,.056),(x+toe*.070,-.12+abs(toe)*.036,.034),
                        .022,.011,"beak","Front"+side+"Shin",7)
        model.oval((sign*.226,.079,.603),(.104,.284,.168),"feather","Root",12,-.12)
        for i in range(3):
            model.taper((sign*(.246-i*.018),.02+i*.057,.57+i*.048),
                        (sign*(.202-i*.017),.335+i*.037,.51+i*.051),
                        .062,.017,"feather_dark" if i==0 else "buff","Root")
    for i in (-1,0,1):
        model.taper((i*.07,.28,.68),(i*.135,.64-abs(i)*.05,1.01-abs(i)*.07),
                    .090,.021,"feather_dark","Tail")
    model.oval((0,-.285,.792),(.158,.186,.255),"feather","Head",slope=-.05)
    model.oval((0,-.395,.970),(.123,.147,.127),"feather","Head")
    model.taper((0,-.48,.945),(0,-.664,.916),.084,.014,"beak","Head",10)
    for side in (-1,1):
        eye(model,(side*.108,-.443,1.003),"Head",.032)
        model.oval((side*.037,-.48,.894),(.041,.061,.064),"comb","Head",9)
    for i,h in enumerate((.063,.088,.062)):
        model.oval((0,-.470+i*.066,1.079),(.036,.049,h),"comb","Head",8)


def action(rig, label, end, cow, bird):
    action = bpy.data.actions.new(label)
    action.use_fake_user = True
    action.use_frame_range = True
    action.frame_start,action.frame_end = 1,end
    action["fps"] = FPS
    action["loop"] = True
    rig.animation_data_create()
    rig.animation_data.action = action
    for index in range(9):
        frame = 1+(end-1)*index/8
        t = math.tau*index/8
        if label=="Walk":
            bob = (.018 if cow else .027 if bird else .023)*(1-math.cos(2*t))
            head = (.145 if bird else .055)*math.sin(2*t)
            tail = (.18 if cow else .11)*math.sin(t+.35)
        else:
            bob = .006*(1-math.cos(t))
            head = (.62 if cow else .53 if bird else .31)*math.sin(t/2)**4
            if bird:
                head *= .48+.52*math.sin(3*t)**2
            tail = .13*math.sin(2*t)
        for bone in rig.pose.bones:
            name = bone.name
            bone.location = (0,bob if name=="Root" else 0,0)
            rotation = (head,0,0) if name=="Head" else (0,0,tail) if name=="Tail" else (0,0,0)
            if label=="Walk" and name.startswith(("Front","Hind")):
                offset = math.pi if "R" in name else 0
                if name.startswith("Hind"):
                    offset += math.pi*.63
                phase = t+offset
                bend = .31 if cow else .40 if bird else .34
                angle = bend*math.sin(phase)
                if name.endswith("Shin"):
                    angle = -(.38 if bird else .24)*max(0,math.cos(phase))
                rotation = (angle,0,0)
            bone.rotation_euler = rotation
            bone.keyframe_insert("location",frame=frame,group=name)
            bone.keyframe_insert("rotation_euler",frame=frame,group=name)
    return action


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    scene = bpy.context.scene
    scene.render.fps=FPS
    scene.unit_settings.system="METRIC"
    materials={name:swatch(name,tint) for name,tint in SWATCHES.items()}
    bundles=[]
    for index,name in enumerate(("Cow","Pig","Chicken")):
        collection=bpy.data.collections.new("Stage3_"+name)
        scene.collection.children.link(collection)
        model=Model(name,collection,materials)
        if name=="Chicken":
            chicken(model)
        else:
            quadruped(model,name=="Cow")
        actor,rig=model.build()
        assert len(actor.data.polygons)>250 and abs(min(point.z for point in model.points))<.03
        walk=action(rig,"Walk",(33,25,17)[index],index==0,index==2)
        forage=action(rig,"Forage",(65,49,33)[index],index==0,index==2)
        rig.animation_data.action=walk
        rig["forward"]="Blender -Y, Godot +Z"
        bundles.append((name,actor,rig,walk,forage))
        x=(index-1)*4
        rig.location.x=x
        rig.select_set(False)
    scene.frame_set(1)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                area.spaces.active.shading.color_type="MATERIAL"
                area.spaces.active.region_3d.view_distance=11
                area.spaces.active.region_3d.view_location=(0,0,.9)
    bpy.context.preferences.filepaths.file_preview_type="NONE"
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"Stage3_FairLivestock.blend"))
    for name,actor,rig,walk,forage in bundles:
        bpy.ops.object.select_all(action="DESELECT")
        rig.location=(0,0,0)
        actor.select_set(True)
        rig.select_set(True)
        rig.animation_data.action=None
        for clip in (walk,forage):
            track=rig.animation_data.nla_tracks.new()
            track.name=clip.name.split(".")[0]
            track.strips.new(track.name,1,clip)
        bpy.ops.export_scene.gltf(filepath=str(ROOT/f"Stage3_{name}.glb"),
                                  use_selection=True,export_animation_mode="NLA_TRACKS")
    print("LIVESTOCK BUILD PASS",[(name,len(actor.data.polygons)) for name,actor,*_ in bundles])


if __name__=="__main__":
    main()
