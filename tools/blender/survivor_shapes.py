"""Continuous rest-space fields shared by the body, clothing and attachments."""
import numpy as np
from survivor_rig import smooth


def wrist_tuck(p):
    """Wrist bone axis and the scale about it that keeps a hand's cut end under a sleeve."""
    side = np.sign(p[:,0])
    centre = np.column_stack((1.474+.004*side,-.066-.004*side))
    return centre, 1.-.04*(1.-smooth(abs(p[:,0]),.655,.684))


def shapes(p, sex, name):
    """Signed one-unit deltas in metres. The eye surface uses the face's exact field."""
    x,y,z = p.T
    female = sex == 'female'
    cx, eye, mouth, nose = (.0065,1.656,1.58,1.613) if female else (-.004,1.640,1.583,1.607)
    side = np.sign(x)
    ax = abs(x)
    dx = x-cx
    local = abs(dx)
    fx = np.sign(dx)
    zero = np.zeros(len(x))
    result = {}

    def put(key, a=zero, b=zero, c=zero):
        delta = np.column_stack((a,b,c))
        if np.abs(delta).max() > .000001:
            result[key] = delta

    # Constrain facial edits near the hairline, mouth corners and sides of the neck.
    head = smooth(y,1.498,1.568)*(1-smooth(ax,.094,.145))
    face = head * smooth(z,.006,.068)
    mid = face * (1-smooth(local,.046,.081))
    chin = (1-smooth(local,.018,.067))*smooth(z,.022,.072)*smooth(y,1.49,1.54)*(1-smooth(y,1.552,1.588))
    jaw = smooth(y,1.50,1.552)*(1-smooth(y,1.563,1.626))*smooth(z,-.025,.041)*(1-smooth(ax,.084,.122))
    tip = mid*(1-smooth(local,.008,.027))*np.exp(-((y-nose)/.023)**2)
    lips = mid*(1-smooth(local,.020,.045))*np.exp(-((y-mouth)/.016)**2)
    cheek = face*np.exp(-((local-.043)/.025)**2-((y-(eye-.031))/.029)**2)
    offset = local-.033
    lid = mid*(1-smooth(abs(offset),.013,.028))*(1-smooth(abs(y-eye),.006,.022))
    put('face_width',dx*.079*head)
    if name.startswith("glasses_"):
        # Move both rims together instead of warping the wire around the lids.
        front = smooth(z,.008,.079)
        put('face_length',b=(eye-1.676)*.076*front)
        put('eye_height',b=.0035*front)
        put('eye_spacing',a=np.clip(dx/.009,-1.,1.)*.0025*front)
        put('nose_depth',c=.004*front)
        put('over_mask',c=.003*front)
        return result
    put('face_length',b=(y-1.676)*.076*head)
    put('eye_size',fx*offset*lid*.16,(y-eye)*lid*.23)
    put('eye_spacing',fx*.0037*lid)
    put('eye_tilt',b=offset*.165*lid)
    put('eye_height',b=.0035*lid)
    put('nose_width',dx*.35*tip)
    put('nose_height',b=.0056*tip)
    put('nose_depth',c=.0075*tip)
    put('mouth_width',dx*.215*lips)
    put('lip_size',b=(y-mouth)*.34*lips,c=.0027*lips)
    put('jaw',dx*.107*jaw)
    put('chin',b=-.007*chin,c=.003*chin)
    put('cheek',fx*.0048*cheek,.003*cheek,.0058*cheek)
    put('age',dx*.042*jaw,-.008*cheek-.004*jaw,-.005*cheek+.002*chin)

    # The same value at every shared edge avoids cracks when slots are swapped.
    torso = smooth(y,.72,.96)*(1-smooth(y,1.44,1.565))
    limb = smooth(ax,.18,.32)*smooth(y,1.18,1.32)
    barrel = torso*(1-limb)
    upper = smooth(y,1.15,1.40)*(1-smooth(y,1.47,1.57))
    trunk = np.exp(-((y-1.009)/.19)**2)*(1-limb)
    seat = np.exp(-((y-.86)/.17)**2)
    hip = smooth(y,.16,.70)*(1-smooth(y,.80,.98))
    # Each thigh grows about its own axis. Above the crotch both share the cloth
    # at the middle, which stays there: a step at x=0 pushed the halves across.
    shared = (1-smooth(ax,0.,.09))*smooth(y,.74,.80)
    leg = x-.103*side*(1-shared)
    sleeve = limb*(1-smooth(ax,.57,.69))
    bicep = sleeve*np.exp(-((ax-.332)/.18)**2)
    chest = np.exp(-((y-1.318)/.13)**2)*(1-limb)
    stretch = side*np.clip(ax-.17,0,.53)*limb
    foot = smooth(y,.12,.78)*(1-smooth(y,.83,1.26))
    put('frame',x*.089*barrel+side*.016*limb+.135*leg*hip,
        (y-1.47)*.11*sleeve,z*.095*barrel+.12*z*hip+.12*(z+.065)*sleeve)
    put('fat',x*(.12*barrel+.088*trunk)+leg*.28*hip,
        (y-1.47)*.24*sleeve,
        z*(.16*barrel+.20*hip)+.044*smooth(z,-.06,.125)*trunk+.19*(z+.065)*sleeve)
    put('muscle',x*(.135*chest+.029*torso)+leg*.22*hip,
        (y-1.47)*.31*bicep,
        .19*z*chest+.16*z*hip+.36*(z+.065)*bicep)
    put('shoulders',np.clip(x,-.20,.20)*.134*upper*smooth(ax,.051,.183))
    put('arms',stretch*.064)
    put('legs',b=.032*foot)
    put('waist',x*.149*trunk,c=z*.175*trunk)
    put('hips',x*.138*seat,c=z*.128*seat)
    # A lifted thigh pushes the front hem up. The rear remains long enough
    # to cover the seat. This corrective is only used with walking shorts.
    if name in ("top_tee","top_hoodie","top_base"):
        front = smooth(z,-.019,.078)*(1.-smooth(y,.926,1.196))
        rear = smooth(-z,.025,.09)*(1.-smooth(y,.88,1.064))
        centre = 1.-smooth(ax,.04,.134)
        side_lift = .034 if name=="top_base" else .009
        lift = .122 if name=="top_base" else .111
        put('crouch_fit',b=(side_lift+(lift-side_lift)*centre)*front,
            c=(.045*centre-.012)*front-.010*rear)
    elif name in ("bottom_shorts","body_shin"):
        fold = smooth(y,.645,.789)*(1.-.52*smooth(y,.852,1.0))
        put('crouch_fit',c=.015*smooth(-z,.01,.085)*smooth(y,.67,.84)
            -.052*smooth(z,.0,.085)*fold)
    elif name.startswith("webbing_"):
        # Make space for the folds under the webbing only. The luggage stays put.
        web = smooth(z,-.14,-.045)*smooth(y,.99,1.069)*(1.-smooth(y,1.18,1.34))
        put('crouch_fit',side*.014*web*smooth(ax,.10,.162),
            b=.012*web,c=.024*web*smooth(z,-.01,.08))
    # The trousers were cut level with the shirts' hems. Draw them and the tights
    # in there, so that they stay under the cloth when a thigh swings. The jacket
    # needs them wide.
    if name in ("bottom_original","waist_bridge","bottom_base"):
        rise = .10*smooth(y,.80,.85)+.08*smooth(y,.85,.88)
        put('under_shirt',-x*rise,c=-z*rise)
    # Return the lower edge of the original neck into the new liner under
    # the jaw. Leave the chin profile, ears and jacketed head untouched.
    if name == "face":
        below = 1.-smooth(y,1.553,1.584)
        behind = 1.-smooth(z,.056,.087)
        join = np.maximum(below*behind,1.-smooth(y,1.518,1.547))
        put('neck_fit',-dx*.31*join,b=.007*join,c=(-.008-z)*.48*join)
    # Without a sleeve the stump returns to the exact loop of the bare forearm.
    if name == "hands":
        centre,scale = wrist_tuck(p)
        back = (p[:,1:]-centre)*(1./scale-1.)[:,None]
        put('bare_wrist',b=back[:,0],c=back[:,1])
    # Short hair follows the scalp. Shrink the bound ponytail into the nape.
    if name == 'hair_original':
        top = smooth(y,1.64,1.774)
        tail = smooth(-z,.032,.062)*(1-smooth(y,1.586,1.642)) if female else zero
        put('trim',-dx*.081*top,-.026*top,-.15*z*top)
        # Hide the scanned elastic behind the crop and the long hair insert.
        tie = smooth(-z,.069,.087)*(1.-smooth(y,1.629,1.645)) if female else zero
        put('tuck',-dx*.43*tail,(1.631-y)*tail,(-.038-z)*tail+.011*tie)
        seat = smooth(y,1.625,1.72)
        put('under_hat',-dx*.135*seat,-.037*top,-.18*z*seat)
        # The roots stay against the skull. Let the loose ends at the temples,
        # fringe and the tied tail lengthen without lowering the entire scalp.
        edge = smooth(local,.047,.083)*(1.-smooth(y,1.647,1.745))
        fringe = smooth(z,.065,.108)*smooth(y,1.642,1.69)
        loose = np.maximum(edge, fringe*(1.-smooth(y,1.692,1.739)))
        put('hair_growth', dx*(.048*top+.017*edge),
            .008*top-.010*loose-.016*tail, .065*z*top+.004*fringe-.006*tail)
    if name == "hair_long":
        # Ease in below the collar, with a little clearance over the shoulders.
        free = 1.-smooth(y,1.315,1.533)
        put("hair_growth", .020*dx*free, -.031*free, -.009*free)
    if name == "beard_stubble":
        # Each whisker is a triangular blade, with the tip last. Leave both
        # root vertices in place. A negative weight shortens a new beard.
        delta = np.zeros_like(p)
        delta[2::3] = p[2::3] - .5*(p[0::3]+p[1::3])
        result["beard_growth"] = delta
    if name == "beard_mustache":
        corners = smooth(local,.011,.035)
        ends = 1.-smooth(y+.012*(local/.035)**2.4,1.573,1.581)
        put("beard_growth",dx*.139*ends,-.006*corners*ends,.002*ends)
    if name == "beard_full":
        tips = (1.-smooth(y,1.506,1.564))*smooth(z,.016,.061)
        put("beard_growth",dx*.089*tips,-.014*tips,.006*tips)
    return result

