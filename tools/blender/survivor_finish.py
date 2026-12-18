"""Finish interchangeable knitwear and bind the neck and sleeves to the study rig."""
import numpy as np
from survivor_rig import smooth


def boundary(mesh):
    """Return actual open edges, ignoring the duplicate vertices of UV seams."""
    p,t = mesh["p"],mesh["tri"]
    edges = np.vstack([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]])
    _,ids = np.unique(p.round(6),axis=0,return_inverse=True)
    key = np.sort(ids.ravel()[edges],axis=1)
    _,index,count = np.unique(key,axis=0,return_index=True,return_counts=True)
    return edges[index[count==1]]


def trim(mesh, edges, paths, shades, base):
    """Sew a rolled rib or recessed facing onto the edge with matching weights."""
    if not len(edges):
        raise ValueError("Missing binding on "+mesh["name"])
    ids,inv = np.unique(edges,return_inverse=True)
    a,b = inv.reshape(-1,2).T
    start = len(mesh["p"])
    n = len(ids)
    tri = [mesh["tri"]]
    for r in range(len(paths)-1):
        u,v = start+n*r+a,start+n*r+b
        tri.extend([np.column_stack([v,u,u+n]),np.column_stack([v,u+n,v+n])])
    mesh["tri"] = np.vstack(tri)
    for key in ("p","uv","j","w","rgb"):
        if key not in mesh:
            continue
        source = mesh[key]
        if key=="p":
            rows = [coords[ids] for coords in paths]
        elif key=="rgb":
            rows = [np.broadcast_to(np.array(base)*f,(n,3)) for f in shades]
        else:
            rows = [source[ids]]*len(paths)
        mesh[key] = np.vstack([source,*rows])


def knitwear(mesh,sex,role):
    """Round the neck opening and add separate neck, cuff and hem bindings."""
    p = mesh["p"]
    x,y,z = p.T
    e = boundary(mesh)
    centre = p[e].mean(axis=1)
    neck = e[(abs(centre[:,0])<.106)&(centre[:,1]>1.442)]
    cuff = e[abs(centre[:,0])>(.60 if role=="hoodie" else .29)]
    hem = e[centre[:,1]<.957]
    ax = abs(x)
    # Keep the high hip of the fitted walking shorts inside the jersey.
    x *= 1.+.025*smooth(ax,.072,.158)*(1.-smooth(y,.96,1.10))
    if role!="hoodie":
        # A slightly lower front neckline improves the fit under the chin.
        ring = (1.-smooth(ax,.081,.14))*smooth(y,1.395,1.482)
        y -= ring*smooth(z,-.072,.015)*.016
        # Raise the donor's dropped neckline to meet the ribbed binding.
        if sex=="female":
            y += .021*ring
    if role!="hoodie" and sex=="female":
        # Keep the lower front clear of the walking shorts on either hip.
        z += .013*smooth(z,.012,.091)*(1.-smooth(y,.899,1.02))
    # Relax the stock boxy sleeve cap. Keep the sleeve opening closed on the arm.
    y -= .014*np.exp(-((ax-.208)/.055)**2)*smooth(y,1.47,1.51)
    shade = {"hoodie":[.166,.071,.033],"tee":[.068,.144,.206],"base":[.037,.062,.088]}[role]
    if role!="hoodie":
        radial = np.column_stack([x,np.zeros(len(p)),z+.032])
        radial /= np.maximum(np.linalg.norm(radial,axis=1,keepdims=True),1.e-5)
        paths = [p+d*radial+[0,h,0] for d,h in
                 [(0.,0.),(-.009,-.004),(-.028,-.015),(-.043,-.022)]]
        trim(mesh,neck,paths,[.81,.6,.51,.41],shade)
    # Returned hems wrap around the open boundary instead of ending as thin sheets.
    sign = np.sign(x)
    radial = np.column_stack([np.zeros(len(p)),y-1.474-.004*sign,z+.066+.004*sign])
    radial /= np.maximum(np.linalg.norm(radial,axis=1,keepdims=True),1.e-5)
    pull = np.column_stack([sign,np.zeros((len(p),2))])
    paths = [p+pull*d+radial*h for d,h in
             [(-.012,-.004),(-.009,.002),(-.007,.0035),(-.005,.0025),
              (.001,.002),(.004,.001),(.005,-.003),(.003,-.011)]]
    trim(mesh,cuff,paths,[.55,.73,1.2,.78,.9,1.05,.53,.36],shade)
    radial = np.column_stack([x,np.zeros(len(p)),z+.014])
    radial /= np.maximum(np.linalg.norm(radial,axis=1,keepdims=True),1.e-5)
    # Extend from the actual edge. A second facing laid over the shirt can
    # break through the first layer as the hips flex.
    paths = [p+d*radial+[0,h,0] for d,h in
             [(0.,0.),(.0006,-.001),(.001,-.002),(.0006,-.003),(.0004,-.004),
              (-.001,-.005),(-.006,-.006),(-.012,-.004)]]
    trim(mesh,hem,paths,[1.52,1.43,1.94,1.31,1.18,.93,.68,.54],shade)
    # Restrained folds where the cloth bunches at the waist and below the arms.
    x,y,z=mesh["p"].T
    waist = np.exp(-((y-1.03)/.128)**2)
    under = np.exp(-((abs(x)-.145)/.057)**2-((y-1.327)/.098)**2)
    t = y*93.+x*13.+1.8*np.sin(x*18.+z*12.)+.75*np.sin(30.*y)
    folds = (.0026*waist+.0028*under)*(np.sin(t)+.42*np.cos(t*1.76))
    z += folds*np.tanh((z+.016)*15.)
    x += folds*np.tanh(x*10.)
    mesh["rgb"] *= np.clip(1.+folds[:,None]*64.,.76,1.28)
    if role != "hoodie":
        crew_neck(mesh,shade,sex)
    if role != "base":
        front_pocket(mesh,role)


def neckline(mesh, sex):
    """Model the sternomastoid and trapezius beneath the shirt and hairline."""
    p = mesh["p"]
    x,y,z = p.T
    female = sex=="female"
    if female:
        x *= .92
    x += (.003 if female else -.003)*smooth(y,1.465,1.55)
    z += (.005 if female else .0)*smooth(y,1.465,1.55)
    # Taper under the jaw. Blend down to a wider base inside the clothing.
    flare = 1.-smooth(y,1.434,1.505)
    x *= 1.+.14*flare
    z += .013*(1.-smooth(z,-.078,-.032))*(1.-smooth(y,1.502,1.56))
    upper = smooth(y,1.523,1.587)
    z -= .003*upper*(1.-smooth(z,-.07,-.018))
    z += .014*smooth(y,1.492,1.553)*smooth(z,-.016,.027)
    y += .014*smooth(y,1.56,1.61)
    muscle = np.exp(-((abs(x)-.026-.28*(y-1.475))/.010)**2)*smooth(z,-.048,.02)
    z += .003*muscle
    occlusion = smooth(y,1.502,1.578)
    tone = np.array([.428,.211,.132] if female else [.385,.177,.098])
    mesh["rgb"] = tone*((.88+.06*muscle)*(1.-.36*occlusion))[:,None]

def add_grid(mesh, pos, rgb, j, w, uv, closed=False):
    """Append a skinned patch to its garment so dyes and deformation are shared."""
    p = np.asarray(pos)
    r,c = p.shape[:2]
    index = np.arange(r*c).reshape(r,c)+len(mesh["p"])
    if closed:
        index = np.column_stack([index,index[:,0]])
    a,b,d,e = index[:-1,:-1],index[:-1,1:],index[1:,:-1],index[1:,1:]
    tri = np.stack((a,b,d,b,e,d),axis=2).reshape(-1,3)
    mesh["tri"] = np.vstack([mesh["tri"],tri])
    for key,rows,cols in (("p",p,3),("rgb",rgb,3),("j",j,4),("w",w,4),("uv",uv,2)):
        if key in mesh:
            mesh[key] = np.vstack([mesh[key],np.reshape(rows,(-1,cols))])


def crew_neck(mesh,tone,sex):
    """A continuous neckband with a fold toward the skin and two stitch rows."""
    rows = [(.58,-.103,.6),(.96,-.062,1.16),(1.14,-.022,1.03),
            (1.16,-.006,.84),(1.15,.001,.82),(1.13,.005,1.06),
            (1.10,.004,.83),(1.015,.006,.91),(.99,.007,1.19),(.969,.006,.78),
            (.95,.003,.73),(.91,-.006,.57),(.69,-.032,.39)]
    points,colors,uv,j,w = [],[],[],[],[]
    for i,(rad,h,value) in enumerate(rows):
        for k,a in enumerate(np.arange(64)*np.pi/32.):
            front = .5+.5*np.cos(a)
            rise = 1.521 if sex=="male" else 1.518
            y = rise-.046*front**2+.003*np.cos(2.*a)+h-.015
            points.append([rad*.068*np.sin(a),y,-.023+rad*.074*np.cos(a)])
            colors.append(np.array(tone)*value*(.94+.06*(k%2))*(1.+1.47*smooth(rad,1.07,1.20)))
            uv.append([.11+k*.001,.48+i*.001])
            j.append([31,11,0,0])
            w.append([.68,.32,0.,0.])
    add_grid(mesh,np.asarray(points).reshape(-1,64,3),colors,j,w,uv,True)


def front_pocket(mesh,role):
    """Project sewn details onto the actual garment with interpolated skin weights."""
    from mathutils.bvhtree import BVHTree
    from mathutils.interpolate import poly_3d_calc
    from mathutils import Vector
    tree = BVHTree.FromPolygons(mesh["p"].tolist(),mesh["tri"].tolist(),all_triangles=True)
    hoodie = role=="hoodie"
    tone = np.array([.47,.204,.073] if hoodie else [.128,.25,.334])
    def sew(grid,base,depth):
        points,colors,j,w,uv = [],[],[],[],[]
        for row in grid:
            for x,y,value in row:
                hit,n,index,dist=tree.ray_cast((x,y,.38),(0.,0.,-1.),.36)
                if hit is None:
                    raise ValueError(f"Pocket outside {role} at {(x,y)}")
                ids = mesh["tri"][index]
                coords = [Vector(p) for p in mesh["p"][ids]]
                coeff = np.clip(poly_3d_calc(coords,hit),0.,1.)
                weights = np.bincount(mesh["j"][ids].astype(int).ravel(),
                                      (mesh["w"][ids]*coeff[:,None]).ravel(),minlength=53)
                ix = np.argsort(-weights)[:4]
                j.append(ix)
                w.append(weights[ix]/weights[ix].sum())
                points.append([x,y,hit.z+depth+.001*value])
                uv.append(coeff@mesh["uv"][ids])
                colors.append(base*value)
        add_grid(mesh,np.asarray(points).reshape(len(grid),-1,3),colors,j,w,uv)
    grid = []
    for v in np.linspace(0.,1.,25):
        if hoodie:
            half = .121-.056*smooth(v,.21,.96)
            centre = 0.
            y = .963+.181*v
        else:
            half,centre = .047,.078
            y = 1.228+.117*v
        row = []
        for u in np.linspace(-1.,1.,41):
            h = y if hoodie else y+.019*abs(u)*(1.-v)**5
            border = 1. if abs(u)>.96 or v<.02 else .0
            shade = 1.-.36*border+.32*(abs(abs(u)-.90)<.015)+.28*(.92<v<.98)-.23*(v>.98)
            row.append((centre+half*u,h,shade*(.98+.08*np.sin(9*u+2*v))))
        grid.append(row)
    sew(grid,tone,.0035)
    # A folded, unbranded canvas tab at the pocket edge.
    x0,y0 = (.021,1.127) if hoodie else (.082,1.313)
    sew([[(x0+.028*u,y0+.012*v,.68 if v in (0.,1.) else 1.) for u in np.linspace(0.,1.,9)]
         for v in (0.,.15,.85,1.)],np.array([.31,.17,.083]),.0065)


