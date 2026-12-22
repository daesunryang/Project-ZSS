"""A field watch and folded woven cowl fitted to the two survivor studies."""
from math import cos, sin, pi

import numpy as np

from survivor_rig import smooth


def _watch(female, layer):
    """Keep the dial rigid while the strap follows each measured cuff ellipse."""
    from survivor_accessories import _Part
    # Centre Y, Z and the two radii at the left forearm, in metres.
    cross = {
        "bare": (1.477, -.070, .024, .026),
        "jacket": (1.479, -.072, .040, .041) if female else (1.478, -.073, .031, .032),
        "hoodie": (1.477, -.077, .041, .042) if female else (1.476, -.070, .035, .037),
    }
    cy,cz,ry,rz = cross[layer]
    left = 14
    part = _Part("wrist_watch",left)
    case = np.array([.067,.073,.067])
    steel = np.array([.285,.285,.247])
    canvas = np.array([.107,.058,.031])
    dial = np.array([.008,.016,.017])
    lume = np.array([.76,.724,.49])
    orange = np.array([.88,.194,.031])
    angles = np.arange(48)*pi/24.
    x0 = .641
    rows,colors = [],[]
    for x,d,f in [(-.011,-.004,.46),(-.011,.001,.61),(-.010,.002,.90),
                  (-.009,.0022,1.3),(-.008,.002,.86),(.008,.002,.84),
                  (.009,.0022,1.3),(.010,.002,.90),(.011,.001,.61),(.011,-.004,.46)]:
        rows.append([(x0+x,cy+(ry+d)*cos(a),cz+(rz+d)*sin(a)) for a in angles])
        colors.append([canvas*f*(1.+.10*cos(24*a)) for a in angles])
    part.sheet(rows,colors,True)
    # Cream saddle stitches down each edge, with a double keeper under the wrist.
    for side in [-1,1]:
        for a in angles[6:44:2]:
            part.tube([(x0+side*.0086,cy+(ry+.0024)*cos(v),cz+(rz+.0024)*sin(v))
                       for v in (a,a+.135)],.00045,lume*.55,4)
        part.tube([(x0+side*.012,cy-ry-.003,cz+v) for v in (-.006,.006)],.0015,steel)
        part.tube([(x0+v,cy-ry-.003,cz+side*.006) for v in (-.012,.012)],.0015,steel)

    # Build all face hardware in one plane before pitching it towards the thumb.
    first = len(part.points)
    for side in [-1,1]:
        for x in [-.009,.009]:
            part.tube([(x,.004,.015*side),(x,.001,.021*side),
                       (x,-.005,.023*side)],.0027,case,6)
        part.tube([(-.010,-.004,.021*side),(.010,-.004,.021*side)],.002,steel)
    def rim(profile,color):
        part.rings([(h,r,r,f) for h,r,f in profile],(0.,0.),color,48)
    rim([(-.005,.001,.4),(-.004,.019,.54),(-.002,.021,1.1),(.003,.021,.76),
         (.004,.022,1.1),(.006,.021,.96),(.0064,.018,.65)],case)
    rim([(.004,.022,.45),(.005,.022,1.),(.006,.021,.89),
         (.0065,.0195,1.),(.006,.018,.5)],steel)
    rim([(.005,.019,1.),(.0066,.0187,1.),(.0066,.0001,.95)],dial)
    for k in range(60):
        a = k*pi/30.
        long_tick = k%5==0
        path = [(r*sin(a),.0069,r*cos(a)) for r in (.0137 if long_tick else .0163,.01745)]
        part.tube(path,.00081 if long_tick else .00030,lume if long_tick else steel,5)
        if long_tick:
            part.tube([(.0198*sin(a),.0065,.0198*cos(a)),(.021*sin(a),.0061,.021*cos(a))],
                      .00053,orange if k==0 else case,5)
    for a,r,h,w,color in [(-1.0,.010,.0076,.0013,lume),(.87,.014,.0084,.00092,lume),
                          (2.78,.016,.0092,.00042,orange)]:
        part.tube([(d*sin(a),h,d*cos(a)) for d in (-.003,r)],w,color,6)
    rim([(.006,.0016,1.),(.0098,.0016,.8),(.010,.0001,1.)],orange)
    part.tube([(.021,.001,0.),(.024,.001,0.),(.025,.001,0.)],
              [.003,.003,.002],steel,10)
    p = part.done()
    a = .34
    q = p["p"][first:]
    q[:] = q@np.array([[1.,0.,0.],[0.,cos(a),sin(a)],[0.,-sin(a),cos(a)]])
    q += [x0,cy+(ry+.003)*cos(a),cz+(rz+.003)*sin(a)]
    return p


def _scarf(female, layer):
    """Bias-cut olive scarf with diagonal folds, plaid and a narrow folded selvedge."""
    from survivor_accessories import _Part
    part = _Part("neck_scarf",31)
    moss = np.array([.133,.138,.067])
    charcoal = np.array([.027,.035,.024])
    mustard = np.array([.38,.246,.095])
    # A narrow top under the jaw opens into a wider skirt over the garment.
    # Taller jacket collars need more room at the back and over each shoulder.
    width,depth,drop = {"bare":(.106,.129,.068),"jacket":(.140,.169,.113),
                        "hoodie":(.128,.167,.104)}[layer]
    inner = .062 if female else .066
    angles = np.arange(96)*pi/48.
    surface,colors = [],[]
    for row in range(49):
        v = row/48.
        loop,tints = [],[]
        for k,a in enumerate(angles):
            front,back = max(0.,cos(a)),max(0.,-cos(a))
            phase = 3.2*v+.29*sin(a+1.4)+.15*sin(2*a+v*3.)+.06*sin(5*a-v*3.)
            ridge = .5+.5*cos(2.*pi*phase)
            tuck = (1.-ridge)**4
            bulge = .012*ridge-.004*tuck+.0023*sin(8*a+v*5.)+.009*sin(pi*v)
            ease = (1.-v)**.64
            x = (inner+(width-inner)*ease+bulge)*sin(a)+(.004 if female else -.003)
            z = -.024+(.072+(depth-.072)*ease+bulge)*cos(a)
            top = 1.548+.014*back-.021*front**3+.007*sin(3*a+.55)
            bottom = 1.47-drop*front**3+.037*sin(a)**2-.013*back-.014*sin(2*a+.31)
            y = bottom+(top-bottom)*v+.005*sin(4*a+5*v)*sin(v*pi)
            # Turn the edges back into the garment instead of showing paper-thin rims.
            edge = (max(0.,1.-row/3.)+max(0.,1.-(48-row)/3.))**2
            x -= .019*edge*sin(a)
            z -= .019*edge*cos(a)
            loop.append([x,y,z])
            plaid = (.37 if k%24 in (1,2,3,4) else 0.)+(.36 if row%21 in (5,6,7) else 0.)
            yarn = moss*(1.-plaid)+charcoal*plaid
            if k%24==7 or row in (10,31,45):
                yarn = .56*yarn+.44*mustard
            value = (.84+.18*ridge-.26*tuck-.40*edge)*(.96+.04*((k+row)%2))
            tints.append(yarn*value)
        surface.append(loop)
        colors.append(tints)
    part.sheet(surface,colors,True)
    for i in (2,46):
        part.tube(surface[i]+[surface[i][0]],.0016,moss*.67,5)
    p = part.done()
    # Evaluate weights in the bare template for all layers, so swapping clothes
    # never swaps the underlying neck/chest attachment.
    return p


def wear(sex):
    """Return one watch and one scarf with independent garment corrections."""
    if sex not in ("male","female"):
        raise ValueError(f"Unknown survivor {sex}")
    female = sex=="female"
    watch = _watch(female,"bare")
    scarf = _scarf(female,"bare")
    for part,make,key in [(watch,_watch,"watch"),(scarf,_scarf,"scarf")]:
        part["fields"] = {key+"_"+layer:make(female,layer)["p"]-part["p"]
                          for layer in ("jacket","hoodie")}
    # Move clear of the glove gauntlet without scaling the instrument.
    watch["fields"]["watch_glove"] = np.tile([-.017,0.,0.],(len(watch["p"]),1))
    neck = smooth(scarf["p"][:,1],1.408,1.533)
    scarf["j"][:] = [31,11,0,0]
    scarf["w"][:,0] = neck
    scarf["w"][:,1] = 1.-neck
    return [watch,scarf]
