"""Export and check the Style A building kit in Blender 5.3.

From the project root:
  blender --background --factory-startup --python-exit-code 1 --python tools/blender/assets_style_a_buildings.py

Use -- --verify-only to reimport the kit without rewriting it. The optional
--layouts argument takes the presentation's JSON sample layouts for rendering.
"""

import argparse
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector


sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from assets_style_a import ROUGHNESS, aged_color, polish_mesh, weather_color  # noqa: E402


# Palette from the original Style A kit, with matching muted fabric and enamel.
SWATCHES = {
    "wall": "d3b47d", "trim": "f1d9a9", "backdrop": "b2bdb6",
    "grass": "86945e", "grass_dark": "778652", "path": "c9a780",
    "concrete": "aaa49a", "tile_light": "b8b2a7", "stone": "999589", "grout": "9b968d",
    "roof": "a75038", "roof_alt": "b85d40", "roof_rim": "71382e",
    "slate_light": "626e74", "flashing": "515a55", "tar": "6d7672", "iron": "424845",
    "timber": "a9784d", "wood_light": "c08d57", "wood_dark": "755237",
    "plank": "b08c65", "plank_light": "bd9a72", "plank_dark": "a58160",
    "teal": "4b7770", "teal_light": "5c8d7f", "blue": "525d65",
    "glass": "8bb3b5", "red": "a34b38", "red_light": "bc6049",
    "cream": "e9d7ba", "linen": "c8bca2", "ochre": "d19a56",
    "hay": "b89e58", "leaf": "547f54", "leaf_light": "779855",
}


FACADES = {base + suffix for base in ("house_siding", "villa_brick", "apartment_panel",
                                     "trailer_metal", "cabin_logs", "workshop_metal")
           for suffix in ("", "_window")}


class Parts:
    """Flat faces with one swatch per polygon, baked to a single material."""

    def __init__(self):
        self.vertices = []
        self.faces = []
        self.colors = []

    def add(self, vertices, faces, colors):
        offset = len(self.vertices)
        self.vertices.extend(vertices)
        self.faces.extend(tuple(offset + i for i in face) for face in faces)
        self.colors.extend([colors] * len(faces) if isinstance(colors, str) else colors)

    def box(self, center, size, swatch):
        x, y, z = (value / 2 for value in size)
        vertices = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z),
                    (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
        self.add([tuple(a + b for a, b in zip(center, v)) for v in vertices],
                 [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4),
                  (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], swatch)

    def cylinder(self, start, end, radius, swatch, sides=8):
        axis = Vector(end) - Vector(start)
        turn = axis.to_track_quat("Z", "Y")
        vertices = []
        for center in (start, end):
            for i in range(sides):
                angle = math.tau * (i + 0.5) / sides
                vertices.append(tuple(Vector(center) + turn @ Vector(
                    (radius * math.cos(angle), radius * math.sin(angle), 0))))
        faces = [tuple(reversed(range(sides))), tuple(range(sides, 2 * sides))]
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((i, j, sides + j, sides + i))
        self.add(vertices, faces, swatch)


def palette_material():
    mat = bpy.data.materials.new("Style A building palette")
    nodes = mat.node_tree.nodes
    shader = nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = ROUGHNESS
    colors = nodes.new("ShaderNodeVertexColor")
    colors.layer_name = "Palette"
    mat.node_tree.links.new(colors.outputs["Color"], shader.inputs["Base Color"])
    return mat


def mesh_object(name, parts, material):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(parts.vertices, [], parts.faces)
    mesh.update()
    mesh.materials.append(material)
    corners = mesh.color_attributes.new(name="Palette", type="BYTE_COLOR", domain="CORNER")
    palette = {key: aged_color(value) for key, value in SWATCHES.items()}
    exposure = "roof" if name.startswith("roof_") else "wall" if name in FACADES else None
    for polygon, key in zip(mesh.polygons, parts.colors):
        for index in polygon.loop_indices:
            point = mesh.vertices[mesh.loops[index].vertex_index].co
            corners.data[index].color = weather_color(palette[key], point, exposure)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def gable(p, tiles, edge):
    # Unit footprint, origin at eaves, ridge along X. The closed gable
    # ends have their own swatch. The ridge is raised by the client.
    p.add([(-.5, -.5, 0), (.5, -.5, 0), (.5, .5, 0), (-.5, .5, 0),
           (-.5, 0, 1), (.5, 0, 1)],
          [(3, 2, 1, 0), (0, 1, 5, 4), (4, 5, 2, 3), (0, 4, 3), (1, 2, 5)],
          (edge, tiles, edge, "wall", "trim"))
    accent = "slate_light" if tiles == "blue" else "roof"
    for i in range(12):
        left, right = -.5 + i / 12 + .002, -.5 + (i + 1) / 12 - .002
        swatch = accent if i % 4 == 1 else tiles
        p.add([(left, -.491, .022), (right, -.491, .022), (right, -.008, .988), (left, -.008, .988),
               (left, .008, .988), (right, .008, .988), (right, .491, .022), (left, .491, .022)],
              [(0, 1, 2, 3), (4, 5, 6, 7)], swatch)
    for y in (-.49, .49):
        p.box((0, y, 0), (1, .022, .044), edge)
    p.box((0, 0, 1.006), (1, .023, .018), edge)


def flat_roof(p):
    p.box((0, 0, .06), (1, 1, .12), "flashing")
    p.box((0, 0, .124), (.985, .985, .018), "tar")
    for y in (-.488, .488):
        p.box((0, y, .16), (1, .024, .12), "stone")
    for x in (-.488, .488):
        p.box((x, 0, .16), (.024, .952, .12), "stone")


def slab_top(p, left, right, bottom, top, swatch):
    p.add([(left, bottom, .046), (right, bottom, .046), (right, top, .046),
           (left, top, .046)], [(0, 1, 2, 3)], swatch)


def floor_wood(p):
    p.box((0, 0, .022), (1, 1, .044), "wood_dark")
    rows = 15
    for row in range(rows):
        shift = ((row % 3) - 1) * .083
        joints = [0, .25 + shift, .50 + shift, .75 + shift, 1]
        for i, (left, right) in enumerate(zip(joints, joints[1:])):
            swatch = ("plank", "plank_light", "plank", "plank_dark")[(row + i * 3) % 4]
            slab_top(p, left - .4995, right - .5005, row / rows - .4995,
                     (row + 1) / rows - .5005, swatch)


def floor_tile(p):
    p.box((0, 0, .022), (1, 1, .044), "grout")
    tiles = 18
    for x in range(tiles):
        for y in range(tiles):
            slab_top(p, x / tiles - .4995, (x + 1) / tiles - .5005, y / tiles - .4995,
                     (y + 1) / tiles - .5005, "concrete" if (x + y) % 2 else "tile_light")


def floor_concrete(p):
    p.box((0, 0, .023), (1, 1, .046), "concrete")


def legs(p, width, depth, height, swatch, section=.07):
    for x in (-width / 2, width / 2):
        for y in (-depth / 2, depth / 2):
            p.box((x, y, height / 2), (section, section, height), swatch)


def bed(p, clinic=False):
    frame, textile = ("iron", "teal_light") if clinic else ("wood_dark", "blue")
    legs(p, .77, 1.65, .32, frame)
    p.box((0, 0, .30), (.94, 1.95, .18), frame)
    p.box((0, 0, .43), (.90, 1.91, .16), "cream")
    p.box((0, -.28, .52), (.91, 1.26, .07), textile)
    p.box((0, .62, .55), (.61, .39, .13), "linen")
    p.box((0, .94, .61), (.96, .08, .60), frame)
    if clinic:
        p.box((0, -.94, .39), (.96, .07, .34), frame)


def table(p):
    legs(p, 1.10, .67, .74, "wood_dark")
    p.box((0, 0, .74), (1.32, .88, .09), "wood_light")
    p.box((0, 0, .793), (.44, .67, .017), "teal")


def chair(p):
    legs(p, .34, .36, .43, "wood_dark", .055)
    p.box((0, 0, .44), (.46, .47, .085), "wood_light")
    for x in (-.17, .17):
        p.box((x, .19, .65), (.06, .06, .40), "wood_dark")
    p.box((0, .19, .79), (.42, .075, .14), "timber")


def sofa(p):
    legs(p, 1.54, .61, .14, "wood_dark")
    p.box((0, 0, .22), (1.82, .80, .29), "teal")
    p.box((0, .32, .59), (1.81, .18, .54), "teal")
    for x in (-.83, .83):
        p.box((x, -.025, .47), (.18, .76, .33), "teal")
    for x in (-.38, .38):
        p.box((x, -.08, .39), (.72, .59, .16), "teal_light")
        p.box((x, .22, .63), (.70, .16, .36), "teal_light")


def kitchen(p):
    p.box((0, 0, .43), (1.9, .62, .86), "teal")
    p.box((0, 0, .88), (1.96, .66, .08), "cream")
    for x in (-.64, 0, .64):
        p.box((x, -.317, .47), (.58, .03, .68), "teal_light")
        p.box((x, -.342, .69), (.18, .047, .035), "iron")
    p.box((-.53, 0, .923), (.46, .38, .029), "glass")
    p.cylinder((-.54, .18, .92), (-.54, .18, 1.11), .023, "iron")
    p.cylinder((-.54, .18, 1.11), (-.54, .08, 1.11), .023, "iron")
    p.box((.55, 0, .926), (.46, .45, .022), "iron")
    for x in (.45, .65):
        for y in (-.11, .11):
            p.cylinder((x, y, .935), (x, y, .96), .080, "flashing")


def rack(p, kind):
    supermarket = kind == "market"
    width, depth, height = (1.85, .78, 1.43) if supermarket else (1.70, .50, 1.77)
    frame = "teal" if kind in ("pharmacy", "display") else "iron"
    legs(p, width - .09, depth - .07, height, frame, .06)
    if kind in ("market", "display", "pharmacy"):
        p.box((0, depth / 2 - .035, height / 2), (width, .065, height), frame)
    for index in range(4):
        z = .17 + index * (height - .24) / 3
        deck = frame if index == 3 else ("stone" if kind == "shelf" else "linen")
        p.box((0, 0, z), (width, depth, .055), deck)
        if index == 3 or kind == "display":
            continue
        for pack, tint in enumerate(("cream", "teal_light", "ochre", "red_light", "linen")):
            if kind == "shelf" and pack % 2 == 0:
                continue
            x = width * (.17 * pack - .34)
            h = (.10 + .03 * ((pack + index) % 3)) if kind == "pharmacy" else (.17 + .045 * ((pack + index) % 3))
            p.box((x, -.035, z + .028 + h / 2), (.15 if kind == "pharmacy" else .21, .19, h), tint)


def counter(p, kind):
    color = "teal" if kind == "pharmacy" else "wood_dark"
    p.box((0, 0, .42), (1.65, .63, .84), color)
    p.box((0, 0, .85), (1.74, .70, .08), "linen")
    p.box((0, -.326, .52), (1.50, .021, .43), "teal_light" if kind == "pharmacy" else "timber")
    if kind == "checkout":
        p.box((-.30, 0, .907), (.92, .49, .05), "iron")
        p.box((.59, 0, .95), (.29, .26, .14), "blue")
        p.box((.59, .044, 1.075), (.27, .05, .16), "glass")


def cart(p):
    for x in (-.24, .24):
        p.box((x, 0, .23), (.045, .79, .058), "iron")
        for y in (-.33, .31):
            p.cylinder((x - .031, y, .092), (x + .031, y, .092), .092, "iron")
            p.box((x, y, .19), (.04, .045, .17), "stone")
    for z in (.38, .54, .70, .82):
        for x in (-.268, .268):
            p.box((x, 0, z), (.024, .78, .025), "stone")
        for y in (-.38, .38):
            p.box((0, y, z), (.55, .024, .025), "stone")
    for x in (-.268, .268):
        for y in (-.37, -.18, 0, .18, .37):
            p.box((x, y, .60), (.025, .023, .45), "stone")
    p.box((0, .47, .87), (.59, .07, .065), "red")
    p.box((0, 0, .37), (.54, .78, .027), "flashing")


def display_case(p):
    p.box((0, 0, .31), (1.4, .60, .62), "wood_dark")
    p.box((0, 0, .64), (1.42, .62, .06), "iron")
    p.box((0, 0, .78), (1.38, .58, .24), "glass")
    p.box((0, -.298, .72), (1.42, .018, .036), "stone")
    p.box((0, 0, .91), (1.42, .62, .027), "flashing")
    for x in (-.46, 0, .46):
        p.box((x, -.307, .45), (.32, .019, .26), "timber")


def desk(p, school=False):
    width = .78 if school else 1.35
    legs(p, width - .13, .48, .70, "iron")
    p.box((0, 0, .72), (width, .63, .075), "wood_light")
    if school:
        p.box((0, -.05, .53), (.60, .40, .05), "timber")
        p.box((.10, 0, .769), (.26, .35, .022), "teal")
        p.box((0, -.55, .42), (.43, .40, .07), "wood_light")
        legs_at_chair(p)
    else:
        p.box((.44, .02, .43), (.39, .52, .51), "teal")
        p.box((-.31, .08, .782), (.31, .24, .04), "cream")
        p.box((.26, .13, .82), (.22, .16, .11), "blue")


def legs_at_chair(p):
    for x in (-.15, .15):
        for y in (-.69, -.41):
            p.box((x, y, .20), (.046, .046, .40), "iron")
        p.box((x, -.71, .58), (.045, .045, .36), "iron")
    p.box((0, -.71, .70), (.43, .065, .13), "timber")


def lockers(p):
    p.box((0, 0, .91), (1.36, .49, 1.82), "flashing")
    for x in (-.44, 0, .44):
        p.box((x, -.253, .95), (.416, .035, 1.65), "blue")
        p.box((x + .13, -.28, .94), (.033, .035, .12), "cream")
        for z in (1.44, 1.50, 1.56):
            p.box((x, -.272, z), (.23, .025, .025), "iron")


def bars(p):
    for x in (-.86, .86):
        p.box((x, 0, 1.02), (.10, .20, 2.04), "iron")
    for i in range(9):
        p.cylinder((.172 * (i - 4), 0, .04), (.172 * (i - 4), 0, 1.98), .026, "flashing")
    for z in (.075, .88, 1.95):
        p.box((0, 0, z), (1.72, .095, .075), "iron")


def fire_engine(p):
    p.box((0, 0, .58), (1.72, 3.74, .44), "iron")
    p.box((0, .22, 1.13), (1.76, 2.44, .99), "red")
    p.box((0, -1.19, 1.23), (1.68, 1.21, 1.10), "red_light")
    p.box((0, -1.82, 1.42), (1.53, .10, .46), "glass")
    p.box((0, -1.86, .72), (1.85, .18, .14), "stone")
    for x in (-.86, .86):
        p.box((x, -1.28, 1.44), (.05, .58, .38), "glass")
        p.box((x, -.99, 1.82), (.28, .12, .11), "blue")
        p.box((x, -1.88, .86), (.22, .08, .12), "cream")
        for y in (1.2, -1.15):
            p.cylinder((x - .18, y, .365), (x + .18, y, .365), .389, "iron", sides=10)
        for y in (-.36, .29, .94):
            p.box((x, y, 1.15), (.085, .55, .55), "flashing")
            for z in (1.02, 1.12, 1.22, 1.32):
                p.box((x * 1.059, y, z), (.026, .53, .025), "stone")
        p.box((x * .56, .33, 1.70), (.072, 2.23, .09), "stone")
    for y in (-.60, -.25, .10, .45, .80, 1.15):
        p.box((0, y, 1.70), (1.02, .075, .07), "stone")
    # A compact municipal engine fits a two-tile parking strip in the plan.
    p.vertices = [(.89 * x, .94 * y, z) for x, y, z in p.vertices]


def hose_rack(p):
    legs(p, .66, .27, 1.36, "iron")
    p.box((0, 0, 1.32), (.80, .31, .12), "red")
    p.cylinder((0, -.21, .89), (0, .14, .89), .37, "red", sides=12)
    p.cylinder((0, -.24, .89), (0, -.20, .89), .27, "ochre", sides=12)
    p.cylinder((.1, -.27, .65), (.29, -.27, .31), .065, "ochre")
    p.cylinder((.29, -.27, .31), (.32, -.27, .21), .044, "iron")


def machine(p):
    p.box((0, 0, .09), (1.72, 1.29, .18), "iron")
    p.box((0, 0, .53), (1.57, 1.11, .74), "teal")
    p.box((-.44, .14, 1.16), (.61, .79, .79), "teal_light")
    p.box((.36, .33, 1.09), (.52, .42, .53), "iron")
    p.cylinder((-.08, -.20, 1.0), (.58, -.20, 1.0), .18, "stone")
    p.box((-.48, -.45, .67), (.34, .24, .24), "flashing")
    for x, tint in ((-.57, "red_light"), (-.42, "ochre")):
        p.cylinder((x, -.45, .79), (x, -.45, .83), .042, tint)


def conveyor(p):
    for x in (-.97, .97):
        for y in (-.36, .36):
            p.box((x, y, .37), (.10, .11, .74), "iron")
    p.box((0, 0, .68), (2.44, .84, .16), "flashing")
    for y in (-.42, .42):
        p.box((0, y, .76), (2.44, .068, .18), "ochre")
    for i in range(10):
        x = (i - 4.5) * .228
        p.cylinder((x, -.35, .79), (x, .35, .79), .078, "stone")


def drums(p):
    for x, y, tint in ((-.29, -.24, "blue"), (.28, .23, "red"), (-.32, .34, "teal")):
        p.cylinder((x, y, 0), (x, y, .77), .252, tint, sides=12)
        for z in (.17, .59):
            p.cylinder((x, y, z), (x, y, z + .046), .267, "flashing", sides=12)
        p.cylinder((x + .08, y, .77), (x + .08, y, .80), .057, "iron")


def lumber(p):
    for x in (-.79, .79):
        p.box((x, 0, .07), (.19, .79, .14), "wood_dark")
    for row in range(4):
        for i in range(4 if row < 3 else 3):
            p.box(((i % 2 - .5) * .09, .18 * (i - 1.5), .208 + row * .126),
                  (2.18 + ((i + row) % 3) * .17, .159, .115),
                  ("timber", "wood_light", "path")[(row + i) % 3])


def bricks(p):
    p.box((0, 0, .08), (1.05, .78, .16), "wood_dark")
    for row in range(5):
        for y in range(3):
            for x in range(3 if row < 4 else 2):
                p.box((.31 * (x - 1) + .08 * (row % 2), .22 * (y - 1), .209 + row * .101),
                      (.302, .214, .097), "red" if (row + x + y) % 3 else "red_light")


def pump(p):
    p.box((0, 0, .055), (.66, .47, .11), "stone")
    p.box((0, 0, .71), (.58, .35, 1.32), "red")
    p.box((0, 0, 1.19), (.64, .42, .40), "cream")
    p.box((0, -.217, 1.24), (.42, .028, .18), "iron")
    p.box((0, -.24, 1.27), (.26, .022, .064), "glass")
    p.cylinder((.30, -.04, 1.05), (.415, -.06, .31), .028, "iron")
    p.cylinder((.415, -.06, .31), (.445, -.09, .60), .029, "iron")
    p.box((.43, -.10, .69), (.055, .065, .18), "flashing")


def canopy(p):
    for x in (-1.62, 1.62):
        p.box((x, -.56, 1.21), (.14, .14, 2.42), "stone")
    p.box((0, 0, 2.44), (3.62, 1.77, .18), "cream")
    p.box((0, 0, 2.56), (3.62, 1.77, .09), "teal")


def board(p):
    legs(p, 1.68, .20, 1.59, "wood_dark")
    p.box((0, 0, 1.47), (2.02, .14, .98), "wood_dark")
    p.box((0, -.076, 1.47), (1.90, .024, .84), "teal")
    p.box((0, -.13, .99), (1.94, .16, .06), "wood_light")
    for x, y, width in ((-.58, 1.62, .42), (-.49, 1.48, .58), (.34, 1.49, .28)):
        p.box((x, -.090, y), (width, .012, .019), "linen")


def pew(p):
    legs(p, 1.76, .40, .41, "wood_dark")
    p.box((0, 0, .43), (2.12, .52, .09), "timber")
    p.box((0, .20, .65), (2.12, .09, .37), "wood_light")
    for x in (-1.02, 1.02):
        p.box((x, .08, .40), (.10, .60, .80), "wood_dark")


def altar(p):
    p.box((0, 0, .08), (1.62, .76, .16), "stone")
    p.box((0, .01, .50), (1.34, .55, .70), "wood_dark")
    p.box((0, 0, .90), (1.76, .72, .15), "wood_light")
    p.box((0, 0, .985), (.66, .71, .035), "cream")
    p.box((0, -.37, .70), (.66, .026, .52), "linen")
    for x in (-.63, .63):
        p.cylinder((x, .13, .98), (x, .13, 1.16), .044, "cream")


def curtain(p):
    for x in (-.82, .82):
        p.box((x, 0, 1.07), (.055, .060, 2.14), "flashing")
        p.box((x, 0, .05), (.19, .38, .10), "iron")
    p.cylinder((-.84, 0, 2.12), (.84, 0, 2.12), .027, "flashing")
    for i in range(12):
        p.box(((i - 5.5) * .122, ((i % 2) - .5) * .085, 1.16),
              (.128, .089, 1.80), "teal_light" if i % 2 else "teal")


def stacked_boxes(p):
    for x, y, z, size in ((-.35, 0, .29, (.64, .69, .58)),
                          (.35, -.04, .25, (.62, .65, .50)),
                          (-.23, .03, .80, (.70, .62, .44))):
        p.box((x, y, z), size, "timber")
        p.box((x, y, z + size[2] / 2), (size[0], size[1], .045), "wood_light")
        for offset in (-.20, .20):
            p.box((x + offset, y - size[1] / 2, z), (.055, .035, size[2]), "wood_dark")


def hay(p):
    for x, z in ((-.48, .24), (.48, .24), (0, .72)):
        p.box((x, 0, z), (.90, .70, .48), "hay")
        for offset in (-.23, .23):
            p.box((x + offset, 0, z), (.033, .72, .487), "wood_dark")
        p.box((x, -.356, z + .10), (.82, .018, .043), "ochre")


def pen(p):
    for x in (-.77, .77):
        p.box((x, 0, .47), (.13, .15, .94), "wood_dark")
        p.box((x, .30, .075), (.13, .56, .15), "timber")
    for z in (.33, .66):
        p.box((0, -.03, z), (1.65, .10, .12), "wood_light")


MODELS = {
    "roof_gable": lambda p: gable(p, "roof_alt", "roof"),
    "roof_gable_slate": lambda p: gable(p, "blue", "flashing"),
    "roof_flat": flat_roof,
    "floor_wood": floor_wood, "floor_tile": floor_tile, "floor_concrete": floor_concrete,
    "bed": bed, "table": table, "chair": chair, "sofa": sofa, "kitchen": kitchen,
    "market_shelf": lambda p: rack(p, "market"), "checkout": lambda p: counter(p, "checkout"),
    "cart": cart, "display_case": display_case, "counter": lambda p: counter(p, "store"),
    "wall_display": lambda p: rack(p, "display"),
    "desk": desk, "lockers": lockers, "bars": bars,
    "fire_engine": fire_engine, "hose_rack": hose_rack,
    "machine": machine, "conveyor": conveyor, "drums": drums,
    "lumber": lumber, "bricks": bricks, "shelf": lambda p: rack(p, "shelf"),
    "medicine_shelf": lambda p: rack(p, "pharmacy"),
    "pharmacy_counter": lambda p: counter(p, "pharmacy"),
    "pump": pump, "canopy": canopy, "school_desk": lambda p: desk(p, True), "board": board,
    "pew": pew, "altar": altar, "clinic_bed": lambda p: bed(p, True), "curtain": curtain,
    "stacked_boxes": stacked_boxes, "hay_bales": hay, "pen": pen,
}


def remove_objects():
    for obj in list(bpy.context.scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)


def export(directory):
    directory.mkdir(parents=True, exist_ok=True)
    remove_objects()
    bpy.context.scene.unit_settings.system = "METRIC"
    material = palette_material()
    for name, build in MODELS.items():
        parts = Parts()
        build(parts)
        obj = mesh_object(name, parts, material)
        # These unit kits are stretched and instanced across the terrain.
        budget = .55 if name.startswith(("roof_", "floor_")) and len(parts.faces) > 6 else 1.0
        polish_mesh(obj, budget_fraction=budget)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        result = bpy.ops.export_scene.gltf(filepath=str(directory / (name + ".glb")),
                                           export_format="GLB", use_selection=True,
                                           export_texcoords=False, export_animations=False)
        if result != {"FINISHED"}:
            raise RuntimeError(f"Export failed: {name}")
        bpy.data.objects.remove(obj, do_unlink=True)


def import_mesh(path):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    objects = set(bpy.context.scene.objects) - before
    meshes = [obj for obj in objects if obj.type == "MESH"]
    if len(meshes) != 1 or len(meshes[0].data.materials) != 1:
        raise RuntimeError(f"Expected one mesh and one material: {path}")
    return meshes[0], objects


def verify(directory):
    remove_objects()
    polygons = 0
    for name in MODELS:
        obj, objects = import_mesh(directory / (name + ".glb"))
        mesh = obj.data
        if len(mesh.color_attributes) != 1 or mesh.uv_layers or not all(
            math.isclose(normal.vector.length, 1.0, abs_tol=1e-4) for normal in mesh.corner_normals
        ):
            raise RuntimeError(f"Expected a vertex palette and valid normals: {name}")
        if any(node.type == "TEX_IMAGE" for node in mesh.materials[0].node_tree.nodes):
            raise RuntimeError(f"Unexpected texture: {name}")
        polygons += len(mesh.polygons)
        size = " × ".join(f"{extent:.3f}" for extent in obj.dimensions)
        print(f"[verify] {name}: one mesh, one material, {size} m, {len(mesh.polygons)} triangles")
        for item in objects:
            bpy.data.objects.remove(item, do_unlink=True)
    print(f"[verify] {len(MODELS)} GLBs, {polygons} triangles")


def aim(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def studio(focus, direction, width):
    remove_objects()
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 32
    scene.render.resolution_x, scene.render.resolution_y = 1800, 1100
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "AgX"
    scene.world = bpy.data.worlds.new("Ambient")
    background = scene.world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (0.34, 0.41, 0.48, 1)
    background.inputs["Strength"].default_value = .28
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.collection.objects.link(camera)
    camera.location = Vector(focus) + Vector(direction).normalized() * (20 + width)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = width
    camera.data.clip_end = 500
    aim(camera, focus)
    scene.camera = camera
    for name, direction, power, angle, color in (
        ("Warm sun", (-.55, -.68, .86), 2.45, 15, (1, .89, .75)),
        ("Cool sky", (.35, -.38, 1), .55, 45, (.77, .86, 1)),
    ):
        lamp = bpy.data.lights.new(name, "SUN")
        lamp.energy, lamp.angle, lamp.color = power, math.radians(angle), color
        obj = bpy.data.objects.new(name, lamp)
        scene.collection.objects.link(obj)
        obj.location = Vector(direction) * 12
        aim(obj, (0, 0, 0))
    return scene


class LayoutRender:
    def __init__(self, directory):
        self.directory = directory
        self.meshes = {}
        self.palette = palette_material()
        self.stage = Parts()
        self.label_material = bpy.data.materials.new("Plan labels")
        self.label_material.diffuse_color = (.065, .084, .079, 1)
        self.label_material.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (
            .065, .084, .079, 1)

    def prop(self, name, center, yaw=0.0, scale=(1, 1, 1), base=None):
        if name not in self.meshes:
            imported, objects = import_mesh((base or self.directory) / (name + ".glb"))
            self.meshes[name] = imported.data
            for obj in objects:
                bpy.data.objects.remove(obj, do_unlink=True)
        obj = bpy.data.objects.new(name, self.meshes[name])
        bpy.context.scene.collection.objects.link(obj)
        obj.location, obj.scale = center, scale
        obj.rotation_euler.z = yaw

    def label(self, name, at, size):
        curve = bpy.data.curves.new(name, "FONT")
        curve.body = name
        curve.align_x = "CENTER"
        curve.size = size
        curve.materials.append(self.label_material)
        item = bpy.data.objects.new(name, curve)
        bpy.context.scene.collection.objects.link(item)
        item.location = at

    def building(self, layout, at, roofed, wall_height):
        width, depth = layout["size"]
        ax, ay = at
        for x, z, rotation, door in layout["edges"]:
            dx, dz = ((0, -.5), (.5, 0), (0, .5), (-.5, 0))[rotation]
            px, py = ax + x + .5 + dx, ay - z - .5 - dz
            horizontal = rotation % 2 == 0
            wall_size = (1.02, .17) if horizontal else (.17, 1.02)
            if door:
                self.stage.box((px, py, .036), (*wall_size, .072), "wood_dark")
                if roofed:
                    self.stage.box((px, py, 2.37), (*wall_size, .46), "trim")
                continue
            self.stage.box((px, py, wall_height / 2), (*wall_size, wall_height), "wall")
            self.stage.box((px, py, wall_height + .025), (*wall_size, .05), "trim")
        for x, z in layout["containers"]:
            crate = Parts()
            crate.box((ax + x + .5, ay - z - .5, .35), (.63, .62, .60), "wood_dark")
            crate.box((ax + x + .5, ay - z - .5, .67), (.67, .66, .07), "timber")
            self.stage.add(crate.vertices, crate.faces, crate.colors)
        self.prop(layout["floor"], (ax + width / 2, ay - depth / 2, .03), scale=(width, depth, 1))
        if roofed:
            roof, yaw, sx, sz, height = layout["roof"]
            self.prop(roof, (ax + width / 2, ay - depth / 2, 2.60), yaw, (sx, sz, height))
        for name, x, y, z, angle in layout["props"]:
            self.prop(name, (ax + x, ay - z, y), angle)


def render(directory, layouts, renders):
    renders.mkdir(parents=True, exist_ok=True)
    data = json.loads(layouts.read_text(encoding="utf-8"))
    interiors = data["interiors"]
    groups = {
        "01_homes_and_farms": ("house", "farmhouse", "barn", "shed", "garage"),
        "02_shops_and_services": ("supermarket", "gun_store", "pharmacy", "gas_station", "store"),
        "03_public_buildings": ("police_station", "fire_station", "school", "church"),
        "04_industry_and_health": ("factory", "materials_warehouse", "warehouse", "hospital", "clinic"),
    }
    for filename, names in groups.items():
        # Pack the cutaways into two rows, retaining their metric proportions.
        rows = [names[:2], names[2:]]
        spacing = 4.0
        row_sizes = [(sum(interiors[n]["size"][0] + spacing for n in row) - spacing,
                      max(interiors[n]["size"][1] for n in row)) for row in rows]
        width = max(size[0] for size in row_sizes)
        depth = sum(size[1] for size in row_sizes) + spacing
        camera_width = max(width + 8, (depth + 9) * 1800 / 1100)
        scene = studio((0, -depth / 2 - .65, 0), (0, -.28, 1), camera_width)
        stage = LayoutRender(directory)
        y = 0
        for row, (row_width, row_depth) in zip(rows, row_sizes):
            x = -row_width / 2
            for name in row:
                layout = interiors[name]
                w, d = layout["size"]
                stage.building(layout, (x, y), False, .48)
                stage.label(name.replace("_", " ").title(), (x + w / 2, y - d - 1.8, -.027), .95)
                x += w + spacing
            y -= row_depth + spacing
        stage.stage.box((0, -depth / 2, -.22), (camera_width + 30, depth + 42, .35), "backdrop")
        mesh_object("Interior cutaways", stage.stage, stage.palette)
        scene.render.filepath = str(renders / (filename + ".png"))
        bpy.ops.render.render(write_still=True)

    town = data["town"]
    scene = studio((0, 0, 0), (.24, -.78, 1), 168)
    scene.render.resolution_y = 1350
    stage = LayoutRender(directory)
    stage.stage.box((0, 0, -.29), (113, 110, .46), "grass")
    for x in (-50, 0, 50):
        stage.stage.box((x, 0, -.041), (5.8, 108, .032), "flashing")
    for y in (-50, 0, 50):
        stage.stage.box((0, y, -.041), (113, 5.8, .033), "flashing")
    shared = directory.parent
    for building in town:
        x, z = building["origin"]
        w, d = building["size"]
        stage.stage.box((x + w / 2, -z - d / 2, -.053), (w + 2, d + 2, .035), "path")
        stage.building(building, (x, -z), True, 2.6)
    for x, z in data["trees"]:
        stage.prop("tree_broadleaf", (x, -z, -.038), yaw=x * .47, base=shared)
    mesh_object("Town blocks", stage.stage, stage.palette)
    scene.render.filepath = str(renders / "05_roofed_town.png")
    bpy.ops.render.render(write_still=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=Path("assets/models/style_a/buildings"))
    parser.add_argument("--renders", type=Path, default=Path("art/samples/assets_style_a_buildings"))
    parser.add_argument("--layouts", type=Path)
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    if not args.verify_only:
        export(args.out.resolve())
    verify(args.out.resolve())
    if args.layouts:
        render(args.out.resolve(), args.layouts, args.renders.resolve())


if __name__ == "__main__":
    main()
