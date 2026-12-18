"""Make the two fixed-outfit survivor pilots with the existing 53-joint rig.

Run from the repository root with Blender in background mode. No Blender
scene export or animation resampling. The original GLBs stay untouched.
"""
from pathlib import Path
import json
import struct
import sys
import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from survivor_ground import grounded_hips

SOURCE = Path("art/survivor_rig")
RIG = Path("assets/models/realpilot/people/person_modular.glb")
OUTPUT = Path("assets/models/realpilot/survivors")
HEIGHT = 1.80
TYPES = {"VEC3": 3, "VEC4": 4, "MAT4": 16, "VEC2": 2, "SCALAR": 1}
FORMATS = {5126: "<f4", 5123: "<u2", 5122: "<i2", 5120: "i1", 5125: "<u4"}
# Hand-picked joint centres in the reference A poses, in metres at 1.80 m.
# Per side: upper arm, elbow and wrist. Positive X is the actor's left.
LANDMARKS = {
    "male": [
        [[.185,1.408,-.046],[.398,1.235,-.038],[.530,1.142,.062]],
        [[-.185,1.416,-.048],[-.402,1.252,-.040],[-.542,1.151,.060]],
    ],
    "female": [
        [[.173,1.406,-.023],[.350,1.191,-.034],[.502,1.047,.008]],
        [[-.172,1.394,-.018],[-.346,1.187,-.016],[-.505,1.052,.041]],
    ],
}


class Glb:
    def __init__(self, path):
        data = path.read_bytes()
        end = 20 + struct.unpack_from("<I", data, 12)[0]
        self.doc = json.loads(data[20:end])
        self.blob = data[end + 8:]
        if "EXT_meshopt_compression" in self.doc.get("extensionsUsed", []):
            raise ValueError(f"Use the unpacked study model for {path}")

    def view(self, index):
        view = self.doc["bufferViews"][index]
        start = view.get("byteOffset", 0)
        return self.blob[start:start + view["byteLength"]]

    def array(self, index):
        acc = self.doc["accessors"][index]
        view = self.doc["bufferViews"][acc["bufferView"]]
        dtype = np.dtype(FORMATS[acc["componentType"]])
        size = TYPES[acc["type"]]
        return np.ndarray((acc["count"], size), dtype, buffer=self.blob,
                          offset=view.get("byteOffset", 0) + acc.get("byteOffset", 0),
                          strides=(view.get("byteStride", size * dtype.itemsize), dtype.itemsize))


class Writer:
    def __init__(self):
        self.doc = {"asset": {"version": "2.0", "generator": "LAST HAVEN survivor_rig"},
                    "bufferViews": [], "accessors": []}
        self.blob = bytearray()

    def block(self, data, target=None):
        view = {"buffer": 0, "byteLength": len(data), "byteOffset": len(self.blob)}
        if target:
            view["target"] = target
        self.doc["bufferViews"].append(view)
        self.blob.extend(data)
        self.blob.extend(bytes(-len(self.blob) % 4))
        return len(self.doc["bufferViews"]) - 1

    def add(self, values, kind, component=5126, bounds=False, target=None):
        array = np.ascontiguousarray(values, dtype=FORMATS[component]).reshape(-1, TYPES[kind])
        if not np.isfinite(array).all():
            raise ValueError("nonfinite geometry or animation")
        a = {"bufferView": self.block(array.tobytes(), target), "componentType": component,
             "count": len(array), "type": kind}
        if bounds:
            a.update(min=array.min(0).tolist(), max=array.max(0).tolist())
        self.doc["accessors"].append(a)
        return len(self.doc["accessors"]) - 1

    def save(self, path):
        self.doc["buffers"] = [{"byteLength": len(self.blob)}]
        head = json.dumps(self.doc, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        path.write_bytes(struct.pack("<4sIII4s", b"glTF", 2, 28 + len(head) + len(self.blob),
                                     len(head), b"JSON") + head +
                         struct.pack("<I4s", len(self.blob), b"BIN") + self.blob)


def smooth(x, low, high):
    t = np.clip((x-low)/(high-low), 0, 1)
    return t*t*(3-2*t)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-10)


def frame(vector):
    """Basis with the long axis along the limb and a forward-facing normal."""
    axis = unit(vector)
    up = unit(np.cross([0.,0.,1.], axis))
    return np.stack([axis, up, np.cross(axis, up)], axis=1)


def bind(points, triangles, rest, sex):
    x, y, z = points.T
    w = np.zeros((len(x), len(rest)))
    transforms = np.tile(np.eye(4), (len(rest), 1, 1))
    female = sex == "female"
    # The study holds its arms out. The curve runs through the empty space
    # under each armpit so the jacket hem never follows the elbow.
    arm = smooth(abs(x), .146, .278) * smooth(y, 1.12 - (abs(x)-.23)*1.12,
                                              1.31 - (abs(x)-.23)*1.12)
    arm = np.maximum(arm, smooth(abs(x), .225 if not female else .237, .275))
    lower = (1-smooth(y,.81,1.04))*(1-arm)
    core = 1-lower-arm
    spine, chest, ribs = [smooth(y, a,b) for a,b in [(.99,1.13),(1.09,1.21),(1.18,1.34)]]
    neck = smooth(y,1.465,1.551)*(1-smooth(abs(x),.062,.135))
    head = smooth(y,1.51,1.575)
    # A forward jaw sits much lower than the ears. Without this mask a nod
    # pins the chin to the neck and visibly shortens the lower lip.
    jaw = smooth(z,.008,.062)*smooth(y,1.466,1.521)*(1-smooth(abs(x),.072,.12))
    head = np.maximum(head,jaw)
    if female:
        # Tie the ponytail to the head instead of the hood.
        head = np.maximum(head, smooth(-z,.104,.165)*smooth(y,1.456,1.507))
    neck = np.maximum(head, neck)
    w[:,0] = core*(1-spine)
    w[:,9] = core*(spine-chest)
    w[:,10] = core*(chest-ribs)
    w[:,11] = core*(ribs-neck)
    w[:,31] = core*(neck-head)
    w[:,32] = core*head
    for side, leg, shoulder, marks in [(1,1,12,0),(-1,5,33,1)]:
        # Blend adjoining leg weights only at the crotch.
        share = smooth(side*x,-.071,.071)
        share = np.where(y<.787, (side*x>0).astype(float), share)
        stripe = share*lower
        knee = smooth(y,.405,.619)
        ankle = smooth(y,.091,.209)
        toe = smooth(z,.056,.144)*(1-smooth(y,.067,.125))
        w[:,leg] = stripe*knee
        w[:,leg+1] = stripe*(ankle-knee)
        w[:,leg+2] = stripe*(1-ankle)*(1-toe)
        w[:,leg+3] = stripe*(1-ankle)*toe
        # Bring the wide stance back to the rig's neutral leg spacing.
        offset = .039 if female else .019
        for i,factor in enumerate([0.,.36,1.,1.]):
            transforms[leg+i,0,3] = -side*offset*factor
        a,b,c = np.array(LANDMARKS[sex][marks])
        stripe = arm*(side*x>0)
        shoulder_mix = smooth(side*x,.115,.254)
        elbow = smooth((points-b) @ unit(c-a),-.088,.089)
        wrist = smooth((points-c) @ unit(c-b),-.048,.045)
        w[:,shoulder] = stripe*(1-shoulder_mix)
        w[:,shoulder+1] = stripe*(shoulder_mix-elbow)
        w[:,shoulder+2] = stripe*(elbow-wrist)
        w[:,shoulder+3] = stripe*wrist
        for j,(start,end) in enumerate([(a,b),(b,c),(c,2*c-b)]):
            joint = shoulder+1+j
            target = rest[joint,:3,3]
            direction = rest[joint+1,:3,3]-target if j<2 else np.array([side,0,0])
            ratio = np.linalg.norm(direction)/np.linalg.norm(end-start) if j<2 else 1.
            mat = frame(direction) @ np.diag([ratio,1,1]) @ frame(end-start).T
            transforms[joint,:3,:3] = mat
            transforms[joint,:3,3] = target - mat @ start
    # Diffuse only over real edges, including both sides of a UV seam.
    _, idx, first = np.unique(points, axis=0, return_index=True, return_inverse=True)
    first = first.reshape(-1)
    links = first[triangles]
    edges = np.concatenate([links[:,[0,1]],links[:,[1,2]],links[:,[2,0]]])
    edges = np.concatenate([edges, edges[:,::-1]])
    src,dst = edges.T
    dense = np.maximum(w[idx],0)
    count = np.maximum(np.bincount(src,minlength=len(idx)),1)
    active = np.flatnonzero(dense.max(0))
    for _ in range(5):
        for col in active:
            avg = np.bincount(src, dense[dst,col], minlength=len(idx))/count
            dense[:,col] = .55*dense[:,col]+.45*avg
    w = dense[first]
    joints = np.argsort(-w,axis=1,kind="stable")[:,:4]
    weights = np.take_along_axis(w,joints,axis=1)
    weights[weights < 1e-5] = 0.
    joints[weights == 0] = 0
    weights /= weights.sum(axis=1,keepdims=True)
    skin = np.einsum("ni,nijk->njk", weights, transforms[joints])
    posed = np.einsum("nij,nj->ni",skin[:,:3,:3],points) + skin[:,:3,3]
    return posed,joints,weights,skin[:,:3,:3]

def surface_details(points, normals, triangles, sex):
    """Shade the brow ridge, and accentuate small creases on fingers and shoes."""
    x,y,z = points.T
    eye = 1.656 if sex == "female" else 1.640
    center = .004 if sex == "female" else -.002
    dx = np.abs(x-center)
    front = smooth(z,.065,.088) * (1-smooth(z,.109,.12) if sex=="male" else 1.)
    brow = eye+.018+.005*np.exp(-((dx-.039)/.014)**2)
    band = smooth(dx,.008,.022)*(1-smooth(dx,.043,.057))
    shadow = np.exp(-((y-brow)/.005)**2)*front*band
    lids = np.exp(-((y-eye-.002)/.004)**2)*front*band
    face = (1-smooth(dx,.044,.067)) * (1-smooth(abs(y-eye),.021,.042)) * front
    hands = smooth(np.abs(x),.53,.59)*(1-smooth(y,1.12,1.18))
    shoes = 1-smooth(y,.082,.145)
    unique, ids = np.unique(points,axis=0,return_inverse=True)
    ids = ids.reshape(-1)
    links = ids[triangles]
    edges = np.concatenate([links[:,[0,1]],links[:,[1,2]],links[:,[2,0]]])
    i,j = np.concatenate([edges,edges[:,::-1]]).T
    count = np.maximum(np.bincount(i,minlength=len(unique)),1)
    avg = np.column_stack([np.bincount(i,unique[j,k],minlength=len(unique))/count for k in range(3)])
    # Share displacements across texture seams, even when split normals differ.
    delta = (unique-avg)[ids]
    detail = .34*hands+.23*shoes+.14*face
    crease = np.clip(-np.einsum("ij,ij->i",delta,normals)*800.,0.,1.)
    tone = np.clip(1.-.40*shadow-.26*lids-1.15*detail*crease,.44,1.)
    shift = np.clip(delta,-.002,.002)*detail[:,None]
    shift[:,1] = np.maximum(shift[:,1],-y)
    return points+shift,np.repeat(tone[:,None],3,axis=1)


def relaxed_idle(rig,clip,sex):
    """Correct the raised chin and relax the outspread arms only while idle."""
    if clip["name"] != "idle":
        return {}
    from mathutils import Quaternion, Vector
    angles = {"Head": ((1,0,0), 8. if sex=="male" else 9.),
              "LeftArm": ("Z", -5.), "RightArm": ("Z", 5.)}
    result = {}
    for channel in clip["channels"]:
        node = rig.doc["nodes"][channel["target"]["node"]]
        name = node["name"].split(":")[-1]
        if name not in angles or channel["target"]["path"] != "rotation":
            continue
        axis,angle = angles[name]
        index = clip["samplers"][channel["sampler"]]["output"]
        track = rig.array(index).copy()
        # Rest-space axis of each local rotation is defined by the source skeleton.
        if name != "Head":
            parent = next(p for p in rig.doc["nodes"] if channel["target"]["node"] in p.get("children",[]))
            q = parent["rotation"]
            axis = Quaternion((q[3],*q[:3])).inverted() @ Vector((0,0,1))
        turn = Quaternion(axis,np.deg2rad(angle))
        for i,q in enumerate(track):
            original = Quaternion((q[3],*q[:3]))
            corrected = original @ turn if name=="Head" else turn @ original
            track[i] = [*corrected[1:],corrected[0]]
        result[index] = track
    return result


def add_eyes(writer, mesh, vertices, triangles, sex):
    """Fit shallow corneal surfaces to the eyelid openings in the study heads."""
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons(vertices.tolist(),triangles.tolist(),all_triangles=True)
    centers = [(-.0366,1.6396),(.0295,1.6396)] if sex=="male" else [(-.0261,1.6559),(.0404,1.6559)]
    pts,colors,normal,uv,faces = [],[],[],[],[]
    rows,cols = 14,32
    for cx,cy in centers:
        start = len(pts)
        for row in range(rows+1):
            v = row/rows
            for col in range(cols+1):
                u = col/cols
                t = 2*u-1.
                width = .0125
                arch = (1.-.992*t*t)**.75
                x = t*width
                y = (.008*v-.00365)*arch
                py = cy+y+np.sign(cx)*.0008*t
                hit = tree.ray_cast((cx+x,py,.19),(0,0,-1))[0]
                if hit is None or hit.z<.060:
                    raise ValueError(f"Missing eyelid at {cx+x}, {py}")
                pts.append((cx+x,py,hit.z+.00055+.0016*arch*4*v*(1-v)))
                normal.append(unit(np.array([x*34.,y*66.,1.])))
                uv.append((u,1.-v))
                radius = np.hypot(x,y-.0008)
                white = np.array([.305,.236,.196])*max(.15,.94-.54*t*t-.55*v**3)
                iris = np.array([.068,.032,.014])*(1.04-.67*v)
                iris *= 1.-.8*smooth(radius,.0046,.00545)
                iris *= .09+.91*smooth(radius,.0023,.0032)
                color = iris+(white-iris)*smooth(radius,.00535,.00587)
                color += .54*np.exp(-((x+.0019)**2+(y-.0016)**2)/.00000042)
                color *= 1.-.9*smooth(v,.72,1.)
                colors.append(np.clip(color,0.,1.))
                if row and col:
                    i = start+row*(cols+1)+col
                    faces.extend([[i-cols-2,i-cols-1,i],[i-cols-2,i,i-1]])
    joint = writer.doc["skins"][0]["joints"].index(next(i for i,n in enumerate(writer.doc["nodes"]) if n["name"]=="mixamorig:Head"))
    material_id = len(writer.doc["materials"])
    writer.doc["materials"].append({"name":"cornea","pbrMetallicRoughness":{"roughnessFactor":.64,"metallicFactor":0.}})
    attrs = {"POSITION":writer.add(pts,"VEC3",bounds=True,target=34962),
             "NORMAL":writer.add(normal,"VEC3",target=34962),
             "COLOR_0":writer.add(colors,"VEC3",target=34962),
             "TEXCOORD_0":writer.add(uv,"VEC2",target=34962),
             "JOINTS_0":writer.add([[joint,0,0,0]]*len(pts),"VEC4",5123,target=34962),
             "WEIGHTS_0":writer.add([[1.,0.,0.,0.]]*len(pts),"VEC4",target=34962)}
    mesh["primitives"].append({"attributes":attrs,"indices":writer.add(faces,"SCALAR",5123,target=34963),"material":material_id})


def make(sex):
    rig = Glb(RIG)
    base = rig.doc
    skin = base["skins"][0].copy()
    nodes = base["nodes"]
    raw = Glb(SOURCE / f"survivor_{sex}.glb")
    mesh = raw.doc["meshes"][0]
    prim = mesh["primitives"][0]
    attrs = prim["attributes"]
    inverse = rig.array(skin["inverseBindMatrices"])
    rest = np.linalg.inv(inverse.reshape(-1,4,4).transpose(0,2,1))
    # Source node rotates from +X to +Z. Bake it into each attribute.
    axes = np.array([[0.,0.,1.],[0.,1.,0.],[-1.,0.,0.]])
    points = raw.array(attrs["POSITION"]) @ axes * HEIGHT + [0,HEIGHT/2,0]
    tri = raw.array(prim["indices"]).reshape(-1,3)
    normals = unit(raw.array(attrs["NORMAL"]) @ axes)
    points,tones = surface_details(points,normals,tri,sex)
    p,joints,weights,m = bind(points,tri,rest,sex)
    normals = unit(np.einsum("nji,nj->ni",np.linalg.inv(m),normals))
    tangents = raw.array(attrs["TANGENT"])
    tx = np.einsum("nij,nj->ni",m,tangents[:,:3] @ axes)
    tx = unit(tx-(tx*normals).sum(1,keepdims=True)*normals)
    result = Writer()
    doc = result.doc
    prim["attributes"] = {
        "POSITION": result.add(p,"VEC3",bounds=True,target=34962),
        "NORMAL": result.add(normals,"VEC3",target=34962),
        "COLOR_0": result.add(tones,"VEC3",target=34962),
        "TANGENT": result.add(np.column_stack((tx,np.sign(tangents[:,3]))),"VEC4",target=34962),
        "TEXCOORD_0": result.add(raw.array(attrs["TEXCOORD_0"]),"VEC2",target=34962),
        "JOINTS_0": result.add(joints,"VEC4",5123,target=34962),
        "WEIGHTS_0": result.add(weights,"VEC4",target=34962),
    }
    prim["indices"] = result.add(tri,"SCALAR",5123,target=34963)
    for key in ["images","textures","samplers","materials","meshes"]:
        if key in raw.doc:
            doc[key] = raw.doc[key]
    # This outfit is mostly cloth and skin. Retain the packed AO channel.
    material = doc["materials"][0]
    pbr = material["pbrMetallicRoughness"]
    pbr["metallicFactor"] = 0.
    pbr["roughnessFactor"] = .66
    material["occlusionTexture"] = dict(pbr.pop("metallicRoughnessTexture"),strength=.65)
    material["normalTexture"]["scale"] = .75
    for image in doc["images"]:
        image["bufferView"] = result.block(raw.view(image["bufferView"]))
    joint_ids = sorted(skin["joints"])
    if joint_ids != list(range(len(joint_ids))):
        raise ValueError("Expected the original contiguous skeleton node order")
    skin["inverseBindMatrices"] = result.add(inverse,"MAT4")
    doc["skins"] = [skin]
    doc["nodes"] = [nodes[n] for n in joint_ids] + [
        {"name":"survivor_"+sex,"skin":0,"mesh":0},
        {"name":"person_rig","children":[skin["joints"][0]]}]
    doc["scene"] = 0
    add_eyes(result,mesh,p,tri,sex)
    doc["scenes"] = [{"nodes":[len(joint_ids)+1,len(joint_ids)]}]
    doc["animations"] = base["animations"]
    mapping = {}
    for clip in doc["animations"]:
        hip_track, adjusted = grounded_hips(rig,clip,p,joints,weights)
        changes = relaxed_idle(rig,clip,sex)
        changes[hip_track] = adjusted
        for sampler in clip["samplers"]:
            for key in ["input","output"]:
                old = sampler[key]
                if old not in mapping:
                    acc = base["accessors"][old]
                    values = changes[old] if old in changes else rig.array(old)
                    mapping[old] = result.add(values,acc["type"],bounds=key=="input")
                sampler[key] = mapping[old]
    path = OUTPUT / f"survivor_{sex}.glb"
    result.save(path)
    print(sex,len(p),len(tri),p.min(0),p.max(0),len(doc["animations"]),path.stat().st_size)


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True,exist_ok=True)
    for sex in ["male","female"]:
        make(sex)

