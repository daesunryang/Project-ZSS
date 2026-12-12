"""Modeling, single-surface PBR + vertex-color baking, AO baking, GLB export/verification,
and sheet rendering kit for LAST HAVEN F-17 firearms, attachments, and ammunition boxes
(realpilot Step 2 style — Round 2 single-surface + hardened normals pass).

Used by tools/blender/realpilot_guns.py. Blender 5.3, background mode.

Coordinate contract (glTF / Godot +Y Up):
  * Blender +X -> Godot +X (right / ejection side)
  * Blender +Z -> Godot +Y (up)
  * Blender +Y -> Godot -Z (forward / muzzle direction)
  * Blender -Y -> Godot +Z (backward / stock direction)

Mesh rules (compatible with scripts/presentation/style_a_models.gd):
  * Exactly ONE mesh object + ONE surface (material) per GLB + socket Empties
  * All material colors (metal, polymer, wood, brass, optics) + wear + grain + AO are baked
    into COLOR_0 vertex colors multiplied on one unified PBR material:
      - Guns & attachments: rp_gun_palette (metallic=0.25, roughness=0.54, baseColor=white)
      - Ammo boxes: rp_gun_ammo_box (metallic=0.0, roughness=0.78, baseColor=white)
  * No external image textures, no real-world brands/logos/text
"""

import json
import math
import struct
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from realpilot_env_furniture import clamp3, grey, mix, mul, vnoise  # noqa: E402
from realpilot_env_furniture_kit import G, hsh, rot, shift  # noqa: E402

TAU = math.tau
WHITE = (1.0, 1.0, 1.0)
ROOT = Path(__file__).resolve().parents[2]
ITEMS_DIR = ROOT / "assets" / "models" / "style_a" / "items"
SAMPLES_DIR = ROOT / "art" / "samples" / "guns"

AO_SAMPLES = 48
AO_FLOOR = 0.40
AO_SEED = 42

# Unified single-surface material constants (documented in notes/f17-gun-art.md):
# metallic=0.25, roughness=0.54 balances blued steel, brushed steel, oiled wood, and matte polymer
# inside a single opaque draw call required by StyleAModels.mesh_for().
UNIFIED_GUN_METALLIC = 0.25
UNIFIED_GUN_ROUGHNESS = 0.54
UNIFIED_AMMO_METALLIC = 0.0
UNIFIED_AMMO_ROUGHNESS = 0.78

# Semantic color palette (linear RGB) baked into vertex colors (COLOR_0) before AO:
COLORS = {
    "steel_dark":    (0.085, 0.094, 0.108),
    "steel_worn":    (0.185, 0.195, 0.212),
    "steel_bright":  (0.50,  0.52,  0.55),
    "steel_black":   (0.042, 0.045, 0.052),
    "bore_dark":     (0.010, 0.010, 0.012),
    "polymer_black": (0.038, 0.040, 0.044),
    "polymer_fde":   (0.24,  0.175, 0.105),
    "polymer_od":    (0.085, 0.115, 0.068),
    "polymer_grey":  (0.135, 0.142, 0.156),
    "grip_polymer":  (0.036, 0.038, 0.042),
    "grip_fde":      (0.22,  0.16,  0.095),
    "grip_rubber":   (0.028, 0.028, 0.031),
    "grip_wood":     (0.145, 0.060, 0.022),
    "rubber":        (0.026, 0.026, 0.029),
    "wood_walnut":   (0.155, 0.064, 0.024),
    "wood_dark":     (0.080, 0.034, 0.015),
    "wood_light":    (0.27,  0.132, 0.046),
    "brass":         (0.58,  0.39,  0.10),
    "shell_red":     (0.36,  0.036, 0.028),
    "optic_lens":    (0.035, 0.13,  0.22),
    "optic_red":     (0.84,  0.042, 0.025),
    "light_lens":    (0.76,  0.80,  0.84),
    "ammo_box":      (1.0,   1.0,   1.0),
}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_unified_material(kind="gun"):
    """Single PBR material driven by vertex color 'Col' (COLOR_0)."""
    if kind == "ammo":
        name = "rp_gun_ammo_box"
        metallic, roughness = UNIFIED_AMMO_METALLIC, UNIFIED_AMMO_ROUGHNESS
    else:
        name = "rp_gun_palette"
        metallic, roughness = UNIFIED_GUN_METALLIC, UNIFIED_GUN_ROUGHNESS
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:
        mat.use_nodes = True
    mat.use_backface_culling = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    vc = nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def _ensure_ccw_2d(pts):
    """Ensure 2D polygon [(y, z), ...] is counter-clockwise in the (y, z) plane."""
    area = 0.0
    n = len(pts)
    for i in range(n):
        y0, z0 = pts[i]
        y1, z1 = pts[(i + 1) % n]
        area += y0 * z1 - y1 * z0
    return list(pts) if area >= 0.0 else list(reversed(pts))


class GunG(G):
    """Geometry builder extending G with firearm-specific primitives.

    Blender axes: X right, Y muzzle (+forward), Z up.
    """

    def prism(self, profile_yz, x0, x1, key, color=WHITE, caps="lr"):
        """Extrude a 2D (y, z) polygon from x0 to x1 with outward-facing normals."""
        if x1 < x0:
            x0, x1 = x1, x0
        pts = _ensure_ccw_2d(profile_yz)
        n = len(pts)
        left = [self.vert((x0, y, z)) for y, z in pts]
        right = [self.vert((x1, y, z)) for y, z in pts]
        for i in range(n):
            j = (i + 1) % n
            self.face((right[i], left[i], left[j], right[j]), key, color)
        if "l" in caps:
            self.face(tuple(reversed(left)), key, color)
        if "r" in caps:
            self.face(tuple(right), key, color)

    def chamfer_prism(self, profile_yz, x0, x1, bevel_x, key, color=WHITE):
        """Extrude a 2D (y, z) profile with subtle lateral taper/chamfer."""
        if x1 < x0:
            x0, x1 = x1, x0
        cx = 0.5 * (x0 + x1)
        hw = 0.5 * (x1 - x0)
        bx = min(bevel_x, hw * 0.45)
        pts = _ensure_ccw_2d(profile_yz)
        cy = sum(p[0] for p in pts) / len(pts)
        cz = sum(p[1] for p in pts) / len(pts)

        def inset_ring(x_val, shrink):
            ring = []
            for y, z in pts:
                dy, dz = y - cy, z - cz
                dist = math.hypot(dy, dz)
                s = max(0.35, (dist - shrink) / dist) if dist > 1e-6 else 1.0
                ring.append(self.vert((x_val, cy + dy * s, cz + dz * s)))
            return ring

        rings = [
            inset_ring(cx - hw, bx),
            inset_ring(cx - hw + bx, 0.0),
            inset_ring(cx + hw - bx, 0.0),
            inset_ring(cx + hw, bx),
        ]
        n = len(pts)
        for r0, r1 in zip(rings, rings[1:]):
            for i in range(n):
                j = (i + 1) % n
                self.face((r1[i], r0[i], r0[j], r1[j]), key, color)
        self.face(tuple(reversed(rings[0])), key, color)
        self.face(tuple(rings[-1]), key, color)

    def oct_loft(self, stations, key, color=WHITE, caps="se", subdiv=1, v_subdiv=1):
        """Loft along Y using octagonal rounded cross-sections.
        Each station is (y, z_bottom, z_top, half_width, chamfer_frac).
        subdiv > 1 inserts intermediate stations along Y; v_subdiv > 1 subdivides the left/right
        side walls vertically so horizontal vertex-color wood grain reads clearly.
        """
        expanded = []
        if subdiv > 1 and len(stations) >= 2:
            for a, b in zip(stations, stations[1:]):
                for s in range(subdiv):
                    t = s / subdiv
                    expanded.append(tuple(a[i] + (b[i] - a[i]) * t for i in range(5)))
            expanded.append(stations[-1])
        else:
            expanded = list(stations)

        sections = []
        for y, zb, zt, hw, cf in expanded:
            h = max(0.002, zt - zb)
            cx = hw * cf
            cz = min(hw * cf, h * 0.35)
            right_zs = [zt - cz - (zt - zb - 2 * cz) * k / v_subdiv for k in range(v_subdiv + 1)]
            left_zs = list(reversed(right_zs))
            sec = [(-hw + cx, y, zt), (hw - cx, y, zt)]
            for rz in right_zs:
                sec.append((hw, y, rz))
            sec.extend([(hw - cx, y, zb), (-hw + cx, y, zb)])
            for lz in left_zs:
                sec.append((-hw, y, lz))
            sections.append(sec)
        self.loft(sections, key, color, caps=caps, flip=False)

    def rounded_grip(self, y_top=-0.008, z_top=0.018, height=0.095, depth=0.044, width=0.028,
                     rake_deg=15.0, key="grip_polymer", color=WHITE, palm_swell=0.0025,
                     finger_grooves=False, steps=5):
        """Ergonomic rounded-front/rounded-back pistol grip lofted along Z (top -> bottom).
        Returns (y_bot, z_bot) of the grip bottom center.
        """
        rad = math.radians(rake_deg)
        hw0 = width * 0.5
        hd0 = depth * 0.5
        rings = []
        last_center = (y_top, z_top)
        for s in range(steps + 1):
            t = s / steps
            dz = -t * height
            dy = -math.sin(rad) * t * height
            cy = y_top + dy
            cz = z_top + dz
            last_center = (cy, cz)
            # Subtle ergonomic palm swell in the middle, slight flare at bottom
            swell_x = palm_swell * math.sin(math.pi * t)
            flare_y = 0.002 * (t * t)
            # Optional front finger bumps
            front_bump = 0.0
            if finger_grooves and 0.15 < t < 0.88:
                front_bump = 0.0022 * math.sin((t - 0.15) * math.pi * 5.0)
            # Slight backstrap curve
            back_swell = 0.0028 * math.sin(math.pi * t)
            hw = hw0 + swell_x
            yf = cy + hd0 * 0.90 + flare_y + front_bump
            yb = cy - hd0 * 0.95 - flare_y - back_swell
            # 8-point rounded-rectangle ring CCW in (x, y) looking from +Z
            cx = hw * 0.36
            cy_c = min(hw * 0.40, (yf - yb) * 0.24)
            ring = [
                (-hw + cx, yb,         cz),
                ( hw - cx, yb,         cz),
                ( hw,      yb + cy_c,  cz),
                ( hw,      yf - cy_c,  cz),
                ( hw - cx, yf,         cz),
                (-hw + cx, yf,         cz),
                (-hw,      yf - cy_c,  cz),
                (-hw,      yb + cy_c,  cz),
            ]
            rings.append(ring)
        self.loft(rings, key, color, caps="se", flip=True)
        return last_center

    def barrel(self, y0, y1, z, r_outer, key="steel_dark", color=WHITE, x=0.0,
               sides=12, r_end=None, bore_ratio=0.58, bore_depth=0.012):
        """Smooth cylindrical barrel along +Y with a recessed dark muzzle bore."""
        re = r_outer if r_end is None else r_end
        rb = re * bore_ratio
        length = y1 - y0
        bd = min(bore_depth, length * 0.35)
        outer_profile = [
            (r_outer, 0.0),
            (re, max(0.001, length - 0.0012)),
            (re * 0.88, length),
            (rb, length),
        ]
        self.lathe((x, y0, z), outer_profile, key, color, sides=sides, axis=(0, 1, 0), caps="b")
        bore_pts = [
            (rb, 0.0),
            (rb, -bd),
            (0.0, -bd),
        ]
        self.lathe((x, y1, z), bore_pts, "bore_dark", WHITE, sides=sides, axis=(0, 1, 0), caps="")
        return y1

    def flash_hider(self, y0, z, r_barrel, length=0.036, style="birdcage", key="steel_black", color=WHITE):
        """Muzzle flash hider / birdcage / slant brake ending cleanly at y0 + length."""
        r_out = r_barrel * 1.24
        y1 = y0 + length
        if style == "slant":
            # Classic angled Eastern slant compensator
            self.barrel(y0, y1, z, r_out, key, color, sides=10, r_end=r_out * 1.02, bore_ratio=0.62)
            self.cyl((0, y0, z), (0, y0 + 0.007, z), r_out * 1.12, key, color, sides=10, caps="")
        else:
            # Birdcage flash hider: rear wrench collar, fluted cage with slots, front ring
            self.cyl((0, y0, z), (0, y0 + 0.008, z), r_out * 1.08, key, color, sides=10)
            self.barrel(y0 + 0.006, y1, z, r_out, key, color, sides=10, bore_ratio=0.60)
            # Recessed flash ports around cage
            for ang_deg in (0, 60, 120, 180, 240, 300):
                ang = math.radians(ang_deg)
                px = math.cos(ang) * r_out * 0.85
                pz = z + math.sin(ang) * r_out * 0.85
                self.cyl((px, y0 + 0.011, pz), (px, y1 - 0.007, pz), 0.0022, "bore_dark", WHITE, sides=5)
        return y1

    def fluted_cylinder(self, y0, y1, z, radius, chambers=6, key="steel_dark", color=WHITE):
        """Revolver cylinder along +Y with machined flutes around the perimeter."""
        seg_per = 4
        sides = chambers * seg_per
        y_vals = [y0, y0 + 0.003, y0 + 0.006, y1 - 0.008, y1 - 0.003, y1]
        flute_weights = [0.0, 0.0, 1.0, 1.0, 0.0, 0.0]
        r_scales = [0.94, 1.0, 1.0, 1.0, 1.0, 0.95]
        rings = []
        for yv, fw, rs in zip(y_vals, flute_weights, r_scales):
            ring = []
            for k in range(sides):
                ang = TAU * k / sides
                phase = (k % seg_per)
                indent = 0.0
                if fw > 0.0:
                    if phase == 2:
                        indent = 0.14
                    elif phase in (1, 3):
                        indent = 0.04
                r = radius * (rs - indent * fw)
                ring.append((r * math.sin(ang), yv, z + r * math.cos(ang)))
            rings.append(ring)
        self.loft(rings, key, color, caps="se", flip=False)

    def picatinny_rail(self, y0, y1, z_base, width=0.021, height=0.0065, teeth=None,
                       key="steel_black", color=WHITE, upside_down=False):
        """Picatinny rail strip with distinct cross-slots. Returns outer contact Z."""
        length = y1 - y0
        sign = -1.0 if upside_down else 1.0
        base_h = height * 0.45
        zb0 = z_base
        zb1 = z_base + sign * base_h
        self.span(-width * 0.44, width * 0.44, y0, y1, min(zb0, zb1), max(zb0, zb1), key, color)
        if teeth is None:
            teeth = max(2, min(14, int(round(length / 0.014))))
        pitch = length / teeth
        tooth_len = pitch * 0.56
        zt0 = zb1
        zt1 = z_base + sign * height
        for i in range(teeth):
            ty0 = y0 + i * pitch + (pitch - tooth_len) * 0.5
            ty1 = ty0 + tooth_len
            self.span(-width * 0.5, width * 0.5, ty0, ty1, min(zt0, zt1), max(zt0, zt1), key, color)
        return zt1

    def trigger_group(self, y_trig, z_trig, guard_front_y=None, guard_back_y=None,
                      guard_drop=0.029, width=0.015, frame_top_z=None, key="steel_black",
                      trig_key="steel_bright", color=WHITE, thickness=0.0062):
        """Sturdy trigger guard seamlessly joined into frame & grip + thick curved trigger shoe."""
        gf = (y_trig + 0.026) if guard_front_y is None else guard_front_y
        gb = (y_trig - 0.024) if guard_back_y is None else guard_back_y
        zt = (z_trig + 0.014) if frame_top_z is None else frame_top_z
        zb = z_trig - guard_drop
        t = thickness
        hw = width * 0.5
        # Solid molded trigger guard bow (profile extruded across width so bevel rounds it cleanly!)
        guard_prof = [
            (gb - 0.004, zt),
            (gb + t,     zt),
            (gb + t,     zb + t),
            (gf - t,     zb + t),
            (gf - t,     zt),
            (gf + 0.002, zt),
            (gf - 0.001, zb + 0.003),
            (gf - 0.005, zb),
            (gb + 0.003, zb),
            (gb - 0.004, zb + 0.004),
        ]
        self.prism(guard_prof, -hw, hw, key, color)
        # Thick curved ergonomic trigger shoe anchored solidly inside the frame
        t_prof = [
            (y_trig + 0.001, zt),
            (y_trig + 0.011, zt),
            (y_trig + 0.007, z_trig - 0.002),
            (y_trig + 0.010, z_trig - 0.015),
            (y_trig + 0.004, z_trig - 0.018),
            (y_trig - 0.002, z_trig - 0.006),
            (y_trig - 0.002, z_trig + 0.005),
        ]
        self.prism(t_prof, -0.0036, 0.0036, trig_key, WHITE)

    def iron_sights(self, y_rear, y_front, z_top, height=0.0085, width=0.014,
                    style="notch", key="steel_black", color=WHITE):
        """Build front and rear iron sights (notch, post, hood, peep, or bead)."""
        if style == "bead":
            self.cyl((0, y_front, z_top), (0, y_front, z_top + 0.0045), 0.0022, "brass", WHITE, sides=6)
            return
        if style in ("post", "hood"):
            self.span(-0.0022, 0.0022, y_front - 0.006, y_front + 0.004, z_top, z_top + height * 1.15, key, color)
            if style == "hood":
                for sx in (-1, 1):
                    self.span(sx * 0.0055 - 0.0014, sx * 0.0055 + 0.0014,
                              y_front - 0.006, y_front + 0.005, z_top, z_top + height * 1.35, key, color)
                self.span(-0.0069, 0.0069, y_front - 0.005, y_front + 0.004,
                          z_top + height * 1.25, z_top + height * 1.45, key, color)
        else:
            prof = [
                (y_front - 0.010, z_top),
                (y_front + 0.004, z_top),
                (y_front + 0.004, z_top + height),
                (y_front - 0.002, z_top + height),
            ]
            self.prism(prof, -0.0018, 0.0018, key, color)
            self.span(-0.0014, 0.0014, y_front - 0.003, y_front - 0.001,
                      z_top + height * 0.55, z_top + height * 0.85, "optic_red", WHITE)
        if y_rear is not None:
            hw = width * 0.5
            gap = width * 0.18
            for sx in (-1, 1):
                x0 = sx * gap if sx > 0 else -hw
                x1 = hw if sx > 0 else sx * gap
                self.span(x0, x1, y_rear - 0.006, y_rear + 0.005, z_top, z_top + height * 1.05, key, color)
            self.span(-hw, hw, y_rear - 0.006, y_rear + 0.005, z_top, z_top + height * 0.35, key, color)
            if style == "peep":
                self.span(-hw * 0.8, hw * 0.8, y_rear - 0.004, y_rear + 0.003,
                          z_top + height * 0.85, z_top + height * 1.15, key, color)

    def magazine_box(self, y_top, z_top, depth, width, length, rake_deg=8.0, curve=0.0,
                     segments=3, key="polymer_black", color=WHITE, base_key=None, base_h=0.007,
                     ribs=False):
        """Straight or forward-curved box magazine with crisp 4-sided rings so Bevel modifier
        produces clean hardened flat sides with zero specular blotches.
        Returns (y_bot, z_bot) of the baseplate center for socket_magazine.
        """
        bk = key if base_key is None else base_key
        rad = math.radians(rake_deg)
        stations = []
        hw = width * 0.5
        hd = depth * 0.5
        pts_c = []
        for s in range(segments + 1):
            t = s / segments
            dz = -t * length
            dy = math.sin(rad) * t * length + curve * (t * t)
            cy = y_top + dy
            cz = z_top + dz
            pts_c.append((cy, cz))
            # Pure 4-corner rectangle (CCW in x, y) -> Bevel(harden_normals=True) keeps flat sides 100% flat!
            ring = [
                (-hw, cy - hd, cz),
                ( hw, cy - hd, cz),
                ( hw, cy + hd, cz),
                (-hw, cy + hd, cz),
            ]
            stations.append(ring)
        self.loft(stations, key, color, caps="se", flip=True)
        # Optional subtle vertical reinforcing side spine rib
        if ribs:
            rib_stations = []
            for cy, cz in pts_c:
                rib_stations.append([
                    (-hw - 0.0014, cy - hd * 0.22, cz),
                    ( hw + 0.0014, cy - hd * 0.22, cz),
                    ( hw + 0.0014, cy + hd * 0.22, cz),
                    (-hw - 0.0014, cy + hd * 0.22, cz),
                ])
            self.loft(rib_stations, key, mul(color, grey(0.90)), caps="se", flip=True)
        yb, zb = pts_c[-1]
        self.span(-hw - 0.0022, hw + 0.0022, yb - hd - 0.003, yb + hd + 0.003,
                  zb - base_h, zb + 0.001, bk, mul(color, grey(0.88)))
        return (yb, zb - base_h)

    def bolt_handle(self, y, z, x_start=0.015, length=0.036, drop=0.018,
                    knob_r=0.008, key="steel_bright", color=WHITE):
        """Bolt-action handle and spherical/tactical knob on the right (+X) side."""
        p0 = (x_start, y, z)
        p1 = (x_start + length * 0.65, y - 0.004, z - drop * 0.35)
        p2 = (x_start + length, y - 0.010, z - drop)
        self.pipe([p0, p1, p2], 0.0042, key, color, sides=6, caps=True)
        knob_prof = [
            (0.0, -knob_r),
            (knob_r * 0.75, -knob_r * 0.65),
            (knob_r, 0.0),
            (knob_r * 0.75, knob_r * 0.65),
            (0.0, knob_r),
        ]
        self.lathe(p2, knob_prof, key, color, sides=8, axis=(0.5, -0.2, -1.0), caps="")


def gun_wear(seed=1, grime=0.14, edge=1.30, wood_grain=0.34):
    """Deterministic per-vertex color shader baking semantic material base color,
    metallic edge-wear highlights, brushed streaks, organic wood grain, grip checkering, and grime.
    """
    def fn(point, normal, key, tint):
        if key not in COLORS:
            raise ValueError(f"Unknown color key: {key}")
        color = mul(COLORS[key], tint)

        if key.startswith("wood_") or key == "grip_wood":
            # Rich organic horizontal wood grain streaks running along Y with gentle wave across Z/X
            wave = math.sin(point.y * 11.0 + point.x * 22.0 + seed * 0.37) * 0.012
            z_g = point.z + wave
            g1 = vnoise(point.y * 5.0, z_g * 55.0 + point.x * 40.0, seed + 17)
            g2 = vnoise(point.y * 12.0, z_g * 125.0 - point.x * 55.0, seed + 31)
            band = math.sin((z_g * 150.0 + g1 * 3.8)) * 0.5 + 0.5
            grain_f = 1.0 + (wood_grain * 1.35) * ((band - 0.5) * 1.05 + (g2 - 0.5) * 0.55)
            color = mul(color, (grain_f, grain_f * 0.94, grain_f * 0.86))
            if key == "grip_wood":
                chk = 0.88 + 0.22 * (0.5 + 0.5 * math.sin((point.y + point.z) * 420.0))
                color = mul(color, grey(chk))

        elif key.startswith("steel_") or key == "brass":
            # Pronounced metallic edge rub-off highlights & brushed streaks for single-material readability
            slanted = sum(1 for v in normal if abs(v) > 0.24) >= 2
            if slanted:
                color = mul(color, grey(edge))
            # Subtle brushed metal micro-variation along barrel axis
            brush = 1.0 - 0.12 * (vnoise(point.y * 9.0, point.z * 90.0 + point.x * 60.0, seed + 3) - 0.45)
            n = 1.0 - grime * (vnoise(point.y * 18.0 + point.x * 24.0, point.z * 24.0, seed) - 0.38)
            color = mul(color, grey(brush * n))
            if normal.z > 0.65:
                # Cool sky highlight on upper metal faces
                color = mul(color, (1.10, 1.13, 1.17))

        elif key.startswith("grip_"):
            # Textured anti-slip stipple/rib stripes on pistol & rifle grips
            rib = 0.86 + 0.24 * (0.5 + 0.5 * math.sin(point.z * 380.0 + point.y * 120.0))
            n = 1.0 - 0.08 * vnoise(point.y * 40.0, point.z * 50.0, seed + 11)
            color = mul(color, grey(rib * n))

        elif key.startswith("polymer_") or key == "rubber":
            slanted = sum(1 for v in normal if abs(v) > 0.28) >= 2
            if slanted:
                color = mul(color, grey(1.10))
            n = 1.0 - (grime * 0.65) * (vnoise(point.y * 22.0, point.z * 26.0 + point.x * 16.0, seed + 7) - 0.42)
            color = mul(color, grey(n))

        elif key == "ammo_box":
            slanted = sum(1 for v in normal if abs(v) > 0.30) >= 2
            if slanted:
                color = mix(color, (0.72, 0.66, 0.56), 0.16)
            n = 1.0 - 0.09 * vnoise(point.x * 30.0 + point.y * 28.0, point.z * 30.0, seed + 5)
            color = mul(color, grey(n))

        if normal.z < -0.55 and key not in ("optic_red", "light_lens", "bore_dark"):
            color = mul(color, grey(0.76))
        elif normal.z > 0.75 and key not in ("optic_red", "light_lens", "bore_dark", "steel_dark", "steel_worn", "steel_bright", "steel_black"):
            color = mul(color, grey(1.06))
        return clamp3(color)
    return fn


def _build_group_object(name, parts, color_fn, bevel=0.0, bevel_segments=1, smooth_angle=None, kind="gun"):
    """Build one mesh group with true hardened bevel normals or smooth/flat shading,
    baking semantic colors into 'Col' and assigning the single unified PBR material."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(parts.vertices, [], parts.faces)
    mesh.update()

    # Keep temporary per-key slots ONLY so we know each polygon's semantic key after Bevel creates new bevel faces!
    keys = []
    for k in parts.keys:
        if k not in keys:
            keys.append(k)
    temp_mats = []
    for k in keys:
        m = bpy.data.materials.new(f"_tmp_{k}")
        mesh.materials.append(m)
        temp_mats.append(m)

    colors = mesh.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    for poly, key, col in zip(mesh.polygons, parts.keys, parts.colors):
        poly.material_index = keys.index(key)
        for loop in poly.loop_indices:
            colors.data[loop].color = (*col, 1.0)

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)

    if bevel > 0.0:
        # CRITICAL: mark polygons smooth BEFORE Bevel(harden_normals=True) and DO NOT run
        # set_sharp_from_angle afterward — that preserves 100% flat hardened face normals!
        for poly in mesh.polygons:
            poly.use_smooth = True
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = bevel_segments
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(34)
        mod.harden_normals = True
        mod.use_clamp_overlap = True
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier="Bevel")
        obj.select_set(False)
    elif smooth_angle is not None:
        for poly in mesh.polygons:
            poly.use_smooth = True
        mesh.set_sharp_from_angle(angle=smooth_angle)
    else:
        for poly in mesh.polygons:
            poly.use_smooth = False

    mesh = obj.data
    colors = mesh.color_attributes["Col"]
    for poly in mesh.polygons:
        key = keys[poly.material_index]
        for loop in poly.loop_indices:
            pt = mesh.vertices[mesh.loops[loop].vertex_index].co
            tint = tuple(colors.data[loop].color)[:3]
            colors.data[loop].color = (*color_fn(pt, poly.normal, key, tint), 1.0)

    # Collapse all temporary slots into the SINGLE unified PBR material!
    unified = get_unified_material(kind)
    mesh.materials.clear()
    mesh.materials.append(unified)
    for poly in mesh.polygons:
        poly.material_index = 0
    for m in temp_mats:
        if m.users == 0:
            bpy.data.materials.remove(m)

    mesh.color_attributes.active_color = mesh.color_attributes["Col"]
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("Col")
    return obj


def bake_ao_gun(obj, strength=0.64, distance=0.14, with_floor=False):
    """Deterministically bake Cycles Ambient Occlusion into vertex color 'Col'."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = AO_SAMPLES
    scene.cycles.seed = AO_SEED
    scene.cycles.use_animated_seed = False
    scene.cycles.use_denoising = False
    if scene.world is None:
        scene.world = bpy.data.worlds.new("ao")
    scene.world.light_settings.distance = distance
    mesh = obj.data
    target = mesh.color_attributes.new(name="AO", type="FLOAT_COLOR", domain="CORNER")
    mesh.color_attributes.active_color = target
    floor = None
    floor_mesh = None
    if with_floor:
        floor_z = min(v.co.z for v in mesh.vertices) - 0.001
        floor_mesh = bpy.data.meshes.new("ao_floor")
        floor_mesh.from_pydata([(-5, -5, floor_z), (5, -5, floor_z), (5, 5, floor_z), (-5, 5, floor_z)],
                               [], [(0, 1, 2, 3)])
        floor = bpy.data.objects.new("ao_floor", floor_mesh)
        scene.collection.objects.link(floor)
    for other in scene.objects:
        other.select_set(other == obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    colors = mesh.color_attributes["Col"]
    baked = mesh.color_attributes["AO"]
    for i in range(len(colors.data)):
        light = max(AO_FLOOR, min(1.0, baked.data[i].color[0]))
        factor = 1.0 - strength * (1.0 - light)
        c = colors.data[i].color
        colors.data[i].color = (c[0] * factor, c[1] * factor, c[2] * factor, 1.0)
    mesh.color_attributes.remove(mesh.color_attributes["AO"])
    mesh.color_attributes.active_color = mesh.color_attributes["Col"]
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("Col")
    if floor is not None:
        bpy.data.objects.remove(floor, do_unlink=True)
        bpy.data.meshes.remove(floor_mesh)


class GunPiece:
    """Multi-group firearm / attachment / ammo piece builder collapsed into 1 surface.

    Groups (realpilot 2-4 mm bevels with hardened normals):
      * hard: flat shaded (rail teeth, recessed vents, tiny flat trims)
      * fine: 1.4 mm bevel with hardened normals (sights, triggers, trigger guards, clamps)
      * soft: 2.4 mm bevel with hardened normals (receivers, slides, magazines, handguards)
      * chunk: 3.6 mm bevel with hardened normals (wooden stocks, forends, heavy receivers, ammo boxes)
      * round: smooth shaded (48 deg) (barrels, tubes, cylinders, suppressors, scopes, rounded grips)
    """

    def __init__(self, name, seed=1, kind="gun"):
        self.name = name
        self.seed = seed
        self.kind = kind
        self.groups = {}
        self.hard = self.group()
        self.fine = self.group(bevel=0.0014, segments=1)
        self.soft = self.group(bevel=0.0024, segments=1)
        self.chunk = self.group(bevel=0.0036, segments=1)
        self.round = self.group(smooth=48)
        self.sockets = {}

    def group(self, bevel=0.0, segments=1, smooth=None):
        key = (bevel, segments, smooth)
        if key not in self.groups:
            self.groups[key] = GunG()
        return self.groups[key]

    def set_socket(self, name, pos):
        self.sockets[name] = tuple(float(v) for v in pos)

    def build(self, age=None, ao=0.64, ao_distance=0.14, with_floor=False, center_ground=False):
        if age is None:
            age = gun_wear(seed=self.seed)
        objects = []
        for (bevel, segments, smooth), parts in self.groups.items():
            if not parts.faces:
                continue
            objects.append(_build_group_object(
                self.name, parts, age, bevel=bevel, bevel_segments=segments,
                smooth_angle=math.radians(smooth) if smooth is not None else None,
                kind=self.kind))
        if not objects:
            raise ValueError(f"{self.name}: no geometry built")
        # Ensure active object is a beveled group (if any) so custom normals are preserved on join()
        objects.sort(key=lambda o: 0 if o.data.has_custom_normals else 1)
        for other in bpy.context.scene.objects:
            other.select_set(False)
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
        obj = objects[0]
        obj.name = self.name
        obj.data.name = self.name
        # Guarantee strictly 1 material slot after join
        unified = get_unified_material(self.kind)
        if len(obj.data.materials) != 1 or obj.data.materials[0] != unified:
            obj.data.materials.clear()
            obj.data.materials.append(unified)
            for poly in obj.data.polygons:
                poly.material_index = 0
        if center_ground:
            pts = [v.co for v in obj.data.vertices]
            lx = min(p.x for p in pts); hx = max(p.x for p in pts)
            ly = min(p.y for p in pts); hy = max(p.y for p in pts)
            lz = min(p.z for p in pts)
            shift_v = Vector(((lx + hx) * 0.5, (ly + hy) * 0.5, lz))
            for v in obj.data.vertices:
                v.co -= shift_v
            obj.data.update()
        if ao > 0.0:
            bake_ao_gun(obj, strength=ao, distance=ao_distance, with_floor=with_floor)
        return obj


def count_triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def godot_bounds(obj):
    """Return (min_vec, max_vec) in Godot/glTF axes: (x, z, -y)."""
    pts = [Vector((v.co.x, v.co.z, -v.co.y)) for v in obj.data.vertices]
    low = Vector(tuple(min(p[i] for p in pts) for i in range(3)))
    high = Vector(tuple(max(p[i] for p in pts) for i in range(3)))
    return low, high


def export_glb(obj, sockets, out_path, max_triangles):
    """Export one single-surface mesh object + socket Empties to GLB, enforcing triangle budget."""
    tris = count_triangles(obj)
    if tris > max_triangles:
        raise RuntimeError(f"{obj.name}: {tris} triangles exceeds limit {max_triangles}")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    empties = []
    for sname in sorted(sockets):
        emp = bpy.data.objects.new(sname, None)
        emp.empty_display_type = "PLAIN_AXES"
        emp.empty_display_size = 0.02
        emp.location = sockets[sname]
        emp.rotation_euler = (0.0, 0.0, 0.0)
        emp.scale = (1.0, 1.0, 1.0)
        bpy.context.scene.collection.objects.link(emp)
        empties.append(emp)
    for other in bpy.context.scene.objects:
        other.select_set(False)
    obj.select_set(True)
    for emp in empties:
        emp.select_set(True)
    bpy.context.view_layer.objects.active = obj
    res = bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        export_vertex_color="MATERIAL",
        export_all_vertex_colors=False,
        export_normals=True,
        export_tangents=False,
        export_texcoords=False,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
    if res != {"FINISHED"}:
        raise RuntimeError(f"{obj.name}: glTF export failed: {res}")
    low, high = godot_bounds(obj)
    size = high - low
    for emp in empties:
        bpy.data.objects.remove(emp, do_unlink=True)
    mesh = obj.data
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(mesh)
    return {
        "id": out_path.stem,
        "triangles": tris,
        "size_godot": (round(size.x, 4), round(size.y, 4), round(size.z, 4)),
        "bounds_godot": ((round(low.x, 4), round(low.y, 4), round(low.z, 4)),
                         (round(high.x, 4), round(high.y, 4), round(high.z, 4))),
        "sockets": sorted(sockets.keys()),
    }


def inspect_glb(glb_path, expected_sockets, max_triangles, kind="gun"):
    """Parse raw GLB JSON chunk and verify:
      * exactly 1 mesh & 1 mesh node
      * exactly 1 surface (primitive) & 1 material (StyleAModels.mesh_for() requirement)
      * COLOR_0 vertex color present, zero embedded images/textures
      * triangle budget, exact socket names with zero rotation, Godot -Z muzzle direction
    """
    raw = glb_path.read_bytes()
    if raw[:4] != b"glTF":
        raise RuntimeError(f"{glb_path.name}: invalid GLB header")
    jlen = struct.unpack_from("<I", raw, 12)[0]
    g = json.loads(raw[20:20 + jlen].decode("utf-8"))
    if g.get("images") or g.get("textures"):
        raise RuntimeError(f"{glb_path.name}: unexpected embedded images/textures")
    meshes = g.get("meshes", [])
    if len(meshes) != 1:
        raise RuntimeError(f"{glb_path.name}: expected 1 mesh, found {len(meshes)}")
    primitives = meshes[0].get("primitives", [])
    if len(primitives) != 1:
        raise RuntimeError(f"{glb_path.name}: expected 1 surface/primitive, found {len(primitives)}")
    if len(g.get("materials", [])) != 1:
        raise RuntimeError(f"{glb_path.name}: expected 1 material, found {len(g.get('materials', []))}")
    accessors = g.get("accessors", [])
    prim = primitives[0]
    if "COLOR_0" not in prim.get("attributes", {}):
        raise RuntimeError(f"{glb_path.name}: primitive missing COLOR_0 vertex colors")
    tris = accessors[prim["indices"]]["count"] // 3
    p_acc = accessors[prim["attributes"]["POSITION"]]
    pos_min = list(p_acc["min"])
    pos_max = list(p_acc["max"])
    if tris <= 0 or tris > max_triangles:
        raise RuntimeError(f"{glb_path.name}: triangle count {tris} out of range 1..{max_triangles}")
    nodes = g.get("nodes", [])
    mesh_nodes = [n for n in nodes if "mesh" in n]
    if len(mesh_nodes) != 1:
        raise RuntimeError(f"{glb_path.name}: expected 1 mesh node, found {len(mesh_nodes)}")
    socket_nodes = {}
    for n in nodes:
        if "mesh" not in n:
            name = n.get("name", "")
            if "rotation" in n:
                rot_q = n["rotation"]
                if any(abs(a - b) > 1e-4 for a, b in zip(rot_q, (0, 0, 0, 1))):
                    raise RuntimeError(f"{glb_path.name}: socket {name} has non-identity rotation {rot_q}")
            socket_nodes[name] = tuple(n.get("translation", [0.0, 0.0, 0.0]))
    if set(socket_nodes.keys()) != set(expected_sockets):
        raise RuntimeError(f"{glb_path.name}: sockets mismatch: got {sorted(socket_nodes)}, expected {sorted(expected_sockets)}")
    size = tuple(round(pos_max[i] - pos_min[i], 4) for i in range(3))
    if kind == "gun":
        if pos_min[2] >= -0.05:
            raise RuntimeError(f"{glb_path.name}: muzzle does not point along Godot -Z (min_z={pos_min[2]:.3f})")
        if "socket_muzzle" in socket_nodes:
            mz = socket_nodes["socket_muzzle"][2]
            if mz > pos_min[2] + 0.02:
                raise RuntimeError(f"{glb_path.name}: socket_muzzle Z ({mz:.3f}) is not near front tip ({pos_min[2]:.3f})")
    elif kind == "ammo":
        if abs(pos_min[1]) > 0.001:
            raise RuntimeError(f"{glb_path.name}: ammo box bottom Y={pos_min[1]:.4f}, expected 0")
    return {
        "id": glb_path.stem,
        "triangles": tris,
        "surfaces": len(primitives),
        "size_godot": size,
        "min_godot": tuple(round(v, 4) for v in pos_min),
        "max_godot": tuple(round(v, 4) for v in pos_max),
        "sockets": socket_nodes,
    }


# ------------------------------------------------------------ Rendering helpers

def _point_at(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def _setup_render_scene(title, width=1920, height=1080):
    old = bpy.context.scene
    scene = bpy.data.scenes.new(title)
    bpy.context.window.scene = scene
    bpy.data.scenes.remove(old)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 32
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "AgX"
    scene.world = bpy.data.worlds.new("Studio")
    bg = scene.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.28, 0.32, 0.37, 1.0)
    bg.inputs["Strength"].default_value = 0.45
    return scene


def _flat_mat(name, rgba):
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = 0.9
    bsdf.inputs["Metallic"].default_value = 0.0
    return mat


def _import_glb_group(glb_path):
    """Import GLB and return (mesh_obj, {socket_name: empty_obj}, all_objs)."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(glb_path))
    added = list(set(bpy.context.scene.objects) - before)
    mesh_obj = None
    sockets = {}
    for obj in added:
        if obj.type == "MESH":
            mesh_obj = obj
        elif obj.type == "EMPTY":
            sockets[obj.name.split(".")[0]] = obj
    return mesh_obj, sockets, added


def _bounds_blender(obj):
    pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    low = Vector(tuple(min(p[i] for p in pts) for i in range(3)))
    high = Vector(tuple(max(p[i] for p in pts) for i in range(3)))
    return low, high


def _add_studio_lights(scene, cam_pos, target):
    def area(name, pos, power, size, color):
        lt = bpy.data.lights.new(name, "AREA")
        lt.energy = power
        lt.shape = "RECTANGLE"
        lt.size = size
        lt.size_y = size * 0.65
        lt.color = color
        o = bpy.data.objects.new(name, lt)
        scene.collection.objects.link(o)
        o.location = pos
        _point_at(o, target)
    tx, ty, tz = target
    area("Key",  (tx + 3.4, ty + 1.4, tz + 2.6), 270, 3.0, (1.0, 0.96, 0.90))
    area("Fill", (tx + 3.0, ty - 2.2, tz - 0.5), 115, 3.4, (0.76, 0.86, 1.0))
    area("Rim",  (tx - 1.6, ty + 0.4, tz + 2.4), 240, 3.2, (0.90, 0.95, 1.0))


def _add_side_text(scene, body, y, z, size, mat, align="CENTER", x=-0.28):
    curve = bpy.data.curves.new(body, "FONT")
    curve.body = body
    curve.align_x = align
    curve.align_y = "CENTER"
    curve.size = size
    curve.materials.append(mat)
    obj = bpy.data.objects.new(body, curve)
    scene.collection.objects.link(obj)
    obj.location = (x, y, z)
    obj.rotation_euler = (math.pi / 2, 0.0, math.pi / 2)
    return obj


def render_category_sheet(title, entries, items_dir, out_path, show_sockets=True):
    """Render one gun category in uniform scale side profile (muzzle pointing right)."""
    scene = _setup_render_scene(title, 1920, 1080)
    n = len(entries)
    loaded = []
    max_len = 0.01
    max_h = 0.01
    for item_id, label in entries:
        mesh_obj, sockets, all_objs = _import_glb_group(items_dir / f"{item_id}.glb")
        low, high = _bounds_blender(mesh_obj)
        size = high - low
        max_len = max(max_len, size.y)
        max_h = max(max_h, size.z)
        loaded.append((item_id, label, mesh_obj, sockets, all_objs, low, high, size))

    use_two_cols = (max_len < 0.42 and n >= 4)
    cols = 2 if use_two_cols else 1
    rows = math.ceil(n / cols)

    pad_y = max(0.09, max_len * 0.16)
    pad_z = max(0.065, max_h * 0.52)
    cell_y = max_len + pad_y * 2.0
    cell_z = max_h + pad_z
    total_y = cols * cell_y + 0.14
    total_z = rows * cell_z + cell_z * 0.78

    aspect = 16.0 / 9.0
    ortho_w = max(total_y, total_z * aspect)
    ortho_h = ortho_w / aspect

    bg_mat = _flat_mat("Backdrop", (0.14, 0.16, 0.19, 1.0))
    panel_mat = _flat_mat("Panel", (0.21, 0.24, 0.28, 1.0))
    ink_mat = _flat_mat("Ink", (0.94, 0.95, 0.97, 1.0))
    sub_mat = _flat_mat("SubInk", (0.68, 0.74, 0.82, 1.0))
    sock_mat = _flat_mat("SocketDot", (0.95, 0.42, 0.08, 1.0))

    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-0.35, 0.0, 0.0), rotation=(0.0, math.pi / 2, 0.0))
    wall = bpy.context.active_object
    wall.scale = (ortho_h * 1.4, ortho_w * 1.4, 1.0)
    wall.data.materials.append(bg_mat)

    title_z = ortho_h * 0.445
    _add_side_text(scene, title, -ortho_w * 0.46, title_z, ortho_h * 0.040, ink_mat, align="LEFT")
    _add_side_text(scene, "UNIFORM SCALE  |  1 SURFACE  |  MUZZLE -> +Y (-Z GODOT)",
                   ortho_w * 0.46, title_z, ortho_h * 0.020, sub_mat, align="RIGHT")

    socket_code = {
        "socket_muzzle": "M",
        "socket_top": "T",
        "socket_under": "U",
        "socket_magazine": "G",
        "socket_stock": "S",
    }
    socket_order = ("socket_muzzle", "socket_top", "socket_under", "socket_magazine", "socket_stock")
    label_font = ortho_h * (0.0155 if use_two_cols else 0.0185)
    grid_h = rows * cell_z
    top_z = (grid_h * 0.5 - cell_z * 0.5) - ortho_h * 0.035

    for idx, (item_id, label, mesh_obj, sockets, all_objs, low, high, size) in enumerate(loaded):
        row, col = divmod(idx, cols)
        in_row = min(cols, n - row * cols)
        cy = (col - (in_row - 1) * 0.5) * cell_y
        cz = top_z - row * cell_z

        bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-0.32, cy, cz), rotation=(0.0, math.pi / 2, 0.0))
        card = bpy.context.active_object
        card.scale = (cell_z * 0.90, cell_y * 0.95, 1.0)
        card.data.materials.append(panel_mat)

        center_y = 0.5 * (low.y + high.y)
        center_z = 0.5 * (low.z + high.z)
        offset = Vector((0.0, cy - center_y, cz + cell_z * 0.08 - center_z))
        for o in all_objs:
            o.location += offset

        if show_sockets:
            marker_r = max(0.0038, ortho_h * 0.0050)
            for sname, semp in sockets.items():
                bpy.ops.mesh.primitive_uv_sphere_add(
                    segments=8, ring_count=6, radius=marker_r,
                    location=(semp.location.x + 0.025, semp.location.y, semp.location.z))
                m = bpy.context.active_object
                m.data.materials.append(sock_mat)

        sock_str = " ".join(socket_code[s] for s in socket_order if s in sockets) or "none"
        info = f"{label} ({item_id}) | {size.y * 100:.1f}cm | [{sock_str}]"
        _add_side_text(scene, info, cy - cell_y * 0.44, cz - cell_z * 0.35, label_font, ink_mat, align="LEFT")

    cam_data = bpy.data.cameras.new("Camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_w
    cam = bpy.data.objects.new("Camera", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (4.0, 0.0, 0.0)
    cam.rotation_euler = (math.pi / 2, 0.0, math.pi / 2)
    scene.camera = cam
    _add_studio_lights(scene, cam.location, (0.0, 0.0, 0.0))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(out_path)
    if bpy.ops.render.render(write_still=True) != {"FINISHED"}:
        raise RuntimeError(f"Render failed for {out_path}")


def render_grid_sheet(title, entries, items_dir, out_path, columns=4, yaw_deg=-24.0, pitch_deg=14.0):
    """Render attachments or ammo boxes in a tidy 3/4 showcase grid."""
    scene = _setup_render_scene(title, 1920, 1080)
    n = len(entries)
    rows = math.ceil(n / columns)

    ortho_w = 8.0
    ortho_h = ortho_w * 9.0 / 16.0
    pitch_y = 7.4 / columns
    pitch_z = min(1.55, 3.65 / rows)
    top_z = 1.68 - pitch_z * 0.5

    bg_mat = _flat_mat("Backdrop", (0.14, 0.16, 0.19, 1.0))
    panel_mat = _flat_mat("Panel", (0.21, 0.24, 0.28, 1.0))
    ink_mat = _flat_mat("Ink", (0.94, 0.95, 0.97, 1.0))
    sub_mat = _flat_mat("SubInk", (0.68, 0.74, 0.82, 1.0))

    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-1.5, 0.0, 0.0), rotation=(0.0, math.pi / 2, 0.0))
    wall = bpy.context.active_object
    wall.scale = (ortho_h * 1.4, ortho_w * 1.4, 1.0)
    wall.data.materials.append(bg_mat)

    _add_side_text(scene, title, -3.65, 2.02, 0.21, ink_mat, align="LEFT", x=-1.40)
    _add_side_text(scene, "LAST HAVEN  /  F-17 REALPILOT (1 SURFACE)", 3.65, 2.02, 0.105, sub_mat, align="RIGHT", x=-1.40)

    rot_mat = Matrix.Rotation(math.radians(yaw_deg), 4, "Z") @ Matrix.Rotation(math.radians(pitch_deg), 4, "Y")
    for idx, (item_id, label) in enumerate(entries):
        row, col = divmod(idx, columns)
        in_row = min(columns, n - row * columns)
        cy = (col - (in_row - 1) * 0.5) * pitch_y
        cz = top_z - row * pitch_z

        bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-1.45, cy, cz), rotation=(0.0, math.pi / 2, 0.0))
        card = bpy.context.active_object
        card.scale = (pitch_z * 0.90, pitch_y * 0.94, 1.0)
        card.data.materials.append(panel_mat)

        mesh_obj, _, _ = _import_glb_group(items_dir / f"{item_id}.glb")
        pts = [rot_mat @ v.co for v in mesh_obj.data.vertices]
        low = Vector(tuple(min(p[i] for p in pts) for i in range(3)))
        high = Vector(tuple(max(p[i] for p in pts) for i in range(3)))
        size = high - low
        scale = min((pitch_y * 0.72) / max(0.01, size.y), (pitch_z * 0.56) / max(0.01, size.z))
        center = (low + high) * 0.5
        mesh_obj.rotation_mode = "XYZ"
        mesh_obj.rotation_euler = rot_mat.to_euler()
        mesh_obj.scale = (scale, scale, scale)
        mesh_obj.location = (0.0, cy - center.y * scale, cz + pitch_z * 0.08 - center.z * scale)
        vpts = [v.co for v in mesh_obj.data.vertices]
        sx = max(p.x for p in vpts) - min(p.x for p in vpts)
        sy = max(p.y for p in vpts) - min(p.y for p in vpts)
        sz = max(p.z for p in vpts) - min(p.z for p in vpts)
        _add_side_text(scene, f"{label}", cy, cz - pitch_z * 0.31, 0.088, ink_mat, align="CENTER", x=-1.40)
        _add_side_text(scene, f"{item_id}  ({sy * 100:.1f}x{sz * 100:.1f}x{sx * 100:.1f}cm)",
                       cy, cz - pitch_z * 0.40, 0.064, sub_mat, align="CENTER", x=-1.40)

    cam_data = bpy.data.cameras.new("Camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_w
    cam = bpy.data.objects.new("Camera", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (6.0, 0.0, 0.0)
    cam.rotation_euler = (math.pi / 2, 0.0, math.pi / 2)
    scene.camera = cam
    _add_studio_lights(scene, cam.location, (0.0, 0.0, 0.0))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(out_path)
    if bpy.ops.render.render(write_still=True) != {"FINISHED"}:
        raise RuntimeError(f"Render failed for {out_path}")


def render_assembled_sheet(title, combos, items_dir, out_path):
    """Render guns with attachments mounted directly onto their imported GLB socket Empties."""
    scene = _setup_render_scene(title, 1920, 1080)
    bg_mat = _flat_mat("Backdrop", (0.14, 0.16, 0.19, 1.0))
    panel_mat = _flat_mat("Panel", (0.21, 0.24, 0.28, 1.0))
    ink_mat = _flat_mat("Ink", (0.94, 0.95, 0.97, 1.0))
    sub_mat = _flat_mat("SubInk", (0.68, 0.74, 0.82, 1.0))

    n = len(combos)
    assembled = []
    max_len = 0.01
    max_h = 0.01
    for label, gun_id, mount_map in combos:
        gun_mesh, gun_sockets, gun_objs = _import_glb_group(items_dir / f"{gun_id}.glb")
        group_objs = list(gun_objs)
        pts = [gun_mesh.matrix_world @ v.co for v in gun_mesh.data.vertices]
        for sname, att_id in mount_map.items():
            if sname not in gun_sockets:
                raise RuntimeError(f"Assembled preview: {gun_id} missing socket {sname} for {att_id}")
            att_mesh, _, att_objs = _import_glb_group(items_dir / f"{att_id}.glb")
            s_loc = gun_sockets[sname].location.copy()
            for ao in att_objs:
                ao.location += s_loc
            bpy.context.view_layer.update()
            group_objs.extend(att_objs)
            pts.extend(att_mesh.matrix_world @ v.co for v in att_mesh.data.vertices)
        low = Vector(tuple(min(p[i] for p in pts) for i in range(3)))
        high = Vector(tuple(max(p[i] for p in pts) for i in range(3)))
        size = high - low
        max_len = max(max_len, size.y)
        max_h = max(max_h, size.z)
        assembled.append((label, gun_id, mount_map, group_objs, low, high, size))

    rows = n
    pad_y = max(0.14, max_len * 0.14)
    pad_z = max(0.08, max_h * 0.46)
    cell_y = max(max_len + pad_y * 2.0, 1.65)
    cell_z = max_h + pad_z
    total_y = cell_y + 0.12
    total_z = rows * cell_z + cell_z * 0.65
    aspect = 16.0 / 9.0
    ortho_w = max(total_y, total_z * aspect)
    ortho_h = ortho_w / aspect

    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-0.45, 0.0, 0.0), rotation=(0.0, math.pi / 2, 0.0))
    wall = bpy.context.active_object
    wall.scale = (ortho_h * 1.4, ortho_w * 1.4, 1.0)
    wall.data.materials.append(bg_mat)

    _add_side_text(scene, title, -ortho_w * 0.46, ortho_h * 0.445, ortho_h * 0.038, ink_mat, align="LEFT", x=-0.38)
    _add_side_text(scene, "MOUNTED DIRECTLY ON EXPORTED GLB SOCKETS", ortho_w * 0.46, ortho_h * 0.445,
                   ortho_h * 0.019, sub_mat, align="RIGHT", x=-0.38)

    grid_h = rows * cell_z
    top_z = (grid_h * 0.5 - cell_z * 0.5) - ortho_h * 0.035
    for idx, (label, gun_id, mount_map, group_objs, low, high, size) in enumerate(assembled):
        cz = top_z - idx * cell_z
        bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-0.42, 0.0, cz), rotation=(0.0, math.pi / 2, 0.0))
        card = bpy.context.active_object
        card.scale = (cell_z * 0.90, cell_y * 0.96, 1.0)
        card.data.materials.append(panel_mat)

        center_y = 0.5 * (low.y + high.y)
        center_z = 0.5 * (low.z + high.z)
        offset = Vector((0.0, -center_y, cz + cell_z * 0.08 - center_z))
        for o in group_objs:
            o.location += offset

        att_names = ", ".join(mount_map.values())
        _add_side_text(scene, f"{label}  [{gun_id}]  +  {att_names}",
                       0.0, cz - cell_z * 0.36, ortho_h * 0.0165, ink_mat, align="CENTER", x=-0.38)

    cam_data = bpy.data.cameras.new("Camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_w
    cam = bpy.data.objects.new("Camera", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (4.5, 0.0, 0.0)
    cam.rotation_euler = (math.pi / 2, 0.0, math.pi / 2)
    scene.camera = cam
    _add_studio_lights(scene, cam.location, (0.0, 0.0, 0.0))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(out_path)
    if bpy.ops.render.render(write_still=True) != {"FINISHED"}:
        raise RuntimeError(f"Render failed for {out_path}")


def render_before_after_sheet(title, pairs, before_dir, after_dir, out_path):
    """Render side-by-side Round 1 (BEFORE) vs Round 2 (AFTER) comparison sheet.

    pairs: list of (label, item_id) — each row scales both Before and After identically to fill its row cleanly.
    """
    scene = _setup_render_scene(title, 1920, 1080)
    bg_mat = _flat_mat("Backdrop", (0.14, 0.16, 0.19, 1.0))
    panel_mat = _flat_mat("Panel", (0.21, 0.24, 0.28, 1.0))
    ink_mat = _flat_mat("Ink", (0.94, 0.95, 0.97, 1.0))
    sub_mat = _flat_mat("SubInk", (0.68, 0.74, 0.82, 1.0))

    ortho_w = 8.0
    ortho_h = ortho_w * 9.0 / 16.0
    rows = len(pairs)
    col_w = 3.65
    row_h = 1.18
    top_z = 1.56 - row_h * 0.5

    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-1.2, 0.0, 0.0), rotation=(0.0, math.pi / 2, 0.0))
    wall = bpy.context.active_object
    wall.scale = (ortho_h * 1.4, ortho_w * 1.4, 1.0)
    wall.data.materials.append(bg_mat)

    _add_side_text(scene, title, -3.72, 2.02, 0.19, ink_mat, align="LEFT", x=-1.10)
    _add_side_text(scene, "LEFT: ROUND 1 (MULTI-SURF)  |  RIGHT: ROUND 2 (1-SURF + HARDENED NORMALS)",
                   3.72, 2.02, 0.092, sub_mat, align="RIGHT", x=-1.10)
    _add_side_text(scene, "BEFORE (ROUND 1)", -1.90, 1.72, 0.115, sub_mat, align="CENTER", x=-1.10)
    _add_side_text(scene, "AFTER (ROUND 2)",   1.90, 1.72, 0.115, ink_mat, align="CENTER", x=-1.10)

    for row_idx, (label, item_id) in enumerate(pairs):
        cz = top_z - row_idx * (row_h + 0.08)
        b_mesh, _, b_objs = _import_glb_group(before_dir / f"{item_id}.glb")
        a_mesh, _, a_objs = _import_glb_group(after_dir / f"{item_id}.glb")
        b_lo, b_hi = _bounds_blender(b_mesh)
        a_lo, a_hi = _bounds_blender(a_mesh)
        max_y = max(b_hi.y - b_lo.y, a_hi.y - a_lo.y)
        max_z = max(b_hi.z - b_lo.z, a_hi.z - a_lo.z)
        scale = min((col_w * 0.84) / max(0.05, max_y), (row_h * 0.64) / max(0.05, max_z))

        for side_idx, (tag, mesh_obj, objs, lo, hi, cy) in enumerate((
            ("R1", b_mesh, b_objs, b_lo, b_hi, -1.90),
            ("R2", a_mesh, a_objs, a_lo, a_hi,  1.90),
        )):
            bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-1.15, cy, cz), rotation=(0.0, math.pi / 2, 0.0))
            card = bpy.context.active_object
            card.scale = (row_h * 0.94, col_w * 0.98, 1.0)
            card.data.materials.append(panel_mat)

            center_y = 0.5 * (lo.y + hi.y)
            center_z = 0.5 * (lo.z + hi.z)
            mesh_obj.scale = (scale, scale, scale)
            mesh_obj.location = (0.0, cy - center_y * scale, cz + row_h * 0.08 - center_z * scale)
            surf = len(mesh_obj.data.materials)
            mesh_obj.data.calc_loop_triangles()
            tris = len(mesh_obj.data.loop_triangles)
            _add_side_text(scene, f"{label} ({tag})  |  {tris} tris, {surf} surface(s)",
                           cy, cz - row_h * 0.37, 0.082, ink_mat if side_idx else sub_mat, align="CENTER", x=-1.10)

    cam_data = bpy.data.cameras.new("Camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_w
    cam = bpy.data.objects.new("Camera", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (6.0, 0.0, 0.0)
    cam.rotation_euler = (math.pi / 2, 0.0, math.pi / 2)
    scene.camera = cam
    _add_studio_lights(scene, cam.location, (0.0, 0.0, 0.0))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(out_path)
    if bpy.ops.render.render(write_still=True) != {"FINISHED"}:
        raise RuntimeError(f"Render failed for {out_path}")
