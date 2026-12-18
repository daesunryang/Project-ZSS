"""Soft field hat and single-lens padded goggles, in glTF head space."""
from math import cos, sin, pi, exp
import numpy as np
from survivor_accessories import _Part, INK, LEATHER, STEEL, WEBBING, TAU


def field_hat(cx,cz,rx,rz,low):
    hat = _Part("hat_trail")
    canvas = np.array([.115,.14,.082])
    band = np.array([.059,.073,.043])
    crown = [(-.003,.85,.45),(0.,1.,.72),(.021,1.013,.93),(.055,.993,1.),
             (.091,.928,.94),(.103,.871,1.),(.108,.807,1.14),(.120,.52,.98),(.126,.001,.89)]
    hat.rings([(low+h,rx*r,rz*r,t) for h,r,t in crown],(cx,cz),canvas,64)
    hat.rings([(low+h,rx*r,rz*r,t) for h,r,t in
               [(.008,1.,.5),(.01,1.022,.93),(.034,1.017,1.),(.035,.996,.74)]],(cx,cz),band,64)
    def point(a,v):
        drape = -.024+.013*cos(a)-.004*cos(2*a)+.006*sin(3*a+.38)+.003*cos(5*a)
        return (cx+sin(a)*(rx*.982+.055*v),low+.005+drape*v**1.45,
                cz+cos(a)*(rz*.982+.063*v))
    angles = np.arange(72)*TAU/72
    brim = np.array([[point(a,v) for a in angles] for v in np.linspace(0,1,10)])
    hat.sheet(brim,canvas,True,True)
    hat.sheet(brim-[0,.002,0],canvas*.62,True)
    for i in (3,5,7,9):
        seam = np.vstack((brim[i],brim[i,0]))
        hat.tube(seam,.00185 if i==9 else .00047,band if i==9 else canvas*1.27)
    for s in (-1,1):
        for a in (1.2,1.71):
            hole = [(cx+s*rx*.991*sin(a+.05*cos(t)),low+.056+.005*sin(t),
                     cz+rz*.991*cos(a+.05*cos(t))) for t in np.linspace(0,TAU,17)]
            hat.tube(hole,.0015,STEEL)
        for a in (.77,2.3):
            hat.sheet([[(cx+s*rx*1.03*sin(t),low+h,cz+rz*1.032*cos(t))
                        for t in np.linspace(a-.064,a+.064,7)] for h in (.006,.038)],canvas*.8,flip=s<0)
    label = [(cx+rx*1.029*sin(a),cz+rz*1.029*cos(a)) for a in np.linspace(-.45,-.17,9)]
    hat.sheet([[(x,low+h,z) for x,z in label] for h in (.013,.031)],LEATHER)
    hat.tube([(x,low+.022,z+.0005) for x,z in label[2:-2]],.0013,INK)
    return hat.done()


def nape_inserts():
    """Finish the two open seams left by the bound ponytail on the women's scan."""
    hair = _Part("hair_nape")
    fold = _Part("hood_inset",11)
    for part,rows,base in [
        (hair,[(1.563,.046,-.059),(1.568,.050,-.063),(1.575,.056,-.071),
               (1.591,.061,-.080),(1.61,.066,-.086),(1.63,.068,-.091),
               (1.648,.070,-.089),(1.664,.069,-.086),(1.681,.065,-.082),
               (1.70,.060,-.072),(1.716,.052,-.058)],np.array([.036,.022,.016])),
        (fold,[(1.486,.064,-.157),(1.507,.081,-.183),(1.518,.085,-.185),
               (1.524,.088,-.178),(1.533,.089,-.163),(1.548,.087,-.144),
               (1.555,.083,-.128),(1.558,.079,-.111),(1.553,.075,-.099),
               (1.544,.067,-.086),(1.528,.059,-.050)],np.array([.194,.006,.016]))]:
        shape,dyes = [],[]
        for i,(y,width,depth) in enumerate(rows):
            row,tones = [],[]
            for u in np.linspace(-1.,1.,85):
                if part is hair:
                    # Sweep over the old hair tie. Turn the hem under at the
                    # neck and lift it toward the ears, preserving a curved edge.
                    wave = sin(29*u-i*.38)+.43*cos(53*u-i*.51)
                    taper = max(0.,1.-i*.17)
                    fringe = (.0011*sin(17*u)+.0006*sin(43*u)+.024*u*u)*taper
                    curl = .004*sin(i*.49+u*3.)*(1.-u*u)
                    curl += .004*(i-4)*(.45*u+.19)*(1.-abs(u))
                    curl += .009*sin(u*3.9+.34)*(i-3)*.33*(1.-abs(u)**3)
                    # Sweep up toward each ear, teasing uneven strands into
                    # the scanned crown so the join is not a horizontal cut.
                    spread = .008*max(0.,1.-abs(i-5)*.32)
                    lock = sin(u*19.+i*.48)+.44*cos(u*38.-i*.3)
                    row.append((.005+u*(width+spread)+curl,y+fringe,
                                depth+.046*u*u+.006*u**6+.00043*wave
                                +.0022*lock*max(0.,1.-abs(i-6)*.43)))
                    tones.append(base*(.84+.08*wave+.055*cos(i*.84)))
                else:
                    # Broad folded fabric whose edges return into the collar.
                    wave = sin(5*u+i*.72)+.47*cos(8*u-i*.39)
                    # Pressure folds fan out from each side of the neckline.
                    v = i/10.
                    pinch = (np.exp(-((u+.66-.41*v)/.067)**2)
                             +.85*np.exp(-((u-.82+.64*v)/.088)**2)
                             +.5*np.exp(-((u+.09+.36*v)/.081)**2))
                    wrinkle = sin(16*u-3*v)*.0017+cos(27*u+9*v)*.00063
                    row.append((.004+u*width,y+.0037*wave-.010*u**4-.0032*pinch,
                                depth+.020*u**4+.003*wave+.006*pinch+wrinkle))
                    tones.append(base*(.78+.099*wave+.15*cos(i*1.29)-.24*pinch+wrinkle*24))
            shape.append(row)
            dyes.append(tones)
        part.sheet(shape,dyes,flip=True)
        if part is hair:
            # Overlap the continuous foundation with fine tapered locks.
            surface = np.asarray(shape)
            rng = np.random.default_rng(706)
            for col in range(3,82):
                u = col/42.-1.
                out = np.array([.86*u,0.,-1.])
                across = np.array([1.,0.,1.35*u])
                root = int(rng.integers(6,10))
                tip = surface[0,col]+out*.0006-[0.,rng.uniform(.001,.006),0.]
                strip = [[tip-.00007*across,tip+.00007*across]]
                tone = base*rng.uniform(.68,1.09)
                for k in range(1,root+1):
                    v = k/root
                    centre = surface[k,col]+out*(.00036+.0012*sin(pi*v))
                    width = (.0008+.00125*sin(pi*v))*across
                    strip.append([centre-width,centre+width])
                hair.sheet(strip,tone,flip=True)
            # Short curved flyaways break up the transition to the crown.
            for col in range(9,76):
                u = col/42.-1.
                sweep = int(round(7*u+rng.uniform(-2,2)))
                across = np.array([1.,0.,1.16*u])
                path = []
                for k in range(9):
                    t = k/8.
                    r = 3+4*t
                    c = col+round(sweep*t)
                    a = int(r)
                    pos = (1.-r+a)*surface[a,c]+(r-a)*surface[a+1,c]
                    pos = pos+np.array([u,0.,-1.])*(.005*sin(t*pi)-.001)
                    width = across*(.0001+.0016*sin(t*pi))
                    path.append([pos-width,pos+width])
                hair.sheet(path,base*rng.uniform(.61,.97),flip=True)
    # Turn the ends of the padded yoke inside the jacket on both sides.
    # Cover the old ponytail opening even at a grazing angle.
    surface = np.asarray(shape)
    for side in (-1,1):
        edge = surface[:,0 if side<0 else -1]
        returns = [edge]
        for dx,dy,dz in [(.004,-.002,.005),(.004,-.006,.016),
                         (.001,-.012,.034),(-.011,-.019,.061),(-.034,-.028,.081)]:
            turn = edge+[side*dx,dy,dz]
            # Keep the return behind the neck, including the innermost lip.
            turn[:,2] = np.minimum(turn[:,2],-.036)
            returns.append(turn)
        fold.sheet(returns,np.array([.106,.003,.009]),flip=side<0)
    lining = [surface[0]]
    for dy,dz in [(-.005,.007),(-.012,.026),(-.022,.050)]:
        lining.append(surface[0]+[0.,dy,dz])
    fold.sheet(lining,np.array([.107,.002,.011]))
    for row in (3,6):
        seam = surface[row]
        fold.tube(seam-[0,0,.0004],.00091,np.array([.092,.002,.008]))
        for i in range(3,len(seam)-4,2):
            fold.tube(seam[i:i+2]-[0,.00042,.00117],.00031,np.array([.30,.026,.036]),5)
    from survivor_rig import smooth
    # Turn a narrow padded facing over the open cut where the ponytail
    # used to meet the jacket. Its outer ends settle into the side seams.
    lip_start = len(fold.points)
    u = np.linspace(-1.,1.,85)
    taper = 1.-smooth(abs(u),.70,1.)
    rise = .003*np.sin(u*5.-.8)+.0014*np.cos(u*12.)+.006*np.exp(-((u+.54)/.51)**2)
    facing = []
    colors = []
    for h,d,shade in [(1.538,-.101,.64),(1.557,-.096,.86),(1.572,-.089,.96),
                      (1.579,-.082,1.),(1.581,-.076,.94),(1.578,-.069,.72),
                      (1.566,-.059,.53),(1.538,-.040,.40)]:
        drape = smooth(h,1.538,1.578)
        facing.append(np.column_stack((.080*u,1.522+(h-1.522+rise)*taper,
                                       d-.032*drape+.016*u*u+.0016*np.sin(8.*u))))
        colors.append(np.broadcast_to([.191,.006,.015],(len(u),3))*shade)
    fold.sheet(facing,colors,flip=True)
    fold.tube(facing[2]-[0,0,.0003],.00068,np.array([.113,.002,.010]),5)
    yoke = fold.done()
    _,y,z = yoke["p"].T
    # Move the inside edge with the neck when the torso folds forward.
    follow = .82*smooth(y[lip_start:],1.537,1.568)
    yoke["j"][lip_start:,1] = 32
    yoke["w"][lip_start:,1] = follow
    yoke["w"][lip_start:,0] = 1.-follow
    delta = np.zeros_like(yoke["p"])
    # The fabric lies flat under long hair. Keep the opening sewn to the base.
    # Compress in depth, not down the back. Dropping the upper edge would
    # reveal the scan opening when the hair is gathered under a backpack.
    delta[:,1] = -.006*smooth(y,1.476,1.54)
    delta[:,2] = .042*smooth(-z,.064,.175)
    # Return the facing into the existing lining beneath long hair.
    delta[lip_start:,1] -= .042*smooth(y[lip_start:],1.53,1.58)
    yoke["fields"] = {"hood_fold":delta}
    # Let the rim compress the upper locks without moving the visible fringe.
    nape = hair.done()
    p = nape["p"]
    # Small ribbons follow the same rounded surface, even where they
    # overlap. A normal from each thin triangle produces horizontal bands.
    from survivor_rig import unit
    x,y,z = p.T
    dome = unit(np.column_stack(((x-.005)*1.5,(y-1.649)*.91,z-.002)))
    nape["n"] = dome
    tucked = smooth(p[:,1],1.613,1.670)
    delta = np.zeros_like(p)
    delta[:,0] = -.09*p[:,0]*tucked
    delta[:,2] = .010*tucked
    nape["fields"] = {"under_hat":delta}
    return [nape,yoke]


def goggles(female):
    part = _Part("glasses_goggles")
    cx,cy,cz = (.006,1.655,.147) if female else (-.004,1.639,.123)
    shell = np.array([.027,.04,.049])
    glass = np.array([.029,.089,.109])
    row,colors = [],[]
    for v in np.linspace(-1,1,19):
        strip,dye = [],[]
        for u in np.linspace(-1,1,45):
            x = .077*u*(1.-.076*v**4)
            bridge = exp(-(u/.18)**2)
            y = cy+.029*v+.003*u*u+.011*bridge*(1.-v)
            z = cz-.046*u*u-.004*v*v+.008*bridge
            strip.append((cx+x,y,z))
            dye.append(glass*(.65+.41*v+1.04*exp(-((v-.24+.36*u)/.11)**2)+.24*cos(u*pi)))
        row.append(strip)
        colors.append(dye)
    shield = np.array(row)
    part.sheet(shield,colors)
    edge = np.concatenate([shield[0,:-1],shield[:-1,-1],shield[-1,:0:-1],shield[::-1,0]])
    part.tube(edge-[0,0,.007],.008,INK,10)
    part.tube(edge,.0048,shell,10)
    part.tube(edge+[0,0,.004],.0011,STEEL*.63)
    for s in (-1,1):
        for h,r,t in [(0.,.011,WEBBING),(.008,.001,LEATHER),(-.008,.001,LEATHER)]:
            path = [(cx+s*x,cy+h+dy,z) for x,dy,z in
                    [(.075,.003,cz-.046),(.086,.005,cz-.061),(.093,.005,.047),
                     (.098,.002,.004),(.092,.001,-.043),(.067,0.,-.079),(.0,0.,-.099)]]
            part.sheet([[(x+s*(.001 if h else 0.),y+off,z) for x,y,z in path] for off in (-r,r)],t,flip=s<0)
        for dz in (.052,.064):
            part.tube([(cx+s*.094,cy+off,dz) for off in (-.008,.018)],.0031,shell)
    return part.done()

