"""What players grow food with (branch f7-farming), with Blender 5.3: the raised bed, the rain
barrel, thirteen crops in three stages (1 sprouts, 2 half grown, 3 ripe), the vegetables one picks
and their seed packets. The side one works at is -Y here, +Z in the game.

Run from the repository root (needs node and magick on PATH):
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/garden.py -- garden_bed tomato_3 radish
  (no names = everything; <crop>_1.._3 are the plants, <crop> and <crop>_seeds the items)

The bed and the barrel are made for both environment sets, the same size in each:
  assets/models/style_a/<name>.glb              vertex colours
  assets/models/realpilot/env/<name>.glb        the shared photo-texture layers
Everything else has one surface with its own textures (base colour, normal, ORM):
  assets/models/style_a/crops/<crop>_<stage>.glb   z = 0 is the soil of the bed
  assets/models/style_a/items/<name>.glb           stands on its origin

Leaves are bent sheets that see both sides. Every leaf and fruit of a plant has a place of its
own in the texture: it is painted here (veins, blotches, seeds), then baked with the shade the
plant throws on itself. A bed holds a few different plants, turned and scaled.
"""

import math
import random
import subprocess
import sys
from pathlib import Path
from types import SimpleNamespace

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import assets_style_a as style  # noqa: E402
import assets_style_a_buildings as buildings  # noqa: E402
import cc0_guns as cg  # noqa: E402
import crafting_items as ci  # noqa: E402
import realpilot_env_common as common  # noqa: E402
from realpilot_env_furniture2 import AGED  # noqa: E402
from realpilot_env_furniture_kit import Piece, grey, hsh, mix, mul, vnoise, worn  # noqa: E402

TAU = math.tau
CROPS = ("lettuce", "radish", "potato", "tomato", "strawberry", "spinach", "carrot", "bean", "cabbage", "chili", "wheat", "corn", "pumpkin")
BED_TRIANGLES, BARREL_TRIANGLES = 600, 1200
STAGE_TRIANGLES = (1200, 3000, 3000)
ITEM_TRIANGLES = 3000

# ------------------------------------------------------------ the bed

HALF = 0.48  # two beds side by side do not touch
BOARD = 0.03
BOARD_TOP, POST_TOP, SOIL = 0.28, 0.32, 0.24
POST = HALF - BOARD - 0.032
EARTH = (0.34, 0.27, 0.22)
buildings.SWATCHES.update({"soil": "57422f", "soil_dark": "49372a", "drum_blue": "2c64a8", "drum_dark": "234f86",
                           "zinc": "a3a49c", "zinc_dark": "7d7a70", "ring": "8a5f45", "tap": "c0953f"})


def soil_height(x, y):
    """Three faint ridges along X, where the rows of plants stand."""
    return SOIL + 0.0055 * math.cos(y * TAU / 0.27) + 0.008 * (vnoise(x * 13 + 5, y * 13 + 5, 4) - 0.5)


def soil_grid(nx, ny):
    inner = HALF - BOARD + 0.004
    points = [(-inner + 2 * inner * i / nx, -inner + 2 * inner * j / ny) for j in range(ny + 1) for i in range(nx + 1)]
    faces = [(j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i) for j in range(ny) for i in range(nx)]
    return [(x, y, soil_height(x, y)) for x, y in points], faces


def bed_boards():
    """(centre, size, runs along X) of two boards on each side."""
    for low, high in ((0.0, 0.139), (0.141, BOARD_TOP)):
        for side in (-1, 1):
            yield (0, side * (HALF - BOARD / 2), (low + high) / 2), (2 * HALF, BOARD, high - low), True
            yield (side * (HALF - BOARD / 2), 0, (low + high) / 2), (BOARD, 2 * (HALF - BOARD), high - low), False


def garden_bed_style():
    p = buildings.Parts()
    for index, (center, size, _along) in enumerate(bed_boards()):
        p.box(center, size, ("plank", "plank_dark", "plank_light")[index % 3])
    for x in (-POST, POST):
        for y in (-POST, POST):
            p.box((x, y, (0.18 + POST_TOP) / 2), (0.064, 0.064, POST_TOP - 0.18), "timber")
    points, faces = soil_grid(6, 13)
    p.add(points, faces, ["soil" if math.cos(points[face[0]][1] * TAU / 0.27 + 0.8) > 0.1 else "soil_dark" for face in faces])
    return p


def garden_bed_real():
    p = Piece("garden_bed")
    for index, (center, size, along) in enumerate(bed_boards()):
        tone = 0.80 + 0.20 * hsh(index, 7, 2)
        first = len(p.fine.faces)
        p.fine.box(center, size, "planks", (tone, tone * 0.98, tone * 0.95), skip="b" if along else "bkf")
        for face in range(first, len(p.fine.faces)):  # the grain of a top runs along its board
            if not along and all(p.fine.vertices[i][2] > center[2] for i in p.fine.faces[face]):
                p.fine.keys[face] = "planks_v"
        for end in (-1, 1):
            across, out = end * (POST + 0.008 * hsh(index, end, 5)), math.copysign(HALF + 0.0012, center[1] or center[0])
            at = [(across + a * 0.0055, center[2] + 0.03 * (hsh(index, end, 6) - 0.5) + b * 0.0055) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            p.hard.quad([(a, out, b) if along else (out, a, b) for a, b in at], "rust_metal", (0.30, 0.22, 0.18), (0, out, 0) if along else (out, 0, 0))
    for x in (-POST, POST):
        for y in (-POST, POST):
            p.hard.span(x - 0.032, x + 0.032, y - 0.032, y + 0.032, 0.20, POST_TOP, "planks_v", grey(0.78 + 0.16 * hsh(x * 9, y * 9, 1)), skip="b")
    p.round.add(*soil_grid(6, 13), "dirt", EARTH)
    for k in range(34):  # clods: five-sided lumps half in the soil
        x, y, r = 0.84 * (hsh(k, 1, 7) - 0.5), 0.84 * (hsh(k, 2, 7) - 0.5), 0.009 + 0.020 * hsh(k, 3, 7) ** 2
        rim = [(x + r * (0.7 + 0.6 * hsh(k, i, 8)) * math.cos(TAU * i / 5), y + r * (0.7 + 0.6 * hsh(k, i, 8)) * math.sin(TAU * i / 5)) for i in range(5)]
        p.round.add([*((a, b, soil_height(a, b) - 0.003) for a, b in rim), (x + 0.2 * r, y, soil_height(x, y) + r * 0.5)], [(i, (i + 1) % 5, 5) for i in range(5)],
                   "dirt", mul(EARTH, grey(1.1 + 0.6 * hsh(k, 4, 7))))

    def damp(point, _normal, key, color):
        """Darker in the furrows and in patches."""
        if key != "dirt":
            return color
        return mul(color, grey(0.72 + 0.20 * math.cos(point.y * TAU / 0.27) + 0.45 * vnoise(point.x * 17 + 3, point.y * 17 + 8, 6)))
    return p, worn(0.20, 0.55, grain=0.12, edge=1.16, extra=damp)


# ------------------------------------------------------------ the barrel

DRUM = [(0.268, 0.0), (0.284, 0.018), (0.288, 0.05), (0.288, 0.160), (0.288, 0.275), (0.300, 0.290), (0.300, 0.318), (0.288, 0.333), (0.288, 0.460), (0.288, 0.590), (0.300, 0.605),
        (0.300, 0.633), (0.288, 0.648), (0.287, 0.750), (0.286, 0.850), (0.274, 0.876)]
RING = [(0.274, 0.876), (0.293, 0.880), (0.296, 0.895), (0.293, 0.915), (0.270, 0.920)]
FUNNEL_IN = [(0.050, 0.925), (0.240, 0.962), (0.378, 1.080)]
FUNNEL_OUT = [(0.404, 1.092), (0.401, 1.078), (0.378, 1.066), (0.262, 0.916)]
TAP_Z = 0.125


def dented(x, y, z):
    """The rim of the funnel, bent by hand out of a sheet."""
    a, r = math.atan2(y, x), math.hypot(x, y)
    if r < 0.35:
        return x, y, z
    k = 1.0 - 0.012 * (1 + math.cos(a * 6 + 0.4))
    return x * k, y * k, z + 0.011 * math.sin(a * 3 + 0.7) * (r - 0.35) / 0.05


def rain_barrel_style():
    p, sides = buildings.Parts(), 16

    def lathe(profile, swatches):
        points = [dented(r * math.cos(TAU * k / sides), r * math.sin(TAU * k / sides), z) for r, z in profile for k in range(sides)]
        faces = [(i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k) for i in range(len(profile) - 1) for k in range(sides)]
        p.add(points, faces, [swatches[(f // sides) % len(swatches)] if len(swatches) < 4 else swatches[f // sides] for f in range(len(faces))])
    ribs = ["drum_dark" if i in (0, 5, 10) else "drum_blue" for i in range(len(DRUM) - 1)]
    lathe(DRUM, ribs)
    lathe(RING, ["ring"])
    lathe(list(reversed(FUNNEL_OUT)), ["zinc_dark"])
    lathe([FUNNEL_OUT[0], *reversed(FUNNEL_IN)], ["zinc"])
    p.add([(0.052 * math.cos(TAU * k / 8), 0.052 * math.sin(TAU * k / 8), 0.926) for k in range(8)], [tuple(range(8))], "flashing")
    p.cylinder((0, -0.28, TAP_Z), (0, -0.345, TAP_Z), 0.014, "tap", 6)
    p.cylinder((0, -0.332, TAP_Z + 0.03), (0, -0.332, TAP_Z - 0.035), 0.012, "tap", 6)
    p.box((0, -0.332, TAP_Z + 0.037), (0.062, 0.014, 0.010), "tap")
    return p


def rain_barrel_real():
    p = Piece("rain_barrel")
    blue, zinc, brass = (0.040, 0.165, 0.46), (0.80, 0.80, 0.77), (0.60, 0.40, 0.14)
    sides = 20
    p.round.lathe((0, 0, 0), DRUM, AGED, blue, sides=sides, caps="")
    p.round.lathe((0, 0, 0), RING, "rust_metal", (0.62, 0.42, 0.32), sides=sides, caps="")
    start = p.round.mark()
    p.round.lathe((0, 0, 0), list(reversed(FUNNEL_OUT)), "rust_metal", mul(zinc, grey(0.75)), sides=sides, caps="")
    p.round.lathe((0, 0, 0), [FUNNEL_OUT[0], *reversed(FUNNEL_IN)], "rust_metal", zinc, sides=sides, caps="", colors=[zinc, zinc, mul(zinc, grey(0.72))])
    for index in range(start, len(p.round.vertices)):
        p.round.vertices[index] = dented(*p.round.vertices[index])
    p.round.lathe((0, 0, 0.926), [(0.052, 0), (0.0, -0.004)], "plastic", (0.02, 0.02, 0.02), sides=8, caps="")
    p.round.cyl((0, -0.284, TAP_Z), (0, -0.294, TAP_Z), 0.024, "enamel", mul(brass, grey(0.8)), sides=8, caps="t")
    p.round.cyl((0, -0.290, TAP_Z), (0, -0.345, TAP_Z), 0.011, "enamel", brass, sides=8, caps="t")
    p.round.cyl((0, -0.332, TAP_Z + 0.034), (0, -0.332, TAP_Z - 0.040), 0.011, "enamel", brass, sides=8)
    p.fine.box((0, -0.332, TAP_Z + 0.040), (0.066, 0.015, 0.010), "enamel", mul(brass, grey(1.1)))

    def used(point, _normal, key, color):
        """Mud from below, pale scuffs and runs of rust under the ring on the plastic."""
        a = math.atan2(point.y, point.x)
        if key == AGED:
            color = mix(color, (0.13, 0.23, 0.38), 1.2 * max(0.0, vnoise(a * 5 + 20, point.z * 11, 5) - 0.5))
            color = mix(color, (0.13, 0.08, 0.05), 2.4 * max(0.0, vnoise(a * 9 + 40, point.z * 1.5, 8) - 0.5) * max(0.0, point.z - 0.35))
            color = mix(color, (0.13, 0.10, 0.07), 0.9 * max(0.0, 1.0 - point.z / (0.10 + 0.22 * vnoise(a * 6 + 9, 1.0, 3))))
        elif key == "rust_metal" and point.z > 0.921:
            color = mix(color, (0.42, 0.24, 0.15), max(0.0, vnoise(a * 4 + 11, point.z * 22, 2) - 0.5) * 1.5)
        return color
    return p, worn(0.1, 0.2, grain=0.10, edge=1.0, extra=used)


def piece(name, in_style, in_real, limit):
    common.reset_scene()
    obj = buildings.mesh_object(name, in_style(), buildings.palette_material())
    style.polish_mesh(obj)
    style.export_asset(name, [obj], common.STYLE_A)
    common.reset_scene()
    p, age = in_real()
    print("[garden]", common.export(p.build(name, age), name, limit))
    for path in (common.STYLE_A / (name + ".glb"), common.ENV / (name + ".glb")):
        check(path, limit, textured=False)


# ------------------------------------------------------------ painting

def srgb(code):
    return np.array(ci.rgb(code)[:3])


def cloud(x, y, size, seed=0, octaves=3):
    """Smooth noise in 0..1; `size` = metres from one blotch to the next."""
    total = weight = 0.0
    for octave in range(octaves):
        px, py = x * 2 ** octave / size + seed * 3.7, y * 2 ** octave / size + seed * 1.3
        ix, iy = np.floor(px), np.floor(py)
        fx, fy = px - ix, py - iy
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)

        def at(dx, dy):
            v = np.sin((ix + dx) * 127.1 + (iy + dy) * 311.7 + octave * 19.3) * 43758.5453
            return v - np.floor(v)
        total = total + ((at(0, 0) * (1 - fx) + at(1, 0) * fx) * (1 - fy) + (at(0, 1) * (1 - fx) + at(1, 1) * fx) * fy) * 0.5 ** octave
        weight += 0.5 ** octave
    return total / weight


def blend(a, b, t):
    return a + (b - a) * np.clip(t, 0, 1)[..., None]


def line(distance, width):
    return np.exp(-(distance / width) ** 2)


# dark, middle, light, rib and stalk
LEAVES = {"lettuce": ("6f9439", "a0bd55", "cbd883", "e6ebc4", "d9e1b0"), "radish": ("3d6528", "5c8738", "83a553", "c3d09b", "b3c584"),
          "potato": ("2f4d24", "44672f", "62863f", "88a465", "6d8a4c"), "tomato": ("3a5c2b", "527a38", "76984f", "99b071", "7d9a58"),
          "strawberry": ("34582a", "4b7532", "6d9346", "9db573", "a0935f"), "spinach": ("27491f", "3b6a2b", "5a8a3d", "8fae62", "9db874"),
          "carrot": ("3f6b2c", "5a8c3a", "7dab54", "9dbf72", "8fb163"), "bean": ("46692c", "668a3a", "8fae56", "b3c67e", "8a9c58"),
          "cabbage": ("638d6c", "8ab083", "b4cf9f", "e6edd4", "d3e0be"), "chili": ("2c5526", "41752f", "62944a", "8fb06a", "6f9450"),
          "corn": ("35602a", "4f8036", "76a04e", "cfdca0", "86a85c"), "pumpkin": ("35592a", "4d7837", "6f964e", "b7c98f", "7f9c58")}


def leaf_paint(look, rng, leaflets, rib=0.0012, veins=6.0, slope=1.1, old=0.0, foot=0.78, quilt=0.0007):
    """Paints one flat leaf: its leaflets are (foot x, foot y, way, length, half width), the rest is stalk."""
    dark, middle, light, pale, stalk = (srgb(c) for c in LEAVES[look])
    seed, tone, warm = rng.randrange(900), rng.uniform(0.84, 1.14), rng.uniform(-0.05, 0.07)

    def paint(x, y):
        nearest, s, t, half = np.full(x.shape, 9.0), np.zeros(x.shape), np.zeros(x.shape), np.ones(x.shape)
        for fx, fy, way, long, wide in leaflets:
            dx, dy = x - fx, y - fy
            a = (dx * math.sin(way) + dy * math.cos(way)) / long
            b = (dx * math.cos(way) - dy * math.sin(way)) / wide
            far = np.maximum(np.abs(b), np.abs(a - 0.5) * 2)
            near = far < nearest
            nearest, s, t, half = (np.where(near, new, was) for new, was in ((far, nearest), (a, s), (b, t), (wide, half)))
        big, small = cloud(x, y, 0.03, seed), cloud(x, y, 0.005, seed + 1)
        phase = s * veins - np.abs(t) * slope + 0.5 * (big - 0.5)
        side = line(phase - np.round(phase), 0.11) * np.clip(1.15 - np.abs(t), 0, 1)
        main = line(t * half, rib * (1.45 - np.clip(s, 0, 1)))
        puff = 0.5 - 0.5 * np.cos(phase * TAU)
        color = blend(dark, middle, 0.15 + 1.3 * big)
        color = blend(color, light, 0.16 * puff + 0.9 * (small - 0.42) + 0.40 * (np.abs(t) ** 2))
        color = color * (foot + (1 - foot) * np.clip(s * 2.2, 0, 1))[..., None]
        color = blend(color, pale, 0.24 * side)
        color = blend(color, pale, 0.70 * main)
        color = blend(color, srgb("b39a46"), old * np.clip(1.6 * (np.abs(t) ** 2 + 0.6 * s) + 2.0 * (big - 0.8), 0, 1))
        color = blend(color, srgb("7a5a33"), 2.5 * old * np.clip(np.abs(t) + big - 1.25, 0, 1))
        bare = (nearest > 1.06) & (np.abs(x) < 0.005)  # the rest beside a leaflet keeps its green: it bleeds in from afar
        color = blend(color, stalk, bare * 1.0)
        height = quilt * puff + 0.0006 * small - 0.0007 * side + 0.0010 * main
        return color * tone * np.array((1 + warm, 1.0, 1 - warm)), np.where(bare, 0.0, height), 0.50 + 0.22 * small
    return paint


def plain_paint(colors, rng, size=0.02, stretch=1.0, rough=0.75, bump=0.0006):
    """Blotches between two or three colours; `stretch` > 1 = grain along the piece."""
    colors, seed = [srgb(c) for c in colors], rng.randrange(900)

    def paint(x, y):
        n = np.clip(cloud(x, y / stretch, size, seed, 4) * 1.5 - 0.25, 0, 1)
        color = blend(colors[0], colors[1], n * 2) if len(colors) > 2 else blend(colors[0], colors[1], n)
        if len(colors) > 2:
            color = blend(color, colors[2], n * 2 - 1)
        return color, bump * n, np.full(x.shape, rough)
    return paint


def tomato_paint(rng, around, high, ripe=1.0):
    seed, tone = rng.randrange(900), rng.uniform(0.88, 1.10)

    def paint(x, y):
        up, a = y / high, x / around * TAU
        color = blend(srgb("a81f14"), srgb("cf3a1f"), cloud(x, y, 0.03, seed) * 1.4 - 0.2)
        color = blend(color, srgb("d9772f"), (up - 0.70) * 1.3 + (1 - ripe) * 1.5)
        color = blend(color, srgb("8f9c3e"), (up - 0.5 - ripe * 0.55) * 3)
        star = up > 0.94 - 0.15 * np.maximum(0, np.cos(a * 2.5)) ** 2 * np.abs(np.cos(a * 2.5))
        color = blend(color * tone, srgb("4f7132"), star * 1.0)
        return color, 0.0008 * star + 0.0001 * cloud(x, y, 0.004, seed), np.where(star, 0.7, 0.24)
    return paint


def berry_paint(rng, around, high, width):
    """`width(up)` = how wide the berry is there, 1 at its widest."""
    seed, tone, rows = rng.randrange(900), rng.uniform(0.85, 1.08), 10

    def paint(x, y):
        up, a = np.clip(y / high, 0, 1), x / around * TAU
        color = blend(srgb("9c1216"), srgb("c8242a"), cloud(x, y, 0.016, seed) * 1.5 - 0.25)
        color = blend(color, srgb("e08a6a"), (up - 0.80) * 2.2)
        row = np.round(up * rows)
        step = TAU / 13
        turn = a / step + 0.5 * (row % 2)
        seeds = np.hypot((turn - np.round(turn)) * step * around / TAU * np.maximum(width(up), 0.2), (up - row / rows) * high)
        color = blend(color * tone, srgb("d3a552"), line(seeds, 0.00075) * (up < 0.86))
        star = up > 0.93 - 0.17 * np.abs(np.cos(a * 3))
        color = blend(color, srgb("52793a"), star * 1.0)
        return color, -0.0007 * line(seeds, 0.0017) * (up < 0.86) + 0.0005 * star, np.where(star, 0.65, 0.30)
    return paint


def root_paint(rng, high, green=0.55):
    """A Korean radish from its tail (or the soil) up to its green shoulder."""
    seed = rng.randrange(900)

    def paint(x, y):
        up = y / high
        rings = cloud(x * 0.15, y, 0.004, seed)
        color = blend(srgb("ddd6c2"), srgb("f0ebdd"), cloud(x, y, 0.02, seed) * 1.3)
        color = blend(color, srgb("9fb567"), (up - green) * 3.2 + 0.5 * (cloud(x, y, 0.03, seed + 2) - 0.5))
        color = blend(color, srgb("6f9140"), (up - green - 0.28) * 4)
        color = blend(color, srgb("b3a68a"), 0.35 * (rings > 0.68))
        dirt = np.clip(1.6 * (cloud(x, y, 0.018, seed + 5) - 0.52) + 0.9 * (0.36 - up), 0, 0.85)
        return blend(color, srgb("6b5138"), dirt), 0.0004 * rings, 0.42 + 0.4 * dirt
    return paint


def tuber_paint(rng):
    seed = rng.randrange(900)
    eyes = [(rng.uniform(0, 0.2), rng.uniform(0.01, 0.10)) for _i in range(9)]

    def paint(x, y):
        color = blend(srgb("b08a52"), srgb("d6b47a"), cloud(x, y, 0.02, seed, 4) * 1.6 - 0.3)
        height = 0.0008 * cloud(x, y, 0.006, seed)
        for ex, ey in eyes:
            spot = line(np.hypot((x - ex) * 0.7, y - ey), 0.0035)
            color, height = blend(color, srgb("7b5a36"), 0.7 * spot), height - 0.0016 * spot
        dirt = np.clip(2.4 * (cloud(x, y, 0.025, seed + 7) - 0.56), 0, 0.7)
        return blend(color, srgb("5f4934"), dirt), height, np.full(x.shape, 0.8)
    return paint


def carrot_paint(rng, high):
    """A carrot from its tail up to the green shoulder."""
    seed = rng.randrange(900)

    def paint(x, y):
        up = y / high
        rings = cloud(x * 0.12, y, 0.003, seed)
        color = blend(srgb("d4601c"), srgb("ee8a34"), cloud(x, y, 0.02, seed) * 1.5 - 0.2)
        color = blend(color, srgb("a8481a"), 0.55 * (rings > 0.70))
        color = blend(color, srgb("7d7a35"), (up - 0.93) * 11)
        dirt = np.clip(1.8 * (cloud(x, y, 0.016, seed + 5) - 0.56), 0, 0.7)
        return blend(color, srgb("6b4b32"), dirt), -0.0005 * (rings > 0.70), 0.48 + 0.35 * dirt
    return paint


def cabbage_paint(rng, around, high, count=5):
    """A closed head: leaves that lie over each other, each with its ribs."""
    seed, turns = rng.randrange(900), [TAU * k / count + rng.uniform(-0.25, 0.25) for k in range(count)]
    tops = [rng.uniform(0.80, 1.02) for _k in range(count)]

    def paint(x, y):
        color, height = blend(srgb("c2d3a0"), srgb("e0e9c6"), cloud(x, y, 0.03, seed)), np.zeros(x.shape)
        s = y / high
        for index, (turn, top) in enumerate(zip(turns, tops)):
            a = (x / around * TAU - turn + math.pi) % TAU - math.pi
            t = a / (1.25 * np.sqrt(np.clip(1 - (s / top) ** 3, 1e-4, 1)) + 1e-6)
            inside = (np.abs(t) < 1) & (s < top)
            big = cloud(x, y, 0.035, seed + index)
            phase = s * 6.0 - np.abs(t) * 2.2 + 0.5 * (big - 0.5)
            side = line(phase - np.round(phase), 0.09) * np.clip(1.1 - np.abs(t), 0, 1)
            main = line(a * around / TAU, 0.0030 * (1.5 - np.clip(s, 0, 1)))
            leaf = blend(srgb("8fb07c"), srgb("c0d49c"), 0.15 + 1.1 * big)
            leaf = blend(leaf, srgb("edf1da"), 0.45 * side + 0.85 * main + 0.5 * line(1 - np.abs(t), 0.05))
            color = np.where(inside[..., None], leaf * rng_tone(seed, index), color)
            height = np.where(inside, 0.0010 * main + 0.0005 * side + 0.0016 * (1 - np.abs(t) ** 8), height)
        return color, height, 0.42 + 0.15 * cloud(x, y, 0.01, seed)
    return paint


def rng_tone(seed, index):
    return 0.92 + 0.14 * hsh(seed, index, 3)


def chili_paint(rng, high, ripe=1.0):
    seed, tone = rng.randrange(900), rng.uniform(0.86, 1.10)

    def paint(x, y):
        color = blend(srgb("9e120e"), srgb("cf2617"), cloud(x, y, 0.02, seed) * 1.5 - 0.2)
        color = blend(color, srgb("4c7a2b"), (1 - ripe) * 1.0 + 0.0 * y)
        cap = y < 0.05 * high
        return blend(color * tone, srgb("5b8036"), cap * 1.0), 0.0005 * cloud(x * 2, y * 0.4, 0.012, seed), np.where(cap, 0.6, 0.22)
    return paint


def pod_paint(rng, high, colors=("7d9648", "a9bd68"), lumps=3):
    seed = rng.randrange(900)

    def paint(x, y):
        bulge = 0.5 - 0.5 * np.cos(y / high * TAU * lumps)
        color = blend(srgb(colors[0]), srgb(colors[1]), 0.55 * bulge + 0.8 * (cloud(x, y, 0.01, seed) - 0.3))
        return blend(color, srgb("6d5b32"), 0.5 * (cloud(x, y, 0.006, seed + 3) > 0.74)), 0.0004 * bulge + 0.0003 * cloud(x, y, 0.0015, seed), np.full(x.shape, 0.75)
    return paint


def corn_paint(rng, around, high, husk=0.0, rows=14):
    """Rows of kernels; below `husk` (share of the length) the green leaves are still on."""
    seed = rng.randrange(900)

    def paint(x, y):
        a, b = x / around * rows, y / 0.0066
        da, db = a - np.round(a), b - np.round(b)
        edge = np.clip(np.maximum(np.abs(da), np.abs(db)) * 2, 0, 1)
        color = blend(srgb("dc9a22"), srgb("f4c94e"), 1.2 * cloud(np.round(a) * 0.01, np.round(b) * 0.01, 0.013, seed) + 0.25 - 0.3 * db)
        color = blend(color, srgb("9a6a1c"), (edge - 0.74) * 3.2)
        height = 0.0014 * (1 - edge ** 4)
        ribs = 0.5 + 0.5 * np.cos(x / around * TAU * 22 + 2 * cloud(x, y, 0.03, seed))
        green = blend(srgb("6f9445"), srgb("b9cb86"), 0.5 * ribs + 0.8 * (cloud(x, y * 0.3, 0.02, seed + 1) - 0.35))
        on = y / high < husk + 0.09 * np.cos(x / around * TAU * 3 + seed)
        return np.where(on[..., None], green, color), np.where(on, 0.0008 + 0.0004 * ribs, height), np.where(on, 0.7, 0.36)
    return paint


def gourd_paint(rng, around, high, ribs):
    seed = rng.randrange(900)

    def paint(x, y):
        up, fold = y / high, 0.5 + 0.5 * np.cos(x / around * TAU * ribs)
        color = blend(srgb("b8642a"), srgb("df9646"), 0.55 * fold + 0.9 * (cloud(x, y, 0.05, seed) - 0.3))
        color = blend(color, srgb("ecc48a"), 0.35 * (cloud(x, y, 0.007, seed + 2) > 0.70))
        color = blend(color, srgb("7f8245"), 0.8 * np.clip((up - 0.82) * 6, 0, 1) * cloud(x, y, 0.03, seed + 4) + 0.35 * np.clip((0.12 - up) * 8, 0, 1))
        return color * (0.74 + 0.26 * fold)[..., None], 0.0004 * cloud(x, y, 0.004, seed), 0.46 + 0.16 * cloud(x, y, 0.02, seed)
    return paint


def ear_paint(rng, high, colors=("a67c35", "d2ad5d", "ead193"), rows=9):
    """An ear of wheat: grains that lie like tiles."""
    dark, middle, light = (srgb(c) for c in colors)
    seed = rng.randrange(900)

    def paint(x, y):
        phase = y / high * rows + np.abs(((x / 0.0125) % 1) - 0.5) * 1.1
        part = phase - np.floor(phase)
        color = blend(blend(dark, middle, part * 2.2), light, (part - 0.45) * 1.5 + 0.3 * (cloud(x, y, 0.006, seed) - 0.5))
        return color, 0.0012 * part, np.full(x.shape, 0.7)
    return paint


def flower_paint(petal, petals, eye, radius):
    def paint(x, y):
        r, a = np.hypot(x, y) / radius, np.arctan2(y, x)
        fold = np.abs(np.cos(a * petals / 2))
        color = blend(srgb(petal) * 0.72, srgb(petal), fold * 1.4)
        return blend(color, srgb(eye), (0.34 - r) * 12), 0.0006 * fold + 0.001 * (r < 0.3), np.full(x.shape, 0.6)
    return paint


# ------------------------------------------------------------ the plants

def bent(at, way, rise, droop, length, roll=0.0, power=1.4):
    """Where the points (across, along, above) of a flat leaf go: it leaves `at` towards `way`,
    climbs at `rise` and has bent down by `droop` at its tip (radians)."""
    out, up, steps = Vector((math.cos(way), math.sin(way), 0)), Vector((0, 0, 1)), 24
    side, place, spots = Vector((math.sin(way), -math.cos(way), 0)), Vector(at), []
    for i in range(steps + 1):
        angle = rise - droop * (i / steps) ** power
        top = up * math.cos(angle) - out * math.sin(angle)
        spots.append((place.copy(), side * math.cos(roll) + top * math.sin(roll), top * math.cos(roll) - side * math.sin(roll)))
        place += (out * math.cos(angle) + up * math.sin(angle)) * length / steps

    def where(x, y, z):
        k = min(max(y / length, 0.0), 1.0) * steps
        i = min(int(k), steps - 1)
        middle, across, above = (a.lerp(b, k - i) for a, b in zip(spots[i], spots[i + 1]))
        return middle + across * x + above * z
    return where


class Plant:
    """Surfaces, each with an island of its own in the texture."""

    def __init__(self):
        self.pieces = []

    def add(self, points, faces, uvs, paint, density=1.0):
        """uvs: a list of places in metres for every face."""
        flat = np.array([corner[:2] for face in uvs for corner in face])
        low = flat.min(axis=0)
        self.pieces.append(SimpleNamespace(points=points, faces=faces, uvs=uvs, origin=low, size=flat.max(axis=0) - low, paint=paint, density=density))

    def leaf(self, where, flat, faces, paint, density=1.0):
        self.add([where(*p) for p in flat], faces, [[flat[i] for i in face] for face in faces], paint, density)

    def orb(self, at, turn, profile, sides, paint, density=1.0):
        """A closed body of revolution; paint sees (around, along) in metres."""
        wide, points, faces, uvs, rings, run = max(r for r, _z in profile) * TAU, [], [], [], [], 0.0
        for i, (r, z) in enumerate(profile):
            run += math.dist(profile[i - 1], (r, z)) if i else 0.0
            count = sides if r > 1e-6 else 1
            rings.append((len(points), count, run))
            points += [Vector(at) + turn @ Vector((r * math.cos(TAU * k / sides), r * math.sin(TAU * k / sides), z)) for k in range(count)]
        for (a, na, ra), (b, nb, rb) in zip(rings, rings[1:]):
            for k in range(sides):
                left, right, n = wide * k / sides, wide * (k + 1) / sides, (k + 1) % sides
                corners = [(a + k, (left, ra)), (a + n, (right, ra)), (b + n, (right, rb)), (b + k, (left, rb))]
                if na == 1:
                    corners = [(a, ((left + right) / 2, ra)), corners[2], corners[3]]
                elif nb == 1:
                    corners = [corners[0], corners[1], (b, ((left + right) / 2, rb))]
                faces.append(tuple(i for i, _uv in corners))
                uvs.append([uv for _i, uv in corners])
        self.add(points, faces, uvs, paint, density)

    def stem(self, line_points, radius, sides, paint, density=0.7):
        """An open tube that gets thinner."""
        count = len(line_points)
        rows = [(p, *(radius * (1 - 0.45 * i / (count - 1)),) * 2) for i, p in enumerate(line_points)]
        points, faces, places = ci.bar(rows, sides, Vector((0.94, 0.34, 0)))
        step = math.dist(line_points[0], line_points[-1]) / (count - 1)
        uvs = [[(k * TAU * radius / sides, i * step) for i, k in place] for place in places]
        self.add(points[:-2], faces[:-2 * sides], uvs[:-2 * sides], paint, density)


def along(shape, s):
    return float(np.interp(s, [a for a, _w in shape], [w for _a, w in shape]))


def broad(length, half, shape, rows, columns, cup=0.25):
    """A plain leaf in one piece: (points, faces, leaflets)."""
    points = []
    for i in range(rows + 1):
        s = i / rows
        for k in range(columns + 1):
            t = 2 * k / columns - 1
            w = half * along(shape, s)
            points.append((w * t, length * s * (1 - 0.13 * s * t * t), cup * w * t * t))
    faces = [(i * (columns + 1) + k, i * (columns + 1) + k + 1, (i + 1) * (columns + 1) + k + 1, (i + 1) * (columns + 1) + k) for i in range(rows) for k in range(columns)]
    return points, faces, [(0, 0, 0, length, half)]


def frilled(rng, length, half, shape, ruffle, fine=1, cup=0.2):
    """A leaf whose rim is longer than the leaf, so it waves: three lines on each side (rib,
    halfway, rim), the rim with the most points."""
    outline = [(half * w, length * s) for s, w in shape]
    run = [0.0]
    for a, b in zip(outline, outline[1:]):
        run.append(run[-1] + math.dist(a, b))

    def sample(count, across, up):
        """Points along one half of the outline, from the foot to the tip."""
        return [(across * float(np.interp(k / count * run[-1], run, [x for x, _y in outline])), up * float(np.interp(k / count * run[-1], run, [y for _x, y in outline]))) for k in range(count + 1)]
    few, many = 3 * fine, 8 * fine
    points, faces = [(0, 0.86 * length * k / few, 0) for k in range(few + 1)], []
    points.append((0, length, ruffle * rng.uniform(-0.6, 0.6)))
    rib, tip = list(range(few + 1)), few + 1
    for side in (-1, 1):
        phase, waves, lines = rng.uniform(0, TAU), rng.uniform(1.9, 2.5), [rib]
        for count, across, up, depth, end in ((few, 0.55, 0.86, 0.25, few), (many, 1.0, 1.0, 1.0, tip)):
            base, row = len(points), []
            for k, (x, y) in enumerate(sample(count, across, up)[:-1]):
                wave = ruffle * depth * math.sin(phase + k / count * waves * TAU) * min(1.0, 0.35 + 1.6 * k / count)
                points.append((side * (x + 0.35 * wave), y, cup * x * x / half + wave))
                row.append(base + k)
            lines.append([*row, end])
        for inner, outer in zip(lines, lines[1:]):  # sew two lines together
            i = j = 0
            while i < len(inner) - 1 or j < len(outer) - 1:
                step = j < len(outer) - 1 and (i == len(inner) - 1 or (j + 1) / (len(outer) - 1) <= (i + 1) / (len(inner) - 1))
                face = (inner[i], outer[j], outer[j + 1]) if step else (inner[i], outer[j], inner[i + 1])
                i, j = (i, j + 1) if step else (i + 1, j)
                if len(set(face)) == 3:
                    faces.append(face if side > 0 else face[::-1])
    return points, faces, [(0, 0, 0, length, half)]


def lobed(rng, length, half, pairs, stalk=0.007):
    """A long leaf with blunt lobes along its rib and a broad one at its end."""
    points, faces = [(-stalk, 0, 0), (stalk, 0, 0)], []
    first, last = 0.16 * length, 0.66 * length
    rib = [(0, first + (last - first) * i / pairs, -0.004) for i in range(pairs + 1)]
    points += rib
    faces.append((0, 1, 2))
    for i in range(pairs):
        low, high, step = 2 + i, 3 + i, (last - first) / pairs
        for side in (-1, 1):
            w = half * (0.50 + 0.42 * i / pairs) * rng.uniform(0.85, 1.15)
            y, lift = rib[i][1], rng.uniform(-0.006, 0.010)
            base = len(points)
            points += [(side * w, y + step * 0.62, lift), (side * w * 0.86, y + step * 1.16, lift + 0.004)]
            faces.append((low, base, base + 1, high) if side > 0 else (low, high, base + 1, base))
    base, end = len(points), length - last
    for s, w in ((0.26, 0.84), (0.58, 1.0), (0.86, 0.66)):
        wave = rng.uniform(-0.009, 0.009)
        points += [(-half * w, last + end * s, 0.010 + wave), (0, last + end * (s + 0.06), -0.004), (half * w, last + end * s, 0.010 - wave)]
    points.append((0, length, -0.004))
    root = 2 + pairs
    faces += [(root, base + 1, base), (root, base + 2, base + 1), (base, base + 1, base + 4, base + 3), (base + 1, base + 2, base + 5, base + 4),
              (base + 3, base + 4, base + 7, base + 6), (base + 4, base + 5, base + 8, base + 7), (base + 6, base + 7, base + 9), (base + 7, base + 8, base + 9)]
    return points, faces, [(0, 0, 0, length, half)]


def pinnate(rng, length, pairs, long, half, first=0.4, lean=1.0, fold=0.35, sag=0.10, blunt=0.0, stalk=0.0022, end=1.25):
    """A leaf of leaflets: `pairs` along its stalk and a bigger one at the end."""
    last = length - long * end
    points = [(x, y, 0) for y in (0, last * 0.5, last) for x in (-stalk, stalk)]
    faces = [(0, 1, 3, 2), (2, 3, 5, 4)]
    leaflets = [(0, last, 0, long * end, half * end)]
    for i in range(pairs):
        y, size = last * (first + (1 - first) * i / max(pairs - 1, 1)) if pairs > 1 else last, rng.uniform(0.88, 1.08) * (1 if pairs < 2 else 0.78 + 0.22 * i / (pairs - 1))
        leaflets += [(side * stalk * 0.5, y + rng.uniform(-0.05, 0.05) * long, side * lean * rng.uniform(0.92, 1.08), long * size, half * size) for side in (-1, 1)]
    for index, (fx, fy, way, long_, wide) in enumerate(leaflets):
        base, drop = len(points), 0 if index == 0 else sag * rng.uniform(0.5, 1.5)
        rim = ((0, 0), (blunt, 1.0), (0.78, blunt + 0.42), (1, 0), (0.78, -blunt - 0.42), (blunt, -1.0)) if blunt else ((0, 0), (0.28, 1.0), (0.66, 0.60), (1, 0), (0.66, -0.60), (0.28, -1.0))
        if 0 < index <= 2 * (pairs - 1):  # the small ones near the stem
            rim = ((0, 0), (0.42, 0.95), (1, 0), (0.42, -0.95))
        twist = rng.uniform(-0.25, 0.25)
        for a, b in (*rim, (0.5, 0)):
            lift = fold * wide * (abs(b) - 0.3) - drop * long_ * a * a * 2 + twist * wide * b
            points.append((fx + math.sin(way) * a * long_ + math.cos(way) * b * wide, fy + math.cos(way) * a * long_ - math.sin(way) * b * wide, lift))
        faces += [(base + k, base + (k + 1) % len(rim), base + len(rim)) for k in range(len(rim))]
    return points, faces, leaflets


LETTUCE = [(0, 0.26), (0.25, 0.48), (0.5, 0.84), (0.74, 1.0), (0.92, 0.74), (1, 0)]


def lettuce(rng, grown, fine=1):
    """A loose head: leaves that open outwards around a heart. fine = 2: the picked one."""
    p = Plant()
    size = (0.34, 0.66, 1.0)[grown]
    # leaves, length, half width, rise, droop, frilled
    rings = (((3, 0.15, 0.050, 0.60, 0.5, False), (2, 0.14, 0.042, 1.1, 0.4, False)),
             ((5, 0.150, 0.058, 0.62, 0.75, True), (3, 0.155, 0.052, 1.05, 0.5, True), (2, 0.14, 0.042, 1.40, -0.2, False)),
             ((5, 0.156, 0.066, 0.66, 0.80, True), (4, 0.176, 0.062, 1.02, 0.55, True), (3, 0.178, 0.048, 1.34, -0.15, False)))[grown]
    turn = rng.uniform(0, TAU)
    for number, (count, length, half, rise, droop, frill) in enumerate(rings):
        for k in range(count * fine if number < 2 else count + fine - 1):
            way = turn + number * 0.6 + TAU * (k + rng.uniform(-0.13, 0.13)) / (count * fine if number < 2 else count + fine - 1)
            long, wide = length * size * rng.uniform(0.90, 1.06), half * size * rng.uniform(0.92, 1.08)
            flat, faces, leaflets = frilled(rng, long, wide, LETTUCE, 0.0125 * size, fine) if frill else broad(long, wide, LETTUCE[:-2] + [(1, 0.7)], 3 * fine, 2 * fine)
            foot = (0.012 * size * math.cos(way), 0.012 * size * math.sin(way), -0.006 if fine == 1 else 0.006)
            old = 0.5 if number == 0 and grown == 2 and fine == 1 and rng.random() < 0.3 else 0.0
            p.leaf(bent(foot, way, rise + 0.22 * (fine - 1) + rng.uniform(-0.10, 0.10), droop * rng.uniform(0.85, 1.15), long, rng.uniform(-0.15, 0.15)), flat, faces,
                   leaf_paint("lettuce", rng, leaflets, 0.0042 * size, 5.0, 1.3, old, 1.12, 0.0016 * size))
    return p


def radish(rng, grown):
    p = Plant()
    if grown == 2:
        high = rng.uniform(0.068, 0.086)
        wide = rng.uniform(0.043, 0.049)
        profile = [(wide * 0.96, -0.035), (wide, high * 0.45), (wide * 0.80, high * 0.86), (wide * 0.36, high), (0.0, high + 0.001)]
        p.orb((0, 0, 0), Matrix.Rotation(rng.uniform(-0.12, 0.12), 3, "X"), profile, 8, root_paint(rng, high + 0.05, 0.50))
    else:
        high = -0.010
    count, length, half, pairs = ((3, 0.085, 0.019, 1), (7, 0.235, 0.034, 3), (8, 0.338, 0.043, 4))[grown]
    turn = rng.uniform(0, TAU)
    for k in range(count):
        way = turn + k * 2.4 + rng.uniform(-0.2, 0.2)
        inner = k / count
        long = length * rng.uniform(0.86, 1.05)
        flat, faces, leaflets = lobed(rng, long, half * rng.uniform(0.9, 1.1), pairs, (0.0022, 0.0045, 0.006)[grown])
        foot = 0.016 * (1 - inner * 0.6) * (0.3, 0.7, 1.0)[grown]
        p.leaf(bent((foot * math.cos(way), foot * math.sin(way), high - 0.004), way, (1.0, 1.12, 1.24)[grown] + 0.24 * inner + rng.uniform(-0.04, 0.04), (1.1, 1.0, 0.86)[grown] - 0.25 * inner, long, rng.uniform(-0.25, 0.25)),
               flat, faces, leaf_paint("radish", rng, leaflets, (0.0012, 0.0022, 0.0030)[grown], 9.0, 0.9, 0.35 if grown == 2 and k == 0 else 0.0, 0.95))
    if grown == 0:  # the two round seed leaves
        for side in (0, math.pi):
            flat, faces, leaflets = broad(0.040, 0.016, [(0, 0.1), (0.4, 0.25), (0.75, 1.0), (1, 0.75)], 3, 2, 0.3)
            p.leaf(bent((0, 0, -0.003), turn + 1.2 + side, 0.8, 0.9, 0.040), flat, faces, leaf_paint("radish", rng, leaflets, 0.001, 3.0))
    return p


def flower(p, rng, at, radius, petals, petal, eye, up):
    """A star of petals around its eye, facing `up`."""
    turn, points = Vector((0, 0, 1)).rotation_difference(Vector(up)).to_matrix(), [(0, 0, 0)]
    for k in range(petals * 2):
        r, a = radius * (1.0 if k % 2 == 0 else 0.62), TAU * k / (petals * 2)
        points.append((r * math.cos(a), r * math.sin(a), radius * (0.30 if k % 2 == 0 else 0.10)))
    faces = [(0, 1 + k, 1 + (k + 1) % (petals * 2)) for k in range(petals * 2)]
    p.leaf(lambda x, y, z: Vector(at) + turn @ Vector((x, y, z)), points, faces, flower_paint(petal, petals, eye, radius), 1.5)


def potato(rng, grown):
    """A bush: stems that lean outwards, leaves of round dark leaflets."""
    p = Plant()
    stems, leaves, high, spread, length, long, half = ((2, 3, 0.07, 0.03, 0.085, 0.034, 0.013), (5, 4, 0.20, 0.09, 0.165, 0.062, 0.028), (5, 4, 0.345, 0.125, 0.205, 0.078, 0.036))[grown]
    turn = rng.uniform(0, TAU)
    for s in range(stems):
        lean = turn + TAU * (s + rng.uniform(-0.15, 0.15)) / stems
        tall = high * rng.uniform(0.88, 1.08)

        def on_stem(t, lean=lean, tall=tall):
            r = spread * t ** 1.3
            return Vector((r * math.cos(lean), r * math.sin(lean), -0.02 + (tall + 0.02) * t))
        p.stem([on_stem(t) for t in (0, 0.5, 1)], 0.0052 if grown else 0.003, 3, plain_paint(("4f6a35", "708a4c"), rng))
        for k in range(leaves):
            t = (k + 1) / leaves
            way = lean + (k * 2.5 if k < leaves - 1 else 0) + rng.uniform(-0.35, 0.35)
            size = rng.uniform(0.86, 1.05) * (0.80 + 0.20 * math.sin(t * math.pi))
            flat, faces, leaflets = pinnate(rng, length * size, 2 if grown else 1, long * size, half * size, 0.40, 1.05, -0.26, 0.10, 0.34)
            p.leaf(bent(on_stem(0.25 + 0.75 * t), way, 0.55 + 0.35 * t + rng.uniform(-0.12, 0.12), 1.15, length * size, rng.uniform(-0.25, 0.25)), flat, faces,
                   leaf_paint("potato", rng, leaflets, 0.0010, 5.0, 0.9, 0.30 if grown == 2 and k == 0 else 0.0, 0.80, 0.0006))
        if grown == 2 and s == 0:
            top = on_stem(1.0) + Vector((0, 0, 0.060))
            p.stem([on_stem(1.0), top], 0.0022, 3, plain_paint(("4f6a35", "708a4c"), rng))
            for k in range(3):
                a = TAU * k / 3 + s
                flower(p, rng, top + Vector((0.016 * math.cos(a), 0.016 * math.sin(a), 0.004 * k)), 0.019, 5, "ddd2ec", "d9a72c", (0.5 * math.cos(a), 0.5 * math.sin(a), 1))
    return p


def tuber(rng, size=1.0, sides=8):
    """A potato that the soil no longer covers."""
    p = Plant()
    long, wide = 0.052 * size, 0.034 * size
    profile = [(0, -long), (wide * 0.66, -long * 0.74), (wide, -long * 0.10), (wide * 0.82, long * 0.58), (0, long)]
    p.orb((0, 0, 0.019), Matrix.Rotation(math.pi / 2, 3, "Y"), profile, sides, tuber_paint(rng))
    return p


TOMATO = [(0, -0.90), (0.66, -0.66), (1.0, 0.02), (0.74, 0.70), (0, 0.84)]


def tomato(rng, grown):
    """A plant tied to its stake. Ripe: three clusters that hang free of the leaves."""
    p = Plant()
    tall, wood = rng.uniform(0.97, 1.01), plain_paint(("6d543c", "957a5a", "b09a7c"), rng, 0.012, 14.0, 0.85)
    for k in range(4):  # a split stake: four flat sides, a slanted head
        corners = [(0.011 * sx, 0.009 * sy) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        (ax, ay), (bx, by) = corners[k], corners[(k + 1) % 4]
        heads = [tall + 0.012 * (x > 0) for x in (ax, bx)]
        p.add([Vector((ax, ay, -0.05)), Vector((bx, by, -0.05)), Vector((bx, by, heads[1])), Vector((ax, ay, heads[0]))], [(0, 1, 2, 3)],
              [[(0, 0), (0.021, 0), (0.021, heads[1] + 0.05), (0, heads[0] + 0.05)]], wood, 0.6)
    p.add([Vector((x, y, tall + 0.012 * (x > 0))) for x, y in corners], [(0, 1, 2, 3)], [[(x, y) for x, y in corners]], wood)
    high = (0.17, 0.62, 0.98)[grown]
    turn = rng.uniform(0, TAU)

    def on_stem(t):
        a = turn + t * 5.0
        return Vector((0.019 * math.cos(a), 0.019 * math.sin(a), -0.03 + (high + 0.03) * t))
    steps = (2, 3, 4)[grown]
    p.stem([on_stem(i / steps) for i in range(steps + 1)], (0.0035, 0.0065, 0.0085)[grown], 3, plain_paint(("4c6b33", "6f8d4a", "8aa163"), rng, 0.03, 5.0))
    for z in ((), (0.25, 0.50), (0.42, 0.86))[grown]:  # string
        p.orb((0, 0, z), Matrix.Rotation(0.2, 3, "X"), [(0.030, 0), (0.030, 0.011)], 5, plain_paint(("a08a5c", "c9b585"), rng, 0.004))
    leaves, length, long, half = ((4, 0.105, 0.046, 0.0155), (9, 0.220, 0.088, 0.033), (10, 0.265, 0.106, 0.041))[grown]
    clusters = [(0.30, 0.0), (0.56, 2.2), (0.79, 4.3)] if grown == 2 else []
    for k in range(leaves):
        t = (0.45 + 0.55 * k / (leaves - 1)) if grown == 0 else 0.16 + 0.84 * k / (leaves - 1)
        way = turn + k * 2.4 + rng.uniform(-0.25, 0.25)
        for z, a in clusters:  # leave the fruit in the open
            off = (way - turn - a + math.pi) % TAU - math.pi
            if -0.10 < t * high - z < 0.16 and abs(off) < 0.75:
                way += math.copysign(0.75, off) - off
        size = rng.uniform(0.88, 1.05) * (1.0 - 0.30 * max(0.0, t - 0.6) / 0.4)
        flat, faces, leaflets = pinnate(rng, length * size, 2, long * size, half * size, 0.42, 0.95, 0.30, 0.16)
        p.leaf(bent(on_stem(t), way, 0.50 + 0.55 * t ** 3 + rng.uniform(-0.1, 0.1), 1.95, length * size, rng.uniform(-0.3, 0.3)), flat, faces,
               leaf_paint("tomato", rng, leaflets, 0.0012, 5.0, 1.0, 0.55 if grown == 2 and k < 2 else 0.0, 0.84, 0.0010))
    for number, (z, a) in enumerate(clusters):
        way, out = turn + a, rng.uniform(0.085, 0.100)
        start, end = on_stem(min(1.0, z / high + 0.05)), Vector((out * math.cos(way), out * math.sin(way), z + 0.035))
        p.stem([start, end], 0.0035, 3, plain_paint(("4c6b33", "6f8d4a"), rng))
        for k in range(3):
            r, b = rng.uniform(0.032, 0.039), way + (k - 1) * 1.15
            at = Vector((end.x + 0.040 * math.cos(b) * (k != 1) + 0.022 * math.cos(way) * (k == 1), end.y + 0.040 * math.sin(b) * (k != 1) + 0.022 * math.sin(way) * (k == 1),
                         z + (0.0, -0.046, 0.006)[k]))
            p.orb(at, Matrix.Rotation(rng.uniform(-0.3, 0.3), 3, "X") @ Matrix.Rotation(rng.uniform(0, TAU), 3, "Z"), [(x * r, y * r) for x, y in TOMATO], 7,
                  tomato_paint(rng, TAU * r, 2.55 * r, 0.45 if number == 2 and k == 2 else 1.0))
    return p


BERRY = [(0, 0), (0.66, 0.66), (0.98, 1.68), (0, 2.2)]


def berry(p, rng, at, turn, r, sides=6, profile=BERRY):
    run = [0.0]
    for a, b in zip(profile, profile[1:]):
        run.append(run[-1] + math.dist(a, b) * r)
    p.orb(at, turn, [(x * r, y * r) for x, y in profile], sides,
          berry_paint(rng, TAU * r, run[-1], lambda up: np.interp(up, [v / run[-1] for v in run], [x for x, _y in profile])), 1.3)


def thread(p, rng, middle, top):
    """The thin stalk of a berry or a flower, from the heart of the plant."""
    side = Vector((top.y, -top.x, 0)).normalized()
    stops = (Vector((0, 0, 0)), middle, top)
    p.leaf(lambda x, y, _z: stops[round(y / 0.06)] + side * x, [(-0.0018, 0, 0), (0.0018, 0, 0), (0.0018, 0.06, 0), (-0.0018, 0.06, 0), (0, 0.12, 0)], [(0, 1, 2, 3), (3, 2, 4)],
           plain_paint(("7f9152", "a08a5a"), rng))


def strawberry(rng, grown):
    p = Plant()
    count, length, long, half = ((3, 0.070, 0.030, 0.0135), (6, 0.135, 0.052, 0.024), (7, 0.165, 0.064, 0.031))[grown]
    turn = rng.uniform(0, TAU)
    for k in range(count):
        inner = k / count
        size = rng.uniform(0.92, 1.06) * (1 - 0.28 * inner)
        flat, faces, leaflets = pinnate(rng, length * size, 1, long * size, half * size, 1.0, 1.15, 0.30, 0.10, 0.42, 0.0019, 1.05)
        p.leaf(bent((0, 0, -0.004), turn + k * 2.4 + rng.uniform(-0.2, 0.2), 0.80 + 0.55 * inner + rng.uniform(-0.05, 0.05), 0.95 + 0.50 * inner, length * size, rng.uniform(-0.2, 0.2), 2.6), flat, faces,
               leaf_paint("strawberry", rng, leaflets, 0.0010, 6.0, 1.3, 0.35 if grown == 2 and k == 0 else 0.0, 0.84, 0.0011))
    if grown == 2:
        for k in range(6):
            way, out = turn + 0.5 + TAU * (k + rng.uniform(-0.2, 0.2)) / 6, rng.uniform(0.092, 0.122)
            r = rng.uniform(0.0190, 0.0225)
            top = Vector((out * math.cos(way), out * math.sin(way), rng.uniform(0.034, 0.058)))
            hang = Vector((-0.45 * math.cos(way), -0.45 * math.sin(way), 1)).normalized()  # the tip swings outwards
            turned = Vector((0, 0, 1)).rotation_difference(hang).to_matrix()
            berry(p, rng, top - hang * 2.0 * r, turned @ Matrix.Rotation(rng.uniform(0, TAU), 3, "Z"), r)
            thread(p, rng, Vector((top.x * 0.5, top.y * 0.5, top.z + 0.045)), top)
        way = turn + 1.1
        top = Vector((0.075 * math.cos(way), 0.075 * math.sin(way), 0.132))
        thread(p, rng, top * 0.55, top)
        flower(p, rng, top, 0.0170, 5, "f4f1e6", "e0b52e", (0.45 * math.cos(way), 0.45 * math.sin(way), 1))
    return p


SPADE = [(0, 0.10), (0.38, 0.09), (0.47, 0.78), (0.60, 1.0), (0.84, 0.80), (1, 0.30)]


def spinach(rng, grown):
    """A rosette of dark spade-shaped leaves on long stalks."""
    p = Plant()
    count, length, half = ((4, 0.062, 0.0135), (8, 0.125, 0.027), (11, 0.208, 0.050))[grown]
    turn = rng.uniform(0, TAU)
    for k in range(count):
        inner = k / count
        long = length * rng.uniform(0.90, 1.08) * (1 - 0.25 * inner)
        flat, faces, _leaflets = broad(long, half * rng.uniform(0.9, 1.1) * (1 - 0.2 * inner), SPADE, 5, 2, 0.28)
        wide = half * (1 - 0.2 * inner)
        p.leaf(bent((0, 0, -0.004), turn + k * 2.4 + rng.uniform(-0.2, 0.2), 0.62 + 0.70 * inner + rng.uniform(-0.06, 0.06), 0.85 - 0.3 * inner, long, rng.uniform(-0.2, 0.2), 2.0), flat, faces,
               leaf_paint("spinach", rng, [(0, 0.40 * long, 0, 0.60 * long, wide)], (0.0010, 0.0014, 0.0018)[grown], 5.0, 1.0, 0.25 if grown == 2 and k == 0 else 0.0, 0.86, 0.0013))
    return p


def carrot(rng, grown):
    """Feathery leaves; ripe: the orange shoulder looks out of the soil."""
    p = Plant()
    high = -0.008
    if grown == 2:
        high, wide = rng.uniform(0.016, 0.024), rng.uniform(0.019, 0.023)
        p.orb((0, 0, 0), Matrix(), [(wide * 0.97, -0.03), (wide, high * 0.5), (wide * 0.72, high), (0, high + 0.002)], 7, carrot_paint(rng, high + 0.045), 1.3)
    count, length, pairs, long, half = ((3, 0.070, 1, 0.026, 0.006), (5, 0.205, 3, 0.052, 0.0125), (6, 0.305, 4, 0.068, 0.0155))[grown]
    turn = rng.uniform(0, TAU)
    for k in range(count):
        inner = k / count
        size = rng.uniform(0.88, 1.06)
        flat, faces, leaflets = pinnate(rng, length * size, pairs, long * size, half * size, 0.42, 0.72, 0.45, 0.22, 0.0, 0.0016, 1.1)
        p.leaf(bent((0, 0, high - 0.002), turn + k * 2.4 + rng.uniform(-0.25, 0.25), 1.02 + 0.42 * inner + rng.uniform(-0.06, 0.06), 1.05 - 0.35 * inner, length * size, rng.uniform(-0.3, 0.3), 1.8), flat, faces,
               leaf_paint("carrot", rng, leaflets, 0.0009, 9.0, 0.5, 0.0, 0.84, 0.0012))
    return p


def pod(p, rng, at, turn, size, sides, colors=("7d9648", "a9bd68")):
    """Three beans in their shell, flat on two sides."""
    profile = [(0, 0), (0.0045, 0.005), (0.0078, 0.013), (0.0064, 0.021), (0.0082, 0.029), (0.0064, 0.037), (0.0074, 0.044), (0.0030, 0.055), (0, 0.061)]
    profile = [(r * size, z * size) for r, z in (profile if sides > 4 else [profile[i] for i in (0, 2, 3, 6, 8)])]
    p.orb(at, turn @ Matrix.Diagonal((1.0, 0.62, 1.0)), profile, sides, pod_paint(rng, 0.066 * size, colors), 1.2)


def hanging(way, out):
    """Turns an axis that points up so that it hangs, a little towards `way`."""
    return Vector((0, 0, 1)).rotation_difference(Vector((out * math.cos(way), out * math.sin(way), -1)).normalized()).to_matrix()


def bean(rng, grown):
    """A bush of leaves in threes; ripe: pods along the stems."""
    p = Plant()
    stems, leaves, high, spread, length, long, half = ((1, 3, 0.085, 0.0, 0.070, 0.034, 0.0165), (3, 5, 0.25, 0.060, 0.150, 0.060, 0.030), (3, 6, 0.37, 0.095, 0.180, 0.080, 0.044))[grown]
    turn = rng.uniform(0, TAU)
    for s in range(stems):
        lean, tall = turn + TAU * (s + rng.uniform(-0.15, 0.15)) / stems, high * rng.uniform(0.90, 1.06)

        def on_stem(t, lean=lean, tall=tall):
            r = spread * t ** 1.2
            return Vector((r * math.cos(lean), r * math.sin(lean), -0.02 + (tall + 0.02) * t))
        p.stem([on_stem(t) for t in (0, 0.5, 1)], (0.0026, 0.0042, 0.0052)[grown], 3, plain_paint(("6c7c42", "8f9a5c"), rng))
        for k in range(leaves):
            t = 0.30 + 0.70 * (k + 1) / leaves
            size = rng.uniform(0.88, 1.06) * (1.0 - 0.25 * max(0.0, t - 0.7) / 0.3)
            flat, faces, leaflets = pinnate(rng, length * size, 1, long * size, half * size, 1.0, 1.25, -0.20, 0.10, 0.30, 0.0016, 1.15)
            p.leaf(bent(on_stem(t), lean + k * 2.3 + rng.uniform(-0.3, 0.3), 0.55 + 0.35 * t, 1.25, length * size, rng.uniform(-0.25, 0.25)), flat, faces,
                   leaf_paint("bean", rng, leaflets, 0.0010, 5.0, 1.0, (0.55 if k < 2 else 0.18) if grown == 2 else 0.0, 0.84, 0.0008))
        for k in range(4 if grown == 2 else 0):
            way = lean + k * 1.9 + rng.uniform(-0.3, 0.3)
            pod(p, rng, on_stem(0.30 + 0.16 * k) + Vector((0.008 * math.cos(way), 0.008 * math.sin(way), 0)), hanging(way, rng.uniform(0.45, 0.8)) @ Matrix.Rotation(rng.uniform(0, TAU), 3, "Z"), rng.uniform(1.25, 1.45), 4)
    return p


CABBAGE = [(0, 0.34), (0.2, 0.62), (0.45, 0.96), (0.68, 1.0), (0.90, 0.66), (1, 0)]
HEAD = [(0.30, 0.0), (0.72, 0.16), (0.98, 0.62), (0.97, 1.05), (0.66, 1.50), (0.26, 1.66), (0, 1.69)]


def cabbage(rng, grown, fine=1):
    """Blue-green leaves around a head that closes. fine = 2: the picked one, without the outer leaves."""
    p = Plant()
    r = 0.088 if fine == 1 else 0.082
    # leaves, length, half width, foot, rise, droop
    rings = (((4, 0.075, 0.026, 0.004, 0.60, 0.5),),
             ((5, 0.165, 0.066, 0.008, 0.42, 0.45), (4, 0.145, 0.056, 0.006, 0.95, 0.1), (2, 0.11, 0.044, 0.004, 1.25, -0.5)),
             ((6, 0.215, 0.090, 0.030, 0.34, 0.35), (4, 0.205, 0.092, 0.040, 0.50, -1.05)))[grown]
    if fine == 2:
        rings = ((4, 0.185, 0.080, 0.036, 0.35, -1.55),)
    turn = rng.uniform(0, TAU)
    for number, (count, length, half, foot, rise, droop) in enumerate(rings):
        for k in range(count):
            way = turn + number * 0.7 + TAU * (k + rng.uniform(-0.10, 0.10)) / count
            long, wide = length * rng.uniform(0.93, 1.06), half * rng.uniform(0.94, 1.06)
            flat, faces, leaflets = frilled(rng, long, wide, CABBAGE, 0.0085 * (grown + 1) / 3, fine, 0.16) if grown else broad(long, wide, CABBAGE[:-1] + [(1, 0.5)], 3, 2, 0.2)
            p.leaf(bent((foot * math.cos(way), foot * math.sin(way), 0.002 if grown == 2 else -0.004), way, rise + rng.uniform(-0.06, 0.06), droop, long, rng.uniform(-0.1, 0.1)), flat, faces,
                   leaf_paint("cabbage", rng, leaflets, (0.0012, 0.0030, 0.0045)[grown], 5.0, 1.2, 0.35 if grown == 2 and fine == 1 and number == 0 and k == 0 else 0.0, 1.05, 0.0012))
    if grown == 2:
        profile = HEAD if fine == 1 else smooth(HEAD, 14)
        run = sum(math.dist(a, b) for a, b in zip(profile, profile[1:])) * r
        p.orb((0, 0, 0.012 if fine == 1 else 0), Matrix.Rotation(rng.uniform(0, TAU), 3, "Z"), [(a * r, b * r) for a, b in profile], 11 if fine == 1 else 26, cabbage_paint(rng, TAU * r * 0.98, run), 0.9)
    return p


LANCE = [(0, 0.10), (0.16, 0.34), (0.42, 1.0), (0.72, 0.66), (1, 0.02)]
CHILI = [(0, -0.002), (0.0070, 0.003), (0.0076, 0.034), (0.0048, 0.066), (0, 0.090)]


def chili_pod(p, rng, at, turn, size, sides, ripe=1.0, profile=CHILI):
    p.orb(at, turn, [(r * size, z * size) for r, z in profile], sides, chili_paint(rng, 0.096 * size, ripe), 1.2)


def chili(rng, grown):
    """A small bush that forks; ripe: red pods that hang."""
    p = Plant()
    high, spread, branches, leaves, length, half = ((0.085, 0.0, 1, 4, 0.046, 0.013), (0.34, 0.105, 4, 5, 0.088, 0.022), (0.53, 0.150, 4, 6, 0.118, 0.032))[grown]
    turn, wood = rng.uniform(0, TAU), plain_paint(("4f6d33", "76914e"), rng)
    fork = Vector((0, 0, high * (0.40 if grown else 0.6)))
    p.stem([Vector((0, 0, -0.02)), fork], (0.0026, 0.0055, 0.0072)[grown], 4, wood)
    for b in range(branches):
        lean, tall = turn + TAU * (b + rng.uniform(-0.15, 0.15)) / branches, high * rng.uniform(0.88, 1.06)

        def on_branch(t, lean=lean, tall=tall):
            r = spread * t ** 0.8
            return Vector((r * math.cos(lean), r * math.sin(lean), fork.z + (tall - fork.z) * t))
        if grown:
            p.stem([on_branch(t) for t in (0, 0.5, 1)], 0.0042, 3, wood)
        for k in range(leaves):
            t = (k + 1) / leaves
            long = length * rng.uniform(0.85, 1.10) * (1 - 0.22 * max(0.0, t - 0.7) / 0.3)
            wide = half * rng.uniform(0.9, 1.1)
            flat, faces, leaflets = broad(long, wide, LANCE, 3, 2, 0.30)
            p.leaf(bent(on_branch(0.12 + 0.88 * t), lean + k * 2.4 + rng.uniform(-0.3, 0.3), 0.45 + 0.45 * t, 1.25, long, rng.uniform(-0.2, 0.2)), flat, faces,
                   leaf_paint("chili", rng, leaflets, 0.0010, 6.0, 1.4, 0.0, 0.85, 0.0007))
        for k in range(3 if grown == 2 else 0):
            way, t = lean + (k - 1) * 1.5 + rng.uniform(-0.3, 0.3), (0.34, 0.66, 0.95)[k]
            at = on_branch(t) + Vector((0.016 * math.cos(way), 0.016 * math.sin(way), -0.012))
            chili_pod(p, rng, at, hanging(way, rng.uniform(0.10, 0.35)) @ Matrix.Rotation(rng.uniform(0, TAU), 3, "Z"), rng.uniform(0.95, 1.2), 5, 0.0 if b == 0 and k == 2 else 1.0)
    if grown:
        for k in range(1 + grown):
            a = turn + 1.1 + k * 2.2
            flower(p, rng, (0.07 * math.cos(a), 0.07 * math.sin(a), high * 0.86), 0.013, 5, "f2f0e4", "b9b36a", (0.7 * math.cos(a), 0.7 * math.sin(a), 0.6))
    return p


STRAW = (("5f8f3a", "86ad55"), ("6b9440", "98b65c"), ("a98443", "cfae63", "e4cc8c"))


def blade(p, rng, at, way, rise, droop, length, half, colors):
    """A narrow leaf of a grass."""
    flat, faces, _leaflets = broad(length, half, [(0, 0.8), (0.4, 1.0), (1, 0.05)], 3, 1, 0)
    p.leaf(bent(at, way, rise, droop, length, rng.uniform(-0.4, 0.4)), flat, faces, plain_paint(colors, rng, 0.012, 8.0, 0.7))


def wheat_ear(p, rng, at, turn, size, sides, profile=((0, 0), (0.0082, 0.014), (0.0078, 0.056), (0, 0.090)), awns=4):
    p.orb(at, turn, [(r * size, z * size) for r, z in profile], sides, ear_paint(rng, 0.096 * size), 1.1)
    points, faces = [], []
    for k in range(awns):
        a, z = TAU * k / awns + 0.4, (0.030 + 0.045 * (k % 2)) * size
        foot, tip = Vector((0.006 * math.cos(a), 0.006 * math.sin(a), z)), Vector((0.022 * math.cos(a), 0.022 * math.sin(a), z + 0.075 * size))
        side = Vector((-math.sin(a), math.cos(a), 0)) * 0.0011
        faces.append((len(points), len(points) + 1, len(points) + 2))
        points += [foot - side, foot + side, tip]
    p.add([Vector(at) + turn @ v for v in points], faces, [[(0, 0), (0.0022, 0), (0.0011, 0.08)] for _face in faces], plain_paint(("c9a95c", "ead79c"), rng), 0.5)


def wheat(rng, grown):
    """A tuft of straws; the bed is full of them. Ripe: golden ears that nod."""
    p = Plant()
    straws, high = ((6, 0.085), (5, 0.42), (5, 0.72))[grown]
    turn = rng.uniform(0, TAU)
    for k in range(straws):
        way, r = turn + TAU * k / straws + rng.uniform(-0.3, 0.3), rng.uniform(0.015, 0.060) if grown else rng.uniform(0.003, 0.012)
        foot = Vector((r * math.cos(way), r * math.sin(way), -0.01))
        if grown == 0:
            blade(p, rng, foot, way, 1.15 + rng.uniform(-0.2, 0.2), 0.7, high * rng.uniform(0.8, 1.15), 0.0032, STRAW[0])
            continue
        tall = high * rng.uniform(0.90, 1.08)
        top = foot + Vector((0.05 * math.cos(way), 0.05 * math.sin(way), tall))
        p.stem([foot, top], 0.0024, 3, plain_paint(STRAW[grown], rng, 0.01, 10.0), 0.5)
        for t in (0.30, 0.58) if grown == 1 else (0.45,):
            blade(p, rng, foot.lerp(top, t), way + rng.uniform(-1.5, 1.5), 1.05, 1.7, rng.uniform(0.15, 0.21), 0.0048, STRAW[grown])
        if grown == 1:
            blade(p, rng, top, way + rng.uniform(-1, 1), 1.3, 1.2, rng.uniform(0.12, 0.17), 0.0044, STRAW[1])
        else:
            nod = Vector((0, 0, 1)).rotation_difference(Vector((math.cos(way) * rng.uniform(0.3, 0.9), math.sin(way) * rng.uniform(0.3, 0.9), 1)).normalized()).to_matrix()
            wheat_ear(p, rng, top, nod, rng.uniform(0.95, 1.15), 4)
    return p


BLADE = [(0, 0.62), (0.10, 0.90), (0.38, 1.0), (0.74, 0.68), (1, 0.02)]
COB = [(0, 0), (0.025, 0.010), (0.0340, 0.055), (0.0340, 0.130), (0.0245, 0.196), (0, 0.225)]


def corn(rng, grown):
    """Taller than a fence: long leaves on two sides, ripe with two cobs and a tassel."""
    p = Plant()
    high, leaves, length, half = ((0.11, 4, 0.115, 0.0095), (0.70, 8, 0.40, 0.027), (1.38, 10, 0.50, 0.035))[grown]
    turn, lean = rng.uniform(0, TAU), rng.uniform(0.01, 0.03) * grown

    def on_stem(t):
        return Vector((lean * t * math.cos(turn), lean * t * math.sin(turn), -0.03 + (high + 0.03) * t))
    p.stem([on_stem(t) for t in (0, 0.35, 0.7, 1)], (0.0040, 0.0115, 0.0155)[grown], 5, plain_paint(("5d8038", "86a658", "a8bd78"), rng, 0.05, 2.0, 0.55))
    for k in range(leaves):
        t = 0.08 + 0.84 * k / (leaves - 1)
        long = length * (0.72 + 0.34 * math.sin(math.pi * min(t + 0.12, 1.0))) * rng.uniform(0.93, 1.05)
        flat, faces, leaflets = broad(long, half * rng.uniform(0.92, 1.08), BLADE, 6, 2, 0.45)
        p.leaf(bent(on_stem(t), turn + math.pi * k + rng.uniform(-0.5, 0.5), 1.12 + 0.20 * t + rng.uniform(-0.06, 0.06), 2.25 - 0.5 * t, long, rng.uniform(-0.25, 0.25), 1.3), flat, faces,
               leaf_paint("corn", rng, leaflets, (0.0009, 0.0024, 0.0030)[grown], 2.0, 3.5, 0.45 if grown == 2 and k == 0 else 0.0, 0.92, 0.0006), 0.8)
    if grown == 2:
        for k in range(7):  # the tassel
            flat, faces, _leaflets = broad(0.17, 0.0042, [(0, 0.5), (0.3, 1), (1, 0.4)], 2, 1, 0)
            p.leaf(bent(on_stem(0.985), turn + k * 2.4, 1.50 if k == 0 else rng.uniform(0.85, 1.2), 0.55, 0.17 * rng.uniform(0.85, 1.1)), flat, faces, plain_paint(("a98b48", "d6bf7b"), rng, 0.006))
        for k, t in enumerate((0.44, 0.56)):
            way = turn + math.pi * k + 1.2 + rng.uniform(-0.3, 0.3)
            at = on_stem(t) + Vector((0.014 * math.cos(way), 0.014 * math.sin(way), 0))
            stand = Vector((0, 0, 1)).rotation_difference(Vector((0.42 * math.cos(way), 0.42 * math.sin(way), 1)).normalized()).to_matrix()
            p.orb(at, stand, COB, 8, corn_paint(rng, TAU * 0.034, 0.26, 0.50), 1.1)
            for a in (way - 1.3, way, way + 1.3):  # husks that have come open
                flat, faces, leaflets = broad(0.170, 0.027, [(0, 0.5), (0.35, 1.0), (1, 0.06)], 3, 2, 0.5)
                p.leaf(bent(at + Vector((0.016 * math.cos(a), 0.016 * math.sin(a), 0.02)), a, 1.30, 0.75, 0.170), flat, faces, leaf_paint("corn", rng, leaflets, 0.0012, 2.0, 3.5, 0.25, 1.1, 0.0005))
            for a in (way, way + 2.1, way + 4.2):  # silk
                flat, faces, _leaflets = broad(0.045, 0.0030, [(0, 1), (1, 0.3)], 2, 1, 0)
                p.leaf(bent(at + stand @ Vector((0, 0, 0.216)), a, 1.0, 1.9, 0.045), flat, faces, plain_paint(("5d3a20", "9c6a38"), rng, 0.004))
    return p


def round_leaf(rng, length, half, lift=0.18):
    """A big leaf with five blunt lobes, hollow towards its stalk: (points, faces, leaflets)."""
    rim = ((-0.30, -0.10), (-0.78, 0.08), (-0.94, 0.38), (-0.74, 0.58), (-0.62, 0.84), (-0.22, 0.86), (0, 1.0), (0.22, 0.86), (0.62, 0.84), (0.74, 0.58), (0.94, 0.38), (0.78, 0.08), (0.30, -0.10))
    points = [(0, 0, 0), (0, 0.48 * length, 0)]
    for x, y in rim:
        points.append((x * half * rng.uniform(0.94, 1.06), y * length, lift * half * (abs(x) + abs(y - 0.4)) + rng.uniform(-0.006, 0.006) * half / 0.1))
    count = len(rim)
    faces = [(1, 2 + k, 3 + k) for k in range(count - 1)] + [(1, 0, 2), (1, 1 + count, 0)]
    return points, [face[::-1] for face in faces], [(0, -0.1 * length, 0, 1.1 * length, half)]


def pumpkin(rng, grown):
    """Broad leaves on hollow stalks; the fruit lies between them (gourd)."""
    p = Plant()
    count, reach, high, length, half = ((1, 0.02, 0.05, 0.050, 0.026), (5, 0.11, 0.13, 0.125, 0.072), (6, 0.15, 0.22, 0.165, 0.098))[grown]
    turn, green = rng.uniform(0, TAU), plain_paint(("5f7f3e", "8ca862"), rng, 0.02, 4.0)
    for k in range(count):
        way = turn + TAU * (k + rng.uniform(-0.2, 0.2)) / count
        r, tall = reach * (rng.uniform(0.75, 1.05) if k else 0.15), high * rng.uniform(0.82, 1.12)
        foot, top = Vector((0.25 * r * math.cos(way), 0.25 * r * math.sin(way), -0.01)), Vector((r * math.cos(way), r * math.sin(way), tall))
        p.stem([foot, foot.lerp(top, 0.55) + Vector((0, 0, 0.12 * tall)), top], (0.0022, 0.0042, 0.0052)[grown], 3, green)
        size = rng.uniform(0.88, 1.08)
        flat, faces, leaflets = round_leaf(rng, length * size, half * size)
        # The stalk ends in the hollow of the leaf.
        p.leaf(bent(top - Vector((0.05 * length * math.cos(way), 0.05 * length * math.sin(way), 0)), way, 0.28 + rng.uniform(-0.12, 0.12), 0.75, length * size, rng.uniform(-0.2, 0.2)), flat, faces,
               leaf_paint("pumpkin", rng, leaflets, (0.0010, 0.0022, 0.0030)[grown], 4.0, 1.6, 0.30 if grown == 2 and k == 1 else 0.0, 0.95, 0.0014))
    if grown == 0:
        for side in (0, math.pi):
            flat, faces, leaflets = broad(0.040, 0.014, [(0, 0.3), (0.5, 1.0), (1, 0.45)], 3, 2, 0.25)
            p.leaf(bent((0, 0, 0.012), turn + 1.5 + side, 0.55, 0.6, 0.040), flat, faces, leaf_paint("pumpkin", rng, leaflets, 0.001, 3.0))
    else:
        a = turn + 0.5 * TAU / count
        at = Vector((0.9 * reach * math.cos(a), 0.9 * reach * math.sin(a), 0.75 * high))
        p.stem([Vector((0, 0, 0)), at], 0.0030, 3, green)
        flower(p, rng, at, 0.046, 5, "eaa41f", "c9791a", (0.6 * math.cos(a), 0.6 * math.sin(a), 1))
    return p


GOURD = [(0.10, 0.10), (0.56, 0.0), (0.92, 0.26), (1.0, 0.62), (0.86, 1.00), (0.46, 1.22), (0.16, 1.15), (0, 1.13)]


def gourd(rng, r, fine=1):
    """A flat ribbed pumpkin with its dry stalk."""
    p, ribs = Plant(), 10
    profile = GOURD if fine == 1 else smooth(GOURD, 16)
    run = sum(math.dist(a, b) for a, b in zip(profile, profile[1:])) * r
    first = len(p.pieces)
    p.orb((0, 0, 0), Matrix(), [(a * r, b * r) for a, b in profile], ribs * 2 * fine, gourd_paint(rng, TAU * r, run, ribs), 0.8)
    for v in p.pieces[first].points:  # the ribs
        a = math.atan2(v.y, v.x)
        k = 1 - 0.085 * (0.5 - 0.5 * math.cos(a * ribs)) * min(1.0, math.hypot(v.x, v.y) / (0.5 * r))
        v.x, v.y = v.x * k, v.y * k
    top = 1.10 * r
    stalk, wood = [Vector((0, 0, top)), Vector((0.05 * r, 0.02 * r, top + 0.16 * r)), Vector((0.20 * r, 0.08 * r, top + 0.30 * r))], plain_paint(("6c6236", "a0905a"), rng, 0.01, 4.0)
    p.stem(stalk, 0.105 * r, 5 * fine, wood)
    p.orb(stalk[2], Vector((0, 0, 1)).rotation_difference((stalk[2] - stalk[1]).normalized()).to_matrix(), [(0.066 * r, -0.012 * r), (0, 0.010 * r)], 5 * fine, wood)
    return p


def grid(rng, count, pitch, kinds, sway=0.012, sizes=(0.90, 1.07)):
    """Rows of plants: (which, x, y, turn, scale)."""
    middle = (count - 1) / 2
    return [((i + j * 2) % kinds, (i - middle) * pitch + rng.uniform(-sway, sway), (j - middle) * pitch + rng.uniform(-sway, sway), rng.uniform(0, TAU), rng.uniform(*sizes))
            for j in range(count) for i in range(count)]


PITCH = {"lettuce": 0.256, "radish": 0.206, "potato": 0.405, "tomato": 0.44, "strawberry": 0.275, "spinach": 0.255, "carrot": 0.250, "bean": 0.405, "cabbage": 0.440,
         "chili": 0.420, "wheat": 0.205, "corn": 0.420, "pumpkin": 0.420}
ROWS = {"potato": 2, "tomato": 2, "bean": 2, "cabbage": 2, "chili": 2, "corn": 2, "pumpkin": 2, "wheat": 4}  # else 3


def crop(name, grown):
    rng = random.Random("%s %d" % (name, grown))  # the same plants every time
    make, few = globals()[name], ROWS.get(name, 3) == 2
    plants = [make(rng, grown) for _i in range(2 if few else 3)]
    spots = grid(rng, ROWS.get(name, 3), PITCH[name], len(plants), 0.008 if few else 0.012, (0.95, 1.03) if few else (0.90, 1.07))
    if name == "potato" and grown == 2:
        plants += [tuber(rng, s) for s in (1.0, 0.86)]
        spots += [(2, -0.03, -0.395, 0.25, 1.08), (3, 0.395, 0.02, 1.9, 1.0), (2, -0.385, 0.03, 1.2, 0.95)]
    if name == "pumpkin" and grown == 2:
        plants += [gourd(rng, r) for r in (0.118, 0.102)]
        spots += [(2, -0.02, -0.300, 0.3, 1.0), (3, 0.315, 0.02, 2.0, 1.0), (3, -0.300, 0.06, 4.1, 1.06)]
    return plants, spots


# ------------------------------------------------------------ picked vegetables

def lettuce_item(rng):
    p = lettuce(rng, 2, 2)
    p.orb((0, 0, 0), Matrix(), [(0, 0), (0.019, 0.001), (0.024, 0.012), (0.018, 0.028), (0, 0.03)], 12, plain_paint(("c9c79a", "e4e3c4"), rng, 0.01, 1.0, 0.5))
    return p


def radish_item(rng):
    """Lies along X, its leaves cut to a hand's width."""
    p = Plant()
    body = [(0, 0), (0.0035, 0.004), (0.006, 0.022), (0.017, 0.040), (0.029, 0.062), (0.0365, 0.095), (0.0385, 0.135), (0.0365, 0.172), (0.028, 0.190), (0.013, 0.197), (0, 0.198)]
    lie = Matrix.Rotation(math.pi / 2, 3, "Y")
    p.orb((-0.145, 0, 0.0385), lie, body, 18, root_paint(rng, 0.235, 0.62))
    for k in range(9):
        a, long = TAU * k / 9, rng.uniform(0.085, 0.125)
        flat, faces, leaflets = lobed(rng, long, rng.uniform(0.018, 0.024), 2, 0.0045)
        foot = (0.046, 0.011 * math.cos(a), 0.0385 + 0.011 * math.sin(a))
        rise = 0.42 * math.sin(a)
        place = bent(foot, 0.50 * math.cos(a), rise, 0.55 if rise > -0.1 else -0.2, long, rng.uniform(-0.5, 0.5))
        p.leaf(lambda x, y, z, place=place: Vector((lambda v: (v.x, v.y, max(v.z, 0.002)))(place(x, y, z))), flat, faces, leaf_paint("radish", rng, leaflets, 0.0030, 5.0, 0.9, 0.25, 1.1))
    return p


def sepals(p, rng, at, turn, count, long, half, look, lift=0.35, droop=0.9):
    for k in range(count):
        flat, faces, leaflets = broad(long, half, [(0, 0.5), (0.35, 1.0), (1, 0.05)], 3, 2, 0.3)
        place = bent((0, 0, 0), TAU * k / count + rng.uniform(-0.15, 0.15), lift, droop * rng.uniform(0.7, 1.3), long)
        p.leaf(lambda x, y, z, place=place: Vector(at) + turn @ place(x, y, z), flat, faces, leaf_paint(look, rng, leaflets, 0.0006, 3.0), 1.4)


def smooth(profile, count):
    """`count` rows along a Catmull-Rom line through the profile."""
    rows = ci.dense(profile, 0.02)
    picked = [rows[round(i * (len(rows) - 1) / count)] for i in range(count + 1)]
    return [(0.0, picked[0][1]), *picked[1:-1], (0.0, picked[-1][1])]


def tomato_item(rng):
    p = Plant()
    shape = smooth([(0, -0.88), (0.45, -0.84), (0.86, -0.52), (1.0, 0.0), (0.88, 0.48), (0.50, 0.76), (0.18, 0.74), (0, 0.68)], 11)
    for x, y, r, tilt in ((-0.034, -0.016, 0.0355, 0.25), (0.036, -0.019, 0.0340, -0.45), (0.003, 0.040, 0.0330, 0.5)):
        turn = Matrix.Rotation(tilt, 3, "X") @ Matrix.Rotation(rng.uniform(-0.3, 0.3), 3, "Y") @ Matrix.Rotation(rng.uniform(0, TAU), 3, "Z")
        at = Vector((x, y, 0.88 * r))
        seed_paint = tomato_paint(rng, TAU * r, 2.9 * r)
        p.orb(at, turn, [(a * r, b * r) for a, b in shape], 16, seed_paint)
        crown = at + turn @ Vector((0, 0, 0.70 * r))
        sepals(p, rng, crown, turn, 5, 0.024, 0.0042, "tomato", 0.55, 1.1)
        p.stem([crown, crown + turn @ Vector((0.001, 0.001, 0.007)), crown + turn @ Vector((0.004, 0.002, 0.013))], 0.0022, 5, plain_paint(("4c6b33", "7c9353"), rng), 1.2)
    return p


def strawberry_item(rng):
    p = Plant()
    shape = smooth([(0, 0), (0.36, 0.16), (0.68, 0.66), (0.93, 1.28), (0.98, 1.66), (0.70, 2.08), (0, 2.14)], 8)
    spots = [(0.034 * math.cos(TAU * k / 5 + 0.3), 0.034 * math.sin(TAU * k / 5 + 0.3), 0.0190) for k in range(5)] + [(0.010, 0.007, 0.0440), (-0.015, -0.011, 0.0430)]
    for index, at in enumerate(spots):
        r = rng.uniform(0.0172, 0.0198)
        way = TAU * index / 5 + 0.3 + rng.uniform(-0.5, 0.5)
        turn = Vector((0, 0, 1)).rotation_difference(Vector((math.cos(way), math.sin(way), rng.uniform(-0.05, 0.35)))).to_matrix() @ Matrix.Rotation(rng.uniform(0, TAU), 3, "Z")
        berry(p, rng, Vector(at) - turn @ Vector((0, 0, 1.05 * r)), turn, r, 12, shape)
        sepals(p, rng, Vector(at) + turn @ Vector((0, 0, 0.93 * r)), turn, 6, 0.0125, 0.0030, "strawberry", 0.15, 0.7)
    return p


def low_leaf(place):
    """A leaf that lies on the ground instead of in it."""
    def where(x, y, z):
        v = place(x, y, z)
        return Vector((v.x, v.y, max(v.z, 0.002)))
    return where


def lying(way, tilt=0.0):
    """Turns an axis that points up so that it lies towards `way`."""
    return Matrix.Rotation(way, 3, "Z") @ Matrix.Rotation(math.pi / 2 - tilt, 3, "Y")


def spinach_item(rng):
    """A bunch, held together at its pink roots."""
    p = Plant()
    for k in range(15):
        side, long = (k % 5 - 2) / 2, rng.uniform(0.165, 0.205)
        flat, faces, _leaflets = broad(long, rng.uniform(0.034, 0.042), SPADE, 8, 4, 0.25)
        rise = 0.10 + 0.20 * (k // 5) + rng.uniform(-0.05, 0.05)
        foot = (-0.10, 0.006 * side, 0.006 + 0.005 * (k // 5))
        p.leaf(low_leaf(bent(foot, 0.36 * side + rng.uniform(-0.08, 0.08), rise, rise + 0.25, long, rng.uniform(-0.5, 0.5), 1.6)), flat, faces,
               leaf_paint("spinach", rng, [(0, 0.40 * long, 0, 0.60 * long, 0.038)], 0.0018, 5.0, 1.0, 0.12 if k == 0 else 0.0, 0.86, 0.0013))
    p.orb((-0.122, 0, 0.011), lying(0), [(0, 0), (0.0035, 0.008), (0.008, 0.020), (0.010, 0.032), (0, 0.036)], 8, plain_paint(("b2707a", "d9a69c", "b9c48a"), rng, 0.01))
    return p


CARROT = [(0, 0), (0.0022, 0.004), (0.0055, 0.030), (0.0110, 0.075), (0.0165, 0.120), (0.0190, 0.148), (0.0165, 0.160), (0.0070, 0.165), (0, 0.164)]


def carrot_item(rng):
    """Three of them, their leaves cut short."""
    p = Plant()
    shape = smooth(CARROT, 11)
    for x, y, z, way, size in ((-0.075, -0.026, 0.0190, 0.10, 1.0), (-0.080, 0.022, 0.0175, -0.08, 0.92), (-0.070, -0.001, 0.0440, 0.02, 0.88)):
        turn = lying(way)
        p.orb((x, y, z), turn, [(r * size, h * size) for r, h in shape], 12, carrot_paint(rng, 0.172 * size))
        for k in range(5):
            a = TAU * k / 5
            foot = Vector((x, y, z)) + turn @ Vector((0.005 * math.cos(a), 0.005 * math.sin(a), 0.160 * size))
            end = foot + turn @ Vector((0.014 * math.cos(a), 0.014 * math.sin(a), rng.uniform(0.028, 0.050)))
            p.stem([foot, foot.lerp(end, 0.5), end], 0.0022, 4, plain_paint(("5f8a38", "8fb25a"), rng), 1.0)
    return p


def bean_item(rng):
    """Pods, and the beans that fell out of them."""
    p = Plant()
    for k in range(6):
        way = TAU * k / 6 + rng.uniform(-0.3, 0.3)
        pod(p, rng, (-0.035 * math.cos(way) + 0.012 * math.cos(k * 2.1), -0.035 * math.sin(way) + 0.012 * math.sin(k * 2.1), 0.0075 + 0.0085 * (k // 2)), lying(way), 1.25, 7, ("a08a4e", "cbb878") if k % 2 else ("93974f", "bdbb74"))
    for k in range(16):
        a, r = k * 2.4, 0.020 + 0.0085 * math.sqrt(k) + rng.uniform(0, 0.008)
        size = rng.uniform(0.0050, 0.0058)
        p.orb((r * math.cos(a), r * math.sin(a), size * 0.92), Matrix.Rotation(rng.uniform(0, TAU), 3, "Z") @ Matrix.Rotation(rng.uniform(-0.6, 0.6), 3, "X"),
              [(0, -0.92 * size), (0.72 * size, -0.62 * size), (size, 0), (0.72 * size, 0.62 * size), (0, 0.92 * size)], 8, plain_paint(("cfae62", "ead59a"), rng, 0.008, 1.0, 0.4, 0.0002), 1.4)
    return p


def cabbage_item(rng):
    return cabbage(rng, 2, 2)


def chili_item(rng):
    p = Plant()
    shape = smooth([(0, -0.001), (0.0058, 0.0), (0.0080, 0.010), (0.0078, 0.034), (0.0060, 0.060), (0.0026, 0.084), (0, 0.092)], 9)
    for k in range(6):
        way, size = 0.16 * (k - 2.5) + rng.uniform(-0.08, 0.08), rng.uniform(1.10, 1.28)
        at = Vector((-0.055 + rng.uniform(-0.008, 0.008), 0.0145 * (k % 3 - 1) + 0.006 * (k // 3), 0.0095 + 0.0135 * (k // 3)))
        turn = lying(way)
        chili_pod(p, rng, at, turn, size, 9, 1.0, shape)
        p.stem([at, at - turn @ Vector((0, 0, 0.012)), at - turn @ Vector((-0.004, 0, 0.026))], 0.0024, 5, plain_paint(("4f7430", "86a556"), rng), 1.0)
    return p


def wheat_item(rng):
    """A sheaf tied with a straw."""
    p = Plant()
    ear = ((0, 0), (0.0060, 0.008), (0.0085, 0.024), (0.0085, 0.054), (0.0055, 0.078), (0, 0.090))
    for k in range(22):
        a, r = k * 2.4, 0.0042 * math.sqrt(k)
        flare = Vector((0, math.cos(a), math.sin(a)))
        middle = Vector((0, 0, 0.026)) + flare * r
        foot, top = Vector((-0.20, 0, 0.026)) + flare * r * 1.7, Vector((rng.uniform(0.085, 0.125), 0, 0.026)) + flare * r * 2.1
        for v in (foot, top):
            v.z = max(v.z, 0.004)
        p.stem([foot, middle, top], 0.0021, 4, plain_paint(STRAW[2], rng, 0.01, 10.0), 0.5)
        out = (top - middle).normalized()
        out.z = max(out.z, -0.02)
        wheat_ear(p, rng, top, Vector((0, 0, 1)).rotation_difference(out).to_matrix(), rng.uniform(0.95, 1.12), 6, ear, 5)
    p.orb((-0.010, 0, 0.026), lying(0), [(0.0215, 0), (0.0228, 0.006), (0.0215, 0.012)], 12, plain_paint(("8f7238", "c6a65e"), rng, 0.004))
    return p


def corn_item(rng):
    """A cob with its husk pulled back."""
    p = Plant()
    shape = smooth([(0, 0), (0.014, 0.003), (0.0225, 0.020), (0.0250, 0.055), (0.0245, 0.110), (0.0185, 0.155), (0.0080, 0.180), (0, 0.185)], 14)
    turn, at = lying(0.0), Vector((-0.075, 0, 0.0262))
    p.orb(at, turn, shape, 22, corn_paint(rng, TAU * 0.025, 0.205))
    for k in range(7):
        a, long = TAU * k / 7 + 0.2, rng.uniform(0.105, 0.145)
        flat, faces, leaflets = broad(long, 0.024, [(0, 0.55), (0.35, 1.0), (1, 0.05)], 6, 4, 0.5)
        up = math.sin(a)
        foot = at + Vector((0.006, 0.013 * math.cos(a), 0.013 * up))
        p.leaf(low_leaf(bent(foot, math.pi - 0.62 * math.cos(a), 0.75 * up, 0.9 if up > 0 else -0.5, long, 0.5 * math.cos(a))), flat, faces, leaf_paint("corn", rng, leaflets, 0.0012, 2.0, 3.5, 0.15, 1.15, 0.0006))
    p.stem([at + Vector((0.004, 0, 0)), at - Vector((0.018, 0, 0.002)), at - Vector((0.036, 0, 0.006))], 0.0085, 8, plain_paint(("8fa463", "c5cc96"), rng, 0.01), 1.0)
    return p


def pumpkin_item(rng):
    return gourd(rng, 0.118, 2)


# ------------------------------------------------------------ seed packets

PACKET = (0.080, 0.110)


class Print:
    """Flat shapes laid over each other, with soft edges; places in mm from the middle of the packet."""

    def __init__(self, x, y, ground):
        self.x, self.y = (x - PACKET[0] / 2) * 1000, (y - PACKET[1] / 2) * 1000
        self.color = np.broadcast_to(srgb(ground), x.shape + (3,)).copy()

    def lay(self, inside, code, strength=1.0):
        """inside: distance in mm to the edge, positive within the shape."""
        self.color = blend(self.color, srgb(code), np.clip(inside * 4 + 0.5, 0, 1) * strength)

    def around(self, cx, cy, wide, high, waves=0, depth=0.0, turn=0.0):
        """Distance to an ellipse with a wavy edge."""
        dx, dy = self.x - cx, self.y - cy
        a = np.arctan2(dy / high, dx / wide)
        return (1 + depth * np.sin(a * waves + turn) - np.hypot(dx / wide, dy / high)) * min(wide, high)

    def petal(self, cx, cy, way, long, half, blunt=1.0):
        """Distance to the edge of a pointed leaf that starts at (cx, cy)."""
        dx, dy = self.x - cx, self.y - cy
        a = (dx * math.sin(way) + dy * math.cos(way)) / long
        b = np.abs(dx * math.cos(way) - dy * math.sin(way))
        return np.where((a > 0) & (a < 1), half * np.sin(np.clip(a, 0, 1) ** blunt * math.pi) ** 0.8 - b, -9)

    def body(self, rows):
        """Distance to the edge of a shape given as (height, half width) rows."""
        return np.where((self.y > rows[0][0]) & (self.y < rows[-1][0]), np.interp(self.y, *zip(*rows)) - np.abs(self.x), -9)


def print_lettuce(p):
    for cx, cy, size, code in ((-11, -1, 12, "4f7c2e"), (11, -1, 12, "4f7c2e"), (0, 7, 14, "5b8a34"), (-7, -6, 12, "79a53f"), (8, -6, 12, "79a53f"), (0, -4, 12, "9cc257"), (0, -8, 9, "bcd77c")):
        edge = p.around(cx, cy, size, size * 0.95, 11, 0.07, cx)
        p.lay(edge + 0.7, "35571f")
        p.lay(edge, code)
        for turn in (-0.7, 0, 0.7):
            p.lay(p.petal(cx, cy - size * 0.8, turn, size * 1.4, 0.7), "e2edb9", 0.8)


def print_radish(p):
    for turn, long in ((-0.85, 20), (0.85, 20), (-0.42, 25), (0.42, 25), (0, 27)):
        leaf = p.petal(0, 4, turn, long, 4.6, 1.6)
        p.lay(leaf + 0.6, "2c4f22")
        p.lay(leaf, "5b8f3a")
        p.lay(p.petal(0, 4, turn, long * 0.9, 0.6), "cfe0a0")
    body = p.body([(-27, 0.0), (-22, 1.2), (-17, 5.0), (-8, 8.6), (0, 9.2), (5, 7.5), (7, 3.0)])
    p.lay(body + 0.7, "7d8468")
    p.lay(body, "f6f3e6")
    p.lay(np.minimum(body, (p.y + 3) * 0.7), "a9c56c", 0.9)
    p.lay(np.minimum(body, 1.0 - np.abs(p.x + 4.5)), "ffffff", 0.7)


def print_tomato(p):
    for cx, cy, size in ((8, 5, 11), (-4, -5, 15)):
        edge = p.around(cx, cy, size, size * 0.90, 5, 0.018, 0.4)
        p.lay(edge + 0.8, "6e130e")
        p.lay(edge, "cf2f1e")
        p.lay(p.around(cx + size * 0.15, cy - size * 0.2, size * 0.75, size * 0.62), "dd4527", 0.7)
        p.lay(p.around(cx - size * 0.42, cy + size * 0.30, size * 0.20, size * 0.12), "f7b9a0", 0.9)
        for k in range(5):
            sepal = p.petal(cx, cy + size * 0.55, TAU * k / 5 + 0.3, size * 0.62, size * 0.11)
            p.lay(sepal + 0.5, "264a1c")
            p.lay(sepal, "5f9a3c")


def print_strawberry(p):
    body = p.body([(-20, 0.0), (-17, 4.5), (-8, 11.5), (2, 15.0), (8, 13.5), (11, 7.0), (12, 2.0)])
    p.lay(body + 0.8, "6e0f16")
    p.lay(body, "d1232c")
    p.lay(np.minimum(body - 2.0, 3.0 - np.abs(p.x + 6.5)), "e5555a", 0.6)
    for row in range(-4, 3):
        for k in range(-3, 4):
            cx, cy = (k + 0.5 * (row % 2)) * 5.2, row * 4.2 - 1
            p.lay(np.minimum(p.around(cx, cy, 0.75, 1.15), body - 1.5), "f6d77c")
    for k in range(-2, 3):
        sepal = p.petal(0, 11, math.pi + k * 0.62, 13.0 - abs(k), 2.5)
        p.lay(sepal + 0.5, "27501d")
        p.lay(sepal, "5f9c3d")
    p.lay(np.minimum(1.0 - np.abs(p.x - 0.12 * (p.y - 11)), np.minimum(p.y - 11, 19 - p.y)), "4b7f31")


def print_spinach(p):
    for turn, long in ((-0.95, 24), (0.95, 24), (-0.50, 29), (0.50, 29), (0, 31)):
        p.lay(np.minimum(p.petal(0, -20, turn, long * 0.7, 1.3, 0.5), 1.2), "a9c07a")
        cx, cy = long * 0.42 * math.sin(turn), -20 + long * 0.42 * math.cos(turn)
        leaf = p.petal(cx, cy, turn, long * 0.72, 6.0, 0.7)
        p.lay(leaf + 0.7, "1f3d1b")
        p.lay(leaf, "3f7a33")
        p.lay(p.petal(cx, cy, turn, long * 0.62, 0.6), "b6cf8c")
    p.lay(p.around(0, -20, 2.6, 3.4), "c9838a")


def print_carrot(p):
    for turn, long in ((-0.7, 17), (0.7, 17), (-0.35, 21), (0.35, 21), (0, 23)):
        leaf = p.petal(0, 6, turn, long, 2.8, 1.4)
        p.lay(leaf + 0.5, "2c5323")
        p.lay(leaf, "5f9a3e")
    body = p.body([(-27, 0.0), (-22, 1.8), (-10, 5.0), (2, 7.6), (6, 7.4), (8.5, 3.5)])
    p.lay(body + 0.8, "8a3d12")
    p.lay(body, "ec7a26")
    p.lay(np.minimum(body, 1.1 - np.abs(p.x + 3.0)), "f8ac66", 0.8)
    for y, side in ((-14, 1), (-6, -1), (0, 1)):
        p.lay(np.minimum(np.minimum(body, 0.45 - np.abs(p.y - y)), side * p.x), "a8480f")


def print_cabbage(p):
    for cx, cy, size, code in ((-10, -4, 15, "4f7f63"), (10, -4, 15, "4f7f63"), (0, 0, 17, "7fa982")):
        edge = p.around(cx, cy, size, size * 0.92, 9, 0.06, cx)
        p.lay(edge + 0.8, "2d5140")
        p.lay(edge, code)
    head = p.around(0, -3, 13.5, 13)
    p.lay(head + 0.7, "5b8a5e")
    p.lay(head, "cbdcab")
    for turn in (-0.75, -0.35, 0, 0.35, 0.75):
        p.lay(p.petal(0, -15, turn, 22, 0.7), "f1f5df")


def print_chili(p):
    for cx, turn, code in ((-7, 2.75, "b51a13"), (7, 3.50, "b51a13"), (0, 3.14, "d92a1c")):
        body = p.petal(cx, 13, turn, 35, 5.0, 0.62)
        p.lay(body + 0.8, "5f0d0a")
        p.lay(body, code)
        p.lay(p.petal(cx - 1.4, 9, turn, 22, 0.8), "f59a84", 0.9)
        cap = p.around(cx, 12, 3.6, 2.6)
        p.lay(cap + 0.5, "264a1c")
        p.lay(cap, "5f9a3c")
        p.lay(np.minimum(0.9 - np.abs(p.x - cx), np.minimum(p.y - 13, 20 - p.y)), "4b7f31")


def print_corn(p):
    for turn in (-0.55, 0.55):
        leaf = p.petal(0, -24, turn, 40, 6.5, 0.8)
        p.lay(leaf + 0.7, "2f5724")
        p.lay(leaf, "6fa348")
    body = p.body([(-22, 2.0), (-17, 6.5), (-4, 8.6), (8, 7.6), (16, 4.6), (20, 0.6)])
    p.lay(body + 0.8, "8f6410")
    p.lay(body, "f3c43a")
    for row in range(-7, 7):
        p.lay(np.minimum(body, 0.32 - np.abs(p.y - row * 2.9)), "c78f1e")
    for column in range(-3, 3):
        p.lay(np.minimum(body, 0.32 - np.abs(p.x - (column + 0.5) * 2.9)), "c78f1e")
    for turn in (-0.22, 0.22):
        leaf = np.minimum(p.petal(turn * 16, -25, turn, 27, 5.0, 0.8), 9)
        p.lay(leaf + 0.6, "2f5724")
        p.lay(leaf, "86b558")


def print_pumpkin(p):
    p.lay(np.minimum(2.0 - np.abs(p.x - 0.15 * (p.y - 8)), np.minimum(p.y - 6, 17 - p.y)) + 0.6, "3f4a1f")
    p.lay(np.minimum(2.0 - np.abs(p.x - 0.15 * (p.y - 8)), np.minimum(p.y - 6, 17 - p.y)), "7f8a3f")
    outline = np.max([p.around(cx, -5, w, 14.5) for cx, w in ((-11, 9.5), (11, 9.5), (-5, 9), (5, 9), (0, 8))], axis=0)
    p.lay(outline + 0.9, "7a3a10")
    for cx, w, code in ((-11, 9.5, "cf6f22"), (11, 9.5, "cf6f22"), (-5.5, 8.5, "e07f2a"), (5.5, 8.5, "e07f2a"), (0, 6.0, "f0933a")):
        lobe = p.around(cx, -5, w, 14.5)
        p.lay(lobe + 0.5, "9c4d15", 0.8)
        p.lay(lobe, code)


# ground, darker band
PACKETS = {"lettuce": ("3f6e4e", "28493a"), "radish": ("5582ab", "35597f"), "tomato": ("e0b04a", "b27a2c"), "strawberry": ("e2aeb0", "b0616d"), "spinach": ("a9bf8a", "5f7f55"),
           "carrot": ("7fb0a8", "3f7772"), "cabbage": ("c9b7d6", "7d6494"), "chili": ("e6d3a0", "a8823f"), "corn": ("6d93b8", "3d5f85"), "pumpkin": ("8f9a5a", "5a6534")}


def packet(name, rng):
    """A paper sachet: puffed in the middle, crimped at both ends, one end curled up a little."""
    nx, ny, (wide, high), p = 8, 14, PACKET, Plant()
    ground, band = PACKETS[name]
    seed, folds = rng.randrange(900), [(rng.uniform(0, math.pi), rng.uniform(-28, 28)) for _i in range(3)]

    def front(x, y):
        art = Print(x, y, ground)
        art.lay(37 - np.abs(art.y - 0), ground)
        art.lay(np.minimum(6.5 - np.abs(art.y - 36), 50 - np.abs(art.x)), band)
        art.lay(1.2 - np.abs(art.y - 28.4), "efe6cf")
        panel = art.around(0, -6, 33, 30)
        art.lay(panel + 1.0, band)
        art.lay(panel, "f2ead4")
        art.y = art.y + 6
        globals()["print_" + name](art)
        art.y = art.y - 6
        art.lay(np.abs(art.y) - 47.5, "ddd5c2")
        creases = np.min([np.abs(art.x * math.cos(a) + art.y * math.sin(a) - d) for a, d in folds], axis=0) + 3.0 * cloud(x, y, 0.012, seed + 9)
        worn_edge = np.clip(np.maximum(np.abs(art.x) - 38.3, np.abs(art.y) - 53.2), 0, 1) * cloud(x, y, 0.004, seed)
        color = blend(art.color, srgb("e9e2d2"), 0.40 * line(creases, 0.9) + 0.9 * worn_edge)
        color = blend(color, srgb("8a7860"), 0.16 + 0.34 * np.clip(cloud(x, y, 0.03, seed + 3) * 2 - 0.9, 0, 1))
        crimp = (np.abs(art.y) > 47.5) * (0.5 + 0.5 * np.sin(art.y * TAU / 1.7))
        return color * (1 - 0.22 * crimp)[..., None], 0.0005 * crimp + 0.0002 * line(creases, 1.2) + 0.0001 * cloud(x, y, 0.001, seed), np.full(x.shape, 0.62)

    def back(x, y):
        art = Print(x, y, "d8cfb8")
        art.lay(np.minimum(30 - np.abs(art.x), 1.0 - np.abs(art.y % 12 - 6)), band, 0.35)
        return art.color, np.zeros(x.shape), np.full(x.shape, 0.7)

    flat = [(wide * i / nx, high * j / ny) for j in range(ny + 1) for i in range(nx + 1)]
    faces = [(j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i) for j in range(ny) for i in range(nx)]

    def puff(x, y, side):
        u, v = 2 * x / wide - 1, 2 * y / high - 1
        room = max(0.0, 1 - u ** 4) ** 0.8 * max(0.0, 1 - (abs(v) / 0.88) ** 3) ** 0.7
        lump = 0.8 + 0.4 * vnoise(x * 60 + seed, y * 60, 3)
        curl = 0.0055 * max(0.0, v - 0.55) ** 2 / 0.2 + 0.0025 * max(0.0, -v - 0.6) ** 2 / 0.16 + 0.002 * max(0.0, u * v) ** 3
        return Vector((x - wide / 2, y - high / 2, curl + (0.0115 * room * lump if side else -0.0012 * room)))
    p.add([puff(x, y, True) for x, y in flat], faces, [[flat[i] for i in face] for face in faces], front)
    p.add([puff(x, y, False) for x, y in flat], [face[::-1] for face in faces], [[flat[i] for i in face[::-1]] for face in faces], back, 0.45)
    return p


# ------------------------------------------------------------ from plants to a model

def pack(pieces, size, pad):
    """Shelves as tall as the texture allows: pixels per metre; every piece gets its corner."""
    order = sorted(pieces, key=lambda p: -p.size[1] * p.density)

    def lay(scale):
        x = y = shelf = 0
        corners = []
        for p in order:
            w, h = (math.ceil(v * p.density * scale) + 2 * pad for v in p.size)
            if x + w > size:
                x, y, shelf = 0, y + shelf, 0
            if w > size or y + h > size:
                return None
            corners.append((x + pad, y + pad))
            x, shelf = x + w, max(shelf, h)
        return corners
    low, high = 1.0, 60000.0
    for _step in range(40):
        middle = (low + high) / 2
        low, high = (middle, high) if lay(middle) else (low, middle)
    for p, corner in zip(order, lay(low)):
        p.corner, p.scale = corner, low * p.density
    return low


def painted(name, pieces, size, pad):
    """The material whose base colour, height and roughness are painted piece by piece."""
    color, height = np.full((size, size, 4), 0.1, np.float32), np.zeros((size, size, 4), np.float32)
    color[..., 3] = 1.0  # height holds (height, roughness)
    for p in pieces:
        (left, low), (w, h) = p.corner, (math.ceil(v * p.scale) for v in p.size)
        columns, rows = np.arange(-pad, w + pad), np.arange(-pad, h + pad)
        x, y = np.meshgrid(p.origin[0] + (columns + 0.5) / p.scale, p.origin[1] + (rows + 0.5) / p.scale)
        place = np.s_[low - pad:low + h + pad, left - pad:left + w + pad]
        color[place][..., :3], height[place][..., 0], height[place][..., 1] = p.paint(x, y)
    mat = bpy.data.materials.new(name)
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf, split, bump = nodes["Principled BSDF"], nodes.new("ShaderNodeSeparateColor"), nodes.new("ShaderNodeBump")
    sockets = []
    for data in (np.clip(color, 0, 1), height):
        image = bpy.data.images.new(name, size, size, float_buffer=True)
        image.colorspace_settings.name = "Non-Color"
        image.pixels.foreach_set(data.ravel())
        node = nodes.new("ShaderNodeTexImage")
        node.image, node.extension = image, "EXTEND"
        sockets.append(node.outputs["Color"])
    links.new(sockets[0], bsdf.inputs["Base Color"])
    links.new(sockets[1], split.inputs[0])
    links.new(split.outputs[1], bsdf.inputs["Roughness"])
    links.new(split.outputs[0], bump.inputs["Height"])
    bump.inputs["Distance"].default_value = 1.0
    links.new(bump.outputs[0], bsdf.inputs["Normal"])
    return mat


def model(name, plants, spots, size, path, limit, on_soil):
    """Bakes every plant once and sets it out at its spots: (which, x, y, turn, scale)."""
    common.reset_scene()
    pad = 3 if size > 512 else 2
    pieces = [piece_ for plant in plants for piece_ in plant.pieces]
    density = pack(pieces, size, pad)

    def assemble(places, title, mat=None):
        low = ci.Low()
        low.material = mat
        for which, move in places:
            for p in plants[which].pieces:
                low.add([move @ Vector(v) for v in p.points], p.faces,
                        [[tuple((p.corner[i] + (corner[i] - p.origin[i]) * p.scale) / size for i in (0, 1)) for corner in face] for face in p.uvs])
        return low.build(title)
    source = assemble([(i, Matrix.Translation((i * 1.5, 0, 0))) for i in range(len(plants))], "bake", painted(name, pieces, size, pad))
    if on_soil:
        ci.add("soil", [(-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0)], [(0, 1, 2, 3)], bpy.data.materials.new("soil"))
    bpy.context.scene.world = bpy.data.worlds.new("World")
    bpy.context.scene.world.light_settings.distance = 0.25
    maps = ci.bake(source, [], size, None)
    obj = assemble([(which, Matrix.Translation((x, y, 0)) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Scale(scale, 4)) for which, x, y, turn, scale in spots], name)
    if not on_soil:
        ci.stand_on_origin(obj, True)
    triangles = common.triangles(obj)
    assert triangles <= limit, (name, triangles)  # the exporter would thin it out without a word
    cg._export_cc0_glb(obj, {}, cg._make_pbr_material(name, *maps), path, limit)
    subprocess.run(["node", str(common.ROOT / "tools" / "glb_reencode_jpeg.mjs"), str(path)], check=True, stdout=subprocess.DEVNULL)
    print("[garden] %s: %d px/m" % (name, density))
    check(path, limit, on_soil=on_soil)


def check(path, limit, textured=True, on_soil=False):
    """Measures the file as it was written."""
    common.reset_scene()
    bpy.ops.import_scene.gltf(filepath=str(path))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    assert len(meshes) == 1 and len(meshes[0].data.materials) == 1, path
    mesh = meshes[0].data
    points = np.array([meshes[0].matrix_world @ v.co for v in mesh.vertices])
    low, high, triangles = points.min(axis=0), points.max(axis=0), sum(len(p.vertices) - 2 for p in mesh.polygons)
    print("CHECK %s %d triangles, x %.3f..%.3f y %.3f..%.3f z %.3f..%.3f m, %d kB" % (path.relative_to(common.STYLE_A.parent).as_posix(), triangles,
          low[0], high[0], low[1], high[1], low[2], high[2], path.stat().st_size // 1024))
    assert triangles <= limit, (path, triangles)
    if textured:
        assert not mesh.materials[0].use_backface_culling and len([n for n in mesh.materials[0].node_tree.nodes if n.type == "TEX_IMAGE"]) >= 3, path
    if on_soil:
        reach = {"corn_2": 0.62, "corn_3": 0.64, "pumpkin_2": 0.50, "pumpkin_3": 0.56, "spinach_3": 0.48, "carrot_3": 0.50, "cabbage_3": 0.50, "bean_3": 0.50, "chili_3": 0.50, "wheat_2": 0.54, "wheat_3": 0.50,
                 "tomato_3": 0.47, "strawberry_3": 0.47, "potato_3": 0.47}.get(path.stem, 0.42)
        assert np.abs(points[:, :2]).max() <= reach and -0.08 < low[2] <= 0.0, (path, low, high)
    else:
        assert abs(low[2]) < 0.002, (path, low)
        assert not textured or np.abs((low + high)[:2]).max() < 0.01, (path, low, high)


def make(name):
    if name == "garden_bed":
        piece(name, garden_bed_style, garden_bed_real, BED_TRIANGLES)
    elif name == "rain_barrel":
        piece(name, rain_barrel_style, rain_barrel_real, BARREL_TRIANGLES)
    elif name[-2] == "_":
        grown = int(name[-1]) - 1
        model(name, *crop(name[:-2], grown), 1024 if grown else 512, common.STYLE_A / "crops" / (name + ".glb"), STAGE_TRIANGLES[grown], True)
    else:
        rng = random.Random(name)
        made = packet(name[:-6], rng) if name.endswith("_seeds") else globals()[name + "_item"](rng)
        model(name, [made], [(0, 0, 0, 0, 0.90 if name == "lettuce" else 1)], 512 if name.endswith("_seeds") else 1024, ci.OUT / (name + ".glb"), ITEM_TRIANGLES, False)


NAMES = ["garden_bed", "rain_barrel", *("%s_%d" % (c, s) for c in CROPS for s in (1, 2, 3)), *(c for c in CROPS if c != "potato"), *(c + "_seeds" for c in PACKETS)]

if __name__ == "__main__":
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else NAMES
    assert set(wanted) <= set(NAMES), "pick from: " + " ".join(NAMES)
    for wanted_name in wanted:
        make(wanted_name)
