"""Build, verify, and preview-render 19 CC0 photo-textured melee weapons (15)
and food/drink items (4) for LAST HAVEN.

Run from the repository root with Blender 5.3:
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 --python tools/blender/cc0_items.py -- "<downloads>/3dmodelscc0"

You may also pass explicit pack directories:
  --melee-dir "<downloads>/3dmodelscc0/free-cc0-melee-weapons-pack/x/MeleeWeaponsPack#1"
  --food-dir  "<downloads>/3dmodelscc0/free-cc0-food-drinks/x/Food&DrinksPack"

Optional arguments after `--`:
  --only id1,id2       Build and verify only selected item IDs
  --skip-renders       Skip rendering PNG preview sheets
  --renders-only       Render preview sheets from existing CC0 item GLBs
  --verify-only        Verify existing 19 CC0 item GLBs without rebuilding
  --dump-json <path>   Save verification metrics JSON

After building, always re-encode embedded JPEGs for Godot 4.7.2 compatibility:
  node tools/glb_reencode_jpeg.mjs assets/models/realpilot/cc0/items/<id>.glb ...

Outputs:
  * assets/models/realpilot/cc0/items/<id>.glb (19 single-mesh, single-material GLBs;
    3 embedded 1024x1024 JPEG textures: baseColor, OpenGL normal, ORM [R=AO, G=Roughness, B=Metallic];
    zero vertex colors; no child socket Empties)
  * art/samples/cc0_items/*.png (<=1280px preview sheets re-imported directly from exported GLBs)
"""

import argparse
import json
import math
import struct
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import cc0_guns as cg  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
STYLE_A_ITEMS = ROOT / "assets" / "models" / "style_a" / "items"
CC0_ITEMS = ROOT / "assets" / "models" / "realpilot" / "cc0" / "items"
SAMPLES_DIR = ROOT / "art" / "samples" / "cc0_items"

TEX_SIZE = 1024
MAX_TRIS_MELEE = 6000
MAX_TRIS_FOOD = 3000
LENGTH_TOL_FRAC = 0.15

# ============================================================ ITEM CATALOG (19 ITEMS)
# Rotations are applied in Blender XYZ (where Blender +Z exports to glTF +Y,
# Blender +X exports to glTF +X, Blender -Y exports to glTF +Z).
# Melee convention: butt cross-section center at origin, butt->head = +Z (glTF +Y),
# cutting/striking side = +X (glTF +X).
# Food convention: bottom center at origin, up = +Z (glTF +Y), front label = -Y (glTF +Z).

def _rot_mat(ops):
    m = Matrix.Identity(4)
    for axis, deg in ops:
        m = Matrix.Rotation(math.radians(deg), 4, axis) @ m
    return m


ITEM_SPECS = [
    # ---- 15 Melee Weapons ----
    {
        "id": "melee_hunting_knife",
        "kind": "melee",
        "source_label": "Combat_Knife",
        "folder": "Combat_Knife",
        "fbx": "Combat_Knife.fbx",
        "tex_prefix": "Combat_Knife",
        "normal_file": "Combat_Knife_Normal.png",
        "is_directx": True,
        "rot": [("Z", 180.0)],  # raw blade sharp edge is -X -> flip to +X
        "target_len_ratio": 1.02,  # ~27.1 cm vs Style A 26.6 cm
        "detail": {
            "honed_edge": {"z_min": 0.44, "z_max": 0.99, "x_frac": 0.80, "width_m": 0.0045},
            "grip_wear": {"z_min": 0.02, "z_max": 0.40},
            "scratches": 0.45,
            "rust": 0.12,
        },
    },
    {
        "id": "melee_crowbar",
        "kind": "melee",
        "source_label": "Crowbar",
        "folder": "Crowbar",
        "fbx": "Crowbar.fbx",
        "tex_prefix": "Crowbar",
        "normal_file": "Crowbar_Normal.png",
        "is_directx": True,
        "rot": [("X", -90.0), ("Z", 90.0)],  # raw -Y(hook)->+Z, -Z(bend)->+X
        "target_len_ratio": 1.00,
        "detail": {
            "grip_tape": {"z_min": 0.06, "z_max": 0.24, "color": (0.11, 0.11, 0.12), "pitch_m": 0.020},
            "edge_chip": {"z_min": 0.78, "z_max": 1.00},
            "scratches": 0.55,
            "rust": 0.30,
        },
    },
    {
        "id": "melee_fire_axe",
        "kind": "melee",
        "source_label": "FireAxe",
        "folder": "FireAxe",
        "fbx": "FireAxe.fbx",
        "tex_prefix": "FireAxe",
        "normal_file": "FireAxe_Normal.png",
        "is_directx": True,
        "rot": [],  # raw already butt->+Z, blade->+X
        "target_len_ratio": 0.985,  # ~86.2 cm vs Style A 87.5 cm
        "detail": {
            "honed_edge": {"z_min": 0.78, "z_max": 1.00, "x_frac": 0.82, "width_m": 0.009},
            "grip_tape": {"z_min": 0.04, "z_max": 0.22, "color": (0.09, 0.09, 0.10), "pitch_m": 0.024},
            "grip_wear": {"z_min": 0.22, "z_max": 0.55},
            "scratches": 0.50,
            "rust": 0.22,
            "wood_polish": True,
        },
    },
    {
        "id": "melee_hammer",
        "kind": "melee",
        "source_label": "Hammer",
        "folder": "Hammer",
        "fbx": "Hammer.fbx",
        "tex_prefix": "Hammer",
        "normal_file": "Hammer_Normal.png",
        "is_directx": True,
        "rot": [("Z", 180.0)],  # raw striking face is -X, claw +X -> flip so striking face is +X
        "target_len_ratio": 1.00,
        "detail": {
            "grip_wear": {"z_min": 0.03, "z_max": 0.52},
            "edge_chip": {"z_min": 0.78, "z_max": 1.00},
            "scratches": 0.50,
            "rust": 0.22,
        },
    },
    {
        "id": "melee_katana",
        "kind": "melee",
        "source_label": "Katana",
        "folder": "Katana",
        "fbx": "Katana.fbx",
        "tex_prefix": "Katana",
        "normal_file": "Katana_Normal.png",
        "is_directx": True,
        "rot": [("Z", 90.0)],  # raw convex cutting edge is -Y -> +X
        "target_len_ratio": 1.01,  # ~98.7 cm vs Style A 97.7 cm
        "detail": {
            "honed_edge": {"z_min": 0.26, "z_max": 0.995, "x_frac": 0.72, "width_m": 0.006, "katana_curve": True},
            "grip_wear": {"z_min": 0.02, "z_max": 0.23},
            "scratches": 0.35,
            "rust": 0.06,
        },
    },
    {
        "id": "melee_kitchen_knife",
        "kind": "melee",
        "source_label": "KitchenKnife",
        "folder": "KitchenKnife",
        "fbx": "KitchenKnife.fbx",
        "tex_prefix": "KitchenKnife",
        "normal_file": "KitchenKnife_Normal_DirectX.png",
        "is_directx": True,
        "rot": [("Y", -90.0)],  # raw +X(tip)->+Z, -Z(edge)->+X
        "target_len_ratio": 1.00,
        "detail": {
            "honed_edge": {"z_min": 0.38, "z_max": 0.99, "x_frac": 0.78, "width_m": 0.005},
            "grip_wear": {"z_min": 0.02, "z_max": 0.36},
            "scratches": 0.42,
            "rust": 0.14,
            "wood_polish": True,
        },
    },
    {
        "id": "melee_machete",
        "kind": "melee",
        "source_label": "Machete",
        "folder": "Machete",
        "fbx": "Machete.fbx",
        "tex_prefix": "Machete",
        "normal_file": "Machete_Normal_DirectX.png",
        "is_directx": True,
        "rot": [("Y", -90.0)],  # raw +X(tip)->+Z, -Z(edge)->+X
        "target_len_ratio": 1.00,
        "detail": {
            "honed_edge": {"z_min": 0.24, "z_max": 0.985, "x_frac": 0.78, "width_m": 0.007},
            "grip_wear": {"z_min": 0.02, "z_max": 0.22},
            "scratches": 0.55,
            "rust": 0.25,
            "wood_polish": True,
        },
    },
    {
        "id": "melee_nail_bat",
        "kind": "melee",
        "source_label": "NailBat",
        "folder": "NailBat",
        "fbx": "NailBat.fbx",
        "tex_prefix": "NailBat",
        "normal_file": "NailBat_Normal_DirectX.png",
        "is_directx": True,
        "rot": [],  # raw already butt->+Z
        "target_len_ratio": 1.01,  # ~78.7 cm vs Style A 77.9 cm
        "detail": {
            "grip_tape": {"z_min": 0.05, "z_max": 0.28, "color": (0.10, 0.10, 0.11), "pitch_m": 0.022},
            "scratches": 0.40,
            "rust": 0.25,
            "wood_polish": True,
        },
    },
    {
        "id": "melee_baton",
        "kind": "melee",
        "source_label": "PoliceBaton",
        "folder": "PoliceBaton",
        "fbx": "PoliceBaton.fbx",
        "tex_prefix": "PoliceBaton",
        "normal_file": "PoliceBaton_Normal_DirectX.png",
        "is_directx": True,
        "rot": [("Y", 180.0)],  # short butt end -> Z=0, side handle -> +X, long shaft -> +Z
        "target_len_ratio": 1.00,
        "detail": {
            "grip_wear": {"z_min": 0.02, "z_max": 0.28},
            "scratches": 0.45,
            "rust": 0.04,
            "polymer_scuff": True,
        },
    },
    {
        "id": "dev_melee_pipe",
        "kind": "melee",
        "source_label": "Rusty_pipe",
        "folder": "Rusty_pipe",
        "fbx": "RustyPipe.fbx",
        "tex_prefix": "RustyPipe",
        "normal_file": "RustyPipe_Normal_DirectX.png",
        "is_directx": True,
        "rot": [],  # butt->Z=0, L-elbow head at +Z pointing +X
        "target_len_ratio": 1.00,
        "detail": {
            "grip_tape": {"z_min": 0.04, "z_max": 0.26, "color": (0.14, 0.14, 0.15), "pitch_m": 0.022},
            "scratches": 0.45,
            "rust": 0.15,  # already very rusty, keep metal glint on worn edges
        },
    },
    {
        "id": "melee_sledgehammer",
        "kind": "melee",
        "source_label": "Sledgehammer",
        "folder": "Sledgehammer",
        "fbx": "SledgeHammer.fbx",
        "tex_prefix": "SledgeHammer",
        "normal_file": "SledgeHammer_Normal_DirectX.png",
        "ao_file": "SledgeHammer_Mixed_AO.png",
        "is_directx": True,
        "rot": [("Z", 90.0)],  # head faces along ±X (matches Style A)
        "target_len_ratio": 0.985,  # ~91.4 cm vs Style A 92.8 cm
        "detail": {
            "grip_tape": {"z_min": 0.03, "z_max": 0.22, "color": (0.11, 0.11, 0.12), "pitch_m": 0.024},
            "grip_wear": {"z_min": 0.22, "z_max": 0.65},
            "edge_chip": {"z_min": 0.85, "z_max": 1.00},
            "scratches": 0.50,
            "rust": 0.24,
            "wood_polish": True,
        },
    },
    {
        "id": "melee_shovel",
        "kind": "melee",
        "source_label": "Spade",
        "folder": "Spade",
        "fbx": "Spade.fbx",
        "tex_prefix": "Spade",
        "normal_file": "Spade_Normal_DirectX.png",
        "is_directx": True,
        "rot": [("X", -90.0)],  # raw +Y(D-handle)->Z=0, -Y(blade)->+Z, X(width)->X
        "target_len_ratio": 1.00,
        "detail": {
            "honed_tip": {"z_min": 0.93, "z_max": 1.00},
            "grip_wear": {"z_min": 0.02, "z_max": 0.55},
            "scratches": 0.50,
            "rust": 0.26,
            "wood_polish": True,
        },
    },
    {
        "id": "melee_spear",
        "kind": "melee",
        "source_label": "Spear",
        "folder": "Spear",
        "fbx": "Spear.fbx",
        "tex_prefix": "Spear",
        "normal_file": "Spear_Normal_DirectX.png",
        "is_directx": True,
        "rot": [],  # butt->Z=0, spearhead->+Z, blade width->X
        "target_len_ratio": 1.00,
        "detail": {
            "honed_tip": {"z_min": 0.88, "z_max": 1.00},
            "grip_wear": {"z_min": 0.20, "z_max": 0.65},
            "scratches": 0.42,
            "rust": 0.18,
            "wood_polish": True,
        },
    },
    {
        "id": "melee_hatchet",
        "kind": "melee",
        "source_label": "Tomahawk",
        "folder": "Tomahawk",
        "fbx": "Tomahawk.fbx",
        "tex_prefix": "Tomahawk",
        "normal_file": "Tomahawk_Normal.png",
        "is_directx": True,
        "rot": [("Z", 180.0)],  # raw axe blade is -X -> flip to +X
        "target_len_ratio": 1.01,  # ~38.0 cm vs Style A 37.6 cm
        "detail": {
            "honed_edge": {"z_min": 0.72, "z_max": 0.99, "x_frac": 0.78, "width_m": 0.008},
            "grip_wear": {"z_min": 0.04, "z_max": 0.45},
            "scratches": 0.48,
            "rust": 0.20,
            "wood_polish": True,
        },
    },
    {
        "id": "melee_wooden_bat",
        "kind": "melee",
        "source_label": "NailBat(못 제거)",
        "folder": "NailBat",
        "fbx": "NailBat.fbx",
        "tex_prefix": "NailBat",
        "normal_file": "NailBat_Normal_DirectX.png",
        "is_directx": True,
        "strip_nails": True,
        "rot": [],
        "target_len_ratio": 1.005,  # ~78.3 cm vs Style A 77.9 cm
        "detail": {
            "grip_tape": {"z_min": 0.05, "z_max": 0.28, "color": (0.76, 0.73, 0.67), "pitch_m": 0.022},
            "scratches": 0.35,
            "rust": 0.0,
            "wood_polish": True,
        },
    },
    # ---- 4 Food & Drink Items ----
    {
        "id": "canned_beans",
        "kind": "food",
        "source_label": "CannedFood",
        "folder": "Canned_Food",
        "fbx": "CannedFood.fbx",
        "pick_mesh": "CannedFood",
        "tex_subdir": "tex",
        "bc_file": "Beans_Base_Color.png",
        "normal_file": "CannedFood_Normal_DirectX.png",
        "is_directx": True,
        "rot": [("Z", -90.0)],  # front graphic faces -Y (glTF +Z)
        "target_len_ratio": 1.00,  # 11.1 cm tall
        "food_mode": "beans",
    },
    {
        "id": "canned_tuna",
        "kind": "food",
        "source_label": "Canned_Tuna",
        "folder": "Canned_Tuna",
        "fbx": "Canned_Tuna.fbx",
        "bc_file": "DefaultMaterial_Base_Color.png",
        "normal_file": "DefaultMaterial_Normal_DirectX.png",
        "is_directx": True,
        "rot": [],  # front tuna graphic already faces -Y (glTF +Z)
        "target_len_ratio": 1.00,  # 8.36 cm diameter
        "food_mode": "tuna",
    },
    {
        "id": "coffee",
        "kind": "food",
        "source_label": "CoffeeCup",
        "folder": "CoffeeCup",
        "fbx": "CoffeeCup.fbx",
        "bc_file": "CoffeeCup_Base_Color.png",
        "normal_file": "CoffeeCup_Normal_DirectX.png",
        "roughness_file": "CoffeeCup_Roughness.png",
        "height_file": "CoffeeCup_Height.png",
        "is_directx": True,
        "rot": [],
        "target_len_ratio": 1.12,  # 9.74 cm tall (+12% vs Style A 8.70 cm can, realistic 8oz cup)
        "food_mode": "coffee",
    },
    {
        "id": "milk",
        "kind": "food",
        "source_label": "Milk",
        "folder": "Milk",
        "fbx": "Milk.fbx",
        "bc_file": "Mat_Base_Color.png",
        "normal_file": None,
        "is_directx": False,
        "rot": [],  # front milk splash already faces -Y (glTF +Z)
        "target_len_ratio": 1.00,  # 21.5 cm tall
        "food_mode": "milk",
    },
]

SPEC_BY_ID = {s["id"]: s for s in ITEM_SPECS}


# ============================================================ PATH RESOLUTION

def _resolve_pack_dirs(source_dir: str, melee_dir: str, food_dir: str):
    if melee_dir:
        mdir = Path(melee_dir)
    else:
        base = Path(source_dir)
        candidates = [
            base / "free-cc0-melee-weapons-pack" / "x" / "MeleeWeaponsPack#1",
            base / "MeleeWeaponsPack#1",
            base,
        ]
        mdir = next((p for p in candidates if (p / "Combat_Knife").is_dir()), None)
        if mdir is None:
            raise FileNotFoundError(f"Could not find MeleeWeaponsPack#1 under: {source_dir}")

    if food_dir:
        fdir = Path(food_dir)
    else:
        base = Path(source_dir)
        candidates = [
            base / "free-cc0-food-drinks" / "x" / "Food&DrinksPack",
            base / "Food&DrinksPack",
            base,
        ]
        fdir = next((p for p in candidates if (p / "Canned_Food").is_dir()), None)
        if fdir is None:
            raise FileNotFoundError(f"Could not find Food&DrinksPack under: {source_dir}")

    return mdir, fdir


# ============================================================ STYLE A MEASUREMENTS

_STYLE_A_CACHE = {}

def _style_a_metrics(item_id: str):
    """Return Style A GLB dimensions in glTF coordinates: (min_vec, max_vec, longest_m)."""
    if item_id in _STYLE_A_CACHE:
        return _STYLE_A_CACHE[item_id]
    glb = STYLE_A_ITEMS / f"{item_id}.glb"
    if not glb.is_file():
        raise FileNotFoundError(f"Missing Style A reference GLB: {glb}")
    cg._clear_scene()
    bpy.ops.import_scene.gltf(filepath=str(glb))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    pts = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
    # Blender (x, y, z) -> glTF (x, z, -y)
    gpts = [Vector((p.x, p.z, -p.y)) for p in pts]
    gmin = Vector((min(p.x for p in gpts), min(p.y for p in gpts), min(p.z for p in gpts)))
    gmax = Vector((max(p.x for p in gpts), max(p.y for p in gpts), max(p.z for p in gpts)))
    gsz = gmax - gmin
    longest = max(gsz.x, gsz.y, gsz.z)
    res = {"min": gmin, "max": gmax, "size": gsz, "longest_m": longest}
    _STYLE_A_CACHE[item_id] = res
    cg._clear_scene()
    return res


# ============================================================ PROCEDURAL NOISE & IMAGE HELPERS

def _value_noise_2d(h: int, w: int, grid_y: int, grid_x: int, seed: int) -> np.ndarray:
    """Fast deterministic smooth 2D value noise in [0, 1] using numpy bilinear interp."""
    rng = np.random.default_rng(seed)
    g = rng.random((grid_y + 1, grid_x + 1), dtype=np.float32)
    g[-1, :] = g[0, :]
    g[:, -1] = g[:, 0]
    ys = np.linspace(0.0, grid_y - 1e-5, h, dtype=np.float32)
    xs = np.linspace(0.0, grid_x - 1e-5, w, dtype=np.float32)
    y0 = ys.astype(np.int32)
    x0 = xs.astype(np.int32)
    fy = (ys - y0)
    fx = (xs - x0)
    # Smoothstep
    fy = fy * fy * (3.0 - 2.0 * fy)
    fx = fx * fx * (3.0 - 2.0 * fx)
    v00 = g[y0[:, None], x0[None, :]]
    v10 = g[y0[:, None], x0[None, :] + 1]
    v01 = g[y0[:, None] + 1, x0[None, :]]
    v11 = g[y0[:, None] + 1, x0[None, :] + 1]
    top = v00 * (1.0 - fx[None, :]) + v10 * fx[None, :]
    bot = v01 * (1.0 - fx[None, :]) + v11 * fx[None, :]
    return top * (1.0 - fy[:, None]) + bot * fy[:, None]


def _fbm_2d(h: int, w: int, base_grid: int, octaves: int, seed: int) -> np.ndarray:
    acc = np.zeros((h, w), dtype=np.float32)
    amp = 0.5
    tot = 0.0
    for o in range(octaves):
        gy = min(h // 2, base_grid * (2 ** o))
        gx = min(w // 2, base_grid * (2 ** o))
        acc += amp * _value_noise_2d(h, w, max(2, gy), max(2, gx), seed + o * 97)
        tot += amp
        amp *= 0.5
    return acc / max(tot, 1e-6)


def _height_to_opengl_normal(height: np.ndarray, strength: float = 2.0) -> np.ndarray:
    """Convert a 2D height field (v=0 bottom) into an OpenGL tangent normal map (H, W, 4)."""
    # OpenGL tangent normal: +X right, +Y up (+V), +Z out
    dh_du = np.gradient(height, axis=1)
    dh_dv = np.gradient(height, axis=0)
    nx = -dh_du * strength
    ny = -dh_dv * strength
    nz = np.ones_like(height, dtype=np.float32)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    out = np.ones((height.shape[0], height.shape[1], 4), dtype=np.float32)
    out[:, :, 0] = np.clip(nx * inv * 0.5 + 0.5, 0.0, 1.0)
    out[:, :, 1] = np.clip(ny * inv * 0.5 + 0.5, 0.0, 1.0)
    out[:, :, 2] = np.clip(nz * inv * 0.5 + 0.5, 0.0, 1.0)
    return out


def _blend_normals(base_nrm: np.ndarray, add_nrm: np.ndarray, weight: np.ndarray) -> np.ndarray:
    """RNM-like tangent-space normal detail overlay with scalar/2D mask weight."""
    w = weight[..., None] if np.ndim(weight) == 2 else weight
    bx = base_nrm[:, :, 0] * 2.0 - 1.0
    by = base_nrm[:, :, 1] * 2.0 - 1.0
    bz = np.maximum(0.05, base_nrm[:, :, 2] * 2.0 - 1.0)
    ax = (add_nrm[:, :, 0] * 2.0 - 1.0) * (w[..., 0] if np.ndim(w) == 3 else w)
    ay = (add_nrm[:, :, 1] * 2.0 - 1.0) * (w[..., 0] if np.ndim(w) == 3 else w)
    nx = bx + ax
    ny = by + ay
    nz = bz
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    out = np.ones_like(base_nrm)
    out[:, :, 0] = np.clip(nx * inv * 0.5 + 0.5, 0.0, 1.0)
    out[:, :, 1] = np.clip(ny * inv * 0.5 + 0.5, 0.0, 1.0)
    out[:, :, 2] = np.clip(nz * inv * 0.5 + 0.5, 0.0, 1.0)
    return out


def _clone_rect(arr: np.ndarray, dst_uv, src_uv, feather_px: int = 8):
    """Clone rectangular patch src_uv=(u0,v0,u1,v1) onto dst_uv with feathered edges."""
    h, w = arr.shape[:2]
    du0, dv0, du1, dv1 = dst_uv
    su0, sv0, su1, sv1 = src_uv
    dx0, dx1 = max(0, int(round(du0 * w))), min(w, int(round(du1 * w)))
    dy0, dy1 = max(0, int(round(dv0 * h))), min(h, int(round(dv1 * h)))
    sx0, sx1 = max(0, int(round(su0 * w))), min(w, int(round(su1 * w)))
    sy0, sy1 = max(0, int(round(sv0 * h))), min(h, int(round(sv1 * h)))
    dh, dw = dy1 - dy0, dx1 - dx0
    sh, sw = sy1 - sy0, sx1 - sx0
    if dh <= 0 or dw <= 0 or sh <= 0 or sw <= 0:
        return
    ys = np.linspace(0, sh - 1, dh).astype(np.int32)
    xs = np.linspace(0, sw - 1, dw).astype(np.int32)
    patch = arr[sy0:sy1, sx0:sx1][np.ix_(ys, xs)]

    if feather_px > 0:
        ay = np.ones(dh, dtype=np.float32)
        ax = np.ones(dw, dtype=np.float32)
        fy = min(feather_px, dh // 3)
        fx = min(feather_px, dw // 3)
        if fy > 0:
            ramp = np.linspace(0.0, 1.0, fy, dtype=np.float32)
            ay[:fy] = ramp
            ay[-fy:] = ramp[::-1]
        if fx > 0:
            ramp = np.linspace(0.0, 1.0, fx, dtype=np.float32)
            ax[:fx] = ramp
            ax[-fx:] = ramp[::-1]
        alpha = ay[:, None] * ax[None, :]
        if arr.ndim == 3:
            alpha = alpha[..., None]
        arr[dy0:dy1, dx0:dx1] = arr[dy0:dy1, dx0:dx1] * (1.0 - alpha) + patch * alpha
    else:
        arr[dy0:dy1, dx0:dx1] = patch


def _fill_rect_smooth(arr: np.ndarray, uv_box, color_rgb, grain: np.ndarray = None, feather_px: int = 6):
    """Fill UV rectangle with clean color + optional subtle grain."""
    h, w = arr.shape[:2]
    u0, v0, u1, v1 = uv_box
    x0, x1 = max(0, int(round(u0 * w))), min(w, int(round(u1 * w)))
    y0, y1 = max(0, int(round(v0 * h))), min(h, int(round(v1 * h)))
    dh, dw = y1 - y0, x1 - x0
    if dh <= 0 or dw <= 0:
        return
    fill = np.empty((dh, dw, 3), dtype=np.float32)
    fill[:, :, 0] = color_rgb[0]
    fill[:, :, 1] = color_rgb[1]
    fill[:, :, 2] = color_rgb[2]
    if grain is not None:
        fill = np.clip(fill + grain[y0:y1, x0:x1, None], 0.0, 1.0)
    if feather_px > 0:
        ay = np.ones(dh, dtype=np.float32)
        ax = np.ones(dw, dtype=np.float32)
        fy = min(feather_px, dh // 3)
        fx = min(feather_px, dw // 3)
        if fy > 0:
            r = np.linspace(0.0, 1.0, fy, dtype=np.float32)
            ay[:fy] = r
            ay[-fy:] = r[::-1]
        if fx > 0:
            r = np.linspace(0.0, 1.0, fx, dtype=np.float32)
            ax[:fx] = r
            ax[-fx:] = r[::-1]
        a = (ay[:, None] * ax[None, :])[..., None]
        arr[y0:y1, x0:x1, :3] = arr[y0:y1, x0:x1, :3] * (1.0 - a) + fill * a
    else:
        arr[y0:y1, x0:x1, :3] = fill


# ============================================================ 3D POSITION + AO BAKE ON EXISTING UV

def _bake_3d_pos_and_ao(obj, bmin: Vector, bmax: Vector):
    """Bake 1024x1024 UV-space normalized 3D object position (R=X, G=Y, B=Z) and
    UV-coverage mask (A) plus Cycles AO (for non-overlapping UVs) in <1s."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.seed = 42
    scene.cycles.use_animated_seed = False
    scene.cycles.use_denoising = False
    scene.render.bake.margin = 12
    scene.render.bake.use_clear = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("BakeWorld")
    scene.world.light_settings.distance = 0.18

    mesh = obj.data
    uv_layer = mesh.uv_layers.active
    uv_layer.active_render = True

    span = Vector((
        max(bmax.x - bmin.x, 1e-4),
        max(bmax.y - bmin.y, 1e-4),
        max(bmax.z - bmin.z, 1e-4),
    ))

    # 1. Bake normalized 3D Object Position into linear float image
    pos_img = bpy.data.images.new("bake_pos", width=TEX_SIZE, height=TEX_SIZE, alpha=True, float_buffer=True)
    pos_img.colorspace_settings.name = "Non-Color"

    mat = bpy.data.materials.new("baker_pos")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    sub_n = nt.nodes.new("ShaderNodeVectorMath")
    sub_n.operation = "SUBTRACT"
    sub_n.inputs[1].default_value = (bmin.x, bmin.y, bmin.z)
    div_n = nt.nodes.new("ShaderNodeVectorMath")
    div_n.operation = "DIVIDE"
    div_n.inputs[1].default_value = (span.x, span.y, span.z)
    nt.links.new(tex_coord.outputs["Object"], sub_n.inputs[0])
    nt.links.new(sub_n.outputs["Vector"], div_n.inputs[0])
    nt.links.new(div_n.outputs["Vector"], emit.inputs["Color"])
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])

    dst_node = nt.nodes.new("ShaderNodeTexImage")
    dst_node.image = pos_img
    for nd in nt.nodes:
        nd.select = False
    dst_node.select = True
    nt.nodes.active = dst_node

    mesh.materials.clear()
    mesh.materials.append(mat)
    for p in mesh.polygons:
        p.material_index = 0

    for o in scene.objects:
        o.select_set(o == obj)
    bpy.context.view_layer.objects.active = obj

    scene.cycles.samples = 1
    bpy.ops.object.bake(type="EMIT")

    buf = np.empty(TEX_SIZE * TEX_SIZE * 4, dtype=np.float32)
    pos_img.pixels.foreach_get(buf)
    pos_arr = buf.reshape((TEX_SIZE, TEX_SIZE, 4)).copy()
    bpy.data.images.remove(pos_img)
    bpy.data.materials.remove(mat)

    # Compute UV overlap factor: ratio of total UV triangle area to covered pixel fraction
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    uv_l = bm.loops.layers.uv.active
    uv_area = 0.0
    for f in bm.faces:
        u0, u1, u2 = (l[uv_l].uv for l in f.loops)
        uv_area += 0.5 * abs((u1.x - u0.x) * (u2.y - u0.y) - (u2.x - u0.x) * (u1.y - u0.y))
    bm.free()
    # Rough covered area without margin: bake quick AO if overlap isn't extreme
    covered = float((pos_arr[:, :, 3] > 0.5).mean())
    overlap_ratio = uv_area / max(covered, 0.05)

    # 2. Bake gentle Cycles AO (only trust fully when UV overlap is low)
    ao_img = bpy.data.images.new("bake_ao", width=TEX_SIZE, height=TEX_SIZE, alpha=False)
    ao_img.colorspace_settings.name = "Non-Color"
    mat_ao = bpy.data.materials.new("baker_ao")
    mat_ao.use_nodes = True
    nt2 = mat_ao.node_tree
    nt2.nodes.clear()
    out2 = nt2.nodes.new("ShaderNodeOutputMaterial")
    bsdf2 = nt2.nodes.new("ShaderNodeBsdfPrincipled")
    nt2.links.new(bsdf2.outputs["BSDF"], out2.inputs["Surface"])
    dst2 = nt2.nodes.new("ShaderNodeTexImage")
    dst2.image = ao_img
    for nd in nt2.nodes:
        nd.select = False
    dst2.select = True
    nt2.nodes.active = dst2
    mesh.materials.clear()
    mesh.materials.append(mat_ao)
    scene.cycles.samples = 16
    bpy.ops.object.bake(type="AO")
    buf_ao = np.empty(TEX_SIZE * TEX_SIZE * 4, dtype=np.float32)
    ao_img.pixels.foreach_get(buf_ao)
    ao_bake = buf_ao.reshape((TEX_SIZE, TEX_SIZE, 4))[:, :, 0].copy()
    bpy.data.images.remove(ao_img)
    bpy.data.materials.remove(mat_ao)

    # Convert normalized pos back to real-world object meters
    pos_m = np.empty((TEX_SIZE, TEX_SIZE, 3), dtype=np.float32)
    pos_m[:, :, 0] = bmin.x + pos_arr[:, :, 0] * span.x
    pos_m[:, :, 1] = bmin.y + pos_arr[:, :, 1] * span.y
    pos_m[:, :, 2] = bmin.z + pos_arr[:, :, 2] * span.z
    pos_norm = pos_arr[:, :, :3].copy()
    valid = pos_arr[:, :, 3] > 0.5

    return pos_m, pos_norm, valid, ao_bake, overlap_ratio


# ============================================================ GEOMETRY LOADING & ALIGNMENT

def _keep_largest_component(bm):
    """Delete all connected components except the single largest one (strips nails from NailBat)."""
    bm.verts.ensure_lookup_table()
    visited = set()
    comps = []
    for v in bm.verts:
        if v.index in visited:
            continue
        comp = []
        stack = [v]
        visited.add(v.index)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov.index not in visited:
                    visited.add(ov.index)
                    stack.append(ov)
        comps.append(comp)
    comps.sort(key=len, reverse=True)
    to_del = [v for comp in comps[1:] for v in comp]
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="VERTS")


def _load_and_align_mesh(spec: dict, pack_dir: Path, sa_metrics: dict):
    """Import FBX, align to canonical orientation/origin/scale, return (obj, bmin, bmax)."""
    cg._clear_scene()
    fbx_path = pack_dir / spec["folder"] / spec["fbx"]
    bpy.ops.import_scene.fbx(filepath=str(fbx_path))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"{spec['id']}: no mesh found in {fbx_path}")

    pick = spec.get("pick_mesh")
    if pick:
        chosen = [o for o in meshes if o.name == pick]
        if not chosen:
            raise RuntimeError(f"{spec['id']}: mesh '{pick}' not found in {[o.name for o in meshes]}")
        meshes = chosen

    rot_m = _rot_mat(spec.get("rot", []))
    bm = bmesh.new()
    for o in meshes:
        tmp = bmesh.new()
        tmp.from_mesh(o.data)
        bmesh.ops.transform(tmp, matrix=(rot_m @ o.matrix_world), verts=tmp.verts[:])
        if not tmp.loops.layers.uv:
            tmp.loops.layers.uv.new("UVMap")
        # Merge into combined bmesh
        me_tmp = bpy.data.meshes.new("_tmp_merge")
        tmp.to_mesh(me_tmp)
        tmp.free()
        bm.from_mesh(me_tmp)
        bpy.data.meshes.remove(me_tmp)

    if spec.get("strip_nails"):
        _keep_largest_component(bm)

    # Measure aligned raw bounds
    pts = [v.co for v in bm.verts]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    sz = mx - mn
    raw_longest = max(sz.x, sz.y, sz.z)

    # Uniform scale to match Style A longest dimension * target_len_ratio
    target_longest = sa_metrics["longest_m"] * spec.get("target_len_ratio", 1.0)
    scale = target_longest / max(raw_longest, 1e-6)
    bmesh.ops.transform(bm, matrix=Matrix.Diagonal((scale, scale, scale, 1.0)), verts=bm.verts[:])

    # Recompute scaled bounds and place canonical origin
    pts = [v.co for v in bm.verts]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    sz = mx - mn

    if spec["kind"] == "melee":
        # Butt cross-section center (lowest 10% of Z) at origin (0, 0, 0), butt bottom at Z=0
        z_cut = mn.z + sz.z * 0.10
        butt_pts = [p for p in pts if p.z <= z_cut]
        if len(butt_pts) < 4:
            butt_pts = [p for p in pts if p.z <= mn.z + sz.z * 0.18]
        cx = 0.5 * (min(p.x for p in butt_pts) + max(p.x for p in butt_pts))
        cy = 0.5 * (min(p.y for p in butt_pts) + max(p.y for p in butt_pts))
        cz = mn.z
        shift = Vector((-cx, -cy, -cz))
    else:
        # Food: bounding box bottom center at origin (0, 0, 0)
        cx = 0.5 * (mn.x + mx.x)
        cy = 0.5 * (mn.y + mx.y)
        cz = mn.z
        shift = Vector((-cx, -cy, -cz))

    bmesh.ops.transform(bm, matrix=Matrix.Translation(shift), verts=bm.verts[:])

    # Final bounds
    pts = [v.co for v in bm.verts]
    bmin = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    bmax = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))

    # Clear scene and create clean single mesh object
    cg._clear_scene()
    mesh = bpy.data.meshes.new(spec["id"])
    bm.to_mesh(mesh)
    bm.free()
    # Normalize UV layer name & ensure smooth shading with auto sharp edges if unsmoothed
    if len(mesh.uv_layers) > 0:
        mesh.uv_layers.active.name = "UVMap"
    mesh.update()

    obj = bpy.data.objects.new(spec["id"], mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj, bmin, bmax


# ============================================================ MELEE TEXTURE PIPELINE

def _patch_wooden_bat_nail_holes(bc, nrm, rg, mt, hg):
    """Cover NailBat nail-hole burn spots and indentations on the upper bat barrel
    (u in [0.00, 0.33], v in [0.69, 1.00]) using clean matching wood grain from mid-bat."""
    # Clone clean wood grain strip [0.00..0.33, 0.37..0.67] onto [0.00..0.33, 0.69..1.00]
    for arr in (bc, nrm, rg, mt, hg):
        _clone_rect(arr, (0.000, 0.690, 0.335, 1.000), (0.000, 0.370, 0.335, 0.675), feather_px=18)
    # Also softly remove any tiny dark knots/scorch remnants right around v=0.66..0.70
    for arr in (bc, nrm, rg, mt, hg):
        _clone_rect(arr, (0.000, 0.640, 0.335, 0.720), (0.000, 0.380, 0.335, 0.460), feather_px=16)


def _process_melee_textures(spec: dict, pack_dir: Path, pos_m, pos_norm, valid, ao_bake, overlap_ratio, bmin, bmax):
    """Load 2K CC0 PBR maps, convert DirectX->OpenGL normal, downsample to 1K,
    patch NailBat holes if wooden bat, and apply grounded wear/edge-sheen/grip-tape details."""
    fdir = pack_dir / spec["folder"]
    pfx = spec["tex_prefix"]
    seed = abs(hash(spec["id"])) % 100000

    bc2k = cg._load_png_np(fdir / f"{pfx}_Base_Color.png")
    nrm2k = cg._load_png_np(fdir / spec["normal_file"])
    rg2k = cg._load_png_np(fdir / f"{pfx}_Roughness.png")
    mt2k = cg._load_png_np(fdir / f"{pfx}_Metallic.png")
    hg_path = fdir / f"{pfx}_Height.png"
    hg2k = cg._load_png_np(hg_path) if hg_path.is_file() else np.full_like(rg2k, 0.5)

    # 1. Flip DirectX normal -> OpenGL normal
    if spec.get("is_directx", True):
        nrm2k[:, :, 1] = 1.0 - nrm2k[:, :, 1]

    # 2. Downsample 2K -> 1K
    bc = cg._downsample_2x(bc2k)
    nrm = cg._renormalize_nrm(cg._downsample_2x(nrm2k))
    rg = cg._downsample_2x(rg2k)[:, :, 0].copy()
    mt = cg._downsample_2x(mt2k)[:, :, 0].copy()
    hg = cg._downsample_2x(hg2k)[:, :, 0].copy()

    # 3. For wooden bat, cleanly patch over nail holes & normal craters with real bat wood grain
    if spec.get("strip_nails"):
        _patch_wooden_bat_nail_holes(bc, nrm, rg, mt, hg)

    # 4. AO channel: combine source Mixed_AO (if present) + height cavity + gentle Cycles AO
    hg_blur = cg._box_blur_1ch(hg, radius=4)
    cavity = np.clip(0.92 + (hg - hg_blur) * 1.4, 0.56, 1.0)
    ao = np.clip(cavity * (0.91 + 0.09 * hg), 0.55, 1.0)
    if spec.get("ao_file"):
        src_ao = cg._downsample_2x(cg._load_png_np(fdir / spec["ao_file"]))[:, :, 0]
        ao = np.clip(ao * (0.35 + 0.65 * src_ao), 0.35, 1.0)
    elif overlap_ratio < 1.35:
        # Clean non-overlapping UVs -> blend real geometric Cycles AO!
        ao = np.clip(ao * (0.45 + 0.55 * ao_bake), 0.38, 1.0)
    else:
        # Overlapping UVs (e.g. mirrored sides or 14 nails) -> gentle soft AO only
        ao = np.clip(ao * (0.78 + 0.22 * ao_bake), 0.48, 1.0)

    detail = spec.get("detail", {})
    H, W = TEX_SIZE, TEX_SIZE
    noise_lo = _fbm_2d(H, W, 14, 3, seed + 11)
    noise_hi = _fbm_2d(H, W, 48, 3, seed + 29)
    # Fine anisotropic scratch noise
    scratch_a = _value_noise_2d(H, W, 180, 18, seed + 41)
    scratch_b = _value_noise_2d(H, W, 22, 160, seed + 53)
    scratches = np.maximum(np.clip((scratch_a - 0.78) * 4.5, 0.0, 1.0),
                           np.clip((scratch_b - 0.80) * 5.0, 0.0, 1.0))

    # Material classification
    r, g, b = bc[:, :, 0], bc[:, :, 1], bc[:, :, 2]
    wood_mask = (mt < 0.35) & (r > g * 1.12) & (r > b * 1.30) & (r > 0.07)
    metal_mask = mt >= 0.40

    # Wood roughness calibration (avoid plastic sheen on wooden handles)
    if detail.get("wood_polish") and wood_mask.any():
        rg = np.where(wood_mask, np.clip(rg * 0.65 + 0.30, 0.46, 0.78), rg)

    z_norm = pos_norm[:, :, 2]  # 0 at butt, 1 at tip/head
    x_m = pos_m[:, :, 0]
    y_m = pos_m[:, :, 1]
    z_m = pos_m[:, :, 2]
    L_m = max(bmax.z - bmin.z, 0.05)

    # 5. Subtle handling grime & palm polish on grip zone
    gw = detail.get("grip_wear")
    if gw is not None:
        z0, z1 = gw["z_min"], gw["z_max"]
        gm = np.clip((z_norm - z0) / 0.04, 0.0, 1.0) * np.clip((z1 - z_norm) / 0.05, 0.0, 1.0)
        gm *= valid.astype(np.float32) * (0.45 + 0.55 * noise_lo)
        # Warm dark hand-oil patina on grip (never muddy)
        grime_tint = np.array([0.84, 0.80, 0.76], dtype=np.float32)
        bc[:, :, :3] = bc[:, :, :3] * (1.0 - 0.34 * gm[:, :, None]) + (bc[:, :, :3] * grime_tint) * (0.34 * gm[:, :, None])
        bc[:, :, :3] = np.clip(bc[:, :, :3] * (1.0 - 0.14 * gm[:, :, None]), 0.0, 1.0)
        # Palm rubs wood/handle slightly smoother in center of grip
        rg = np.clip(rg - 0.05 * gm, 0.16, 0.95)

    # 6. Realistic wrapped athletic/friction grip tape on designated handles
    gt = detail.get("grip_tape")
    if gt is not None:
        z0, z1 = gt["z_min"], gt["z_max"]
        pitch = gt.get("pitch_m", 0.022)
        tcol = np.array(gt["color"], dtype=np.float32)
        # Sharp crisp start/end tape edges with slight natural unevenness
        z_jitter = (noise_lo - 0.5) * 0.008
        tape_m = np.clip((z_norm + z_jitter - z0) / 0.006, 0.0, 1.0) * np.clip((z1 - z_norm - z_jitter) / 0.006, 0.0, 1.0)
        tape_m *= valid.astype(np.float32)
        # Spiral wrap phase from 3D cylindrical angle around handle Z axis
        ang = np.arctan2(y_m, x_m) / (2.0 * math.pi)  # [-0.5, 0.5]
        phase = ((z_m / pitch) + ang) % 1.0
        # Sawtooth overlapping tape strip profile + cloth weave micro-texture
        ridge_h = phase * 0.65 + (noise_hi - 0.5) * 0.18
        seam_groove = np.exp(-((np.minimum(phase, 1.0 - phase)) / 0.065) ** 2)
        tape_h = ridge_h - seam_groove * 0.55
        tape_nrm = _height_to_opengl_normal(tape_h, strength=1.8)

        # Tape base color with cloth weave, overlap shadow, and subtle palm wear in center
        grip_mid = np.exp(-(((z_norm - 0.5 * (z0 + z1)) / max(0.05, 0.45 * (z1 - z0))) ** 2))
        cloth_var = 0.88 + 0.20 * noise_hi - 0.16 * seam_groove - 0.10 * grip_mid * (0.4 + 0.6 * noise_lo)
        tape_bc = np.clip(tcol[None, None, :] * cloth_var[:, :, None], 0.02, 0.92)

        tm3 = tape_m[:, :, None]
        bc[:, :, :3] = bc[:, :, :3] * (1.0 - tm3) + tape_bc * tm3
        nrm = _blend_normals(nrm, tape_nrm, tape_m * 0.85)
        rg = rg * (1.0 - tape_m) + np.clip(0.84 - 0.06 * grip_mid + 0.08 * (noise_hi - 0.5), 0.68, 0.94) * tape_m
        mt = mt * (1.0 - tape_m)  # cloth tape is non-metallic
        ao = ao * (1.0 - 0.25 * seam_groove * tape_m)

    # 7. Bright honed steel edge bevel along cutting blades ("날 끝의 밝은 연마선")
    he = detail.get("honed_edge")
    if he is not None:
        z0, z1 = he["z_min"], he["z_max"]
        width_m = he.get("width_m", 0.005)
        in_z = valid & (z_norm >= z0) & (z_norm <= z1)
        # Compute local max X along each Z slice so curved blades (katana/machete/axe/knives) hug the TRUE edge!
        nbins = 48
        z_bins = np.linspace(z0, z1, nbins + 1)
        x_edge_map = np.full((H, W), bmax.x, dtype=np.float32)
        for bi in range(nbins):
            bm_slice = in_z & (z_norm >= z_bins[bi]) & (z_norm <= z_bins[bi + 1])
            if bm_slice.any():
                x_local_max = float(np.percentile(x_m[bm_slice], 99.2))
                x_edge_map[bm_slice] = x_local_max
        dist_from_edge = np.maximum(0.0, x_edge_map - x_m)
        edge_m = np.clip(1.0 - dist_from_edge / width_m, 0.0, 1.0) ** 1.35
        # Smooth Z fade at start of blade
        z_fade = np.clip((z_norm - z0) / 0.025, 0.0, 1.0) * np.clip((z1 - z_norm + 0.015) / 0.015, 0.0, 1.0)
        # Restrict honed bevel to metal or blade regions (not wooden handles)
        blade_ok = (~wood_mask).astype(np.float32)
        edge_m = edge_m * z_fade * blade_ok * valid.astype(np.float32)
        # Crisp honed steel sheen + subtle grind grain
        honed_col = np.array([0.82, 0.84, 0.87], dtype=np.float32) * (0.92 + 0.12 * noise_hi[:, :, None])
        bc[:, :, :3] = bc[:, :, :3] * (1.0 - 0.65 * edge_m[:, :, None]) + np.clip(honed_col, 0.0, 0.95) * (0.65 * edge_m[:, :, None])
        rg = rg * (1.0 - 0.72 * edge_m) + 0.21 * (0.72 * edge_m)
        mt = np.maximum(mt, 0.94 * edge_m)

    # 7b. Honed tip/edge for symmetrical blades (Spear, Shovel)
    ht = detail.get("honed_tip")
    if ht is not None:
        z0, z1 = ht["z_min"], ht["z_max"]
        tip_m = np.clip((z_norm - z0) / max(0.02, z1 - z0), 0.0, 1.0) * valid.astype(np.float32) * (~wood_mask).astype(np.float32)
        # Stronger along outer X rims of spearhead/spade tip
        abs_x = np.abs(x_m)
        x_scale = max(abs(bmax.x), abs(bmin.x), 0.01)
        rim_boost = np.clip(abs_x / (x_scale * 0.65), 0.25, 1.0)
        tip_m = np.clip(tip_m * rim_boost * 1.15, 0.0, 1.0)
        honed_col = np.array([0.78, 0.80, 0.82], dtype=np.float32) * (0.90 + 0.14 * noise_hi[:, :, None])
        bc[:, :, :3] = bc[:, :, :3] * (1.0 - 0.55 * tip_m[:, :, None]) + np.clip(honed_col, 0.0, 0.94) * (0.55 * tip_m[:, :, None])
        rg = rg * (1.0 - 0.60 * tip_m) + 0.24 * (0.60 * tip_m)
        mt = np.maximum(mt, 0.92 * tip_m)

    # 7c. Impact edge wear on blunt striking heads (Crowbar, Hammer, Sledgehammer)
    ec = detail.get("edge_chip")
    if ec is not None:
        z0, z1 = ec["z_min"], ec["z_max"]
        em = np.clip((z_norm - z0) / 0.06, 0.0, 1.0) * valid.astype(np.float32)
        wear_spots = em * np.clip((noise_hi - 0.52) * 2.8, 0.0, 1.0) * (0.35 + 0.65 * scratches)
        steel_col = np.array([0.66, 0.68, 0.70], dtype=np.float32)
        bc[:, :, :3] = bc[:, :, :3] * (1.0 - 0.50 * wear_spots[:, :, None]) + steel_col * (0.50 * wear_spots[:, :, None])
        rg = rg * (1.0 - 0.45 * wear_spots) + 0.28 * (0.45 * wear_spots)
        mt = np.maximum(mt, 0.88 * wear_spots)

    # 8. Fine metal scratches & subtle localized oxidation/rust specks (ZERO blood!)
    sc_amt = detail.get("scratches", 0.35)
    if sc_amt > 0.0:
        m_sc = scratches * sc_amt * (0.45 + 0.55 * metal_mask.astype(np.float32)) * valid.astype(np.float32)
        # Bright metallic micro-scratches on metal, subtle scuff on dark polymer/wood
        bc[:, :, :3] = np.clip(bc[:, :, :3] + 0.14 * m_sc[:, :, None], 0.0, 0.96)
        rg = np.clip(rg - 0.10 * m_sc * metal_mask.astype(np.float32) + 0.06 * m_sc * (~metal_mask).astype(np.float32), 0.14, 0.96)

    rust_amt = detail.get("rust", 0.0)
    if rust_amt > 0.0 and metal_mask.any():
        # Subtle warm oxide patches in crevices (low AO / high noise) on metal surfaces only
        crevice = np.clip((0.96 - ao) * 2.2, 0.0, 1.0)
        rust_m = metal_mask.astype(np.float32) * valid.astype(np.float32) * np.clip((noise_lo * 0.65 + noise_hi * 0.35 - 0.56) * 3.0, 0.0, 1.0)
        rust_m = np.clip(rust_m * (0.45 + 0.75 * crevice) * rust_amt, 0.0, 0.65)
        # Warm muted iron-oxide brown (clearly rust, NOT red blood!)
        rust_col = np.array([0.31, 0.17, 0.09], dtype=np.float32) * (0.85 + 0.30 * noise_hi[:, :, None])
        bc[:, :, :3] = bc[:, :, :3] * (1.0 - rust_m[:, :, None]) + rust_col * rust_m[:, :, None]
        rg = rg * (1.0 - rust_m) + 0.86 * rust_m
        mt = mt * (1.0 - 0.75 * rust_m)

    # Slight crevice darkening in BaseColor for extra micro-depth
    bc[:, :, :3] = np.clip(bc[:, :, :3] * (0.88 + 0.12 * ao[:, :, None]), 0.0, 1.0)
    bc[:, :, 3] = 1.0

    orm = np.ones((H, W, 4), dtype=np.float32)
    orm[:, :, 0] = np.clip(ao, 0.25, 1.0)
    orm[:, :, 1] = np.clip(rg, 0.10, 0.96)
    orm[:, :, 2] = np.clip(mt, 0.0, 1.0)
    return bc, cg._renormalize_nrm(nrm), orm


# ============================================================ FOOD TEXTURE PIPELINE (DE-BRANDED + PBR)

def _process_food_textures(spec: dict, pack_dir: Path, pos_m, pos_norm, valid, ao_bake, overlap_ratio, bmin, bmax):
    """Load food textures, erase ALL real-world brands/text/logos/nutrition tables/barcodes,
    add clean text-free trim bands & realistic wear, and synthesize crisp OpenGL Normal + ORM."""
    fdir = pack_dir / spec["folder"]
    tdir = fdir / spec["tex_subdir"] if spec.get("tex_subdir") else fdir
    mode = spec["food_mode"]
    seed = abs(hash(spec["id"])) % 100000
    H, W = TEX_SIZE, TEX_SIZE

    bc = cg._downsample_2x(cg._load_png_np(tdir / spec["bc_file"]))
    if spec.get("normal_file"):
        nrm2k = cg._load_png_np(tdir / spec["normal_file"])
        if spec.get("is_directx", True):
            nrm2k[:, :, 1] = 1.0 - nrm2k[:, :, 1]
        nrm = cg._renormalize_nrm(cg._downsample_2x(nrm2k))
    else:
        nrm = np.empty((H, W, 4), dtype=np.float32)
        nrm[:, :, 0] = 0.5
        nrm[:, :, 1] = 0.5
        nrm[:, :, 2] = 1.0
        nrm[:, :, 3] = 1.0

    noise_lo = _fbm_2d(H, W, 16, 3, seed + 17)
    noise_hi = _fbm_2d(H, W, 56, 3, seed + 37)
    fine_grain = (noise_hi - 0.5) * 0.045

    rg = np.full((H, W), 0.65, dtype=np.float32)
    mt = np.zeros((H, W), dtype=np.float32)
    ao = np.clip(0.45 + 0.55 * ao_bake, 0.45, 1.0) if overlap_ratio < 1.35 else np.full((H, W), 0.92, dtype=np.float32)

    if mode == "beans":
        # 1. Erase "BEAN FACTORY" inside yellow arch (keep yellow arch + beans photo!)
        yellow_sample = np.median(bc[int(0.915 * H):int(0.945 * H), int(0.052 * W):int(0.062 * W), :3].reshape(-1, 3), axis=0)
        _fill_rect_smooth(bc, (0.062, 0.908, 0.178, 0.958), yellow_sample, grain=fine_grain * 0.6, feather_px=5)
        # Clean text-free thin navy accent stripe inside yellow arch
        _fill_rect_smooth(bc, (0.070, 0.930, 0.170, 0.939), (0.06, 0.15, 0.22), grain=fine_grain * 0.3, feather_px=2)

        # 2. Erase "ORIGINAL" inside black panel above the beans photo
        _clone_rect(bc, (0.044, 0.800, 0.194, 0.858), (0.046, 0.858, 0.192, 0.896), feather_px=6)

        # 3. Erase "Nutrition Facts" table + barcode on left lower teal wrap
        _clone_rect(bc, (0.012, 0.254, 0.154, 0.504), (0.300, 0.640, 0.442, 0.890), feather_px=8)
        _clone_rect(bc, (0.028, 0.188, 0.126, 0.250), (0.455, 0.645, 0.553, 0.707), feather_px=8)

        # 4. Clean decorative gold trim lines around top/bottom of label (no text)
        _fill_rect_smooth(bc, (0.205, 0.942, 0.700, 0.955), (0.78, 0.64, 0.20), grain=fine_grain * 0.5, feather_px=2)
        _fill_rect_smooth(bc, (0.205, 0.618, 0.700, 0.630), (0.78, 0.64, 0.20), grain=fine_grain * 0.5, feather_px=2)

        # 5. Material separation: silver tin metal (lids & rims) vs paper label
        r, g, b = bc[:, :, 0], bc[:, :, 1], bc[:, :, 2]
        sat = np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        tin_mask = (sat < 0.08) & (lum > 0.45)
        mt = np.where(tin_mask, 0.88, 0.0).astype(np.float32)
        rg = np.where(tin_mask, 0.30 + 0.12 * noise_hi, 0.62 + 0.14 * noise_lo).astype(np.float32)
        # Subtle tin rim wear & scuffing
        rim_wear = tin_mask.astype(np.float32) * np.clip((noise_hi - 0.58) * 2.4, 0.0, 1.0)
        bc[:, :, :3] = np.clip(bc[:, :, :3] * (1.0 - 0.12 * rim_wear[:, :, None]), 0.0, 1.0)
        # Paper scuff micro-normal
        nrm = _blend_normals(nrm, _height_to_opengl_normal(noise_hi, strength=0.45), np.full((H, W), 0.35, dtype=np.float32))

    elif mode == "tuna":
        # 1. Erase "CANNED TUNA" white text inside dark navy ribbon (keep ribbon & tuna fish photo!)
        # Select pixels inside ribbon band [u=0.58..0.94, v=0.39..0.46] that are bright white letters
        x0, x1 = int(0.585 * W), int(0.935 * W)
        y0, y1 = int(0.392 * H), int(0.460 * H)
        sub = bc[y0:y1, x0:x1, :3]
        # Dark navy ribbon color sampled cleanly
        navy_col = np.array([0.075, 0.068, 0.215], dtype=np.float32)
        # Any pixel inside the text bounding region that is lighter than navy AND not sky-blue background
        # Note: background sky blue has B > 0.72 and G > 0.50 and R ~ 0.28..0.45.
        # White letters have R > 0.45, G > 0.45, B > 0.50; dark navy has R < 0.20, G < 0.20.
        # Even cleaner: fill the interior of the navy ribbon cleanly with navy + subtle stripe!
        # Let's detect the dark ribbon envelope (anything not sky-blue inside y0..y1)
        is_sky = (sub[:, :, 2] > 0.65) & (sub[:, :, 1] > 0.46) & (sub[:, :, 0] < 0.44) & (sub[:, :, 0] > 0.20)
        is_letter = (~is_sky) & (sub[:, :, 0] > 0.24)
        # Dilate letter mask slightly to erase anti-aliased white halos around text
        for _ in range(3):
            p = np.pad(is_letter, 1, mode="edge")
            is_letter = p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:] | is_letter
        # Don't overwrite sky-blue outside ribbon
        is_letter = is_letter & (~is_sky)
        for ch in range(3):
            sub[:, :, ch] = np.where(is_letter, navy_col[ch] + fine_grain[y0:y1, x0:x1] * 0.5, sub[:, :, ch])
        bc[y0:y1, x0:x1, :3] = np.clip(sub, 0.0, 1.0)
        # Add refined thin warm-gold pinstripe across the navy ribbon (no text)
        sy0, sy1 = int(0.425 * H), int(0.429 * H)
        sx0, sx1 = int(0.620 * W), int(0.890 * W)
        s_sub = bc[sy0:sy1, sx0:sx1, :3]
        s_sky = (s_sub[:, :, 2] > 0.65) & (s_sub[:, :, 1] > 0.46) & (s_sub[:, :, 0] < 0.44)
        for ch, val in enumerate((0.82, 0.72, 0.44)):
            s_sub[:, :, ch] = np.where(~s_sky, val + fine_grain[sy0:sy1, sx0:sx1] * 0.3, s_sub[:, :, ch])
        bc[sy0:sy1, sx0:sx1, :3] = np.clip(s_sub, 0.0, 1.0)

        # 2. Erase "Nutrition Facts" table and barcode above ribbon
        _clone_rect(bc, (0.788, 0.488, 0.882, 0.632), (0.615, 0.655, 0.709, 0.799), feather_px=8)
        _clone_rect(bc, (0.614, 0.488, 0.768, 0.574), (0.615, 0.690, 0.769, 0.776), feather_px=8)

        # 3. Material separation: silver tin lids (left half + rims) vs printed label
        r, g, b = bc[:, :, 0], bc[:, :, 1], bc[:, :, 2]
        sat = np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        tin_mask = (sat < 0.10) & (lum > 0.45)
        mt = np.where(tin_mask, 0.90, 0.0).astype(np.float32)
        rg = np.where(tin_mask, 0.28 + 0.14 * noise_hi, 0.58 + 0.14 * noise_lo).astype(np.float32)
        nrm = _blend_normals(nrm, _height_to_opengl_normal(noise_hi, strength=0.45), np.full((H, W), 0.35, dtype=np.float32))

    elif mode == "coffee":
        # Load raw roughness & height
        rg = cg._downsample_2x(cg._load_png_np(tdir / spec["roughness_file"]))[:, :, 0].copy()
        hg = cg._downsample_2x(cg._load_png_np(tdir / spec["height_file"]))[:, :, 0].copy()
        hg_blur = cg._box_blur_1ch(hg, radius=4)
        ao = np.clip(ao * np.clip(0.92 + (hg - hg_blur) * 1.4, 0.65, 1.0), 0.45, 1.0)

        # 1. Completely erase the Starbucks-like green mermaid logo on BOTH left and right UV edges
        #    (feather_px=0 avoids leaving any green halo along the U=0 / U=1 wrap seam!)
        _clone_rect(bc, (0.000, 0.540, 0.165, 0.770), (0.300, 0.540, 0.465, 0.770), feather_px=0)
        _clone_rect(bc, (0.915, 0.540, 1.000, 0.770), (0.465, 0.540, 0.550, 0.770), feather_px=0)
        _clone_rect(nrm, (0.000, 0.540, 0.165, 0.770), (0.300, 0.540, 0.465, 0.770), feather_px=0)
        _clone_rect(nrm, (0.915, 0.540, 1.000, 0.770), (0.465, 0.540, 0.550, 0.770), feather_px=0)

        # 2. Add a realistic corrugated kraft cardboard sleeve around the middle cup body (v in [0.43..0.68])
        #    with subtle dark espresso-brown decorative stripes (zero logo/text!)
        v_grid = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]
        u_grid = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]
        # Cup body mask (avoid black plastic lid where bc < 0.12)
        cup_paper = (bc[:, :, 0] > 0.35) & (bc[:, :, 1] > 0.35) & (bc[:, :, 2] > 0.35)
        sleeve_m = np.clip((v_grid - 0.430) / 0.006, 0.0, 1.0) * np.clip((0.685 - v_grid) / 0.006, 0.0, 1.0)
        sleeve_m = sleeve_m * cup_paper.astype(np.float32)

        # Corrugated vertical cardboard ribs + warm kraft paper tone
        ribs = 0.5 + 0.5 * np.sin(u_grid * 2.0 * math.pi * 64.0)
        kraft_base = np.array([0.52, 0.38, 0.24], dtype=np.float32)
        kraft_var = 0.88 + 0.14 * ribs + 0.14 * (noise_hi - 0.5) + 0.08 * (noise_lo - 0.5)
        kraft_bc = np.clip(kraft_base[None, None, :] * kraft_var[:, :, None], 0.0, 1.0)
        # Subtle dark espresso-brown accent stripes near top & bottom of sleeve (text-free!)
        stripe = ((np.abs(v_grid - 0.655) < 0.008) | (np.abs(v_grid - 0.460) < 0.008)).astype(np.float32) * sleeve_m
        espresso = np.array([0.16, 0.10, 0.06], dtype=np.float32)
        kraft_bc = kraft_bc * (1.0 - 0.85 * stripe[:, :, None]) + espresso * (0.85 * stripe[:, :, None])

        # Subtle coffee ring / handling wear near upper paper rim (v ~ 0.77..0.82)
        stain_m = np.exp(-(((v_grid - 0.81) / 0.025) ** 2)) * np.clip((noise_lo - 0.56) * 2.6, 0.0, 1.0) * cup_paper.astype(np.float32)
        stain_col = np.array([0.42, 0.28, 0.16], dtype=np.float32)
        bc[:, :, :3] = bc[:, :, :3] * (1.0 - 0.35 * stain_m[:, :, None]) + stain_col * (0.35 * stain_m[:, :, None])

        bc[:, :, :3] = bc[:, :, :3] * (1.0 - sleeve_m[:, :, None]) + kraft_bc * sleeve_m[:, :, None]

        # Corrugated sleeve normal & sleeve top/bottom step shadow
        sleeve_h = ribs * 0.25 * sleeve_m + sleeve_m * 0.60
        sleeve_nrm = _height_to_opengl_normal(sleeve_h, strength=2.2)
        nrm = _blend_normals(nrm, sleeve_nrm, np.clip(sleeve_m + 0.3, 0.0, 1.0) * cup_paper.astype(np.float32))

        # Calibrate roughness: glossy-satin black plastic lid vs matte paper cup vs rough kraft sleeve
        lid_mask = (bc[:, :, 0] < 0.12) & (bc[:, :, 1] < 0.12) & (bc[:, :, 2] < 0.12)
        rg = np.where(lid_mask, np.clip(rg * 0.45 + 0.24, 0.26, 0.44), np.clip(rg * 0.45 + 0.54, 0.66, 0.88))
        rg = rg * (1.0 - sleeve_m) + (0.86 + 0.06 * (noise_hi - 0.5)) * sleeve_m
        mt[:] = 0.0

    elif mode == "milk":
        # 1. Erase "MILK" + red line + "Lactose free" on front white strip (u=0.160..0.258, v=0.615..0.790)
        white_col = np.array([0.92, 0.92, 0.90], dtype=np.float32)
        _fill_rect_smooth(bc, (0.160, 0.615, 0.258, 0.790), white_col, grain=fine_grain * 0.5, feather_px=4)
        # Add clean text-free minimal twin blue horizontal stripes on that white top panel
        _fill_rect_smooth(bc, (0.195, 0.625, 0.212, 0.778), (0.09, 0.26, 0.62), grain=fine_grain * 0.3, feather_px=2)
        _fill_rect_smooth(bc, (0.222, 0.625, 0.232, 0.778), (0.34, 0.58, 0.80), grain=fine_grain * 0.3, feather_px=2)

        # 2. Erase "Nutrition Facts" table (u=0.200..0.465, v=0.425..0.590) -> clean white carton
        _fill_rect_smooth(bc, (0.200, 0.425, 0.465, 0.590), white_col, grain=fine_grain * 0.5, feather_px=6)

        # 3. Erase barcode (u=0.675..0.750, v=0.455..0.562) -> clean white carton
        _fill_rect_smooth(bc, (0.675, 0.455, 0.750, 0.562), white_col, grain=fine_grain * 0.5, feather_px=6)

        # 4. Erase "Lorem ipsum..." text block on blue side panel (u=0.318..0.450, v=0.208..0.402)
        blue_sample = np.median(bc[int(0.24 * H):int(0.36 * H), int(0.50 * W):int(0.65 * W), :3].reshape(-1, 3), axis=0)
        _fill_rect_smooth(bc, (0.318, 0.208, 0.450, 0.402), blue_sample, grain=fine_grain * 0.5, feather_px=6)
        # Subtle clean pale-blue frame accent beside the cow photo (no text)
        _fill_rect_smooth(bc, (0.365, 0.235, 0.376, 0.372), (0.78, 0.86, 0.94), grain=fine_grain * 0.3, feather_px=2)

        # 5. Subtle handling wear / slightly yellowed carton corners & paperboard texture
        z_norm = pos_norm[:, :, 2]
        bottom_wear = np.clip((0.14 - z_norm) / 0.14, 0.0, 1.0) * valid.astype(np.float32) * (0.4 + 0.6 * noise_lo)
        bc[:, :, :3] = np.clip(bc[:, :, :3] * (1.0 - 0.10 * bottom_wear[:, :, None]) + np.array([0.04, 0.03, 0.01]) * bottom_wear[:, :, None], 0.0, 1.0)
        # Slightly tone down blinding 1.0 pure white to realistic waxed paperboard (~0.88-0.92)
        bc[:, :, :3] = np.clip(bc[:, :, :3] * (0.93 + 0.05 * (noise_hi[:, :, None] - 0.5)), 0.0, 0.94)

        # 6. Synthesize clean waxed-paperboard micro-grain & subtle gable fold normal map
        crease_h = noise_lo * 0.35 + noise_hi * 0.25
        nrm = _height_to_opengl_normal(crease_h, strength=0.65)
        # Semi-matte waxed paperboard roughness (0.48..0.60), slight scuffing near bottom
        rg = np.clip(0.50 + 0.10 * noise_lo + 0.12 * bottom_wear, 0.42, 0.78)
        mt[:] = 0.0

    # Gentle AO grounding in BaseColor
    bc[:, :, :3] = np.clip(bc[:, :, :3] * (0.90 + 0.10 * ao[:, :, None]), 0.0, 1.0)
    bc[:, :, 3] = 1.0

    orm = np.ones((H, W, 4), dtype=np.float32)
    orm[:, :, 0] = np.clip(ao, 0.30, 1.0)
    orm[:, :, 1] = np.clip(rg, 0.14, 0.95)
    orm[:, :, 2] = np.clip(mt, 0.0, 1.0)
    return bc, cg._renormalize_nrm(nrm), orm


# ============================================================ BUILD PIPELINE

def build_all(melee_dir: Path, food_dir: Path, only_set=None):
    CC0_ITEMS.mkdir(parents=True, exist_ok=True)
    built = 0
    for spec in ITEM_SPECS:
        iid = spec["id"]
        if only_set and iid not in only_set:
            continue
        sa = _style_a_metrics(iid)
        pack_dir = melee_dir if spec["kind"] == "melee" else food_dir
        obj, bmin, bmax = _load_and_align_mesh(spec, pack_dir, sa)

        pos_m, pos_norm, valid, ao_bake, overlap_ratio = _bake_3d_pos_and_ao(obj, bmin, bmax)

        if spec["kind"] == "melee":
            bc, nrm, orm = _process_melee_textures(spec, pack_dir, pos_m, pos_norm, valid, ao_bake, overlap_ratio, bmin, bmax)
            max_tris = MAX_TRIS_MELEE
        else:
            bc, nrm, orm = _process_food_textures(spec, pack_dir, pos_m, pos_norm, valid, ao_bake, overlap_ratio, bmin, bmax)
            max_tris = MAX_TRIS_FOOD

        mat = cg._make_pbr_material(f"cc0_{iid}", bc, nrm, orm)
        out_path = CC0_ITEMS / f"{iid}.glb"
        tris = cg._export_cc0_glb(obj, {}, mat, out_path, max_tris)
        sz = bmax - bmin
        long_cm = max(sz.x, sz.y, sz.z) * 100.0
        sa_cm = sa["longest_m"] * 100.0
        size_kb = out_path.stat().st_size / 1024.0
        print(f"[BUILD-ITEM] {iid:22s} ({spec['source_label']:16s}) | new={long_cm:6.2f}cm vs styleA={sa_cm:6.2f}cm "
              f"| tris={tris:4d} | uv_ovlp={overlap_ratio:.2f} | {size_kb:6.1f}KB")
        built += 1
    print(f"[BUILD-ITEM] Finished building {built} item GLBs.")


# ============================================================ STRICT VERIFICATION (19 ITEMS)

def verify_all(only_set=None):
    reports = {
        "items": [],
        "total_bytes": 0,
        "max_tris_melee": 0,
        "max_tris_food": 0,
    }
    for spec in ITEM_SPECS:
        iid = spec["id"]
        if only_set and iid not in only_set:
            continue
        path = CC0_ITEMS / f"{iid}.glb"
        if not path.is_file():
            raise RuntimeError(f"Missing GLB: {path}")

        info = cg._inspect_glb_binary(path)
        max_tris = MAX_TRIS_MELEE if spec["kind"] == "melee" else MAX_TRIS_FOOD
        if info["tris"] > max_tris:
            raise RuntimeError(f"{iid}: tris {info['tris']} > limit {max_tris}")

        # Verify occlusionTexture is also present in GLB material JSON
        raw = path.read_bytes()
        j_len = struct.unpack_from("<I", raw, 12)[0]
        j = json.loads(raw[20:20 + j_len].decode("utf-8"))
        m0 = j["materials"][0]
        if "occlusionTexture" not in m0:
            raise RuntimeError(f"{iid}: missing occlusionTexture (ORM R channel) in material")

        sa = _style_a_metrics(iid)
        sa_long_m = sa["longest_m"]

        # Re-import in Blender
        cg._clear_scene()
        bpy.ops.import_scene.gltf(filepath=str(path))
        meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
        empties = [o for o in bpy.context.scene.objects if o.type == "EMPTY"]
        if len(meshes) != 1:
            raise RuntimeError(f"{iid}: expected 1 mesh, got {len(meshes)}")
        if len(empties) != 0:
            raise RuntimeError(f"{iid}: expected 0 empties/sockets, got {len(empties)}")
        m = meshes[0]
        if len(m.data.materials) != 1:
            raise RuntimeError(f"{iid}: expected 1 material, got {len(m.data.materials)}")
        if len(m.data.color_attributes) != 0:
            raise RuntimeError(f"{iid}: forbidden vertex colors: {[c.name for c in m.data.color_attributes]}")

        mw = m.matrix_world
        pts = [mw @ v.co for v in m.data.vertices]
        # Convert Blender (x, y, z) -> glTF (x, z, -y)
        gpts = [Vector((p.x, p.z, -p.y)) for p in pts]
        gmin = Vector((min(p.x for p in gpts), min(p.y for p in gpts), min(p.z for p in gpts)))
        gmax = Vector((max(p.x for p in gpts), max(p.y for p in gpts), max(p.z for p in gpts)))
        gsz = gmax - gmin
        new_long_m = max(gsz.x, gsz.y, gsz.z)

        # Origin rules in glTF coordinates
        if spec["kind"] == "melee":
            if not (-0.020 <= gmin.y <= 0.020):
                raise RuntimeError(f"{iid}: melee glTF min_y={gmin.y:.4f}m outside [-0.02, +0.02]m")
            if gsz.y <= max(gsz.x, gsz.z):
                raise RuntimeError(f"{iid}: melee longest axis is not glTF +Y: sz={gsz}")
            reports["max_tris_melee"] = max(reports["max_tris_melee"], info["tris"])
        else:
            if abs(gmin.y) > 0.005:
                raise RuntimeError(f"{iid}: food glTF min_y={gmin.y:.4f}m outside 0±0.005m")
            if abs(gmin.x + gmax.x) > 0.005 or abs(gmin.z + gmax.z) > 0.005:
                raise RuntimeError(f"{iid}: food not centered in XZ: min={gmin} max={gmax}")
            reports["max_tris_food"] = max(reports["max_tris_food"], info["tris"])

        # Length ±15% vs Style A
        diff_frac = (new_long_m - sa_long_m) / sa_long_m
        if abs(diff_frac) > LENGTH_TOL_FRAC:
            raise RuntimeError(
                f"{iid}: longest {new_long_m*100:.2f}cm differs from Style A {sa_long_m*100:.2f}cm "
                f"by {diff_frac*100:+.1f}% (limit ±{LENGTH_TOL_FRAC*100:.0f}%)"
            )

        reports["items"].append({
            "id": iid,
            "kind": spec["kind"],
            "source": spec["source_label"],
            "new_long_cm": round(new_long_m * 100.0, 1),
            "style_a_long_cm": round(sa_long_m * 100.0, 1),
            "diff_pct": round(diff_frac * 100.0, 1),
            "gltf_size_cm": [round(gsz.x * 100.0, 1), round(gsz.y * 100.0, 1), round(gsz.z * 100.0, 1)],
            "gltf_min_y_mm": round(gmin.y * 1000.0, 2),
            "tris": info["tris"],
            "bytes": info["bytes"],
        })
        reports["total_bytes"] += info["bytes"]

    total_mb = reports["total_bytes"] / (1024.0 * 1024.0)
    print(f"[VERIFY-ITEM] PASSED {len(reports['items'])} GLBs | max_melee_tris={reports['max_tris_melee']} "
          f"| max_food_tris={reports['max_tris_food']} | total={total_mb:.2f} MB")
    return reports


# ============================================================ PREVIEW RENDERS (<= 1280px)

def _setup_item_scene(res_x: int, res_y: int, samples: int = 36):
    scene = cg._setup_preview_scene(res_x=res_x, res_y=res_y, samples=samples)
    scene.view_settings.exposure = 0.20
    # Warm-neutral light backdrop so metallic highlights and dark grips both read clearly
    bg = scene.world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.56, 0.58, 0.61, 1.0)
        bg.inputs["Strength"].default_value = 1.25
    return scene


def _import_glb_untouched(path: Path):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    added = [o for o in (set(bpy.context.scene.objects) - before) if o.type == "MESH"]
    obj = added[0]
    obj.rotation_mode = "XYZ"
    return obj


def _add_front_text(scene, text: str, x: float, z: float, size: float, mat, align="CENTER", y: float = -0.15):
    fd = bpy.data.curves.new(f"txt_{text[:12]}", type="FONT")
    fd.body = text
    fd.size = size
    fd.align_x = align
    fd.align_y = "CENTER"
    fo = bpy.data.objects.new(f"txt_{text[:12]}", fd)
    scene.collection.objects.link(fo)
    fo.location = (x, y, z)
    fo.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    fo.data.materials.append(mat)
    return fo


def _add_ruler_30cm(scene, cx: float, cz: float, ink, sub, y: float = 0.0, bar_h: float = 0.016, txt_sz: float = 0.022):
    """Add a horizontal 30cm ruler bar with 5cm alternating dark/light blocks along X."""
    dark_m = cg._make_flat_text_mat("RulerDark", (0.10, 0.11, 0.13, 1.0))
    light_m = cg._make_flat_text_mat("RulerLight", (0.90, 0.91, 0.92, 1.0))
    x_start = cx - 0.15
    for i in range(6):  # six 5cm blocks = 30cm exact
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x_start + (i + 0.5) * 0.05, y, cz))
        b = bpy.context.active_object
        b.scale = (0.05, max(0.010, bar_h * 0.75), bar_h)
        b.data.materials.append(dark_m if i % 2 == 0 else light_m)
    _add_front_text(scene, "0", x_start, cz - bar_h * 0.65 - txt_sz * 0.75, txt_sz, ink, align="CENTER", y=y - 0.05)
    _add_front_text(scene, "15cm", cx, cz - bar_h * 0.65 - txt_sz * 0.75, txt_sz, sub, align="CENTER", y=y - 0.05)
    _add_front_text(scene, "30cm SCALE BAR", cx, cz + bar_h * 0.65 + txt_sz * 0.85, txt_sz * 1.10, ink, align="CENTER", y=y - 0.05)
    _add_front_text(scene, "30", x_start + 0.30, cz - bar_h * 0.65 - txt_sz * 0.75, txt_sz, ink, align="CENTER", y=y - 0.05)


def _render_melee_lineup(title: str, ids: list, out_path: Path):
    """Render melee weapons side by side horizontally (standing upright, 1:1 true scale)
    with a 30cm reference ruler bar, <= 1280px wide."""
    scene = _setup_item_scene(res_x=1280, res_y=760, samples=32)
    ink = cg._make_flat_text_mat("Ink", (0.08, 0.09, 0.11, 1.0))
    sub = cg._make_flat_text_mat("Sub", (0.20, 0.23, 0.28, 1.0))

    objs = []
    max_h = 0.0
    for iid in ids:
        o = _import_glb_untouched(CC0_ITEMS / f"{iid}.glb")
        # Rotate slightly so 3D form & normal detail catch light while keeping +X edge clearly to the right!
        o.rotation_euler = (0.0, 0.0, math.radians(-14.0))
        bpy.context.view_layer.update()
        lo, hi = cg._world_bounds(o)
        max_h = max(max_h, hi.z - lo.z)
        objs.append((iid, o, lo, hi))

    # Lay out horizontally with comfortable true-scale spacing
    widths = [max((hi.x - lo.x), 0.12) for _, _, lo, hi in objs]
    gap = max(0.08, max_h * 0.10)
    total_w = sum(widths) + gap * (len(objs) - 1)
    cursor_x = -0.5 * total_w
    z_floor = -0.5 * max_h + 0.04

    # Ground reference baseline at Z = z_floor (butt origin line!)
    line_m = cg._make_flat_text_mat("BaseLine", (0.22, 0.25, 0.30, 1.0))
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.05, z_floor - 0.004))
    bl = bpy.context.active_object
    bl.scale = (total_w + 0.35, 0.005, 0.006)
    bl.data.materials.append(line_m)

    for (iid, o, lo, hi), w in zip(objs, widths):
        cx = cursor_x + 0.5 * w
        o.location = Vector((cx - 0.5 * (lo.x + hi.x), -0.5 * (lo.y + hi.y), z_floor - lo.z))
        short_lbl = iid.replace("melee_", "").replace("dev_melee_", "")
        len_cm = (hi.z - lo.z) * 100.0
        txt_sz = max(0.022, min(0.046, total_w * 0.021))
        _add_front_text(scene, short_lbl, cx, z_floor - txt_sz * 1.45, txt_sz, ink, align="CENTER", y=-0.12)
        _add_front_text(scene, f"{len_cm:.0f}cm", cx, z_floor - txt_sz * 2.75, txt_sz * 0.82, sub, align="CENTER", y=-0.12)
        cursor_x += w + gap

    # 30cm ruler bar placed cleanly below labels (always exactly 30cm wide!)
    txt_sz = max(0.022, min(0.046, total_w * 0.021))
    ruler_z = z_floor - txt_sz * 5.2
    _add_ruler_30cm(scene, 0.0, ruler_z, ink, sub, y=0.0,
                    bar_h=max(0.016, max_h * 0.018), txt_sz=max(0.022, txt_sz * 0.90))

    hdr_sz = max(0.032, min(0.068, total_w * 0.030))
    _add_front_text(scene, title, 0.0, z_floor + max_h + hdr_sz * 1.35, hdr_sz, ink, align="CENTER", y=-0.12)

    # Framing ortho camera from -Y looking +Y (screen right = +X, screen up = +Z)
    span_z = (z_floor + max_h + hdr_sz * 2.4) - (ruler_z - 0.06)
    span_x = max(total_w + 0.24, 0.80)
    aspect = 1280.0 / 760.0
    ortho = max(span_x, span_z * aspect) * 1.06
    mid_z = 0.5 * ((z_floor + max_h + hdr_sz * 2.2) + (ruler_z - 0.05))

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = ortho
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = (0.0, -3.5, mid_z)
    cg._point_at(cam, (0.0, 0.0, mid_z))
    scene.camera = cam

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def _render_food_sheet(out_path: Path):
    """Render all 4 food items (top row: front 3/4 view, bottom row: back 180-deg view
    to confirm zero text/logos anywhere) at 1:1 true scale with 30cm ruler bar."""
    food_ids = ["canned_beans", "canned_tuna", "coffee", "milk"]
    scene = _setup_item_scene(res_x=1280, res_y=760, samples=36)
    ink = cg._make_flat_text_mat("Ink", (0.08, 0.09, 0.11, 1.0))
    sub = cg._make_flat_text_mat("Sub", (0.20, 0.23, 0.28, 1.0))

    col_xs = [-0.27, -0.09, 0.09, 0.27]
    row_zs = [0.04, -0.23]
    row_yaws = [math.radians(-16.0), math.radians(164.0)]

    _add_front_text(scene, "CC0 FOOD & DRINKS (4) — DE-BRANDED FRONT & BACK (1:1 SCALE)",
                    0.0, 0.305, 0.024, ink, align="CENTER", y=-0.12)
    _add_front_text(scene, "FRONT VIEW", -0.37, 0.14, 0.016, sub, align="RIGHT", y=-0.12)
    _add_front_text(scene, "BACK VIEW", -0.37, -0.14, 0.016, sub, align="RIGHT", y=-0.12)

    row_tilts = [math.radians(10.0), math.radians(-10.0)]
    for r_idx, (rz, yaw, tilt) in enumerate(zip(row_zs, row_yaws, row_tilts)):
        for c_idx, iid in enumerate(food_ids):
            o = _import_glb_untouched(CC0_ITEMS / f"{iid}.glb")
            lo0, hi0 = cg._world_bounds(o)
            sz0 = hi0 - lo0
            long_cm = max(sz0.x, sz0.y, sz0.z) * 100.0
            o.rotation_euler = (tilt, 0.0, yaw)
            bpy.context.view_layer.update()
            lo, hi = cg._world_bounds(o)
            o.location = Vector((col_xs[c_idx] - 0.5 * (lo.x + hi.x), -0.5 * (lo.y + hi.y), rz - lo.z))
            if r_idx == 0:
                _add_front_text(scene, iid, col_xs[c_idx], rz - 0.026, 0.016, ink, align="CENTER", y=-0.12)
                _add_front_text(scene, f"{long_cm:.1f}cm", col_xs[c_idx], rz - 0.045, 0.013, sub, align="CENTER", y=-0.12)

    _add_ruler_30cm(scene, 0.0, -0.295, ink, sub, y=0.0)

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 1.15
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = (0.0, -2.2, 0.00)
    cg._point_at(cam, (0.0, 0.0, 0.00))
    scene.camera = cam

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def _render_style_a_vs_cc0(out_path: Path):
    """Side-by-side comparison of Style A (left) vs CC0 photo-textured (right) for 6 representative items."""
    pairs = [
        ("Fire Axe", "melee_fire_axe"),
        ("Hunting Knife", "melee_hunting_knife"),
        ("Wooden Bat", "melee_wooden_bat"),
        ("Nail Bat", "melee_nail_bat"),
        ("Canned Beans", "canned_beans"),
        ("Milk Carton", "milk"),
    ]
    scene = _setup_item_scene(res_x=1280, res_y=860, samples=34)
    ink = cg._make_flat_text_mat("Ink", (0.08, 0.09, 0.11, 1.0))
    sub = cg._make_flat_text_mat("Sub", (0.20, 0.23, 0.28, 1.0))

    _add_front_text(scene, "STYLE A (LEFT)  vs  CC0 PHOTO-TEXTURED PBR (RIGHT)",
                    0.0, 0.72, 0.042, ink, align="CENTER", y=-0.15)

    # 3 columns x 2 rows
    cols = [-0.66, 0.0, 0.66]
    rows = [0.34, -0.34]
    for idx, (label, iid) in enumerate(pairs):
        col = idx % 3
        row = idx // 3
        cx = cols[col]
        cz = rows[row]

        sa_obj = _import_glb_untouched(STYLE_A_ITEMS / f"{iid}.glb")
        cc_obj = _import_glb_untouched(CC0_ITEMS / f"{iid}.glb")

        # Normalize cell display scale equally for BOTH models in the pair so lengths stay 1:1 comparable!
        is_melee = SPEC_BY_ID[iid]["kind"] == "melee"
        for o in (sa_obj, cc_obj):
            if is_melee:
                o.rotation_euler = (0.0, 0.0, math.radians(-16.0))
            else:
                o.rotation_euler = (math.radians(12.0), 0.0, math.radians(-18.0))
        bpy.context.view_layer.update()
        lo1, hi1 = cg._world_bounds(sa_obj)
        lo2, hi2 = cg._world_bounds(cc_obj)
        max_h = max(hi1.z - lo1.z, hi2.z - lo2.z, 0.05)
        max_w = max(hi1.x - lo1.x, hi2.x - lo2.x, 0.05)
        sc = min(0.46 / max_h, 0.24 / max_w)

        for o, dx in ((sa_obj, -0.145), (cc_obj, +0.145)):
            o.scale = (sc, sc, sc)
            bpy.context.view_layer.update()
            lo, hi = cg._world_bounds(o)
            o.location = Vector((cx + dx - 0.5 * (lo.x + hi.x), -0.5 * (lo.y + hi.y), cz - 0.5 * (lo.z + hi.z) + 0.04))

        _add_front_text(scene, label, cx, cz - 0.24, 0.028, ink, align="CENTER", y=-0.15)
        _add_front_text(scene, "Style A          |          CC0", cx, cz - 0.285, 0.020, sub, align="CENTER", y=-0.15)

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 2.15
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = (0.0, -3.5, 0.04)
    cg._point_at(cam, (0.0, 0.0, 0.04))
    scene.camera = cam

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def _render_hand_closeup(out_path: Path):
    """Perspective close-up at hand-held viewing distance (~0.65m) inspecting edge polish,
    grip tape, wood grain, rust/scuff wear, and de-branded food labels."""
    scene = _setup_item_scene(res_x=1280, res_y=840, samples=44)
    ink = cg._make_flat_text_mat("Ink", (0.08, 0.09, 0.11, 1.0))

    # Place 5 hero items on a clean tabletop/display plane at real 1:1 scale viewed from ~0.65m!
    # Floor table mat
    tbl_m = bpy.data.materials.new("Table")
    tbl_m.use_nodes = True
    bsdf = tbl_m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.28, 0.30, 0.33, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.85
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, -0.015))
    tbl = bpy.context.active_object
    tbl.scale = (2.2, 1.4, 0.03)
    tbl.data.materials.append(tbl_m)

    # 1. Hunting knife lying flat on foreground left (blade edge facing viewer, showing honed steel + grip)
    knife = _import_glb_untouched(CC0_ITEMS / "melee_hunting_knife.glb")
    knife.rotation_euler = (math.radians(90.0), math.radians(4.0), math.radians(-58.0))
    bpy.context.view_layer.update()
    lo, hi = cg._world_bounds(knife)
    knife.location = Vector((-0.14 - 0.5 * (lo.x + hi.x), -0.09 - 0.5 * (lo.y + hi.y), -lo.z + 0.001))

    # 2. Hatchet lying diagonally center-left (forged head, honed edge, wrapped wood handle)
    axe = _import_glb_untouched(CC0_ITEMS / "melee_hatchet.glb")
    axe.rotation_euler = (math.radians(90.0), math.radians(0.0), math.radians(-128.0))
    bpy.context.view_layer.update()
    lo, hi = cg._world_bounds(axe)
    axe.location = Vector((-0.07 - 0.5 * (lo.x + hi.x), 0.07 - 0.5 * (lo.y + hi.y), -lo.z + 0.001))

    # 3. Rusty pipe with wrapped grip tape lying angled in back
    pipe = _import_glb_untouched(CC0_ITEMS / "dev_melee_pipe.glb")
    pipe.rotation_euler = (math.radians(90.0), math.radians(0.0), math.radians(-80.0))
    bpy.context.view_layer.update()
    lo, hi = cg._world_bounds(pipe)
    pipe.location = Vector((-0.04 - 0.5 * (lo.x + hi.x), 0.20 - 0.5 * (lo.y + hi.y), -lo.z + 0.001))

    # 4. Canned beans standing right-center
    beans = _import_glb_untouched(CC0_ITEMS / "canned_beans.glb")
    beans.rotation_euler = (0.0, 0.0, math.radians(-16.0))
    bpy.context.view_layer.update()
    lo, hi = cg._world_bounds(beans)
    beans.location = Vector((0.12, 0.02, -lo.z + 0.001))

    # 5. Coffee cup standing right back
    cup = _import_glb_untouched(CC0_ITEMS / "coffee.glb")
    cup.rotation_euler = (0.0, 0.0, math.radians(15.0))
    bpy.context.view_layer.update()
    lo, hi = cg._world_bounds(cup)
    cup.location = Vector((0.23, 0.07, -lo.z + 0.001))

    # 6. Canned tuna in foreground right
    tuna = _import_glb_untouched(CC0_ITEMS / "canned_tuna.glb")
    tuna.rotation_euler = (0.0, 0.0, math.radians(-12.0))
    bpy.context.view_layer.update()
    lo, hi = cg._world_bounds(tuna)
    tuna.location = Vector((0.06, -0.10, -lo.z + 0.001))

    # Perspective camera at real hand-held inspection distance (~0.58m from center)
    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "PERSP"
    cam_d.lens = 42.0
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = (0.02, -0.48, 0.36)
    cg._point_at(cam, (0.02, 0.02, 0.025))
    scene.camera = cam

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def render_all_previews():
    SAMPLES_DIR.mkdir(parents=True, exist_ok=True)
    (SAMPLES_DIR / ".gdignore").write_text("", encoding="utf-8")

    short_mid = [
        "melee_hunting_knife",
        "melee_kitchen_knife",
        "melee_hammer",
        "melee_hatchet",
        "melee_machete",
        "melee_baton",
        "dev_melee_pipe",
        "melee_crowbar",
    ]
    long_melee = [
        "melee_wooden_bat",
        "melee_nail_bat",
        "melee_fire_axe",
        "melee_sledgehammer",
        "melee_katana",
        "melee_shovel",
        "melee_spear",
    ]

    _render_melee_lineup("CC0 MELEE WEAPONS — SHORT & MEDIUM (8) — 1:1 SCALE",
                         short_mid, SAMPLES_DIR / "01_melee_short_mid.png")
    print("[RENDER-ITEM] 01_melee_short_mid.png")

    _render_melee_lineup("CC0 MELEE WEAPONS — LONG & TWO-HANDED (7) — 1:1 SCALE",
                         long_melee, SAMPLES_DIR / "02_melee_long.png")
    print("[RENDER-ITEM] 02_melee_long.png")

    _render_food_sheet(SAMPLES_DIR / "03_food.png")
    print("[RENDER-ITEM] 03_food.png")

    _render_style_a_vs_cc0(SAMPLES_DIR / "04_style_a_vs_cc0.png")
    print("[RENDER-ITEM] 04_style_a_vs_cc0.png")

    _render_hand_closeup(SAMPLES_DIR / "05_hand_closeup.png")
    print("[RENDER-ITEM] 05_hand_closeup.png")


# ============================================================ CLI ENTRYPOINT

def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source_dir", nargs="?", default="",
                        help="Parent folder containing both CC0 melee & food packs (read-only)")
    parser.add_argument("--melee-dir", type=str, default="", help="Path to MeleeWeaponsPack#1")
    parser.add_argument("--food-dir", type=str, default="", help="Path to Food&DrinksPack")
    parser.add_argument("--only", type=str, default="")
    parser.add_argument("--skip-renders", action="store_true")
    parser.add_argument("--renders-only", action="store_true")
    parser.add_argument("--verify-only", action="store_true")
    parser.add_argument("--dump-json", type=str, default="")
    args = parser.parse_args(argv)
    only_set = set(x.strip() for x in args.only.split(",") if x.strip()) if args.only else None

    if not args.verify_only and not args.renders_only:
        if not args.source_dir and (not args.melee_dir or not args.food_dir):
            raise SystemExit("ERROR: pass <downloads>/3dmodelscc0 (or both --melee-dir and --food-dir) after `--`")
        melee_dir, food_dir = _resolve_pack_dirs(args.source_dir, args.melee_dir, args.food_dir)
        build_all(melee_dir, food_dir, only_set=only_set)

    reports = verify_all(only_set=only_set)
    if args.dump_json:
        Path(args.dump_json).write_text(json.dumps(reports, indent=2, ensure_ascii=False), encoding="utf-8")

    if (not args.skip_renders and not args.verify_only and not only_set) or args.renders_only:
        render_all_previews()


if __name__ == "__main__":
    main()
