"""Build the procedural Style A yard models and three 1600x900 studies.

Run from the project root with Blender 5.3:
  blender --background --factory-startup --python-exit-code 1 --python tools/blender/assets_style_a_yards.py -- --out assets/models/style_a/yards

Use --models-only to skip the studies or --renders <directory> to redirect them.
One unit is one metre. Panels measure 2 m along local X; flat tiles are 1 m square.
"""

import argparse
import math
import sys
from pathlib import Path

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from assets_style_a_housing import (  # noqa: E402
    Overview, Parts, SWATCHES, import_mesh, mesh_object, palette_material, remove_objects,
)

SWATCHES.update({
    "lawn": "829063", "lawn_light": "8d996a", "lawn_dark": "78875b",
    "pebble": "b8a78f", "cement_joint": "938d82", "block": "b3a38c",
    "block_shadow": "9c8c77", "wire": "89968f", "galvanized": "687873",
    "plastic": "7a948a", "plastic_edge": "90a499", "petal": "be725a",
    "petal_light": "d7a36e", "bin": "586e62", "bin_lid": "45594f",
    "cargo": "777f69", "cargo_edge": "525f55", "gas": "b7a99c",
})


def wood_fence(p):
    for z in (.29, .56):
        p.box((0, .035, z), (2, .068, .085), "wood_dark")
    p.box((-.94, 0, .405), (.12, .16, .81), "timber")
    for i in range(8):
        x = -.75 + i * .233
        z = .67 + .023 * (i % 3)
        p.add([(x + dx, y, height) for y in (-.059, -.011)
               for dx, height in ((-.067, .09), (.067, .09), (.067, z),
                                  (0, z + .073), (-.067, z))],
              [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5),
               *((i, i + 5, (i + 1) % 5 + 5, (i + 1) % 5) for i in range(5))],
              ("plank_light", "plank", "wood_dark", "plank_dark", "plank",
               "plank_light", "plank_dark"))


def block_wall(p):
    p.box((0, 0, .26), (2, .23, .52), "block_shadow")
    for row in range(3):
        joints = (-1, -.5, 0, .5, 1) if row % 2 == 0 else (-1, -.75, -.25, .25, .75, 1)
        for i, (low, high) in enumerate(zip(joints, joints[1:])):
            p.box(((low + high) / 2, 0, .105 + row * .16), (high - low - .012, .26, .146),
                  ("block", "stone", "block", "block_shadow")[(row + i) % 4])
    p.box((0, 0, .563), (2, .36, .086), "villa_trim")


def chain_fence(p):
    p.box((-.94, 0, .41), (.12, .12, .82), "galvanized")
    for z in (.13, .73):
        p.box((0, 0, z), (2, .049, .047), "galvanized")
    for direction in (-1, 1):
        for i in range(-3, 14):
            start = -.99 + i * .20
            low = max(-.99, min(start, start + direction * .60))
            high = min(.99, max(start, start + direction * .60))
            if high - low > .02:
                z0 = .13 + (low - start) * direction
                z1 = .13 + (high - start) * direction
                ribbon = [(low, .008 * direction, z0 - .008),
                          (high, .008 * direction, z1 - .008),
                          (high, .008 * direction, z1 + .008),
                          (low, .008 * direction, z0 + .008)]
                p.add(ribbon + ribbon, [(0, 1, 2, 3), (7, 6, 5, 4)], "wire")


def lawn(p):
    p.add([(-.5, -.5, 0), (.5, -.5, 0), (.5, .5, 0), (-.5, .5, 0),
           (-.21, -.18, 0), (.26, -.05, 0), (.07, .28, 0)],
          [(0, 1, 5, 4), (1, 2, 5), (2, 3, 6, 5), (3, 0, 4, 6), (4, 5, 6)],
          ("lawn", "lawn_dark", "lawn", "lawn", "lawn_light"))


def gravel_drive(p):
    p.box((0, 0, .004), (1, 1, .008), "gravel")
    for i in range(18):
        x = ((i * 37) % 97) / 108 - .44
        y = ((i * 53 + 16) % 89) / 105 - .43
        size = .017 + (i % 4) * .008
        p.add([(x - size, y + size / 2, .009), (x, y - size / 2, .009),
               (x + size, y, .009)], [(0, 1, 2)], ("pebble", "verge", "concrete")[i % 3])


def concrete_drive(p):
    p.box((0, 0, .003), (1, 1, .006), "cement_joint")
    for y, color in ((-.335, "concrete"), (0, "tile_light"), (.335, "concrete")):
        p.box((0, y, .006), (.976, .322, .012), color)


def mailbox(p):
    p.box((0, 0, .31), (.093, .09, .62), "wood_dark")
    arc = [(-.146, .59), (.146, .59), (.146, .72), (.101, .81),
           (0, .842), (-.101, .81), (-.146, .72)]
    p.add([(x, y, z) for y in (-.24, .24) for x, z in arc],
          [(0, 1, 2, 3, 4, 5, 6), (13, 12, 11, 10, 9, 8, 7),
           *((i, i + 7, (i + 1) % 7 + 7, (i + 1) % 7) for i in range(7))],
          ("teal_light", "teal", *("teal" for _ in range(7))))
    p.box((0, -.251, .746), (.073, .035, .024), "iron")
    p.box((.154, -.085, .789), (.023, .032, .166), "red")
    p.box((.154, -.135, .859), (.023, .123, .05), "red_light")


def foliage(p, center, size, phase=0):
    x, y, z = center
    width, depth, height = size
    ring = [(x + width * math.cos(i * math.tau / 7 + phase),
             y + depth * math.sin(i * math.tau / 7 + phase),
             z + (.05 if i % 3 == 0 else 0)) for i in range(7)]
    faces = [(i, (i + 1) % 7, 7) for i in range(7)]
    faces.extend(((i + 1) % 7, i, 8) for i in range(7))
    p.add(ring + [(x + width * .15, y, z + height), (x, y, z - height * .46)],
          faces, [("leaf", "leaf_light")[(i + 1) % 3 == 0] for i in range(7)] + ["leaf"] * 7)


def shrub(p):
    foliage(p, (-.25, .01, .13), (.29, .27, .29))
    foliage(p, (.19, -.08, .16), (.33, .29, .34), .3)
    foliage(p, (.03, .16, .22), (.29, .27, .36), .5)


def small_tree(p):
    p.cylinder((0, 0, 0), (.06, .03, 1.77), .081, "wood_dark", sides=6)
    p.cylinder((.03, .02, .89), (-.37, .01, 1.64), .053, "timber", sides=5)
    foliage(p, (-.36, .01, 1.54), (.56, .51, .49), .4)
    foliage(p, (.32, .09, 1.75), (.54, .55, .53))
    foliage(p, (.02, -.13, 2.03), (.55, .49, .53), .2)


def flowerbed(p):
    p.box((0, 0, .099), (1.75, .56, .198), "stone")
    p.box((0, 0, .193), (1.61, .43, .028), "soil")
    for i in range(6):
        x, y = -.66 + i * .26, .06 * (-1) ** i
        foliage(p, (x, y, .27), (.14, .11, .13 + .035 * (i % 3)), i)
        if i != 2:
            p.cylinder((x, y, .37), (x, y, .43 + .025 * (i % 3)), .052,
                       ("petal", "petal_light")[i % 2], sides=5)


def bike_rack(p):
    p.box((0, 0, .035), (1.65, .67, .07), "concrete")
    for x in (-.57, 0, .57):
        points = [(x, -.24, .07), (x, -.24, .52), (x, -.15, .65),
                  (x, .15, .65), (x, .24, .52), (x, .24, .07)]
        for start, end in zip(points, points[1:]):
            p.cylinder(start, end, .033, "galvanized", sides=5)


def trash_bin(p):
    p.box((0, 0, .456), (.56, .58, .77), "bin")
    p.box((0, 0, .861), (.61, .61, .078), "bin_lid")
    p.box((0, -.267, .906), (.22, .06, .04), "galvanized")
    for x in (-.235, .235):
        p.cylinder((x - .048, .215, .103), (x + .048, .215, .103), .101, "iron", sides=8)
    p.box((0, .309, .766), (.39, .098, .046), "bin_lid")


def clothesline(p):
    for x in (-1.11, 1.11):
        p.box((x, 0, .8), (.073, .07, 1.6), "wood_dark")
        p.box((x, 0, 1.571), (.063, .51, .061), "timber")
    for y in (-.19, .19):
        for a, b in ((-1.11, 0), (0, 1.11)):
            p.cylinder((a, y, 1.59 - .075 * (a == 0)), (b, y, 1.59 - .075 * (b == 0)),
                       .01, "iron", sides=5)
    for x, y, width, length, swatch in ((-.60, -.19, .46, .54, "linen"),
                                         (.23, -.19, .39, .45, "plastic"),
                                         (.45, .19, .48, .62, "cream")):
        points = [(x - width / 2, y, 1.54), (x + width / 2, y, 1.54),
                  (x + width * .47, y + .07, 1.54 - length),
                  (x, y + .12, 1.52 - length), (x - width * .46, y + .04, 1.54 - length)]
        faces = [(0, 1, 3), (1, 2, 3), (0, 3, 4)]
        back = [tuple(i + 5 for i in reversed(face)) for face in faces]
        p.add(points + points, faces + back, swatch)
        for dx in (-width * .35, width * .35):
            p.box((x + dx, y, 1.558), (.033, .04, .074), "wood_light")


def plastic_chair(p):
    p.box((0, 0, .425), (.54, .49, .058), "plastic")
    for x in (-.218, .218):
        for y in (-.19, .19):
            p.cylinder((x * 1.2, y * 1.24, 0), (x, y, .46), .035, "plastic", sides=5)
        p.cylinder((x, .18, .44), (x, .274, .834), .032, "plastic_edge", sides=5)
        p.box((x, -.08, .562), (.061, .06, .23), "plastic")
        p.box((x, .064, .681), (.067, .39, .041), "plastic_edge")
    for z in (.55, .62, .69, .76, .83):
        p.box((0, .18 + (z - .44) * .24, z), (.47, .049, .03), "plastic")


def gas_cylinder(p):
    p.cylinder((0, 0, .055), (0, 0, .48), .168, "gas", sides=10)
    p.cylinder((0, 0, 0), (0, 0, .108), .126, "steel_dark", sides=10)
    p.cylinder((0, 0, .461), (0, 0, .529), .129, "gas", sides=10)
    p.cylinder((0, 0, .529), (0, 0, .591), .039, "ochre", sides=6)
    p.box((0, 0, .602), (.11, .041, .032), "iron")
    for x in (-.072, .072):
        p.box((x, 0, .57), (.028, .119, .114), "steel")
    p.box((0, .047, .622), (.164, .031, .029), "steel")


def cargo_container(p):
    p.box((0, 0, .73), (2.95, 1.49, 1.42), "cargo")
    for y in (-.753, .753):
        for i in range(13):
            p.box((-1.32 + i * .22, y, .74), (.092, .045, 1.29), "cargo_edge")
        for z in (.065, 1.426):
            p.box((0, y, z), (3.05, .094, .102), "cargo_edge")
    for x in (-1.48, 1.48):
        for y in (-.755, .755):
            p.box((x, y, .745), (.107, .107, 1.49), "cargo_edge")
    for y in (-.35, .35):
        p.box((1.489, y, .751), (.044, .671, 1.302), "cargo")
        p.box((1.523, y, .751), (.035, .032, 1.275), "galvanized")
        p.box((1.537, y - .078, .658), (.042, .16, .031), "steel_light")


def pallet_stack(p):
    for tier in range(3):
        z = .13 * tier
        for y in (-.36, 0, .36):
            p.box((.022 * tier, y, z + .048), (1.19, .091, .096), "wood_dark")
        for i in range(5):
            p.box((.025 * tier - .465 + i * .232, 0, z + .112), (.17, .87, .032),
                  ("plank", "timber")[i % 2])


MODELS = {build.__name__: build for build in (
    wood_fence, block_wall, chain_fence, lawn, gravel_drive, concrete_drive,
    mailbox, shrub, small_tree, flowerbed, bike_rack, trash_bin, clothesline,
    plastic_chair, gas_cylinder, cargo_container, pallet_stack,
)}


def export_and_verify(directory):
    directory.mkdir(parents=True, exist_ok=True)
    remove_objects()
    bpy.context.scene.unit_settings.system = "METRIC"
    material = palette_material()
    for name, build in MODELS.items():
        parts = Parts()
        build(parts)
        obj = mesh_object(name, parts, material)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        result = bpy.ops.export_scene.gltf(filepath=str(directory / (name + ".glb")),
                                           export_format="GLB", use_selection=True,
                                           export_texcoords=False, export_animations=False)
        bpy.data.objects.remove(obj, do_unlink=True)
        if result != {"FINISHED"}:
            raise RuntimeError(f"Export failed: {name}")
    total = 0
    for name in MODELS:
        path = directory / (name + ".glb")
        obj, objects = import_mesh(path)
        mesh = obj.data
        if len(mesh.materials) != 1 or not mesh.color_attributes or any(
            mesh.corner_normals[i].vector.dot(face.normal) < .999
            for face in mesh.polygons for i in face.loop_indices
        ):
            raise RuntimeError(f"Expected one flat vertex-colored surface: {name}")
        if name in {"wood_fence", "block_wall", "chain_fence"} and obj.dimensions.z > .9:
            raise RuntimeError(f"Fence over 0.9 m: {name}")
        size = " x ".join(f"{extent:.3f}" for extent in obj.dimensions)
        print(f"[verify] {name}: {path.stat().st_size} B, {size} m, {len(mesh.polygons)} triangles")
        total += len(mesh.polygons)
        for obj in objects:
            bpy.data.objects.remove(obj, do_unlink=True)
    print(f"[verify] {len(MODELS)} GLBs, {total} triangles")


class YardStudy(Overview):
    def place(self, asset, x, y, yaw=0, scale=(1, 1), height=0):
        self.add(asset, MODELS[asset], (x, y, height), (*scale, 1), yaw)

    def run(self, asset, start, end):
        dx, dy = (end[i] - start[i] for i in range(2))
        length = math.hypot(dx, dy)
        count = max(1, round(length / 2))
        for i in range(count):
            t = (i + .5) / count
            self.place(asset, start[0] + dx * t, start[1] + dy * t,
                       math.atan2(dy, dx), (length / (2 * count), 1))

    def save(self, directory, name):
        self.scene.render.filepath = str(directory / ("yards_overview_" + name + ".png"))
        bpy.ops.render.render(write_still=True)


def render_studies(directory):
    directory.mkdir(parents=True, exist_ok=True)
    homes = YardStudy((29, 21), (0, -.15, .9), (5, -10, 11), 32)
    homes.paving((0, -8.5), (28, 3.2), "path")
    homes.lot((-11, -.8), [(0, 2, 9, 4), (0, 0, 3, 2)], "house_siding", doors=[(5, 2, 0)])
    homes.lot((3, .2), [(0, 0, 8, 5)], "house_siding", "slate", doors=[(3, 0, 0)])
    for x, y, wx, wy in ((-6.5, -2.6, 12.1, 3.7), (-6.5, 6, 12.1, 1.6),
                          (-1.24, 2.1, 1.51, 6.1), (-11.74, 2.1, 1.48, 6.1),
                          (7, -2.7, 11.2, 5.8), (2.18, 2.7, 1.6, 5),
                          (11.81, 2.7, 1.6, 5), (7, 6.1, 11.2, 1.8)):
        homes.place("lawn", x, y, scale=(wx, wy), height=.003)
    for asset, x, y, width, length in (("concrete_drive", -5.5, -2.9, 1.56, 8),
                                        ("gravel_drive", 6.5, -3.4, 1.55, 7)):
        homes.place(asset, x, y, scale=(width, length), height=.012)
    for start, end in (((-12.5, -4.4), (-6.55, -4.4)), ((-4.45, -4.4), (-.5, -4.4)),
                       ((-.5, -4.4), (-.5, 6.7)), ((-12.5, -4.4), (-12.5, 6.7)),
                       ((-12.5, 6.7), (-.5, 6.7)), ((1.4, -5.3), (5.45, -5.3)),
                       ((7.56, -5.3), (12.6, -5.3)), ((12.6, -5.3), (12.6, 6.7)),
                       ((1.4, 6.7), (12.6, 6.7)), ((1.4, -5.3), (1.4, 6.7))):
        homes.run("wood_fence", start, end)
    for asset, x, y in (("mailbox", -6.86, -4.91), ("mailbox", 7.89, -5.77),
                        ("small_tree", -10.72, -2.56), ("small_tree", 11.47, -2.46),
                        ("shrub", -2.52, -2.69), ("shrub", 3.58, -2.92),
                        ("shrub", 10.14, -2.7)):
        homes.place(asset, x, y)
    homes.save(directory, "housing")

    villas = YardStudy((28, 19), (0, -.4, .65), (5, -10, 11), 31)
    villas.paving((0, -7.2), (27, 2.8), "path")
    villas.lot((-11.5, -.3), [(0, 0, 11, 4), (0, 4, 5, 2)], "villa_brick",
               "roof_villa", doors=[(2, 0, 0), (8, 0, 0)])
    villas.lot((3, .6), [(0, 0, 9, 5)], "villa_brick", "roof_villa", doors=[(3, 0, 0)])
    for x, y in ((-9, -3.02), (-3, -3.02), (6.5, -2.55)):
        villas.place("concrete_drive", x, y, scale=(1.4, 5.54), height=.014)
    for start, end in (((-12.35, -3.97), (-10.06, -3.97)), ((-7.94, -3.97), (-4.06, -3.97)),
                       ((-1.94, -3.97), (.38, -3.97)), ((-12.35, -3.97), (-12.35, 5.7)),
                       ((1.9, -3.63), (5.45, -3.63)), ((7.55, -3.63), (12.9, -3.63)),
                       ((12.9, -3.63), (12.9, 5.7))):
        villas.run("block_wall", start, end)
    for asset, x, y in (("flowerbed", -6, -2.33), ("flowerbed", -.11, -2.48),
                        ("flowerbed", 4.17, -2.42), ("bike_rack", -10.76, -2.1),
                        ("bike_rack", 9.1, -2.48), ("trash_bin", -1.31, -1.38),
                        ("trash_bin", 11.01, -2.06), ("small_tree", 1.31, 2.6)):
        villas.place(asset, x, y)
    villas.save(directory, "villa")

    trailers = YardStudy((29, 19), (0, -.25, .66), (5, -10, 11), 32)
    trailers.paving((0, -6.25), (28, 3.5))
    trailers.lot((-12.9, -.75), [(0, 0, 11, 3)], "trailer_metal", "roof_trailer",
                 doors=[(3, 0, 0)])
    trailers.lot((.45, -.39), [(0, 0, 12, 6)], "trailer_metal", "roof_trailer",
                 doors=[(8, 0, 0)])
    for x, bottom in ((-9.4, -.75), (8.95, -.39)):
        trailers.place("gravel_drive", x, (bottom - 4.5) / 2, scale=(1.43, bottom + 4.5),
                       height=.012)
    for start, end in (((-13.5, -4.13), (-10.43, -4.13)), ((-8.38, -4.13), (-5.6, -4.13)),
                       ((-13.5, -4.13), (-13.5, 1.6)), ((.13, -4.06), (4.8, -4.06)),
                       ((10.02, -4.06), (13.2, -4.06)), ((13.2, -4.06), (13.2, 2.1))):
        trailers.run("chain_fence", start, end)
    for asset, x, y in (("clothesline", -5.73, -2.91), ("clothesline", 4.49, -2.92),
                        ("plastic_chair", -10.86, -2.48), ("plastic_chair", 10.37, -2.36),
                        ("gas_cylinder", -7.66, -1.93), ("gas_cylinder", 11.31, -1.72),
                        ("small_tree", -7.09, 4.85), ("shrub", 1.42, -2.45)):
        trailers.place(asset, x, y)
    trailers.save(directory, "trailer")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=Path("assets/models/style_a/yards"))
    parser.add_argument("--renders", type=Path, default=Path("art/samples/assets_style_a"))
    parser.add_argument("--models-only", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    export_and_verify(args.out.resolve())
    if not args.models_only:
        render_studies(args.renders.resolve())


if __name__ == "__main__":
    main()
