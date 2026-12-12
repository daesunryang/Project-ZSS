"""Build, verify, and render all 54 F-17 firearms, attachments, and ammunition boxes
for LAST HAVEN (realpilot Step 2 style — Round 2 single-surface + hardened normals).

Run from the repository root with Blender 5.3:
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup --python tools/blender/realpilot_guns.py

Optional arguments after `--`:
  --only id1,id2       Build and verify only selected IDs (skips full sheet set)
  --skip-renders       Skip rendering PNG display sheets
  --verify-only        Verify existing 54 GLBs without rebuilding
  --dump-json <path>   Save verification metrics JSON
  --before-dir <path>  Render art/samples/guns/13_before_after.png against baseline GLBs

Outputs:
  * assets/models/style_a/items/<ID>.glb (54 single-surface GLBs: 35 guns, 13 attachments, 6 ammo)
  * art/samples/guns/*.png (8 gun category sheets, 1 attachments sheet, 1 ammo sheet,
    2 assembled gun+attachment socket check sheets, plus optional 13_before_after.png)
    + empty art/samples/guns/.gdignore
"""

import argparse
import json
import math
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import realpilot_guns_kit as kit  # noqa: E402
from realpilot_guns_kit import (  # noqa: E402
    ITEMS_DIR,
    SAMPLES_DIR,
    WHITE,
    GunPiece,
    export_glb,
    grey,
    inspect_glb,
    mul,
    render_assembled_sheet,
    render_before_after_sheet,
    render_category_sheet,
    render_grid_sheet,
    reset_scene,
)

MAX_TRIS_GUN = 3000
MAX_TRIS_ATT = 1200
MAX_TRIS_AMMO = 400

SLOT_TO_SOCKET = {
    "M": "socket_muzzle",
    "T": "socket_top",
    "U": "socket_under",
    "G": "socket_magazine",
    "S": "socket_stock",
}


# ============================================================ SHARED SUB-BUILDERS

def _add_classic_stock(p, y_wrist=-0.03, y_butt=-0.34, z_wrist=0.005, z_comb=0.022,
                       z_butt_top=0.014, z_butt_bot=-0.105, hw_wrist=0.017, hw_butt=0.021,
                       key="wood_walnut", color=WHITE, pad_key="rubber", monte_carlo=False,
                       thumbhole=False, y_join=0.032, z_join_bot=0.006, z_join_top=0.056):
    """Lofted rifle/shotgun wooden or synthetic stock extending backward (-Y) with subdivided
    stations for rich vertex-color wood grain, rounded grip wrist, and recoil buttpad."""
    is_wood = key.startswith("wood_")
    sd = 3 if is_wood else 2
    if thumbhole:
        p.chunk.oct_loft([
            (y_butt + 0.018, z_butt_top - 0.030, z_butt_top, hw_butt * 0.85, 0.34),
            (y_butt * 0.55 + y_wrist * 0.45, z_comb - 0.026, z_comb + 0.004, hw_wrist * 0.95, 0.34),
            (y_join, z_wrist + 0.008, z_join_top, hw_wrist * 0.95, 0.28),
        ], key, color, subdiv=sd)
        p.chunk.oct_loft([
            (y_butt + 0.018, z_butt_bot, z_butt_bot + 0.026, hw_butt * 0.85, 0.34),
            (y_butt * 0.5 + y_wrist * 0.5, z_butt_bot + 0.008, z_butt_bot + 0.030, hw_wrist * 0.80, 0.34),
            (y_wrist - 0.015, z_butt_bot + 0.014, z_butt_bot + 0.036, hw_wrist * 0.85, 0.34),
        ], key, color, subdiv=sd)
        p.chunk.span(-hw_butt * 0.82, hw_butt * 0.82, y_butt + 0.016, y_butt + 0.054,
                     z_butt_bot + 0.01, z_butt_top - 0.01, key, color)
        p.round.rounded_grip(y_top=y_wrist + 0.010, z_top=z_wrist + 0.010,
                             height=0.095, depth=0.042, width=hw_wrist * 1.80, rake_deg=14.0,
                             key="grip_wood" if is_wood else key, color=color, steps=4)
        p.soft.span(-hw_butt * 0.96, hw_butt * 0.96, y_butt + 0.06, y_butt + 0.19,
                    z_comb - 0.002, z_comb + 0.018, "rubber", WHITE)
    else:
        y_mid = y_wrist * 0.34 + y_butt * 0.66
        y_neck = y_wrist - 0.042
        y_grip = y_wrist - 0.005
        comb_hi = z_comb + (0.013 if monte_carlo else 0.0)
        stations = [
            (y_butt + 0.018, z_butt_bot, z_butt_top, hw_butt, 0.36),
            (y_mid, z_butt_bot * 0.60 + z_wrist * 0.40, comb_hi, hw_butt * 0.93, 0.38),
            # Rounded grip-wrist swell on the underside behind trigger guard
            (y_neck, z_wrist - 0.034, z_wrist + 0.018, hw_wrist * 0.92, 0.42),
            (y_grip, z_wrist - 0.018, z_wrist + 0.032, hw_wrist * 0.98, 0.38),
            (y_join, z_join_bot, z_join_top, hw_wrist, 0.28),
        ]
        p.chunk.oct_loft(stations, key, color, subdiv=sd, v_subdiv=4 if is_wood else 1)
    # Distinct beveled recoil buttpad
    p.soft.oct_loft([
        (y_butt, z_butt_bot + 0.002, z_butt_top - 0.002, hw_butt * 0.98, 0.36),
        (y_butt + 0.020, z_butt_bot, z_butt_top, hw_butt * 1.03, 0.34),
    ], pad_key, WHITE)


def _add_ejection_port(p, y0, y1, z0, z1, x_face, key="steel_bright", dust_cover=False):
    """Recessed dark ejection opening + visible metallic bolt carrier + optional lower dust cover."""
    p.hard.span(x_face - 0.001, x_face + 0.0014, y0, y1, z0, z1, "bore_dark")
    p.fine.span(x_face - 0.0005, x_face + 0.0024, y0 + 0.004, y1 - 0.004,
                z0 + 0.0025, z1 - 0.0025, key, grey(0.94))
    if dust_cover:
        # Hinged dust cover flap below ejection port + brass deflector nub behind it
        p.fine.span(x_face - 0.0005, x_face + 0.0032, y0 - 0.002, y1 + 0.002,
                    z0 - 0.0055, z0 + 0.001, "steel_black")
        p.fine.prism([(y0 - 0.018, z0), (y0 - 0.003, z0), (y0 - 0.003, z1 - 0.002), (y0 - 0.014, z1 - 0.004)],
                     x_face - 0.001, x_face + 0.0065, "steel_dark")


def _add_charging_handle(g, y, z, x_face, length=0.022, key="steel_black"):
    """Side charging handle sticking out on +X."""
    g.cyl((x_face - 0.002, y, z), (x_face + length, y, z), 0.0042, key, WHITE, sides=6)
    g.span(x_face + length * 0.62, x_face + length + 0.0045, y - 0.0075, y + 0.0075,
           z - 0.0055, z + 0.0055, key, WHITE)


def _add_side_controls(p, y_sel, z_sel, x_face, y_magrel=None, z_magrel=None, key="steel_black"):
    """Fire selector lever and magazine release button on the +X receiver wall."""
    p.fine.span(x_face - 0.001, x_face + 0.0036, y_sel - 0.009, y_sel + 0.008,
                z_sel - 0.0032, z_sel + 0.0032, key)
    if y_magrel is not None:
        p.fine.span(x_face - 0.001, x_face + 0.0032, y_magrel - 0.006, y_magrel + 0.006,
                    z_magrel - 0.0045, z_magrel + 0.0045, key)


def _add_vented_handguard(p, y0, y1, z0, z1, hw, slots=4, key="steel_black",
                          rail_rib_key="steel_dark", inner_barrel=True):
    """3D sculpted ventilated handguard: top & bottom solid rails + vertical rib pillars framing
    real recessed dark cooling ports along both sides."""
    h = z1 - z0
    band_h = h * 0.29
    # Top and bottom continuous structural rails (beveled)
    p.soft.span(-hw, hw, y0, y1, z1 - band_h, z1, key)
    p.soft.span(-hw, hw, y0, y1, z0, z0 + band_h, key)
    # Recessed inner core dark shroud behind the cooling slots
    if inner_barrel:
        p.hard.span(-hw * 0.72, hw * 0.72, y0 + 0.004, y1 - 0.004, z0 + band_h * 0.6, z1 - band_h * 0.6, "bore_dark")
    # Front, rear, and intermediate 3D structural pillars creating real recessed cooling holes
    span_len = y1 - y0
    pitch = span_len / (slots + 1)
    pillar_w = max(0.011, pitch * 0.36)
    for i in range(slots + 1):
        py = y0 + i * pitch
        py0 = y0 if i == 0 else py - pillar_w * 0.5
        py1 = y1 if i == slots else py + pillar_w * 0.5
        p.soft.span(-hw, hw, py0, py1, z0 + band_h * 0.5, z1 - band_h * 0.5, rail_rib_key)
    # Closing front collar ring
    p.soft.span(-hw, hw, y1 - 0.012, y1, z0 + band_h * 0.5, z1 - band_h * 0.5, key)


def _add_magwell_collar(p, y0, y1, z0, z1, hw, key="steel_dark"):
    """Beveled magazine well housing + flared bottom funnel rim."""
    p.soft.span(-hw, hw, y0, y1, z0, z1, key)
    # Flared bottom insertion collar lip
    p.fine.span(-hw - 0.0028, hw + 0.0028, y0 - 0.003, y1 + 0.003, z0 - 0.003, z0 + 0.0055, key, grey(0.92))


# ============================================================ 1. PISTOLS (5)

def build_pistol(spec):
    gid = spec["id"]
    p = GunPiece(gid, seed=spec["seed"])

    if gid == "gun_p9_compact":
        # Compact striker polymer 9mm (~19cm)
        slide_y0, slide_y1 = -0.028, 0.130
        slide_w = 0.025
        frame_z0, frame_z1 = 0.008, 0.031
        slide_z0, slide_z1 = 0.028, 0.056  # 3 mm vertical overlap into frame -> zero seam gap!
        barrel_z = 0.043
        yb, zb = p.round.rounded_grip(y_top=-0.007, z_top=0.019, height=0.088, depth=0.041,
                                      width=0.0265, rake_deg=16.0, key="grip_polymer",
                                      finger_grooves=True, steps=6)
        # Molded polymer frame seamlessly meeting slide and grip
        p.soft.span(-0.013, 0.013, -0.026, slide_y1 - 0.005, frame_z0, frame_z1, "polymer_black")
        # Slide with clean 2.4 mm hardened bevels (4-sided box -> true Bevel!)
        p.soft.span(-slide_w * 0.5, slide_w * 0.5, slide_y0, slide_y1, slide_z0, slide_z1, "steel_dark", grey(0.96))
        for i in range(4):
            sy = slide_y0 + 0.010 + i * 0.0065
            p.hard.span(-slide_w * 0.525, slide_w * 0.525, sy, sy + 0.0024,
                        slide_z0 + 0.005, slide_z1 - 0.004, "steel_black")
        _add_ejection_port(p, 0.028, 0.068, 0.041, 0.055, slide_w * 0.5, "steel_bright")
        _add_side_controls(p, 0.018, 0.026, 0.013, y_magrel=0.012, z_magrel=0.008)
        muzzle_y = p.round.barrel(0.010, slide_y1 + 0.012, barrel_z, 0.0068, "steel_bright", sides=10)
        # Flush magazine baseplate
        p.soft.span(-0.0125, 0.0125, yb - 0.020, yb + 0.020, zb - 0.006, zb + 0.003, "polymer_black", grey(0.86))
        mag_bot = (0.0, yb, zb - 0.006)
        p.fine.trigger_group(0.034, -0.001, guard_front_y=0.062, guard_back_y=0.010,
                             guard_drop=0.026, width=0.0135, frame_top_z=frame_z0 + 0.005,
                             key="polymer_black", trig_key="steel_black")
        top_z = p.hard.picatinny_rail(slide_y0 + 0.014, slide_y0 + 0.064, slide_z1, width=0.019, height=0.0045, teeth=4)
        under_z = p.hard.picatinny_rail(0.068, slide_y1 - 0.010, frame_z0, width=0.018, height=0.0045, teeth=3, upside_down=True)
        p.fine.iron_sights(slide_y0 + 0.008, slide_y1 - 0.010, slide_z1, height=0.0055, width=0.012)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, slide_y0 + 0.039, top_z))
        p.set_socket("socket_under", (0.0, 0.5 * (0.068 + slide_y1 - 0.010), under_z))
        p.set_socket("socket_magazine", mag_bot)

    elif gid == "gun_k17_service":
        # Full-size boxy service pistol (~23cm)
        slide_y0, slide_y1 = -0.032, 0.160
        slide_w = 0.028
        frame_z0, frame_z1 = 0.008, 0.032
        slide_z0, slide_z1 = 0.029, 0.059
        barrel_z = 0.045
        yb, zb = p.round.rounded_grip(y_top=-0.008, z_top=0.020, height=0.103, depth=0.045,
                                      width=0.029, rake_deg=17.0, key="grip_polymer", steps=6)
        p.soft.span(-0.014, 0.014, -0.034, slide_y1 - 0.004, frame_z0, frame_z1, "polymer_black")
        p.soft.span(-slide_w * 0.5, slide_w * 0.5, slide_y0, slide_y1, slide_z0, slide_z1, "steel_black")
        for i in range(5):
            sy = slide_y0 + 0.010 + i * 0.0065
            p.hard.span(-slide_w * 0.525, slide_w * 0.525, sy, sy + 0.0025,
                        slide_z0 + 0.005, slide_z1 - 0.004, "steel_dark")
        _add_ejection_port(p, 0.036, 0.078, 0.043, 0.058, slide_w * 0.5, "steel_worn")
        _add_side_controls(p, 0.020, 0.027, 0.014, y_magrel=0.013, z_magrel=0.008)
        muzzle_y = p.round.barrel(0.010, slide_y1 + 0.013, barrel_z, 0.0072, "steel_dark", sides=10)
        p.round.cyl((0, 0.08, 0.022), (0, slide_y1 + 0.001, 0.022), 0.0045, "steel_worn", sides=8)
        p.soft.span(-0.0135, 0.0135, yb - 0.022, yb + 0.022, zb - 0.007, zb + 0.003, "polymer_black", grey(0.86))
        mag_bot = (0.0, yb, zb - 0.007)
        p.fine.trigger_group(0.038, -0.001, guard_front_y=0.068, guard_back_y=0.011,
                             guard_drop=0.027, width=0.014, frame_top_z=frame_z0 + 0.005,
                             key="polymer_black", trig_key="steel_black")
        top_z = p.hard.picatinny_rail(slide_y0 + 0.018, slide_y0 + 0.082, slide_z1, width=0.020, height=0.005, teeth=5)
        under_z = p.hard.picatinny_rail(0.082, slide_y1 - 0.008, frame_z0, width=0.020, height=0.005, teeth=4, upside_down=True)
        p.fine.iron_sights(slide_y0 + 0.009, slide_y1 - 0.010, slide_z1, height=0.006, width=0.013)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, slide_y0 + 0.050, top_z))
        p.set_socket("socket_under", (0.0, 0.5 * (0.082 + slide_y1 - 0.008), under_z))
        p.set_socket("socket_magazine", mag_bot)

    elif gid == "gun_k45_military":
        # Classic all-metal .45 military pistol with rounded walnut grip, flush slide-to-frame & hammer (~24cm)
        slide_y0, slide_y1 = -0.032, 0.174
        slide_w = 0.0255
        frame_z0, frame_z1 = 0.010, 0.033
        slide_z0, slide_z1 = 0.030, 0.059  # 3 mm vertical overlap -> zero floating gap!
        barrel_z = 0.045
        # Rounded steel grip frame core
        yb, zb = p.round.rounded_grip(y_top=-0.010, z_top=0.020, height=0.106, depth=0.045,
                                      width=0.024, rake_deg=15.0, key="steel_dark", steps=6)
        # Contoured checkered walnut grip panels wrapping both sides seamlessly
        p.round.rounded_grip(y_top=-0.012, z_top=0.006, height=0.084, depth=0.036,
                             width=0.031, rake_deg=15.0, key="grip_wood", palm_swell=0.003, steps=6)
        # Continuous all-metal frame + beaver-tail tang flush with slide rear
        p.soft.span(-0.0125, 0.0125, -0.044, slide_y1 - 0.006, frame_z0, frame_z1, "steel_dark")
        # Classic rounded-top slide sitting flush on frame
        p.soft.span(-slide_w * 0.5, slide_w * 0.5, slide_y0, slide_y1, slide_z0, slide_z1, "steel_worn", grey(0.94))
        for i in range(5):
            sy = slide_y0 + 0.010 + i * 0.006
            p.hard.span(-slide_w * 0.525, slide_w * 0.525, sy, sy + 0.0022,
                        slide_z0 + 0.005, slide_z1 - 0.004, "steel_dark")
        # Exposed spur hammer + thumb safety
        p.fine.prism([(-0.030, 0.031), (-0.046, 0.048), (-0.038, 0.053), (-0.024, 0.038)],
                     -0.0042, 0.0042, "steel_dark")
        _add_ejection_port(p, 0.038, 0.082, 0.043, 0.058, slide_w * 0.5, "steel_bright")
        _add_side_controls(p, -0.018, 0.029, 0.0125, y_magrel=0.012, z_magrel=0.007, key="steel_black")
        muzzle_y = p.round.barrel(0.015, slide_y1 + 0.012, barrel_z, 0.0082, "steel_bright", sides=10)
        p.soft.span(-0.012, 0.012, yb - 0.021, yb + 0.021, zb - 0.008, zb + 0.003, "steel_black")
        mag_bot = (0.0, yb, zb - 0.008)
        p.fine.trigger_group(0.038, -0.001, guard_front_y=0.066, guard_back_y=0.010,
                             guard_drop=0.026, width=0.0135, frame_top_z=frame_z0 + 0.005,
                             key="steel_dark", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(slide_y0 + 0.022, slide_y0 + 0.095, slide_z1, width=0.019, height=0.005, teeth=5)
        under_z = p.hard.picatinny_rail(0.084, slide_y1 - 0.012, frame_z0, width=0.019, height=0.005, teeth=4, upside_down=True)
        p.fine.iron_sights(slide_y0 + 0.008, slide_y1 - 0.010, slide_z1, height=0.006, width=0.012)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, slide_y0 + 0.058, top_z))
        p.set_socket("socket_under", (0.0, 0.5 * (0.084 + slide_y1 - 0.012), under_z))
        p.set_socket("socket_magazine", mag_bot)

    elif gid == "gun_ds9_target":
        # Sleek two-tone long-slide target pistol (~27cm)
        slide_y0, slide_y1 = -0.036, 0.194
        slide_w = 0.026
        frame_z0, frame_z1 = 0.009, 0.033
        slide_z0, slide_z1 = 0.030, 0.060
        barrel_z = 0.046
        yb, zb = p.round.rounded_grip(y_top=-0.010, z_top=0.020, height=0.107, depth=0.046,
                                      width=0.0285, rake_deg=15.0, key="grip_polymer", steps=6)
        p.soft.span(-0.017, 0.017, yb - 0.026, yb + 0.026, zb - 0.005, zb + 0.009, "steel_worn")
        p.soft.span(-0.0135, 0.0135, -0.044, slide_y1 - 0.004, frame_z0, frame_z1, "steel_black")
        p.soft.span(-slide_w * 0.5, slide_w * 0.5, slide_y0, slide_y1, slide_z0, slide_z1, "steel_bright", grey(0.96))
        for base_y in (slide_y0 + 0.012, slide_y1 - 0.044):
            for i in range(4):
                sy = base_y + i * 0.0065
                p.hard.span(-slide_w * 0.525, slide_w * 0.525, sy, sy + 0.0022,
                            slide_z0 + 0.005, slide_z1 - 0.004, "steel_dark")
        _add_ejection_port(p, 0.042, 0.088, 0.044, 0.059, slide_w * 0.5, "steel_black")
        _add_side_controls(p, 0.018, 0.028, 0.0135, y_magrel=0.012, z_magrel=0.008, key="steel_worn")
        p.fine.prism([(-0.034, 0.031), (-0.050, 0.049), (-0.042, 0.054), (-0.028, 0.040)],
                     -0.004, 0.004, "steel_black")
        muzzle_y = p.round.barrel(0.015, slide_y1 + 0.014, barrel_z, 0.0074, "steel_dark", sides=10)
        p.soft.span(-0.0135, 0.0135, yb - 0.022, yb + 0.022, zb - 0.013, zb - 0.003, "steel_black")
        mag_bot = (0.0, yb, zb - 0.013)
        p.fine.trigger_group(0.038, -0.001, guard_front_y=0.072, guard_back_y=0.011,
                             guard_drop=0.028, width=0.014, frame_top_z=frame_z0 + 0.005,
                             key="steel_black", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(slide_y0 + 0.024, slide_y0 + 0.115, slide_z1, width=0.019, height=0.005, teeth=6)
        under_z = p.hard.picatinny_rail(0.092, slide_y1 - 0.010, frame_z0, width=0.020, height=0.005, teeth=5, upside_down=True)
        p.fine.iron_sights(slide_y0 + 0.009, slide_y1 - 0.010, slide_z1, height=0.0075, width=0.014)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, slide_y0 + 0.069, top_z))
        p.set_socket("socket_under", (0.0, 0.5 * (0.092 + slide_y1 - 0.010), under_z))
        p.set_socket("socket_magazine", mag_bot)

    elif gid == "gun_hx45_heavy":
        # Massive bulky magnum-style .45 heavy pistol with flush slide-frame & ported comp (NO M! ~27.5cm)
        slide_y0, slide_y1 = -0.038, 0.212
        slide_w = 0.033
        frame_z0, frame_z1 = 0.006, 0.036
        slide_z0, slide_z1 = 0.032, 0.070  # 4 mm vertical overlap into FDE frame -> zero seam gap!
        barrel_z = 0.052
        yb, zb = p.round.rounded_grip(y_top=-0.010, z_top=0.020, height=0.112, depth=0.051,
                                      width=0.033, rake_deg=14.0, key="grip_fde",
                                      finger_grooves=True, steps=6)
        # Heavy full-length FDE frame flush with slide sides and rear
        p.soft.span(-0.0168, 0.0168, -0.042, slide_y1, frame_z0, frame_z1, "polymer_fde")
        # Massive dark gunmetal slide sitting flush on frame
        p.soft.span(-slide_w * 0.5, slide_w * 0.5, slide_y0, slide_y1, slide_z0, slide_z1, "steel_dark", grey(0.95))
        # Compensator vents on front
        for i in range(3):
            vy = slide_y1 - 0.036 + i * 0.010
            p.hard.span(-slide_w * 0.515, slide_w * 0.515, vy, vy + 0.0045,
                        slide_z0 + 0.010, slide_z1 - 0.005, "bore_dark")
        _add_ejection_port(p, 0.036, 0.082, 0.046, 0.068, slide_w * 0.5, "steel_bright")
        _add_side_controls(p, 0.022, 0.029, 0.0168, y_magrel=0.014, z_magrel=0.008, key="steel_black")
        p.round.barrel(0.020, slide_y1 + 0.002, barrel_z, 0.0095, "steel_black", sides=10)
        p.soft.span(-0.0155, 0.0155, yb - 0.025, yb + 0.025, zb - 0.009, zb + 0.003, "steel_black")
        mag_bot = (0.0, yb, zb - 0.009)
        p.fine.trigger_group(0.040, -0.001, guard_front_y=0.078, guard_back_y=0.011,
                             guard_drop=0.031, width=0.016, frame_top_z=frame_z0 + 0.005,
                             key="polymer_fde", trig_key="steel_black")
        top_z = p.hard.picatinny_rail(slide_y0 + 0.025, slide_y1 - 0.048, slide_z1, width=0.021, height=0.006, teeth=8)
        under_z = p.hard.picatinny_rail(0.095, slide_y1 - 0.012, frame_z0, width=0.021, height=0.006, teeth=6, upside_down=True)
        p.fine.iron_sights(slide_y0 + 0.010, slide_y1 - 0.010, slide_z1, height=0.007, width=0.015)
        p.set_socket("socket_top", (0.0, 0.5 * (slide_y0 + 0.025 + slide_y1 - 0.048), top_z))
        p.set_socket("socket_under", (0.0, 0.5 * (0.095 + slide_y1 - 0.012), under_z))
        p.set_socket("socket_magazine", mag_bot)

    return p


# ============================================================ 2. REVOLVERS (4)

def build_revolver(spec):
    gid = spec["id"]
    p = GunPiece(gid, seed=spec["seed"])
    slots = spec["slots"]

    cfg = {
        "gun_r6_snub":       dict(blen=0.056, cyl_r=0.019, chambers=6, metal="steel_dark",   grip="grip_wood",   grip_h=0.082, heavy_lug=False, comp=False),
        "gun_r6_service":    dict(blen=0.115, cyl_r=0.020, chambers=6, metal="steel_bright", grip="grip_rubber", grip_h=0.098, heavy_lug=True,  comp=False),
        "gun_r8_longbarrel": dict(blen=0.195, cyl_r=0.022, chambers=8, metal="steel_dark",   grip="grip_wood",   grip_h=0.104, heavy_lug=True,  comp=False),
        "gun_rx_hunter":     dict(blen=0.225, cyl_r=0.023, chambers=6, metal="steel_worn",   grip="grip_wood",   grip_h=0.108, heavy_lug=True,  comp=True),
    }[gid]

    metal = cfg["metal"]
    cyl_r = cfg["cyl_r"]
    cyl_y0, cyl_y1 = 0.022, 0.068
    cyl_z = 0.036
    barrel_z = cyl_z + cyl_r * 0.48
    barrel_y0 = cyl_y1 + 0.004
    barrel_y1 = barrel_y0 + cfg["blen"]

    # Ergonomic rounded swept revolver grip with wood grain / rubber texture
    p.round.rounded_grip(y_top=-0.006, z_top=0.020, height=cfg["grip_h"], depth=0.039,
                         width=0.029, rake_deg=23.0, key=cfg["grip"], palm_swell=0.003, steps=6)

    # Revolver frame
    frame_prof = [
        (-0.020, 0.018),
        (-0.012, cyl_z + cyl_r + 0.013),
        (barrel_y0 + 0.008, cyl_z + cyl_r + 0.013),
        (barrel_y0 + 0.008, cyl_z + cyl_r + 0.003),
        (cyl_y0 - 0.002, cyl_z + cyl_r + 0.003),
        (cyl_y0 - 0.002, cyl_z - cyl_r - 0.003),
        (barrel_y0 + 0.008, cyl_z - cyl_r - 0.003),
        (barrel_y0 + 0.008, cyl_z - cyl_r - 0.013),
        (0.010, cyl_z - cyl_r - 0.013),
        (-0.020, 0.004),
    ]
    p.soft.prism(frame_prof, -0.012, 0.012, metal)

    # Exposed curved revolver hammer
    p.fine.prism([(-0.012, 0.044), (-0.030, 0.064), (-0.022, 0.069), (-0.004, 0.052)],
                 -0.0042, 0.0042, "steel_black")

    # Fluted revolving cylinder + axle/ejector
    p.round.fluted_cylinder(cyl_y0, cyl_y1, cyl_z, cyl_r, chambers=cfg["chambers"], key=metal)
    p.round.cyl((0, cyl_y0 - 0.004, cyl_z), (0, barrel_y0 + min(cfg["blen"] * 0.72, 0.095), cyl_z),
                0.0042, "steel_black", sides=8)

    b_r = 0.0085 if gid == "gun_r6_snub" else (0.0105 if gid == "gun_rx_hunter" else 0.0092)
    b_top = barrel_z + b_r + 0.005
    muzzle_end = barrel_y1 + (0.010 if "M" in slots else 0.0)
    p.round.barrel(barrel_y0, muzzle_end, barrel_z, b_r, metal, sides=12)

    lug_z0 = barrel_z - b_r - (0.012 if cfg["heavy_lug"] else 0.006)
    lug_y1 = barrel_y1 - (0.004 if cfg["heavy_lug"] else cfg["blen"] * 0.25)
    p.soft.span(-b_r * 0.96, b_r * 0.96, barrel_y0, lug_y1, lug_z0, b_top, metal)

    if gid in ("gun_r6_service", "gun_r8_longbarrel", "gun_rx_hunter"):
        vents = 2 if gid == "gun_r6_service" else 4
        span_v = (barrel_y1 - barrel_y0 - 0.026)
        for i in range(vents):
            vy0 = barrel_y0 + 0.012 + i * (span_v / vents)
            p.hard.span(-b_r * 0.99, b_r * 0.99, vy0, vy0 + span_v / vents * 0.55,
                        barrel_z + b_r - 0.001, b_top - 0.003, "bore_dark")

    if cfg["comp"]:
        p.soft.span(-0.0115, 0.0115, barrel_y1 - 0.032, barrel_y1,
                    lug_z0 + 0.002, b_top + 0.002, "steel_black")
        for i in range(2):
            py = barrel_y1 - 0.026 + i * 0.012
            p.hard.span(-0.012, 0.012, py, py + 0.005, barrel_z - 0.004, barrel_z + 0.006, "bore_dark")

    p.fine.trigger_group(0.036, -0.001, guard_front_y=0.064, guard_back_y=0.010,
                         guard_drop=0.027, width=0.013, frame_top_z=cyl_z - cyl_r - 0.008,
                         key=metal, trig_key="steel_black")
    p.fine.iron_sights(cyl_y0 - 0.010, barrel_y1 - 0.012, b_top, height=0.007, width=0.012)

    if "M" in slots:
        p.set_socket("socket_muzzle", (0.0, muzzle_end, barrel_z))
    if "T" in slots:
        ry0 = cyl_y0 + 0.002
        ry1 = min(barrel_y1 - 0.025, ry0 + (0.085 if gid == "gun_r6_service" else 0.145))
        rail_z_base = max(b_top, cyl_z + cyl_r + 0.013)
        p.soft.span(-0.0085, 0.0085, ry0 + 0.002, ry1 - 0.002, b_top - 0.003, rail_z_base + 0.001, "steel_black")
        top_z = p.hard.picatinny_rail(ry0, ry1, rail_z_base, width=0.019, height=0.0055,
                                      teeth=5 if gid == "gun_r6_service" else 8)
        p.set_socket("socket_top", (0.0, 0.5 * (ry0 + ry1), top_z))
    if "U" in slots:
        uy0 = barrel_y0 + 0.006
        uy1 = min(lug_y1 - 0.004, uy0 + 0.055)
        under_z = p.hard.picatinny_rail(uy0, uy1, lug_z0, width=0.016, height=0.0045,
                                        teeth=max(2, int((uy1 - uy0) / 0.014)), upside_down=True)
        p.set_socket("socket_under", (0.0, 0.5 * (uy0 + uy1), under_z))

    return p


# ============================================================ 3. SMGs (4)

def build_smg(spec):
    gid = spec["id"]
    p = GunPiece(gid, seed=spec["seed"])

    if gid == "gun_v9_compact":
        # Ultra-compact stamped-box SMG with straight 9mm stick mag & flash hider (NO stock, S! ~33.5cm)
        rec_y0, rec_y1 = -0.055, 0.215
        rec_z0, rec_z1 = 0.012, 0.072
        barrel_z = 0.048
        yb, zb = p.round.rounded_grip(y_top=-0.004, z_top=0.018, height=0.095, depth=0.044,
                                      width=0.029, rake_deg=10.0, key="grip_polymer", steps=5)
        # Distinct lower trigger housing + beveled upper receiver
        p.soft.span(-0.019, 0.019, rec_y0 + 0.004, 0.088, rec_z0, 0.036, "polymer_black")
        p.soft.span(-0.020, 0.020, rec_y0, rec_y1, 0.034, rec_z1, "steel_dark")
        # Vented polymer front shroud
        _add_vented_handguard(p, 0.084, rec_y1 - 0.004, rec_z0 - 0.004, 0.062, 0.022,
                              slots=3, key="polymer_black", rail_rib_key="polymer_black")
        # Stockless rear hinge adapter
        p.soft.span(-0.016, 0.016, rec_y0 - 0.012, rec_y0, rec_z0 + 0.008, rec_z1 - 0.008, "steel_black")
        _add_ejection_port(p, 0.032, 0.086, 0.042, 0.060, 0.020, "steel_bright")
        _add_charging_handle(p.fine, 0.125, 0.058, 0.020, 0.018)
        _add_side_controls(p, 0.018, 0.026, 0.019)
        # Barrel + compact birdcage flash hider
        p.round.barrel(rec_y1 - 0.01, rec_y1 + 0.024, barrel_z, 0.0082, "steel_dark", sides=10)
        muzzle_y = p.round.flash_hider(rec_y1 + 0.022, barrel_z, 0.0082, length=0.030, key="steel_black")
        # Straight 9mm stick magazine
        mag_y, mag_z = p.soft.magazine_box(yb, zb + 0.012, 0.030, 0.020, 0.068, rake_deg=-6.0, curve=0.0,
                                           segments=2, key="steel_dark", base_key="polymer_black")
        p.fine.trigger_group(0.038, -0.001, guard_front_y=0.068, guard_back_y=0.011,
                             guard_drop=0.027, width=0.014, frame_top_z=rec_z0 + 0.005,
                             key="polymer_black", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(rec_y0 + 0.022, rec_y1 - 0.025, rec_z1, width=0.021, height=0.006, teeth=9)
        under_z = p.hard.picatinny_rail(0.095, rec_y1 - 0.012, rec_z0 - 0.004, width=0.021, height=0.006, teeth=6, upside_down=True)
        p.fine.iron_sights(rec_y0 + 0.010, rec_y1 - 0.010, rec_z1, height=0.009, width=0.014, style="peep")
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.5 * (rec_y0 + 0.022 + rec_y1 - 0.025), top_z))
        p.set_socket("socket_under", (0.0, 0.5 * (0.095 + rec_y1 - 0.012), under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))
        p.set_socket("socket_stock", (0.0, rec_y0 - 0.012, 0.5 * (rec_z0 + rec_z1)))

    elif gid == "gun_t9_tactical":
        # Modern tactical SMG with upper/lower split, 3D vented forend, STRAIGHT 9mm mag & flash hider (NO stock, S! ~48cm)
        rec_y0, rec_y1 = -0.065, 0.185
        hg_y1 = 0.355
        rec_z0, rec_z1 = 0.014, 0.074
        barrel_z = 0.048
        p.round.rounded_grip(y_top=-0.010, z_top=0.020, height=0.100, depth=0.044,
                             width=0.029, rake_deg=17.0, key="grip_polymer", finger_grooves=True, steps=5)
        # Separate beveled lower receiver + upper receiver seam
        p.soft.span(-0.019, 0.019, rec_y0 + 0.004, rec_y1, rec_z0, 0.039, "polymer_black")
        p.soft.span(-0.021, 0.021, rec_y0, rec_y1, 0.037, rec_z1, "polymer_grey")
        _add_magwell_collar(p, 0.090, 0.146, -0.026, rec_z0 + 0.006, 0.0175, "polymer_black")
        # 3D ventilated tactical handguard
        _add_vented_handguard(p, rec_y1 - 0.004, hg_y1, 0.023, 0.070, 0.021,
                              slots=4, key="steel_black", rail_rib_key="steel_dark")
        p.soft.span(-0.017, 0.017, rec_y0 - 0.014, rec_y0, rec_z0 + 0.010, rec_z1 - 0.008, "steel_dark")
        _add_ejection_port(p, 0.065, 0.125, 0.042, 0.060, 0.021, "steel_bright", dust_cover=True)
        _add_charging_handle(p.fine, 0.220, 0.056, 0.021, 0.020)
        _add_side_controls(p, 0.016, 0.028, 0.019, y_magrel=0.096, z_magrel=0.010)
        p.round.barrel(rec_y1, hg_y1 + 0.016, barrel_z, 0.0085, "steel_dark", sides=10)
        muzzle_y = p.round.flash_hider(hg_y1 + 0.014, barrel_z, 0.0085, length=0.032, key="steel_black")
        # STRAIGHT 9mm tactical stick mag (per Round 2 contract)
        mag_y, mag_z = p.soft.magazine_box(0.118, -0.024, 0.034, 0.021, 0.145, rake_deg=5.0, curve=0.0,
                                           segments=2, key="polymer_black", ribs=True)
        p.fine.trigger_group(0.038, -0.001, guard_front_y=0.078, guard_back_y=0.011,
                             guard_drop=0.028, width=0.014, frame_top_z=rec_z0 + 0.005,
                             key="polymer_black", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(rec_y0 + 0.020, hg_y1 - 0.024, rec_z1, width=0.021, height=0.006, teeth=14)
        under_z = p.hard.picatinny_rail(0.205, hg_y1 - 0.018, 0.023, width=0.021, height=0.006, teeth=7, upside_down=True)
        p.fine.iron_sights(rec_y0 + 0.009, hg_y1 - 0.012, rec_z1, height=0.010, width=0.015, style="peep")
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.5 * (rec_y0 + 0.020 + hg_y1 - 0.024), top_z))
        p.set_socket("socket_under", (0.0, 0.5 * (0.205 + hg_y1 - 0.018), under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))
        p.set_socket("socket_stock", (0.0, rec_y0 - 0.014, 0.5 * (rec_z0 + rec_z1)))

    elif gid == "gun_c45_smg":
        # Rugged .45 SMG with tubular upper, grained wood forend, straight steel mag & muzzle brake (NO stock, S! ~50.5cm)
        rec_y0, rec_y1 = -0.072, 0.215
        hg_y1 = 0.345
        barrel_z = 0.052
        p.round.rounded_grip(y_top=-0.010, z_top=0.018, height=0.102, depth=0.044,
                             width=0.029, rake_deg=15.0, key="grip_wood", steps=5)
        p.soft.span(-0.018, 0.018, rec_y0 + 0.005, 0.165, 0.010, 0.042, "steel_dark")
        p.round.cyl((0, rec_y0, barrel_z), (0, rec_y1, barrel_z), 0.022, "steel_worn", sides=12)
        p.round.cyl((0, rec_y1, barrel_z), (0, hg_y1, barrel_z), 0.0165, "steel_dark", sides=10)
        # Subdivided dark walnut forend for clear wood grain
        p.chunk.oct_loft([
            (0.175, 0.016, 0.048, 0.022, 0.34),
            (hg_y1 - 0.012, 0.018, 0.048, 0.021, 0.34),
        ], "wood_dark", subdiv=4)
        _add_magwell_collar(p, 0.095, 0.155, -0.028, 0.016, 0.0185, "steel_dark")
        mag_y, mag_z = p.soft.magazine_box(0.125, -0.026, 0.042, 0.024, 0.155, rake_deg=2.0, curve=0.0,
                                           segments=2, key="steel_black", ribs=True)
        p.soft.span(-0.018, 0.018, rec_y0 - 0.016, rec_y0 + 0.002, 0.024, 0.068, "steel_black")
        _add_ejection_port(p, 0.070, 0.135, 0.046, 0.064, 0.0215, "steel_bright")
        _add_charging_handle(p.fine, 0.155, 0.056, 0.022, 0.022, "steel_bright")
        _add_side_controls(p, 0.018, 0.026, 0.018, y_magrel=0.096, z_magrel=0.006)
        p.round.barrel(hg_y1 - 0.01, hg_y1 + 0.040, barrel_z, 0.0098, "steel_dark", sides=10)
        muzzle_y = p.round.flash_hider(hg_y1 + 0.038, barrel_z, 0.0098, length=0.034, style="slant", key="steel_black")
        p.fine.trigger_group(0.038, -0.001, guard_front_y=0.075, guard_back_y=0.011,
                             guard_drop=0.028, width=0.014, frame_top_z=0.015,
                             key="steel_dark", trig_key="steel_bright")
        p.soft.span(-0.011, 0.011, rec_y0 + 0.030, rec_y1 - 0.020, 0.068, 0.076, "steel_black")
        top_z = p.hard.picatinny_rail(rec_y0 + 0.030, rec_y1 - 0.020, 0.076, width=0.021, height=0.006, teeth=8)
        under_z = p.hard.picatinny_rail(0.195, hg_y1 - 0.024, 0.017, width=0.021, height=0.006, teeth=6, upside_down=True)
        p.fine.iron_sights(rec_y0 + 0.016, hg_y1 - 0.005, 0.074, height=0.011, width=0.015, style="hood")
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.5 * (rec_y0 + 0.030 + rec_y1 - 0.020), top_z))
        p.set_socket("socket_under", (0.0, 0.5 * (0.195 + hg_y1 - 0.024), under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))
        p.set_socket("socket_stock", (0.0, rec_y0 - 0.016, 0.046))

    elif gid == "gun_q9_machine_pistol":
        # Compact high-rate machine pistol with 3D front shroud vents, straight 9mm stick mag (M U G! ~30cm)
        rec_y0, rec_y1 = -0.048, 0.185
        rec_z0, rec_z1 = 0.012, 0.066
        barrel_z = 0.046
        yb, zb = p.round.rounded_grip(y_top=-0.006, z_top=0.018, height=0.095, depth=0.043,
                                      width=0.028, rake_deg=11.0, key="grip_polymer", steps=5)
        # Split lower & upper stamped receiver + 3D vented nose shroud
        p.soft.span(-0.0155, 0.0155, rec_y0, 0.096, rec_z0, 0.034, "polymer_black")
        p.soft.span(-0.0165, 0.0165, rec_y0, 0.098, 0.032, rec_z1, "steel_dark")
        _add_vented_handguard(p, 0.096, rec_y1, rec_z0, rec_z1, 0.0165,
                              slots=3, key="steel_dark", rail_rib_key="steel_worn")
        p.fine.cyl((0, rec_y0 - 0.008, 0.040), (0, rec_y0, 0.040), 0.007, "steel_black", sides=8)
        _add_ejection_port(p, 0.025, 0.072, 0.038, 0.058, 0.0165, "steel_bright")
        _add_side_controls(p, 0.014, 0.024, 0.0155)
        p.fine.cyl((0, 0.045, rec_z1), (0, 0.045, rec_z1 + 0.010), 0.0065, "steel_black", sides=8)
        p.round.barrel(rec_y1 - 0.01, rec_y1 + 0.028, barrel_z, 0.0078, "steel_dark", sides=10)
        muzzle_y = p.round.flash_hider(rec_y1 + 0.026, barrel_z, 0.0078, length=0.029, key="steel_black")
        mag_y, mag_z = p.soft.magazine_box(yb, zb + 0.010, 0.032, 0.020, 0.098, rake_deg=-6.0, curve=0.0,
                                           segments=2, key="steel_black")
        p.fine.trigger_group(0.038, -0.001, guard_front_y=0.068, guard_back_y=0.011,
                             guard_drop=0.027, width=0.0135, frame_top_z=rec_z0 + 0.005,
                             key="steel_dark", trig_key="steel_bright")
        under_z = p.hard.picatinny_rail(0.088, rec_y1 - 0.012, rec_z0, width=0.019, height=0.0055, teeth=5, upside_down=True)
        p.fine.iron_sights(rec_y0 + 0.010, rec_y1 - 0.010, rec_z1, height=0.008, width=0.014)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_under", (0.0, 0.5 * (0.088 + rec_y1 - 0.012), under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))

    return p


# ============================================================ 4. HUNTING RIFLES (5)

def build_hunting_rifle(spec):
    gid = spec["id"]
    p = GunPiece(gid, seed=spec["seed"])

    if gid == "gun_h7_bolt":
        # Classic sporter walnut bolt-action (M T U, ~1.08m)
        barrel_z = 0.050
        _add_classic_stock(p, y_wrist=-0.025, y_butt=-0.355, z_wrist=0.002, z_comb=0.024,
                           z_butt_top=0.016, z_butt_bot=-0.105, hw_wrist=0.017, hw_butt=0.022,
                           key="wood_walnut", pad_key="rubber", monte_carlo=True,
                           y_join=0.025, z_join_bot=-0.014, z_join_top=0.035)
        p.chunk.oct_loft([
            (-0.02, -0.016, 0.034, 0.019, 0.36),
            (0.18, -0.014, 0.038, 0.021, 0.36),
            (0.41, 0.010, 0.044, 0.016, 0.40),
            (0.45, 0.022, 0.046, 0.013, 0.44),
        ], "wood_walnut", subdiv=3, v_subdiv=3)
        p.round.cyl((0, 0.025, barrel_z), (0, 0.215, barrel_z), 0.0175, "steel_dark", sides=12)
        _add_ejection_port(p, 0.085, 0.165, 0.046, 0.062, 0.0175, "steel_bright")
        p.round.bolt_handle(0.055, barrel_z, x_start=0.016, length=0.036, drop=0.022, key="steel_bright")
        p.soft.span(-0.012, 0.012, 0.090, 0.175, -0.017, -0.012, "steel_black")
        muzzle_y = p.round.barrel(0.210, 0.725, barrel_z, 0.0115, "steel_dark", r_end=0.0085, sides=12)
        p.fine.trigger_group(0.045, -0.002, guard_front_y=0.075, guard_back_y=0.020,
                             guard_drop=0.026, width=0.013, frame_top_z=-0.008,
                             key="steel_black", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(0.045, 0.195, barrel_z + 0.0175, width=0.020, height=0.006, teeth=8)
        under_z = p.hard.picatinny_rail(0.310, 0.395, 0.008, width=0.019, height=0.0055, teeth=4, upside_down=True)
        p.fine.iron_sights(None, 0.705, barrel_z + 0.0085, height=0.009)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.120, top_z))
        p.set_socket("socket_under", (0.0, 0.352, under_z))

    elif gid == "gun_l9_lever":
        # Western lever-action carbine (T U, ~0.97m)
        barrel_z = 0.050
        _add_classic_stock(p, y_wrist=-0.020, y_butt=-0.340, z_wrist=0.006, z_comb=0.020,
                           z_butt_top=0.014, z_butt_bot=-0.098, hw_wrist=0.0155, hw_butt=0.020,
                           key="wood_dark", pad_key="brass", y_join=0.036, z_join_bot=0.005, z_join_top=0.054)
        p.soft.span(-0.016, 0.016, 0.022, 0.185, 0.002, 0.063, "steel_dark")
        p.fine.prism([(0.028, 0.052), (0.008, 0.070), (0.016, 0.075), (0.036, 0.058)],
                     -0.004, 0.004, "steel_black")
        p.fine.span(0.0155, 0.0178, 0.105, 0.148, 0.022, 0.038, "brass")
        p.fine.pipe([
            (0, 0.072, 0.004),
            (0, 0.074, -0.034),
            (0, -0.055, -0.044),
            (0, -0.068, -0.022),
            (0, -0.028, -0.006),
            (0, 0.022, 0.004),
        ], 0.0050, "steel_black", sides=6)
        p.fine.prism([(0.040, 0.006), (0.049, 0.006), (0.047, -0.016), (0.041, -0.017)],
                     -0.0032, 0.0032, "steel_bright")
        p.round.barrel(0.180, 0.630, barrel_z, 0.0095, "steel_dark", sides=12)
        p.round.cyl((0, 0.180, barrel_z - 0.021), (0, 0.605, barrel_z - 0.021), 0.0085, "steel_black", sides=10)
        p.chunk.oct_loft([
            (0.185, 0.014, 0.048, 0.018, 0.36),
            (0.415, 0.016, 0.047, 0.016, 0.36),
        ], "wood_dark", subdiv=4)
        for by in (0.395, 0.565):
            p.soft.span(-0.017, 0.017, by, by + 0.014, 0.018, 0.061, "steel_black")
        top_z = p.hard.picatinny_rail(0.055, 0.172, 0.063, width=0.019, height=0.0055, teeth=6)
        under_z = p.hard.picatinny_rail(0.285, 0.375, 0.015, width=0.018, height=0.005, teeth=4, upside_down=True)
        p.fine.iron_sights(0.220, 0.612, barrel_z + 0.0095, height=0.010, style="hood")
        p.set_socket("socket_top", (0.0, 0.113, top_z))
        p.set_socket("socket_under", (0.0, 0.330, under_z))

    elif gid == "gun_h30_semi":
        # Sleek semi-auto hunting/ranch rifle with clean flat-normal mag & rich grained walnut (M T U G, ~1.04m)
        barrel_z = 0.050
        _add_classic_stock(p, y_wrist=-0.022, y_butt=-0.345, z_wrist=0.004, z_comb=0.022,
                           z_butt_top=0.015, z_butt_bot=-0.102, hw_wrist=0.017, hw_butt=0.021,
                           key="wood_walnut", pad_key="rubber", y_join=0.032, z_join_bot=0.007, z_join_top=0.056)
        # Sculpted two-piece receiver (lower housing + upper steel receiver)
        p.soft.span(-0.0185, 0.0185, 0.018, 0.220, 0.006, 0.034, "steel_dark")
        p.soft.span(-0.0195, 0.0195, 0.018, 0.220, 0.032, 0.070, "steel_worn")
        _add_magwell_collar(p, 0.108, 0.182, -0.006, 0.012, 0.0165, "steel_dark")
        _add_ejection_port(p, 0.095, 0.168, 0.044, 0.062, 0.0195, "steel_bright")
        _add_charging_handle(p.fine, 0.135, 0.052, 0.0195, 0.020, "steel_black")
        _add_side_controls(p, 0.060, 0.020, 0.0185)
        # Subdivided walnut forend for clear wood grain
        p.chunk.oct_loft([
            (0.220, 0.012, 0.052, 0.020, 0.36),
            (0.455, 0.020, 0.050, 0.016, 0.40),
        ], "wood_walnut", subdiv=4, v_subdiv=3)
        p.soft.span(-0.012, 0.012, 0.458, 0.488, 0.032, 0.062, "steel_black")
        muzzle_y = p.round.barrel(0.215, 0.695, barrel_z, 0.0105, "steel_dark", r_end=0.0088, sides=12)
        # Clean 4-sided hardened-normal magazine (ZERO specular blotch!)
        mag_y, mag_z = p.soft.magazine_box(0.145, -0.004, 0.066, 0.024, 0.066, rake_deg=5.0, curve=0.006,
                                           segments=2, key="steel_black", ribs=True)
        p.fine.trigger_group(0.046, -0.002, guard_front_y=0.080, guard_back_y=0.020,
                             guard_drop=0.027, width=0.014, frame_top_z=0.012,
                             key="steel_black", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(0.045, 0.205, 0.070, width=0.020, height=0.006, teeth=8)
        under_z = p.hard.picatinny_rail(0.320, 0.420, 0.016, width=0.019, height=0.0055, teeth=5, upside_down=True)
        p.fine.iron_sights(None, 0.678, barrel_z + 0.0088, height=0.0085)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.125, top_z))
        p.set_socket("socket_under", (0.0, 0.370, under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))

    elif gid == "gun_hm_mountain":
        # Lightweight OD-green synthetic + brushed stainless alpine bolt-action (M T, ~0.99m)
        barrel_z = 0.050
        _add_classic_stock(p, y_wrist=-0.024, y_butt=-0.335, z_wrist=0.004, z_comb=0.023,
                           z_butt_top=0.015, z_butt_bot=-0.098, hw_wrist=0.0155, hw_butt=0.020,
                           key="polymer_od", pad_key="rubber",
                           y_join=0.025, z_join_bot=-0.012, z_join_top=0.036)
        p.chunk.oct_loft([
            (-0.02, -0.014, 0.036, 0.017, 0.36),
            (0.18, -0.010, 0.040, 0.0185, 0.36),
            (0.38, 0.016, 0.044, 0.0145, 0.40),
        ], "polymer_od", subdiv=2)
        p.soft.span(-0.018, 0.018, 0.230, 0.340, 0.008, 0.036, "grip_rubber")
        p.round.cyl((0, 0.022, barrel_z), (0, 0.205, barrel_z), 0.017, "steel_bright", sides=12)
        _add_ejection_port(p, 0.082, 0.158, 0.046, 0.061, 0.017, "steel_dark")
        p.round.bolt_handle(0.052, barrel_z, x_start=0.015, length=0.034, drop=0.020, key="steel_bright")
        muzzle_y = p.round.barrel(0.200, 0.655, barrel_z, 0.0105, "steel_bright", r_end=0.0078, sides=12)
        p.fine.trigger_group(0.044, -0.002, guard_front_y=0.074, guard_back_y=0.020,
                             guard_drop=0.025, width=0.013, frame_top_z=-0.006,
                             key="steel_black", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(0.040, 0.188, barrel_z + 0.017, width=0.020, height=0.006, teeth=8)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.114, top_z))

    elif gid == "gun_c10_classic":
        # Vintage full-stock military wooden rifle with twin barrel bands & visible birch grain (T U, ~1.14m)
        barrel_z = 0.050
        _add_classic_stock(p, y_wrist=-0.022, y_butt=-0.355, z_wrist=0.002, z_comb=0.019,
                           z_butt_top=0.013, z_butt_bot=-0.106, hw_wrist=0.0175, hw_butt=0.021,
                           key="wood_light", pad_key="brass",
                           y_join=0.025, z_join_bot=-0.015, z_join_top=0.038)
        p.chunk.oct_loft([
            (-0.02, -0.018, 0.038, 0.020, 0.34),
            (0.20, -0.014, 0.044, 0.021, 0.34),
            (0.48, 0.012, 0.046, 0.017, 0.36),
            (0.68, 0.024, 0.048, 0.014, 0.38),
        ], "wood_light", subdiv=3, v_subdiv=3)
        p.chunk.oct_loft([
            (0.22, 0.044, 0.066, 0.017, 0.38),
            (0.58, 0.044, 0.062, 0.014, 0.38),
        ], "wood_light", subdiv=4)
        for by in (0.370, 0.565, 0.665):
            p.soft.span(-0.0185, 0.0185, by, by + 0.016, 0.018, 0.064, "steel_dark")
        p.round.cyl((0, 0.025, barrel_z), (0, 0.220, barrel_z), 0.018, "steel_dark", sides=12)
        p.round.bolt_handle(0.068, barrel_z, x_start=0.016, length=0.038, drop=0.006, key="steel_bright")
        p.round.barrel(0.215, 0.785, barrel_z, 0.010, "steel_dark", r_end=0.0082, sides=12)
        p.round.cyl((0, 0.660, 0.034), (0, 0.765, 0.034), 0.003, "steel_worn", sides=6)
        p.fine.trigger_group(0.046, -0.002, guard_front_y=0.078, guard_back_y=0.020,
                             guard_drop=0.027, width=0.0135, frame_top_z=-0.010,
                             key="steel_dark", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(0.065, 0.195, barrel_z + 0.018, width=0.020, height=0.006, teeth=7)
        under_z = p.hard.picatinny_rail(0.415, 0.515, 0.014, width=0.018, height=0.005, teeth=5, upside_down=True)
        p.fine.iron_sights(0.240, 0.765, barrel_z + 0.009, height=0.012, style="hood")
        p.set_socket("socket_top", (0.0, 0.130, top_z))
        p.set_socket("socket_under", (0.0, 0.465, under_z))

    return p


# ============================================================ 5. SNIPER RIFLES (4)

def build_sniper_rifle(spec):
    gid = spec["id"]
    p = GunPiece(gid, seed=spec["seed"])

    if gid == "gun_s308_precision":
        # Modern tactical FDE chassis bolt-action (M T U G, ~1.16m)
        barrel_z = 0.056
        p.round.rounded_grip(y_top=-0.008, z_top=0.020, height=0.102, depth=0.044,
                             width=0.029, rake_deg=12.0, key="grip_rubber", steps=5)
        p.soft.span(-0.016, 0.016, -0.345, -0.020, 0.020, 0.052, "polymer_fde")
        p.soft.span(-0.015, 0.015, -0.345, -0.024, -0.062, -0.040, "polymer_fde")
        p.soft.span(-0.017, 0.017, -0.345, -0.305, -0.072, 0.052, "polymer_fde")
        p.soft.span(-0.019, 0.019, -0.362, -0.345, -0.074, 0.052, "rubber")
        p.soft.span(-0.019, 0.019, -0.275, -0.145, 0.062, 0.082, "polymer_black")
        for cy in (-0.250, -0.175):
            p.round.cyl((0, cy, 0.048), (0, cy, 0.064), 0.0055, "steel_bright", sides=6)
        p.soft.span(-0.0195, 0.0195, -0.025, 0.235, 0.014, 0.042, "polymer_fde")
        p.soft.span(-0.020, 0.020, -0.025, 0.235, 0.040, 0.078, "steel_dark")
        _add_magwell_collar(p, 0.104, 0.186, 0.004, 0.018, 0.018, "polymer_fde")
        _add_vented_handguard(p, 0.235, 0.560, 0.023, 0.077, 0.021,
                              slots=5, key="polymer_fde", rail_rib_key="polymer_fde")
        _add_ejection_port(p, 0.090, 0.175, 0.048, 0.068, 0.020, "steel_bright")
        p.round.bolt_handle(0.058, barrel_z, x_start=0.019, length=0.042, drop=0.020, knob_r=0.010, key="steel_black")
        muzzle_y = p.round.barrel(0.220, 0.800, barrel_z, 0.0135, "steel_dark", r_end=0.012, sides=12)
        mag_y, mag_z = p.soft.magazine_box(0.145, 0.006, 0.074, 0.025, 0.100, rake_deg=4.0, curve=0.008,
                                           segments=2, key="steel_black", ribs=True)
        p.fine.trigger_group(0.042, -0.001, guard_front_y=0.080, guard_back_y=0.015,
                             guard_drop=0.029, width=0.0145, frame_top_z=0.018,
                             key="steel_black", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(0.010, 0.545, 0.078, width=0.021, height=0.0065, teeth=14)
        under_z = p.hard.picatinny_rail(0.390, 0.545, 0.023, width=0.021, height=0.006, teeth=7, upside_down=True)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.195, top_z))
        p.set_socket("socket_under", (0.0, 0.468, under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))

    elif gid == "gun_s24_marksman":
        # Semi-auto DMR battle rifle (M T U G, ~1.09m)
        barrel_z = 0.054
        p.round.rounded_grip(y_top=-0.008, z_top=0.020, height=0.100, depth=0.044,
                             width=0.029, rake_deg=17.0, key="grip_polymer", finger_grooves=True, steps=5)
        p.soft.prism([
            (-0.335, -0.068), (-0.335, 0.060), (-0.025, 0.060), (-0.025, 0.022), (-0.190, -0.045),
        ], -0.018, 0.018, "polymer_od")
        p.soft.span(-0.020, 0.020, -0.352, -0.335, -0.070, 0.060, "rubber")
        p.soft.span(-0.020, 0.020, -0.255, -0.115, 0.056, 0.070, "rubber")
        # Upper + lower DMR receiver split
        p.soft.span(-0.0195, 0.0195, -0.032, 0.215, 0.014, 0.042, "steel_dark")
        p.soft.span(-0.0205, 0.0205, -0.032, 0.215, 0.040, 0.076, "steel_worn")
        _add_magwell_collar(p, 0.095, 0.185, -0.016, 0.016, 0.018, "steel_dark")
        _add_vented_handguard(p, 0.215, 0.515, 0.022, 0.076, 0.0225,
                              slots=5, key="steel_black", rail_rib_key="steel_dark")
        p.soft.span(-0.013, 0.013, 0.518, 0.550, 0.036, 0.072, "steel_dark")
        p.round.barrel(0.210, 0.704, barrel_z, 0.0118, "steel_dark", r_end=0.0105, sides=12)
        muzzle_y = p.round.flash_hider(0.702, barrel_z, 0.0105, length=0.038, key="steel_black")
        _add_ejection_port(p, 0.085, 0.160, 0.044, 0.064, 0.0205, "steel_bright", dust_cover=True)
        _add_charging_handle(p.fine, 0.030, 0.062, 0.0205, 0.018)
        _add_side_controls(p, 0.018, 0.028, 0.0195, y_magrel=0.102, z_magrel=0.014)
        mag_y, mag_z = p.soft.magazine_box(0.140, -0.014, 0.072, 0.025, 0.125, rake_deg=4.0, curve=0.010,
                                           segments=3, key="steel_worn", ribs=True)
        p.fine.trigger_group(0.040, -0.001, guard_front_y=0.082, guard_back_y=0.013,
                             guard_drop=0.028, width=0.0145, frame_top_z=0.018,
                             key="steel_dark", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(-0.015, 0.505, 0.076, width=0.021, height=0.0065, teeth=14)
        under_z = p.hard.picatinny_rail(0.350, 0.495, 0.022, width=0.021, height=0.006, teeth=7, upside_down=True)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.160, top_z))
        p.set_socket("socket_under", (0.0, 0.422, under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))

    elif gid == "gun_dr_semi_sniper":
        # Eastern thumbhole wooden semi-auto sniper with grained wood & flash hider (M T G, ~1.21m)
        barrel_z = 0.052
        _add_classic_stock(p, y_wrist=-0.015, y_butt=-0.355, z_wrist=0.008, z_comb=0.036,
                           z_butt_top=0.034, z_butt_bot=-0.088, hw_wrist=0.017, hw_butt=0.020,
                           key="wood_light", pad_key="rubber", thumbhole=True)
        p.soft.span(-0.0175, 0.0175, 0.010, 0.245, 0.012, 0.044, "steel_dark")
        p.soft.span(-0.018, 0.018, 0.010, 0.245, 0.042, 0.072, "steel_worn")
        _add_ejection_port(p, 0.095, 0.180, 0.044, 0.062, 0.018, "steel_bright")
        _add_charging_handle(p.fine, 0.138, 0.048, 0.018, 0.022, "steel_black")
        _add_side_controls(p, 0.062, 0.026, 0.0175)
        # Subdivided grained wooden slotted handguard
        p.chunk.oct_loft([
            (0.245, 0.020, 0.068, 0.0185, 0.34),
            (0.555, 0.026, 0.064, 0.016, 0.36),
        ], "wood_light", subdiv=5)
        for i in range(6):
            vy = 0.268 + i * 0.044
            p.hard.span(-0.019, 0.019, vy, vy + 0.024, 0.040, 0.054, "bore_dark")
        p.soft.span(-0.010, 0.010, 0.560, 0.592, 0.042, 0.074, "steel_black")
        p.round.barrel(0.240, 0.815, barrel_z, 0.010, "steel_dark", r_end=0.0085, sides=12)
        muzzle_y = p.round.flash_hider(0.812, barrel_z, 0.0085, length=0.043, key="steel_black")
        p.fine.iron_sights(None, 0.798, barrel_z + 0.0085, height=0.016, style="hood")
        mag_y, mag_z = p.soft.magazine_box(0.165, 0.012, 0.076, 0.024, 0.098, rake_deg=8.0, curve=0.010,
                                           segments=3, key="steel_dark", ribs=True)
        p.fine.trigger_group(0.048, -0.002, guard_front_y=0.084, guard_back_y=0.020,
                             guard_drop=0.027, width=0.0135, frame_top_z=0.016,
                             key="steel_dark", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(0.030, 0.220, 0.072, width=0.020, height=0.006, teeth=9)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.125, top_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))

    elif gid == "gun_tl_longshot":
        # Heavy extreme-range composite target bolt-action (M T U, ~1.25m)
        barrel_z = 0.056
        p.chunk.oct_loft([
            (-0.355, -0.105, 0.046, 0.024, 0.28),
            (-0.220, -0.068, 0.052, 0.023, 0.28),
            (-0.075, -0.028, 0.024, 0.019, 0.34),
            (0.030, -0.022, 0.042, 0.023, 0.26),
            (0.240, -0.018, 0.048, 0.025, 0.24),
            (0.540, 0.014, 0.050, 0.022, 0.26),
        ], "polymer_grey", subdiv=2)
        p.soft.span(-0.024, 0.024, -0.376, -0.354, -0.105, 0.046, "rubber")
        p.soft.span(-0.021, 0.021, -0.052, 0.005, -0.030, 0.026, "grip_rubber")
        p.soft.span(-0.021, 0.021, 0.025, 0.255, 0.034, 0.080, "steel_worn")
        _add_ejection_port(p, 0.095, 0.190, 0.050, 0.070, 0.021, "steel_bright")
        p.round.bolt_handle(0.055, barrel_z, x_start=0.020, length=0.044, drop=0.020, knob_r=0.010, key="steel_bright")
        muzzle_y = p.round.barrel(0.245, 0.875, barrel_z, 0.0155, "steel_bright", r_end=0.0135, sides=12)
        p.fine.trigger_group(0.046, -0.002, guard_front_y=0.082, guard_back_y=0.020,
                             guard_drop=0.028, width=0.0145, frame_top_z=-0.012,
                             key="steel_black", trig_key="steel_bright")
        p.soft.span(-0.012, 0.012, 0.035, 0.250, 0.078, 0.086, "steel_black")
        top_z = p.hard.picatinny_rail(0.035, 0.250, 0.086, width=0.021, height=0.0065, teeth=10)
        under_z = p.hard.picatinny_rail(0.380, 0.520, 0.014, width=0.021, height=0.006, teeth=7, upside_down=True)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.142, top_z))
        p.set_socket("socket_under", (0.0, 0.450, under_z))

    return p


# ============================================================ 6. ASSAULT RIFLES (5)

def build_assault_rifle(spec):
    gid = spec["id"]
    p = GunPiece(gid, seed=spec["seed"])

    if gid == "gun_cr7_carbine":
        # Modular Western 5.56 carbine: sculpted upper/lower split, dust cover, 3D vented handguard,
        # curved 5.56 mag, birdcage flash hider, contoured collapsible stock (M T U G, ~0.84m)
        barrel_z = 0.054
        p.round.rounded_grip(y_top=-0.008, z_top=0.020, height=0.098, depth=0.043,
                             width=0.029, rake_deg=18.0, key="grip_polymer", finger_grooves=True, steps=5)
        # Buffer tube + sculpted collapsible tactical stock with cheek slope, adjustment lever & rubber pad
        p.round.cyl((0, -0.255, 0.052), (0, -0.035, 0.052), 0.0145, "steel_black", sides=10)
        p.chunk.oct_loft([
            (-0.295, -0.062, 0.068, 0.020, 0.30),
            (-0.200, -0.022, 0.068, 0.019, 0.32),
            (-0.112, 0.028, 0.066, 0.018, 0.34),
        ], "polymer_black", subdiv=2)
        # Raised cheek saddle + lower length-adjustment lever + thick rubber buttpad
        p.soft.span(-0.021, 0.021, -0.285, -0.125, 0.052, 0.072, "polymer_grey")
        p.fine.span(-0.011, 0.011, -0.225, -0.145, -0.016, 0.016, "steel_dark")
        p.soft.span(-0.021, 0.021, -0.312, -0.294, -0.064, 0.068, "rubber")
        # Distinct lower receiver + upper receiver seam line
        p.soft.span(-0.0185, 0.0185, -0.040, 0.190, 0.014, 0.042, "steel_dark")
        p.soft.span(-0.020, 0.020, -0.040, 0.190, 0.040, 0.076, "steel_worn")
        _add_magwell_collar(p, 0.088, 0.172, -0.016, 0.016, 0.0175, "steel_dark")
        # 3D ventilated tactical handguard
        _add_vented_handguard(p, 0.190, 0.415, 0.024, 0.074, 0.021,
                              slots=4, key="steel_black", rail_rib_key="steel_dark")
        # Front A-frame gas block + barrel + birdcage flash hider
        p.soft.prism([(0.420, 0.040), (0.452, 0.040), (0.442, 0.092), (0.428, 0.092)], -0.007, 0.007, "steel_black")
        p.round.barrel(0.185, 0.494, barrel_z, 0.0095, "steel_dark", sides=12)
        muzzle_y = p.round.flash_hider(0.492, barrel_z, 0.0095, length=0.038, key="steel_black")
        _add_ejection_port(p, 0.060, 0.130, 0.044, 0.062, 0.020, "steel_bright", dust_cover=True)
        _add_side_controls(p, 0.012, 0.026, 0.0185, y_magrel=0.105, z_magrel=0.012)
        # Rear T-charging handle
        p.fine.span(-0.016, 0.016, -0.056, -0.038, 0.062, 0.072, "steel_black")
        # Forward-curving 5.56 banana magazine with ribs
        mag_y, mag_z = p.soft.magazine_box(0.130, -0.014, 0.062, 0.024, 0.145, rake_deg=9.0, curve=0.026,
                                           segments=4, key="polymer_black", ribs=True)
        p.fine.trigger_group(0.038, -0.001, guard_front_y=0.076, guard_back_y=0.011,
                             guard_drop=0.028, width=0.0145, frame_top_z=0.018,
                             key="steel_dark", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(-0.025, 0.405, 0.076, width=0.021, height=0.006, teeth=14)
        under_z = p.hard.picatinny_rail(0.240, 0.395, 0.024, width=0.021, height=0.006, teeth=7, upside_down=True)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.125, top_z))
        p.set_socket("socket_under", (0.0, 0.318, under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))

    elif gid == "gun_kr5_rifle":
        # Eastern stamped-steel 5.56 rifle with grained birch stock, curved banana mag & slant brake (M T U G, ~0.92m)
        barrel_z = 0.050
        p.round.rounded_grip(y_top=-0.008, z_top=0.018, height=0.098, depth=0.041,
                             width=0.028, rake_deg=18.0, key="grip_wood", steps=5)
        p.chunk.oct_loft([
            (-0.305, -0.074, 0.028, 0.0195, 0.32),
            (-0.160, -0.028, 0.044, 0.0185, 0.32),
            (-0.024, 0.016, 0.062, 0.0175, 0.26),
        ], "wood_light", subdiv=4, v_subdiv=3)
        p.soft.span(-0.0195, 0.0195, -0.318, -0.304, -0.075, 0.028, "rubber")
        # Stamped receiver + distinct stepped ribbed dust cover
        p.soft.span(-0.018, 0.018, -0.032, 0.215, 0.012, 0.054, "steel_dark")
        p.soft.span(-0.017, 0.017, -0.030, 0.195, 0.052, 0.076, "steel_worn")
        _add_magwell_collar(p, 0.108, 0.184, 0.004, 0.016, 0.016, "steel_dark")
        _add_ejection_port(p, 0.085, 0.165, 0.044, 0.062, 0.018, "steel_bright")
        _add_charging_handle(p.fine, 0.140, 0.048, 0.018, 0.024, "steel_dark")
        _add_side_controls(p, 0.055, 0.030, 0.018)
        # Subdivided grained wooden lower & upper handguards
        p.chunk.oct_loft([
            (0.215, 0.020, 0.052, 0.019, 0.34),
            (0.385, 0.024, 0.052, 0.017, 0.36),
        ], "wood_light", subdiv=4)
        p.chunk.oct_loft([
            (0.235, 0.054, 0.078, 0.015, 0.38),
            (0.375, 0.054, 0.076, 0.014, 0.38),
        ], "wood_light", subdiv=3)
        p.round.cyl((0, 0.370, 0.068), (0, 0.445, 0.068), 0.0075, "steel_black", sides=8)
        p.soft.prism([(0.432, 0.042), (0.464, 0.042), (0.448, 0.074), (0.428, 0.074)], -0.008, 0.008, "steel_black")
        p.round.barrel(0.210, 0.570, barrel_z, 0.0092, "steel_dark", sides=12)
        muzzle_y = p.round.flash_hider(0.568, barrel_z, 0.0092, length=0.037, style="slant", key="steel_black")
        p.fine.iron_sights(None, 0.548, barrel_z + 0.009, height=0.016, style="hood")
        mag_y, mag_z = p.soft.magazine_box(0.145, 0.008, 0.064, 0.024, 0.160, rake_deg=10.0, curve=0.028,
                                           segments=4, key="polymer_fde", color=grey(0.88), ribs=True)
        p.fine.trigger_group(0.042, -0.001, guard_front_y=0.080, guard_back_y=0.013,
                             guard_drop=0.028, width=0.0135, frame_top_z=0.016,
                             key="steel_dark", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(-0.010, 0.175, 0.076, width=0.020, height=0.006, teeth=9)
        under_z = p.hard.picatinny_rail(0.245, 0.365, 0.021, width=0.020, height=0.006, teeth=6, upside_down=True)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.082, top_z))
        p.set_socket("socket_under", (0.0, 0.305, under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))

    elif gid == "gun_bp3_bullpup":
        # Compact OD-green bullpup 5.56 rifle with 3D forend vents, curved rear mag & flash hider (M T U G, ~0.76m)
        barrel_z = 0.056
        body_prof = [
            (-0.285, -0.062),
            (-0.285, 0.084),
            (0.075, 0.084),
            (0.075, 0.022),
            (-0.040, 0.018),
            (-0.080, -0.038),
            (-0.220, -0.055),
        ]
        p.soft.prism(body_prof, -0.022, 0.022, "polymer_od")
        # 3D ventilated front handguard section of bullpup
        _add_vented_handguard(p, 0.070, 0.285, 0.024, 0.084, 0.0215,
                              slots=3, key="polymer_od", rail_rib_key="polymer_od")
        p.soft.span(-0.023, 0.023, -0.265, -0.105, 0.068, 0.088, "rubber")
        p.soft.span(-0.023, 0.023, -0.304, -0.284, -0.064, 0.084, "rubber")
        p.round.rounded_grip(y_top=-0.006, z_top=0.022, height=0.098, depth=0.044,
                             width=0.0285, rake_deg=14.0, key="grip_polymer", steps=5)
        p.fine.prism([(0.065, 0.024), (0.084, 0.024), (0.040, -0.074), (0.018, -0.074)],
                     -0.012, 0.012, "polymer_od")
        p.fine.prism([(0.034, 0.016), (0.044, 0.016), (0.041, -0.016), (0.033, -0.018)],
                     -0.0036, 0.0036, "steel_bright")
        _add_magwell_collar(p, -0.192, -0.118, -0.050, -0.030, 0.018, "polymer_black")
        _add_ejection_port(p, -0.215, -0.145, 0.046, 0.064, 0.022, "steel_black")
        _add_charging_handle(p.fine, 0.165, 0.068, 0.022, 0.020, "steel_black")
        _add_side_controls(p, 0.014, 0.032, 0.022)
        p.soft.span(-0.014, 0.014, -0.080, 0.255, 0.084, 0.098, "steel_black")
        top_z = p.hard.picatinny_rail(-0.080, 0.255, 0.098, width=0.021, height=0.006, teeth=14)
        under_z = p.hard.picatinny_rail(0.115, 0.255, 0.024, width=0.021, height=0.006, teeth=6, upside_down=True)
        p.round.barrel(0.240, 0.420, barrel_z, 0.0095, "steel_dark", sides=12)
        muzzle_y = p.round.flash_hider(0.418, barrel_z, 0.0095, length=0.037, key="steel_black")
        mag_y, mag_z = p.soft.magazine_box(-0.155, -0.046, 0.062, 0.024, 0.132, rake_deg=8.0, curve=0.024,
                                           segments=4, key="polymer_black", ribs=True)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.088, top_z))
        p.set_socket("socket_under", (0.0, 0.185, under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))

    elif gid == "gun_ars_short":
        # Ultra-short two-tone FDE/black CQB rifle (NO stock, S! M T U G S, ~0.51m)
        barrel_z = 0.054
        p.round.rounded_grip(y_top=-0.008, z_top=0.020, height=0.098, depth=0.044,
                             width=0.029, rake_deg=15.0, key="grip_polymer", finger_grooves=True, steps=5)
        # Split FDE lower + upper receiver seam
        p.soft.span(-0.019, 0.019, -0.052, 0.190, 0.014, 0.044, "polymer_fde", grey(0.92))
        p.soft.span(-0.0205, 0.0205, -0.052, 0.190, 0.042, 0.078, "polymer_fde")
        _add_magwell_collar(p, 0.088, 0.172, -0.016, 0.016, 0.0175, "polymer_fde")
        p.soft.span(-0.018, 0.018, -0.068, -0.052, 0.022, 0.072, "steel_black")
        _add_vented_handguard(p, 0.190, 0.350, 0.024, 0.076, 0.0215,
                              slots=3, key="steel_black", rail_rib_key="steel_dark")
        _add_ejection_port(p, 0.062, 0.132, 0.044, 0.064, 0.0205, "steel_bright", dust_cover=True)
        _add_charging_handle(p.fine, 0.155, 0.064, 0.0215, 0.019, "steel_black")
        _add_side_controls(p, 0.012, 0.028, 0.019, y_magrel=0.105, z_magrel=0.012)
        p.round.barrel(0.185, 0.405, barrel_z, 0.0102, "steel_dark", sides=12)
        muzzle_y = p.round.flash_hider(0.403, barrel_z, 0.0102, length=0.037, key="steel_black")
        mag_y, mag_z = p.soft.magazine_box(0.130, -0.014, 0.062, 0.024, 0.140, rake_deg=9.0, curve=0.026,
                                           segments=4, key="polymer_fde", color=grey(0.88), ribs=True)
        p.fine.trigger_group(0.038, -0.001, guard_front_y=0.076, guard_back_y=0.011,
                             guard_drop=0.028, width=0.0145, frame_top_z=0.018,
                             key="steel_black", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(-0.040, 0.340, 0.078, width=0.021, height=0.006, teeth=14)
        under_z = p.hard.picatinny_rail(0.210, 0.335, 0.024, width=0.021, height=0.006, teeth=6, upside_down=True)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.145, top_z))
        p.set_socket("socket_under", (0.0, 0.272, under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))
        p.set_socket("socket_stock", (0.0, -0.068, 0.047))

    elif gid == "gun_kr62_rifle":
        # Heavy 7.62 battle/assault rifle with solid tactical stock, 3D vented forend, curved 7.62 banana mag & slant brake (M T U G, ~0.96m)
        barrel_z = 0.052
        p.round.rounded_grip(y_top=-0.008, z_top=0.018, height=0.100, depth=0.043,
                             width=0.030, rake_deg=17.0, key="grip_polymer", steps=5)
        p.chunk.oct_loft([
            (-0.320, -0.078, 0.036, 0.021, 0.30),
            (-0.165, -0.024, 0.052, 0.020, 0.30),
            (-0.028, 0.016, 0.068, 0.019, 0.24),
        ], "polymer_black", subdiv=2)
        p.soft.span(-0.0215, 0.0215, -0.338, -0.319, -0.078, 0.036, "rubber")
        # Split heavy milled receiver + stepped dust cover
        p.soft.span(-0.0195, 0.0195, -0.035, 0.225, 0.012, 0.050, "steel_dark")
        p.soft.span(-0.0205, 0.0205, -0.035, 0.225, 0.048, 0.078, "steel_worn")
        _add_magwell_collar(p, 0.110, 0.192, 0.004, 0.016, 0.0175, "steel_dark")
        _add_ejection_port(p, 0.088, 0.172, 0.046, 0.066, 0.0205, "steel_bright")
        _add_charging_handle(p.fine, 0.145, 0.052, 0.0205, 0.025, "steel_black")
        _add_side_controls(p, 0.056, 0.030, 0.0195)
        _add_vented_handguard(p, 0.225, 0.425, 0.020, 0.075, 0.0215,
                              slots=4, key="polymer_black", rail_rib_key="steel_black")
        p.soft.prism([(0.440, 0.044), (0.478, 0.044), (0.464, 0.082), (0.440, 0.082)], -0.009, 0.009, "steel_black")
        p.round.barrel(0.220, 0.588, barrel_z, 0.0108, "steel_dark", sides=12)
        muzzle_y = p.round.flash_hider(0.585, barrel_z, 0.0108, length=0.040, style="slant", key="steel_black")
        p.fine.iron_sights(None, 0.568, barrel_z + 0.010, height=0.016, style="hood")
        mag_y, mag_z = p.soft.magazine_box(0.150, 0.008, 0.072, 0.026, 0.170, rake_deg=11.0, curve=0.036,
                                           segments=4, key="steel_dark", ribs=True)
        p.fine.trigger_group(0.042, -0.001, guard_front_y=0.082, guard_back_y=0.013,
                             guard_drop=0.029, width=0.0145, frame_top_z=0.016,
                             key="steel_dark", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(-0.015, 0.205, 0.078, width=0.021, height=0.006, teeth=10)
        under_z = p.hard.picatinny_rail(0.255, 0.405, 0.020, width=0.021, height=0.006, teeth=7, upside_down=True)
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.095, top_z))
        p.set_socket("socket_under", (0.0, 0.330, under_z))
        p.set_socket("socket_magazine", (0.0, mag_y, mag_z))

    return p


# ============================================================ 7. PUMP SHOTGUNS (4)

def build_pump_shotgun(spec):
    gid = spec["id"]
    p = GunPiece(gid, seed=spec["seed"])

    if gid == "gun_sg6_pump":
        # Standard walnut riot/utility 20" pump shotgun (M T U, ~1.02m)
        barrel_z = 0.056
        mag_z = 0.030
        _add_classic_stock(p, y_wrist=-0.020, y_butt=-0.345, z_wrist=0.004, z_comb=0.022,
                           z_butt_top=0.014, z_butt_bot=-0.105, hw_wrist=0.018, hw_butt=0.022,
                           key="wood_walnut", pad_key="rubber")
        p.soft.span(-0.020, 0.020, 0.018, 0.215, 0.006, 0.072, "steel_dark")
        _add_ejection_port(p, 0.095, 0.168, 0.040, 0.060, 0.020, "steel_bright")
        muzzle_y = p.round.barrel(0.210, 0.675, barrel_z, 0.0125, "steel_dark", sides=12)
        p.round.cyl((0, 0.210, mag_z), (0, 0.640, mag_z), 0.0115, "steel_black", sides=10)
        p.soft.span(-0.014, 0.014, 0.590, 0.608, mag_z - 0.012, barrel_z + 0.013, "steel_black")
        p.chunk.oct_loft([
            (0.280, mag_z - 0.018, mag_z + 0.022, 0.022, 0.38),
            (0.470, mag_z - 0.018, mag_z + 0.022, 0.022, 0.38),
        ], "wood_walnut", subdiv=4)
        for i in range(6):
            ry = 0.296 + i * 0.026
            p.hard.span(-0.023, 0.023, ry, ry + 0.006, mag_z - 0.016, mag_z + 0.014, "wood_dark")
        p.fine.trigger_group(0.045, -0.002, guard_front_y=0.080, guard_back_y=0.020,
                             guard_drop=0.028, width=0.014, frame_top_z=0.012,
                             key="steel_black", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(0.045, 0.195, 0.072, width=0.020, height=0.006, teeth=8)
        under_z = p.hard.picatinny_rail(0.320, 0.430, mag_z - 0.018, width=0.020, height=0.0055, teeth=5, upside_down=True)
        p.fine.iron_sights(None, 0.660, barrel_z + 0.0125, style="bead")
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.120, top_z))
        p.set_socket("socket_under", (0.0, 0.375, under_z))

    elif gid == "gun_sg5_field":
        # Long sporting 26" vented-rib field pump shotgun (M T U, ~1.16m)
        barrel_z = 0.056
        mag_z = 0.030
        _add_classic_stock(p, y_wrist=-0.020, y_butt=-0.355, z_wrist=0.003, z_comb=0.020,
                           z_butt_top=0.012, z_butt_bot=-0.108, hw_wrist=0.0175, hw_butt=0.021,
                           key="wood_light", pad_key="rubber")
        p.soft.span(-0.0195, 0.0195, 0.018, 0.215, 0.006, 0.072, "steel_worn")
        _add_ejection_port(p, 0.095, 0.168, 0.040, 0.060, 0.0195, "steel_bright")
        muzzle_y = p.round.barrel(0.210, 0.805, barrel_z, 0.0118, "steel_dark", sides=12)
        p.hard.span(-0.0045, 0.0045, 0.220, 0.795, barrel_z + 0.014, barrel_z + 0.0175, "steel_black")
        for i in range(9):
            py = 0.235 + i * 0.064
            p.hard.span(-0.0038, 0.0038, py, py + 0.016, barrel_z + 0.010, barrel_z + 0.015, "steel_black")
        p.round.cyl((0, 0.210, mag_z), (0, 0.515, mag_z), 0.011, "steel_dark", sides=10)
        p.chunk.oct_loft([
            (0.295, mag_z - 0.016, mag_z + 0.020, 0.020, 0.40),
            (0.495, mag_z - 0.016, mag_z + 0.020, 0.019, 0.40),
        ], "wood_light", subdiv=4)
        p.fine.trigger_group(0.045, -0.002, guard_front_y=0.080, guard_back_y=0.020,
                             guard_drop=0.027, width=0.0135, frame_top_z=0.012,
                             key="steel_dark", trig_key="brass")
        top_z = p.hard.picatinny_rail(0.050, 0.190, 0.072, width=0.019, height=0.0055, teeth=7)
        under_z = p.hard.picatinny_rail(0.340, 0.440, mag_z - 0.016, width=0.019, height=0.005, teeth=5, upside_down=True)
        p.fine.iron_sights(None, 0.790, barrel_z + 0.0175, style="bead")
        p.set_socket("socket_muzzle", (0.0, muzzle_y, barrel_z))
        p.set_socket("socket_top", (0.0, 0.120, top_z))
        p.set_socket("socket_under", (0.0, 0.390, under_z))

    elif gid == "gun_sgs_short":
        # Compact breacher shorty pump shotgun (NO stock, S! U S ONLY, ~0.57m)
        barrel_z = 0.056
        mag_z = 0.030
        p.round.rounded_grip(y_top=-0.010, z_top=0.018, height=0.102, depth=0.045,
                             width=0.030, rake_deg=20.0, key="grip_rubber", finger_grooves=True, steps=5)
        p.soft.span(-0.020, 0.020, -0.020, 0.195, 0.008, 0.074, "steel_black")
        p.soft.span(-0.017, 0.017, -0.038, -0.020, 0.020, 0.068, "steel_dark")
        _add_ejection_port(p, 0.075, 0.148, 0.040, 0.060, 0.020, "steel_worn")
        p.round.barrel(0.190, 0.502, barrel_z, 0.013, "steel_dark", sides=12)
        p.round.cyl((0, 0.190, mag_z), (0, 0.495, mag_z), 0.012, "steel_black", sides=10)
        p.soft.span(-0.014, 0.014, 0.465, 0.482, mag_z - 0.013, barrel_z + 0.013, "steel_black")
        p.soft.span(-0.023, 0.023, 0.245, 0.425, mag_z - 0.020, mag_z + 0.022, "polymer_black")
        p.fine.trigger_group(0.038, -0.001, guard_front_y=0.074, guard_back_y=0.013,
                             guard_drop=0.028, width=0.0145, frame_top_z=0.014,
                             key="polymer_black", trig_key="steel_bright")
        under_z = p.hard.picatinny_rail(0.275, 0.405, mag_z - 0.020, width=0.021, height=0.006, teeth=6, upside_down=True)
        p.fine.iron_sights(None, 0.490, barrel_z + 0.013, style="bead")
        p.set_socket("socket_under", (0.0, 0.340, under_z))
        p.set_socket("socket_stock", (0.0, -0.038, 0.044))

    elif gid == "gun_sgt_tactical":
        # Heavy combat tactical pump shotgun with pistol-grip stock, heatshield, shell saddle & breacher choke (T U, ~0.95m)
        barrel_z = 0.056
        mag_z = 0.030
        p.round.rounded_grip(y_top=-0.008, z_top=0.020, height=0.100, depth=0.044,
                             width=0.030, rake_deg=17.0, key="grip_rubber", steps=5)
        p.chunk.oct_loft([
            (-0.325, -0.076, 0.054, 0.020, 0.30),
            (-0.175, -0.038, 0.056, 0.019, 0.32),
            (-0.022, 0.018, 0.056, 0.019, 0.28),
        ], "polymer_black", subdiv=2)
        p.soft.span(-0.021, 0.021, -0.342, -0.324, -0.078, 0.054, "rubber")
        p.soft.span(-0.0205, 0.0205, -0.025, 0.210, 0.008, 0.074, "steel_black")
        _add_ejection_port(p, 0.090, 0.162, 0.040, 0.060, 0.0205, "steel_bright")
        # Side shell-holder saddle on the LEFT (-X) with 4 red 12ga shells + brass heads
        p.soft.span(-0.028, -0.020, 0.050, 0.175, 0.022, 0.052, "polymer_black")
        for i in range(4):
            sy = 0.068 + i * 0.030
            p.round.cyl((-0.027, sy, 0.012), (-0.027, sy, 0.060), 0.0088, "shell_red", sides=8)
            p.round.cyl((-0.027, sy, 0.060), (-0.027, sy, 0.072), 0.0092, "brass", sides=8)
        p.round.barrel(0.205, 0.560, barrel_z, 0.0125, "steel_dark", sides=12)
        p.round.cyl((0, 0.225, barrel_z + 0.003), (0, 0.515, barrel_z + 0.003), 0.0155, "steel_worn", sides=10)
        p.round.barrel(0.555, 0.608, barrel_z, 0.0155, "steel_black", sides=10)
        p.round.cyl((0, 0.205, mag_z), (0, 0.575, mag_z), 0.0118, "steel_black", sides=10)
        p.soft.span(-0.024, 0.024, 0.265, 0.455, mag_z - 0.020, mag_z + 0.022, "polymer_black")
        p.fine.trigger_group(0.040, -0.001, guard_front_y=0.076, guard_back_y=0.013,
                             guard_drop=0.028, width=0.0145, frame_top_z=0.014,
                             key="polymer_black", trig_key="steel_bright")
        top_z = p.hard.picatinny_rail(0.010, 0.200, 0.074, width=0.021, height=0.0065, teeth=9)
        under_z = p.hard.picatinny_rail(0.290, 0.435, mag_z - 0.020, width=0.021, height=0.006, teeth=7, upside_down=True)
        p.fine.iron_sights(-0.005, 0.555, 0.075, height=0.012, width=0.015, style="peep")
        p.set_socket("socket_top", (0.0, 0.105, top_z))
        p.set_socket("socket_under", (0.0, 0.362, under_z))

    return p


# ============================================================ 8. DOUBLE SHOTGUNS (4)

def build_double_shotgun(spec):
    gid = spec["id"]
    p = GunPiece(gid, seed=spec["seed"])

    if gid == "gun_db_side_by_side":
        barrel_z = 0.052
        _add_classic_stock(p, y_wrist=-0.018, y_butt=-0.350, z_wrist=0.004, z_comb=0.020,
                           z_butt_top=0.012, z_butt_bot=-0.108, hw_wrist=0.0175, hw_butt=0.021,
                           key="wood_walnut", pad_key="rubber")
        p.soft.span(-0.022, 0.022, 0.020, 0.145, 0.008, 0.064, "steel_worn")
        p.fine.prism([(0.015, 0.064), (0.062, 0.064), (0.058, 0.072), (0.012, 0.070)], -0.004, 0.004, "steel_dark")
        for sx in (-0.0112, 0.0112):
            p.round.barrel(0.140, 0.770, barrel_z, 0.0110, "steel_dark", x=sx, sides=10)
        p.hard.span(-0.005, 0.005, 0.145, 0.768, barrel_z + 0.007, barrel_z + 0.0118, "steel_black")
        p.chunk.oct_loft([
            (0.145, 0.016, 0.044, 0.022, 0.36),
            (0.365, 0.024, 0.046, 0.018, 0.40),
        ], "wood_walnut", subdiv=4)
        p.fine.trigger_group(0.044, -0.002, guard_front_y=0.088, guard_back_y=0.018,
                             guard_drop=0.027, width=0.0135, frame_top_z=0.014,
                             key="steel_dark", trig_key="steel_bright")
        p.fine.prism([(0.058, 0.012), (0.066, 0.012), (0.065, -0.016), (0.059, -0.017)],
                     -0.0032, 0.0032, "steel_bright")
        p.fine.iron_sights(None, 0.758, barrel_z + 0.0118, style="bead")

    elif gid == "gun_db_over_under":
        top_bz = 0.058
        bot_bz = 0.035
        _add_classic_stock(p, y_wrist=-0.020, y_butt=-0.355, z_wrist=0.002, z_comb=0.024,
                           z_butt_top=0.016, z_butt_bot=-0.106, hw_wrist=0.0175, hw_butt=0.021,
                           key="wood_dark", pad_key="rubber", monte_carlo=True)
        p.soft.span(-0.018, 0.018, 0.020, 0.155, 0.004, 0.072, "steel_bright")
        p.fine.prism([(0.015, 0.072), (0.060, 0.072), (0.056, 0.080), (0.012, 0.078)], -0.004, 0.004, "steel_dark")
        p.round.barrel(0.150, 0.785, top_bz, 0.0110, "steel_dark", sides=10)
        p.round.barrel(0.150, 0.785, bot_bz, 0.0110, "steel_dark", sides=10)
        p.hard.span(-0.0045, 0.0045, 0.255, 0.782, top_bz + 0.013, top_bz + 0.0165, "steel_black")
        for i in range(8):
            py = 0.268 + i * 0.064
            p.hard.span(-0.0035, 0.0035, py, py + 0.014, top_bz + 0.009, top_bz + 0.014, "steel_black")
        p.chunk.oct_loft([
            (0.155, 0.012, 0.048, 0.020, 0.36),
            (0.410, 0.016, 0.046, 0.018, 0.38),
        ], "wood_dark", subdiv=4)
        p.fine.trigger_group(0.046, -0.002, guard_front_y=0.082, guard_back_y=0.020,
                             guard_drop=0.027, width=0.0135, frame_top_z=0.012,
                             key="steel_dark", trig_key="brass")
        top_z = p.hard.picatinny_rail(0.155, 0.250, top_bz + 0.011, width=0.019, height=0.006, teeth=5)
        p.fine.iron_sights(None, 0.772, top_bz + 0.0165, style="bead")
        p.set_socket("socket_top", (0.0, 0.202, top_z))

    elif gid == "gun_db_sawn_off":
        barrel_z = 0.050
        p.chunk.oct_loft([
            (-0.145, -0.072, -0.028, 0.018, 0.40),
            (-0.075, -0.036, 0.004, 0.017, 0.40),
            (-0.015, -0.010, 0.026, 0.017, 0.36),
            (0.032, 0.008, 0.044, 0.019, 0.30),
        ], "wood_dark", subdiv=3)
        p.soft.oct_loft([
            (-0.115, -0.057, -0.014, 0.0188, 0.40),
            (-0.040, -0.023, 0.016, 0.0180, 0.40),
        ], "grip_rubber", subdiv=2)
        p.soft.span(-0.022, 0.022, 0.020, 0.140, 0.008, 0.062, "steel_dark")
        for sx in (-0.016, 0.016):
            p.fine.prism([(0.052, 0.056), (0.028, 0.078), (0.038, 0.084), (0.062, 0.062)],
                         sx - 0.003, sx + 0.003, "steel_black")
        for sx in (-0.0112, 0.0112):
            p.round.barrel(0.135, 0.365, barrel_z, 0.0112, "steel_dark", x=sx, sides=10)
        p.hard.span(-0.005, 0.005, 0.140, 0.363, barrel_z + 0.007, barrel_z + 0.0115, "steel_black")
        p.chunk.oct_loft([
            (0.140, 0.018, 0.044, 0.021, 0.36),
            (0.280, 0.024, 0.044, 0.018, 0.40),
        ], "wood_dark", subdiv=3)
        p.fine.trigger_group(0.044, -0.002, guard_front_y=0.086, guard_back_y=0.018,
                             guard_drop=0.027, width=0.0135, frame_top_z=0.014,
                             key="steel_dark", trig_key="steel_bright")
        p.fine.prism([(0.058, 0.012), (0.066, 0.012), (0.065, -0.016), (0.059, -0.017)],
                     -0.0032, 0.0032, "steel_bright")

    elif gid == "gun_db_coach":
        barrel_z = 0.052
        _add_classic_stock(p, y_wrist=-0.018, y_butt=-0.340, z_wrist=0.004, z_comb=0.020,
                           z_butt_top=0.012, z_butt_bot=-0.106, hw_wrist=0.018, hw_butt=0.022,
                           key="wood_walnut", pad_key="brass")
        p.soft.span(-0.022, 0.022, 0.020, 0.145, 0.008, 0.064, "steel_dark")
        for sx in (-0.016, 0.016):
            p.fine.prism([(0.055, 0.058), (0.030, 0.080), (0.040, 0.086), (0.065, 0.064)],
                         sx - 0.003, sx + 0.003, "steel_worn")
        for sx in (-0.0112, 0.0112):
            p.round.barrel(0.140, 0.540, barrel_z, 0.0112, "steel_dark", x=sx, sides=10)
        p.hard.span(-0.005, 0.005, 0.145, 0.538, barrel_z + 0.007, barrel_z + 0.012, "steel_black")
        p.chunk.oct_loft([
            (0.145, 0.012, 0.046, 0.024, 0.36),
            (0.355, 0.016, 0.046, 0.022, 0.38),
        ], "wood_walnut", subdiv=4)
        p.fine.trigger_group(0.044, -0.002, guard_front_y=0.088, guard_back_y=0.018,
                             guard_drop=0.027, width=0.0135, frame_top_z=0.014,
                             key="steel_dark", trig_key="steel_bright")
        p.fine.prism([(0.058, 0.012), (0.066, 0.012), (0.065, -0.016), (0.059, -0.017)],
                     -0.0032, 0.0032, "steel_bright")
        under_z = p.hard.picatinny_rail(0.235, 0.335, 0.014, width=0.020, height=0.0055, teeth=5, upside_down=True)
        p.fine.iron_sights(None, 0.528, barrel_z + 0.012, style="bead")
        p.set_socket("socket_under", (0.0, 0.285, under_z))

    return p


# ============================================================ 9. ATTACHMENTS (13)

def build_attachment(spec):
    """Same approved Round 1 attachment silhouettes, collapsed into 1 surface + COLOR_0."""
    aid = spec["id"]
    p = GunPiece(aid, seed=spec["seed"], kind="gun")

    if aid == "att_suppressor_pistol":
        prof = [
            (0.0115, 0.0), (0.0115, 0.012), (0.0155, 0.016),
            (0.0155, 0.142), (0.0135, 0.148), (0.0065, 0.148),
        ]
        p.round.lathe((0, 0, 0), prof, "steel_black", WHITE, sides=16, axis=(0, 1, 0), caps="b")
        for ry in (0.022, 0.032, 0.132):
            p.round.cyl((0, ry, 0), (0, ry + 0.004, 0), 0.0163, "steel_dark", sides=16, caps="")
        p.round.lathe((0, 0.148, 0), [(0.0065, 0.0), (0.0065, -0.016), (0.0, -0.016)],
                      "bore_dark", WHITE, sides=12, axis=(0, 1, 0), caps="")

    elif aid == "att_suppressor_rifle":
        prof = [
            (0.015, 0.0), (0.0185, 0.008), (0.0185, 0.026),
            (0.0205, 0.032), (0.0205, 0.188), (0.0180, 0.198), (0.0075, 0.198),
        ]
        p.round.lathe((0, 0, 0), prof, "steel_dark", WHITE, sides=16, axis=(0, 1, 0), caps="b")
        p.round.cyl((0, 0.010, 0), (0, 0.024, 0), 0.020, "steel_worn", sides=12, caps="")
        for ry in (0.045, 0.062, 0.168):
            p.round.cyl((0, ry, 0), (0, ry + 0.006, 0), 0.0214, "steel_black", sides=16, caps="")
        p.round.lathe((0, 0.198, 0), [(0.0075, 0.0), (0.0075, -0.020), (0.0, -0.020)],
                      "bore_dark", WHITE, sides=12, axis=(0, 1, 0), caps="")

    elif aid == "att_long_barrel":
        p.round.cyl((0, 0.0, 0), (0, 0.018, 0), 0.0125, "steel_worn", sides=14)
        p.round.barrel(0.016, 0.142, 0.0, 0.0108, "steel_dark", r_end=0.0098, sides=14)
        p.soft.span(-0.0125, 0.0125, 0.138, 0.172, -0.012, 0.012, "steel_black")
        for py in (0.146, 0.158):
            p.hard.span(-0.013, 0.013, py, py + 0.0055, -0.005, 0.005, "bore_dark")
        p.round.lathe((0, 0.172, 0), [(0.0062, 0.0), (0.0062, -0.018), (0.0, -0.018)],
                      "bore_dark", WHITE, sides=10, axis=(0, 1, 0), caps="")

    elif aid == "att_red_dot":
        p.soft.span(-0.0135, 0.0135, -0.026, 0.028, 0.0, 0.011, "steel_black")
        for sx in (-1, 1):
            p.hard.span(sx * 0.011, sx * 0.014, -0.024, 0.026, -0.003, 0.002, "steel_black")
        p.round.cyl((-0.016, 0.0, 0.005), (0.016, 0.0, 0.005), 0.0032, "steel_worn", sides=8)
        for sx in (-1, 1):
            x0, x1 = (0.010, 0.014) if sx > 0 else (-0.014, -0.010)
            p.soft.prism([(-0.016, 0.010), (0.024, 0.010), (0.020, 0.042), (-0.008, 0.042)],
                         x0, x1, "steel_dark")
        p.soft.span(-0.014, 0.014, -0.008, 0.020, 0.039, 0.044, "steel_dark")
        p.hard.span(-0.010, 0.010, 0.010, 0.013, 0.013, 0.039, "optic_lens")
        p.hard.span(-0.0022, 0.0022, 0.008, 0.014, 0.024, 0.0285, "optic_red")
        p.round.cyl((0.013, -0.002, 0.019), (0.019, -0.002, 0.019), 0.0065, "steel_black", sides=10)

    elif aid == "att_scope_2x":
        p.soft.span(-0.014, 0.014, -0.040, 0.036, 0.0, 0.014, "steel_black")
        p.soft.span(-0.010, 0.010, -0.032, 0.028, 0.012, 0.026, "steel_black")
        for py in (-0.022, 0.020):
            p.round.cyl((-0.017, py, 0.006), (0.017, py, 0.006), 0.0035, "steel_worn", sides=8)
        cz = 0.039
        prof = [
            (0.016, -0.062), (0.0175, -0.056), (0.0175, -0.028),
            (0.0155, -0.022), (0.0165, 0.024), (0.0215, 0.042),
            (0.022, 0.064), (0.0195, 0.064),
        ]
        p.round.lathe((0, 0, cz), prof, "steel_dark", WHITE, sides=16, axis=(0, 1, 0), caps="")
        p.round.cyl((0, 0.056, cz), (0, 0.062, cz), 0.019, "optic_lens", sides=14)
        p.round.cyl((0, -0.061, cz), (0, -0.056, cz), 0.015, "optic_lens", sides=14)
        p.round.cyl((0, -0.018, cz + 0.019), (0, 0.022, cz + 0.019), 0.0035, "optic_red", sides=8)
        p.round.cyl((0, 0.0, cz + 0.015), (0, 0.0, cz + 0.026), 0.0065, "steel_black", sides=10)
        p.round.cyl((0.014, 0.0, cz), (0.025, 0.0, cz), 0.0065, "steel_black", sides=10)

    elif aid == "att_scope_4x":
        cz = 0.044
        for ry in (-0.042, 0.042):
            p.soft.span(-0.014, 0.014, ry - 0.010, ry + 0.010, 0.0, 0.028, "steel_black")
            p.round.cyl((0, ry - 0.010, cz), (0, ry + 0.010, cz), 0.0182, "steel_black", sides=14)
        prof = [
            (0.0195, -0.108), (0.0205, -0.072), (0.0165, -0.058),
            (0.0150, -0.050), (0.0150, 0.052), (0.0220, 0.078),
            (0.0225, 0.114), (0.0200, 0.114),
        ]
        p.round.lathe((0, 0, cz), prof, "steel_dark", WHITE, sides=16, axis=(0, 1, 0), caps="")
        p.round.cyl((0, 0.106, cz), (0, 0.112, cz), 0.0195, "optic_lens", sides=14)
        p.round.cyl((0, -0.107, cz), (0, -0.102, cz), 0.0175, "optic_lens", sides=14)
        p.soft.span(-0.016, 0.016, -0.014, 0.014, cz - 0.016, cz + 0.016, "steel_black")
        p.round.cyl((0, 0.0, cz + 0.014), (0, 0.0, cz + 0.027), 0.0085, "steel_black", sides=10)
        p.round.cyl((0.014, 0.0, cz), (0.026, 0.0, cz), 0.0080, "steel_black", sides=10)
        p.round.cyl((-0.014, 0.0, cz), (-0.024, 0.0, cz), 0.0075, "steel_black", sides=10)

    elif aid == "att_scope_8x":
        cz = 0.048
        p.soft.span(-0.014, 0.014, -0.068, 0.068, 0.0, 0.012, "steel_black")
        for ry in (-0.050, 0.048):
            p.soft.span(-0.012, 0.012, ry - 0.012, ry + 0.012, 0.010, 0.032, "steel_black")
            p.round.cyl((0, ry - 0.012, cz), (0, ry + 0.012, cz), 0.020, "steel_black", sides=14)
        prof = [
            (0.0205, -0.142), (0.0215, -0.095), (0.0175, -0.075),
            (0.0165, -0.065), (0.0165, 0.064), (0.0265, 0.098),
            (0.0270, 0.174), (0.0245, 0.174),
        ]
        p.round.lathe((0, 0, cz), prof, "steel_dark", WHITE, sides=16, axis=(0, 1, 0), caps="")
        p.round.cyl((0, 0.148, cz), (0, 0.154, cz), 0.024, "optic_lens", sides=14)
        p.round.cyl((0, -0.141, cz), (0, -0.136, cz), 0.0185, "optic_lens", sides=14)
        p.soft.span(-0.018, 0.018, -0.016, 0.016, cz - 0.018, cz + 0.018, "steel_black")
        p.round.cyl((0, 0.0, cz + 0.016), (0, 0.0, cz + 0.034), 0.0105, "steel_black", sides=12)
        p.round.cyl((0.016, 0.0, cz), (0.032, 0.0, cz), 0.0095, "steel_black", sides=12)
        p.round.cyl((-0.016, 0.0, cz), (-0.030, 0.0, cz), 0.0095, "steel_black", sides=12)

    elif aid == "att_vertical_grip":
        p.soft.span(-0.015, 0.015, -0.022, 0.022, -0.016, 0.0, "steel_black")
        p.round.cyl((-0.018, 0.0, -0.008), (0.018, 0.0, -0.008), 0.0035, "steel_worn", sides=8)
        prof = [
            (0.0135, -0.015), (0.0155, -0.024), (0.0145, -0.042),
            (0.0158, -0.065), (0.0150, -0.095), (0.0130, -0.106), (0.0, -0.106),
        ]
        p.round.lathe((0, 0, 0), prof, "polymer_black", WHITE, sides=14, axis=(0, 0, 1), caps="")
        for rz in (-0.038, -0.056, -0.074):
            p.round.cyl((0, 0, rz), (0, 0, rz - 0.007), 0.0162, "rubber", sides=14, caps="")

    elif aid == "att_laser_sight":
        p.soft.span(-0.0135, 0.0135, -0.032, 0.032, -0.009, 0.0, "steel_black")
        p.soft.span(-0.0155, 0.0155, -0.036, 0.036, -0.029, -0.007, "polymer_black")
        p.round.cyl((0, 0.034, -0.018), (0, 0.041, -0.018), 0.0072, "steel_dark", sides=10)
        p.round.cyl((0, 0.040, -0.018), (0, 0.042, -0.018), 0.0042, "optic_red", sides=8)
        p.round.cyl((0.014, 0.008, -0.018), (0.019, 0.008, -0.018), 0.0045, "brass", sides=8)
        p.soft.span(-0.018, -0.014, -0.018, 0.004, -0.024, -0.012, "rubber")

    elif aid == "att_tactical_light":
        cz = -0.023
        p.soft.span(-0.0135, 0.0135, -0.026, 0.022, -0.011, 0.0, "steel_black")
        p.round.cyl((-0.017, -0.002, -0.006), (0.017, -0.002, -0.006), 0.0032, "steel_worn", sides=8)
        prof = [
            (0.0, -0.048), (0.008, -0.048), (0.0115, -0.040),
            (0.0115, 0.016), (0.0158, 0.024), (0.0158, 0.048), (0.0135, 0.048),
        ]
        p.round.lathe((0, 0, cz), prof, "steel_dark", WHITE, sides=14, axis=(0, 1, 0), caps="")
        for fy in (0.026, 0.032):
            p.round.cyl((0, fy, cz), (0, fy + 0.0025, cz), 0.0168, "steel_black", sides=14, caps="")
        p.round.cyl((0, 0.043, cz), (0, 0.0475, cz), 0.013, "light_lens", sides=12)

    elif aid == "att_ext_mag_pistol":
        p.soft.span(-0.0125, 0.0125, -0.018, 0.018, -0.012, 0.0, "polymer_black")
        p.soft.magazine_box(0.0, -0.010, 0.031, 0.020, 0.062, rake_deg=-1.5, curve=0.0,
                            segments=2, key="steel_dark", base_key="polymer_black", base_h=0.009)
        for wz in (-0.026, -0.042, -0.058):
            p.hard.span(0.0095, 0.0108, -0.003, 0.003, wz - 0.002, wz + 0.002, "brass")

    elif aid == "att_ext_mag_rifle":
        p.soft.span(-0.015, 0.015, -0.034, 0.034, -0.014, 0.0, "steel_black")
        yb, zb = p.soft.magazine_box(0.0, -0.012, 0.062, 0.025, 0.076, rake_deg=8.0, curve=0.014,
                                     segments=3, key="polymer_black", base_key="rubber", base_h=0.010, ribs=True)
        p.fine.span(-0.011, 0.011, yb - 0.018, yb + 0.018, zb - 0.009, zb + 0.001, "rubber")

    elif aid == "att_stock":
        p.soft.span(-0.017, 0.017, -0.024, 0.0, -0.024, 0.024, "steel_dark")
        p.round.cyl((-0.017, -0.012, -0.026), (-0.017, -0.012, 0.026), 0.0055, "steel_worn", sides=8)
        p.round.cyl((0, -0.020, 0.014), (0, -0.228, 0.016), 0.0072, "steel_black", sides=8)
        p.soft.span(-0.013, 0.013, -0.185, -0.055, 0.014, 0.028, "polymer_black")
        p.round.cyl((0, -0.020, -0.014), (0, -0.228, -0.088), 0.0068, "steel_black", sides=8)
        p.round.cyl((0, -0.155, -0.060), (0, -0.155, 0.014), 0.0052, "steel_black", sides=6)
        p.soft.span(-0.016, 0.016, -0.236, -0.220, -0.098, 0.024, "polymer_black")
        p.soft.span(-0.018, 0.018, -0.248, -0.235, -0.100, 0.024, "rubber")

    return p


# ============================================================ 10. AMMO BOXES (6)

def build_ammo(spec):
    """Single-surface cardboard ammo box with crisp color bands (no text), origin at bottom center."""
    aid = spec["id"]
    p = GunPiece(aid, seed=spec["seed"], kind="ammo")
    w, d, h = spec["size"]
    body_c = spec["body"]
    band_c = spec["band"]
    trim_c = spec["trim"]
    lid_c = mul(body_c, grey(0.92))

    z0, z1, z2, z3, z4 = 0.0, h * 0.28, h * 0.60, h * 0.70, h
    hw, hd = w * 0.5, d * 0.5
    p.chunk.span(-hw, hw, -hd, hd, z0, z1, "ammo_box", body_c, skip="t")
    p.chunk.span(-hw, hw, -hd, hd, z1, z2, "ammo_box", band_c, skip="bt")
    p.chunk.span(-hw, hw, -hd, hd, z2, z3, "ammo_box", trim_c, skip="bt")
    p.chunk.span(-hw - 0.0012, hw + 0.0012, -hd - 0.0012, hd + 0.0012, z3, z4, "ammo_box", lid_c, skip="")
    p.fine.span(-hw - 0.0005, hw + 0.0005, -hd * 0.32, hd * 0.32, z4 - 0.0005, z4 + 0.0014, "ammo_box", band_c)
    p.fine.span(-hw - 0.0005, hw + 0.0005, hd * 0.32, hd * 0.44, z4 - 0.0005, z4 + 0.0014, "ammo_box", trim_c)
    p.hard.span(-w * 0.14, w * 0.14, -hd - 0.0020, -hd - 0.0004, z3 + 0.002, z4 - 0.002,
                "ammo_box", mul(body_c, grey(0.55)))
    return p


# ============================================================ CATALOG (EXACT CONTRACT)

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
    {"id": "ammo_9mm",  "name": "9mm Ammo Box",    "size": (0.110, 0.062, 0.032), "body": (0.11, 0.16, 0.24), "band": (0.68, 0.44, 0.06), "trim": (0.76, 0.76, 0.72), "seed": 951},
    {"id": "ammo_45",   "name": ".45 Ammo Box",    "size": (0.126, 0.072, 0.038), "body": (0.12, 0.16, 0.09), "band": (0.58, 0.48, 0.26), "trim": (0.06, 0.07, 0.06), "seed": 952},
    {"id": "ammo_357",  "name": ".357 Ammo Box",   "size": (0.120, 0.068, 0.044), "body": (0.42, 0.28, 0.14), "band": (0.34, 0.05, 0.05), "trim": (0.58, 0.58, 0.62), "seed": 953},
    {"id": "ammo_556",  "name": "5.56mm Ammo Box", "size": (0.134, 0.058, 0.068), "body": (0.08, 0.15, 0.07), "band": (0.64, 0.28, 0.04), "trim": (0.05, 0.07, 0.05), "seed": 954},
    {"id": "ammo_762",  "name": "7.62mm Ammo Box", "size": (0.160, 0.066, 0.080), "body": (0.24, 0.15, 0.08), "band": (0.08, 0.20, 0.09), "trim": (0.62, 0.40, 0.08), "seed": 955},
    {"id": "ammo_12ga", "name": "12ga Shell Box",  "size": (0.118, 0.118, 0.068), "body": (0.38, 0.04, 0.035), "band": (0.68, 0.46, 0.07), "trim": (0.05, 0.06, 0.12), "seed": 956},
]

CATEGORY_SHEETS = [
    ("01_pistol.png",         "PISTOLS (5)",          "pistol"),
    ("02_revolver.png",       "REVOLVERS (4)",        "revolver"),
    ("03_smg.png",            "SMGs (4)",             "smg"),
    ("04_hunting_rifle.png",  "HUNTING RIFLES (5)",   "hunting_rifle"),
    ("05_sniper_rifle.png",   "SNIPER RIFLES (4)",    "sniper_rifle"),
    ("06_assault_rifle.png",  "ASSAULT RIFLES (5)",   "assault_rifle"),
    ("07_pump_shotgun.png",   "PUMP SHOTGUNS (4)",    "pump_shotgun"),
    ("08_double_shotgun.png", "DOUBLE SHOTGUNS (4)",  "double_shotgun"),
]

ASSEMBLED_COMBOS_A = [
    ("CR-7 Carbine (Full Kit)", "gun_cr7_carbine", {
        "socket_muzzle": "att_suppressor_rifle",
        "socket_top": "att_scope_4x",
        "socket_under": "att_vertical_grip",
        "socket_magazine": "att_ext_mag_rifle",
    }),
    ("AR-S Short (Rifle Suppressor + Stock + 2x)", "gun_ars_short", {
        "socket_muzzle": "att_suppressor_rifle",
        "socket_top": "att_scope_2x",
        "socket_under": "att_vertical_grip",
        "socket_magazine": "att_ext_mag_rifle",
        "socket_stock": "att_stock",
    }),
    ("SG-S Short (Light + Folding Stock)", "gun_sgs_short", {
        "socket_under": "att_tactical_light",
        "socket_stock": "att_stock",
    }),
]

ASSEMBLED_COMBOS_B = [
    ("P9 Compact (Full Tactical Pistol)", "gun_p9_compact", {
        "socket_muzzle": "att_suppressor_pistol",
        "socket_top": "att_red_dot",
        "socket_under": "att_laser_sight",
        "socket_magazine": "att_ext_mag_pistol",
    }),
    ("T9 Tactical SMG (Suppressor + Red Dot + Grip + Ext Mag + Stock)", "gun_t9_tactical", {
        "socket_muzzle": "att_suppressor_pistol",
        "socket_top": "att_red_dot",
        "socket_under": "att_vertical_grip",
        "socket_magazine": "att_ext_mag_pistol",
        "socket_stock": "att_stock",
    }),
    ("S308 Precision (Long Barrel + 8x Scope + Grip + Ext Mag)", "gun_s308_precision", {
        "socket_muzzle": "att_long_barrel",
        "socket_top": "att_scope_8x",
        "socket_under": "att_vertical_grip",
        "socket_magazine": "att_ext_mag_rifle",
    }),
]

BEFORE_AFTER_PAIRS = [
    ("Pistol: K45 Military",      "gun_k45_military"),
    ("Assault: CR-7 Carbine",     "gun_cr7_carbine"),
    ("Hunting: H30 Semi",         "gun_h30_semi"),
]


def expected_sockets_for(slots_str):
    return sorted(SLOT_TO_SOCKET[ch] for ch in slots_str)


def build_all(only_set=None):
    reset_scene()
    ITEMS_DIR.mkdir(parents=True, exist_ok=True)
    built = 0

    for spec in GUN_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        piece = spec["fn"](spec)
        expected = expected_sockets_for(spec["slots"])
        if sorted(piece.sockets.keys()) != expected:
            raise RuntimeError(f"{spec['id']}: built sockets {sorted(piece.sockets)} != expected {expected}")
        obj = piece.build(ao=0.64, ao_distance=0.14, with_floor=False)
        res = export_glb(obj, piece.sockets, ITEMS_DIR / f"{spec['id']}.glb", MAX_TRIS_GUN)
        print(f"[BUILD] {res['id']:24s} tris={res['triangles']:4d} size_godot={res['size_godot']} sockets={res['sockets']}")
        built += 1

    for spec in ATT_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        piece = build_attachment(spec)
        obj = piece.build(ao=0.60, ao_distance=0.10, with_floor=False)
        res = export_glb(obj, {}, ITEMS_DIR / f"{spec['id']}.glb", MAX_TRIS_ATT)
        print(f"[BUILD] {res['id']:24s} tris={res['triangles']:4d} size_godot={res['size_godot']}")
        built += 1

    for spec in AMMO_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        piece = build_ammo(spec)
        obj = piece.build(ao=0.55, ao_distance=0.08, with_floor=True, center_ground=True)
        res = export_glb(obj, {}, ITEMS_DIR / f"{spec['id']}.glb", MAX_TRIS_AMMO)
        print(f"[BUILD] {res['id']:24s} tris={res['triangles']:4d} size_godot={res['size_godot']}")
        built += 1

    print(f"[BUILD] Completed {built} models.")


def verify_all(only_set=None):
    reports = []
    max_gun_tris, max_att_tris, max_ammo_tris = 0, 0, 0

    for spec in GUN_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        path = ITEMS_DIR / f"{spec['id']}.glb"
        if not path.exists():
            raise RuntimeError(f"Missing GLB: {path}")
        info = inspect_glb(path, expected_sockets_for(spec["slots"]), MAX_TRIS_GUN, kind="gun")
        info["kind"] = "gun"
        info["cat"] = spec["cat"]
        info["name"] = spec["name"]
        info["cal"] = spec["cal"]
        info["slots"] = spec["slots"]
        max_gun_tris = max(max_gun_tris, info["triangles"])
        reports.append(info)
        print(f"[VERIFY] {info['id']:24s} tris={info['triangles']:4d} surf={info['surfaces']} "
              f"size_godot(W,H,L)={info['size_godot']} sockets={sorted(info['sockets'])}")

    for spec in ATT_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        path = ITEMS_DIR / f"{spec['id']}.glb"
        if not path.exists():
            raise RuntimeError(f"Missing GLB: {path}")
        info = inspect_glb(path, [], MAX_TRIS_ATT, kind="att")
        info["kind"] = "att"
        info["name"] = spec["name"]
        info["slot"] = spec["slot"]
        max_att_tris = max(max_att_tris, info["triangles"])
        reports.append(info)
        print(f"[VERIFY] {info['id']:24s} tris={info['triangles']:4d} surf={info['surfaces']} "
              f"size_godot(W,H,L)={info['size_godot']}")

    for spec in AMMO_SPECS:
        if only_set and spec["id"] not in only_set:
            continue
        path = ITEMS_DIR / f"{spec['id']}.glb"
        if not path.exists():
            raise RuntimeError(f"Missing GLB: {path}")
        info = inspect_glb(path, [], MAX_TRIS_AMMO, kind="ammo")
        info["kind"] = "ammo"
        info["name"] = spec["name"]
        max_ammo_tris = max(max_ammo_tris, info["triangles"])
        reports.append(info)
        print(f"[VERIFY] {info['id']:24s} tris={info['triangles']:4d} surf={info['surfaces']} "
              f"size_godot(W,H,L)={info['size_godot']}")

    print(f"[SUMMARY] Verified {len(reports)} single-surface GLBs | max tris: gun={max_gun_tris}/{MAX_TRIS_GUN}, "
          f"att={max_att_tris}/{MAX_TRIS_ATT}, ammo={max_ammo_tris}/{MAX_TRIS_AMMO}")
    return reports


def render_all_sheets(before_dir=None):
    SAMPLES_DIR.mkdir(parents=True, exist_ok=True)
    (SAMPLES_DIR / ".gdignore").write_text("", encoding="utf-8")

    for filename, title, cat in CATEGORY_SHEETS:
        entries = [(s["id"], f"{s['name']} ({s['cal']})") for s in GUN_SPECS if s["cat"] == cat]
        out = SAMPLES_DIR / filename
        render_category_sheet(title, entries, ITEMS_DIR, out, show_sockets=True)
        print(f"[RENDER] {out.name}")

    att_entries = [(s["id"], f"{s['name']} [{s['slot']}]") for s in ATT_SPECS]
    render_grid_sheet("ATTACHMENTS (13)", att_entries, ITEMS_DIR, SAMPLES_DIR / "09_attachments.png",
                      columns=5, yaw_deg=-26.0, pitch_deg=14.0)
    print("[RENDER] 09_attachments.png")

    ammo_entries = [(s["id"], s["name"]) for s in AMMO_SPECS]
    render_grid_sheet("AMMUNITION BOXES (6)", ammo_entries, ITEMS_DIR, SAMPLES_DIR / "10_ammo.png",
                      columns=3, yaw_deg=-34.0, pitch_deg=26.0)
    print("[RENDER] 10_ammo.png")

    render_assembled_sheet("ASSEMBLED RIFLES & SHOTGUN (SOCKET CHECK A)",
                           ASSEMBLED_COMBOS_A, ITEMS_DIR, SAMPLES_DIR / "11_assembled_rifles.png")
    print("[RENDER] 11_assembled_rifles.png")

    render_assembled_sheet("ASSEMBLED PISTOL, SMG & SNIPER (SOCKET CHECK B)",
                           ASSEMBLED_COMBOS_B, ITEMS_DIR, SAMPLES_DIR / "12_assembled_mixed.png")
    print("[RENDER] 12_assembled_mixed.png")

    if before_dir is not None and Path(before_dir).exists():
        render_before_after_sheet("ROUND 1 -> ROUND 2 COMPARISON",
                                  BEFORE_AFTER_PAIRS, Path(before_dir), ITEMS_DIR,
                                  SAMPLES_DIR / "13_before_after.png")
        print("[RENDER] 13_before_after.png")


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--only", type=str, default="")
    parser.add_argument("--skip-renders", action="store_true")
    parser.add_argument("--verify-only", action="store_true")
    parser.add_argument("--dump-json", type=str, default="")
    parser.add_argument("--before-dir", type=str, default="")
    args = parser.parse_args(argv)
    only_set = set(x.strip() for x in args.only.split(",") if x.strip()) if args.only else None

    if not args.verify_only:
        build_all(only_set)
    reports = verify_all(only_set)
    if args.dump_json:
        Path(args.dump_json).write_text(json.dumps(reports, indent=2), encoding="utf-8")
    if not args.skip_renders and not only_set:
        render_all_sheets(before_dir=args.before_dir or None)


if __name__ == "__main__":
    main()
