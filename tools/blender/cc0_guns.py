"""Build, verify, and preview-render all 48 F-17 CC0 photo-textured firearms (35) and
attachments (13) for LAST HAVEN (Round 5).

Run from the repository root with Blender 5.3:
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 --python tools/blender/cc0_guns.py -- "<source_pack_dir>"

Example:
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 --python tools/blender/cc0_guns.py -- "<downloads>/3dmodelscc0/free-cc0-guns-explosives-pack/x"

Optional arguments after `-- <source_dir>`:
  --only id1,id2       Build and verify only selected IDs (skips full preview set)
  --skip-renders       Skip rendering PNG preview sheets
  --renders-only       Render preview sheets from existing CC0 GLBs
  --verify-only        Verify existing 48 CC0 GLBs without rebuilding
  --dump-json <path>   Save verification metrics JSON

Outputs:
  * assets/models/realpilot/cc0/items/<ID>.glb (48 single-mesh, single-material GLBs;
    3 embedded 1024x1024 JPEG textures: baseColor, OpenGL normal, ORM [R=AO, G=Roughness, B=Metallic];
    zero vertex colors; guns carry child `socket_*` Empties matching Round 1 slots)
  * art/samples/guns/cc0_*.png (13 preview sheets re-imported directly from exported GLBs
    with untouched glTF PBR materials)
"""

import argparse
import json
import math
import os
import struct
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import realpilot_guns_rp as rp  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
STYLE_A_ITEMS = ROOT / "assets" / "models" / "style_a" / "items"
RP_ITEMS = ROOT / "assets" / "models" / "realpilot" / "env" / "items"
CC0_DIR = ROOT / "assets" / "models" / "realpilot" / "cc0"
CC0_ITEMS = CC0_DIR / "items"
SAMPLES_DIR = ROOT / "art" / "samples" / "guns"

TEX_SIZE = 1024
MAX_TRIS_GUN = 12000
MAX_TRIS_ATT = 6000
ATT_BOUNDS_TOL_M = 0.030  # +/- 3 cm vs Style A

SLOT_TO_SOCKET = rp.SLOT_TO_SOCKET

# ============================================================ SOURCE PACK REGISTRY

PACK_SPECS = {
    "ak47": {
        "folder": "AK-47", "fbx": "AK47.fbx", "prefix": "AK47",
        "normal_file": "AK47_Normal_DirectX.png", "is_directx": True,
        "rot_x": 0.0, "rot_z": 0.0,
        "patches": {
            "wood":   (0.03, 0.75, 0.20, 0.95),
            "metal":  (0.62, 0.36, 0.72, 0.47),
            "dark":   (0.19, 0.365, 0.30, 0.388),
            "bright": (0.845, 0.765, 0.885, 0.795),
        },
    },
    "m4a1": {
        "folder": "M4A1", "fbx": "M4A1.fbx", "prefix": "M4A1",
        "normal_file": "M4A1_Normal.png", "is_directx": True,
        "rot_x": 0.0, "rot_z": 0.0,
        "patches": {
            "metal":  (0.21, 0.41, 0.35, 0.55),
            "dark":   (0.51, 0.11, 0.71, 0.23),
            "bright": (0.79, 0.015, 0.87, 0.075),
            "wood":   (0.51, 0.11, 0.71, 0.23),
        },
    },
    "sniper": {
        "folder": "Sniper", "fbx": "Sniper.fbx", "prefix": "Sniper",
        "normal_file": "Sniper_Normal.png", "is_directx": True,
        "rot_x": -10.641, "rot_z": 0.0,
        "patches": {
            "metal":  (0.46, 0.46, 0.64, 0.64),
            "olive":  (0.52, 0.15, 0.78, 0.27),
            "wood":   (0.52, 0.15, 0.78, 0.27),
            "dark":   (0.05, 0.62, 0.17, 0.76),
            "bright": (0.045, 0.045, 0.115, 0.115),
        },
    },
    "shotgun": {
        "folder": "Shotgun", "fbx": "Shotgun.fbx", "prefix": "Shotgun",
        "normal_file": "Shotgun_Normal_DirectX.png", "is_directx": True,
        "rot_x": 0.0, "rot_z": 0.0,
        "patches": {
            "wood":   (0.03, 0.39, 0.30, 0.68),
            "metal":  (0.43, 0.62, 0.55, 0.84),
            "dark":   (0.592, 0.39, 0.608, 0.49),
            "bright": (0.025, 0.025, 0.095, 0.115),
        },
    },
    "luger": {
        "folder": "Luger", "fbx": "Luger.fbx", "prefix": "Luger",
        "normal_file": "Luger_Normal_DirectX.png", "is_directx": True,
        "rot_x": 0.0, "rot_z": 180.0,
        "patches": {
            "metal":  (0.41, 0.36, 0.61, 0.51),
            "dark":   (0.03, 0.56, 0.15, 0.69),
            "wood":   (0.29, 0.69, 0.41, 0.89),
            "bright": (0.41, 0.36, 0.61, 0.51),
        },
    },
    "makarov": {
        "folder": "Pistol_MK", "fbx": "Makarov.fbx", "prefix": "Makarov",
        "normal_file": "Makarov_Normal.png", "is_directx": False,
        "rot_x": 0.0, "rot_z": 0.0,
        "patches": {
            "metal":  (0.43, 0.43, 0.53, 0.55),
            "dark":   (0.11, 0.69, 0.19, 0.79),
            "wood":   (0.33, 0.76, 0.41, 0.83),
            "bright": (0.43, 0.43, 0.53, 0.55),
        },
    },
    "grease": {
        "folder": "GreaseGun", "fbx": "Grease_Gun.fbx", "prefix": "Grease_Gun",
        "normal_file": "Grease_Gun_Normal_DirectX.png", "is_directx": True,
        "rot_x": 0.0, "rot_z": 0.0,
        "patches": {
            "metal":  (0.37, 0.47, 0.49, 0.65),
            "dark":   (0.06, 0.46, 0.21, 0.59),
            "bright": (0.685, 0.61, 0.725, 0.73),
            "wood":   (0.06, 0.46, 0.21, 0.59),
        },
    },
    "suomi": {
        "folder": "Suomi_KP", "fbx": "Suomi_KP.fbx", "prefix": "Suomi_KP",
        "normal_file": "Suomi_KP_Normal.png", "is_directx": False,
        "rot_x": 0.0, "rot_z": 0.0,
        "patches": {
            "wood":   (0.05, 0.73, 0.41, 0.87),
            "metal":  (0.25, 0.59, 0.43, 0.65),
            "dark":   (0.19, 0.46, 0.27, 0.54),
            "bright": (0.25, 0.59, 0.43, 0.65),
        },
    },
}

# ============================================================ IMAGE / TEXTURE BANK

def _resolve_guns_dir(source_dir: str) -> Path:
    p = Path(source_dir)
    if (p / "AK-47").is_dir():
        return p
    sub = p / "Guns&Explosives"
    if (sub / "AK-47").is_dir():
        return sub
    raise FileNotFoundError(f"Could not find Guns&Explosives pack inside: {source_dir}")


def _load_png_np(path: Path) -> np.ndarray:
    img = bpy.data.images.load(str(path), check_existing=False)
    w, h = img.size
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    return buf.reshape((h, w, 4))


def _downsample_2x(arr: np.ndarray) -> np.ndarray:
    h, w, c = arr.shape
    if h == TEX_SIZE and w == TEX_SIZE:
        return arr.copy()
    if h == TEX_SIZE * 2 and w == TEX_SIZE * 2:
        return 0.25 * (arr[0::2, 0::2] + arr[0::2, 1::2] + arr[1::2, 0::2] + arr[1::2, 1::2])
    ys = np.linspace(0, h - 1, TEX_SIZE).astype(np.int32)
    xs = np.linspace(0, w - 1, TEX_SIZE).astype(np.int32)
    return arr[np.ix_(ys, xs)].copy()


def _box_blur_1ch(img: np.ndarray, radius: int = 3) -> np.ndarray:
    pad = np.pad(img, radius, mode="edge")
    acc = np.zeros_like(img, dtype=np.float32)
    cnt = 0
    for dy in range(-radius, radius + 1, max(1, radius // 2)):
        for dx in range(-radius, radius + 1, max(1, radius // 2)):
            acc += pad[radius + dy:radius + dy + img.shape[0],
                       radius + dx:radius + dx + img.shape[1]]
            cnt += 1
    return acc / float(cnt)


def _erase_rect(bc, nrm, rg, mt, u0, v0, u1, v1):
    """Erase engraved text/markings in UV box [u0..u1, v0..v1] (v=0 bottom)."""
    h, w, _ = bc.shape
    x0, x1 = max(0, int(u0 * w)), min(w, int(u1 * w))
    y0, y1 = max(0, int(v0 * h)), min(h, int(v1 * h))
    # Flat tangent normal
    nrm[y0:y1, x0:x1, 0] = 0.5
    nrm[y0:y1, x0:x1, 1] = 0.5
    nrm[y0:y1, x0:x1, 2] = 1.0
    # Median surrounding ring for BC/R/M
    pad = max(8, (x1 - x0) // 6)
    rx0, rx1 = max(0, x0 - pad), min(w, x1 + pad)
    ry0, ry1 = max(0, y0 - pad), min(h, y1 + pad)
    for arr in (bc, rg, mt):
        border = np.concatenate([
            arr[ry0:y0, rx0:rx1, :3].reshape(-1, 3),
            arr[y1:ry1, rx0:rx1, :3].reshape(-1, 3),
            arr[y0:y1, rx0:x0, :3].reshape(-1, 3),
            arr[y0:y1, x1:rx1, :3].reshape(-1, 3),
        ], axis=0)
        if len(border) > 0:
            med = np.median(border, axis=0)
            arr[y0:y1, x0:x1, :3] = med


def _clone_disk(arr, cx_u, cy_v, src_u, src_v, rad_u):
    """Clone circular patch from (src_u, src_v) onto (cx_u, cy_v) with smooth feather."""
    h, w, _ = arr.shape
    cx, cy = int(cx_u * w), int(cy_v * h)
    sx, sy = int(src_u * w), int(src_v * h)
    r = int(rad_u * w)
    yy, xx = np.ogrid[-r:r + 1, -r:r + 1]
    dist = np.sqrt(xx * xx + yy * yy) / float(max(1, r))
    alpha = np.clip((1.0 - dist) * 4.5, 0.0, 1.0)[..., None]
    dy0, dy1 = cy - r, cy + r + 1
    dx0, dx1 = cx - r, cx + r + 1
    sy0, sy1 = sy - r, sy + r + 1
    sx0, sx1 = sx - r, sx + r + 1
    if dy0 >= 0 and dy1 <= h and dx0 >= 0 and dx1 <= w and sy0 >= 0 and sy1 <= h and sx0 >= 0 and sx1 <= w:
        arr[dy0:dy1, dx0:dx1, :3] = (
            arr[dy0:dy1, dx0:dx1, :3] * (1.0 - alpha) +
            arr[sy0:sy1, sx0:sx1, :3] * alpha
        )


def _renormalize_nrm(nrm: np.ndarray) -> np.ndarray:
    nx = nrm[:, :, 0] * 2.0 - 1.0
    ny = nrm[:, :, 1] * 2.0 - 1.0
    nz = np.maximum(0.05, nrm[:, :, 2] * 2.0 - 1.0)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    out = np.empty_like(nrm)
    out[:, :, 0] = np.clip(nx * inv * 0.5 + 0.5, 0.0, 1.0)
    out[:, :, 1] = np.clip(ny * inv * 0.5 + 0.5, 0.0, 1.0)
    out[:, :, 2] = np.clip(nz * inv * 0.5 + 0.5, 0.0, 1.0)
    out[:, :, 3] = 1.0
    return out


class CC0TextureBank:
    """Loads, sanitizes (erases markings + converts DirectX->OpenGL), downsamples to 1K,
    and caches all 8 CC0 pack PBR texture sets in memory."""

    def __init__(self, source_dir: str):
        self.guns_dir = _resolve_guns_dir(source_dir)
        self._cache = {}
        self._tile_cache = {}

    def get(self, pack_key: str):
        if pack_key in self._cache:
            return self._cache[pack_key]
        ps = PACK_SPECS[pack_key]
        fdir = self.guns_dir / ps["folder"]
        pfx = ps["prefix"]

        bc2k = _load_png_np(fdir / f"{pfx}_Base_Color.png")
        nrm2k = _load_png_np(fdir / ps["normal_file"])
        rg2k = _load_png_np(fdir / f"{pfx}_Roughness.png")
        mt2k = _load_png_np(fdir / f"{pfx}_Metallic.png")
        hg2k = _load_png_np(fdir / f"{pfx}_Height.png")

        # 1. Erase real-world markings / logos / emblems BEFORE downsampling
        if pack_key == "ak47":
            # Cyrillic selector letters (EA / AB) on right receiver wall
            _erase_rect(bc2k, nrm2k, rg2k, mt2k, 0.242, 0.730, 0.282, 0.768)
        elif pack_key == "m4a1":
            # "SAFE" and fire-selector markings on receiver
            _erase_rect(bc2k, nrm2k, rg2k, mt2k, 0.424, 0.606, 0.510, 0.644)
        elif pack_key == "makarov":
            # Two embossed star-in-circle medallions on grip panels -> clone clean checkering
            _clone_disk(nrm2k, 0.362, 0.878, 0.354, 0.834, 0.019)
            _clone_disk(nrm2k, 0.378, 0.676, 0.370, 0.720, 0.019)
            _clone_disk(bc2k,  0.362, 0.878, 0.354, 0.834, 0.019)
            _clone_disk(bc2k,  0.378, 0.676, 0.370, 0.720, 0.019)
            _clone_disk(rg2k,  0.362, 0.878, 0.354, 0.834, 0.019)
            _clone_disk(rg2k,  0.378, 0.676, 0.370, 0.720, 0.019)
            # Also fix Makarov metallic on brown bakelite grip if needed
        elif pack_key == "luger":
            # Raw Luger_Metallic marks the brown wood grip as M=1.0; fix wood grip to non-metal
            wood_mask = (bc2k[:, :, 0] > bc2k[:, :, 1] * 1.18) & (bc2k[:, :, 0] > 0.22)
            mt2k[wood_mask, :3] = 0.0
            rg2k[wood_mask, :3] = np.maximum(rg2k[wood_mask, :3], 0.56)

        # 2. Convert DirectX normal -> OpenGL normal (flip green channel)
        if ps["is_directx"]:
            nrm2k[:, :, 1] = 1.0 - nrm2k[:, :, 1]

        # 3. Downsample 2K -> 1K with crisp 2x2 box filter
        bc = _downsample_2x(bc2k)
        nrm = _renormalize_nrm(_downsample_2x(nrm2k))
        rg = _downsample_2x(rg2k)[:, :, 0]
        mt = _downsample_2x(mt2k)[:, :, 0]
        hg = _downsample_2x(hg2k)[:, :, 0]

        # 4. Derive subtle micro-cavity AO from Height map for ORM Red channel
        hg_blur = _box_blur_1ch(hg, radius=4)
        cavity = np.clip(0.92 + (hg - hg_blur) * 1.4, 0.58, 1.0)
        ao = np.clip(cavity * (0.90 + 0.10 * hg), 0.55, 1.0)

        # 5. Polish raw overly-glossy wood roughness (Shotgun/AK47 raw wood is 0.25 -> oiled 0.48)
        wood_m = self._detect_wood_mask(bc, mt)
        if wood_m.any():
            rg = np.where(wood_m, np.clip(rg * 0.65 + 0.32, 0.42, 0.74), rg)

        entry = {"bc": bc, "nrm": nrm, "rg": rg, "mt": mt, "ao": ao}
        self._cache[pack_key] = entry
        return entry

    @staticmethod
    def _detect_wood_mask(bc: np.ndarray, mt: np.ndarray) -> np.ndarray:
        r, g, b = bc[:, :, 0], bc[:, :, 1], bc[:, :, 2]
        return (mt < 0.35) & (r > g * 1.14) & (r > b * 1.35) & (r > 0.08)

    @staticmethod
    def _detect_olive_mask(bc: np.ndarray, mt: np.ndarray) -> np.ndarray:
        r, g, b = bc[:, :, 0], bc[:, :, 1], bc[:, :, 2]
        return (mt < 0.35) & (g > b * 1.22) & (r > b * 1.15) & (g >= r * 0.92)

    def get_tiled_patch(self, pack_key: str, patch_name: str):
        """Crop a clean material patch and mirror-tile it to 1024x1024 for seamless texture swapping."""
        key = (pack_key, patch_name)
        if key in self._tile_cache:
            return self._tile_cache[key]
        tex = self.get(pack_key)
        u0, v0, u1, v1 = PACK_SPECS[pack_key]["patches"][patch_name]
        x0, x1 = int(u0 * TEX_SIZE), int(u1 * TEX_SIZE)
        y0, y1 = int(v0 * TEX_SIZE), int(v1 * TEX_SIZE)

        def tile_mirror(arr):
            patch = arr[y0:y1, x0:x1]
            # Mirror in X and Y so tiling has zero seam!
            mh = np.concatenate([patch, patch[:, ::-1]], axis=1)
            m2 = np.concatenate([mh, mh[::-1, :]], axis=0)
            ph, pw = m2.shape[:2]
            ry = (TEX_SIZE + ph - 1) // ph
            rx = (TEX_SIZE + pw - 1) // pw
            if m2.ndim == 3:
                tiled = np.tile(m2, (ry, rx, 1))[:TEX_SIZE, :TEX_SIZE, :].copy()
            else:
                tiled = np.tile(m2, (ry, rx))[:TEX_SIZE, :TEX_SIZE].copy()
            return tiled

        res = {
            "bc": tile_mirror(tex["bc"]),
            "nrm": tile_mirror(tex["nrm"]),
            "rg": tile_mirror(tex["rg"]),
            "mt": tile_mirror(tex["mt"]),
            "ao": tile_mirror(tex["ao"]),
        }
        self._tile_cache[key] = res
        return res

    def make_variant_textures(self, pack_key: str, style: dict):
        """Produce a 1024x1024 (bc, nrm, orm) set with material-aware finish grading."""
        src = self.get(pack_key)
        bc = src["bc"].copy()
        nrm = src["nrm"].copy()
        rg = src["rg"].copy()
        mt = src["mt"].copy()
        ao = src["ao"].copy()

        wood_mask = self._detect_wood_mask(bc, mt)
        olive_mask = self._detect_olive_mask(bc, mt)
        metal_mask = mt >= 0.35
        nonmetal_dark = (~metal_mask) & (~wood_mask) & (~olive_mask)

        # Sniper stock wood transplant (replaces solid olive stock with real Shotgun photo wood!)
        stock_mode = style.get("stock_mode", "keep")
        target_furniture = olive_mask if pack_key == "sniper" else wood_mask

        if stock_mode in ("walnut_transplant", "walnut_red_transplant", "birch_transplant"):
            wd = self.get_tiled_patch("shotgun", "wood")
            wbc = wd["bc"][:, :, :3].copy()
            if stock_mode == "walnut_transplant":
                wbc *= np.array([0.82, 0.72, 0.62], dtype=np.float32)
            elif stock_mode == "walnut_red_transplant":
                wbc *= np.array([0.96, 0.68, 0.50], dtype=np.float32)
            elif stock_mode == "birch_transplant":
                wbc *= np.array([1.25, 1.15, 0.92], dtype=np.float32)
            m = target_furniture
            bc[m, :3] = np.clip(wbc[m], 0.0, 1.0)
            # Keep original stippling normal on sniper, blend wood micro-grain subtly
            rg[m] = np.clip(wd["rg"][m] * 0.85 + 0.08, 0.44, 0.72)
            mt[m] = 0.0
        elif stock_mode == "walnut_dark":
            m = target_furniture
            bc[m, :3] = np.clip(bc[m, :3] * np.array([0.66, 0.56, 0.48], dtype=np.float32), 0.0, 1.0)
            rg[m] = np.clip(rg[m] + 0.06, 0.44, 0.75)
        elif stock_mode == "walnut_red":
            m = target_furniture
            bc[m, :3] = np.clip(bc[m, :3] * np.array([1.05, 0.68, 0.52], dtype=np.float32), 0.0, 1.0)
            rg[m] = np.clip(rg[m], 0.42, 0.68)
        elif stock_mode == "wood_warm":
            m = target_furniture
            bc[m, :3] = np.clip(bc[m, :3] * np.array([1.22, 1.10, 0.88], dtype=np.float32), 0.0, 1.0)
            rg[m] = np.clip(rg[m] - 0.03, 0.40, 0.65)
        elif stock_mode == "black_polymer":
            m = target_furniture
            lum = 0.299 * bc[m, 0] + 0.587 * bc[m, 1] + 0.114 * bc[m, 2]
            v = np.clip(0.055 + (lum - lum.mean() if lum.size else 0.0) * 0.22, 0.035, 0.11)
            bc[m, 0] = v * 0.98
            bc[m, 1] = v * 1.00
            bc[m, 2] = v * 1.05
            rg[m] = 0.76
            mt[m] = 0.0
        elif stock_mode == "od_polymer":
            m = target_furniture
            lum = 0.299 * bc[m, 0] + 0.587 * bc[m, 1] + 0.114 * bc[m, 2]
            scale = np.clip(0.85 + (lum - (lum.mean() if lum.size else 0.2)) * 1.1, 0.65, 1.15)
            bc[m, 0] = np.clip(0.16 * scale, 0.0, 1.0)
            bc[m, 1] = np.clip(0.20 * scale, 0.0, 1.0)
            bc[m, 2] = np.clip(0.13 * scale, 0.0, 1.0)
            rg[m] = 0.72
            mt[m] = 0.0
        elif stock_mode == "fde_polymer":
            m = target_furniture
            lum = 0.299 * bc[m, 0] + 0.587 * bc[m, 1] + 0.114 * bc[m, 2]
            scale = np.clip(0.88 + (lum - (lum.mean() if lum.size else 0.2)) * 1.0, 0.68, 1.18)
            bc[m, 0] = np.clip(0.42 * scale, 0.0, 1.0)
            bc[m, 1] = np.clip(0.35 * scale, 0.0, 1.0)
            bc[m, 2] = np.clip(0.24 * scale, 0.0, 1.0)
            rg[m] = 0.72
            mt[m] = 0.0
        elif stock_mode == "grey_polymer":
            m = target_furniture
            lum = 0.299 * bc[m, 0] + 0.587 * bc[m, 1] + 0.114 * bc[m, 2]
            scale = np.clip(0.85 + (lum - (lum.mean() if lum.size else 0.2)) * 0.8, 0.65, 1.15)
            bc[m, 0] = np.clip(0.18 * scale, 0.0, 1.0)
            bc[m, 1] = np.clip(0.19 * scale, 0.0, 1.0)
            bc[m, 2] = np.clip(0.21 * scale, 0.0, 1.0)
            rg[m] = 0.74
            mt[m] = 0.0

        # Non-metal polymer (e.g., M4A1 stock/grip/mag) tinting
        poly_mode = style.get("poly_mode", "keep")
        if poly_mode == "fde" and nonmetal_dark.any():
            m = nonmetal_dark
            lum = 0.299 * bc[m, 0] + 0.587 * bc[m, 1] + 0.114 * bc[m, 2]
            scale = np.clip(0.85 + (lum - (lum.mean() if lum.size else 0.1)) * 1.4, 0.60, 1.25)
            bc[m, 0] = np.clip(0.44 * scale, 0.0, 1.0)
            bc[m, 1] = np.clip(0.37 * scale, 0.0, 1.0)
            bc[m, 2] = np.clip(0.26 * scale, 0.0, 1.0)
            rg[m] = np.clip(rg[m], 0.65, 0.85)
        elif poly_mode == "od" and nonmetal_dark.any():
            m = nonmetal_dark
            lum = 0.299 * bc[m, 0] + 0.587 * bc[m, 1] + 0.114 * bc[m, 2]
            scale = np.clip(0.85 + (lum - (lum.mean() if lum.size else 0.1)) * 1.4, 0.60, 1.25)
            bc[m, 0] = np.clip(0.17 * scale, 0.0, 1.0)
            bc[m, 1] = np.clip(0.21 * scale, 0.0, 1.0)
            bc[m, 2] = np.clip(0.14 * scale, 0.0, 1.0)
            rg[m] = np.clip(rg[m], 0.65, 0.85)
        elif poly_mode == "black_matte" and nonmetal_dark.any():
            m = nonmetal_dark
            bc[m, :3] = np.clip(bc[m, :3] * 0.68, 0.03, 0.14)
            rg[m] = np.clip(rg[m] + 0.12, 0.72, 0.90)

        # Metal finish grading
        metal_mode = style.get("metal_mode", "keep")
        if metal_mode == "blued":
            m = metal_mask
            bc[m, :3] = np.clip(bc[m, :3] * np.array([0.82, 0.86, 0.98], dtype=np.float32), 0.0, 1.0)
            rg[m] = np.clip(rg[m] * 0.88, 0.28, 0.58)
        elif metal_mode == "black_tactical":
            m = metal_mask
            bc[m, :3] = np.clip(bc[m, :3] * np.array([0.66, 0.67, 0.70], dtype=np.float32), 0.0, 1.0)
            rg[m] = np.clip(rg[m] * 1.08 + 0.05, 0.36, 0.72)
        elif metal_mode == "parkerized":
            m = metal_mask
            bc[m, :3] = np.clip(bc[m, :3] * np.array([1.06, 1.08, 1.04], dtype=np.float32), 0.0, 1.0)
            rg[m] = np.clip(rg[m] * 1.05 + 0.04, 0.42, 0.72)
        elif metal_mode == "stainless":
            m = metal_mask
            bc[m, :3] = np.clip(bc[m, :3] * np.array([2.05, 2.08, 2.15], dtype=np.float32) + 0.14, 0.0, 0.86)
            rg[m] = np.clip(rg[m] * 0.68, 0.22, 0.44)
            mt[m] = np.maximum(mt[m], 0.92)
        elif metal_mode == "fde_cerakote":
            m = metal_mask
            lum = 0.299 * bc[m, 0] + 0.587 * bc[m, 1] + 0.114 * bc[m, 2]
            scale = np.clip(lum * 3.4, 0.55, 1.25)
            bc[m, 0] = np.clip(0.46 * scale, 0.0, 1.0)
            bc[m, 1] = np.clip(0.39 * scale, 0.0, 1.0)
            bc[m, 2] = np.clip(0.28 * scale, 0.0, 1.0)
            rg[m] = np.clip(rg[m] * 1.05 + 0.06, 0.45, 0.72)
            mt[m] = np.minimum(mt[m], 0.45)
        elif metal_mode == "od_cerakote":
            m = metal_mask
            lum = 0.299 * bc[m, 0] + 0.587 * bc[m, 1] + 0.114 * bc[m, 2]
            scale = np.clip(lum * 3.2, 0.55, 1.20)
            bc[m, 0] = np.clip(0.20 * scale, 0.0, 1.0)
            bc[m, 1] = np.clip(0.24 * scale, 0.0, 1.0)
            bc[m, 2] = np.clip(0.18 * scale, 0.0, 1.0)
            rg[m] = np.clip(rg[m] * 1.08 + 0.06, 0.48, 0.74)
            mt[m] = np.minimum(mt[m], 0.55)
        elif metal_mode == "aged_worn":
            m = metal_mask
            bc[m, :3] = np.clip(bc[m, :3] * np.array([1.12, 1.06, 1.00], dtype=np.float32) + 0.03, 0.0, 1.0)
            rg[m] = np.clip(rg[m] * 1.12 + 0.05, 0.42, 0.76)

        orm = np.ones((TEX_SIZE, TEX_SIZE, 4), dtype=np.float32)
        orm[:, :, 0] = np.clip(ao, 0.0, 1.0)
        orm[:, :, 1] = np.clip(rg, 0.05, 1.0)
        orm[:, :, 2] = np.clip(mt, 0.0, 1.0)
        bc[:, :, 3] = 1.0
        return bc, nrm, orm


# ============================================================ GLTF MATERIAL + EXPORT

def _np_to_packed_image(name: str, arr_f32: np.ndarray, colorspace: str) -> bpy.types.Image:
    h, w, _ = arr_f32.shape
    img = bpy.data.images.new(name, width=w, height=h, alpha=False)
    img.colorspace_settings.name = colorspace
    img.pixels.foreach_set(np.clip(arr_f32, 0.0, 1.0).astype(np.float32).ravel())
    img.pack()
    return img


def _make_pbr_material(mat_name: str, bc_arr: np.ndarray, nrm_arr: np.ndarray, orm_arr: np.ndarray):
    bc_img = _np_to_packed_image(f"{mat_name}_bc", bc_arr, "sRGB")
    nrm_img = _np_to_packed_image(f"{mat_name}_nrm", nrm_arr, "Non-Color")
    orm_img = _np_to_packed_image(f"{mat_name}_orm", orm_arr, "Non-Color")

    mat = bpy.data.materials.new(mat_name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])

    t_bc = nt.nodes.new("ShaderNodeTexImage")
    t_bc.image = bc_img
    nt.links.new(t_bc.outputs["Color"], bsdf.inputs["Base Color"])

    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = nrm_img
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    t_orm = nt.nodes.new("ShaderNodeTexImage")
    t_orm.image = orm_img
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(t_orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    # glTF Material Output node group for Occlusion (R channel of shared ORM image)
    ng = bpy.data.node_groups.get("glTF Material Output")
    if ng is None:
        ng = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        ng.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gnode = nt.nodes.new("ShaderNodeGroup")
    gnode.node_tree = ng
    nt.links.new(sep.outputs["Red"], gnode.inputs["Occlusion"])

    return mat


def _ensure_tri_budget(obj, max_tris: int):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    tris = len(bm.faces)
    bm.free()
    if tris <= max_tris:
        return tris
    ratio = max(0.25, (max_tris * 0.94) / float(tris))
    mod = obj.modifiers.new("DecimateBudget", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.select_set(False)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    tris = len(bm.faces)
    bm.free()
    return tris


def _export_cc0_glb(obj, sockets: dict, mat, out_path: Path, max_tris: int):
    # Strip any vertex color attributes so glTF never writes COLOR_0
    mesh = obj.data
    while len(mesh.color_attributes) > 0:
        mesh.color_attributes.remove(mesh.color_attributes[0])

    # Keep only active UV map
    while len(mesh.uv_layers) > 1:
        for uv in list(mesh.uv_layers):
            if uv != mesh.uv_layers.active:
                mesh.uv_layers.remove(uv)
                break

    # Assign single material
    mesh.materials.clear()
    mesh.materials.append(mat)
    for poly in mesh.polygons:
        poly.material_index = 0

    tris = _ensure_tri_budget(obj, max_tris)

    # Create child socket Empties (if any)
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

    # Ensure Standard color management during JPEG texture encoding
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"

    out_path.parent.mkdir(parents=True, exist_ok=True)
    for o in scene.objects:
        o.select_set(o == obj or o in empties)
    bpy.context.view_layer.objects.active = obj

    res = bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_image_format="JPEG",
        export_jpeg_quality=94,
        export_materials="EXPORT",
        export_vertex_color="NONE",
        export_all_vertex_colors=False,
        export_active_vertex_color_when_no_material=False,
        export_normals=True,
        export_tangents=False,
        export_texcoords=True,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
    if res != {"FINISHED"}:
        raise RuntimeError(f"glTF export failed for {out_path.name}: {res}")
    return tris


# ============================================================ BMESH + PATCH GEOMETRY HELPERS

def _clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _import_cc0_parts(bank: CC0TextureBank, pack_key: str) -> dict:
    """Import CC0 FBX, bake world transforms + orientation (+Y muzzle, +Z up), return {name: bmesh}."""
    _clear_scene()
    ps = PACK_SPECS[pack_key]
    fbx_path = bank.guns_dir / ps["folder"] / ps["fbx"]
    bpy.ops.import_scene.fbx(filepath=str(fbx_path))
    rot = Matrix.Rotation(math.radians(ps["rot_z"]), 4, "Z") @ Matrix.Rotation(math.radians(ps["rot_x"]), 4, "X")

    parts = {}
    for o in bpy.context.scene.objects:
        if o.type != "MESH":
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.transform(bm, matrix=(rot @ o.matrix_world), verts=bm.verts[:])
        if not bm.loops.layers.uv:
            bm.loops.layers.uv.new("UVMap")
        parts[o.name] = bm
    _clear_scene()
    return parts


def _bm_bounds(bms):
    pts = [v.co for bm in bms for v in bm.verts]
    if not pts:
        return Vector((0, 0, 0)), Vector((0, 0, 0))
    return (
        Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))),
        Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts))),
    )


def _bm_translate(bm, delta):
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(delta)), verts=bm.verts[:])


def _bm_scale_about(bm, origin, scale_xyz):
    o = Vector(origin)
    sx, sy, sz = scale_xyz
    m = Matrix.Translation(o) @ Matrix.Diagonal((sx, sy, sz, 1.0)) @ Matrix.Translation(-o)
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])


def _bm_rotate_about(bm, origin, axis: str, deg: float):
    o = Vector(origin)
    m = Matrix.Translation(o) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-o)
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])


def _bm_stretch_y_region(bm, y_split: float, factor: float, above: bool = True, uv_scale: bool = True):
    """Stretch or compress vertices along Y on one side of y_split while keeping receiver intact."""
    uv_layer = bm.loops.layers.uv.active
    for v in bm.verts:
        if above and v.co.y > y_split:
            v.co.y = y_split + (v.co.y - y_split) * factor
        elif (not above) and v.co.y < y_split:
            v.co.y = y_split + (v.co.y - y_split) * factor
    # Clamp UV drift gently if needed (keeps texture intact inside 0..1)
    if uv_scale and uv_layer is not None:
        pass  # Preserving existing UV islands avoids spilling across UV seams in atlas!


def _bm_slice_discard_y(bm, y_cut: float, discard_below: bool = True, cap: bool = True):
    """Cleanly bisect a bmesh along plane Y = y_cut and discard one half, optionally capping cut."""
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    res = bmesh.ops.bisect_plane(
        bm, geom=geom,
        plane_co=Vector((0.0, y_cut, 0.0)),
        plane_no=Vector((0.0, 1.0, 0.0)),
        clear_inner=discard_below,
        clear_outer=(not discard_below),
    )
    if cap:
        cut_edges = [g for g in res.get("geom_cut", []) if isinstance(g, bmesh.types.BMEdge)]
        if cut_edges:
            bmesh.ops.contextual_create(bm, geom=cut_edges)


def _box_project_uv_into_patch(bm, patch_rect, scale_m: float = 0.14):
    """Assign clean box-projected UVs mapped strictly inside patch_rect=(u0,v0,u1,v1)."""
    u0, v0, u1, v1 = patch_rect
    du = (u1 - u0) * 0.92
    dv = (v1 - v0) * 0.92
    uo = u0 + (u1 - u0) * 0.04
    vo = v0 + (v1 - v0) * 0.04
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
    bm.faces.ensure_lookup_table()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            p = loop.vert.co
            if ax >= ay and ax >= az:
                pu, pv = p.y / scale_m, p.z / scale_m
            elif ay >= ax and ay >= az:
                pu, pv = p.x / scale_m, p.z / scale_m
            else:
                pu, pv = p.y / scale_m, p.x / scale_m
            # Ping-pong wrap inside [0, 1] so seams stay seamless inside patch
            fu = abs(((pu % 2.0) + 2.0) % 2.0 - 1.0)
            fv = abs(((pv % 2.0) + 2.0) % 2.0 - 1.0)
            loop[uv_layer].uv = (uo + fu * du, vo + fv * dv)


def _make_patch_box(x0, x1, y0, y1, z0, z1, patch_rect, bevel=0.0012):
    bm = bmesh.new()
    cx, cy, cz = 0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)
    sx, sy, sz = abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.transform(
        bm,
        matrix=Matrix.Translation((cx, cy, cz)) @ Matrix.Diagonal((sx, sy, sz, 1.0)),
        verts=bm.verts[:],
    )
    if bevel > 0.0 and min(sx, sy, sz) > bevel * 2.6:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    _box_project_uv_into_patch(bm, patch_rect)
    return bm


def _make_patch_cyl(p0, p1, r0, r1, patch_rect, sides=16):
    bm = bmesh.new()
    v0, v1 = Vector(p0), Vector(p1)
    axis = v1 - v0
    length = axis.length
    if length < 1e-6:
        return bm
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=sides,
        radius1=r0, radius2=r1, depth=length,
    )
    quat = Vector((0, 0, 1)).rotation_difference(axis.normalized())
    mid = 0.5 * (v0 + v1)
    mat = Matrix.Translation(mid) @ quat.to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=mat, verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    _box_project_uv_into_patch(bm, patch_rect)
    return bm


def _make_picatinny_rail(y0, y1, z_base, width, height, patch_rect, facing_up=True, cx=0.0):
    """Low-profile sculpted Picatinny rail mapped into patch_rect."""
    bm = bmesh.new()
    z0 = z_base if facing_up else (z_base - height)
    z1 = (z_base + height) if facing_up else z_base
    # Base dovetail bar
    bar = _make_patch_box(cx - width * 0.42, cx + width * 0.42, y0, y1, z0, z1, patch_rect, bevel=0.0006)
    _merge_bm_into(bm, bar)
    # Cross lugs
    step = 0.011
    n_lugs = max(2, int((y1 - y0) / step))
    lug_len = min(0.0056, (y1 - y0) / (n_lugs * 1.85))
    lz0 = (z0 + height * 0.42) if facing_up else z0
    lz1 = z1 if facing_up else (z1 - height * 0.42)
    for i in range(n_lugs):
        ly = y0 + (i + 0.5) * (y1 - y0) / n_lugs
        lug = _make_patch_box(cx - width * 0.5, cx + width * 0.5, ly - lug_len * 0.5, ly + lug_len * 0.5,
                              lz0, lz1, patch_rect, bevel=0.0004)
        _merge_bm_into(bm, lug)
    return bm


def _make_muzzle_brake(cx, cy_start, cz, length, width, height, patch_rect, ports=2):
    """Sculpted rectangular/cylindrical tactical muzzle brake mapped into patch_rect."""
    bm = bmesh.new()
    # Rear collar
    _merge_bm_into(bm, _make_patch_cyl((cx, cy_start - 0.004, cz), (cx, cy_start + 0.012, cz),
                                       width * 0.48, width * 0.48, patch_rect, sides=14))
    # Main slotted body (top + bottom rails + end baffle + intermediate baffles)
    y0 = cy_start + 0.010
    y1 = cy_start + length
    bar_h = height * 0.24
    _merge_bm_into(bm, _make_patch_box(cx - width * 0.5, cx + width * 0.5, y0, y1,
                                       cz + height * 0.5 - bar_h, cz + height * 0.5, patch_rect, bevel=0.0008))
    _merge_bm_into(bm, _make_patch_box(cx - width * 0.5, cx + width * 0.5, y0, y1,
                                       cz - height * 0.5, cz - height * 0.5 + bar_h, patch_rect, bevel=0.0008))
    for i in range(ports + 1):
        t = i / float(ports)
        by = y0 + t * (y1 - y0 - 0.006)
        _merge_bm_into(bm, _make_patch_box(cx - width * 0.5, cx + width * 0.5, by, by + 0.006,
                                           cz - height * 0.5, cz + height * 0.5, patch_rect, bevel=0.0007))
    return bm


def _make_pistol_grip(cx, y_top, z_top, length, width, depth, rake_deg, patch_rect):
    """Smooth single-piece lofted ergonomic pistol grip (superellipse cross-sections, zero stair-steps)."""
    bm = bmesh.new()
    steps = 7
    sides = 14
    rad = math.radians(rake_deg)
    rings = []
    for i in range(steps + 1):
        t = i / float(steps)
        z = z_top - t * length
        ym = y_top - t * length * math.tan(rad)
        # Subtle ergonomic palm swell & gentle flare at baseplate
        w = width * (0.90 + 0.14 * math.sin(t * math.pi) + 0.06 * (t ** 3))
        d = depth * (0.94 + 0.10 * math.sin(t * math.pi * 0.85) + 0.08 * (t ** 3))
        hx, hy = w * 0.5, d * 0.5
        ring = []
        for k in range(sides):
            ang = math.tau * k / sides
            ca, sa = math.cos(ang), math.sin(ang)
            sx = math.copysign(abs(ca) ** 0.82, ca) * hx
            sy = math.copysign(abs(sa) ** 0.82, sa) * hy
            ring.append(bm.verts.new((cx + sx, ym + sy, z)))
        rings.append(ring)
    for r0, r1 in zip(rings[:-1], rings[1:]):
        for k in range(sides):
            k2 = (k + 1) % sides
            f = bm.faces.new((r0[k], r0[k2], r1[k2], r1[k]))
            f.smooth = True
    # Cap top and bottom cleanly
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    _box_project_uv_into_patch(bm, patch_rect)
    return bm


def _make_side_prism(cx, half_w, yz_pts, patch_rect, bevel=0.0022):
    """Extrude a 2D (y, z) polygon symmetrically across X in [cx - half_w, cx + half_w]."""
    bm = bmesh.new()
    v_l = [bm.verts.new((cx - half_w, y, z)) for (y, z) in yz_pts]
    v_r = [bm.verts.new((cx + half_w, y, z)) for (y, z) in yz_pts]
    n = len(yz_pts)
    bm.faces.new(v_l[::-1])
    bm.faces.new(v_r)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((v_l[i], v_l[j], v_r[j], v_r[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    _box_project_uv_into_patch(bm, patch_rect)
    return bm


def _bm_mag_bottom_yz(mag_bm):
    """Return exact (center_y, min_z) at the bottom floorplate of a straight or curved magazine."""
    pts = [v.co for v in mag_bm.verts]
    min_z = min(p.z for p in pts)
    bot = [p.y for p in pts if p.z <= min_z + 0.012]
    cy = 0.5 * (min(bot) + max(bot)) if bot else 0.5 * (min(p.y for p in pts) + max(p.y for p in pts))
    return cy, min_z


def _merge_bm_into(dst: bmesh.types.BMesh, src: bmesh.types.BMesh):
    """Copy all geometry + UVs from src bmesh into dst bmesh and free src."""
    dst_uv = dst.loops.layers.uv.active or dst.loops.layers.uv.new("UVMap")
    src_uv = src.loops.layers.uv.active
    vmap = {}
    for v in src.verts:
        vmap[v] = dst.verts.new(v.co)
    for f in src.faces:
        try:
            nf = dst.faces.new([vmap[v] for v in f.verts])
            nf.smooth = f.smooth
            if src_uv is not None:
                for sl, dl in zip(f.loops, nf.loops):
                    dl[dst_uv].uv = sl[src_uv].uv
        except ValueError:
            pass
    src.free()


def _finalize_bms_to_object(name: str, bms: list, origin_shift: Vector, scale_factor: float):
    """Combine list of bmeshes, shift origin to (0,0,0), uniformly scale, create Blender mesh object."""
    master = bmesh.new()
    master.loops.layers.uv.new("UVMap")
    for bm in bms:
        _merge_bm_into(master, bm)
    # Shift so grip/mounting origin is (0,0,0) and apply uniform scale
    mat = Matrix.Diagonal((scale_factor, scale_factor, scale_factor, 1.0)) @ Matrix.Translation(-origin_shift)
    bmesh.ops.transform(master, matrix=mat, verts=master.verts[:])
    bmesh.ops.recalc_face_normals(master, faces=master.faces[:])

    mesh = bpy.data.meshes.new(name)
    master.to_mesh(mesh)
    master.free()
    # Smooth shading on curved parts, crisp on hard angles
    for p in mesh.polygons:
        p.use_smooth = True
    mesh.set_sharp_from_angle(angle=math.radians(42.0))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


# ============================================================ PACK-MISSING & ATTACHMENT CYCLES BAKER

def _build_master_material_sheet(bank: CC0TextureBank):
    """Create a 1024x1024 CC0 photo material collage (4x2 tiles of 256x512? No: 4x4 grid of 256x256)
    drawn strictly from the CC0 pack's own 1K textures, for pack-missing guns (revolvers,
    double shotguns, lever-action) and non-scope attachments."""
    S = TEX_SIZE
    T = 256  # 4x4 grid = 16 photographic PBR tiles
    bc = np.zeros((S, S, 4), dtype=np.float32); bc[:, :, 3] = 1.0
    nrm = np.tile(np.array([0.5, 0.5, 1.0, 1.0], dtype=np.float32), (S, S, 1))
    rg = np.full((S, S), 0.55, dtype=np.float32)
    mt = np.zeros((S, S), dtype=np.float32)

    def put_tile(col, row, src_pack, patch_name, bc_mul=(1, 1, 1), bc_add=0.0,
                 rg_override=None, mt_override=None, flat_bc=None):
        y0, y1 = row * T, (row + 1) * T
        x0, x1 = col * T, (col + 1) * T
        p = bank.get_tiled_patch(src_pack, patch_name)
        tbc = p["bc"][:T, :T, :3].copy()
        tnrm = p["nrm"][:T, :T, :3].copy()
        trg = p["rg"][:T, :T].copy()
        tmt = p["mt"][:T, :T].copy()
        if flat_bc is not None:
            # Blend subtle photo micro-variation into target color
            lum = 0.299 * tbc[:, :, 0] + 0.587 * tbc[:, :, 1] + 0.114 * tbc[:, :, 2]
            delta = (lum - lum.mean()) * 0.35
            for ch in range(3):
                tbc[:, :, ch] = np.clip(flat_bc[ch] + delta, 0.0, 1.0)
        else:
            tbc = np.clip(tbc * np.array(bc_mul, dtype=np.float32) + bc_add, 0.0, 1.0)
        if rg_override is not None:
            trg = np.clip(trg * 0.25 + rg_override * 0.75, 0.05, 0.98)
        if mt_override is not None:
            tmt = np.full((T, T), mt_override, dtype=np.float32)
        bc[y0:y1, x0:x1, :3] = tbc
        nrm[y0:y1, x0:x1, :3] = tnrm
        rg[y0:y1, x0:x1] = trg
        mt[y0:y1, x0:x1] = tmt
        return (x0 / S + 0.015, y0 / S + 0.015, x1 / S - 0.015, y1 / S - 0.015)

    tiles = {}
    # Row 0: Steels & Brass (from Shotgun, AK47, M4A1, Sniper)
    tiles["steel_black"]  = put_tile(0, 0, "m4a1",    "metal",  bc_mul=(0.65, 0.67, 0.72), rg_override=0.46, mt_override=0.92)
    tiles["steel_blued"]  = put_tile(1, 0, "shotgun", "metal",  bc_mul=(0.82, 0.88, 1.02), rg_override=0.36, mt_override=0.95)
    tiles["steel_park"]   = put_tile(2, 0, "ak47",    "metal",  bc_mul=(0.95, 0.98, 0.96), rg_override=0.52, mt_override=0.88)
    tiles["steel_bright"] = put_tile(3, 0, "sniper",  "bright", bc_mul=(0.96, 0.98, 1.02), rg_override=0.26, mt_override=0.98)
    # Row 1: Worn/aged steel, brass, bore dark, black polymer
    tiles["steel_worn"]   = put_tile(0, 1, "shotgun", "metal",  bc_mul=(1.28, 1.30, 1.34), rg_override=0.38, mt_override=0.92)
    tiles["steel_aged"]   = put_tile(1, 1, "ak47",    "metal",  bc_mul=(0.78, 0.80, 0.83), rg_override=0.58, mt_override=0.82)
    tiles["brass"]        = put_tile(2, 1, "shotgun", "bright", flat_bc=(0.76, 0.56, 0.22), rg_override=0.30, mt_override=0.95)
    tiles["bore_dark"]    = put_tile(3, 1, "m4a1",    "dark",   flat_bc=(0.02, 0.02, 0.025), rg_override=0.90, mt_override=0.05)
    # Row 2: Woods & FDE tactical polymer
    tiles["wood_walnut"]  = put_tile(0, 2, "shotgun", "wood",   bc_mul=(0.90, 0.78, 0.66), rg_override=0.52, mt_override=0.00)
    tiles["wood_dark"]    = put_tile(1, 2, "shotgun", "wood",   bc_mul=(0.58, 0.48, 0.40), rg_override=0.56, mt_override=0.00)
    tiles["wood_light"]   = put_tile(2, 2, "ak47",    "wood",   bc_mul=(1.08, 0.98, 0.82), rg_override=0.48, mt_override=0.00)
    tiles["polymer_fde"]  = put_tile(3, 2, "m4a1",    "dark",   flat_bc=(0.44, 0.37, 0.27), rg_override=0.74, mt_override=0.00)
    # Row 3: Polymers, Rubber, Leather, Optic/Red accents
    tiles["polymer_black"] = put_tile(0, 3, "m4a1",   "dark",   flat_bc=(0.08, 0.082, 0.088), rg_override=0.78, mt_override=0.00)
    tiles["rubber"]        = put_tile(1, 3, "m4a1",   "dark",   flat_bc=(0.05, 0.052, 0.056), rg_override=0.90, mt_override=0.00)
    tiles["leather_wrap"]  = put_tile(2, 3, "suomi",  "wood",   flat_bc=(0.24, 0.13, 0.08),   rg_override=0.66, mt_override=0.00)
    tiles["optic_lens"]    = put_tile(3, 3, "sniper", "metal",  flat_bc=(0.05, 0.16, 0.28),   rg_override=0.14, mt_override=0.18)

    # Extra semantic aliases pointing to closest tiles
    tiles["grip_wood"]      = tiles["wood_walnut"]
    tiles["grip_polymer"]   = tiles["polymer_black"]
    tiles["grip_rubber"]    = tiles["rubber"]
    tiles["grip_fde"]       = tiles["polymer_fde"]
    tiles["polymer_od"]     = tiles["polymer_black"]
    tiles["polymer_grey"]   = tiles["steel_park"]
    tiles["shell_red"]      = tiles["leather_wrap"]
    tiles["optic_lens_rim"] = tiles["optic_lens"]
    tiles["optic_red"]      = tiles["brass"]
    tiles["sight_white"]    = tiles["steel_bright"]
    tiles["light_lens"]     = tiles["steel_bright"]
    return {"bc": bc, "nrm": nrm, "rg": rg, "mt": mt, "tiles": tiles}


def _build_rp_piece_mesh_with_semantic_uv(piece, sheet, override_map=None):
    """Build a Blender mesh from a Round-4 RpGunPiece WITHOUT baking vertex colors,
    instead box-mapping every face into the CC0 Master Photo Texture Sheet by semantic key."""
    override_map = override_map or {}
    tiles = sheet["tiles"]
    objects = []

    for (bevel, segments, smooth), parts in piece.groups.items():
        if not parts.faces:
            continue
        sem_keys = []
        key_idx = {}
        for k in parts.keys:
            if k not in key_idx:
                key_idx[k] = len(sem_keys)
                sem_keys.append(k)

        mesh = bpy.data.meshes.new(f"{piece.name}_grp")
        mesh.from_pydata(parts.vertices, [], parts.faces)
        mesh.validate()
        for sk in sem_keys:
            m = bpy.data.materials.new(f"sem_{sk}")
            mesh.materials.append(m)
        for poly, k in zip(mesh.polygons, parts.keys):
            poly.material_index = key_idx[k]

        obj = bpy.data.objects.new(f"{piece.name}_grp", mesh)
        bpy.context.scene.collection.objects.link(obj)

        if bevel > 0.0:
            for poly in mesh.polygons:
                poly.use_smooth = True
            mod = obj.modifiers.new("Bevel", "BEVEL")
            mod.width = bevel
            mod.segments = segments
            mod.limit_method = "ANGLE"
            mod.angle_limit = math.radians(34)
            mod.harden_normals = True
            mod.use_clamp_overlap = True
            bpy.context.view_layer.objects.active = obj
            obj.select_set(True)
            bpy.ops.object.modifier_apply(modifier="Bevel")
            obj.select_set(False)
        elif smooth is not None:
            for poly in mesh.polygons:
                poly.use_smooth = True
            mesh.set_sharp_from_angle(angle=math.radians(smooth))
        else:
            for poly in mesh.polygons:
                poly.use_smooth = False

        # Box-map every face's UVs into its semantic tile on the Master CC0 Sheet
        uv_layer = obj.data.uv_layers.new(name="TexPatch")
        obj.data.uv_layers.active = uv_layer
        for poly in obj.data.polygons:
            sk = sem_keys[poly.material_index]
            sk = override_map.get(sk, sk)
            u0, v0, u1, v1 = tiles.get(sk, tiles["steel_blued"])
            du, dv = u1 - u0, v1 - v0
            n = poly.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            scale_m = 0.16 if "wood" in sk else 0.11
            for li in poly.loop_indices:
                p = obj.data.vertices[obj.data.loops[li].vertex_index].co
                if ax >= ay and ax >= az:
                    pu, pv = p.y / scale_m, p.z / scale_m
                elif ay >= ax and ay >= az:
                    pu, pv = p.x / scale_m, p.z / scale_m
                else:
                    pu, pv = p.y / scale_m, p.x / scale_m
                fu = abs(((pu % 2.0) + 2.0) % 2.0 - 1.0)
                fv = abs(((pv % 2.0) + 2.0) % 2.0 - 1.0)
                uv_layer.data[li].uv = (u0 + fu * du, v0 + fv * dv)
        objects.append(obj)

    objects.sort(key=lambda o: 0 if o.data.has_custom_normals else 1)
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    obj = objects[0]
    obj.name = piece.name
    obj.data.name = piece.name
    return obj


def _bake_cc0_atlas_from_master(obj, sheet, name: str):
    """Create non-overlapping Smart-UV-Projected 'BakeUV' on obj and bake 1K CC0 BaseColor,
    OpenGL Normal, and ORM (with real Cycles CPU AO in R!) from the 'TexPatch' Master Sheet."""
    mesh = obj.data
    bake_uv = mesh.uv_layers.new(name="BakeUV")
    mesh.uv_layers.active = bake_uv
    mesh.uv_layers.active_index = len(mesh.uv_layers) - 1
    bake_uv.active_render = True

    # Smart UV Project onto non-overlapping BakeUV
    for o in bpy.context.scene.objects:
        o.select_set(o == obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.004, correct_aspect=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh = obj.data
    bake_uv = mesh.uv_layers["BakeUV"]
    mesh.uv_layers.active = bake_uv
    bake_uv.active_render = True

    # Configure Cycles CPU deterministic baker
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.seed = 42
    scene.cycles.use_animated_seed = False
    scene.cycles.use_denoising = False
    scene.render.bake.margin = 6
    scene.render.bake.use_clear = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("BakeWorld")
    scene.world.light_settings.distance = 0.14

    # Source Master Sheet images (loaded once per bake scene)
    src_bc_img = _np_to_packed_image("src_master_bc", sheet["bc"], "sRGB")
    src_nrm_img = _np_to_packed_image("src_master_nrm", sheet["nrm"], "Non-Color")
    src_rm_arr = np.ones((TEX_SIZE, TEX_SIZE, 4), dtype=np.float32)
    src_rm_arr[:, :, 0] = 1.0
    src_rm_arr[:, :, 1] = sheet["rg"]
    src_rm_arr[:, :, 2] = sheet["mt"]
    src_rm_img = _np_to_packed_image("src_master_rm", src_rm_arr, "Non-Color")

    # Helper to run one fast bake pass
    def run_bake(bake_type: str, source_img, colorspace: str, samples: int = 1, is_normal: bool = False):
        scene.cycles.samples = samples
        dst_img = bpy.data.images.new(f"bake_{name}_{bake_type}", width=TEX_SIZE, height=TEX_SIZE, alpha=False)
        dst_img.colorspace_settings.name = colorspace

        mat = bpy.data.materials.new(f"baker_{bake_type}")
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")

        uv_src = nt.nodes.new("ShaderNodeUVMap")
        uv_src.uv_map = "TexPatch"

        if is_normal:
            bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
            nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = source_img
            nt.links.new(uv_src.outputs["UV"], tex.inputs["Vector"])
            nmap = nt.nodes.new("ShaderNodeNormalMap")
            nmap.uv_map = "TexPatch"
            nt.links.new(tex.outputs["Color"], nmap.inputs["Color"])
            nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
        elif source_img is not None:
            emit = nt.nodes.new("ShaderNodeEmission")
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = source_img
            nt.links.new(uv_src.outputs["UV"], tex.inputs["Vector"])
            nt.links.new(tex.outputs["Color"], emit.inputs["Color"])
            nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
        else:
            bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
            nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

        # Target bake image node (unconnected, selected & active)
        dst_node = nt.nodes.new("ShaderNodeTexImage")
        dst_node.image = dst_img
        for nd in nt.nodes:
            nd.select = False
        dst_node.select = True
        nt.nodes.active = dst_node

        mesh.materials.clear()
        mesh.materials.append(mat)
        for p in mesh.polygons:
            p.material_index = 0
        b_uv = mesh.uv_layers["BakeUV"]
        mesh.uv_layers.active = b_uv
        b_uv.active_render = True

        if is_normal:
            bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT",
                                normal_r="POS_X", normal_g="POS_Y", normal_b="POS_Z")
        else:
            bpy.ops.object.bake(type=bake_type)

        buf = np.empty(TEX_SIZE * TEX_SIZE * 4, dtype=np.float32)
        dst_img.pixels.foreach_get(buf)
        arr = buf.reshape((TEX_SIZE, TEX_SIZE, 4)).copy()
        bpy.data.images.remove(dst_img)
        bpy.data.materials.remove(mat)
        return arr

    # 1. BaseColor (Emit, 1 sample)
    bc_arr = run_bake("EMIT", src_bc_img, "sRGB", samples=1)
    # 2. Roughness + Metallic (Emit, 1 sample)
    rm_arr = run_bake("EMIT", src_rm_img, "Non-Color", samples=1)
    # 3. OpenGL Tangent Normal (Normal bake, 1 sample)
    nrm_arr = run_bake("NORMAL", src_nrm_img, "Non-Color", samples=1, is_normal=True)
    # 4. Cycles CPU Ambient Occlusion (24 samples)
    ao_arr = run_bake("AO", None, "Non-Color", samples=24)

    # Combine ORM (R = AO, G = Roughness, B = Metallic)
    ao_ch = np.clip(0.32 + 0.68 * ao_arr[:, :, 0], 0.32, 1.0)
    orm_arr = np.ones((TEX_SIZE, TEX_SIZE, 4), dtype=np.float32)
    orm_arr[:, :, 0] = ao_ch
    orm_arr[:, :, 1] = np.clip(rm_arr[:, :, 1], 0.08, 0.98)
    orm_arr[:, :, 2] = np.clip(rm_arr[:, :, 2], 0.0, 1.0)
    # Subtle crevice grounding in BaseColor too
    bc_arr[:, :, :3] = np.clip(bc_arr[:, :, :3] * (0.86 + 0.14 * ao_ch[:, :, None]), 0.0, 1.0)
    bc_arr[:, :, 3] = 1.0
    nrm_arr = _renormalize_nrm(nrm_arr)

    # Remove TexPatch UV so only BakeUV remains!
    mesh.uv_layers.active = bake_uv
    bake_uv.active_render = True
    tp = mesh.uv_layers.get("TexPatch")
    if tp is not None:
        mesh.uv_layers.remove(tp)

    return bc_arr, nrm_arr, orm_arr


# ============================================================ GUN BUILDERS (35 GUNS)

def _build_makarov_variant(bank, spec, cfg):
    """Build pistols (p9, k17, k45) and machine pistol (q9) from CC0 Makarov."""
    parts = _import_cc0_parts(bank, "makarov")
    patches = PACK_SPECS["makarov"]["patches"]
    bc, nrm, orm = bank.make_variant_textures("makarov", cfg["tex"])

    # Detached Magazine in raw Makarov is at Y=[-0.1256,-0.0721]; Body grip is at Y=[-0.0384, +0.028]
    mag = parts.pop("Magazine")
    body = parts["Body"]
    slide = parts["Slide"]
    barrel = parts["Barrel"]
    trigger = parts["Trigger"]
    hammer = parts["Hammer"]
    safety = parts["Safety"]

    # Center X of pistol body
    bmin, bmax = _bm_bounds([body, slide])
    cx = 0.5 * (bmin.x + bmax.x)  # ~+0.0042

    # Position Magazine cleanly into grip!
    # Raw mag Z=[-0.0665, +0.0343], grip bottom Z=-0.0642
    if cfg.get("extended_mag"):
        # Q9 Machine pistol: long protruding stick magazine below grip!
        _bm_translate(mag, (0.0, 0.095, -0.070))
        _bm_scale_about(mag, (cx, -0.004, -0.060), (0.98, 1.0, 1.38))
    else:
        # Standard pistol: tuck magazine inside grip so only clean baseplate peeks out
        _bm_translate(mag, (0.0, 0.095, -0.003))
        _bm_scale_about(mag, (cx, -0.004, -0.066), (0.92, 0.94, 0.96))

    # Stretch slide & barrel forward (y > 0.055) for longer pistols
    front_scale = cfg.get("front_scale", 1.0)
    if abs(front_scale - 1.0) > 1e-3:
        for bm in (slide, barrel, body):
            _bm_stretch_y_region(bm, 0.058, front_scale, above=True)

    # Thicken / bulk slide slightly for .45 Military (K45)
    if cfg.get("slide_z_scale", 1.0) != 1.0 or cfg.get("slide_x_scale", 1.0) != 1.0:
        _bm_scale_about(slide, (cx, 0.045, 0.031),
                        (cfg.get("slide_x_scale", 1.0), 1.0, cfg.get("slide_z_scale", 1.0)))

    bms = [body, slide, barrel, trigger, hammer, safety, mag]

    # Measure modified slide/barrel/frame bounds before adding extras
    smin, smax = _bm_bounds([slide, barrel])
    fmin, fmax = _bm_bounds([body])
    mmin, mmax = _bm_bounds([mag])
    bar_min, bar_max = _bm_bounds([barrel])
    barrel_z = 0.5 * (bar_min.z + bar_max.z)

    # Optional front compensator / shroud (Q9 machine pistol or K45 bushing)
    if cfg.get("q9_shroud"):
        sh_y0 = smax.y - 0.005
        sh_y1 = smax.y + 0.088
        bms.append(_make_patch_box(cx - 0.011, cx + 0.011, sh_y0, sh_y1 - 0.025,
                                   smin.z - 0.006, smax.z - 0.003, patches["metal"], bevel=0.0018))
        bms.append(_make_muzzle_brake(cx, sh_y1 - 0.026, barrel_z, 0.028, 0.021, 0.023, patches["dark"], ports=2))
        # Compact front vertical foregrip/rail block under shroud
        bms.append(_make_picatinny_rail(sh_y0 + 0.004, sh_y1 - 0.030, smin.z - 0.006,
                                        0.018, 0.006, patches["dark"], facing_up=False))
    elif cfg.get("dustcover_extend"):
        # Modern full-length dust cover under extended slide (K17, K45)
        bms.append(_make_patch_box(cx - 0.0105, cx + 0.0105, 0.068, smax.y - 0.004,
                                   0.015, 0.032, patches["dark"], bevel=0.0015))
    if cfg.get("beavertail"):
        bms.append(_make_patch_box(cx - 0.0095, cx + 0.0095, fmin.y - 0.010, fmin.y + 0.012,
                                   0.021, 0.031, patches["metal"], bevel=0.0018))

    # Top slot (T): clean recessed rear optics mounting pad (NO long rail on pistol slide!)
    slots = spec["slots"]
    top_pad_y = (smin.y + 0.036)
    top_pad_z = smax.z
    if "T" in slots:
        bms.append(_make_patch_box(cx - 0.0095, cx + 0.0095, top_pad_y - 0.018, top_pad_y + 0.018,
                                   smax.z - 0.003, smax.z + 0.0018, patches["dark"], bevel=0.0005))
        top_pad_z = smax.z + 0.0018

    # Under slot (U): short front dust-cover accessory rail
    under_y = smax.y - 0.028
    under_z = 0.015 if cfg.get("dustcover_extend") else 0.030
    if "U" in slots and not cfg.get("q9_shroud"):
        r_y0 = max(0.068, smax.y - 0.052)
        r_y1 = smax.y - 0.006
        if not cfg.get("dustcover_extend"):
            # Compact Makarov P9: sleek front frame rail block fused directly to slide bottom
            bms.append(_make_patch_box(cx - 0.0095, cx + 0.0095, r_y0 - 0.004, r_y1,
                                       0.025, 0.034, patches["dark"], bevel=0.0010))
            under_z = 0.025
        bms.append(_make_picatinny_rail(r_y0, r_y1, under_z, 0.016, 0.0055, patches["dark"], facing_up=False))
        under_y = 0.5 * (r_y0 + r_y1)
        under_z = under_z - 0.0055
    elif cfg.get("q9_shroud"):
        under_y = smax.y + 0.030
        under_z = smin.z - 0.012

    # Compute final bounds, origin (grip center at trigger height), and scale to target length
    all_min, all_max = _bm_bounds(bms)
    raw_len_cm = (all_max.y - all_min.y) * 100.0
    scale = cfg["target_cm"] / raw_len_cm

    # Grip center Y ~ -0.006, trigger height Z ~ 0.015
    origin = Vector((cx, -0.006, 0.015))
    obj = _finalize_bms_to_object(spec["id"], bms, origin, scale)

    def to_local(pt):
        return tuple((Vector(pt) - origin) * scale)

    sockets = {}
    if "M" in slots:
        sockets["socket_muzzle"] = to_local((cx, all_max.y, barrel_z))
    if "T" in slots:
        sockets["socket_top"] = to_local((cx, top_pad_y, top_pad_z))
    if "U" in slots:
        sockets["socket_under"] = to_local((cx, under_y, under_z))
    if "G" in slots:
        sockets["socket_magazine"] = to_local((cx, 0.5 * (mmin.y + mmax.y), mmin.z))

    return obj, sockets, (bc, nrm, orm)


def _build_luger_variant(bank, spec, cfg):
    """Build DS9 Target and HX45 Heavy from CC0 Luger (rotated 180° -> +Y muzzle)."""
    parts = _import_cc0_parts(bank, "luger")
    patches = PACK_SPECS["luger"]["patches"]
    bc, nrm, orm = bank.make_variant_textures("luger", cfg["tex"])

    clip = parts.pop("Clip")
    body = parts["Body"]
    barrel = parts["Barrel"]
    bmin, bmax = _bm_bounds([body])
    cx = 0.5 * (bmin.x + bmax.x)  # ~+0.0272

    # Reposition floating Clip (was at X=-0.028, Y=-0.082) cleanly into the Luger grip!
    cmin, cmax = _bm_bounds([clip])
    _bm_translate(clip, (cx - 0.5 * (cmin.x + cmax.x), 0.068, 0.001))
    _bm_scale_about(clip, (cx, -0.014, -0.080), (0.90, 0.90, 0.95))

    # Barrel extension
    if cfg.get("barrel_scale", 1.0) != 1.0:
        _bm_stretch_y_region(barrel, 0.095, cfg["barrel_scale"], above=True)

    bms = list(parts.values()) + [clip]
    bar_min, bar_max = _bm_bounds([barrel])
    barrel_z = 0.5 * (bar_min.z + bar_max.z)

    if cfg.get("heavy_shroud"):
        # HX45 Heavy: chunky weighted magnum barrel shroud + heavy front frame!
        sh = _make_patch_box(cx - 0.014, cx + 0.014, 0.072, bar_max.y + 0.012,
                             barrel_z - 0.022, barrel_z + 0.016, patches["dark"], bevel=0.0022)
        bms.append(sh)
        # Side cooling flutes / ribs on shroud
        bms.append(_make_patch_box(cx - 0.0155, cx + 0.0155, 0.092, bar_max.y + 0.004,
                                   barrel_z - 0.004, barrel_z + 0.006, patches["metal"], bevel=0.0010))
        top_y0, top_y1 = -0.020, 0.072
        top_z = 0.070
        bms.append(_make_picatinny_rail(top_y0, top_y1, top_z - 0.003, 0.019, 0.0055, patches["dark"], facing_up=True, cx=cx))
        top_socket_y = 0.5 * (top_y0 + top_y1)
        top_socket_z = top_z + 0.0025
        under_y0, under_y1 = 0.092, bar_max.y - 0.004
        under_base_z = barrel_z - 0.022
        bms.append(_make_picatinny_rail(under_y0, under_y1, under_base_z, 0.018, 0.0055, patches["dark"], facing_up=False, cx=cx))
        under_socket_y = 0.5 * (under_y0 + under_y1)
        under_socket_z = under_base_z - 0.0055
    else:
        # DS9 Target: sleek competition target pistol with low optics bridge & front rail
        top_socket_y = 0.005
        top_socket_z = 0.068
        bms.append(_make_patch_box(cx - 0.010, cx + 0.010, -0.016, 0.026,
                                   0.062, top_socket_z, patches["metal"], bevel=0.0006))
        under_y0, under_y1 = 0.096, bar_max.y - 0.024
        under_base_z = bar_min.z + 0.006
        bms.append(_make_patch_box(cx - 0.0085, cx + 0.0085, under_y0, under_y1,
                                   under_base_z, bar_min.z + 0.012, patches["metal"], bevel=0.0008))
        bms.append(_make_picatinny_rail(under_y0, under_y1, under_base_z, 0.015, 0.005, patches["metal"], facing_up=False, cx=cx))
        under_socket_y = 0.5 * (under_y0 + under_y1)
        under_socket_z = under_base_z - 0.005

    all_min, all_max = _bm_bounds(bms)
    raw_len_cm = (all_max.y - all_min.y) * 100.0
    scale = cfg["target_cm"] / raw_len_cm
    origin = Vector((cx, -0.010, 0.016))
    obj = _finalize_bms_to_object(spec["id"], bms, origin, scale)

    def to_local(pt):
        return tuple((Vector(pt) - origin) * scale)

    slots = spec["slots"]
    sockets = {}
    if "M" in slots:
        sockets["socket_muzzle"] = to_local((cx, all_max.y, barrel_z))
    if "T" in slots:
        sockets["socket_top"] = to_local((cx, top_socket_y, top_socket_z))
    if "U" in slots:
        sockets["socket_under"] = to_local((cx, under_socket_y, under_socket_z))
    if "G" in slots:
        sockets["socket_magazine"] = to_local((cx, -0.034, all_min.z))

    return obj, sockets, (bc, nrm, orm)


def _build_grease_smg(bank, spec, cfg):
    """Build stockless SMGs (V9 Compact, C45 SMG) from CC0 GreaseGun (Stock REMOVED for S slot!)."""
    parts = _import_cc0_parts(bank, "grease")
    patches = PACK_SPECS["grease"]["patches"]
    bc, nrm, orm = bank.make_variant_textures("grease", cfg["tex"])

    # Drop collapsible wire Stock since V9 & C45 have S (stock) slot!
    parts.pop("Stock", None)
    body = parts["Body"]
    mag = parts["Magazine"]
    lid = parts["EjectorLid"]
    # Close the flipped-open EjectorLid cleanly onto receiver side (or drop it if cluttered)
    _bm_rotate_about(lid, (-0.014, 0.049, 0.030), "Y", 105.0)
    _bm_translate(lid, (0.022, 0.0, -0.008))

    bmin, bmax = _bm_bounds([body])
    cx = 0.0

    # Stretch or trim barrel (y > 0.165)
    _bm_stretch_y_region(body, 0.168, cfg["barrel_scale"], above=True)

    # Adjust magazine length
    if cfg.get("mag_z_scale", 1.0) != 1.0:
        _bm_scale_about(mag, (cx, 0.090, -0.040), (1.0, 1.0, cfg["mag_z_scale"]))

    bms = list(parts.values())
    bmin2, bmax2 = _bm_bounds([body])
    mmin, mmax = _bm_bounds([mag])
    barrel_z = 0.008

    # Optional barrel heat shroud / handguard (distinguishes C45 from compact V9!)
    if cfg.get("handguard"):
        hg_y0, hg_y1 = 0.160, bmax2.y - 0.045
        bms.append(_make_patch_cyl((cx, hg_y0, barrel_z), (cx, hg_y1, barrel_z),
                                   0.019, 0.017, patches["dark"], sides=16))
        bms.append(_make_muzzle_brake(cx, bmax2.y - 0.008, barrel_z, 0.032, 0.024, 0.024, patches["metal"], ports=2))
    else:
        # Compact handguard sleeve + muzzle crown
        bms.append(_make_patch_box(cx - 0.017, cx + 0.017, 0.145, 0.215,
                                   barrel_z - 0.020, barrel_z + 0.016, patches["dark"], bevel=0.0022))

    # Rear stock mount block for `socket_stock` (at rear face of receiver)
    rear_y = bmin2.y
    bms.append(_make_patch_box(cx - 0.016, cx + 0.016, rear_y - 0.012, rear_y + 0.008,
                               -0.018, 0.028, patches["dark"], bevel=0.0018))
    stock_y = rear_y - 0.012

    # Top Picatinny rail (T)
    top_y0, top_y1 = -0.145, 0.025
    top_base_z = 0.035
    bms.append(_make_picatinny_rail(top_y0, top_y1, top_base_z, 0.021, 0.008, patches["dark"], facing_up=True))
    top_socket_y = 0.5 * (top_y0 + top_y1)
    top_socket_z = top_base_z + 0.008

    # Under rail (U)
    under_y0 = 0.155
    under_y1 = 0.220 if not cfg.get("handguard") else (bmax2.y - 0.060)
    under_base_z = barrel_z - 0.020
    bms.append(_make_picatinny_rail(under_y0, under_y1, under_base_z, 0.020, 0.007, patches["dark"], facing_up=False))
    under_socket_y = 0.5 * (under_y0 + under_y1)
    under_socket_z = under_base_z - 0.007

    all_min, all_max = _bm_bounds(bms)
    raw_len_cm = (all_max.y - all_min.y) * 100.0
    scale = cfg["target_cm"] / raw_len_cm
    origin = Vector((cx, -0.155, -0.070))
    obj = _finalize_bms_to_object(spec["id"], bms, origin, scale)

    def to_local(pt):
        return tuple((Vector(pt) - origin) * scale)

    sockets = {
        "socket_muzzle":   to_local((cx, all_max.y, barrel_z)),
        "socket_top":      to_local((cx, top_socket_y, top_socket_z)),
        "socket_under":    to_local((cx, under_socket_y, under_socket_z)),
        "socket_magazine": to_local((cx, 0.5 * (mmin.y + mmax.y), mmin.z)),
        "socket_stock":    to_local((cx, stock_y, 0.006)),
    }
    return obj, sockets, (bc, nrm, orm)


def _build_suomi_t9_smg(bank, spec, cfg):
    """Build T9 Tactical SMG (stockless, S slot) from CC0 Suomi_KP:
    slice off wooden buttstock behind receiver, replace drum mag with tactical straight 9mm
    stick mag, add ergonomic pistol grip, rear stock mount, top & under rails!"""
    parts = _import_cc0_parts(bank, "suomi")
    patches = PACK_SPECS["suomi"]["patches"]
    bc, nrm, orm = bank.make_variant_textures("suomi", cfg["tex"])

    body = parts["Body"]
    parts.pop("Magazine", None)  # Remove bulky WW2 drum mag -> replace with straight tactical stick mag

    # Slice wooden buttstock off behind receiver rear (Y = -0.150)
    _bm_slice_discard_y(body, -0.150, discard_below=True, cap=True)
    # Trim perforated barrel shroud slightly for sleek tactical SMG proportions
    _bm_stretch_y_region(body, 0.160, 0.72, above=True)

    bms = list(parts.values())
    bmin, bmax = _bm_bounds([body])
    cx = -0.0045
    barrel_z = 0.025

    # Add sculpted rear stock adapter block (for socket_stock)
    stock_y = -0.164
    bms.append(_make_patch_box(cx - 0.017, cx + 0.017, stock_y, -0.145,
                               -0.026, 0.044, patches["dark"], bevel=0.0020))

    # Add contoured pistol grip behind trigger (-0.070)
    bms.append(_make_pistol_grip(cx, -0.106, -0.022, 0.105, 0.030, 0.040, 17.5, patches["dark"]))

    # Add straight tactical 9mm stick magazine (angled slightly forward, bottom = socket_magazine)
    mag_y = 0.098
    mag_z_bot = -0.195
    bms.append(_make_patch_box(cx - 0.011, cx + 0.011, mag_y - 0.016, mag_y + 0.016,
                               mag_z_bot + 0.008, -0.015, patches["metal"], bevel=0.0014))
    # Magazine baseplate
    bms.append(_make_patch_box(cx - 0.013, cx + 0.013, mag_y - 0.019, mag_y + 0.019,
                               mag_z_bot, mag_z_bot + 0.010, patches["dark"], bevel=0.0012))

    # Top tactical Picatinny rail (T)
    top_y0, top_y1 = -0.135, 0.070
    top_base_z = 0.044
    bms.append(_make_picatinny_rail(top_y0, top_y1, top_base_z, 0.021, 0.008, patches["dark"], facing_up=True))
    top_socket_y = 0.5 * (top_y0 + top_y1)
    top_socket_z = top_base_z + 0.008

    # Under rail below perforated barrel shroud (U) — mounted flush onto shroud bottom
    under_y0, under_y1 = 0.165, bmax.y - 0.055
    under_base_z = 0.014
    bms.append(_make_picatinny_rail(under_y0, under_y1, under_base_z, 0.020, 0.007, patches["dark"], facing_up=False))
    under_socket_y = 0.5 * (under_y0 + under_y1)
    under_socket_z = under_base_z - 0.007

    all_min, all_max = _bm_bounds(bms)
    raw_len_cm = (all_max.y - all_min.y) * 100.0
    scale = cfg["target_cm"] / raw_len_cm
    origin = Vector((cx, -0.112, -0.045))
    obj = _finalize_bms_to_object(spec["id"], bms, origin, scale)

    def to_local(pt):
        return tuple((Vector(pt) - origin) * scale)

    sockets = {
        "socket_muzzle":   to_local((cx, all_max.y, barrel_z)),
        "socket_top":      to_local((cx, top_socket_y, top_socket_z)),
        "socket_under":    to_local((cx, under_socket_y, under_socket_z)),
        "socket_magazine": to_local((cx, mag_y, mag_z_bot)),
        "socket_stock":    to_local((cx, stock_y, 0.010)),
    }
    return obj, sockets, (bc, nrm, orm)


def _build_sniper_base_rifle(bank, spec, cfg):
    """Build hunting rifles (H7, H30, HM, C10) and sniper rifles (S308, TL) from leveled CC0 Sniper.
    Always removes raw Scope (scopes are separate attachments on socket_top!)."""
    parts = _import_cc0_parts(bank, "sniper")
    patches = PACK_SPECS["sniper"]["patches"]
    bc, nrm, orm = bank.make_variant_textures("sniper", cfg["tex"])

    # Remove built-in Scope (players mount att_scope_2x/4x/8x onto socket_top)
    parts.pop("Scope", None)
    mag = parts.pop("Magazine", None)
    iron = parts.pop("IronSight", None)
    flip = parts.pop("FlipFlap", None)
    barrel = parts["Barrel"]
    stock = parts["Stock"]

    bmin, bmax = _bm_bounds([barrel])
    cx = 0.5 * (bmin.x + bmax.x)  # ~-0.0046
    barrel_z = 0.032

    # Stretch barrel forward (y > 0.16)
    bar_scale = cfg.get("barrel_scale", 1.0)
    if abs(bar_scale - 1.0) > 1e-3:
        _bm_stretch_y_region(barrel, 0.165, bar_scale, above=True)
        if iron is not None:
            _bm_translate(iron, (0.0, (0.51 - 0.165) * (bar_scale - 1.0), 0.0))

    # Stretch stock butt slightly if needed
    if cfg.get("stock_scale", 1.0) != 1.0:
        _bm_stretch_y_region(stock, -0.35, cfg["stock_scale"], above=False)

    bms = list(parts.values())
    if cfg.get("keep_iron", True) and iron is not None:
        bms.append(iron)
    if flip is not None:
        bms.append(flip)

    # Magazine handling: seat neatly into receiver if G slot exists, otherwise omit for clean internal mag!
    slots = spec["slots"]
    mag_center_y = -0.150
    mag_z_bot = -0.095
    if "G" in slots and mag is not None:
        # Raw leveled Magazine was floating at Z=[-0.1244, -0.0402]; raise it +0.036m into receiver!
        _bm_translate(mag, (0.0, 0.0, 0.038))
        if cfg.get("mag_z_scale", 1.0) != 1.0:
            _bm_scale_about(mag, (cx, -0.150, -0.008), (1.0, 1.0, cfg["mag_z_scale"]))
        mmin, mmax = _bm_bounds([mag])
        mag_center_y = 0.5 * (mmin.y + mmax.y)
        mag_z_bot = mmin.z
        bms.append(mag)

    bar_min2, bar_max2 = _bm_bounds([barrel])
    stk_min, stk_max = _bm_bounds([stock])

    # Variant silhouette additions (all using Sniper's own atlas patches!)
    if cfg.get("full_wood_forend"):
        # C10 Classic: extended Mannlicher/classic full-length wooden forend + twin metal barrel bands!
        fy1 = bar_max2.y - 0.10
        bms.append(_make_patch_box(cx - 0.0135, cx + 0.0135, 0.155, fy1,
                                   -0.012, 0.024, patches["wood"], bevel=0.0038))
        for by in (0.28, fy1 - 0.016):
            bms.append(_make_patch_box(cx - 0.0155, cx + 0.0155, by, by + 0.014,
                                       -0.014, 0.044, patches["metal"], bevel=0.0012))
    if cfg.get("cheek_riser"):
        # S308 / TL precision adjustable cheek piece on stock comb
        bms.append(_make_patch_box(cx - 0.015, cx + 0.015, -0.520, -0.370,
                                   -0.018, 0.018, patches["dark"], bevel=0.0040))
        bms.append(_make_patch_box(cx - 0.011, cx + 0.011, -0.495, -0.395,
                                   -0.040, -0.016, patches["metal"], bevel=0.0010))
    if cfg.get("heavy_brake"):
        # Tank-style / tactical muzzle brake (S308, TL)
        bms.append(_make_muzzle_brake(cx, bar_max2.y - 0.006, barrel_z,
                                      cfg.get("brake_len", 0.062), 0.028, 0.026, patches["metal"], ports=2))
    if cfg.get("semi_gasblock"):
        # H30 Semi: sleek low-profile gas block + slender under-barrel gas tube
        bms.append(_make_patch_cyl((cx, 0.155, barrel_z - 0.012), (cx, 0.318, barrel_z - 0.012),
                                   0.0052, 0.0052, patches["metal"], sides=10))
        bms.append(_make_side_prism(cx, 0.0085, [
            (0.295, barrel_z - 0.018), (0.328, barrel_z - 0.018),
            (0.324, barrel_z + 0.012), (0.300, barrel_z + 0.012),
        ], patches["metal"], bevel=0.0012))

    # Top scope rail (T)
    top_y0 = -0.255
    top_y1 = -0.075 if not cfg.get("long_top_rail") else 0.060
    top_base_z = 0.041
    if "T" in slots:
        bms.append(_make_picatinny_rail(top_y0, top_y1, top_base_z, 0.021, 0.008, patches["metal"], facing_up=True))
    top_socket_y = -0.165
    top_socket_z = top_base_z + 0.008

    # Under rail / bipod rail (U)
    under_y0, under_y1 = 0.065, 0.155
    under_base_z = -0.016
    if "U" in slots:
        bms.append(_make_picatinny_rail(under_y0, under_y1, under_base_z, 0.020, 0.007, patches["dark"], facing_up=False))
    under_socket_y = 0.5 * (under_y0 + under_y1)
    under_socket_z = under_base_z - 0.007

    all_min, all_max = _bm_bounds(bms)
    raw_len_cm = (all_max.y - all_min.y) * 100.0
    scale = cfg["target_cm"] / raw_len_cm
    origin = Vector((cx, -0.305, -0.036))
    obj = _finalize_bms_to_object(spec["id"], bms, origin, scale)

    def to_local(pt):
        return tuple((Vector(pt) - origin) * scale)

    sockets = {}
    if "M" in slots:
        sockets["socket_muzzle"] = to_local((cx, all_max.y, barrel_z))
    if "T" in slots:
        sockets["socket_top"] = to_local((cx, top_socket_y, top_socket_z))
    if "U" in slots:
        sockets["socket_under"] = to_local((cx, under_socket_y, under_socket_z))
    if "G" in slots:
        sockets["socket_magazine"] = to_local((cx, mag_center_y, mag_z_bot))

    return obj, sockets, (bc, nrm, orm)


def _build_m4_variant(bank, spec, cfg):
    """Build CR-7 Carbine, AR-S Short (stockless), S24 Marksman (DMR), and BP-3 Bullpup from CC0 M4A1."""
    parts = _import_cc0_parts(bank, "m4a1")
    patches = PACK_SPECS["m4a1"]["patches"]
    bc, nrm, orm = bank.make_variant_textures("m4a1", cfg["tex"])

    # Remove tall rear carry-style iron sight parts so optics sit flush on the receiver top rail!
    for sname in ("Sight", "Sight_2", "Switch1", "Switch2"):
        if not cfg.get("keep_rear_sight", False):
            parts.pop(sname, None)

    stock = parts.get("Stock")
    barrel = parts["Barrel"]
    base = parts["Base"]
    mag = parts["Magazine"]
    cx = 0.0
    barrel_z = 0.017

    mode = cfg["mode"]
    bms = []

    if mode == "bullpup":
        # BP-3 Bullpup: rearrange M4A1 parts into a seamless, gap-free modern bullpup rifle!
        parts.pop("Stock", None)
        # Cleanly remove original M4 pistol grip below receiver (z < -0.052) before shifting Base
        geom_b = base.verts[:] + base.edges[:] + base.faces[:]
        bmesh.ops.bisect_plane(
            base, geom=geom_b,
            plane_co=Vector((0.0, 0.0, -0.052)),
            plane_no=Vector((0.0, 0.0, 1.0)),
            clear_inner=True,
            clear_outer=False,
        )
        # Shift receiver/mag assembly back by -0.155m so magazine sits behind trigger/grip!
        for k in ("Base", "Magazine", "Charging_Handle", "Firemode_Selector", "Ejector_Lid", "Ejector_2"):
            if k in parts:
                _bm_translate(parts[k], (0.0, -0.155, 0.0))
        _bm_translate(parts["Trigger"], (0.0, 0.068, 0.004))
        # Shorten & pull Barrel + quad rail back to meet the bullpup upper chassis seamlessly
        _bm_stretch_y_region(barrel, 0.30, 0.78, above=True)
        _bm_translate(barrel, (0.0, -0.118, 0.0))
        bms.extend(parts.values())
        # Continuous sculpted bullpup receiver chassis from buttpad (-0.31) through handguard (+0.08)
        bms.append(_make_side_prism(cx, 0.0195, [
            (-0.312, -0.072), (-0.115, -0.056), (-0.015, -0.036), (0.095, -0.022),
            (0.095,  0.045),  (-0.295,  0.045), (-0.312,  0.032),
        ], patches["dark"], bevel=0.0038))
        # Contoured rubber buttpad at rear
        bms.append(_make_side_prism(cx, 0.0205, [
            (-0.324, -0.082), (-0.308, -0.078), (-0.308, 0.042), (-0.322, 0.038),
        ], patches["metal"], bevel=0.0024))
        # Forward bullpup smooth lofted pistol grip + full-finger trigger guard
        bms.append(_make_pistol_grip(cx, 0.008, -0.026, 0.110, 0.030, 0.039, 16.5, patches["dark"]))
        bms.append(_make_patch_box(-0.011, 0.011, 0.012, 0.092, -0.072, -0.063, patches["dark"], bevel=0.0012))
        bms.append(_make_patch_box(-0.011, 0.011, 0.082, 0.092, -0.072, -0.016, patches["dark"], bevel=0.0012))
        # Full-length elevated bullpup top optic rail (T)
        bms.append(_make_picatinny_rail(-0.245, 0.170, 0.045, 0.022, 0.010, patches["metal"], facing_up=True))
        top_socket_y, top_socket_z = -0.025, 0.055
        # Compact under-rail ahead of grip (U)
        bms.append(_make_picatinny_rail(0.095, 0.205, -0.014, 0.020, 0.007, patches["metal"], facing_up=False))
        under_socket_y, under_socket_z = 0.150, -0.021
        origin_pt = Vector((cx, 0.002, -0.045))
    else:
        if mode == "short_s":
            # AR-S Short: remove Stock (S slot!), shorten barrel & handguard significantly!
            parts.pop("Stock", None)
            _bm_stretch_y_region(barrel, 0.110, 0.56, above=True)
            bms.extend(parts.values())
            # Flush rear stock mount block extending cleanly into receiver back (-0.146 .. -0.116)
            stock_y = -0.146
            bms.append(_make_patch_box(-0.0165, 0.0165, stock_y, -0.116, -0.018, 0.040, patches["metal"], bevel=0.0018))
            top_socket_y, top_socket_z = -0.018, 0.051
            under_socket_y, under_socket_z = 0.195, -0.012
            origin_pt = Vector((cx, -0.068, -0.045))
        elif mode == "dmr":
            # S24 Marksman: long free-float DMR barrel + muzzle brake + sculpted precision A2/PRS stock + 20rd mag!
            parts.pop("Stock", None)
            _bm_stretch_y_region(barrel, 0.120, 1.38, above=True)
            _bm_scale_about(mag, (cx, 0.058, 0.0), (1.0, 1.0, 0.72))  # 20-rd DMR box mag
            bms.extend(parts.values())
            # Sculpted tapered precision marksman stock (slim neck -> cheek comb -> angled lower edge -> buttpad)
            bms.append(_make_side_prism(cx, 0.016, [
                (-0.375, -0.098), (-0.132, -0.014), (-0.132, 0.036),
                (-0.375,  0.038),
            ], patches["dark"], bevel=0.0042))
            # Contoured cheek riser + rubber buttpad
            bms.append(_make_side_prism(cx, 0.017, [
                (-0.340, 0.030), (-0.215, 0.030), (-0.225, 0.048), (-0.335, 0.048),
            ], patches["metal"], bevel=0.0030))
            bms.append(_make_side_prism(cx, 0.0175, [
                (-0.388, -0.102), (-0.372, -0.098), (-0.372, 0.038), (-0.386, 0.036),
            ], patches["metal"], bevel=0.0025))
            bar_min2, bar_max2 = _bm_bounds([barrel])
            bms.append(_make_muzzle_brake(cx, bar_max2.y - 0.008, barrel_z, 0.052, 0.026, 0.024, patches["metal"], ports=2))
            top_socket_y, top_socket_z = -0.015, 0.051
            under_socket_y, under_socket_z = 0.280, -0.012
            origin_pt = Vector((cx, -0.068, -0.045))
        else:
            # CR-7 Carbine: classic clean M4A1 carbine proportions
            bms.extend(parts.values())
            top_socket_y, top_socket_z = -0.018, 0.051
            under_socket_y, under_socket_z = 0.235, -0.012
            origin_pt = Vector((cx, -0.068, -0.045))

    all_min, all_max = _bm_bounds(bms)
    mag_y, mag_z = _bm_mag_bottom_yz(mag)
    raw_len_cm = (all_max.y - all_min.y) * 100.0
    scale = cfg["target_cm"] / raw_len_cm
    obj = _finalize_bms_to_object(spec["id"], bms, origin_pt, scale)

    def to_local(pt):
        return tuple((Vector(pt) - origin_pt) * scale)

    slots = spec["slots"]
    sockets = {}
    if "M" in slots:
        sockets["socket_muzzle"] = to_local((cx, all_max.y, barrel_z))
    if "T" in slots:
        sockets["socket_top"] = to_local((cx, top_socket_y, top_socket_z))
    if "U" in slots:
        sockets["socket_under"] = to_local((cx, under_socket_y, under_socket_z))
    if "G" in slots:
        sockets["socket_magazine"] = to_local((cx, mag_y, mag_z))
    if "S" in slots:
        sockets["socket_stock"] = to_local((cx, -0.146, 0.014))

    return obj, sockets, (bc, nrm, orm)


def _build_ak_variant(bank, spec, cfg):
    """Build KR-62 Rifle (7.62), KR-5 Rifle (5.56 tactical), and DR Semi Sniper (SVD-style) from CC0 AK-47."""
    parts = _import_cc0_parts(bank, "ak47")
    patches = PACK_SPECS["ak47"]["patches"]
    bc, nrm, orm = bank.make_variant_textures("ak47", cfg["tex"])

    ak = parts["AK_47"]
    mag = parts["Magazine"]
    cx = -0.0025
    barrel_z = 0.005

    mode = cfg["mode"]
    if mode == "svd":
        # DR Semi Sniper: long sniper barrel + extended handguard + shorter 10-rd sniper mag + skeletonized sniper stock!
        _bm_stretch_y_region(ak, 0.025, 1.72, above=True)
        _bm_stretch_y_region(ak, -0.340, 1.18, above=False)
        _bm_scale_about(mag, (cx, -0.115, -0.032), (1.0, 0.88, 0.56))
    elif mode == "kr5":
        # KR-5 5.56 tactical AK: modern polymer furniture, slightly straighter/slimmer 5.56 mag + muzzle brake
        _bm_stretch_y_region(ak, 0.060, 1.04, above=True)
        _bm_scale_about(mag, (cx, -0.115, -0.032), (0.94, 0.88, 0.94))
    else:
        # KR-62 classic 7.62 wood AK-47
        _bm_stretch_y_region(ak, 0.060, 1.12, above=True)

    bms = list(parts.values())
    amin, amax = _bm_bounds([ak])

    if mode == "svd":
        # Long slotted sniper flash hider + contoured SVD cheek rest pad + top scope mount rail (NO U slot!)
        bms.append(_make_muzzle_brake(cx, amax.y - 0.008, barrel_z, 0.072, 0.022, 0.022, patches["metal"], ports=3))
        bms.append(_make_side_prism(cx, 0.0145, [
            (-0.515, -0.020), (-0.390, -0.014), (-0.402, 0.008), (-0.505, 0.006),
        ], patches["dark"], bevel=0.0042))
    elif mode == "kr5":
        # Modern tactical muzzle brake + lower handguard rail
        bms.append(_make_muzzle_brake(cx, amax.y - 0.006, barrel_z, 0.044, 0.024, 0.022, patches["metal"], ports=2))

    # Top dustcover Picatinny rail (T)
    top_y0, top_y1 = -0.310, -0.115
    top_base_z = 0.032
    bms.append(_make_picatinny_rail(top_y0, top_y1, top_base_z, 0.021, 0.008, patches["metal"], facing_up=True))
    top_socket_y = 0.5 * (top_y0 + top_y1)
    top_socket_z = top_base_z + 0.008

    # Under-handguard Picatinny rail (U) for KR-5 and KR-62
    under_y0, under_y1 = -0.015, 0.085
    under_base_z = -0.036
    slots = spec["slots"]
    if "U" in slots:
        bms.append(_make_picatinny_rail(under_y0, under_y1, under_base_z, 0.020, 0.007, patches["dark"], facing_up=False))
    under_socket_y = 0.5 * (under_y0 + under_y1)
    under_socket_z = under_base_z - 0.007

    all_min, all_max = _bm_bounds(bms)
    mag_y, mag_z = _bm_mag_bottom_yz(mag)
    raw_len_cm = (all_max.y - all_min.y) * 100.0
    scale = cfg["target_cm"] / raw_len_cm
    origin_pt = Vector((cx, -0.295, -0.055))
    obj = _finalize_bms_to_object(spec["id"], bms, origin_pt, scale)

    def to_local(pt):
        return tuple((Vector(pt) - origin_pt) * scale)

    sockets = {}
    if "M" in slots:
        sockets["socket_muzzle"] = to_local((cx, all_max.y, barrel_z))
    if "T" in slots:
        sockets["socket_top"] = to_local((cx, top_socket_y, top_socket_z))
    if "U" in slots:
        sockets["socket_under"] = to_local((cx, under_socket_y, under_socket_z))
    if "G" in slots:
        sockets["socket_magazine"] = to_local((cx, mag_y, mag_z))

    return obj, sockets, (bc, nrm, orm)


def _build_shotgun_variant(bank, spec, cfg):
    """Build all 4 pump shotguns (SG-6, SG-5, SG-S short stockless, SG-T tactical) from CC0 Shotgun."""
    parts = _import_cc0_parts(bank, "shotgun")
    patches = PACK_SPECS["shotgun"]["patches"]
    bc, nrm, orm = bank.make_variant_textures("shotgun", cfg["tex"])

    sg = parts["Shotgun"]
    fore = parts["Fore_Stock"]
    cx = -0.001
    barrel_z = 0.028

    mode = cfg["mode"]
    if mode == "short_s":
        # SG-S Short: slice off wooden buttstock behind receiver (-0.438) & shorten breaching barrel!
        _bm_slice_discard_y(sg, -0.438, discard_below=True, cap=True)
        _bm_stretch_y_region(sg, 0.145, 0.34, above=True)
    elif mode == "field":
        # SG-5 Field: longer bird/hunting barrel
        _bm_stretch_y_region(sg, 0.150, 1.18, above=True)
    elif mode == "tactical":
        # SG-T Tactical: compact combat barrel
        _bm_stretch_y_region(sg, 0.150, 0.88, above=True)
    else:
        # SG-6 Police/Riot: slightly trimmer 20" riot barrel
        _bm_stretch_y_region(sg, 0.150, 0.94, above=True)

    bms = list(parts.values())
    smin, smax = _bm_bounds([sg])
    fmin, fmax = _bm_bounds([fore])

    if mode == "short_s":
        # Add pistol grip + rear stock mount adapter plate (for S slot)
        stock_y = -0.456
        bms.append(_make_patch_box(cx - 0.017, cx + 0.017, stock_y, -0.434,
                                   -0.026, 0.044, patches["metal"], bevel=0.0020))
        bms.append(_make_pistol_grip(cx, -0.422, -0.022, 0.112, 0.031, 0.042, 18.0, patches["dark"]))
    elif mode == "field":
        # Ventilated hunting rib along top of barrel!
        bms.append(_make_patch_box(cx - 0.0055, cx + 0.0055, -0.175, smax.y - 0.012,
                                   0.042, 0.049, patches["metal"], bevel=0.0006))
    elif mode == "tactical":
        # Tactical ventilated top barrel heat-shield + breaching choke + visible side-saddle shells!
        bms.append(_make_patch_cyl((cx, -0.165, barrel_z + 0.006), (cx, smax.y - 0.065, barrel_z + 0.006),
                                   0.017, 0.016, patches["dark"], sides=14))
        # Breaching stand-off muzzle ring
        bms.append(_make_patch_cyl((cx, smax.y - 0.025, barrel_z), (cx, smax.y + 0.010, barrel_z),
                                   0.015, 0.015, patches["metal"], sides=12))
        # Side shell carrier on left side (-X) + subtle tactical ghost-ring front sight post
        bms.append(_make_patch_box(cx - 0.006, cx + 0.006, smax.y - 0.036, smax.y - 0.016,
                                   barrel_z + 0.010, barrel_z + 0.028, patches["dark"], bevel=0.0008))
        bms.append(_make_patch_box(-0.028, -0.020, -0.345, -0.225, -0.015, 0.032, patches["dark"], bevel=0.0012))
        for i in range(4):
            sy = -0.325 + i * 0.026
            bms.append(_make_patch_cyl((-0.029, sy, -0.022), (-0.029, sy, 0.034),
                                       0.0085, 0.0085, patches["wood"], sides=10))

    slots = spec["slots"]
    # Top rail on receiver (T)
    top_y0 = -0.355
    top_y1 = -0.195 if mode != "tactical" else -0.165
    top_base_z = 0.046
    if "T" in slots:
        bms.append(_make_picatinny_rail(top_y0, top_y1, top_base_z, 0.021, 0.007, patches["metal"], facing_up=True))
    top_socket_y = 0.5 * (top_y0 + top_y1)
    top_socket_z = top_base_z + 0.007

    # Under rail (U): on forend bottom or mag-tube clamp
    under_y0 = fmin.y + 0.025
    under_y1 = fmax.y - 0.025
    under_base_z = fmin.z + 0.002
    if "U" in slots:
        bms.append(_make_picatinny_rail(under_y0, under_y1, under_base_z, 0.020, 0.007, patches["dark"], facing_up=False))
    under_socket_y = 0.5 * (under_y0 + under_y1)
    under_socket_z = under_base_z - 0.007

    all_min, all_max = _bm_bounds(bms)
    raw_len_cm = (all_max.y - all_min.y) * 100.0
    scale = cfg["target_cm"] / raw_len_cm
    origin_pt = Vector((cx, -0.455 if mode != "short_s" else -0.432, -0.044))
    obj = _finalize_bms_to_object(spec["id"], bms, origin_pt, scale)

    def to_local(pt):
        return tuple((Vector(pt) - origin_pt) * scale)

    sockets = {}
    if "M" in slots:
        sockets["socket_muzzle"] = to_local((cx, all_max.y, barrel_z))
    if "T" in slots:
        sockets["socket_top"] = to_local((cx, top_socket_y, top_socket_z))
    if "U" in slots:
        sockets["socket_under"] = to_local((cx, under_socket_y, under_socket_z))
    if "S" in slots:
        sockets["socket_stock"] = to_local((cx, -0.456, 0.012))

    return obj, sockets, (bc, nrm, orm)


def _build_pack_missing_gun(bank, spec, cfg, master_sheet):
    """Build revolvers (4), double shotguns (4), and L9 lever-action from Round 4 geometry
    wrapped in CC0 Master Photo Texture Sheet and Cycles-baked to a fresh 1K atlas + AO."""
    _clear_scene()
    piece = spec["fn"](spec)
    obj = _build_rp_piece_mesh_with_semantic_uv(piece, master_sheet, override_map=cfg.get("override"))
    bc, nrm, orm = _bake_cc0_atlas_from_master(obj, master_sheet, spec["id"])
    return obj, dict(piece.sockets), (bc, nrm, orm)


# ============================================================ ATTACHMENT BUILDERS (13 ATTACHMENTS)

def _style_a_bounds(att_id: str):
    """Read exact Style A attachment bounds (Blender X,Y,Z) to verify +/-3 cm contract."""
    _clear_scene()
    bpy.ops.import_scene.gltf(filepath=str(STYLE_A_ITEMS / f"{att_id}.glb"))
    pts = []
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            mw = o.matrix_world
            for v in o.data.vertices:
                pts.append(mw @ v.co)
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    _clear_scene()
    return mn, mx


def _build_sniper_scope_attachment(bank, spec, target_xyz, style):
    """Extract Sniper.fbx's Scope mesh, scale cleanly to Style A dimensions (origin = rail mount bottom Z=0)."""
    parts = _import_cc0_parts(bank, "sniper")
    patches = PACK_SPECS["sniper"]["patches"]
    bc, nrm, orm = bank.make_variant_textures("sniper", style)

    scope = parts["Scope"]
    smin, smax = _bm_bounds([scope])
    cx = 0.5 * (smin.x + smax.x)
    cy = 0.5 * (smin.y + smax.y)
    # Shift so bottom of scope rings sits at Z = 0, centered on X=0, Y=0
    _bm_translate(scope, (-cx, -cy, -smin.z))

    raw_x = smax.x - smin.x
    raw_y = smax.y - smin.y
    raw_z = smax.z - smin.z
    tx, ty, tz = target_xyz
    _bm_scale_about(scope, (0.0, 0.0, 0.0), (tx / raw_x, ty / raw_y, tz / raw_z))

    # Add a crisp rail clamp base bar at Z=0..0.008 so it grabs any Picatinny rail flush
    clamp = _make_patch_box(-0.012, 0.012, -ty * 0.24, ty * 0.24, 0.0, 0.010, patches["metal"], bevel=0.0010)
    bms = [scope, clamp]
    obj = _finalize_bms_to_object(spec["id"], bms, Vector((0.0, 0.0, 0.0)), 1.0)
    return obj, {}, (bc, nrm, orm)


def _build_baked_attachment(bank, spec, master_sheet):
    """Build remaining 10 attachments from Round 4 geometry + CC0 Master Photo Texture Sheet + Cycles AO."""
    _clear_scene()
    piece = rp.build_attachment(spec)
    obj = _build_rp_piece_mesh_with_semantic_uv(piece, master_sheet)
    bc, nrm, orm = _bake_cc0_atlas_from_master(obj, master_sheet, spec["id"])
    return obj, {}, (bc, nrm, orm)


# ============================================================ 35 GUN RECIPES

GUN_RECIPES = {
    # 1. Pistols (5) — 17~24 cm (hx45 up to 26 cm)
    "gun_p9_compact": {
        "base": "Makarov", "builder": _build_makarov_variant, "target_cm": 18.2,
        "front_scale": 0.96, "dustcover_extend": False, "beavertail": False,
        "tex": {"stock_mode": "black_polymer", "metal_mode": "black_tactical"},
    },
    "gun_k17_service": {
        "base": "Makarov", "builder": _build_makarov_variant, "target_cm": 21.2,
        "front_scale": 1.24, "dustcover_extend": True, "beavertail": True,
        "tex": {"stock_mode": "grey_polymer", "metal_mode": "blued"},
    },
    "gun_k45_military": {
        "base": "Makarov", "builder": _build_makarov_variant, "target_cm": 22.8,
        "front_scale": 1.32, "slide_x_scale": 1.12, "slide_z_scale": 1.10,
        "dustcover_extend": True, "beavertail": True,
        "tex": {"stock_mode": "walnut_red", "metal_mode": "parkerized"},
    },
    "gun_ds9_target": {
        "base": "Luger", "builder": _build_luger_variant, "target_cm": 23.4,
        "barrel_scale": 1.22, "heavy_shroud": False,
        "tex": {"stock_mode": "walnut_dark", "metal_mode": "stainless"},
    },
    "gun_hx45_heavy": {
        "base": "Luger", "builder": _build_luger_variant, "target_cm": 25.0,
        "barrel_scale": 1.35, "heavy_shroud": True,
        "tex": {"stock_mode": "black_polymer", "metal_mode": "fde_cerakote"},
    },

    # 2. Revolvers (4) — Round 4 geometry + CC0 Master Photo Atlas (baked 1K + AO)
    "gun_r6_snub": {
        "base": "4회차+CC0재질", "builder": _build_pack_missing_gun,
        "override": {"steel_blued": "steel_blued", "grip_wood": "wood_dark"},
    },
    "gun_r6_service": {
        "base": "4회차+CC0재질", "builder": _build_pack_missing_gun,
        "override": {"steel_blued": "steel_park", "grip_wood": "wood_walnut"},
    },
    "gun_r8_longbarrel": {
        "base": "4회차+CC0재질", "builder": _build_pack_missing_gun,
        "override": {"steel_bright": "steel_bright", "steel_worn": "steel_bright", "grip_rubber": "rubber"},
    },
    "gun_rx_hunter": {
        "base": "4회차+CC0재질", "builder": _build_pack_missing_gun,
        "override": {"steel_black": "steel_black", "steel_blued": "steel_black", "grip_wood": "wood_light"},
    },

    # 3. SMGs (4) — 35~65 cm (q9 28~38 cm); V9, T9, C45 are stockless (S slot)
    "gun_v9_compact": {
        "base": "Grease_Gun", "builder": _build_grease_smg, "target_cm": 39.5,
        "barrel_scale": 0.54, "mag_z_scale": 0.78, "handguard": False,
        "tex": {"metal_mode": "black_tactical"},
    },
    "gun_t9_tactical": {
        "base": "Suomi_KP", "builder": _build_suomi_t9_smg, "target_cm": 49.5,
        "tex": {"stock_mode": "black_polymer", "metal_mode": "parkerized"},
    },
    "gun_c45_smg": {
        "base": "Grease_Gun", "builder": _build_grease_smg, "target_cm": 54.0,
        "barrel_scale": 1.12, "mag_z_scale": 1.04, "handguard": True,
        "tex": {"metal_mode": "od_cerakote"},
    },
    "gun_q9_machine_pistol": {
        "base": "Makarov", "builder": _build_makarov_variant, "target_cm": 33.5,
        "front_scale": 1.15, "extended_mag": True, "q9_shroud": True, "beavertail": True,
        "tex": {"stock_mode": "black_polymer", "metal_mode": "blued"},
    },

    # 4. Hunting Rifles (5) — 100~118 cm
    "gun_h7_bolt": {
        "base": "Sniper+Shotgun나무", "builder": _build_sniper_base_rifle, "target_cm": 108.5,
        "barrel_scale": 1.00, "keep_iron": True,
        "tex": {"stock_mode": "walnut_transplant", "metal_mode": "blued"},
    },
    "gun_l9_lever": {
        "base": "4회차+CC0재질", "builder": _build_pack_missing_gun,
        "override": {"wood_walnut": "wood_walnut", "steel_blued": "steel_blued", "brass": "brass"},
    },
    "gun_h30_semi": {
        "base": "Sniper+Shotgun나무", "builder": _build_sniper_base_rifle, "target_cm": 105.5,
        "barrel_scale": 0.90, "mag_z_scale": 0.85, "semi_gasblock": True, "keep_iron": True,
        "tex": {"stock_mode": "walnut_red_transplant", "metal_mode": "parkerized"},
    },
    "gun_hm_mountain": {
        "base": "Sniper", "builder": _build_sniper_base_rifle, "target_cm": 102.0,
        "barrel_scale": 0.84, "keep_iron": False,
        "tex": {"stock_mode": "keep", "metal_mode": "stainless"},
    },
    "gun_c10_classic": {
        "base": "Sniper+Shotgun나무", "builder": _build_sniper_base_rifle, "target_cm": 114.0,
        "barrel_scale": 1.12, "full_wood_forend": True, "keep_iron": True,
        "tex": {"stock_mode": "birch_transplant", "metal_mode": "aged_worn"},
    },

    # 5. Sniper Rifles (4) — 105~125 cm
    "gun_s308_precision": {
        "base": "Sniper", "builder": _build_sniper_base_rifle, "target_cm": 116.5,
        "barrel_scale": 1.08, "cheek_riser": True, "heavy_brake": True, "brake_len": 0.056,
        "long_top_rail": True, "keep_iron": False,
        "tex": {"stock_mode": "black_polymer", "metal_mode": "black_tactical"},
    },
    "gun_s24_marksman": {
        "base": "M4A1", "builder": _build_m4_variant, "mode": "dmr", "target_cm": 110.5,
        "tex": {"poly_mode": "fde", "metal_mode": "parkerized"},
    },
    "gun_dr_semi_sniper": {
        "base": "AK-47", "builder": _build_ak_variant, "mode": "svd", "target_cm": 120.5,
        "tex": {"stock_mode": "walnut_dark", "metal_mode": "parkerized"},
    },
    "gun_tl_longshot": {
        "base": "Sniper", "builder": _build_sniper_base_rifle, "target_cm": 123.0,
        "barrel_scale": 1.24, "stock_scale": 1.08, "cheek_riser": True, "heavy_brake": True,
        "brake_len": 0.072, "long_top_rail": True, "keep_iron": False,
        "tex": {"stock_mode": "fde_polymer", "metal_mode": "parkerized"},
    },

    # 6. Assault Rifles (5) — 85~100 cm (bp3 68~78, ars 50~65 stockless)
    "gun_cr7_carbine": {
        "base": "M4A1", "builder": _build_m4_variant, "mode": "carbine", "target_cm": 88.5,
        "tex": {"poly_mode": "black_matte", "metal_mode": "black_tactical"},
    },
    "gun_kr5_rifle": {
        "base": "AK-47", "builder": _build_ak_variant, "mode": "kr5", "target_cm": 92.5,
        "tex": {"stock_mode": "od_polymer", "metal_mode": "black_tactical"},
    },
    "gun_bp3_bullpup": {
        "base": "M4A1(불펍)", "builder": _build_m4_variant, "mode": "bullpup", "target_cm": 73.5,
        "tex": {"poly_mode": "od", "metal_mode": "black_tactical"},
    },
    "gun_ars_short": {
        "base": "M4A1", "builder": _build_m4_variant, "mode": "short_s", "target_cm": 56.5,
        "tex": {"poly_mode": "fde", "metal_mode": "parkerized"},
    },
    "gun_kr62_rifle": {
        "base": "AK-47", "builder": _build_ak_variant, "mode": "kr62", "target_cm": 95.5,
        "tex": {"stock_mode": "walnut_red", "metal_mode": "blued"},
    },

    # 7. Pump Shotguns (4) — 95~108 cm (sgs 60~72 stockless)
    "gun_sg6_pump": {
        "base": "Shotgun", "builder": _build_shotgun_variant, "mode": "riot", "target_cm": 101.5,
        "tex": {"stock_mode": "walnut_dark", "metal_mode": "blued"},
    },
    "gun_sg5_field": {
        "base": "Shotgun", "builder": _build_shotgun_variant, "mode": "field", "target_cm": 106.5,
        "tex": {"stock_mode": "wood_warm", "metal_mode": "parkerized"},
    },
    "gun_sgs_short": {
        "base": "Shotgun", "builder": _build_shotgun_variant, "mode": "short_s", "target_cm": 65.5,
        "tex": {"stock_mode": "black_polymer", "metal_mode": "black_tactical"},
    },
    "gun_sgt_tactical": {
        "base": "Shotgun", "builder": _build_shotgun_variant, "mode": "tactical", "target_cm": 98.5,
        "tex": {"stock_mode": "black_polymer", "metal_mode": "aged_worn"},
    },

    # 8. Double Shotguns (4) — Round 4 geometry + CC0 Master Photo Atlas (baked 1K + AO)
    "gun_db_side_by_side": {
        "base": "4회차+CC0재질", "builder": _build_pack_missing_gun,
        "override": {"wood_walnut": "wood_walnut", "steel_blued": "steel_blued"},
    },
    "gun_db_over_under": {
        "base": "4회차+CC0재질", "builder": _build_pack_missing_gun,
        "override": {"wood_walnut": "wood_light", "steel_worn": "steel_bright", "steel_blued": "steel_blued"},
    },
    "gun_db_sawn_off": {
        "base": "4회차+CC0재질", "builder": _build_pack_missing_gun,
        "override": {"wood_dark": "wood_dark", "steel_aged": "steel_aged", "leather_wrap": "leather_wrap"},
    },
    "gun_db_coach": {
        "base": "4회차+CC0재질", "builder": _build_pack_missing_gun,
        "override": {"wood_walnut": "grip_wood", "steel_park": "steel_park", "steel_blued": "steel_black"},
    },
}

SCOPE_ATT_CFGS = {
    "att_scope_2x": ((0.044, 0.130, 0.062), {"metal_mode": "black_tactical"}),
    "att_scope_4x": ((0.048, 0.224, 0.068), {"metal_mode": "parkerized"}),
    "att_scope_8x": ((0.056, 0.312, 0.076), {"metal_mode": "blued"}),
}


# ============================================================ BUILD PIPELINE

def build_all(bank: CC0TextureBank, only_set=None):
    CC0_ITEMS.mkdir(parents=True, exist_ok=True)
    master_sheet = None
    built = 0

    def get_master():
        nonlocal master_sheet
        if master_sheet is None:
            master_sheet = _build_master_material_sheet(bank)
        return master_sheet

    for spec in rp.GUN_SPECS:
        gid = spec["id"]
        if only_set and gid not in only_set:
            continue
        cfg = GUN_RECIPES[gid]
        if cfg["builder"] is _build_pack_missing_gun:
            obj, sockets, (bc, nrm, orm) = _build_pack_missing_gun(bank, spec, cfg, get_master())
        else:
            obj, sockets, (bc, nrm, orm) = cfg["builder"](bank, spec, cfg)

        mat = _make_pbr_material(f"cc0_{gid}", bc, nrm, orm)
        out_path = CC0_ITEMS / f"{gid}.glb"
        tris = _export_cc0_glb(obj, sockets, mat, out_path, MAX_TRIS_GUN)
        size_kb = out_path.stat().st_size / 1024.0
        print(f"[BUILD-CC0] {gid:24s} base={cfg['base']:18s} tris={tris:5d} size={size_kb:6.1f}KB sockets={sorted(sockets.keys())}")
        built += 1

    for spec in rp.ATT_SPECS:
        aid = spec["id"]
        if only_set and aid not in only_set:
            continue
        if aid in SCOPE_ATT_CFGS:
            target_xyz, style = SCOPE_ATT_CFGS[aid]
            obj, sockets, (bc, nrm, orm) = _build_sniper_scope_attachment(bank, spec, target_xyz, style)
            base_label = "Sniper조준경"
        else:
            obj, sockets, (bc, nrm, orm) = _build_baked_attachment(bank, spec, get_master())
            base_label = "4회차+CC0재질"

        mat = _make_pbr_material(f"cc0_{aid}", bc, nrm, orm)
        out_path = CC0_ITEMS / f"{aid}.glb"
        tris = _export_cc0_glb(obj, sockets, mat, out_path, MAX_TRIS_ATT)
        size_kb = out_path.stat().st_size / 1024.0
        print(f"[BUILD-CC0] {aid:24s} base={base_label:18s} tris={tris:5d} size={size_kb:6.1f}KB")
        built += 1

    print(f"[BUILD-CC0] Finished building {built} models.")


# ============================================================ STRICT GLB VERIFICATION

def _parse_jpeg_size(buf: bytes):
    """Parse JPEG SOF0/SOF1/SOF2 marker to return (width, height)."""
    if len(buf) < 4 or buf[0] != 0xFF or buf[1] != 0xD8:
        raise ValueError("Not a valid JPEG stream")
    i = 2
    while i + 9 < len(buf):
        if buf[i] != 0xFF:
            i += 1
            continue
        while i < len(buf) and buf[i] == 0xFF:
            i += 1
        if i >= len(buf):
            break
        marker = buf[i]
        i += 1
        if marker in (0xD8, 0xD9) or (0xD0 <= marker <= 0xD7):
            continue
        if i + 2 > len(buf):
            break
        seg_len = struct.unpack_from(">H", buf, i)[0]
        if marker in (0xC0, 0xC1, 0xC2):
            h, w = struct.unpack_from(">HH", buf, i + 3)
            return w, h
        i += seg_len
    raise ValueError("JPEG SOF marker not found")


def _inspect_glb_binary(path: Path):
    raw = path.read_bytes()
    magic, ver, length = struct.unpack_from("<4sII", raw, 0)
    if magic != b"glTF":
        raise RuntimeError(f"{path.name}: invalid GLB magic")
    j_len, j_type = struct.unpack_from("<II", raw, 12)
    j = json.loads(raw[20:20 + j_len].decode("utf-8"))
    bin_off = 20 + j_len
    b_len, b_type = struct.unpack_from("<II", raw, bin_off)
    bin_chunk = raw[bin_off + 8:bin_off + 8 + b_len]

    meshes = j.get("meshes", [])
    if len(meshes) != 1 or len(meshes[0].get("primitives", [])) != 1:
        raise RuntimeError(f"{path.name}: expected 1 mesh / 1 primitive, got {len(meshes)}")
    prim = meshes[0]["primitives"][0]
    attrs = prim.get("attributes", {})
    if any(k.startswith("COLOR_") for k in attrs):
        raise RuntimeError(f"{path.name}: forbidden vertex color attribute found: {list(attrs.keys())}")

    mats = j.get("materials", [])
    if len(mats) != 1:
        raise RuntimeError(f"{path.name}: expected 1 material, got {len(mats)}")
    m0 = mats[0]
    pbr = m0.get("pbrMetallicRoughness", {})
    if "baseColorTexture" not in pbr or "metallicRoughnessTexture" not in pbr or "normalTexture" not in m0:
        raise RuntimeError(f"{path.name}: missing required PBR textures in material: {m0}")

    images = j.get("images", [])
    if len(images) != 3:
        raise RuntimeError(f"{path.name}: expected exactly 3 images, got {len(images)}: {images}")
    img_info = []
    bvs = j.get("bufferViews", [])
    for im in images:
        if im.get("mimeType") != "image/jpeg":
            raise RuntimeError(f"{path.name}: image {im.get('name')} mimeType={im.get('mimeType')} != image/jpeg")
        bv = bvs[im["bufferView"]]
        off = bv.get("byteOffset", 0)
        sub = bin_chunk[off:off + bv["byteLength"]]
        iw, ih = _parse_jpeg_size(sub)
        if iw != TEX_SIZE or ih != TEX_SIZE:
            raise RuntimeError(f"{path.name}: image {im.get('name')} size {iw}x{ih} != {TEX_SIZE}x{TEX_SIZE}")
        img_info.append((im.get("name", "?"), iw, ih, im["mimeType"]))

    # Triangle count from indices accessor
    acc = j["accessors"][prim["indices"]] if "indices" in prim else j["accessors"][attrs["POSITION"]]
    tris = acc["count"] // 3
    return {"tris": tris, "images": img_info, "bytes": len(raw)}


def verify_all(only_set=None):
    all_expected_files = [f"{s['id']}.glb" for s in rp.GUN_SPECS] + [f"{s['id']}.glb" for s in rp.ATT_SPECS]
    if not only_set:
        existing = sorted(p.name for p in CC0_ITEMS.glob("*.glb"))
        if sorted(all_expected_files) != existing:
            missing = set(all_expected_files) - set(existing)
            extra = set(existing) - set(all_expected_files)
            raise RuntimeError(f"GLB file set mismatch! missing={sorted(missing)} extra={sorted(extra)}")

    reports = {"guns": [], "attachments": [], "total_bytes": 0, "max_tris_gun": 0, "max_tris_att": 0}

    for spec in rp.GUN_SPECS:
        gid = spec["id"]
        if only_set and gid not in only_set:
            continue
        path = CC0_ITEMS / f"{gid}.glb"
        info = _inspect_glb_binary(path)
        if info["tris"] > MAX_TRIS_GUN:
            raise RuntimeError(f"{gid}: tris {info['tris']} > {MAX_TRIS_GUN}")

        # Re-import in Blender to verify single mesh, zero vertex colors, bounds, length range, sockets
        _clear_scene()
        bpy.ops.import_scene.gltf(filepath=str(path))
        meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
        empties = [o for o in bpy.context.scene.objects if o.type == "EMPTY"]
        if len(meshes) != 1:
            raise RuntimeError(f"{gid}: re-import found {len(meshes)} meshes")
        m = meshes[0]
        if len(m.data.materials) != 1:
            raise RuntimeError(f"{gid}: re-import found {len(m.data.materials)} materials")
        if len(m.data.color_attributes) != 0:
            raise RuntimeError(f"{gid}: re-import has vertex colors: {[c.name for c in m.data.color_attributes]}")

        found_sockets = set()
        for emp in empties:
            base = emp.name.split(".")[0]
            if emp.parent != m:
                raise RuntimeError(f"{gid}: socket '{base}' not child of mesh")
            found_sockets.add(base)
        exp_sockets = rp.expected_socket_set(spec)
        if found_sockets != exp_sockets:
            raise RuntimeError(f"{gid}: sockets {sorted(found_sockets)} != expected {sorted(exp_sockets)}")

        mw = m.matrix_world
        pts = [mw @ v.co for v in m.data.vertices]
        mn_y, mx_y = min(p.y for p in pts), max(p.y for p in pts)
        len_cm = (mx_y - mn_y) * 100.0
        min_cm, max_cm = rp.gun_length_range_cm(spec)
        if not (min_cm <= len_cm <= max_cm):
            raise RuntimeError(f"{gid}: length {len_cm:.1f} cm outside [{min_cm:.0f}, {max_cm:.0f}] cm")

        reports["guns"].append({
            "id": gid,
            "base": GUN_RECIPES[gid]["base"],
            "cat": spec["cat"],
            "length_cm": round(len_cm, 1),
            "range_cm": [min_cm, max_cm],
            "tris": info["tris"],
            "sockets": sorted(found_sockets),
            "bytes": info["bytes"],
        })
        reports["total_bytes"] += info["bytes"]
        reports["max_tris_gun"] = max(reports["max_tris_gun"], info["tris"])

    for spec in rp.ATT_SPECS:
        aid = spec["id"]
        if only_set and aid not in only_set:
            continue
        path = CC0_ITEMS / f"{aid}.glb"
        info = _inspect_glb_binary(path)
        if info["tris"] > MAX_TRIS_ATT:
            raise RuntimeError(f"{aid}: tris {info['tris']} > {MAX_TRIS_ATT}")

        sa_min, sa_max = _style_a_bounds(aid)
        sa_sz = sa_max - sa_min

        _clear_scene()
        bpy.ops.import_scene.gltf(filepath=str(path))
        meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
        if len(meshes) != 1:
            raise RuntimeError(f"{aid}: re-import found {len(meshes)} meshes")
        m = meshes[0]
        if len(m.data.color_attributes) != 0:
            raise RuntimeError(f"{aid}: re-import has vertex colors")
        mw = m.matrix_world
        pts = [mw @ v.co for v in m.data.vertices]
        mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        sz = mx - mn
        diff = [abs(sz[i] - sa_sz[i]) for i in range(3)]
        if max(diff) > ATT_BOUNDS_TOL_M:
            raise RuntimeError(f"{aid}: size {[round(x,3) for x in sz]} differs from Style A {[round(x,3) for x in sa_sz]} by >3cm")

        reports["attachments"].append({
            "id": aid,
            "base": "Sniper조준경" if aid in SCOPE_ATT_CFGS else "4회차+CC0재질",
            "slot": spec["slot"],
            "tris": info["tris"],
            "size_cm": [round(sz[i] * 100.0, 1) for i in range(3)],
            "max_diff_mm": round(max(diff) * 1000.0, 1),
            "bytes": info["bytes"],
        })
        reports["total_bytes"] += info["bytes"]
        reports["max_tris_att"] = max(reports["max_tris_att"], info["tris"])

    total_files = len(reports["guns"]) + len(reports["attachments"])
    total_mb = reports["total_bytes"] / (1024.0 * 1024.0)
    print(f"[VERIFY-CC0] PASSED {total_files} GLBs | max_gun_tris={reports['max_tris_gun']} | "
          f"max_att_tris={reports['max_tris_att']} | total={total_mb:.2f} MB")
    return reports


# ============================================================ PREVIEW RENDERS (13 PNGs)
# All CC0 GLBs are re-imported directly and rendered with their untouched glTF PBR materials!

CC0_CATEGORY_SHEETS = [
    ("cc0_01_pistol.png",         "CC0 PHOTO-TEXTURED PISTOLS (5) — ROUND 5",         "pistol"),
    ("cc0_02_revolver.png",       "CC0 PHOTO-TEXTURED REVOLVERS (4) — ROUND 5",       "revolver"),
    ("cc0_03_smg.png",            "CC0 PHOTO-TEXTURED SMGs (4) — ROUND 5",            "smg"),
    ("cc0_04_hunting_rifle.png",  "CC0 PHOTO-TEXTURED HUNTING RIFLES (5) — ROUND 5",  "hunting_rifle"),
    ("cc0_05_sniper_rifle.png",   "CC0 PHOTO-TEXTURED SNIPER RIFLES (4) — ROUND 5",   "sniper_rifle"),
    ("cc0_06_assault_rifle.png",  "CC0 PHOTO-TEXTURED ASSAULT RIFLES (5) — ROUND 5",  "assault_rifle"),
    ("cc0_07_pump_shotgun.png",   "CC0 PHOTO-TEXTURED PUMP SHOTGUNS (4) — ROUND 5",   "pump_shotgun"),
    ("cc0_08_double_shotgun.png", "CC0 PHOTO-TEXTURED DOUBLE SHOTGUNS (4) — ROUND 5", "double_shotgun"),
]


def _setup_preview_scene(res_x=1800, res_y=1050, samples=32):
    _clear_scene()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.seed = 42
    scene.cycles.use_animated_seed = False
    scene.cycles.use_denoising = False
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.25

    world = bpy.data.worlds.new("StudioOvercast")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.48, 0.50, 0.54, 1.0)
    bg.inputs["Strength"].default_value = 1.35
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    # Soft multi-angle studio lighting so metallic edges & wood grain pop realistically
    def add_area(name, loc, target, energy, size, color=(1.0, 1.0, 1.0)):
        ld = bpy.data.lights.new(name, type="AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        scene.collection.objects.link(lo)
        lo.location = Vector(loc)
        d = (Vector(target) - lo.location).normalized()
        lo.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()

    add_area("Key",  (2.4, 0.8, 2.2), (0.0, 0.0, 0.0), 320.0, 2.4, (1.00, 0.98, 0.95))
    add_area("Fill", (2.0, -1.6, -0.5), (0.0, 0.0, 0.0), 110.0, 2.6, (0.86, 0.92, 1.00))
    add_area("Rim",  (-1.8, 0.2, 2.0), (0.0, 0.0, 0.0), 180.0, 2.2, (0.95, 0.97, 1.00))
    return scene


def _make_flat_text_mat(name, rgba):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = rgba
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return m


def _add_side_text(scene, text, y, z, size, mat, align="CENTER", x=-0.18):
    fd = bpy.data.curves.new(f"txt_{text[:12]}", type="FONT")
    fd.body = text
    fd.size = size
    fd.align_x = align
    fd.align_y = "CENTER"
    fo = bpy.data.objects.new(f"txt_{text[:12]}", fd)
    scene.collection.objects.link(fo)
    fo.location = (x, y, z)
    fo.rotation_euler = (math.radians(90.0), 0.0, math.radians(90.0))
    fo.data.materials.append(mat)
    return fo


def _point_at(obj, target):
    d = (Vector(target) - obj.location).normalized()
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def _import_cc0_glb(glb_path: Path):
    """Import GLB untouched (preserving imported glTF PBR material & child sockets)."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(glb_path))
    added = list(set(bpy.context.scene.objects) - before)
    meshes = [o for o in added if o.type == "MESH"]
    empties = [o for o in added if o.type == "EMPTY"]
    m = meshes[0]
    sockets = {}
    for emp in empties:
        sockets[emp.name.split(".")[0]] = emp.location.copy()
        bpy.data.objects.remove(emp, do_unlink=True)
    return m, sockets


def _world_bounds(obj):
    bpy.context.view_layer.update()
    mw = obj.matrix_world
    pts = [mw @ v.co for v in obj.data.vertices]
    return (
        Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))),
        Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts))),
    )


def _render_category_sheet(title, entries, out_path: Path):
    n = len(entries)
    res_y = 270 * n + 150
    scene = _setup_preview_scene(res_x=1700, res_y=res_y, samples=28)
    ink = _make_flat_text_mat("Ink", (0.08, 0.09, 0.11, 1.0))
    sub = _make_flat_text_mat("Sub", (0.20, 0.23, 0.28, 1.0))
    dot_mat = _make_flat_text_mat("Dot", (0.95, 0.42, 0.08, 1.0))

    loaded = []
    max_len = 0.20
    max_h = 0.15
    for gid, label, slots in entries:
        m, sockets = _import_cc0_glb(CC0_ITEMS / f"{gid}.glb")
        lo, hi = _world_bounds(m)
        max_len = max(max_len, hi.y - lo.y)
        max_h = max(max_h, hi.z - lo.z)
        loaded.append((gid, label, slots, m, sockets, lo, hi))

    row_step = max(max_h * 1.65, max_len * 0.24, 0.24)
    total_h = row_step * n + row_step * 0.65
    top_z = total_h * 0.5 - row_step * 0.35

    _add_side_text(scene, title, 0.0, top_z + row_step * 0.22, row_step * 0.16, ink, align="CENTER", x=-0.12)

    for i, (gid, label, slots, m, sockets, lo, hi) in enumerate(loaded):
        cz = top_z - (i + 0.45) * row_step
        cy = 0.5 * (lo.y + hi.y)
        cz_m = 0.5 * (lo.z + hi.z)
        m.location = Vector((0.0, -cy + max_len * 0.08, cz - cz_m))
        len_cm = (hi.y - lo.y) * 100.0
        base_lbl = GUN_RECIPES[gid]["base"]
        slot_txt = " ".join(slots) if slots else "NONE"
        _add_side_text(scene, f"{label}", -max_len * 0.56, cz + row_step * 0.13, row_step * 0.125, ink, align="RIGHT", x=-0.12)
        _add_side_text(scene, f"{len_cm:.1f} cm  |  {base_lbl}  |  [{slot_txt}]",
                       -max_len * 0.56, cz - row_step * 0.06, row_step * 0.092, sub, align="RIGHT", x=-0.12)

        # Tiny orange socket indicator dots
        for sp in sockets.values():
            bpy.ops.mesh.primitive_uv_sphere_add(radius=max(0.0045, max_len * 0.008),
                                                 location=m.location + sp + Vector((0.028, 0.0, 0.0)))
            d = bpy.context.active_object
            d.data.materials.append(dot_mat)

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = max(max_len * 1.72, total_h * (1700.0 / res_y) * 1.05)
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = (3.5, -max_len * 0.16, 0.0)
    _point_at(cam, (0.0, -max_len * 0.16, 0.0))
    scene.camera = cam

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def _render_attachments_sheet(out_path: Path):
    scene = _setup_preview_scene(res_x=1800, res_y=1100, samples=28)
    ink = _make_flat_text_mat("Ink", (0.08, 0.09, 0.11, 1.0))
    sub = _make_flat_text_mat("Sub", (0.22, 0.25, 0.30, 1.0))

    cols = 5
    cell_w, cell_h = 0.42, 0.36
    _add_side_text(scene, "CC0 PHOTO-TEXTURED ATTACHMENTS (13) — ROUND 5",
                   0.0, 0.62, 0.048, ink, align="CENTER", x=-0.15)

    for idx, spec in enumerate(rp.ATT_SPECS):
        aid = spec["id"]
        col = idx % cols
        row = idx // cols
        cy = (col - (cols - 1) * 0.5) * cell_w
        cz = 0.34 - row * cell_h
        m, _ = _import_cc0_glb(CC0_ITEMS / f"{aid}.glb")
        lo, hi = _world_bounds(m)
        sz = hi - lo
        sc = min(0.28 / max(sz.y, 0.04), 0.18 / max(sz.z, 0.04), 1.4)
        m.scale = (sc, sc, sc)
        m.rotation_euler = (math.radians(12.0), math.radians(-10.0), math.radians(-22.0))
        bpy.context.view_layer.update()
        lo2, hi2 = _world_bounds(m)
        ctr = 0.5 * (lo2 + hi2)
        m.location = Vector((0.0, cy - ctr.y, cz - ctr.z + 0.02))
        _add_side_text(scene, f"{spec['name']} [{spec['slot']}]", cy, cz - 0.125, 0.022, ink, align="CENTER", x=-0.15)
        _add_side_text(scene, f"{sz.y*100:.1f}x{sz.z*100:.1f}cm", cy, cz - 0.155, 0.017, sub, align="CENTER", x=-0.15)

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 2.25
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = (3.0, 0.0, 0.02)
    _point_at(cam, (0.0, 0.0, 0.02))
    scene.camera = cam

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def _render_assembled_sheet(out_path: Path):
    combos = rp.ASSEMBLED_COMBOS
    scene = _setup_preview_scene(res_x=1800, res_y=1560, samples=32)
    ink = _make_flat_text_mat("Ink", (0.08, 0.09, 0.11, 1.0))

    _add_side_text(scene, "CC0 ASSEMBLED GUNS + ATTACHMENTS ON EMBEDDED SOCKETS — ROUND 5",
                   0.0, 1.08, 0.048, ink, align="CENTER", x=-0.15)

    row_zs = [0.76, 0.24, -0.28, -0.80]
    for idx, (label, gid, att_map) in enumerate(combos):
        cz = row_zs[idx]
        gun, sockets = _import_cc0_glb(CC0_ITEMS / f"{gid}.glb")
        children = [gun]
        for sname, aid in att_map.items():
            att, _ = _import_cc0_glb(CC0_ITEMS / f"{aid}.glb")
            att.parent = gun
            att.location = sockets[sname]
            children.append(att)
        bpy.context.view_layer.update()
        pts = [o.matrix_world @ v.co for o in children for v in o.data.vertices]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        span_y = hi.y - lo.y
        span_z = hi.z - lo.z
        sc = min(1.45 / max(span_y, 0.2), 0.36 / max(span_z, 0.12), 1.55)
        gun.scale = (sc, sc, sc)
        bpy.context.view_layer.update()
        pts2 = [o.matrix_world @ v.co for o in children for v in o.data.vertices]
        lo2 = Vector((min(p.x for p in pts2), min(p.y for p in pts2), min(p.z for p in pts2)))
        hi2 = Vector((max(p.x for p in pts2), max(p.y for p in pts2), max(p.z for p in pts2)))
        gun.location = Vector((0.0, -0.5 * (lo2.y + hi2.y), cz - 0.5 * (lo2.z + hi2.z) + 0.03))
        _add_side_text(scene, label, 0.0, cz - 0.215, 0.030, ink, align="CENTER", x=-0.15)

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 2.68
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = (3.5, 0.0, 0.04)
    _point_at(cam, (0.0, 0.0, 0.04))
    scene.camera = cam

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def _render_closeup_sheet(out_path: Path):
    """Hero 3/4 close-up sheet showing surface texture, wood grain, normal detail, and PBR sheen."""
    heroes = [
        ("K45 Military (.45, Makarov base)", "gun_k45_military", {}),
        ("R8 Longbarrel (.357, Baked CC0 Atlas)", "gun_r8_longbarrel", {}),
        ("CR-7 Carbine + 4x Sniper Scope (M4A1 base)", "gun_cr7_carbine", {"socket_top": "att_scope_4x"}),
        ("KR-62 Rifle (7.62, AK-47 base)", "gun_kr62_rifle", {}),
    ]
    scene = _setup_preview_scene(res_x=1800, res_y=1200, samples=40)
    ink = _make_flat_text_mat("Ink", (0.08, 0.09, 0.11, 1.0))
    _add_side_text(scene, "CC0 PHOTO-TEXTURED HERO 3/4 CLOSE-UPS — ROUND 5",
                   0.0, 0.64, 0.040, ink, align="CENTER", x=-0.18)

    cells = [(-0.56, 0.28), (0.56, 0.28), (-0.56, -0.32), (0.56, -0.32)]
    for (cy, cz), (label, gid, att_map) in zip(cells, heroes):
        gun, sockets = _import_cc0_glb(CC0_ITEMS / f"{gid}.glb")
        children = [gun]
        for sname, aid in att_map.items():
            att, _ = _import_cc0_glb(CC0_ITEMS / f"{aid}.glb")
            att.parent = gun
            att.location = sockets[sname]
            children.append(att)
        gun.rotation_euler = (math.radians(8.0), math.radians(-10.0), math.radians(-24.0))
        bpy.context.view_layer.update()
        pts = [o.matrix_world @ v.co for o in children for v in o.data.vertices]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        sc = min(0.88 / max(hi.y - lo.y, 0.15), 0.36 / max(hi.z - lo.z, 0.10))
        gun.scale = (sc, sc, sc)
        bpy.context.view_layer.update()
        pts2 = [o.matrix_world @ v.co for o in children for v in o.data.vertices]
        lo2 = Vector((min(p.x for p in pts2), min(p.y for p in pts2), min(p.z for p in pts2)))
        hi2 = Vector((max(p.x for p in pts2), max(p.y for p in pts2), max(p.z for p in pts2)))
        gun.location = Vector((0.0, cy - 0.5 * (lo2.y + hi2.y), cz - 0.5 * (lo2.z + hi2.z) + 0.02))
        _add_side_text(scene, label, cy, cz - 0.22, 0.025, ink, align="CENTER", x=-0.18)

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 2.15
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = (3.0, 0.0, 0.02)
    _point_at(cam, (0.0, 0.0, 0.02))
    scene.camera = cam

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def _render_r4_vs_r5_sheet(out_path: Path):
    """Side-by-side comparison: Left = Round 4 realpilot (env shader), Right = Round 5 CC0 (glTF PBR)."""
    pairs = rp.COMPARE_PAIRS
    scene = _setup_preview_scene(res_x=1800, res_y=1200, samples=32)
    ink = _make_flat_text_mat("Ink", (0.08, 0.09, 0.11, 1.0))
    sub = _make_flat_text_mat("Sub", (0.18, 0.22, 0.28, 1.0))

    _add_side_text(scene, "ROUND 4 (REALPILOT PROCEDURAL)  vs  ROUND 5 (CC0 PHOTO-TEXTURED PBR)",
                   0.0, 0.78, 0.044, ink, align="CENTER", x=-0.15)
    _add_side_text(scene, "LEFT: ROUND 4 (env/items)", -0.58, 0.69, 0.032, sub, align="CENTER", x=-0.15)
    _add_side_text(scene, "RIGHT: ROUND 5 (cc0/items)", 0.58, 0.69, 0.032, sub, align="CENTER", x=-0.15)

    row_zs = [0.46, 0.12, -0.22, -0.56]
    for idx, (label, gid) in enumerate(pairs):
        cz = row_zs[idx]
        # Left: Round 4 realpilot with its actual realpilot_env shader
        r4_obj, _, _ = rp._import_rp_glb(RP_ITEMS / f"{gid}.glb", apply_rp_shader=True)
        # Right: Round 5 CC0 untouched glTF PBR
        r5_obj, _ = _import_cc0_glb(CC0_ITEMS / f"{gid}.glb")

        lo4, hi4 = _world_bounds(r4_obj)
        lo5, hi5 = _world_bounds(r5_obj)
        max_y = max(hi4.y - lo4.y, hi5.y - lo5.y, 0.18)
        max_z = max(hi4.z - lo4.z, hi5.z - lo5.z, 0.10)
        sc = min(0.88 / max_y, 0.24 / max_z)

        for obj, cy in ((r4_obj, -0.58), (r5_obj, 0.58)):
            obj.scale = (sc, sc, sc)
            bpy.context.view_layer.update()
            lo, hi = _world_bounds(obj)
            obj.location = Vector((0.0, cy - 0.5 * (lo.y + hi.y), cz - 0.5 * (lo.z + hi.z)))

        _add_side_text(scene, label, 0.0, cz - 0.135, 0.028, ink, align="CENTER", x=-0.15)

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 2.35
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = (3.5, 0.0, 0.06)
    _point_at(cam, (0.0, 0.0, 0.06))
    scene.camera = cam

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def _render_game_distance_sheet(out_path: Path):
    """Exact same 4.0m perspective framing as Round 4 rp_14_game_distance.png beside 1.75m human bar."""
    guns = rp.GAME_DISTANCE_GUNS
    scene = _setup_preview_scene(res_x=1800, res_y=1100, samples=32)
    ink = _make_flat_text_mat("Ink", (0.08, 0.09, 0.11, 1.0))
    sub = _make_flat_text_mat("Sub", (0.20, 0.23, 0.28, 1.0))
    bar_mat = _make_flat_text_mat("HumanBar", (0.18, 0.36, 0.52, 1.0))
    tick_mat = _make_flat_text_mat("Tick", (0.85, 0.88, 0.92, 1.0))

    # Ground line
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.15, 0.0, -0.01))
    gnd = bpy.context.active_object
    gnd.scale = (0.35, 4.2, 0.02)
    gnd.data.materials.append(sub)

    # 1.75 m human reference bar at y = -1.25 m
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.05, -1.25, 0.875))
    hbar = bpy.context.active_object
    hbar.scale = (0.04, 0.10, 1.75)
    hbar.data.materials.append(bar_mat)
    for tz in (0.5, 1.0, 1.5, 1.75):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.02, -1.25, tz))
        tk = bpy.context.active_object
        tk.scale = (0.02, 0.14, 0.012)
        tk.data.materials.append(tick_mat)
        _add_side_text(scene, f"{tz:.2f}m", -1.42, tz, 0.045, ink, align="RIGHT", x=-0.22)
    _add_side_text(scene, "HUMAN", -1.25, 1.84, 0.052, ink, align="CENTER", x=-0.22)

    _add_side_text(scene, "CC0 3RD-PERSON GAME DISTANCE SILHOUETTE CHECK (4.0m PERSPECTIVE, 1:1 SCALE)",
                   0.12, 1.98, 0.068, ink, align="CENTER", x=-0.28)
    _add_side_text(scene, "8 CATEGORIES AT ACTUAL SIZE BESIDE 1.75m HUMAN HEIGHT REFERENCE BAR — ROUND 5",
                   0.12, 1.88, 0.044, sub, align="CENTER", x=-0.28)

    col_ys = [-0.28, 0.96]
    row_zs = [1.56, 1.14, 0.72, 0.26]
    for idx, (label, gid) in enumerate(guns):
        col = idx // 4
        row = idx % 4
        cy = col_ys[col]
        cz = row_zs[row]
        m, _ = _import_cc0_glb(CC0_ITEMS / f"{gid}.glb")
        lo, hi = _world_bounds(m)
        m.location = Vector((0.0, cy - 0.5 * (lo.y + hi.y), cz - 0.5 * (lo.z + hi.z)))
        len_cm = (hi.y - lo.y) * 100.0
        half_h = 0.5 * (hi.z - lo.z)
        _add_side_text(scene, f"{label} ({len_cm:.0f}cm)", cy, cz - max(0.14, half_h + 0.045),
                       0.048, ink, align="CENTER", x=-0.22)

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "PERSP"
    cam_d.lens = 36.0
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    cam.location = (4.0, 0.0, 0.96)
    _point_at(cam, (0.0, 0.0, 0.94))
    scene.camera = cam

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def render_all_previews():
    SAMPLES_DIR.mkdir(parents=True, exist_ok=True)
    (SAMPLES_DIR / ".gdignore").write_text("", encoding="utf-8")

    for filename, title, cat in CC0_CATEGORY_SHEETS:
        entries = [(s["id"], f"{s['name']} ({s['cal']})", s["slots"]) for s in rp.GUN_SPECS if s["cat"] == cat]
        out = SAMPLES_DIR / filename
        _render_category_sheet(title, entries, out)
        print(f"[RENDER-CC0] {out.name}")

    _render_attachments_sheet(SAMPLES_DIR / "cc0_09_attachments.png")
    print("[RENDER-CC0] cc0_09_attachments.png")

    _render_assembled_sheet(SAMPLES_DIR / "cc0_10_assembled.png")
    print("[RENDER-CC0] cc0_10_assembled.png")

    _render_closeup_sheet(SAMPLES_DIR / "cc0_11_closeup.png")
    print("[RENDER-CC0] cc0_11_closeup.png")

    _render_r4_vs_r5_sheet(SAMPLES_DIR / "cc0_12_r4_vs_r5.png")
    print("[RENDER-CC0] cc0_12_r4_vs_r5.png")

    _render_game_distance_sheet(SAMPLES_DIR / "cc0_13_game_distance.png")
    print("[RENDER-CC0] cc0_13_game_distance.png")


# ============================================================ CLI ENTRYPOINT

def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source_dir", nargs="?", default="",
                        help="Path to CC0 guns & explosives pack folder (read-only)")
    parser.add_argument("--only", type=str, default="")
    parser.add_argument("--skip-renders", action="store_true")
    parser.add_argument("--renders-only", action="store_true")
    parser.add_argument("--verify-only", action="store_true")
    parser.add_argument("--dump-json", type=str, default="")
    args = parser.parse_args(argv)
    only_set = set(x.strip() for x in args.only.split(",") if x.strip()) if args.only else None

    if not args.verify_only and not args.renders_only:
        if not args.source_dir:
            raise SystemExit("ERROR: pass the CC0 source pack folder path after `--`")
        bank = CC0TextureBank(args.source_dir)
        build_all(bank, only_set=only_set)

    reports = verify_all(only_set=only_set)
    if args.dump_json:
        Path(args.dump_json).write_text(json.dumps(reports, indent=2, ensure_ascii=False), encoding="utf-8")

    if (not args.skip_renders and not only_set) or args.renders_only:
        render_all_previews()


if __name__ == "__main__":
    main()
