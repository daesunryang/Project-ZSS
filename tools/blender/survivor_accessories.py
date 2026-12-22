"""Fitted accessories for the fixed T-pose survivor pilots.

Coordinates are in metres in the original +Y up, +Z forward glTF space.
Every patch is bound to the same joints as the parts it follows.
"""
from math import cos, sin, pi, sqrt, exp
import numpy as np
from mathutils.bvhtree import BVHTree


HEAD = 32
CHEST = 11
INK = np.array([.016, .019, .022])
STEEL = np.array([.225, .207, .17])
HAIR = np.array([.042, .023, .015])
WEBBING = np.array([.039, .046, .043])
CORDURA = np.array([.095, .112, .089])
LEATHER = np.array([.27, .134, .058])
PIPING = np.array([.219, .244, .194])
TAU = 2. * pi


def _unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-10)


class _Part:
    """Accumulate indexed, smooth-sided tubes, panels, and fabric trim."""

    def __init__(self, name, bone=HEAD):
        self.name = name
        self.bone = bone
        self.points = []
        self.colors = []
        self.faces = []

    def sheet(self, points, rgb, loop=False, flip=False):
        p = np.array(points, dtype=float)
        rows, cols = p.shape[:2]
        indices = np.arange(p.size // 3).reshape(rows, cols) + len(self.points)
        if loop:
            indices = np.column_stack((indices, indices[:,0]))
        a, b = indices[:-1,:-1], indices[:-1,1:]
        c, d = indices[1:,1:], indices[1:,:-1]
        faces = np.stack((a,b,c,a,c,d), axis=-1).reshape(-1,3)
        self.faces.extend(faces[:,::-1] if flip else faces)
        self.points.extend(p.reshape(-1,3))
        self.colors.extend(np.broadcast_to(rgb, p.shape).reshape(-1,3))

    def tube(self, path, radius, color, steps=6):
        p = np.array(path, dtype=float)
        tangent = _unit(np.gradient(p, axis=0))
        u = np.eye(3)[np.argmin(np.abs(tangent[0]))]
        frames = []
        for axis in tangent:
            u = _unit(u - axis * np.dot(axis,u))
            frames.append((u,np.cross(axis,u)))
        ring = np.arange(steps)*TAU/steps
        vectors = np.einsum('nij,ik->nkj',np.array(frames),np.array([np.cos(ring),np.sin(ring)]))
        r = np.broadcast_to(radius,len(path))
        self.sheet(p[:,None,:] + vectors*r[:,None,None],color,True)

    def rings(self, sections, center, rgb, count=32, power=1., pleats=0):
        """Rows are ordered from bottom to top. Use a rounded rectangle for packs."""
        pts, colors = [], []
        cx, cz = center
        for y,rx,rz,shade in sections:
            row, tint = [], []
            for i in range(count):
                t = TAU*i/count
                x = np.sign(sin(t))*abs(sin(t))**power
                z = np.sign(cos(t))*abs(cos(t))**power
                ridge = cos(pleats*t) if pleats else 0.
                row.append((cx+x*(rx+ridge*.00055), y, cz+z*(rz+ridge*.00055)))
                tint.append(rgb*shade*(1.+ridge*.115))
            pts.append(row)
            colors.append(tint)
        self.sheet(pts,colors,True)

    def done(self):
        n = len(self.points)
        j = np.zeros((n,4),dtype=np.uint16)
        w = np.zeros((n,4))
        j[:,0],w[:,0] = self.bone,1.
        return dict(name=self.name,p=np.asarray(self.points),tri=np.asarray(self.faces,dtype=np.int32),
                    rgb=np.clip(self.colors,0.,1.),j=j,w=w)


def _glasses(female, square=False):
    """Full-rim tortoiseshell frames with brass bridge, end pieces and ear hooks."""
    part = _Part("glasses_square" if square else "glasses_round")
    cx, y, z = (.006,1.655,.132) if female else (-.004,1.639,.108)
    acetate = np.array([.029,.019,.014])
    brass = np.array([.36,.216,.099])
    for s in (-1,1):
        eye = cx + s*.034
        ring = []
        for t in np.linspace(0,TAU,37):
            x = .027*np.sign(cos(t))*abs(cos(t))**.46 if square else .0265*cos(t)
            h = .017*np.sign(sin(t))*abs(sin(t))**.46 if square else .0204*sin(t)
            ring.append((eye+x, y+h+.066*s*x, z-.25*s*x-.005*(x/.0265)**2))
        # Taper the pads back to either side of the nose bridge.
        part.tube([(cx+s*.009,y+.004,z+.003),(cx+s*.011,y-.002,z-.003),
                   (cx+s*.012,y-.008,z-.010)], [.0016,.0028,.0023],acetate)
        part.tube(ring, .00245 if square else .00175, INK if square else acetate, 8)
        part.tube([(eye+s*.025,y+.004,z-.011),(cx+s*.069,y+.004,z-.014),
                   (cx+s*.075,y+.004,z-.02)],.0021,brass)
        part.tube([(cx+s*.074,y+.004,z-.019),(cx+s*.078,y+.004,z-.034),
                   (cx+s*.084,y-.002,.031),(cx+s*.083,y-.006,.009),
                   (cx+s*.080,y-.014,-.007),(cx+s*.078,y-.026,-.019)],
                  [.002,.0029,.0028,.003,.0034,.0016],acetate)
    part.tube([(cx+.008*t,y+.0045+.004*(1.-t*t),z+.009-.003*t*t)
               for t in np.linspace(-1,1,11)],.0016,brass,8)
    return part.done()


def _sun(female):
    """Curved smoke lenses, inset brass pins and a wraparound acetate frame."""
    part = _Part("glasses_sun")
    cx,cy,cz = (.006,1.655,.136) if female else (-.004,1.639,.112)
    acetate = np.array([.018,.016,.015])
    metal = np.array([.41,.286,.129])
    angles = np.arange(48)*TAU/48
    for s in (-1,1):
        def lens(u,v,d=0.):
            return [cx+s*(.035+.0285*u),cy+.021*v+.002*u+.002*u*u,
                    cz-.009*u-.004*u*u-.002*v*v+d]
        def curve(t,r):
            return [r*np.sign(cos(t))*abs(cos(t))**.72,
                    r*np.sign(sin(t))*abs(sin(t))**.76]
        rows,colors = [],[]
        for radius in [.001,.21,.48,.69,.81,.95,1.]:
            row,tint = [],[]
            for t in angles:
                u,v = curve(t,radius)
                row.append(lens(u,v))
                shade = .82+.48*v+.53*exp(-((v-.29+.19*u)/.12)**2)
                tint.append(np.array([.012,.03,.04])*shade)
            rows.append(row)
            colors.append(tint)
        part.sheet(rows,colors,True,s<0)
        part.tube(rows[-1]+[rows[-1][0]],.0031,acetate,9)
        part.tube([lens(*curve(a,1.02),.0006) for a in np.linspace(.44,2.73,21)],
                  .0039,acetate,9)
        part.tube([lens(.93,.45),(cx+s*.069,cy+.010,cz-.012),
                   (cx+s*.077,cy+.008,cz-.021),(cx+s*.081,cy+.004,.042),
                   (cx+s*.082,cy-.002,.012),(cx+s*.08,cy-.017,-.013),
                   (cx+s*.077,cy-.026,-.019)],[.0043,.0045,.0039,.0033,.003,.003,.0018],acetate,9)
        part.tube([(cx+s*.064,cy+.009,cz-.007),(cx+s*.067,cy+.009,cz-.007)],.0013,metal)
    part.tube([(cx+.008*t,cy+.005+.004*(1.-t*t),cz+.008-.002*t*t)
               for t in np.linspace(-1,1,13)],.0027,acetate,9)
    return part.done()


def _mask(female, tree):
    """Drape cotton across the nose and chin, tensioning it toward each ear."""
    part = _Part("mask_cloth")
    cotton = np.array([.031,.049,.064])
    cx, cy, front = (.006,1.584,.149) if female else (-.004,1.566,.125)
    grid, colors = [], []
    for v in np.linspace(0,1,21):
        row, shade = [], []
        for u in np.linspace(-1,1,49):
            a = abs(u)
            # Wrap around the jaw instead of projecting through the silhouette
            # where a straight front ray can fall off the side of the chin.
            angle = u*(1.13+.10*v)
            bottom = cy-.053+.058*a**1.65
            top = cy+.053-.023*a**.72
            y = bottom+(top-bottom)*v
            axis = np.array([sin(angle),0.,cos(angle)])
            pivot = np.array([cx,y,.035 if female else .016])
            hit = tree.ray_cast(tuple(pivot+axis*.21),tuple(-axis),.205)[0]
            nose = exp(-((v-.77)/.29)**2)
            radius = front-pivot[2]-.014+.018*nose-.039*(1.-v)**5
            radius += (0.074+.008*v-radius)*a**1.25
            if hit is not None:
                radius = max(radius,np.dot(np.asarray(hit)-pivot,axis)+.005)
            row.append(pivot+axis*radius)
            shade.append(cotton*(.91+.11*(1.-a)+.067*sin(v*pi*6)))
        grid.append(row)
        colors.append(shade)
    grid = np.array(grid)
    # Fair the radial distance, preserving clearance on curved cheeks.
    origin = np.array([cx,0.,.035 if female else .016])
    axes = grid-origin
    axes[:,:,1] = 0.
    depth = np.linalg.norm(axes,axis=2)
    axes /= depth[:,:,None]
    for _ in range(7):
        depth[:,1:-1] = np.maximum(depth[:,1:-1],(depth[:,:-2]+depth[:,2:])*.5)
        depth[1:-1] = np.maximum(depth[1:-1],(depth[:-2]+depth[2:])*.5)
    for i,v in enumerate(np.linspace(0,1,len(grid))):
        depth[i] += .0009*sin(v*pi*6)*sin(v*pi)
    grid[:,:,[0,2]] = (origin+axes*depth[:,:,None])[:,:,[0,2]]
    part.sheet(grid, colors)
    # Roll the hem beneath the chin rather than ending the centre seam in a point.
    edge = grid[0].copy()
    fold = np.maximum(0.,1.-np.linspace(-1.,1.,len(edge))**2)
    edge[:,1] += .005*fold
    edge[:,2] -= .018*fold
    edge[:,0] = cx+(edge[:,0]-cx)*.84
    part.sheet([edge,grid[0]],cotton*.68)
    for edge in (grid[0],grid[-1],grid[:,0],grid[:,-1],grid[:,24]):
        part.tube(edge,.00115,cotton*1.32)
    for s in (-1,1):
        idx = 0 if s<0 else -1
        ear = .024 if female else .007
        path = [grid[1,idx], (cx+s*.079,cy+.015,ear+.029),(cx+s*.082,cy+.032,ear+.008),
                (cx+s*.085,cy+.048,ear-.006),(cx+s*.085,cy+.060,ear-.003),
                (cx+s*.084,cy+.065,ear+.011),(cx+s*.081,cy+.061,ear+.025),grid[-2,idx]]
        part.tube(path,.00135,INK,8)
    return part.done()


def _hats(female):
    """Cut both hats for the unmodified study hair and leave the ponytail free."""
    cx,cz,rx,rz = (.006,.016,.103,.120) if female else (-.004,.006,.109,.128)
    low = 1.666 if female else 1.653
    cap = _Part("hat_cap")
    twill = np.array([.035,.059,.079])
    ranges = [(-.001,.898,.4),(0.,.995,.6),(.003,1.,.93),(.021,1.015,1.),(.048,1.,1.),
              (.077,.95,1.),(.103,.825,1.),(.122,.58,1.),(.135,.29,1.),(.139,.01,.8)]
    cap.rings([(low+h,rx*r,rz*r,t) for h,r,t in ranges], (cx,cz), twill,48)
    # Faded twill with slight puckering against each panel seam.
    for i,(x,y,z) in enumerate(cap.points):
        a = np.arctan2((x-cx)/rx,(z-cz)/rz)
        edge = (1.+cos(6*a))*.5
        factor = exp(-((y-low-.034)/.056)**2)
        warp = .014*factor*(sin(15*a+y*49)+.47*sin(22*a-y*71))-.01*edge**4
        cap.points[i] = (x+warp*(x-cx),y,z+warp*(z-cz))
        cap.colors[i] = cap.colors[i]*(1.+warp*6-.13*edge**6+.07*cos(a))
    for a in np.arange(6)*TAU/6:
        cap.tube([(cx+sin(a)*rx*r,low+h,cz+cos(a)*rz*r) for h,r,t in ranges],.0011,twill*1.45)
    # Embroidered ventilation eyelets inset on the four side panels.
    for a in (pi/2,-pi/2,5*pi/6,-5*pi/6):
        radial = np.array([sin(a)*rx,0.,cos(a)*rz])
        mid = np.array([cx,low+.074,cz])+radial*.963
        path = [mid+.0044*np.array([cos(a),0.,-sin(a)])*cos(t)
                + (.0044*np.array([0.,1.,0.])-.011*radial)*sin(t)
                for t in np.linspace(0.,TAU,13)]
        cap.tube(path,.00133,twill*1.65,5)
    cap.rings([(low+.137,.008,.008,.68),(low+.141,.008,.008,1.),(low+.143,.001,.001,.95)],
              (cx,cz),twill,12)
    # The visor tapers down at each temple and has two stitch rows.
    visor = []
    for v in np.linspace(0,1,7):
        row = []
        for u in np.linspace(-1,1,33):
            x = cx+rx*.854*u
            z = cz+rz*sqrt(1.-(.854*u)**2)+v*.068*sqrt(1.001-u*u)
            row.append((x,low+.007-.007*v-.013*u*u,z))
        visor.append(row)
    visor = np.array(visor)
    cap.sheet(visor,twill,flip=True)
    cap.sheet(visor-[0,.004,0],INK)
    cap.tube(visor[-1]-[0,.002,0],.0024,twill)
    for seam in visor[-3:-1]:
        cap.tube(seam+[0,.0002,0],.00058,twill*1.7,4)
    for s in [-1,1]:
        # Gold chevron on the crown, placed against the seam.
        cap.tube([(cx+s*.026,low+.038,cz+rz*.991),
                  (cx,low+.06,cz+rz*.998)],.0034,LEATHER*1.5)
    beanie = _Part("hat_beanie")
    wool = np.array([.29,.104,.042])
    dome = [(-.009,.99,.68),(.026,1.013,.97),(.067,1.,1.),(.097,.948,.97),
            (.13,.75,1.),(.149,.49,.98),(.157,.15,.92),(.156,.005,.6)]
    beanie.rings([(low+h,rx*r,rz*r,shade) for h,r,shade in dome],
                 (cx,cz),wool,144,pleats=36)
    band = [(-.009,.875,.38),(-.01,.999,.49),(-.008,1.043,.95),(.026,1.059,.98),
            (.035,1.039,1.05),(.036,1.,.68)]
    beanie.rings([(low+h,rx*r,rz*r,shade) for h,r,shade in band],
                 (cx,cz),wool,192,pleats=48)
    # The upper knit relaxes toward the rear above the turned cuff.
    for i,(x,y,z) in enumerate(beanie.points):
        a = np.arctan2((x-cx)/rx,(z-cz)/rz)
        crown = max(0.,(y-low-.036)/.121)
        warp = crown*(sin(a*8.-y*41.)+.33*sin(a*13.+y*74.))
        beanie.points[i] = (x+.003*warp,y+.0018*sin(4.*a)*min(1.,(abs(x-cx)+abs(z-cz))/.043),
                            z-.022*crown**2+.002*warp)
        beanie.colors[i] = beanie.colors[i]*(.94+.1*warp+.07*sin(17*a+14*y))
    patch = [(cx+rx*1.065*sin(a),cz+rz*1.067*cos(a)) for a in np.linspace(.19,.53,10)]
    beanie.sheet([[(x,low+h,z) for x,z in patch] for h in (-.0005,.027)],LEATHER)
    beanie.tube([(x,low+.013,z+.0008) for x,z in patch[2:-2]],.0021,INK)
    from survivor_outdoor import field_hat
    hats = [cap.done(),beanie.done(),field_hat(cx,cz,rx,rz,low)]
    for hat in hats:
        x,y,z = hat["p"].T
        # Seat the rear rim behind the ear, keep the brow clear at the front.
        slope = np.clip((z-cz)/rz,-1.,1.)
        y[:] = low+(y-low)*.935+(.016*slope+.007)*np.clip(1.-(y-low)/.135,0.,1.)
    return hats


def _hood():
    """Soft folded hood with a rolled rim and two hanging cords."""
    hood = _Part("top_hood",CHEST)
    cloth = np.array([.39,.182,.065])
    rows,colors = [],[]
    for radius,level,shade in [(.54,-.029,.23),(.67,.009,.34),(.84,.03,.62),
                               (.95,.040,.83),(.99,.042,1.02),(1.025,.04,.90),
                               (1.042,.037,1.18),(1.044,.034,.69),(1.055,.031,.79),
                               (1.068,.023,.99),(1.04,.012,.88),(.99,.004,.71),
                               (1.,-.004,.84),(.89,-.016,.65),(.72,-.046,.55),(.44,-.064,.39)]:
        row,tint = [],[]
        for t in np.arange(64)*TAU/64:
            back = (1.-cos(t))*.5
            x = radius*.127*sin(t)
            y = 1.47 + level + .043*sin(t)**2-.093*back**4*(radius-.39)*1.5
            y -= .013*max(0.,cos(t))**7*(1.+.26*sin(4*t))+.023*sin(t)**2
            z = -.041+radius*.155*cos(t)
            row.append([x,y+.005*sin(7*t),z])
            tint.append(cloth*shade*(.96+.08*sin(5*t)))
        rows.append(row)
        colors.append(tint)
    hood.sheet(rows,colors,True,True)
    # A continuous inner facing covers the cut neckline left by the donor hood.
    facing = []
    for rx,rz,h in [(.062,.064,1.457),(.068,.074,1.49),(.072,.078,1.495),
                    (.078,.089,1.491),(.097,.112,1.461),(.107,.128,1.427)]:
        facing.append([(rx*sin(a),h+.004*cos(5*a)-.014*cos(a),-.016+rz*cos(a))
                       for a in np.arange(64)*TAU/64])
    hood.sheet(facing,cloth*np.array([.58,.8,.94,1.,.86,.63])[:,None,None],True,True)
    for side in [-1,1]:
        end = 1.313+.014*side
        eye = np.array([side*.038,1.464,.119])
        ring = np.linspace(0.,TAU,21)
        for radius,thick,col in [(.006,.002,INK),(.005,.00125,STEEL)]:
            hood.tube([eye+[radius*sin(a),radius*cos(a),.001-side*.32*radius*sin(a)] for a in ring],thick,col)
        path = []
        for u in np.linspace(0.,1.,28):
            path.append(eye+[.007*sin(5*u+side)*u, (end-eye[1])*u,
                             .004+.037*u+.009*sin(pi*u)])
        hood.tube(path,.0032,[.24,.17,.098],8)
        hood.tube([path[-1],path[-1]+[0,-.011,.001],path[-1]+[0,-.013,.001]],
                  [.0037,.0037,.0028],STEEL,8)
    # Long hair rests against the roll and presses the rear folds inward.
    from survivor_rig import smooth
    result = hood.done()
    delta = np.zeros_like(result["p"])
    delta[:,2] = .035*smooth(-result["p"][:,2],.104,.214)
    result["fields"] = {"hood_fold":delta}
    return result


def _seat_straps(piece, posed, skin, bands):
    """Compress cloth beneath the padded face, only when the pack is shown."""
    from survivor_rig import smooth
    delta = np.zeros_like(posed)
    if piece["name"] == "outer_original":
        # Fold the standing collar toward the neck instead of crushing the
        # whole ridge down into the shoulder on narrow builds.
        x,y,z = posed.T
        fold = smooth(y,1.482,1.526)*smooth(-z,.046,.096)
        fold *= smooth(abs(x),.060,.100)*(1.-smooth(abs(x),.106,.131))
        delta[:,0] = -.014*np.sign(x)*fold
    for side,band in bands:
        # Use the same cross-sections on the cloth and the strap. The first
        # 28 rows wrap around the shoulder, then continue down the chest.
        selected = (posed[:,0]*side>.05)&(posed[:,0]*side<.202)&(posed[:,1]>1.245)
        x,y,z = posed[selected].T
        dy,dz = y-1.390,z+.034
        front = (dy<0)&(dz>0)
        theta = np.arctan2(dz,dy)
        station = np.where(front,27-dy/.015,(theta+1.62)*27/(pi/2+1.62))
        angles = np.clip(theta,-1.62,pi/2)
        normals = np.column_stack((np.zeros_like(x),np.cos(angles),np.sin(angles)))
        a = np.clip(station.astype(int),0,36)
        t = np.clip(station-a,0.,1.)[:,None,None]
        sections = band[a]*(1.-t)+band[a+1]*t
        # Interpolate between the actual seam positions, including both edges.
        across = side*sections[:,:,0]
        lateral = np.maximum(across[:,0]-x*side,side*x-across[:,-1])
        f = np.clip((across<x[:,None]*side).sum(axis=1)-1,0,3)
        n = np.arange(len(f))
        u = np.clip((x*side-across[n,f])/np.maximum(.0001,across[n,f+1]-across[n,f]),0.,1.)
        contact = sections[n,f]*(1.-u[:,None])+sections[n,f+1]*u[:,None]
        space = np.sum((contact-posed[selected])*normals,axis=1)
        tension = (1.-smooth(lateral,.004,.021))*smooth(station,0.,3.)*(1.-smooth(station,32.,36.))
        pressure = np.clip(.0058-space,0.,.043)*tension
        delta[selected] -= normals*pressure[:,None]
    piece.setdefault("fields",{})["pack_press"] = np.linalg.solve(
        skin[:,:3,:3],delta[:,:,None])[:,:,0]


def _strap(bag, side, garment, shell, cz):
    """Fit a padded band to the outer envelope of an individual garment."""
    # Start at the shoulder blade, pass the clavicle and descend to the buckle.
    # Five rays at each station preserve cross-slope without tracing tiny wrinkles.
    anchors, axes = [], []
    for a in np.linspace(-1.62,pi/2,28):
        # Follow the acromion outside the raised jacket collar.
        x = (.128 if garment=="top_hoodie" else .139) - .012*max(sin(a),0.)
        # Taper between the shoulder blade and the loaded crest.
        if garment in ("top_tee","top_base"):
            x -= .023*np.clip(-sin(a)*1.45,0.,1.)
        anchors.append((x,1.390,-.034,1.,0.,.024))
        axes.append((0.,cos(a),sin(a)))
    for h in np.linspace(1.375,1.225,11):
        offset = (.008 if garment=="top_hoodie" else .019)*((h-1.225)/.165)**2
        anchors.append((.108+offset+.002*(1.375-h)/.15,h,-.034,1.,0.,.024))
        axes.append((0.,0.,1.))
    buckle = len(axes)-4
    # Wrap the narrow webbing around the flank. Rotate the width axis
    # smoothly from horizontal on the chest to vertical near the waist.
    for a in np.linspace(.08,2.4,24):
        t = (a-.08)/2.32
        tilt = min(1.,t*3.7)*pi*.5
        h = 1.212-.154*(1.-(1.-t)**2)
        anchors.append((.110*max(0.,1.-a/1.06),h,.015,cos(tilt),sin(tilt),.014+.01*cos(tilt)))
        axes.append((side*sin(a),0.,cos(a)))
    offsets = np.array([-1.,-.83,0.,.83,1.])
    rows = []
    for (x,y,z,dx,dy,width),axis in zip(anchors,axes):
        row = []
        for u in offsets:
            p = np.array([side*(x+dx*u*width),y+dy*u*width,z])
            n = np.asarray(axis)
            hit = shell.ray_cast(tuple(p+n*.4),tuple(-n),.4)[0]
            d = np.dot(np.array(hit)-p,n) if hit is not None else .110
            row.append(p + n*(d+.0065+.0025*(1.-u*u)))
        rows.append(row)
    p = np.asarray(rows)
    # Tangent spans over the pockets and folds, never recessed into them.
    axis = np.array(axes)[:,None,:]
    raw = p.copy()
    for _ in range(3 if garment=="jacket" else 7):
        avg = p.copy()
        avg[1:-1] = (p[:-2]+p[2:])*.5
        avg[:,1:-1] = .6*avg[:,1:-1]+.2*(avg[:,:-2]+avg[:,2:])
        p = avg + axis*np.maximum(0.,((raw-avg)*axis).sum(axis=2,keepdims=True))
    # The pad spans little ridges instead of tracing each fold. Limit
    # cross-slope so the piping cannot stand vertically on a raised seam.
    for _ in range(2):
        p[1:32] = .25*p[:31]+.50*p[1:32]+.25*p[2:33]
    centre = p[:31,2:3].copy()
    slope = np.sum((p[:31]-centre)*axis[:31],axis=2,keepdims=True)
    p[:31] += axis[:31]*(np.clip(slope,-.024,.012)-slope)
    # Roll the loose side of the pad over the shoulder. Suppress the spikes
    # from the hard front lip of the scanned collar instead of tenting over it.
    inset = np.maximum(0.,((p[:31]-raw[:31])*axis[:31]).sum(2,keepdims=True))
    p[:31] -= axis[:31]*np.minimum(.017,.62*inset)
    if garment=="jacket":
        for _ in range(3):
            p[7:31] = .26*p[6:30]+.48*p[7:31]+.26*p[8:32]
        p[9:26] -= axis[9:26]*.003
        # Roll the inner piping up over the back seam of the raised collar.
        p[7:15,:2] += axis[7:15]*np.sin(np.linspace(0.,pi,8))[:,None,None]*.003
    elif garment in ("top_tee","top_base"):
        p[8:28] -= axis[8:28]*.0018
    contact = p.copy()
    # Sew both ends deep inside the pack.
    start = np.column_stack((side*(.090+.023*offsets),1.367+0.*offsets,cz+.003+0.*offsets))
    end = np.column_stack((side*.112+0.*offsets,1.052+.014*offsets,cz+.018+0.*offsets))
    p = np.concatenate(([start],p,[end]))
    k = buckle+1
    bag.sheet(p,WEBBING,flip=side>0)
    # A thin closed edge keeps the strap readable in silhouette.
    inner = p.copy()
    inner[1:-1] -= axis*.005
    bag.sheet(inner,WEBBING*.54,flip=side<0)
    for col in (0,-1):
        bag.sheet(np.stack((p[:,col],inner[:,col]),axis=1),INK)
        bag.tube(p[:,col],.0028,INK,5)
    for col in (1,-2):
        bag.tube(p[:k+3,col],.00094,PIPING*.65,4)
    # Follow the local slope of the chest, including the asymmetric jacket.
    for i in (k-1,k,k+1):
        bag.tube(p[i]+[0.,0.,.005],.003 if i==k else .004,STEEL if i==k else INK)
    for col in (0,-1):
        bag.tube(p[k-1:k+2,col]+[0.,0.,.005],.004,INK)
    return contact


def _fit_webbing(result, ranges, shell, posed, triangles, piece):
    """Transfer local garment influences to straps, including edging and buckles."""
    from mathutils import Vector
    from mathutils.interpolate import poly_3d_calc
    from survivor_rig import smooth
    for lo,hi in ranges:
        for i in range(lo,hi):
            p = result["p"][i]
            hit,_,face,d = shell.find_nearest(p)
            if hit is None or d>.065:
                continue
            ids = triangles[face]
            bary = np.clip(poly_3d_calc([Vector(q) for q in posed[ids]],hit),0.,1.)
            w = np.bincount(piece["j"][ids].ravel().astype(int),
                            (piece["w"][ids]*bary[:,None]).ravel(),minlength=53)
            # Keep the garment's shoulder and upper arm weights at the crest.
            # Keep the neck contribution of the inner seam as the torso bends.
            w[14:31] = 0.
            w[32] = 0.
            w[35:] = 0.
            if w.sum()<.001:
                continue
            amount = (1.-smooth(d,.023,.065))*smooth(p[2],-.194,-.145)
            old = np.bincount(result["j"][i],result["w"][i],minlength=53)
            w = old*(1.-amount)+w*(amount/w.sum())
            joints = np.argsort(-w)[:4]
            result["j"][i] = joints
            result["w"][i] = w[joints]/w[joints].sum()


def _backpack(female, garment, piece, rest):
    """Waxed canvas daypack, reinforced bottom, welt seams, bellows pocket."""
    # Trace the *worn* surface. A bind-pose trace misses the distortion
    # caused when the sleeves settle, and a whole-body trace hits the ears.
    points,triangles = piece["p"],piece["tri"]
    skin = np.einsum("ij,ijkl->ikl",piece["w"],rest[piece["j"]])
    posed = np.einsum("ijk,ik->ij",skin[:,:3,:3],points)+skin[:,:3,3]
    mask = abs(points[triangles,0]).mean(1)<.217
    shell = BVHTree.FromPolygons(posed.tolist(),triangles[mask].tolist(),all_triangles=True)
    bag = _Part("bag_pack", CHEST)
    straps = _Part("webbing_"+garment.removeprefix("top_"), CHEST)
    ranges = []
    bands = []
    cz = (-.224 if female else -.248) if garment=="jacket" else -.196
    y = 1.214
    sections = [(-.223,.009,.007,.6),(-.222,.108,.059,.67),(-.208,.139,.084,.82),
                (-.177,.15,.092,.9),(-.112,.152,.093,.99),(-.025,.15,.093,1.),
                (.131,.148,.094,1.),(.184,.135,.081,1.),(.21,.1,.057,1.),
                (.218,.061,.03,.9),(.219,.001,.001,.72)]
    bag.rings([(y+h,x,z,f) for h,x,z,f in sections],(0,cz),CORDURA,36,.52)
    bag.rings([(1.000,.14,.085,.7),(1.014,.149,.094,.94),(1.052,.154,.097,1.),
               (1.057,.15,.092,.73)],(0,cz),WEBBING,36,.54)
    pocket_z = cz-.101
    py = 1.153
    pocket = [(-.091,.022,.008,.55),(-.09,.107,.024,.81),(-.079,.122,.03,.93),
              (.051,.121,.031,1.),(.081,.11,.025,1.),(.089,.086,.019,.96),
              (.09,.004,.002,.86)]
    bag.rings([(py+h,x,z,f) for h,x,z,f in pocket],(0,pocket_z),CORDURA*1.13,32,.45)
    for s in (-1,1):
        # Elastic side pockets and zipper pull.
        bag.rings([(1.055,.007,.017,.72),(1.066,.034,.057,.81),(1.17,.033,.068,1.),
                   (1.179,.036,.07,.68),(1.184,.029,.061,.65)],(s*.148,cz),WEBBING,20,.73)
        bag.tube([(s*.142,1.031,cz-.055),(s*.149,1.085,cz-.065),(s*.148,1.319,cz-.064),
                  (s*.144,1.363,cz-.055),(s*.117,1.409,cz-.05),(s*.065,1.431,cz-.046),
                  (0.,1.434,cz-.042)],.0036,INK)
        bag.tube([(s*.113,1.076,pocket_z-.018),(s*.12,1.1,pocket_z-.02),
                  (s*.118,1.184,pocket_z-.021),(s*.109,1.215,pocket_z-.022),
                  (s*.101,1.22,pocket_z-.022),(0.,1.218,pocket_z-.025)],.003,INK)
        x = s*.099
        bag.tube([(x,1.216,pocket_z-.024),(x+s*.004,1.212,pocket_z-.036),
                  (x+s*.014,1.176,pocket_z-.039)], [.004,.0045,.0038],STEEL)
        start = len(straps.points)
        bands.append((s,_strap(straps,s,garment,shell,cz)))
        ranges.append((start,len(straps.points)))
    bag.tube([(-.053,1.423,cz),(-.042,1.459,cz),(-.028,1.464,cz),
              (.028,1.464,cz),(.042,1.459,cz),(.053,1.423,cz)],.008,WEBBING,8)
    # Small ochre leather maker patch, unbranded.
    bag.sheet([[(x,h,cz-.096) for x in [.041,-.041]] for h in [1.286,1.325]],LEATHER)
    for h in [1.293,1.318]:
        bag.tube([(-.032,h,cz-.097),(.032,h,cz-.097)],.00125,PIPING)
    # A GLB morph can change positions but cannot switch joint weights.
    # Bind the straps separately and keep the pack body common to every top.
    luggage,webbing = bag.done(),straps.done()
    for result in (luggage,webbing):
        _spine_weights(result)
    _fit_webbing(webbing,ranges,shell,posed,triangles[mask],piece)
    _seat_straps(piece,posed,skin,bands)
    for result in (luggage,webbing):
        mat = np.einsum("ij,ijkl->ikl",result["w"],rest[result["j"]])
        result["p"] = np.einsum("ijk,ik->ij",np.linalg.inv(mat[:,:3,:3]),result["p"]-mat[:,:3,3])
    return luggage,webbing


def _spine_weights(result):
    from survivor_rig import smooth
    h = result["p"][:,1]
    pelvis = smooth(h,.99,1.13)
    spine = smooth(h,1.09,1.21)
    ribs = smooth(h,1.18,1.34)
    result["j"][:] = [0,9,10,CHEST]
    result["w"] = np.column_stack((1.-pelvis,pelvis-spine,spine-ribs,ribs))


def _gloves(pieces, half=False):
    """Both cuts use the same welded normals and the live hand's skin weights."""
    from survivor_wardrobe import _normals
    from survivor_rig import smooth
    from survivor_trail import _half_gloves, WEB, TAN
    hand = next(m for m in pieces if m["name"]=="hands")
    wrist = next(m for m in pieces if m["name"]=="wrist_bridge")
    p,tri = hand["p"],hand["tri"]
    normal = _normals(p,tri)
    # Stop short of the bisector between facing surfaces in the finger webs.
    # UV splits at the same position must get exactly the same offset.
    tree = BVHTree.FromPolygons(p.tolist(),tri.tolist(),all_triangles=True)
    room = np.full(len(p),.0062 if half else .0042)
    gap_fraction = .21
    for i,(v,n) in enumerate(zip(p,normal)):
        for q,_,_,d in tree.find_nearest_range(v,room[i]/gap_fraction):
            along = (np.asarray(q)-v) @ n
            if d > 1.e-6 and along > 1.e-6:
                room[i] = min(room[i],gap_fraction*d*d/along)

    if half:
        shell = _half_gloves(hand,normal,room)
        base = [(0.,-.009,WEB),(.002,.005,WEB),(.005,.006,TAN*.60),(.007,.006,WEB)]
        lip = [(-.009,.006,WEB*1.4),(-.005,.004,WEB),(0.,-.015,WEB)]
    else:
        x = abs(p[:,0])
        shade = np.clip(.57+.46*normal[:,1]+.09*np.sin(215.*x),.28,1.)[:,None]
        rgb = shade*np.array([.144,.086,.044]) + (1.-shade)*INK
        rgb[x<.718] = WEBBING
        rgb[x>.816] *= .63
        # Feed the leather towards the fingertips on the inside of the bend.
        # A straight normal offset folds into the palm in the running fist.
        crease = smooth(-normal[:,1],.30,.85)*smooth(x,.750,.775)
        normal[:,0] += np.sign(p[:,0])*crease*(.50-.315*smooth(x,.790,.835))
        shell = dict(name="gloves_work",p=p+_unit(normal)*room[:,None],rgb=rgb,
                     tri=tri,j=hand["j"],w=hand["w"])
        base = [(0.,-.009,WEBBING*.55),(.002,.005,WEBBING*.8),(.012,.008,WEBBING*.91),
                (.017,.0085,WEBBING*.51),(.022,.008,WEBBING*.98)]
        lip = [(-.010,.007,WEBBING*.86),(-.006,.005,WEBBING*.5),(0.,-.015,WEBBING*.55)]

    # Fit both wrists separately and let the cuff bend from forearm to palm.
    cuffs = _Part(shell["name"])
    points = np.vstack([p[abs(p[:,0])<.726],wrist["p"]])
    angles = np.arange(28)*TAU/28
    circle = np.column_stack([np.cos(angles),np.sin(angles)])
    for s in (1,-1):
        loops,shades = [],[]
        # Cover the skin seam, but leave room for the left watch case.
        start = .653 if s>0 else .645
        end = max(.706 if half else .712,(s*wrist["p"][:,0]).max()+.009)
        rings = [(start+dx,d,c) for dx,d,c in base]
        rings.append((.688,.007,WEB*1.2 if half else WEBBING*.93))
        if end>.725:
            rings.append((.710,.007,WEB*1.3 if half else WEBBING*.89))
        rings.extend((end+dx,d,c) for dx,d,c in lip)
        for xx,extra,tone in rings:
            yz = points[abs(s*points[:,0]-np.clip(xx,.670,end-.009))<.012,1:]
            center = (yz.min(0)+yz.max(0))*.5
            # Support in each radial direction encloses asymmetric wrists.
            radius = ((yz-center) @ circle.T).max(0)
            loops.append(np.column_stack([np.full(len(angles),s*xx),center+circle*(radius+extra)[:,None]]))
            shades.append([tone]*len(angles))
        cuffs.sheet(loops,shades,loop=True,flip=s<0)
    result = cuffs.done()
    x = result["p"][:,0]
    palm = np.interp(abs(x),[.654,.680,.697,.712,.730],[.15,.23,.45,.72,.95])
    result["j"][:,0] = np.where(x>0,14,35)
    result["j"][:,1] = result["j"][:,0]+1
    result["w"][:,:2] = np.column_stack([1.-palm,palm])
    result["tri"] = np.vstack([result["tri"],shell["tri"]+len(x)])
    for key in ("p","rgb","j","w"):
        result[key] = np.vstack([result[key],shell[key]])
    return result


def _eyebrows(tree, female, arched):
    """Follow each brow ridge while keeping the ends tapered."""
    part = _Part("brow_arched" if arched else "brow_straight")
    cx, base, limit = (.006,1.673,.131) if female else (-.004,1.658,.104)
    rng = np.random.default_rng(822)
    for side in [-1,1]:
        rows,colors = [],[]
        for v in np.linspace(-1,1,5):
            row,tints = [],[]
            for t in np.linspace(0,1,22):
                x = cx+side*(.012+.045*t)
                arch = .0065*sin(t*pi*.97) if arched else .0023*sin(t*pi)
                width = (.0038 if arched else .0043) * (.45+.55*sin((t+.18)*pi/1.18))*(1.-t**4)
                y = base+arch+.001*side+v*(width+.00025)
                # Start just behind the fringe to avoid sticking the brow to hanging hair.
                hit = tree.ray_cast((x,y,limit),(0.,0.,-1.))[0]
                z = hit.z if hit is not None and hit.z>.055 else limit-.011
                row.append((x,y,z+.0015+.00055*(1.-v*v)))
                tints.append(HAIR*(1.08+.22*v+.22*cos(73*t)))
            rows.append(row)
            colors.append(tints)
        part.sheet(rows,colors,flip=side<0)
        # Individual tapered hairs break up the brow's straight lower edge.
        surface = np.array(rows)
        for i in range(1,surface.shape[1]-1):
            root = surface[4,i]
            middle = surface[2,i]+[side*.0008,0.,.0011]
            tip = surface[0,i]+[side*rng.uniform(.001,.003),-rng.uniform(.0004,.0021),.0005]
            lock = [[p-[width,0.,0.],p+[width,0.,0.]] for p,width in
                    ((root,.00048),(middle,.00077),(tip,.00008))]
            part.sheet(lock,HAIR*rng.uniform(.61,1.65),flip=True)
    return part.done()


def _lip(tree, part, thick):
    """Two halves curl over the upper lip and terminate outside the mouth."""
    for side in [-1,1]:
        rows,colors = [],[]
        for v in np.linspace(0,1,6):
            row,tints = [],[]
            for t in np.linspace(0,1,24):
                x = -.004 + side * (.0008 + .034*t)
                y = 1.573-.012*t**2.4 + (.0085 if thick else .005)*v*(.68+.32*sin(t*pi))
                hit = tree.ray_cast((x,y,.128),(0,0,-1))[0]
                z = hit.z if hit is not None else .098-.01*t
                row.append((x,y,z+.0012+(.005 if thick else .0025)*sin(pi*v)*(.7+.3*sin(pi*t))))
                tints.append(HAIR*(.88+.23*sin(71*t+v)+.18*v))
            rows.append(row)
            colors.append(tints)
        part.sheet(rows,colors,flip=side<0)


def _beards(tree):
    """Wrap the cheeks independently from the lip to leave the mouth exposed."""
    moustache = _Part("beard_mustache")
    full = _Part("beard_full")
    stubble = _Part("beard_stubble")
    _lip(tree,moustache,True)
    _lip(tree,full,False)
    rng = np.random.default_rng(701)
    rows, colors = [], []
    for v in np.linspace(0,1,13):
        row,tints = [],[]
        for u in np.linspace(-1,1,61):
            a = abs(u)
            angle = u*1.38
            bottom = 1.523+.049*a**2.25
            top = 1.548+.015*sin(pi*a*.55)**2+.051*a**3
            y = bottom+(top-bottom)*v
            x, z = sin(angle),cos(angle)
            hit = tree.ray_cast((-.004+x*.151,y,.015+z*.151),(-x,0.,-z))[0]
            if hit is None:
                px,pz = -.004+.061*x,.015+.08*z
            else:
                px,pz = hit.x,hit.z
            d = (.002+.008*(1.-v)*(.62+.38*cos(angle))+.0014*sin(47*angle))*(1.-a**8)
            row.append((px+x*d,y-(.018+.002*sin(36*angle))*(1.-v)**2*(1.-a*a),pz+z*d))
            tints.append(HAIR*(.75+.36*v+.17*sin(47*angle)+.07*cos(28*angle+3*v)))
            # A close shave leaves individual dark, tapered marks rather than a solid patch.
            if rng.uniform()>.13:
                p = np.array([px+x*.0014,y,pz+z*.0014])
                axis = np.array([z,0.,-x])
                p += axis*rng.uniform(-.001,.001)
                w = axis*rng.uniform(.00028,.00063)
                tip = p+np.array([.0003*x,.0019,.0003*z])
                start = len(stubble.points)
                stubble.points.extend((p-w,p+w,tip))
                stubble.colors.extend((HAIR*1.9,HAIR*1.55,HAIR*.86))
                stubble.faces.append((start,start+1,start+2))
        rows.append(row)
        colors.append(tints)
    full.sheet(rows,colors)
    # Layer short locks along the grain. Narrow pointed tips break up the outline.
    surface = np.array(rows)
    for i in range(1,60):
        angle = (i/30.-1.)*1.38
        radial = np.array([sin(angle),0.,cos(angle)])
        tangent = np.array([cos(angle),0.,-sin(angle)])
        for j in (0,3,6,9):
            tip = (surface[j,i]+radial*.0016+tangent*rng.uniform(-.002,.002)
                   -[0.,rng.uniform(.001,.005),0.])
            middle = surface[j+1,i]+radial*.0022
            root = surface[j+3,i]+radial*.00038
            lock = [[p-width*tangent,p+width*tangent] for p,width in
                    ((tip,.00009),(middle,.0017),(root,.00083))]
            full.sheet(lock,HAIR*rng.uniform(.62,1.76))
    # Tuck the lower edge under the jaw and close the bottom.
    edge = np.asarray(rows[0])
    seam = edge.copy()
    seam[:,0] = (seam[:,0]+.004)*.72-.004
    seam[:,1] += .022
    seam[:,2] = .006+(seam[:,2]-.006)*.25
    full.sheet([seam,edge],HAIR*.63)
    return [stubble.done(),moustache.done(),full.done()]


def accessories(sex, points, joints, weights, triangles, pieces, rest):
    """Return one skinned primitive per selectable accessory in T-pose space."""
    if sex not in ("male","female"):
        raise ValueError(f"Unknown survivor {sex}")
    female = sex=="female"
    triangles = np.asarray(triangles,dtype=np.int32).reshape(-1,3)
    head = triangles[points[triangles,1].max(axis=1)>1.49]
    tree = BVHTree.FromPolygons(points.tolist(),head.tolist(),all_triangles=True)
    jacket = next(item for item in pieces if item["name"]=="outer_original")
    pack,webbing = _backpack(female,"jacket",jacket,rest)
    straps = [webbing]
    pack["fields"] = {}
    for name in ("tee","hoodie","base"):
        top = next(item for item in pieces if item["name"]=="top_"+name)
        alt,webbing = _backpack(female,top["name"],top,rest)
        straps.append(webbing)
        if name != "base":
            pack["fields"]["pack_"+name] = alt["p"]-pack["p"]
    from survivor_wear import wear
    from survivor_sling import sling
    from survivor_jewels import jewels
    from survivor_trail import trail
    from survivor_outdoor import goggles
    parts = [_glasses(female),_glasses(female,True),goggles(female),_sun(female),_mask(female,tree),*_hats(female),pack,_hood(),
             *straps,*wear(sex),sling(sex,pieces,rest),*jewels(sex,pieces,rest),*trail(sex,pieces,rest),
             _gloves(pieces),_eyebrows(tree,female,False),
             _eyebrows(tree,female,True)]
    if not female:
        parts.extend(_beards(tree))
    else:
        from survivor_outdoor import nape_inserts
        parts.extend(nape_inserts())
    for part in parts:
        count = len(part['p'])
        if (part['tri'].min()<0 or part['tri'].max()>=count or
                part['rgb'].shape != (count,3) or part['j'].shape != (count,4) or
                not np.allclose(part['w'].sum(axis=1),1.) or
                not np.isfinite(part['p']).all()):
            raise ValueError(f"Invalid accessory {sex} {part['name']}")
    return parts

