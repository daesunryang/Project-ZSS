"""Bare hands with real finger weights, from the CC0 body on the same rig.

The scanned hands follow the wrist bone only, so no clip can close them.
"""
import bpy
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
# Mean linear colour of the donor skin texture at the wrist.
WRIST_SKIN = np.array([.682,.541,.436])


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
        # Rolled sleeves leave the scanned forearm bare. Skin runs into skin:
        # it follows the hand's surface and ends inside it, with the same light.
        bare = part["name"] == "arm_original" and abs(p[:,0]).min() < SLEEVE
        for k,i in enumerate(rows):
            side = np.sign(p[i,0])
            # Centre of the scanned sleeve end on this side, and the wrist bone.
            q = scan[(scan[:,0]*side > wrist-.009) & (scan[:,0]*side < wrist), 1:]
            old = .5*(q.max(axis=0)+q.min(axis=0))
            new = wrist_tuck(p[i:i+1])[0][0]
            out = p[i,1:]-old
            radius = np.linalg.norm(out)
            out /= radius
            ax = wrist if i in ends else min(abs(p[i,0]),wrist)
            # The widest the hand gets under the sleeve end, seen from outside.
            reach = [.2-hit[3] for hit in (surface.ray_cast((side*x,*(new+.2*out)),(0.,*-out),.2)
                                           for x in ((max(ax,.664),.676,.682) if bare else (.662,.672,.682)))
                     if hit[0] is not None]
            if not reach:
                raise ValueError("No wrist under the sleeve end")
            t = smooth(abs(p[i,0]),SLEEVE,MEET)
            fit = reach[0]+gap-(gap+.002)*smooth(ax,.666,wrist) if bare else max(reach)+gap
            p[i,1:] = old+(new-old)*t+out*(radius+t*(fit-radius))
            p[i,0] = side*ax
            # Where the two meet they bend as one, or the wrist comes through.
            place,_,face,_ = surface.find_nearest(p[i])
            corners = hand["tri"][face]
            mix = poly_3d_calc(hand["p"][corners].tolist(),place)
            own[k] += t*(np.dot(mix,skin[corners])-own[k])
            if bare:
                part["n"][i] = unit((part["n"][i]+t*(np.dot(mix,hand["n"][corners])-part["n"][i]))[None])[0]
        best = np.argsort(-own,axis=1)[:,:4]
        part["j"][rows] = best
        part["w"][rows] = np.take_along_axis(own,best,axis=1)
    return move


def match_skin(arm, hand, picture):
    """Bring the scanned forearm to the hand's colour where they meet.

    The scan has its own light baked in, so each vertex is measured in `picture`.
    """
    image = bpy.data.images.load(str(picture.resolve()),check_existing=True)
    width,height = image.size
    pixels = np.empty(width*height*4,np.float32)
    image.pixels.foreach_get(pixels)
    pixels = pixels.reshape(height,width,4)[::-1,:,:3]
    u,v = (arm["uv"]*[width,height]).astype(int).T
    # A 9 pixel box, so one freckle does not set the colour of a whole vertex.
    seen = np.mean([pixels[(v+b)%height,(u+a)%width] for a in (-4,0,4) for b in (-4,0,4)],axis=0)
    seen = np.where(seen<=.04045,seen/12.92,((seen+.055)/1.055)**2.4)
    gain = np.clip(hand["rgb"][0]*WRIST_SKIN/seen,.3,1.)
    arm["rgb"] = arm["rgb"]*(1.+(gain-1.)*smooth(abs(arm["p"][:,0]),.56,MEET)[:,None])
