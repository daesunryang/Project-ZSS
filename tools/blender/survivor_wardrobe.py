"""Wardrobe pieces in the approved rig's +Y, +Z bind space.

The original GLB stays intact. The covered body is stored as separate regions:
shoulders/waist/upper thighs are never displayed without a garment. The
covering pieces bridge to the exact seam of the approved hands and clothes.
"""
from pathlib import Path

import numpy as np

from survivor_rig import Glb
from survivor_finish import knitwear, neckline, boundary, trim as sew_trim


LEGACY = Path("assets/models/realpilot/people/person_modular.glb")
BODY = ("collar", "waist", "torso", "forearm", "shin", "thigh", "ankle", "foot")
WAIST_Y = .85
SHOE_Y = .11


def _smooth(x, a, b):
    t = np.clip((x-a)/(b-a), 0., 1.)
    return t*t*(3.-2.*t)


def _normals(p, tri):
    """Area-weighted normals, welding only geometrically identical seams."""
    _, ids = np.unique(np.round(p, 6), axis=0, return_inverse=True)
    ids = ids.reshape(-1)
    q = p[tri]
    fn = np.cross(q[:,1]-q[:,0], q[:,2]-q[:,0])
    out = np.zeros((ids.max()+1, 3))
    for k in range(3):
        np.add.at(out, ids[tri[:,k]], fn)
    length = np.linalg.norm(out, axis=1)
    out[length < 1.e-10] = (0,0,1)
    return (out/np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1.e-10))[ids]


def _skin(sex):
    """Linear skin colour for untextured, sheltered seam interiors."""
    return np.array([.39,.177,.103] if sex == "male" else [.48,.245,.176])


def _read(legacy, name, sex):
    node = next(m for m in legacy.doc["meshes"] if m["name"] == name+"__"+sex[0])
    face = node["primitives"][0]
    attr = face["attributes"]
    # Legacy byte-sized joint indices are absent from the phase-one reader.
    index = legacy.doc["accessors"][attr["JOINTS_0"]]
    view = legacy.doc["bufferViews"][index["bufferView"]]
    if index["componentType"] != 5121 or index["type"] != "VEC4":
        raise ValueError("Unexpected legacy joint storage: "+name)
    j = np.ndarray((index["count"],4), np.uint8, buffer=legacy.blob,
                   offset=view.get("byteOffset",0)+index.get("byteOffset",0),
                   strides=(view.get("byteStride",4),1)).astype(np.int32)
    w = legacy.array(attr["WEIGHTS_0"]).astype(float)
    j[w == 0.] = 0
    return dict(name=name, p=legacy.array(attr["POSITION"]).astype(float),
                n=legacy.array(attr["NORMAL"]).astype(float),
                uv=legacy.array(attr["TEXCOORD_0"]).astype(float),
                tri=legacy.array(face["indices"]).reshape(-1,3).astype(int),
                material=legacy.doc["materials"][face["material"]]["name"],
                j=j, w=w/w.sum(axis=1,keepdims=True))


def _body(legacy, sex, region):
    piece = _read(legacy, "body_"+region, sex)
    p = piece["p"]
    # Legacy skin texture is neutral peach. Match the approved head's warmth.
    tone = [.55,.305,.20] if sex == "male" else [.66,.395,.316]
    piece["rgb"] = np.tile(tone, (len(p),1))
    if region == "forearm":
        # This donor mesh includes an unrelated fragment of the old neckline.
        t = piece["tri"]
        piece["tri"] = t[abs(p[t,0].mean(axis=1))>.18]
    if region == "shin":
        # Taper the concealed thigh just inside the hem. Keep the exposed
        # calf and ankle intact. The upper leg is shared with the base shorts.
        x,y,z = p.T
        covered = _smooth(y,.574,.612) if sex=="female" else _smooth(y,.486,.531)
        x -= (x-.098*np.sign(x))*(.15*covered+.22*_smooth(y,.755,.82))
        z -= (z-.003)*(.16*covered+.18*_smooth(y,.755,.82))
        piece["n"] = _normals(p,piece["tri"])
    return piece


def _connected(tri, mask):
    # Flood only through shared vertex indices. Never cut a neck or sleeve seam.
    while True:
        before = mask.sum()
        mask[tri[mask[tri].any(axis=1)]] = True
        if mask.sum()==before:
            return mask


def _remove_legacy_hood(piece):
    """Replace both the hood and its two cords with the rolled hood assembly."""
    p,tri = piece["p"],piece["tri"]
    x,y,z = p.T
    hood = _connected(tri,(abs(x)<.10)&(y>1.43)&(z<-.21))
    if not hood.any():
        raise ValueError("Missing legacy hood crown")
    if (abs(x[hood])>.10).any() or y[hood].min()<1.43 or z[hood].max()>-.11:
        raise ValueError("Legacy hood no longer separate from torso")
    # The donor drawstrings are disconnected from the rear hood. Their tips
    # otherwise pierce the throat above the rolled rim, especially on women.
    for side in (-1,1):
        lateral = side*x
        cord = _connected(tri,(lateral>.015)&(lateral<.04)&(y>1.50)&(z>.03))
        if not cord.any() or not np.all(((lateral>.01)&(lateral<.045)&(y>1.39)&(z>.01))[cord]):
            raise ValueError("Legacy drawstring missing or joined to chest")
        hood |= cord
    indices,local = np.unique(tri[~hood[tri].any(axis=1)],return_inverse=True)
    piece["tri"] = local.reshape(-1,3)
    for key in ("p","uv","n","j","w"):
        piece[key] = piece[key][indices]


def _upper(legacy, sex, role):
    """Long fleece, jersey shirt and fitted athletic undershirt."""
    piece = _read(legacy, "top_hoodie" if role == "hoodie" else "top_tee", sex)
    if role == "hoodie":
        _remove_legacy_hood(piece)
    piece["name"] = "top_"+role
    x,y,z = piece["p"].T
    width = np.abs(x)
    sleeve = _smooth(width, .18, .245)
    if role == "base":
        # Retain the complete sleeve boundary where it meets the arm.
        # Shortening past this point would uncover the hidden shoulder.
        tone = [.119,.148,.17]
        fit = 1.-.035*(1.-sleeve)*_smooth(y,.99,1.18)*(1.-_smooth(y,1.27,1.40))
        x *= fit
        z *= fit
        y -= .019*(1.-_smooth(y,.947,1.06))
        stripe = _smooth(width,.265,.28)*(1.-_smooth(width,.299,.31))
        trim = [.28,.345,.315]
    elif role == "hoodie":
        tone = [.58,.295,.12]
        stripe = _smooth(width,.604,.629)
        trim = [.19,.093,.053]
        # The approved female shell has its left cuff set further back
        # than the donor wrist. Enclose that cuff inside the fleece.
        if sex == "female":
            cuff = _smooth(width,.542,.678)
            cy = 1.474+.004*np.sign(x)
            y += .23*(y-cy)*cuff
            z += (.21*(z+.066)-np.where(x<0.,.021,.008))*cuff
            piece["n"] = _normals(piece["p"],piece["tri"])
        x += .024*np.sign(x)*_smooth(width,.587,.68)
    else:
        tone = [.163,.306,.40]
        stripe = _smooth(width,.294,.318)
        trim = [.09,.17,.23]
    # Ease the fabric past the back pocket while staying close to the chest.
    hem = 1.-_smooth(y,.96,1.12)
    if role == "hoodie":
        # Allow a leading thigh to lift the lower edge without entering the
        # kangaroo pocket. The centre stays close to the waistband.
        z += .022*hem*_smooth(z,.015,.094)*_smooth(width,.012,.078)
    z -= (.036 if sex=="male" else .026)*hem*(1.-_smooth(z,-.10,-.012))
    x *= 1.+.054*hem
    z *= 1.+.067*hem
    y -= .069*hem
    piece["n"] = _normals(piece["p"],piece["tri"])
    # Darken the bottom ribbing; introduce a slight sun-fade over the shoulders.
    rib = 1.-_smooth(y,y.min()+.019,y.min()+.028)
    patina = 1.+.11*_smooth(y,1.31,1.50)-.22*rib
    shade = stripe[:,None]*trim+(1.-stripe[:,None])*tone
    piece["rgb"] = np.clip(shade*patina[:,None],0.,1.)
    knitwear(piece,sex,role)
    # Ease the finished front panel and its pocket together, including
    # the hem return. This clears the opposite thigh at full stride.
    x,y,z = piece["p"].T
    z += .022*(1.-_smooth(y,.912,1.052))*_smooth(z,.012,.062)
    if role=="hoodie" and sex=="female":
        # The right wrist swings forward inside the fleece. Ease the front
        # and underside across the seam, tapering back to the cuff opening.
        band = _smooth(-x,.54,.625)*(1.-_smooth(-x,.69,.72))
        z += .012*band*_smooth(z,-.077,-.045)
        y -= .005*band*(1.-_smooth(y,1.434,1.465))
    piece["n"] = _normals(piece["p"],piece["tri"])
    return piece


def _lower(legacy, sex, role):
    """Two closed sports garments; neither exposes the concealed pelvis."""
    # The short female base layer has no walking inseam. Fit the longer
    # two-leg pattern to the female hip and thigh instead of stretching it.
    piece = _read(legacy,"bottom_shorts","male" if role=="shorts" else sex)
    piece["name"] = "bottom_"+role
    x,y,z = piece["p"].T
    if role == "base":
        tone = [.077,.105,.139]
        trim = [.26,.321,.32]
        # Higher-contrast compression shorts. Preserve enough inseam
        # to keep the lower body's cover regions hidden in a crouch.
        if sex == "male":
            # The shins alone don't cover the lower thigh. Leave inseam intact.
            stripe = _smooth(np.abs(x),.148,.158)
        else:
            stripe = _smooth(np.abs(x),.163,.18)
    else:
        tone = [.308,.29,.176]
        trim = [.235,.216,.128]
        # Extend the outer shorts into a longer walking style.
        extension = 1.-_smooth(y,.579,.747)
        if sex == "female":
            x *= 1.088
            x -= .008*np.sign(x)*(1.-_smooth(abs(x),.025,.105))*(1.-_smooth(y,.715,.799))
            z *= 1.14
            z -= .013*_smooth(y,.631,.808)
        # Keep the covered waistband inside the upper layer on the forward
        # stride while preserving the exposed fabric and stitched hems.
        z -= .024*_smooth(y,.771,.874)*_smooth(z,.009,.088)
        y -= .046*extension if sex=="male" else -.035*extension
        x += .003*np.sign(x)*extension
        stripe = 1.-_smooth(y,y.min()+.015,y.min()+.027)
    waistband = 1.-.33*_smooth(y,.985,1.007)
    panel = stripe[:,None]*trim+(1.-stripe[:,None])*tone
    piece["rgb"] = np.clip(panel*waistband[:,None],0.,1.)
    if role=="shorts":
        seam = boundary(piece)
        seam = seam[y[seam].mean(1)<.67]
        radial = np.column_stack([x-.102*np.sign(x),np.zeros_like(x),z])
        radial /= np.maximum(np.linalg.norm(radial,axis=1,keepdims=True),1.e-6)
        paths = [piece["p"]+radial*d+[0,h,0] for d,h in
                 [(-.002,.025),(.002,.021),(.003,.019),(.002,.016),(.001,.002),
                  (-.002,-.002),(-.007,-.001),(-.013,.006)]]
        sew_trim(piece,seam,paths,[.6,.8,1.55,.92,.86,.78,.49,.34],trim)
        x,y,z = piece["p"].T
        x *= 1.-.152*_smooth(abs(x),.086,.158)*_smooth(y,.763,.846)*(1.-_smooth(y,.91,.991))
        z -= .013*_smooth(y,.752,.846)*_smooth(z,.019,.083)
    piece["n"] = _normals(piece["p"],piece["tri"])
    return piece


def _shoe_detail(piece):
    """Drape sewn panels and crossed cotton laces onto each approved instep.

    Project onto the actual upper and interpolate its joint weights so that
    even the toe bend does not pull the laces away from the fabric.
    """
    points, faces = piece["p"], piece["tri"]
    a,b,c = points[faces].transpose(1,0,2)
    u,v = b-a,c-a
    det = u[:,0]*v[:,2]-u[:,2]*v[:,0]
    inv = np.divide(1.,det,out=np.zeros_like(det),where=np.abs(det)>1.e-11)
    samples, color, tri = [],[],[]
    for side in (-1,1):
        outer = side*points[:,0]
        # Follow the yaw of each foot. Measure the centre line independently.
        band = (outer>0)&(points[:,1]>.038)
        def centre(z):
            q = outer[band & (np.abs(points[:,2]-z)<.012)]
            return .5*(q.min()+q.max())
        start, end = centre(.045),centre(.112)

        def ribbon(x0,z0,x1,z1,width,lift,tint,steps):
            dx,dz = x1-x0,z1-z0
            scale = .5*width/np.hypot(dx,dz)
            for row in range(steps+1):
                t = row/steps
                index = len(points)+len(samples)
                for col in (-1.,0.,1.):
                    z = z0+t*dz+col*dx*scale
                    axis = start+(end-start)*(z-.045)/.067
                    x = side*(axis+x0+t*dx-col*dz*scale)
                    samples.append((x,z,lift+(.0006 if col==0 else 0.)))
                    color.append(np.array(tint)*(1. if col==0 else .72))
                if row:
                    for j in (index,index+1):
                        if side>0:
                            tri.extend([(j-3,j-2,j),(j,j-2,j+1)])
                        else:
                            tri.extend([(j-3,j,j-2),(j,j+1,j-2)])
        for edge in (-1.,1.):
            e = edge*.024
            ribbon(e,.047,e,.104,.013,.0013,[.038,.053,.069],14)
            for i in range(8):
                z = .047+i*.007
                ribbon(e*1.16,z,e*1.16,z+.004,.0017,.0026,[.39,.32,.205],2)
            for i in range(4):
                z = .047+i*.013
                ribbon(e,z,-e,z+.012,.005,.0033+edge*.00085,[.71,.625,.465],12)
        ribbon(-.024,.099,.024,.099,.005,.0035,[.71,.625,.465],12)
        ribbon(-.031,.109,.031,.109,.003,.0017,[.29,.28,.22],16)

    p,joints,weights = [],[],[]
    for x,z,lift in samples:
        dx,dz = x-a[:,0],z-a[:,2]
        r = (dx*v[:,2]-dz*v[:,0])*inv
        s = (dz*u[:,0]-dx*u[:,2])*inv
        inside = (inv!=0)&(r>=-1.e-8)&(s>=-1.e-8)&(r+s<=1.00000001)
        y = np.where(inside,a[:,1]+r*u[:,1]+s*v[:,1],-1.)
        i = y.argmax()
        if y[i]<.035:
            raise ValueError(f"Instep projection missed at {x}, {z}")
        p.append([x,y[i]+lift,z])
        joint = piece["j"][faces[i]].reshape(-1)
        coeff = np.array([1.-r[i]-s[i],r[i],s[i]])[:,None]
        w = np.bincount(joint,weights=(piece["w"][faces[i]]*coeff).reshape(-1),minlength=53)
        best = np.argsort(-w)[:4]
        w = np.maximum(w[best],0.)
        joints.append(np.where(w>0,best,0))
        weights.append(w/w.sum())
    for key,value in (("p",p),("tri",tri),("rgb",color),("j",joints),("w",weights)):
        piece[key] = np.vstack((piece[key],value))


def _trainers(points, joints, weights, triangles):
    """Share the approved outsole and ankle edge, reshape the textile upper."""
    idx, local = np.unique(triangles[points[triangles,1].mean(1)<SHOE_Y],return_inverse=True)
    piece = dict(name="shoes_sneakers",p=points[idx].astype(float),tri=local.reshape(-1,3),
                 j=joints[idx],w=weights[idx])
    x,y,z = piece["p"].T
    fit = _smooth(y,.033,.056)*(1.-_smooth(y,.071,.093))
    border,_ = _border(points,triangles,SHOE_Y,1,False)
    fit[np.isin(idx,border)] = 0.
    x += (x-.109*np.sign(x))*.065*fit
    y -= .005*fit*_smooth(z,.012,.074)
    canvas = np.tile([.044,.080,.117],(len(y),1))
    canvas += .029*_smooth(z,.027,.074)[:,None]
    stripe = 1.-_smooth(abs(z-y*.64+.048),.006,.013)
    canvas += stripe[:,None]*[.264,.194,.106]
    sole = 1.-_smooth(y,.021,.032)
    toe = _smooth(z,.102,.122)
    heel = 1.-_smooth(z,-.069,-.045)
    rand = np.maximum(toe,heel)
    canvas = canvas*(1.-rand[:,None])+rand[:,None]*[.042,.043,.04]
    canvas = canvas*(1.-sole[:,None])+sole[:,None]*[.41,.373,.302]
    piece["rgb"] = canvas*(.31+.69*_smooth(y,.005,.016))[:,None]
    _shoe_detail(piece)
    piece["n"] = _normals(piece["p"],piece["tri"])
    return piece


def _neck(sex):
    """Capped lining under the hair and above the legacy shirt collar."""
    rings = [
        # height, x radius, back, front, fraction attached to head
        (1.43, .042,-.075, .025,.00),
        (1.465,.055,-.087, .033,.00),
        (1.49, .056,-.083, .037,.00),
          (1.51, .052,-.075, .035,.10),
          (1.526,.050,-.073, .034,.24),
          (1.54, .050,-.072, .034,.49),
          (1.55, .051,-.071, .035,.69),
          (1.56, .052,-.070, .036,.85),
          (1.57, .052,-.070, .039,.96),
          (1.58, .052,-.072, .041,1.0),
          (1.59, .053,-.077, .042,1.0),
          (1.61, .050,-.082, .042,1.0),
    ]
    count = 32
    p,tri,w,rgb = [],[],[],[]
    for row,(y,r,back,front,head) in enumerate(rings):
        for col in range(count):
            a = 2.*np.pi*col/count
            p.append([r*np.sin(a),y,.5*((front+back)+(front-back)*np.cos(a))])
            chest = min(1.-head, max(0., (1.50-y)/.07)*.78)
            w.append([1.-head-chest,head,chest,0.])
            rgb.append(_skin(sex)*(.88+.07*np.cos(a)))
            if row:
                lo = (row-1)*count+col
                hi = (row-1)*count+(col+1)%count
                tri.extend([(lo,hi,lo+count),(hi,hi+count,lo+count)])
    # End caps stay inside the shirt and jaw.
    for i in range(1,count-1):
        base = (len(rings)-1)*count
        tri.extend([(0,i+1,i),(base,base+i,base+i+1)])
    p,tri,w = np.array(p),np.array(tri),np.array(w)
    j = np.tile([31,32,11,0],(len(p),1))
    j[w<=0] = 0
    result = dict(name="neck_liner",p=p,tri=tri,j=j,w=w,rgb=np.array(rgb))
    neckline(result,sex)
    result["n"] = _normals(p,tri)
    return result

def _border(points, triangles, level, axis, positive):
    """Obtain the directed edges of triangles retained after a centroid cut.

    Vertex positions weld UV seams, preventing a stray curtain down every
    UV island. Retain the original index and skin at the connection itself.
    """
    v = np.abs(points[:,0]) if axis == 0 else points[:,1]
    test = v[triangles].mean(axis=1)
    t = triangles[(test>=level) if positive else (test<level)]
    t = t[np.min(v[t],axis=1)<level+.075]
    t = t[np.max(v[t],axis=1)>level-.075]
    if not len(t):
        raise ValueError("Empty cut at "+str(level))
    segments = np.vstack((t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]))
    # The opposite side of a real cut straddles the same two source vertices.
    other = triangles[(test<level) if positive else (test>=level)]
    other = other[(np.max(v[other],axis=1)>level-.075)&
                  (np.min(v[other],axis=1)<level+.075)]
    opposite = np.vstack((other[:,[0,1]],other[:,[1,2]],other[:,[2,0]]))
    _, weld = np.unique(np.round(points,6),axis=0,return_inverse=True)
    weld = weld.reshape(-1)
    def keys(a):
        u,b = np.sort(weld[a],axis=1).T
        return u.astype(np.int64)*len(points)+b
    kept = segments[np.isin(keys(segments),keys(opposite))]
    ids, remap = np.unique(kept,return_inverse=True)
    if not len(ids):
        raise ValueError("Missing seam at "+str(level))
    return ids,remap.reshape(-1,2)


def _strip(name, source, seam, layers, tint, shade):
    """Extrude the exact seam into the adjoining garment's hidden volume."""
    points, joints, weights = source
    ids,edges = seam
    count = len(ids)
    p = [points[ids]]
    j = [joints[ids]]
    w = [weights[ids]]
    tri = []
    for row,(coords, joint) in enumerate(layers):
        p.append(coords)
        if joint is None:
            j.append(joints[ids])
            w.append(weights[ids])
        else:
            bones = np.zeros_like(joints[ids])
            bones[:,0] = joint
            j.append(bones)
            w.append(np.tile([1.,0.,0.,0.],(count,1)))
        a,b = edges.T+row*count
        tri.extend((np.column_stack((b,a,a+count)), np.column_stack((a+count,b+count,b))))
    p,tri = np.vstack(p),np.vstack(tri)
    rgb = np.repeat(np.array(shade),count)[:,None]*np.asarray(tint)
    return dict(name=name,p=p,j=np.vstack(j),w=np.vstack(w),tri=tri,
                rgb=np.clip(rgb,0.,1.),n=_normals(p,tri))


def _sock_cuff(piece,sex):
    """Round knit tubes overlap the shoe lining and turn in around the shins."""
    p,tri,rgb,bones = [],[],[],[]
    offset = len(piece["p"])
    count = 48
    female = sex=="female"
    cuff = .284 if female else .258
    # Height, radii and relative brightness of each row of the knitted cuff.
    rows = [(.114,.023,.025,.46),(.137,.034,.039,.73),
            (.157,.033,.038,.95),(.163,.034,.039,.82),
            (.177,.032,.037,.91),(.198,.034,.039,.84),
            (cuff-.037,.037,.043,1.),(cuff-.031,.040,.046,.69),
            (cuff-.025,.041,.047,1.),(cuff-.021,.041,.047,2.25),
            (cuff-.017,.042,.048,2.25),(cuff-.014,.042,.048,.88),
            (cuff-.005,.043,.049,1.),(cuff,.043,.049,.79),
            (cuff+.001,.040,.046,.62),(cuff,.023,.026,.41)]
    for side in (-1,1):
        for row,(y,rx,rz,light) in enumerate(rows):
            blend = float(_smooth(y,.12,cuff))
            cx = side*(.109+blend*(.008 if female else .001))+.003*(1.-blend)*side
            if female and side<0:
                cx += .003*blend
            for col in range(count):
                a = 2.*np.pi*col/count
                rib = .0005*(col%2)
                ripple = .00075*np.sin(a*5.+row*.5)*(.2 if row>=7 else 1.)
                p.append([cx+(rx+rib+ripple)*np.sin(a),y,
                          -.041+.003*blend+(rz+rib+ripple)*np.cos(a)])
                bones.append([2 if side>0 else 6,0,0,0])
                rgb.append(np.array([.051,.056,.059])*light*(1.-.13*(col%2)))
                if row:
                    i = offset+len(p)-1
                    k = i+1 if col<count-1 else i+1-count
                    tri.extend([(i-count,k-count,i),(k-count,k,i)])
    weights = np.tile([1.,0.,0.,0.],(len(p),1))
    for key,value in (("p",p),("tri",tri),("rgb",rgb),("j",bones),("w",weights)):
        piece[key] = np.vstack((piece[key],value))
    piece["n"] = _normals(piece["p"],piece["tri"])
    return piece


def _bridges(sex, points, joints, weights, triangles):
    source = points,joints,weights
    # Connect the fixed trousers to either alternate top, including the
    # underside lip that becomes visible when the actor stoops.
    seam = _border(points,triangles,WAIST_Y,1,False)
    x,y,z = points[seam[0]].T
    def waist(factor,h,back_shift=0.):
        # The male trousers have a large rear pocket. Taper its continuation
        # under the shirt instead of pulling the entire waistband forward.
        dz = back_shift*(1.-_smooth(z,-.12,.012)) if sex=="male" else 0.
        return np.column_stack((x*factor,np.broadcast_to(h,x.shape),z*factor+dz))
    pants = [.021,.022,.025] if sex=="male" else [.041,.036,.026]
    yield _strip("waist_bridge",source,seam,[
        (waist(.887,y+.020,.023),None),
        (waist(.79,.926,.032),None),
        (waist(.767,.966,.030),0),
        (waist(.694,1.009,.027),0),
    ],pants,[1.,1.,1.08,.76,.60])

    # Conversely turn the edge of the approved shell inward into new shorts.
    # The neutral inner hem remains shaded beneath the coloured outer layer.
    seam = _border(points,triangles,WAIST_Y,1,True)
    x,y,z = points[seam[0]].T
    yield _strip("hem_bridge",source,seam,[
        (waist(.94,y+.006),None),
        (waist(.76,y+.041),None),
    ],[.07,.073,.072],[1.,.74,.5])

    # Recreate each trouser-to-shoe interface as a sock, fitted separately
    # to the different ankle centre lines on the left and right.
    seam = _border(points,triangles,SHOE_Y,1,False)
    x,y,z = points[seam[0]].T
    side = np.sign(x)
    xc = .109*side
    tibia = np.where(side>0,2,6)
    def ankle(factor,h):
        return np.column_stack((xc+(x-xc)*factor,np.broadcast_to(h,x.shape),
                                -.041+(z+.041)*factor))
    layers = [(ankle(.83,y+.009),None),(ankle(.58,.131),tibia),
              (ankle(.27,.152),tibia)]
    lining = _strip("ankle_bridge",source,seam,layers,[.051,.056,.059],[.86,.7,.9,.72])
    yield _sock_cuff(lining,sex)


def _wrists(sex, arm):
    """Extend the donor's actual open loops. Both sides of the joint share skin weights and normals."""
    p = arm["p"]
    seam = boundary(arm)
    seam = seam[(abs(p[seam,0])>.60).all(axis=1)]
    # Weld UV splits, then redistribute the uneven steps of the cut along
    # each directed edge loop. A polar sort would flip the short return edges.
    _,source,weld = np.unique(p.round(6),axis=0,return_index=True,return_inverse=True)
    border,local = np.unique(weld.ravel()[seam],return_inverse=True)
    ids = source[border]
    x,y,z = p[ids].T
    side = np.sign(x)
    cy,cz = 1.474+.004*side,-.066-.004*side
    angle = np.arctan2((z-cz)/.025,(y-cy)/.021)
    nxt = dict(local.reshape(-1,2))
    for sign in [-1,1]:
        ring = np.flatnonzero(side==sign)
        order = [ring[0]]
        for _ in range(1,len(ring)):
            order.append(nxt[order[-1]])
        if len(set(order))!=len(ring) or nxt[order[-1]]!=order[0]:
            raise ValueError("Unexpected wrist boundary")
        phase = np.unwrap(angle[order])
        steps = np.sign(phase[-1]-phase[0])*np.arange(len(order))*2.*np.pi/len(order)
        angle[order] = steps+np.mean(phase-steps)
    rim = np.column_stack([.67*side,cy+.021*np.cos(angle),cz+.025*np.sin(angle)])
    for key,xyz in zip(border,rim):
        p[weld.ravel()==key] = xyz
    if sex=="female":
        end_y,end_z = np.where(side<0,1.455,1.474),np.where(side<0,-.084,-.071)
    else:
        end_y,end_z = np.where(side<0,1.477,1.482),np.where(side<0,-.062,-.075)
    points,joints,weights,tri = [p[ids]],[arm["j"][ids]],[arm["w"][ids]],[]
    profile = [(.682,.021,.025),(.690,.020,.026),(.699,.020,.027),
               (.705,.020,.028),(.711,.020,.029),(.718,.020,.030),
               (.724,.019,.027),(.730,.015,.021)]
    for r,(pos,ry,rz) in enumerate(profile):
        mix = _smooth(pos,.662,.722)
        bump = .002*np.exp(-((pos-.69)/.011)**2)*np.maximum(0.,-np.sin(angle))**10
        points.append(np.column_stack([side*pos,cy+(end_y-cy)*mix+ry*np.cos(angle),
                                       cz+(end_z-cz)*mix+(rz+bump)*np.sin(angle)]))
        palm = np.interp(pos,[.659,.688,.708,.73],[.12,.51,.78,.97])
        elbow = np.where(side<0,35,14)
        joints.append(np.column_stack([elbow,elbow+1,np.zeros((len(ids),2),int)]))
        weights.append(np.tile([1.-palm,palm,0.,0.],(len(ids),1)))
        a,b = local.reshape(-1,2).T+r*len(ids)
        tri.extend([np.column_stack([b,a,a+len(ids)]),np.column_stack([b,a+len(ids),b+len(ids)])])
    pts,t = np.vstack(points),np.vstack(tri)
    # Average all UV splits at the common border before exporting the two pieces.
    combined = np.vstack([arm["tri"],t+len(p)])
    normal = _normals(np.vstack([p,pts]),combined)
    arm["n"] = normal[:len(p)]
    return dict(name="wrist_bridge",p=pts,tri=t,j=np.vstack(joints),w=np.vstack(weights),
                rgb=np.tile(_skin(sex),(len(pts),1)),n=normal[len(p):])


def wardrobe(sex, points, joints, weights, triangles):
    """Return one skinned mesh per region, garment and overlap seam."""
    if sex not in ("male","female"):
        raise ValueError("Unrecognized survivor: "+str(sex))
    legacy = Glb(LEGACY)
    parts = [_body(legacy,sex,name) for name in BODY]
    parts.append(_wrists(sex,next(v for v in parts if v["name"]=="body_forearm")))
    parts += [_upper(legacy,sex,name) for name in ("tee","hoodie","base")]
    parts += [_lower(legacy,sex,name) for name in ("shorts","base")]
    parts += [_trainers(points,joints,weights,triangles),_neck(sex)]
    parts.extend(_bridges(sex,points,joints,weights,np.asarray(triangles,dtype=int).reshape(-1,3)))
    for item in parts:
        n = len(item["p"])
        for key,columns in (("p",3),("n",3),("j",4),("w",4),("rgb",3)):
            values = item[key]
            if values.shape != (n,columns) or not np.isfinite(values).all():
                raise ValueError(f'{item["name"]} malformed {key}')
        if item["tri"].max()>=n or item["tri"].min()<0:
            raise ValueError(f'{item["name"]} invalid triangle index')
        if not np.allclose(item["w"].sum(axis=1),1.) or np.min(item["w"])<-.000001:
            raise ValueError(f'{item["name"]} invalid skin')
    return parts

