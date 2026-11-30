"""Step 2 environment pilot: facades (cladding), structure walls, door and floors.

Blender 5.3, background mode, from the repository root:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_walls.py
Optional: `-- name1 name2` builds only the pieces whose asset key ends with one of the names.

Writes assets/models/realpilot/env/<asset>.glb for every key of MODELS, each with the pivot
and bounding box of its Style A piece (checked by realpilot_env_common.export).

Coordinates used by the builders here: (x, o, z) = along the wall, out of the wall towards
the viewer (Godot +Z, Blender -Y) and up. The structure wall is 0.2 m thick (o = -0.1 .. 0.1);
cladding is a skin standing in front of it. A plain cladding piece is stretched in x by the
game, so its section is constant along x; only the 1 m window pieces have vertical parts.

Cladding runs are open at their ends (no end caps): an end is always hidden by the next piece
of the run, by the pilot-only corner post (<facade>_corner) or by the door surround
(<facade>_door). Those two have no Style A piece, so they are exported without a bounds check.
Window panes are single flat white "glass" faces: the game shader paints the room, curtains
and grime, so nothing is modelled behind the bars.
"""

import math
import sys
from pathlib import Path

from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from realpilot_env_common import Parts, export, make_object, remove, reset_scene, triangles  # noqa: E402

WALL_FACE = 0.10       # outer face of the structure wall
CLAD_BACK = 0.102      # where cladding end caps close against the wall
EAVE = 2.60
CLAD_BOTTOM = 0.025
GLASS_O = 0.106        # cladding window pane, just in front of the wall face
SILL_O = 0.28          # Style A sill reaches 0.284
WHITE = (1.0, 1.0, 1.0)
MOSS = (0.56, 0.66, 0.46)
DIRT = (0.60, 0.56, 0.50)
RUST = (0.66, 0.44, 0.30)
WOOD = (0.80, 0.72, 0.62)   # interior joinery: the grey trim texture warmed towards old varnish


def rgb(shade):
    return (shade, shade, shade) if isinstance(shade, (int, float)) else tuple(shade)


class Build:
    """Parts in (x, o, z); face winding is fixed from a normal hint, so mirroring is safe."""

    def __init__(self):
        self.parts = Parts()
        self.mirror = False   # True: build the far side of a wall (o -> -o)

    def quad(self, points, hint, key, shade=1.0, uvs=None):
        sign = -1.0 if self.mirror else 1.0
        vertices = [Vector((x, -o * sign, z)) for x, o, z in points]
        normal = (vertices[1] - vertices[0]).cross(vertices[2] - vertices[0])
        if normal.dot(Vector((hint[0], -hint[1] * sign, hint[2]))) < 0.0:
            vertices.reverse()
            uvs = list(reversed(uvs)) if uvs else None
        self.parts.add([tuple(v) for v in vertices], [tuple(range(len(vertices)))], key, rgb(shade),
                       [uvs] if uvs else None)

    def box(self, x0, x1, o0, o1, z0, z1, key, shade=1.0, skip=""):
        """skip: faces to leave out, any of l r (x), b f (o: back, front), d u (z)."""
        faces = {
            "l": ([(x0, o0, z0), (x0, o1, z0), (x0, o1, z1), (x0, o0, z1)], (-1, 0, 0)),
            "r": ([(x1, o0, z0), (x1, o1, z0), (x1, o1, z1), (x1, o0, z1)], (1, 0, 0)),
            "b": ([(x0, o0, z0), (x1, o0, z0), (x1, o0, z1), (x0, o0, z1)], (0, -1, 0)),
            "f": ([(x0, o1, z0), (x1, o1, z0), (x1, o1, z1), (x0, o1, z1)], (0, 1, 0)),
            "d": ([(x0, o0, z0), (x1, o0, z0), (x1, o1, z0), (x0, o1, z0)], (0, 0, -1)),
            "u": ([(x0, o0, z1), (x1, o0, z1), (x1, o1, z1), (x0, o1, z1)], (0, 0, 1)),
        }
        for name, (points, hint) in faces.items():
            if name not in skip:
                self.quad(points, hint, key, shade)

    def prism(self, section, x0, x1, key, shade=1.0, caps="lr", skip=()):
        """A convex (o, z) section swept from x0 to x1. skip: indices of side faces left out."""
        count = len(section)
        co = sum(p[0] for p in section) / count
        cz = sum(p[1] for p in section) / count
        for index in range(count):
            if index in skip:
                continue
            (o0, z0), (o1, z1) = section[index], section[(index + 1) % count]
            hint = (0, (o0 + o1) / 2 - co, (z0 + z1) / 2 - cz)
            self.quad([(x0, o0, z0), (x1, o0, z0), (x1, o1, z1), (x0, o1, z1)], hint, key, shade)
        if "l" in caps:
            self.quad([(x0, o, z) for o, z in section], (-1, 0, 0), key, shade)
        if "r" in caps:
            self.quad([(x1, o, z) for o, z in section], (1, 0, 0), key, shade)

    def extrude(self, profile, x0, x1, caps="", back=CLAD_BACK, top=True, cap_key=None):
        """profile: [(o, z, key, shade)] bottom to top; key and shade belong to the segment
        that starts at the point. caps: "l", "r" close the section against `back`."""
        for (o0, z0, key, shade), (o1, z1, _k, _s) in zip(profile, profile[1:]):
            hint = (0, z1 - z0, o0 - o1)
            self.quad([(x0, o0, z0), (x1, o0, z0), (x1, o1, z1), (x0, o1, z1)], hint, key, shade)
        key = cap_key or profile[0][2]
        outline = [(p[0], p[1]) for p in profile] + [(back, profile[-1][1]), (back, profile[0][1])]
        if "l" in caps:
            self.quad([(x0, o, z) for o, z in outline], (-1, 0, 0), key, 0.8)
        if "r" in caps:
            self.quad([(x1, o, z) for o, z in outline], (1, 0, 0), key, 0.8)
        if top and abs(profile[-1][0] - back) > 0.001:
            z = profile[-1][1]
            self.quad([(x0, back, z), (x1, back, z), (x1, profile[-1][0], z), (x0, profile[-1][0], z)],
                      (0, 0, 1), profile[-1][2] if len(profile[-1]) > 2 else key, 0.8)

    def plank(self, cx, cz, length, width, o0, o1, degrees, key, shade=1.0):
        """A board lying against the wall, turned about the wall normal."""
        c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
        corners = [(-length / 2, -width / 2), (length / 2, -width / 2), (length / 2, width / 2), (-length / 2, width / 2)]
        flat = [(cx + a * c - b * s, cz + a * s + b * c) for a, b in corners]
        self.quad([(x, o1, z) for x, z in flat], (0, 1, 0), key, shade)
        for index in range(4):
            (xa, za), (xb, zb) = flat[index], flat[(index + 1) % 4]
            hint = ((xa + xb) / 2 - cx, 0, (za + zb) / 2 - cz)
            self.quad([(xa, o0, za), (xb, o0, zb), (xb, o1, zb), (xa, o1, za)], hint, key, shade * 0.8)


def clip(profile, low, high):
    """The part of a profile between two heights."""
    result = []
    for (o0, z0, key, shade), (o1, z1, _k, _s) in zip(profile, profile[1:]):
        if z1 < z0 - 1e-6 or (abs(z1 - z0) < 1e-6):
            # level or overhanging segment: keep whole when inside
            if low - 1e-6 <= z0 <= high + 1e-6 and low - 1e-6 <= z1 <= high + 1e-6 and low < z0 < high:
                if not result:
                    result.append((o0, z0, key, shade))
                else:
                    result[-1] = (result[-1][0], result[-1][1], key, shade)
                result.append((o1, z1, key, shade))
            continue
        if z1 <= low or z0 >= high:
            continue
        a = max(low, z0)
        b = min(high, z1)
        oa = o0 + (o1 - o0) * (a - z0) / (z1 - z0)
        ob = o0 + (o1 - o0) * (b - z0) / (z1 - z0)
        if result and abs(result[-1][0] - oa) < 1e-6 and abs(result[-1][1] - a) < 1e-6:
            result[-1] = (oa, a, key, shade)
        else:
            result.append((oa, a, key, shade))
        result.append((ob, b, key, shade))
    return result


def refine(profile, step=0.3, heights=None):
    """Add points on long vertical runs so the vertex-colour ageing has something to hold on to.
    heights: put points only at these heights instead (the lean door surrounds)."""
    result = []
    for first, second in zip(profile, profile[1:]):
        result.append(first)
        rise = second[1] - first[1]
        if heights is not None:
            for z in sorted(heights):
                if first[1] + 0.02 < z < second[1] - 0.02:
                    t = (z - first[1]) / rise
                    result.append((first[0] + (second[0] - first[0]) * t, z, first[2], first[3]))
        elif rise > step * 1.5:
            count = int(math.ceil(rise / step))
            for index in range(1, count):
                t = index / count
                result.append((first[0] + (second[0] - first[0]) * t, first[1] + rise * t, first[2], first[3]))
    result.append(profile[-1])
    return result


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def ager(target=MOSS, amount=0.42, band=0.7, eave=0.12, stain=None, extra=None, light_keys=("trim",)):
    """color_fn: dirt towards the ground, a darker strip under the eave, dark undersides,
    optional stain(x, z) -> 0..1 (streaks under a sill) and extra(point, o, key) -> factor."""

    def color(point, normal, key, base):
        x, o, z = point.x, -point.y, point.z
        if key == "glass":
            return base   # the shader paints the pane; white keeps its colours
        result = base
        t = max(0.0, min(1.0, 1.0 - z / band)) ** 1.5
        strength = amount * (0.75 if key in light_keys else 1.0)
        result = tuple(c * m for c, m in zip(result, mix(WHITE, target, t * strength / 0.42)))
        if eave and z > 2.25:
            result = tuple(c * (1.0 - eave * min(1.0, (z - 2.25) / 0.3)) for c in result)
        if normal.z < -0.5:
            result = tuple(c * 0.6 for c in result)
        if stain is not None:
            s = stain(x, z)
            if s > 0.0:
                result = tuple(c * m for c, m in zip(result, mix(WHITE, (0.60, 0.60, 0.52), s)))
        if extra is not None:
            f = extra(point, o, key)
            result = tuple(c * m for c, m in zip(result, rgb(f)))
        return tuple(max(0.0, min(1.0, c)) for c in result)

    return color


# ---------------------------------------------------------------- cladding sections

def siding_profile():
    """Painted lap siding: 25 cm boards (the texture has 8 per 2 m, joints on 0.25 m),
    a skirt board with a sloped water table and a frieze board under the eave."""
    points = [(0.136, CLAD_BOTTOM, "trim", 0.9), (0.136, 0.215, "trim", 0.75), (0.145, 0.215, "trim", 1.0),
              (0.145, 0.225, "trim", 1.0)]
    shades = (1.0, 0.94, 0.98, 0.9, 1.0, 0.95, 0.92, 0.99, 0.94)
    for board in range(1, 10):
        z = board * 0.25
        upper = min(z + 0.25, 2.45)
        points.append((0.134, z, "siding", shades[board - 1]))
        points.append((0.112, upper, "siding", 0.7))
    points[-1] = (0.112, 2.45, "trim", 0.75)
    points += [(0.14, 2.45, "trim", 1.0), (0.14, EAVE, "trim", 1.0)]
    return points


def panel_profile(heights=None):
    """Precast concrete panel: plinth, a horizontal joint groove, a projecting top band."""
    return refine([(0.150, CLAD_BOTTOM, "panel", 0.72), (0.150, 0.40, "panel", 0.8), (0.128, 0.43, "panel", 1.0),
                   (0.128, 1.42, "panel", 0.6), (0.116, 1.435, "panel", 0.55), (0.116, 1.455, "panel", 0.6),
                   (0.128, 1.47, "panel", 0.96),
                   (0.128, 2.45, "panel", 0.7), (0.160, 2.465, "panel", 0.88), (0.165, EAVE, "panel", 1.0)], heights=heights)


def logs_profile(low=0.08, courses=9, segments=6):
    """Half-round log courses on a low sill."""
    points = [(0.14, CLAD_BOTTOM, "logs", 0.62), (0.14, low, "logs", 0.5)]
    pitch = (EAVE - low) / courses
    shades = (0.92, 1.0, 0.86, 0.97, 0.9, 1.0, 0.88, 0.95, 0.9)
    for course in range(courses):
        centre = low + pitch * (course + 0.5)
        for step in range(segments + (1 if course == courses - 1 else 0)):
            angle = math.pi * step / segments
            points.append((0.108 + 0.076 * math.sin(angle), centre - pitch / 2 * math.cos(angle), "logs", shades[course]))
    return points


TRAILER_RIBS = (0.667, 1.0, 1.333, 1.667, 2.0, 2.333)


def trailer_profile():
    """Mobile home in painted sheet metal: a recessed skirt of vertical-ribbed sheet, a drip
    rail, flat panels parted by narrow square raised seams (on the ribs of the texture, every
    third of a metre), one panel in the faded second colour, and a roof rail."""
    panel, rib, half = 0.127, 0.139, 0.011
    faded = (0.66, 0.80, 0.80)
    shades = (1.0, faded, 0.97, 1.0, 0.95, 1.0, 0.97)
    points = [(0.114, CLAD_BOTTOM, "corrugated", 0.7), (0.114, 0.355, "trim", 0.55), (0.152, 0.355, "trim", 1.0),
              (0.152, 0.385, "trim", 0.95), (panel, 0.41, "metal_siding", shades[0])]
    for index, z in enumerate(TRAILER_RIBS):
        points += [(panel, z - half, "metal_siding", 0.55), (rib, z - half, "metal_siding", 1.0),
                   (rib, z + half, "metal_siding", 1.0), (panel, z + half, "metal_siding", shades[index + 1])]
    points += [(panel, 2.50, "trim", 0.55), (0.156, 2.50, "trim", 1.0), (0.156, EAVE, "trim", 1.0)]
    return points


def brick_profile(heights=None):
    """Brick wall: projecting plinth with a sloped top, a string course and a fascia board."""
    return refine([(0.152, CLAD_BOTTOM, "brick", 0.8), (0.152, 0.335, "brick", 0.9), (0.128, 0.37, "brick", 1.0),
                   (0.128, 2.36, "brick", 0.6), (0.146, 2.36, "brick", 0.92), (0.146, 2.43, "brick", 0.95),
                   (0.128, 2.455, "brick", 0.85),
                   (0.128, 2.50, "trim", 0.6), (0.162, 2.50, "trim", 1.0), (0.162, EAVE, "trim", 1.0)], heights=heights)


def workshop_profile():
    """Corrugated sheets (ribs come from the texture): base flashing, one sheet lap, eave flashing."""
    return refine([(0.142, CLAD_BOTTOM, "corrugated", 0.86), (0.142, 0.15, "corrugated", 0.8),
                   (0.118, 0.19, "corrugated", 0.95),
                   (0.114, 1.36, "corrugated", 0.55), (0.128, 1.36, "corrugated", 1.0),
                   (0.116, 2.47, "trim", 0.6), (0.143, 2.47, "trim", 0.92), (0.143, EAVE, "trim", 1.0)])


# ---------------------------------------------------------------- cladding windows

def window(b, profile, main_key, spec):
    """Cut the cladding around an opening and build a self-contained window in it.

    The wall behind is solid, so the pane sits just in front of the wall face and the depth
    comes from the casing, the sash and the sill standing proud of it.
    """
    hw, zb, zt = spec["half"], spec["bottom"], spec["top"]
    cw, co = spec["casing"], spec["casing_o"]
    ckey, cshade = spec.get("casing_key", "trim"), spec.get("casing_shade", 1.0)
    hx = hw + cw * 0.6
    # skin: side columns, and strips below / above the opening
    b.extrude(profile, -0.5, -hx)
    b.extrude(profile, hx, 0.5)
    cuts = [-hx, 0.0, hx]
    below = clip(profile, CLAD_BOTTOM, zb - 0.03)
    for left, right in zip(cuts, cuts[1:]):
        b.extrude(below, left, right, top=False)
    b.extrude(clip(profile, zt + cw * 0.5, EAVE), -hx, hx)
    # casing: jambs and head, whose inner faces are the reveal
    for sign in (-1, 1):
        x0, x1 = sorted((sign * hw, sign * (hw + cw)))
        b.box(x0, x1, CLAD_BACK, co, zb - 0.03, zt + cw, ckey, cshade, skip="b")
    b.box(-hw, hw, CLAD_BACK, co, zt, zt + cw, ckey, cshade, skip="blr")
    if spec.get("head_cap", True):
        b.prism([(CLAD_BACK, zt + cw), (co + 0.03, zt + cw), (co + 0.03, zt + cw + 0.012), (CLAD_BACK, zt + cw + 0.04)],
                -hw - cw - 0.02, hw + cw + 0.02, ckey, cshade)
    # sash frame, bars, panes
    sf, so = spec.get("sash", 0.035), GLASS_O + spec.get("sash_depth", 0.03)
    skey = spec.get("sash_key", "trim")
    sshade = spec.get("sash_shade", 0.93)
    b.box(-hw, -hw + sf, GLASS_O, so, zb, zt, skey, sshade, skip="bl")
    b.box(hw - sf, hw, GLASS_O, so, zb, zt, skey, sshade, skip="br")
    b.box(-hw + sf, hw - sf, GLASS_O, so, zt - sf, zt, skey, sshade, skip="bulr")
    b.box(-hw + sf, hw - sf, GLASS_O, so, zb, zb + sf, skey, sshade, skip="bdlr")
    bar = spec.get("bar", 0.026)
    xs = [-hw + sf] + [x for x in spec.get("vbars", [])] + [hw - sf]
    zs = [zb + sf] + [z for z in spec.get("hbars", [])] + [zt - sf]
    for x in xs[1:-1]:
        b.box(x - bar / 2, x + bar / 2, GLASS_O, so - 0.006, zs[0], zs[-1], skey, sshade, skip="bud")
    for z in zs[1:-1]:
        b.box(xs[0], xs[-1], GLASS_O, so - 0.004, z - bar / 2, z + bar / 2, skey, sshade, skip="blr")
    # one flat pane behind the bars (the shader draws room, curtain and grime on it)
    b.quad([(xs[0], GLASS_O, zs[0]), (xs[-1], GLASS_O, zs[0]), (xs[-1], GLASS_O, zs[-1]), (xs[0], GLASS_O, zs[-1])],
           (0, 1, 0), "glass", 1.0)
    for column, row in spec.get("patched", ()):
        b.box(xs[column] - 0.01, xs[column + 1] + 0.01, GLASS_O, so - 0.012, zs[row] - 0.01, zs[row + 1] + 0.01,
              spec["patch_key"], 0.82, skip="b")
    # sill with a sloped top and a drip nose; an apron board below it
    sw = hw + cw + spec.get("sill_over", 0.04)
    so_ = spec.get("sill_o", SILL_O)
    b.prism([(CLAD_BACK, zb + 0.012), (so_, zb - 0.006), (so_, zb - 0.04), (so_ - 0.02, zb - 0.05), (CLAD_BACK, zb - 0.05)],
            -sw, sw, spec.get("sill_key", ckey), spec.get("sill_shade", cshade))
    apron = spec.get("apron", 0.0)
    if apron > 0.0:
        b.box(-hw - cw, hw + cw, CLAD_BACK, co - 0.008, zb - 0.05 - apron, zb - 0.05, ckey, tuple(c * 0.95 for c in rgb(cshade)), skip="bu")


def sill_stain(spec, strength=1.0, reach=0.8):
    hx = spec["half"] + spec["casing"] * 0.6
    top = spec["bottom"] - 0.05
    marks = [(-0.5, 0.0), (-hx, 0.85), (0.0, 0.4), (hx, 1.0), (0.5, 0.0)]

    def stain(x, z):
        if z > top + 0.03:
            return 0.0
        across = 0.0
        for (xa, sa), (xb, sb) in zip(marks, marks[1:]):
            if xa - 1e-4 <= x <= xb + 1e-4:
                across = sa + (sb - sa) * (x - xa) / (xb - xa)
                break
        return strength * across * max(0.0, 1.0 - (top - z) / reach)

    return stain


HOUSE_WINDOW = {"half": 0.30, "bottom": 0.98, "top": 1.93, "casing": 0.07, "casing_o": 0.166,
                "vbars": [0.0], "hbars": [1.455], "apron": 0.08}
APARTMENT_WINDOW = {"half": 0.27, "bottom": 1.0, "top": 1.90, "casing": 0.05, "casing_o": 0.172,
                    "casing_key": "panel", "casing_shade": 0.84, "head_cap": False, "vbars": [-0.07],
                    "sash": 0.04, "sill_over": 0.03}
CABIN_WINDOW = {"half": 0.29, "bottom": 1.0, "top": 1.84, "casing": 0.085, "casing_o": 0.205,
                "vbars": [0.0], "hbars": [1.42], "sash_depth": 0.035, "sill_over": 0.03,
                "casing_shade": (0.62, 0.52, 0.42), "sash_shade": (0.55, 0.47, 0.38)}
TRAILER_WINDOW = {"half": 0.31, "bottom": 1.17, "top": 1.90, "casing": 0.035, "casing_o": 0.158,
                  "head_cap": False, "sash": 0.022, "bar": 0.018, "hbars": [1.535], "sill_o": 0.185,
                  "sill_over": 0.0}
VILLA_WINDOW = {"half": 0.33, "bottom": 0.95, "top": 1.95, "casing": 0.075, "casing_o": 0.168,
                "vbars": [0.0], "hbars": [1.62], "sash": 0.04, "sash_depth": 0.034, "sill_over": 0.05}
WORKSHOP_WINDOW = {"half": 0.27, "bottom": 1.15, "top": 1.95, "casing": 0.04, "casing_o": 0.152,
                   "head_cap": False, "sash": 0.024, "bar": 0.016, "vbars": [-0.075, 0.075], "hbars": [1.55],
                   "patched": ((0, 0),), "patch_key": "corrugated", "sash_shade": 0.7, "casing_shade": 0.78,
                   "sill_over": 0.02, "sill_o": 0.275}


def logs_ao(point, o, key):
    """Dark chinking in the joints between log courses."""
    if key != "logs" or o > 0.19 or o < 0.105:
        return 1.0
    return 0.5 + 0.5 * min(1.0, (o - 0.108) / 0.05)


def rust_low(point, o, key):
    """Rust creeping up a metal sheet from its lower edge."""
    if key not in ("metal_siding", "corrugated"):
        return 1.0
    t = max(0.0, min(1.0, 1.0 - (point.z - 0.3) / 0.6)) ** 2
    return mix(WHITE, RUST, t * 0.6)


CLADDING = {
    # name: (profile, main key, window spec, ager arguments, smooth)
    "house_siding": (siding_profile, "siding", HOUSE_WINDOW, {"target": MOSS, "amount": 0.46, "band": 0.8}, False),
    "apartment_panel": (panel_profile, "panel", APARTMENT_WINDOW, {"target": DIRT, "amount": 0.36, "band": 0.9}, False),
    "cabin_logs": (logs_profile, "logs", CABIN_WINDOW, {"target": MOSS, "amount": 0.40, "band": 0.9, "extra": logs_ao,
                                                         "eave": 0.08}, True),
    "trailer_metal": (trailer_profile, "metal_siding", TRAILER_WINDOW,
                      {"target": DIRT, "amount": 0.30, "band": 0.5, "extra": rust_low}, False),
    "villa_brick": (brick_profile, "brick", VILLA_WINDOW, {"target": MOSS, "amount": 0.40, "band": 0.7}, False),
    "workshop_metal": (workshop_profile, "corrugated", WORKSHOP_WINDOW,
                       {"target": RUST, "amount": 0.42, "band": 0.9, "extra": rust_low}, False),
}


def build_cladding(name, with_window):
    profile_fn, key, spec, ageing, smooth = CLADDING[name]
    profile = profile_fn()
    b = Build()
    ageing = dict(ageing)
    if not with_window:
        # the roller door of the repair garage does not cover the ends of its neighbours
        b.extrude(profile, -0.5, 0.5, caps="lr" if name == "workshop_metal" else "", cap_key=key)
    else:
        window(b, profile, key, spec)
        ageing["stain"] = sill_stain(spec)
        if name == "cabin_logs":
            # boarded up: two rough planks nailed across the casing
            b.plank(0.02, 1.57, 0.86, 0.13, spec["casing_o"], spec["casing_o"] + 0.024, 9, "logs", 0.95)
            b.plank(-0.01, 1.25, 0.84, 0.12, spec["casing_o"], spec["casing_o"] + 0.024, -6, "logs", 0.85)
        if name == "trailer_metal":
            # a small aluminium awning over the window carries the piece out to the sill line
            zt, hw = spec["top"], spec["half"] + 0.07
            b.prism([(CLAD_BACK, zt + 0.20), (SILL_O, zt + 0.045), (SILL_O, zt + 0.02), (CLAD_BACK, zt + 0.17)],
                    -hw, hw, "metal_siding", 0.9)
            for sign in (-1, 1):
                b.quad([(sign * hw, CLAD_BACK, zt + 0.17), (sign * hw, SILL_O, zt + 0.02), (sign * hw, CLAD_BACK, zt + 0.02)],
                       (sign, 0, 0), "metal_siding", 0.75)
                b.quad([(sign * (hw - 0.001), CLAD_BACK, zt + 0.17), (sign * (hw - 0.001), SILL_O, zt + 0.02),
                        (sign * (hw - 0.001), CLAD_BACK, zt + 0.02)], (-sign, 0, 0), "metal_siding", 0.55)
    return make_object(name, b.parts, ager(**ageing), smooth_angle=math.radians(35) if smooth else None)


# ---------------------------------------------------------------- corner posts and door surrounds
# Pilot-only pieces (no Style A piece of these names). The game puts a corner post with its
# origin on the corner of the building footprint and its +x +o quadrant outside; a door
# surround stands like a 1 m window piece in front of the structure piece dev_door.

DOOR_HALF = 0.412      # dev_door opens x +-0.40; an open leaf (hinge -0.37, 78 mm thick) reaches 0.409
DOOR_TOP = 2.14
DOOR_HEAD = 2.30       # covers dev_door's own architrave cap (up to 2.275, out to 0.13)
POST_HEIGHTS = (CLAD_BOTTOM, 0.3, 0.8, 2.25, EAVE)
CABIN_WOOD = (0.62, 0.52, 0.42)

# name: (corner post, door surround). Post: None = the wall section itself, mitred round the
# corner; else (key, shade, chamfer). Door: ("casing", key, shade, drip cap) = plain boards
# round the opening; ("strip", lintel key, lintel shade) = the wall section with a lintel.
EXTRAS = {
    "house_siding": (("trim", 1.0, 0.0), ("casing", "trim", 1.0, True)),
    "apartment_panel": (None, ("strip", "concrete", 1.0)),
    "cabin_logs": (("planks_v", (0.74, 0.62, 0.50), 0.035), ("casing", "trim", CABIN_WOOD, False)),
    "trailer_metal": (("trim", 1.0, 0.0), ("casing", "trim", 1.0, False)),
    "villa_brick": (None, ("strip", "concrete", 1.0)),
    "workshop_metal": (("trim", 0.85, 0.0), ("casing", "trim", 0.78, False)),
}


def plain_ager(name):
    ageing = dict(CLADDING[name][3])
    if name == "cabin_logs":
        ageing.pop("extra")
    return ager(**ageing)


def build_corner(name):
    profile = CLADDING[name][0]()
    style = EXTRAS[name][0]
    b = Build()
    if style is None:
        lap = -0.002   # under the end of the run, so no hairline opens between them
        for (o0, z0, key, shade), (o1, z1, _k, _s) in zip(profile, profile[1:]):
            b.quad([(lap, o0, z0), (o0, o0, z0), (o1, o1, z1), (lap, o1, z1)], (0, z1 - z0, o0 - o1), key, shade)
            b.quad([(o0, lap, z0), (o0, o0, z0), (o1, o1, z1), (o1, lap, z1)], (z1 - z0, 0, o0 - o1), key, shade)
        reach, key = profile[-1][0], profile[-1][2]
        b.quad([(0, 0, EAVE), (reach, 0, EAVE), (reach, reach, EAVE), (0, reach, EAVE)], (0, 0, 1), key, 0.8)
    else:
        key, shade, cut = style
        reach = max(point[0] for point in profile) + 0.016
        lap = -0.003
        for z0, z1 in zip(POST_HEIGHTS, POST_HEIGHTS[1:]):
            outline = [(lap, WALL_FACE), (lap, reach), (reach - cut, reach), (reach, reach - cut), (reach, lap), (WALL_FACE, lap)]
            if cut <= 0.0:
                outline.pop(3)
            for (xa, oa), (xb, ob) in zip(outline, outline[1:]):
                hint = (oa - ob, xb - xa, 0)
                b.quad([(xa, oa, z0), (xb, ob, z0), (xb, ob, z1), (xa, oa, z1)], hint, key, shade)
        top = [(0, 0), (0, reach), (reach - cut, reach), (reach, reach - cut), (reach, 0)]
        b.quad([(x, o, EAVE) for x, o in top], (0, 0, 1), key, tuple(c * 0.8 for c in rgb(shade)))
    return make_object(name + "_corner", b.parts, plain_ager(name))


def build_door_surround(name):
    profile_fn, key = CLADDING[name][0], CLADDING[name][1]
    style = EXTRAS[name][1]
    b = Build()
    hw = DOOR_HALF
    if style[0] == "casing":
        _kind, ckey, cshade, drip = style
        profile = profile_fn()
        front = max(point[0] for point in profile) + 0.010
        heights = (CLAD_BOTTOM, 0.3, 0.8, DOOR_TOP)
        for sign in (-1, 1):
            x0, x1 = sorted((sign * hw, sign * 0.5))
            for z0, z1 in zip(heights, heights[1:]):
                b.box(x0, x1, CLAD_BACK, front, z0, z1, ckey, cshade, skip="bdu")
        b.box(-0.5, 0.5, CLAD_BACK, front, DOOR_TOP, DOOR_HEAD, ckey, cshade, skip="bd")
        b.quad([(-hw, CLAD_BACK, DOOR_TOP), (hw, CLAD_BACK, DOOR_TOP), (hw, front, DOOR_TOP), (-hw, front, DOOR_TOP)],
               (0, 0, -1), ckey, cshade)
        if drip:
            b.prism([(CLAD_BACK, DOOR_HEAD), (front + 0.03, DOOR_HEAD), (front + 0.03, DOOR_HEAD + 0.012), (CLAD_BACK, DOOR_HEAD + 0.04)],
                    -0.5, 0.5, ckey, cshade, skip=(3,))
    else:
        _kind, lkey, lshade = style
        band = CLADDING[name][3]["band"]
        profile = profile_fn(heights=(band, 2.25))
        # dev_door's architrave stands 18 mm proud of the wall: keep the strips in front of it
        side = [(max(o, 0.123), z, k, s) for o, z, k, s in clip(profile, CLAD_BOTTOM, DOOR_TOP)]
        outline = [(o, z) for o, z, _k, _s in side] + [(CLAD_BACK, DOOR_TOP), (CLAD_BACK, CLAD_BOTTOM)]
        for sign in (-1, 1):
            x0, x1 = sorted((sign * hw, sign * 0.5))
            b.extrude(side, x0, x1, top=False)
            b.quad([(sign * hw, o, z) for o, z in outline], (-sign, 0, 0), key, 0.8)
        front = max(point[0] for point in profile if point[1] < 2.4) + 0.004
        b.box(-0.5, 0.5, CLAD_BACK, front, DOOR_TOP, DOOR_HEAD, lkey, lshade, skip="b")
    b.extrude(clip(profile, DOOR_HEAD, EAVE), -0.5, 0.5)
    return make_object(name + "_door", b.parts, plain_ager(name),
                       smooth_angle=math.radians(35) if CLADDING[name][4] else None)


# ---------------------------------------------------------------- structure walls

def wall_profile():
    """One face of an inner wall: skirting board, a painted dado under a chair rail, plaster
    and a thin cornice strip. Everything runs along x, so 1 m modules join without a seam."""
    dado = (0.80, 0.86, 0.80)
    return refine([(0.112, 0.0, "trim", 0.95), (0.112, 0.13, "trim", 1.0), (WALL_FACE, 0.148, "plaster", dado),
                   (WALL_FACE, 0.835, "trim", 0.7), (0.111, 0.84, "trim", 1.0), (0.111, 0.865, "trim", 1.0),
                   (WALL_FACE, 0.875, "plaster", 1.0),
                   (WALL_FACE, 2.52, "trim", 0.7), (0.106, 2.53, "trim", 0.95), (0.106, EAVE, "trim", 1.0)], 0.45)


def wall_ager(stain=None):
    def grime(point, o, key):
        if key == "glass":
            return 1.0
        if key == "trim":
            return WOOD
        return 0.78 if point.z > 2.595 and abs(o) < 0.105 else 1.0

    return ager(target=DIRT, amount=0.34, band=0.6, eave=0.06, stain=stain, extra=grime)


def both_faces(b, build):
    for mirror in (False, True):
        b.mirror = mirror
        build()
    b.mirror = False


def build_dev_wall():
    b = Build()
    profile = wall_profile()
    both_faces(b, lambda: b.extrude(profile, -0.5, 0.5, caps="lr", back=0.0, cap_key="plaster"))
    return make_object("dev_wall", b.parts, wall_ager())


def build_window_wall():
    """Wall with a window opening (x +-0.31, z 0.91 .. 1.88), the same on both faces."""
    b = Build()
    profile = wall_profile()
    hw, zb, zt = 0.31, 0.91, 1.88

    def face():
        b.extrude(profile, -0.5, -hw, caps="l", back=0.0, cap_key="plaster")
        b.extrude(profile, hw, 0.5, caps="r", back=0.0, cap_key="plaster")
        b.extrude(clip(profile, 0.0, zb), -hw, hw, top=False, back=0.0)
        b.extrude(clip(profile, zt, EAVE), -hw, hw, back=0.0)
        # window board on this face
        b.prism([(WALL_FACE - 0.01, zb + 0.004), (0.127, zb + 0.004), (0.127, zb - 0.02), (0.118, zb - 0.03), (WALL_FACE - 0.01, zb - 0.03)],
                -hw - 0.05, hw + 0.05, "trim", 1.0)
        # architrave around the opening
        for sign in (-1, 1):
            x0, x1 = sorted((sign * hw, sign * (hw + 0.05)))
            b.box(x0, x1, WALL_FACE - 0.005, 0.112, zb + 0.004, zt + 0.05, "trim", 0.97, skip="bd")
        b.box(-hw, hw, WALL_FACE - 0.005, 0.112, zt, zt + 0.05, "trim", 0.97, skip="blr")

    both_faces(b, face)
    # lining of the opening (reveal), sash and panes; the pane is two-sided
    lining = 0.028
    b.box(-hw, -hw + lining, -WALL_FACE, WALL_FACE, zb, zt, "trim", 0.9, skip="ldu")
    b.box(hw - lining, hw, -WALL_FACE, WALL_FACE, zb, zt, "trim", 0.9, skip="rdu")
    b.box(-hw, hw, -WALL_FACE, WALL_FACE, zt - lining, zt, "trim", 0.8, skip="lru")
    b.box(-hw, hw, -WALL_FACE, WALL_FACE, zb, zb + 0.004, "trim", 1.0, skip="lrd")
    x0, x1, z0, z1 = -hw + lining, hw - lining, zb + 0.004, zt - lining
    sf, depth = 0.04, 0.026
    b.box(x0, x0 + sf, -depth, depth, z0, z1, "trim", 0.95, skip="l")
    b.box(x1 - sf, x1, -depth, depth, z0, z1, "trim", 0.95, skip="r")
    b.box(x0 + sf, x1 - sf, -depth, depth, z1 - sf, z1, "trim", 0.95, skip="lru")
    b.box(x0 + sf, x1 - sf, -depth, depth, z0, z0 + sf, "trim", 0.95, skip="lrd")
    b.box(-0.016, 0.016, -depth + 0.006, depth - 0.006, z0 + sf, z1 - sf, "trim", 0.95, skip="ud")
    mid = 1.43
    b.box(x0 + sf, x1 - sf, -depth + 0.004, depth - 0.004, mid - 0.015, mid + 0.015, "trim", 0.95, skip="lr")
    for za, zc in ((z0 + sf, mid - 0.015), (mid + 0.015, z1 - sf)):
        for xa, xc in ((x0 + sf, -0.016), (0.016, x1 - sf)):
            for side in (1, -1):
                b.quad([(xa, side * 0.004, za), (xc, side * 0.004, za), (xc, side * 0.004, zc), (xa, side * 0.004, zc)],
                       (0, side, 0), "glass", 1.0)
    return make_object("window_wall", b.parts, wall_ager())


def build_dev_door():
    """Wall with a door opening (x +-0.40, z 0 .. 2.14): lined frame with architraves on both
    faces. The leaf is a separate piece hinged at x = -0.37."""
    b = Build()
    profile = wall_profile()
    hw, top = 0.40, 2.14
    inner, outer, face_o, head = 0.368, 0.47, 0.118, 2.235

    def face():
        b.extrude(profile, -0.5, -hw, caps="l", back=0.0, cap_key="plaster")
        b.extrude(profile, hw, 0.5, caps="r", back=0.0, cap_key="plaster")
        b.extrude(clip(profile, top, EAVE), -hw, hw, back=0.0)
        # architrave: two legs and a head with a small cap moulding
        for sign in (-1, 1):
            x0, x1 = sorted((sign * inner, sign * outer))
            b.box(x0, x1, 0.0, face_o, 0.0, head, "trim", 1.0, skip="bd" + ("r" if sign < 0 else "l"))
        b.box(-inner, inner, 0.0, face_o, top, head, "trim", 1.0, skip="blrud")
        b.prism([(WALL_FACE, head), (face_o + 0.012, head), (face_o + 0.012, head + 0.022), (WALL_FACE, head + 0.04)],
                -outer - 0.015, outer + 0.015, "trim", 1.0)
        # threshold half
        b.prism([(0.0, 0.0), (0.112, 0.0), (0.112, 0.03), (0.09, 0.05), (0.0, 0.05)], -inner, inner, "trim", 0.72, caps="", skip=(0, 4))

    both_faces(b, face)
    # reveal of the frame (jamb faces towards the opening, underside of the head)
    for sign in (-1, 1):
        b.quad([(sign * inner, -face_o, 0.0), (sign * inner, face_o, 0.0), (sign * inner, face_o, top), (sign * inner, -face_o, top)],
               (-sign, 0, 0), "trim", 0.86)
    b.quad([(-inner, -face_o, top), (inner, -face_o, top), (inner, face_o, top), (-inner, face_o, top)], (0, 0, -1), "trim", 1.0)
    return make_object("dev_door", b.parts, wall_ager())


# Panels of the door texture (u from the hinge side, v from the top of the leaf): six upper
# panels and the planked lower panel.
DOOR_PANELS = [(0.135, 0.455, 0.045, 0.24), (0.515, 0.84, 0.045, 0.24), (0.135, 0.455, 0.265, 0.46),
               (0.515, 0.84, 0.265, 0.46), (0.135, 0.455, 0.48, 0.68), (0.515, 0.84, 0.48, 0.68),
               (0.155, 0.79, 0.715, 0.975)]


def build_door_leaf():
    """Hinge at x = 0, the closed leaf runs to x = 0.736. Texture "door" by UV: 0..1 = whole leaf."""
    b = Build()
    width, low, high, half = 0.736, 0.01, 2.09, 0.039
    recess, bevel = 0.013, 0.014

    def at(u, v):
        return u * width, high - v * (high - low)

    us = sorted({0.0, 1.0, *(p[0] for p in DOOR_PANELS), *(p[1] for p in DOOR_PANELS)})
    vs = sorted({0.0, 1.0, *(p[2] for p in DOOR_PANELS), *(p[3] for p in DOOR_PANELS)})

    def face():
        def put(corners, depth, shade=1.0):
            points, uvs = [], []
            for (u, v), d in zip(corners, depth):
                x, z = at(u, v)
                points.append((x, half - d, z))
                uvs.append((u, 1.0 - v))
            b.quad(points, (0, 1, 0), "door", shade, uvs)

        for u0, u1 in zip(us, us[1:]):
            for v0, v1 in zip(vs, vs[1:]):
                uc, vc = (u0 + u1) / 2, (v0 + v1) / 2
                if any(p[0] < uc < p[1] and p[2] < vc < p[3] for p in DOOR_PANELS):
                    continue
                put([(u0, v1), (u1, v1), (u1, v0), (u0, v0)], (0, 0, 0, 0))
        for u0, u1, v0, v1 in DOOR_PANELS:
            du, dv = bevel / width, bevel / (high - low)
            a0, a1, c0, c1 = u0 + du, u1 - du, v0 + dv, v1 - dv
            put([(a0, c1), (a1, c1), (a1, c0), (a0, c0)], (recess,) * 4, 0.94)
            put([(u0, v0), (u1, v0), (a1, c0), (a0, c0)], (0, 0, recess, recess), 0.72)    # top bevel, in shadow
            put([(u0, v1), (u1, v1), (a1, c1), (a0, c1)], (0, 0, recess, recess), 1.0)
            put([(u0, v0), (u0, v1), (a0, c1), (a0, c0)], (0, 0, recess, recess), 0.85)
            put([(u1, v0), (u1, v1), (a1, c1), (a1, c0)], (0, 0, recess, recess), 0.85)
        # handle: rose plate and lever
        b.box(0.635, 0.685, half, half + 0.01, 0.95, 1.11, "rust_metal", 0.9, skip="b")
        b.box(0.652, 0.668, half + 0.01, half + 0.04, 1.035, 1.052, "rust_metal", 0.8, skip="b")
        b.box(0.555, 0.672, half + 0.028, half + 0.042, 1.033, 1.054, "rust_metal", 1.0)

    both_faces(b, face)
    edge = [(0.02, 0.5), (0.05, 0.5), (0.05, 0.45), (0.02, 0.45)]
    b.quad([(0, -half, low), (0, half, low), (0, half, high), (0, -half, high)], (-1, 0, 0), "door", 0.8, edge)
    b.quad([(width, -half, low), (width, half, low), (width, half, high), (width, -half, high)], (1, 0, 0), "door", 0.8, edge)
    b.quad([(0, -half, high), (width, -half, high), (width, half, high), (0, half, high)], (0, 0, 1), "door", 0.8, edge)
    b.quad([(0, -half, low), (width, -half, low), (width, half, low), (0, half, low)], (0, 0, -1), "door", 0.6, edge)

    def worn(point, normal, key, base):
        t = max(0.0, 1.0 - point.z / 0.5) ** 1.5
        return tuple(c * m for c, m in zip(base, mix(WHITE, DIRT, t * 0.8)))

    return make_object("door_leaf", b.parts, worn)


# ---------------------------------------------------------------- floors

def slab(name, key, height, inset, edge_shade, side_shade):
    """Unit floor slab. The top has a darker rim (dirt gathers along the walls); the rim is a
    fraction of the slab, so it widens with the room when the game stretches the piece."""
    b = Build()
    lines = [-0.5, -0.5 + inset, 0.5 - inset, 0.5]
    for i in range(3):
        for j in range(3):
            x0, x1, y0, y1 = lines[i], lines[i + 1], lines[j], lines[j + 1]
            b.quad([(x0, y0, height), (x1, y0, height), (x1, y1, height), (x0, y1, height)], (0, 0, 1), key)
    b.box(-0.5, 0.5, -0.5, 0.5, 0.0, height, key, side_shade, skip="u")

    def rim(point, normal, key_, base):
        if normal.z > 0.5 and max(abs(point.x), abs(point.y)) > 0.499:
            return (edge_shade, edge_shade * 0.98, edge_shade * 0.94)
        return base

    return make_object(name, b.parts, rim)


def build_dev_floor():
    """Built floor tile (1 m, never stretched): a timber deck on a darker edge beam."""
    b = Build()
    top, beam = 0.12, 0.085
    b.box(-0.5, 0.5, -0.5, 0.5, 0.0, beam, "floor_wood", 0.6, skip="u")
    b.box(-0.5, 0.5, -0.5, 0.5, beam, top, "floor_wood", 0.85, skip="ud")
    lines = [-0.5, -0.47, 0.47, 0.5]
    for i in range(3):
        for j in range(3):
            x0, x1, y0, y1 = lines[i], lines[i + 1], lines[j], lines[j + 1]
            b.quad([(x0, y0, top), (x1, y0, top), (x1, y1, top), (x0, y1, top)], (0, 0, 1), "floor_wood")

    def rim(point, normal, key, base):
        if normal.z > 0.5 and max(abs(point.x), abs(point.y)) > 0.499:
            return (0.86, 0.85, 0.82)
        return base

    return make_object("dev_floor", b.parts, rim)


# asset key: (builder, triangle budget, axes that must match Style A exactly[, bounds check])
MODELS = {
    "dev_wall": (build_dev_wall, 600, "xy"),
    "window_wall": (build_window_wall, 1200, "xy"),
    "dev_door": (build_dev_door, 600, "xy"),
    "door_leaf": (build_door_leaf, 600, ""),
    "dev_floor": (build_dev_floor, 600, "xyz"),
    "buildings/floor_wood": (lambda: slab("floor_wood", "floor_wood", 0.046, 0.06, 0.74, 0.6), 600, "xyz"),
    "buildings/floor_tile": (lambda: slab("floor_tile", "floor_tile", 0.046, 0.05, 0.72, 0.6), 600, "xyz"),
    "buildings/floor_concrete": (lambda: slab("floor_concrete", "concrete", 0.046, 0.07, 0.7, 0.6), 600, "xyz"),
}
for _name in CLADDING:
    MODELS["buildings/" + _name] = (lambda name=_name: build_cladding(name, False), 600, "xy")
    MODELS["buildings/" + _name + "_window"] = (lambda name=_name: build_cladding(name, True), 1200, "xy")
for _name in CLADDING:
    MODELS["buildings/" + _name + "_corner"] = (lambda name=_name: build_corner(name), 120, "", False)
    MODELS["buildings/" + _name + "_door"] = (lambda name=_name: build_door_surround(name), 120, "", False)


def main():
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    reset_scene()
    lines = []
    total = 0
    for asset, (builder, budget, exact, *check) in MODELS.items():
        if wanted and not any(asset.endswith(name) for name in wanted):
            continue
        obj = builder()
        total += triangles(obj)
        lines.append(export(obj, asset, budget, exact, check=not check or check[0]))
        remove(obj)
    for line in lines:
        print("[realpilot_env_walls]", line)
    print(f"[realpilot_env_walls] {len(lines)} pieces written, {total} triangles in all")


if __name__ == "__main__":
    main()
