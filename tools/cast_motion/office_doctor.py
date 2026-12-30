"""Office dialogue takes for export_motion.py. Reuse the approved rigid rig and elbow solver.

PEAK (https://www.destructoid.com/how-to-emote-in-peak/) describes separate
pointing and emotes. The posing/timing here is original, based on our own
Office_Doctor pose sheet and front camera: look first, follow with a hand,
hold the setup, change silhouette on the punchline, let hair settle last.
"""
import re
import wave
from math import sin, pi
from pathlib import Path

import bpy
import numpy as np
from motion import Cast, Pose, SIDES, V, I, S, blink, bell, smooth
from people import arm
from process import handles

PROJECT = Path(__file__).resolve().parents[2]
# Wrist targets from each shoulder, in metres (out, forward, up).
DOWN = (.04, .09, -.60)
HIP = (.03, .23, -.40)
CHEST = (-.23, .40, -.16)
CHIN = (-.265, .395, .12)
TEMPLE = (-.09, .25, .37)
GLASSES = (-.19, .355, .29)
PRESENT = (.21, .43, -.15)
OFFER = (-.09, .56, -.10)
PEER = (-.23, .45, .04)
PUSH = (.065, .58, .085)
STOP = (.205, .39, .235)
WIDE = (.47, .23, -.17)
POINT = (.56, .11, .09)
HIGH = (.28, .16, .51)
FIST = (.055, .31, .34)
SHRUG = (.29, .34, .11)
LOW = (-.18, .39, -.34)
SIDE = (.38, .35, .28)

# Time in frames, screen left/right wrist, head pitch/tilt/turn, torso pitch/tilt/turn, lift.
# The rig faces -Y. Its root and the physical emitter never move.
def beat(frame, right, left, head, body=(0, 0, 0), lift=0.):
    return frame, V(right), V(left), V(head), V(body), lift

REST = beat(0, DOWN, DOWN, (0, 0, 0))
TAKES = {
    "EmptyHead": [
        beat(11, TEMPLE, HIP, (4, -12, 8), (2, -4, 1)),
        beat(19, FIST, HIP, (-5, 7, 1)), beat(25, TEMPLE, HIP, (3, -10, -3)),
        beat(42, SHRUG, PRESENT, (5, 13, 5), (3, 4, 0), -.03)],
    "LockedOut": [
        beat(14, HIP, POINT, (-2, 5, 19), (1, 1, 10)),
        beat(27, DOWN, WIDE, (9, -6, 6), (3, -2, 4)),
        beat(47, DOWN, DOWN, (16, -9, -8), (6, -4, -3), -.074)],
    "WinStreak": [
        beat(6, CHEST, CHEST, (10, -5, 0), (5, 1, 0), -.058),
        beat(13, HIGH, HIGH, (-10, 3, 0), (-6, 2, 4), .099),
        beat(22, FIST, HIGH, (3, -8, -7), (4, -6, -4)),
        beat(30, HIGH, FIST, (-6, 9, 8), (-3, 5, 6), .06),
        beat(42, HIGH, FIST, (1, 5, 1), (-2, 3, 2), .025)],
    "WorldTour": [
        beat(15, PRESENT, HIP, (-8, -6, -24), (-1, -4, -10)),
        beat(33, WIDE, POINT, (-12, 2, 18), (-5, 2, 9), .045),
        beat(49, POINT, SIDE, (-6, 5, 4), (-3, 4, 5), .027)],
    "Science": [
        beat(10, HIP, FIST, (-7, 1, 8), (-3, -3, 4)),
        beat(23, HIP, OFFER, (5, 1, -6), (5, 2, -4)),
        beat(39, CHEST, STOP, (9, -6, -2), (3, -2, 0)),
        beat(47, CHEST, STOP, (-4, 0, 2))],
    "Glasses": [
        beat(10, PRESENT, HIP, (6, -3, -25), (2, -3, -8)),
        beat(22, PRESENT, PRESENT, (4, 7, 24), (2, 3, 8)),
        beat(31, CHIN, HIP, (9, 6, -6), (1, 2, 1)),
        beat(39, GLASSES, HIP, (1, -3, -7)), beat(48, GLASSES, HIP, (-6, 3, 1)),
        beat(57, FIST, DOWN, (-6, 8, 6), (-3, 4, 3))],
    "NoCoffee": [
        beat(13, HIP, PEER, (8, 4, 11), (2, 3, 6)),
        beat(24, HIP, CHIN, (-8, -3, 3), (-4, -2, -2)),
        beat(36, DOWN, OFFER, (12, 10, 12), (4, 4, 5)),
        beat(51, DOWN, LOW, (12, -9, 2), (5, 1, 1), -.06)],
    "KetchupChase": [
        beat(7, HIP, WIDE, (2, -5, 34), (3, -4, 20)),
        beat(14, STOP, SIDE, (-10, 12, 13), (-7, -6, 3), .07),
        beat(21, PUSH, HIP, (3, 7, -13), (5, 5, -12)),
        beat(28, HIP, PUSH, (0, -9, 16), (5, -5, 11)),
        beat(38, PUSH, HIP, (6, 6, -8), (4, 4, -7))],
    "Funding": [
        beat(15, LOW, DOWN, (12, -4, -12), (5, -1, 1), -.04),
        beat(27, PRESENT, OFFER, (-4, 9, 4), (2, 5, 4)),
        beat(41, OFFER, OFFER, (1, -9, -3), (8, -4, 0)),
        beat(53, OFFER, PRESENT, (3, -6, 2), (5, -4, 0))],
    "SecretDegree": [
        beat(11, CHEST, HIP, (-8, 6, 5), (-5, -2, 3), .025),
        beat(25, CHEST, HIP, (1, 5, 25), (1, 1, 5)),
        beat(39, CHIN, DOWN, (1, -8, -6), (8, -6, -5)),
        beat(47, CHIN, DOWN, (6, -6, -4), (8, -5, -5))],
    "Lunch": [
        beat(12, OFFER, DOWN, (4, 12, 1), (5, 2, -7)),
        beat(27, LOW, LOW, (13, 0, -2), (5, -3, 1)),
        beat(44, LOW, HIP, (-9, -12, 0), (-3, -5, 2), -.04)],
    "MapShrug": [
        beat(11, POINT, HIP, (-3, -4, -24), (1, -4, -11)),
        beat(23, POINT, HIP, (2, 2, 9), (1, -3, -8)),
        beat(31, HIP, HIP, (6, 2, 0), (4, 0, 0), -.036),
        beat(38, SHRUG, SHRUG, (-6, 12, 4), (-3, 3, 3), .055),
        beat(50, SHRUG, PRESENT, (2, 9, 1), (1, 3, 0))],
    "FruitOrVeg": [
        beat(13, SHRUG, LOW, (8, -8, -21), (3, -5, -5)),
        beat(27, LOW, SHRUG, (7, 9, 21), (3, 4, 7)),
        beat(37, PRESENT, PRESENT, (4, 2, -4)),
        beat(55, HIP, CHIN, (-8, -14, 10), (-1, -4, 2))],
    "Payroll": [
        beat(8, STOP, STOP, (-4, 3, -14), (-4, 1, -5)),
        beat(16, PUSH, STOP, (-2, 1, 15), (-6, 2, 6)),
        beat(24, STOP, PUSH, (0, -6, -15), (-6, -3, -6)),
        beat(42, WIDE, STOP, (3, 8, 12), (-4, 6, 5))],
    "BadFeeling": [
        beat(12, HIP, HIP, (-5, 4, 3), (-3, 0, 2)),
        beat(24, HIP, HIP, (3, 3, 16), (1, -1, 0)),
        beat(32, TEMPLE, TEMPLE, (-10, -5, -3), (-6, -3, -3), .052),
        beat(49, TEMPLE, TEMPLE, (7, -4, 1), (4, -3, 0), -.02)],
    "GoHome": [
        beat(21, WIDE, DOWN, (-11, -7, -15), (-4, -5, -8)),
        beat(31, WIDE, TEMPLE, (3, 8, 0), (3, 3, 0)),
        beat(50, DOWN, TEMPLE, (14, 10, 1), (5, 5, 2), -.045)],
    "SignalDrop": [
        beat(13, DOWN, LOW, (17, 6, 12), (6, 1, 5)),
        beat(23, LOW, LOW, (15, -4, -5), (4, -3, -2)),
        beat(27, WIDE, STOP, (-6, -8, 8), (-5, 6, -6), .08),
        beat(31, WIDE, STOP, (-4, 6, -12), (-3, -5, 5), -.014),
        beat(43, SHRUG, WIDE, (6, 9, 2), (2, -2, 2))],
    "Mustard": [
        beat(10, HIGH, HIP, (-11, -1, -15), (-3, 1, -7), .046),
        beat(23, FIST, HIP, (5, 6, 2)),
        beat(37, PRESENT, CHEST, (2, -6, -11), (2, -2, -6)),
        beat(45, PRESENT, CHEST, (6, -5, 11), (2, 0, 2))],
    "Quiet": [
        beat(7, CHIN, PUSH, (2, -5, -4), (6, -3, -1)),
        beat(20, CHIN, PUSH, (4, -4, 3), (6, -3, 1)),
        beat(37, HIP, TEMPLE, (-8, 7, 12), (-1, 5, 5)),
        beat(53, DOWN, TEMPLE, (-6, 9, 5), (0, 3, 4))],
    "Shop": [
        beat(16, WIDE, WIDE, (-6, 5, 3), (-3, 1, 2), .039),
        beat(27, WIDE, WIDE, (-3, -6, -20), (-3, -3, -8)),
        beat(38, PRESENT, DOWN, (3, 3, 21), (2, 1, 9)),
        beat(52, HIP, DOWN, (12, 9, 7), (4, 4, 2), -.05)],
    # Appraisal, achievement and result lines.
    "Inspect": [beat(11, PEER, PEER, (12, 4, -4), (5, 2, 1)),
                beat(27, PRESENT, PRESENT, (8, -7, -11), (4, -2, -3)),
                beat(39, WIDE, WIDE, (-4, 3, 3), (-3, 1, 0))],
    "Stitches": [beat(14, OFFER, PEER, (10, -4, 13), (5, 4, 6)),
                 beat(28, PEER, OFFER, (10, -10, -10), (5, -3, -4)),
                 beat(42, PEER, CHIN, (4, 12, -6))],
    "Measure": [beat(11, LOW, STOP, (7, 5, -13), (3, -2, 1)),
                beat(24, OFFER, LOW, (10, 6, 12), (3, 1, 3)),
                beat(39, LOW, STOP, (5, -9, -5), (5, -2, -4))],
    "Smell": [beat(14, CHIN, LOW, (9, 4, -5), (5, -3, -3)),
              beat(20, PUSH, WIDE, (-14, -6, 17), (-7, 5, 5), .05),
              beat(33, WIDE, HIP, (0, 6, 9), (-3, 4, 4))],
    "AlreadySeen": [beat(14, HIP, PRESENT, (3, -6, 13)),
                    beat(28, HIP, WIDE, (-3, 5, -15), (-1, 3, -2)),
                    beat(38, HIP, LOW, (6, -9, 5), (3, 1, 1))],
    "Award": [beat(10, CHEST, FIST, (-5, 6, 12), (-3, 4, 6)),
              beat(18, CHEST, HIGH, (-10, -3, 19), (-4, 6, 7), .089),
              beat(28, CHEST, SIDE, (1, -4, 2), (2, 2, 4)),
              beat(37, PRESENT, HIGH, (-6, 6, 4), (-3, 5, 5), .05)],
    "Wallet": [beat(14, PEER, DOWN, (8, -9, -13), (3, -1, -3)),
               beat(26, PUSH, HIP, (3, -7, 6), (8, -4, -4)),
               beat(40, OFFER, HIP, (8, 8, -4), (6, 4, 2))],
    "Bag": [beat(16, LOW, PRESENT, (9, 6, 18), (6, 1, 4)),
            beat(27, HIP, PUSH, (1, -8, -5), (-2, -3, -6)),
            beat(40, HIP, DOWN, (9, 4, -9), (3, 2, -2), -.03)],
    "Keys": [beat(15, FIST, LOW, (1, -5, -23), (3, -3, -6)),
             beat(30, STOP, LOW, (-5, 8, -16), (-4, 1, 3)),
             beat(46, OFFER, SHRUG, (3, -10, 1), (4, -2, 0))],
    "Fake": [beat(13, PEER, HIP, (9, 7, -12), (2, 1, -6)),
             beat(21, SIDE, HIP, (-8, -4, 6), (-4, 3, -5)),
             beat(36, WIDE, CHEST, (7, 8, -3), (4, 4, 2))],
    "Jackpot": [beat(8, LOW, LOW, (11, -6, 0), (6, 0, 0), -.05),
                beat(15, SIDE, HIGH, (-12, 8, 6), (-6, 4, 7), .093),
                beat(28, CHEST, CHEST, (9, -7, 3), (3, -4, 0)),
                beat(38, FIST, FIST, (-6, 7, -4), (-3, 4, -4), .051)],
    "Genuine": [beat(13, HIP, PEER, (10, 5, 11), (2, 3, 3)),
                beat(24, HIP, FIST, (-6, 3, 2)), beat(30, HIP, FIST, (8, 2, 1)),
                beat(36, HIP, FIST, (-4, 2, 2)), beat(42, HIP, FIST, (7, 2, 1))],
}


def voice_curve(cue):
    """Bake the existing short vocal cue into the jaw, independent of audio playback."""
    with wave.open(str(PROJECT / "assets/audio/doctor" / (cue.lower() + ".wav"))) as sound:
        assert sound.getsampwidth() == 2
        samples = np.frombuffer(sound.readframes(sound.getnframes()), "<i2").astype(float)
        step = sound.getframerate() * sound.getnchannels() // 24
    rms = np.array([np.sqrt(np.mean(samples[i:i+step]**2)) for i in range(0, len(samples), step)])
    return np.concatenate(([0.], (rms / max(1., rms.max()))**.7, [0.]))


def between(beats, t, channel):
    for a, b in zip(beats, beats[1:]):
        if t <= b[0]:
            u = smooth(a[0], b[0], t)
            return a[channel] + (b[channel] - a[channel]) * u
    return beats[-1][channel]


def pose(cast, tag, beats, t, voice):
    p = Pose(cast, t)
    end = beats[-1][0]
    live = smooth(0, 7, t) * smooth(end, end-12, t)
    bob = sin(t*pi/25) * live
    tilt = between(beats, t, 4)
    lift = between(beats, t, 5) + .012*bob
    body = p("Body", tilt, (0, 0, lift))
    look = between(beats, t+2*live, 3)
    p("Head", look + V((1.6*bob, 0, 0)))
    shut = max(blink(t, beats[1][0]+3, .72), blink(t, end-13, .88))
    p("Lens", u=(.009*live*sin(look.z*.05), 0, 0), size=(1, 1, 1-.69*shut))
    open_mouth = float(voice[min(t, len(voice)-1)])
    p("Mouth", size=(1+open_mouth*.1, 1, 1+open_mouth*1.48))
    lag = between(beats, t-2, 3) - look
    for s, side in SIDES:
        p("Hair."+side, u=(0, 0, .0014*(lag.x + lag.y*s) + .004*bob))
        target = between(beats, t-(1 if s > 0 else 0), 1 if s < 0 else 2)
        # Move the wrist around the outside of the sleeve on its way up from rest.
        if target.z < -.15:
            arc = bell(target.z, -.61, -.31, -.15)
            target.y += .10*arc
            target.x += .05*arc
        arm(p, s, side, target, body, 6*live, 4*bob)
    p("Glow", size=(1+.04*bob, 1+.04*bob, 1+lift*.65))
    if tag == "SignalDrop":
        for i in range(6):
            k = bell(t, 24+i*.4, 27+i*.4, 32+i*.6)
            if k:
                p.fxat("FX.%02d" % i, ((1 if i%2 else -1)*.43, -.33, 1.08+i*.19),
                       I, (.18*k, .009*k, .013*k))
    for n in cast.parents:
        if n.startswith("FX."):
            p.d[n] = p.fx.get(n, S(.000025))
    cast.place(p)


def build(scene, rig, destination):
    cues = re.findall(r'DoctorVoice\.(\w+), &"(\w+)"', (PROJECT/"scripts/office_lobby.gd").read_text("utf8"))
    assert len(cues) == len(TAKES) and {tag for _, tag in cues} == set(TAKES)
    cast = Cast.__new__(Cast)
    cast.r, cast.root, cast.a, cast.ground_dir = rig, "Root", {}, V((0, 0, 1))
    cast.refresh()
    actions = {}
    for cue, tag in cues:
        voice = voice_curve(cue)
        seq = TAKES[tag]
        end = seq[-1][0]+18
        beats = [REST, *seq, (end, *REST[1:])]
        action = bpy.data.actions.new("Office_Doctor_"+tag)
        action.use_fake_user = action.use_frame_range = True
        action.frame_start, action.frame_end = 1, end+1
        action.use_cyclic = False
        action["fps"], action["loop"], action["root_motion"] = 24, False, "in place"
        rig.animation_data.action = action
        prev = {}
        for t in range(end+1):
            pose(cast, tag, beats, t, voice)
            for pb in rig.pose.bones:
                if pb.name in prev and prev[pb.name].dot(pb.rotation_quaternion) < 0:
                    pb.rotation_quaternion.negate()
                prev[pb.name] = pb.rotation_quaternion.copy()
                # Static channels only need the boundaries.
                for path in ("location", "rotation_quaternion", "scale"):
                    if t in (0, end) or pb.name in ("Body","Glow","Mouth","Lens") or (
                            pb.name.startswith("FX.") and tag == "SignalDrop") or (
                            path == "location" and pb.name.startswith("Hair.")) or (
                            path == "rotation_quaternion" and pb.name.startswith(("Head","Upper.","Fore.","Hand."))):
                        pb.keyframe_insert(path, frame=t+1, group=pb.name)
        handles(action)
        actions[tag] = action
    rig["forward"], rig["fps"], rig["root_motion"] = "-Y", 24, "in place"
    rig["dialogue_actions"] = ", ".join(actions)
    rig.animation_data.action = actions["MapShrug"]
    scene.frame_end = int(actions["MapShrug"].frame_end)
    scene.frame_set(1)
    destination.parent.mkdir(exist_ok=True, parents=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(destination), compress=True)
    return actions
