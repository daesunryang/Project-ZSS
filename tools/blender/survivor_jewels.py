"""Lightweight survivor jewellery in +Y up, +Z forward glTF coordinates."""
from math import sin, cos, pi

import numpy as np
from mathutils.bvhtree import BVHTree


SILVER = np.array([.62,.61,.55])
BRASS = np.array([.51,.267,.092])
PATINA = np.array([.039,.069,.061])
HIDE = np.array([.118,.044,.019])
TAU = 2.*pi


def _hoops(female):
    """A pair of brushed silver rings pinned through the scanned lower lobes."""
    from survivor_accessories import _Part
    part = _Part("ears_stud")
    # The source heads are asymmetric. The studs use independent landmarks.
    lobes = [(.091,1.604,.009),(-.078,1.613,.006)] if female else [
             (.076,1.608,-.006),(-.086,1.606,-.009)]
    for pin in lobes:
        s = np.sign(pin[0])
        post = np.array([s*.79,0.,.613])
        up = np.array([0.,1.,0.])
        across = np.array([s*.613,0.,-.79])
        base = np.array(pin)
        hub = base+.004*post
        part.tube([base-.009*post,base+.002*post,hub,hub+.002*post],
                  [.0013,.0038,.0038,.001],SILVER,10)
        part.tube([hub-.003*up,hub-.007*up],.0016,SILVER*.77)
        seq = np.linspace(0.,TAU,33)
        # Rotate the ring slightly towards the camera, exposing the aperture.
        radial = .85*across+.526*post
        path = [hub+.0105*radial*sin(a)+up*(.012*cos(a)-.017) for a in seq]
        part.tube(path,.00175,SILVER*.86,8)
        part.tube(path[14:19],.0023,SILVER,9)
        for i in [13,19]:
            part.tube(path[i:i+2],.0025,BRASS,8)
    return part.done()


def _band(female,layer):
    """Double-wrap saddle leather band with braided edge cord and brass snaps."""
    from survivor_accessories import _Part
    # The wrap reaches farther up the tapered bare forearm with gloves on.
    cross = {
        "bare": (1.479,-.072,.027,.027) if female else (1.478,-.070,.026,.027),
        "jacket": (1.479,-.072,.040,.041) if female else (1.478,-.073,.031,.032),
        "hoodie": (1.477,-.077,.041,.042) if female else (1.476,-.070,.035,.037),
    }
    cy,cz,ry,rz = cross[layer]
    part = _Part("wrist_band",14)
    def at(a,x,d):
        return np.array([.641+x,cy+(ry+d)*cos(a),cz+(rz+d)*sin(a)])
    angles = np.arange(64)*TAU/64
    for offset,width,tint in [(-.005,.009,HIDE),(.010,.004,HIDE*.39)]:
        rows,colors = [],[]
        for u,d,f in [(-1.,-.004,.43),(-1.,.002,.72),(-.92,.003,1.4),(-.82,.003,.96),
                      (.82,.003,.85),(.92,.003,1.36),(1.,.002,.66),(1.,-.004,.43)]:
            rows.append([at(a,offset+u*width+.001*sin(3*a),d) for a in angles])
            colors.append([tint*f*(1.+.085*sin(29*a)) for a in angles])
        part.sheet(rows,colors,True)
    for i in [0,1]:
        path = [at(a,.010+.001*sin(3*a)+.0018*cos(16*a+i*pi),.0037+.001*sin(16*a+i*pi))
                for a in np.linspace(0.,TAU,145)]
        part.tube(path,.00127,HIDE*(1.6 if i else .86),5)
    for a in np.arange(0.,TAU,pi/6):
        part.tube([at(a,-.005,v) for v in (.0025,.004,.0046)],
                  [.003,.003,.001],BRASS,9)
    for side in [-1,1]:
        for a in angles[::2]:
            path = [at(v,-.005+side*.006+.001*sin(3*v),.0032) for v in (a,a+.105)]
            part.tube(path,.00049,[.44,.256,.137],4)
    return part.done()


def _necklace(piece,rest,layer):
    """Fit a warm brass pendant and silver rope chain to the actual garment."""
    from survivor_accessories import _Part, CHEST
    part = _Part("neck_chain",CHEST)
    skin = np.einsum("ij,ijkl->ikl",piece["w"],rest[piece["j"]])
    posed = np.einsum("ijk,ik->ij",skin[:,:3,:3],piece["p"])+skin[:,:3,3]
    tree = BVHTree.FromPolygons(posed.tolist(),piece["tri"].tolist(),all_triangles=True)
    def height(x,y):
        hit = tree.ray_cast((x,y,.36),(0.,0.,-1.),.36)[0]
        return hit.z if hit else .052

    # The medallion spans several triangles. Keep its back above the highest one.
    centre_y = 1.296
    depth = max(height(x,centre_y+h) for x in [-.017,0.,.017]
                for h in [-.017,0.,.017,.026])+.006
    for side in [-1,1]:
        path = []
        for v in np.linspace(0.,1.,40):
            x = side*(.068 if layer!="tee" else .057)*v**.81
            y = centre_y+.024+.174*v
            z = height(x,y)+.0058
            if layer=="hoodie" and y>1.418:
                z = max(z,.124-.03*v**7)
            if v<.20:
                z = max(z,depth+.002-.057*v)
            path.append([x,y,z])
        # Drape across nearby folds instead of tracing them into the collar.
        path = np.array(path)
        raw = path[:,2].copy()
        for _ in range(26):
            mid = .5*(path[2:,2]+path[:-2,2])
            path[1:-1,2] = np.maximum(raw[1:-1],mid)
        path = np.vstack((path,[side*.062,1.499,.031],[side*.055,1.493,.004],
                          [side*.041,1.479,-.019],[side*.026,1.465,-.024]))
        part.tube(path,.0016,SILVER*.73,7)
        for i in range(1,39,2):
            part.tube([path[i],.55*path[i]+.45*path[i+1]],.0021,SILVER,6)
    centre = np.array([0.,centre_y,depth])
    seq = np.linspace(0.,TAU,25)
    part.tube([centre+[.0045*cos(a),.022+.005*sin(a),.002] for a in seq],.00125,BRASS,6)
    arc = np.arange(40)*TAU/40.
    rows,colors = [],[]
    for r,z,tint in [(.0001,-.002,BRASS*.52),(.016,-.002,BRASS*.62),
                     (.018,-.001,BRASS),(.018,.001,BRASS*.85),(.017,.003,BRASS*1.2),
                     (.015,.003,BRASS*.84),(.014,.002,PATINA),(.0001,.002,PATINA)]:
        rows.append([centre+[r*cos(a),r*sin(a),z] for a in arc])
        colors.append([tint*(.95+.05*cos(20*a)) for a in arc])
    part.sheet(rows,colors,True)
    # A small raised four-point compass rose.
    for a in [0.,pi/2,pi,3*pi/2]:
        u,v = np.array([cos(a),sin(a),0.]),np.array([-sin(a),cos(a),0.])
        origin = centre+[0.,0.,.0031]
        part.sheet([[origin-.003*v,origin+[0.,0.,.001],origin+.003*v],
                    [origin+.012*u-.0001*v,origin+.013*u,origin+.012*u+.0001*v]],
                   BRASS*1.23)
    out = part.done()
    # Keep the rigid pendant on the chest and blend the upper links into the neck.
    t = np.clip((out["p"][:,1]-1.413)/.095,0.,1.)
    out["j"][:] = [CHEST,31,0,0]
    out["w"][:,0],out["w"][:,1] = 1.-t,t
    mat = np.einsum("ij,ijkl->ikl",out["w"],rest[out["j"]])
    out["p"] = np.einsum("ijk,ik->ij",np.linalg.inv(mat[:,:3,:3]),out["p"]-mat[:,:3,3])
    return out


def jewels(sex,pieces,rest):
    """Paired earrings, pendant and wristband, each independently selectable."""
    if sex not in ("male","female"):
        raise ValueError(f"Unknown survivor {sex}")
    female = sex=="female"
    clothing = {m["name"]:m for m in pieces}
    chain = _necklace(clothing["top_tee"],rest,"tee")
    band = _band(female,"bare")
    chain["fields"] = {}
    band["fields"] = {"band_glove":np.tile([-.010,0.,0.],(len(band["p"]),1))}
    for layer,name in [("jacket","outer_original"),("hoodie","top_hoodie")]:
        chain["fields"]["chain_"+layer] = _necklace(clothing[name],rest,layer)["p"]-chain["p"]
        band["fields"]["band_"+layer] = _band(female,layer)["p"]-band["p"]
    return [_hoops(female),chain,band]
