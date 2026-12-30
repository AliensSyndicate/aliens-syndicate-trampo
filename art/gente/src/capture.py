"""Reads the Mixamo files into one table of joint turns, in the game's axes (Y up, facing +Z):
  blender --background --python capture.py
Input is art/gente/mixamo (not in git, see .gitignore). Output is mocap.pickle beside them."""
import os, pickle
import bpy
import numpy as np

FOLDER = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mixamo")
BONES = dict(hips="Hips", spine="Spine", chest="Spine2", head="Head", armL="LeftArm", foreL="LeftForeArm", handL="LeftHand",
             armR="RightArm", foreR="RightForeArm", handR="RightHand", thighL="LeftUpLeg", shinL="LeftLeg", footL="LeftFoot",
             thighR="RightUpLeg", shinR="RightLeg", footR="RightFoot")
ENDS = dict(handL="LeftHandMiddle1", handR="RightHandMiddle1", footL="LeftToeBase", footR="RightToeBase", head="HeadTop_End")
# Blender is Z up and the model faces -Y.
AXES = np.array([[1.0, 0, 0], [0, 0, 1], [0, -1, 0]])

def rotation(m):
    u, _, v = np.linalg.svd(np.array(m)[:3, :3])
    return u @ v

def read(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    names = {b.name.split(":")[-1]: b.name for b in arm.data.bones}
    world = np.array(arm.matrix_world)
    scale = np.linalg.norm(world[:3, 0])
    turn_world = rotation(world)
    point = lambda local: AXES @ (world[:3, :3] @ np.array(local) + world[:3, 3])
    rest, joints = {}, {}
    for ours, theirs in BONES.items():
        bone = arm.data.bones[names[theirs]]
        rest[ours] = AXES @ turn_world @ rotation(bone.matrix_local)
        joints[ours] = point(bone.head_local)
    for ours, theirs in ENDS.items():
        joints["end:" + ours] = point(arm.data.bones[names[theirs]].head_local)
    start, end = (int(round(v)) for v in arm.animation_data.action.frame_range)
    rate = bpy.context.scene.render.fps
    turns, hips = [], []
    for frame in range(start, end + 1):
        bpy.context.scene.frame_set(frame)
        row = []
        for ours, theirs in BONES.items():
            posed = arm.pose.bones[names[theirs]]
            row.append(AXES @ turn_world @ rotation(posed.matrix) @ rest[ours].T)
        turns.append(row)
        hips.append(point(arm.pose.bones[names["Hips"]].head))
    return dict(rate=rate, rest=joints, turns=np.array(turns, dtype=np.float32), hips=np.array(hips, dtype=np.float32))

out = {}
for name in sorted(os.listdir(FOLDER)):
    if name.endswith(".fbx"):
        out[name[:-4]] = read(os.path.join(FOLDER, name))
with open(os.path.join(FOLDER, "mocap.pickle"), "wb") as f:
    pickle.dump(dict(bones=list(BONES), clips=out), f)
some = out["idle"]["rest"]
print("CLIPS", len(out))
print("REST", {k: np.round(some[k], 2).tolist() for k in ("hips", "armL", "handL", "footL", "end:footL")})
for k in ("walking", "running", "idle", "entering-car"):
    c = out[k]
    print("SAMPLE", k, len(c["turns"]), c["rate"], np.round(c["hips"][0], 2), np.round(c["hips"][-1], 2))
