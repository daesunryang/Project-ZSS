"""Front waist pouch and short climbing gloves for the two fitted rigs."""
from math import cos, sin, pi

import numpy as np
from survivor_rig import smooth


WEB = np.array([.022, .027, .028])
TAN = np.array([.31, .153, .067])
BRASS = np.array([.37, .286, .164])
BLUE = np.array([.046, .089, .129])


def _hip_fit(garment, rest):
    """Wrap the belt around the worn shirt and build the pouch on its front arc."""
    from survivor_accessories import _Part
    from survivor_sling import _torso, _depth
    shell = _torso(garment,rest)
    part = _Part("bag_hip",0)
    angles = np.linspace(-pi,pi,96,endpoint=False)
    axes = np.column_stack([np.sin(angles),np.zeros(len(angles)),np.cos(angles)])
    layers = [(-.022,-.002,.5),(-.021,.002,.86),(-.018,.003,1.65),
              (-.016,.002,.94),(.016,.002,.94),(.018,.003,1.65),
              (.021,.002,.86),(.022,-.002,.5)]
    waist = 1.061
    rows = []
    for h,offset,tone in layers:
        origin = np.array([0.,waist+h,-.014])
        radii = np.asarray([_depth(shell,origin,n) for n in axes])
        valid = np.flatnonzero(np.isfinite(radii))
        if not len(valid):
            raise ValueError("Cannot fit waist belt to "+garment["name"])
        radii = np.interp(np.arange(len(angles)),valid,radii[valid],period=len(angles))
        high = radii.copy()
        for _ in range(8):
            radii = np.maximum(high,(np.roll(radii,1)+np.roll(radii,-1))*.5)
        rows.append(origin+axes*(radii+.010+offset)[:,None])
    belt = np.array(rows)
    part.sheet(belt,WEB*np.asarray([row[2] for row in layers])[:,None,None],loop=True)
    for k in (2,-3):
        part.tube(np.vstack([belt[k],belt[k,0]]),.0008,BRASS*.52,5)
    # Adjustable lobster buckle on one side. Two short leather keepers on the other.
    for idx in (26,29,32,64,67):
        edge = belt[:,idx]+axes[idx]*.003
        part.tube(edge,.0035,BRASS if idx<40 else TAN,6)
    for k in (1,-2):
        part.tube(belt[k,26:33]+axes[26:33]*.003,.0036,BRASS)

    # Taper toward the lower corners so the raised thigh can pass beneath the pouch.
    mid = belt[3:5,24:73].mean(axis=0)
    order = np.argsort(mid[:,0])
    def at(x,v,d):
        depth = np.interp(x,mid[order,0],mid[order,2])
        return np.array([x,waist+v,depth+d])
    def outline(rx,ry,d):
        ring = []
        for a in np.linspace(0.,2*pi,56,endpoint=False):
            v = np.sign(sin(a))*abs(sin(a))**.69
            u = np.sign(cos(a))*abs(cos(a))**.65
            ring.append(at(rx*u*(.91+.09*v),ry*v-.012*(1.-u*u),d-.009*u*u))
        return np.asarray(ring)
    profile = [(.001,.001,-.006,.55),(.123,.052,-.008,.63),(.143,.067,.004,.79),
               (.145,.067,.026,.95),(.139,.061,.049,1.),(.126,.054,.063,1.1),
               (.112,.046,.068,1.),(.07,.032,.075,.95),(.001,.001,.077,1.)]
    rings = [outline(x,y,d) for x,y,d,_ in profile]
    part.sheet(rings,BLUE*np.asarray([p[3] for p in profile])[:,None,None],loop=True)
    for i in (2,4,6):
        part.tube(np.vstack([rings[i],rings[i][0]]),.0021,WEB)
    def on_face(x,v,d):
        return at(x,v,.079+d-.017*(x/.112)**2-.008*((v+.012)/.048)**2)
    for v,r,d,tone in [(.012,.005,.001,WEB),(.012,.0012,.006,BRASS),
                       (.003,.001,.002,BLUE*1.6)]:
        part.tube([on_face(x,v,d) for x in np.linspace(-.107,.107,45)],r,tone)
    for x in np.linspace(-.103,.103,32):
        part.tube([on_face(x,v,.006) for v in (.009,.015)],.0008,BRASS,4)
    part.tube([on_face(.069,.012,.009),on_face(.075,.01,.013),
               on_face(.079,-.002,.012)],.0033,BRASS)
    part.sheet([[on_face(x+s,v,.011) for s in [-.006,.006]]
                for x,v in [(.078,-.001),(.082,-.016),(.091,-.035)]],TAN)
    part.sheet([[on_face(x,v,.003) for x in np.linspace(-.045,.009,8)]
                for v in np.linspace(-.039,-.018,4)],TAN)
    for v in [-.036,-.021]:
        part.tube([on_face(x,v,.004) for x in np.linspace(-.041,.005,8)],.0006,BRASS,4)
    return part.done()


def _belt(pieces,rest):
    outfits = [_hip_fit(pieces[name],rest) for name in ("outer_original","top_tee","top_hoodie")]
    pack = outfits[0]
    spine = smooth(pack["p"][:,1],.99,1.13)
    pack["j"][:,1] = 9
    pack["w"][:,:2] = np.column_stack([1.-spine,spine])
    mat = np.einsum("ij,ijkl->ikl",pack["w"],rest[pack["j"]])
    inv = np.linalg.inv(mat[:,:3,:3])
    for fit in outfits:
        if not np.array_equal(fit["tri"],pack["tri"]):
            raise ValueError("Hip pouch fit topology mismatch")
        fit["p"] = np.einsum("ijk,ik->ij",inv,fit["p"]-mat[:,:3,3])
    pack["fields"] = {"hip_tee":outfits[1]["p"]-pack["p"],
                      "hip_hoodie":outfits[2]["p"]-pack["p"]}
    return pack


def _half_gloves(hand,normal,room):
    """Clip the leather copy of each palm at its first finger joints."""
    from survivor_rig import Glb, RIG
    from survivor_accessories import _Part, _unit
    p,t = hand["p"],hand["tri"]
    width,z = abs(p[:,0]),p[:,2]
    # Use the same bind pose as the donor skin. The thumb points obliquely
    # across the palm, so choose the cutting plane by finger influence.
    rig = Glb(RIG)
    skin = rig.doc["skins"][0]
    names = [rig.doc["nodes"][i]["name"].split(":")[-1] for i in skin["joints"]]
    inverse = rig.array(skin["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1)
    bind = np.linalg.inv(inverse)[:,:3,3]
    distance = np.full(len(p),.05)
    for side in ("Left","Right"):
        for finger in ("Index","Middle","Ring","Pinky","Thumb"):
            bones = [names.index(side+"Hand"+finger+str(i)) for i in (1,2,3)]
            first,second = bind[bones[:2]]
            axis = second-first
            influence = (np.isin(hand["j"],bones)*hand["w"]).sum(1)
            if finger=="Thumb":
                # Ease the cut around the web where the thumb meets the palm.
                plane = (first+.58*axis-p) @ _unit(axis)
                distance = np.minimum(distance,np.maximum(plane,(.5-influence)*.04))
            else:
                use = influence>.5
                distance[use] = (first+.72*axis-p[use]) @ _unit(axis)
    dorsal = smooth(normal[:,1],.10,.74)
    patch = dorsal*smooth(width,.719,.736)*smooth(distance,.0,.016)
    pad = patch*(.72+.28*np.cos(312.*z)**4)
    leather = p+normal*np.minimum(room,.0037+.0025*pad)[:,None]
    # Taper the leather to the exposed skin at each opening.
    rim = p+normal*np.minimum(room,.0014)[:,None]
    colors = WEB+(TAN*.52-WEB)*pad[:,None]
    colors *= (.94+.08*np.sin(z*265.)+.12*dorsal)[:,None]

    # Keep a vertex cache along the cut so neighbouring triangles share
    # the exact same leather edge, even on narrow thumb segments.
    part = _Part("gloves_half")
    joints,weights = [],[]
    cache = {}
    def vertex(i,j):
        key = (min(i,j),max(i,j))
        if key in cache:
            return cache[key]
        u = 0. if i==j else distance[i]/(distance[i]-distance[j])
        pos = leather[i] if i==j else rim[i]*(1.-u)+rim[j]*u
        color = colors[i] if i==j else TAN*.79
        idx = len(part.points)
        part.points.append(pos)
        part.colors.append(color)
        if i==j:
            joints.append(hand["j"][i])
            weights.append(hand["w"][i])
        else:
            # Merge by bone, since the two endpoints need not share slots.
            mixed = np.bincount(hand["j"][[i,j]].ravel(),
                                (hand["w"][[i,j]]*[[1.-u],[u]]).ravel(),minlength=len(names))
            keep = np.argsort(-mixed,kind="stable")[:4]
            joints.append(keep)
            weights.append(mixed[keep]/mixed[keep].sum())
        cache[key] = idx
        return idx
    for face in t:
        poly = []
        for i,j in zip(face,np.roll(face,-1)):
            if distance[i]>=0.:
                poly.append(vertex(i,i))
            if (distance[i]>=0.) != (distance[j]>=0.):
                poly.append(vertex(i,j))
        for k in range(1,len(poly)-1):
            part.faces.append((poly[0],poly[k],poly[k+1]))

    result = part.done()
    result["j"] = np.asarray(joints,dtype=int)
    result["w"] = np.asarray(weights,dtype=float)
    return result


def trail(sex,pieces,rest):
    """Return one fitted belt bag and one pair of fingerless gloves."""
    garments = {item["name"]:item for item in pieces}
    from survivor_accessories import _gloves
    return [_belt(garments,rest),_gloves(pieces,half=True)]
