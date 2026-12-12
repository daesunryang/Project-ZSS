"""Build, verify, and preview-render all 54 F-17 realpilot firearms, attachments, and
ammunition boxes for LAST HAVEN (Round 4 — realistic firearm proportions, embedded sockets,
and high-contrast realpilot materials).

Run from the repository root with Blender 5.3:
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_guns_rp.py

Optional arguments after `--`:
  --only id1,id2       Build and verify only selected IDs (skips full preview set)
  --skip-renders       Skip rendering PNG preview sheets
  --renders-only       Render preview sheets from existing realpilot GLBs
  --verify-only        Verify existing 54 realpilot GLBs without rebuilding
  --r3-dir <path>      Directory containing Round 3 realpilot GLBs for rp_13 comparison
  --dump-json <path>   Save verification metrics JSON

Outputs:
  * assets/models/realpilot/env/items/<ID>.glb (54 single-surface `rp_opaque` GLBs;
    guns carry child `socket_*` Empties directly inside the realpilot GLB)
  * art/samples/guns/rp_*.png (14 sheets: 8 category sheets, attachments, ammo, assembled
    realpilot socket check, hero 3/4 close-ups, Round 3 vs Round 4 comparison, and 4m
    game-distance silhouette check beside a 1.75m human height bar)

Contract (shared with scripts/presentation/realpilot_env.gd & realpilot_env_common.py):
  * Uses ONLY existing opaque layers in assets/models/realpilot/env/layers.json
    (steel, rust_metal, plastic, rubber, wood_furniture, wood_furniture_r, leather,
    enamel, cardboard, enamel_aged). layers.json and textures/ are never modified.
  * Guns (35) use realistic firearm proportions checked against Round 4 §2 length ranges
    (not Style A bounds) and embed child `socket_*` Empties matching the contract slot table.
  * Attachments (13) and ammo boxes (6) remain checked against Style A bounds via
    realpilot_env_common.export(..., check=True).
  * Origin = shooting grip center at trigger height; axes: Blender +X right, +Y muzzle
    (Godot -Z), +Z up (Godot +Y).
  * Triangle budgets: guns <= 6,000, attachments <= 2,000, ammo <= 600.
  * No real-world trademarks, engravings, logos, or text.
"""

import argparse
import json
import math
import struct
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import realpilot_env_common as common  # noqa: E402
from realpilot_env_furniture import clamp3, grey, mix, mul, vnoise  # noqa: E402
from realpilot_guns_kit import GunG  # noqa: E402

TAU = math.tau
WHITE = (1.0, 1.0, 1.0)
ROOT = common.ROOT
STYLE_A_ITEMS = common.STYLE_A / "items"
RP_ITEMS = common.ENV / "items"
SAMPLES_DIR = ROOT / "art" / "samples" / "guns"

MAX_TRIS_GUN = 6000
MAX_TRIS_ATT = 2000
MAX_TRIS_AMMO = 600

AO_SAMPLES = 48
AO_FLOOR = 0.34
AO_SEED = 42

SLOT_TO_SOCKET = {
    "M": "socket_muzzle",
    "T": "socket_top",
    "U": "socket_under",
    "G": "socket_magazine",
    "S": "socket_stock",
}

# ============================================================ LAYER & COLOR PALETTE (ROUND 4)
# Calibrated against measured texture_linear * layer_tint in assets/models/realpilot/env/layers.json:
#   steel            (idx 47, rough 0.32, met 0.60, 0.8m): base ~ (0.316, 0.325, 0.350)
#   rust_metal       (idx 25, rough 0.60, met 0.40, 1.0m): base ~ (0.292, 0.249, 0.219)
#   plastic          (idx 27, rough 0.55, met 0.00, plain): base = (1.000, 1.000, 1.000)
#   rubber           (idx 50, rough 0.92, met 0.00, plain): base = (0.070, 0.070, 0.075)
#   wood_furniture   (idx 32, rough 0.60, met 0.00, 1.5m): base ~ (0.262, 0.162, 0.098)
#   wood_furniture_r (idx 51, rough 0.60, met 0.00, 1.5m, rot): base ~ (0.262, 0.162, 0.098)
#   leather          (idx 45, rough 0.55, met 0.00, 1.0m): base ~ (0.245, 0.077, 0.018)
#   enamel           (idx 46, rough 0.30, met 0.10, plain): base = (1.000, 1.000, 1.000)
#   cardboard        (idx 48, rough 0.95, met 0.00, 0.6m): base ~ (0.335, 0.184, 0.073)
#   enamel_aged      (idx 52, rough 0.45, met 0.05, 1.6m): base ~ (0.936, 0.907, 0.820)
#
# Round 4 §4 Contrast Rules:
#   * Black polymer uses `rubber` (roughness 0.92, true matte) or ultra-dark low-albedo tones
#     so it reads genuinely dark and matte (distinct from metallic blued steel, no grey washout).
#   * Blued steel sits at 0.20~0.30 with beveled worn edges bright at 0.45~0.55.
#   * Adjacent components deliberately separate in value (slide vs frame, barrel vs handguard,
#     upper vs lower receiver) so guns never merge into one uniform grey mass.
#   * FDE and Olive Drab are low-saturation tactical firearm earth/drab colors.
#   * Wood stocks & grips are darker, richer reddish oiled walnut.

SEMANTIC_MATS = {
    "steel_black":    ("steel",            (0.115, 0.120, 0.135)),
    "steel_blued":    ("steel",            (0.220, 0.242, 0.290)),
    "steel_park":     ("steel",            (0.310, 0.328, 0.322)),
    "steel_worn":     ("steel",            (0.450, 0.468, 0.505)),
    "steel_bright":   ("steel",            (0.830, 0.855, 0.895)),
    "steel_aged":     ("rust_metal",       (0.165, 0.155, 0.150)),
    "brass":          ("steel",            (0.960, 0.660, 0.200)),
    "bore_dark":      ("rubber",           (0.080, 0.080, 0.090)),
    # Matte black polymer on `rubber` (roughness 0.92 -> true matte, zero glossy sky glare)
    "polymer_black":  ("rubber",           (0.290, 0.305, 0.335)),
    "grip_polymer":   ("rubber",           (0.230, 0.240, 0.265)),
    "grip_rubber":    ("rubber",           (0.165, 0.170, 0.190)),
    "rubber":         ("rubber",           (0.155, 0.160, 0.175)),
    # Muted low-saturation military FDE, OD green, and dark slate polymer
    "polymer_fde":    ("plastic",          (0.145, 0.122, 0.092)),
    "grip_fde":       ("plastic",          (0.115, 0.096, 0.072)),
    "polymer_od":     ("plastic",          (0.056, 0.068, 0.048)),
    "polymer_grey":   ("plastic",          (0.082, 0.088, 0.098)),
    # Rich darker reddish oiled walnut & warm aged wood
    "wood_walnut":    ("wood_furniture",   (0.315, 0.148, 0.092)),
    "wood_dark":      ("wood_furniture",   (0.205, 0.092, 0.060)),
    "wood_light":     ("wood_furniture",   (0.440, 0.230, 0.128)),
    "grip_wood":      ("wood_furniture_r", (0.305, 0.140, 0.085)),
    "leather_wrap":   ("leather",          (0.560, 0.470, 0.410)),
    "shell_red":      ("plastic",          (0.380, 0.036, 0.028)),
    "optic_lens":     ("enamel",           (0.020, 0.075, 0.128)),
    "optic_lens_rim": ("enamel",           (0.060, 0.170, 0.255)),
    "optic_red":      ("plastic",          (0.880, 0.042, 0.022)),
    "sight_white":    ("plastic",          (0.860, 0.880, 0.860)),
    "light_lens":     ("enamel",           (0.720, 0.770, 0.820)),
    "ammo_kraft":     ("cardboard",        (0.900, 0.880, 0.840)),
    "ammo_label":     ("enamel_aged",      (1.000, 1.000, 1.000)),
}

for _sk, (_lk, _) in SEMANTIC_MATS.items():
    if _lk not in common.OPAQUE_KEYS:
        raise ValueError(f"Semantic key {_sk} maps to unknown opaque layer {_lk}")


# ============================================================ UPGRADED GEOMETRY BUILDER

class RpGunG(GunG):
    """High-detail realistic firearm geometry builder (Round 4).

    Blender axes: X right, Y forward (+muzzle = Godot -Z), Z up (Godot +Y).
    """

    def egg_loft(self, stations, key, color=WHITE, subdiv=1, sides=14, caps="se",
                 cheek_swell_x=0.0):
        """Loft along Y using smooth rounded oval/egg cross-sections (zero flat-plank edges!).
        Each station is (y, z_bot, z_top, hw_bot, hw_top).
        If cheek_swell_x != 0 on a station or globally, swells the left (-X) upper cheek side.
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
        for idx, (y, zb, zt, hwb, hwt) in enumerate(expanded):
            zc = 0.5 * (zb + zt)
            rz = max(0.002, 0.5 * (zt - zb))
            ring = []
            # Winding: TOP -> RIGHT down -> BOTTOM -> LEFT up so loft(flip=False) faces outward
            for k in range(sides):
                ang = TAU * k / sides  # 0 at top (+Z), pi/2 at right (+X), pi at bottom (-Z)
                sa = math.sin(ang)     # X dir
                ca = math.cos(ang)     # Z dir
                # Smoothly blend half-width from bottom to top (narrower comb, fuller belly)
                u_top = 0.5 * (ca + 1.0)
                hw = hwb * (1.0 - u_top) + hwt * u_top
                # Gentle superellipse shaping (rounded, organic wood/polymer feel)
                sx = math.copysign(abs(sa) ** 0.86, sa)
                sz = math.copysign(abs(ca) ** 0.90, ca)
                x_val = hw * sx
                if cheek_swell_x > 0.0 and sa < 0.0 and ca > -0.1:
                    # Subtle left-side (-X) cheek rest contour
                    x_val -= cheek_swell_x * (-sa) * max(0.0, (ca + 0.1) / 1.1)
                ring.append((x_val, y, zc + rz * sz))
            sections.append(ring)
        self.loft(sections, key, color, caps=caps, flip=False)

    def sculpted_slide(self, y0, y1, z0, z1, width, key="steel_blued", color=WHITE,
                       top_chamfer=0.0036, nose_taper=0.0022, port_y0=None, port_y1=None,
                       port_z0=None, chamber_key="steel_bright", rear_serr=6, front_serr=0,
                       serr_tilt=0.0022, optic_cut=None):
        """Contoured pistol slide with chamfered upper shoulders, tapered nose, recessed
        ejection port + exposed barrel hood/extractor, optional rear recessed optics cut plate
        (NO long picatinny rail!), and crisp angled serrations."""
        hw = width * 0.5
        tc = min(top_chamfer, hw * 0.44, (z1 - z0) * 0.36)

        def section(y, hw_s=hw, z0_s=z0, z1_s=z1, tc_s=tc):
            return [
                (-hw_s + tc_s, y, z1_s),
                ( hw_s - tc_s, y, z1_s),
                ( hw_s,        y, z1_s - tc_s),
                ( hw_s,        y, z0_s),
                (-hw_s,        y, z0_s),
                (-hw_s,        y, z1_s - tc_s),
            ]

        if port_y0 is not None and port_y1 is not None:
            pz0 = (z0 + (z1 - z0) * 0.45) if port_z0 is None else port_z0
            # Rear slide block (y0 -> port_y0)
            self.loft([
                section(y0, hw * 0.96, z0 + 0.0004, z1 - 0.0005, tc * 0.92),
                section(y0 + 0.0025, hw, z0, z1, tc),
                section(port_y0, hw, z0, z1, tc),
            ], key, color, caps="se", flip=False)
            # Lower + left bridge across ejection port
            self.span(-hw, hw, port_y0 - 0.0008, port_y1 + 0.0008, z0, pz0, key, color)
            self.loft([
                [(-hw + tc, port_y0 - 0.0008, z1), (-hw + 0.0052, port_y0 - 0.0008, z1),
                 (-hw + 0.0052, port_y0 - 0.0008, pz0 - 0.0008), (-hw, port_y0 - 0.0008, pz0 - 0.0008),
                 (-hw, port_y0 - 0.0008, z1 - tc)],
                [(-hw + tc, port_y1 + 0.0008, z1), (-hw + 0.0052, port_y1 + 0.0008, z1),
                 (-hw + 0.0052, port_y1 + 0.0008, pz0 - 0.0008), (-hw, port_y1 + 0.0008, pz0 - 0.0008),
                 (-hw, port_y1 + 0.0008, z1 - tc)],
            ], key, color, caps="se", flip=False)
            # Dark breech recess + exposed barrel chamber hood
            self.span(-hw + 0.0038, hw - 0.0012, port_y0, port_y1, pz0 - 0.0008, z1 - 0.0014, "bore_dark")
            ch_hw = hw - 0.0016
            ch_z1 = z1 - 0.0006
            ch_tc = tc * 0.72
            self.loft([
                [(-ch_hw + 0.0045, port_y0 + 0.0035, ch_z1), (ch_hw - ch_tc, port_y0 + 0.0035, ch_z1),
                 (ch_hw, port_y0 + 0.0035, ch_z1 - ch_tc), (ch_hw, port_y0 + 0.0035, pz0),
                 (-ch_hw + 0.0028, port_y0 + 0.0035, pz0)],
                [(-ch_hw + 0.0045, port_y1 - 0.0010, ch_z1), (ch_hw - ch_tc, port_y1 - 0.0010, ch_z1),
                 (ch_hw, port_y1 - 0.0010, ch_z1 - ch_tc), (ch_hw, port_y1 - 0.0010, pz0),
                 (-ch_hw + 0.0028, port_y1 - 0.0010, pz0)],
            ], chamber_key, grey(0.98), caps="se", flip=False)
            # External extractor claw behind port on +X
            self.span(hw - 0.0008, hw + 0.0010, port_y0 - 0.016, port_y0 + 0.0008,
                      pz0 + 0.0015, pz0 + 0.0055, "steel_black")
            # Front slide section (port_y1 -> y1)
            self.loft([
                section(port_y1, hw, z0, z1, tc),
                section(y1 - 0.009, hw, z0, z1, tc),
                section(y1 - 0.0022, hw - nose_taper * 0.45, z0 + 0.0007, z1 - 0.0005, tc * 1.06),
                section(y1, hw - nose_taper, z0 + 0.0016, z1 - 0.0014, tc * 1.12),
            ], key, color, caps="se", flip=False)
        else:
            self.loft([
                section(y0, hw * 0.96, z0 + 0.0004, z1 - 0.0005, tc * 0.92),
                section(y0 + 0.0025, hw, z0, z1, tc),
                section(y1 - 0.006, hw, z0, z1, tc),
                section(y1, hw - nose_taper, z0 + 0.0015, z1 - 0.0012, tc * 1.1),
            ], key, color, caps="se", flip=False)

        # Optional recessed rear optics mounting plate (replaces long top rail on pistols!)
        if optic_cut is not None:
            oc_y0, oc_y1 = optic_cut
            oc_hw = max(0.0055, hw - tc * 0.72)
            # Dark milled pocket rim outline + sleek flush cover plate
            self.span(-oc_hw - 0.0006, oc_hw + 0.0006, oc_y0 - 0.0006, oc_y1 + 0.0006,
                      z1 - 0.0008, z1 + 0.0005, "bore_dark")
            self.span(-oc_hw + 0.0004, oc_hw - 0.0004, oc_y0 + 0.0004, oc_y1 - 0.0004,
                      z1 - 0.0005, z1 + 0.0011, "steel_black")
            # Twin countersunk optics plate screw heads
            for sx in (-oc_hw * 0.56, oc_hw * 0.56):
                self.cyl((sx, oc_y0 + 0.0055, z1 + 0.0008), (sx, oc_y0 + 0.0055, z1 + 0.0016),
                         0.0013, "steel_worn", sides=8)

        # Angled gripping serrations
        def add_serrations(y_start, count, pitch=0.0044):
            sz0 = z0 + 0.0032
            sz1 = z1 - tc - 0.0010
            for i in range(count):
                sy = y_start + i * pitch
                groove = [
                    (sy, sz0), (sy + 0.0015, sz0),
                    (sy + 0.0015 + serr_tilt, sz1), (sy + serr_tilt, sz1),
                ]
                ridge = [
                    (sy + 0.0015, sz0), (sy + 0.0032, sz0),
                    (sy + 0.0032 + serr_tilt, sz1), (sy + 0.0015 + serr_tilt, sz1),
                ]
                self.prism(groove, -hw - 0.0004, hw + 0.0004, "bore_dark")
                self.prism(ridge, -hw - 0.0008, hw + 0.0008, key, mul(color, grey(1.06)))

        if rear_serr > 0:
            add_serrations(y0 + 0.007, rear_serr)
        if front_serr > 0:
            add_serrations(y1 - 0.012 - front_serr * 0.0044, front_serr)

    def compact_trigger_group(self, y_trig, z_trig, inner_w=0.025, guard_drop=0.022,
                              width=0.0110, frame_top_z=None, key="steel_black",
                              trig_key="steel_bright", color=WHITE, thickness=0.0038,
                              front_hook=False):
        """Realistic 1-finger trigger guard (~2.5 cm inner width!) + curved trigger blade."""
        t = thickness
        hw = width * 0.5
        zt = (z_trig + 0.011) if frame_top_z is None else frame_top_z
        zb = z_trig - guard_drop
        # Center the ~2.5cm inner finger opening cleanly around y_trig (slightly forward of trigger face)
        in_back = y_trig - inner_w * 0.44
        in_front = y_trig + inner_w * 0.56
        gb = in_back - t
        gf = in_front + t

        if front_hook:
            # Modern squared-front tactical guard with rounded lower corners & front rest
            outer = [
                (gb - 0.003, zt + 0.002),
                (gb - 0.001, zb + 0.009),
                (gb + 0.003, zb + 0.002),
                (gb + 0.008, zb),
                (gf - 0.005, zb),
                (gf - 0.001, zb + 0.003),
                (gf + 0.001, zb + 0.010),
                (gf - 0.001, zt + 0.002),
            ]
            inner = [
                (in_front - 0.0005, zt + 0.002),
                (in_front,          zb + t + 0.0055),
                (in_front - 0.003,  zb + t + 0.0008),
                (in_back + 0.004,   zb + t),
                (in_back + 0.0008,  zb + t + 0.0035),
                (in_back,           zt + 0.002),
            ]
        else:
            # Classic slender elliptical bow
            yc = 0.5 * (gb + gf)
            ry = 0.5 * (gf - gb)
            rz = max(0.009, (zt - zb) * 0.94)
            outer, inner = [], []
            n_arc = 10
            for i in range(n_arc + 1):
                ang = math.pi + math.pi * (i / n_arc)
                oy = yc + ry * math.cos(ang)
                oz = (zt + 0.002) if (i == 0 or i == n_arc) else (zt + rz * math.sin(ang))
                outer.append((oy, oz))
            for i in range(n_arc, -1, -1):
                ang = math.pi + math.pi * (i / n_arc)
                iy = yc + max(0.004, ry - t) * math.cos(ang)
                iz = (zt + 0.002) if (i == 0 or i == n_arc) else (zt + max(0.005, rz - t) * math.sin(ang))
                inner.append((iy, iz))

        self.prism(outer + inner, -hw, hw, key, color)

        # Curved trigger blade positioned cleanly inside the ~2.5 cm opening
        t_prof = [
            (y_trig - 0.001, zt + 0.002),
            (y_trig + 0.0055, zt + 0.002),
            (y_trig + 0.0035, z_trig + 0.001),
            (y_trig + 0.0040, z_trig - 0.0055),
            (y_trig + 0.0072, z_trig - 0.0125),
            (y_trig + 0.0034, z_trig - 0.0155),
            (y_trig - 0.0004, z_trig - 0.0095),
            (y_trig - 0.0020, z_trig - 0.001),
        ]
        self.prism(t_prof, -0.0028, 0.0028, trig_key, WHITE)

    def ergo_grip(self, y_top=-0.006, z_top=0.014, height=0.092, depth=0.042, width=0.027,
                  rake_deg=18.0, key="grip_polymer", panel_key=None, color=WHITE,
                  palm_swell=0.0028, finger_grooves=False, backstrap_arch=True,
                  beavertail=False, steps=9):
        """Ergonomic 14-sided pistol/rifle grip with ~18 deg rake, pronounced curved
        beavertail tang, trigger-guard undercut, palm swell, optional finger grooves,
        and optional sculpted side grip panels. Returns (y_bot, z_bot)."""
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
            swell_x = palm_swell * math.sin(math.pi * t)
            # Clean ergonomic undercut at front top right behind trigger guard
            undercut = -0.0038 * math.exp(-((t - 0.12) / 0.13) ** 2)
            flare_y = 0.0022 * (t ** 2)
            front_bump = 0.0
            if finger_grooves and 0.18 < t < 0.86:
                front_bump = 0.0024 * math.sin((t - 0.18) * math.pi * 6.0)
            # Graceful backstrap arch curving inward at top web then swelling for palm
            web_pinch = -0.0032 * math.exp(-((t - 0.16) / 0.14) ** 2) if beavertail else 0.0
            back_swell = (0.0046 * math.sin(math.pi * (t ** 0.85))) if backstrap_arch else 0.0
            hw = hw0 + swell_x
            yf = cy + hd0 * 0.88 + undercut + flare_y + front_bump
            yb = cy - hd0 * 0.92 - flare_y - back_swell - web_pinch
            if beavertail and s == 0:
                yb -= 0.013
            elif beavertail and s == 1:
                yb -= 0.004
            yc = 0.5 * (yf + yb)
            ry = 0.5 * (yf - yb)
            ring = []
            for k in range(14):
                ang = TAU * k / 14.0
                ca, sa = math.cos(ang), math.sin(ang)
                sx = math.copysign(abs(ca) ** 0.72, ca)
                sy = math.copysign(abs(sa) ** 0.78, sa)
                ring.append((hw * sx, yc + ry * sy, cz))
            rings.append(ring)
        self.loft(rings, key, color, caps="se", flip=True)

        # Distinct smoothly curved beavertail tang extension sweeping rearward into upper frame
        if beavertail:
            bt_y_back = y_top - hd0 - 0.017
            bt_prof = [
                (y_top - hd0 * 0.35, z_top + 0.009),
                (bt_y_back + 0.004,  z_top + 0.009),
                (bt_y_back,          z_top + 0.006),
                (bt_y_back + 0.001,  z_top + 0.001),
                (y_top - hd0 - 0.004, z_top - 0.007),
                (y_top - hd0 * 0.30, z_top - 0.006),
            ]
            self.prism(bt_prof, -hw0 * 0.74, hw0 * 0.74, key, color)

        # Optional sculpted side grip panels (e.g. checkered walnut or overmolded rubber)
        if panel_key is not None:
            p_rings = []
            for s in range(1, steps):
                t = s / steps
                dz = -t * height
                dy = -math.sin(rad) * t * height
                cy = y_top + dy
                cz = z_top + dz
                swell_x = palm_swell * math.sin(math.pi * t)
                taper = math.sin(math.pi * (s - 1) / max(1, steps - 2)) if steps > 2 else 1.0
                hw = hw0 + swell_x + 0.0014 * (0.28 + 0.72 * taper)
                ry = hd0 * 0.62
                ring = []
                for k in range(10):
                    ang = TAU * k / 10.0
                    ca, sa = math.cos(ang), math.sin(ang)
                    sx = math.copysign(abs(ca) ** 0.62, ca)
                    sy = math.copysign(abs(sa) ** 0.80, sa)
                    ring.append((hw * sx, cy + ry * sy, cz))
                p_rings.append(ring)
            self.loft(p_rings, panel_key, WHITE, caps="se", flip=True)
            for t_sc in (0.25, 0.73):
                sz = z_top - t_sc * height
                sy = y_top - math.sin(rad) * t_sc * height
                hw = hw0 + palm_swell * math.sin(math.pi * t_sc) + 0.0016
                self.cyl((-hw, sy, sz), (hw, sy, sz), 0.0021, "steel_worn", WHITE, sides=8)

        return last_center

    def revolver_grip(self, y_top=-0.006, z_top=0.016, height=0.090, width=0.029,
                      rake_deg=25.0, key="grip_wood", finger_grooves=False, steps=10):
        """Classic contoured rounded revolver grip: slender curved neck at the frame tang,
        graceful S-curved backstrap, palm swell, and rounded bulbous butt (NO straight plank!)."""
        rad = math.radians(rake_deg)
        hw0 = width * 0.5
        rings = []
        last_center = (y_top, z_top)
        for s in range(steps + 1):
            t = s / steps
            # Graceful curved sweep rearward (accelerating slightly toward butt)
            dz = -t * height
            dy = -math.sin(rad) * height * (0.82 * t + 0.18 * (t ** 1.7))
            cy = y_top + dy
            cz = z_top + dz
            last_center = (cy, cz)
            # Slender neck (t=0) flaring smoothly into full rounded butt (t=1)
            depth_t = 0.025 + 0.022 * (t ** 0.75) + 0.004 * math.sin(math.pi * t)
            # Rounded cap taper right at very bottom edge
            cap_taper = 0.90 if s == steps else 1.0
            hw = (hw0 * (0.80 + 0.28 * math.sin(math.pi * (t * 0.72 + 0.12)))) * cap_taper
            hd = 0.5 * depth_t * cap_taper
            front_bump = 0.0
            if finger_grooves and 0.18 < t < 0.84:
                front_bump = 0.0026 * math.sin((t - 0.18) * math.pi * 5.0)
            yf = cy + hd + front_bump
            yb = cy - hd - 0.003 * math.sin(math.pi * t)
            yc = 0.5 * (yf + yb)
            ry = 0.5 * (yf - yb)
            ring = []
            for k in range(14):
                ang = TAU * k / 14.0
                ca, sa = math.cos(ang), math.sin(ang)
                sx = math.copysign(abs(ca) ** 0.85, ca)
                sy = math.copysign(abs(sa) ** 0.85, sa)
                ring.append((hw * sx, yc + ry * sy, cz))
            rings.append(ring)
        self.loft(rings, key, WHITE, caps="se", flip=True)
        # Brass grip screw medallion centered in the palm swell
        t_m = 0.44
        mz = z_top - t_m * height
        my = y_top - math.sin(rad) * height * (0.82 * t_m + 0.18 * (t_m ** 1.7))
        m_hw = hw0 * 1.10
        self.cyl((-m_hw, my, mz), (m_hw, my, mz), 0.0030, "brass", WHITE, sides=10)
        return last_center

    def detailed_barrel(self, y0, y1, z, r_outer, key="steel_blued", color=WHITE, x=0.0,
                        sides=16, r_end=None, bore_ratio=0.58, bore_depth=0.016):
        """High-segment crowned barrel along +Y with deep recessed dark hollow bore."""
        re = r_outer if r_end is None else r_end
        rb = re * bore_ratio
        length = y1 - y0
        bd = min(bore_depth, length * 0.40)
        outer_profile = [
            (r_outer, 0.0),
            (re, max(0.001, length - 0.0022)),
            (re * 0.94, max(0.001, length - 0.0008)),
            (re * 0.84, length),
            (rb, length),
        ]
        self.lathe((x, y0, z), outer_profile, key, color, sides=sides, axis=(0, 1, 0), caps="b")
        bore_pts = [
            (rb, 0.0),
            (rb * 0.96, -bd),
            (0.0, -bd),
        ]
        self.lathe((x, y1, z), bore_pts, "bore_dark", WHITE, sides=sides, axis=(0, 1, 0), caps="")
        return y1

    def detailed_muzzle(self, y0, z, r_barrel, length=0.036, style="birdcage", key="steel_black", color=WHITE):
        """Detailed birdcage flash hider, slant brake, or multi-chamber sniper muzzle brake."""
        r_out = r_barrel * 1.26
        y1 = y0 + length
        self.cyl((0, y0 - 0.002, z), (0, y0 + 0.004, z), r_barrel * 1.15, "steel_worn", sides=12)
        if style == "slant":
            self.detailed_barrel(y0 + 0.002, y1, z, r_out, key, color, sides=14, r_end=r_out * 1.04, bore_ratio=0.62)
            self.cyl((0, y0 + 0.003, z), (0, y0 + 0.009, z), r_out * 1.12, key, color, sides=12, caps="")
        elif style == "brake":
            self.cyl((0, y0 + 0.002, z), (0, y0 + 0.010, z), r_out * 1.08, key, color, sides=12)
            bw = r_out * 1.15
            bh = r_out * 0.96
            self.oct_loft([
                (y0 + 0.008, z - bh, z + bh, bw, 0.30),
                (y1,         z - bh, z + bh, bw, 0.30),
            ], key, color)
            for frac in (0.36, 0.68):
                py = y0 + length * frac
                self.span(-bw - 0.0006, bw + 0.0006, py - 0.0045, py + 0.0045,
                          z - bh * 0.56, z + bh * 0.56, "bore_dark")
            self.lathe((0, y1, z), [(r_barrel * 0.62, 0.0), (r_barrel * 0.62, -0.018), (0.0, -0.018)],
                       "bore_dark", WHITE, sides=12, axis=(0, 1, 0), caps="")
        else:
            self.cyl((0, y0 + 0.002, z), (0, y0 + 0.009, z), r_out * 1.08, key, color, sides=12)
            self.detailed_barrel(y0 + 0.007, y1, z, r_out, key, color, sides=14, bore_ratio=0.60)
            for ang_deg in (0, 60, 120, 180, 240, 300):
                ang = math.radians(ang_deg)
                px = math.cos(ang) * r_out * 0.86
                pz = z + math.sin(ang) * r_out * 0.86
                self.cyl((px, y0 + 0.012, pz), (px, y1 - 0.006, pz), 0.0024, "bore_dark", WHITE, sides=6)
        return y1

    def detailed_cylinder(self, y0, y1, z, radius, chambers=6, key="steel_blued", color=WHITE):
        """High-resolution fluted revolver cylinder with machined flutes, recessed front
        chamber mouths, and rear brass cartridge rims."""
        seg_per = 6
        sides = chambers * seg_per
        y_vals = [y0, y0 + 0.0024, y0 + 0.0052, y1 - 0.0080, y1 - 0.0032, y1]
        flute_weights = [0.0, 0.0, 1.0, 1.0, 0.0, 0.0]
        r_scales = [0.93, 1.0, 1.0, 1.0, 1.0, 0.94]
        rings = []
        for yv, fw, rs in zip(y_vals, flute_weights, r_scales):
            ring = []
            for k in range(sides):
                ang = TAU * k / sides
                phase = k % seg_per
                indent = 0.0
                if fw > 0.0:
                    if phase == 3:
                        indent = 0.160
                    elif phase in (2, 4):
                        indent = 0.112
                    elif phase in (1, 5):
                        indent = 0.032
                r = radius * (rs - indent * fw)
                ring.append((r * math.sin(ang), yv, z + r * math.cos(ang)))
            rings.append(ring)
        self.loft(rings, key, color, caps="se", flip=False)

        ch_orbit = radius * 0.56
        ch_r = radius * (0.215 if chambers == 6 else 0.175)
        for i in range(chambers):
            ang = TAU * i / chambers
            cx = ch_orbit * math.sin(ang)
            cz = z + ch_orbit * math.cos(ang)
            self.lathe((cx, y1 + 0.0004, cz), [
                (ch_r, 0.0), (ch_r * 0.92, -0.007), (0.0, -0.007),
            ], "bore_dark", WHITE, sides=8, axis=(0, 1, 0), caps="")
            self.cyl((cx, y0 - 0.0014, cz), (cx, y0 + 0.0003, cz), ch_r * 0.95, "brass", WHITE, sides=8)
            self.cyl((cx, y0 - 0.0017, cz), (cx, y0 - 0.0011, cz), ch_r * 0.36, "steel_bright", WHITE, sides=6)

    def detailed_sights(self, y_rear, y_front, z_top, height=0.0070, width=0.013,
                        style="notch", key="steel_black", color=WHITE):
        """Sculpted dovetail rear sight with tritium white dots and ramped/hooded/flip front sight."""
        if style == "bead":
            self.cyl((0, y_front, z_top), (0, y_front, z_top + 0.0020), 0.0018, "steel_black", sides=8)
            self.lathe((0, y_front, z_top + 0.0020), [
                (0.0016, 0.0), (0.0025, 0.0015), (0.0022, 0.0030), (0.0, 0.0036),
            ], "brass", WHITE, sides=8, axis=(0, 0, 1), caps="")
            return

        if style in ("post", "hood", "flip"):
            if style == "flip":
                # Modern flip-up tactical front sight tower with protective ears
                self.span(-0.0065, 0.0065, y_front - 0.0075, y_front + 0.0075, z_top, z_top + 0.0045, key, color)
                for sx in (-0.0055, 0.0055):
                    self.prism([(y_front - 0.0055, z_top + 0.004), (y_front + 0.0055, z_top + 0.004),
                                (y_front + 0.0030, z_top + height * 1.45), (y_front - 0.0035, z_top + height * 1.45)],
                               sx - 0.0015, sx + 0.0015, key, color)
                self.cyl((0, y_front, z_top + 0.004), (0, y_front, z_top + height * 1.32), 0.0014, "steel_worn", sides=6)
            else:
                self.span(-0.0020, 0.0020, y_front - 0.0055, y_front + 0.0040, z_top, z_top + height * 1.15, key, color)
                if style == "hood":
                    r_hood = 0.0068
                    zc = z_top + height * 0.65
                    hood_pts = []
                    for k in range(9):
                        ang = -0.25 + (math.pi + 0.5) * k / 8.0
                        hood_pts.append((r_hood * math.cos(ang), y_front, zc + r_hood * math.sin(ang)))
                    self.pipe(hood_pts, 0.0014, key, color, sides=6, caps=True)
        else:
            prof = [
                (y_front - 0.010, z_top),
                (y_front + 0.0035, z_top),
                (y_front + 0.0035, z_top + height),
                (y_front - 0.0022, z_top + height),
            ]
            self.prism(prof, -0.0016, 0.0016, key, color)
            self.cyl((0, y_front - 0.0030, z_top + height * 0.70),
                     (0, y_front + 0.0012, z_top + height * 0.70), 0.0011, "optic_red", WHITE, sides=6)

        if y_rear is not None:
            hw = width * 0.5
            gap = width * 0.17
            wing_prof = [
                (y_rear - 0.0075, z_top),
                (y_rear + 0.0048, z_top),
                (y_rear + 0.0025, z_top + height * 1.05),
                (y_rear - 0.0040, z_top + height * 1.05),
            ]
            for sx in (-1, 1):
                x0 = sx * gap if sx > 0 else -hw
                x1 = hw if sx > 0 else sx * gap
                self.prism(wing_prof, x0, x1, key, color)
                dx = sx * (gap + (hw - gap) * 0.5)
                self.span(dx - 0.0010, dx + 0.0010, y_rear - 0.0062, y_rear - 0.0050,
                          z_top + height * 0.52, z_top + height * 0.82, "sight_white")
            self.span(-hw, hw, y_rear - 0.0068, y_rear + 0.0045, z_top, z_top + height * 0.34, key, color)
            if style == "peep":
                self.span(-hw * 0.82, hw * 0.82, y_rear - 0.0038, y_rear + 0.0028,
                          z_top + height * 0.86, z_top + height * 1.15, key, color)

    def detailed_magazine(self, y_top, z_top, depth, width, length, rake_deg=8.0, curve=0.0,
                          segments=6, key="polymer_black", color=WHITE, base_key=None,
                          base_h=0.008, ribs=True):
        """Multi-segment contoured magazine with front/back chamfers, reinforcing ribs,
        and beveled floorplate. Returns (y_bot, z_bot) of floorplate bottom center."""
        bk = key if base_key is None else base_key
        rad = math.radians(rake_deg)
        hw = width * 0.5
        hd = depth * 0.5
        cx = hw * 0.24
        cy_c = min(hw * 0.30, hd * 0.22)
        stations = []
        pts_c = []
        for s in range(segments + 1):
            t = s / segments
            dz = -t * length
            dy = math.sin(rad) * t * length + curve * (t * t)
            cy = y_top + dy
            cz = z_top + dz
            pts_c.append((cy, cz))
            ring = [
                (-hw + cx, cy - hd,        cz),
                ( hw - cx, cy - hd,        cz),
                ( hw,      cy - hd + cy_c, cz),
                ( hw,      cy + hd - cy_c, cz),
                ( hw - cx, cy + hd,        cz),
                (-hw + cx, cy + hd,        cz),
                (-hw,      cy + hd - cy_c, cz),
                (-hw,      cy - hd + cy_c, cz),
            ]
            stations.append(ring)
        self.loft(stations, key, color, caps="se", flip=True)

        if ribs:
            for y_off in (-hd * 0.24, hd * 0.26):
                rib_s = []
                for cy, cz in pts_c:
                    rib_s.append([
                        (-hw - 0.0013, cy + y_off - 0.0038, cz),
                        ( hw + 0.0013, cy + y_off - 0.0038, cz),
                        ( hw + 0.0013, cy + y_off + 0.0038, cz),
                        (-hw - 0.0013, cy + y_off + 0.0038, cz),
                    ])
                self.loft(rib_s, key, mul(color, grey(0.90)), caps="se", flip=True)

        yb, zb = pts_c[-1]
        self.oct_loft([
            (yb - hd - 0.0035, zb - base_h, zb + 0.0015, hw + 0.0022, 0.28),
            (yb + hd + 0.0038, zb - base_h, zb + 0.0015, hw + 0.0022, 0.28),
        ], bk, mul(color, grey(0.86)))
        return (yb, zb - base_h)

    def detailed_bolt_handle(self, y, z, x_start=0.015, length=0.038, drop=0.018,
                             knob_r=0.0085, key="steel_bright", color=WHITE):
        """Swept bolt-action handle with collar, curved stem, and fluted teardrop knob."""
        p0 = (x_start - 0.002, y, z)
        p1 = (x_start + length * 0.35, y - 0.002, z - drop * 0.15)
        p2 = (x_start + length * 0.72, y - 0.006, z - drop * 0.50)
        p3 = (x_start + length, y - 0.011, z - drop)
        self.pipe([p0, p1, p2, p3], 0.0044, key, color, sides=8, caps=True)
        knob_prof = [
            (0.0,           -knob_r * 1.05),
            (knob_r * 0.62, -knob_r * 0.85),
            (knob_r * 0.98, -knob_r * 0.25),
            (knob_r * 1.02,  knob_r * 0.15),
            (knob_r * 0.76,  knob_r * 0.70),
            (0.0,            knob_r * 0.98),
        ]
        self.lathe(p3, knob_prof, key, color, sides=12, axis=(0.5, -0.2, -1.0), caps="")

    def pump_forend(self, y0, y1, z_tube, r_outer=0.022, grooves=7, key="wood_walnut",
                    color=WHITE, sides=16, tactical=False):
        """Rounded cylindrical shotgun pump forend with real 3D machined grip grooves."""
        length = y1 - y0
        r_in = r_outer * (0.88 if not tactical else 0.85)
        prof = [
            (r_outer * 0.68, 0.0),
            (r_outer * 0.96, 0.008),
            (r_outer,        0.016),
        ]
        g_start = 0.022
        g_end = length - 0.022
        pitch = (g_end - g_start) / max(1, grooves)
        for i in range(grooves):
            gy0 = g_start + i * pitch
            gy1 = gy0 + pitch * 0.44
            gy2 = gy0 + pitch * 0.62
            gy3 = gy0 + pitch * 0.95
            prof.append((r_outer, gy0))
            prof.append((r_in,    gy0 + pitch * 0.12))
            prof.append((r_in,    gy1))
            prof.append((r_outer, gy2))
            prof.append((r_outer, gy3))
        prof.extend([
            (r_outer,        length - 0.014),
            (r_outer * 0.96, length - 0.006),
            (r_outer * 0.68, length),
        ])
        self.lathe((0.0, y0, z_tube), prof, key, color, sides=sides, axis=(0, 1, 0), caps="bt")

    def recessed_lens(self, y_rim, z_center, r_outer, facing_y=1.0, depth=0.008, sides=18):
        """Concave dark multi-coated scope lens recessed cleanly inside a sunshade bezel."""
        r_glass = r_outer * 0.90
        self.lathe((0.0, y_rim, z_center), [
            (r_outer, 0.0),
            (r_glass, -facing_y * depth),
        ], "bore_dark", WHITE, sides=sides, axis=(0, 1, 0), caps="")
        self.lathe((0.0, y_rim - facing_y * depth, z_center), [
            (r_glass,        0.0),
            (r_glass * 0.62, -facing_y * 0.0022),
            (0.0,            -facing_y * 0.0034),
        ], "optic_lens", WHITE, sides=sides, axis=(0, 1, 0), caps="")
        self.lathe((0.0, y_rim - facing_y * (depth - 0.0008), z_center), [
            (r_glass * 0.98, 0.0),
            (r_glass * 0.80, -facing_y * 0.0010),
        ], "optic_lens_rim", WHITE, sides=sides, axis=(0, 1, 0), caps="")


# ============================================================ VERTEX COLOR + REALPILOT PIPELINE

def rp_wear(seed=1, grime=0.14):
    """Calibrated Round 4 linear RGB shader for realpilot texture-array layers.
    * Blued steel beveled edges brighten crisply into 0.45~0.55 worn steel highlights.
    * Matte black polymer stays deeply dark and matte with subtle stipple/handling variation.
    * Walnut stocks get rich warm reddish oiled wood grain depth.
    """
    def fn(point, normal, sem_key, tint):
        layer_key, base_rgb = SEMANTIC_MATS[sem_key]
        color = mul(base_rgb, tint)

        if layer_key == "steel":
            slanted = sum(1 for v in normal if abs(v) > 0.24) >= 2
            if slanted and sem_key != "brass":
                # Crisp worn metallic edge highlights (blued steel 0.22~0.29 -> 0.46~0.54 on bevels!)
                if sem_key == "steel_blued":
                    color = mix(color, (0.48, 0.50, 0.55), 0.82)
                elif sem_key == "steel_black":
                    color = mix(color, (0.34, 0.36, 0.40), 0.72)
                elif sem_key == "steel_park":
                    color = mix(color, (0.52, 0.54, 0.54), 0.72)
                elif sem_key == "steel_worn":
                    color = mul(color, grey(1.36))
                else:
                    color = mul(color, grey(1.12))
            n = 1.0 - grime * (vnoise(point.y * 18.0 + point.x * 24.0, point.z * 26.0, seed) - 0.44)
            color = mul(color, grey(n))
            if normal.z > 0.72 and sem_key != "brass":
                color = mul(color, (1.07, 1.09, 1.12))

        elif layer_key == "rust_metal":
            slanted = sum(1 for v in normal if abs(v) > 0.25) >= 2
            if slanted:
                color = mul(color, grey(1.32))
            n = 1.0 - 0.18 * (vnoise(point.y * 14.0, point.z * 18.0 + point.x * 20.0, seed + 5) - 0.45)
            color = mul(color, grey(n))

        elif layer_key in ("wood_furniture", "wood_furniture_r"):
            wave = math.sin(point.y * 11.0 + point.x * 22.0 + seed * 0.37) * 0.011
            z_g = point.z + wave
            g1 = vnoise(point.y * 5.5, z_g * 54.0 + point.x * 36.0, seed + 17)
            band = math.sin(z_g * 138.0 + g1 * 3.5) * 0.5 + 0.5
            grain_f = 1.0 + 0.28 * (band - 0.5)
            n = 1.0 - 0.14 * (vnoise(point.y * 8.0, point.z * 20.0 + point.x * 16.0, seed + 23) - 0.45)
            color = mul(color, (grain_f * n * 1.04, grain_f * n * 0.94, grain_f * n * 0.88))
            if sem_key == "grip_wood":
                chk = 0.80 + 0.30 * (0.5 + 0.5 * math.sin((point.y + point.z) * 460.0))
                color = mul(color, grey(chk))

        elif sem_key in ("grip_polymer", "grip_fde", "grip_rubber"):
            stipple = 0.86 + 0.22 * (0.5 + 0.5 * math.sin(point.z * 400.0 + point.y * 150.0))
            n = 1.0 - 0.08 * vnoise(point.y * 42.0, point.z * 48.0, seed + 11)
            color = mul(color, grey(stipple * n))

        elif sem_key == "polymer_black":
            slanted = sum(1 for v in normal if abs(v) > 0.28) >= 2
            if slanted:
                color = mul(color, grey(1.22))
            n = 1.0 - 0.10 * (vnoise(point.y * 24.0, point.z * 28.0 + point.x * 18.0, seed + 7) - 0.45)
            color = mul(color, grey(n))

        elif layer_key == "plastic":
            slanted = sum(1 for v in normal if abs(v) > 0.28) >= 2
            if slanted and sem_key not in ("optic_red", "sight_white"):
                color = mul(color, grey(1.14))
            n = 1.0 - 0.08 * (vnoise(point.y * 22.0, point.z * 26.0 + point.x * 16.0, seed + 7) - 0.45)
            if sem_key not in ("optic_red", "sight_white"):
                color = mul(color, grey(n))

        elif layer_key in ("cardboard", "enamel_aged"):
            slanted = sum(1 for v in normal if abs(v) > 0.30) >= 2
            if slanted:
                color = mix(color, (0.70, 0.60, 0.46), 0.18 if layer_key == "enamel_aged" else 0.10)
            n = 1.0 - 0.10 * (vnoise(point.x * 28.0 + point.y * 24.0, point.z * 28.0, seed + 9) - 0.45)
            color = mul(color, grey(n))

        if normal.z < -0.58 and sem_key not in ("optic_red", "sight_white", "light_lens", "bore_dark", "optic_lens", "optic_lens_rim"):
            color = mul(color, grey(0.78))
        return clamp3(color)
    return fn


def _build_rp_group(name, parts, color_fn, bevel=0.0, bevel_segments=1, smooth_angle=None):
    """Build one mesh group, preserve hardened normals on beveled parts, bake calibrated
    linear RGB into 'Col', and assign realpilot `rp_<layer_key>` material slots."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(parts.vertices, [], parts.faces)
    mesh.update()

    sem_keys = []
    for sk in parts.keys:
        if sk not in sem_keys:
            sem_keys.append(sk)
    tmp_mats = []
    for sk in sem_keys:
        m = bpy.data.materials.new(f"_sem_{sk}")
        mesh.materials.append(m)
        tmp_mats.append(m)

    mesh.uv_layers.new(name="UVMap")
    colors = mesh.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    for poly, sk, col in zip(mesh.polygons, parts.keys, parts.colors):
        poly.material_index = sem_keys.index(sk)
        for loop in poly.loop_indices:
            colors.data[loop].color = (*col, 1.0)

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)

    if bevel > 0.0:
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
    poly_layers = []
    for poly in mesh.polygons:
        sk = sem_keys[poly.material_index]
        layer_key, _ = SEMANTIC_MATS[sk]
        poly_layers.append(layer_key)
        for loop in poly.loop_indices:
            pt = mesh.vertices[mesh.loops[loop].vertex_index].co
            tint = tuple(colors.data[loop].color)[:3]
            colors.data[loop].color = (*color_fn(pt, poly.normal, sk, tint), 1.0)

    unique_layers = []
    for lk in poly_layers:
        if lk not in unique_layers:
            unique_layers.append(lk)
    mesh.materials.clear()
    for lk in unique_layers:
        mesh.materials.append(common.material(lk))
    for poly, lk in zip(mesh.polygons, poly_layers):
        poly.material_index = unique_layers.index(lk)

    for m in tmp_mats:
        if m.users == 0:
            bpy.data.materials.remove(m)

    mesh.color_attributes.active_color = mesh.color_attributes["Col"]
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("Col")
    return obj


def bake_ao_rp(obj, strength=0.66, distance=0.14, with_floor=False):
    """Deterministically bake Cycles CPU AO into vertex color 'Col' RGB."""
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


class RpGunPiece:
    """Multi-group high-detail realpilot firearm/attachment/ammo builder with socket registry."""

    def __init__(self, name, seed=1):
        self.name = name
        self.seed = seed
        self.groups = {}
        self.sockets = {}
        self.hard = self.group(bevel=0.0006, segments=1)
        self.fine = self.group(bevel=0.0011, segments=1)
        self.soft = self.group(bevel=0.0019, segments=1)
        self.chunk = self.group(bevel=0.0030, segments=2)
        self.round = self.group(smooth=52)

    def group(self, bevel=0.0, segments=1, smooth=None):
        key = (bevel, segments, smooth)
        if key not in self.groups:
            self.groups[key] = RpGunG()
        return self.groups[key]

    def set_socket(self, slot_letter, pos):
        """Register socket Empty position in Blender axes (x, y_muzzle, z_up)."""
        sname = SLOT_TO_SOCKET[slot_letter]
        self.sockets[sname] = tuple(float(v) for v in pos)

    def build(self, age=None, ao=0.66, ao_distance=0.14, with_floor=False, center_ground=False):
        if age is None:
            age = rp_wear(seed=self.seed)
        objects = []
        for (bevel, segments, smooth), parts in self.groups.items():
            if not parts.faces:
                continue
            objects.append(_build_rp_group(
                self.name, parts, age, bevel=bevel, bevel_segments=segments,
                smooth_angle=math.radians(smooth) if smooth is not None else None))
        if not objects:
            raise ValueError(f"{self.name}: no geometry built")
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
            bake_ao_rp(obj, strength=ao, distance=ao_distance, with_floor=with_floor)
        return obj


# ============================================================ SHARED SCULPTED STOCK & RIFLE SUB-BUILDERS

def _add_sculpted_wood_stock(p, y_wrist=-0.020, y_butt=-0.345, z_wrist=0.002, z_comb=0.026,
                             z_butt_top=0.015, z_butt_bot=-0.106, hw_wrist=0.0145, hw_butt=0.0215,
                             key="wood_walnut", color=WHITE, pad_key="rubber", monte_carlo=False,
                             y_join=0.032, z_join_bot=0.004, z_join_top=0.056):
    """Organically sculpted rounded wood/synthetic sporting stock:
    * Smooth egg/oval cross-sections (zero flat-board look, rounded edges everywhere!)
    * Distinct slender tapered grip wrist curving into a subtle semi-pistol grip swell
    * Clear sculpted cheek comb (and raised cheekpiece + left cheek swell when monte_carlo=True)
    * Contoured black rubber recoil pad with thin contrasting spacer (or curved brass buttplate)
    """
    y_pad_front = y_butt + 0.019
    y_heel = y_pad_front + (y_wrist - y_pad_front) * 0.16
    y_comb_back = y_pad_front + (y_wrist - y_pad_front) * 0.36
    y_comb_front = y_pad_front + (y_wrist - y_pad_front) * 0.64
    y_grip_swell = y_wrist - 0.038
    y_neck = y_wrist - 0.010

    comb_top = z_comb + (0.015 if monte_carlo else 0.003)
    heel_top = (z_butt_top + 0.003) if not monte_carlo else (z_butt_top + 0.005)
    cheek_x = 0.0042 if monte_carlo else 0.0018

    # Smooth 7-station rounded egg-section loft (narrower rounded comb on top, fuller belly below)
    stations = [
        (y_pad_front,  z_butt_bot,                      z_butt_top,              hw_butt * 1.00, hw_butt * 0.72),
        (y_heel,       z_butt_bot * 0.84 + z_wrist * 0.16, heel_top,             hw_butt * 0.98, hw_butt * 0.70),
        (y_comb_back,  z_butt_bot * 0.62 + z_wrist * 0.38, comb_top,             hw_butt * 0.94, hw_butt * 0.68),
        (y_comb_front, z_butt_bot * 0.38 + z_wrist * 0.62, comb_top - 0.003,     hw_butt * 0.84, hw_butt * 0.64),
        # Subtle semi-pistol grip swell dropping below the slender wrist
        (y_grip_swell, z_wrist - 0.044,                 z_wrist + 0.013,         hw_wrist * 1.04, hw_wrist * 0.82),
        # Slender sculpted neck/wrist (the hallmark of a real rifle/shotgun stock!)
        (y_neck,       z_wrist - 0.017,                 z_wrist + 0.022,         hw_wrist * 0.92, hw_wrist * 0.84),
        (y_join,       z_join_bot,                      z_join_top,              hw_wrist * 1.12, hw_wrist * 1.04),
    ]
    p.round.egg_loft(stations, key, color, subdiv=2, sides=14, cheek_swell_x=cheek_x)

    # Thin contrasting spacer + contoured rounded recoil pad / brass buttplate
    if pad_key == "rubber":
        p.round.egg_loft([
            (y_pad_front - 0.002, z_butt_bot + 0.001, z_butt_top - 0.001, hw_butt * 1.01, hw_butt * 0.73),
            (y_pad_front + 0.002, z_butt_bot + 0.001, z_butt_top - 0.001, hw_butt * 1.01, hw_butt * 0.73),
        ], "polymer_grey", WHITE, sides=14)
    p.round.egg_loft([
        (y_butt,              z_butt_bot + 0.004, z_butt_top - 0.004, hw_butt * 0.90, hw_butt * 0.66),
        (y_butt + 0.007,      z_butt_bot + 0.001, z_butt_top - 0.001, hw_butt * 1.03, hw_butt * 0.75),
        (y_pad_front - 0.001, z_butt_bot,         z_butt_top,         hw_butt * 1.02, hw_butt * 0.74),
    ], pad_key, WHITE, sides=14)

    # Rear sling swivel stud embedded cleanly into stock belly
    y_stud = y_butt + 0.058
    frac = max(0.0, min(1.0, (y_stud - y_pad_front) / max(1e-4, y_heel - y_pad_front)))
    z_bot_stud = z_butt_bot * (1.0 - frac) + (z_butt_bot * 0.84 + z_wrist * 0.16) * frac
    p.round.cyl((0.0, y_stud, z_bot_stud + 0.008), (0.0, y_stud, z_bot_stud - 0.005),
                0.0030, "steel_black", sides=8)


def _add_carbine_collapsible_stock(p, y_rec_back=-0.040, y_butt=-0.320, z_tube=0.052,
                                   key="polymer_black", accent_key="steel_black"):
    """Sculpted modern collapsible carbine stock on a visible cylindrical buffer tube
    with castle nut, rounded cheek-weld comb saddle, open latch window, slender lower strut,
    and contoured rubber buttpad (NO flat triangular board!)."""
    # Receiver endplate + castle nut + visible aluminum buffer tube
    p.soft.oct_loft([
        (y_rec_back - 0.006, z_tube - 0.020, z_tube + 0.020, 0.0175, 0.34),
        (y_rec_back + 0.002, z_tube - 0.020, z_tube + 0.020, 0.0175, 0.34),
    ], accent_key)
    p.round.cyl((0, y_rec_back - 0.018, z_tube), (0, y_rec_back - 0.005, z_tube), 0.0172, "steel_worn", sides=14)
    p.round.cyl((0, y_butt + 0.026, z_tube), (0, y_rec_back - 0.014, z_tube), 0.0142, "steel_blued", sides=16)

    # Sculpted rounded cheek-weld comb sleeve sliding over rear half of buffer tube
    y_collar = y_rec_back - 0.088
    p.round.egg_loft([
        (y_butt + 0.020, z_tube - 0.020, z_tube + 0.023, 0.0195, 0.0185),
        (y_butt + 0.095, z_tube - 0.018, z_tube + 0.022, 0.0205, 0.0180),
        (y_collar + 0.016, z_tube - 0.017, z_tube + 0.019, 0.0180, 0.0165),
        (y_collar,         z_tube - 0.016, z_tube + 0.017, 0.0168, 0.0158),
    ], key, WHITE, subdiv=2, sides=14)

    # Rear vertical butt frame connecting comb to lower toe (rounded edges)
    p.round.egg_loft([
        (y_butt + 0.018, z_tube - 0.114, z_tube + 0.022, 0.0185, 0.0175),
        (y_butt + 0.056, z_tube - 0.106, z_tube + 0.022, 0.0175, 0.0175),
    ], key, WHITE, sides=14)

    # Slender angled lower reinforcement strut forming an open skeletal triangle cutout
    p.round.pipe([
        (0.0, y_collar + 0.012, z_tube - 0.014),
        (0.0, y_collar - 0.022, z_tube - 0.038),
        (0.0, y_butt + 0.095,   z_tube - 0.084),
        (0.0, y_butt + 0.045,   z_tube - 0.104),
    ], 0.0088, key, WHITE, sides=10, caps=True)

    # Adjustment latch lever nestled inside the open cutout window
    p.fine.prism([
        (y_butt + 0.068, z_tube - 0.064),
        (y_collar - 0.018, z_tube - 0.028),
        (y_collar - 0.010, z_tube - 0.015),
        (y_butt + 0.072, z_tube - 0.044),
    ], -0.0082, 0.0082, "steel_worn")

    # Contoured thick ribbed black rubber buttpad
    p.round.egg_loft([
        (y_butt,         z_tube - 0.111, z_tube + 0.019, 0.0175, 0.0160),
        (y_butt + 0.008, z_tube - 0.115, z_tube + 0.022, 0.0200, 0.0185),
        (y_butt + 0.020, z_tube - 0.115, z_tube + 0.022, 0.0198, 0.0182),
    ], "rubber", WHITE, sides=14)


def _add_tactical_rifle_stock(p, y_rec_back=-0.032, y_butt=-0.325, z_top=0.056, z_butt_bot=-0.074,
                              key="polymer_black", adjustable_cheek=False, sling_cutout=True):
    """Sculpted modern polymer rifle/DMR/shotgun stock (replaces flat triangles!):
    slender tapered neck joining receiver, raised contoured cheek comb, curved underside
    hand-hook/bag-rider contour, and thick rounded rubber recoil buttpad."""
    y_pad = y_butt + 0.019
    y_heel = y_pad + (y_rec_back - y_pad) * 0.22
    y_mid = y_pad + (y_rec_back - y_pad) * 0.54
    y_neck = y_rec_back - 0.044

    # Slender neck + curved underside contour + smooth raised cheek comb
    stations = [
        (y_pad,      z_butt_bot,            z_top + 0.002,  0.0205, 0.0165),
        (y_heel,     z_butt_bot + 0.010,    z_top + 0.006,  0.0200, 0.0165),
        (y_mid,      z_butt_bot + 0.048,    z_top + 0.008,  0.0185, 0.0160),
        (y_neck,     z_top - 0.038,         z_top - 0.002,  0.0145, 0.0140),
        (y_rec_back, z_top - 0.042,         z_top + 0.006,  0.0175, 0.0168),
    ]
    p.round.egg_loft(stations, key, WHITE, subdiv=2, sides=14, cheek_swell_x=0.0025)

    # Recessed rear sling slot indentation for silhouette interest
    if sling_cutout:
        p.hard.span(-0.0205, 0.0205, y_pad + 0.028, y_pad + 0.068,
                    z_butt_bot + 0.024, z_butt_bot + 0.042, "bore_dark")

    # Optional elevated adjustable rubber cheek comb riser + side tension knob
    if adjustable_cheek:
        p.round.egg_loft([
            (y_heel + 0.010, z_top + 0.002, z_top + 0.020, 0.0195, 0.0175),
            (y_mid + 0.018,  z_top + 0.002, z_top + 0.020, 0.0190, 0.0170),
        ], "rubber", WHITE, sides=14)
        p.round.cyl((0.016, 0.5 * (y_heel + y_mid), z_top - 0.004),
                    (0.023, 0.5 * (y_heel + y_mid), z_top - 0.004), 0.0055, "steel_worn", sides=10)

    # Thick contoured ribbed rubber recoil buttpad
    p.round.egg_loft([
        (y_butt,       z_butt_bot + 0.004, z_top - 0.001, 0.0190, 0.0155),
        (y_butt + 0.008, z_butt_bot,       z_top + 0.002, 0.0212, 0.0172),
        (y_pad + 0.001,  z_butt_bot,       z_top + 0.002, 0.0210, 0.0170),
    ], "rubber", WHITE, sides=14)


def _add_thumbhole_stock(p, y_rec_back=0.010, y_butt=-0.355, z_top=0.046, z_butt_bot=-0.088,
                         key="wood_walnut"):
    """Organic sculpted rounded wooden thumbhole sniper stock (NO square bars!):
    curved upper comb beam, slender curved lower strut, sculpted thumbhole grip,
    padded dark leather cheek rest, and contoured rubber buttpad."""
    y_pad = y_butt + 0.019
    # Smooth curved upper comb strut
    p.round.egg_loft([
        (y_pad,             z_top - 0.028, z_top - 0.002, 0.0175, 0.0145),
        (0.5 * (y_pad + y_rec_back), z_top - 0.024, z_top + 0.006, 0.0165, 0.0140),
        (y_rec_back + 0.014, z_top - 0.032, z_top + 0.014, 0.0175, 0.0155),
    ], key, WHITE, subdiv=2, sides=14)
    # Smooth curved lower strut meeting bottom of wooden grip + sculpted rear thumbhole arch
    p.round.egg_loft([
        (y_pad,       z_butt_bot,        z_butt_bot + 0.028, 0.0180, 0.0160),
        (y_pad + 0.09, z_butt_bot + 0.005, z_butt_bot + 0.032, 0.0168, 0.0152),
        (y_pad + 0.18, z_butt_bot + 0.009, z_butt_bot + 0.030, 0.0155, 0.0145),
        (-0.022,      z_butt_bot + 0.014, z_butt_bot + 0.038, 0.0155, 0.0150),
    ], key, WHITE, subdiv=2, sides=14)
    # Contoured rounded rear butt body tapering organically into the thumbhole arch
    p.round.egg_loft([
        (y_pad - 0.002, z_butt_bot + 0.003, z_top - 0.003, 0.0182, 0.0150),
        (y_pad + 0.044, z_butt_bot + 0.006, z_top - 0.005, 0.0172, 0.0146),
        (y_pad + 0.072, z_butt_bot + 0.016, z_top - 0.014, 0.0155, 0.0138),
    ], key, WHITE, sides=14)
    # Sculpted rounded thumbhole grip connecting lower strut to receiver
    p.round.ergo_grip(y_top=-0.004, z_top=0.018, height=0.094, depth=0.040, width=0.027,
                      rake_deg=17.0, key="grip_wood", palm_swell=0.0030, beavertail=True, steps=8)
    # Padded dark leather cheek comb saddle
    p.round.egg_loft([
        (y_pad + 0.048, z_top - 0.001, z_top + 0.020, 0.0195, 0.0170),
        (y_pad + 0.175, z_top - 0.001, z_top + 0.020, 0.0190, 0.0165),
    ], "leather_wrap", WHITE, sides=14)
    # Contoured rubber buttpad
    p.round.egg_loft([
        (y_butt,        z_butt_bot + 0.004, z_top - 0.004, 0.0172, 0.0142),
        (y_butt + 0.008, z_butt_bot,        z_top - 0.001, 0.0192, 0.0160),
        (y_pad + 0.001,  z_butt_bot,        z_top - 0.001, 0.0190, 0.0158),
    ], "rubber", WHITE, sides=14)


def _add_ejection_port(p, y0, y1, z0, z1, x_face, key="steel_bright", dust_cover=False, forward_assist=False):
    """Recessed dark ejection opening + curved metallic bolt carrier + hinged dust cover,
    sculpted brass deflector, and optional forward assist plunger."""
    p.hard.span(x_face - 0.0015, x_face + 0.0014, y0, y1, z0, z1, "bore_dark")
    p.round.cyl((x_face - 0.0032, y0 + 0.004, 0.5 * (z0 + z1)),
                (x_face - 0.0032, y1 - 0.004, 0.5 * (z0 + z1)),
                (z1 - z0) * 0.44, key, grey(0.95), sides=12)
    if dust_cover:
        # Prominent hinged dust cover flap + hinge pin below ejection port
        p.fine.span(x_face - 0.0005, x_face + 0.0032, y0 - 0.002, y1 + 0.002,
                    z0 - 0.0068, z0 + 0.0010, "steel_black")
        p.round.cyl((x_face + 0.0024, y0 - 0.004, z0 - 0.0005),
                    (x_face + 0.0024, y1 + 0.004, z0 - 0.0005), 0.0014, "steel_worn", sides=8)
        p.fine.prism([(y0 - 0.019, z0 - 0.001), (y0 - 0.003, z0 - 0.001),
                      (y0 - 0.003, z1 - 0.002), (y0 - 0.014, z1 - 0.005)],
                     x_face - 0.001, x_face + 0.0072, "steel_blued")
    if forward_assist:
        p.round.cyl((x_face - 0.002, y0 - 0.022, z0 + 0.005),
                    (x_face + 0.009, y0 - 0.044, z0 + 0.002), 0.0046, "steel_black", sides=10)
        p.round.cyl((x_face + 0.008, y0 - 0.042, z0 + 0.002),
                    (x_face + 0.011, y0 - 0.048, z0 + 0.001), 0.0060, "steel_worn", sides=10)


def _add_charging_handle(p, y, z, x_face, length=0.022, key="steel_black"):
    """Sculpted side charging handle with tapered shaft and hooked grip tab."""
    p.round.cyl((x_face - 0.002, y, z), (x_face + length, y, z), 0.0040, key, WHITE, sides=10)
    p.fine.span(x_face + length * 0.58, x_face + length + 0.005, y - 0.0072, y + 0.0072,
                z - 0.0050, z + 0.0050, key, WHITE)


def _add_side_controls(p, y_sel, z_sel, x_face, y_magrel=None, z_magrel=None,
                       y_pins=None, key="steel_black"):
    """Sculpted fire selector lever, magazine release button, and takedown pins."""
    p.round.cyl((x_face - 0.001, y_sel, z_sel), (x_face + 0.0036, y_sel, z_sel), 0.0038, key, sides=10)
    p.fine.prism([(y_sel - 0.010, z_sel - 0.0026), (y_sel + 0.0055, z_sel - 0.0020),
                  (y_sel + 0.0055, z_sel + 0.0020), (y_sel - 0.010, z_sel + 0.0026)],
                 x_face - 0.0005, x_face + 0.0040, key)
    if y_magrel is not None:
        p.fine.span(x_face - 0.001, x_face + 0.0034, y_magrel - 0.0055, y_magrel + 0.0055,
                    z_magrel - 0.0042, z_magrel + 0.0042, key)
    if y_pins:
        for py, pz in y_pins:
            p.round.cyl((-x_face - 0.0012, py, pz), (x_face + 0.0012, py, pz), 0.0022, "steel_worn", sides=8)


def _add_vented_handguard(p, y0, y1, z0, z1, hw, slots=4, key="polymer_black",
                          rail_rib_key="steel_black", inner_barrel=True):
    """Octagonal/chamfered 3D ventilated free-float handguard showing recessed dark shroud
    and gas tube inside, with contrasting handguard vs barrel tone."""
    h = z1 - z0
    band_h = h * 0.27
    p.soft.oct_loft([
        (y0, z1 - band_h, z1, hw, 0.34),
        (y1, z1 - band_h, z1, hw, 0.34),
    ], key)
    p.soft.oct_loft([
        (y0, z0, z0 + band_h, hw, 0.34),
        (y1, z0, z0 + band_h, hw, 0.34),
    ], key)
    if inner_barrel:
        p.hard.span(-hw * 0.72, hw * 0.72, y0 + 0.004, y1 - 0.004,
                    z0 + band_h * 0.55, z1 - band_h * 0.55, "bore_dark")
        p.round.cyl((0.0, y0 + 0.002, z1 - band_h * 0.65),
                    (0.0, y1 - 0.002, z1 - band_h * 0.65), 0.0028, "steel_bright", sides=8)
    span_len = y1 - y0
    pitch = span_len / (slots + 1)
    pillar_w = max(0.010, pitch * 0.36)
    for i in range(slots + 1):
        py = y0 + i * pitch
        py0 = y0 if i == 0 else py - pillar_w * 0.5
        py1 = y1 if i == slots else py + pillar_w * 0.5
        p.soft.oct_loft([
            (py0, z0 + band_h * 0.45, z1 - band_h * 0.45, hw, 0.26),
            (py1, z0 + band_h * 0.45, z1 - band_h * 0.45, hw, 0.26),
        ], rail_rib_key)
    p.soft.oct_loft([
        (y1 - 0.011, z0 + band_h * 0.4, z1 - band_h * 0.4, hw * 1.01, 0.32),
        (y1,         z0 + band_h * 0.4, z1 - band_h * 0.4, hw * 1.01, 0.32),
    ], key)


def _add_magwell_collar(p, y0, y1, z0, z1, hw, key="steel_blued"):
    """Contoured angled magazine well housing with flared insertion funnel rim."""
    p.soft.oct_loft([
        (y0, z0, z1, hw, 0.28),
        (y1, z0 + 0.002, z1, hw, 0.28),
    ], key)
    p.fine.oct_loft([
        (y0 - 0.003, z0 - 0.003, z0 + 0.0055, hw + 0.0026, 0.32),
        (y1 + 0.003, z0 - 0.003, z0 + 0.0055, hw + 0.0026, 0.32),
    ], key, grey(0.92))


# ============================================================ 1. PISTOLS (5)
# §2 Lengths: 17~24 cm (gun_hx45_heavy up to 26 cm).
# §3 Rules:
#   * NO long rail on top of slide! Top slot (T) = small recessed optics cut plate at rear of slide.
#   * 1-finger trigger guard (~2.5 cm inner width).
#   * Grip raked ~18 deg back with sculpted beavertail tang.
#   * Slide : frame height ratio ~ 1 : 1.
#   * Short accessory rail (U) under front of frame dust cover only.

def build_pistol(spec):
    gid = spec["id"]
    p = RpGunPiece(gid, seed=spec["seed"])

    if gid == "gun_p9_compact":
        # Target length ~17.8 cm (range 17~24 cm)
        slide_y0, slide_y1 = -0.028, 0.118
        slide_w = 0.025
        frame_z0, frame_z1 = 0.008, 0.029   # 21 mm frame
        slide_z0, slide_z1 = 0.027, 0.049   # 22 mm slide (1:1 ratio!)
        barrel_z = 0.039
        yb, zb = p.round.ergo_grip(y_top=-0.008, z_top=0.015, height=0.084, depth=0.040,
                                   width=0.026, rake_deg=18.0, key="grip_polymer",
                                   panel_key="grip_rubber", finger_grooves=True, beavertail=True)
        # Matte dark polymer frame + dust cover
        p.soft.oct_loft([
            (-0.034, frame_z0 + 0.005, frame_z1, 0.0130, 0.34),
            ( 0.014, frame_z0,         frame_z1, 0.0132, 0.30),
            (slide_y1 - 0.008, frame_z0, frame_z1, 0.0124, 0.32),
            (slide_y1 - 0.002, frame_z0 + 0.003, frame_z1, 0.0115, 0.36),
        ], "polymer_black")
        optic_y0, optic_y1 = slide_y0 + 0.018, slide_y0 + 0.046
        p.soft.sculpted_slide(slide_y0, slide_y1, slide_z0, slide_z1, slide_w,
                              key="steel_blued", top_chamfer=0.0036, port_y0=0.026, port_y1=0.062,
                              chamber_key="steel_bright", rear_serr=5, front_serr=0,
                              optic_cut=(optic_y0, optic_y1))
        _add_side_controls(p, 0.016, 0.024, 0.0130, y_magrel=0.010, z_magrel=0.007,
                           y_pins=[(0.030, 0.019), (-0.012, 0.020)])
        muzzle_y = slide_y1 + 0.008
        p.round.detailed_barrel(0.012, muzzle_y, barrel_z, 0.0066, "steel_bright", sides=14)
        p.round.cyl((0, 0.065, 0.021), (0, slide_y1 + 0.001, 0.021), 0.0036, "steel_worn", sides=10)
        # Magazine floorplate
        mag_z_bot = zb - 0.006
        p.soft.oct_loft([
            (yb - 0.019, mag_z_bot, zb + 0.003, 0.0122, 0.34),
            (yb + 0.020, mag_z_bot, zb + 0.003, 0.0122, 0.34),
        ], "polymer_black")
        p.fine.compact_trigger_group(0.029, -0.001, inner_w=0.024, guard_drop=0.021,
                                     width=0.0108, frame_top_z=frame_z0 + 0.003,
                                     key="polymer_black", trig_key="steel_worn", front_hook=True)
        # Short under-frame accessory rail (U) — front dust cover only
        ur_y0, ur_y1 = 0.072, slide_y1 - 0.008
        p.hard.picatinny_rail(ur_y0, ur_y1, frame_z0, width=0.016, height=0.0034, teeth=2,
                              key="polymer_black", upside_down=True)
        p.fine.detailed_sights(slide_y0 + 0.008, slide_y1 - 0.009, slide_z1, height=0.0052, width=0.012)
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (optic_y0 + optic_y1), slide_z1 + 0.0005))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), frame_z0 - 0.0034))
        p.set_socket("G", (0.0, yb, mag_z_bot))

    elif gid == "gun_k17_service":
        # Target length ~20.4 cm (range 17~24 cm)
        slide_y0, slide_y1 = -0.030, 0.142
        slide_w = 0.027
        frame_z0, frame_z1 = 0.008, 0.030   # 22 mm frame
        slide_z0, slide_z1 = 0.028, 0.051   # 23 mm slide (~1:1)
        barrel_z = 0.041
        yb, zb = p.round.ergo_grip(y_top=-0.009, z_top=0.016, height=0.095, depth=0.043,
                                   width=0.028, rake_deg=18.5, key="grip_polymer",
                                   panel_key="grip_rubber", beavertail=True)
        p.soft.oct_loft([
            (-0.038, frame_z0 + 0.005, frame_z1, 0.0138, 0.32),
            ( 0.016, frame_z0,         frame_z1, 0.0140, 0.28),
            (slide_y1 - 0.009, frame_z0, frame_z1, 0.0134, 0.30),
            (slide_y1 - 0.002, frame_z0 + 0.003, frame_z1, 0.0124, 0.34),
        ], "polymer_black")
        optic_y0, optic_y1 = slide_y0 + 0.020, slide_y0 + 0.050
        p.soft.sculpted_slide(slide_y0, slide_y1, slide_z0, slide_z1, slide_w,
                              key="steel_park", top_chamfer=0.0034, port_y0=0.030, port_y1=0.070,
                              chamber_key="steel_blued", rear_serr=6, front_serr=3,
                              optic_cut=(optic_y0, optic_y1))
        _add_side_controls(p, 0.018, 0.025, 0.0138, y_magrel=0.011, z_magrel=0.008,
                           y_pins=[(0.032, 0.020), (-0.014, 0.021)])
        muzzle_y = slide_y1 + 0.009
        p.round.detailed_barrel(0.012, muzzle_y, barrel_z, 0.0070, "steel_blued", sides=14)
        p.round.cyl((0, 0.078, 0.021), (0, slide_y1 + 0.001, 0.021), 0.0040, "steel_worn", sides=10)
        mag_z_bot = zb - 0.007
        p.soft.oct_loft([
            (yb - 0.021, mag_z_bot, zb + 0.003, 0.0132, 0.34),
            (yb + 0.021, mag_z_bot, zb + 0.003, 0.0132, 0.34),
        ], "polymer_black")
        p.fine.compact_trigger_group(0.031, -0.001, inner_w=0.025, guard_drop=0.022,
                                     width=0.0114, frame_top_z=frame_z0 + 0.003,
                                     key="polymer_black", trig_key="steel_worn", front_hook=True)
        ur_y0, ur_y1 = 0.088, slide_y1 - 0.009
        p.hard.picatinny_rail(ur_y0, ur_y1, frame_z0, width=0.017, height=0.0036, teeth=3,
                              key="polymer_black", upside_down=True)
        p.fine.detailed_sights(slide_y0 + 0.008, slide_y1 - 0.009, slide_z1, height=0.0055, width=0.013)
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (optic_y0 + optic_y1), slide_z1 + 0.0005))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), frame_z0 - 0.0036))
        p.set_socket("G", (0.0, yb, mag_z_bot))

    elif gid == "gun_k45_military":
        # Target length ~21.6 cm (range 17~24 cm) — classic all-steel .45 with dark walnut grips
        slide_y0, slide_y1 = -0.030, 0.156
        slide_w = 0.025
        frame_z0, frame_z1 = 0.009, 0.031   # 22 mm steel frame
        slide_z0, slide_z1 = 0.029, 0.052   # 23 mm rounded-top blued slide (1:1!)
        barrel_z = 0.041
        yb, zb = p.round.ergo_grip(y_top=-0.010, z_top=0.016, height=0.098, depth=0.043,
                                   width=0.024, rake_deg=18.0, key="steel_park",
                                   panel_key="grip_wood", palm_swell=0.0030, beavertail=True)
        # Contrasting parkerized steel frame with graceful swept beavertail tang
        p.soft.oct_loft([
            (-0.046, frame_z0 + 0.009, frame_z1, 0.0120, 0.36),
            (-0.026, frame_z0 + 0.002, frame_z1, 0.0125, 0.30),
            ( 0.072, frame_z0,         frame_z1, 0.0125, 0.28),
            (slide_y1 - 0.010, frame_z0 + 0.001, frame_z1, 0.0120, 0.34),
            (slide_y1 - 0.004, frame_z0 + 0.004, frame_z1, 0.0112, 0.38),
        ], "steel_park")
        optic_y0, optic_y1 = slide_y0 + 0.020, slide_y0 + 0.050
        p.soft.sculpted_slide(slide_y0, slide_y1, slide_z0, slide_z1, slide_w,
                              key="steel_blued", top_chamfer=0.0052, port_y0=0.032, port_y1=0.074,
                              chamber_key="steel_bright", rear_serr=6, front_serr=0,
                              serr_tilt=0.0018, optic_cut=(optic_y0, optic_y1))
        # Sculpted external spur hammer
        p.fine.prism([(-0.028, 0.030), (-0.043, 0.044), (-0.039, 0.049), (-0.032, 0.048), (-0.022, 0.036)],
                     -0.0034, 0.0034, "steel_black")
        _add_side_controls(p, -0.018, 0.026, 0.0126, y_magrel=0.010, z_magrel=0.007,
                           y_pins=[(0.024, 0.021), (-0.014, 0.019)], key="steel_black")
        # Barrel bushing collar + crowned stainless .45 barrel
        p.round.cyl((0, slide_y1 - 0.004, barrel_z), (0, slide_y1 + 0.003, barrel_z), 0.0098, "steel_black", sides=14)
        muzzle_y = slide_y1 + 0.009
        p.round.detailed_barrel(0.016, muzzle_y, barrel_z, 0.0078, "steel_bright", sides=14)
        p.round.cyl((0, 0.088, 0.022), (0, slide_y1 - 0.002, 0.022), 0.0044, "steel_worn", sides=10)
        mag_z_bot = zb - 0.007
        p.soft.oct_loft([
            (yb - 0.020, mag_z_bot, zb + 0.003, 0.0118, 0.32),
            (yb + 0.020, mag_z_bot, zb + 0.003, 0.0118, 0.32),
        ], "steel_black")
        p.fine.compact_trigger_group(0.031, -0.001, inner_w=0.025, guard_drop=0.021,
                                     width=0.0110, frame_top_z=frame_z0 + 0.003,
                                     key="steel_park", trig_key="steel_bright", front_hook=False)
        ur_y0, ur_y1 = 0.098, slide_y1 - 0.012
        p.hard.picatinny_rail(ur_y0, ur_y1, frame_z0, width=0.016, height=0.0035, teeth=3,
                              key="steel_black", upside_down=True)
        p.fine.detailed_sights(slide_y0 + 0.008, slide_y1 - 0.009, slide_z1, height=0.0055, width=0.012)
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (optic_y0 + optic_y1), slide_z1 + 0.0005))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), frame_z0 - 0.0035))
        p.set_socket("G", (0.0, yb, mag_z_bot))

    elif gid == "gun_ds9_target":
        # Target length ~23.2 cm (range 17~24 cm) — long-slide competition 9mm (two-tone stainless/black)
        slide_y0, slide_y1 = -0.032, 0.158
        slide_w = 0.026
        frame_z0, frame_z1 = 0.009, 0.031   # 22 mm frame
        slide_z0, slide_z1 = 0.029, 0.053   # 24 mm slide (~1:1)
        barrel_z = 0.042
        yb, zb = p.round.ergo_grip(y_top=-0.010, z_top=0.016, height=0.099, depth=0.044,
                                   width=0.0275, rake_deg=18.0, key="grip_polymer",
                                   panel_key="grip_rubber", beavertail=True)
        # Flared competition magwell collar
        p.soft.oct_loft([
            (yb - 0.024, zb - 0.004, zb + 0.008, 0.0160, 0.34),
            (yb + 0.024, zb - 0.004, zb + 0.008, 0.0160, 0.34),
        ], "steel_worn")
        p.soft.oct_loft([
            (-0.046, frame_z0 + 0.007, frame_z1, 0.0132, 0.34),
            ( 0.018, frame_z0,         frame_z1, 0.0134, 0.28),
            (slide_y1 - 0.006, frame_z0, frame_z1, 0.0130, 0.30),
        ], "steel_black")
        optic_y0, optic_y1 = slide_y0 + 0.022, slide_y0 + 0.054
        p.soft.sculpted_slide(slide_y0, slide_y1, slide_z0, slide_z1, slide_w,
                              key="steel_bright", top_chamfer=0.0044, port_y0=0.036, port_y1=0.080,
                              chamber_key="steel_black", rear_serr=5, front_serr=4,
                              serr_tilt=0.0028, optic_cut=(optic_y0, optic_y1))
        _add_side_controls(p, 0.016, 0.026, 0.0134, y_magrel=0.010, z_magrel=0.008,
                           y_pins=[(0.030, 0.021), (-0.016, 0.020)], key="steel_worn")
        p.fine.prism([(-0.031, 0.030), (-0.045, 0.045), (-0.038, 0.050), (-0.026, 0.038)],
                     -0.0034, 0.0034, "steel_black")
        muzzle_y = slide_y1 + 0.010
        p.round.detailed_barrel(0.015, muzzle_y, barrel_z, 0.0072, "steel_blued", sides=14)
        p.round.cyl((0, 0.092, 0.021), (0, slide_y1, 0.021), 0.0044, "steel_worn", sides=10)
        mag_z_bot = zb - 0.011
        p.soft.oct_loft([
            (yb - 0.021, mag_z_bot, zb - 0.002, 0.0130, 0.32),
            (yb + 0.021, mag_z_bot, zb - 0.002, 0.0130, 0.32),
        ], "steel_black")
        p.fine.compact_trigger_group(0.032, -0.001, inner_w=0.025, guard_drop=0.022,
                                     width=0.0112, frame_top_z=frame_z0 + 0.003,
                                     key="steel_black", trig_key="steel_bright", front_hook=True)
        ur_y0, ur_y1 = 0.110, slide_y1 - 0.012
        p.hard.picatinny_rail(ur_y0, ur_y1, frame_z0, width=0.017, height=0.0036, teeth=3,
                              key="steel_black", upside_down=True)
        p.fine.detailed_sights(slide_y0 + 0.008, slide_y1 - 0.009, slide_z1, height=0.0068, width=0.013)
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (optic_y0 + optic_y1), slide_z1 + 0.0005))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), frame_z0 - 0.0036))
        p.set_socket("G", (0.0, yb, mag_z_bot))

    elif gid == "gun_hx45_heavy":
        # Target length ~25.0 cm (range 17~26 cm) — heavy tactical .45 (muted FDE frame + blued ported slide)
        slide_y0, slide_y1 = -0.034, 0.180
        slide_w = 0.031
        frame_z0, frame_z1 = 0.007, 0.033   # 26 mm heavy frame
        slide_z0, slide_z1 = 0.030, 0.059   # 29 mm heavy slide (~1.1:1)
        barrel_z = 0.046
        yb, zb = p.round.ergo_grip(y_top=-0.010, z_top=0.016, height=0.104, depth=0.048,
                                   width=0.031, rake_deg=17.5, key="grip_fde",
                                   panel_key="grip_rubber", finger_grooves=True, beavertail=True)
        p.soft.oct_loft([
            (-0.045, frame_z0 + 0.008, frame_z1, 0.0156, 0.34),
            ( 0.015, frame_z0,         frame_z1, 0.0158, 0.28),
            (slide_y1 - 0.004, frame_z0, frame_z1, 0.0152, 0.30),
            (slide_y1,         frame_z0 + 0.003, frame_z1, 0.0142, 0.34),
        ], "polymer_fde")
        optic_y0, optic_y1 = slide_y0 + 0.022, slide_y0 + 0.056
        p.soft.sculpted_slide(slide_y0, slide_y1, slide_z0, slide_z1, slide_w,
                              key="steel_blued", top_chamfer=0.0052, port_y0=0.034, port_y1=0.078,
                              chamber_key="steel_bright", rear_serr=5, front_serr=0,
                              serr_tilt=0.0022, optic_cut=(optic_y0, optic_y1))
        # Heavy front compensator ports
        for i in range(3):
            vy = slide_y1 - 0.034 + i * 0.0095
            p.hard.span(-slide_w * 0.515, slide_w * 0.515, vy, vy + 0.0044,
                        slide_z0 + 0.008, slide_z1 - 0.005, "bore_dark")
        _add_side_controls(p, 0.018, 0.026, 0.0158, y_magrel=0.012, z_magrel=0.008,
                           y_pins=[(0.034, 0.022), (-0.016, 0.022)], key="steel_black")
        p.fine.prism([(-0.033, 0.031), (-0.046, 0.049), (-0.039, 0.054), (-0.027, 0.040)],
                     -0.0038, 0.0038, "steel_black")
        p.round.detailed_barrel(0.020, slide_y1 + 0.002, barrel_z, 0.0090, "steel_black", sides=14)
        p.round.cyl((0, 0.105, 0.022), (0, slide_y1 - 0.002, 0.022), 0.0050, "steel_worn", sides=10)
        mag_z_bot = zb - 0.008
        p.soft.oct_loft([
            (yb - 0.023, mag_z_bot, zb + 0.003, 0.0145, 0.32),
            (yb + 0.023, mag_z_bot, zb + 0.003, 0.0145, 0.32),
        ], "steel_black")
        p.fine.compact_trigger_group(0.034, -0.001, inner_w=0.026, guard_drop=0.024,
                                     width=0.0126, frame_top_z=frame_z0 + 0.003,
                                     key="polymer_fde", trig_key="steel_black", front_hook=True)
        ur_y0, ur_y1 = 0.120, slide_y1 - 0.012
        p.hard.picatinny_rail(ur_y0, ur_y1, frame_z0, width=0.018, height=0.0040, teeth=4,
                              key="steel_black", upside_down=True)
        p.fine.detailed_sights(slide_y0 + 0.009, slide_y1 - 0.009, slide_z1, height=0.0065, width=0.014)
        p.set_socket("T", (0.0, 0.5 * (optic_y0 + optic_y1), slide_z1 + 0.0005))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), frame_z0 - 0.0040))
        p.set_socket("G", (0.0, yb, mag_z_bot))

    return p


# ============================================================ 2. REVOLVERS (4)
# §2 Lengths: Snub 15~19 cm, others 23~34 cm.
# §3 Rules:
#   * NO long top picatinny rail! Top slot (T) = short low-profile mount pad on barrel top only.
#   * Distinct slender top strap bridging above the cylinder.
#   * Sculpted ejector rod shroud under the barrel.
#   * Classic curved rounded wooden grip (or contoured rubber on R6 Service).

def build_revolver(spec):
    gid = spec["id"]
    p = RpGunPiece(gid, seed=spec["seed"])
    slots = spec["slots"]

    cfg = {
        "gun_r6_snub":       dict(blen=0.052, cyl_r=0.0185, chambers=6, metal="steel_blued",  cyl_mat="steel_worn",   grip="grip_wood",   grip_h=0.080, full_shroud=False, comp=False),
        "gun_r6_service":    dict(blen=0.108, cyl_r=0.0195, chambers=6, metal="steel_bright", cyl_mat="steel_bright", grip="grip_rubber", grip_h=0.094, full_shroud=True,  comp=False),
        "gun_r8_longbarrel": dict(blen=0.168, cyl_r=0.0215, chambers=8, metal="steel_blued",  cyl_mat="steel_worn",   grip="grip_wood",   grip_h=0.098, full_shroud=True,  comp=False),
        "gun_rx_hunter":     dict(blen=0.194, cyl_r=0.0220, chambers=6, metal="steel_park",   cyl_mat="steel_blued",  grip="grip_wood",   grip_h=0.102, full_shroud=True,  comp=True),
    }[gid]

    metal = cfg["metal"]
    cyl_mat = cfg["cyl_mat"]
    cyl_r = cfg["cyl_r"]
    cyl_y0, cyl_y1 = 0.020, 0.064
    cyl_z = 0.036
    barrel_z = cyl_z + cyl_r * 0.50
    barrel_y0 = cyl_y1 + 0.003
    barrel_y1 = barrel_y0 + cfg["blen"]

    # Classic contoured rounded wood/rubber revolver grip
    p.round.revolver_grip(y_top=-0.007, z_top=0.017, height=cfg["grip_h"], width=0.029,
                          rake_deg=25.0, key=cfg["grip"],
                          finger_grooves=(cfg["grip"] == "grip_rubber"), steps=10)

    # Contoured revolver frame with slender crisp top strap (6 mm thick!) above cylinder window
    strap_bot = cyl_z + cyl_r + 0.0022
    top_z_f = strap_bot + 0.0065
    bot_z_f = cyl_z - cyl_r - 0.0105
    frame_prof = [
        (-0.024, 0.005),
        (-0.025, 0.020),
        (-0.020, 0.038),
        (-0.011, top_z_f - 0.002),
        (0.004,  top_z_f),
        (barrel_y0 + 0.006, top_z_f),
        (barrel_y0 + 0.006, strap_bot),
        (cyl_y0 - 0.002,    strap_bot),
        (cyl_y0 - 0.002,    cyl_z - cyl_r - 0.0022),
        (barrel_y0 + 0.006, cyl_z - cyl_r - 0.0022),
        (barrel_y0 + 0.006, bot_z_f + 0.002),
        (0.012,  bot_z_f),
        (-0.010, -0.001),
    ]
    p.soft.prism(frame_prof, -0.0115, 0.0115, metal)

    # Rounded recoil shield boss behind cylinder
    p.round.cyl((0, cyl_y0 - 0.009, cyl_z), (0, cyl_y0 - 0.0018, cyl_z), cyl_r * 0.92, metal, sides=16)

    # Cylinder release thumb latch on left (-X) + frame sideplate pins
    p.fine.span(-0.0145, -0.0108, -0.006, 0.011, 0.032, 0.043, "steel_black")
    for py, pz in ((0.004, 0.014), (0.042, 0.011)):
        p.round.cyl((-0.0122, py, pz), (0.0122, py, pz), 0.0020, "steel_worn", sides=8)

    # Sculpted curved spur hammer
    p.fine.prism([(-0.009, 0.040), (-0.022, 0.053), (-0.029, 0.060), (-0.024, 0.065),
                  (-0.015, 0.060), (-0.003, 0.049)], -0.0036, 0.0036, "steel_black")

    # Fluted cylinder with recessed chambers & brass cartridge rims
    p.round.detailed_cylinder(cyl_y0, cyl_y1, cyl_z, cyl_r, chambers=cfg["chambers"], key=cyl_mat)

    # Barrel (cylindrical contoured steel barrel + top sight rib)
    b_r = 0.0080 if gid == "gun_r6_snub" else (0.0100 if gid == "gun_rx_hunter" else 0.0088)
    b_top = barrel_z + b_r + 0.0042
    muzzle_end = barrel_y1 + (0.009 if "M" in slots else 0.0)
    p.round.detailed_barrel(barrel_y0, muzzle_end, barrel_z, b_r, metal, sides=16)

    # Top barrel rib (sleek, matches topstrap height cleanly)
    p.soft.oct_loft([
        (barrel_y0, barrel_z + b_r * 0.45, b_top, b_r * 0.68, 0.34),
        (barrel_y1 - 0.003, barrel_z + b_r * 0.45, b_top, b_r * 0.62, 0.34),
    ], metal)

    # Sculpted under-barrel EJECTOR ROD SHROUD + visible ejector rod & knurled tip!
    ej_z = cyl_z
    ej_len = min(cfg["blen"] * 0.78, 0.088) if not cfg["full_shroud"] else (cfg["blen"] - 0.008)
    ej_end = barrel_y0 + ej_len
    shroud_y1 = (barrel_y0 + cfg["blen"] * 0.68) if not cfg["full_shroud"] else (barrel_y1 - 0.004)
    lug_z0 = ej_z - 0.0068 if cfg["full_shroud"] else (ej_z - 0.0058)
    # Rounded tubular underlug shroud housing the ejector rod beneath the barrel
    p.round.egg_loft([
        (barrel_y0,          lug_z0,         barrel_z, b_r * 0.90, b_r * 0.82),
        (shroud_y1 - 0.010,  lug_z0,         barrel_z, b_r * 0.86, b_r * 0.78),
        (shroud_y1,          lug_z0 + 0.004, barrel_z, b_r * 0.66, b_r * 0.74),
    ], metal, WHITE, sides=12)
    # Actual cylindrical ejector rod + knurled front locking tip nestled in shroud channel
    p.round.cyl((0, cyl_y0 - 0.004, ej_z), (0, ej_end, ej_z), 0.0038, "steel_black", sides=10)
    p.round.cyl((0, ej_end - 0.006, ej_z), (0, ej_end + 0.003, ej_z), 0.0048, "steel_worn", sides=10)

    # Vented barrel rib ports on service / longbarrel / hunter
    if gid in ("gun_r6_service", "gun_r8_longbarrel", "gun_rx_hunter"):
        vents = 2 if gid == "gun_r6_service" else 4
        span_v = (barrel_y1 - barrel_y0 - 0.028)
        for i in range(vents):
            vy0 = barrel_y0 + 0.014 + i * (span_v / vents)
            p.hard.span(-b_r * 0.72, b_r * 0.72, vy0, vy0 + span_v / vents * 0.54,
                        barrel_z + b_r - 0.001, b_top - 0.0020, "bore_dark")

    if cfg["comp"]:
        p.soft.oct_loft([
            (barrel_y1 - 0.030, lug_z0 + 0.002, b_top + 0.0015, 0.0108, 0.34),
            (barrel_y1,         lug_z0 + 0.002, b_top + 0.0015, 0.0108, 0.34),
        ], "steel_black")
        for i in range(2):
            py = barrel_y1 - 0.024 + i * 0.011
            p.hard.span(-0.0114, 0.0114, py, py + 0.0048, barrel_z - 0.004, barrel_z + 0.005, "bore_dark")

    # Compact 1-finger oval trigger guard (~2.5 cm inner width)
    p.fine.compact_trigger_group(0.032, -0.001, inner_w=0.025, guard_drop=0.022,
                                 width=0.0108, frame_top_z=cyl_z - cyl_r - 0.006,
                                 key=metal, trig_key="steel_black", front_hook=False)
    p.fine.detailed_sights(cyl_y0 - 0.010, barrel_y1 - 0.010, max(top_z_f, b_top), height=0.0060, width=0.011)

    if "M" in slots:
        p.set_socket("M", (0.0, muzzle_end, barrel_z))

    # Top slot (T): ONLY a sleek short low-profile mount base on top of the barrel rib (NO long rail!)
    if "T" in slots:
        pad_y0 = barrel_y0 + 0.012
        pad_y1 = min(barrel_y1 - 0.026, pad_y0 + 0.052)
        pad_z1 = b_top + 0.0036
        p.soft.oct_loft([
            (pad_y0, b_top - 0.001, pad_z1, 0.0092, 0.32),
            (pad_y1, b_top - 0.001, pad_z1, 0.0092, 0.32),
        ], "steel_black")
        # Two tiny mounting cross-grooves (clean low-profile optic pad)
        for gy in (pad_y0 + 0.014, pad_y1 - 0.014):
            p.hard.span(-0.0096, 0.0096, gy - 0.0022, gy + 0.0022, pad_z1 - 0.0016, pad_z1 + 0.0004, "bore_dark")
        p.set_socket("T", (0.0, 0.5 * (pad_y0 + pad_y1), pad_z1))

    # Under slot (U): compact mount pad underneath ejector rod shroud
    if "U" in slots:
        uy0 = barrel_y0 + 0.006
        uy1 = min(shroud_y1 - 0.005, uy0 + 0.040)
        p.hard.picatinny_rail(uy0, uy1, lug_z0, width=0.014, height=0.0036,
                              teeth=max(2, int((uy1 - uy0) / 0.013)), key="steel_black", upside_down=True)
        p.set_socket("U", (0.0, 0.5 * (uy0 + uy1), lug_z0 - 0.0036))

    return p


# ============================================================ 3. SMGs (4)
# §2 Lengths: 35~65 cm, gun_q9_machine_pistol 28~38 cm. (Stockless for S-slot SMGs!)
# §3 Rules:
#   * 9mm / .45 straight stick magazines.
#   * Charging handle, ejection port cover, front sight at front of handguard, angled finger-grooved grip.

def build_smg(spec):
    gid = spec["id"]
    p = RpGunPiece(gid, seed=spec["seed"])

    if gid == "gun_v9_compact":
        # Target length ~37.5 cm (range 35~65 cm, stockless due to S slot)
        rec_y0, rec_y1 = -0.058, 0.242
        rec_z0, rec_z1 = 0.012, 0.070
        barrel_z = 0.047
        yb, zb = p.round.ergo_grip(y_top=-0.006, z_top=0.017, height=0.094, depth=0.043,
                                   width=0.0285, rake_deg=17.0, key="grip_polymer",
                                   panel_key="grip_rubber", finger_grooves=True, beavertail=True)
        # Matte dark polymer lower vs blued steel upper
        p.soft.oct_loft([
            (rec_y0 + 0.004, rec_z0, 0.036, 0.0185, 0.26),
            (0.092,          rec_z0, 0.036, 0.0185, 0.26),
        ], "polymer_black")
        p.soft.oct_loft([
            (rec_y0, 0.034, rec_z1, 0.0198, 0.30),
            (rec_y1, 0.034, rec_z1, 0.0198, 0.30),
        ], "steel_blued")
        _add_vented_handguard(p, 0.090, rec_y1 - 0.004, rec_z0 - 0.004, 0.062, 0.0215,
                              slots=4, key="polymer_black", rail_rib_key="steel_black")
        # Rear folding stock hinge block
        stock_y = rec_y0 - 0.012
        p.soft.oct_loft([
            (stock_y, rec_z0 + 0.008, rec_z1 - 0.008, 0.016, 0.30),
            (rec_y0,  rec_z0 + 0.008, rec_z1 - 0.008, 0.016, 0.30),
        ], "steel_black")
        _add_ejection_port(p, 0.036, 0.090, 0.042, 0.059, 0.0198, "steel_bright", dust_cover=True)
        _add_charging_handle(p, 0.145, 0.057, 0.020, 0.020, "steel_worn")
        _add_side_controls(p, 0.016, 0.025, 0.0185, y_pins=[(0.078, 0.028), (-0.040, 0.028)])
        p.round.detailed_barrel(rec_y1 - 0.01, rec_y1 + 0.032, barrel_z, 0.0082, "steel_blued", sides=14)
        muzzle_y = p.round.detailed_muzzle(rec_y1 + 0.030, barrel_z, 0.0082, length=0.032, key="steel_black")
        # Straight 9mm stick magazine aligned cleanly with the 17 deg pistol grip axis
        my, mz = p.soft.detailed_magazine(yb, zb + 0.012, 0.029, 0.020, 0.088, rake_deg=-17.0, curve=0.0,
                                          segments=4, key="steel_blued", base_key="polymer_black", base_h=0.007, ribs=True)
        p.fine.compact_trigger_group(0.032, -0.001, inner_w=0.025, guard_drop=0.023,
                                     width=0.0120, frame_top_z=rec_z0 + 0.004,
                                     key="polymer_black", trig_key="steel_bright", front_hook=True)
        tr_y0, tr_y1 = rec_y0 + 0.024, rec_y1 - 0.026
        p.hard.picatinny_rail(tr_y0, tr_y1, rec_z1, width=0.020, height=0.0055, teeth=10, key="steel_black")
        ur_y0, ur_y1 = 0.105, rec_y1 - 0.014
        p.hard.picatinny_rail(ur_y0, ur_y1, rec_z0 - 0.004, width=0.020, height=0.0055, teeth=6, key="steel_black", upside_down=True)
        p.fine.detailed_sights(rec_y0 + 0.012, rec_y1 - 0.012, rec_z1, height=0.0095, width=0.014, style="flip")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), rec_z1 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), rec_z0 - 0.0095))
        p.set_socket("G", (0.0, my, mz))
        p.set_socket("S", (0.0, stock_y, 0.5 * (rec_z0 + rec_z1)))

    elif gid == "gun_t9_tactical":
        # Target length ~48.5 cm (range 35~65 cm, stockless due to S slot)
        rec_y0, rec_y1 = -0.065, 0.185
        hg_y1 = 0.358
        rec_z0, rec_z1 = 0.014, 0.072
        barrel_z = 0.048
        p.round.ergo_grip(y_top=-0.010, z_top=0.018, height=0.098, depth=0.043,
                          width=0.0285, rake_deg=18.5, key="grip_polymer",
                          panel_key="grip_rubber", finger_grooves=True, beavertail=True)
        # Matte dark polymer lower + contrasting dark slate/steel upper + blued handguard
        p.soft.oct_loft([
            (rec_y0 + 0.004, rec_z0, 0.039, 0.0185, 0.26),
            (rec_y1,         rec_z0, 0.039, 0.0185, 0.26),
        ], "polymer_black")
        p.soft.oct_loft([
            (rec_y0, 0.037, rec_z1, 0.0205, 0.30),
            (rec_y1, 0.037, rec_z1, 0.0205, 0.30),
        ], "steel_park")
        _add_magwell_collar(p, 0.088, 0.144, -0.024, rec_z0 + 0.006, 0.0170, "polymer_black")
        _add_vented_handguard(p, rec_y1 - 0.004, hg_y1, 0.023, 0.068, 0.021,
                              slots=4, key="polymer_black", rail_rib_key="steel_blued")
        stock_y = rec_y0 - 0.014
        p.soft.oct_loft([
            (stock_y, rec_z0 + 0.010, rec_z1 - 0.008, 0.0165, 0.30),
            (rec_y0,  rec_z0 + 0.010, rec_z1 - 0.008, 0.0165, 0.30),
        ], "steel_blued")
        _add_ejection_port(p, 0.065, 0.125, 0.042, 0.060, 0.0205, "steel_bright", dust_cover=True)
        _add_charging_handle(p, 0.222, 0.056, 0.021, 0.021, "steel_worn")
        _add_side_controls(p, 0.015, 0.028, 0.0185, y_magrel=0.095, z_magrel=0.010,
                           y_pins=[(-0.042, 0.030), (0.155, 0.030)])
        p.round.detailed_barrel(rec_y1, hg_y1 + 0.018, barrel_z, 0.0085, "steel_blued", sides=14)
        muzzle_y = p.round.detailed_muzzle(hg_y1 + 0.016, barrel_z, 0.0085, length=0.032, key="steel_black")
        # Straight 9mm stick magazine
        my, mz = p.soft.detailed_magazine(0.116, -0.022, 0.033, 0.020, 0.155, rake_deg=5.0, curve=0.0,
                                          segments=4, key="polymer_black", base_h=0.007, ribs=True)
        p.fine.compact_trigger_group(0.034, -0.001, inner_w=0.026, guard_drop=0.023,
                                     width=0.0122, frame_top_z=rec_z0 + 0.004,
                                     key="polymer_black", trig_key="steel_bright", front_hook=True)
        tr_y0, tr_y1 = rec_y0 + 0.024, hg_y1 - 0.026
        p.hard.picatinny_rail(tr_y0, tr_y1, rec_z1, width=0.020, height=0.0055, teeth=14, key="steel_black")
        ur_y0, ur_y1 = 0.210, hg_y1 - 0.020
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.023, width=0.020, height=0.0055, teeth=7, key="steel_black", upside_down=True)
        p.fine.detailed_sights(rec_y0 + 0.010, hg_y1 - 0.012, rec_z1, height=0.010, width=0.015, style="flip")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.085, rec_z1 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.023 - 0.0055))
        p.set_socket("G", (0.0, my, mz))
        p.set_socket("S", (0.0, stock_y, 0.5 * (rec_z0 + rec_z1)))

    elif gid == "gun_c45_smg":
        # Target length ~52.0 cm (range 35~65 cm, stockless due to S slot) — classic .45 tubular SMG
        rec_y0, rec_y1 = -0.072, 0.220
        hg_y1 = 0.358
        barrel_z = 0.052
        p.round.ergo_grip(y_top=-0.010, z_top=0.017, height=0.098, depth=0.043,
                          width=0.0285, rake_deg=17.5, key="grip_wood", palm_swell=0.0032,
                          finger_grooves=True, beavertail=True, steps=8)
        p.soft.oct_loft([
            (rec_y0 + 0.005, 0.010, 0.041, 0.0175, 0.28),
            (0.165,          0.010, 0.041, 0.0175, 0.28),
        ], "steel_black")
        p.round.cyl((0, rec_y0, barrel_z), (0, rec_y1, barrel_z), 0.0215, "steel_blued", sides=18)
        # Perforated barrel shroud
        p.round.cyl((0, rec_y1, barrel_z), (0, hg_y1, barrel_z), 0.0160, "steel_worn", sides=16)
        for i in range(4):
            vy = 0.240 + i * 0.025
            p.round.cyl((0, vy, barrel_z), (0, vy + 0.007, barrel_z), 0.0166, "bore_dark", sides=14)
        # Rounded dark walnut horizontal forend
        p.round.egg_loft([
            (0.175, 0.016, 0.046, 0.021, 0.019),
            (hg_y1 - 0.012, 0.018, 0.046, 0.019, 0.017),
        ], "wood_walnut", WHITE, subdiv=2, sides=12)
        _add_magwell_collar(p, 0.095, 0.155, -0.026, 0.016, 0.0180, "steel_black")
        # Straight .45 stick magazine
        my, mz = p.soft.detailed_magazine(0.125, -0.024, 0.040, 0.024, 0.162, rake_deg=2.0, curve=0.0,
                                          segments=4, key="steel_blued", base_key="steel_black", base_h=0.007, ribs=True)
        stock_y = rec_y0 - 0.016
        p.soft.oct_loft([
            (stock_y,        0.024, 0.068, 0.0175, 0.34),
            (rec_y0 + 0.002, 0.024, 0.068, 0.0175, 0.34),
        ], "steel_black")
        _add_ejection_port(p, 0.070, 0.135, 0.046, 0.063, 0.0212, "steel_bright", dust_cover=True)
        _add_charging_handle(p, 0.158, 0.056, 0.0215, 0.022, "steel_bright")
        _add_side_controls(p, 0.016, 0.025, 0.0175, y_magrel=0.095, z_magrel=0.006)
        p.round.detailed_barrel(hg_y1 - 0.01, hg_y1 + 0.042, barrel_z, 0.0096, "steel_blued", sides=14)
        muzzle_y = p.round.detailed_muzzle(hg_y1 + 0.040, barrel_z, 0.0096, length=0.034, style="slant", key="steel_black")
        p.fine.compact_trigger_group(0.034, -0.001, inner_w=0.025, guard_drop=0.022,
                                     width=0.0118, frame_top_z=0.014,
                                     key="steel_blued", trig_key="steel_bright", front_hook=False)
        tr_y0, tr_y1 = rec_y0 + 0.032, rec_y1 - 0.020
        p.soft.span(-0.0105, 0.0105, tr_y0, tr_y1, 0.068, 0.075, "steel_black")
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.075, width=0.020, height=0.0055, teeth=8, key="steel_black")
        ur_y0, ur_y1 = 0.205, hg_y1 - 0.024
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.017, width=0.020, height=0.0055, teeth=6, key="steel_black", upside_down=True)
        p.fine.detailed_sights(rec_y0 + 0.016, hg_y1 - 0.008, 0.068, height=0.011, width=0.015, style="hood")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), 0.075 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.017 - 0.0055))
        p.set_socket("G", (0.0, my, mz))
        p.set_socket("S", (0.0, stock_y, 0.046))

    elif gid == "gun_q9_machine_pistol":
        # Target length ~31.5 cm (range 28~38 cm)
        rec_y0, rec_y1 = -0.050, 0.202
        rec_z0, rec_z1 = 0.012, 0.064
        barrel_z = 0.044
        yb, zb = p.round.ergo_grip(y_top=-0.007, z_top=0.016, height=0.092, depth=0.042,
                                   width=0.0275, rake_deg=17.5, key="grip_polymer",
                                   panel_key="grip_rubber", finger_grooves=True, beavertail=True)
        p.soft.oct_loft([
            (rec_y0, rec_z0, 0.034, 0.0155, 0.28),
            (0.098,  rec_z0, 0.034, 0.0155, 0.28),
        ], "polymer_black")
        p.soft.oct_loft([
            (rec_y0, 0.032, rec_z1, 0.0165, 0.32),
            (0.100,  0.032, rec_z1, 0.0165, 0.32),
        ], "steel_blued")
        _add_vented_handguard(p, 0.098, rec_y1, rec_z0, rec_z1, 0.0165,
                              slots=3, key="steel_black", rail_rib_key="steel_worn")
        p.round.cyl((0, rec_y0 - 0.008, 0.038), (0, rec_y0, 0.038), 0.0068, "steel_black", sides=10)
        _add_ejection_port(p, 0.026, 0.074, 0.038, 0.056, 0.0165, "steel_bright", dust_cover=True)
        _add_charging_handle(p, 0.118, 0.052, 0.0165, 0.016, "steel_worn")
        _add_side_controls(p, 0.014, 0.024, 0.0155)
        p.round.detailed_barrel(rec_y1 - 0.01, rec_y1 + 0.030, barrel_z, 0.0076, "steel_blued", sides=14)
        muzzle_y = p.round.detailed_muzzle(rec_y1 + 0.028, barrel_z, 0.0076, length=0.030, key="steel_black")
        # Straight extended 9mm stick mag aligned cleanly with the 17.5 deg pistol grip axis
        my, mz = p.soft.detailed_magazine(yb, zb + 0.010, 0.030, 0.020, 0.105, rake_deg=-17.5, curve=0.0,
                                          segments=4, key="steel_blued", base_key="polymer_black", base_h=0.007, ribs=True)
        p.fine.compact_trigger_group(0.032, -0.001, inner_w=0.025, guard_drop=0.022,
                                     width=0.0114, frame_top_z=rec_z0 + 0.004,
                                     key="polymer_black", trig_key="steel_bright", front_hook=True)
        ur_y0, ur_y1 = 0.108, rec_y1 - 0.012
        p.hard.picatinny_rail(ur_y0, ur_y1, rec_z0, width=0.018, height=0.0048, teeth=5, key="steel_black", upside_down=True)
        p.fine.detailed_sights(rec_y0 + 0.010, rec_y1 - 0.012, rec_z1, height=0.0080, width=0.014, style="flip")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), rec_z0 - 0.0048))
        p.set_socket("G", (0.0, my, mz))

    return p


# ============================================================ 4. HUNTING RIFLES (5)
# §2 Lengths: 100~118 cm.
# §3 Rules: sculpted stocks with cheek comb, slender wrist, rounded edges, rubber pad / brass buttplate.

def build_hunting_rifle(spec):
    gid = spec["id"]
    p = RpGunPiece(gid, seed=spec["seed"])

    if gid == "gun_h7_bolt":
        # Target length ~108.5 cm (range 100~118 cm)
        barrel_z = 0.050
        _add_sculpted_wood_stock(p, y_wrist=-0.020, y_butt=-0.355, z_wrist=0.002, z_comb=0.025,
                                 z_butt_top=0.016, z_butt_bot=-0.106, hw_wrist=0.0145, hw_butt=0.0215,
                                 key="wood_walnut", pad_key="rubber", monte_carlo=True,
                                 y_join=0.028, z_join_bot=-0.014, z_join_top=0.035)
        # Rounded walnut forend + dark ebony forend tip cap
        p.round.egg_loft([
            (-0.010, -0.015, 0.034, 0.018, 0.017),
            ( 0.180, -0.014, 0.038, 0.020, 0.018),
            ( 0.410,  0.010, 0.044, 0.0155, 0.0145),
            ( 0.450,  0.022, 0.046, 0.0125, 0.0120),
        ], "wood_walnut", WHITE, subdiv=2, sides=14)
        p.round.egg_loft([
            (0.445, 0.020, 0.045, 0.0130, 0.0122),
            (0.464, 0.026, 0.046, 0.0110, 0.0105),
        ], "polymer_black", WHITE, sides=12)
        p.round.cyl((0, 0.025, barrel_z), (0, 0.215, barrel_z), 0.0172, "steel_blued", sides=16)
        p.round.cyl((0, 0.012, barrel_z), (0, 0.028, barrel_z), 0.0124, "steel_black", sides=14)
        _add_ejection_port(p, 0.085, 0.165, 0.046, 0.062, 0.0172, "steel_bright")
        p.round.detailed_bolt_handle(0.055, barrel_z, x_start=0.016, length=0.036, drop=0.022, key="steel_bright")
        p.soft.span(-0.011, 0.011, 0.090, 0.175, -0.016, -0.011, "steel_black")
        muzzle_y = 0.730
        p.round.detailed_barrel(0.210, muzzle_y, barrel_z, 0.0114, "steel_blued", r_end=0.0084, sides=16)
        p.fine.compact_trigger_group(0.040, -0.003, inner_w=0.025, guard_drop=0.022,
                                     width=0.0112, frame_top_z=-0.008,
                                     key="steel_black", trig_key="steel_bright", front_hook=False)
        tr_y0, tr_y1 = 0.045, 0.195
        p.hard.picatinny_rail(tr_y0, tr_y1, barrel_z + 0.0172, width=0.019, height=0.0055, teeth=8, key="steel_black")
        ur_y0, ur_y1 = 0.315, 0.395
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.008, width=0.018, height=0.0048, teeth=4, key="steel_black", upside_down=True)
        p.fine.detailed_sights(None, muzzle_y - 0.018, barrel_z + 0.0084, height=0.0085)
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), barrel_z + 0.0172 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.008 - 0.0048))

    elif gid == "gun_l9_lever":
        # Target length ~103.0 cm (range 100~118 cm) — lengthened cleanly from R3's 97cm
        barrel_z = 0.050
        _add_sculpted_wood_stock(p, y_wrist=-0.018, y_butt=-0.345, z_wrist=0.005, z_comb=0.022,
                                 z_butt_top=0.014, z_butt_bot=-0.100, hw_wrist=0.0140, hw_butt=0.0205,
                                 key="wood_dark", pad_key="brass",
                                 y_join=0.036, z_join_bot=0.005, z_join_top=0.054)
        p.soft.oct_loft([
            (0.022, 0.003, 0.062, 0.0158, 0.30),
            (0.185, 0.003, 0.062, 0.0158, 0.30),
        ], "steel_blued")
        p.fine.prism([(0.028, 0.051), (0.012, 0.064), (0.007, 0.069), (0.015, 0.073), (0.036, 0.057)],
                     -0.0036, 0.0036, "steel_black")
        p.fine.oct_loft([
            (0.105, 0.022, 0.038, 0.0174, 0.30),
            (0.148, 0.022, 0.038, 0.0174, 0.30),
        ], "brass")
        # Sweeping steel lever loop
        p.round.pipe([
            (0, 0.068, 0.004),
            (0, 0.070, -0.025),
            (0, 0.048, -0.033),
            (0, -0.044, -0.039),
            (0, -0.066, -0.024),
            (0, -0.060, -0.011),
            (0, -0.026, -0.005),
            (0, 0.020, 0.004),
        ], 0.0045, "steel_black", sides=10)
        p.fine.prism([(0.038, 0.005), (0.045, 0.005), (0.043, -0.014), (0.038, -0.015)],
                     -0.0028, 0.0028, "steel_bright")
        muzzle_y = 0.685
        p.round.detailed_barrel(0.180, muzzle_y, barrel_z, 0.0094, "steel_blued", sides=16)
        p.round.cyl((0, 0.180, barrel_z - 0.020), (0, muzzle_y - 0.025, barrel_z - 0.020), 0.0084, "steel_black", sides=12)
        p.round.egg_loft([
            (0.185, 0.015, 0.048, 0.0175, 0.0160),
            (0.435, 0.017, 0.047, 0.0155, 0.0145),
        ], "wood_dark", WHITE, subdiv=2, sides=12)
        for by in (0.415, 0.610):
            p.soft.oct_loft([
                (by,         0.018, 0.060, 0.0165, 0.34),
                (by + 0.014, 0.018, 0.060, 0.0165, 0.34),
            ], "steel_black")
        tr_y0, tr_y1 = 0.055, 0.172
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.062, width=0.018, height=0.0050, teeth=6, key="steel_black")
        ur_y0, ur_y1 = 0.295, 0.385
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.016, width=0.017, height=0.0045, teeth=4, key="steel_black", upside_down=True)
        p.fine.detailed_sights(0.225, muzzle_y - 0.018, barrel_z + 0.0094, height=0.0095, style="hood")
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), 0.062 + 0.0050))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.016 - 0.0045))

    elif gid == "gun_h30_semi":
        # Target length ~106.0 cm (range 100~118 cm)
        barrel_z = 0.050
        _add_sculpted_wood_stock(p, y_wrist=-0.020, y_butt=-0.350, z_wrist=0.003, z_comb=0.024,
                                 z_butt_top=0.015, z_butt_bot=-0.104, hw_wrist=0.0150, hw_butt=0.0215,
                                 key="wood_walnut", pad_key="rubber",
                                 y_join=0.032, z_join_bot=0.006, z_join_top=0.056)
        p.soft.oct_loft([
            (0.018, 0.006, 0.034, 0.0180, 0.28),
            (0.220, 0.006, 0.034, 0.0180, 0.28),
        ], "steel_black")
        p.soft.oct_loft([
            (0.018, 0.032, 0.069, 0.0190, 0.34),
            (0.220, 0.032, 0.069, 0.0190, 0.34),
        ], "steel_blued")
        _add_magwell_collar(p, 0.108, 0.180, -0.005, 0.012, 0.0160, "steel_black")
        _add_ejection_port(p, 0.095, 0.168, 0.044, 0.061, 0.0190, "steel_bright", dust_cover=True)
        _add_charging_handle(p, 0.135, 0.051, 0.0190, 0.020, "steel_worn")
        _add_side_controls(p, 0.058, 0.020, 0.0180, y_pins=[(0.040, 0.020), (0.195, 0.020)])
        p.round.egg_loft([
            (0.220, 0.012, 0.051, 0.0195, 0.0175),
            (0.460, 0.020, 0.049, 0.0155, 0.0145),
        ], "wood_walnut", WHITE, subdiv=2, sides=14)
        p.soft.oct_loft([
            (0.462, 0.032, 0.061, 0.0115, 0.30),
            (0.490, 0.032, 0.061, 0.0115, 0.30),
        ], "steel_black")
        muzzle_y = 0.710
        p.round.detailed_barrel(0.215, muzzle_y, barrel_z, 0.0104, "steel_blued", r_end=0.0086, sides=16)
        my, mz = p.soft.detailed_magazine(0.144, -0.003, 0.064, 0.023, 0.068, rake_deg=5.0, curve=0.007,
                                          segments=4, key="steel_black", base_h=0.007, ribs=True)
        p.fine.compact_trigger_group(0.042, -0.002, inner_w=0.025, guard_drop=0.022,
                                     width=0.0116, frame_top_z=0.010,
                                     key="steel_black", trig_key="steel_bright", front_hook=False)
        tr_y0, tr_y1 = 0.045, 0.205
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.069, width=0.019, height=0.0055, teeth=8, key="steel_black")
        ur_y0, ur_y1 = 0.325, 0.420
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.016, width=0.018, height=0.0050, teeth=5, key="steel_black", upside_down=True)
        p.fine.detailed_sights(None, muzzle_y - 0.018, barrel_z + 0.0086, height=0.0085)
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), 0.069 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.016 - 0.0050))
        p.set_socket("G", (0.0, my, mz))

    elif gid == "gun_hm_mountain":
        # Target length ~102.5 cm (range 100~118 cm) — lengthened cleanly from R3's 99cm
        barrel_z = 0.050
        _add_sculpted_wood_stock(p, y_wrist=-0.022, y_butt=-0.340, z_wrist=0.003, z_comb=0.025,
                                 z_butt_top=0.016, z_butt_bot=-0.098, hw_wrist=0.0140, hw_butt=0.0205,
                                 key="polymer_od", pad_key="rubber", monte_carlo=True,
                                 y_join=0.026, z_join_bot=-0.012, z_join_top=0.036)
        p.round.egg_loft([
            (-0.015, -0.014, 0.036, 0.0170, 0.0160),
            ( 0.185, -0.010, 0.040, 0.0182, 0.0170),
            ( 0.400,  0.016, 0.044, 0.0140, 0.0132),
        ], "polymer_od", WHITE, subdiv=2, sides=14)
        p.round.egg_loft([
            (0.235, 0.008, 0.036, 0.0178, 0.0168),
            (0.355, 0.014, 0.038, 0.0160, 0.0152),
        ], "grip_rubber", WHITE, sides=12)
        p.round.cyl((0, 0.022, barrel_z), (0, 0.205, barrel_z), 0.0168, "steel_bright", sides=16)
        p.round.cyl((0, 0.010, barrel_z), (0, 0.024, barrel_z), 0.0120, "steel_black", sides=12)
        _add_ejection_port(p, 0.082, 0.158, 0.046, 0.061, 0.0168, "steel_blued")
        p.round.detailed_bolt_handle(0.052, barrel_z, x_start=0.015, length=0.034, drop=0.020, key="steel_bright")
        muzzle_y = 0.685
        p.round.detailed_barrel(0.200, muzzle_y, barrel_z, 0.0102, "steel_bright", r_end=0.0076, sides=16)
        p.fine.compact_trigger_group(0.040, -0.003, inner_w=0.025, guard_drop=0.022,
                                     width=0.0110, frame_top_z=-0.006,
                                     key="steel_black", trig_key="steel_bright", front_hook=False)
        tr_y0, tr_y1 = 0.040, 0.188
        p.hard.picatinny_rail(tr_y0, tr_y1, barrel_z + 0.0168, width=0.019, height=0.0055, teeth=8, key="steel_black")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), barrel_z + 0.0168 + 0.0055))

    elif gid == "gun_c10_classic":
        # Target length ~114.0 cm (range 100~118 cm) — full-stock military bolt rifle
        barrel_z = 0.050
        _add_sculpted_wood_stock(p, y_wrist=-0.020, y_butt=-0.355, z_wrist=0.002, z_comb=0.021,
                                 z_butt_top=0.014, z_butt_bot=-0.106, hw_wrist=0.0150, hw_butt=0.0210,
                                 key="wood_light", pad_key="brass",
                                 y_join=0.025, z_join_bot=-0.015, z_join_top=0.038)
        p.round.egg_loft([
            (-0.015, -0.018, 0.038, 0.0195, 0.0185),
            ( 0.200, -0.014, 0.044, 0.0205, 0.0192),
            ( 0.480,  0.012, 0.046, 0.0165, 0.0155),
            ( 0.680,  0.024, 0.048, 0.0135, 0.0128),
        ], "wood_light", WHITE, subdiv=3, sides=14)
        p.round.egg_loft([
            (0.220, 0.044, 0.065, 0.0165, 0.0145),
            (0.580, 0.044, 0.061, 0.0138, 0.0125),
        ], "wood_light", WHITE, subdiv=2, sides=12)
        for by in (0.370, 0.565, 0.665):
            p.soft.oct_loft([
                (by,         0.018, 0.063, 0.0180, 0.34),
                (by + 0.015, 0.018, 0.063, 0.0180, 0.34),
            ], "steel_aged")
        p.round.cyl((0, 0.025, barrel_z), (0, 0.220, barrel_z), 0.0178, "steel_park", sides=16)
        p.round.cyl((0, 0.012, barrel_z), (0, 0.028, barrel_z), 0.0128, "steel_black", sides=12)
        p.round.detailed_bolt_handle(0.068, barrel_z, x_start=0.016, length=0.038, drop=0.006, key="steel_bright")
        muzzle_y = 0.785
        p.round.detailed_barrel(0.215, muzzle_y, barrel_z, 0.0098, "steel_blued", r_end=0.0080, sides=16)
        p.round.cyl((0, 0.660, 0.034), (0, 0.765, 0.034), 0.0028, "steel_worn", sides=8)
        p.fine.compact_trigger_group(0.042, -0.003, inner_w=0.025, guard_drop=0.022,
                                     width=0.0114, frame_top_z=-0.010,
                                     key="steel_blued", trig_key="steel_bright", front_hook=False)
        tr_y0, tr_y1 = 0.065, 0.195
        p.hard.picatinny_rail(tr_y0, tr_y1, barrel_z + 0.0178, width=0.019, height=0.0055, teeth=7, key="steel_black")
        ur_y0, ur_y1 = 0.415, 0.515
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.014, width=0.018, height=0.0048, teeth=5, key="steel_black", upside_down=True)
        p.fine.detailed_sights(0.240, muzzle_y - 0.020, barrel_z + 0.009, height=0.011, style="hood")
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), barrel_z + 0.0178 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.014 - 0.0048))

    return p


# ============================================================ 5. SNIPER RIFLES (4)
# §2 Lengths: 105~125 cm.
# §3 Rules: contoured precision stocks with cheek comb, slender wrist, rubber recoil pad.

def build_sniper_rifle(spec):
    gid = spec["id"]
    p = RpGunPiece(gid, seed=spec["seed"])

    if gid == "gun_s308_precision":
        # Target length ~116.5 cm (range 105~125 cm) — sculpted FDE precision chassis
        barrel_z = 0.056
        p.round.ergo_grip(y_top=-0.008, z_top=0.018, height=0.100, depth=0.043,
                          width=0.0285, rake_deg=14.0, key="grip_rubber",
                          finger_grooves=True, beavertail=True)
        # Sculpted precision FDE chassis stock (contoured tapered upper beam, angled lower bag-rider, cheek riser)
        p.round.egg_loft([
            (-0.342, 0.022, 0.052, 0.0165, 0.0155),
            (-0.180, 0.024, 0.052, 0.0155, 0.0148),
            (-0.022, 0.020, 0.050, 0.0160, 0.0150),
        ], "polymer_fde", WHITE, sides=12)
        p.round.pipe([
            (0.0, -0.026, -0.052),
            (0.0, -0.155, -0.058),
            (0.0, -0.322, -0.068),
        ], 0.0105, "polymer_fde", WHITE, sides=12, caps=True)
        p.round.egg_loft([
            (-0.342, -0.072, 0.052, 0.0175, 0.0165),
            (-0.305, -0.070, 0.052, 0.0165, 0.0158),
        ], "polymer_fde", WHITE, sides=12)
        # Contoured rubber buttpad + adjustable cheek comb saddle on twin steel posts
        p.round.egg_loft([
            (-0.362, -0.071, 0.050, 0.0175, 0.0160),
            (-0.354, -0.074, 0.052, 0.0195, 0.0178),
            (-0.341, -0.074, 0.052, 0.0192, 0.0175),
        ], "rubber", WHITE, sides=14)
        p.round.egg_loft([
            (-0.278, 0.056, 0.074, 0.0195, 0.0175),
            (-0.140, 0.056, 0.074, 0.0190, 0.0170),
        ], "rubber", WHITE, sides=14)
        for cy in (-0.250, -0.172):
            p.round.cyl((0, cy, 0.048), (0, cy, 0.059), 0.0050, "steel_bright", sides=10)
        # Chassis lower + contrasting blued steel heavy bolt-action receiver
        p.soft.oct_loft([(-0.025, 0.014, 0.042, 0.0190, 0.28), (0.235, 0.014, 0.042, 0.0190, 0.28)], "polymer_fde")
        p.soft.oct_loft([(-0.025, 0.040, 0.077, 0.0198, 0.34), (0.235, 0.040, 0.077, 0.0198, 0.34)], "steel_blued")
        _add_magwell_collar(p, 0.104, 0.184, 0.004, 0.018, 0.0175, "polymer_fde")
        _add_vented_handguard(p, 0.235, 0.560, 0.023, 0.076, 0.0208,
                              slots=5, key="polymer_fde", rail_rib_key="steel_black")
        _add_ejection_port(p, 0.090, 0.175, 0.048, 0.067, 0.0198, "steel_bright")
        p.round.detailed_bolt_handle(0.058, barrel_z, x_start=0.019, length=0.042, drop=0.020, knob_r=0.0095, key="steel_black")
        p.round.detailed_barrel(0.220, 0.766, barrel_z, 0.0132, "steel_blued", r_end=0.0118, sides=16)
        muzzle_y = p.round.detailed_muzzle(0.764, barrel_z, 0.0118, length=0.038, style="brake", key="steel_black")
        my, mz = p.soft.detailed_magazine(0.144, 0.006, 0.072, 0.025, 0.102, rake_deg=4.0, curve=0.008,
                                          segments=4, key="steel_black", base_h=0.007, ribs=True)
        p.fine.compact_trigger_group(0.036, -0.001, inner_w=0.026, guard_drop=0.024,
                                     width=0.0124, frame_top_z=0.016,
                                     key="steel_black", trig_key="steel_bright", front_hook=True)
        tr_y0, tr_y1 = 0.010, 0.545
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.077, width=0.020, height=0.0060, teeth=14, key="steel_black")
        ur_y0, ur_y1 = 0.390, 0.545
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.023, width=0.020, height=0.0055, teeth=7, key="steel_black", upside_down=True)
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.135, 0.077 + 0.0060))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.023 - 0.0055))
        p.set_socket("G", (0.0, my, mz))

    elif gid == "gun_s24_marksman":
        # Target length ~110.5 cm (range 105~125 cm) — sculpted OD tactical DMR stock (NO flat triangle!)
        barrel_z = 0.054
        p.round.ergo_grip(y_top=-0.008, z_top=0.018, height=0.098, depth=0.043,
                          width=0.0285, rake_deg=18.0, key="grip_polymer",
                          panel_key="grip_rubber", finger_grooves=True, beavertail=True)
        _add_tactical_rifle_stock(p, y_rec_back=-0.032, y_butt=-0.352, z_top=0.058, z_butt_bot=-0.072,
                                  key="polymer_od", adjustable_cheek=True, sling_cutout=True)
        # Contrasting blued lower vs lighter machined parkerized upper vs dark matte vented handguard
        p.soft.oct_loft([(-0.034, 0.014, 0.042, 0.0190, 0.28), (0.215, 0.014, 0.042, 0.0190, 0.28)], "steel_blued")
        p.soft.oct_loft([(-0.034, 0.040, 0.075, 0.0202, 0.32), (0.215, 0.040, 0.075, 0.0202, 0.32)], "steel_park")
        _add_magwell_collar(p, 0.095, 0.184, -0.015, 0.016, 0.0175, "steel_blued")
        _add_vented_handguard(p, 0.215, 0.518, 0.022, 0.074, 0.0220,
                              slots=5, key="polymer_black", rail_rib_key="steel_blued")
        p.soft.oct_loft([(0.520, 0.036, 0.070, 0.0125, 0.32), (0.552, 0.036, 0.070, 0.0125, 0.32)], "steel_black")
        p.round.detailed_barrel(0.210, 0.716, barrel_z, 0.0115, "steel_blued", r_end=0.0102, sides=16)
        muzzle_y = p.round.detailed_muzzle(0.714, barrel_z, 0.0102, length=0.038, style="birdcage", key="steel_black")
        _add_ejection_port(p, 0.085, 0.160, 0.044, 0.063, 0.0202, "steel_bright", dust_cover=True, forward_assist=True)
        _add_charging_handle(p, 0.030, 0.061, 0.0202, 0.019, "steel_worn")
        _add_side_controls(p, 0.016, 0.028, 0.0190, y_magrel=0.100, z_magrel=0.014,
                           y_pins=[(-0.018, 0.032), (0.182, 0.032)])
        my, mz = p.soft.detailed_magazine(0.140, -0.013, 0.070, 0.025, 0.130, rake_deg=4.0, curve=0.010,
                                          segments=4, key="steel_worn", base_key="polymer_black", base_h=0.007, ribs=True)
        p.fine.compact_trigger_group(0.034, -0.001, inner_w=0.026, guard_drop=0.023,
                                     width=0.0122, frame_top_z=0.016,
                                     key="steel_blued", trig_key="steel_bright", front_hook=True)
        tr_y0, tr_y1 = -0.015, 0.505
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.075, width=0.020, height=0.0060, teeth=14, key="steel_black")
        ur_y0, ur_y1 = 0.355, 0.495
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.022, width=0.020, height=0.0055, teeth=7, key="steel_black", upside_down=True)
        p.fine.detailed_sights(None, 0.502, 0.075, height=0.0095, style="flip")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.110, 0.075 + 0.0060))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.022 - 0.0055))
        p.set_socket("G", (0.0, my, mz))

    elif gid == "gun_dr_semi_sniper":
        # Target length ~120.5 cm (range 105~125 cm) — organic walnut thumbhole sniper rifle
        barrel_z = 0.052
        _add_thumbhole_stock(p, y_rec_back=0.010, y_butt=-0.355, z_top=0.044, z_butt_bot=-0.086,
                             key="wood_walnut")
        p.soft.oct_loft([(0.010, 0.012, 0.044, 0.0172, 0.28), (0.245, 0.012, 0.044, 0.0172, 0.28)], "steel_black")
        p.soft.oct_loft([(0.010, 0.042, 0.071, 0.0178, 0.34), (0.245, 0.042, 0.071, 0.0178, 0.34)], "steel_blued")
        _add_ejection_port(p, 0.095, 0.180, 0.044, 0.061, 0.0178, "steel_bright", dust_cover=True)
        _add_charging_handle(p, 0.138, 0.048, 0.0178, 0.022, "steel_worn")
        _add_side_controls(p, 0.060, 0.026, 0.0172)
        p.round.egg_loft([
            (0.245, 0.020, 0.067, 0.0182, 0.0168),
            (0.555, 0.026, 0.063, 0.0155, 0.0145),
        ], "wood_walnut", WHITE, subdiv=3, sides=14)
        for i in range(6):
            vy = 0.268 + i * 0.044
            p.hard.span(-0.0188, 0.0188, vy, vy + 0.022, 0.040, 0.053, "bore_dark")
        p.soft.oct_loft([(0.560, 0.042, 0.073, 0.0098, 0.32), (0.592, 0.042, 0.073, 0.0098, 0.32)], "steel_black")
        p.round.detailed_barrel(0.240, 0.810, barrel_z, 0.0098, "steel_blued", r_end=0.0084, sides=16)
        muzzle_y = p.round.detailed_muzzle(0.808, barrel_z, 0.0084, length=0.042, style="birdcage", key="steel_black")
        p.fine.detailed_sights(None, 0.795, barrel_z + 0.0084, height=0.015, style="hood")
        my, mz = p.soft.detailed_magazine(0.165, 0.012, 0.074, 0.024, 0.100, rake_deg=8.0, curve=0.012,
                                          segments=4, key="steel_blued", base_key="steel_black", base_h=0.007, ribs=True)
        p.fine.compact_trigger_group(0.042, -0.002, inner_w=0.025, guard_drop=0.022,
                                     width=0.0115, frame_top_z=0.014,
                                     key="steel_blued", trig_key="steel_bright", front_hook=False)
        tr_y0, tr_y1 = 0.030, 0.220
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.071, width=0.019, height=0.0055, teeth=9, key="steel_black")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), 0.071 + 0.0055))
        p.set_socket("G", (0.0, my, mz))

    elif gid == "gun_tl_longshot":
        # Target length ~123.0 cm (range 105~125 cm; fixed from R3's 125.1 cm!)
        barrel_z = 0.056
        # Sculpted tactical grey composite sniper stock (raised cheek comb, slender vertical-ish grip wrist, bag-rider belly)
        p.round.egg_loft([
            (-0.348, -0.102, 0.046, 0.0225, 0.0175),
            (-0.275, -0.095, 0.058, 0.0225, 0.0180),
            (-0.145, -0.058, 0.058, 0.0215, 0.0175),
            (-0.072, -0.052, 0.022, 0.0165, 0.0145),
            (-0.022, -0.028, 0.024, 0.0155, 0.0145),
            ( 0.035, -0.020, 0.042, 0.0215, 0.0195),
            ( 0.245, -0.016, 0.048, 0.0235, 0.0210),
            ( 0.535,  0.014, 0.049, 0.0205, 0.0185),
        ], "polymer_grey", WHITE, subdiv=2, sides=14, cheek_swell_x=0.0032)
        # Contoured black rubber buttpad + adjustable cheek pad
        p.round.egg_loft([
            (-0.368, -0.099, 0.043, 0.0205, 0.0160),
            (-0.360, -0.103, 0.046, 0.0232, 0.0182),
            (-0.347, -0.103, 0.046, 0.0230, 0.0180),
        ], "rubber", WHITE, sides=14)
        p.round.egg_loft([
            (-0.265, 0.055, 0.070, 0.0195, 0.0175),
            (-0.155, 0.055, 0.070, 0.0190, 0.0170),
        ], "rubber", WHITE, sides=14)
        p.round.egg_loft([
            (-0.068, -0.054, 0.024, 0.0180, 0.0160),
            (-0.016, -0.030, 0.025, 0.0172, 0.0155),
        ], "grip_rubber", WHITE, sides=12)
        # Heavy machined receiver + stainless bull barrel + tactical brake
        p.soft.oct_loft([(0.025, 0.034, 0.079, 0.0205, 0.34), (0.255, 0.034, 0.079, 0.0205, 0.34)], "steel_blued")
        _add_ejection_port(p, 0.095, 0.190, 0.050, 0.069, 0.0205, "steel_bright")
        p.round.detailed_bolt_handle(0.055, barrel_z, x_start=0.019, length=0.044, drop=0.020, knob_r=0.0098, key="steel_bright")
        p.round.detailed_barrel(0.245, 0.822, barrel_z, 0.0152, "steel_bright", r_end=0.0132, sides=18)
        muzzle_y = p.round.detailed_muzzle(0.820, barrel_z, 0.0132, length=0.042, style="brake", key="steel_black")
        p.fine.compact_trigger_group(0.040, -0.003, inner_w=0.026, guard_drop=0.023,
                                     width=0.0124, frame_top_z=-0.012,
                                     key="steel_black", trig_key="steel_bright", front_hook=False)
        tr_y0, tr_y1 = 0.035, 0.250
        p.soft.span(-0.0115, 0.0115, tr_y0, tr_y1, 0.077, 0.084, "steel_black")
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.084, width=0.020, height=0.0060, teeth=10, key="steel_black")
        ur_y0, ur_y1 = 0.380, 0.515
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.014, width=0.020, height=0.0055, teeth=7, key="steel_black", upside_down=True)
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), 0.084 + 0.0060))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.014 - 0.0055))

    return p


# ============================================================ 6. ASSAULT RIFLES (5)
# §2 Lengths: 85~100 cm, Bullpup 68~78 cm, gun_ars_short 50~65 cm.
# §3 Rules:
#   * NO flat-slab stocks! Sculpted comb, slender wrist/buffer tube, rubber recoil pad.
#   * 5.56 mag: gently curved 30-rd (~2.3 cm wide, ~18 cm tall); 7.62 (KR-62): stronger banana curve.
#   * Bullpup: magazine BEHIND pistol grip.
#   * Charging handle, ejection port cover, front sight at handguard front, angled finger-grooved grip.

def build_assault_rifle(spec):
    gid = spec["id"]
    p = RpGunPiece(gid, seed=spec["seed"])

    if gid == "gun_cr7_carbine":
        # Target length ~88.5 cm (range 85~100 cm) — modern 5.56 carbine
        barrel_z = 0.054
        p.round.ergo_grip(y_top=-0.008, z_top=0.018, height=0.098, depth=0.043,
                          width=0.0285, rake_deg=18.5, key="grip_polymer",
                          panel_key="grip_rubber", finger_grooves=True, beavertail=True)
        # Sculpted collapsible carbine stock on cylindrical buffer tube (NO flat triangle!)
        _add_carbine_collapsible_stock(p, y_rec_back=-0.040, y_butt=-0.320, z_tube=0.052,
                                       key="polymer_black", accent_key="steel_black")
        # Distinct contrast: blued lower vs slightly lighter machined parkerized upper vs matte dark handguard
        p.soft.oct_loft([(-0.040, 0.014, 0.042, 0.0182, 0.28), (0.192, 0.014, 0.042, 0.0182, 0.28)], "steel_blued")
        p.soft.oct_loft([(-0.040, 0.040, 0.076, 0.0198, 0.34), (0.192, 0.040, 0.076, 0.0198, 0.34)], "steel_park")
        _add_magwell_collar(p, 0.090, 0.172, -0.015, 0.016, 0.0172, "steel_blued")
        _add_vented_handguard(p, 0.192, 0.432, 0.024, 0.073, 0.0205,
                              slots=4, key="polymer_black", rail_rib_key="steel_black")
        # Front A-frame gas block + front sight post at front of handguard
        p.soft.prism([(0.436, 0.040), (0.468, 0.040), (0.458, 0.092), (0.444, 0.092)], -0.0064, 0.0064, "steel_black")
        p.round.detailed_barrel(0.185, 0.528, barrel_z, 0.0094, "steel_blued", sides=16)
        muzzle_y = p.round.detailed_muzzle(0.526, barrel_z, 0.0094, length=0.039, style="birdcage", key="steel_black")
        _add_ejection_port(p, 0.062, 0.132, 0.044, 0.062, 0.0198, "steel_bright", dust_cover=True, forward_assist=True)
        _add_side_controls(p, 0.012, 0.026, 0.0182, y_magrel=0.105, z_magrel=0.012,
                           y_pins=[(-0.024, 0.032), (0.168, 0.032)])
        # Rear T-charging handle + visible side latch
        p.fine.span(-0.017, 0.017, -0.056, -0.038, 0.062, 0.071, "steel_black")
        _add_charging_handle(p, -0.046, 0.066, 0.017, 0.010, "steel_worn")
        # 30-rd gently curved 5.56 magazine (~2.3 cm wide, ~18 cm tall total, ~15.5 cm exposed below magwell)
        my, mz = p.soft.detailed_magazine(0.131, 0.010, 0.060, 0.023, 0.174, rake_deg=6.0, curve=0.024,
                                          segments=6, key="polymer_black", base_key="steel_black", base_h=0.006, ribs=True)
        p.fine.compact_trigger_group(0.034, -0.001, inner_w=0.026, guard_drop=0.023,
                                     width=0.0122, frame_top_z=0.016,
                                     key="steel_blued", trig_key="steel_bright", front_hook=True)
        tr_y0, tr_y1 = -0.025, 0.422
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.076, width=0.020, height=0.0055, teeth=14, key="steel_black")
        ur_y0, ur_y1 = 0.255, 0.412
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.024, width=0.020, height=0.0055, teeth=7, key="steel_black", upside_down=True)
        p.fine.detailed_sights(-0.018, 0.416, 0.076, height=0.0095, width=0.014, style="flip")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.088, 0.076 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.024 - 0.0055))
        p.set_socket("G", (0.0, my, mz))

    elif gid == "gun_kr5_rifle":
        # Target length ~92.5 cm (range 85~100 cm) — classic walnut-furniture 5.56 rifle
        barrel_z = 0.050
        p.round.ergo_grip(y_top=-0.008, z_top=0.017, height=0.096, depth=0.041,
                          width=0.0275, rake_deg=18.5, key="grip_wood", palm_swell=0.0030,
                          finger_grooves=True, beavertail=True)
        # Sculpted dark reddish walnut rifle stock (comb, slender wrist, rounded edges, rubber pad)
        _add_sculpted_wood_stock(p, y_wrist=-0.032, y_butt=-0.320, z_wrist=0.016, z_comb=0.040,
                                 z_butt_top=0.028, z_butt_bot=-0.076, hw_wrist=0.0145, hw_butt=0.0200,
                                 key="wood_light", pad_key="rubber",
                                 y_join=-0.018, z_join_bot=0.014, z_join_top=0.060)
        # Stamped blued steel receiver vs slightly lighter gunmetal ribbed dust cover
        p.soft.oct_loft([(-0.032, 0.012, 0.053, 0.0178, 0.26), (0.215, 0.012, 0.053, 0.0178, 0.26)], "steel_blued")
        p.soft.oct_loft([(-0.030, 0.051, 0.075, 0.0168, 0.40), (0.195, 0.051, 0.075, 0.0168, 0.40)], "steel_park")
        _add_magwell_collar(p, 0.110, 0.184, 0.004, 0.016, 0.0158, "steel_black")
        _add_ejection_port(p, 0.085, 0.165, 0.044, 0.061, 0.0178, "steel_bright", dust_cover=True)
        _add_charging_handle(p, 0.142, 0.049, 0.0178, 0.024, "steel_worn")
        _add_side_controls(p, 0.054, 0.030, 0.0178, y_pins=[(0.020, 0.028), (0.190, 0.028)])
        # Rounded warm chestnut/walnut lower & upper handguards
        p.round.egg_loft([
            (0.215, 0.020, 0.052, 0.0188, 0.0175),
            (0.390, 0.024, 0.052, 0.0168, 0.0158),
        ], "wood_light", WHITE, subdiv=2, sides=14)
        p.round.egg_loft([
            (0.235, 0.054, 0.076, 0.0145, 0.0130),
            (0.380, 0.054, 0.074, 0.0135, 0.0122),
        ], "wood_light", WHITE, subdiv=2, sides=12)
        p.round.cyl((0, 0.375, 0.066), (0, 0.448, 0.066), 0.0072, "steel_black", sides=12)
        p.soft.prism([(0.435, 0.042), (0.466, 0.042), (0.450, 0.074), (0.430, 0.074)], -0.0078, 0.0078, "steel_black")
        p.round.detailed_barrel(0.210, 0.568, barrel_z, 0.0092, "steel_blued", sides=16)
        muzzle_y = p.round.detailed_muzzle(0.566, barrel_z, 0.0092, length=0.038, style="slant", key="steel_black")
        # Front sight tower at handguard/muzzle front
        p.fine.detailed_sights(0.210, 0.548, barrel_z + 0.009, height=0.016, style="hood")
        # 30-rd gently curved 5.56 mag (~2.3 cm wide, ~18 cm tall)
        my, mz = p.soft.detailed_magazine(0.146, 0.012, 0.060, 0.023, 0.174, rake_deg=7.5, curve=0.026,
                                          segments=6, key="polymer_fde", color=grey(0.88), base_key="steel_black", base_h=0.006, ribs=True)
        p.fine.compact_trigger_group(0.038, -0.001, inner_w=0.025, guard_drop=0.022,
                                     width=0.0118, frame_top_z=0.014,
                                     key="steel_blued", trig_key="steel_bright", front_hook=False)
        tr_y0, tr_y1 = -0.010, 0.175
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.075, width=0.019, height=0.0055, teeth=9, key="steel_black")
        ur_y0, ur_y1 = 0.250, 0.370
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.021, width=0.019, height=0.0055, teeth=6, key="steel_black", upside_down=True)
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), 0.075 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.021 - 0.0055))
        p.set_socket("G", (0.0, my, mz))

    elif gid == "gun_bp3_bullpup":
        # Target length ~74.5 cm (range 68~78 cm) — sculpted OD green bullpup, mag BEHIND grip!
        barrel_z = 0.056
        # Sculpted rounded-contour bullpup chassis (NO blocky flat rectangle!)
        p.round.egg_loft([
            (-0.285, -0.060, 0.082, 0.0220, 0.0185),
            (-0.200, -0.056, 0.084, 0.0225, 0.0190),
            (-0.085, -0.038, 0.084, 0.0215, 0.0185),
            (-0.032,  0.018, 0.084, 0.0205, 0.0185),
            ( 0.075,  0.022, 0.082, 0.0205, 0.0185),
        ], "polymer_od", WHITE, subdiv=2, sides=14)
        # Contrasting matte dark polymer vented front handguard
        _add_vented_handguard(p, 0.072, 0.275, 0.024, 0.080, 0.0205,
                              slots=3, key="polymer_black", rail_rib_key="steel_black")
        # Rounded rubber cheek rest comb + contoured rubber buttpad
        p.round.egg_loft([
            (-0.268, 0.072, 0.090, 0.0210, 0.0185),
            (-0.105, 0.072, 0.090, 0.0205, 0.0180),
        ], "rubber", WHITE, sides=14)
        p.round.egg_loft([
            (-0.305, -0.060, 0.080, 0.0205, 0.0175),
            (-0.296, -0.064, 0.084, 0.0230, 0.0192),
            (-0.284, -0.064, 0.084, 0.0228, 0.0190),
        ], "rubber", WHITE, sides=14)
        # Ergonomic 18 deg finger-grooved matte black pistol grip
        p.round.ergo_grip(y_top=-0.006, z_top=0.020, height=0.096, depth=0.043,
                          width=0.028, rake_deg=18.0, key="grip_polymer", panel_key="grip_rubber",
                          finger_grooves=True, beavertail=True)
        # Compact trigger guard + forward handguard bow
        p.fine.compact_trigger_group(0.032, -0.001, inner_w=0.026, guard_drop=0.024,
                                     width=0.0124, frame_top_z=0.020,
                                     key="polymer_od", trig_key="steel_bright", front_hook=True)
        # Magazine well BEHIND the pistol grip + 30-rd gently curved 5.56 mag (~2.3 cm wide, ~18 cm tall)
        _add_magwell_collar(p, -0.194, -0.120, -0.054, -0.032, 0.0175, "polymer_black")
        my, mz = p.soft.detailed_magazine(-0.157, -0.032, 0.060, 0.023, 0.174, rake_deg=7.0, curve=0.024,
                                          segments=6, key="polymer_black", base_key="steel_black", base_h=0.006, ribs=True)
        _add_ejection_port(p, -0.215, -0.145, 0.046, 0.064, 0.0218, "steel_bright", dust_cover=True)
        _add_charging_handle(p, 0.165, 0.066, 0.0210, 0.020, "steel_worn")
        _add_side_controls(p, 0.014, 0.032, 0.0210)
        # Elevated top optic rail + front flip-up sight at handguard front
        tr_y0, tr_y1 = -0.075, 0.258
        p.soft.oct_loft([(tr_y0, 0.082, 0.096, 0.0135, 0.32), (tr_y1, 0.082, 0.096, 0.0135, 0.32)], "steel_black")
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.096, width=0.020, height=0.0055, teeth=14, key="steel_black")
        ur_y0, ur_y1 = 0.115, 0.255
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.024, width=0.020, height=0.0055, teeth=6, key="steel_black", upside_down=True)
        p.fine.detailed_sights(-0.065, 0.250, 0.096, height=0.0095, width=0.014, style="flip")
        p.round.detailed_barrel(0.240, 0.402, barrel_z, 0.0094, "steel_blued", sides=16)
        muzzle_y = p.round.detailed_muzzle(0.400, barrel_z, 0.0094, length=0.038, style="birdcage", key="steel_black")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.088, 0.096 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.024 - 0.0055))
        p.set_socket("G", (0.0, my, mz))

    elif gid == "gun_ars_short":
        # Target length ~56.5 cm (range 50~65 cm, stockless due to S slot!) — muted FDE CQB 5.56 carbine
        barrel_z = 0.054
        p.round.ergo_grip(y_top=-0.008, z_top=0.018, height=0.098, depth=0.043,
                          width=0.0285, rake_deg=18.0, key="grip_polymer",
                          panel_key="grip_rubber", finger_grooves=True, beavertail=True)
        # Contrasting muted FDE lower/upper vs matte dark polymer handguard & blued barrel
        p.soft.oct_loft([(-0.052, 0.014, 0.044, 0.0185, 0.28), (0.192, 0.014, 0.044, 0.0185, 0.28)], "polymer_fde", grey(0.86))
        p.soft.oct_loft([(-0.052, 0.042, 0.077, 0.0200, 0.34), (0.192, 0.042, 0.077, 0.0200, 0.34)], "polymer_fde")
        _add_magwell_collar(p, 0.090, 0.172, -0.015, 0.016, 0.0172, "polymer_fde")
        stock_y = -0.068
        p.soft.oct_loft([(stock_y, 0.022, 0.071, 0.0175, 0.32), (-0.052, 0.022, 0.071, 0.0175, 0.32)], "steel_black")
        _add_vented_handguard(p, 0.192, 0.382, 0.024, 0.075, 0.0210,
                              slots=4, key="polymer_black", rail_rib_key="steel_blued")
        _add_ejection_port(p, 0.062, 0.132, 0.044, 0.063, 0.0200, "steel_bright", dust_cover=True)
        _add_charging_handle(p, 0.158, 0.063, 0.0205, 0.020, "steel_black")
        _add_side_controls(p, 0.012, 0.028, 0.0185, y_magrel=0.105, z_magrel=0.012,
                           y_pins=[(-0.032, 0.032), (0.168, 0.032)])
        p.round.detailed_barrel(0.185, 0.458, barrel_z, 0.0100, "steel_blued", sides=16)
        muzzle_y = p.round.detailed_muzzle(0.456, barrel_z, 0.0100, length=0.038, style="birdcage", key="steel_black")
        # 30-rd gently curved 5.56 mag (~2.3 cm wide, ~18 cm tall)
        my, mz = p.soft.detailed_magazine(0.131, 0.010, 0.060, 0.023, 0.174, rake_deg=6.5, curve=0.024,
                                          segments=6, key="polymer_fde", color=grey(0.84), base_key="polymer_black", base_h=0.006, ribs=True)
        p.fine.compact_trigger_group(0.034, -0.001, inner_w=0.026, guard_drop=0.023,
                                     width=0.0122, frame_top_z=0.016,
                                     key="steel_black", trig_key="steel_bright", front_hook=True)
        tr_y0, tr_y1 = -0.040, 0.372
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.077, width=0.020, height=0.0055, teeth=14, key="steel_black")
        ur_y0, ur_y1 = 0.220, 0.365
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.024, width=0.020, height=0.0055, teeth=6, key="steel_black", upside_down=True)
        p.fine.detailed_sights(-0.032, 0.366, 0.077, height=0.0095, width=0.014, style="flip")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.095, 0.077 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.024 - 0.0055))
        p.set_socket("G", (0.0, my, mz))
        p.set_socket("S", (0.0, stock_y, 0.047))

    elif gid == "gun_kr62_rifle":
        # Target length ~95.5 cm (range 85~100 cm) — heavy 7.62 rifle with strongly curved banana mag!
        barrel_z = 0.052
        p.round.ergo_grip(y_top=-0.008, z_top=0.017, height=0.098, depth=0.043,
                          width=0.029, rake_deg=18.0, key="grip_polymer", panel_key="grip_rubber",
                          finger_grooves=True, beavertail=True)
        # Sculpted tactical matte black stock (comb, slender wrist, rubber pad — NO flat triangle!)
        _add_tactical_rifle_stock(p, y_rec_back=-0.032, y_butt=-0.335, z_top=0.056, z_butt_bot=-0.076,
                                  key="polymer_black", adjustable_cheek=False, sling_cutout=True)
        # Contrasting blued receiver vs lighter parkerized steel ribbed top cover
        p.soft.oct_loft([(-0.035, 0.012, 0.050, 0.0190, 0.28), (0.225, 0.012, 0.050, 0.0190, 0.28)], "steel_blued")
        p.soft.oct_loft([(-0.035, 0.048, 0.077, 0.0200, 0.38), (0.225, 0.048, 0.077, 0.0200, 0.38)], "steel_park")
        _add_magwell_collar(p, 0.110, 0.192, 0.004, 0.016, 0.0172, "steel_black")
        _add_ejection_port(p, 0.088, 0.172, 0.046, 0.065, 0.0200, "steel_bright", dust_cover=True)
        _add_charging_handle(p, 0.145, 0.052, 0.0200, 0.025, "steel_worn")
        _add_side_controls(p, 0.054, 0.030, 0.0190, y_pins=[(0.020, 0.028), (0.198, 0.028)])
        _add_vented_handguard(p, 0.225, 0.425, 0.020, 0.074, 0.0210,
                              slots=4, key="polymer_black", rail_rib_key="steel_black")
        p.soft.prism([(0.440, 0.044), (0.478, 0.044), (0.464, 0.082), (0.440, 0.082)], -0.0082, 0.0082, "steel_black")
        p.round.detailed_barrel(0.220, 0.582, barrel_z, 0.0106, "steel_blued", sides=16)
        muzzle_y = p.round.detailed_muzzle(0.580, barrel_z, 0.0106, length=0.040, style="slant", key="steel_black")
        p.fine.detailed_sights(0.210, 0.564, barrel_z + 0.010, height=0.016, style="hood")
        # 7.62 strongly curved ("banana") 30-rd steel magazine (distinctly more curved than 5.56!)
        my, mz = p.soft.detailed_magazine(0.150, 0.010, 0.068, 0.025, 0.184, rake_deg=11.0, curve=0.044,
                                          segments=7, key="steel_blued", base_key="steel_black", base_h=0.007, ribs=True)
        p.fine.compact_trigger_group(0.038, -0.001, inner_w=0.026, guard_drop=0.023,
                                     width=0.0122, frame_top_z=0.014,
                                     key="steel_blued", trig_key="steel_bright", front_hook=False)
        tr_y0, tr_y1 = -0.015, 0.205
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.077, width=0.020, height=0.0055, teeth=10, key="steel_black")
        ur_y0, ur_y1 = 0.255, 0.405
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.020, width=0.020, height=0.0055, teeth=7, key="steel_black", upside_down=True)
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), 0.077 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.020 - 0.0055))
        p.set_socket("G", (0.0, my, mz))

    return p


# ============================================================ 7. PUMP SHOTGUNS (4)
# §2 Lengths: 95~108 cm, gun_sgs_short 60~72 cm.

def build_pump_shotgun(spec):
    gid = spec["id"]
    p = RpGunPiece(gid, seed=spec["seed"])

    if gid == "gun_sg6_pump":
        # Target length ~101.5 cm (range 95~108 cm)
        barrel_z = 0.056
        mag_z = 0.030
        _add_sculpted_wood_stock(p, y_wrist=-0.018, y_butt=-0.345, z_wrist=0.003, z_comb=0.023,
                                 z_butt_top=0.015, z_butt_bot=-0.105, hw_wrist=0.0150, hw_butt=0.0218,
                                 key="wood_walnut", pad_key="rubber",
                                 y_join=0.032, z_join_bot=0.006, z_join_top=0.058)
        p.soft.oct_loft([(0.018, 0.006, 0.071, 0.0195, 0.34), (0.215, 0.006, 0.071, 0.0195, 0.34)], "steel_blued")
        _add_ejection_port(p, 0.095, 0.168, 0.040, 0.059, 0.0195, "steel_bright")
        p.hard.span(-0.011, 0.011, 0.095, 0.175, 0.005, 0.007, "steel_worn")
        muzzle_y = 0.670
        p.round.detailed_barrel(0.210, muzzle_y, barrel_z, 0.0124, "steel_black", sides=16)
        p.round.cyl((0, 0.210, mag_z), (0, 0.635, mag_z), 0.0112, "steel_blued", sides=14)
        p.round.cyl((0, 0.633, mag_z), (0, 0.646, mag_z), 0.0120, "steel_worn", sides=12)
        p.soft.oct_loft([(0.585, mag_z - 0.012, barrel_z + 0.013, 0.0135, 0.34),
                         (0.603, mag_z - 0.012, barrel_z + 0.013, 0.0135, 0.34)], "steel_black")
        for sx in (-0.0132, 0.0132):
            p.hard.span(sx - 0.0017, sx + 0.0017, 0.205, 0.305, mag_z - 0.004, mag_z + 0.004, "steel_worn")
        p.round.pump_forend(0.280, 0.470, mag_z + 0.002, r_outer=0.0215, grooves=7, key="wood_walnut", sides=16)
        p.fine.compact_trigger_group(0.042, -0.002, inner_w=0.025, guard_drop=0.022,
                                     width=0.0118, frame_top_z=0.010,
                                     key="steel_black", trig_key="steel_bright", front_hook=False)
        tr_y0, tr_y1 = 0.045, 0.195
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.071, width=0.019, height=0.0055, teeth=8, key="steel_black")
        ur_y0, ur_y1 = 0.320, 0.430
        p.hard.picatinny_rail(ur_y0, ur_y1, mag_z - 0.018, width=0.019, height=0.0050, teeth=5, key="steel_black", upside_down=True)
        p.fine.detailed_sights(None, muzzle_y - 0.015, barrel_z + 0.0124, style="bead")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), 0.071 + 0.0055))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), mag_z - 0.018 - 0.0050))

    elif gid == "gun_sg5_field":
        # Target length ~106.5 cm (range 95~108 cm; trimmed cleanly from R3's 116 cm!)
        barrel_z = 0.056
        mag_z = 0.030
        _add_sculpted_wood_stock(p, y_wrist=-0.018, y_butt=-0.350, z_wrist=0.003, z_comb=0.022,
                                 z_butt_top=0.013, z_butt_bot=-0.106, hw_wrist=0.0148, hw_butt=0.0212,
                                 key="wood_light", pad_key="rubber",
                                 y_join=0.032, z_join_bot=0.006, z_join_top=0.058)
        p.soft.oct_loft([(0.018, 0.006, 0.071, 0.0192, 0.36), (0.215, 0.006, 0.071, 0.0192, 0.36)], "steel_worn")
        _add_ejection_port(p, 0.095, 0.168, 0.040, 0.059, 0.0192, "steel_bright")
        muzzle_y = 0.715
        p.round.detailed_barrel(0.210, muzzle_y, barrel_z, 0.0116, "steel_blued", sides=16)
        p.hard.span(-0.0042, 0.0042, 0.220, muzzle_y - 0.010, barrel_z + 0.0138, barrel_z + 0.0170, "steel_black")
        for i in range(8):
            py = 0.235 + i * 0.060
            p.hard.span(-0.0036, 0.0036, py, py + 0.015, barrel_z + 0.010, barrel_z + 0.0145, "steel_black")
        p.round.cyl((0, 0.210, mag_z), (0, 0.505, mag_z), 0.0108, "steel_black", sides=14)
        p.round.cyl((0, 0.503, mag_z), (0, 0.514, mag_z), 0.0116, "steel_worn", sides=12)
        for sx in (-0.0128, 0.0128):
            p.hard.span(sx - 0.0016, sx + 0.0016, 0.205, 0.310, mag_z - 0.004, mag_z + 0.004, "steel_worn")
        p.round.pump_forend(0.290, 0.485, mag_z + 0.002, r_outer=0.0198, grooves=6, key="wood_light", sides=16)
        p.fine.compact_trigger_group(0.042, -0.002, inner_w=0.025, guard_drop=0.022,
                                     width=0.0116, frame_top_z=0.010,
                                     key="steel_blued", trig_key="brass", front_hook=False)
        tr_y0, tr_y1 = 0.050, 0.190
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.071, width=0.019, height=0.0052, teeth=7, key="steel_black")
        ur_y0, ur_y1 = 0.335, 0.435
        p.hard.picatinny_rail(ur_y0, ur_y1, mag_z - 0.016, width=0.018, height=0.0048, teeth=5, key="steel_black", upside_down=True)
        p.fine.detailed_sights(None, muzzle_y - 0.014, barrel_z + 0.0170, style="bead")
        p.set_socket("M", (0.0, muzzle_y, barrel_z))
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), 0.071 + 0.0052))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), mag_z - 0.016 - 0.0048))

    elif gid == "gun_sgs_short":
        # Target length ~63.5 cm (range 60~72 cm; lengthened cleanly from R3's 57.1 cm! Stockless due to S slot)
        barrel_z = 0.056
        mag_z = 0.030
        p.round.ergo_grip(y_top=-0.010, z_top=0.017, height=0.100, depth=0.044,
                          width=0.0295, rake_deg=20.0, key="grip_rubber", finger_grooves=True, beavertail=True)
        p.soft.oct_loft([(-0.022, 0.008, 0.073, 0.0195, 0.34), (0.198, 0.008, 0.073, 0.0195, 0.34)], "steel_black")
        stock_y = -0.042
        p.soft.oct_loft([(stock_y, 0.020, 0.067, 0.0165, 0.34), (-0.022, 0.020, 0.067, 0.0165, 0.34)], "steel_blued")
        _add_ejection_port(p, 0.078, 0.150, 0.040, 0.059, 0.0195, "steel_worn")
        muzzle_y = 0.592
        p.round.detailed_barrel(0.194, muzzle_y, barrel_z, 0.0128, "steel_blued", sides=16)
        p.round.cyl((0, 0.194, mag_z), (0, 0.580, mag_z), 0.0118, "steel_black", sides=14)
        p.soft.oct_loft([(0.545, mag_z - 0.013, barrel_z + 0.013, 0.0138, 0.34),
                         (0.562, mag_z - 0.013, barrel_z + 0.013, 0.0138, 0.34)], "steel_black")
        for sx in (-0.0138, 0.0138):
            p.hard.span(sx - 0.0017, sx + 0.0017, 0.190, 0.285, mag_z - 0.004, mag_z + 0.004, "steel_worn")
        p.round.pump_forend(0.265, 0.455, mag_z + 0.001, r_outer=0.0222, grooves=6,
                            key="polymer_black", sides=16, tactical=True)
        p.fine.compact_trigger_group(0.036, -0.001, inner_w=0.026, guard_drop=0.023,
                                     width=0.0120, frame_top_z=0.012,
                                     key="polymer_black", trig_key="steel_bright", front_hook=True)
        ur_y0, ur_y1 = 0.300, 0.430
        p.hard.picatinny_rail(ur_y0, ur_y1, mag_z - 0.020, width=0.020, height=0.0055, teeth=6, key="steel_black", upside_down=True)
        p.fine.detailed_sights(None, muzzle_y - 0.014, barrel_z + 0.0128, style="bead")
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), mag_z - 0.020 - 0.0055))
        p.set_socket("S", (0.0, stock_y, 0.044))

    elif gid == "gun_sgt_tactical":
        # Target length ~98.5 cm (range 95~108 cm) — sculpted tactical shotgun stock (NO flat triangle!)
        barrel_z = 0.056
        mag_z = 0.030
        p.round.ergo_grip(y_top=-0.008, z_top=0.018, height=0.098, depth=0.043,
                          width=0.0295, rake_deg=18.0, key="grip_rubber", finger_grooves=True, beavertail=True)
        _add_tactical_rifle_stock(p, y_rec_back=-0.022, y_butt=-0.345, z_top=0.054, z_butt_bot=-0.080,
                                  key="polymer_black", adjustable_cheek=False, sling_cutout=True)
        p.soft.oct_loft([(-0.025, 0.008, 0.073, 0.0200, 0.34), (0.210, 0.008, 0.073, 0.0200, 0.34)], "steel_blued")
        _add_ejection_port(p, 0.090, 0.162, 0.040, 0.059, 0.0200, "steel_bright")
        # Side shell-holder saddle on LEFT (-X) with 4 red 12ga hulls + brass rims
        p.soft.span(-0.028, -0.020, 0.050, 0.175, 0.022, 0.052, "polymer_black")
        for i in range(4):
            sy = 0.068 + i * 0.030
            p.round.cyl((-0.0265, sy, 0.012), (-0.0265, sy, 0.060), 0.0086, "shell_red", sides=12)
            p.round.cyl((-0.0265, sy, 0.060), (-0.0265, sy, 0.071), 0.0090, "brass", sides=12)
        p.round.detailed_barrel(0.205, 0.588, barrel_z, 0.0124, "steel_black", sides=16)
        # Perforated contrasting gunmetal heatshield
        p.round.cyl((0, 0.225, barrel_z + 0.003), (0, 0.535, barrel_z + 0.003), 0.0154, "steel_worn", sides=14)
        for i in range(7):
            hy = 0.248 + i * 0.040
            for ang_deg in (-42, 42, 0):
                ang = math.radians(ang_deg)
                hx = math.sin(ang) * 0.0155
                hz = barrel_z + 0.003 + math.cos(ang) * 0.0155
                p.round.cyl((hx, hy - 0.006, hz), (hx, hy + 0.006, hz), 0.0024, "bore_dark", sides=6)
        # Breacher standoff choke muzzle
        muzzle_y = 0.640
        p.round.detailed_barrel(0.584, muzzle_y, barrel_z, 0.0152, "steel_black", sides=14, bore_ratio=0.66)
        p.round.cyl((0, 0.205, mag_z), (0, 0.605, mag_z), 0.0116, "steel_blued", sides=14)
        for sx in (-0.0138, 0.0138):
            p.hard.span(sx - 0.0017, sx + 0.0017, 0.202, 0.285, mag_z - 0.004, mag_z + 0.004, "steel_worn")
        p.round.pump_forend(0.265, 0.460, mag_z + 0.001, r_outer=0.0228, grooves=7,
                            key="polymer_black", sides=16, tactical=True)
        p.fine.compact_trigger_group(0.036, -0.001, inner_w=0.026, guard_drop=0.023,
                                     width=0.0120, frame_top_z=0.012,
                                     key="polymer_black", trig_key="steel_bright", front_hook=True)
        tr_y0, tr_y1 = 0.010, 0.200
        p.hard.picatinny_rail(tr_y0, tr_y1, 0.073, width=0.020, height=0.0058, teeth=9, key="steel_black")
        ur_y0, ur_y1 = 0.295, 0.435
        p.hard.picatinny_rail(ur_y0, ur_y1, mag_z - 0.020, width=0.020, height=0.0055, teeth=7, key="steel_black", upside_down=True)
        p.fine.detailed_sights(-0.005, 0.580, 0.074, height=0.011, width=0.015, style="peep")
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), 0.073 + 0.0058))
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), mag_z - 0.020 - 0.0055))

    return p


# ============================================================ 8. DOUBLE SHOTGUNS (4)
# §2 Lengths: 100~112 cm, gun_db_sawn_off 42~55 cm.

def _add_break_action_details(p, y_front, z_hinge, z_top, hw, key_hinge="steel_bright",
                              key_lever="steel_black", top_lever=True, dual_trigger=True):
    """Break-action hinge knuckle cylinder, breech seam groove, top opening thumb lever,
    and optional second curved trigger for double-barrel shotguns."""
    p.round.cyl((-hw - 0.0018, y_front - 0.016, z_hinge),
                ( hw + 0.0018, y_front - 0.016, z_hinge), 0.0066, key_hinge, sides=14)
    p.round.cyl((-hw - 0.0026, y_front - 0.016, z_hinge),
                ( hw + 0.0026, y_front - 0.016, z_hinge), 0.0034, "steel_black", sides=10)
    p.hard.span(-hw - 0.0005, hw + 0.0005, y_front - 0.0020, y_front + 0.0008,
                z_hinge + 0.005, z_top + 0.0008, "bore_dark")
    if top_lever:
        p.fine.prism([(0.012, z_top - 0.001), (0.062, z_top - 0.001),
                      (0.058, z_top + 0.0072), (0.014, z_top + 0.0052)], -0.0036, 0.0036, key_lever)
        p.round.cyl((0.0, 0.016, z_top + 0.0034), (0.0, 0.024, z_top + 0.0034), 0.0050, key_lever, sides=10)
    if dual_trigger:
        p.fine.prism([(0.050, 0.011), (0.056, 0.011), (0.055, -0.004),
                      (0.058, -0.013), (0.053, -0.015), (0.050, -0.007)],
                     -0.0026, 0.0026, "steel_bright")


def build_double_shotgun(spec):
    gid = spec["id"]
    p = RpGunPiece(gid, seed=spec["seed"])

    if gid == "gun_db_side_by_side":
        # Target length ~109.5 cm (range 100~112 cm)
        barrel_z = 0.052
        _add_sculpted_wood_stock(p, y_wrist=-0.016, y_butt=-0.350, z_wrist=0.003, z_comb=0.022,
                                 z_butt_top=0.014, z_butt_bot=-0.106, hw_wrist=0.0150, hw_butt=0.0212,
                                 key="wood_walnut", pad_key="rubber",
                                 y_join=0.032, z_join_bot=0.008, z_join_top=0.056)
        p.soft.oct_loft([(0.020, 0.008, 0.063, 0.0212, 0.36), (0.145, 0.012, 0.063, 0.0216, 0.36)], "steel_worn")
        _add_break_action_details(p, 0.145, 0.024, 0.063, 0.0216, key_hinge="steel_bright", key_lever="steel_blued")
        muzzle_y = 0.745
        for sx in (-0.0110, 0.0110):
            p.round.detailed_barrel(0.140, muzzle_y, barrel_z, 0.0108, "steel_blued", x=sx, sides=14)
        p.soft.oct_loft([
            (0.145,    barrel_z + 0.007, barrel_z + 0.0120, 0.0050, 0.30),
            (muzzle_y - 0.002, barrel_z + 0.007, barrel_z + 0.0114, 0.0038, 0.30),
        ], "steel_black")
        p.round.egg_loft([
            (0.145, 0.016, 0.044, 0.0215, 0.0195),
            (0.365, 0.024, 0.045, 0.0175, 0.0162),
        ], "wood_walnut", WHITE, subdiv=2, sides=14)
        p.fine.compact_trigger_group(0.040, -0.002, inner_w=0.028, guard_drop=0.022,
                                     width=0.0116, frame_top_z=0.012,
                                     key="steel_blued", trig_key="steel_bright", front_hook=False)
        p.fine.detailed_sights(None, muzzle_y - 0.012, barrel_z + 0.0116, style="bead")

    elif gid == "gun_db_over_under":
        # Target length ~110.5 cm (range 100~112 cm; trimmed cleanly from R3's 114 cm!)
        top_bz = 0.058
        bot_bz = 0.035
        _add_sculpted_wood_stock(p, y_wrist=-0.018, y_butt=-0.350, z_wrist=0.002, z_comb=0.025,
                                 z_butt_top=0.016, z_butt_bot=-0.105, hw_wrist=0.0148, hw_butt=0.0210,
                                 key="wood_dark", pad_key="rubber", monte_carlo=True,
                                 y_join=0.032, z_join_bot=0.006, z_join_top=0.058)
        p.soft.oct_loft([(0.020, 0.004, 0.071, 0.0178, 0.34), (0.155, 0.008, 0.071, 0.0178, 0.34)], "steel_bright")
        _add_break_action_details(p, 0.155, 0.022, 0.071, 0.0178, key_hinge="steel_worn",
                                  key_lever="steel_blued", dual_trigger=False)
        muzzle_y = 0.755
        p.round.detailed_barrel(0.150, muzzle_y, top_bz, 0.0108, "steel_blued", sides=14)
        p.round.detailed_barrel(0.150, muzzle_y, bot_bz, 0.0108, "steel_blued", sides=14)
        p.hard.span(-0.0052, 0.0052, 0.155, muzzle_y - 0.005, bot_bz + 0.008, top_bz - 0.008, "steel_black")
        p.hard.span(-0.0042, 0.0042, 0.255, muzzle_y - 0.003, top_bz + 0.0128, top_bz + 0.0160, "steel_black")
        for i in range(8):
            py = 0.268 + i * 0.060
            p.hard.span(-0.0034, 0.0034, py, py + 0.014, top_bz + 0.009, top_bz + 0.0135, "steel_black")
        p.round.egg_loft([
            (0.155, 0.012, 0.047, 0.0195, 0.0178),
            (0.410, 0.016, 0.045, 0.0172, 0.0160),
        ], "wood_dark", WHITE, subdiv=2, sides=14)
        p.fine.compact_trigger_group(0.042, -0.002, inner_w=0.025, guard_drop=0.022,
                                     width=0.0114, frame_top_z=0.010,
                                     key="steel_blued", trig_key="brass", front_hook=False)
        # Sleek low-profile top optic mount base at breech end of top barrel
        tr_y0, tr_y1 = 0.158, 0.242
        p.hard.picatinny_rail(tr_y0, tr_y1, top_bz + 0.0108, width=0.018, height=0.0050, teeth=5, key="steel_black")
        p.fine.detailed_sights(None, muzzle_y - 0.012, top_bz + 0.0160, style="bead")
        p.set_socket("T", (0.0, 0.5 * (tr_y0 + tr_y1), top_bz + 0.0108 + 0.0050))

    elif gid == "gun_db_sawn_off":
        # Target length ~49.5 cm (range 42~55 cm)
        barrel_z = 0.050
        p.round.egg_loft([
            (-0.145, -0.072, -0.028, 0.0175, 0.0155),
            (-0.075, -0.036,  0.004, 0.0168, 0.0150),
            (-0.015, -0.010,  0.025, 0.0162, 0.0148),
            ( 0.032,  0.008,  0.044, 0.0185, 0.0170),
        ], "wood_dark", WHITE, subdiv=2, sides=14)
        p.round.egg_loft([
            (-0.115, -0.057, -0.014, 0.0186, 0.0166),
            (-0.040, -0.023,  0.016, 0.0178, 0.0160),
        ], "leather_wrap", WHITE, subdiv=2, sides=14)
        p.soft.oct_loft([(0.020, 0.008, 0.062, 0.0212, 0.36), (0.140, 0.012, 0.062, 0.0216, 0.36)], "steel_aged")
        _add_break_action_details(p, 0.140, 0.024, 0.062, 0.0216, key_hinge="steel_worn", key_lever="steel_black")
        for sx in (-0.0158, 0.0158):
            p.fine.prism([(0.052, 0.056), (0.036, 0.070), (0.028, 0.079),
                          (0.037, 0.084), (0.048, 0.074), (0.062, 0.062)],
                         sx - 0.0026, sx + 0.0026, "steel_black")
        muzzle_y = 0.350
        for sx in (-0.0110, 0.0110):
            p.round.detailed_barrel(0.135, muzzle_y, barrel_z, 0.0110, "steel_aged", x=sx, sides=14)
        p.soft.oct_loft([
            (0.140, barrel_z + 0.007, barrel_z + 0.0114, 0.0048, 0.30),
            (muzzle_y - 0.002, barrel_z + 0.007, barrel_z + 0.0110, 0.0038, 0.30),
        ], "steel_black")
        p.round.egg_loft([
            (0.140, 0.018, 0.043, 0.0205, 0.0185),
            (0.275, 0.024, 0.043, 0.0175, 0.0160),
        ], "wood_dark", WHITE, subdiv=2, sides=12)
        p.fine.compact_trigger_group(0.040, -0.002, inner_w=0.028, guard_drop=0.022,
                                     width=0.0116, frame_top_z=0.012,
                                     key="steel_aged", trig_key="steel_bright", front_hook=False)

    elif gid == "gun_db_coach":
        # Target length ~102.0 cm (range 100~112 cm; lengthened cleanly from R3's 88 cm!)
        barrel_z = 0.052
        _add_sculpted_wood_stock(p, y_wrist=-0.016, y_butt=-0.345, z_wrist=0.003, z_comb=0.022,
                                 z_butt_top=0.014, z_butt_bot=-0.106, hw_wrist=0.0152, hw_butt=0.0218,
                                 key="wood_walnut", pad_key="brass",
                                 y_join=0.032, z_join_bot=0.008, z_join_top=0.056)
        p.soft.oct_loft([(0.020, 0.008, 0.063, 0.0212, 0.36), (0.145, 0.012, 0.063, 0.0216, 0.36)], "steel_blued")
        _add_break_action_details(p, 0.145, 0.024, 0.063, 0.0216, key_hinge="steel_bright", key_lever="steel_worn")
        for sx in (-0.0158, 0.0158):
            p.fine.prism([(0.055, 0.058), (0.038, 0.072), (0.030, 0.081),
                          (0.039, 0.086), (0.050, 0.076), (0.065, 0.064)],
                         sx - 0.0026, sx + 0.0026, "steel_worn")
        muzzle_y = 0.675
        for sx in (-0.0110, 0.0110):
            p.round.detailed_barrel(0.140, muzzle_y, barrel_z, 0.0110, "steel_blued", x=sx, sides=14)
        p.soft.oct_loft([
            (0.145, barrel_z + 0.007, barrel_z + 0.0120, 0.0050, 0.30),
            (muzzle_y - 0.002, barrel_z + 0.007, barrel_z + 0.0114, 0.0038, 0.30),
        ], "steel_black")
        p.round.egg_loft([
            (0.145, 0.012, 0.045, 0.0235, 0.0210),
            (0.375, 0.016, 0.045, 0.0210, 0.0190),
        ], "wood_walnut", WHITE, subdiv=2, sides=14)
        p.fine.compact_trigger_group(0.040, -0.002, inner_w=0.028, guard_drop=0.022,
                                     width=0.0116, frame_top_z=0.012,
                                     key="steel_blued", trig_key="steel_bright", front_hook=False)
        ur_y0, ur_y1 = 0.245, 0.345
        p.hard.picatinny_rail(ur_y0, ur_y1, 0.014, width=0.019, height=0.0050, teeth=5, key="steel_black", upside_down=True)
        p.fine.detailed_sights(None, muzzle_y - 0.012, barrel_z + 0.0118, style="bead")
        p.set_socket("U", (0.0, 0.5 * (ur_y0 + ur_y1), 0.014 - 0.0050))

    return p


# ============================================================ 9. ATTACHMENTS (13) — STYLE A BOUNDS CHECKED

def build_attachment(spec):
    """High-detail realpilot attachments with exact Style A origin & mounting faces (check=True)."""
    aid = spec["id"]
    p = RpGunPiece(aid, seed=spec["seed"])

    if aid == "att_suppressor_pistol":
        prof = [
            (0.0115, 0.0), (0.0115, 0.012), (0.0155, 0.016),
            (0.0155, 0.142), (0.0135, 0.148), (0.0065, 0.148),
        ]
        p.round.lathe((0, 0, 0), prof, "steel_black", WHITE, sides=20, axis=(0, 1, 0), caps="b")
        for ry in (0.018, 0.026, 0.034, 0.128, 0.136):
            p.round.cyl((0, ry, 0), (0, ry + 0.0035, 0), 0.0163, "steel_blued", sides=20, caps="")
        p.round.lathe((0, 0.148, 0), [(0.0065, 0.0), (0.0065, -0.020), (0.0, -0.020)],
                      "bore_dark", WHITE, sides=16, axis=(0, 1, 0), caps="")

    elif aid == "att_suppressor_rifle":
        prof = [
            (0.015, 0.0), (0.0185, 0.008), (0.0185, 0.026),
            (0.0205, 0.032), (0.0205, 0.188), (0.0180, 0.198), (0.0075, 0.198),
        ]
        p.round.lathe((0, 0, 0), prof, "steel_blued", WHITE, sides=20, axis=(0, 1, 0), caps="b")
        p.round.cyl((0, 0.010, 0), (0, 0.024, 0), 0.0202, "steel_worn", sides=14, caps="")
        for ry in (0.044, 0.058, 0.072, 0.162, 0.174):
            p.round.cyl((0, ry, 0), (0, ry + 0.005, 0), 0.0214, "steel_black", sides=20, caps="")
        p.round.lathe((0, 0.198, 0), [(0.0075, 0.0), (0.0075, -0.024), (0.0, -0.024)],
                      "bore_dark", WHITE, sides=16, axis=(0, 1, 0), caps="")

    elif aid == "att_long_barrel":
        p.round.cyl((0, 0.0, 0), (0, 0.018, 0), 0.0125, "steel_worn", sides=16)
        p.round.detailed_barrel(0.016, 0.142, 0.0, 0.0108, "steel_blued", r_end=0.0098, sides=16)
        p.soft.oct_loft([(0.138, -0.012, 0.012, 0.0125, 0.30), (0.172, -0.012, 0.012, 0.0125, 0.30)], "steel_black")
        for py in (0.146, 0.158):
            p.hard.span(-0.013, 0.013, py, py + 0.0055, -0.0055, 0.0055, "bore_dark")
        p.round.lathe((0, 0.172, 0), [(0.0062, 0.0), (0.0062, -0.020), (0.0, -0.020)],
                      "bore_dark", WHITE, sides=14, axis=(0, 1, 0), caps="")

    elif aid == "att_red_dot":
        p.soft.oct_loft([(-0.026, 0.0, 0.011, 0.0135, 0.28), (0.028, 0.0, 0.011, 0.0135, 0.28)], "steel_black")
        for sx in (-1, 1):
            p.hard.span(sx * 0.011, sx * 0.014, -0.024, 0.026, -0.003, 0.002, "steel_black")
        p.round.cyl((-0.0165, 0.0, 0.005), (0.0165, 0.0, 0.005), 0.0034, "steel_worn", sides=10)
        for sx in (-1, 1):
            x0, x1 = (0.0098, 0.0140) if sx > 0 else (-0.0140, -0.0098)
            p.soft.prism([(-0.016, 0.010), (0.024, 0.010), (0.020, 0.042), (-0.008, 0.042)],
                         x0, x1, "steel_blued")
        p.soft.oct_loft([(-0.008, 0.038, 0.044, 0.0140, 0.36), (0.020, 0.038, 0.044, 0.0140, 0.36)], "steel_blued")
        p.hard.span(-0.010, 0.010, 0.010, 0.0128, 0.013, 0.039, "optic_lens")
        p.hard.span(-0.0020, 0.0020, 0.0085, 0.0138, 0.024, 0.028, "optic_red")
        p.round.cyl((0.013, -0.002, 0.019), (0.0195, -0.002, 0.019), 0.0066, "steel_black", sides=12)

    elif aid == "att_scope_2x":
        p.soft.oct_loft([(-0.040, 0.0, 0.014, 0.014, 0.28), (0.036, 0.0, 0.014, 0.014, 0.28)], "steel_black")
        p.soft.oct_loft([(-0.032, 0.012, 0.026, 0.010, 0.30), (0.028, 0.012, 0.026, 0.010, 0.30)], "steel_black")
        for py in (-0.022, 0.020):
            p.round.cyl((-0.0175, py, 0.006), (0.0175, py, 0.006), 0.0036, "steel_worn", sides=10)
        cz = 0.039
        prof = [
            (0.0160, -0.062), (0.0175, -0.056), (0.0175, -0.028),
            (0.0155, -0.022), (0.0165,  0.024), (0.0215,  0.042),
            (0.0220,  0.064), (0.0198,  0.064),
        ]
        p.round.lathe((0, 0, cz), prof, "steel_blued", WHITE, sides=20, axis=(0, 1, 0), caps="")
        p.round.recessed_lens(0.064, cz, 0.0198, facing_y=1.0, depth=0.008, sides=18)
        p.round.recessed_lens(-0.062, cz, 0.0155, facing_y=-1.0, depth=0.006, sides=18)
        p.round.cyl((0, -0.018, cz + 0.019), (0, 0.022, cz + 0.019), 0.0034, "optic_red", sides=10)
        p.round.cyl((0, 0.0, cz + 0.015), (0, 0.0, cz + 0.026), 0.0065, "steel_black", sides=12)
        p.round.cyl((0.014, 0.0, cz), (0.025, 0.0, cz), 0.0065, "steel_black", sides=12)

    elif aid == "att_scope_4x":
        cz = 0.044
        for ry in (-0.042, 0.042):
            p.soft.oct_loft([(ry - 0.010, 0.0, 0.028, 0.014, 0.28), (ry + 0.010, 0.0, 0.028, 0.014, 0.28)], "steel_black")
            p.round.cyl((0, ry - 0.010, cz), (0, ry + 0.010, cz), 0.0184, "steel_black", sides=18)
            p.round.cyl((-0.0165, ry, 0.007), (0.0165, ry, 0.007), 0.0032, "steel_worn", sides=8)
        prof = [
            (0.0195, -0.108), (0.0205, -0.072), (0.0165, -0.058),
            (0.0150, -0.050), (0.0150,  0.052), (0.0220,  0.078),
            (0.0225,  0.114), (0.0202,  0.114),
        ]
        p.round.lathe((0, 0, cz), prof, "steel_blued", WHITE, sides=20, axis=(0, 1, 0), caps="")
        p.round.cyl((0, -0.068, cz), (0, -0.058, cz), 0.0188, "steel_black", sides=18)
        p.round.recessed_lens(0.114, cz, 0.0202, facing_y=1.0, depth=0.010, sides=18)
        p.round.recessed_lens(-0.108, cz, 0.0182, facing_y=-1.0, depth=0.007, sides=18)
        p.soft.oct_loft([(-0.014, cz - 0.016, cz + 0.016, 0.016, 0.34), (0.014, cz - 0.016, cz + 0.016, 0.016, 0.34)], "steel_black")
        p.round.cyl((0, 0.0, cz + 0.014), (0, 0.0, cz + 0.027), 0.0085, "steel_black", sides=14)
        p.round.cyl((0.014, 0.0, cz), (0.026, 0.0, cz), 0.0080, "steel_black", sides=14)
        p.round.cyl((-0.014, 0.0, cz), (-0.024, 0.0, cz), 0.0075, "steel_black", sides=14)

    elif aid == "att_scope_8x":
        cz = 0.048
        p.soft.oct_loft([(-0.068, 0.0, 0.012, 0.014, 0.28), (0.068, 0.0, 0.012, 0.014, 0.28)], "steel_black")
        for ry in (-0.050, 0.048):
            p.soft.oct_loft([(ry - 0.012, 0.010, 0.032, 0.012, 0.28), (ry + 0.012, 0.010, 0.032, 0.012, 0.28)], "steel_black")
            p.round.cyl((0, ry - 0.012, cz), (0, ry + 0.012, cz), 0.0202, "steel_black", sides=18)
            p.round.cyl((-0.0165, ry, 0.006), (0.0165, ry, 0.006), 0.0034, "steel_worn", sides=8)
        prof = [
            (0.0205, -0.142), (0.0215, -0.095), (0.0175, -0.075),
            (0.0165, -0.065), (0.0165,  0.064), (0.0265,  0.098),
            (0.0270,  0.174), (0.0246,  0.174),
        ]
        p.round.lathe((0, 0, cz), prof, "steel_blued", WHITE, sides=22, axis=(0, 1, 0), caps="")
        p.round.cyl((0, -0.088, cz), (0, -0.074, cz), 0.0205, "steel_black", sides=18)
        p.round.cyl((0, -0.081, cz + 0.018), (0, -0.081, cz + 0.027), 0.0028, "steel_worn", sides=8)
        p.round.recessed_lens(0.174, cz, 0.0246, facing_y=1.0, depth=0.024, sides=20)
        p.round.recessed_lens(-0.142, cz, 0.0190, facing_y=-1.0, depth=0.008, sides=18)
        p.soft.oct_loft([(-0.016, cz - 0.018, cz + 0.018, 0.018, 0.34), (0.016, cz - 0.018, cz + 0.018, 0.018, 0.34)], "steel_black")
        p.round.cyl((0, 0.0, cz + 0.016), (0, 0.0, cz + 0.034), 0.0105, "steel_black", sides=16)
        p.round.cyl((0.016, 0.0, cz), (0.032, 0.0, cz), 0.0095, "steel_black", sides=16)
        p.round.cyl((-0.016, 0.0, cz), (-0.030, 0.0, cz), 0.0095, "steel_black", sides=16)

    elif aid == "att_vertical_grip":
        p.soft.oct_loft([(-0.022, -0.016, 0.0, 0.015, 0.30), (0.022, -0.016, 0.0, 0.015, 0.30)], "steel_black")
        p.round.cyl((-0.018, 0.0, -0.008), (0.018, 0.0, -0.008), 0.0038, "steel_worn", sides=10)
        prof = [
            (0.0135, -0.015), (0.0155, -0.024), (0.0145, -0.040),
            (0.0158, -0.065), (0.0150, -0.095), (0.0130, -0.106), (0.0, -0.106),
        ]
        p.round.lathe((0, 0, 0), prof, "polymer_black", WHITE, sides=18, axis=(0, 0, 1), caps="")
        for rz in (-0.034, -0.048, -0.062, -0.076):
            p.round.cyl((0, 0, rz), (0, 0, rz - 0.0065), 0.0163, "grip_rubber", sides=18, caps="")

    elif aid == "att_laser_sight":
        p.soft.oct_loft([(-0.032, -0.009, 0.0, 0.0135, 0.30), (0.032, -0.009, 0.0, 0.0135, 0.30)], "steel_black")
        p.soft.oct_loft([(-0.036, -0.029, -0.007, 0.0155, 0.32), (0.036, -0.029, -0.007, 0.0155, 0.32)], "polymer_black")
        p.round.cyl((0, 0.034, -0.018), (0, 0.041, -0.018), 0.0074, "steel_blued", sides=14)
        p.round.cyl((0, 0.040, -0.018), (0, 0.042, -0.018), 0.0044, "optic_red", sides=12)
        p.round.cyl((0.014, 0.008, -0.018), (0.0195, 0.008, -0.018), 0.0046, "brass", sides=10)
        p.round.cyl((0.0, 0.008, -0.028), (0.0, 0.008, -0.031), 0.0040, "brass", sides=10)
        p.soft.span(-0.018, -0.014, -0.018, 0.004, -0.024, -0.012, "rubber")

    elif aid == "att_tactical_light":
        cz = -0.023
        p.soft.oct_loft([(-0.026, -0.011, 0.0, 0.0135, 0.30), (0.022, -0.011, 0.0, 0.0135, 0.30)], "steel_black")
        p.round.cyl((-0.017, -0.002, -0.006), (0.017, -0.002, -0.006), 0.0034, "steel_worn", sides=10)
        prof = [
            (0.0, -0.048), (0.0085, -0.048), (0.0115, -0.040),
            (0.0115, 0.016), (0.0158, 0.024), (0.0158, 0.048), (0.0138, 0.048),
        ]
        p.round.lathe((0, 0, cz), prof, "steel_blued", WHITE, sides=18, axis=(0, 1, 0), caps="")
        for fy in (0.024, 0.030, 0.036):
            p.round.cyl((0, fy, cz), (0, fy + 0.0024, cz), 0.0168, "steel_black", sides=18, caps="")
        p.round.lathe((0, 0.048, cz), [
            (0.0138, 0.0), (0.0128, -0.0045),
        ], "bore_dark", WHITE, sides=16, axis=(0, 1, 0), caps="")
        p.round.lathe((0, 0.044, cz), [
            (0.0128, 0.0), (0.0080, -0.0020), (0.0, -0.0028),
        ], "light_lens", WHITE, sides=16, axis=(0, 1, 0), caps="")
        p.round.cyl((0, -0.050, cz), (0, -0.046, cz), 0.0060, "rubber", sides=12)

    elif aid == "att_ext_mag_pistol":
        p.soft.oct_loft([(-0.018, -0.012, 0.0, 0.0125, 0.30), (0.018, -0.012, 0.0, 0.0125, 0.30)], "polymer_black")
        p.soft.detailed_magazine(0.0, -0.010, 0.031, 0.020, 0.062, rake_deg=-1.5, curve=0.0,
                                 segments=3, key="steel_blued", base_key="polymer_black", base_h=0.009, ribs=False)
        for wz in (-0.026, -0.042, -0.058):
            p.round.cyl((0.0092, 0.0, wz), (0.0109, 0.0, wz), 0.0024, "brass", sides=8)

    elif aid == "att_ext_mag_rifle":
        p.soft.oct_loft([(-0.034, -0.014, 0.0, 0.015, 0.30), (0.034, -0.014, 0.0, 0.015, 0.30)], "steel_black")
        yb, zb = p.soft.detailed_magazine(0.0, -0.012, 0.062, 0.024, 0.076, rake_deg=8.0, curve=0.014,
                                          segments=4, key="polymer_black", base_key="rubber", base_h=0.010, ribs=True)
        p.fine.oct_loft([(yb - 0.018, zb - 0.009, zb + 0.001, 0.011, 0.34),
                         (yb + 0.018, zb - 0.009, zb + 0.001, 0.011, 0.34)], "rubber")

    elif aid == "att_stock":
        p.soft.oct_loft([(-0.024, -0.024, 0.024, 0.017, 0.30), (0.0, -0.024, 0.024, 0.017, 0.30)], "steel_blued")
        p.round.cyl((-0.017, -0.012, -0.026), (-0.017, -0.012, 0.026), 0.0058, "steel_worn", sides=12)
        p.round.cyl((0, -0.020, 0.014), (0, -0.228, 0.016), 0.0074, "steel_black", sides=12)
        p.soft.oct_loft([(-0.185, 0.014, 0.028, 0.013, 0.42), (-0.055, 0.014, 0.028, 0.013, 0.42)], "polymer_black")
        p.round.cyl((0, -0.020, -0.014), (0, -0.228, -0.088), 0.0070, "steel_black", sides=12)
        p.round.cyl((0, -0.155, -0.060), (0, -0.155, 0.014), 0.0054, "steel_black", sides=10)
        p.soft.oct_loft([(-0.236, -0.098, 0.024, 0.016, 0.34), (-0.220, -0.098, 0.024, 0.016, 0.34)], "polymer_black")
        p.soft.oct_loft([(-0.248, -0.100, 0.024, 0.018, 0.38), (-0.235, -0.100, 0.024, 0.018, 0.38)], "rubber")

    return p


# ============================================================ 10. AMMO BOXES (6) — STYLE A BOUNDS CHECKED

def build_ammo(spec):
    """Realistic kraft cardboard ammo box with tucked lid lip, side seams, thumb notch,
    and weathered painted caliber identification bands (NO text/logos!)."""
    aid = spec["id"]
    p = RpGunPiece(aid, seed=spec["seed"])
    w, d, h = spec["size"]
    body_c = spec["body"]
    band_c = spec["band"]
    trim_c = spec["trim"]
    lid_c = mul(body_c, grey(0.92))

    z0, z1, z2, z3, z4 = 0.0, h * 0.28, h * 0.60, h * 0.70, h
    hw, hd = w * 0.5, d * 0.5

    p.chunk.span(-hw, hw, -hd, hd, z0, z1, "ammo_kraft", WHITE, skip="t")
    p.chunk.span(-hw, hw, -hd, hd, z1, z2, "ammo_label", band_c, skip="bt")
    p.chunk.span(-hw, hw, -hd, hd, z2, z3, "ammo_label", trim_c, skip="bt")
    p.chunk.span(-hw - 0.0012, hw + 0.0012, -hd - 0.0012, hd + 0.0012, z3, z4, "ammo_label", lid_c, skip="")
    p.fine.span(-hw - 0.0004, hw + 0.0004, -hd * 0.32, hd * 0.32, z4 - 0.0004, z4 + 0.0014, "ammo_label", band_c)
    p.fine.span(-hw - 0.0004, hw + 0.0004,  hd * 0.32, hd * 0.44, z4 - 0.0004, z4 + 0.0014, "ammo_label", trim_c)
    p.hard.span(-hw - 0.0015, hw + 0.0015, -hd - 0.0015, hd + 0.0015, z3 - 0.0012, z3 + 0.0005, "ammo_kraft", grey(0.55))
    p.hard.span(-w * 0.14, w * 0.14, -hd - 0.0022, -hd - 0.0004, z3 + 0.002, z4 - 0.002, "ammo_kraft", grey(0.45))
    return p


# ============================================================ CATALOG & ROUND 4 §2 LENGTH RANGES

GUN_SPECS = [
    {"id": "gun_p9_compact",        "name": "P9 Compact",        "cat": "pistol",         "cal": "9mm",  "slots": "MTUG",  "seed": 101, "fn": build_pistol},
    {"id": "gun_k17_service",       "name": "K17 Service",       "cat": "pistol",         "cal": "9mm",  "slots": "MTUG",  "seed": 102, "fn": build_pistol},
    {"id": "gun_k45_military",      "name": "K45 Military",      "cat": "pistol",         "cal": ".45",  "slots": "MTUG",  "seed": 103, "fn": build_pistol},
    {"id": "gun_ds9_target",        "name": "DS9 Target",        "cat": "pistol",         "cal": "9mm",  "slots": "MTUG",  "seed": 104, "fn": build_pistol},
    {"id": "gun_hx45_heavy",        "name": "HX45 Heavy",        "cat": "pistol",         "cal": ".45",  "slots": "TUG",   "seed": 105, "fn": build_pistol},
    {"id": "gun_r6_snub",           "name": "R6 Snub",           "cat": "revolver",       "cal": ".357", "slots": "U",     "seed": 201, "fn": build_revolver},
    {"id": "gun_r6_service",        "name": "R6 Service",        "cat": "revolver",       "cal": ".357", "slots": "TU",    "seed": 202, "fn": build_revolver},
    {"id": "gun_r8_longbarrel",     "name": "R8 Longbarrel",     "cat": "revolver",       "cal": ".357", "slots": "MTU",   "seed": 203, "fn": build_revolver},
    {"id": "gun_rx_hunter",         "name": "RX Hunter",         "cat": "revolver",       "cal": ".357", "slots": "TU",    "seed": 204, "fn": build_revolver},
    {"id": "gun_v9_compact",        "name": "V9 Compact",        "cat": "smg",            "cal": "9mm",  "slots": "MTUGS", "seed": 301, "fn": build_smg},
    {"id": "gun_t9_tactical",       "name": "T9 Tactical",       "cat": "smg",            "cal": "9mm",  "slots": "MTUGS", "seed": 302, "fn": build_smg},
    {"id": "gun_c45_smg",           "name": "C45 SMG",           "cat": "smg",            "cal": ".45",  "slots": "MTUGS", "seed": 303, "fn": build_smg},
    {"id": "gun_q9_machine_pistol", "name": "Q9 Machine Pistol", "cat": "smg",            "cal": "9mm",  "slots": "MUG",   "seed": 304, "fn": build_smg},
    {"id": "gun_h7_bolt",           "name": "H7 Bolt",           "cat": "hunting_rifle",  "cal": "7.62", "slots": "MTU",   "seed": 401, "fn": build_hunting_rifle},
    {"id": "gun_l9_lever",          "name": "L9 Lever",          "cat": "hunting_rifle",  "cal": "7.62", "slots": "TU",    "seed": 402, "fn": build_hunting_rifle},
    {"id": "gun_h30_semi",          "name": "H30 Semi",          "cat": "hunting_rifle",  "cal": "7.62", "slots": "MTUG",  "seed": 403, "fn": build_hunting_rifle},
    {"id": "gun_hm_mountain",       "name": "HM Mountain",       "cat": "hunting_rifle",  "cal": "7.62", "slots": "MT",    "seed": 404, "fn": build_hunting_rifle},
    {"id": "gun_c10_classic",       "name": "C10 Classic",       "cat": "hunting_rifle",  "cal": "7.62", "slots": "TU",    "seed": 405, "fn": build_hunting_rifle},
    {"id": "gun_s308_precision",    "name": "S308 Precision",    "cat": "sniper_rifle",   "cal": "7.62", "slots": "MTUG",  "seed": 501, "fn": build_sniper_rifle},
    {"id": "gun_s24_marksman",      "name": "S24 Marksman",      "cat": "sniper_rifle",   "cal": "7.62", "slots": "MTUG",  "seed": 502, "fn": build_sniper_rifle},
    {"id": "gun_dr_semi_sniper",    "name": "DR Semi Sniper",    "cat": "sniper_rifle",   "cal": "7.62", "slots": "MTG",   "seed": 503, "fn": build_sniper_rifle},
    {"id": "gun_tl_longshot",       "name": "TL Longshot",       "cat": "sniper_rifle",   "cal": "7.62", "slots": "MTU",   "seed": 504, "fn": build_sniper_rifle},
    {"id": "gun_cr7_carbine",       "name": "CR-7 Carbine",      "cat": "assault_rifle",  "cal": "5.56", "slots": "MTUG",  "seed": 601, "fn": build_assault_rifle},
    {"id": "gun_kr5_rifle",         "name": "KR-5 Rifle",        "cat": "assault_rifle",  "cal": "5.56", "slots": "MTUG",  "seed": 602, "fn": build_assault_rifle},
    {"id": "gun_bp3_bullpup",       "name": "BP-3 Bullpup",      "cat": "assault_rifle",  "cal": "5.56", "slots": "MTUG",  "seed": 603, "fn": build_assault_rifle},
    {"id": "gun_ars_short",         "name": "AR-S Short",        "cat": "assault_rifle",  "cal": "5.56", "slots": "MTUGS", "seed": 604, "fn": build_assault_rifle},
    {"id": "gun_kr62_rifle",        "name": "KR-62 Rifle",       "cat": "assault_rifle",  "cal": "7.62", "slots": "MTUG",  "seed": 605, "fn": build_assault_rifle},
    {"id": "gun_sg6_pump",          "name": "SG-6 Pump",         "cat": "pump_shotgun",   "cal": "12ga", "slots": "MTU",   "seed": 701, "fn": build_pump_shotgun},
    {"id": "gun_sg5_field",         "name": "SG-5 Field",        "cat": "pump_shotgun",   "cal": "12ga", "slots": "MTU",   "seed": 702, "fn": build_pump_shotgun},
    {"id": "gun_sgs_short",         "name": "SG-S Short",        "cat": "pump_shotgun",   "cal": "12ga", "slots": "US",    "seed": 703, "fn": build_pump_shotgun},
    {"id": "gun_sgt_tactical",      "name": "SG-T Tactical",     "cat": "pump_shotgun",   "cal": "12ga", "slots": "TU",    "seed": 704, "fn": build_pump_shotgun},
    {"id": "gun_db_side_by_side",   "name": "Side-by-Side DB",   "cat": "double_shotgun", "cal": "12ga", "slots": "",      "seed": 801, "fn": build_double_shotgun},
    {"id": "gun_db_over_under",     "name": "Over-Under DB",     "cat": "double_shotgun", "cal": "12ga", "slots": "T",     "seed": 802, "fn": build_double_shotgun},
    {"id": "gun_db_sawn_off",       "name": "Sawn-Off DB",       "cat": "double_shotgun", "cal": "12ga", "slots": "",      "seed": 803, "fn": build_double_shotgun},
    {"id": "gun_db_coach",          "name": "Coach DB",          "cat": "double_shotgun", "cal": "12ga", "slots": "U",     "seed": 804, "fn": build_double_shotgun},
]


def gun_length_range_cm(spec):
    """Exact Round 4 §2 allowed length range (min_cm, max_cm) for a firearm."""
    gid = spec["id"]
    cat = spec["cat"]
    if cat == "pistol":
        return (17.0, 26.0) if gid == "gun_hx45_heavy" else (17.0, 24.0)
    if cat == "revolver":
        return (15.0, 19.0) if gid == "gun_r6_snub" else (23.0, 34.0)
    if cat == "smg":
        return (28.0, 38.0) if gid == "gun_q9_machine_pistol" else (35.0, 65.0)
    if cat == "hunting_rifle":
        return (100.0, 118.0)
    if cat == "sniper_rifle":
        return (105.0, 125.0)
    if cat == "assault_rifle":
        if gid == "gun_bp3_bullpup":
            return (68.0, 78.0)
        if gid == "gun_ars_short":
            return (50.0, 65.0)
        return (85.0, 100.0)
    if cat == "pump_shotgun":
        return (60.0, 72.0) if gid == "gun_sgs_short" else (95.0, 108.0)
    if cat == "double_shotgun":
        return (42.0, 55.0) if gid == "gun_db_sawn_off" else (100.0, 112.0)
    raise ValueError(f"Unknown category {cat}")


def expected_socket_set(spec):
    return {SLOT_TO_SOCKET[ch] for ch in spec["slots"]}


ATT_SPECS = [
    {"id": "att_suppressor_pistol", "name": "Pistol/SMG Suppressor", "slot": "M", "seed": 901},
    {"id": "att_suppressor_rifle",  "name": "Rifle Suppressor",      "slot": "M", "seed": 902},
    {"id": "att_long_barrel",       "name": "Long Barrel",           "slot": "M", "seed": 903},
    {"id": "att_red_dot",           "name": "Red Dot Sight",         "slot": "T", "seed": 904},
    {"id": "att_scope_2x",          "name": "2x Tactical Scope",     "slot": "T", "seed": 905},
    {"id": "att_scope_4x",          "name": "4x Rifle Scope",        "slot": "T", "seed": 906},
    {"id": "att_scope_8x",          "name": "8x Sniper Scope",       "slot": "T", "seed": 907},
    {"id": "att_vertical_grip",     "name": "Vertical Grip",         "slot": "U", "seed": 908},
    {"id": "att_laser_sight",       "name": "Laser Sight",           "slot": "U", "seed": 909},
    {"id": "att_tactical_light",    "name": "Tactical Light",        "slot": "U", "seed": 910},
    {"id": "att_ext_mag_pistol",    "name": "Ext Mag (Pistol/SMG)",  "slot": "G", "seed": 911},
    {"id": "att_ext_mag_rifle",     "name": "Ext Mag (Rifle)",       "slot": "G", "seed": 912},
    {"id": "att_stock",             "name": "Folding Stock",         "slot": "S", "seed": 913},
]

AMMO_SPECS = [
    {"id": "ammo_9mm",  "name": "9mm Ammo Box",    "size": (0.110, 0.062, 0.032), "body": (0.14, 0.21, 0.34), "band": (0.74, 0.48, 0.07), "trim": (0.82, 0.82, 0.78), "seed": 951},
    {"id": "ammo_45",   "name": ".45 Ammo Box",    "size": (0.126, 0.072, 0.038), "body": (0.15, 0.20, 0.11), "band": (0.64, 0.54, 0.30), "trim": (0.08, 0.09, 0.08), "seed": 952},
    {"id": "ammo_357",  "name": ".357 Ammo Box",   "size": (0.120, 0.068, 0.044), "body": (0.50, 0.35, 0.18), "band": (0.42, 0.06, 0.06), "trim": (0.66, 0.66, 0.70), "seed": 953},
    {"id": "ammo_556",  "name": "5.56mm Ammo Box", "size": (0.134, 0.058, 0.068), "body": (0.11, 0.19, 0.09), "band": (0.72, 0.32, 0.05), "trim": (0.07, 0.09, 0.07), "seed": 954},
    {"id": "ammo_762",  "name": "7.62mm Ammo Box", "size": (0.160, 0.066, 0.080), "body": (0.30, 0.19, 0.10), "band": (0.11, 0.26, 0.12), "trim": (0.70, 0.46, 0.10), "seed": 955},
    {"id": "ammo_12ga", "name": "12ga Shell Box",  "size": (0.118, 0.118, 0.068), "body": (0.46, 0.05, 0.04), "band": (0.76, 0.52, 0.08), "trim": (0.07, 0.08, 0.16), "seed": 956},
]

CATEGORY_SHEETS = [
    ("rp_01_pistol.png",         "REALPILOT PISTOLS (5) — ROUND 4",         "pistol"),
    ("rp_02_revolver.png",       "REALPILOT REVOLVERS (4) — ROUND 4",       "revolver"),
    ("rp_03_smg.png",            "REALPILOT SMGs (4) — ROUND 4",            "smg"),
    ("rp_04_hunting_rifle.png",  "REALPILOT HUNTING RIFLES (5) — ROUND 4",  "hunting_rifle"),
    ("rp_05_sniper_rifle.png",   "REALPILOT SNIPER RIFLES (4) — ROUND 4",   "sniper_rifle"),
    ("rp_06_assault_rifle.png",  "REALPILOT ASSAULT RIFLES (5) — ROUND 4",  "assault_rifle"),
    ("rp_07_pump_shotgun.png",   "REALPILOT PUMP SHOTGUNS (4) — ROUND 4",   "pump_shotgun"),
    ("rp_08_double_shotgun.png", "REALPILOT DOUBLE SHOTGUNS (4) — ROUND 4", "double_shotgun"),
]

ASSEMBLED_COMBOS = [
    ("CR-7 Carbine + Rifle Suppressor + 4x Scope + Vert Grip + Ext Mag", "gun_cr7_carbine", {
        "socket_muzzle": "att_suppressor_rifle",
        "socket_top": "att_scope_4x",
        "socket_under": "att_vertical_grip",
        "socket_magazine": "att_ext_mag_rifle",
    }),
    ("AR-S Short + Rifle Suppressor + 2x Scope + Grip + Ext Mag + Folding Stock", "gun_ars_short", {
        "socket_muzzle": "att_suppressor_rifle",
        "socket_top": "att_scope_2x",
        "socket_under": "att_vertical_grip",
        "socket_magazine": "att_ext_mag_rifle",
        "socket_stock": "att_stock",
    }),
    ("P9 Compact + Pistol Suppressor + Red Dot (Optics Cut) + Laser + Ext Mag", "gun_p9_compact", {
        "socket_muzzle": "att_suppressor_pistol",
        "socket_top": "att_red_dot",
        "socket_under": "att_laser_sight",
        "socket_magazine": "att_ext_mag_pistol",
    }),
    ("S308 Precision + Long Barrel + 8x Scope + Vert Grip + Ext Mag", "gun_s308_precision", {
        "socket_muzzle": "att_long_barrel",
        "socket_top": "att_scope_8x",
        "socket_under": "att_vertical_grip",
        "socket_magazine": "att_ext_mag_rifle",
    }),
]

COMPARE_PAIRS = [
    ("Pistol: K45 Military (.45)",       "gun_k45_military"),
    ("Revolver: R8 Longbarrel (.357)",   "gun_r8_longbarrel"),
    ("Assault: CR-7 Carbine (5.56)",     "gun_cr7_carbine"),
    ("Shotgun: SG-6 Pump (12ga)",        "gun_sg6_pump"),
]

GAME_DISTANCE_GUNS = [
    ("Pistol: K45",          "gun_k45_military"),
    ("Revolver: R8",         "gun_r8_longbarrel"),
    ("SMG: T9 Tactical",     "gun_t9_tactical"),
    ("Hunting: H7 Bolt",     "gun_h7_bolt"),
    ("Sniper: S308",         "gun_s308_precision"),
    ("Assault: CR-7",        "gun_cr7_carbine"),
    ("Pump: SG-6",           "gun_sg6_pump"),
    ("Double: Coach DB",     "gun_db_coach"),
]


# ============================================================ BUILD, SOCKET EXPORT & VERIFY

def export_rp_gun(obj, sockets, spec, max_triangles):
    """Export one realpilot gun mesh + child `socket_*` Empties with the exact same glTF
    settings as realpilot_env_common.export(), enforcing triangle budget, exact slot set,
    and Round 4 §2 length range (without Style A bounds check)."""
    asset = f"items/{spec['id']}"
    count = common.triangles(obj)
    if count > max_triangles:
        raise ValueError(f"{asset}: {count} triangles, budget {max_triangles}")

    expected = expected_socket_set(spec)
    actual = set(sockets.keys())
    if actual != expected:
        raise ValueError(f"{asset}: sockets {sorted(actual)} != expected {sorted(expected)}")

    low, high = common.bounds(obj)
    length_cm = (high.z - low.z) * 100.0
    min_cm, max_cm = gun_length_range_cm(spec)
    if not (min_cm <= length_cm <= max_cm):
        raise ValueError(f"{asset}: length {length_cm:.1f} cm outside Round 4 §2 range [{min_cm:.0f}, {max_cm:.0f}] cm")

    keys = ",".join(mat.name[3:] for mat in obj.data.materials)
    common.collapse_surfaces(obj)

    empties = []
    for sname in sorted(sockets):
        emp = bpy.data.objects.new(sname, None)
        emp.empty_display_type = "PLAIN_AXES"
        emp.empty_display_size = 0.018
        emp.parent = obj
        emp.location = sockets[sname]
        emp.rotation_euler = (0.0, 0.0, 0.0)
        emp.scale = (1.0, 1.0, 1.0)
        bpy.context.scene.collection.objects.link(emp)
        empties.append(emp)
    bpy.context.view_layer.update()

    path = common.ENV / (asset + ".glb")
    path.parent.mkdir(parents=True, exist_ok=True)
    for other in bpy.context.scene.objects:
        other.select_set(other == obj or other in empties)
    bpy.context.view_layer.objects.active = obj

    res = bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", use_selection=True, export_apply=True,
        export_yup=True, export_image_format="NONE", export_materials="EXPORT",
        export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_active_vertex_color_when_no_material=True,
        export_normals=True, export_tangents=False, export_texcoords=True,
        export_animations=False, export_cameras=False, export_lights=False)
    if res != {"FINISHED"}:
        raise RuntimeError(f"{asset}: glTF export failed: {res}")

    for emp in empties:
        bpy.data.objects.remove(emp, do_unlink=True)

    slots = ",".join(mat.name for mat in obj.data.materials)
    return (f"{asset}: {count} tris, len={length_cm:.1f}cm [{min_cm:.0f}-{max_cm:.0f}], "
            f"sockets={sorted(sockets.keys())}, surf={slots} (keys {keys})")


def build_all(only_set=None):
    common.reset_scene()
    RP_ITEMS.mkdir(parents=True, exist_ok=True)
    built = 0

    for spec in GUN_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        piece = spec["fn"](spec)
        obj = piece.build(ao=0.66, ao_distance=0.14, with_floor=False)
        line = export_rp_gun(obj, piece.sockets, spec, MAX_TRIS_GUN)
        print(f"[BUILD-RP] {line}")
        common.remove(obj)
        built += 1

    for spec in ATT_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        piece = build_attachment(spec)
        obj = piece.build(ao=0.62, ao_distance=0.10, with_floor=False)
        line = common.export(obj, f"items/{spec['id']}", MAX_TRIS_ATT, check=True)
        print(f"[BUILD-RP] {line}")
        common.remove(obj)
        built += 1

    for spec in AMMO_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        piece = build_ammo(spec)
        obj = piece.build(ao=0.56, ao_distance=0.08, with_floor=True, center_ground=True)
        line = common.export(obj, f"items/{spec['id']}", MAX_TRIS_AMMO, check=True)
        print(f"[BUILD-RP] {line}")
        common.remove(obj)
        built += 1

    print(f"[BUILD-RP] Completed {built} realpilot models (all gun lengths/sockets & att/ammo bounds passed).")


def _reimport_check_glb(glb_path, expected_sockets=None):
    """Re-import exported GLB in Blender to verify 1 MeshInstance, 1 surface `rp_opaque`,
    and exact child socket Empty name set."""
    before = set(bpy.context.scene.objects)
    res = bpy.ops.import_scene.gltf(filepath=str(glb_path.resolve()))
    if res != {"FINISHED"}:
        raise RuntimeError(f"{glb_path.name}: re-import failed: {res}")
    added = list(set(bpy.context.scene.objects) - before)
    meshes = [o for o in added if o.type == "MESH"]
    empties = [o for o in added if o.type == "EMPTY"]
    try:
        if len(meshes) != 1:
            raise RuntimeError(f"{glb_path.name}: re-import expected 1 MESH, found {len(meshes)}")
        m = meshes[0]
        mat_names = [mat.name for mat in m.data.materials]
        if len(mat_names) != 1 or not mat_names[0].startswith("rp_opaque"):
            raise RuntimeError(f"{glb_path.name}: re-import expected 1 material 'rp_opaque', found {mat_names}")
        if expected_sockets is not None:
            found_sockets = set()
            for emp in empties:
                base = emp.name.split(".")[0]
                if emp.parent != m:
                    raise RuntimeError(f"{glb_path.name}: socket '{base}' is not a child of mesh '{m.name}'")
                found_sockets.add(base)
            if found_sockets != expected_sockets:
                raise RuntimeError(
                    f"{glb_path.name}: re-import sockets {sorted(found_sockets)} != expected {sorted(expected_sockets)}"
                )
    finally:
        for o in added:
            data = o.data if o.type == "MESH" else None
            bpy.data.objects.remove(o, do_unlink=True)
            if data is not None and data.users == 0:
                bpy.data.meshes.remove(data)


def inspect_rp_glb(glb_path, max_triangles, kind="gun", spec=None):
    """Verify exported realpilot GLB strictly meets realpilot_env.gd + Round 4 rules."""
    raw = glb_path.read_bytes()
    if raw[:4] != b"glTF":
        raise RuntimeError(f"{glb_path.name}: invalid GLB header")
    jlen = struct.unpack_from("<I", raw, 12)[0]
    g = json.loads(raw[20:20 + jlen].decode("utf-8"))
    if g.get("images") or g.get("textures"):
        raise RuntimeError(f"{glb_path.name}: embedded images/textures forbidden in realpilot GLB")
    meshes = g.get("meshes", [])
    if len(meshes) != 1:
        raise RuntimeError(f"{glb_path.name}: expected 1 mesh, found {len(meshes)}")
    primitives = meshes[0].get("primitives", [])
    if len(primitives) != 1:
        raise RuntimeError(f"{glb_path.name}: expected 1 primitive/surface, found {len(primitives)}")
    mats = g.get("materials", [])
    if len(mats) != 1 or mats[0].get("name") != "rp_opaque":
        raise RuntimeError(f"{glb_path.name}: expected 1 material named 'rp_opaque', found {[m.get('name') for m in mats]}")
    prim = primitives[0]
    attrs = prim.get("attributes", {})
    if "COLOR_0" not in attrs:
        raise RuntimeError(f"{glb_path.name}: missing COLOR_0 vertex colors")
    accessors = g.get("accessors", [])
    tris = accessors[prim["indices"]]["count"] // 3
    if tris <= 0 or tris > max_triangles:
        raise RuntimeError(f"{glb_path.name}: {tris} triangles out of range 1..{max_triangles}")
    p_acc = accessors[attrs["POSITION"]]
    pos_min, pos_max = list(p_acc["min"]), list(p_acc["max"])
    size = tuple(round(pos_max[i] - pos_min[i], 4) for i in range(3))

    # Decode COLOR_0 alpha directly from binary chunk to verify every layer index is valid opaque
    bin_offset = 20 + jlen + 8
    c_acc = accessors[attrs["COLOR_0"]]
    bv = g["bufferViews"][c_acc["bufferView"]]
    start = bin_offset + bv.get("byteOffset", 0) + c_acc.get("byteOffset", 0)
    count = c_acc["count"]
    ctype = c_acc["componentType"]
    layer_indices = set()
    if ctype == 5123:  # UNSIGNED_SHORT normalized VEC4
        stride = bv.get("byteStride", 8)
        for i in range(count):
            a_u16 = struct.unpack_from("<H", raw, start + i * stride + 6)[0]
            layer_indices.add(round((a_u16 / 65535.0) * 255.0))
    elif ctype == 5126:  # FLOAT VEC4
        stride = bv.get("byteStride", 16)
        for i in range(count):
            a_f = struct.unpack_from("<f", raw, start + i * stride + 12)[0]
            layer_indices.add(round(a_f * 255.0))
    elif ctype == 5121:  # UNSIGNED_BYTE normalized VEC4
        stride = bv.get("byteStride", 4)
        for i in range(count):
            layer_indices.add(raw[start + i * stride + 3])
    else:
        raise RuntimeError(f"{glb_path.name}: unsupported COLOR_0 componentType {ctype}")

    max_opaque = len(common.OPAQUE_KEYS) - 1
    bad = [idx for idx in layer_indices if idx < 0 or idx > max_opaque]
    if bad:
        raise RuntimeError(f"{glb_path.name}: invalid opaque layer indices {bad}")
    used_keys = sorted(common.OPAQUE_KEYS[idx] for idx in layer_indices)

    max_diff = 0.0
    found_sockets = []
    if kind == "gun":
        length_cm = round((pos_max[2] - pos_min[2]) * 100.0, 2)
        min_cm, max_cm = gun_length_range_cm(spec)
        if not (min_cm <= length_cm <= max_cm):
            raise RuntimeError(f"{glb_path.name}: length {length_cm:.1f}cm outside [{min_cm:.0f}, {max_cm:.0f}]cm")
        if pos_min[2] >= -0.05:
            raise RuntimeError(f"{glb_path.name}: muzzle must point along Godot -Z (pos_min[2]={pos_min[2]:.3f})")
        # Inspect socket nodes in raw glTF JSON
        nodes = g.get("nodes", [])
        mesh_nodes = [n for n in nodes if "mesh" in n]
        if len(mesh_nodes) != 1:
            raise RuntimeError(f"{glb_path.name}: expected 1 mesh node, found {len(mesh_nodes)}")
        sock_nodes = [n for n in nodes if "mesh" not in n and n.get("name", "").startswith("socket_")]
        for sn in sock_nodes:
            rot = sn.get("rotation", [0.0, 0.0, 0.0, 1.0])
            if abs(rot[0]) > 1e-4 or abs(rot[1]) > 1e-4 or abs(rot[2]) > 1e-4 or abs(abs(rot[3]) - 1.0) > 1e-4:
                raise RuntimeError(f"{glb_path.name}: socket {sn['name']} has non-identity rotation {rot}")
            found_sockets.append(sn["name"])
        exp = expected_socket_set(spec)
        if set(found_sockets) != exp:
            raise RuntimeError(f"{glb_path.name}: JSON sockets {sorted(found_sockets)} != expected {sorted(exp)}")
        # Re-import into Blender to confirm 1 MeshInstance, 1 surface rp_opaque, and child Empties
        _reimport_check_glb(glb_path, expected_sockets=exp)
    else:
        # Attachments & ammo: keep strict Style A bounds check
        sa_path = STYLE_A_ITEMS / glb_path.name
        if not sa_path.exists():
            raise RuntimeError(f"{glb_path.name}: matching Style A GLB missing at {sa_path}")
        sa_raw = sa_path.read_bytes()
        sa_jlen = struct.unpack_from("<I", sa_raw, 12)[0]
        sa_g = json.loads(sa_raw[20:20 + sa_jlen].decode("utf-8"))
        sa_pacc = sa_g["accessors"][sa_g["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
        sa_min, sa_max = sa_pacc["min"], sa_pacc["max"]
        for ax in range(3):
            sz = sa_max[ax] - sa_min[ax]
            tol = max(common.BOUNDS_TOLERANCE_M, sz * common.BOUNDS_TOLERANCE_FRACTION)
            for mine, theirs in ((pos_min[ax], sa_min[ax]), (pos_max[ax], sa_max[ax])):
                diff = abs(mine - theirs)
                max_diff = max(max_diff, diff)
                if diff > tol:
                    raise RuntimeError(f"{glb_path.name}: axis {ax} diff {diff:.4f}m > tol {tol:.4f}m")
        _reimport_check_glb(glb_path, expected_sockets=None)

    return {
        "id": glb_path.stem,
        "kind": kind,
        "triangles": tris,
        "surface": mats[0]["name"],
        "layers": used_keys,
        "size_godot": size,
        "length_cm": round(size[2] * 100.0, 1),
        "sockets": sorted(found_sockets),
        "max_bounds_diff_m": round(max_diff, 4),
    }


def verify_all(only_set=None):
    common.reset_scene()
    reports = []
    max_by_kind = {"gun": 0, "att": 0, "ammo": 0}
    max_by_cat = {}
    max_diff_att_ammo = 0.0

    for spec in GUN_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        path = RP_ITEMS / f"{spec['id']}.glb"
        if not path.exists():
            raise RuntimeError(f"Missing realpilot GLB: {path}")
        info = inspect_rp_glb(path, MAX_TRIS_GUN, kind="gun", spec=spec)
        info["cat"] = spec["cat"]
        info["name"] = spec["name"]
        info["cal"] = spec["cal"]
        info["slots"] = spec["slots"]
        max_by_kind["gun"] = max(max_by_kind["gun"], info["triangles"])
        max_by_cat[spec["cat"]] = max(max_by_cat.get(spec["cat"], 0), info["triangles"])
        reports.append(info)
        min_cm, max_cm = gun_length_range_cm(spec)
        print(f"[VERIFY-RP] {info['id']:24s} tris={info['triangles']:4d} len={info['length_cm']:5.1f}cm "
              f"[{min_cm:3.0f}-{max_cm:3.0f}] sockets={','.join(info['sockets']) or '(none)'}")

    for spec in ATT_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        path = RP_ITEMS / f"{spec['id']}.glb"
        if not path.exists():
            raise RuntimeError(f"Missing realpilot GLB: {path}")
        info = inspect_rp_glb(path, MAX_TRIS_ATT, kind="att", spec=spec)
        info["name"] = spec["name"]
        info["slot"] = spec["slot"]
        max_by_kind["att"] = max(max_by_kind["att"], info["triangles"])
        max_diff_att_ammo = max(max_diff_att_ammo, info["max_bounds_diff_m"])
        reports.append(info)
        print(f"[VERIFY-RP] {info['id']:24s} tris={info['triangles']:4d} surf={info['surface']} "
              f"diff={info['max_bounds_diff_m']*1000:4.1f}mm")

    for spec in AMMO_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        path = RP_ITEMS / f"{spec['id']}.glb"
        if not path.exists():
            raise RuntimeError(f"Missing realpilot GLB: {path}")
        info = inspect_rp_glb(path, MAX_TRIS_AMMO, kind="ammo", spec=spec)
        info["name"] = spec["name"]
        max_by_kind["ammo"] = max(max_by_kind["ammo"], info["triangles"])
        max_diff_att_ammo = max(max_diff_att_ammo, info["max_bounds_diff_m"])
        reports.append(info)
        print(f"[VERIFY-RP] {info['id']:24s} tris={info['triangles']:4d} surf={info['surface']} "
              f"diff={info['max_bounds_diff_m']*1000:4.1f}mm")

    print(f"[SUMMARY-RP] Verified {len(reports)} realpilot GLBs (re-import + JSON: 1 mesh, 1 surface rp_opaque, exact sockets) | "
          f"max tris: gun={max_by_kind['gun']}/{MAX_TRIS_GUN}, att={max_by_kind['att']}/{MAX_TRIS_ATT}, "
          f"ammo={max_by_kind['ammo']}/{MAX_TRIS_AMMO} | att/ammo max bounds diff={max_diff_att_ammo*1000:.1f}mm")
    return reports


# ============================================================ OVERCAST PBR PREVIEW RENDERER

def _get_rp_preview_material(layer_idx, vcol_name="Color"):
    """Build a Blender EEVEE material that mirrors Godot's realpilot_env.gdshaderinc."""
    row = common.LAYERS["opaque"][layer_idx]
    key = row["key"]
    mat_name = f"rp_prev_{layer_idx:02d}_{key}_{vcol_name}"
    existing = bpy.data.materials.get(mat_name)
    if existing is not None:
        return existing

    mat = bpy.data.materials.new(mat_name)
    if not mat.node_tree:
        mat.use_nodes = True
    mat.use_backface_culling = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = float(row.get("roughness", 0.9))
    bsdf.inputs["Metallic"].default_value = float(row.get("metallic", 0.0))

    vc = nodes.new("ShaderNodeVertexColor")
    vc.layer_name = vcol_name

    tint = tuple(float(v) for v in row.get("tint", [1.0, 1.0, 1.0]))
    special = row.get("special", "")
    tex_name = row.get("texture", "")

    if special == "plain" or not tex_name:
        mul_tint = nodes.new("ShaderNodeVectorMath")
        mul_tint.operation = "MULTIPLY"
        mul_tint.inputs[1].default_value = tint
        links.new(vc.outputs["Color"], mul_tint.inputs[0])
        links.new(mul_tint.outputs["Vector"], bsdf.inputs["Base Color"])
        return mat

    tex_path = None
    for ext in ("jpg", "png"):
        cand = common.TEXTURES / f"{tex_name}_albedo.{ext}"
        if cand.exists():
            tex_path = cand.resolve()
            break
    if tex_path is None:
        links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        return mat

    metres = float(row.get("metres", 1.0))
    inv_m = 1.0 / max(0.05, metres)
    rotate = bool(row.get("rotate", False))

    tc = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (inv_m, inv_m, inv_m)
    if rotate:
        mapping.inputs["Rotation"].default_value = (math.pi * 0.5, 0.0, 0.0)
    links.new(tc.outputs["Object"], mapping.inputs["Vector"])

    img_node = nodes.new("ShaderNodeTexImage")
    img_node.image = bpy.data.images.load(str(tex_path), check_existing=True)
    img_node.projection = "BOX"
    img_node.projection_blend = 0.05
    links.new(mapping.outputs["Vector"], img_node.inputs["Vector"])

    det_map = nodes.new("ShaderNodeMapping")
    det_map.inputs["Scale"].default_value = (inv_m * 4.7, inv_m * 4.7, inv_m * 4.7)
    det_map.inputs["Location"].default_value = (0.37, 0.61, 0.19)
    if rotate:
        det_map.inputs["Rotation"].default_value = (math.pi * 0.5, 0.0, 0.0)
    links.new(tc.outputs["Object"], det_map.inputs["Vector"])

    det_img = nodes.new("ShaderNodeTexImage")
    det_img.image = img_node.image
    det_img.projection = "BOX"
    det_img.projection_blend = 0.05
    links.new(det_map.outputs["Vector"], det_img.inputs["Vector"])

    det_bw = nodes.new("ShaderNodeRGBToBW")
    links.new(det_img.outputs["Color"], det_bw.inputs["Color"])
    det_adj = nodes.new("ShaderNodeMapRange")
    det_adj.inputs["From Min"].default_value = 0.0
    det_adj.inputs["From Max"].default_value = 0.45
    det_adj.inputs["To Min"].default_value = 0.80
    det_adj.inputs["To Max"].default_value = 1.22
    links.new(det_bw.outputs["Val"], det_adj.inputs["Value"])

    mul_tint = nodes.new("ShaderNodeVectorMath")
    mul_tint.operation = "MULTIPLY"
    mul_tint.inputs[1].default_value = tint
    links.new(img_node.outputs["Color"], mul_tint.inputs[0])

    mul_det = nodes.new("ShaderNodeVectorMath")
    mul_det.operation = "SCALE"
    links.new(mul_tint.outputs["Vector"], mul_det.inputs[0])
    links.new(det_adj.outputs["Result"], mul_det.inputs["Scale"])

    mul_vc = nodes.new("ShaderNodeVectorMath")
    mul_vc.operation = "MULTIPLY"
    links.new(mul_det.outputs["Vector"], mul_vc.inputs[0])
    links.new(vc.outputs["Color"], mul_vc.inputs[1])

    links.new(mul_vc.outputs["Vector"], bsdf.inputs["Base Color"])
    return mat


def _apply_rp_preview_materials(obj):
    mesh = obj.data
    if not mesh.color_attributes:
        return
    ca = mesh.color_attributes[0]
    vcol_name = ca.name
    poly_layers = []
    unique = []
    for poly in mesh.polygons:
        a = ca.data[poly.loop_indices[0]].color[3]
        idx = max(0, min(len(common.OPAQUE_KEYS) - 1, round(a * 255.0)))
        poly_layers.append(idx)
        if idx not in unique:
            unique.append(idx)
    mesh.materials.clear()
    for idx in unique:
        mesh.materials.append(_get_rp_preview_material(idx, vcol_name=vcol_name))
    for poly, idx in zip(mesh.polygons, poly_layers):
        poly.material_index = unique.index(idx)


def _import_rp_glb(glb_path, apply_rp_shader=True):
    """Import a realpilot GLB, apply textured preview shader, and return (mesh_obj, sockets_dict, added)."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(glb_path.resolve()))
    added = list(set(bpy.context.scene.objects) - before)
    mesh_obj = None
    sockets = {}
    for obj in added:
        if obj.type == "MESH":
            mesh_obj = obj
            if apply_rp_shader:
                _apply_rp_preview_materials(obj)
        elif obj.type == "EMPTY":
            sockets[obj.name.split(".")[0]] = obj
    return mesh_obj, sockets, added


def _point_at(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def _setup_overcast_scene(title, width=1920, height=1080):
    old = bpy.context.scene
    scene = bpy.data.scenes.new(title)
    bpy.context.window.scene = scene
    bpy.data.scenes.remove(old)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)

    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 48
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "AgX"

    world = bpy.data.worlds.new("OvercastDay")
    if not world.node_tree:
        world.use_nodes = True
    wnodes = world.node_tree.nodes
    wlinks = world.node_tree.links
    bg = wnodes.get("Background")
    bg.inputs["Strength"].default_value = 1.05

    tc = wnodes.new("ShaderNodeTexCoord")
    sep = wnodes.new("ShaderNodeSeparateXYZ")
    wlinks.new(tc.outputs["Generated"], sep.inputs["Vector"])

    ramp = wnodes.new("ShaderNodeValToRGB")
    elts = ramp.color_ramp.elements
    elts[0].position = 0.0
    elts[0].color = (0.14, 0.16, 0.18, 1.0)
    elts[1].position = 0.50
    elts[1].color = (0.58, 0.63, 0.70, 1.0)
    e_top = ramp.color_ramp.elements.new(0.85)
    e_top.color = (0.82, 0.87, 0.94, 1.0)
    wlinks.new(sep.outputs["Z"], ramp.inputs["Fac"])
    wlinks.new(ramp.outputs["Color"], bg.inputs["Color"])
    scene.world = world
    return scene


def _add_overcast_lights(scene, target=(0.0, 0.0, 0.0), scale=1.0):
    def area(name, pos, power, size, color):
        lt = bpy.data.lights.new(name, "AREA")
        lt.energy = power * (scale * scale)
        lt.shape = "RECTANGLE"
        lt.size = size * scale
        lt.size_y = size * 0.72 * scale
        lt.color = color
        o = bpy.data.objects.new(name, lt)
        scene.collection.objects.link(o)
        o.location = pos
        _point_at(o, target)

    tx, ty, tz = target
    area("OvercastTop",  (tx + 2.2 * scale, ty + 0.8 * scale, tz + 3.2 * scale), 310, 4.2, (0.94, 0.96, 1.00))
    area("CloudFill",    (tx + 3.4 * scale, ty - 1.8 * scale, tz + 0.4 * scale), 150, 4.5, (0.82, 0.88, 0.96))
    area("EdgeRim",      (tx - 1.8 * scale, ty + 0.6 * scale, tz + 2.2 * scale), 220, 3.6, (0.90, 0.95, 1.00))


def _flat_mat(name, rgba):
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = 0.92
    bsdf.inputs["Metallic"].default_value = 0.0
    return mat


def _bounds_blender(obj):
    pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    low = Vector(tuple(min(p[i] for p in pts) for i in range(3)))
    high = Vector(tuple(max(p[i] for p in pts) for i in range(3)))
    return low, high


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


def render_rp_category_sheet(title, entries, out_path):
    """Uniform-scale side-profile sheet of realpilot guns under overcast daylight."""
    scene = _setup_overcast_scene(title, 1920, 1080)
    n = len(entries)
    loaded = []
    max_len, max_h = 0.01, 0.01
    for item_id, label, slots_str in entries:
        mesh_obj, _, _ = _import_rp_glb(RP_ITEMS / f"{item_id}.glb", apply_rp_shader=True)
        low, high = _bounds_blender(mesh_obj)
        size = high - low
        max_len = max(max_len, size.y)
        max_h = max(max_h, size.z)
        mesh_obj.data.calc_loop_triangles()
        tris = len(mesh_obj.data.loop_triangles)
        loaded.append((item_id, label, slots_str, mesh_obj, low, high, size, tris))

    use_two_cols = (max_len < 0.42 and n >= 4)
    cols = 2 if use_two_cols else 1
    rows = math.ceil(n / cols)
    pad_y = max(0.09, max_len * 0.16)
    pad_z = max(0.065, max_h * 0.52)
    cell_y = max(max_len + pad_y * 2.0, 0.96 if not use_two_cols else 0.40)
    cell_z = max_h + pad_z
    total_y = cols * cell_y + 0.14
    total_z = rows * cell_z + cell_z * 0.78
    aspect = 16.0 / 9.0
    ortho_w = max(total_y, total_z * aspect)
    ortho_h = ortho_w / aspect

    bg_mat = _flat_mat("Backdrop", (0.17, 0.19, 0.22, 1.0))
    panel_mat = _flat_mat("Panel", (0.27, 0.30, 0.34, 1.0))
    ink_mat = _flat_mat("Ink", (0.95, 0.96, 0.98, 1.0))
    sub_mat = _flat_mat("SubInk", (0.72, 0.78, 0.85, 1.0))

    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-0.35, 0.0, 0.0), rotation=(0.0, math.pi / 2, 0.0))
    wall = bpy.context.active_object
    wall.scale = (ortho_h * 1.4, ortho_w * 1.4, 1.0)
    wall.data.materials.append(bg_mat)

    title_z = ortho_h * 0.445
    _add_side_text(scene, title, -ortho_w * 0.46, title_z, ortho_h * 0.032, ink_mat, align="LEFT")
    _add_side_text(scene, "REALISTIC PROPORTIONS  |  EMBEDDED SOCKETS  |  OVERCAST DAYLIGHT",
                   ortho_w * 0.46, title_z, ortho_h * 0.015, sub_mat, align="RIGHT")

    label_font = ortho_h * (0.0122 if use_two_cols else 0.0145)
    grid_h = rows * cell_z
    top_z = (grid_h * 0.5 - cell_z * 0.5) - ortho_h * 0.035

    for idx, (item_id, label, slots_str, mesh_obj, low, high, size, tris) in enumerate(loaded):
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
        mesh_obj.location += Vector((0.0, cy - center_y, cz + cell_z * 0.08 - center_z))

        slot_tag = f"[{slots_str}]" if slots_str else "[none]"
        info = f"{label} ({item_id}) | {size.y * 100:.1f}cm | {slot_tag} | {tris} tris"
        _add_side_text(scene, info, cy - cell_y * 0.44, cz - cell_z * 0.35, label_font, ink_mat, align="LEFT")

    cam_data = bpy.data.cameras.new("Camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_w
    cam = bpy.data.objects.new("Camera", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (4.0, 0.0, 0.0)
    cam.rotation_euler = (math.pi / 2, 0.0, math.pi / 2)
    scene.camera = cam
    _add_overcast_lights(scene, (0.0, 0.0, 0.0), scale=1.0)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(out_path)
    if bpy.ops.render.render(write_still=True) != {"FINISHED"}:
        raise RuntimeError(f"Render failed for {out_path}")


def render_rp_grid_sheet(title, entries, out_path, columns=5, yaw_deg=-28.0, pitch_deg=15.0):
    scene = _setup_overcast_scene(title, 1920, 1080)
    n = len(entries)
    rows = math.ceil(n / columns)
    ortho_w = 8.0
    ortho_h = ortho_w * 9.0 / 16.0
    pitch_y = 7.4 / columns
    pitch_z = min(1.55, 3.65 / rows)
    top_z = 1.68 - pitch_z * 0.5

    bg_mat = _flat_mat("Backdrop", (0.17, 0.19, 0.22, 1.0))
    panel_mat = _flat_mat("Panel", (0.27, 0.30, 0.34, 1.0))
    ink_mat = _flat_mat("Ink", (0.95, 0.96, 0.98, 1.0))
    sub_mat = _flat_mat("SubInk", (0.72, 0.78, 0.85, 1.0))

    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-1.5, 0.0, 0.0), rotation=(0.0, math.pi / 2, 0.0))
    wall = bpy.context.active_object
    wall.scale = (ortho_h * 1.4, ortho_w * 1.4, 1.0)
    wall.data.materials.append(bg_mat)

    _add_side_text(scene, title, -3.65, 2.02, 0.165, ink_mat, align="LEFT", x=-1.40)
    _add_side_text(scene, "REALPILOT LAYERS (rp_opaque)  |  OVERCAST DAYLIGHT",
                   3.65, 2.02, 0.088, sub_mat, align="RIGHT", x=-1.40)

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

        mesh_obj, _, _ = _import_rp_glb(RP_ITEMS / f"{item_id}.glb", apply_rp_shader=True)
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
        mesh_obj.data.calc_loop_triangles()
        tris = len(mesh_obj.data.loop_triangles)
        _add_side_text(scene, f"{label}", cy, cz - pitch_z * 0.31, 0.086, ink_mat, align="CENTER", x=-1.40)
        _add_side_text(scene, f"{item_id}  ({tris} tris)", cy, cz - pitch_z * 0.40, 0.064, sub_mat, align="CENTER", x=-1.40)

    cam_data = bpy.data.cameras.new("Camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_w
    cam = bpy.data.objects.new("Camera", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (6.0, 0.0, 0.0)
    cam.rotation_euler = (math.pi / 2, 0.0, math.pi / 2)
    scene.camera = cam
    _add_overcast_lights(scene, (0.0, 0.0, 0.0), scale=1.5)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(out_path)
    if bpy.ops.render.render(write_still=True) != {"FINISHED"}:
        raise RuntimeError(f"Render failed for {out_path}")


def render_rp_assembled_sheet(title, combos, out_path):
    """Mount realpilot attachments directly onto the REALPILOT gun GLB's own child socket_* Empties."""
    scene = _setup_overcast_scene(title, 1920, 1080)
    bg_mat = _flat_mat("Backdrop", (0.17, 0.19, 0.22, 1.0))
    panel_mat = _flat_mat("Panel", (0.27, 0.30, 0.34, 1.0))
    ink_mat = _flat_mat("Ink", (0.95, 0.96, 0.98, 1.0))
    sub_mat = _flat_mat("SubInk", (0.72, 0.78, 0.85, 1.0))

    assembled = []
    max_len, max_h = 0.01, 0.01
    for label, gun_id, mount_map in combos:
        gun_mesh, rp_sockets, _ = _import_rp_glb(RP_ITEMS / f"{gun_id}.glb", apply_rp_shader=True)
        bpy.context.view_layer.update()
        group_objs = [gun_mesh]
        pts = [gun_mesh.matrix_world @ v.co for v in gun_mesh.data.vertices]
        for sname, att_id in mount_map.items():
            if sname not in rp_sockets:
                raise RuntimeError(f"Assembled RP: {gun_id} missing embedded realpilot socket {sname}")
            att_mesh, _, _ = _import_rp_glb(RP_ITEMS / f"{att_id}.glb", apply_rp_shader=True)
            att_mesh.parent = gun_mesh
            att_mesh.location = rp_sockets[sname].location.copy()
            bpy.context.view_layer.update()
            group_objs.append(att_mesh)
            pts.extend(att_mesh.matrix_world @ v.co for v in att_mesh.data.vertices)
        low = Vector(tuple(min(p[i] for p in pts) for i in range(3)))
        high = Vector(tuple(max(p[i] for p in pts) for i in range(3)))
        size = high - low
        max_len = max(max_len, size.y)
        max_h = max(max_h, size.z)
        assembled.append((label, gun_id, gun_mesh, low, high, size))

    rows = len(combos)
    pad_y = max(0.14, max_len * 0.12)
    pad_z = max(0.075, max_h * 0.44)
    cell_y = max(max_len + pad_y * 2.0, 1.75)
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

    _add_side_text(scene, title, -ortho_w * 0.46, ortho_h * 0.445, ortho_h * 0.028, ink_mat, align="LEFT", x=-0.38)
    _add_side_text(scene, "MOUNTED ON EMBEDDED REALPILOT SOCKETS",
                   ortho_w * 0.46, ortho_h * 0.445, ortho_h * 0.015, sub_mat, align="RIGHT", x=-0.38)

    grid_h = rows * cell_z
    top_z = (grid_h * 0.5 - cell_z * 0.5) - ortho_h * 0.035
    for idx, (label, gun_id, gun_mesh, low, high, size) in enumerate(assembled):
        cz = top_z - idx * cell_z
        bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-0.42, 0.0, cz), rotation=(0.0, math.pi / 2, 0.0))
        card = bpy.context.active_object
        card.scale = (cell_z * 0.90, cell_y * 0.96, 1.0)
        card.data.materials.append(panel_mat)

        center_y = 0.5 * (low.y + high.y)
        center_z = 0.5 * (low.z + high.z)
        gun_mesh.location += Vector((0.0, -center_y, cz + cell_z * 0.08 - center_z))
        _add_side_text(scene, label, 0.0, cz - cell_z * 0.36, ortho_h * 0.0155, ink_mat, align="CENTER", x=-0.38)

    cam_data = bpy.data.cameras.new("Camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_w
    cam = bpy.data.objects.new("Camera", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (4.5, 0.0, 0.0)
    cam.rotation_euler = (math.pi / 2, 0.0, math.pi / 2)
    scene.camera = cam
    _add_overcast_lights(scene, (0.0, 0.0, 0.0), scale=1.2)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(out_path)
    if bpy.ops.render.render(write_still=True) != {"FINISHED"}:
        raise RuntimeError(f"Render failed for {out_path}")


def render_rp_closeup_sheet(out_path):
    """4-panel 3/4 hero close-up showcasing Round 4 proportions, optics cut, sculpted stocks,
    ejector shroud, curved 30-rd mag, and dark matte vs blued steel material contrast."""
    scene = _setup_overcast_scene("REALPILOT CLOSE-UPS R4", 1920, 1080)
    bg_mat = _flat_mat("Backdrop", (0.15, 0.17, 0.20, 1.0))
    panel_mat = _flat_mat("Panel", (0.27, 0.30, 0.34, 1.0))
    ink_mat = _flat_mat("Ink", (0.95, 0.96, 0.98, 1.0))
    sub_mat = _flat_mat("SubInk", (0.72, 0.78, 0.85, 1.0))

    ortho_w = 8.0
    ortho_h = ortho_w * 9.0 / 16.0
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-1.8, 0.0, 0.0), rotation=(0.0, math.pi / 2, 0.0))
    wall = bpy.context.active_object
    wall.scale = (ortho_h * 1.4, ortho_w * 1.4, 1.0)
    wall.data.materials.append(bg_mat)

    _add_side_text(scene, "HERO CLOSE-UP — ROUND 4 (3/4 VIEW)", -3.72, 2.02, 0.160, ink_mat, align="LEFT", x=-1.65)
    _add_side_text(scene, "REAL PROPORTIONS  |  OPTICS CUT  |  SCULPTED STOCKS  |  CONTRAST",
                   3.72, 2.02, 0.085, sub_mat, align="RIGHT", x=-1.65)

    panels = [
        ("K45 Military (.45) — 1:1 Slide:Frame, Optics Plate, 18deg Grip + Beavertail",
         "gun_k45_military", {}, -1.90,  0.86, -30.0, 16.0),
        ("R8 Longbarrel (.357) — Topstrap, Ejector Shroud, Rounded Walnut Grip",
         "gun_r8_longbarrel", {},  1.90,  0.86, -34.0, 16.0),
        ("CR-7 Carbine + 4x Scope — Sculpted Stock, 30rd 5.56 Mag, Dust Cover",
         "gun_cr7_carbine", {"socket_top": "att_scope_4x"}, -1.90, -0.96, -26.0, 15.0),
        ("Coach Double Shotgun (12ga) — Sculpted Walnut Comb & Wrist, Break Hinge",
         "gun_db_coach", {},  1.90, -0.96, -32.0, 17.0),
    ]
    col_w, row_h = 3.64, 1.70

    for label, gun_id, mount_map, cy, cz, yaw_deg, pitch_deg in panels:
        bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-1.72, cy, cz), rotation=(0.0, math.pi / 2, 0.0))
        card = bpy.context.active_object
        card.scale = (row_h * 0.96, col_w * 0.98, 1.0)
        card.data.materials.append(panel_mat)

        gun_mesh, rp_sockets, _ = _import_rp_glb(RP_ITEMS / f"{gun_id}.glb", apply_rp_shader=True)
        bpy.context.view_layer.update()
        objs = [gun_mesh]
        for sname, att_id in mount_map.items():
            att_mesh, _, _ = _import_rp_glb(RP_ITEMS / f"{att_id}.glb", apply_rp_shader=True)
            att_mesh.location = rp_sockets[sname].location.copy()
            objs.append(att_mesh)

        pivot = bpy.data.objects.new(f"pivot_{gun_id}", None)
        scene.collection.objects.link(pivot)
        for o in objs:
            o.parent = pivot
        bpy.context.view_layer.update()

        rot_mat = Matrix.Rotation(math.radians(yaw_deg), 4, "Z") @ Matrix.Rotation(math.radians(pitch_deg), 4, "Y")
        pts = [rot_mat @ (o.matrix_world @ v.co) for o in objs for v in o.data.vertices]
        low = Vector(tuple(min(p[i] for p in pts) for i in range(3)))
        high = Vector(tuple(max(p[i] for p in pts) for i in range(3)))
        size = high - low
        scale = min((col_w * 0.84) / max(0.05, size.y), (row_h * 0.68) / max(0.05, size.z))
        center = (low + high) * 0.5
        pivot.rotation_mode = "XYZ"
        pivot.rotation_euler = rot_mat.to_euler()
        pivot.scale = (scale, scale, scale)
        pivot.location = (0.0, cy - center.y * scale, cz + row_h * 0.06 - center.z * scale)

        _add_side_text(scene, label, cy, cz - row_h * 0.40, 0.068, ink_mat, align="CENTER", x=-1.65)

    cam_data = bpy.data.cameras.new("Camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_w
    cam = bpy.data.objects.new("Camera", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (6.0, 0.0, 0.0)
    cam.rotation_euler = (math.pi / 2, 0.0, math.pi / 2)
    scene.camera = cam
    _add_overcast_lights(scene, (0.0, 0.0, 0.0), scale=1.5)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(out_path)
    if bpy.ops.render.render(write_still=True) != {"FINISHED"}:
        raise RuntimeError(f"Render failed for {out_path}")


def render_r3_vs_r4_sheet(pairs, out_path, r3_dir=None):
    """Side-by-side comparison (rp_13): Left = Round 3 Realpilot GLB, Right = Round 4 Realpilot GLB."""
    use_r3 = r3_dir is not None and Path(r3_dir).exists()
    left_dir = Path(r3_dir) if use_r3 else STYLE_A_ITEMS
    left_tag = "Round 3 RP" if use_r3 else "Style A"
    left_hdr = "ROUND 3 REALPILOT (STYLE A BOUNDS)" if use_r3 else "STYLE A (FALLBACK)"

    scene = _setup_overcast_scene("ROUND 3 vs ROUND 4 REALPILOT", 1920, 1080)
    bg_mat = _flat_mat("Backdrop", (0.17, 0.19, 0.22, 1.0))
    panel_mat = _flat_mat("Panel", (0.27, 0.30, 0.34, 1.0))
    ink_mat = _flat_mat("Ink", (0.95, 0.96, 0.98, 1.0))
    sub_mat = _flat_mat("SubInk", (0.72, 0.78, 0.85, 1.0))

    ortho_w = 8.0
    ortho_h = ortho_w * 9.0 / 16.0
    col_w = 3.65
    row_h = 0.88
    top_z = 1.56 - row_h * 0.5

    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-1.2, 0.0, 0.0), rotation=(0.0, math.pi / 2, 0.0))
    wall = bpy.context.active_object
    wall.scale = (ortho_h * 1.4, ortho_w * 1.4, 1.0)
    wall.data.materials.append(bg_mat)

    _add_side_text(scene, "ROUND 3 vs ROUND 4 REALPILOT COMPARISON", -3.72, 2.02, 0.180, ink_mat, align="LEFT", x=-1.10)
    _add_side_text(scene, "OVERCAST DAYLIGHT  |  REALISTIC PROPORTIONS + CONTRAST",
                   3.72, 2.02, 0.088, sub_mat, align="RIGHT", x=-1.10)
    _add_side_text(scene, left_hdr, -1.90, 1.72, 0.105, sub_mat, align="CENTER", x=-1.10)
    _add_side_text(scene, "ROUND 4 REALPILOT (NEW SHAPE + CONTRAST)", 1.90, 1.72, 0.105, ink_mat, align="CENTER", x=-1.10)

    for row_idx, (label, item_id) in enumerate(pairs):
        cz = top_z - row_idx * (row_h + 0.06)
        l_mesh, _, _ = _import_rp_glb(left_dir / f"{item_id}.glb", apply_rp_shader=use_r3)
        r_mesh, _, _ = _import_rp_glb(RP_ITEMS / f"{item_id}.glb", apply_rp_shader=True)
        l_lo, l_hi = _bounds_blender(l_mesh)
        r_lo, r_hi = _bounds_blender(r_mesh)
        max_y = max(l_hi.y - l_lo.y, r_hi.y - r_lo.y)
        max_z = max(l_hi.z - l_lo.z, r_hi.z - r_lo.z)
        scale = min((col_w * 0.82) / max(0.05, max_y), (row_h * 0.64) / max(0.05, max_z))

        for side_idx, (tag, mesh_obj, lo, hi, cy) in enumerate((
            (left_tag,   l_mesh, l_lo, l_hi, -1.90),
            ("Round 4 RP", r_mesh, r_lo, r_hi,  1.90),
        )):
            bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-1.15, cy, cz), rotation=(0.0, math.pi / 2, 0.0))
            card = bpy.context.active_object
            card.scale = (row_h * 0.94, col_w * 0.98, 1.0)
            card.data.materials.append(panel_mat)

            center_y = 0.5 * (lo.y + hi.y)
            center_z = 0.5 * (lo.z + hi.z)
            mesh_obj.scale = (scale, scale, scale)
            mesh_obj.location = (0.0, cy - center_y * scale, cz + row_h * 0.08 - center_z * scale)
            mesh_obj.data.calc_loop_triangles()
            tris = len(mesh_obj.data.loop_triangles)
            len_cm = (hi.y - lo.y) * 100.0
            _add_side_text(scene, f"{label}  [{tag} | {len_cm:.1f}cm | {tris} tris]",
                           cy, cz - row_h * 0.37, 0.068, ink_mat if side_idx else sub_mat, align="CENTER", x=-1.10)

    cam_data = bpy.data.cameras.new("Camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_w
    cam = bpy.data.objects.new("Camera", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (6.0, 0.0, 0.0)
    cam.rotation_euler = (math.pi / 2, 0.0, math.pi / 2)
    scene.camera = cam
    _add_overcast_lights(scene, (0.0, 0.0, 0.0), scale=1.5)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(out_path)
    if bpy.ops.render.render(write_still=True) != {"FINISHED"}:
        raise RuntimeError(f"Render failed for {out_path}")


def render_game_distance_sheet(guns, out_path):
    """rp_14_game_distance.png: 1.75m human height reference bar alongside 8 representative
    guns at true 1:1 metric scale, photographed by a perspective camera at ~4.0m distance
    to evaluate 3rd-person in-game silhouette readability."""
    scene = _setup_overcast_scene("GAME DISTANCE 4M CHECK", 1920, 1080)
    bg_mat = _flat_mat("Backdrop", (0.20, 0.22, 0.25, 1.0))
    ground_mat = _flat_mat("Ground", (0.14, 0.16, 0.18, 1.0))
    bar_a = _flat_mat("BarA", (0.86, 0.88, 0.90, 1.0))
    bar_b = _flat_mat("BarB", (0.22, 0.25, 0.29, 1.0))
    sil_mat = _flat_mat("HumanSil", (0.34, 0.38, 0.43, 1.0))
    ink_mat = _flat_mat("Ink", (0.95, 0.96, 0.98, 1.0))
    sub_mat = _flat_mat("SubInk", (0.76, 0.81, 0.88, 1.0))

    # Neutral overcast wall & ground plane at z = 0
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-0.35, 0.0, 1.05), rotation=(0.0, math.pi / 2, 0.0))
    wall = bpy.context.active_object
    wall.scale = (3.4, 6.0, 1.0)
    wall.data.materials.append(bg_mat)

    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(1.2, 0.0, 0.0))
    ground = bpy.context.active_object
    ground.scale = (6.0, 7.0, 1.0)
    ground.data.materials.append(ground_mat)

    # 1.75m human height reference bar on the left (7 alternating 25 cm segments!)
    bar_y = -1.42
    for seg in range(7):
        z0 = seg * 0.25
        z1 = z0 + 0.25
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, bar_y, 0.5 * (z0 + z1)))
        blk = bpy.context.active_object
        blk.scale = (0.04, 0.05, 0.25)
        blk.data.materials.append(bar_a if seg % 2 == 0 else bar_b)
    # Subtle stylized 1.75m human silhouette stand-in right beside the bar (torso + head + legs)
    sil_y = -1.16
    for sz, sx, sy, sh in (
        (0.42, 0.06, 0.26, 0.84),   # legs block
        (1.16, 0.06, 0.42, 0.64),   # torso & shoulders
        (1.63, 0.06, 0.20, 0.24),   # head (top at 1.75m!)
    ):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.12, sil_y, sz))
        s = bpy.context.active_object
        s.scale = (sx, sy, sh)
        s.data.materials.append(sil_mat)

    _add_side_text(scene, "1.75m", bar_y, 1.83, 0.075, ink_mat, align="CENTER", x=-0.22)
    _add_side_text(scene, "1.00m", bar_y - 0.14, 1.00, 0.055, sub_mat, align="RIGHT", x=-0.22)
    _add_side_text(scene, "0.50m", bar_y - 0.14, 0.50, 0.055, sub_mat, align="RIGHT", x=-0.22)
    _add_side_text(scene, "HUMAN REF", sil_y, -0.09, 0.055, sub_mat, align="CENTER", x=-0.22)

    # Header text comfortably inside frame
    _add_side_text(scene, "3RD-PERSON GAME DISTANCE SILHOUETTE CHECK (4.0m PERSPECTIVE, 1:1 SCALE)",
                   0.12, 1.98, 0.072, ink_mat, align="CENTER", x=-0.28)
    _add_side_text(scene, "8 CATEGORIES AT ACTUAL SIZE BESIDE 1.75m HUMAN HEIGHT REFERENCE BAR",
                   0.12, 1.88, 0.046, sub_mat, align="CENTER", x=-0.28)

    # Place all 8 guns at 1:1 true metric scale in 2 neat columns × 4 rows (horizontal side profile!)
    col_ys = [-0.28, 0.96]
    row_zs = [1.56, 1.14, 0.72, 0.26]
    for idx, (label, gun_id) in enumerate(guns):
        col = idx // 4
        row = idx % 4
        cy = col_ys[col]
        cz = row_zs[row]
        mesh_obj, _, _ = _import_rp_glb(RP_ITEMS / f"{gun_id}.glb", apply_rp_shader=True)
        low, high = _bounds_blender(mesh_obj)
        center_y = 0.5 * (low.y + high.y)
        center_z = 0.5 * (low.z + high.z)
        # Strictly 1:1 scale (no scaling!)
        mesh_obj.location = (0.0, cy - center_y, cz - center_z)
        len_cm = (high.y - low.y) * 100.0
        half_h = 0.5 * (high.z - low.z)
        label_z = cz - max(0.14, half_h + 0.045)
        _add_side_text(scene, f"{label} ({len_cm:.0f}cm)", cy, label_z, 0.048, ink_mat, align="CENTER", x=-0.22)

    # Perspective camera at EXACTLY 4.0m distance (x = 4.0 -> target at x = 0.0)
    cam_data = bpy.data.cameras.new("Camera")
    cam_data.type = "PERSP"
    cam_data.lens = 36.0  # ~53 deg horizontal FOV at exact 4.0m distance, full 1.75m + header framed cleanly
    cam = bpy.data.objects.new("Camera", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (4.0, 0.0, 0.96)
    _point_at(cam, (0.0, 0.0, 0.94))
    scene.camera = cam
    _add_overcast_lights(scene, (0.0, 0.0, 0.95), scale=1.3)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(out_path)
    if bpy.ops.render.render(write_still=True) != {"FINISHED"}:
        raise RuntimeError(f"Render failed for {out_path}")


def render_all_previews(r3_dir=None):
    SAMPLES_DIR.mkdir(parents=True, exist_ok=True)
    (SAMPLES_DIR / ".gdignore").write_text("", encoding="utf-8")

    for filename, title, cat in CATEGORY_SHEETS:
        entries = [(s["id"], f"{s['name']} ({s['cal']})", s["slots"]) for s in GUN_SPECS if s["cat"] == cat]
        out = SAMPLES_DIR / filename
        render_rp_category_sheet(title, entries, out)
        print(f"[RENDER-RP] {out.name}")

    att_entries = [(s["id"], f"{s['name']} [{s['slot']}]") for s in ATT_SPECS]
    render_rp_grid_sheet("REALPILOT ATTACHMENTS (13) — ROUND 4", att_entries,
                         SAMPLES_DIR / "rp_09_attachments.png", columns=5, yaw_deg=-28.0, pitch_deg=15.0)
    print("[RENDER-RP] rp_09_attachments.png")

    ammo_entries = [(s["id"], s["name"]) for s in AMMO_SPECS]
    render_rp_grid_sheet("REALPILOT AMMUNITION BOXES (6) — ROUND 4", ammo_entries,
                         SAMPLES_DIR / "rp_10_ammo.png", columns=3, yaw_deg=-34.0, pitch_deg=26.0)
    print("[RENDER-RP] rp_10_ammo.png")

    render_rp_assembled_sheet("REALPILOT ASSEMBLED GUNS + ATTACHMENTS — ROUND 4",
                              ASSEMBLED_COMBOS, SAMPLES_DIR / "rp_11_assembled.png")
    print("[RENDER-RP] rp_11_assembled.png")

    render_rp_closeup_sheet(SAMPLES_DIR / "rp_12_closeup.png")
    print("[RENDER-RP] rp_12_closeup.png")

    render_r3_vs_r4_sheet(COMPARE_PAIRS, SAMPLES_DIR / "rp_13_style_a_vs_rp.png", r3_dir=r3_dir)
    print("[RENDER-RP] rp_13_style_a_vs_rp.png")

    render_game_distance_sheet(GAME_DISTANCE_GUNS, SAMPLES_DIR / "rp_14_game_distance.png")
    print("[RENDER-RP] rp_14_game_distance.png")


# ============================================================ CLI ENTRYPOINT

def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--only", type=str, default="")
    parser.add_argument("--skip-renders", action="store_true")
    parser.add_argument("--renders-only", action="store_true")
    parser.add_argument("--verify-only", action="store_true")
    parser.add_argument("--r3-dir", type=str, default="")
    parser.add_argument("--dump-json", type=str, default="")
    args = parser.parse_args(argv)
    only_set = set(x.strip() for x in args.only.split(",") if x.strip()) if args.only else None
    r3_dir = args.r3_dir or None

    if not args.verify_only and not args.renders_only:
        build_all(only_set)
    reports = verify_all(only_set)
    if args.dump_json:
        Path(args.dump_json).write_text(json.dumps(reports, indent=2), encoding="utf-8")
    if (not args.skip_renders and not only_set) or args.renders_only:
        render_all_previews(r3_dir=r3_dir)


if __name__ == "__main__":
    main()
