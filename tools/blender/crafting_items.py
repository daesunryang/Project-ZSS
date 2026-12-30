"""Build the items of the crafting and cooking frame (docs/09 14.33) with Blender 5.3:
stew, fried_rice, salad, jam, wire and cooking_pot.

  blender -b --factory-startup --python-exit-code 1 --python tools/blender/crafting_items.py -- stew wire
  blender -b ... -- cooking_pot --pot <folder of the Poly Haven glTF "pot_enamel_01">
  node tools/glb_reencode_jpeg.mjs assets/models/style_a/items/<id>.glb ...

Five are modelled here: the food is laid out in fine geometry with procedural
materials and baked onto a low mesh. The pot is Poly Haven's scan (CC0), made
lighter. One surface each, metres, the middle of the base at the origin.
"""
import argparse
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import cc0_guns as cg  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets" / "models" / "style_a" / "items"
MAX_TRIS = 3000
SIDES = 40


# ------------------------------------------------------------ materials

def linear(value):
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def rgb(code):
    return tuple(linear(int(code[i:i + 2], 16) / 255) for i in (0, 2, 4)) + (1.0,)


def material(name, colors, scale=60.0, rough=(0.5, 0.7), bump=0.0, bump_scale=None, metal=0.0, island=0.0, stretch=(1, 1, 1)):
    """Noise between `colors`; `island` = how much every loose piece differs in brightness."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    nodes.clear()
    out, bsdf = nodes.new("ShaderNodeOutputMaterial"), nodes.new("ShaderNodeBsdfPrincipled")
    links.new(bsdf.outputs[0], out.inputs["Surface"])
    place, turn = nodes.new("ShaderNodeNewGeometry"), nodes.new("ShaderNodeMapping")
    turn.inputs["Scale"].default_value = stretch
    links.new(place.outputs["Position"], turn.inputs["Vector"])
    cloud = nodes.new("ShaderNodeTexNoise")
    cloud.inputs["Scale"].default_value, cloud.inputs["Detail"].default_value = scale, 6.0
    links.new(turn.outputs[0], cloud.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    stops = ramp.color_ramp.elements
    while len(stops) < len(colors):
        stops.new(0.5)
    for i, code in enumerate(colors):
        stops[i].position = 0.32 + 0.36 * i / max(len(colors) - 1, 1)
        stops[i].color = rgb(code)
    links.new(cloud.outputs["Fac"], ramp.inputs["Fac"])
    color = ramp.outputs["Color"]
    if island:
        spread, tint = nodes.new("ShaderNodeMapRange"), nodes.new("ShaderNodeHueSaturation")
        spread.inputs["To Min"].default_value, spread.inputs["To Max"].default_value = 1.0 - island, 1.0 + island
        links.new(place.outputs["Random Per Island"], spread.inputs["Value"])
        links.new(spread.outputs[0], tint.inputs["Value"])
        links.new(color, tint.inputs["Color"])
        color = tint.outputs["Color"]
    links.new(color, bsdf.inputs["Base Color"])
    dull = nodes.new("ShaderNodeMapRange")
    dull.inputs["To Min"].default_value, dull.inputs["To Max"].default_value = rough
    links.new(cloud.outputs["Fac"], dull.inputs["Value"])
    links.new(dull.outputs[0], bsdf.inputs["Roughness"])
    bsdf.inputs["Metallic"].default_value = metal
    if bump:
        grain, lift = nodes.new("ShaderNodeTexNoise"), nodes.new("ShaderNodeBump")
        grain.inputs["Scale"].default_value, grain.inputs["Detail"].default_value = bump_scale or scale * 3, 4.0
        lift.inputs["Distance"].default_value = bump
        links.new(turn.outputs[0], grain.inputs["Vector"])
        links.new(grain.outputs["Fac"], lift.inputs["Height"])
        links.new(lift.outputs[0], bsdf.inputs["Normal"])
    return mat


# ------------------------------------------------------------ fine geometry

def add(name, points, faces, mat):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(p) for p in points], [], faces)
    mesh.materials.append(mat)
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def ball(rows, columns):
    """Unit sphere: (points, faces)."""
    points = [(0, 0, -1)]
    for i in range(1, rows):
        a = math.pi * i / rows
        points += [(math.sin(a) * math.cos(math.tau * k / columns), math.sin(a) * math.sin(math.tau * k / columns), -math.cos(a)) for k in range(columns)]
    points.append((0, 0, 1))
    faces = [(0, 1 + (k + 1) % columns, 1 + k) for k in range(columns)]
    for i in range(rows - 2):
        a = 1 + i * columns
        faces += [(a + k, a + (k + 1) % columns, a + columns + (k + 1) % columns, a + columns + k) for k in range(columns)]
    last = len(points) - 1
    faces += [(last - columns + k, last - columns + (k + 1) % columns, last) for k in range(columns)]
    return points, faces


def any_turn(rng, tilt):
    return Matrix.Rotation(rng.uniform(0, 6.3), 3, "Z") @ Matrix.Rotation(rng.uniform(-tilt, tilt), 3, "X") @ Matrix.Rotation(rng.uniform(-tilt, tilt) * 0.7, 3, "Y")


def lump(name, at, size, mat, rng, square=1.0, rough=0.12, wave=1.6, turn=None):
    """A piece of food: a sphere (square 1) to a rounded cube (0.35), made uneven."""
    points, faces = ball(26, 40)
    turn = turn or any_turn(rng, 0.7)
    seed = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
    out = []
    for p in points:
        q = Vector([math.copysign(abs(c) ** square, c) for c in p])
        q *= 1.0 + rough * noise.fractal(Vector(p) * wave + seed, 0.8, 2.0, 4)
        out.append(turn @ Vector((q.x * size[0], q.y * size[1], q.z * size[2])) + Vector(at))
    return add(name, out, faces, mat)


def disc(name, radius, height, mat, rings=40, sides=120):
    """A surface seen from above: height(x, y)."""
    points, faces = [(0, 0, height(0, 0))], []
    for i in range(1, rings + 1):
        r = radius * i / rings
        for k in range(sides):
            x, y = r * math.cos(math.tau * k / sides), r * math.sin(math.tau * k / sides)
            points.append((x, y, height(x, y)))
    faces += [(0, 1 + k, 1 + (k + 1) % sides) for k in range(sides)]
    for i in range(rings - 1):
        a = 1 + i * sides
        faces += [(a + k, a + sides + k, a + sides + (k + 1) % sides, a + (k + 1) % sides) for k in range(sides)]
    return add(name, points, faces, mat)


def turned(profile, sides):
    """Turns (radius, height) rows, from the middle of the base outwards: (points, faces)."""
    points = [(r * math.cos(math.tau * k / sides), r * math.sin(math.tau * k / sides), z) for r, z in profile for k in range(sides)]
    return points, [(i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k)
                    for i in range(len(profile) - 1) for k in range(sides)]


def lathe(name, profile, mat):
    return add(name, *turned(dense(profile), 160), mat)


def dense(profile, step=0.0012):
    """The profile as a smooth line with points close together (Catmull-Rom)."""
    rows = [Vector(p) for p in profile]
    line = []
    for i in range(len(rows) - 1):
        a, b, c, d = rows[max(i - 1, 0)], rows[i], rows[i + 1], rows[min(i + 2, len(rows) - 1)]
        count = max(2, int((c - b).length / step))
        for k in range(count):
            t = k / count
            p = 0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
            line.append((max(p.x, 0.0), p.y))
    return line + [tuple(rows[-1])]


def tube(points, radius, sides, closed=False):
    """(points, faces) along a line."""
    count = len(points)
    rows, faces = [], []
    up = Vector((0, 0, 1))
    for i, p in enumerate(points):
        before = points[(i - 1) % count] if closed or i else p
        after = points[(i + 1) % count] if closed or i < count - 1 else p
        along = (Vector(after) - Vector(before)).normalized()
        side = along.cross(up) if abs(along.dot(up)) < 0.95 else along.cross(Vector((1, 0, 0)))
        side.normalize()
        top = side.cross(along)
        rows += [Vector(p) + (side * math.cos(math.tau * k / sides) + top * math.sin(math.tau * k / sides)) * radius for k in range(sides)]
    for i in range(count if closed else count - 1):
        a, b = i * sides, ((i + 1) % count) * sides
        faces += [(a + k, b + k, b + (k + 1) % sides, a + (k + 1) % sides) for k in range(sides)]
    return rows, faces


# ------------------------------------------------------------ the low mesh

class Low:
    """Collects faces with their corner UVs; one object, one UV map."""

    def __init__(self):
        self.points, self.faces, self.uvs = [], [], []
        self.food = range(0)  # the points that were measured from above
        self.material = None  # baked from itself

    def add(self, points, faces, uvs):
        base = len(self.points)
        self.points += [tuple(p) for p in points]
        self.faces += [tuple(base + i for i in face) for face in faces]
        self.uvs += uvs

    def lathe(self, profile, rect, sides=SIDES):
        x, y, w, h = rect
        run = [0.0]
        for a, b in zip(profile, profile[1:]):
            run.append(run[-1] + math.dist(a, b))
        points, quads = turned(profile, sides)
        faces, uvs = [], []
        for index, quad in enumerate(quads):
            i, k = divmod(index, sides)
            low, high = y + h * run[i] / run[-1], y + h * run[i + 1] / run[-1]
            left, right = x + w * k / sides, x + w * (k + 1) / sides
            uv = [(left, low), (right, low), (right, high), (left, high)]
            if profile[i][0] < 1e-6:  # the middle of the base or the lid: triangles
                quad, uv = (quad[0], quad[2], quad[3]), [uv[0], uv[2], uv[3]]
            elif profile[i + 1][0] < 1e-6:
                quad, uv = quad[:3], uv[:3]
            faces.append(quad)
            uvs.append(uv)
        self.add(points, faces, uvs)

    def top(self, highs, radius, rect, floor, rings=16, sides=SIDES, tuck=False):
        """What lies in the bowl, seen from above, as a height field over `highs`.
        `tuck` = the edge goes down to `floor`, into the side of the bowl."""
        bpy.context.view_layer.update()
        graph = bpy.context.evaluated_depsgraph_get()
        trees = [BVHTree.FromObject(obj, graph) for obj in highs]
        x, y, w, h = rect

        def height(px, py):
            hits = [tree.ray_cast(Vector((px, py, 1.0)), Vector((0, 0, -1)))[0] for tree in trees]
            return max([hit.z for hit in hits if hit is not None] + [floor])
        points = [(0, 0, height(0, 0))]
        for i in range(1, rings + 1):
            r = radius * i / rings
            for k in range(sides):
                a = math.tau * (k + 0.5 * (i % 2)) / sides
                points.append((r * math.cos(a), r * math.sin(a), floor if tuck and i == rings else height(r * math.cos(a), r * math.sin(a))))
        faces = [(0, 1 + k, 1 + (k + 1) % sides) for k in range(sides)]
        for i in range(1, rings):
            a, b = 1 + (i - 1) * sides, 1 + i * sides
            for k in range(sides):
                n = (k + 1) % sides
                if i % 2:  # this ring is turned by half a step, the next is not
                    faces += [(a + k, b + k, b + n), (a + k, b + n, a + n)]
                else:
                    faces += [(a + k, b + k, a + n), (a + n, b + k, b + n)]
        uvs = [[(x + w * (0.5 + 0.49 * points[i][0] / radius), y + h * (0.5 + 0.49 * points[i][1] / radius)) for i in face] for face in faces]
        self.food = range(len(self.points), len(self.points) + len(points))
        self.add(points, faces, uvs)

    def cage(self, obj, reach):
        """Where the rays start: straight above the food, else `reach` outside."""
        cage = obj.copy()
        cage.data = obj.data.copy()
        normals = [v.normal.copy() for v in obj.data.vertices]
        for v in cage.data.vertices:
            v.co += Vector((0, 0, 0.012)) if v.index in self.food else normals[v.index] * reach
        bpy.context.scene.collection.objects.link(cage)
        return cage

    def build(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        layer = mesh.uv_layers.new(name="UVMap")
        for polygon, uv in zip(mesh.polygons, self.uvs):
            for loop, corner in zip(polygon.loop_indices, uv):
                layer.data[loop].uv = corner
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        if self.material:
            mesh.materials.append(self.material)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


# ------------------------------------------------------------ baking

def bake(low, highs, size, cage):
    """Base colour, normal and ORM of `highs` on `low` ([] = of its own material)."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.view_settings.view_transform = "Standard"
    scene.world = scene.world or bpy.data.worlds.new("World")
    settings = scene.render.bake
    settings.use_selected_to_active = bool(highs)
    settings.use_cage = bool(highs)
    settings.cage_object = cage
    settings.max_ray_distance = 0.04
    settings.margin = 12
    if highs:
        low.data.materials.append(bpy.data.materials.new("target"))
        low.data.materials[0].use_nodes = True
    if len(highs) > 1:  # one object: Blender casts every ray once per object
        for obj in scene.objects:
            obj.select_set(obj in highs)
        bpy.context.view_layer.objects.active = highs[0]
        bpy.ops.object.join()
        highs = highs[:1]
    sources = {m for o in (highs or [low]) for m in o.data.materials}
    target = low.data.materials[0]
    for obj in scene.objects:
        obj.select_set(obj == low or obj in highs)
    bpy.context.view_layer.objects.active = low

    def shot(kind, samples, socket=None):
        image = bpy.data.images.new(socket or kind, size, size, float_buffer=True, alpha=False)
        image.colorspace_settings.name = "Non-Color"
        node = target.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = image
        target.node_tree.nodes.active = node
        rewired = []
        for mat in sources if socket else ():
            nodes, links = mat.node_tree.nodes, mat.node_tree.links
            bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
            out = next(n for n in nodes if n.type == "OUTPUT_MATERIAL")
            glow = nodes.new("ShaderNodeEmission")
            source = bsdf.inputs[socket]
            if source.is_linked:
                links.new(source.links[0].from_socket, glow.inputs["Color"])
            else:
                glow.inputs["Color"].default_value = (source.default_value,) * 3 + (1,)
            links.new(glow.outputs[0], out.inputs["Surface"])
            rewired.append((mat, glow, bsdf, out))
        scene.cycles.samples = samples
        assert bpy.ops.object.bake(type=kind) == {"FINISHED"}
        for mat, glow, bsdf, out in rewired:
            mat.node_tree.links.new(bsdf.outputs[0], out.inputs["Surface"])
            mat.node_tree.nodes.remove(glow)
        data = np.empty(size * size * 4, dtype=np.float32)
        image.pixels.foreach_get(data)
        return data.reshape(size, size, 4).copy()

    base = shot("EMIT", 8, "Base Color")
    normal = shot("NORMAL", 8)
    rough = shot("EMIT", 4, "Roughness")
    metal = shot("EMIT", 1, "Metallic")
    shade = shot("AO", 48)
    colour = np.clip(base[..., :3], 0, 1)
    base[..., :3] = np.where(colour <= 0.0031308, colour * 12.92, 1.055 * colour ** (1 / 2.4) - 0.055)
    # A little of the shade goes into the colour: small gaps read at a distance.
    base[..., :3] *= (0.62 + 0.38 * shade[..., :1])
    orm = np.stack([shade[..., 0], rough[..., 0], metal[..., 0], np.ones((size, size), np.float32)], axis=-1)
    base[..., 3] = normal[..., 3] = 1.0
    print("BAKED", low.name, "colour %.2f rough %.2f metal %.2f shade %.2f" % (base[..., :3].mean(), rough[..., 0].mean(), metal[..., 0].mean(), shade[..., 0].mean()))
    return base, normal, orm


# ------------------------------------------------------------ the bowls

ENAMEL = [(0.0, 0.0025), (0.034, 0.0025), (0.036, 0.0), (0.040, 0.0), (0.042, 0.004), (0.060, 0.013), (0.074, 0.030), (0.0815, 0.052), (0.0835, 0.0585),
          (0.0850, 0.0605), (0.0845, 0.0620), (0.0825, 0.0612), (0.0800, 0.054), (0.0770, 0.044), (0.070, 0.031)]
PLATE = [(0.0, 0.0025), (0.050, 0.0025), (0.052, 0.0), (0.056, 0.0), (0.058, 0.004), (0.074, 0.010), (0.084, 0.020), (0.0915, 0.0325),
         (0.0935, 0.0345), (0.0930, 0.0362), (0.0908, 0.0350), (0.083, 0.0225), (0.073, 0.0128)]
WOOD = [(0.0, 0.003), (0.030, 0.003), (0.032, 0.0), (0.038, 0.0), (0.041, 0.004), (0.062, 0.018), (0.077, 0.040), (0.0835, 0.064), (0.0840, 0.0700),
        (0.0815, 0.0725), (0.0785, 0.0705), (0.0765, 0.060), (0.070, 0.040), (0.058, 0.026)]


def enamel_bowl(profile, rim):
    """White enamel, chipped to the dark iron, with a dark blue rim from the height `rim` up."""
    white = material("enamel", ["d9d6cb", "e6e4da", "eceade"], 34, (0.16, 0.30), 0.0002, 45)
    nodes, links = white.node_tree.nodes, white.node_tree.links
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    colour = bsdf.inputs["Base Color"].links[0].from_socket
    place, chips = nodes.new("ShaderNodeNewGeometry"), nodes.new("ShaderNodeTexNoise")
    chips.inputs["Scale"].default_value, chips.inputs["Detail"].default_value = 85.0, 3.0
    links.new(place.outputs["Position"], chips.inputs["Vector"])
    edge, mix = nodes.new("ShaderNodeMapRange"), nodes.new("ShaderNodeMix")
    edge.inputs["From Min"].default_value, edge.inputs["From Max"].default_value = 0.70, 0.725
    links.new(chips.outputs["Fac"], edge.inputs["Value"])
    mix.data_type = "RGBA"
    links.new(edge.outputs[0], mix.inputs["Factor"])
    links.new(colour, mix.inputs[6])
    mix.inputs[7].default_value = rgb("33261f")
    links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    bowl = lathe("bowl", profile, white)
    bowl.data.materials.append(material("rim", ["17203a", "26345c", "2b3b68"], 60, (0.18, 0.34)))
    for polygon in bowl.data.polygons:
        if polygon.center.z > rim:
            polygon.material_index = 1
    return bowl


def scatter(rng, count, radius, gap):
    """Places in a circle that keep `gap` between them."""
    places = []
    for _try in range(count * 60):
        r, a = radius * math.sqrt(rng.random()), rng.uniform(0, math.tau)
        at = Vector((r * math.cos(a), r * math.sin(a)))
        if all((at - other).length > gap for other in places):
            places.append(at)
            if len(places) == count:
                break
    return places


def onion_ring(at, radius, thick, mat, rng):
    """A cut piece of spring onion lying nearly flat."""
    points = [(math.cos(math.tau * k / 28) * radius, math.sin(math.tau * k / 28) * radius * 0.88, 0) for k in range(28)]
    rows, faces = tube(points, thick, 8, True)
    turn = any_turn(rng, 0.5)
    return add("onion", [turn @ Vector((p.x, p.y, p.z * 1.5)) + Vector(at) for p in rows], faces, mat)


def carrot_slice(at, radius, mat, rng, tilt=0.45):
    return lump("carrot", at, (radius, radius * rng.uniform(0.86, 1.0), radius * 0.36), mat, rng, 0.62, 0.05, 1.5, any_turn(rng, tilt))


def stew():
    rng = random.Random(11)
    level = 0.046
    bowl = enamel_bowl(ENAMEL, 0.0575)
    broth = material("broth", ["6e2410", "8f3516", "a8481c", "b9591f"], 42, (0.08, 0.20), 0.00025, 60)
    oil = material("oil", ["c9691f", "d98a2c"], 60, (0.05, 0.10))
    beef = material("beef", ["43241a", "5d3323", "754631"], 70, (0.35, 0.55), 0.0009, 170, stretch=(1, 3, 1))
    potato = material("potato", ["d3a24c", "e0b661", "ead08a"], 60, (0.30, 0.48), 0.0004, 160)
    carrot = material("carrot", ["bf4d12", "d9651a", "e47c28"], 55, (0.24, 0.40), 0.0003, 150)
    green = material("green", ["2f5a1d", "4f8130", "88a951"], 90, (0.28, 0.42))
    pieces = [disc("broth", 0.0790, lambda x, y: level + 0.0007 * noise.noise(Vector((x * 42, y * 42, 5.0))), broth)]
    kinds = "bpcbpbcpbpcbpbcp"
    for at, kind in zip(scatter(rng, len(kinds), 0.060, 0.0215), kinds):
        lift = level + rng.uniform(-0.002, 0.0035)
        if kind == "b":
            s = rng.uniform(0.0105, 0.0135)
            pieces.append(lump("beef", (at.x, at.y, lift), (s * 1.2, s, s * 0.85), beef, rng, 0.62, 0.30, 2.2))
        elif kind == "p":
            s = rng.uniform(0.0100, 0.0125)
            pieces.append(lump("potato", (at.x, at.y, lift), (s * 1.1, s, s * 0.9), potato, rng, 0.48, 0.10, 1.4))
        else:
            pieces.append(carrot_slice((at.x, at.y, lift + 0.003), rng.uniform(0.0100, 0.0120), carrot, rng))
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    trees = [BVHTree.FromObject(o, graph) for o in pieces]
    for at in scatter(rng, 20, 0.066, 0.011):
        hits = [tree.ray_cast(Vector((at.x, at.y, 1)), Vector((0, 0, -1)))[0] for tree in trees]
        pieces.append(onion_ring((at.x, at.y, max(h.z for h in hits if h) + 0.0008), rng.uniform(0.0026, 0.0042), 0.0009, green, rng))
    for at in scatter(rng, 30, 0.072, 0.007):
        s = rng.uniform(0.0008, 0.0026)
        pieces.append(lump("oil", (at.x, at.y, level + 0.0003), (s, s, 0.0005), oil, rng, 1.0, 0.0, 1.0, Matrix.Identity(3)))
    low = Low()
    low.lathe(ENAMEL, (0.004, 0.004, 0.992, 0.37))
    low.top(pieces, 0.0785, (0.0, 0.39, 0.60, 0.60), level - 0.003)
    return low, [bowl] + pieces


def fried_rice():
    rng = random.Random(23)
    bowl = enamel_bowl(PLATE, 0.0322)
    rice = material("rice", ["d08f36", "e2b35e", "efd08c"], 260, (0.28, 0.45), island=0.13)
    bed = material("bed", ["b27a2c", "cc9a48"], 200, (0.5, 0.7))
    egg = material("egg", ["e0a41f", "efc243", "f6dc84"], 110, (0.30, 0.45), 0.0006, 170)
    carrot = material("carrot", ["c2510f", "dd6a18", "e87f2a"], 90, (0.25, 0.40))
    green = material("green", ["2c5c1b", "4b842c", "7fa84a"], 120, (0.28, 0.42))

    def mound(x, y):
        r = math.hypot(x, y) / 0.0815
        return 0.019 + 0.043 * max(0.0, 1.0 - r ** 2.3) * (1.0 + 0.10 * noise.noise(Vector((x * 30, y * 30, 2.0)))) + 0.0028 * noise.noise(Vector((x * 95, y * 95, 9.0)))
    pieces = [disc("bed", 0.0815, lambda x, y: mound(x, y) - 0.0016, bed)]
    shape, shape_faces = ball(6, 8)
    points, faces = [], []
    for _grain in range(6800):
        r, a = 0.0800 * math.sqrt(rng.random()), rng.uniform(0, math.tau)
        x, y = r * math.cos(a), r * math.sin(a)
        slope = Vector((mound(x - 0.002, y) - mound(x + 0.002, y), mound(x, y - 0.002) - mound(x, y + 0.002), 0.004)).normalized()
        turn = Vector((0, 0, 1)).rotation_difference(slope).to_matrix() @ Matrix.Rotation(rng.uniform(0, 6.3), 3, "Z") @ Matrix.Rotation(rng.gauss(0, 0.45), 3, "Y")
        at = Vector((x, y, mound(x, y) + rng.uniform(-0.0006, 0.0012)))
        base, long = len(points), rng.uniform(0.0029, 0.0037)
        points += [turn @ Vector((p[0] * long, p[1] * 0.00125, p[2] * 0.00115)) + at for p in shape]
        faces += [tuple(base + k for k in face) for face in shape_faces]
    pieces.append(add("rice", points, faces, rice))
    for i, at in enumerate(scatter(rng, 62, 0.075, 0.0080)):
        top = mound(at.x, at.y)
        if i % 3 == 0:
            s = rng.uniform(0.0050, 0.0078)
            pieces.append(lump("egg", (at.x, at.y, top + 0.0012), (s, s * 0.75, s * 0.42), egg, rng, 0.8, 0.45, 2.4))
        elif i % 3 == 1:
            s = rng.uniform(0.0026, 0.0034)
            pieces.append(lump("carrot", (at.x, at.y, top + 0.0012), (s, s, s), carrot, rng, 0.42, 0.06))
        else:
            pieces.append(onion_ring((at.x, at.y, top + 0.0018), rng.uniform(0.0026, 0.0036), 0.0009, green, rng))
    low = Low()
    low.lathe(PLATE, (0.004, 0.004, 0.992, 0.33))
    low.top(pieces, 0.0835, (0.0, 0.345, 0.655, 0.655), 0.0205)
    return low, [bowl] + pieces


def leaf(at, size, mat, rng, lean):
    """A torn piece of lettuce: a sheet that ruffles towards its edge."""
    rows, columns = 26, 44
    seed = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
    phase = rng.uniform(0, 6.3)
    turn = Matrix.Rotation(rng.uniform(0, 6.3), 3, "Z") @ Matrix.Rotation(lean, 3, "X")
    points = []
    for i in range(rows + 1):
        r = i / rows
        for k in range(columns):
            a = math.tau * k / columns
            edge = 1.0 + 0.16 * math.sin(a * 5 + phase) + 0.08 * math.sin(a * 11 + phase * 2) + 0.10 * noise.noise(Vector((math.cos(a), math.sin(a), 0)) * 2 + seed)
            ruffle = r ** 2.4 * (0.13 * math.sin(a * 7 + phase + r * 2.0) + 0.05 * math.sin(a * 15 + phase * 3))
            rib = -0.05 * math.exp(-((math.sin(a) * r) / 0.10) ** 2)
            points.append(turn @ Vector((r * edge * math.cos(a) * size, r * edge * math.sin(a) * size * 0.82, (ruffle + 0.22 * r * r + rib) * size)) + Vector(at))
    faces = [(i * columns + k, (i + 1) * columns + k, (i + 1) * columns + (k + 1) % columns, i * columns + (k + 1) % columns) for i in range(rows) for k in range(columns)]
    return add("leaf", points, faces, mat)


def apple_wedge(at, flesh, skin, rng):
    """A bent slice, red along its outer side."""
    turn = any_turn(rng, 0.35)
    points, steps, around = [], 28, 24
    for s in range(steps + 1):
        a = -1.25 + 2.5 * s / steps
        thick = max(math.cos(a * 1.18), 0.01) ** 0.6
        for k in range(around):
            t = math.tau * k / around
            r = 0.0165 + 0.0062 * thick * math.cos(t)
            points.append(turn @ Vector((r * math.cos(a) - 0.013, r * math.sin(a), 0.0040 * thick * math.sin(t) * (0.55 + 0.45 * math.cos(t)))) + Vector(at))
    faces = [(s * around + k, (s + 1) * around + k, (s + 1) * around + (k + 1) % around, s * around + (k + 1) % around) for s in range(steps) for k in range(around)]
    wedge = add("apple", points, faces, flesh)
    wedge.data.materials.append(skin)
    for index, polygon in enumerate(wedge.data.polygons):
        if (index + 3) % around < 6:
            polygon.material_index = 1
    return wedge


def salad():
    rng = random.Random(5)
    bowl = lathe("bowl", WOOD, material("wood", ["6b4223", "8a5a31", "a26f40", "b07f4d"], 26, (0.42, 0.60), 0.0004, 120, stretch=(1, 1, 7)))
    dark = material("lettuce", ["2d5f17", "47801f", "6aa032", "8fbd4c"], 48, (0.30, 0.46), 0.0005, 130, island=0.12)
    pale = material("lettuce pale", ["6f9f33", "9cc258", "c8dc8c"], 40, (0.30, 0.46), 0.0005, 130, island=0.10)
    flesh = material("apple", ["efe3b4", "f5edca"], 60, (0.28, 0.40))
    skin = material("apple skin", ["8e1717", "b32620", "cf5a35"], 45, (0.16, 0.28))
    carrot = material("carrot", ["c2510f", "dd6a18", "e87f2a"], 70, (0.25, 0.40))
    under = material("under", ["1f3d12", "335c1b"], 60, (0.5, 0.7))
    pieces = [disc("under", 0.0775, lambda x, y: 0.054 + 0.004 * noise.noise(Vector((x * 60, y * 60, 1.0))), under)]
    for i, at in enumerate(scatter(rng, 17, 0.056, 0.019)):
        z = 0.057 + 0.014 * (1 - at.length / 0.056) + rng.uniform(-0.003, 0.004)
        pieces.append(leaf((at.x, at.y, z), rng.uniform(0.024, 0.033), pale if i % 3 == 0 else dark, rng, rng.uniform(-0.30, 0.30)))
    for i, at in enumerate(scatter(rng, 9, 0.050, 0.026)):
        place = (at.x, at.y, 0.080 + 0.006 * (1 - at.length / 0.05))
        pieces.append(carrot_slice(place, 0.0105, carrot, rng, 0.35) if i % 3 == 2 else apple_wedge(place, flesh, skin, rng))
    low = Low()
    low.lathe(WOOD, (0.004, 0.004, 0.992, 0.40))
    low.top(pieces, 0.0762, (0.0, 0.415, 0.585, 0.585), 0.050, rings=21, sides=44, tuck=True)
    return low, [bowl] + pieces


def jam():
    rng = random.Random(3)
    body = [(0.0, 0.0022), (0.026, 0.0022), (0.0285, 0.0), (0.0325, 0.0010), (0.0355, 0.0045), (0.0362, 0.012), (0.0362, 0.066), (0.0350, 0.0725), (0.0318, 0.0775), (0.0310, 0.0800)]
    lid = [(0.0330, 0.0790), (0.0338, 0.0798), (0.0340, 0.0815), (0.0340, 0.0920), (0.0332, 0.0937), (0.0312, 0.0942), (0.0296, 0.0934), (0.0, 0.0930)]
    fruit = material("jam", ["2a0508", "4a0a0d", "6d1112", "8c1d17"], 62, (0.07, 0.14), 0.0002, 60)
    berry = material("fruit", ["5f0d10", "8f1c18", "a93522"], 80, (0.07, 0.14))
    tin = material("tin", ["8d8a80", "a9a69b", "b9b6aa"], 40, (0.28, 0.50), 0.0002, 200, metal=1.0)
    paper = material("paper", ["cbb98f", "d8c9a2", "e2d6b4"], 40, (0.78, 0.92), 0.0002, 300)
    ink = material("ink", ["2b2622", "3a332d"], 60, (0.7, 0.85))
    pieces = [lathe("glass", body, fruit)]
    for _i in range(70):  # berries that press flat against the glass
        a, z, s = rng.uniform(0, math.tau), rng.uniform(0.010, 0.066), rng.uniform(0.003, 0.0062)
        pieces.append(lump("berry", (0.0357 * math.cos(a), 0.0357 * math.sin(a), z), (s, s, s), berry, rng, 1.0, 0.2, 2.0))
        for v in pieces[-1].data.vertices:
            r = math.hypot(v.co.x, v.co.y)
            if r > 0.0363:
                v.co.x, v.co.y = v.co.x * 0.0363 / r, v.co.y * 0.0363 / r
    top = add("lid", *turned(dense(lid, 0.0006), 200), tin)
    for v in top.data.vertices:  # the knurled side
        if 0.082 < v.co.z < 0.0915 and math.hypot(v.co.x, v.co.y) > 0.0335:
            k = 1.0 + 0.016 * math.cos(math.atan2(v.co.y, v.co.x) * 50)
            v.co.x, v.co.y = v.co.x * k, v.co.y * k
    pieces.append(top)
    front = -math.pi / 2
    points = [(0.0366 * math.cos(front - 0.72 + 1.42 * i / 60), 0.0366 * math.sin(front - 0.72 + 1.42 * i / 60), 0.022 + 0.034 * j / 20 + 0.00012 * math.sin(i * 0.9 + j))
              for j in range(21) for i in range(61)]
    pieces.append(add("label", points, [(j * 61 + i, j * 61 + i + 1, (j + 1) * 61 + i + 1, (j + 1) * 61 + i) for j in range(20) for i in range(60)], paper))
    # A line written by hand, no word anybody could read, and a line under it.
    word = [(-0.50 + 0.008 * i, 0.0405 + 0.0036 * math.sin((0.008 * i) * 31) * (0.6 + 0.4 * math.sin(0.0584 * i)) + 0.0012 * math.sin(0.616 * i)) for i in range(122)]
    for stroke in (word, [(-0.42 + 0.05 * i, 0.0315 + 0.0003 * math.sin(i)) for i in range(16)]):
        rows, faces = tube([(0.0367 * math.cos(front + a), 0.0367 * math.sin(front + a), z) for a, z in stroke], 0.00055, 8)
        pieces.append(add("ink", rows, faces, ink))
    low = Low()
    low.lathe(body, (0.004, 0.004, 0.992, 0.50), 36)
    low.lathe(lid, (0.004, 0.53, 0.992, 0.24), 36)
    return low, pieces


def wire():
    rng = random.Random(8)
    low = Low()
    turns, steps, sides = 5, 34, 5
    barbs = []
    for t in range(turns):
        phase, tilt = rng.uniform(0, 6.3), (rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05))
        size = 0.074 + rng.uniform(-0.005, 0.005)
        shift = Vector((rng.uniform(-0.004, 0.004), rng.uniform(-0.004, 0.004), 0.006 + 0.0062 * t))
        line = []
        for i in range(steps):
            a = math.tau * i / steps
            r = size * (1 + 0.045 * math.sin(2 * a + phase) + 0.02 * math.sin(5 * a + phase))
            x, y = r * math.cos(a), r * math.sin(a)
            line.append(Vector((x, y, 0.0024 * math.sin(3 * a + phase) + x * tilt[0] + y * tilt[1])) + shift)
        points, faces = tube(line, 0.0016, sides, True)
        band = 0.76 / turns
        low.add(points, faces, [[((i + di) / steps, 0.004 + t * band + band * 0.94 * (k + dk) / sides) for di, dk in ((0, 0), (1, 0), (1, 1), (0, 1))]
                                for i in range(steps) for k in range(sides)])
        for b in range(7):
            i = int((b + rng.uniform(0.1, 0.9)) * steps / 7) % steps
            barbs.append((line[i], (line[(i + 1) % steps] - line[i - 1]).normalized()))
    for index, (at, along) in enumerate(barbs):  # two short spikes twisted round the wire
        first = rng.uniform(0, 3.1)
        for spike in range(2):
            out = Matrix.Rotation(first + spike * rng.uniform(1.1, 2.0), 3, along) @ along.orthogonal().normalized()
            side, slide = along.cross(out), along * (0.0024 * spike - 0.0012)
            points = [at + slide + out * end + (along * math.cos(math.tau * k / 3) + side * math.sin(math.tau * k / 3)) * thick
                      for end, thick in ((-0.0088, 0.0003), (-0.004, 0.0010), (0.004, 0.0010), (0.0088, 0.0003)) for k in range(3)]
            faces = [(r * 3 + k, r * 3 + 3 + k, r * 3 + 3 + (k + 1) % 3, r * 3 + (k + 1) % 3) for r in range(3) for k in range(3)]
            column, row = divmod(index * 2 + spike, 7)
            x, y = 0.004 + column * 0.099, 0.855 + row * 0.0205
            low.add(points, faces, [[(x + 0.03 * (r + dr), y + 0.0055 * (k + dk)) for dr, dk in ((0, 0), (1, 0), (1, 1), (0, 1))] for r in range(3) for k in range(3)])
    for index, a in enumerate((0.6, 3.9)):  # two bits of wire that hold the coil together
        middle = Vector((0.0735 * math.cos(a), 0.0735 * math.sin(a), 0.0185))
        out = Vector((math.cos(a), math.sin(a), 0))
        points, faces = tube([middle + out * 0.0088 * math.cos(math.tau * i / 14) + Vector((0, 0, 0.0178 * math.sin(math.tau * i / 14))) for i in range(14)], 0.0012, 4, True)
        low.add(points, faces, [[((i + di) / 14, 0.775 + 0.035 * index + 0.008 * (k + dk)) for di, dk in ((0, 0), (1, 0), (1, 1), (0, 1))] for i in range(14) for k in range(4)])
    low.material = material("wire", ["4c4744", "7d7a75", "98958e", "6b4a35"], 55, (0.38, 0.62), 0.0002, 260, metal=0.85)
    return low, []


def cooking_pot(folder):
    files = sorted(Path(folder).glob("*.gltf"))
    assert files, "the Poly Haven glTF of pot_enamel_01 is not in %s" % folder
    bpy.ops.import_scene.gltf(filepath=str(files[0]))
    parts = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for obj in bpy.context.scene.objects:
        obj.select_set(obj in parts)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    pot = bpy.context.view_layer.objects.active
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    pot.name = pot.data.name = "cooking_pot"
    maps = []
    for part in ("diff", "nor_gl", "arm"):
        image = bpy.data.images.load(str(next(Path(folder).glob("textures/*_%s_1k.jpg" % part)).resolve()))
        data = np.empty(image.size[0] * image.size[1] * 4, dtype=np.float32)
        image.pixels.foreach_get(data)
        maps.append(data.reshape(image.size[1], image.size[0], 4).copy())
    return pot, maps


# ------------------------------------------------------------

FOOD = {"stew": (stew, 1024), "fried_rice": (fried_rice, 1024), "salad": (salad, 1024), "jam": (jam, 512), "wire": (wire, 512)}


def stand_on_origin(obj):
    points = np.array([v.co for v in obj.data.vertices])
    low, high = points.min(axis=0), points.max(axis=0)
    middle = Vector(((low[0] + high[0]) / 2, (low[1] + high[1]) / 2, low[2]))
    for vertex in obj.data.vertices:
        vertex.co -= middle
    return high - low


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("ids", nargs="+", choices=[*FOOD, "cooking_pot"])
    parser.add_argument("--pot", default="")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    for item in args.ids:
        for obj in list(bpy.data.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        if item == "cooking_pot":
            low, maps = cooking_pot(args.pot)
        else:
            make, size = FOOD[item]
            plan, highs = make()
            low = plan.build(item)
            maps = bake(low, highs, size, plan.cage(low, 0.003) if highs else None)
        extent = stand_on_origin(low)
        triangles = cg._export_cc0_glb(low, {}, cg._make_pbr_material(item, *maps), OUT / (item + ".glb"), MAX_TRIS)
        assert triangles <= MAX_TRIS, (item, triangles)
        print("CHECK", item, triangles, "triangles", tuple(round(float(v), 4) for v in extent), "m")


if __name__ == "__main__":
    main()
