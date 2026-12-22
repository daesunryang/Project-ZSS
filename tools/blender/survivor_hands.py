"""Bare hands with real finger weights, from the CC0 body on the same rig.

The scanned hands follow the wrist bone only, so no clip can close them.
"""
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc
import numpy as np

from survivor_finish import boundary
from survivor_rig import Glb, smooth, unit
from survivor_shapes import wrist_tuck
from survivor_wardrobe import LEGACY, _read

# The donor mesh holds the head and both hands. Nothing else is this far out.
OUTSIDE = .6
# The scanned sleeve is fitted from here to the place where it meets the wrist.
SLEEVE, MEET = .58, .665
# Share of its light the scanned forearm gives up where it meets the hand.
FADE = .28


def hands(sex):
    piece = _read(Glb(LEGACY), "body_head", sex)
    tri = piece["tri"]
    used, local = np.unique(tri[(abs(piece["p"][tri,0]) > OUTSIDE).all(axis=1)], return_inverse=True)
    for key in ("p","n","uv","j","w"):
        piece[key] = piece[key][used]
    piece["name"] = "hands"
    piece["tri"] = local.reshape(-1,3)
    # The forearm's warmth. The donor texture is paler and pinker on the hand
    # than on the forearm (linear means .727 .584 .481 against .702 .560 .452).
    tone = np.array([.55,.305,.20] if sex == "male" else [.66,.395,.316])
    piece["rgb"] = np.tile(tone*[.965,.960,.940], (len(used),1))
    return piece


def join_wrist(hand, arm):
    """Share one normal per vertex of the loop the donor splits, then tuck the stump.

    The tucked shape is the one worn inside a sleeve. `bare_wrist` undoes it.
    """
    for point in np.unique(arm["p"][abs(arm["p"][:,0]) > OUTSIDE], axis=0):
        a = (hand["p"] == point).all(axis=1)
        b = (arm["p"] == point).all(axis=1)
        if a.any():
            hand["n"][a] = arm["n"][b] = unit((hand["n"][a].sum(axis=0)+arm["n"][b].sum(axis=0))[None])
    centre, scale = wrist_tuck(hand["p"])
    hand["p"][:,1:] = centre+(hand["p"][:,1:]-centre)*scale[:,None]


def sleeve_fit(scan, hand, wrist, gap):
    """Return a map that closes the scanned sleeve end around the donor wrist.

    The scan ends up to 3 cm away from the bones that carry the new hand.
    `gap` is the room left between the two surfaces, in metres.
    """
    surface = BVHTree.FromPolygons(hand["p"].tolist(), hand["tri"].tolist(), all_triangles=True)

    def dense(j, w):
        out = np.zeros((len(j),53))
        np.add.at(out,(np.arange(len(j))[:,None],j),w)
        return out
    skin = dense(hand["j"],hand["w"])

    def move(part):
        p = part["p"]
        rows = np.flatnonzero(abs(p[:,0]) > SLEEVE)
        # The cut ran along triangle edges. Finish it as one straight end, and
        # fold a sliver of scanned wrist skin left at the cut into that end.
        ends = np.unique(boundary(part))
        ends = set(rows if abs(p[:,0]).min() > .5*(SLEEVE+MEET) else ends[abs(p[ends,0]) > MEET])
        own = dense(part["j"][rows].astype(int),part["w"][rows])
        for k,i in enumerate(rows):
            side = np.sign(p[i,0])
            # Centre of the scanned sleeve end on this side, and the wrist bone.
            q = scan[(scan[:,0]*side > wrist-.009) & (scan[:,0]*side < wrist), 1:]
            old = .5*(q.max(axis=0)+q.min(axis=0))
            new = wrist_tuck(p[i:i+1])[0][0]
            out = p[i,1:]-old
            radius = np.linalg.norm(out)
            out /= radius
            # The widest the hand gets under the sleeve end, seen from outside.
            reach = [.2-hit[3] for hit in (surface.ray_cast((side*x,*(new+.2*out)),(0.,*-out),.2)
                                           for x in (.662,.672,.682)) if hit[0] is not None]
            if not reach:
                raise ValueError("No wrist under the sleeve end")
            t = smooth(abs(p[i,0]),SLEEVE,MEET)
            p[i,1:] = old+(new-old)*t+out*(radius+t*(max(reach)+gap-radius))
            p[i,0] = side*(wrist if i in ends else min(abs(p[i,0]),wrist))
            # Where the two meet they bend as one, or the wrist comes through.
            place,_,face,_ = surface.find_nearest(p[i])
            corners = hand["tri"][face]
            mix = poly_3d_calc(hand["p"][corners].tolist(),place)
            own[k] += t*(np.dot(mix,skin[corners])-own[k])
        best = np.argsort(-own,axis=1)[:,:4]
        part["j"][rows] = best
        part["w"][rows] = np.take_along_axis(own,best,axis=1)
        if part["name"] == "arm_original":
            # The scan lit this forearm brighter than the head. The hand has the head's tone.
            part["rgb"] = part["rgb"]*(1.-FADE*smooth(abs(p[:,0]),.56,wrist))[:,None]
    return move
