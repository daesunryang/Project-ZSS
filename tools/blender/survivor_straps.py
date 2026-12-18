"""Bake a small, reversible fabric correction underneath the loaded shoulder pads."""
import numpy as np
from mathutils.bvhtree import BVHTree
from survivor_ground import transforms_for
from survivor_rig import unit
from survivor_shapes import shapes


def pad_faces(count):
    """Both exposed pads, without the sewn-in ends, piping or chest buckles."""
    i = np.arange(4*5,28*5)
    i = i[i%5!=4]
    tri = np.vstack((np.column_stack((i,i+1,i+6)),np.column_stack((i,i+6,i+5))))
    return np.vstack((tri,tri+count//2))


def _sample(piece,tri,poses):
    ids,local = np.unique(tri,return_inverse=True)
    local = local.reshape(-1,3)
    p = piece["p"][ids]
    j,w = piece["j"][ids],piece["w"][ids]
    # Precompute the skin transforms once, outside the contact iterations.
    skin = np.einsum("ij,kijmn->kimn",w,poses[:,j,:3,:])
    return ids,local,skin,p


def _surface(p,tri):
    return BVHTree.FromPolygons(p.tolist(),tri.tolist(),all_triangles=True)


def _press_shoulder(cloth,pad,poses,sex):
    tri = cloth["tri"]
    mid = cloth["p"][tri].mean(axis=1)
    region = (mid[:,1]>1.28)&(abs(mid[:,0])<.255)
    ids,faces,skin,base = _sample(cloth,tri[region],poses)
    _,ribbon,rig,strap = _sample(pad,pad_faces(len(pad["p"])),poses)
    delta = cloth["fields"]["pack_press"]
    # Compression follows the shoulder even as the arm swings and the neck tilts.
    rest = np.einsum("nij,nj->ni",skin[0,:,:,:3],base)+skin[0,:,:,3]
    radial = unit(np.column_stack((np.zeros(len(ids)),np.maximum(rest[:,1]-1.39,0.),rest[:,2]+.034)))
    inward = np.linalg.solve(skin[0,:,:,:3],-radial[:,:,None])[:,:,0]
    # Include the ends of the build sliders without applying face or limb edits.
    def variations(part,p):
        fields = shapes(p,sex,part["name"])
        signed = sum(fields[k] for k in ("shoulders","frame","waist","hips","arms") if k in fields)
        bulk = sum(fields[k] for k in ("fat","muscle") if k in fields)
        return (p,p-signed,p+signed+bulk)
    samples = []
    for q,s in zip(variations(cloth,base),variations(pad,strap)):
        for i,bones in enumerate(rig):
            edge = np.einsum("nij,nj->ni",bones[:,:,:3],s)+bones[:,:,3]
            samples.append((i,q,_surface(edge,ribbon)))
    # Intersect the actual triangles rather than a line down the middle. Let
    # neighbours take some load so a single stitch cannot pinch one vertex.
    pressure = np.zeros(len(ids))
    # Converge on a subset, then check the intervening animation keys too.
    active = [s for s in samples if s[0] == 0 or s[0] % 3 == 1]
    full_pass = False
    for iteration in range(26):
        hit = np.zeros(len(ids),bool)
        still_touching = []
        for i,q,band in active:
            pts = q+delta[ids]+inward*pressure[:,None]
            world = np.einsum("nij,nj->ni",skin[i,:,:,:3],pts)+skin[i,:,:,3]
            pairs = _surface(world,faces).overlap(band)
            if pairs:
                hit[faces[np.asarray(pairs)[:,0]]] = True
                still_touching.append((i,q,band))
        if not still_touching and full_pass:
            break
        extra = hit*.00125
        np.maximum.at(extra,faces.ravel(),np.repeat(extra[faces].max(axis=1)*.12,3))
        pressure += extra
        if not still_touching or iteration in (6,20):
            active = samples
            full_pass = True
        else:
            active = still_touching
            full_pass = False
    delta[ids] += inward*pressure[:,None]


def fit_shoulders(pieces,src,rest,sex):
    """Use the same animation keys for the four interchangeable straps."""
    clips = {c["name"]:c for c in src.doc["animations"]}
    poses = [rest]
    for key in ("walk","run","crouch_walk"):
        motion = transforms_for(src,clips[key])
        poses.extend(motion)
    lookup = {piece["name"]:piece for piece in pieces}
    for layer in ("jacket","tee","hoodie","base"):
        garment = lookup["outer_original" if layer=="jacket" else "top_"+layer]
        _press_shoulder(garment,lookup["webbing_"+layer],np.asarray(poses),sex)
