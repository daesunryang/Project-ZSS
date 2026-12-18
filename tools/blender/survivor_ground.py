"""Sample the original local tracks at the hip keys and align the fitted shoes."""
import numpy as np
from mathutils import Quaternion

# World-space clearance at contact. Never pin a running flight phase.
CLEARANCE = .001
CONTACT_ROLES = {"idle", "walk", "crouch_walk", "pickup", "prone", "lie",
                 "crawl", "zombie_idle", "zombie_walk", "zombie_lie", "zombie_crawl"}


def transforms_for(src, clip):
    """Gather one matrix per joint at each hip key, including constant tracks."""
    doc = src.doc
    skin = doc["skins"][0]
    ids = skin["joints"]
    bind = src.array(skin["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1)
    samplers = clip["samplers"]
    time = src.array(samplers[hip_sampler(src, clip)]["input"]).ravel()
    local = np.tile(np.eye(4), (len(time),len(ids),1,1))
    # Zombie clips omit constant translations, so start at the node rest pose.
    for joint in ids:
        node = doc["nodes"][joint]
        local[:,joint,:3,3] = node.get("translation",[0,0,0])
        q = node.get("rotation",[0,0,0,1])
        local[:,joint,:3,:3] = np.array(Quaternion((q[3],*q[:3])).to_matrix())
    for channel in clip["channels"]:
        joint = channel["target"]["node"]
        path = channel["target"]["path"]
        sampler = samplers[channel["sampler"]]
        value = src.array(sampler["output"])
        times = src.array(sampler["input"]).ravel()
        if not np.array_equal(times,time):
            if not np.allclose(value[0], value[-1], atol=1e-5) and path == "rotation":
                raise ValueError(f"Unexpected rotation key reduction in {clip['name']}")
            value = np.column_stack([np.interp(time,times,v) for v in value.T])
        if path == "translation":
            local[:,joint,:3,3] = value
        elif path == "rotation":
            local[:,joint,:3,:3] = [np.array(Quaternion((q[3],*q[:3])).normalized().to_matrix()) for q in value]
        elif path == "scale" and abs(value-1.).max() > .0001:
            raise ValueError("Unexpected animated scale")
    # The original skin lists parents before children.
    for joint in ids:
        for child in doc["nodes"][joint].get("children",[]):
            local[:,child] = local[:,joint] @ local[:,child]
    return local[:,ids] @ bind


def minimum_y(vertices, joints, weights, matrices):
    """Use the complete skin near the ground, excluding no contact vertices."""
    points = np.column_stack((vertices,np.ones(len(vertices))))
    result = []
    for pose in matrices:
        height = np.zeros(len(points))
        for i in range(4):
            height += weights[:,i]*np.einsum("ij,ij->i",points,pose[joints[:,i],1,:])
        result.append(height.min())
    return np.array(result)


def hip_sampler(src, clip):
    target = {"node":src.doc["skins"][0]["joints"][0],"path":"translation"}
    return next(c["sampler"] for c in clip["channels"] if c["target"] == target)


def grounded_hips(src, clip, vertices, joints, weights):
    """Correct only the root height, preserving rotations and horizontal motion."""
    matrices = transforms_for(src,clip)
    upright = clip["name"] in {"idle","walk","run","crouch_walk","zombie_walk","zombie_run"}
    use = vertices[:,1] < .35 if upright else np.ones(len(vertices),dtype=bool)
    floor = minimum_y(vertices[use],joints[use],weights[use],matrices)
    delta = CLEARANCE-floor
    if clip["name"] not in CONTACT_ROLES:
        delta = np.maximum(0.,delta)
    track = clip["samplers"][hip_sampler(src, clip)]["output"]
    hips = src.array(track).copy()
    hips[:,1] += delta
    return track, hips

