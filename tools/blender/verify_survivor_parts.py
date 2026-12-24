"""Check both soles at animation keys for the minimum, neutral and maximum build."""
from pathlib import Path
import sys
import numpy as np
from mathutils.bvhtree import BVHTree

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from survivor_rig import Glb, OUTPUT
from survivor_ground import minimum_y, transforms_for
from survivor_sway import CHANNELS, PACK_GAIN, samples
from survivor_straps import pad_faces
from survivor_finish import boundary


def elevations(src, mesh, poses):
    prim = mesh["primitives"][0]
    p,j,w = [src.array(prim["attributes"][key]) for key in ("POSITION","JOINTS_0","WEIGHTS_0")]
    fields = mesh.get("extras",{}).get("targetNames",[])
    result = []
    for amount in (-1,0,1):
        q = p.copy()
        for field,target in zip(fields,prim.get("targets",[])):
            if field in ("fat","muscle") and amount<0:
                continue
            q += amount*src.array(target["POSITION"])
        result.append(minimum_y(q,j,w,poses))
    return np.array(result)


def check_idle(src, poses):
    skin = src.doc["skins"][0]
    names = [src.doc["nodes"][i]["name"].split(":")[-1] for i in skin["joints"]]
    inverse = src.array(skin["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1)
    world = poses @ np.linalg.inv(inverse)
    if not np.allclose(world[0],world[-1],atol=1.e-5):
        raise ValueError("Idle loop has a discontinuity")
    for joint in ["Hips","LeftFoot","RightFoot","LeftToeBase","RightToeBase"]:
        if np.ptp(world[:,names.index(joint)],axis=0).max() > .00001:
            raise ValueError("Moving support joint "+joint)
    head = world[:,names.index("Head")]
    if np.ptp(head[:,:,:3],axis=0).max() > 1.e-4 or np.ptp(head[:,0,3]) > .0001:
        raise ValueError("Head turns or sways")
    for joint in ["LeftArm","RightArm"]:
        y = world[:,names.index(joint),1,3]
        peaks = np.count_nonzero((y[1:-1]>y[:-2]) & (y[1:-1]>=y[2:]))
        if peaks != 2 or not .0005 < np.ptp(y) < .006:
            raise ValueError("Unexpected breathing amplitude or cadence")
        print(joint,"lift",round(1000*np.ptp(y),3),"mm",peaks,"breaths")


def check_hand_fit(src, sex, poses):
    """Check exposed fingers against the body of each garment, excluding cuffs."""
    meshes = {mesh["name"]:mesh for mesh in src.doc["meshes"]}
    def surface(name, pose, room, build, jacket):
        mesh = meshes[name]
        a = mesh["primitives"][0]
        p,j,w = [src.array(a["attributes"][k]) for k in ("POSITION","JOINTS_0","WEIGHTS_0")]
        q = p.copy()
        # Match the combined frame, fat, muscle, waist and hip controls in SurvivorParts.
        values = dict.fromkeys(("frame","fat","muscle","waist","hips"),build)
        values.update(arm_room=room,bare_wrist=float(not jacket))
        for key,slot in zip(mesh["extras"]["targetNames"],a["targets"]):
            if values.get(key):
                q += values[key]*src.array(slot["POSITION"])
        q = np.einsum("vj,vjki,vi->vk",w,pose[j],np.column_stack([q,np.ones(len(q))]))[:,:3]
        tri = src.array(a["indices"]).reshape(-1,3)
        if name!="hands":
            tri = tri[abs(p[tri,0]).max(1)<.49]
        return BVHTree.FromPolygons(q.tolist(),tri.tolist(),all_triangles=True)
    for step in (0,65):
        for build in (0.,1.):
            for jacket in (True,False):
                tops = ["outer_original"] if jacket else ["top_tee","top_hoodie","top_base"]
                for top in tops:
                    limit = 1.07 if sex=="female" and top=="top_base" else 1.
                    room = min(limit,1.03*build+(.13 if sex=="female" and not jacket else 0.))
                    hand = surface("hands",poses[step],room,build,jacket)
                    for name in [top,"bottom_original","bottom_shorts","bottom_base"]:
                        if hand.overlap(surface(name,poses[step],room,build,jacket)):
                            raise ValueError(f"{sex} hand overlaps {name}, frame {step}, build {build}")
    print(sex,"idle hands clear of clothing at keys 0 and 65")


def check_stride(src, sex, clip, poses, curves):
    """Check front panels in stride and the full waist circumference in crouch."""
    crouched = clip=="crouch_walk"
    def panels(mesh):
        a = mesh["primitives"][0]
        p,j,w = [src.array(a["attributes"][k]) for k in ("POSITION","JOINTS_0","WEIGHTS_0")]
        tri = src.array(a["indices"]).reshape(-1,3)
        centre = p[tri].mean(axis=1)
        select = (centre[:,1]>.75)&(centre[:,1]<1.06)&(centre[:,2]>.018)
        if crouched:
            select = (centre[:,1]>.58)&(centre[:,1]<1.24)
            target = mesh["extras"]["targetNames"].index("crouch_fit")
            if mesh["name"].startswith("top_"):
                # The front hem folds into the lap on purpose. The rest stays clear.
                select &= ~((p[:,2]>-.05)&(p[:,1]<1.06))[tri].any(axis=1)
            p = p+src.array(a["targets"][target]["POSITION"])
        ids,local = np.unique(tri[select],return_inverse=True)
        points = np.tile(np.column_stack([p[ids],np.ones(len(ids))]),(len(poses),1,1))
        for key,target in zip(mesh["extras"]["targetNames"],a["targets"]):
            if key in CHANNELS:
                delta = src.array(target["POSITION"])[ids]
                points[:,:,:3] += curves[:,CHANNELS.index(key),None,None]*delta
        posed = np.einsum("vj,nvjki,nvi->nvk",w[ids],poses[:,j[ids]],points)[:,:,:3]
        indices = local.reshape(-1,3).tolist()
        for frame in posed:
            yield BVHTree.FromPolygons(frame.tolist(),indices,all_triangles=True)

    meshes = {mesh["name"]:mesh for mesh in src.doc["meshes"]}
    shorts = list(panels(meshes["bottom_shorts"]))
    for top in (["top_hoodie","top_tee","top_base"] if crouched else ["top_hoodie","top_tee"]):
        for frame,panel in enumerate(panels(meshes[top])):
            if shorts[frame].overlap(panel):
                raise ValueError(f"{sex} {clip} shorts intersect {top} at key {frame}")
    print(sex,clip,"shorts clear at",len(shorts),"keys")


# A wider ring between the sleeve end and the wrist shows the inside of the sleeve.
SLEEVE_GAP = .010


def check_wrists(src, sex):
    """The bare hand and the forearm share one loop: the same place, light and skin."""
    def attrs(name, field=None):
        mesh = next(m for m in src.doc["meshes"] if m["name"]==name)
        a = mesh["primitives"][0]
        p,n,j,w = [src.array(a["attributes"][k]) for k in ("POSITION","NORMAL","JOINTS_0","WEIGHTS_0")]
        if field:
            p = p+src.array(a["targets"][mesh["extras"]["targetNames"].index(field)]["POSITION"])
        skin = np.zeros((len(p),53))
        np.add.at(skin,(np.arange(len(p))[:,None],j),w)
        return p,n,skin,src.array(a["indices"]).reshape(-1,3)

    arm = attrs("body_forearm")
    hand = attrs("hands","bare_wrist")
    rim = np.unique(boundary(dict(p=hand[0],tri=hand[3])))
    rim = rim[abs(hand[0][rim,0])<.70]
    if len(rim)<40:
        raise ValueError(f"{sex} wrist seam missing")
    for i in rim:
        # The stump is stored tucked. One micrometre covers the float sum that restores it.
        shared = np.flatnonzero(abs(arm[0]-hand[0][i]).max(axis=1)<1.e-6)
        if not len(shared) or any(not np.allclose(a[shared],b[i]) for a,b in zip(arm[1:3],hand[1:3])):
            raise ValueError(f"{sex} wrist seam mismatch at {i}")
    # Check the outward direction against the centreline of each side.
    p,_,_,tri = attrs("wrist_bridge")
    radial = p*[0,1,1]
    for side in (-1,1):
        sel = p[:,0]*side>0
        radial[sel] -= radial[sel].mean(axis=0)
    a,b,c = p[tri].transpose(1,0,2)
    projected = (np.cross(b-a,c-a)*radial[tri].mean(axis=1)).sum(axis=1)
    if np.any(projected<=0.):
        raise ValueError(f"{sex} wrist fold on {np.count_nonzero(projected<=0.)} triangles")
    print(sex,len(rim),"shared wrist vertices,",len(tri),"outward triangles")


def check_sleeves(glb, sex, clip, poses):
    """No hand through a sleeve end, and no open ring between the scanned sleeve and the wrist.

    The man's sleeves are rolled up, so his scanned forearm is skin: its whole end stays in the hand.
    """
    meshes = {m["name"]:m for m in glb.doc["meshes"]}
    def posed(names, pose, field=None):
        rest,moved,faces = [],[],[]
        for name in names:
            mesh = meshes[name]
            a = mesh["primitives"][0]
            p,j,w = [glb.array(a["attributes"][k]) for k in ("POSITION","JOINTS_0","WEIGHTS_0")]
            q = p.copy()
            if field:
                q += glb.array(a["targets"][mesh["extras"]["targetNames"].index(field)]["POSITION"])
            faces.append(glb.array(a["indices"]).reshape(-1,3).astype(int)+sum(map(len,rest)))
            rest.append(p)
            moved.append(np.einsum("vj,vjki,vi->vk",w,pose[j],np.column_stack([q,np.ones(len(q))]))[:,:3])
        return np.vstack(rest),np.vstack(moved),np.vstack(faces)

    widest = 0.
    for step in (0,len(poses)//3,2*len(poses)//3):
        for field,names in ((None,("outer_original","arm_original")),("bare_wrist",("top_hoodie",))):
            _,q,tri = posed(["hands"],poses[step],field)
            hand = BVHTree.FromPolygons(q.tolist(),tri.tolist(),all_triangles=True)
            rest,q,tri = posed(names,poses[step])
            tri = tri[abs(rest[tri,0]).min(axis=1)>.55]
            if not len(tri):
                raise ValueError(f"{sex} {names[0]} has no sleeve end")
            bare = field is None and sex=="male"
            # The knit cuff turns in and is meant to sink into the wrist.
            if field is None and not bare and hand.overlap(BVHTree.FromPolygons(q.tolist(),tri.tolist(),all_triangles=True)):
                raise ValueError(f"{sex} {clip} hand through {names[0]} at key {step}")
            # In each direction around the wrist bone, the part of the sleeve end
            # nearest the skin closes the ring. Inside the wrist it is closed.
            end = np.unique(tri)
            end = end[abs(rest[end,0])>(.6835 if bare else .66)]
            side = np.sign(rest[end,0])
            turn = np.arctan2(rest[end,2]+.066+.004*side,rest[end,1]-1.474-.004*side)
            turns = 6 if bare else 12
            sector = (side>0)*turns+np.floor((turn+np.pi)/(2.*np.pi/turns)).astype(int)%turns
            ring = np.full(2*turns,np.inf)
            for v,k in zip(q[end],sector):
                place,normal,_,distance = hand.find_nearest(v.tolist())
                out = distance if (v-place) @ normal > 0. else 0.
                if bare and out:
                    raise ValueError(f"{sex} {clip} forearm end {out*1000:.1f} mm out of the hand at key {step}")
                ring[k] = min(ring[k],out)
            if not np.isfinite(ring).all():
                raise ValueError(f"{sex} {names[0]} sleeve end missing")
            widest = max(widest,ring.max())
            if field:
                # The skin inside the sleeve stays inside the hand and the forearm.
                _,q,tri = posed(["wrist_bridge"],poses[step])
                stub = BVHTree.FromPolygons(q.tolist(),tri.tolist(),all_triangles=True)
                _,q,tri = posed(["body_forearm"],poses[step])
                if stub.overlap(hand) or stub.overlap(BVHTree.FromPolygons(q.tolist(),tri.tolist(),all_triangles=True)):
                    raise ValueError(f"{sex} {clip} wrist stub shows at key {step}")
    if widest>SLEEVE_GAP:
        raise ValueError(f"{sex} {clip} open sleeve end, {widest*1000:.1f} mm from the wrist")
    print(sex,clip,"sleeve ends closed, widest ring mm",round(widest*1000,1))


def check_crowns(glb,sex):
    """Cast onto each crown above the highest hair, including the crop with a hat."""
    meshes = {m["name"]:m for m in glb.doc["meshes"]}
    def surface(name,packed=False):
        mesh = meshes[name]
        prim = mesh["primitives"][0]
        points = glb.array(prim["attributes"]["POSITION"]).copy()
        fields = mesh.get("extras",{}).get("targetNames",[])
        if name.startswith("hair_"):
            keys = ("under_hat","hair_bundle","hair_bundle_hat") if packed else ("under_hat",)
            for key in keys:
                slot = fields.index(key)
                points += glb.array(prim["targets"][slot]["POSITION"])
        return points,glb.array(prim["indices"]).reshape(-1,3)
    hair = np.vstack([surface(name)[0] for name in ("hair_original","hair_long")])
    locks = []
    for packed in (False,True):
        p,tri = surface("hair_long",packed)
        locks.append(BVHTree.FromPolygons(p.tolist(),tri.tolist(),all_triangles=True))
    if "hair_nape" in meshes:
        p,tri = surface("hair_nape")
        nape = BVHTree.FromPolygons(p.tolist(),tri.tolist(),all_triangles=True)
    for name in ("hat_cap","hat_beanie","hat_trail"):
        p,tri = surface(name)
        cap = BVHTree.FromPolygons(p.tolist(),tri.tolist(),all_triangles=True)
        if "hair_nape" in meshes and nape.overlap(cap):
            raise ValueError(f"{sex} nape intersects {name}")
        for packed,tree in enumerate(locks):
            if tree.overlap(cap):
                raise ValueError(f"{sex} long hair intersects {name}, packed={bool(packed)}")
        margin = []
        for x,y,z in hair[hair[:,1] > 1.72]:
            point = cap.ray_cast((x,2.,z),(0.,-1.,0.))[0]
            if point is None or point.y < y:
                raise ValueError(f"{sex} hair above {name} at {x},{y},{z}")
            margin.append(point.y-y)
        print(sex,name,len(margin),"upper hair samples, minimum gap",round(min(margin)*1000,2),"mm")


def check_collar(jacket,facing):
    """Check the old ponytail opening in the idle pose from five rear angles."""
    for slope in (-.65,-.36,0.,.36,.65):
        for x in np.linspace(-.048,-.012,10):
            for y in np.linspace(1.544,1.565,8):
                origin = (x-.19*slope,y+.032,-.25)
                direction = (slope,-.124,1.)
                p,n,_,d = jacket.ray_cast(origin,direction,.34)
                lip,_,_,distance = facing.ray_cast(origin,direction,.34)
                if lip is None or (p is not None and d<distance and n.z>0.):
                    raise ValueError(f"Exposed inner jacket at {x},{y}, slope {slope}")


def check_layers(glb,sex,clip,poses,curves):
    """Compare the worn surfaces using animation keys, independent of frame rate."""
    meshes = {m["name"]:m for m in glb.doc["meshes"]}
    def surface(name,pose,fields=(),points_only=False):
        mesh = meshes[name]
        prim = mesh["primitives"][0]
        p,j,w = [glb.array(prim["attributes"][k]) for k in ("POSITION","JOINTS_0","WEIGHTS_0")]
        q = p.copy()
        for key in fields:
            index = mesh["extras"]["targetNames"].index(key)
            q += glb.array(prim["targets"][index]["POSITION"])
        gain = PACK_GAIN if "hair_bundle" in fields else 1.
        for key,target in zip(mesh.get("extras",{}).get("targetNames",[]),prim.get("targets",[])):
            if key in CHANNELS:
                q += gain*curves[step,CHANNELS.index(key)]*glb.array(target["POSITION"])
        xyz = np.einsum("vj,vjki,vi->vk",w,pose[j],np.column_stack([q,np.ones(len(q))]))[:,:3]
        if points_only:
            return xyz
        tri = glb.array(prim["indices"]).reshape(-1,3)
        return BVHTree.FromPolygons(xyz.tolist(),tri.tolist(),all_triangles=True)

    measurements = {layer:[] for layer in ("jacket","tee","hoodie","base")}
    for step in (0,len(poses)//3,2*len(poses)//3):
        pose = poses[step]
        for layer,gaps in measurements.items():
            name = "outer_original" if layer=="jacket" else "top_"+layer
            garment = surface(name,pose,("pack_press",))
            straps = surface("webbing_"+layer,pose,points_only=True)
            pad = BVHTree.FromPolygons(straps.tolist(),pad_faces(len(straps)).tolist(),all_triangles=True)
            if pad.overlap(garment):
                raise ValueError(f"{sex} {clip} {layer} breaks through shoulder pad at {step}")
            # The outer ribbon starts each half, with five samples per station.
            # Ignore the two ends that are intentionally sewn into the bag.
            for ribbon in np.split(straps,2):
                for point in ribbon[8*5+2:54*5:5]:
                    gaps.append(garment.find_nearest(point)[3])
        fleece = surface("top_hoodie",pose)
        hood = surface("top_hood",pose,("hood_fold",))
        brim = surface("hat_trail",pose)
        collar = surface("hood_inset",pose,("hood_fold",)) if "hood_inset" in meshes else None
        if sex=="female":
            # Only the cuff opening should meet the wrist. The right front
            # sleeve used to expose skin higher up, at the forearm seam.
            wrist = meshes["wrist_bridge"]["primitives"][0]
            tri = glb.array(wrist["indices"]).reshape(-1,3)
            x = glb.array(wrist["attributes"]["POSITION"])[:,0]
            hidden = tri[x[tri].min(axis=1)>=-.690]
            hidden = hidden[x[hidden].max(axis=1)<0.]
            if not len(hidden):
                raise ValueError("Missing covered right wrist seam")
            points = surface("wrist_bridge",pose,points_only=True)
            seam = BVHTree.FromPolygons(points.tolist(),hidden.tolist(),all_triangles=True)
            if seam.overlap(fleece):
                raise ValueError(f"{sex} {clip} wrist through fleece at {step}")
            facing = surface("hood_inset",pose)
            for part in ("face","hair_nape"):
                if facing.overlap(surface(part,pose)):
                    raise ValueError(f"{sex} {clip} collar intersects {part} at {step}")
            if clip=="idle" and step==0:
                check_collar(surface("outer_original",pose),facing)
                check_collar(surface("outer_original",pose,("pack_press",)),facing)
                print("female collar covered at 400 samples each with and without backpack")
        for packed in (False,True):
            fields = ("hair_bundle",) if packed else ()
            grown = surface("hair_long",pose,fields+("hair_growth",))
            if grown.overlap(fleece) or grown.overlap(hood) or (collar and grown.overlap(collar)):
                raise ValueError(f"{sex} {clip} grown hair hits garment at {step}, packed={packed}")
            hat = ("under_hat","hair_bundle_hat") if packed else ("under_hat",)
            grown_hat = surface("hair_long",pose,fields+hat+("hair_growth",))
            if grown_hat.overlap(brim) or (collar and grown_hat.overlap(collar)):
                raise ValueError(f"{sex} {clip} grown hair hits brim or insert at {step}, packed={packed}")
            hair = surface("hair_long",pose,fields)
            if hair.overlap(fleece) or hair.overlap(hood):
                raise ValueError(f"{sex} {clip} hair through hood at {step}, packed={packed}")
            fields += ("under_hat","hair_bundle_hat") if packed else ("under_hat",)
            seated = surface("hair_long",pose,fields)
            if seated.overlap(brim):
                raise ValueError(f"{sex} {clip} hair through brim at {step}, packed={packed}")
            if collar and (hair.overlap(collar) or seated.overlap(collar)):
                raise ValueError(f"{sex} {clip} hair through jacket insert at {step}, packed={packed}")
    for layer,gaps in measurements.items():
        # Allow extra room over the scanned jacket's raised pockets and piping.
        limit = .016 if layer=="jacket" else .013
        if np.percentile(gaps,95)>limit:
            raise ValueError(f"{sex} {clip} {layer} loose straps: {np.percentile(gaps,95)}")
    print(sex,clip,"strap p95 mm",{k:round(np.percentile(v,95)*1000,1) for k,v in measurements.items()})


def verify(sex):
    glb = Glb(OUTPUT.parent/"survivor_parts"/f"parts_{sex}.glb")
    def positions(mesh):
        return glb.array(mesh["primitives"][0]["attributes"]["POSITION"])
    seams = {tuple(v) for m in glb.doc["meshes"] if m["name"] in ("face","outer_original")
             for v in positions(m)}
    for mesh in glb.doc["meshes"]:
        name = mesh["name"]
        if name in ("hair_original","hair_long") or name.startswith("beard_"):
            key = name.split("_")[0]+"_growth"
            i = mesh["extras"]["targetNames"].index(key)
            delta = glb.array(mesh["primitives"][0]["targets"][i]["POSITION"])
            length = np.linalg.norm(delta,axis=1)
            if not .001 < length.max() < .035 or mesh["weights"][i] != 0:
                raise ValueError(f"Unexpected default or growth travel on {name}")
            if name == "beard_stubble" and np.any(delta.reshape(-1,3,3)[:,:2]):
                raise ValueError("Whisker roots have moved")
            if name == "hair_original":
                border = [tuple(v) in seams for v in positions(mesh)]
                if not any(border) or np.any(delta[border]):
                    raise ValueError(f"{sex} hair growth opens the scalp boundary")
                print(sex,sum(border),"fixed hairline vertices")
            print(sex,name,"max growth travel mm",round(float(length.max())*1000,2))
        if name.startswith(("top_", "shoes_", "gloves_", "bottom_")) or name in (
                "face","outer_original","hands","wrist_bridge","body_forearm","neck_liner",
                "arm_original","body_shin","ankle_bridge","waist_bridge"):
            attr = mesh["primitives"][0]["attributes"]
            xy = glb.array(attr["TEXCOORD_1"])*.1+[0,1.6]
            if not np.allclose(xy,glb.array(attr["POSITION"])[:,:2],atol=1e-6,rtol=0):
                raise ValueError(f"{sex} lost reference positions on {name}")
            depth = glb.array(attr["COLOR_0"])[:,3]
            z = (depth-.5)*.5
            if not np.allclose(z,positions(mesh)[:,2],atol=1e-6,rtol=0):
                raise ValueError(f"{sex} lost wear depth on {name}")
            material = glb.doc["materials"][mesh["primitives"][0]["material"]]
            if material.get("alphaMode","OPAQUE") != "OPAQUE":
                raise ValueError(f"{sex} {name} uses depth as opacity")
    # The cords are part of the rolled hood, never of the fleece beneath it.
    # Old cord tips showed through the throat in a front-facing close-up.
    fleece = next(m for m in glb.doc["meshes"] if m["name"]=="top_hoodie")
    x,y,z = glb.array(fleece["primitives"][0]["attributes"]["POSITION"]).T
    if np.any((abs(x)<.04)&(y>1.50)&(z>.03)):
        raise ValueError(f"{sex} stray hood cord above the front neckline")
    check_crowns(glb,sex)
    check_wrists(glb,sex)
    shoes = {m["name"]:m for m in glb.doc["meshes"] if m["name"].startswith("shoes_")}
    required = {"idle","walk","run","crouch_walk"}
    for clip in glb.doc["animations"]:
        name = clip["name"]
        check_sleeves(glb,sex,name,transforms_for(glb,clip))
        if name not in required:
            continue
        required.remove(name)
        poses = transforms_for(glb,clip)
        curves = np.zeros((len(poses),len(CHANNELS)))
        if name != "idle":
            curves[:-1] = samples(glb,clip)
            curves[-1] = curves[0]
        check_layers(glb,sex,name,poses,curves)
        if name == "idle":
            check_idle(glb,poses)
            check_hand_fit(glb,sex,poses)
        if name in ("walk","run","crouch_walk"):
            check_stride(glb,sex,name,poses,curves)
        reference = elevations(glb,shoes["shoes_original"],poses)
        alternate = elevations(glb,shoes["shoes_sneakers"],poses)
        if not np.allclose(reference,alternate,atol=0.0001,rtol=0):
            raise ValueError(f"{sex} {name} shoe swap changed contact")
        if name != "run" and not np.allclose(reference,0.001,atol=0.0001,rtol=0):
            raise ValueError(f"{sex} {name} lost floor contact")
        if not np.allclose(reference,reference[1],atol=0.0001,rtol=0):
            raise ValueError(f"{sex} {name} shape changed foot clearance")
        print(sex,name,len(poses),"keys",round(reference.min()*1000,3),round(reference.max()*1000,3),"mm")
    if required:
        raise ValueError(f"Missing clips {required}")


if __name__ == "__main__":
    for sex in ("male","female"):
        verify(sex)

