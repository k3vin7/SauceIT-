"""Blender 5.2 --background --factory-startup --python Stage2_RescueCrew_build.py"""
from pathlib import Path
import math
import runpy
import sys
import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parent


def destination(profile):
    return OUT / ("Stage2_RescueCrew_" + profile)


def dress(g):
    # Reuse the approved face, mouth controls and skeleton, replacing every civilian garment.
    parts = g["parts"]
    for obj in parts[:]:
        joint = obj.vertex_groups[0].name
        if joint.startswith(("Head", "Mouth", "Eye.", "Pupil.", "Brow.")):
            if joint == "Head":
                for v in obj.data.vertices:
                    if v.co.y > .16:
                        v.co.y = .16 + (v.co.y - .16) * .55
                    if v.co.z > 2.06:
                        v.co.z = 2.06 + (v.co.z - 2.06) * .60
            continue
        parts.remove(obj)
        bpy.data.objects.remove(obj, do_unlink=True)
    leader = g["PROFILE"] == "Woman"
    colors = dict(Shell="f5e6c3" if leader else "da2825", Kevlar="283142",
                  Panel="404e60", Rubber="141923", Flash="dcf339", Tape="ecf3de",
                  Alloy="97a9ba", Tank="e6a12a", Patch="bf2e22")
    g["palette"].update({key:g["material"](key, value) for key,value in colors.items()})
    rings, oval, limb = g["rings"], g["oval"], g["limb"]

    def tube(name, x, y, rows, mat, joint="Body", count=12):
        return g["loft"](name,[g["ellipse"](z,w,d,y,count,x) for z,w,d in rows],mat,joint)

    def block(name, xyz, size, mat, joint="Body", tilt=0):
        x,y,z = xyz
        w,d,h = (v*.5 for v in size)
        loop = [(-.8,-1),(.8,-1),(1,-.8),(1,.8),(.8,1),(-.8,1),(-1,.8),(-1,-.8)]
        return g["loft"](name,[[(x+a*w+dz*tilt,y+b*d,z+dz) for a,b in loop]
                              for dz in (-h,h)],mat,joint)

    def flash(x,y,z,w,d,joint):
        tube("Lime trim",x,y,[(z-.047,w,d),(z+.047,w,d)],"Flash",joint)
        tube("Reflector",x,y,[(z-.016,w+.003,d+.003),(z+.016,w+.003,d+.003)],"Tape",joint)

    rings("Bunker coat",[(.808,.383,.261,0),(.853,.406,.273,0),(1.04,.366,.242,0),
        (1.28,.39,.26,0),(1.45,.427,.25,0),(1.53,.353,.213,0),(1.58,.258,.192,0)],"Kevlar","Body",16)
    flash(0,0,.9,.422,.29,"Body")
    flash(0,0,1.346,.423,.27,"Body")
    tube("Utility belt",0,0,[(1.02,.389,.26),(1.11,.386,.26)],"Rubber")
    block("Buckle",(0,-.27,1.065),(.16,.046,.074),"Alloy")
    block("Storm flap",(0,-.255,1.306),(.065,.049,.39),"Panel")
    tube("Hood",0,.039,[(1.51,.257,.211),(1.7,.255,.23),(1.84,.229,.191)],"Rubber","Head")
    tube("Nape guard",0,.148,[(1.62,.19,.105),(1.78,.237,.144),
                               (1.97,.235,.142),(2.055,.206,.13)],"Kevlar","Head")
    tube("Standing collar",0,0,[(1.492,.298,.248),(1.65,.287,.241)],"Panel")
    # Swept brim projects farther down the nape than over the eyes.
    rings("Rescue shell",[(2.006,.302,.303,0),(2.16,.321,.321,.009),(2.28,.27,.269,.021),
        (2.364,.147,.15,.03),(2.373,.066,.07,.03)],"Shell","Head",16)
    for base,mat,width in [(2.029,"Rubber",.36),(2.055,"Shell",.363)]:
        loops = []
        for dz in [0,.034]:
            loops.append([(x,y,z-.39*max(0,y)) for x,y,z in g["ellipse"](base+dz,width,.411,.048,16)])
        g["loft"]("Swept brim",loops,mat,"Head")
    tube("Helmet tape",0,.008,[(2.114,.325,.327),(2.16,.325,.326)],"Flash","Head",16)
    oval("Crown rib",(0,.012,2.25),(.053,.273,.163),"Shell","Head")
    block("Shield",(0,-.319,2.189),(.182,.05,.187),"Rubber","Head")
    block("Crest",(0,-.347,2.19),(.136,.022,.133),"Tank","Head")
    for size in [(.095,.02,.033),(.033,.02,.095)]:
        block("Cross",(0,-.363,2.19),size,"Patch","Head")
    # Backplate, breathing cylinder, shoulder webbing and valve.
    block("Pack",(0,.289,1.283),(.475,.162,.575),"Rubber")
    tube("Air bottle",0,.422,[(.933,.075,.075),(.99,.147,.14),(1.49,.147,.14),
                              (1.56,.119,.11),(1.59,.055,.05)],"Tank")
    for z in [1.097,1.418]:
        tube("Retainer",0,.422,[(z-.037,.156,.148),(z+.037,.156,.148)],"Rubber")
    block("Valve",(0,.422,.921),(.154,.152,.079),"Alloy")
    for side,s in [("L",1),("R",-1)]:
        upper,fore,hand,thigh,shin,foot = [k+"."+side for k in ("Upper","Fore","Hand","Thigh","Shin","Foot")]
        block("Harness",(s*.238,-.205,1.323),(.085,.098,.461),"Rubber",tilt=s*.22)
        block("Shoulder strap",(s*.28,.015,1.512),(.09,.5,.07),"Rubber")
        block("Hip pocket",(s*.324,-.151,1.025),(.16,.158,.211),"Panel")
        block("Snap",(s*.325,-.229,1.072),(.144,.032,.055),"Rubber")
        block("Neck guard",(s*.226,.109,1.842),(.104,.286,.427),"Kevlar","Head")
        oval("Ear seal",(s*.26,-.01,1.956),(.063,.119,.15),"Rubber","Head")
        oval("Pivot",(s*.308,-.022,1.976),(.024,.059,.061),"Alloy","Head")
        block("Chin strap",(s*.201,-.102,1.816),(.052,.073,.235),"Rubber","Head",s*.48)
        limb("Sleeve",[(z,w,w,s*x,0,b) for z,w,x,b in [
            (.887,.116,.59,1),(.986,.14,.58,1),(1.107,.153,.556,.94),(1.16,.151,.548,.5),
            (1.23,.162,.519,.06),(1.382,.173,.452,0),(1.487,.149,.402,0),(1.526,.087,.381,0)]],
            "Kevlar",upper,fore)
        oval("Shoulder",(s*.402,0,1.426),(.172,.169,.133),"Panel",upper)
        flash(s*.481,0,1.317,.203,.186,upper)
        flash(s*.577,0,1.012,.164,.158,fore)
        tube("Gauntlet",s*.588,0,[(.863,.115,.115),(.966,.146,.139)],"Rubber",fore)
        oval("Glove",(s*.59,-.02,.842),(.115,.104,.114),"Rubber",hand)
        oval("Thumb",(s*.508,-.081,.875),(.065,.06,.073),"Panel",hand)
        limb("Overtrousers",[(z,w,w*1.08,s*x,.008,b) for z,w,x,b in [
            (.21,.148,.242,1),(.423,.173,.226,.99),(.526,.163,.22,.53),(.636,.178,.214,.02),
            (.865,.191,.205,0),(.975,.165,.201,0)]],"Kevlar",thigh,shin)
        oval("Knee pad",(s*.22,-.151,.501),(.128,.066,.109),"Panel",shin)
        flash(s*.233,.008,.363,.184,.199,shin)
        tube("Boot",s*.244,0,[(.108,.145,.163),(.293,.16,.168)],"Rubber",shin)
        tube("Sole",s*.245,-.079,[(.0,.154,.247),(.052,.163,.252)],"Rubber",foot)
        tube("Toe cap",s*.245,-.077,[(.045,.161,.249),(.123,.151,.218),(.176,.128,.156)],"Panel",foot)
    block("Radio",(-.21,-.271,1.384),(.142,.088,.184),"Rubber")
    block("Radio light",(-.21,-.318,1.42),(.094,.018,.035),"Flash")
    block("Aerial",(-.261,-.27,1.522),(.022,.026,.113),"Rubber")

def actions(g):
    rig = g["rig"]
    guide = g["action"]("Guide",32,True)
    for f, angle in [(0,-56),(8,-99),(17,-66),(24,-96),(32,-56)]:
        g["pose"](f,expression="gasp",Body=(4,0,-8),Head=(-5,0,17),
                  **{"Upper.L":(angle,-42,0),"Fore.L":(-27,0,0),
                     "Upper.R":(-31,48,0),"Fore.R":(-45,0,0)})
    # Solve both arm chains around a fixed two-handed grip, in armature coordinates.
    hold = g["action"]("Brace",32,True)
    for f, lean in [(0,8),(16,10),(32,8)]:
        g["pose"](f,expression="aim",Body=(lean,0,0),Head=(-lean,0,0))
        bpy.context.view_layer.update()
        for side,sign,reach in [("L",1,.735),("R",-1,.482)]:
            upper,fore,hand = [rig.pose.bones[k+"."+side] for k in ("Upper","Fore","Hand")]
            a = upper.head.copy()
            goal = Vector((-.16+sign*.064,-reach,1.555+reach*.07))
            d = (goal-a).normalized()
            r = min((goal-a).length,upper.length+fore.length+hand.length*.38)
            pole = Vector((sign,-.12,-1))
            pole = (pole-d*pole.dot(d)).normalized()
            u,v = upper.length,fore.length+hand.length*.4
            k = (u*u+r*r-v*v)/(2*r)
            elbow = a+d*k+pole*math.sqrt(max(0,u*u-k*k))
            for bone,direction in [(upper,elbow-a),(fore,goal-elbow)]:
                m = bone.matrix.copy()
                bone.matrix = (bone.tail-bone.head).rotation_difference(direction).to_matrix().to_4x4() @ m
                bone.location = (0,0,0)
                bone.keyframe_insert(data_path="rotation_quaternion",frame=f)
                bpy.context.view_layer.update()
    return guide if g["PROFILE"]=="Woman" else hold


if __name__ == "__main__":
    for profile in ("Man","Woman"):
        sys.argv = [__file__, "--", profile, "1"]
        runpy.run_path(str(OUT.parent/"Stage2_FestivalGuest"/"Stage2_FestivalGuest_build.py"),
                       init_globals={"uniform_builder":sys.modules[__name__]})
