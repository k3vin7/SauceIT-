"""Extract the approved Cast_Motion Blender actions, in armature space.

Use Blender --background. Only the authoring machine needs the review folder.
Nothing here edits the project models or writes to the user's Blender sessions.
The Godot bake step converts deformation to the actual imported local rest axes.
"""
import sys
from pathlib import Path
import json
import array
from math import pi
import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[3]
ART = ROOT / 'outputs' / 'Cast_Motion'
OUT = ROOT / 'outputs' / 'Cast_Integration' / 'raw'
sys.path.insert(0, str(ART / 'source'))
sys.path.insert(0, str(Path(__file__).resolve().parent))
from event_list import EVENTS, event_path
from roster import ROSTER

BASIS = Matrix.Rotation(-pi / 2, 4, 'X')
INVERSE = BASIS.inverted()
STANDALONE = ('Street_Fry', 'Toma_Spitter', 'Toma_Caprese', 'Office_Doctor')
SHARED = 'Guest_'
IDENTITY = Matrix.Identity(4)
PLAZA = {
    'Vendor2': [('PlazaThrow', 'Vendor2')],
    'Woman3': [('PlazaFollow', 'Woman3')],
    'Man1': [('PlazaHit', 'Man1'), ('PlazaThrow', 'Vendor2')],
    'Girl3': [('PlazaHit', 'Man1')],
}


def resource(n):
    ref = ROSTER[n]['ref']
    if n in STANDALONE or n.endswith('Roll') or n == 'Toma_Ball':
        return ''
    if n.startswith('TX_'):
        folder = 'Stage3_FlutterBurger' if n.startswith('TX_Fl') else ref.removesuffix('_v3')
        return f'enemies/{folder}/{n[3:]}.scn'
    if ref.startswith('Runner'):
        return f'players/SquadRig/{ref}.glb'
    if n.startswith('Toma_'):
        folder = ref if n == 'Toma_King' else 'Stage2_TomatoEnemies'
        return f'enemies/{folder}/{ref}.glb'
    if n == 'Street_Burger':
        return 'enemies/hamburger_monster/hamburger_monster.glb'
    if n == 'Street_Toast':
        return f'enemies/{ref}/{ref}.scn'
    if ref == 'Stage3_FairLivestock':
        return 'characters/Stage3_FairLivestock/Stage3_' + ROSTER[n]['species'] + '.glb'
    folder = 'Stage2_RescueCrew' if ref.startswith('Stage2_RescueCrew') else 'Stage2_FestivalGuest'
    if ref == 'Stage2_Ines':
        folder = ref
    return f'characters/{folder}/{ref}.glb'


def open_scene(path):
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.preferences.filepaths.file_preview_type = 'NONE'
    return bpy.context.scene


def matrix_floats(m):
    for col in m.col:
        yield from col[:3]


def point(v):
    return [v.x, v.z, -v.y]


def use_bone(n):
    return not n.startswith('Stage.') or n == 'Stage.Juice' or n.startswith('Stage.Drop.')


def joint_names(ob, v):
    if ob.parent_type == 'BONE':
        return [(ob.parent_bone, 1.)]
    return [(ob.vertex_groups[a.group].name, a.weight) for a in v.groups if a.weight > .00001]


def weighted_groups(ob, v, indices):
    skin = [(indices[k], w) for k,w in joint_names(ob, v) if k in indices]
    skin.sort(key=lambda pair: -pair[1])
    total = sum(w for _,w in skin[:4])
    assert total > .99, (ob.name, v.index, total)
    entries = [(i,w/total) for i,w in skin[:4]]
    entries.extend([(0,0.)] * (4-len(entries)))
    return [i for i,_ in entries] + [w for _,w in entries]


def retouch(id, style, ob, indices):
    # Only replace influenced islands. Preserve imported UVs, pigments, normals,
    # collision meshes, garment masks and all other bind weights.
    if style in ('grunt','ripe','brute','barrel') and ob.name == 'Skin':
        controls = ('Brow.', 'Orbit.', 'Focus.', 'Lid')
    elif style == 'boss' and ob.name == 'SkinPart_Torso':
        controls = ('Brow.', 'Orbit.', 'Focus.')
    elif style == 'player' and ob.name == 'Body':
        controls = ('Brow.', 'Oral', 'Pendant', 'Nose')
    elif style == 'herd' and ob.name.endswith('Mesh'):
        controls = ('Blink.', 'Wing.', 'Wattle.', 'Chest','Muzzle','Ear.', 'Swish','Comb','Bill')
    elif style == 'corn' and ob.name == 'PopLote':
        controls = ('Orbit.', 'Tongue')
    else:
        return []
    return [(*point(v.co), *weighted_groups(ob, v, indices)) for v in ob.data.vertices
            if any(k.startswith(controls) for k,_ in joint_names(ob,v))]


def mesh_layer(n, ob):
    if ob.hide_render or ob.name == 'Studio':
        return None
    base = ob.name.split('.')[0]
    if n.startswith(SHARED):
        # The game already owns throwables, mugs, seats and nozzle contact.
        return 'accent' if base in ('Pulp', 'Spray') else None
    if base == 'FX':
        return 'accent'
    if n == 'Office_Doctor' and base in ('Emitter', 'Corner'):
        # The physical projector in the movable lobby furniture takes paint.
        return None
    if n in STANDALONE:
        return 'body'
    if n == 'Street_Toast' and (base == 'Glint' or '_Eye_' in ob.name):
        return 'prop'
    if ROSTER[n]['style'] == 'person' and base not in ('GuestBody', 'Bench', 'BeerMug', 'FireHelmet', 'Seat', 'Frame', 'Piping', 'Seat foot'):
        return 'prop'
    return None


def triangles(buf, ob, rig, ids, dg):
    # Export small accessory meshes in one vertex-colour batch per layer.
    # Evaluate the bevel, keep the undeformed positions for skinning.
    ev = ob.evaluated_get(dg)
    mesh = ev.data
    mesh.calc_loop_triangles()
    w = rig.matrix_world.inverted() @ ev.matrix_world
    normal = w.to_3x3().inverted().transposed()
    positions = [point(w @ v.co) for v in mesh.vertices]
    weights = [weighted_groups(ob, v, ids) for v in mesh.vertices]
    colors = [list(slot.material.diffuse_color[:3]) for slot in ob.material_slots]
    for tri in mesh.loop_triangles:
        color = colors[tri.material_index]
        for j in (0,2,1):
            vi = tri.vertices[j]
            norm = mesh.corner_normals[tri.loops[j]].vector if tri.use_smooth else tri.normal
            buf.extend((*positions[vi], *point((normal @ norm).normalized()), *color, *weights[vi]))


class Package:
    def __init__(self, name, source, rig, style):
        self.n = name
        self.floats = array.array('f')
        self.joints = [b.name for b in rig.data.bones if use_bone(b.name)]
        self.indices = {n:i for i,n in enumerate(self.joints)}
        bones = []
        for k in self.joints:
            bone = rig.data.bones[k]
            parent = bone.parent.name if bone.parent and bone.parent.name in self.indices else ''
            if not parent and k != 'Root' and k.startswith('Stage.'):
                parent = 'Root'
            bones.append([k,parent,*point(bone.head_local)])
        self.meta = dict(model=source, style=style, joints=bones, clips={}, layers={}, skins={})

    def add(self, values):
        start = len(self.floats)
        self.floats.extend(values)
        return [start, len(self.floats)-start]

    def geometry(self, rig):
        layers = {}
        rig.data.pose_position = 'REST'
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        for ob in sorted(rig.children, key=lambda ob: ob.name):
            if ob.type != 'MESH':
                continue
            if not self.n.startswith(SHARED):
                verts = retouch(self.n, self.meta['style'], ob, self.indices)
                if verts:
                    self.meta['skins'][ob.name] = self.add(x for row in verts for x in row)
            group = mesh_layer(self.n, ob)
            if group:
                triangles(layers.setdefault(group,array.array('f')), ob, rig, self.indices, dg)
        for name,values in layers.items():
            self.meta['layers'][name] = self.add(values)
        rig.data.pose_position = 'POSE'
        bpy.context.view_layer.update()

    def sample(self, scene, rig, label, action, subdivisions=1, frames=None):
        rig.animation_data.action = action
        if frames is None:
            frames = round(action.frame_end)-1
        count = frames*subdivisions + 1
        offset = len(self.floats)
        # Blender rest axes differ even where joint centres are identical.
        # Record the evaluated pose (including the burger's live IK constraints).
        bones = [(rig.pose.bones[k], rig.data.bones[k].matrix_local.inverted() @ INVERSE)
                 for k in self.joints]
        for i in range(count):
            scene.frame_set(1+i//subdivisions, subframe=(i%subdivisions)/subdivisions)
            for pb,inv in bones:
                self.floats.extend(matrix_floats(BASIS @ pb.matrix @ inv))
        self.meta['clips'][label] = [offset, count, subdivisions*24, bool(action.use_cyclic)]

    def plaza(self, scene, rig, label):
        # The square's two existing throws have different participants.
        # Move the pivots to each actor's face rather than replacing the cast.
        offset = len(self.floats)
        joints = []
        for k, parent, x, y, z in self.meta['joints']:
            pb = rig.pose.bones[k]
            shift = Matrix.Translation(Vector((x, -z, y)) - pb.bone.head_local)
            joints.append((k, parent, pb, pb.bone.matrix_local.inverted(), shift, shift.inverted()))
        for frame in range(1, 73):
            scene.frame_set(frame)
            source, target = {'': IDENTITY}, {'': IDENTITY}
            for k, parent, pb, inverse, shift, back in joints:
                source[k] = pb.matrix @ inverse
                local = source[parent].inverted() @ source[k]
                target[k] = target[parent] @ shift @ local @ back
                self.floats.extend(matrix_floats(BASIS @ target[k] @ INVERSE))
        self.meta['clips'][label] = [offset, 72, 24, False]

    def save(self):
        assert self.floats.itemsize == 4 and sys.byteorder=='little'
        with (OUT/(self.n+'.bin')).open('wb') as f:
            self.floats.tofile(f)
        (OUT/(self.n+'.json')).write_text(json.dumps(self.meta,indent=1,ensure_ascii=False),'utf8')
        print('EXTRACT',self.n, len(self.joints),list(self.meta['clips']),list(self.meta['skins']),list(self.meta['layers']),flush=True)


def actor(n):
    shared = n.startswith(SHARED)
    suffix = n.removeprefix(SHARED)
    ref = EVENTS[suffix]['source'] if shared else n
    scene = open_scene(event_path(suffix) if shared else ART/'models'/n/(n+'.blend'))
    r = next(o for o in scene.objects if o.type=='ARMATURE')
    pkg = Package(n,resource(ref),r,ROSTER[ref]['style'])
    if not shared:
        primary = r.animation_data.action
        if pkg.meta['style'] == 'roll':
            samples = []
            for j in range(49):
                scene.frame_set(j + 1)
                samples.extend(float(r['pressure_%d' % i]) for i in range(3))
            assert max(samples) > .95
            pkg.meta['pressure'] = samples
        pkg.sample(scene,r,'Act',primary,2 if n.startswith(('Toma_', 'P', 'Street_')) else 1)
        pkg.sample(scene,r,'Idle',bpy.data.actions[n+'_Idle'])
        if n == 'Office_Doctor':
            import office_doctor
            target = ART.parent / n / (n + '.blend')
            for tag, clip in office_doctor.build(scene, r, target).items():
                pkg.sample(scene, r, tag, clip)
        if pkg.meta['style']=='player':
            pkg.sample(scene,r,'Stride',bpy.data.actions[n+'_Stride'],4)
        if bpy.data.objects.get('Seat'):
            seat = bpy.data.objects['Seat']
            pkg.meta['seat'] = max((seat.matrix_world @ v.co).z for v in seat.data.vertices)
    else:
        for ac in sorted(bpy.data.actions, key=lambda a: a.name):
            if ac.name.startswith(suffix+'_'):
                pkg.sample(scene,r,ac.name.removeprefix(suffix+'_'),ac)
    pkg.geometry(r)
    if shared and suffix in PLAZA:
        scene = open_scene(ART / 'plaza' / 'Plaza.blend')
        for label, key in PLAZA[suffix]:
            pkg.plaza(scene, bpy.data.objects['Plaza   ' + key], label)
    if n in ('Fair_05','Fair_08'):
        scene=open_scene(ART/'supper'/'Supper.blend')
        r=bpy.data.objects['Supper   '+('Cook' if n=='Fair_05' else 'Child')]
        pkg.sample(scene,r,'Serve',r.animation_data.action,1,71)
    if pkg.meta['style']=='player':
        # The aim rig stays with Godot. Read the actual squeeze curve from each
        # first-person file and apply its deformation about the live gun socket.
        scene=open_scene(ART/'cameras'/(n+'_Camera')/(n+'_Camera.blend'))
        pressure=next(key.key_blocks['Finger pressure'] for key in bpy.data.shape_keys
                      if 'Finger pressure' in key.key_blocks)
        samples=[]
        for j in range(49):
            scene.frame_set(j+1)
            samples.append(pressure.value)
        pkg.meta['pressure']=samples
    pkg.save()
    if n == 'Office_Doctor':
        check = open_scene(target)
        assert check.frame_current == 1 and check.render.fps == 24
        assert len([o for o in check.objects if o.type == 'ARMATURE']) == 1
        for tag in office_doctor.TAKES:
            ac = bpy.data.actions[n+'_'+tag]
            assert ac.use_fake_user and not ac.use_cyclic and ac.frame_end > 1


def main(args):
    OUT.mkdir(exist_ok=True,parents=True)
    ids=list(ROSTER)+[SHARED+k for k in EVENTS]
    for n in ids:
        if not (n in args or 'all' in args or n in ROSTER and ROSTER[n]['group'] in args
                or n.startswith(SHARED) and 'shared' in args):
            continue
        if '--skip' in args and (OUT/(n+'.json')).is_file():
            continue
        actor(n)
    print('CAST_EXTRACT_OK',flush=True)


if __name__ == '__main__':
    main(sys.argv[sys.argv.index('--')+1:])
