"""Compact cross-body travel bag with a separate fit for each shirt."""
from math import cos, sin, pi

import numpy as np
from mathutils.bvhtree import BVHTree
from survivor_rig import smooth


CANVAS = np.array([.087, .106, .092])
TRIM = np.array([.023, .030, .031])
TAN = np.array([.292, .132, .053])
THREAD = np.array([.35, .263, .148])
METAL = np.array([.27, .249, .182])


def _torso(garment, rest):
    """Trace the garment after lowering its sleeves, excluding the arms."""
    p, faces = garment["p"], garment["tri"]
    skin = np.einsum("ij,ijkl->ikl",garment["w"],rest[garment["j"]])
    worn = np.einsum("ijk,ik->ij",skin[:,:3,:3],p)+skin[:,:3,3]
    mid = p[faces].mean(1)
    keep = (abs(mid[:,0])<.201)&(mid[:,1]>.974)
    return BVHTree.FromPolygons(worn.tolist(),faces[keep].tolist(),all_triangles=True)


def _depth(shell, anchor, axis):
    hit = shell.ray_cast(tuple(anchor+.40*axis),tuple(-axis),.4)[0]
    return np.nan if hit is None else np.dot(np.asarray(hit)-anchor,axis)


def _strap(bag, shell, shoulder):
    """Follow clavicle, shoulder, back and flank with a two-edged woven belt."""
    path = []
    for t in np.linspace(0.,1.,13,endpoint=False):
        path.append(((.054+(shoulder-.054)*t,1.279+.108*t,-.029),
                     (0,0,1),(-.84-.16*t,.54*(1.-t),0)))
    for a in np.linspace(0.,pi,32,endpoint=False):
        path.append(((shoulder,1.387,-.029),(0,sin(a),cos(a)),(-1,0,0)))
    for t in np.linspace(0.,1.,30,endpoint=False):
        h = 1.387-.295*t
        path.append(((shoulder-(shoulder+.094)*t,h,-.029),
                     (0,0,-1),(-.80,.60*smooth(t,0.,.16),0)))
    # Sweep around the ribcage, keeping the far edge of the strap level.
    for a in np.linspace(0.,pi,36,endpoint=False):
        roll = pi*.5*smooth(a,0.,.89)
        path.append(((-.094*max(0.,1.-a/1.23)-.117*max(0.,(a-2.)/(pi-2.)),1.092,-.019),
                     (-sin(a),0,-cos(a)),(-cos(a)*cos(roll),sin(roll),sin(a)*cos(roll))))
    for t in np.linspace(0.,1.,9):
        path.append(((-.117+.035*t,1.092+.073*t,-.019),(0,0,1),(-.84*t,1.-.46*t,0)))
    origin,normal,across = np.asarray(path,dtype=float).transpose(1,0,2)
    across /= np.linalg.norm(across,axis=1,keepdims=True)
    offsets = np.array([-1.,-.84,-.73,0.,.73,.84,1.])
    anchors = origin[:,None,:]+.0185*offsets[None,:,None]*across[:,None,:]
    depths = np.asarray([[_depth(shell,a,n) for a in row] for row,n in zip(anchors,normal)])
    # Continue over missing samples near the open collar. Smooth creases
    # while preserving the garment's outer envelope.
    for col in depths.T:
        valid = np.flatnonzero(np.isfinite(col))
        if not len(valid):
            raise ValueError("Sling webbing does not reach garment")
        col[:] = np.interp(np.arange(len(col)),valid,col[valid])
    raw = anchors+depths[:,:,None]*normal[:,None,:]
    belt = raw.copy()
    for _ in range(10):
        belt[1:-1] = .5*belt[1:-1]+.25*(belt[:-2]+belt[2:])
        belt[:,1:-1] = .5*belt[:,1:-1]+.25*(belt[:,:-2]+belt[:,2:])
        depth = np.einsum("ijk,ik->ij",raw-belt,normal)
        belt += np.maximum(depth,0.)[:,:,None]*normal[:,None,:]
    belt += (.009-.0017*offsets**2)[None,:,None]*normal[:,None,:]
    tint = np.array([.5,1.15,.76,1.,.76,1.15,.5])
    bag.sheet(belt,tint[None,:,None]*TRIM*1.42,flip=True)
    for edge in [0,-1]:
        bag.tube(belt[:,edge],.0021,TRIM,6)
    for edge in [1,-2]:
        bag.tube(belt[:,edge],.00075,THREAD*.57,5)
    # Brass ladder-lock adjuster and doubled-over tail.
    for row in (6,7,8):
        bag.tube(belt[row]+[0,0,.004],.0025,METAL if row!=7 else TRIM)
    for edge in [0,-1]:
        bag.tube(belt[6:9,edge]+[0,0,.004],.0025,METAL)


def _pouch(bag, shell, female):
    """Washed canvas, bound gusset, zip pocket, pull tab and stitched patch."""
    theta = .681
    along = np.array([cos(theta),sin(theta),0.])
    up = np.array([-sin(theta),cos(theta),0.])
    front = np.array([0.,0.,1.])
    centre = np.array([-.019,1.235 if female else 1.229,-.02])
    # A padded pouch bridges wrinkles rather than copying every dent.
    centres = np.linspace(-.148,.148,15)
    samples = []
    for u in centres:
        reach = [_depth(shell,centre+u*along+v*up,front) for v in (-.044,0.,.044)]
        samples.append(max([.092]+[d for d in reach if np.isfinite(d)]))
    samples = np.asarray(samples)
    curve = samples.copy()
    for _ in range(15):
        curve[1:-1] = np.maximum(samples[1:-1]-.006,.5*(curve[:-2]+curve[2:]))

    def point(u,v,z):
        return centre+along*u+up*v+front*(z+np.interp(u,centres,curve))

    angles = np.arange(56)*2.*pi/56
    def perimeter(w,h,z):
        result = []
        for a in angles:
            u = w*np.sign(cos(a))*abs(cos(a))**.61
            v = h*np.sign(sin(a))*abs(sin(a))**.64*(1.+.12*u/w)
            result.append(point(u,v,z+.0012*sin(5*a)))
        return np.array(result)

    profile = [(.001,.001,-.002,.38),(.122,.054,-.004,.55),
               (.139,.066,.006,.68),(.142,.069,.023,.86),(.14,.069,.033,.91),
               (.134,.065,.049,.91),(.124,.059,.061,1.11),(.094,.044,.068,1.),
               (.044,.021,.073,.95),(.001,.001,.074,.93)]
    rows = [perimeter(w,h,z) for w,h,z,_ in profile]
    variation = 1.+.045*np.sin(angles*13.)+.028*np.cos(angles*9.)
    colors = np.array([shade for _,_,_,shade in profile])[:,None,None]*variation[None,:,None]*CANVAS
    bag.sheet(rows,colors,loop=True)
    for i in (2,4,6):
        bag.tube(np.vstack([rows[i],rows[i][0]]),.0023,TRIM,6)

    def panel(u,v,z):
        return point(u,v,z+.075-.015*(u/.124)**2-.009*(v/.059)**2)

    positions = np.linspace(-.112,.108,51)
    for v,r,color in [(.028,.005,TRIM),(.028,.0015,METAL),(.021,.0011,CANVAS*1.55)]:
        bag.tube([panel(u,v,.007 if color is METAL else .003) for u in positions],r,color)
    for u in positions[1::2]:
        bag.tube([panel(u,v,.008) for v in (.026,.030)],.00075,METAL,4)
    bag.tube([panel(.088,.027,.012),panel(.076,.025,.015),panel(.074,.011,.016)],.004,METAL,8)
    bag.sheet([[panel(u,v,.013) for u in (x-.007,x+.007)]
               for x,v in ((.075,.017),(.070,.002),(.055,-.022))],TAN)
    # A plain, unbranded leather repair patch with inset saddle stitching.
    bag.sheet([[panel(u,v,.003) for u in np.linspace(-.086,-.027,9)]
               for v in np.linspace(-.037,-.011,5)],TAN)
    for v in [-.033,-.015]:
        for u in np.arange(-.081,-.033,.006):
            bag.tube([panel(u,v,.004),panel(u+.0035,v,.004)],.00065,THREAD,4)


def sling(sex, pieces, rest):
    """Bind a single continuous sling to the spine and refit it for both alternate shells."""
    from survivor_accessories import _Part
    garments = {item["name"]:item for item in pieces}
    variants = {}
    for role,name in [("jacket","outer_original"),("tee","top_tee"),("hoodie","top_hoodie")]:
        bag = _Part("bag_sling")
        shell = _torso(garments[name],rest)
        _strap(bag,shell,.137 if role=="hoodie" else .119)
        _pouch(bag,shell,sex=="female")
        variants[role] = bag.done()
    result = variants["jacket"]
    h = result["p"][:,1]
    lower = smooth(h,.99,1.11)
    centre = smooth(h,1.10,1.23)
    upper = smooth(h,1.20,1.34)
    result["j"][:] = [0,9,10,11]
    result["w"] = np.column_stack((1.-lower,lower-centre,centre-upper,upper))
    skin = np.einsum("ij,ijkl->ikl",result["w"],rest[result["j"]])
    inverse = np.linalg.inv(skin[:,:3,:3])
    for item in variants.values():
        if not np.array_equal(item["tri"],result["tri"]):
            raise ValueError("Sling garment fits have different topology")
        item["p"] = np.einsum("ijk,ik->ij",inverse,item["p"]-skin[:,:3,3])
    result["fields"] = {"sling_"+role:variants[role]["p"]-result["p"] for role in ("tee","hoodie")}
    return result
