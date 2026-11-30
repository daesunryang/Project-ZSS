"""Generate the Style A housing kit and three Blender 5.3 overview renders.

From the project root:
  blender --background --factory-startup --python-exit-code 1 --python tools/blender/assets_style_a_housing.py -- --out assets/models/style_a/buildings

Use --models-only to skip renders, or --renders <directory> to redirect them.
All geometry and vertex colours are generated here using the existing kit's
mesh helpers and studio. No images, textures or source models are read.
One Blender unit is one metre. Cladding and parapets are one metre wide.
Cladding faces -Y in Blender (+Z in Godot), on the exterior of a 0.2 m wall.
"""

import argparse
import math
import sys
from pathlib import Path

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from assets_style_a_buildings import (  # noqa: E402
    Parts, SWATCHES, bed, floor_concrete, floor_tile, floor_wood, flat_roof,
    gable, import_mesh, kitchen, mesh_object, palette_material, polish_mesh, remove_objects,
    studio, table,
)

SWATCHES.update({
    "siding": "c4aa83", "siding_shade": "aa9271", "siding_base": "9b8977",
    "shell": "ceccb6", "shell_shade": "b4b8aa", "skirt": "878b83",
    "sage": "768c7b", "ocean": "627d88",
    "brick": "a56e58", "brick_dark": "8d5a48", "brick_light": "b98268",
    "mortar": "c4aa96", "villa_trim": "ddbf9f", "terrace": "b5a08b",
    "panel": "abb2af", "panel_dark": "8b9695", "panel_trim": "ccd0c4",
    "log": "916244", "log_light": "a97b54", "log_dark": "774f37",
    "steel": "788889", "steel_dark": "617375", "steel_light": "99a5a1",
    "rubber": "363c3a", "shadow": "3c4541", "window": "6c8c8e",
    "gravel": "a8a297", "verge": "8f8c72", "soil": "78664e",
    "car_paint": "859993", "car_dark": "576d66",
})
EAVE = 2.60
CLADDING_FRONT = -.116
FLOOR_BASE = .03
FLOOR_TOP = .076
WALL_THEMES = {
    "house_siding": ("siding", "siding_shade", "siding_base", "trim", 10),
    "villa_brick": ("brick", "brick_dark", "mortar", "villa_trim", 12),
    "apartment_panel": ("panel", "panel_dark", "concrete", "panel_trim", 3),
    "trailer_metal": ("shell", "shell_shade", "skirt", "cream", 9),
    "cabin_logs": ("log", "log_dark", "log_dark", "wood_light", 9),
    "workshop_metal": ("steel", "steel_dark", "flashing", "steel_light", 5),
}


def quad(p, low, high, z_low, z_high, y, shade):
    p.add([(low, y, z_low), (high, y, z_low), (high, y, z_high),
           (low, y, z_high)], [(0, 1, 2, 3)], shade)


def cladding(p, name, window):
    body, dark, base, trim, courses = WALL_THEMES[name]
    bottom, height = (.37, 2.23) if name == "trailer_metal" else (.08, 2.52)
    if name == "villa_brick":
        quad(p, -.5, .5, bottom, EAVE, CLADDING_FRONT + .004, base)
        for course in range(courses):
            cuts = [-.5, -.31, -.04, .23, .5] if course % 2 else [-.5, -.18, .09, .36, .5]
            z = bottom + course * height / courses
            for index, (left, right) in enumerate(zip(cuts, cuts[1:])):
                shade = ("brick", "brick_light", "brick", "brick_dark")[(index + 3 * course) % 4]
                quad(p, left + .006, right - .006, z + .008, z + height / courses - .006,
                     CLADDING_FRONT, shade)
    else:
        for course in range(courses):
            z = bottom + height * course / courses
            upper = bottom + height * (course + 1) / courses
            shade = body if course % 3 != 1 else dark
            if name == "cabin_logs":
                shade = "log_light" if course % 4 == 1 else body
                ridge = CLADDING_FRONT - .043
                p.add([(-.5, CLADDING_FRONT, z), (.5, CLADDING_FRONT, z),
                       (-.5, ridge, z + .047), (.5, ridge, z + .047),
                       (-.5, ridge, upper - .041), (.5, ridge, upper - .041),
                       (-.5, CLADDING_FRONT, upper), (.5, CLADDING_FRONT, upper)],
                      [(0, 1, 3, 2), (2, 3, 5, 4), (4, 5, 7, 6)], (dark, shade, "log_light"))
            else:
                if name == "trailer_metal" and course in (2, 3):
                    shade = "sage" if course == 2 else "ocean"
                quad(p, -.5, .5, z, upper, CLADDING_FRONT, shade)
    # A folded lower lip on the open cladding sheet catches light and dirt.
    lip = min(.02, (bottom - .025) * .4)
    p.add([(-.5, CLADDING_FRONT + lip / 2, .025), (.5, CLADDING_FRONT + lip / 2, .025),
           (-.5, CLADDING_FRONT, .025 + lip), (.5, CLADDING_FRONT, .025 + lip),
           (-.5, CLADDING_FRONT, bottom), (.5, CLADDING_FRONT, bottom)],
          [(0, 1, 3, 2), (2, 3, 5, 4)], base)
    if name in ("villa_brick", "apartment_panel", "trailer_metal"):
        p.box((0, CLADDING_FRONT, EAVE - .045), (1, .065, .09), trim)
    if window:
        _window(p, 1.54 if name == "trailer_metal" else 1.59,
                .62 if name in ("apartment_panel", "workshop_metal") else .75, trim)


def _window(p, z, width, trim):
    p.box((0, -.169, z), (width, .047, .73), trim)
    p.box((0, -.197, z + .007), (width - .11, .024, .61), "window")
    p.box((0, -.218, z + .007), (.029, .022, .62), trim)
    p.box((0, -.214, z - .376), (width + .074, .14, .061), trim)


def trailer_roof(p):
    crown = [(-.5, .01), (-.46, .09), (-.33, .18), (-.15, .236),
             (.15, .236), (.33, .18), (.46, .09), (.5, .01)]
    rings = [(x, y, z) for x in (-.5, .5) for y, z in crown]
    stride = len(crown)
    faces = [(i, i + stride, i + stride + 1, i + 1) for i in range(stride - 1)]
    faces += [tuple(range(stride - 1, -1, -1)), tuple(range(stride, 2 * stride)),
              (0, stride - 1, 2 * stride - 1, stride)]
    p.add(rings, faces, ["shell_shade", "shell", "shell", "cream", "shell", "shell",
                         "shell_shade", "skirt", "skirt", "skirt"])
    for y in (-.484, .484):
        p.box((0, y, .047), (1, .026, .08), "skirt")
    p.box((-.17, .07, .25), (.083, .083, .07), "flashing")


def villa_roof(p):
    p.box((0, 0, .072), (1, 1, .144), "terrace")
    for x in (-.333, 0, .333):
        p.box((x, 0, .147), (.326, .999, .007), "tile_light" if x == 0 else "terrace")


def villa_parapet(p):
    # Centre on the edge of the terrace. Rails stop flush at corners.
    p.box((0, 0, .236), (1, .128, .184), "villa_trim")
    p.box((0, 0, .357), (1, .146, .060), "mortar")
    p.box((0, -.066, .202), (1, .025, .049), "brick_dark")


def apartment_roof(p):
    flat_roof(p)
    for x, y in ((-.27, -.21), (.23, .24)):
        p.box((x, y, .213), (.11, .10, .14), "flashing")
        p.box((x, y, .288), (.132, .119, .04), "panel_trim")
    p.box((.03, .02, .179), (.15, .11, .081), "panel_dark")


def trailer_running_gear(p):
    # Wheels sit just outside the cosmetic skirt so they read at camera distance.
    for x in (-.43, .43):
        p.cylinder((x, .07, .274), (x, -.233, .274), .268, "rubber", sides=10)
        p.cylinder((x, -.239, .274), (x, -.263, .274), .147, "steel_light", sides=10)
        p.cylinder((x, -.266, .274), (x, -.279, .274), .061, "iron", sides=8)
    p.box((0, -.086, .471), (1.65, .29, .143), "skirt")
    for x in (-1.84, 1.84):
        p.box((x, -.023, .08), (.36, .33, .16), "stone")
        p.box((x, -.032, .23), (.28, .26, .144), "concrete")
        p.box((x, -.02, .36), (.24, .22, .115), "flashing")


def trailer_step(p):
    p.box((0, -.42, .035), (.82, .62, .07), "stone")
    for y, z, depth in ((-.58, .044, .26), (-.40, .091, .26), (-.224, .138, .20)):
        p.box((0, y, z), (.77, depth, .048), "steel_dark")
        p.box((0, y - depth / 2, z + .02), (.77, .026, .031), "steel_light")


def repair_roller(p):
    # An industrial shutter graphic for an existing solid wall run.
    p.box((0, -.133, 1.195), (1, .07, 2.39), "flashing")
    p.box((0, -.184, 1.13), (.91, .055, 2.12), "steel_dark")
    for row in range(10):
        p.box((0, -.22, .18 + row * .211), (.9, .055, .172),
              "steel_light" if row % 3 else "steel")
    p.box((0, -.257, 2.238), (.985, .18, .225), "iron")
    p.box((0, -.265, .45), (.076, .056, .055), "iron")


def trailer_bed(p):
    p.box((0, 0, .189), (1.78, .715, .23), "wood_dark")
    p.box((0, 0, .338), (1.79, .73, .17), "linen")
    p.box((-.217, 0, .431), (1.30, .758, .085), "teal")
    p.box((-.23, -.331, .447), (1.32, .063, .083), "teal_light")
    p.box((.627, .035, .44), (.35, .48, .10), "cream")
    p.box((.905, 0, .351), (.051, .75, .70), "timber")
    for x in (-.71, .71):
        p.box((x, 0, .072), (.15, .59, .144), "timber")


def trailer_kitchen(p):
    p.box((0, 0, .443), (1.54, .51, .885), "cream")
    p.box((0, 0, .899), (1.58, .57, .075), "wood_dark")
    p.box((-.40, 0, .941), (.57, .43, .031), "steel_light")
    p.box((-.40, 0, .961), (.405, .29, .021), "flashing")
    p.box((-.43, .175, 1.045), (.037, .046, .189), "steel")
    p.box((-.43, .118, 1.133), (.037, .125, .041), "steel")
    for x in (.23, .53):
        p.cylinder((x, -.018, .94), (x, -.018, .974), .105, "iron", sides=8)
        p.box((x, -.272, .696), (.13, .039, .027), "flashing")


def folding_table(p):
    p.box((0, 0, .732), (.81, .53, .052), "plank_light")
    for x in (-.32, .32):
        p.cylinder((x, -.207, .019), (x, .183, .705), .022, "flashing", sides=6)
        p.cylinder((x, .194, .019), (x, -.181, .705), .022, "flashing", sides=6)
    p.box((0, -.038, .35), (.69, .045, .046), "flashing")


def cabin_stove(p):
    p.box((0, 0, .033), (.82, .73, .066), "stone")
    for x in (-.213, .213):
        for y in (-.20, .20):
            p.box((x, y, .115), (.07, .078, .16), "iron")
    p.box((0, 0, .419), (.60, .55, .471), "flashing")
    p.box((0, 0, .68), (.68, .61, .066), "iron")
    p.box((0, -.299, .423), (.40, .069, .302), "iron")
    p.box((0, -.341, .433), (.248, .025, .17), "shadow")
    p.box((0, -.357, .374), (.171, .014, .039), "ochre")
    p.box((.192, -.365, .438), (.044, .04, .11), "steel_light")
    p.cylinder((0, .123, .70), (0, .123, 2.28), .083, "iron", sides=8)


def workbench(p):
    for x in (-.72, .72):
        for y in (-.239, .239):
            p.box((x, y, .437), (.10, .10, .874), "steel_dark")
    p.box((0, 0, .275), (1.51, .53, .065), "plank_dark")
    p.box((0, 0, .914), (1.65, .66, .101), "plank_light")
    p.box((-.51, -.243, .995), (.25, .181, .10), "blue")
    p.box((-.51, -.304, 1.064), (.27, .083, .08), "flashing")
    p.box((.28, .017, .991), (.34, .12, .054), "steel")
    p.box((.42, .168, 1.008), (.30, .18, .092), "ochre")


def tool_rack(p):
    p.box((0, .141, 1.17), (.99, .079, 1.28), "plank_dark")
    for x in (-.46, .46):
        p.box((x, .04, .94), (.076, .29, 1.88), "steel_dark")
    for z in (.32, .74, 1.79):
        p.box((0, -.025, z), (1.02, .395, .067), "plank_light")
    for x, shade in ((-.30, "teal"), (.02, "ochre"), (.31, "blue")):
        p.box((x, -.04, .84), (.22, .23, .131), shade)
    for x, y, z in ((-.29, -.029, 1.35), (-.06, -.029, 1.44), (.21, -.029, 1.34)):
        p.box((x, y, z), (.05, .052, .32), "steel_light")
        p.box((x, y, z + .17), (.12, .053, .07), "iron")


def repair_car(p):
    # A compact hatchback, long axis X. Two by four tiles including clearance.
    for x in (-1.08, 1.08):
        for y in (-.74, .74):
            p.cylinder((x, y - .09, .274), (x, y + .09, .274), .274, "rubber", sides=10)
            outside = y + math.copysign(.096, y)
            p.cylinder((x, outside - .021, .274), (x, outside + .021, .274), .147, "steel_light", sides=8)
    stations = [(-1.77, .66, .42, .68), (-1.54, .79, .34, .80),
                (1.35, .79, .34, .79), (1.77, .64, .39, .64)]
    hull = [(x, sign * width, z) for x, width, low, high in stations
            for sign, z in ((-1, low), (1, low), (1, high), (-1, high))]
    faces = [(3, 2, 1, 0), (12, 13, 14, 15)]
    shades = ["car_dark", "car_dark"]
    for a in range(0, 12, 4):
        for b, shade in enumerate(("car_dark", "car_paint", "car_paint", "car_paint")):
            c = (b + 1) % 4
            faces.append((a + b, a + c, a + c + 4, a + b + 4))
            shades.append(shade)
    p.add(hull, faces, shades)
    p.add([(-1.23, -.697, .79), (1.04, -.697, .789), (1.04, .697, .789), (-1.23, .697, .79),
           (-.88, -.49, 1.31), (.35, -.49, 1.31), (.35, .49, 1.31), (-.88, .49, 1.31)],
          [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)],
          ("window", "flashing", "window", "flashing", "car_paint"))
    for y in (-.592, .592):
        p.box((-.2, y, 1.053), (.076, .057, .52), "car_dark")
        p.box((1.705, y * .88, .603), (.11, .235, .11), "cream")
        p.box((-1.75, y * .88, .607), (.081, .225, .092), "red")
    p.box((1.732, 0, .421), (.16, 1.16, .093), "flashing")
    p.box((-1.72, 0, .427), (.16, 1.19, .087), "flashing")


MODELS = {
    "roof_trailer": trailer_roof, "roof_villa": villa_roof, "roof_apartment": apartment_roof,
    "villa_parapet": villa_parapet, "trailer_running_gear": trailer_running_gear,
    "trailer_step": trailer_step, "repair_roller_door": repair_roller,
    "trailer_bed": trailer_bed, "trailer_kitchen": trailer_kitchen, "trailer_table": folding_table,
    "cabin_stove": cabin_stove, "workbench": workbench, "tool_rack": tool_rack, "repair_car": repair_car,
}
for name in WALL_THEMES:
    MODELS[name] = lambda p, name=name: cladding(p, name, False)
    MODELS[name + "_window"] = lambda p, name=name: cladding(p, name, True)


def export_models(directory):
    directory.mkdir(parents=True, exist_ok=True)
    remove_objects()
    bpy.context.scene.unit_settings.system = "METRIC"
    material = palette_material()
    for name, build in MODELS.items():
        parts = Parts()
        build(parts)
        obj = mesh_object(name, parts, material)
        budget = .55 if name.startswith("roof_") or name in WALL_THEMES or name.endswith("_window") else 1.0
        polish_mesh(obj, budget_fraction=budget)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        result = bpy.ops.export_scene.gltf(filepath=str(directory / (name + ".glb")),
                                           export_format="GLB", use_selection=True,
                                           export_texcoords=False, export_animations=False)
        if result != {"FINISHED"}:
            raise RuntimeError(f"Export failed: {name}")
        bpy.data.objects.remove(obj, do_unlink=True)


def verify_models(directory):
    remove_objects()
    count = 0
    for name in MODELS:
        path = directory / (name + ".glb")
        obj, objects = import_mesh(path)
        mesh = obj.data
        if len(mesh.color_attributes) != 1 or mesh.uv_layers or not all(
            math.isclose(normal.vector.length, 1.0, abs_tol=1e-4) for normal in mesh.corner_normals
        ):
            raise RuntimeError(f"Expected a vertex palette and valid normals: {name}")
        size = " x ".join(f"{extent:.3f}" for extent in obj.dimensions)
        print(f"[verify] {name}: {path.stat().st_size} B, {size} m, {len(mesh.polygons)} triangles")
        count += len(mesh.polygons)
        for obj in objects:
            bpy.data.objects.remove(obj, do_unlink=True)
    print(f"[verify] {len(MODELS)} GLBs, {count} triangles")


class Overview:
    """Small study layouts rendered with the same meshes and scale as the game."""

    def __init__(self, size, focus, direction, scale):
        self.scene = studio(focus, direction, scale)
        self.scene.render.resolution_x = 1600
        self.scene.render.resolution_y = 900
        self.material = palette_material()
        self.add("Backdrop", lambda p: p.box((0, 0, -.49), (130, 130, .18), "backdrop"))
        self.add("Terrain", lambda p: p.box((0, 0, -.20), (*size, .40), "verge"))

    def add(self, name, build=None, at=(0, 0, 0), scale=(1, 1, 1), yaw=0.0):
        parts = Parts()
        (build if build is not None else MODELS[name])(parts)
        obj = mesh_object(name, parts, self.material)
        obj.location = at
        obj.scale = scale
        obj.rotation_euler.z = yaw

    def paving(self, at, size, shade="gravel"):
        self.add("Paving", lambda p: p.box((0, 0, .01), (*size, .020), shade), (*at, 0))

    def tree(self, x, y, height):
        def make(p):
            p.cylinder((0, 0, 0), (0, 0, .84), .051, "wood_dark", sides=7)
            for z, radius, tip, swatch in ((.31, .25, .75, "leaf"),
                                           (.51, .20, .88, "leaf_light"),
                                           (.68, .15, 1.0, "leaf")):
                ring = [(radius * math.cos(i * math.tau / 7), radius * math.sin(i * math.tau / 7), z)
                        for i in range(7)]
                p.add(ring + [(0, 0, tip)], [(i, (i + 1) % 7, 7) for i in range(7)], swatch)
        self.add("Pine", make, (x, y, 0), (height,) * 3)

    def plant(self, x, y, length):
        def make(p):
            p.box((0, 0, .10), (length, .52, .20), "stone")
            p.box((0, 0, .204), (length - .11, .414, .025), "soil")
            for index in range(max(1, int(length * 3))):
                t = -.5 + (index + .5) / max(1, int(length * 3))
                p.cylinder((t * length, .035 * (-1) ** index, .20),
                           (t * length, .035 * (-1) ** index, .38 + .06 * (index % 3)),
                           .143, ("leaf", "leaf_light")[index % 2], sides=5)
        self.add("Planter", make, (x, y, 0))

    def lot(self, origin, parts, theme, roof="gable", doors=(), open_front=False, floor=floor_wood, repair=False):
        x0, y0 = origin
        tiles = {(u, v) for x, y, w, d in parts for u in range(x, x + w) for v in range(y, y + d)}
        narrow = roof == "roof_trailer"
        along_y = max(y + d for x, y, w, d in parts) > max(x + w for x, y, w, d in parts)
        for x, y, width, depth in parts:
            x_at, y_at = x0 + x + width / 2, y0 + y + depth / 2
            self.add("Floor", floor, (x_at, y_at, FLOOR_BASE), (width, depth, 1))
            if roof != "open":
                span = .38 if len(parts) == 1 and roof != "roof_villa" else 0
                roof_width, roof_depth = width + span, depth + span
                yaw = 0
                if roof in ("gable", "slate", "roof_trailer") and along_y:
                    roof_width, roof_depth = roof_depth, roof_width
                    yaw = math.pi / 2
                roof_at = (x_at, y_at, EAVE)
                if roof in ("gable", "slate"):
                    height = min(2.45, max(.75, roof_depth * .21))
                    palette = ("roof_alt", "roof_rim") if roof == "gable" else ("blue", "flashing")
                    self.add("Gable", lambda p: gable(p, *palette), roof_at, (roof_width, roof_depth, height), yaw)
                else:
                    self.add(roof, at=roof_at, scale=(roof_width, roof_depth, 1), yaw=yaw)
        for u, v in sorted(tiles):
            for side, (dx, dy) in enumerate(((0, -1), (1, 0), (0, 1), (-1, 0))):
                if (u + dx, v + dy) in tiles:
                    continue
                at = (x0 + u + .5 + dx * .5, y0 + v + .5 + dy * .5, 0)
                yaw = side * math.pi / 2
                if roof == "roof_villa":
                    self.add("villa_parapet", at=(*at[:2], EAVE), yaw=yaw)
                if open_front and side in (0, 1):
                    continue
                if repair and side == 0 and u in (2, 3, 4):
                    if u == 3:
                        self.add("repair_roller_door", at=at, yaw=yaw, scale=(3, 1, 1))
                    continue
                if (u, v, side) in doors:
                    self.add("Door", self.door, at, yaw=yaw)
                    if narrow:
                        self.add("trailer_step", at=at, yaw=yaw)
                    continue
                suffix = "_window" if (u + v) % 3 == 1 else ""
                self.add(theme + suffix, at=at, yaw=yaw)
        if narrow:
            self.add("trailer_running_gear", at=(x0 + parts[0][2] / 2, y0, 0))
            self.add("trailer_running_gear", at=(x0 + parts[0][2] / 2, y0 + parts[0][3], 0), yaw=math.pi)

    @staticmethod
    def door(p):
        p.box((0, 0, 1.3), (1, .2, 2.60), "trim")
        p.box((0, -.115, 1.143), (.75, .068, 2.21), "teal")
        p.box((0, -.152, 1.69), (.48, .018, .51), "glass")
        p.box((.257, -.164, 1.06), (.091, .046, .049), "ochre")

    def partition(self, at, width, yaw=0.0, height=1.44):
        self.add("Partition", lambda p: p.box((0, 0, height / 2), (width, .18, height),
                                               "villa_trim"), (*at, FLOOR_TOP), yaw=yaw)

    def furnish(self, furnishings):
        for name, x, y, yaw in furnishings:
            legacy = {"bed": bed, "kitchen": kitchen, "table": table}
            self.add(name, legacy.get(name), (x, y, FLOOR_TOP), yaw=yaw)

    def save(self, directory, name):
        self.scene.render.filepath = str(directory / ("housing_overview_" + name + ".png"))
        bpy.ops.render.render(write_still=True)


def render_overviews(directory):
    directory.mkdir(parents=True, exist_ok=True)

    trailers = Overview((29, 21), (0, -.15, .5), (6, -10, 10), 35)
    trailers.paving((0, -4.7), (27.5, 3.5))
    trailers.paving((-9.5, -.85), (1.15, 4.7))
    trailers.paving((8.15, -1.61), (1.15, 3.25))
    trailers.lot((-13, 2.1), [(0, 0, 11, 3)], "trailer_metal",
                 "roof_trailer", doors=[(3, 0, 0)])
    trailers.lot((-.35, .5), [(0, 0, 12, 6)], "trailer_metal",
                 "roof_trailer", doors=[(8, 0, 0)])
    trailers.lot((-10.3, -9.6), [(0, 0, 11, 3)], "trailer_metal", "open", open_front=True)
    trailers.partition((-5.3, -8.1), 3, math.pi / 2)
    trailers.furnish([("trailer_bed", -8.4, -8.0, 0), ("trailer_kitchen", -3.8, -7.3, 0),
                       ("trailer_table", -.6, -8.1, 0)])
    for x, y, height in ((-13.1, 6.8, 3.1), (-8.5, 7.6, 4.0), (3, 8.2, 3.3),
                         (11.7, 7.75, 4.2), (12.35, -8.0, 2.3)):
        trailers.tree(x, y, height)
    for x, y in ((-10.5, .5), (-3.6, -1.6), (5.8, -1.6), (9.4, -8.5)):
        trailers.plant(x, y, 1.7)
    trailers.save(directory, "trailer_park")

    homes = Overview((37, 30), (0, -.45, 1.2), (5, -10, 12), 49)
    homes.paving((0, -.55), (35, 2.7), "gravel")
    homes.paving((-3.0, -5.0), (1.55, 8.9), "concrete")
    homes.paving((3.8, 5.5), (1.45, 9.6), "concrete")
    homes.lot((-16.3, 3.5), [(0, 0, 11, 3), (0, 3, 5, 4)], "villa_brick",
              "roof_villa", doors=[(2, 0, 0), (8, 0, 0)], floor=floor_tile)
    homes.lot((-.95, 4.2), [(0, 0, 16, 7)], "apartment_panel",
              "roof_apartment", doors=[(6, 0, 0), (15, 3, 1)])
    homes.lot((-16, -11.5), [(0, 3, 10, 4), (0, 0, 3, 3)], "house_siding", "gable",
              doors=[(6, 3, 0)])
    homes.lot((1.5, -12.5), [(0, 4, 12, 4), (0, 0, 4, 4), (9, 0, 3, 4)],
              "house_siding", "slate", doors=[(6, 4, 0)])
    homes.plant(7.8, -10.85, 2.55)
    for x, y in ((-14.6, 2.1), (-8.8, 2.1), (-12.1, -2.9), (12.4, 2.54)):
        homes.plant(x, y, 2.15)
    for x, y, height in ((-15, 12, 3.4), (-2.75, 10.8, 3.7), (16, 9, 3.8),
                         (16.6, -10.8, 3.7), (16.9, -9.4, 2.7), (-2.6, -9.9, 3.6)):
        homes.tree(x, y, height)
    homes.save(directory, "villa_and_footprints")

    shops = Overview((34, 23), (0, -.6, .8), (5, -11, 12), 42)
    shops.paving((5.3, -3.9), (20.4, 11.5), "gravel")
    shops.lot((-15.9, 1.3), [(0, 0, 7, 3), (0, 3, 4, 3)], "cabin_logs", "slate",
              doors=[(2, 0, 0)])
    shops.lot((-14.9, -7.9), [(0, 0, 6, 4)], "cabin_logs", "open", open_front=True)
    shops.lot((-5.6, -7.9), [(0, 0, 8, 6)], "workshop_metal", "open", open_front=True,
              floor=floor_concrete)
    shops.partition((.2, -4.7), 3.8, math.pi / 2)
    shops.lot((5.5, -7.9), [(0, 0, 9, 6)], "workshop_metal", "open", repair=True,
              doors=[(6, 0, 0)], floor=floor_concrete)
    shops.furnish([("cabin_stove", -11.75, -5.22, 0), ("bed", -13.65, -6.92, math.pi / 2),
                    ("table", -10.0, -6.7, 0), ("workbench", -3.25, -2.68, 0),
                    ("tool_rack", -4.88, -3.1, 0), ("workbench", -.92, -4.13, math.pi / 2),
                    ("tool_rack", 1.65, -2.7, 0), ("repair_car", 9.45, -4.55, .19),
                    ("workbench", 12.75, -2.63, 0)])
    for x, y, height in ((-15.8, -1.35, 3.45), (-14.3, 8.7, 4.5), (-9.3, 8.3, 3.6),
                         (-6.75, 2.8, 4.5), (-5.7, 5.1, 3.6), (15.0, 2.2, 3.2)):
        shops.tree(x, y, height)
    shops.paving((-7.9, -6.5), (1.4, 4.8), "path")
    shops.save(directory, "cabin_and_shops")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=Path("assets/models/style_a/buildings"))
    parser.add_argument("--renders", type=Path, default=Path("art/samples/assets_style_a"))
    parser.add_argument("--models-only", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    export_models(args.out.resolve())
    verify_models(args.out.resolve())
    if not args.models_only:
        render_overviews(args.renders.resolve())


if __name__ == "__main__":
    main()
