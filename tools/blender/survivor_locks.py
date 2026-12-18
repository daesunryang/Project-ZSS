"""Layered tapered locks following the study skull, collar and backpack."""
import numpy as np
from mathutils.bvhtree import BVHTree
from survivor_rig import smooth, unit


def crown_path(tree,origin,angle,phase,layer,rows):
    """Ray-fit the roots to the scan. Smooth small bumps without bridging the part."""
    t = np.linspace(0.,1.,rows)
    theta = .09+.09*np.sin(phase)+6.8*t
    azimuth = angle+.032*np.sin(phase+9.*t)
    along = np.column_stack((np.sin(azimuth),np.zeros(rows),-np.cos(azimuth)))
    directions = np.sin(theta[:,None])*along
    directions[:,1] = np.cos(theta)
    radius = []
    for d in directions[t<.31]:
        hit = tree.ray_cast(origin+.22*d,-d,.18)[0]
        radius.append(np.linalg.norm(np.asarray(hit)-origin) if hit is not None else .09)
    r = np.convolve(np.pad(radius,1,mode='edge'),[.22,.56,.22],mode='valid')
    offset = -.015+(.012+.0031*layer)*smooth(t,.015,.108+.039*np.cos(phase))
    # The study has short tufts that project above the crown. Keep the new
    # surface beyond their peaks and blend the ends back into the nape.
    offset += .007*smooth(t,.025,.108)*(1.-smooth(t,.195,.28))
    return origin+directions*(np.pad(r,(0,rows-len(r)),mode='edge')+offset)[:,None],directions


def long_hair(sex, crown, covered=False):
    female = sex=="female"
    rng = np.random.default_rng(43 if female else 71)
    # Each lock starts inside the crown. Ribbons follow the same UV strip from
    # the project's hair atlas, with different widths, tips and highlights.
    pts,uv,tri,colors,joints,weights,stowed,flat = [],[],[],[],[],[],[],[]
    mid,tip,lift = [],[],[]
    rows,cols = 29,8
    if not covered:
        tree = BVHTree.FromPolygons(crown["p"].tolist(),crown["tri"].tolist(),all_triangles=True)
    origin = np.array([.006 if female else -.004,1.666,-.016])
    guides = []
    tau = np.pi*2.
    for layer,count in enumerate((19,23,17,37,32)):
        for num,a in enumerate(np.linspace(-1.21,1.21,count)):
            angle = a+rng.uniform(-.029,.029)
            outer = abs(angle)/1.24
            phase = rng.random()*tau
            width = rng.uniform(.012,.017) if layer<2 else rng.uniform(.004,.010)
            length = (.41 if female else .365) + rng.uniform(-.038,.032)-.058*outer-.018*min(layer,2)
            shade = rng.uniform(.86,1.11)
            if layer==1:
                width *= .74
            elif layer==2:
                width *= .64
            elif layer>2:
                width *= .30 if layer==3 else .16
            if not covered:
                path,radial = crown_path(tree,origin,angle,phase,layer,rows)
            for row,t in enumerate(np.linspace(0.,1.,rows)):
                # Bury the open ring of every lock inside the scalp. Vary the
                # emergence point along the crown instead of a horizontal seam.
                root = 1.-smooth(t,.015,.31)
                rise = (.059+.009*np.sin(phase)+.005*np.cos(7.*angle)-.012*outer)*root
                if covered:
                    root = 1.-smooth(t,0.,.21)
                    rise = (.010+.016*np.sin(phase)+.006*np.cos(7.*angle))*root
                y = 1.706-length*t+rise
                lay = smooth(t,0.,.17+.05*np.cos(phase))
                sweep = 1.-smooth(y,1.493,1.652)
                flare = 1.-smooth(y,1.446,1.56)
                tail = smooth(t,.61,1.)
                radius = (.068 if female else .073)+.029*lay+.006*min(layer,2)
                if not covered and layer>2:
                    radius += (.0023*(layer-2)+.003*np.sin(phase+13.*t))*smooth(t,.22,.4)
                # Follow the oval of the skull from the crown to the occiput.
                arc = np.sin(min(1.,t/.157)*np.pi*.5)
                if covered:
                    radius -= (.027 if female else .014)*root
                else:
                    radius -= (.039 if female else .033)*(1.-arc)
                    radius += (.012 if female else .021)*root*arc
                thick = (.006,.0032,.0017,.00085,.00044)[layer]
                x = (.006 if female else -.004) + np.sin(angle)*radius*(1.-.16*tail)
                z = -.016-np.cos(angle)*radius
                x += .006*np.sin(phase+9.*t)*lay + .011*np.sin(6.*t+1.)*tail
                z -= (.106+.018*outer)*sweep + .036*flare
                z += .009*np.sin(phase+t*9.)*lay
                # The locks relax toward the back below the shoulder blades.
                # Curl each tip inward by a different amount without moving roots.
                curl = smooth(t,.72,1.)
                x += curl*.006*np.sin(phase+10*t)
                z += curl*(.016+.006*np.cos(phase))
                amount = 1.-.982*smooth(t,.57+.12*np.sin(phase),1.)
                # The bundled style ends above the pack's shoulder yoke.
                gather = smooth(t,.12,.92)
                packed_y = 1.706-(.193+.012*np.sin(phase)+.008*layer-.013*outer)*t+rise
                if not covered:
                    packed_y -= .15*t*root
                packed_z = -.016-np.cos(angle)*radius-(.070+.056*outer)*gather
                packed_z += .005*np.sin(phase+t*8.)*lay+.016*t*t
                packed_x = (1.-.52*gather)*x
                if not covered:
                    blend = smooth(t,.164,.31)
                    x,y,z = path[row]*(1.-blend)+np.array([x,y,z])*blend
                    packed_x,packed_y,packed_z = path[row]*(1.-blend)+np.array([packed_x,packed_y,packed_z])*blend
                    amount *= .22+.78*smooth(t,.025,.181)
                    guide = radial[row]*(1.-blend)+np.array([np.sin(angle)*.7,0.,-np.cos(angle)])*blend
                    guides.append(guide)
                pull = smooth(y,1.43,1.62)
                for col,v in enumerate(np.arange(cols)*tau/cols):
                    u = np.cos(v)
                    side = width*u*amount
                    depth = thick*np.sin(v)*amount
                    tx = side*np.cos(angle)+depth*np.sin(angle)
                    tz = side*np.sin(angle)-depth*np.cos(angle)
                    px,pz = x+tx,z+tz
                    pts.append([px,y,pz])
                    stowed.append([packed_x-x-.52*gather*tx,packed_y-y,packed_z-z])
                    flat.append([0.,0.,.046*sweep*(1.-outer*.35)])
                    # Keep the root fixed. The thinner outer locks bend later.
                    weight = smooth(t,.35,.94)
                    end = smooth(t,.56+.04*np.sin(phase),1.)
                    length_gain = (.92+.08*np.cos(phase))*(1.-.17*outer)
                    mid.append([.019*weight*length_gain,.002*weight*np.sin(angle),0.])
                    tip.append([.029*end*length_gain,.003*end*np.sin(phase),
                                .004*end*np.sin(angle)])
                    lift.append([.003*end*np.sin(phase),.015*end*length_gain,
                                 -.021*weight*length_gain])
                    uv.append([.382+u*.030,.046+t*.144])
                    sheen = .97+.055*np.sin(phase+13.*u)+.058*np.cos(t*11.+phase)
                    base = np.array([.042,.026,.020] if female else [.015,.014,.016])
                    colors.append(base*(sheen*shade*(.94+.023*layer)))
                    joints.append([32,11,0,0])
                    weights.append([pull,1.-pull,0.,0.])
                    if row:
                        i = len(pts)-1
                        k = i+1 if col<cols-1 else i+1-cols
                        tri.extend([[i-cols,i,k-cols],[k-cols,i,k]])
    points = np.asarray(pts)
    bundle = np.asarray(stowed)
    if female:
        # Keep tips off the high padded jacket collar even under the pack.
        # Thin tops already have a flatter profile, so cancel the extra sweep.
        fan = .014*smooth(abs(points[:,0]-.006),.061,.091)*(1.-smooth(points[:,1],1.52,1.596))
        points[:,2] -= fan
        flat = np.asarray(flat)
        flat[:,2] += fan
        bundle[:,2] += fan
        gathered_y = points[:,1]+bundle[:,1]
        bundle[:,1] += .58*np.maximum(1.618-gathered_y,0.)
        bundle[:,2] -= .012*(1.-smooth(gathered_y,1.54,1.613))
        # Turn the free ends down behind the padded collar, below the brim.
        ends = 1.-smooth(points[:,1],1.388,1.535)
        bundle[:,1] -= .028*ends
        bundle[:,2] -= .021*ends
    # Bundling lifts the ends toward the brim. Compute their tuck at the
    # bundled height, subtracting the ordinary hat correction already applied.
    def tuck(coords, packed):
        x,y,z = coords.T
        centre = .0065 if female else -.004
        seat = smooth(y,1.545 if packed else 1.588,1.63 if packed else 1.654)
        # Give the back of the women's sloping brim room for the fine outer layer.
        depth = .46 if packed else (.376 if female else .32)
        return np.column_stack((-.27*(x-centre)*seat,-.012*seat,-depth*z*seat))
    if covered:
        return points+tuck(points,False),points+bundle+tuck(points+bundle,True)
    # The soft crown flattens under a hat, including the shorter bundled locks.
    seated, gathered = long_hair(sex,crown,covered=True)
    under = seated-points
    correction = gathered-seated-bundle
    if female:
        # Apply the brim clearance after gathering so the tuck cannot undo it.
        below_brim = 1.-smooth(points[:,1],1.49,1.594)
        correction[:,1] -= .019*below_brim
        correction[:,2] -= .003*below_brim
    # Share the outer flow of neighbouring locks instead of lighting every
    # cross section as a separate glossy cylinder.
    rings = points.reshape(-1,rows,cols,3)
    axis = unit(np.gradient(rings.mean(axis=2),axis=1))
    guide = np.asarray(guides).reshape(-1,rows,3)
    guide = unit(guide-axis*(axis*guide).sum(2,keepdims=True))
    cross = unit(np.cross(axis,guide))
    ripple = np.cos(tau*np.arange(cols)/cols)[None,None,:,None]
    normals = unit(guide[:,:,None,:]+.23*cross[:,:,None,:]*ripple).reshape(-1,3)
    return dict(name="hair_long",p=points,n=normals,tri=np.asarray(tri),j=np.array(joints),
                w=np.array(weights),rgb=np.array(colors),uv=np.array(uv),material="hair",
                fields={"hair_bundle":bundle,"hair_flat":np.asarray(flat),
                        "sway_mid":np.asarray(mid),"sway_tip":np.asarray(tip),
                        "sway_lift":np.asarray(lift),
                        "under_hat":under,"hair_bundle_hat":correction})

