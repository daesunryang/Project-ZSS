"""Split the two approved survivors and attach fitted interchangeable clothing.

Run from the repository root with Blender 5.3 --background --factory-startup.
All source meshes are read only. Output uses the existing skeleton and clips.
"""
import copy
from pathlib import Path
import sys
import bpy
import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from survivor_rig import Glb, Writer, FORMATS, RIG, OUTPUT, unit, smooth
from survivor_shapes import shapes
from survivor_accessories import accessories
from survivor_wardrobe import wardrobe
from survivor_idle import calm_tracks, arm_clearance
from survivor_locks import long_hair
from survivor_sway import bake_motion, hem_fields
from survivor_straps import fit_shoulders
from survivor_hands import hands, join_wrist, match_skin, sleeve_fit

FORMATS[5121] = "u1"
OUT = OUTPUT.parent / "survivor_parts"
# Rest-pose landmarks measured on the approved survivor rigs, metres.
ANKLE, HEM, COLLAR, WRIST = .11, .85, 1.51, .684


def normals(points, triangles):
    """Area-weighted normal with an explicit fallback for seam duplicates."""
    a,b,c = points[triangles].transpose(1,0,2)
    normal = np.zeros_like(points, dtype=float)
    cross = np.cross(b-a,c-a)
    for corner in triangles.T:
        np.add.at(normal,corner,cross)
    normal[np.linalg.norm(normal,axis=1)<1e-10] = [0,0,1]
    return unit(normal)


def tangent_frame(p, n, uv, tri):
    """Accumulate UV gradients and orthogonalize against the fitted normals."""
    a,b,c = tri.T
    s,t = uv[b]-uv[a],uv[c]-uv[a]
    det = s[:,0]*t[:,1]-s[:,1]*t[:,0]
    inv = np.divide(1.,det,out=np.zeros_like(det),where=abs(det)>1.e-9)[:,None]
    e,f = p[b]-p[a],p[c]-p[a]
    def accumulate(values):
        result = np.zeros_like(p)
        for idx in tri.T:
            np.add.at(result,idx,values*inv)
        return result
    u = accumulate(e*t[:,1:2]-f*s[:,1:2])
    v = accumulate(f*s[:,0:1]-e*t[:,0:1])
    u -= (u*n).sum(1,keepdims=True)*n
    flat = np.linalg.norm(u,axis=1)<1.e-7
    u[flat] = np.cross(n[flat],np.eye(3)[np.argmin(abs(n[flat]),axis=1)])
    u = unit(u)
    sign = np.where((np.cross(n,u)*v).sum(1)<0.,-1.,1.)
    return np.column_stack((u,sign))


def trouser_scraps(p, triangles, cloth):
    """Vertices above the cut at HEM that hold only the scanned trousers.

    They stay on the jacket piece: a dark ragged edge above any other bottoms.
    """
    _,weld = np.unique(np.round(p,6),axis=0,return_inverse=True)
    t = weld.reshape(-1)[triangles]
    y = p[triangles][:,:,1].mean(axis=1)
    reach = np.zeros(t.max()+1,bool)
    reach[t[(y<HEM)&(y>HEM-.07)]] = True
    scrap = np.zeros(len(t),bool)
    while True:
        more = cloth&(y>=HEM)&~scrap&reach[t].any(axis=1)
        if not more.any():
            break
        scrap |= more
        reach[t[more]] = True
    free = np.zeros_like(reach)
    free[t[scrap]] = True
    free[t[(y>=HEM)&~scrap]] = False
    return free[weld.reshape(-1)]


def original_parts(source, sex):
    """Partition the source triangles once. No remeshing at shared edges."""
    first,eyes = source.doc["meshes"][0]["primitives"]
    p,n,uv,rgb,j,w = [source.array(first["attributes"][k]) for k in
                      ("POSITION","NORMAL","TEXCOORD_0","COLOR_0","JOINTS_0","WEIGHTS_0")]
    triangles = source.array(first["indices"]).reshape(-1,3)
    x,y,z = p[triangles].mean(axis=1).T
    tex = bpy.data.images.load(str((OUTPUT/f'survivor_{sex}_{sex}_Color.jpg').resolve()))
    width,height = tex.size
    pixels = np.empty(width*height*4,np.float32)
    tex.pixels.foreach_get(pixels)
    u,v = (uv*[width,height]).astype(int).T
    color = pixels.reshape(height,width,4)[height-1-v%height,u%width,:3]
    r,g,b = color[triangles].mean(axis=1).T
    skin = (r>g*1.15)&(g>b*1.08)&(r>.28)
    if sex=="female":
        skin &= (g>.19)&(g>r*.37)
    head = (y>=COLLAR)&(abs(x)<.125)&(z>-.11)
    jacket = (b>r*1.28) if sex=="male" else (r>g*2.25)&(b>g*.82)
    head &= ~((y<1.569)&jacket)
    hair = (y>1.59)&(abs(x)<.136)&((y>1.719)|((r<.41)&(z<.045))|((y>1.66)&(r<.34)))
    if sex=="female":
        hair |= (z<-.064)&(y>1.495)&(abs(x)<.094)&(r<.33)&(g>b*.93)&(b<g*1.22)
    scraps = trouser_scraps(p,triangles,~jacket&(np.maximum(r,g)<.36)&(abs(x)<.25)&(y<.955))
    parts = np.full(len(y),"outer_original",dtype="U28")
    parts[y<HEM] = "bottom_original"
    parts[y<ANKLE] = "shoes_original"
    parts[(y>1.28)&(abs(x)>.37)&skin] = "arm_original"
    parts[abs(x)>=WRIST] = "hands"
    parts[head] = "face"
    parts[hair] = "hair_original"
    # The baked collar is part of the jacket. A separate liner fills this
    # space when the jacket is removed, without remnants of the old fabric.
    parts[(parts=="face")&(y<1.559)&(z<.041)&(abs(x)<.082)] = "outer_original"
    parts[(abs(x)<.12)&(z<-.025)&(y<1.581)&(y>1.45)&(parts!="hair_original")] = "outer_original"
    tangents = source.array(first["attributes"]["TANGENT"])
    for name in np.unique(parts):
        index,local = np.unique(triangles[parts==name],return_inverse=True)
        part = dict(name=str(name),p=p[index],tri=local.reshape(-1,3),rgb=rgb[index],
                    n=n[index],uv=uv[index],j=j[index],w=w[index],material="study",tangent=tangents[index])
        if name=="outer_original":
            # In and up, so that the cloth from the hem to them slants out of sight: into the
            # waist of the other bottoms. Lower, it crosses their legs, where a raised thigh
            # shows it. Higher, it comes through the back of the jacket.
            part["fields"] = {"draw_in":p[index]*[-.65,0.,-.65]*scraps[index,None],
                              "draw_up":np.array([0.,.27,0.])*scraps[index,None]}
        yield part
    a = eyes["attributes"]
    yield dict(name="eyes",p=source.array(a["POSITION"]),n=source.array(a["NORMAL"]),
               rgb=source.array(a["COLOR_0"]),j=source.array(a["JOINTS_0"]),
               w=source.array(a["WEIGHTS_0"]),uv=source.array(a["TEXCOORD_0"]),
               tri=source.array(eyes["indices"]).reshape(-1,3),material="cornea")


class Assembly(Writer):
    def __init__(self,sex):
        super().__init__()
        self.sex = sex
        self.source = Glb(OUTPUT/f"survivor_{sex}.glb")
        self.legacy = Glb(RIG)
        self.materials = {}
        self.names = set()
        base = self.source.doc
        d = self.doc
        d["asset"]["generator"] = "LAST HAVEN survivor parts"
        for key in ("images","materials","textures","meshes"):
            d[key] = []
        d["nodes"] = copy.deepcopy(base["nodes"][:53])
        d["scenes"] = [{"nodes":[base["skins"][0]["joints"][0]]}]
        d["scene"] = 0
        d["skins"] = copy.deepcopy(base["skins"])
        skin = d["skins"][0]
        skin["inverseBindMatrices"] = self.add(self.source.array(skin["inverseBindMatrices"]),"MAT4")
        d["animations"] = copy.deepcopy(base["animations"])
        mapping = {}
        for clip in d["animations"]:
            corrected = {}
            if clip["name"] == "idle":
                corrected,self.rest = calm_tracks(self.source,clip,sex)
            for sampler in clip["samplers"]:
                for field in ("input","output"):
                    old = sampler[field]
                    if old in corrected:
                        sampler[field] = self.add(corrected[old],base["accessors"][old]["type"])
                        continue
                    if old not in mapping:
                        mapping[old] = self.add(self.source.array(old),base["accessors"][old]["type"],bounds=field=="input")
                    sampler[field] = mapping[old]

    def material(self,key):
        if key in self.materials:
            return self.materials[key]
        if key=="solid":
            m={"pbrMetallicRoughness":{"metallicFactor":0.,"roughnessFactor":.73}}
        else:
            src = self.source if key in ("study","cornea") else self.legacy
            idx = 0 if key=="study" else next(i for i,m in enumerate(src.doc["materials"]) if m["name"]==key)
            m = copy.deepcopy(src.doc["materials"][idx])
            # Keep the albedo and normal (the tint and surface response are per slot).
            pbr = m["pbrMetallicRoughness"]
            pbr.pop("metallicRoughnessTexture",None)
            m.pop("occlusionTexture",None)
            pbr.update(metallicFactor=0.,roughnessFactor=.66)
            for info in [pbr.get("baseColorTexture"),m.get("normalTexture")]:
                if info is None:
                    continue
                tex = src.doc["textures"][info["index"]]
                image = src.doc["images"][tex["source"]].copy()
                image["bufferView"] = self.block(src.view(image["bufferView"]))
                info["index"] = len(self.doc["textures"])
                self.doc["textures"].append({"source":len(self.doc["images"])})
                self.doc["images"].append(image)
        m["name"] = key
        m["doubleSided"] = True
        self.materials[key] = len(self.doc["materials"])
        self.doc["materials"].append(m)
        return self.materials[key]

    def attach(self,part):
        name = part["name"]
        if name in self.names:
            raise ValueError(f"Duplicate part {name}")
        self.names.add(name)
        p = np.array(part["p"],float)
        tri = np.array(part["tri"],int).reshape(-1,3)
        j = np.array(part["j"],int)
        w = np.array(part["w"],float)
        if np.any(tri<0) or tri.max()>=len(p) or j.max()>=53 or j.min()<0 or w.min()<-.00001:
            raise ValueError(f"Invalid indices or weights on {name}")
        w[w<.00001] = 0
        j[w==0] = 0
        w /= w.sum(axis=1,keepdims=True)
        n = unit(np.array(part["n"],float)) if "n" in part else normals(p,tri)
        n[np.linalg.norm(n,axis=1)<.1] = [0.,0.,1.]
        rgb = np.clip(part["rgb"],0.,1.)
        uv = part["uv"] if "uv" in part else p[:,[0,1]]
        # UV2 carries the reference XY position for stable skin detail in motion.
        attrs = {"POSITION": self.add(p,"VEC3",bounds=True,target=34962),
                 "NORMAL": self.add(n,"VEC3",target=34962),
                 "TEXCOORD_0": self.add(uv,"VEC2",target=34962),
                 "JOINTS_0": self.add(j,"VEC4",5123,target=34962),
                 "WEIGHTS_0": self.add(w,"VEC4",target=34962)}
        # Keep the same coordinates on either side of clothing seams. In this
        # pose +X is the survivor's left. Screen and world axes change on turns.
        if name in ("face","outer_original","hands","wrist_bridge","body_forearm","neck_liner",
                    "top_tee","top_base","top_hoodie","top_hood","bottom_base","bottom_shorts",
                    "arm_original","bottom_original","body_shin","ankle_bridge","waist_bridge",
                    "shoes_original","shoes_sneakers","gloves_work","gloves_half"):
            attrs["TEXCOORD_1"] = self.add((p[:,:2]-[0,1.6])*10,"VEC2",target=34962)
            # These skins and clothes are opaque. Carry bind-space depth in
            # the unused fourth colour component so a chest mark cannot also
            # appear on the back. Keep the imported RGB exactly as authored.
            depth = .5+2.*p[:,2]
            if np.any((depth<0.)|(depth>1.)):
                raise ValueError(f"{name} outside the wear depth range")
            attrs["COLOR_0"] = self.add(np.column_stack((rgb,depth)),"VEC4",target=34962)
        else:
            attrs["COLOR_0"] = self.add(rgb,"VEC3",target=34962)
        if name=="hair_original" and self.sex=="female":
            # Continue the nape's planar grain across the back of the scan.
            # Lift front UVs outside the blend zone, leaving bangs untouched.
            xy = p[:,:2].copy()
            xy[:,1] += .22*smooth(p[:,2],-.039,.002)
            attrs["TEXCOORD_1"] = self.add((xy-[0,1.6])*10,"VEC2",target=34962)
        if part.get("material") not in (None,"solid","cornea"):
            tx = part["tangent"] if "tangent" in part else tangent_frame(p,n,uv,tri)
            attrs["TANGENT"] = self.add(tx,"VEC4",target=34962)
        prim = {"attributes":attrs,"indices":self.add(tri,"SCALAR",5123,target=34963),
                "material":self.material(part.get("material") or "solid")}
        fields = shapes(p,self.sex,name)
        if name == "hair_original":
            # The scan was split by triangle. Some crown vertices are also
            # the forehead, ear and collar edges. Moving them opens the skin.
            shared = np.array([v for v in p if tuple(v) in self.crown_seams])
            if not len(shared):
                raise ValueError("No common scalp border")
            gap = np.full(len(p),np.inf)
            for v in shared:
                gap = np.minimum(gap,np.linalg.norm(p-v,axis=1))
            fields["hair_growth"] *= smooth(gap,.001,.024)[:,None]
        fields.update(hem_fields(name,p))
        fields.update(part.get("fields",{}))
        clearance = arm_clearance(p,j,w,self.rest)
        if np.any(clearance):
            fields["arm_room"] = clearance
        if fields:
            prim["targets"] = [{"POSITION":self.add(delta,"VEC3",bounds=True,target=34962)} for delta in fields.values()]
        mesh = {"name":name,"primitives":[prim]}
        if fields:
            mesh["extras"]={"targetNames":list(fields)}
            mesh["weights"]=[0.]*len(fields)
        self.doc["scenes"][0]["nodes"].append(len(self.doc["nodes"]))
        self.doc["nodes"].append({"name":name,"mesh":len(self.doc["meshes"]),"skin":0})
        self.doc["meshes"].append(mesh)

    def make(self):
        orig = self.source.doc["meshes"][0]["primitives"][0]
        tri = self.source.array(orig["indices"]).reshape(-1,3)
        p,j,w = [self.source.array(orig["attributes"][key]) for key in ("POSITION","JOINTS_0","WEIGHTS_0")]
        pieces = list(original_parts(self.source,self.sex))
        if sum(len(v["tri"]) for v in pieces if v["name"]!="eyes") != len(tri):
            raise ValueError("Lost study triangles")
        pieces = [hands(self.sex) if part["name"]=="hands" else part for part in pieces]
        crown = next(part for part in pieces if part["name"]=="hair_original")
        self.crown_seams = {tuple(v) for part in pieces if part["name"] in ("face","outer_original")
                            for v in part["p"]}
        pieces.append(long_hair(self.sex,crown))
        pieces += wardrobe(self.sex,p,j,w,tri)
        hand = next(part for part in pieces if part["name"]=="hands")
        join_wrist(hand,next(part for part in pieces if part["name"]=="body_forearm"))
        # Cloth stands off the skin. The man's scanned forearm is skin and runs into the hand.
        fit = sleeve_fit(p,hand,WRIST,.004 if self.sex=="female" else .0008)
        for part in pieces:
            if part["name"] in ("outer_original","arm_original"):
                fit(part)
            if part["name"]=="arm_original":
                match_skin(part,hand,OUTPUT/f"survivor_{self.sex}_{self.sex}_Color.jpg")
        pieces += accessories(self.sex,p,j,w,tri,pieces,self.rest)
        fit_shoulders(pieces,self.source,self.rest,self.sex)
        for part in pieces:
            self.attach(part)
        path = OUT/f"parts_{self.sex}.glb"
        self.save(path)
        print(self.sex, len(self.names), sorted(self.names), path.stat().st_size)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    sources = {}
    for sex in ["male","female"]:
        model = Assembly(sex)
        model.make()
        sources[sex] = model.source
    bake_motion(sources)

