"""Furniture round 3 (2026-12-05): pieces whose SHAPE comes from CC BY 4.0 models on Fab.

Only the four CC BY 4.0 works are used (docs/15_risks_and_open_questions.md 35.6, 35.7; the
credits are in CREDITS.md and assets/models/realpilot/env/LICENSES.md):
  * "Aged 4-Piece Furniture Set" by Glowbox3D           -> buildings/table (the round table)
  * "Office furniture" by a9908244                      -> dev_cabinet (the sideboard),
                                                           buildings/wall_display (the bookshelf)
  * "Abandoned & junk Car" by PLEXUS GAME ASSETS        -> buildings/repair_car
The originals are NOT in the repository. They are read from ZSS_FAB_MODELS (default
D:/LAST-HAVEN/tmp/fabx), where the downloads are unpacked like this:
    aged.glb                                  aged_4_piece_furniture_set.glb, renamed
    office/source/Furniture.glb               from office-furniture.zip
    car/source/SM_JUNKCAR1_DEFORMED2.fbx      from abandoned-junk-car.zip
    car/textures/JUNKCAR1_SUBSTANCE_Material__9077_BaseColo.png   (read for its brightness only)
Without them the script stops with a message and changes nothing.

Each piece is: import -> keep the named objects -> remember the brightness of the original base
colour texture per face corner (blurred; the texture itself is NOT shipped) -> weld -> decimate
to the triangle budget -> give every face one of the shared texture layers and a colour ->
add hand-built extras from the furniture kit -> stretch onto the Style A bounds -> stains and
dust as vertex colour -> baked contact shadows -> export through the common exporter (one
opaque surface, no new material, no per-piece texture).

Run AFTER realpilot_env_furniture2/3/4.py (those rebuild the hand-built pieces of the same name):
    blender -b --disable-autoexec --factory-startup --python-exit-code 1 \
        --python tools/blender/realpilot_env_furniture_fab.py
    ... -- --only cabinet,table
"""
import math
import os
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import realpilot_env_common as common  # noqa: E402
import realpilot_env_furniture_kit as kit  # noqa: E402
from realpilot_env_furniture_kit import Piece, grey, hsh, mix, mul, rot, vnoise  # noqa: E402
from realpilot_env_furniture2 import PAINT, UPRIGHT, WOOD, WOOD_DARK  # noqa: E402

SOURCE = Path(os.environ.get("ZSS_FAB_MODELS", "D:/LAST-HAVEN/tmp/fabx"))
AGED = "aged.glb"
OFFICE = "office/source/Furniture.glb"
CAR = "car/source/SM_JUNKCAR1_DEFORMED2.fbx"
CAR_TEXTURE = "car/textures/JUNKCAR1_SUBSTANCE_Material__9077_BaseColo.png"
BLUR_PX = 128  # the base colour is averaged down to this size before it is sampled
SCAN = "Scan"  # corner colour: R = brightness relative to the texture's mean, G = brightness
WELD_M = 0.0004
BRASS = (0.62, 0.52, 0.30)
DARK_GLASS = (0.10, 0.12, 0.14)
ASH_LUMA = 0.24  # brightness of the car texture from which the paint is burnt to pale ash
LEVEL_LEAN = 0.05
LEVEL = 0.94  # |normal.z| from which a face counts as level for the texture projection


def _linear(value):
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def _luma_table(image):
    """Block-average an image to BLUR_PX squared: linear luminance per pixel and their mean."""
    copy = image.copy()
    copy.scale(BLUR_PX, BLUR_PX)
    pixels = list(copy.pixels)
    bpy.data.images.remove(copy)
    table = [0.2126 * _linear(pixels[i]) + 0.7152 * _linear(pixels[i + 1]) + 0.0722 * _linear(pixels[i + 2])
             for i in range(0, len(pixels), 4)]
    return table, max(1e-4, sum(table) / len(table))


def _base_colour_image(material):
    if material is None or not material.use_nodes:
        return None
    for node in material.node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            socket = node.inputs["Base Color"]
            if socket.is_linked and socket.links[0].from_node.type == "TEX_IMAGE":
                return socket.links[0].from_node.image
    return None


def load(file, prefixes, texture=None):
    """Import a download and return its objects whose names start with one of `prefixes`, joined
    into one object with the SCAN corner colour. Material slots keep the original names."""
    path = SOURCE / file
    if not path.exists():
        raise FileNotFoundError(f"Fab original missing: {path} (set ZSS_FAB_MODELS)")
    before = set(bpy.context.scene.objects)
    if path.suffix.lower() == ".fbx":
        bpy.ops.import_scene.fbx(filepath=str(path))
    else:
        bpy.ops.import_scene.gltf(filepath=str(path))
    made = [obj for obj in bpy.context.scene.objects if obj not in before]
    meshes = [obj for obj in made if obj.type == "MESH" and any(obj.name.startswith(prefix) for prefix in prefixes)]
    if not meshes:
        raise ValueError(f"{file}: no object named {prefixes}")
    forced = bpy.data.images.load(str(SOURCE / texture)) if texture else None
    cache = {}
    for obj in bpy.context.scene.objects:
        obj.select_set(False)
    for obj in meshes:
        mesh = obj.data
        scan = mesh.color_attributes.new(name=SCAN, type="FLOAT_COLOR", domain="CORNER")
        uv = mesh.uv_layers.active
        for polygon in mesh.polygons:
            material = mesh.materials[polygon.material_index] if mesh.materials else None
            image = forced or _base_colour_image(material)
            if image is not None and image.name not in cache:
                cache[image.name] = _luma_table(image)
            for loop in polygon.loop_indices:
                relative, absolute = 1.0, 0.18
                if image is not None and uv is not None:
                    table, mean = cache[image.name]
                    u, v = uv.data[loop].uv
                    px = min(BLUR_PX - 1, int((u % 1.0) * BLUR_PX))
                    py = min(BLUR_PX - 1, int((v % 1.0) * BLUR_PX))
                    absolute = table[py * BLUR_PX + px]
                    relative = absolute / mean
                scan.data[loop].color = (relative, absolute, 0.0, 1.0)
        for name in [attribute.name for attribute in mesh.color_attributes if attribute.name != SCAN]:
            mesh.color_attributes.remove(mesh.color_attributes[name])
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for other in made:
        if other is not obj and other.name in bpy.data.objects:
            bpy.data.objects.remove(other, do_unlink=True)
    return obj


def transform(obj, matrix):
    obj.data.transform(matrix)
    obj.data.update()


def centre(obj, floor=True):
    """Move the object so that its bounding box is centred on X and Y and stands on Z = 0."""
    points = [vertex.co for vertex in obj.data.vertices]
    low = Vector([min(p[i] for p in points) for i in range(3)])
    high = Vector([max(p[i] for p in points) for i in range(3)])
    transform(obj, Matrix.Translation((-(low.x + high.x) / 2, -(low.y + high.y) / 2, -low.z if floor else 0.0)))
    return high - low


def count(mesh):
    return sum(len(polygon.vertices) - 2 for polygon in mesh.polygons)


def reduce(obj, budget, planar_degrees=0.0):
    """Weld the seams of the download (they would tear when decimated) and decimate to `budget`
    triangles; planar_degrees > 0 first merges coplanar faces (flat boards keep their edges)."""
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD_M)
    bm.to_mesh(mesh)
    bm.free()
    for other in bpy.context.scene.objects:
        other.select_set(other == obj)
    bpy.context.view_layer.objects.active = obj
    if planar_degrees > 0.0:
        modifier = obj.modifiers.new("Planar", "DECIMATE")
        modifier.decimate_type = "DISSOLVE"
        modifier.angle_limit = math.radians(planar_degrees)
        modifier.delimit = {"MATERIAL"}
        bpy.ops.object.modifier_apply(modifier="Planar")
    total = count(obj.data)
    if total > budget:
        modifier = obj.modifiers.new("Decimate", "DECIMATE")
        modifier.ratio = budget / total
        modifier.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier="Decimate")
    return obj


def grid_cut(obj, budget, steps=(0.45, 0.36, 0.30, 0.25, 0.21, 0.18)):
    """Cut the faces on a metric grid (the finest of `steps` that stays inside `budget`), so that
    large flat panels have vertices to carry stains and dust."""
    mesh = obj.data
    best = None
    used = None
    for step in steps:
        bm = bmesh.new()
        bm.from_mesh(mesh)
        # Coplanar triangles of the decimated mesh become one face again before they are cut.
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(0.8), verts=bm.verts[:], edges=bm.edges[:], delimit={"MATERIAL"})
        for axis in range(3):
            low = min(vertex.co[axis] for vertex in bm.verts)
            high = max(vertex.co[axis] for vertex in bm.verts)
            cuts = int((high - low) / step)
            for index in range(1, cuts + 1):
                at = low + (high - low) * index / (cuts + 1)
                normal = Vector([1.0 if i == axis else 0.0 for i in range(3)])
                origin = Vector([at if i == axis else 0.0 for i in range(3)])
                geometry = bm.verts[:] + bm.edges[:] + bm.faces[:]
                bmesh.ops.bisect_plane(bm, geom=geometry, dist=0.0005, plane_co=origin, plane_no=normal)
        triangles = sum(len(face.verts) - 2 for face in bm.faces)
        if triangles <= budget:
            if best is not None:
                best.free()
            best = bm
            used = step
        else:
            bm.free()
            break
    if best is not None:
        best.to_mesh(mesh)
        best.free()
        mesh.update()
    print(f"[furniture_fab] grid cut {obj.name}: {count(mesh)} triangles (budget {budget}, step {used})")


def dress(obj, classify, smooth=45):
    """Give every face a shared layer and a colour: classify(centre, normal, slot name, relative
    brightness, brightness) -> (key, (r, g, b)). The original materials are dropped."""
    mesh = obj.data
    slots = [material.name if material else "" for material in mesh.materials]
    scan = mesh.color_attributes[SCAN]
    tones = [tuple(item.color)[:2] for item in scan.data]
    chosen = []
    for polygon in mesh.polygons:
        relative = sum(tones[loop][0] for loop in polygon.loop_indices) / polygon.loop_total
        absolute = sum(tones[loop][1] for loop in polygon.loop_indices) / polygon.loop_total
        slot = slots[polygon.material_index] if slots else ""
        chosen.append(classify(polygon.center, polygon.normal, slot, relative, absolute))
    mesh.materials.clear()
    keys = []
    for key, _color in chosen:
        if key not in keys:
            keys.append(key)
            mesh.materials.append(common.material(key))
    colours = mesh.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    for polygon, (key, color) in zip(mesh.polygons, chosen):
        polygon.material_index = keys.index(key)
        polygon.use_smooth = True
        for loop in polygon.loop_indices:
            colours.data[loop].color = (*color, 1.0)
    while len(mesh.uv_layers) > 1:
        mesh.uv_layers.remove(mesh.uv_layers[-1])
    if mesh.uv_layers:
        mesh.uv_layers[0].name = "UVMap"
    else:
        mesh.uv_layers.new(name="UVMap")
    mesh.set_sharp_from_angle(angle=math.radians(smooth))
    return obj


def extras(piece, age=None):
    """The objects of a hand-built Piece (not fitted, no contact shadows yet)."""
    objects = []
    for (bevel, segments, smooth), parts in piece.groups.items():
        if not parts.faces:
            continue
        objects.append(common.make_object(piece.name, parts, age, bevel=bevel, bevel_segments=segments,
                                          smooth_angle=math.radians(smooth) if smooth is not None else None, merge=0.0))
    return objects


def finish(name, asset, objects, age, ao=0.75, wear=0.0):
    """Join, stretch onto the Style A bounds, age the colours by position and bake contact shadows.

    age(point, normal, key, colour) -> colour is applied to every corner after the fit;
    wear scales how much the original texture's brightness shows through (0 = not at all), or is
    a function (colour, key, relative brightness, brightness) -> colour applied per corner.
    """
    for other in bpy.context.scene.objects:
        other.select_set(False)
    for obj in objects:
        if SCAN not in obj.data.color_attributes:
            attribute = obj.data.color_attributes.new(name=SCAN, type="FLOAT_COLOR", domain="CORNER")
            for item in attribute.data:
                item.color = (1.0, 0.18, 0.0, 1.0)
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    obj = objects[0]
    obj.name = name
    obj.data.name = name
    limit = kit.FIT_LIMIT
    kit.FIT_LIMIT = 0.20
    try:
        kit.fit(obj, asset)
    finally:
        kit.FIT_LIMIT = limit
    mesh = obj.data
    colours = mesh.color_attributes["Col"]
    scan = mesh.color_attributes[SCAN]
    for polygon in mesh.polygons:
        key = mesh.materials[polygon.material_index].name[3:]
        for loop in polygon.loop_indices:
            point = mesh.vertices[mesh.loops[loop].vertex_index].co
            base = tuple(colours.data[loop].color)[:3]
            if callable(wear):
                base = wear(base, key, scan.data[loop].color[0], scan.data[loop].color[1])
            elif wear > 0.0:
                relative = min(1.5, max(0.55, scan.data[loop].color[0]))
                base = mul(base, grey(1.0 + (relative - 1.0) * wear))
            colours.data[loop].color = (*kit.clamp3(age(point, polygon.normal, key, base)), 1.0)
    mesh.color_attributes.remove(scan)
    mesh.color_attributes.active_color = mesh.color_attributes["Col"]
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("Col")
    if ao > 0.0:
        kit.bake_ao(obj, ao)
    box_normals(obj)
    return obj


def _projection(normal):
    """Which box projection realpilot_env.gdshaderinc picks for a normal (Blender axes), and how
    far (0..1) the normal is from the nearest switch to another projection."""
    ax, ay, az = abs(normal.x), abs(normal.y), abs(normal.z)
    if az >= ax and az >= ay:
        if ax > ay:
            return ("top_x", normal.x > 0.0), min(az - ax, ax - ay, ax)
        return ("top_y", normal.y > 0.0), min(az - ay, ay - ax if ay > 0.02 else 1.0, ay if ay > 0.02 else 1.0)
    if ax > ay:
        return ("x", True), min(ax - ay, ax - az)
    return ("y", True), min(ay - ax, ay - az)


def box_normals(obj, smooth_degrees=45.0, margin=0.06, slope=0.10):
    """The game projects box-mapped layers per VERTEX from the vertex normal. On a scanned,
    decimated shape the corners of one triangle can pick different projections, which smears
    the texture across it. So: an edge stays smooth only between two faces that pick the same
    projection; a face whose corners would still disagree with it is shaded flat; and a nearly
    level face gets the up (or down) normal leant 3 degrees to the front: the shader picks the
    grain direction of a top from the larger of normal.x and normal.z, so an exactly upright
    normal (or the face's own tiny lean) would turn the grain a quarter from face to face."""
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    kinds = []
    for face in bm.faces:
        face.smooth = True
        if abs(face.normal.z) > LEVEL:
            kinds.append(None)
            continue
        kind, distance = _projection(face.normal)
        kinds.append(kind if distance > margin else None)
    limit = math.radians(smooth_degrees)
    for edge in bm.edges:
        faces = edge.link_faces
        same = len(faces) == 2 and kinds[faces[0].index] is not None and kinds[faces[0].index] == kinds[faces[1].index]
        edge.smooth = same and faces[0].normal.angle(faces[1].normal, 0.0) < limit
    bm.to_mesh(mesh)
    bm.free()
    for _round in range(6):
        mesh.update()
        corner = [Vector(item.vector) for item in mesh.corner_normals]
        flat = []
        for polygon in mesh.polygons:
            if kinds[polygon.index] is None:
                continue
            for loop in polygon.loop_indices:
                kind, _distance = _projection(corner[loop])
                if kind != kinds[polygon.index] or (kind[0].startswith("top") and abs(abs(corner[loop].z) - abs(polygon.normal.z)) > slope):
                    flat.append(polygon)
                    break
        if not flat:
            break
        sharp = mesh.attributes.get("sharp_edge") or mesh.attributes.new("sharp_edge", "BOOLEAN", "EDGE")
        for polygon in flat:
            kinds[polygon.index] = None
            for loop in polygon.loop_indices:
                sharp.data[mesh.loops[loop].edge_index].value = True
    mesh.update()
    normals = [tuple(item.vector) for item in mesh.corner_normals]
    for polygon in mesh.polygons:
        if abs(polygon.normal.z) > LEVEL:
            for loop in polygon.loop_indices:
                normals[loop] = (0.0, -LEVEL_LEAN, (1.0 if polygon.normal.z > 0.0 else -1.0) * math.sqrt(1.0 - LEVEL_LEAN * LEVEL_LEAN))
    mesh.normals_split_custom_set(normals)


def stains(seed, floor=0.3, strength=0.5, blotch=0.5, streak=0.4, dust=0.10, bare=0.0, keys=None):
    """Colour function of an abandoned room: floor grime, dust on tops, large damp blotches,
    streaks running down the upright faces and (bare > 0) pale patches where the finish has gone."""
    base = kit.worn(floor, strength, grain=0.07, dust=dust, edge=1.0, seed=seed)

    def fn(point, normal, key, color):
        color = base(point, normal, key, color)
        if keys is not None and key not in keys:
            return color
        patch = 0.6 * vnoise(point.x * 3.7 + point.z * 1.9 + seed, point.y * 3.7 + point.z * 2.6, seed + 5)             + 0.4 * vnoise(point.x * 6.1 + point.z * 2.9, point.y * 6.1 - point.z * 3.7, seed + 6)
        color = mix(color, mul(color, (0.32, 0.29, 0.25)), max(0.0, patch - 0.45) * 4.0 * blotch)
        if abs(normal.z) < 0.5:
            run = vnoise((point.x + point.y) * 11.0 + seed, point.z * 0.8, seed + 9)
            color = mix(color, mul(color, (0.58, 0.55, 0.50)), max(0.0, run - 0.5) * 2.4 * streak * (1.0 - 0.3 * min(1.0, point.z)))
        if bare > 0.0:
            gone = 0.5 * vnoise(point.x * 4.3 + 11 + seed, point.y * 4.3 + point.z * 3.1, seed + 13)                 + 0.5 * vnoise(point.x * 9.7, point.y * 9.7 + point.z * 7.0, seed + 14)
            color = mix(color, (min(1.0, color[0] * 1.5 + 0.10), min(1.0, color[1] * 1.5 + 0.10), min(1.0, color[2] * 1.55 + 0.12)),
                        max(0.0, gone - 0.52) * 3.6 * bare)
        return color
    return fn


# ------------------------------------------------------------ pieces

# Triangle targets, well under the 1,500 limit. Cupboards and dining tables stand in every house
# and are drawn in batches far beyond what is seen. Measured in the Busan map (RTX 2060, 1280x720,
# 2026-12-05): a cupboard of 1,399 instead of 690 triangles cost 0.46 ms of GPU time per frame and a
# table of 798 instead of 526 cost 0.28 ms, so these stay at about the counts of the old pieces.
LEAN_CABINET = 760
LEAN_TABLE = 540
LEAN_DISPLAY = 1000

def cabinet(asset):
    """dev_cabinet from the sideboard of "Office furniture" (a9908244): rounded walnut carcass, a
    drawer over two glazed doors over a drawer, bar handles."""
    obj = load(OFFICE, ["Sideboard"])
    centre(obj)
    # 1.33 x 0.79 x 1.45 m -> the 0.81 x 0.51 x 1.24 m of the cupboard it stands in for.
    transform(obj, Matrix.Diagonal((0.60, 0.62, 0.857, 1.0)))
    reduce(obj, LEAN_CABINET - 90)
    grid_cut(obj, LEAN_CABINET, steps=(0.6, 0.45, 0.36, 0.30, 0.25))
    body = mul(WOOD, grey(0.86))

    def classify(center, normal, slot, relative, absolute):
        if slot.startswith("Glass"):
            return PAINT, mix(DARK_GLASS, (0.20, 0.24, 0.27), max(0.0, min(1.0, (center.z - 0.45) / 0.5)))
        if slot.startswith("Handles"):
            return "steel", BRASS
        if abs(normal.z) > 0.7:
            return "wood_furniture", mul(body, grey(1.04 if normal.z > 0 else 0.7))
        return UPRIGHT, body
    dress(obj, classify)
    return finish("dev_cabinet", asset, [obj], stains(21, floor=0.35, strength=0.55, bare=0.35, keys=("wood_furniture", UPRIGHT)), wear=0.9)


def table(asset):
    """buildings/table from the round table of "Aged 4-Piece Furniture Set" (Glowbox3D): a turned
    pedestal on three carved feet. The round top becomes an oval to fill the dining table's
    footprint. A bowl, a newspaper and a tipped mug are left on it as before."""
    obj = load(AGED, ["Cylinder.001"])
    centre(obj)
    # 1.23 m across, 0.94 m high -> 1.32 x 0.88 x 0.80 m.
    transform(obj, Matrix.Diagonal((1.075, 0.717, 0.845, 1.0)))
    reduce(obj, 380)
    top = mul(WOOD, grey(0.95))

    def classify(center, normal, slot, relative, absolute):
        if center.z > 0.70:
            return "wood_furniture", top
        return UPRIGHT, mul(WOOD_DARK, grey(1.1))
    dress(obj, classify, smooth=50)
    p = Piece("table")
    z = 0.795
    start = p.hard.mark()
    p.hard.span(-0.17, 0.17, -0.12, 0.12, z, z + 0.006, PAINT, (0.90, 0.88, 0.80), skip="b", div=0.12)
    p.hard.move(start, kit.shift(0.20, -0.10, 0) @ rot("Z", 17))
    p.round.lathe((-0.26, 0.08, z), [(0.045, 0), (0.085, 0.045), (0.078, 0.045), (0.04, 0.012), (0.0, 0.012)], PAINT, (0.88, 0.90, 0.95),
                  sides=10, caps="")
    p.round.lathe((0.02, 0.20, z + 0.041), [(0.038, 0), (0.038, 0.09), (0.032, 0.09), (0.032, 0.012), (0.0, 0.012)], PAINT,
                  (0.62, 0.30, 0.24), sides=8, axis=(1, 0.5, 0), caps="")

    props = extras(p)

    def age(point, normal, key, color):
        if key == "wood_furniture" and normal.z > 0.9:
            # Ring marks and the pale patch where the varnish has gone.
            ring = max(0.0, 1.0 - abs(math.hypot(point.x + 0.26, point.y - 0.08) - 0.13) / 0.06)
            color = mul(color, grey(1.0 - 0.16 * ring))
        return color
    grid_cut(obj, LEAN_TABLE - sum(count(item.data) for item in props), steps=(0.5, 0.36, 0.28, 0.22, 0.18, 0.15))
    aged = stains(33, floor=0.3, strength=0.45, blotch=0.45, streak=0.2, bare=0.8, keys=("wood_furniture", UPRIGHT))
    return finish("table", asset, [obj] + props, lambda point, normal, key, color: age(point, normal, key, aged(point, normal, key, color)), wear=1.0)


def wall_display(asset):
    """buildings/wall_display from the bookshelf of "Office furniture" (a9908244): a dark timber
    bookcase of seven boards with a few leftovers on it."""
    obj = load(OFFICE, ["Bookshelf"])
    centre(obj)
    # 2.0 x 0.42 x 2.5 m -> 1.70 x 0.50 x 1.77 m.
    transform(obj, Matrix.Diagonal((0.85, 1.19, 0.708, 1.0)))
    reduce(obj, 1000, planar_degrees=1.0)
    p = Piece("wall_display")
    # The boards of the original, measured after the scaling above (top faces).
    decks = sorted({round(polygon.center.z, 2) for polygon in obj.data.polygons
                    if polygon.normal.z > 0.9 and polygon.area > 0.2 and polygon.center.z < 1.6})
    for index, z in enumerate(decks[:5]):
        kind = ("box", "tin", "box", "jar", "tin")[index % 5]
        fill = (0.30, 0.20, 0.26, 0.14, 0.10)[index % 5]
        kit.goods(p.hard, p.round, -0.74, 0.74, -0.20, z + 0.002, 0.24, kind, 171 + index * 7, fill=fill, height=0.15)
    props = extras(p)
    grid_cut(obj, LEAN_DISPLAY - sum(count(item.data) for item in props), steps=(0.45, 0.36, 0.30, 0.25, 0.21, 0.18))
    body = mul(WOOD_DARK, grey(1.18))

    def classify(center, normal, slot, relative, absolute):
        if abs(normal.z) > 0.7:
            return "wood_furniture", mul(body, grey(1.05 if normal.z > 0 else 0.72))
        if abs(normal.x) > 0.7:
            return UPRIGHT, body
        return "wood_furniture", mul(body, grey(0.80 if normal.y < 0 and abs(center.y) < 0.2 else 1.0))
    dress(obj, classify, smooth=30)
    return finish("wall_display", asset, [obj] + props, stains(47, floor=0.3, strength=0.5, blotch=0.55, streak=0.45, dust=0.16, bare=0.3,
                                                               keys=("wood_furniture", UPRIGHT)), wear=0.8)


def repair_car(asset):
    """buildings/repair_car from "Abandoned & junk Car" (PLEXUS GAME ASSETS): a burnt-out saloon
    shell, stripped of its wheels and left on four blocks in the repair bay (nose towards +X)."""
    obj = load(CAR, ["Object026"], texture=CAR_TEXTURE)
    size = centre(obj)
    # 4.46 x 1.82 x 1.12 m -> 3.61 x 1.71 m on the floor; the shell is raised on blocks to 1.31 m.
    lift = 0.30
    transform(obj, Matrix.Translation((0, 0, lift)) @ Matrix.Diagonal((3.61 / size.x, 1.71 / size.y, (1.31 - lift) / size.z, 1.0)))
    reduce(obj, 3560)
    ash = (1.0, 1.0, 1.0)
    char = (0.26, 0.22, 0.20)
    rust = (0.80, 0.62, 0.50)

    def classify(center, normal, slot, relative, absolute):
        return "rust_metal", rust

    def burnt(color, key, relative, absolute):
        # Dark where the original is charred, rust in between, pale where the paint burnt to ash.
        if key != "rust_metal":
            return color
        tone = max(0.0, min(1.0, absolute / ASH_LUMA))
        return mix(char, rust, tone / 0.5) if tone < 0.5 else mix(rust, ash, (tone - 0.5) / 0.5)
    dress(obj, classify, smooth=40)
    p = Piece("repair_car")
    for x in (-1.12, 1.18):
        for y in (-0.62, 0.62):
            turn = 10.0 * (hsh(int(x * 10), int(y * 10), 5) - 0.5)
            start = p.soft.mark()
            p.soft.box((x, y, 0.095), (0.39, 0.19, 0.19), "concrete", (0.80, 0.80, 0.78), skip="b")
            p.soft.box((x, y, 0.19 + 0.045), (0.36, 0.20, 0.09), "planks", (0.78, 0.70, 0.60), skip="b")
            p.soft.move(start, rot("Z", 90.0 + turn, (x, y, 0)))

    def age(point, normal, key, color):
        if key == "rust_metal":
            soot = vnoise(point.x * 2.1 + 3, point.y * 2.6 + point.z * 1.9, 61)
            color = mul(color, grey(0.78 + 0.34 * soot))
            low = max(0.0, 1.0 - (point.z - lift) / 0.35)
            color = mix(color, mul(color, (0.62, 0.50, 0.42)), low * 0.55)
        return color
    return finish("repair_car", asset, [obj] + extras(p, kit.worn(0.2, 0.4, grain=0.08, dust=0.05, edge=1.0, seed=5)), age, ao=0.7, wear=burnt)


MODELS = {
    "cabinet": (("dev_cabinet",), cabinet, 1500),
    "table": (("buildings/table",), table, 1500),
    "wall_display": (("buildings/wall_display",), wall_display, 1500),
    "repair_car": (("buildings/repair_car",), repair_car, 4000),
}

if __name__ == "__main__":
    missing = [name for name in (AGED, OFFICE, CAR, CAR_TEXTURE) if not (SOURCE / name).exists()]
    if missing:
        raise SystemExit(f"[furniture_fab] originals missing under {SOURCE}: {', '.join(missing)}. Nothing was changed.")
    kit.run(MODELS, "furniture_fab")
