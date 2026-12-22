"""A quiet, forward-facing idle for the fitting room, in glTF +Y-up space."""
import copy
from math import cos, pi, radians
from mathutils import Matrix, Quaternion
import numpy as np
from survivor_ground import hip_sampler, minimum_y, transforms_for


def turn(axis, degrees):
    return Quaternion({"X":(1,0,0),"Y":(0,1,0),"Z":(0,0,1)}[axis], radians(degrees))


def posture(breath, female):
    """Rotations relative to the bind pose, expressed about world axes."""
    # Keep pelvis, gaze and feet still. Lift the collarbones on inhalation.
    pose = {"Hips":turn("X",-1.2), "Spine":turn("X",.7),
            "Spine1":turn("X",1.2), "Spine2":turn("X",.8),
            "Neck":turn("X",1.1), "Head":turn("X",-1.1 if female else -2.1)}
    for side,s in (("Left",1),("Right",-1)):
        pose[side+"UpLeg"] = turn("Z",s*1.95) @ turn("X",-1.4) @ turn("Y",s*3.)
        pose[side+"Leg"] = turn("Z",s*1.35) @ turn("X",1.15) @ turn("Y",s*6.)
        pose[side+"Foot"] = pose[side+"ToeBase"] = turn("Y",s*8.5)
        pose[side+"Shoulder"] = turn("Z",s*((-7.4 if s>0 else -4.7)+.42*breath)) @ turn("Y",-s*5.)
        # The upper arm rests just outside the sleeve. The forearm comes
        # forward slightly and the thumb turns toward the front of the thigh.
        spread = (17.6 if female else 15.2) + (.4 if s>0 else -.3)
        for bone,abduction,flex,twist in (
                ("Arm",spread,-1.3,-22.),
                ("ForeArm", (5.4 if female else 2.3)+(.4 if s<0 else 0.), 16.5 if s>0 else 15.,-4.),
                ("Hand", -.5, 6., 14.)):
            pose[side+bone] = (turn("X",-flex) @ turn("Z",s*(abduction-90.))
                               @ turn("X",twist*s))
    return pose


def calm_tracks(source, clip, sex):
    """Retain all time samples and local offsets, changing only the idle clip."""
    skin = source.doc["skins"][0]
    ids = skin["joints"]
    name = {k:source.doc["nodes"][k]["name"].split(":")[-1] for k in ids}
    parent = {c:k for k in ids for c in source.doc["nodes"][k].get("children",[])}
    inverse = source.array(skin["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1)
    bind = {k:Matrix(m).to_quaternion().inverted() for k,m in zip(ids,inverse)}
    root = clip["samplers"][hip_sampler(source,clip)]
    time = source.array(root["input"]).ravel()
    # Edit an independent in-memory copy so the approved phase-one rig and all
    # other animations stay byte-for-byte intact, including shared accessors.
    src = copy.copy(source)
    src.blob = bytearray(source.blob)
    tracks = {}
    active = posture(0.,sex=="female")
    for channel in clip["channels"]:
        if channel["target"]["path"] != "rotation":
            continue
        k = channel["target"]["node"]
        slot = clip["samplers"][channel["sampler"]]
        if name[k] not in active:
            continue
        if not np.array_equal(time,src.array(slot["input"]).ravel()):
            raise ValueError("Unexpected key times for "+name[k])
        tracks[k] = slot["output"]
    hips = src.array(root["output"])
    hips[:] = np.linalg.inv(inverse[0])[:3,3]
    breathing = []
    for i,t in enumerate(time):
        phase = 4.*pi*float(t)/float(time[-1])
        # Two gentle breaths per cycle with a slightly longer exhalation.
        breath = .5-.5*cos(phase+.22*(1.-cos(phase)))
        breathing.append(breath)
        pose = posture(breath,sex=="female")
        world = {k:pose[name[k]] @ bind[k] for k in tracks}
        for k,out in tracks.items():
            q = world[k] if k not in parent else world[parent[k]].inverted() @ world[k]
            data = src.array(out)
            quat = np.array([*q.normalized()[1:],q.normalized()[0]])
            if i and data[i-1] @ quat < 0.:
                quat *= -1.
            data[i] = quat
    prim = src.doc["meshes"][0]["primitives"][0]
    p,j,w = [src.array(prim["attributes"][key]) for key in ("POSITION","JOINTS_0","WEIGHTS_0")]
    use = p[:,1] < .20
    rest = transforms_for(src,clip)[0]
    sole = minimum_y(p[use],j[use],w[use],rest[None])
    hips[:,1] += .001-sole[0]
    result = {idx:src.array(idx) for idx in [root["output"],*tracks.values()]}
    # Opposite chest and neck offsets keep the eyes level without relying
    # on separately compressed, near-cancelling rotation curves.
    for channel in clip["channels"]:
        k = channel["target"]["node"]
        if channel["target"]["path"]!="translation" or name[k] not in ("Spine2","Neck"):
            continue
        slot = clip["samplers"][channel["sampler"]]
        sign = 1. if name[k]=="Spine2" else -1.
        lift = np.array([0.,.0018,.0032])*sign
        local = np.asarray(world[parent[k]].to_matrix()).T @ lift
        slot["input"] = root["input"]
        result[slot["output"]] = src.array(slot["output"])[0]+np.outer(breathing, local)
    return result, rest


def arm_clearance(p, joints, weights, rest):
    """Map a lateral adjustment back to bind space through each skin matrix.

    The shoulder stays attached and the sleeve, wrist, hand and gloves share
    one offset at the same height. Values are normalised to 15 cm at the hip.
    """
    out = np.zeros_like(p)
    use = (abs(p[:,0])>.22) & (p[:,1]>1.29)
    if not use.any():
        return out
    m = np.einsum("ij,ijkl->ikl",weights[use],rest[joints[use],:3,:3])
    span = np.clip((abs(p[use,0])-.22)/.245,0.,1.)
    strength = span*span*(3.-2.*span)
    length = np.clip((abs(p[use,0])-.19)/.49,0.,1.)
    # Fingers that follow their bones curl in past the wrist. Open them out with the arm.
    reach = np.clip((abs(p[use,0])-.70)/.14,0.,1.)
    shift = np.sign(p[use,0])*(.15*strength*(.49+.51*length)+.04*reach*reach*(3.-2.*reach))
    out[use] = np.linalg.inv(m)[:,:,0]*shift[:,None]
    return out

