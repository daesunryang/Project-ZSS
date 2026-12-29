"""Step 2 of a gun: its pictures and the GLB. Arguments: -- <gun module> <work folder> <size> <samples> <way>.

way: "mask", "bc", "orm" or "nrm" bakes one picture, "join" makes the GLB of them.
"""
import importlib
from pathlib import Path
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix  # noqa: E402

GUN, WORK, SIZE, SAMPLES, WAY = sys.argv[sys.argv.index("--") + 1:][:5]
SIZE, SAMPLES = int(SIZE), int(SAMPLES)
T0 = time.time()


def say(*a):
    print("[%s %5.1f]" % (GUN, time.time() - T0), *a, flush=True)


gun = importlib.import_module(GUN)
bpy.ops.wm.open_mainfile(filepath="%s/%s_parts.blend" % (WORK, GUN))
sc = bpy.context.scene
sc.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
device = "CPU"
for kind in ("OPTIX", "CUDA"):
    try:
        prefs.compute_device_type = kind
        prefs.get_devices()
        for d in prefs.devices:
            d.use = d.type == kind
        if any(d.type == kind for d in prefs.devices):
            device = "GPU"
            break
    except TypeError:
        pass
sc.cycles.device = device
sc.cycles.samples = SAMPLES
sc.cycles.use_denoising = False
say("device", device, prefs.compute_device_type)


# ------------------------------------------------------------------ materials
class Net:
    def __init__(self, name):
        self.mat = bpy.data.materials.new("net_" + name)
        self.mat.use_nodes = True
        self.t = self.mat.node_tree
        self.t.nodes.clear()
        self.out = self.t.nodes.new("ShaderNodeOutputMaterial")

    def add(self, kind, **props):
        n = self.t.nodes.new(kind)
        for key, value in props.items():
            setattr(n, key, value)
        return n

    def put(self, socket, value):
        if isinstance(value, bpy.types.NodeSocket):
            self.t.links.new(value, socket)
        elif isinstance(value, (tuple, list)) and socket.type == "RGBA":
            socket.default_value = (*value[:3], 1.0)
        else:
            socket.default_value = value

    def m(self, op, a, b=0.0, c=0.0):
        n = self.add("ShaderNodeMath", operation=op)
        for i, v in enumerate((a, b, c)):
            self.put(n.inputs[i], v)
        return n.outputs[0]

    def step(self, a, b, x):
        n = self.add("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        for i, v in enumerate((x, a, b, 0.0, 1.0)):
            self.put(n.inputs[i], v)
        return n.outputs[0]

    def mix(self, f, a, b):
        n = self.add("ShaderNodeMix", data_type="RGBA")
        self.put(n.inputs[0], f)
        self.put(n.inputs[6], a)
        self.put(n.inputs[7], b)
        return n.outputs[2]

    def lerp(self, f, a, b):
        n = self.add("ShaderNodeMix", data_type="FLOAT")
        self.put(n.inputs[0], f)
        self.put(n.inputs[2], a)
        self.put(n.inputs[3], b)
        return n.outputs[0]

    def place(self, scale=(1, 1, 1)):
        c = self.add("ShaderNodeTexCoord")
        p = self.add("ShaderNodeMapping")
        self.t.links.new(c.outputs["Object"], p.inputs["Vector"])
        p.inputs["Scale"].default_value = scale
        return p.outputs[0]

    def noise(self, size_mm, detail=3.0, rough=0.55, stretch=(1, 1, 1)):
        n = self.add("ShaderNodeTexNoise")
        self.put(n.inputs["Vector"], self.place(tuple(s / size_mm for s in stretch)))
        self.put(n.inputs["Scale"], 1.0)
        self.put(n.inputs["Detail"], detail)
        self.put(n.inputs["Roughness"], rough)
        return n.outputs["Fac"] if "Fac" in n.outputs else n.outputs[0]

    def ao(self, reach):
        n = self.add("ShaderNodeAmbientOcclusion", samples=16)
        n.inputs["Distance"].default_value = reach
        return n.outputs["AO"]

    def rounded(self, radius):
        n = self.add("ShaderNodeBevel", samples=8)
        n.inputs["Radius"].default_value = radius
        return n.outputs[0]

    def edges(self, radius):
        """1 on outer edges, 0 on flats and in corners."""
        g = self.add("ShaderNodeNewGeometry")
        d = self.add("ShaderNodeVectorMath", operation="DOT_PRODUCT")
        self.put(d.inputs[0], g.outputs["Normal"])
        self.put(d.inputs[1], self.rounded(radius))
        bent = self.step(0.004, 0.09, self.m("SUBTRACT", 1.0, d.outputs["Value"]))
        return self.m("MULTIPLY", bent, self.step(0.62, 0.9, self.ao(1.6)))

    def attribute(self, name):
        return self.add("ShaderNodeAttribute", attribute_name=name).outputs["Fac"]


def picture(net, side):
    """The marks on one side of the gun, 1 where something is engraved."""
    mirrored = side == "l"
    left, foot = gun.MARKS_CORNER
    img = bpy.data.images.load("%s/%s_marks_%s.png" % (WORK, GUN, side), check_existing=True)
    img.colorspace_settings.name = "Non-Color"
    s = net.add("ShaderNodeSeparateXYZ")
    net.put(s.inputs[0], net.place())
    c = net.add("ShaderNodeCombineXYZ")
    u = net.m("DIVIDE", net.m("SUBTRACT", left + 200.0, s.outputs[1]) if mirrored else net.m("SUBTRACT", s.outputs[1], left), 200.0)
    net.put(c.inputs[0], u)
    net.put(c.inputs[1], net.m("DIVIDE", net.m("SUBTRACT", s.outputs[2], foot), 150.0))
    tex = net.add("ShaderNodeTexImage", image=img, extension="CLIP")
    net.put(tex.inputs[0], c.outputs[0])
    side = net.step(gun.MARKS_BESIDE, gun.MARKS_BESIDE + 0.5, net.m("MULTIPLY", s.outputs[0], -1.0 if mirrored else 1.0))
    b = net.add("ShaderNodeRGBToBW")
    net.put(b.inputs[0], tex.outputs[0])
    return net.m("MULTIPLY", b.outputs[0], side)


def material(name, base, rough, metal, edge, edge_rough, edge_metal, wear, radius=0.5, grain=0.0, grain_mm=0.3,
             dust=0.3, brushed=0.0, marks=False, pads=None, bore=False, smears=0.1, wood=None):
    """One finish: base, rough, metal, the same three where it is worn, and how much of it is.

    pads: (pitch mm, height mm, share of a cell that stands up, its slope), on the attributes
    pad_s, pad_t (mm across the lines) and pad_m (where). wood: the colour of the dark grain."""
    n = Net(name)
    cloud, fine = n.noise(17.0, 4.0), n.noise(1.7, 5.0, 0.65)
    rub = n.edges(radius * 1.5)
    # Edges are worn where hands and holsters rub, never evenly.
    worn = n.m("MULTIPLY", rub, n.step(0.60 - 0.42 * wear, 0.78 - 0.30 * wear, n.m("ADD", n.m("MULTIPLY", cloud, 0.55), n.m("MULTIPLY", fine, 0.5))))
    colour = n.mix(n.m("MULTIPLY", n.step(0.35, 0.7, cloud), 0.35), base, tuple(1.45 * c for c in base))
    r = n.m("ADD", rough, n.m("MULTIPLY", n.m("SUBTRACT", n.noise(9.0, 5.0, 0.6), 0.5), smears * 2.0))
    height = 0.0
    if wood:
        # Year rings cut along the grip, drawn out and bent a little.
        rings = n.noise(5.5, 3.0, 0.6, (1.0, 0.9, 0.13))
        lines = n.m("FRACT", n.m("MULTIPLY", rings, 9.0))
        dark = n.m("MULTIPLY", n.step(0.25, 0.95, lines), n.m("ADD", 0.35, n.m("MULTIPLY", cloud, 0.75)))
        pores = n.step(0.60, 0.72, n.noise(0.55, 2.0, 0.5, (1.0, 1.0, 0.07)))
        colour = n.mix(n.m("MULTIPLY", dark, 0.85), colour, wood)
        colour = n.mix(n.m("MULTIPLY", pores, 0.6), colour, tuple(0.4 * c for c in wood))
        height = n.m("MULTIPLY", pores, -0.03)
    if grain:
        height = n.m("MULTIPLY", n.noise(grain_mm, 2.0), grain)
    if brushed:
        lines = n.noise(0.35, 2.0, 0.5, (1, 0.03, 1))
        r = n.m("ADD", r, n.m("MULTIPLY", n.m("SUBTRACT", lines, 0.5), brushed))
        colour = n.mix(n.m("MULTIPLY", n.step(0.45, 0.8, lines), 0.25), colour, tuple(1.8 * c for c in base))
        # Long thin scratches from being drawn.
        scratch = n.step(0.735, 0.76, n.noise(1.1, 1.0, 0.4, (1, 0.05, 1)))
        worn = n.m("MAXIMUM", worn, n.m("MULTIPLY", scratch, n.m("MULTIPLY", n.step(0.5, 0.62, cloud), 0.45)))
    if pads:
        pitch, high_mm, share, slope = pads
        cells = []
        for axis in ("pad_s", "pad_t"):
            f = n.m("FRACT", n.m("DIVIDE", n.attribute(axis), pitch))
            cells.append(n.m("MULTIPLY", n.m("ABSOLUTE", n.m("SUBTRACT", f, 0.5)), 2.0))
        top = n.m("MULTIPLY", n.step(share + slope, share - slope, n.m("MAXIMUM", *cells)), n.attribute("pad_m"))
        height = n.m("ADD", height, n.m("MULTIPLY", top, high_mm))
        colour = n.mix(n.m("MULTIPLY", n.m("SUBTRACT", n.attribute("pad_m"), top), 0.55), colour, tuple(0.45 * c for c in base))
        r = n.m("SUBTRACT", r, n.m("MULTIPLY", top, n.m("MULTIPLY", n.step(0.4, 0.65, cloud), 0.14)))
    if marks:
        cut = n.m("MAXIMUM", picture(n, "l"), picture(n, "r"))
        height = n.m("SUBTRACT", height, n.m("MULTIPLY", cut, 0.10))
        colour = n.mix(n.m("MULTIPLY", cut, 0.55), colour, (0.34, 0.34, 0.33))
    metalness = metal
    colour = n.mix(worn, colour, edge)
    r = n.lerp(worn, r, edge_rough)
    metalness = n.lerp(worn, metalness, edge_metal)
    if dust:
        hollow = n.m("MULTIPLY", n.step(0.72, 0.30, n.ao(4.5)), n.step(0.30, 0.62, n.m("ADD", n.m("MULTIPLY", fine, 0.5), n.m("MULTIPLY", cloud, 0.5))))
        hollow = n.m("MULTIPLY", hollow, dust)
        colour = n.mix(hollow, colour, (0.095, 0.080, 0.062))
        r = n.lerp(hollow, r, 0.88)
        metalness = n.lerp(hollow, metalness, 0.0)
    if bore:
        bore_z, bore_r, muzzle_y = gun.BORE
        s = n.add("ShaderNodeSeparateXYZ")
        n.put(s.inputs[0], n.place())
        away = n.m("SQRT", n.m("ADD", n.m("POWER", s.outputs[0], 2.0), n.m("POWER", n.m("SUBTRACT", s.outputs[2], bore_z), 2.0)))
        deep = n.m("MULTIPLY", n.step(bore_r + 0.2, bore_r - 0.05, away), n.step(muzzle_y - 0.6, muzzle_y - 4.6, s.outputs[1]))
        colour = n.mix(deep, colour, (0.012, 0.012, 0.012))
        r = n.lerp(deep, r, 0.6)
    b = n.add("ShaderNodeBump")
    n.put(b.inputs["Strength"], 1.0)
    n.put(b.inputs["Distance"], 1.0)
    n.put(b.inputs["Height"], height)
    n.put(b.inputs["Normal"], n.rounded(radius))
    skin = n.add("ShaderNodeBsdfDiffuse")
    n.put(skin.inputs["Normal"], b.outputs[0])
    pack = n.add("ShaderNodeCombineColor")
    for i, v in enumerate((n.ao(9.0), r, metalness)):
        n.put(pack.inputs[i], v)
    colour_out, orm_out, one = (n.add("ShaderNodeEmission") for _ in range(3))
    n.put(colour_out.inputs[0], colour)
    n.put(orm_out.inputs[0], pack.outputs[0])
    n.put(one.inputs[0], (1.0, 1.0, 1.0))
    n.ways = {"bc": colour_out.outputs[0], "orm": orm_out.outputs[0], "nrm": skin.outputs[0], "mask": one.outputs[0]}
    n.target = n.add("ShaderNodeTexImage")
    return n


NETS = gun.materials(material)
# ------------------------------------------------------------------ baking
softs = [soft.name for soft in gun.SOFTS]
high = {name: [ob for ob in (bpy.data.objects.get(name + "_high"), bpy.data.objects.get(name + "_extra")) if ob] for name in softs}
low = {ob.name[4:]: ob for ob in bpy.data.objects if ob.name.startswith("low_")}
for ob in [*low.values(), *(ob for obs in high.values() for ob in obs)]:
    for slot in ob.material_slots:
        slot.material = NETS[slot.material.name.split(".")[0]].mat


def triangles(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


pics = {}
for way in ("mask", "bc", "orm", "nrm"):
    if way != WAY:
        continue
    img = bpy.data.images.new(GUN + "_" + way, SIZE, SIZE, alpha=False, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    img.generated_color = (0, 0, 0, 1)
    pics[way] = img
bake = sc.render.bake
bake.margin = 0
for way, img in pics.items():
    for net in NETS.values():
        net.t.links.new(net.ways[way], net.out.inputs["Surface"])
        net.target.image = img
        net.t.nodes.active = net.target
    kind = "NORMAL" if way == "nrm" else "EMIT"
    sc.cycles.samples = 1 if way == "mask" else SAMPLES * (4 if way == "orm" else 1)
    for group, ob in low.items():
        # A part is shaded by itself and by what gun.SEES says; a form by its fine mesh.
        seen = {group, *gun.SEES.get(group, ())}
        for other, it in low.items():
            it.hide_render = other != group and (other not in seen or other in high)
        for other, them in high.items():
            for it in them:
                it.hide_render = other not in seen
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        for it in high.get(group, ()):
            it.select_set(True)
        bpy.context.view_layer.objects.active = ob
        extra = dict(use_selected_to_active=True, cage_extrusion=0.7, max_ray_distance=2.6) if group in high else {}
        bpy.ops.object.bake(type=kind, margin=0, use_clear=False, **extra)
    say("baked", way)


def pixels(img):
    a = np.empty(SIZE * SIZE * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(SIZE, SIZE, 4)[:, :, :3].copy()


def nearest(mask, times):
    """For every dot the number of the covered dot whose colour it takes, up to `times` dots away, else -1."""
    source = np.where(mask, np.arange(mask.size, dtype=np.int32).reshape(mask.shape), -1)
    for step in range(times):
        # Straight and slanting ways by turns: the rim grows as a circle would.
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)) + (((1, 1), (1, -1), (-1, 1), (-1, -1)) if step % 2 else ()):
            source = np.where(source < 0, np.roll(source, (dy, dx), (0, 1)), source)
    return source


if WAY != "join":
    np.save("%s/%s_raw_%s_%d.npy" % (WORK, GUN, WAY, SIZE), pixels(pics[WAY]).astype(np.float16))
    say("saved", WAY)
    sys.exit(0)
raw = {w: np.load("%s/%s_raw_%s_%d.npy" % (WORK, GUN, w, SIZE)).astype(np.float32) for w in ("mask", "bc", "orm", "nrm")}
mask = raw["mask"][:, :, 0] > 0.5
arrays = {w: raw[w] for w in ("bc", "orm", "nrm")}
say("covered %.0f%%" % (mask.mean() * 100), {w: [round(float(a[mask][:, c].mean()), 3) for c in range(3)] for w, a in arrays.items()})
c = arrays["bc"].clip(0, 1)
arrays["bc"] = np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.maximum(c, 1e-9), 1 / 2.4) - 0.055)
empty = {"bc": (0.15, 0.15, 0.16), "orm": (1, 0.6, 0), "nrm": (0.5, 0.5, 1)}
# Room between the islands takes the colours at their edges.
source = nearest(mask, max(8, SIZE // 128))
final = {}
for w, a in arrays.items():
    a = a.reshape(-1, 3)[source]
    a[source < 0] = empty[w]
    img = bpy.data.images.new("cc0_%s_%s" % (gun.ID, w), SIZE, SIZE, alpha=False)
    img.colorspace_settings.name = "sRGB" if w == "bc" else "Non-Color"
    out = np.ones((SIZE, SIZE, 4), np.float32)
    out[:, :, :3] = a.clip(0, 1)
    img.pixels.foreach_set(out.ravel())
    # The name the picture has in the project.
    img.filepath_raw = "%s/cc0_%s_%s.png" % (WORK, gun.ID, w)
    img.file_format = "PNG"
    img.save()
    img.pack()
    final[w] = img
say("textures")

# ------------------------------------------------------------------ one mesh, one surface, metres
for obs in high.values():
    for ob in obs:
        bpy.data.objects.remove(ob)
mat = bpy.data.materials.new(gun.ID)
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
out, bsdf = nt.nodes.new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeBsdfPrincipled")
nt.links.new(bsdf.outputs[0], out.inputs[0])
tex = {}
for w, img in final.items():
    tex[w] = nt.nodes.new("ShaderNodeTexImage")
    tex[w].image = img
nt.links.new(tex["bc"].outputs[0], bsdf.inputs["Base Color"])
nm, sep = nt.nodes.new("ShaderNodeNormalMap"), nt.nodes.new("ShaderNodeSeparateColor")
nt.links.new(tex["nrm"].outputs[0], nm.inputs["Color"])
nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])
nt.links.new(tex["orm"].outputs[0], sep.inputs[0])
nt.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
nt.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
ng = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
ng.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
occ = nt.nodes.new("ShaderNodeGroup")
occ.node_tree = ng
nt.links.new(sep.outputs[0], occ.inputs[0])
for ob in low.values():
    ob.hide_render = False
    ob.data.materials.clear()
    ob.data.materials.append(mat)
bpy.ops.object.select_all(action="DESELECT")
for ob in low.values():
    ob.select_set(True)
bpy.context.view_layer.objects.active = low[softs[0]]
bpy.ops.object.join()
whole = bpy.context.view_layer.objects.active
whole.name = whole.data.name = gun.ID
whole.data.attributes.remove(whole.data.attributes["unseen"])
bm = bmesh.new()
bm.from_mesh(whole.data)
flat = [f for f in bm.faces if f.calc_area() < 1e-5]
say("flat triangles dropped", len(flat))
bmesh.ops.delete(bm, geom=flat, context="FACES_ONLY")
bm.to_mesh(whole.data)
bm.free()
whole.data.transform(Matrix.Scale(0.001, 4))
picked = [whole]
for name, at in gun.SOCKETS.items():
    e = bpy.data.objects.new("socket_" + name, None)
    e.parent, e.location = whole, [v * 0.001 for v in at]
    sc.collection.objects.link(e)
    picked.append(e)
bpy.context.view_layer.update()
bpy.ops.object.select_all(action="DESELECT")
for ob in picked:
    ob.select_set(True)
bpy.context.view_layer.objects.active = whole
sc.view_settings.view_transform = "Standard"
bpy.ops.export_scene.gltf(filepath="%s/%s.glb" % (WORK, gun.ID), export_format="GLB", use_selection=True, export_yup=True,
                          export_image_format="JPEG", export_jpeg_quality=94, export_vertex_color="NONE", export_normals=True,
                          export_tangents=False, export_animations=False, export_cameras=False, export_lights=False)
say("done", triangles(whole), "tris", [round(v * 1000, 1) for v in whole.dimensions])
