"""Build the items of the crafting and cooking frame (docs/09 14.33) with Blender 5.3:
stew, fried_rice, salad, jam, wire, scrap_metal and cooking_pot; what guns and rounds are made
of (gunpowder, bullet_casings, firearm_parts); the other things to cook with
(frying_pan, ramen_pot, kettle, grill_grate), what they look like at work
(*_full, only shown on a fire) and what is made in them (cooked_ramen, mixed_grill).

  blender -b --factory-startup --python-exit-code 1 --python tools/blender/crafting_items.py -- stew wire
  blender -b ... -- cooking_pot --pot <folder of the Poly Haven glTF "pot_enamel_01">
  node tools/glb_reencode_jpeg.mjs assets/models/style_a/items/<id>.glb ...

All but the pot are modelled here: the food is laid out in fine geometry with procedural
materials and baked onto a low mesh. The pot is Poly Haven's scan (CC0), made
lighter. One surface each, metres, the middle of the base at the origin; of a
*_full one the middle of the pan, pot or grate.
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


def uneven(points, faces, at, size, turn, seed, square, rough, wave):
    """A unit sphere (square 1) to a rounded cube (0.35), made uneven: (points, faces)."""
    out = []
    for p in points:
        q = Vector([math.copysign(abs(c) ** square, c) for c in p])
        q *= 1.0 + rough * noise.fractal(Vector(p) * wave + seed, 0.8, 2.0, 4)
        out.append(turn @ Vector((q.x * size[0], q.y * size[1], q.z * size[2])) + Vector(at))
    return out, faces


def lump(name, at, size, mat, rng, square=1.0, rough=0.12, wave=1.6, turn=None):
    """A piece of food."""
    turn = turn or any_turn(rng, 0.7)
    seed = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
    return add(name, *uneven(*ball(26, 40), at, size, turn, seed, square, rough, wave), mat)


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


def bar(rows, sides, side=None):
    """An ellipse along (middle, half width, half height) rows, closed at its
    ends: (points, faces, their places as (step, side))). `side` = where its
    width points when the line is not level."""
    points, faces, places = [], [], []
    for i, (at, wide, high) in enumerate(rows):
        along = (Vector(rows[min(i + 1, len(rows) - 1)][0]) - Vector(rows[max(i - 1, 0)][0])).normalized()
        across = side or along.cross(Vector((0, 0, 1))).normalized()
        top = across.cross(along)
        points += [Vector(at) + across * wide * math.cos(math.tau * k / sides) + top * high * math.sin(math.tau * k / sides) for k in range(sides)]
    for i in range(len(rows) - 1):
        a, b = i * sides, (i + 1) * sides
        faces += [(a + k, b + k, b + (k + 1) % sides, a + (k + 1) % sides) for k in range(sides)]
        places += [[(i, k), (i + 1, k), (i + 1, k + 1), (i, k + 1)] for k in range(sides)]
    last = (len(rows) - 1) * sides
    points += [Vector(rows[0][0]), Vector(rows[-1][0])]
    for k in range(sides):
        n = (k + 1) % sides
        faces += [(len(points) - 2, k, n), (len(points) - 1, last + n, last + k)]
        places += [[(-0.3, k + 0.5), (0, k), (0, k + 1)], [(len(rows) - 0.7, k + 0.5), (len(rows) - 1, k + 1), (len(rows) - 1, k)]]
    return points, faces, places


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

    def bar(self, rows, rect, sides, side=None):
        points, faces, places = bar(rows, sides, side)
        x, y, w, h = rect
        self.add(points, faces, [[(x + w * k / sides, y + h * (i + 0.3) / (len(rows) - 0.4)) for i, k in place] for place in places])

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


def rice_heap(rng, radius, edge, rise, grains, extras):
    """Fried rice, `edge` high at its edge and `rise` more in the middle."""
    rice = material("rice", ["d08f36", "e2b35e", "efd08c"], 260, (0.28, 0.45), island=0.13)
    bed = material("bed", ["b27a2c", "cc9a48"], 200, (0.5, 0.7))
    egg = material("egg", ["e0a41f", "efc243", "f6dc84"], 110, (0.30, 0.45), 0.0006, 170)
    carrot = material("carrot", ["c2510f", "dd6a18", "e87f2a"], 90, (0.25, 0.40))
    green = material("green", ["2c5c1b", "4b842c", "7fa84a"], 120, (0.28, 0.42))

    def mound(x, y):
        r = math.hypot(x, y) / radius
        return edge + rise * max(0.0, 1.0 - r ** 2.3) * (1.0 + 0.10 * noise.noise(Vector((x * 30, y * 30, 2.0)))) + 0.0028 * noise.noise(Vector((x * 95, y * 95, 9.0)))
    pieces = [disc("bed", radius, lambda x, y: mound(x, y) - 0.0016, bed)]
    shape, shape_faces = ball(6, 8)
    points, faces = [], []
    for _grain in range(grains):
        r, a = (radius - 0.0015) * math.sqrt(rng.random()), rng.uniform(0, math.tau)
        x, y = r * math.cos(a), r * math.sin(a)
        slope = Vector((mound(x - 0.002, y) - mound(x + 0.002, y), mound(x, y - 0.002) - mound(x, y + 0.002), 0.004)).normalized()
        turn = Vector((0, 0, 1)).rotation_difference(slope).to_matrix() @ Matrix.Rotation(rng.uniform(0, 6.3), 3, "Z") @ Matrix.Rotation(rng.gauss(0, 0.45), 3, "Y")
        at = Vector((x, y, mound(x, y) + rng.uniform(-0.0006, 0.0012)))
        base, long = len(points), rng.uniform(0.0029, 0.0037)
        points += [turn @ Vector((p[0] * long, p[1] * 0.00125, p[2] * 0.00115)) + at for p in shape]
        faces += [tuple(base + k for k in face) for face in shape_faces]
    pieces.append(add("rice", points, faces, rice))
    for i, at in enumerate(scatter(rng, extras, radius - 0.0065, 0.0080)):
        top = mound(at.x, at.y)
        if i % 3 == 0:
            s = rng.uniform(0.0050, 0.0078)
            pieces.append(lump("egg", (at.x, at.y, top + 0.0012), (s, s * 0.75, s * 0.42), egg, rng, 0.8, 0.45, 2.4))
        elif i % 3 == 1:
            s = rng.uniform(0.0026, 0.0034)
            pieces.append(lump("carrot", (at.x, at.y, top + 0.0012), (s, s, s), carrot, rng, 0.42, 0.06))
        else:
            pieces.append(onion_ring((at.x, at.y, top + 0.0018), rng.uniform(0.0026, 0.0036), 0.0009, green, rng))
    return pieces


def fried_rice():
    bowl = enamel_bowl(PLATE, 0.0322)
    pieces = rice_heap(random.Random(23), 0.0815, 0.019, 0.043, 6800, 62)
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


# ------------------------------------------------------------ scrap metal

def patch(rows):
    """A surface through rows of points: (points, faces, where they lie in metres)."""
    wide = len(rows[0])
    down, along = [0.0], [0.0]
    for a, b in zip(rows, rows[1:]):
        down.append(down[-1] + (Vector(b[0]) - Vector(a[0])).length)
    for a, b in zip(rows[0], rows[0][1:]):
        along.append(along[-1] + (Vector(b) - Vector(a)).length)
    faces = [(r * wide + k, r * wide + k + 1, (r + 1) * wide + k + 1, (r + 1) * wide + k) for r in range(len(rows) - 1) for k in range(wide - 1)]
    return [Vector(p) for row in rows for p in row], faces, [(x, y) for y in down for x in along]


def ring(outer, inner, height, sharp):
    """A slice between two outlines with as many points, standing on the ground.
    `sharp` = the outside has edges: one surface for each side."""
    outer, inner = [[*line, line[0]] for line in (outer, inner)]
    foot, top = [[(x, y, z) for x, y in outer] for z in (0, height)]
    in_foot, in_top = [[(x, y, z) for x, y in inner] for z in (0, height)]
    walls = [patch([foot[k:k + 2], top[k:k + 2]]) for k in range(len(outer) - 1)] if sharp else [patch([foot, top])]
    return [*walls, patch([in_top, in_foot]), patch([top, in_top]), patch([in_foot, foot])]


def sheet(line, width, thick):
    """A strip of sheet metal along (x, z) points, `width` to both sides in y."""
    normals = []
    for i in range(len(line)):
        (ax, az), (bx, bz) = line[max(i - 1, 0)], line[min(i + 1, len(line) - 1)]
        normals.append(Vector((az - bz, 0, bx - ax)).normalized() * thick)
    low = [Vector((x, 0, z)) for x, z in line]
    high = [p + n for p, n in zip(low, normals)]
    side = Vector((0, width, 0))
    rows = lambda pts, s: [p + side * s for p in pts]
    return [patch([rows(high, -1), rows(high, 1)]), patch([rows(low, 1), rows(low, -1)]),
            patch([rows(low, -1), rows(high, -1)]), patch([rows(high, 1), rows(low, 1)]),
            patch([[low[-1] - side, low[-1] + side], [high[-1] - side, high[-1] + side]]),
            patch([[low[0] + side, low[0] - side], [high[0] + side, high[0] - side]])]


def round_line(radius, count, first=0.0):
    return [(radius * math.cos(first + math.tau * k / count), radius * math.sin(first + math.tau * k / count)) for k in range(count)]


def scrap_metal():
    """What is left of machines and buildings: bent sheet, an angle iron, pipe, a gear, a nut and a bolt."""
    rust = material("rust", ["3b2218", "6a3a22", "8a5130", "4a3a33"], 70, (0.72, 0.95), 0.0004, 300, metal=0.35)
    steel = material("steel", ["4a4a4a", "72716e", "8d8b86", "6b4a35"], 45, (0.34, 0.60), 0.0002, 260, metal=0.9)
    dark = material("dark", ["26211e", "3b332e", "4d423a", "6a4028"], 60, (0.55, 0.80), 0.0003, 280, metal=0.7)
    paint_left = material("paint", ["2f4a52", "3b5a62", "456770", "6a3a22", "57301d"], 38, (0.45, 0.80), 0.0003, 240, metal=0.25)
    teeth = 14
    gear = [(r * math.cos(math.tau * (k + at) / teeth), r * math.sin(math.tau * (k + at) / teeth))
            for k in range(teeth) for at, r in ((0.0, 0.0245), (0.18, 0.0245), (0.30, 0.0300), (0.62, 0.0300), (0.74, 0.0245))]
    hexagon = [Vector(round_line(0.0105, 6)[k // 3]).lerp(Vector(round_line(0.0105, 6)[(k // 3 + 1) % 6]), (k % 3) / 3) for k in range(18)]
    head = [Vector(p) * 0.86 for p in hexagon]
    arch = [(-0.082, 0.0), (-0.060, 0.011), (-0.038, 0.0195), (-0.018, 0.0235), (0.004, 0.0225), (0.024, 0.0165), (0.042, 0.0080), (0.055, 0.0010), (0.078, 0.0030)]
    pieces = [  # what, its material, how it is turned (x, y, z in degrees), where its origin lies
        (sheet(arch, 0.036, 0.0016), rust, (0, 0, 12), (-0.004, 0.012, 0.0)),
        (sheet([(-0.066, 0.0), (-0.010, 0.0022), (0.020, 0.0005), (0.052, 0.0100), (0.060, 0.0200)], 0.024, 0.0014), paint_left, (0, 0, -64), (0.052, -0.030, 0.0)),
        (sheet([(-0.066, 0), (0.066, 0)], 0.0150, 0.0030), dark, (3, 6, 38), (-0.010, 0.004, 0.0275)),
        (sheet([(-0.066, 0), (0.066, 0)], 0.0150, 0.0030), dark, (93, 6, 38), None),
        (ring(round_line(0.0105, 24), round_line(0.0080, 24), 0.100, False), steel, (0, 70, 70), (-0.020, -0.096, 0.0125)),
        (ring(gear, [Vector(round_line(0.0085, 70)[k]) for k in range(70)], 0.0085, True), dark, (-24, 0, 10), (0.034, 0.060, 0.0125)),
        (ring(hexagon, round_line(0.0058, 18), 0.0085, True), steel, (0, 0, 20), (-0.056, -0.074, 0.0)),
        (ring(head, round_line(0.0002, 18), 0.0062, True), rust, (0, 90, -20), (-0.066, -0.042, 0.0088)),
        (ring(round_line(0.0046, 12), round_line(0.0002, 12), 0.040, False), rust, (0, 90, -20), (-0.066, -0.042, 0.0088)),
    ]
    return laid(pieces)


def laid(pieces):
    """Pieces of `patch` surfaces on one mesh, baked from themselves."""
    low, highs, islands = Low(), [], []
    for index, (parts, mat, turned_by, at) in enumerate(pieces):
        turn = (Matrix.Rotation(math.radians(turned_by[2]), 3, "Z") @ Matrix.Rotation(math.radians(turned_by[1]), 3, "Y") @ Matrix.Rotation(math.radians(turned_by[0]), 3, "X"))
        if at is None:  # the second leg of the angle iron stands on an edge of the first
            leg = pieces[index - 1]
            first = Matrix.Rotation(math.radians(leg[2][2]), 3, "Z") @ Matrix.Rotation(math.radians(leg[2][1]), 3, "Y") @ Matrix.Rotation(math.radians(leg[2][0]), 3, "X")
            shift, turn = Vector(leg[3]) + first @ Vector((0, 0.0150, 0.0150)), first @ Matrix.Rotation(math.radians(90), 3, "X")
        else:
            shift = Vector(at)
        for points, faces, flat in parts:
            points = [turn @ p + shift for p in points]
            highs.append(add("piece", points, faces, mat))
            islands.append((points, faces, flat))
    # The surfaces side by side in rows, the highest first, as large as they fit.
    islands.sort(key=lambda island: -min(max(x for x, _ in island[2]), max(y for _, y in island[2])))
    gap = 0.012
    for scale in np.arange(9.0, 1.0, -0.05):
        x, y, row, places = gap, gap, 0.0, []
        for _, _, flat in islands:
            wide, high = max(p[0] for p in flat) * scale, max(p[1] for p in flat) * scale
            lying = wide >= high
            w, h = (wide, high) if lying else (high, wide)
            if x + w + gap > 1.0:
                x, y, row = gap, y + row + gap, 0.0
            places.append((x, y, lying))
            x, row = x + w + gap, max(row, h)
        if y + row + gap <= 1.0:
            break
    for (points, faces, flat), (x, y, lying) in zip(islands, places):
        spots = [(x + (u if lying else v) * scale, y + (v if lying else u) * scale) for u, v in flat]
        low.add(points, faces, [[spots[i] for i in face] for face in faces])
    return low, highs


# ------------------------------------------------------------ what guns and rounds are made of

def gunpowder():
    """A tin of powder with a screw cap; a flame on its label instead of words."""
    body = [(0.0, 0.0030), (0.0375, 0.0030), (0.0385, 0.0), (0.0405, 0.0004), (0.0412, 0.0022), (0.0400, 0.0045), (0.0398, 0.0070), (0.0398, 0.0980), (0.0400, 0.1005),
            (0.0412, 0.1028), (0.0405, 0.1045), (0.0385, 0.1050), (0.0330, 0.1072), (0.0225, 0.1110), (0.0185, 0.1125)]
    lid = [(0.0195, 0.1115), (0.0208, 0.1120), (0.0210, 0.1135), (0.0210, 0.1262), (0.0202, 0.1278), (0.0180, 0.1283), (0.0, 0.1280)]
    red = material("red", ["4a3a33", "5c1a15", "6e1f18", "7a261c"], 42, (0.38, 0.62), 0.0002, 220, metal=0.2)
    tin = material("tin", ["6d6a62", "918e85", "a9a69b"], 60, (0.30, 0.52), 0.0002, 200, metal=1.0)
    paper = material("paper", ["b9a67c", "cdbd94", "d8caa4"], 40, (0.78, 0.92), 0.0002, 300)
    orange = material("orange", ["b5581c", "c8671f", "cf7430"], 70, (0.70, 0.88))
    ink = material("ink", ["1f1b19", "2b2622"], 60, (0.7, 0.85))
    top = add("lid", *turned(dense(lid, 0.0006), 200), tin)
    for v in top.data.vertices:  # the knurled side
        if 0.1145 < v.co.z < 0.1255 and math.hypot(v.co.x, v.co.y) > 0.0205:
            k = 1.0 + 0.02 * math.cos(math.atan2(v.co.y, v.co.x) * 40)
            v.co.x, v.co.y = v.co.x * k, v.co.y * k
    wide, high, radius, middle = 0.066, 0.062, 0.0402, 0.0525
    points, faces, _flat = patch([[(radius * math.sin(u), -radius * math.cos(u), middle + high * (j / 248 - 0.5)) for u in [wide / radius * (i / 264 - 0.5) for i in range(265)]] for j in range(249)])
    label = add("label", points, faces, paper)
    at = lambda p: (radius * math.atan2(p.x, -p.y), p.z - middle)  # along the label, up it

    def flame(p, size, foot):
        """Three tongues that stand on one round base."""
        u, v = at(p)
        for lean, wide, tall in ((0.10, 0.30, 1.0), (-0.24, 0.22, 0.66), (0.30, 0.20, 0.58)):
            up = (v - foot) / (size * tall)
            if 0.0 < up < 1.0:
                half = math.sqrt(1 - (1 - up / 0.3) ** 2) if up < 0.3 else ((1 - up) / 0.7) ** 0.85
                if abs(u - size * lean * (0.35 + 0.9 * up * up)) < size * wide * half:
                    return True
        return False
    away = lambda p: sum(map(abs, at(p)))
    paint(label, orange, lambda p: away(p) < 0.0245)
    paint(label, ink, lambda p: 0.0215 < away(p) < 0.0235 or flame(p, 0.0240, -0.0115) and not flame(p, 0.0095, -0.0095) or 0.0275 < abs(at(p)[1]) < 0.0285)
    low = Low()
    low.lathe(body, (0.004, 0.004, 0.992, 0.60), 36)
    low.lathe(lid, (0.004, 0.63, 0.992, 0.20), 36)
    return low, [lathe("tin", body, red), top, label]


def bullet_casings():
    """Spent brass in a heap: each lies on the ground or on those already there."""
    rng = random.Random(5)
    kinds = (  # radius, length, radius at the mouth, how far the straight part goes
        (0.0050, 0.0190, 0.0049, 0.97), (0.0060, 0.0230, 0.0059, 0.97), (0.0056, 0.0390, 0.0043, 0.78), (0.0049, 0.0445, 0.0033, 0.80))
    low, lying = Low(), []
    near = lambda a, b, c, d: min((a.lerp(b, i / 8) - c.lerp(d, j / 8)).length for i in range(9) for j in range(9))
    for index in range(16):
        radius, length, mouth, straight = kinds[index % 4]
        best = None
        for _try in range(60):
            a, out = rng.uniform(0, math.tau), 0.050 * math.sqrt(rng.random())
            yaw, z = rng.uniform(0, math.tau), radius
            half = Vector((math.cos(yaw), math.sin(yaw), 0)) * length / 2
            spot = Vector((out * math.cos(a), out * math.sin(a), 0))
            while any(near(spot - half + Vector((0, 0, z)), spot + half + Vector((0, 0, z)), c, d) < radius + r for c, d, r in lying):
                z += 0.0004
            score = z + 0.16 * out
            if best is None or score < best[0]:
                best = (score, spot + Vector((0, 0, z)), half, yaw)
        _score, middle, half, yaw = best
        lying.append((middle - half, middle + half, radius))
        profile = [(0.0, 0.0006), (radius * 0.45, 0.0006), (radius * 0.50, 0.0), (radius * 0.98, 0.0), (radius, 0.0012), (radius * 0.84, 0.0016), (radius * 0.84, 0.0026), (radius * 0.99, 0.0034),
                   (radius * 0.97, length * straight), (mouth, length * min(straight + 0.10, 0.985)), (mouth, length), (mouth - 0.0006, length), (mouth - 0.0007, length * 0.55), (0.0, length * 0.54)]
        column, row = index % 4, index // 4
        start = len(low.points)
        low.lathe(profile, (0.004 + column * 0.249, 0.004 + row * 0.249, 0.241, 0.241), 9)
        turn = Matrix.Rotation(yaw, 3, "Z") @ Matrix.Rotation(math.pi / 2, 3, "Y") @ Matrix.Rotation(rng.uniform(0, 6.3), 3, "Z")
        for i in range(start, len(low.points)):
            low.points[i] = tuple(turn @ Vector(low.points[i]) + middle - half)
    low.material = material("brass", ["4d3a22", "8a6a35", "b08a47", "c39c55"], 90, (0.26, 0.50), 0.0001, 400, metal=0.95, island=0.18)
    return low, []


def firearm_parts():
    """Taken out of guns: a barrel, a bolt, a slide, springs, a hammer, a trigger and pins."""
    blued = material("blued", ["15171a", "24272b", "33373c", "4a4038"], 40, (0.30, 0.52), 0.0001, 260, metal=0.85)
    steel = material("steel", ["55534f", "7b7974", "96938c", "6e5a48"], 50, (0.26, 0.48), 0.0001, 260, metal=0.95)
    black = material("black", ["1c1b1a", "2a2826", "3a3632", "54402f"], 60, (0.48, 0.70), 0.0002, 300, metal=0.6)
    spring_wire = material("spring", ["5d5a55", "85827b", "9c988f"], 60, (0.28, 0.45), metal=0.95)

    def rod(radius, length, hole=0.0002, sides=16):
        return ring(round_line(radius, sides), round_line(hole, sides), length, False)

    def shell(half):  # part of a slide: open below, round above
        return sheet([(-0.0098, 0.0), (-0.0098, 0.0150), (-0.0084, 0.0186), (-0.0050, 0.0206), (0.0050, 0.0206), (0.0084, 0.0186), (0.0098, 0.0150), (0.0098, 0.0)], half, 0.0026)

    def block(wide, half, thick):
        return sheet([(-wide, 0.0), (wide, 0.0)], half, thick)

    def on_slide(run, across, up):
        return tuple(Vector((-0.070, -0.022, up)) + Matrix.Rotation(math.radians(-16), 3, "Z") @ Vector((run, across, 0)))

    def coil(radius, length, turns, thick):
        steps = 9
        line = [Vector((radius * math.cos(math.tau * i / steps), radius * math.sin(math.tau * i / steps), length * i / (turns * steps))) for i in range(turns * steps + 1)]
        points, _faces = tube(line, thick, 4)
        rows = [[*points[i * 4:i * 4 + 4], points[i * 4]][::-1] for i in range(len(line))]
        cuts = [*range(0, len(rows) - 1, steps * 2), len(rows) - 1]
        return [patch(rows[a:b + 1]) for a, b in zip(cuts, cuts[1:])]
    hammer = [(-0.004, -0.010), (0.006, -0.009), (0.007, 0.002), (0.012, 0.012), (0.008, 0.016), (0.000, 0.011), (-0.006, 0.004), (-0.007, -0.004)]
    along = lambda yaw: (0, 90, yaw)
    spot = lambda x, y, z, yaw, run: tuple(Vector((x, y, z)) + Vector((math.cos(math.radians(yaw)), math.sin(math.radians(yaw)), 0)) * run)
    pieces = [
        (rod(0.0080, 0.112, 0.0046, 18), blued, along(24), spot(-0.062, 0.018, 0.0118, 24, 0.026)),
        (rod(0.0116, 0.027, 0.0050, 18), blued, along(24), (-0.062, 0.018, 0.0118)),
        (shell(0.0240), black, (0, 0, 74), on_slide(0.024, 0, 0)),
        (shell(0.0190), black, (0, 0, 74), on_slide(0.095, 0, 0)),
        (sheet([(-0.0098, 0.0), (-0.0098, 0.0150), (-0.0084, 0.0186), (-0.0040, 0.0206)], 0.0145, 0.0026), black, (0, 0, 74), on_slide(0.062, 0, 0)),
        (block(0.0098, 0.0145, 0.0052), black, (0, 0, 74), on_slide(0.062, 0, 0.0004)),
        (block(0.0055, 0.0022, 0.0030), black, (0, 0, 74), on_slide(0.004, 0, 0.0230)),
        (block(0.0012, 0.0028, 0.0030), black, (0, 0, 74), on_slide(0.109, 0, 0.0230)),
        (rod(0.0088, 0.058), steel, along(20), (0.012, 0.004, 0.0089)),
        (rod(0.0066, 0.012), steel, along(20), spot(0.012, 0.004, 0.0089, 20, 0.058)),
        (rod(0.0034, 0.030, sides=10), steel, (0, 78, -70), spot(0.012, 0.004, 0.0095, 20, 0.014)),
        (rod(0.0060, 0.0100, sides=12), steel, (0, 78, -70), spot(*spot(0.012, 0.004, 0.0155, 20, 0.014), -70, 0.026)),
        (coil(0.0052, 0.062, 9, 0.0008), spring_wire, along(-16), (-0.044, -0.056, 0.0061)),
        (coil(0.0034, 0.024, 6, 0.0006), spring_wire, along(10), (0.050, -0.020, 0.0041)),
        (ring(hammer, [(p[0] * 0.3 - 0.0002, p[1] * 0.3 - 0.0035) for p in hammer], 0.0060, True), steel, (0, 0, 35), (0.066, -0.046, 0.0)),
        (sheet([(0.012, 0.0), (0.004, 0.0012), (-0.004, 0.0052), (-0.009, 0.0120)], 0.0034, 0.0030), black, (0, 0, 120), (-0.052, 0.050, 0.0)),
        (rod(0.0021, 0.026, sides=8), steel, along(-20), (-0.026, 0.072, 0.0021)),
        (rod(0.0017, 0.020, sides=8), steel, along(12), (-0.072, -0.052, 0.0017)),
    ]
    return laid(pieces)


# ------------------------------------------------------------ things to cook with

IRON = ["2b2826", "413c38", "585149", "5f4030"]
PAN = [(0.0, 0.0012), (0.084, 0.0012), (0.088, 0.0), (0.093, 0.0006), (0.100, 0.006), (0.113, 0.0235), (0.1255, 0.0425), (0.1290, 0.0470),
       (0.1300, 0.0482), (0.1290, 0.0493), (0.1268, 0.0482), (0.1225, 0.0420), (0.1105, 0.0240), (0.0985, 0.0088), (0.0925, 0.0045)]
RAMEN_POT = [(0.0, 0.0010), (0.070, 0.0010), (0.074, 0.0), (0.080, 0.0010), (0.0865, 0.006), (0.0905, 0.016), (0.0935, 0.050), (0.0955, 0.078),
             (0.0968, 0.0815), (0.0985, 0.0830), (0.0978, 0.0848), (0.0955, 0.0842), (0.0938, 0.0780), (0.0918, 0.050), (0.0888, 0.018), (0.0845, 0.0085), (0.078, 0.0040)]
KETTLE = [(0.0, 0.0015), (0.078, 0.0015), (0.082, 0.0), (0.088, 0.0020), (0.0960, 0.012), (0.0985, 0.030), (0.0950, 0.058), (0.0850, 0.085), (0.0680, 0.107),
          (0.0520, 0.1175), (0.0500, 0.1195), (0.0520, 0.1207), (0.0515, 0.1230), (0.0440, 0.1285), (0.0250, 0.1345), (0.0085, 0.1370),
          (0.0055, 0.1400), (0.0062, 0.1430), (0.0108, 0.1470), (0.0122, 0.1520), (0.0100, 0.1565), (0.0, 0.1585)]
MESH_STEP = 0.0165


def paint(obj, mat, where):
    """Another material on the faces whose middle is `where`."""
    obj.data.materials.append(mat)
    for polygon in obj.data.polygons:
        if where(polygon.center):
            polygon.material_index = len(obj.data.materials) - 1


def solid(low, rect, rows, mat, sides=8, side=None, steps=1):
    """A handle or a spout on both meshes; returns the fine one."""
    low.bar(finer(rows, steps), rect, sides, side)
    points, faces, _uvs = bar(finer(rows), 28, side)
    return add("bar", points, faces, mat)


def finer(rows, count=8):
    """Rows of bar() with a smooth line between them."""
    flat = [(*at, wide, high) for at, wide, high in rows]
    line = []
    for i in range(len(flat) - 1):
        a, b, c, d = flat[max(i - 1, 0)], flat[i], flat[i + 1], flat[min(i + 2, len(flat) - 1)]
        for k in range(count):
            t = k / count
            line.append([0.5 * (2 * q + (r - p) * t + (2 * p - 5 * q + 4 * r - s) * t * t + (3 * q - p - 3 * r + s) * t ** 3) for p, q, r, s in zip(a, b, c, d)])
    return [(Vector(row[:3]), row[3], row[4]) for row in line + [flat[-1]]]


def frying_pan(full=False):
    """A coated pan; its handle points to -Y, which is +Z in the game."""
    rng = random.Random(31)
    coat = material("coat", ["202020", "272727", "302f2e"], 150, (0.34, 0.50), 0.00015, 190)
    grip = material("grip", ["1a1919", "201f1e", "282625"], 160, (0.42, 0.62), 0.0002, 240)
    steel = material("steel", ["77746e", "97948d", "aaa79f"], 70, (0.30, 0.48), 0.0001, 200, metal=0.85)
    body = lathe("pan", PAN + [(0.0, 0.0042)], coat)
    paint(body, steel, lambda c: 0.0474 < c.z and math.hypot(c.x, c.y) > 0.1272)
    low = Low()
    low.lathe(PAN, (0.004, 0.004, 0.992, 0.24), 44)
    highs = [body]
    highs.append(solid(low, (0.62, 0.26, 0.36, 0.12), [((0, -0.116, 0.0330), 0.0130, 0.0022), ((0, -0.129, 0.0445), 0.0125, 0.0026), ((0, -0.147, 0.0525), 0.0085, 0.0034), ((0, -0.170, 0.0565), 0.0075, 0.0045)], steel))
    highs.append(solid(low, (0.62, 0.41, 0.36, 0.52), [((0, -0.158, 0.0550), 0.0100, 0.0075), ((0, -0.172, 0.0570), 0.0118, 0.0092), ((0, -0.220, 0.0625), 0.0128, 0.0098), ((0, -0.280, 0.0675), 0.0142, 0.0100),
                                                       ((0, -0.322, 0.0700), 0.0146, 0.0092), ((0, -0.334, 0.0706), 0.0105, 0.0066)], grip))
    for x, y in ((-0.0085, -0.121), (0.0085, -0.121)):  # rivets
        highs.append(lump("rivet", (x, y, 0.0385), (0.0032, 0.0032, 0.0026), steel, rng, 1.0, 0.0, 1.0, Matrix.Identity(3)))
    if full:
        food = rice_heap(rng, 0.1060, 0.0150, 0.027, 11500, 96)
        low.top(food, 0.1085, (0.0, 0.26, 0.60, 0.60), 0.0155, 15, 44, True)
        return low, highs + food
    low.top([body], 0.0925, (0.0, 0.26, 0.60, 0.60), 0.0, 4, 44)
    return low, highs


def ramen_pot(full=False):
    """The thin yellow pot everybody boils ramen in."""
    rng = random.Random(37)
    gold = material("gold", ["cc9a3b", "deb355", "ebc774"], 24, (0.28, 0.44), 0.0005, 38, metal=0.35)
    burnt = material("burnt", ["4b3517", "755423", "a37a30"], 46, (0.40, 0.62), 0.0003, 90, metal=0.4)
    body = lathe("pot", RAMEN_POT + [(0.0, 0.0034)], gold)
    paint(body, burnt, lambda c: c.z < 0.0115 and (math.hypot(c.x, c.y) > 0.0868 or c.z < 0.0022))
    low = Low()
    low.lathe(RAMEN_POT, (0.004, 0.004, 0.992, 0.34), 44)
    highs = [body]
    for index, way in enumerate((-1, 1)):  # an ear of sheet metal on either side
        rows = [((way * x, way * y, 0.0660), 0.0014, high) for x, y, high in ((0.0905, -0.0330, 0.0070), (0.1010, -0.0305, 0.0072), (0.1130, -0.0220, 0.0062), (0.1185, 0.0, 0.0056), (0.1130, 0.0220, 0.0062), (0.1010, 0.0305, 0.0072), (0.0905, 0.0330, 0.0070))]
        highs.append(solid(low, (0.62, 0.36 + 0.16 * index, 0.36, 0.14), rows, gold, 6, steps=2))
        for y in (-0.0315, 0.0315):
            highs.append(lump("rivet", (way * 0.0945, y, 0.0660), (0.0026, 0.0026, 0.0026), gold, rng, 1.0, 0.0, 1.0, Matrix.Identity(3)))
    if full:
        food = ramen_soup(rng, 0.0915, 0.0600, 74)
        low.top(food, 0.0918, (0.0, 0.36, 0.60, 0.60), 0.0575, 16, 44)
        return low, highs + food
    low.top([body], 0.078, (0.0, 0.36, 0.60, 0.60), 0.0, 4, 44)
    return low, highs


def kettle():
    """A steel kettle, black from fires below, with a bail handle over its lid."""
    steel = material("steel", ["9b9891", "a3a099", "aba8a0"], 70, (0.27, 0.36), 0.0002, 34, metal=0.6)
    soot = material("soot", ["1d1b1a", "35302c", "5a534c"], 40, (0.55, 0.80), 0.0003, 120, metal=0.2)
    black = material("bakelite", ["161515", "221f1e", "2d2927"], 60, (0.30, 0.48))
    body = lathe("body", KETTLE, steel)
    paint(body, soot, lambda c: c.z < 0.017 + 0.011 * noise.noise(Vector((c.x * 38, c.y * 38, 4.0))))
    paint(body, black, lambda c: c.z > 0.1385)
    low = Low()
    low.lathe(KETTLE, (0.004, 0.004, 0.992, 0.56), 40)
    flat = Vector((0, -1, 0))  # everything else lies in the plane of the spout
    highs = [body]
    highs.append(solid(low, (0.004, 0.58, 0.32, 0.40), [((0.078, 0, 0.040), 0.0230, 0.0250), ((0.103, 0, 0.057), 0.0165, 0.0170), ((0.124, 0, 0.084), 0.0112, 0.0115), ((0.139, 0, 0.108), 0.0088, 0.0088), ((0.157, 0, 0.123), 0.0080, 0.0076)], steel, 10, flat))
    mouth = bar([((0.1566, 0, 0.1227), 0.0062, 0.0058), ((0.1574, 0, 0.1234), 0.0062, 0.0058)], 24, flat)
    highs.append(add("mouth", mouth[0], mouth[1], black))
    for index, way in enumerate((-1, 1)):
        rows = [((way * x, 0, z), 0.0052, 0.0016) for x, z in ((0.0760, 0.092), (0.0850, 0.112), (0.0850, 0.150), (0.0730, 0.187), (0.0520, 0.2070), (0.0400, 0.2115))]
        highs.append(solid(low, (0.35, 0.58 + 0.21 * index, 0.30, 0.19), rows, steel, 6, flat * way, 3))
    highs.append(solid(low, (0.68, 0.58, 0.31, 0.40), [((x, 0, 0.2160 - 1.6 * x * x), wide, high) for x, wide, high in ((-0.052, 0.0060, 0.0050), (-0.044, 0.0092, 0.0080), (0.0, 0.0108, 0.0092), (0.044, 0.0092, 0.0080), (0.052, 0.0060, 0.0050))], black, 8, flat))
    return low, highs


def grill_grate(full=False):
    """A wire grate with a long handle to -Y."""
    rng = random.Random(41)
    wire_steel = material("wire", IRON, 70, (0.42, 0.66), 0.0002, 260, metal=0.75)
    low, highs = Low(), []
    wide, deep, row = 0.124, 0.118, 0

    def strand(points, radius, sides, closed=False):
        nonlocal row
        y = 0.004 + 0.0108 * row
        row += 1 if radius < 0.002 else 3
        rows, faces = tube(points, radius, sides, closed)
        steps, high = len(rows) // sides, 0.0095 if radius < 0.002 else 0.030
        low.add(rows, faces, [[(0.004 + 0.592 * (i + di) / steps, y + high * (k + dk) / sides) for di, dk in ((0, 0), (1, 0), (1, 1), (0, 1))] for i in range(len(faces) // sides) for k in range(sides)])
        rows, faces = tube(points, radius, 12, closed)
        highs.append(add("strand", rows, faces, wire_steel))
    corner = 0.022
    frame = [Vector((sx * (wide - corner) + corner * math.cos(a), sy * (deep - corner) + corner * math.sin(a), 0.0026))
             for sx, sy, start in ((1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)) for a in [math.pi / 2 * (start + k / 4) for k in range(5)]]
    strand(frame, 0.0026, 6, True)
    loop = [Vector((0.040, -deep, 0.0030)), Vector((0.037, -deep - 0.020, 0.0045)), Vector((0.017, -deep - 0.085, 0.0110)), Vector((0.0135, -deep - 0.130, 0.0130)), Vector((0.0135, -deep - 0.215, 0.0130)), Vector((0.0095, -deep - 0.229, 0.0130)), Vector((0.0, -deep - 0.234, 0.0130))]
    strand([row[0] for row in finer([(p, 0, 0) for p in loop + [Vector((-p.x, p.y, p.z)) for p in reversed(loop[:-1])]], 3)], 0.0024, 6)
    for along, reach, side in ((0, deep, wide), (1, wide, deep)):
        count = int((side - 0.006) / MESH_STEP)
        for index in range(-count, count + 1):
            shift, sag = index * MESH_STEP, rng.uniform(-0.0008, 0.0008)
            line = [(shift, -reach, 0.0026), (shift + sag, 0.0, 0.0030 + 0.0014 * along), (shift, reach, 0.0026)]
            strand([Vector(p) if along == 0 else Vector((p[1], p[0], p[2])) for p in line], 0.0012, 3)
    if full:
        looks = grilled_looks()
        spots = [(-0.062, 0.058, "m"), (0.034, 0.066, "m"), (0.074, -0.004, "m"), (-0.030, -0.052, "m"), (-0.080, -0.006, "o"), (0.052, -0.066, "o"), (-0.012, 0.012, "o"),
                 (0.090, 0.062, "g"), (-0.086, -0.070, "g"), (0.020, 0.026, "g"), (0.010, -0.090, "c"), (-0.018, 0.092, "c"), (-0.100, 0.034, "c"), (0.036, -0.030, "c")]
        for index, (x, y, kind) in enumerate(spots):
            column, line = divmod(index, 5)
            highs += grilled(kind, (x, y, 0.0052), looks, rng, 1.22, low, (0.62 + 0.126 * column, 0.004 + 0.198 * line, 0.120, 0.190))
    return low, highs


def grilled_looks():
    """The materials of what lies on a grate: brown stripes where the wires were,
    along the points' own value "mark"."""
    looks = {
        "m": material("meat", ["7c4128", "95553a", "b0714c"], 60, (0.30, 0.50), 0.0007, 160),
        "o": material("onion", ["cdb27a", "e4d3a4", "efe6c6"], 60, (0.28, 0.45)),
        "g": material("pepper", ["2f5c1c", "47802a", "6ba043"], 60, (0.20, 0.36), 0.0002, 120),
        "c": material("carrot", ["bf5012", "d9681b", "e78231"], 60, (0.26, 0.42), 0.0003, 140),
    }
    for mat in looks.values():
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
        bands, edge, mix, mark = nodes.new("ShaderNodeTexWave"), nodes.new("ShaderNodeMapRange"), nodes.new("ShaderNodeMix"), nodes.new("ShaderNodeAttribute")
        mark.attribute_name = "mark"
        bands.inputs["Scale"].default_value = math.tau / 20 / MESH_STEP
        bands.inputs["Distortion"].default_value, bands.inputs["Detail"].default_value, bands.inputs["Detail Scale"].default_value = 0.9, 2.0, 6.0
        links.new(mark.outputs["Vector"], bands.inputs["Vector"])
        edge.inputs["From Min"].default_value, edge.inputs["From Max"].default_value, edge.inputs["To Max"].default_value = 0.74, 0.95, 0.88
        links.new(bands.outputs["Fac"], edge.inputs["Value"])
        mix.data_type = "RGBA"
        links.new(edge.outputs[0], mix.inputs["Factor"])
        links.new(bsdf.inputs["Base Color"].links[0].from_socket, mix.inputs[6])
        mix.inputs[7].default_value = rgb("2a150d")
        links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    return looks


def grilled(kind, at, looks, rng, size, low, rect, tilt=0.05, served=False):
    """A slice of meat, onion, pepper or carrot that lies on its broad side, on
    both meshes. `served` = it lies any way, with the marks it got before."""
    long, across, thick, square, rough = {"m": (0.0310, 0.0215, 0.0060, 0.60, 0.20), "o": (0.0190, 0.0185, 0.0034, 0.85, 0.03), "g": (0.0200, 0.0090, 0.0036, 0.60, 0.16), "c": (0.0125, 0.0118, 0.0034, 0.60, 0.05)}[kind]
    turn = Matrix.Rotation(rng.uniform(-tilt, tilt), 3, "X") @ Matrix.Rotation(rng.uniform(-tilt, tilt), 3, "Y") @ Matrix.Rotation(rng.uniform(0, 6.3), 3, "Z")
    at = Vector(at) + Vector((0, 0, thick * size))
    seed = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
    shape = [Vector((long, across, thick)) * size, turn, seed, square, rough, 1.6]
    pieces = [add(kind, *uneven(*ball(26, 40), at, *shape), looks[kind])]
    if kind == "o":  # its rings
        for part in (0.90, 0.64, 0.38):
            rows, faces = tube([turn @ (Vector((math.cos(math.tau * k / 40) * long, math.sin(math.tau * k / 40) * across, thick * 0.55)) * part * size) + at for k in range(40)], 0.0021 * size, 8, True)
            pieces.append(add("ring", rows, faces, looks[kind]))
    for piece in pieces:
        places = [turn.transposed() @ (v.co - at) if served else v.co for v in piece.data.vertices]
        piece.data.attributes.new("mark", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", [c for p in places for c in p])
    rows, columns = 6, 12
    points, faces = uneven(*ball(rows, columns), at, *shape)
    x, y, w, h = rect
    heights = [0] + [i for i in range(1, rows) for _k in range(columns)] + [rows]
    uvs = []
    for index, face in enumerate(faces):
        k = index % columns
        corners = []
        for point in face:
            turned_by = k + 0.5 if point in (0, len(points) - 1) else (point - 1) % columns
            corners.append((x + w * (turned_by + (columns if turned_by == 0 and k == columns - 1 else 0)) / columns, y + h * heights[point] / rows))
        uvs.append(corners)
    low.add(points, faces, uvs)
    return pieces


def ramen_soup(rng, radius, level, strands):
    """Red broth full of curly noodles, with an egg and spring onion."""
    broth = material("broth", ["8a2c0d", "b04614", "c9611f"], 42, (0.08, 0.20), 0.00025, 60)
    noodle = material("noodle", ["d9a94a", "e8c26d", "f2d68e"], 90, (0.22, 0.36), island=0.08)
    white = material("egg white", ["e9e3d0", "f3efe2", "f8f5ec"], 40, (0.20, 0.34), 0.0003, 90)
    yolk = material("yolk", ["e08a12", "f0a31c", "f6b63a"], 40, (0.14, 0.26))
    green = material("green", ["2f5a1d", "4f8130", "88a951"], 90, (0.28, 0.42))
    chili = material("chili", ["8d1a0c", "b52a12"], 90, (0.3, 0.5))
    pieces = [disc("broth", radius, lambda x, y: level + 0.0006 * noise.noise(Vector((x * 42, y * 42, 5.0))), broth)]
    points, faces = [], []
    for _strand in range(strands):  # a wave along an arc that stays inside the pot
        start, bend, wave, phase = rng.uniform(0, math.tau), rng.uniform(-9.0, 9.0), rng.uniform(0.0030, 0.0042), rng.uniform(0, 6.3)
        r = radius * 0.80 * math.sqrt(rng.random())
        at, way, height, line = Vector((r * math.cos(start), r * math.sin(start))), rng.uniform(0, math.tau), level + rng.uniform(-0.0012, 0.0042), []
        for i in range(110):
            way += bend * 0.0011
            step = at + Vector((math.cos(way), math.sin(way))) * 0.0011
            if step.length > radius * 0.93:
                way += 0.35
                step = at * 0.995
            at = step
            swing = wave * math.sin(i * 0.62 + phase)
            line.append((at.x - math.sin(way) * swing, at.y + math.cos(way) * swing, height + 0.0011 * math.sin(i * 0.31 + phase * 2)))
        rows, quads = tube(line, 0.00125, 7)
        base = len(points)
        points += rows
        faces += [tuple(base + k for k in quad) for quad in quads]
    pieces.append(add("noodles", points, faces, noodle))
    middle = Vector((radius * 0.18, radius * 0.14, level + 0.0050))
    flat = Matrix.Identity(3)
    pieces.append(lump("egg white", middle, (radius * 0.40, radius * 0.35, 0.0042), white, rng, 0.9, 0.30, 1.7, flat))
    pieces.append(lump("yolk", middle + Vector((0.002, -0.001, 0.0032)), (0.0112, 0.0108, 0.0060), yolk, rng, 1.0, 0.04, 1.0, flat))
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    trees = [BVHTree.FromObject(o, graph) for o in pieces]
    for index, at in enumerate(scatter(rng, 40, radius * 0.84, 0.0085)):
        top = max(hit.z for hit in [tree.ray_cast(Vector((at.x, at.y, 1)), Vector((0, 0, -1)))[0] for tree in trees] if hit)
        if index % 3 == 2:
            pieces.append(lump("chili", (at.x, at.y, top), (0.0013, 0.0009, 0.0005), chili, rng))
        elif (at - middle.xy).length > 0.013:
            pieces.append(onion_ring((at.x, at.y, top + 0.0010), rng.uniform(0.0028, 0.0042), 0.0009, green, rng))
    return pieces


def cooked_ramen():
    rng = random.Random(43)
    bowl = enamel_bowl(ENAMEL, 0.0575)
    food = ramen_soup(rng, 0.0790, 0.0460, 60)
    low = Low()
    low.lathe(ENAMEL, (0.004, 0.004, 0.992, 0.37))
    low.top(food, 0.0785, (0.0, 0.39, 0.60, 0.60), 0.0435)
    return low, [bowl] + food


def mixed_grill():
    rng = random.Random(47)
    bowl = enamel_bowl(PLATE + [(0.0, 0.0125)], 0.0322)
    low, highs, looks = Low(), [bowl], grilled_looks()
    low.lathe(PLATE, (0.004, 0.004, 0.992, 0.33))
    low.top([bowl], PLATE[-1][0], (0.64, 0.345, 0.355, 0.355), 0.0, 4)
    # A ring of vegetables, the meat leaning on them, a few pieces on top.
    spots = [("o", 0.4, 0.050, 0.013), ("c", 1.15, 0.056, 0.013), ("g", 1.8, 0.052, 0.013), ("o", 2.6, 0.050, 0.013), ("c", 3.3, 0.056, 0.013), ("g", 4.0, 0.052, 0.013), ("o", 4.8, 0.050, 0.013), ("g", 5.6, 0.054, 0.013),
             ("m", 0.9, 0.024, 0.0165), ("m", 2.2, 0.026, 0.0175), ("m", 3.6, 0.024, 0.0175), ("m", 5.1, 0.026, 0.0165), ("m", 0.0, 0.004, 0.0275), ("c", 2.0, 0.017, 0.0395)]
    for index, (kind, angle, out, height) in enumerate(spots):
        line, column = divmod(index, 4)
        highs += grilled(kind, (out * math.cos(angle), out * math.sin(angle), height), looks, rng, 1.0, low, (0.005 + 0.157 * column, 0.345 + 0.162 * line, 0.150, 0.155), 0.16, True)
    return low, highs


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

MADE = {"stew": (stew, 1024), "fried_rice": (fried_rice, 1024), "salad": (salad, 1024), "jam": (jam, 512), "wire": (wire, 512), "scrap_metal": (scrap_metal, 1024),
        "gunpowder": (gunpowder, 1024), "bullet_casings": (bullet_casings, 1024), "firearm_parts": (firearm_parts, 1024),
        "cooked_ramen": (cooked_ramen, 1024), "mixed_grill": (mixed_grill, 1024),
        "frying_pan": (frying_pan, 1024), "ramen_pot": (ramen_pot, 1024), "kettle": (kettle, 1024), "grill_grate": (grill_grate, 1024),
        "frying_pan_full": (lambda: frying_pan(True), 1024), "ramen_pot_full": (lambda: ramen_pot(True), 1024), "grill_grate_full": (lambda: grill_grate(True), 1024)}


def stand_on_origin(obj, centred):
    points = np.array([v.co for v in obj.data.vertices])
    low, high = points.min(axis=0), points.max(axis=0)
    middle = Vector(((low[0] + high[0]) / 2, (low[1] + high[1]) / 2, low[2])) if centred else Vector((0, 0, low[2]))
    for vertex in obj.data.vertices:
        vertex.co -= middle
    return high - low


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("ids", nargs="+", choices=[*MADE, "cooking_pot"])
    parser.add_argument("--pot", default="")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    for item in args.ids:
        for obj in list(bpy.data.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        if item == "cooking_pot":
            low, maps = cooking_pot(args.pot)
        else:
            make, size = MADE[item]
            plan, highs = make()
            low = plan.build(item)
            maps = bake(low, highs, size, plan.cage(low, 0.003) if highs else None)
        extent = stand_on_origin(low, not item.endswith("_full"))
        triangles = cg._export_cc0_glb(low, {}, cg._make_pbr_material(item, *maps), OUT / (item + ".glb"), MAX_TRIS)
        assert triangles <= MAX_TRIS, (item, triangles)
        print("CHECK", item, triangles, "triangles", tuple(round(float(v), 4) for v in extent), "m")


if __name__ == "__main__":
    main()
