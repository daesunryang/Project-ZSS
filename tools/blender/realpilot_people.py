"""Generate the LAST HAVEN modular realistic character pilot (person_modular.glb + person_modular_cover.json).

Builds a single GLB containing one shared MPFB Mixamo skeleton (+ b_hand_r socket
and baked Mixamo clips) with swappable male and female cover-split body regions,
hair/brow/beard/top/bottom/shoes/accessory meshes, five face/age shape keys on
body_head__<m|f> (and synced onto face/head attachments), and 1K PBR textures
(albedo, OpenGL tangent-space normal, ORM).

Uses CC0 MakeHuman system assets and CC0 ambientCG textures only, plus the
downloaded Mixamo FBX clips for motion retargeting (see LICENSES.md).

Run from the repository root with Blender 5.3 (no --factory-startup so MPFB loads):
  blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- \
      --assets <downloads>/makehuman_system_assets/extracted \
      --textures <downloads>/ambientcg \
      --mixamo <downloads>/mixamo

After export, re-encode embedded JPEGs for Godot 4.7.2 compatibility:
  node tools/glb_reencode_jpeg.mjs assets/models/realpilot/people/person_modular.glb

For 11, use --add-zombie-clips .tmp_r11/r10.glb --mixamo <downloads>/mixamo
--measure-fit. Use --zombie-samples to redraw only 41-42 from the patched GLB,
or --measure-zombie-clips for the separate motion diagnostics.
For 9e, use --refine-posture .tmp_r9e/r9d.glb --before-posture .tmp_r9d/r9c.glb
with textures beside both inputs. --round-posture rebuilds from uncorrected 9c:
--round-posture .tmp_r9d/r9c.glb --measure-fit
--previous <8b.glb> --previous-body <9b.glb>. Keep a copy of the external
9c textures beside that input for sheet 32. Use --before-posture <9c.glb>
with --verify-only to regenerate the comparison without patching again.
For round 9a, use --export-body-deltas .tmp_r9/body_deltas.npz with --assets
and --mixamo. The comparison GLB (--out) is read only. --test-body-deltas
runs the synthetic archive and distance checks without MPFB.
For round 9c, save the 9b output first, then use --round-nine <9a.glb>
--body-deltas .tmp_r9c/body_deltas.npz --skip-renders. Generate sheets 01-31
with --verify-only --measure-fit --previous <8b.glb> --previous-body <9b.glb>.
For round 8, use --round-eight <round7.glb> --assets <downloads>/makehuman_system_assets/extracted
--skip-renders, then --verify-only --measure-fit --previous <round7.glb>.
For round 7, use --round-seven <round6.glb> --skip-renders (runs the JPEG
pass and restores all images), then --verify-only --measure-fit --previous <round6.glb>.
For round 6, use --round-six <round5.glb> --skip-renders (includes JPEG
re-encoding and restoration of unrelated bytes), then --verify-only
--measure-fit --previous <round5.glb>.
For round 5, supply --round-five <round4.glb> --skip-renders, re-encode, then
run --verify-only --measure-fit --previous <round4.glb>.
For round 4, supply --round-four <round3.glb> --skip-renders, re-encode, then
run --verify-only --measure-fit --previous <round3.glb>.
For a round 2 GLB, use --refine-from <round2.glb> --skip-renders instead of
the build arguments above, then run the same JPEG re-encoding command.
Verify all 72 cover cases and render the sample sheets including the comparison:
  blender -b --python-exit-code 1 --python tools/blender/realpilot_people.py -- \
      --verify-only --previous <round2.glb>
"""

import argparse
import heapq
import json
import math
import re
import struct
import sys
from collections import defaultdict
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import assets_style_a_actors as style_a  # noqa: E402
import realpilot_mixamo as mixamo  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = ROOT / "assets" / "models" / "realpilot" / "people" / "person_modular.glb"
DEFAULT_COVER_JSON = ROOT / "assets" / "models" / "realpilot" / "people" / "person_modular_cover.json"
DEFAULT_SAMPLES = ROOT / "art" / "samples" / "people"
REF_PERSON_GLB = ROOT / "assets" / "models" / "realpilot" / "person.glb"
APPEARANCE_DIR = ROOT / "resources" / "definitions" / "appearance"

TEX_SIZE = 1024
CELL_BORDER = 4
COVER_INSET_M = 0.020
MAX_BODY_REGIONS = 12
GARMENT_SLOTS = ("top", "bottom", "shoes")
SHAPE_KEY_NAMES = ("face_round", "face_long", "face_square", "age_middle", "age_old")
MESH_NAME_RE = re.compile(r"^[a-z]+_[a-z0-9]+(__[mf])?$")
TINT_MATERIALS = {"skin", "skin_aged", "hair", "brow", "jacket", "pants"}
FIXED_MATERIALS = {"eye", "shoes", "acc"}
ALLOWED_MATERIALS = TINT_MATERIALS | FIXED_MATERIALS
BROW_LERP_HEX = (0x82 / 255.0, 0x64 / 255.0, 0x51 / 255.0)

GENDER_MACROS = {
    "m": {"gender": 1.0, "age": 0.50, "muscle": 0.60, "weight": 0.50, "height": 0.55},
    "f": {"gender": 0.0, "age": 0.50, "muscle": 0.38, "weight": 0.44, "height": 0.55},
}

# MakeHuman CC0 asset mapping per slot/option/gender.
HAIR_ASSETS = {
    ("short", "m"): ("hair/short04/short04.mhclo", 1.00, 0.0),
    ("short", "f"): ("hair/bob02/bob02.mhclo", 0.78, 0.0),
    ("buzz", "m"): ("hair/short01/short01.mhclo", 0.42, -0.004),
    ("buzz", "f"): ("hair/short01/short01.mhclo", 0.42, -0.004),
    ("long", "m"): ("hair/long01/long01.mhclo", 0.54, 0.0),
    ("long", "f"): ("hair/long01/long01.mhclo", 0.54, 0.0),
}
BROW_ASSETS = {
    "m": "eyebrows/eyebrow001/eyebrow001.mhclo",
    "f": "eyebrows/eyebrow010/eyebrow010.mhclo",
}
EYES_ASSET = "eyes/low-poly/low-poly.mhclo"
LASHES_ASSET = "eyelashes/eyelashes01/eyelashes01.mhclo"
SKIN_ASSET = {
    "m": "skins/young_asian_male/young_asian_male.mhmat",
    "f": "skins/young_asian_female/young_asian_female.mhmat",
}
SHOES_ASSETS = {
    "sneakers": ("clothes/shoes05/shoes05.mhclo", 0.44),
    "boots": ("clothes/shoes03/shoes03.mhclo", 0.35),
}

# Atlas layout (2x2 of 512x512 cells: x0, y0, x1, y1 in pixel coordinates, origin bottom-left).
QUAD_CELLS = {
    0: (0, 0, 512, 512),
    1: (512, 0, 1024, 512),
    2: (0, 512, 512, 1024),
    3: (512, 512, 1024, 1024),
}
HALF_CELLS = {
    0: (0, 0, 512, 1024),
    1: (512, 0, 1024, 1024),
}

# Target recipes for the 5 face/age shape keys.
# Each entry is (relative_target_path, weight). Macro age targets are head-masked.
SHAPE_RECIPES = {
    "face_round": [
        ("head/head-round.target.gz", 0.90),
        ("head/head-fat-incr.target.gz", 0.28),
        ("cheek/l-cheek-volume-incr.target.gz", 0.38),
        ("cheek/r-cheek-volume-incr.target.gz", 0.38),
        ("chin/chin-height-decr.target.gz", 0.25),
    ],
    "face_long": [
        ("head/head-oval.target.gz", 0.55),
        ("head/head-scale-vert-incr.target.gz", 0.80),
        ("head/head-scale-horiz-decr.target.gz", 0.32),
        ("chin/chin-height-incr.target.gz", 0.50),
        ("cheek/l-cheek-volume-decr.target.gz", 0.25),
        ("cheek/r-cheek-volume-decr.target.gz", 0.25),
    ],
    "face_square": [
        ("head/head-square.target.gz", 0.95),
        ("head/head-rectangular.target.gz", 0.40),
        ("chin/chin-width-incr.target.gz", 0.55),
        ("chin/chin-bones-incr.target.gz", 0.55),
        ("chin/chin-jaw-drop-incr.target.gz", 0.20),
    ],
    "age_middle": [
        ("head/head-age-incr.target.gz", 0.78),
        ("cheek/l-cheek-trans-down.target.gz", 0.32),
        ("cheek/r-cheek-trans-down.target.gz", 0.32),
        ("cheek/l-cheek-inner-decr.target.gz", 0.42),
        ("cheek/r-cheek-inner-decr.target.gz", 0.42),
        ("eyes/l-eye-bag-incr.target.gz", 0.55),
        ("eyes/r-eye-bag-incr.target.gz", 0.55),
        ("eyes/l-eye-eyefold-down.target.gz", 0.38),
        ("eyes/r-eye-eyefold-down.target.gz", 0.38),
        ("mouth/mouth-laugh-lines-out.target.gz", 0.62),
        ("chin/chin-jaw-drop-incr.target.gz", 0.40),
        ("neck/neck-double-incr.target.gz", 0.14),
    ],
    "age_old": [
        ("head/head-age-incr.target.gz", 1.80),
        ("cheek/l-cheek-trans-down.target.gz", 0.98),
        ("cheek/r-cheek-trans-down.target.gz", 0.98),
        ("cheek/l-cheek-inner-decr.target.gz", 1.18),
        ("cheek/r-cheek-inner-decr.target.gz", 1.18),
        ("cheek/l-cheek-volume-decr.target.gz", 0.78),
        ("cheek/r-cheek-volume-decr.target.gz", 0.78),
        ("eyes/l-eye-bag-incr.target.gz", 1.42),
        ("eyes/r-eye-bag-incr.target.gz", 1.42),
        ("eyes/l-eye-bag-out.target.gz", 0.90),
        ("eyes/r-eye-bag-out.target.gz", 0.90),
        ("eyes/l-eye-eyefold-down.target.gz", 1.08),
        ("eyes/r-eye-eyefold-down.target.gz", 1.08),
        ("eyes/l-eye-eyefold-angle-down.target.gz", 0.78),
        ("eyes/r-eye-eyefold-angle-down.target.gz", 0.78),
        ("eyebrows/eyebrows-trans-down.target.gz", 0.52),
        ("mouth/mouth-laugh-lines-out.target.gz", 1.55),
        ("mouth/mouth-angles-down.target.gz", 0.58),
        ("mouth/mouth-lowerlip-volume-decr.target.gz", 0.65),
        ("chin/chin-jaw-drop-incr.target.gz", 1.18),
        ("forehead/forehead-temple-decr.target.gz", 0.85),
        ("neck/neck-double-incr.target.gz", 0.42),
        ("nose/nose-point-down.target.gz", 0.48),
    ],
}


def log(*values):
    print("[realpilot_people]", *values, flush=True)


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def srgb_tuple_to_linear(rgb):
    return tuple(srgb_to_linear(v) for v in rgb)


def parse_tres_colors(path):
    """Parse Color(r, g, b, a) options from a Godot AppearanceSlot .tres file."""
    text = path.read_text(encoding="utf-8")
    options = []
    cur_id = None
    for line in text.splitlines():
        m_id = re.match(r'^option_id\s*=\s*"([^"]+)"', line.strip())
        if m_id:
            cur_id = m_id.group(1)
        m_col = re.match(r'^color\s*=\s*Color\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)', line.strip())
        if m_col and cur_id is not None:
            options.append((cur_id, (float(m_col.group(1)), float(m_col.group(2)), float(m_col.group(3)))))
            cur_id = None
    return options


# ---------------------------------------------------------------- texture helpers

def load_rgb(path, size):
    return rp_chars.load_pixels(path, size)


def height_to_normal(height, strength=1.5):
    """Convert a 2D height field [0..1] into an OpenGL (+Y up) tangent-space normal map."""
    h = height.astype(np.float32)
    # Sobel / central differences with wrap boundary.
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength
    # In Blender/glTF image arrays row 0 is bottom (+V goes up in rows), so +dy is +Y.
    nx = -dx
    ny = -dy
    nz = np.ones_like(h)
    inv = 1.0 / np.maximum(np.sqrt(nx * nx + ny * ny + nz * nz), 1e-6)
    out = np.empty((h.shape[0], h.shape[1], 4), np.float32)
    out[..., 0] = np.clip(nx * inv * 0.5 + 0.5, 0.0, 1.0)
    out[..., 1] = np.clip(ny * inv * 0.5 + 0.5, 0.0, 1.0)
    out[..., 2] = np.clip(nz * inv * 0.5 + 0.5, 0.0, 1.0)
    out[..., 3] = 1.0
    return out


def blend_normals(base_nrm, detail_nrm, weight=0.5):
    """Reoriented/linear blend of two tangent-space OpenGL normal maps."""
    b = base_nrm[..., :3] * 2.0 - 1.0
    d = detail_nrm[..., :3] * 2.0 - 1.0
    x = b[..., 0] + d[..., 0] * weight
    y = b[..., 1] + d[..., 1] * weight
    z = np.maximum(b[..., 2], 0.1)
    inv = 1.0 / np.maximum(np.sqrt(x * x + y * y + z * z), 1e-6)
    out = np.empty_like(base_nrm)
    out[..., 0] = np.clip(x * inv * 0.5 + 0.5, 0.0, 1.0)
    out[..., 1] = np.clip(y * inv * 0.5 + 0.5, 0.0, 1.0)
    out[..., 2] = np.clip(z * inv * 0.5 + 0.5, 0.0, 1.0)
    out[..., 3] = 1.0
    return out


def make_orm(ao, roughness, metallic=0.0):
    """Pack R=AO, G=Roughness, B=Metallic into an RGBA float32 array."""
    h, w = ao.shape[:2]
    out = np.ones((h, w, 4), np.float32)
    out[..., 0] = np.clip(ao, 0.0, 1.0)
    out[..., 1] = np.clip(roughness, 0.0, 1.0)
    out[..., 2] = np.clip(metallic, 0.0, 1.0)
    return out


def neutralize_cloth(diffuse, ao, weave_tile, target_mean=0.73, weave_strength=0.14, sat_keep=0.06, use_diffuse_luma=True):
    """Turn a photo cloth texture into a bright neutral grey-cream tintable albedo.

    Preserves folds, stitches, and fabric weave while avoiding harsh black AO seams.
    """
    h, w = ao.shape[:2]
    # Lift deep black AO creases smoothly so pocket seams look shaded rather than ink-black.
    soft_ao = np.clip(0.56 + 0.44 * ao, 0.56, 1.0)
    if use_diffuse_luma and diffuse is not None:
        luma = rp_chars.grey(diffuse)
        med = float(np.median(luma[luma > 0.08])) if np.any(luma > 0.08) else 0.5
        norm_luma = np.clip(luma / max(med, 0.15), 0.55, 1.30)
        base = soft_ao * (0.55 + 0.45 * norm_luma)
        chroma = diffuse[..., :3] - luma[..., None]
        rgb = base[..., None] + chroma * sat_keep
    else:
        rgb = np.repeat(soft_ao[..., None], 3, axis=2)

    # Apply subtle ambientCG Fabric061 weave detail
    weave = weave_tile / max(float(weave_tile.mean()), 1e-4)
    rgb *= (1.0 - weave_strength + weave_strength * weave)[..., None]

    mask = ao > 0.05
    cur_mean = float(rgb[mask].mean()) if np.any(mask) else float(rgb.mean())
    scale = target_mean / max(cur_mean, 1e-4)
    rgb = np.clip(rgb * scale, 0.32, 0.95)
    rgb *= np.array((1.01, 1.00, 0.985), np.float32)
    out = np.ones((h, w, 4), np.float32)
    out[..., :3] = np.clip(rgb, 0.0, 1.0)
    return out


def neutralize_skin(male_skin, female_skin):
    """Create a bright pale-peach neutral skin albedo (~0.76 mean) that works with all 8 skin_tones.

    Preserves skin pores, lip/cheek/nose/knuckle shading, without dead grey cast.
    """
    # Average male and female MakeHuman Asian skins (cleaner, softer, no stubble artifacts).
    raw = male_skin[..., :3] * 0.40 + female_skin[..., :3] * 0.60
    luma = raw @ np.array((0.30, 0.59, 0.11), np.float32)
    # Keep ~18% of original subtle warmth/lip/cheek chroma, anchored to bright neutral-peach base.
    chroma = raw - luma[..., None]
    # Normalize mean luma of skin pixels (exclude dark border/background < 0.15)
    valid = luma > 0.15
    cur_mean = float(luma[valid].mean()) if np.any(valid) else 0.65
    # Compress extreme shadows gently so darker skin_tone swatches don't crush to black.
    norm_luma = np.clip((luma / max(cur_mean, 0.1)) ** 0.72, 0.35, 1.25)
    # Target ~0.77 average brightness with a very pale warm peach tint (not dead grey).
    base_tint = np.array((0.81, 0.77, 0.73), np.float32)
    rgb = norm_luma[..., None] * base_tint + chroma * 0.24
    # Fill tiny black border pixels with warm neutral so mipmaps never bleed black seams.
    rgb = np.where(valid[..., None], rgb, base_tint * 0.85)
    out = np.ones_like(male_skin)
    out[..., :3] = np.clip(rgb, 0.0, 1.0)
    return out


def neutralize_hair_cell(pixels, alpha_boost=1.0, target_mean=0.73):
    """Neutralize a MakeHuman hair/brow cutout texture to bright grey-cream with clean strands."""
    luma = rp_chars.grey(pixels)
    alpha = np.clip(pixels[..., 3] * alpha_boost, 0.0, 1.0)
    valid = alpha > 0.25
    cur_mean = float(luma[valid].mean()) if np.any(valid) else 0.5
    # Preserve hair strand contrast (highlights & dark roots/grooves) around target_mean.
    strand = np.clip((luma / max(cur_mean, 0.08)) ** 0.68, 0.38, 1.32) * target_mean
    out = np.zeros_like(pixels)
    out[..., 0] = np.clip(strand * 1.02, 0.0, 1.0)
    out[..., 1] = np.clip(strand * 1.00, 0.0, 1.0)
    out[..., 2] = np.clip(strand * 0.96, 0.0, 1.0)
    out[..., 3] = alpha
    # Clear 4px border so atlas cells never bleed.
    for edge in (np.s_[:CELL_BORDER], np.s_[-CELL_BORDER:]):
        out[edge, :, 3] = 0.0
        out[:, edge, 3] = 0.0
    return out


def procedural_stubble_cell(size=512):
    """Fine, organic short-stubble bristle texture (neutral bright, crisp micro-dots, soft border)."""
    rng = np.random.default_rng(42)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    edge_x = np.clip(np.minimum(xx, 1.0 - xx) / 0.16, 0.0, 1.0)
    edge_y = np.clip(np.minimum(yy, 1.0 - yy) / 0.16, 0.0, 1.0)
    falloff = np.minimum(edge_x, edge_y)
    # Single-pixel fine grain (not chunky 2x2 freckles!)
    fine = rng.random((size, size), dtype=np.float32)
    fine2 = rng.random((size, size), dtype=np.float32)
    micro_streak = fine * 0.65 + np.roll(fine, 1, axis=0) * 0.35
    density = (micro_streak * 0.65 + fine2 * 0.35) * (0.35 + 0.65 * falloff)
    # ~35% fine micro-bristle coverage in center, tapering smoothly to 0 at edges
    alpha = np.where(density > 0.60, 1.0, 0.0).astype(np.float32)
    alpha *= (falloff > 0.10).astype(np.float32)
    shade = np.clip(0.64 + 0.18 * fine2, 0.50, 0.86)
    out = np.zeros((size, size, 4), np.float32)
    out[..., 0] = shade * 1.01
    out[..., 1] = shade * 0.99
    out[..., 2] = shade * 0.95
    out[..., 3] = alpha
    for edge in (np.s_[:CELL_BORDER], np.s_[-CELL_BORDER:]):
        out[edge, :, 3] = 0.0
        out[:, edge, 3] = 0.0
    return out


def procedural_beard_cell(size=512):
    """Directional fibrous full-beard texture (solid cohesive core, subtle strand relief, soft edge)."""
    rng = np.random.default_rng(108)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    cols = rng.random(size, dtype=np.float32)
    cols_smooth = (cols + np.roll(cols, 1) + np.roll(cols, -1)) / 3.0
    wave = np.sin(yy * math.tau * 2.5 + xx * 15.0) * 0.006
    xi = np.clip(((xx + wave) * size).astype(np.int32), 0, size - 1)
    strand = cols_smooth[xi]
    fine = rng.random((size, size), dtype=np.float32)
    fibers = strand * 0.70 + fine * 0.30
    # Smooth cohesive alpha (no tooth-like holes inside the beard!) with gentle outer feathering
    bot_taper = np.clip((yy - 0.03) / 0.06, 0.0, 1.0)
    top_taper = np.clip((0.97 - yy) / 0.08, 0.0, 1.0)
    side_taper = np.clip(np.minimum(xx, 1.0 - xx) / 0.06, 0.0, 1.0)
    taper = np.minimum(np.minimum(bot_taper, top_taper), side_taper)
    alpha = np.where(taper + (fibers - 0.5) * 0.25 > 0.30, 1.0, 0.0).astype(np.float32)
    val = np.clip(0.58 + 0.30 * fibers, 0.44, 0.88) * (0.88 + 0.14 * yy)
    out = np.zeros((size, size, 4), np.float32)
    out[..., 0] = np.clip(val * 1.02, 0.0, 1.0)
    out[..., 1] = np.clip(val * 1.00, 0.0, 1.0)
    out[..., 2] = np.clip(val * 0.95, 0.0, 1.0)
    out[..., 3] = alpha
    for edge in (np.s_[:CELL_BORDER], np.s_[-CELL_BORDER:]):
        out[edge, :, 3] = 0.0
        out[:, edge, 3] = 0.0
    return out


def pack_image(name, pixels, noncolor=False, has_alpha=False):
    h, w = pixels.shape[:2]
    image = bpy.data.images.new(name, w, h, alpha=has_alpha)
    if noncolor:
        image.colorspace_settings.name = "Non-Color"
    if has_alpha:
        image.alpha_mode = "STRAIGHT"
    image.pixels.foreach_set(np.clip(pixels, 0.0, 1.0).astype(np.float32).ravel())
    image.update()
    image.pack()
    return image


def ensure_gltf_output_group():
    name = "glTF Material Output"
    if name in bpy.data.node_groups:
        return bpy.data.node_groups[name]
    ng = bpy.data.node_groups.new(name, "ShaderNodeTree")
    ng.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    return ng


def build_pbr_material(name, alb_pixels, nrm_pixels, orm_pixels, cutout=False, normal_strength=0.85, double_sided=False):
    """Build a Blender 5.3 PBR material that exports cleanly to glTF (Albedo + OpenGL Normal + ORM)."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]

    alb_img = pack_image(f"tex_{name}_albedo", alb_pixels, noncolor=False, has_alpha=cutout)
    nrm_img = pack_image(f"tex_{name}_normal", nrm_pixels, noncolor=True, has_alpha=False)
    orm_img = pack_image(f"tex_{name}_orm", orm_pixels, noncolor=True, has_alpha=False)

    alb_node = nt.nodes.new("ShaderNodeTexImage")
    alb_node.image = alb_img
    nt.links.new(alb_node.outputs["Color"], bsdf.inputs["Base Color"])

    nrm_tex = nt.nodes.new("ShaderNodeTexImage")
    nrm_tex.image = nrm_img
    nrm_map = nt.nodes.new("ShaderNodeNormalMap")
    nrm_map.inputs["Strength"].default_value = normal_strength
    nt.links.new(nrm_tex.outputs["Color"], nrm_map.inputs["Color"])
    nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])

    orm_tex = nt.nodes.new("ShaderNodeTexImage")
    orm_tex.image = orm_img
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(orm_tex.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    gout = nt.nodes.new("ShaderNodeGroup")
    gout.node_tree = ensure_gltf_output_group()
    nt.links.new(sep.outputs["Red"], gout.inputs["Occlusion"])

    if cutout:
        clip = nt.nodes.new("ShaderNodeMath")
        clip.operation = "ROUND"
        nt.links.new(alb_node.outputs["Alpha"], clip.inputs[0])
        nt.links.new(clip.outputs[0], bsdf.inputs["Alpha"])
        mat.use_backface_culling = False
    else:
        mat.use_backface_culling = not double_sided
    return mat


def remap_uv_cell(obj, rect, tex_size=TEX_SIZE):
    x0, y0, x1, y1 = (v / tex_size for v in rect)
    inset = (CELL_BORDER + 1.5) / tex_size
    uv_layer = obj.data.uv_layers.active
    if uv_layer is None:
        return
    for loop in uv_layer.data:
        u = min(max(loop.uv.x, 0.0), 1.0)
        v = min(max(loop.uv.y, 0.0), 1.0)
        loop.uv = (x0 + inset + u * (x1 - x0 - 2 * inset), y0 + inset + v * (y1 - y0 - 2 * inset))


# ---------------------------------------------------------------- mesh & cloth helpers

def tris_of(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def keep_connected_components(obj, predicate):
    """Filter polygons of a mesh object by connected-component bounding-box predicate.

    predicate(v_coords_list, face_count) -> bool
    """
    mesh = obj.data
    n = len(mesh.vertices)
    parent = list(range(n))

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    for poly in mesh.polygons:
        v0 = poly.vertices[0]
        for vi in poly.vertices[1:]:
            a, b = find(v0), find(vi)
            if a != b:
                parent[a] = b

    comps = {}
    for fi, poly in enumerate(mesh.polygons):
        comps.setdefault(find(poly.vertices[0]), []).append(fi)

    keep_faces = set()
    for root, flist in comps.items():
        vset = {vi for fi in flist for vi in mesh.polygons[fi].vertices}
        coords = [mesh.vertices[vi].co for vi in vset]
        if predicate(coords, len(flist)):
            keep_faces.update(flist)

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    doomed = [f for i, f in enumerate(bm.faces) if i not in keep_faces]
    if doomed:
        bmesh.ops.delete(bm, geom=doomed, context="FACES")
    # Clean loose verts
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()


def trim_pants_to_shorts(obj, cut_z=0.53):
    """Cut long pants cleanly above the knee and add a subtle turned hem cuff."""
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    # Remove faces whose center is below cut_z
    doomed = [f for f in bm.faces if f.calc_center_median().z < cut_z]
    if doomed:
        bmesh.ops.delete(bm, geom=doomed, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    # Flatten bottom open boundary loops cleanly at cut_z and add a small folded cuff rim
    bm.edges.ensure_lookup_table()
    bottom_edges = [e for e in bm.edges if e.is_boundary and e.verts[0].co.z < cut_z + 0.08 and e.verts[1].co.z < cut_z + 0.08]
    if bottom_edges:
        bverts = {v for e in bottom_edges for v in e.verts}
        for v in bverts:
            v.co.z = cut_z
        # Extrude slightly outward & up (2mm cuff thickness)
        res = bmesh.ops.extrude_edge_only(bm, edges=bottom_edges)
        new_verts = [ele for ele in res["geom"] if isinstance(ele, bmesh.types.BMVert)]
        for v in new_verts:
            v.co.z -= 0.012
            # slight inward tuck so hem has visible thickness without clipping leg
            v.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()


def add_hoodie_details(hoodie_obj, rig):
    """Add a smooth resting cloth hood behind the collar + BVH-fitted kangaroo pocket + drawstrings."""
    neck_pos = rig.data.bones[mixamo.bone("Neck")].head_local.copy()
    spine2_pos = rig.data.bones[mixamo.bone("Spine2")].head_local.copy()
    mesh = hoodie_obj.data
    collar_vs = [v.co for v in mesh.vertices if v.co.z > neck_pos.z - 0.05]
    if not collar_vs:
        return
    c_top = max(v.z for v in collar_vs)
    c_back = max(v.y for v in collar_vs)
    c_front = min(v.y for v in collar_vs)
    c_half_w = min(max(abs(v.x) for v in collar_vs if v.z > c_top - 0.05), 0.095)

    # Build BVH of original sweatshirt surface BEFORE editing so pocket conforms with zero clipping!
    deps = bpy.context.evaluated_depsgraph_get()
    bvh_sweat = BVHTree.FromObject(hoodie_obj, deps)
    belly_vs = [v.co for v in mesh.vertices if spine2_pos.z - 0.24 < v.co.z < spine2_pos.z - 0.02 and abs(v.co.x) < 0.14 and v.co.y < 0.0]
    belly_z0 = min(v.z for v in belly_vs) + 0.015 if belly_vs else spine2_pos.z - 0.22
    belly_z1 = belly_z0 + 0.145
    belly_y = min(v.y for v in belly_vs) if belly_vs else c_front - 0.03

    bm = bmesh.new()
    bm.from_mesh(mesh)
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    # 1. Soft draped resting hood tucked neatly behind neck & upper back (no spiky lapels!)
    n_arc = 14
    rings = []
    # (z_back, y_back, width_scale) — front ends smoothly taper down to collar seam
    stations = [
        (c_top - 0.012, c_back + 0.008, 0.96),   # inner collar seam
        (c_top + 0.014, c_back + 0.038, 1.12),   # rolled soft hood rim behind neck
        (c_top + 0.004, c_back + 0.088, 1.18),   # draped hood body
        (c_top - 0.042, c_back + 0.102, 1.00),   # resting fold on upper back
        (c_top - 0.085, c_back + 0.068, 0.72),   # tapered hood tip
    ]
    for si, (z_back, y_back, w_sc) in enumerate(stations):
        ring = []
        for ai in range(n_arc + 1):
            t = ai / n_arc
            ang = math.pi * 0.76 * (t - 0.5)  # -68 deg .. +68 deg (stays behind neck sides, never inside throat!)
            back_w = max(0.0, math.cos(ang)) ** 1.25
            rx = c_half_w * (0.96 + (w_sc - 0.96) * back_w)
            x = math.sin(ang) * rx
            # Front ends sit neatly on the side collar behind the throat
            y = (c_back - 0.015) * (1.0 - back_w) + y_back * back_w
            z_front = c_top - 0.020
            z = z_front * (1.0 - back_w) + z_back * back_w
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)

    for si in range(len(rings) - 1):
        r0, r1 = rings[si], rings[si + 1]
        for ai in range(n_arc):
            try:
                f = bm.faces.new((r0[ai], r0[ai + 1], r1[ai + 1], r1[ai]))
                f.smooth = True
                for loop in f.loops:
                    loop[uv_layer].uv = (0.5, 0.5)
            except ValueError:
                pass
    # Cap hood tip smoothly
    tip = rings[-1]
    mid_tip = bm.verts.new((0.0, c_back + 0.035, c_top - 0.095))
    for ai in range(n_arc):
        try:
            f = bm.faces.new((tip[ai], tip[ai + 1], mid_tip))
            f.smooth = True
            for loop in f.loops:
                loop[uv_layer].uv = (0.5, 0.5)
        except ValueError:
            pass

    # 2. BVH-conformed front kangaroo pocket (smoothly stands +5.5mm off sweatshirt front, zero clipping!)
    pw_bot = 0.125
    pw_top = 0.092
    p_cols, p_rows = 8, 5
    p_grid = []
    for ri in range(p_rows + 1):
        vt = ri / p_rows
        z = belly_z0 + vt * (belly_z1 - belly_z0)
        hw = pw_bot * (1.0 - vt) + pw_top * vt
        row = []
        for ci in range(p_cols + 1):
            ut = ci / p_cols
            x = (ut - 0.5) * 2.0 * hw
            probe = Vector((x, belly_y - 0.12, z))
            hit, nrm, _, _ = bvh_sweat.ray_cast(probe, Vector((0, 1, 0)), 0.25)
            if hit is None:
                hit, nrm, _, _ = bvh_sweat.find_nearest(Vector((x, belly_y, z)))
            if nrm.y > 0:
                nrm = -nrm
            # Smoothly puff center (+6mm) and tuck border (+1.5mm) flush to sweatshirt
            edge_u = math.sin(ut * math.pi)
            edge_v = math.sin(vt * math.pi)
            standoff = 0.0018 + 0.0050 * (edge_u * edge_v) ** 0.55
            row.append(bm.verts.new(hit + nrm * standoff))
        p_grid.append(row)
    for ri in range(p_rows):
        for ci in range(p_cols):
            f = bm.faces.new((p_grid[ri][ci], p_grid[ri][ci + 1], p_grid[ri + 1][ci + 1], p_grid[ri + 1][ci]))
            f.smooth = True
            for loop in f.loops:
                loop[uv_layer].uv = (0.5, 0.5)

    # 3. Two short drawstrings conforming to upper chest front
    for side in (-1.0, 1.0):
        x0 = side * 0.025
        z0 = c_top - 0.032
        r_str = 0.0028
        segs = 5
        s_rings = []
        for si in range(segs + 1):
            t = si / segs
            cz = z0 - t * 0.105
            cx = x0 + side * 0.004 * math.sin(t * math.pi)
            hit, nrm, _, _ = bvh_sweat.ray_cast(Vector((cx, belly_y - 0.12, cz)), Vector((0, 1, 0)), 0.25)
            if hit is not None:
                if nrm.y > 0:
                    nrm = -nrm
                center = hit + nrm * 0.0045
            else:
                center = Vector((cx, c_front - 0.008, cz))
            ring = []
            for ki in range(4):
                a = ki * math.tau / 4.0
                ring.append(bm.verts.new((center.x + r_str * math.cos(a), center.y + r_str * math.sin(a), center.z)))
            s_rings.append(ring)
        for si in range(segs):
            for ki in range(4):
                kn = (ki + 1) % 4
                f = bm.faces.new((s_rings[si][ki], s_rings[si][kn], s_rings[si + 1][kn], s_rings[si + 1][ki]))
                f.smooth = True
                for loop in f.loops:
                    loop[uv_layer].uv = (0.5, 0.5)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()

    # Assign bone weights to newly added vertices
    g_spine2 = hoodie_obj.vertex_groups.get(mixamo.bone("Spine2")) or hoodie_obj.vertex_groups.new(name=mixamo.bone("Spine2"))
    g_spine1 = hoodie_obj.vertex_groups.get(mixamo.bone("Spine1")) or hoodie_obj.vertex_groups.new(name=mixamo.bone("Spine1"))
    g_neck = hoodie_obj.vertex_groups.get(mixamo.bone("Neck")) or hoodie_obj.vertex_groups.new(name=mixamo.bone("Neck"))
    for v in mesh.vertices:
        if len(v.groups) > 0:
            continue
        if v.co.z > c_top - 0.02:
            g_neck.add([v.index], 0.35, "REPLACE")
            g_spine2.add([v.index], 0.65, "REPLACE")
        elif v.co.z > spine2_pos.z:
            g_spine2.add([v.index], 1.0, "REPLACE")
        else:
            g_spine1.add([v.index], 0.65, "REPLACE")
            g_spine2.add([v.index], 0.35, "REPLACE")


def push_clearance(cloth_obj, ref_obj, min_clearance=0.0055, z_min=-10.0, z_max=10.0, extra_zones=()):
    """Push any vertex of cloth_obj that sits closer than min_clearance to ref_obj outward along ref normal."""
    deps = bpy.context.evaluated_depsgraph_get()
    bvh = BVHTree.FromObject(ref_obj, deps)
    pushed = 0
    for v in cloth_obj.data.vertices:
        p = v.co
        if p.z < z_min or p.z > z_max:
            continue
        loc, nrm, _, _ = bvh.find_nearest(p)
        if loc is None:
            continue
        signed = (p - loc).dot(nrm)
        req = min_clearance
        for z0, z1, bonus in extra_zones:
            if z0 <= p.z <= z1:
                req = max(req, min_clearance + bonus)
        if signed < req and (p - loc).length < 0.055:
            v.co = loc + nrm * req
            pushed += 1
    cloth_obj.data.update()
    return pushed


def transfer_bone_weights(target_obj, source_obj, rig):
    """Copy smooth bone weights from source_obj (body_base) to target_obj (garment) via k-NN
    so clothes deform in exact lockstep with the underlying skin in every animation frame."""
    from mathutils.kdtree import KDTree

    deform_bones = {b.name for b in rig.data.bones if b.use_deform}
    src_gnames = {g.index: g.name for g in source_obj.vertex_groups if g.name in deform_bones}
    src_verts = source_obj.data.vertices
    kd = KDTree(len(src_verts))
    src_weights = []
    for i, v in enumerate(src_verts):
        kd.insert(v.co, i)
        ws = [(src_gnames[e.group], e.weight) for e in v.groups if e.group in src_gnames and e.weight > 0]
        src_weights.append(ws)
    kd.balance()

    target_obj.vertex_groups.clear()
    new_groups = {}
    for vi, v in enumerate(target_obj.data.vertices):
        found = kd.find_n(v.co, 4)
        accum = {}
        for _, idx, dist in found:
            w_inv = 1.0 / max(dist, 0.002) ** 2
            for bname, bw in src_weights[idx]:
                accum[bname] = accum.get(bname, 0.0) + bw * w_inv
        top4 = sorted(accum.items(), key=lambda kv: -kv[1])[:4]
        if not top4:
            top4 = [(mixamo.bone(mixamo.HIPS), 1.0)]
        tot = sum(w for _, w in top4)
        for bname, bw in top4:
            if bname not in new_groups:
                new_groups[bname] = target_obj.vertex_groups.new(name=bname)
            new_groups[bname].add([vi], bw / tot, "REPLACE")


# ---------------------------------------------------------------- beard & accessory builders

def build_beard_stubble(body_obj, head_bone_pos, landmarks, rig):
    """Build a thin conforming stubble mesh over the male jaw/chin/upper-lip/sideburn region ONLY."""
    src = body_obj.data
    nose_tip = landmarks["nose_tip"]
    chin_z = landmarks["chin_z"]
    # Anatomically anchored from measured nose_tip & chin_z
    mouth_z = chin_z + (nose_tip.z - chin_z) * 0.48
    nose_base_z = nose_tip.z - 0.011

    def in_beard_zone(c):
        # Strictly below nose base, front/sides of lower face & under-chin
        if c.z < chin_z - 0.018 or c.z > nose_base_z + 0.022:
            return False
        if c.y > head_bone_pos.y + 0.006:
            return False
        ax = abs(c.x)
        # Upper lip mustache strip (strictly below nose base, above upper lip, narrow)
        if mouth_z + 0.005 <= c.z <= nose_base_z - 0.002 and ax < 0.030 and c.y < nose_tip.y + 0.048:
            return True
        # Exclude lip slit / mouth interior
        if abs(c.z - mouth_z) < 0.010 and ax < 0.028 and c.y < nose_tip.y + 0.055:
            return False
        # Chin + jawline + lower cheeks swooping gracefully up toward sideburns (NEVER onto upper cheeks/nose!)
        cheek_curve = mouth_z - 0.004 + (ax / 0.072) ** 1.8 * 0.042
        if c.z <= cheek_curve and ax < 0.076:
            # Follow underside of jaw cleanly without extending down neck
            jaw_floor = chin_z - 0.014 + max(0.0, c.y - (head_bone_pos.y - 0.045)) * 0.65
            if c.z >= jaw_floor:
                return True
        return False

    keep_polys = [p.index for p in src.polygons if in_beard_zone(p.center)]
    mesh = bpy.data.meshes.new("beard_stubble__m_mesh")
    old_to_new = {}
    verts = []
    faces = []
    for pi in keep_polys:
        poly = src.polygons[pi]
        face = []
        for vi in poly.vertices:
            if vi not in old_to_new:
                v = src.vertices[vi]
                old_to_new[vi] = len(verts)
                verts.append(v.co + v.normal * 0.0012)
            face.append(old_to_new[vi])
        faces.append(face)

    mesh.from_pydata(verts, [], faces)
    mesh.update()
    for p in mesh.polygons:
        p.use_smooth = True

    uv_layer = mesh.uv_layers.new(name="UVMap")
    zs = [v.co.z for v in mesh.vertices]
    z_min, z_span = min(zs), max(max(zs) - min(zs), 1e-4)
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            ang = math.atan2(co.x, -(co.y - head_bone_pos.y))
            u = np.clip(0.5 + ang / (math.pi * 0.85), 0.05, 0.95)
            v = np.clip((co.z - z_min) / z_span, 0.05, 0.95)
            uv_layer.data[li].uv = (float(u), float(v))

    obj = bpy.data.objects.new("beard_stubble__m", mesh)
    bpy.context.scene.collection.objects.link(obj)
    g_head = obj.vertex_groups.new(name=mixamo.bone("Head"))
    g_head.add(list(range(len(verts))), 1.0, "REPLACE")
    return obj


def build_beard_full(body_obj, head_bone_pos, landmarks, rig):
    """Build a sculpted volumetric full beard + mustache mesh conforming to the male jaw/chin."""
    stubble = build_beard_stubble(body_obj, head_bone_pos, landmarks, rig)
    mesh = stubble.data.copy()
    mesh.name = "beard_full__m_mesh"
    bpy.data.objects.remove(stubble, do_unlink=True)

    obj = bpy.data.objects.new("beard_full__m", mesh)
    bpy.context.scene.collection.objects.link(obj)

    zs = [v.co.z for v in mesh.vertices]
    z_min, z_max = min(zs), max(zs)
    z_span = max(z_max - z_min, 1e-4)
    xs = [abs(v.co.x) for v in mesh.vertices]
    x_max = max(xs) if xs else 0.07

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    boundary = {v.index for v in bm.verts if v.is_boundary}
    near1 = set()
    for e in bm.edges:
        if e.verts[0].index in boundary:
            near1.add(e.verts[1].index)
        if e.verts[1].index in boundary:
            near1.add(e.verts[0].index)
    near1 -= boundary

    for v in bm.verts:
        t_z = (v.co.z - z_min) / z_span
        t_x = abs(v.co.x) / max(x_max, 1e-4)
        fullness = (1.0 - 0.45 * t_z) * (1.0 - 0.28 * t_x)
        if v.index in boundary:
            if t_z < 0.30:
                v.co += Vector((0.0, -0.005 * fullness, -0.015 * (1.0 - t_x * 0.55)))
            else:
                v.co += v.normal * 0.0015
        else:
            factor = 0.65 if v.index in near1 else 1.0
            v.co += v.normal * (0.0095 * fullness * factor)
            v.co.z -= 0.009 * (1.0 - t_z) * factor
            v.co.y -= 0.003 * (1.0 - t_z) * factor

    bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if v.index not in boundary], factor=0.45, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    for p in mesh.polygons:
        p.use_smooth = True

    uv_layer = mesh.uv_layers.active
    zs = [v.co.z for v in mesh.vertices]
    z_min, z_span = min(zs), max(max(zs) - min(zs), 1e-4)
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            ang = math.atan2(co.x, -(co.y - head_bone_pos.y))
            u = np.clip(0.5 + ang / (math.pi * 0.85), 0.05, 0.95)
            v = np.clip((co.z - z_min) / z_span, 0.04, 0.95)
            uv_layer.data[li].uv = (float(u), float(v))

    g_head = obj.vertex_groups.new(name=mixamo.bone("Head"))
    g_head.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
    return obj


def _face_landmarks(body_obj, eyes_obj, head_bone_pos):
    """Measure sub-millimeter facial landmarks directly from the fitted eyes and head mesh."""
    eye_vs = [v.co for v in eyes_obj.data.vertices]
    eye_z = sum(v.z for v in eye_vs) / len(eye_vs)
    eye_front_y = min(v.y for v in eye_vs)
    left_eye_x = [v.x for v in eye_vs if v.x > 0]
    right_eye_x = [v.x for v in eye_vs if v.x < 0]
    lens_cx = 0.5 * ((sum(left_eye_x) / len(left_eye_x)) - (sum(right_eye_x) / len(right_eye_x)))

    vs = [v.co for v in body_obj.data.vertices if v.co.z > head_bone_pos.z - 0.05]
    front = [v for v in vs if v.y < head_bone_pos.y and abs(v.x) < 0.095]
    # Nose tip strictly below eye_z and within center strip |x| < 0.015
    nose_cands = [v for v in front if eye_z - 0.055 <= v.z <= eye_z - 0.008 and abs(v.x) < 0.015]
    nose_tip = min(nose_cands, key=lambda v: v.y) if nose_cands else Vector((0.0, eye_front_y - 0.025, eye_z - 0.025))
    # Nose bridge right between the eyes at eye_z
    bridge_cands = [v for v in front if abs(v.x) < 0.010 and abs(v.z - eye_z) < 0.008]
    bridge_y = min(v.y for v in bridge_cands) if bridge_cands else eye_front_y - 0.010
    # Temple width at eye height
    temple_vs = [v for v in vs if abs(v.z - eye_z) < 0.018 and head_bone_pos.y - 0.06 < v.y < head_bone_pos.y + 0.03]
    half_w = max(abs(v.x) for v in temple_vs) if temple_vs else 0.074
    chin_cands = [v for v in front if abs(v.x) < 0.022 and v.z < nose_tip.z - 0.04 and v.y < head_bone_pos.y - 0.035]
    chin_z = min(v.z for v in chin_cands) if chin_cands else eye_z - 0.115
    return {
        "nose_tip": nose_tip.copy(),
        "eye_z": eye_z,
        "lens_cx": lens_cx,
        "bridge_y": bridge_y,
        "half_w": half_w,
        "chin_z": chin_z,
        "ear_y": head_bone_pos.y + 0.008,
        "ear_z": eye_z - 0.004,
    }


def _add_tube_loop(bm, uv_layer, points, radius, closed, uv_rect, sides=6):
    """Sweep a circular cross-section along 3D points."""
    u0, v0, u1, v1 = uv_rect
    n = len(points)
    rings = []
    for i, p in enumerate(points):
        if closed:
            tangent = (points[(i + 1) % n] - points[(i - 1) % n]).normalized()
        elif i == 0:
            tangent = (points[1] - points[0]).normalized()
        elif i == n - 1:
            tangent = (points[-1] - points[-2]).normalized()
        else:
            tangent = (points[i + 1] - points[i - 1]).normalized()
        up = Vector((0, 0, 1)) if abs(tangent.z) < 0.9 else Vector((1, 0, 0))
        side_a = tangent.cross(up).normalized()
        side_b = tangent.cross(side_a).normalized()
        ring = []
        for s in range(sides):
            ang = s * math.tau / sides
            offset = (side_a * math.cos(ang) + side_b * math.sin(ang)) * radius
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)
    seg_count = n if closed else n - 1
    for i in range(seg_count):
        r0 = rings[i]
        r1 = rings[(i + 1) % n]
        for s in range(sides):
            sn = (s + 1) % sides
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.smooth = True
            for loop in f.loops:
                loop[uv_layer].uv = ((u0 + u1) * 0.5, (v0 + v1) * 0.5)


def build_glasses(name, landmarks, rig):
    """Build realistic thin-rimmed eyeglasses fitted to the given facial landmarks."""
    eye_z = landmarks["eye_z"]
    # Sit just in front of nose bridge & brow ridge
    front_y = landmarks["bridge_y"] - 0.015
    hw = landmarks["half_w"]
    ear_y = landmarks["ear_y"]
    ear_z = landmarks["ear_z"]

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    # Cell 0 of acc atlas: dark acetate frame; Cell 1: brushed metal bridge/hinge
    frame_uv = (0.05, 0.05, 0.45, 0.45)
    metal_uv = (0.55, 0.05, 0.95, 0.45)

    # Left & right rounded-rectangular rims centered accurately on the actual eyeballs
    lens_cx = landmarks.get("lens_cx", 0.032)
    lens_rx = 0.022
    lens_rz = 0.0155
    for sign in (-1.0, 1.0):
        pts = []
        steps = 16
        for i in range(steps):
            ang = i * math.tau / steps
            ca, sa = math.cos(ang), math.sin(ang)
            # Superellipse (n=2.6) for classic rectangular-rounded eyewear silhouette
            sx = math.copysign(abs(ca) ** 0.78, ca) * lens_rx
            sz = math.copysign(abs(sa) ** 0.78, sa) * lens_rz
            # Slight wrap curvature along Y
            x = sign * lens_cx + sx
            y = front_y + 0.004 * (abs(x) / 0.06) ** 2
            pts.append(Vector((x, y, eye_z + sz)))
        _add_tube_loop(bm, uv_layer, pts, 0.0024, True, frame_uv, sides=6)

        # Temple arm from outer rim back over ear and curving down behind ear (hug temples cleanly)
        outer_x = sign * (lens_cx + lens_rx + 0.001)
        temple_x = sign * min(hw * 0.84, 0.072)
        ear_pts = [
            Vector((outer_x, front_y + 0.005, eye_z + 0.004)),
            Vector((temple_x, front_y + 0.035, eye_z + 0.004)),
            Vector((temple_x, ear_y - 0.008, ear_z + 0.008)),
            Vector((temple_x, ear_y + 0.010, ear_z + 0.004)),
            Vector((temple_x - sign * 0.004, ear_y + 0.020, ear_z - 0.014)),
            Vector((temple_x - sign * 0.006, ear_y + 0.018, ear_z - 0.026)),
        ]
        _add_tube_loop(bm, uv_layer, ear_pts, 0.0019, False, frame_uv, sides=5)

    # Nose bridge arch
    bridge_pts = [
        Vector((-0.0105, front_y + 0.001, eye_z + 0.004)),
        Vector((-0.0045, front_y - 0.001, eye_z + 0.007)),
        Vector((0.0045, front_y - 0.001, eye_z + 0.007)),
        Vector((0.0105, front_y + 0.001, eye_z + 0.004)),
    ]
    _add_tube_loop(bm, uv_layer, bridge_pts, 0.0017, False, metal_uv, sides=5)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    g_head = obj.vertex_groups.new(name=mixamo.bone("Head"))
    g_head.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
    return obj


def build_dust_mask(name, body_obj, head_bone_pos, landmarks, rig):
    """Build a realistic fitted cloth dust mask covering nose bridge, cheeks, and chin + elastic ear loops."""
    nose_tip = landmarks["nose_tip"]
    eye_z = landmarks["eye_z"]
    chin_z = landmarks["chin_z"]
    hw = landmarks["half_w"]
    ear_y = landmarks["ear_y"]
    ear_z = landmarks["ear_z"]

    deps = bpy.context.evaluated_depsgraph_get()
    bvh = BVHTree.FromObject(body_obj, deps)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    # Cell 2 (top-left of acc atlas): woven cloth dust mask; Cell 3: elastic straps
    cols, rows = 14, 10
    grid = []
    # Top of mask sits right on mid-nose bridge, slopes slightly down across cheeks
    # Bottom wraps neatly under chin
    for ri in range(rows + 1):
        vt = ri / rows  # 0 = under chin, 1 = nose bridge
        row = []
        for ci in range(cols + 1):
            ut = ci / cols  # 0 = right cheek, 0.5 = center seam, 1 = left cheek
            ang = (ut - 0.5) * math.pi * 0.72  # -65 deg .. +65 deg
            center_weight = math.cos(ang)  # 1 at nose/chin center, ~0.42 at cheek edge
            # Height envelope: taller over nose bridge at center, narrower at cheek straps
            z_top = (eye_z - 0.008) * (0.65 + 0.35 * center_weight) + (eye_z - 0.032) * (1.0 - (0.65 + 0.35 * center_weight))
            z_bot = (chin_z - 0.006) * center_weight + (chin_z + 0.028) * (1.0 - center_weight)
            z = z_bot + vt * (z_top - z_bot)
            # Ray/probe inward from front arc onto actual face surface
            r_probe = 0.14
            probe = Vector((math.sin(ang) * r_probe, head_bone_pos.y - math.cos(ang) * r_probe, z))
            # Cast from probe toward head center at height z
            target = Vector((0.0, head_bone_pos.y + 0.01, z))
            direction = (target - probe).normalized()
            hit, nrm, _, _ = bvh.ray_cast(probe, direction, 0.22)
            if hit is None:
                hit, nrm, _, _ = bvh.find_nearest(Vector((math.sin(ang) * 0.075, nose_tip.y + 0.03, z)))
            # Cloth mask stands smoothly off the mouth/nose tip (tented front seam!) and hugs cheeks/chin
            standoff = 0.0045 + 0.0095 * (center_weight ** 1.6) * math.sin(vt * math.pi)
            # Subtle horizontal pleat/seam ridge along center
            pleat = 0.0022 * math.sin(vt * math.pi * 3.0) * center_weight
            p = hit + nrm * (standoff + pleat)
            # Ensure center seam stays smooth & never sinks into nose tip
            if abs(ut - 0.5) < 0.08:
                p.y = min(p.y, nose_tip.y - 0.0045 + abs(vt - 0.65) * 0.012)
            row.append(bm.verts.new(p))
        grid.append(row)

    # Outer mask cloth faces
    for ri in range(rows):
        for ci in range(cols):
            f = bm.faces.new((grid[ri][ci], grid[ri][ci + 1], grid[ri + 1][ci + 1], grid[ri + 1][ci]))
            f.smooth = True
            for li, loop in enumerate(f.loops):
                u = 0.04 + 0.42 * ((ci + (li in (1, 2))) / cols)
                v = 0.54 + 0.42 * ((ri + (li in (2, 3))) / rows)
                loop[uv_layer].uv = (u, v)

    # Give the mask edge a clean 2.5mm rolled cloth rim (back-folded thickness so no paper-thin edge shows)
    rim_verts = []
    # Top, bottom, left, right boundary edges
    boundary_edges = [e for e in bm.edges if e.is_boundary]
    res = bmesh.ops.extrude_edge_only(bm, edges=boundary_edges)
    ext_verts = [ele for ele in res["geom"] if isinstance(ele, bmesh.types.BMVert)]
    for v in ext_verts:
        # Pull inward 2.5mm toward head center
        toward = (Vector((0.0, head_bone_pos.y + 0.01, v.co.z)) - v.co).normalized()
        v.co += toward * 0.0028

    # Elastic ear loops on both sides (hug cheek/ear cleanly without bowing out)
    strap_uv = (0.55, 0.55, 0.95, 0.95)
    for side_idx, sign in ((0, -1.0), (cols, 1.0)):
        p_top = grid[rows - 1][side_idx].co.copy()
        p_bot = grid[1][side_idx].co.copy()
        ear_x = sign * min(hw * 0.85, 0.073)
        loop_pts = [
            p_top,
            Vector((ear_x, (p_top.y + ear_y) * 0.5, (p_top.z + ear_z + 0.015) * 0.5)),
            Vector((ear_x, ear_y + 0.008, ear_z + 0.012)),
            Vector((ear_x, ear_y + 0.016, ear_z - 0.008)),
            Vector((ear_x - sign * 0.003, ear_y + 0.008, ear_z - 0.025)),
            Vector((ear_x * 0.95, (p_bot.y + ear_y) * 0.5, (p_bot.z + ear_z - 0.020) * 0.5)),
            p_bot,
        ]
        _add_tube_loop(bm, uv_layer, loop_pts, 0.0017, False, strap_uv, sides=5)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    g_head = obj.vertex_groups.new(name=mixamo.bone("Head"))
    g_head.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
    return obj


# ---------------------------------------------------------------- rig & shape-key pipeline

def align_female_rig_to_shared(f_rig, shared_bones):
    """Gently pose f_rig so limb joints (knees, ankles, elbows, wrists, hands, head)
    sit on shared_rig's joint positions while keeping feminine shoulder/waist/hip silhouette."""
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = f_rig
    f_rig.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")

    # 1. Align Hips translation to shared Hips (fixes the ~24mm pelvis Y offset and ~11mm Z offset)
    hips_name = mixamo.bone("Hips")
    hips_pb = f_rig.pose.bones[hips_name]
    cur_hips = (f_rig.matrix_world @ hips_pb.matrix).to_translation()
    tgt_hips = shared_bones[hips_name]
    delta = tgt_hips - cur_hips
    hips_pb.matrix = Matrix.Translation(delta) @ hips_pb.matrix
    bpy.context.view_layer.update()

    # 2. Walk down chains: match direction and segment length so wrists/hands/knees/ankles/head align!
    # Keep LeftShoulder/RightShoulder blend moderate (0.45) so female shoulders stay slimmer than male.
    for short_name in mixamo.ORDER:
        bname = mixamo.bone(short_name)
        child_short = mixamo.CHAIN.get(short_name)
        if not child_short or bname not in f_rig.pose.bones:
            continue
        cname = mixamo.bone(child_short)
        if cname not in f_rig.pose.bones or bname not in shared_bones or cname not in shared_bones:
            continue
        pb = f_rig.pose.bones[bname]
        head_cur = (f_rig.matrix_world @ pb.matrix).to_translation()
        child_cur = (f_rig.matrix_world @ f_rig.pose.bones[cname].matrix).to_translation()
        cur_vec = child_cur - head_cur
        # Target child position: keep female shoulders slimmer in X, but match shared Z height
        # so LeftArm/RightArm rotate cleanly around shared_rig's shoulder pivot without boxy shelves!
        tgt_child = shared_bones[cname].copy()
        if short_name in ("LeftShoulder", "RightShoulder"):
            tgt_child.x = head_cur.x + (child_cur.x - head_cur.x) * 0.55 + (tgt_child.x - head_cur.x) * 0.45
            tgt_child.z = head_cur.z + (child_cur.z - head_cur.z) * 0.12 + (tgt_child.z - head_cur.z) * 0.88
        want_vec = tgt_child - head_cur
        if cur_vec.length < 1e-5 or want_vec.length < 1e-5:
            continue
        rot = cur_vec.normalized().rotation_difference(want_vec.normalized()).to_matrix().to_4x4()
        # Scale along bone's local Y axis so child joint lands on tgt_child
        max_sc = 1.22 if short_name in ("Spine", "Spine1", "Spine2", "Neck") else 1.15
        scale_y = max(0.86, min(max_sc, want_vec.length / cur_vec.length))
        # Apply rotation about head_cur, then length scale along bone local Y
        world_m = f_rig.matrix_world @ pb.matrix
        turned = Matrix.Translation(head_cur) @ rot @ Matrix.Translation(-head_cur) @ world_m
        # Scale only along Y (length) so limb thickness stays feminine!
        scale_mat = Matrix.Diagonal((1.0, scale_y, 1.0, 1.0))
        pb.matrix = f_rig.matrix_world.inverted() @ (turned @ scale_mat)
        bpy.context.view_layer.update()

    bpy.ops.object.mode_set(mode="OBJECT")


def compute_head_shape_deltas(base, gender, fit_matrix, mpfb_rig):
    """Evaluate the 5 face/age shape keys on the MPFB base mesh in final fitted space.

    Returns dict: shape_name -> list of Vector deltas (same length as Hide-helpers-evaluated body).
    All deltas are smoothly masked to 0 below the collar so clothes are 100% unaffected.
    """
    from bl_ext.user_default.mpfb.services.locationservice import LocationService
    from bl_ext.user_default.mpfb.services.targetservice import TargetService

    tdir = Path(LocationService.get_mpfb_data("targets"))
    # Disable all clothes Delete masks, keep ONLY Hide helpers + Armature so vertex count is canonical
    saved_vis = [(m, m.show_viewport) for m in base.modifiers]
    for m in base.modifiers:
        m.show_viewport = (m.type == "ARMATURE") or (m.type == "MASK" and m.vertex_group == "body")
    bpy.context.view_layer.update()

    def snapshot_world_verts():
        g = bpy.context.evaluated_depsgraph_get()
        ev = base.evaluated_get(g)
        m = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=False, depsgraph=g)
        m.transform(fit_matrix @ base.matrix_world)
        pts = [v.co.copy() for v in m.vertices]
        bpy.data.meshes.remove(m)
        return pts

    neutral = snapshot_world_verts()
    neck_z = (fit_matrix @ (mpfb_rig.matrix_world @ mpfb_rig.pose.bones[mixamo.bone("Neck")].matrix).to_translation()).z
    # Smooth vertical mask: 0.0 below neck_z + 0.005, 1.0 above neck_z + 0.050 (collar & lower neck stay 100% still!)
    z_lo = neck_z + 0.005
    z_hi = neck_z + 0.050

    def head_mask(p):
        if p.z <= z_lo:
            return 0.0
        if p.z >= z_hi:
            return 1.0
        t = (p.z - z_lo) / (z_hi - z_lo)
        return t * t * (3.0 - 2.0 * t)

    # Evaluate pure anatomical face/age targets (no full-body macro hunch/stoop offsets!).
    deltas_by_name = {}
    for sk_name in SHAPE_KEY_NAMES:
        loaded = []
        for rel, w in SHAPE_RECIPES[sk_name]:
            p = tdir / rel
            if not p.exists():
                log("WARNING: missing target", rel)
                continue
            sk = TargetService.load_target(base, str(p), weight=w)
            loaded.append(sk)
        bpy.context.view_layer.update()
        deformed = snapshot_world_verts()
        deltas = [(deformed[i] - neutral[i]) * head_mask(neutral[i]) for i in range(len(neutral))]
        deltas_by_name[sk_name] = deltas
        for sk in loaded:
            sk.value = 0.0
            base.shape_key_remove(sk)

    for m, vis in saved_vis:
        m.show_viewport = vis
    bpy.context.view_layer.update()
    return neutral, deltas_by_name


def transfer_shape_keys(target_obj, ref_positions, ref_deltas_dict, rigid=False):
    """Bake the 5 face/age shape keys onto target_obj by nearest-vertex interpolation from ref_positions.

    If rigid=True (e.g. eyeglasses), applies the average delta of the nearest anchor points so
    frames translate cleanly with the nose bridge without warping lenses.
    """
    from mathutils.kdtree import KDTree

    kd = KDTree(len(ref_positions))
    for i, p in enumerate(ref_positions):
        kd.insert(p, i)
    kd.balance()

    # Precompute k=4 inverse-distance weights for every vertex in target_obj
    n_verts = len(target_obj.data.vertices)
    if target_obj.data.shape_keys is None:
        target_obj.shape_key_add(name="Basis", from_mix=False)

    if rigid:
        # Use nearest reference vertices around center bridge
        bridge_anchors = [kd.find(v.co)[1] for v in target_obj.data.vertices if abs(v.co.x) < 0.025]
        if not bridge_anchors:
            bridge_anchors = [kd.find(v.co)[1] for v in target_obj.data.vertices]
        for sk_name in SHAPE_KEY_NAMES:
            deltas = ref_deltas_dict[sk_name]
            avg = sum((deltas[idx] for idx in bridge_anchors), Vector()) / max(1, len(bridge_anchors))
            sk = target_obj.shape_key_add(name=sk_name, from_mix=False)
            sk.value = 0.0
            for vi, v in enumerate(target_obj.data.vertices):
                sk.data[vi].co = v.co + avg
        return

    neighbors = []
    for v in target_obj.data.vertices:
        found = kd.find_n(v.co, 4)
        # If exact vertex match (< 0.2mm), use direct weight 1.0
        if found[0][2] < 0.0002:
            neighbors.append([(found[0][1], 1.0)])
        else:
            ws = [(idx, 1.0 / max(dist, 1e-4) ** 2) for _, idx, dist in found]
            tot = sum(w for _, w in ws)
            neighbors.append([(idx, w / tot) for idx, w in ws])

    for sk_name in SHAPE_KEY_NAMES:
        deltas = ref_deltas_dict[sk_name]
        sk = target_obj.shape_key_add(name=sk_name, from_mix=False)
        sk.value = 0.0
        for vi, v in enumerate(target_obj.data.vertices):
            d = Vector((0.0, 0.0, 0.0))
            for idx, w in neighbors[vi]:
                d += deltas[idx] * w
            sk.data[vi].co = v.co + d


def decimate_body_protecting_face(body_obj, head_bone_z, target_tris=8200, delimit_material=False):
    """Decimate torso/arms/legs cleanly while keeping face, neck, hands, and region seams intact.

    NOTE: Blender's DECIMATE modifier ratio is ALWAYS target_total / current_total across the whole mesh,
    while vertex_group biases WHICH vertices collapse preferentially. When delimit_material=True,
    material boundaries (body cover-region seams) are preserved with exact shared boundary vertices.
    """
    cur_tris = tris_of(body_obj)
    if cur_tris <= target_tris:
        return
    vg = body_obj.vertex_groups.new(name="_decimate_body")
    front_face_ys = [v.co.y for v in body_obj.data.vertices if v.co.z > head_bone_z]
    min_y = min(front_face_ys) if front_face_ys else -0.12
    for v in body_obj.data.vertices:
        # Weight 0.05 on front face (preserve eyes/nose/mouth/jaw detail),
        # 0.25 on exposed hands, forearms (|x| > 0.28), neck, and bare-in-shorts legs (z in 0.20..0.88),
        # 1.00 on always-covered torso, upper hips, feet, and back of head.
        if v.co.z >= head_bone_z - 0.015 and v.co.y < min_y + 0.105 and abs(v.co.x) < 0.082:
            w = 0.05
        elif abs(v.co.x) > 0.28 or (0.20 <= v.co.z <= 0.88) or (head_bone_z - 0.09 <= v.co.z < head_bone_z - 0.015 and abs(v.co.x) < 0.08):
            w = 0.25
        else:
            w = 1.0
        vg.add([v.index], w, "REPLACE")
    mod = body_obj.modifiers.new("BodyBudget", "DECIMATE")
    mod.ratio = max(0.25, min(0.95, target_tris / cur_tris))
    mod.vertex_group = vg.name
    mod.vertex_group_factor = 0.85
    mod.use_collapse_triangulate = True
    if delimit_material:
        mod.delimit = {"MATERIAL"}
    with bpy.context.temp_override(object=body_obj, active_object=body_obj):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    vg_ref = body_obj.vertex_groups.get("_decimate_body")
    if vg_ref is not None:
        body_obj.vertex_groups.remove(vg_ref)


def freeze_mesh(obj, fit_matrix, keep_masks=()):
    """Evaluate modifiers (only ARMATURE + listed MASK vertex groups) and replace mesh data."""
    saved = [(m, m.show_viewport) for m in obj.modifiers]
    for m in obj.modifiers:
        if m.type == "ARMATURE":
            m.show_viewport = True
        elif m.type == "MASK":
            m.show_viewport = (m.vertex_group in keep_masks)
        else:
            m.show_viewport = True
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(graph), preserve_all_data_layers=True, depsgraph=graph)
    mesh.transform(fit_matrix @ obj.matrix_world)
    obj.modifiers.clear()
    obj.parent = None
    if obj.data.shape_keys:
        obj.shape_key_clear()
    obj.data = mesh
    obj.matrix_world = Matrix.Identity(4)
    for p in obj.data.polygons:
        p.use_smooth = True
    for layer in list(obj.data.color_attributes):
        obj.data.color_attributes.remove(layer)


def compute_garment_covered_faces(body_obj, garment_obj, del_vg_name, inset_m=COVER_INSET_M):
    """Compute body face indices fully covered by garment_obj, inset by inset_m (1.5cm)
    inside the garment's skin-exposing open boundaries.

    Combines MPFB's Delete.<suit> group (restricted to garment_obj's proximity) with geometric
    enclosure ray-casting, then performs geodesic Dijkstra erosion inward from the true boundary
    ring of covered vertices so hiding the region never opens a gap under a garment edge.
    """
    mesh = body_obj.data
    deps = bpy.context.evaluated_depsgraph_get()
    bvh = BVHTree.FromObject(garment_obj, deps)

    gvs = [v.co for v in garment_obj.data.vertices]
    gx0, gx1 = min(v.x for v in gvs) - 0.015, max(v.x for v in gvs) + 0.015
    gy0, gy1 = min(v.y for v in gvs) - 0.015, max(v.y for v in gvs) + 0.015
    gz0, gz1 = min(v.z for v in gvs) - 0.015, max(v.z for v in gvs) + 0.015

    del_vids = set()
    if del_vg_name and del_vg_name in body_obj.vertex_groups:
        gi = body_obj.vertex_groups[del_vg_name].index
        del_vids = {v.index for v in mesh.vertices if any(e.group == gi and e.weight > 0.5 for e in v.groups)}

    raw_verts = set()
    for v in mesh.vertices:
        p = v.co
        if not (gx0 <= p.x <= gx1 and gy0 <= p.y <= gy1 and gz0 <= p.z <= gz1):
            continue
        n = v.normal
        hit, _, _, hit_d = bvh.ray_cast(p - n * 0.014, n, 0.095)
        if hit is not None and hit_d <= 0.095:
            raw_verts.add(v.index)
            continue
        loc, _, _, dist = bvh.find_nearest(p)
        if loc is not None and dist < 0.036:
            if v.index in del_vids or (loc - p).dot(n) > -0.010:
                raw_verts.add(v.index)

    adj = defaultdict(list)
    for e in mesh.edges:
        a, b = e.vertices[0], e.vertices[1]
        d = (mesh.vertices[a].co - mesh.vertices[b].co).length
        adj[a].append((b, d))
        adj[b].append((a, d))

    # Fill tiny enclosed interior creases (< 80 verts) such as deep armpit/crotch/toe folds
    uncovered = set(range(len(mesh.vertices))) - raw_verts
    visited = set()
    for start in list(uncovered):
        if start in visited:
            continue
        comp = []
        q = [start]
        visited.add(start)
        while q:
            cur = q.pop()
            comp.append(cur)
            for nb, _ in adj[cur]:
                if nb in uncovered and nb not in visited:
                    visited.add(nb)
                    q.append(nb)
        if len(comp) < 80:
            raw_verts.update(comp)

    # Remove tiny stray covered islands (< 30 verts)
    visited = set()
    for start in list(raw_verts):
        if start in visited:
            continue
        comp = []
        q = [start]
        visited.add(start)
        while q:
            cur = q.pop()
            comp.append(cur)
            for nb, _ in adj[cur]:
                if nb in raw_verts and nb not in visited:
                    visited.add(nb)
                    q.append(nb)
        if len(comp) < 30:
            raw_verts.difference_update(comp)

    # Seed geodesic Dijkstra at dist=0 on the outermost covered vertices (bordering uncovered skin)
    # so even coarse limb quads keep >=1 ring (~1.5-3cm) tucked safely underneath garment openings.
    dist_to_open = {}
    heap = []
    for v in raw_verts:
        if any(nb not in raw_verts for nb, _ in adj[v]):
            dist_to_open[v] = 0.0
            heapq.heappush(heap, (0.0, v))

    while heap:
        d, u = heapq.heappop(heap)
        if d > dist_to_open.get(u, 1e9) or d > inset_m + 0.01:
            continue
        for nb, w in adj[u]:
            if nb in raw_verts:
                nd = d + w
                if nd < dist_to_open.get(nb, 1e9):
                    dist_to_open[nb] = nd
                    heapq.heappush(heap, (nd, nb))

    inset_verts = {v for v in raw_verts if dist_to_open.get(v, 1e9) >= inset_m}
    return {p.index for p in mesh.polygons if all(vi in inset_verts for vi in p.vertices)}


def _name_cover_region(sig_short, face_centers, used_names):
    """Map a frozenset of short garment names (without __m/__f) to a readable lowercase single word."""
    s = frozenset(sig_short)
    canonical = {
        frozenset(): "head",
        frozenset({"top_jacket", "top_tee", "top_hoodie"}): "torso",
        frozenset({"top_jacket", "top_hoodie"}): "forearm",
        frozenset({"top_jacket"}): "collar",
        frozenset({"top_hoodie"}): "hoodneck",
        frozenset({"top_tee"}): "teezone",
        frozenset({"top_jacket", "top_tee", "top_hoodie", "bottom_pants", "bottom_shorts"}): "waist",
        frozenset({"bottom_pants", "bottom_shorts"}): "thigh",
        frozenset({"bottom_pants"}): "shin",
        frozenset({"bottom_pants", "shoes_sneakers", "shoes_boots"}): "ankle",
        frozenset({"shoes_sneakers", "shoes_boots"}): "foot",
        frozenset({"shoes_boots"}): "bootshin",
        frozenset({"shoes_sneakers"}): "sockshin",
    }
    base = canonical.get(s)
    if base is None:
        cz = sum(c.z for c in face_centers) / max(1, len(face_centers))
        cx = sum(abs(c.x) for c in face_centers) / max(1, len(face_centers))
        if cz > 1.32 and cx > 0.35:
            base = "forearm"
        elif cz > 1.32 and cx > 0.18:
            base = "upperarm"
        elif cz > 1.10:
            base = "torso"
        elif cz > 0.88:
            base = "waist"
        elif cz > 0.62:
            base = "thigh"
        elif cz > 0.42:
            base = "knee"
        elif cz > 0.22:
            base = "shin"
        else:
            base = "foot"
    if base not in used_names:
        used_names.add(base)
        return base
    for suf in "abcdefgh":
        cand = f"{base}{suf}"
        if cand not in used_names:
            used_names.add(cand)
            return cand
    raise RuntimeError(f"Could not allocate unique region name for {base}")


def partition_body_by_cover(body_obj, gender, garment_objs, raw_del_map, inset_m=COVER_INSET_M):
    """Partition undecimated body_obj polygons into <=12 cover regions (same covering-garment set).

    Guarantees exact cover invariant: for every garment g in covers(region), 100% of faces in
    region are covered by g (with >=inset_m margin inside g's open edges).
    Assigns temporary region material_index on body_obj so DECIMATE(delimit={'MATERIAL'})
    preserves seamless shared boundaries before splitting.
    """
    cov_faces = {}
    for gname, gobj in garment_objs.items():
        cov_faces[gname] = compute_garment_covered_faces(body_obj, gobj, raw_del_map.get(gname, ""), inset_m=inset_m)

    # Group faces by exact covering garment signature
    sig_to_faces = defaultdict(list)
    for poly in body_obj.data.polygons:
        sig = frozenset(g for g, fset in cov_faces.items() if poly.index in fset)
        sig_to_faces[sig].append(poly.index)

    # Consolidate tiny slivers (< 40 faces) or excess signatures (> MAX_BODY_REGIONS) conservatively
    # into their largest existing strict subset S' < S (preferring subsets that preserve full-slot cover).
    full_top = frozenset(f"top_{o}__{gender}" for o in ("jacket", "tee", "hoodie"))
    full_bot = frozenset(f"bottom_{o}__{gender}" for o in ("pants", "shorts"))
    full_sho = frozenset(f"shoes_{o}__{gender}" for o in ("sneakers", "boots"))

    def has_full_slot(sig):
        return full_top.issubset(sig) or full_bot.issubset(sig) or full_sho.issubset(sig)

    major_sigs = {s for s, fs in sig_to_faces.items() if len(fs) >= 40 or len(s) == 0}
    while len(major_sigs) > MAX_BODY_REGIONS:
        # Drop smallest non-empty major sig
        victim = min((s for s in major_sigs if len(s) > 0), key=lambda s: len(sig_to_faces[s]))
        major_sigs.remove(victim)

    merged_faces = defaultdict(list)
    for sig, flist in sig_to_faces.items():
        if sig in major_sigs:
            merged_faces[sig].extend(flist)
        else:
            # Find best strict subset inside major_sigs (guaranteed every garment in target covers 100% of flist!)
            cands = [t for t in major_sigs if t.issubset(sig)]
            if not cands:
                target = frozenset()
            else:
                target = max(cands, key=lambda t: (1 if has_full_slot(t) else 0, len(t), len(sig_to_faces[t])))
            merged_faces[target].extend(flist)

    # Sort deterministically: head (empty set) first, then descending face count
    ordered_sigs = sorted(merged_faces.keys(), key=lambda s: (0 if len(s) == 0 else 1, -len(merged_faces[s]), sorted(s)))
    if len(ordered_sigs) > MAX_BODY_REGIONS:
        raise RuntimeError(f"Gender '{gender}' produced {len(ordered_sigs)} body regions (limit {MAX_BODY_REGIONS})")

    used_names = set()
    region_specs = []
    face_to_slot = {}
    body_obj.data.materials.clear()
    for slot_idx, sig in enumerate(ordered_sigs):
        flist = merged_faces[sig]
        centers = [body_obj.data.polygons[fi].center for fi in flist]
        short_sig = sorted(g[:-3] for g in sig)
        rname = _name_cover_region(short_sig, centers, used_names)
        mesh_name = f"body_{rname}__{gender}"
        # Verify strict invariant: every garment in sig covers 100% of faces in flist
        for g in sig:
            assert all(fi in cov_faces[g] for fi in flist), f"Invariant broken: {g} does not cover all of {mesh_name}"
        tmp_mat = bpy.data.materials.new(f"_tmp_region_{gender}_{rname}")
        body_obj.data.materials.append(tmp_mat)
        for fi in flist:
            face_to_slot[fi] = slot_idx
        region_specs.append({
            "slot_idx": slot_idx,
            "region": rname,
            "mesh_name": mesh_name,
            "raw_faces": len(flist),
            "covered_by": sorted(sig),
            "z_min": round(min(c.z for c in centers), 3),
            "z_max": round(max(c.z for c in centers), 3),
        })

    for poly in body_obj.data.polygons:
        poly.material_index = face_to_slot[poly.index]

    # Build garment -> [body_region_mesh_name, ...] cover table
    covers = {gname: [] for gname in sorted(garment_objs.keys())}
    for spec in region_specs:
        for gname in spec["covered_by"]:
            covers[gname].append(spec["mesh_name"])
    for gname in covers:
        covers[gname].sort()

    log(f"Gender '{gender}' partitioned into {len(region_specs)} body cover regions:")
    for spec in region_specs:
        log(f"  {spec['mesh_name']:20s}: raw_faces={spec['raw_faces']:5d} z=[{spec['z_min']:.3f},{spec['z_max']:.3f}] covered_by={[g[:-3] for g in spec['covered_by']]}")
    return region_specs, covers


def split_body_into_region_meshes(body_obj, gender, region_specs):
    """Split decimated body_obj cleanly by material_index into separate body_<region>__<m|f> objects,
    preserving vertex groups, UVs, and smooth shading with exact shared boundary coordinates."""
    src_mesh = body_obj.data
    src_uv = src_mesh.uv_layers.active
    src_vgs = [g.name for g in body_obj.vertex_groups]

    polys_by_slot = defaultdict(list)
    for p in src_mesh.polygons:
        polys_by_slot[p.material_index].append(p.index)

    region_objs = {}
    for spec in region_specs:
        si = spec["slot_idx"]
        p_indices = polys_by_slot.get(si, [])
        if not p_indices:
            raise RuntimeError(f"Body region {spec['mesh_name']} lost all faces after decimation")
        mname = spec["mesh_name"]
        old_to_new = {}
        new_verts = []
        new_faces = []
        loop_uvs = []
        for pi in p_indices:
            poly = src_mesh.polygons[pi]
            face = []
            for li in poly.loop_indices:
                vi = src_mesh.loops[li].vertex_index
                if vi not in old_to_new:
                    old_to_new[vi] = len(new_verts)
                    new_verts.append(src_mesh.vertices[vi].co.copy())
                face.append(old_to_new[vi])
                if src_uv is not None:
                    loop_uvs.append(src_uv.data[li].uv.copy())
            new_faces.append(face)

        mesh = bpy.data.meshes.new(mname)
        mesh.from_pydata(new_verts, [], new_faces)
        mesh.update()
        for p in mesh.polygons:
            p.use_smooth = True
        if src_uv is not None:
            uv_layer = mesh.uv_layers.new(name="UVMap")
            for li, uv in enumerate(loop_uvs):
                uv_layer.data[li].uv = uv

        obj = bpy.data.objects.new(mname, mesh)
        bpy.context.scene.collection.objects.link(obj)
        # Copy all vertex groups accurately
        vg_map = {}
        for old_vi, new_vi in old_to_new.items():
            for elem in src_mesh.vertices[old_vi].groups:
                if elem.weight <= 0.0:
                    continue
                gname = src_vgs[elem.group]
                if gname not in vg_map:
                    vg_map[gname] = obj.vertex_groups.new(name=gname)
                vg_map[gname].add([new_vi], elem.weight, "REPLACE")

        spec["faces_final"] = len(mesh.polygons)
        spec["tris_final"] = tris_of(obj)
        region_objs[spec["region"]] = obj

    # Remove original unsplit body object & its temporary region materials
    tmp_mats = [m for m in body_obj.data.materials if m is not None and m.name.startswith("_tmp_region_")]
    bpy.data.objects.remove(body_obj, do_unlink=True)
    for m in tmp_mats:
        if m.users == 0:
            bpy.data.materials.remove(m)
    return region_objs


# ---------------------------------------------------------------- build textures & materials

def build_all_materials(assets_dir, textures_dir):
    """Generate all 8 PBR materials with 1024x1024 Albedo, OpenGL Normal, and ORM maps."""
    fabric_col = load_rgb(textures_dir / "Fabric061_1K-JPG" / "Fabric061_1K-JPG_Color.jpg", (512, 512))
    fabric_weave = rp_chars.grey(fabric_col)
    fabric_nrm = load_rgb(textures_dir / "Fabric061_1K-JPG" / "Fabric061_1K-JPG_NormalGL.jpg", (512, 512))
    fabric_rough = load_rgb(textures_dir / "Fabric061_1K-JPG" / "Fabric061_1K-JPG_Roughness.jpg", (512, 512))[..., 0]

    # Tile fabric weave 4x inside a 512x512 cell so cloth grain has realistic scale
    def tile_512(arr2d, repeat=4):
        s = arr2d.shape[0]
        idx = (np.arange(512) * repeat * s // 512) % s
        return arr2d[np.ix_(idx, idx)]

    weave_512 = tile_512(fabric_weave, 4)
    rough_512 = tile_512(fabric_rough, 4)
    # Normal map tiling
    idx4 = (np.arange(512) * 4 * 512 // 512) % 512
    fnrm_512 = fabric_nrm[np.ix_(idx4, idx4)]

    mats = {}

    # 1. SKIN (neutral pale-peach albedo ~0.77, pore normal from diffuse luma, roughness ~0.58)
    m_skin = load_rgb(assets_dir / "skins/young_asian_male/young_lightskinned_male_diffuse3.png", (TEX_SIZE, TEX_SIZE))
    f_skin = load_rgb(assets_dir / "skins/young_asian_female/young_lightskinned_female_diffuse3.png", (TEX_SIZE, TEX_SIZE))
    skin_alb = neutralize_skin(m_skin, f_skin)
    skin_luma = rp_chars.grey(m_skin) * 0.4 + rp_chars.grey(f_skin) * 0.6
    skin_nrm = height_to_normal(skin_luma, strength=1.1)
    skin_ao = np.clip(0.84 + 0.16 * (skin_luma / max(float(skin_luma.mean()), 0.1)), 0.72, 1.0)
    skin_rough = np.full((TEX_SIZE, TEX_SIZE), 0.56, np.float32)
    skin_orm = make_orm(skin_ao, skin_rough, 0.0)
    mats["skin"] = build_pbr_material("skin", skin_alb, skin_nrm, skin_orm, cutout=False, normal_strength=0.45)

    # 2. EYE (brightened natural dark-brown iris + clean sclera, glossy low roughness 0.10)
    eye_src = load_rgb(assets_dir / "eyes/materials/brown_eye.png", (TEX_SIZE, TEX_SIZE))
    eye_alb = eye_src.copy()
    # Slightly lift dark iris so eyes read alive in overcast lighting (fixing realpilot_pilot note)
    eye_alb[..., :3] = np.clip(eye_alb[..., :3] * np.array((0.92, 0.88, 0.85), np.float32) + 0.04, 0.0, 1.0)
    eye_alb[..., 3] = 1.0
    eye_nrm = height_to_normal(rp_chars.grey(eye_alb), strength=0.35)
    eye_orm = make_orm(np.full((TEX_SIZE, TEX_SIZE), 0.96, np.float32),
                       np.full((TEX_SIZE, TEX_SIZE), 0.10, np.float32), 0.0)
    mats["eye"] = build_pbr_material("eye", eye_alb, eye_nrm, eye_orm, cutout=False, normal_strength=0.25)

    # 3. HAIR (2x2 atlas: 0=short04, 1=bob02, 2=short01(buzz), 3=long01)
    hair_sources = {
        0: ("hair/short04/short04_diffuse.png", 0.95, 0.74),
        1: ("hair/bob02/bob02_diffuse.png", 0.95, 0.74),
        2: ("hair/short01/short01_diffuse.png", 0.95, 0.72),
        3: ("hair/long01/long01_diffuse.png", 0.95, 0.74),
    }
    hair_alb = np.zeros((TEX_SIZE, TEX_SIZE, 4), np.float32)
    hair_nrm = np.full((TEX_SIZE, TEX_SIZE, 4), (0.5, 0.5, 1.0, 1.0), np.float32)
    hair_orm = make_orm(np.full((TEX_SIZE, TEX_SIZE), 0.90, np.float32),
                        np.full((TEX_SIZE, TEX_SIZE), 0.52, np.float32), 0.0)
    for ci, (rel, aboost, tmean) in hair_sources.items():
        x0, y0, x1, y1 = QUAD_CELLS[ci]
        raw = load_rgb(assets_dir / rel, (512, 512))
        cell = neutralize_hair_cell(raw, alpha_boost=aboost, target_mean=tmean)
        hair_alb[y0:y1, x0:x1] = cell
        hair_nrm[y0:y1, x0:x1] = height_to_normal(rp_chars.grey(cell), strength=2.2)
        hair_orm[y0:y1, x0:x1, 0] = np.clip(0.76 + 0.24 * rp_chars.grey(cell), 0.65, 1.0)
    mats["hair"] = build_pbr_material("hair", hair_alb, hair_nrm, hair_orm, cutout=True, normal_strength=0.75)

    # 4. BROW & BEARD (2x2 atlas: 0=eyebrow001, 1=eyebrow010, 2=stubble, 3=full beard)
    brow_alb = np.zeros((TEX_SIZE, TEX_SIZE, 4), np.float32)
    brow_nrm = np.full((TEX_SIZE, TEX_SIZE, 4), (0.5, 0.5, 1.0, 1.0), np.float32)
    brow_orm = make_orm(np.full((TEX_SIZE, TEX_SIZE), 0.92, np.float32),
                        np.full((TEX_SIZE, TEX_SIZE), 0.62, np.float32), 0.0)
    brow_cells = {
        0: neutralize_hair_cell(load_rgb(assets_dir / "eyebrows/eyebrow001/eyebrow001.png", (512, 512)), 1.85, 0.72),
        1: neutralize_hair_cell(load_rgb(assets_dir / "eyebrows/eyebrow010/eyebrow010.png", (512, 512)), 1.85, 0.72),
        2: procedural_stubble_cell(512),
        3: procedural_beard_cell(512),
    }
    for ci, cell in brow_cells.items():
        x0, y0, x1, y1 = QUAD_CELLS[ci]
        brow_alb[y0:y1, x0:x1] = cell
        brow_nrm[y0:y1, x0:x1] = height_to_normal(rp_chars.grey(cell), strength=2.4)
        brow_orm[y0:y1, x0:x1, 0] = np.clip(0.78 + 0.22 * rp_chars.grey(cell), 0.70, 1.0)
    mats["brow"] = build_pbr_material("brow", brow_alb, brow_nrm, brow_orm, cutout=True, normal_strength=0.65)

    # 5. JACKET / TOPS (2x2 atlas: 0=casualsuit05 jacket, 1=casualsuit06 tee, 2=casualsuit02 hoodie, 3=hood/pocket fleece)
    jac_alb = np.full((TEX_SIZE, TEX_SIZE, 4), (0.72, 0.72, 0.71, 1.0), np.float32)
    jac_nrm = np.full((TEX_SIZE, TEX_SIZE, 4), (0.5, 0.5, 1.0, 1.0), np.float32)
    jac_orm = make_orm(np.full((TEX_SIZE, TEX_SIZE), 0.90, np.float32),
                       np.full((TEX_SIZE, TEX_SIZE), 0.80, np.float32), 0.0)
    top_specs = {
        # cell: (diffuse_rel_or_None, ao_rel, normal_rel, target_mean, use_diff_luma, rough_base)
        0: ("clothes/male_casualsuit05/male_casualsuit05_diffuse.png",
            "clothes/male_casualsuit05/male_casualsuit05_ao.png",
            "clothes/male_casualsuit05/male_casualsuit05_normal.png", 0.72, True, 0.74),
        # Tee uses AO + weave only (skips diffuse so MakeHuman chest/back/sleeve logo is 100% gone!)
        1: (None,
            "clothes/male_casualsuit06/male_casualsuit06_ao.png",
            "clothes/male_casualsuit06/male_casualsuit06_normal.png", 0.74, False, 0.84),
        # Hoodie uses AO + weave only (skips diffuse so blue MakeHuman logo is 100% gone!)
        2: (None,
            "clothes/male_casualsuit02/male_casualsuit02_ao.png",
            "clothes/male_casualsuit02/male_casualsuit02_normal.png", 0.72, False, 0.86),
    }
    for ci, (drel, aorel, nrel, tmean, use_dl, rbase) in top_specs.items():
        x0, y0, x1, y1 = QUAD_CELLS[ci]
        diff = load_rgb(assets_dir / drel, (512, 512)) if drel else None
        ao = load_rgb(assets_dir / aorel, (512, 512))[..., 0]
        nrm = load_rgb(assets_dir / nrel, (512, 512))
        jac_alb[y0:y1, x0:x1] = neutralize_cloth(diff, ao, weave_512, target_mean=tmean, weave_strength=0.14, use_diffuse_luma=use_dl)
        jac_nrm[y0:y1, x0:x1] = blend_normals(nrm, fnrm_512, 0.35)
        jac_orm[y0:y1, x0:x1] = make_orm(np.clip(ao * 0.85 + 0.15, 0.45, 1.0),
                                         np.clip(rbase * 0.75 + rough_512 * 0.25, 0.55, 0.96), 0.0)
    # Cell 3: clean fleece/hood detail (matches cell 2 hoodie tone)
    x0, y0, x1, y1 = QUAD_CELLS[3]
    flat_ao = np.full((512, 512), 0.88, np.float32)
    jac_alb[y0:y1, x0:x1] = neutralize_cloth(None, flat_ao, weave_512, target_mean=0.71, weave_strength=0.18, use_diffuse_luma=False)
    jac_nrm[y0:y1, x0:x1] = blend_normals(np.full((512, 512, 4), (0.5, 0.5, 1.0, 1.0), np.float32), fnrm_512, 0.55)
    jac_orm[y0:y1, x0:x1] = make_orm(flat_ao, np.clip(0.84 * 0.75 + rough_512 * 0.25, 0.60, 0.96), 0.0)
    mats["jacket"] = build_pbr_material("jacket", jac_alb, jac_nrm, jac_orm, cutout=False, normal_strength=0.90, double_sided=True)

    # 6. PANTS / BOTTOMS (2x2 atlas: 0=male_casualsuit06 jeans, 1=female_casualsuit01 jeans, 2=female_casualsuit02 shorts, 3=cuff denim)
    pan_alb = np.full((TEX_SIZE, TEX_SIZE, 4), (0.72, 0.72, 0.71, 1.0), np.float32)
    pan_nrm = np.full((TEX_SIZE, TEX_SIZE, 4), (0.5, 0.5, 1.0, 1.0), np.float32)
    pan_orm = make_orm(np.full((TEX_SIZE, TEX_SIZE), 0.90, np.float32),
                       np.full((TEX_SIZE, TEX_SIZE), 0.82, np.float32), 0.0)
    bot_specs = {
        0: ("clothes/male_casualsuit06/male_casualsuit06_diffuse.png",
            "clothes/male_casualsuit06/male_casualsuit06_ao.png",
            "clothes/male_casualsuit06/male_casualsuit06_normal.png", 0.72),
        1: ("clothes/female_casualsuit01/female_casualsuit01_diffuse.png",
            "clothes/female_casualsuit01/female_casualsuit01_ao.png",
            "clothes/female_casualsuit01/female_casualsuit01_normal.png", 0.72),
        2: ("clothes/female_casualsuit02/female_casualsuit02_diffuse.png",
            "clothes/female_casualsuit02/female_casualsuit02_ao.png",
            "clothes/female_casualsuit02/female_casualsuit02_normal.png", 0.72),
    }
    for ci, (drel, aorel, nrel, tmean) in bot_specs.items():
        x0, y0, x1, y1 = QUAD_CELLS[ci]
        diff = load_rgb(assets_dir / drel, (512, 512))
        ao = load_rgb(assets_dir / aorel, (512, 512))[..., 0]
        nrm = load_rgb(assets_dir / nrel, (512, 512))
        pan_alb[y0:y1, x0:x1] = neutralize_cloth(diff, ao, weave_512, target_mean=tmean, weave_strength=0.16, use_diffuse_luma=True)
        pan_nrm[y0:y1, x0:x1] = blend_normals(nrm, fnrm_512, 0.40)
        pan_orm[y0:y1, x0:x1] = make_orm(np.clip(ao * 0.85 + 0.15, 0.45, 1.0),
                                         np.clip(0.82 * 0.75 + rough_512 * 0.25, 0.58, 0.96), 0.0)
    mats["pants"] = build_pbr_material("pants", pan_alb, pan_nrm, pan_orm, cutout=False, normal_strength=0.90, double_sided=True)

    # 7. SHOES (2 half cells: 0=shoes05 sneakers, 1=shoes03 boots — fixed non-tinted colors!)
    sh_alb = np.full((TEX_SIZE, TEX_SIZE, 4), (0.3, 0.3, 0.3, 1.0), np.float32)
    sh_nrm = np.full((TEX_SIZE, TEX_SIZE, 4), (0.5, 0.5, 1.0, 1.0), np.float32)
    sh_orm = make_orm(np.full((TEX_SIZE, TEX_SIZE), 0.92, np.float32),
                      np.full((TEX_SIZE, TEX_SIZE), 0.62, np.float32), 0.0)
    for ci, (drel, rough_v) in ((0, ("clothes/shoes05/shoes05_diffuse.png", 0.66)),
                                (1, ("clothes/shoes03/shoes03_diffuse.png", 0.52))):
        x0, y0, x1, y1 = HALF_CELLS[ci]
        diff = load_rgb(assets_dir / drel, (512, 1024))
        diff[..., 3] = 1.0
        if ci == 0:
            # Slightly warm off-white sneakers (so they don't look neon sterile in apocalypse)
            diff[..., :3] = np.clip(diff[..., :3] * np.array((0.90, 0.89, 0.86), np.float32), 0.0, 1.0)
        sh_alb[y0:y1, x0:x1] = diff
        sh_nrm[y0:y1, x0:x1] = height_to_normal(rp_chars.grey(diff), strength=2.2)
        sh_orm[y0:y1, x0:x1] = make_orm(np.clip(0.80 + 0.20 * rp_chars.grey(diff), 0.60, 1.0),
                                        np.full((1024, 512), rough_v, np.float32), 0.0)
    mats["shoes"] = build_pbr_material("shoes", sh_alb, sh_nrm, sh_orm, cutout=False, normal_strength=0.80)

    # 8. ACC (2x2 atlas: 0=glasses acetate frame, 1=glasses brushed metal, 2=cloth dust mask, 3=mask elastic)
    acc_alb = np.full((TEX_SIZE, TEX_SIZE, 4), (0.2, 0.2, 0.2, 1.0), np.float32)
    acc_nrm = np.full((TEX_SIZE, TEX_SIZE, 4), (0.5, 0.5, 1.0, 1.0), np.float32)
    acc_orm = make_orm(np.full((TEX_SIZE, TEX_SIZE), 0.95, np.float32),
                       np.full((TEX_SIZE, TEX_SIZE), 0.50, np.float32), 0.0)
    # Cell 0: dark charcoal/espresso glasses frame
    x0, y0, x1, y1 = QUAD_CELLS[0]
    acc_alb[y0:y1, x0:x1, :3] = (0.10, 0.095, 0.09)
    acc_orm[y0:y1, x0:x1] = make_orm(np.full((512, 512), 0.96, np.float32), np.full((512, 512), 0.28, np.float32), 0.08)
    # Cell 1: brushed gunmetal bridge
    x0, y0, x1, y1 = QUAD_CELLS[1]
    acc_alb[y0:y1, x0:x1, :3] = (0.36, 0.37, 0.39)
    acc_orm[y0:y1, x0:x1] = make_orm(np.full((512, 512), 0.96, np.float32), np.full((512, 512), 0.30, np.float32), 0.85)
    # Cell 2: charcoal-slate woven cloth dust mask with vertical center seam & subtle pleats
    x0, y0, x1, y1 = QUAD_CELLS[2]
    yy, xx = np.mgrid[0:512, 0:512].astype(np.float32) / 512.0
    seam = np.exp(-((xx - 0.5) / 0.014) ** 2) * 0.20
    pleats = np.sin(yy * math.tau * 3.0) * 0.05
    border_stitch = (np.exp(-((yy - 0.08) / 0.015) ** 2) + np.exp(-((yy - 0.92) / 0.015) ** 2)) * 0.14
    mask_shade = np.clip(1.0 - seam - border_stitch + pleats, 0.55, 1.10)
    base_cloth = np.array((0.20, 0.22, 0.23), np.float32)  # dark slate cloth dust mask
    w_mod = (0.82 + 0.18 * (weave_512 / max(float(weave_512.mean()), 1e-4)))
    acc_alb[y0:y1, x0:x1, :3] = np.clip(base_cloth[None, None, :] * (mask_shade * w_mod)[..., None], 0.04, 0.65)
    acc_nrm[y0:y1, x0:x1] = blend_normals(height_to_normal(mask_shade, strength=3.0), fnrm_512, 0.60)
    acc_orm[y0:y1, x0:x1] = make_orm(np.clip(mask_shade, 0.65, 1.0), np.clip(0.84 * 0.75 + rough_512 * 0.25, 0.65, 0.95), 0.0)
    # Cell 3: dark elastic ear strap
    x0, y0, x1, y1 = QUAD_CELLS[3]
    acc_alb[y0:y1, x0:x1, :3] = (0.11, 0.115, 0.12)
    acc_orm[y0:y1, x0:x1] = make_orm(np.full((512, 512), 0.90, np.float32), np.full((512, 512), 0.86, np.float32), 0.0)
    mats["acc"] = build_pbr_material("acc", acc_alb, acc_nrm, acc_orm, cutout=False, normal_strength=0.90)

    return mats


# ---------------------------------------------------------------- gender builder

# Round 9c: muscle 1.0 alone and weight 0.0 alone read too close to average on screen.
BODY_ENDPOINTS = {"body_thin": {"weight": 0.0, "muscle": 0.30}, "body_heavy": {"weight": 1.0},
                  "body_muscle": {"muscle": 1.0, "weight": 0.70}}


def _fit_rest_rig(rig, fit):
    mixamo.apply_rest_pose(rig)
    rig.data.transform(fit @ rig.matrix_world)
    rig.matrix_world = Matrix.Identity(4)


def _body_samples(base, rig, fit, shared_bones):
    """Freeze all endpoints on one neutral rig, then skin them identically."""
    from bl_ext.user_default.mpfb.entities.objectproperties import HumanObjectProperties
    from bl_ext.user_default.mpfb.services.targetservice import TargetService

    macros = {"neutral": TargetService.get_macro_info_dict_from_basemesh(base)}
    frozen = {}
    for key in ("neutral", *BODY_ENDPOINTS):
        if key != "neutral":
            requested = dict(macros["neutral"], **BODY_ENDPOINTS[key])
            for prop in ("weight", "muscle"):
                HumanObjectProperties.set_value(prop, requested[prop], entity_reference=base)
            TargetService.reapply_macro_details(base, remove_zero_weight_targets=False)
            macros[key] = TargetService.get_macro_info_dict_from_basemesh(base)
            for prop in ("weight", "muscle"):
                if not np.isclose(macros[key][prop], requested[prop]):
                    raise ValueError(f"{key}: unexpected {prop} {macros[key][prop]}")
        sample = base.copy()
        sample.data = base.data.copy()
        bpy.context.collection.objects.link(sample)
        freeze_mesh(sample, fit, keep_masks=("body",))
        frozen[key] = sample

    _fit_rest_rig(rig, fit)
    if shared_bones is None:
        mixamo.add_grip_bone(rig, style_a.GRIP_UP)
    else:
        # The head-only rigid warp cannot represent shoulders, hips or limbs.
        # Apply the full weighted alignment BEFORE subtracting neutral.
        for sample in frozen.values():
            sample.modifiers.new("AlignRig", "ARMATURE").object = rig
        align_female_rig_to_shared(rig, shared_bones)
        for sample in frozen.values():
            freeze_mesh(sample, Matrix.Identity(4))

    points = {k: np.array([v.co[:] for v in obj.data.vertices], dtype=np.float32)
              for k, obj in frozen.items()}
    return _body_arrays(points, fit, macros)


def _body_arrays(points, fit, macros):
    neutral = points["neutral"]
    if not len(neutral) or neutral.shape != (len(neutral), 3) or not np.isfinite(neutral).all():
        raise ValueError("Invalid body neutral")
    arrays = dict(neutral=neutral, fit=np.asarray(fit), macros_json=np.array(json.dumps(macros)))
    for key in BODY_ENDPOINTS:
        if points[key].shape != neutral.shape:
            raise ValueError(f"{key}: body topology changed")
        delta = points[key] - neutral
        if not np.isfinite(delta).all() or not np.any(delta):
            raise ValueError(f"{key}: invalid or empty displacement")
        arrays[key] = delta
    return arrays


def _write_body_npz(path, bodies):
    """Blender world metres, m_/f_ prefixes, no Python object arrays."""
    arrays = {g+"_"+k: a for g in "mf" for k, a in bodies[g].items()}
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("wb") as stream:
        np.savez_compressed(stream, **arrays)
    with np.load(path, allow_pickle=False) as saved:
        for k, a in arrays.items():
            np.testing.assert_array_equal(saved[k], a)


def _body_tree(neutral):
    from mathutils.kdtree import KDTree
    tree = KDTree(len(neutral))
    for i, point in enumerate(neutral):
        tree.insert(tuple(point), i)
    tree.balance()
    return tree


def _distance_mm(tree, points):
    return np.array([tree.find(p)[2] * 1000 for p in points])


def _distance_stats(distances):
    return np.percentile(distances, [50, 95, 100])


def _check_body_space(glb_path, bodies):
    _, meshes = _sample_template(glb_path)
    bpy.context.view_layer.update()
    failures = []
    for gender in "mf":
        tree = _body_tree(bodies[gender]["neutral"])
        skin = []
        skin_points = []
        for name, obj in sorted(meshes.items()):
            if name.endswith(("__m", "__f")) and not name.endswith("__"+gender):
                continue
            vertices = [obj.matrix_world @ v.co for v in obj.data.vertices]
            distances = _distance_mm(tree, vertices)
            stats = _distance_stats(distances)
            log("BODY_GAP mm median/p95/max", gender, name, len(distances), stats.round(4).tolist())
            if name.startswith("body_"):
                skin.append(distances)
                skin_points.extend(vertices)
                if stats[0] > 1:
                    log("BODY_REGION above 1 mm", name)
        if "body_headaged__"+gender not in meshes or len(skin) < 2:
            raise ValueError(f"{gender}: missing skin meshes")
        stats = _distance_stats(np.concatenate(skin))
        log("BODY_TOTAL mm median/p95/max", gender, stats.round(4).tolist())
        if stats[0] > 1:
            for source, xyz in (("GLB", np.asarray(skin_points)), ("MPFB", bodies[gender]["neutral"])):
                log("BODY_BOUNDS m", gender, source, xyz.min(axis=0), xyz.max(axis=0))
            failures.append(gender)
    if failures:
        raise ValueError(f"Body median exceeds 1 mm: {failures}. Inspect fit, T-pose, "
                         "female alignment and mesh simplification before transfer.")


def export_body_deltas(opts):
    """Extract MPFB references without rebuilding or writing the comparison GLB."""
    global MODEL_HEIGHT
    from realpilot_characters import MODEL_HEIGHT
    bpy.ops.wm.read_homefile(use_empty=True)
    if "bl_ext.user_default.mpfb" not in bpy.context.preferences.addons:
        bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
    bodies = {}
    shared = None
    for gender in "mf":
        base, rig, fit, *_ = _prepare_gender(gender, opts.assets, opts.mixamo)
        bodies[gender] = _body_samples(base, rig, fit, shared)
        if gender == "m":
            shared = {b.name: b.head_local.copy() for b in rig.data.bones}
        log("BODY_REFERENCE", gender, bodies[gender]["neutral"].shape, fit,
            bodies[gender]["macros_json"].item())
    _check_body_space(opts.out, bodies)
    _write_body_npz(opts.export_body_deltas, bodies)
    log("BODY_DELTAS_OK", opts.export_body_deltas)


def _test_body_deltas():
    from tempfile import TemporaryDirectory
    (ROOT / ".tmp_r9").mkdir(exist_ok=True)
    neutral = np.array([[0., 0., 0.], [1., 0., 0.]])
    points = {key: neutral + i for i, key in enumerate(("neutral", *BODY_ENDPOINTS))}
    sample = _body_arrays(points, Matrix.Identity(4), {"neutral": GENDER_MACROS["m"]})
    with TemporaryDirectory(dir=ROOT / ".tmp_r9") as directory:
        path = Path(directory) / "test.npz"
        _write_body_npz(path, {"m": sample, "f": sample})
        with np.load(path, allow_pickle=False) as saved:
            np.testing.assert_array_equal(saved["f_body_heavy"], np.full((2, 3), 2.))
            assert json.loads(saved["m_macros_json"].item())["neutral"] == GENDER_MACROS["m"]
    distances = _distance_mm(_body_tree(neutral), [(0, 0, 0), (1, .001, 0), (0, .003, .004)])
    np.testing.assert_allclose(_distance_stats(distances), [1., 4.6, 5.], atol=1e-5)
    for bad in (neutral, neutral[:1], neutral * np.nan):
        try:
            _body_arrays(dict(points, body_thin=bad), Matrix.Identity(4), {})
        except ValueError:
            continue
        raise AssertionError("Invalid endpoint accepted")
    log("BODY_SELF_TEST_OK")


def _prepare_gender(gender, assets_dir, mixamo_dir):
    """Shared MPFB creation, T-pose and shoe-inclusive neutral fit."""
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.targetservice import TargetService

    macro = TargetService.get_default_macro_info_dict()
    macro.update(GENDER_MACROS[gender])
    macro["race"] = {"asian": 1.0, "caucasian": 0.0, "african": 0.0}
    base = HumanService.create_human(scale=0.1, macro_detail_dict=macro)
    mpfb_rig = HumanService.add_builtin_rig(base, "mixamo")
    HumanService.set_character_skin(str(assets_dir / SKIN_ASSET[gender]), base, skin_type="GAMEENGINE")

    # Add MakeHuman assets (all fit simultaneously to the exact gender body via mhclo!)
    eyes = HumanService.add_mhclo_asset(str(assets_dir / EYES_ASSET), base, asset_type="Eyes", subdiv_levels=0, material_type="GAMEENGINE")
    brow = HumanService.add_mhclo_asset(str(assets_dir / BROW_ASSETS[gender]), base, asset_type="Eyebrows", subdiv_levels=0, material_type="GAMEENGINE")

    hairs = {}
    for opt in ("short", "buzz", "long"):
        rel, _, _ = HAIR_ASSETS[(opt, gender)]
        hairs[opt] = HumanService.add_mhclo_asset(str(assets_dir / rel), base, asset_type="Hair", subdiv_levels=0, material_type="GAMEENGINE")

    # Clothes: jacket (casualsuit05 top), tee (casualsuit06 top), hoodie (casualsuit02 top)
    suit05 = HumanService.add_mhclo_asset(str(assets_dir / "clothes/male_casualsuit05/male_casualsuit05.mhclo"), base, asset_type="Clothes", subdiv_levels=0, material_type="GAMEENGINE")
    suit06 = HumanService.add_mhclo_asset(str(assets_dir / "clothes/male_casualsuit06/male_casualsuit06.mhclo"), base, asset_type="Clothes", subdiv_levels=0, material_type="GAMEENGINE")
    suit02 = HumanService.add_mhclo_asset(str(assets_dir / "clothes/male_casualsuit02/male_casualsuit02.mhclo"), base, asset_type="Clothes", subdiv_levels=0, material_type="GAMEENGINE")

    if gender == "m":
        # Duplicate suit06 for male pants and male shorts
        pants_raw = suit06.copy()
        pants_raw.data = suit06.data.copy()
        bpy.context.scene.collection.objects.link(pants_raw)
        shorts_raw = suit06.copy()
        shorts_raw.data = suit06.data.copy()
        bpy.context.scene.collection.objects.link(shorts_raw)
        raw_del_map = {
            f"top_jacket__{gender}": "Delete.male_casualsuit05",
            f"top_tee__{gender}": "Delete.male_casualsuit06",
            f"top_hoodie__{gender}": "Delete.male_casualsuit02",
            f"bottom_pants__{gender}": "Delete.male_casualsuit06",
            f"bottom_shorts__{gender}": "Delete.male_casualsuit06",
            f"shoes_sneakers__{gender}": "Delete.shoes05",
            f"shoes_boots__{gender}": "Delete.shoes03",
        }
    else:
        pants_raw = HumanService.add_mhclo_asset(str(assets_dir / "clothes/female_casualsuit01/female_casualsuit01.mhclo"), base, asset_type="Clothes", subdiv_levels=0, material_type="GAMEENGINE")
        shorts_raw = HumanService.add_mhclo_asset(str(assets_dir / "clothes/female_casualsuit02/female_casualsuit02.mhclo"), base, asset_type="Clothes", subdiv_levels=0, material_type="GAMEENGINE")
        raw_del_map = {
            f"top_jacket__{gender}": "Delete.male_casualsuit05",
            f"top_tee__{gender}": "Delete.male_casualsuit06",
            f"top_hoodie__{gender}": "Delete.male_casualsuit02",
            f"bottom_pants__{gender}": "Delete.female_casualsuit01",
            f"bottom_shorts__{gender}": "Delete.female_casualsuit02",
            f"shoes_sneakers__{gender}": "Delete.shoes05",
            f"shoes_boots__{gender}": "Delete.shoes03",
        }

    shoes_objs = {}
    for opt, (rel, _) in SHOES_ASSETS.items():
        shoes_objs[opt] = HumanService.add_mhclo_asset(str(assets_dir / rel), base, asset_type="Clothes", subdiv_levels=0, material_type="GAMEENGINE")

    # Match T-pose rest from Mixamo source
    source, made, actions = mixamo.load_source(mixamo_dir / (mixamo.PERSON_CLIPS["idle"]["file"] + ".fbx"))
    mixamo.match_rest_pose(mpfb_rig, source)
    mixamo.unload_source(made, actions)
    bpy.context.view_layer.update()

    # Measure height (body + shoes boots) so feet sit cleanly at z = 0 and height = 1.75m
    # Keep Hide helpers mask only on base when measuring height
    saved = [(m, m.show_viewport) for m in base.modifiers]
    for m in base.modifiers:
        m.show_viewport = (m.type == "ARMATURE") or (m.type == "MASK" and m.vertex_group == "body")
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    eval_objs = [base, shoes_objs["boots"], shoes_objs["sneakers"]]
    zs = []
    for obj in eval_objs:
        ev = obj.evaluated_get(graph)
        zs.extend((ev.matrix_world @ v.co).z for v in ev.data.vertices)
    low, top = min(zs), max(zs)
    for m, vis in saved:
        m.show_viewport = vis
    scale = MODEL_HEIGHT / (top - low)
    fit = Matrix.Scale(scale, 4) @ Matrix.Translation((0.0, 0.0, -low))
    log(gender, "raw height", round(top - low, 4), "scale", round(scale, 4))
    return (base, mpfb_rig, fit, eyes, brow, suit05, suit06, suit02, pants_raw,
            shorts_raw, hairs, shoes_objs, raw_del_map)


def build_gender_parts(gender, assets_dir, mixamo_dir, shared_bones=None):
    """Build and partition one gender on the shared skeleton."""
    (base, mpfb_rig, fit, eyes, brow, suit05, suit06, suit02, pants_raw,
     shorts_raw, hairs, shoes_objs, raw_del_map) = _prepare_gender(gender, assets_dir, mixamo_dir)

    # Record the 5 face/age shape key deltas BEFORE freezing/decimating base!
    ref_positions, ref_deltas = compute_head_shape_deltas(base, gender, fit, mpfb_rig)

    # Freeze base (keeping Hide helpers only — NO clothes delete masks!) and every asset into fitted T-pose
    all_raw_objs = [base, eyes, brow, suit05, suit06, suit02, pants_raw, shorts_raw] + list(hairs.values()) + list(shoes_objs.values())
    freeze_mesh(base, fit, keep_masks=("body",))
    for obj in all_raw_objs[1:]:
        freeze_mesh(obj, fit)

    # Apply T-pose + fit onto mpfb_rig so its rest pose is in world meters with identity matrix_world
    _fit_rest_rig(mpfb_rig, fit)

    if shared_bones is None:
        mixamo.add_grip_bone(mpfb_rig, style_a.GRIP_UP)
        active_rig = mpfb_rig
    else:
        # Gently pose f_rig in clean world meters so female joints align with shared_rig, then freeze!
        old_head_m = mpfb_rig.data.bones[mixamo.bone("Head")].matrix_local.copy()
        for obj in all_raw_objs:
            arm = obj.modifiers.new("AlignRig", "ARMATURE")
            arm.object = mpfb_rig
        align_female_rig_to_shared(mpfb_rig, shared_bones)
        new_head_m = mpfb_rig.pose.bones[mixamo.bone("Head")].matrix.copy()
        head_warp = new_head_m @ old_head_m.inverted()
        head_rot = head_warp.to_3x3()
        # Update ref_positions & ref_deltas by the head bone's rigid warp (rotation only, no scale!)
        head_rot = head_warp.to_quaternion().to_matrix()
        ref_positions = [head_warp @ p for p in ref_positions]
        # Re-apply strict vertical collar mask in final shared world space so below_collar_max_mm == 0.0
        sh_neck_z = shared_bones[mixamo.bone("Neck")].z
        z_lo_f, z_hi_f = sh_neck_z + 0.005, sh_neck_z + 0.050
        def _final_mask(z):
            if z <= z_lo_f:
                return 0.0
            if z >= z_hi_f:
                return 1.0
            t = (z - z_lo_f) / (z_hi_f - z_lo_f)
            return t * t * (3.0 - 2.0 * t)
        ref_deltas = {k: [(head_rot @ d) * _final_mask(p.z) for p, d in zip(ref_positions, ds)] for k, ds in ref_deltas.items()}
        # Log alignment residual on key joints
        key_joints = ("Hips", "LeftLeg", "LeftFoot", "LeftForeArm", "LeftHand", "RightForeArm", "RightHand", "Head")
        errs = {j: round((mpfb_rig.pose.bones[mixamo.bone(j)].matrix.to_translation() - shared_bones[mixamo.bone(j)]).length * 1000.0, 1)
                for j in key_joints}
        log("f joint alignment residual (mm):", errs)
        for obj in all_raw_objs:
            freeze_mesh(obj, Matrix.Identity(4))
        mixamo.apply_rest_pose(mpfb_rig)
        active_rig = mpfb_rig

    head_bone_pos = shared_bones[mixamo.bone("Head")].copy() if shared_bones is not None else active_rig.data.bones[mixamo.bone("Head")].head_local.copy()

    # Split full suits into clean tops & bottoms using connected components (fitted space: waist ~ 0.90-1.05m)
    hip_z = shared_bones[mixamo.bone("Hips")].z if shared_bones else active_rig.data.bones[mixamo.bone("Hips")].head_local.z
    # Jacket: keep upper components (min_z > hip_z - 0.30)
    keep_connected_components(suit05, lambda coords, fc: min(c.z for c in coords) > hip_z - 0.30)
    # Tee: keep upper component
    keep_connected_components(suit06, lambda coords, fc: min(c.z for c in coords) > hip_z - 0.30)
    # Hoodie base: keep upper component
    keep_connected_components(suit02, lambda coords, fc: min(c.z for c in coords) > hip_z - 0.30)
    # Pants: keep lower component (min_z < hip_z - 0.45)
    keep_connected_components(pants_raw, lambda coords, fc: min(c.z for c in coords) < hip_z - 0.45)
    # Shorts:
    if gender == "m":
        keep_connected_components(shorts_raw, lambda coords, fc: min(c.z for c in coords) < hip_z - 0.45)
        # Cut cleanly above the knee joint (LeftLeg z~0.536) so the shorts hem never crosses the bending kneecap
        trim_pants_to_shorts(shorts_raw, cut_z=0.585)
    else:
        # female_casualsuit02: keep denim shorts comp (min_z < hip_z - 0.10 and max_z < hip_z + 0.15)
        keep_connected_components(shorts_raw, lambda coords, fc: min(c.z for c in coords) < hip_z - 0.10 and max(c.z for c in coords) < hip_z + 0.20)

    # Gently retract over-long sleeve cuffs so sleeves end neatly at the wrist joint (+2mm)
    # rather than swallowing the back of the hand (prevents hand-vs-cuff clipping when wrists flex).
    hand_x_abs = abs(
        shared_bones[mixamo.bone("LeftHand")].x
        if shared_bones is not None
        else active_rig.data.bones[mixamo.bone("LeftHand")].head_local.x
    )
    cuff_limit = hand_x_abs - 0.004
    for long_top in (suit05, suit02):
        arm_xs = [abs(v.co.x) for v in long_top.data.vertices]
        max_ax = max(arm_xs) if arm_xs else 0.0
        if max_ax > cuff_limit:
            blend_start = cuff_limit - 0.08
            for v in long_top.data.vertices:
                ax = abs(v.co.x)
                if ax > blend_start:
                    t = (ax - blend_start) / max(max_ax - blend_start, 1e-4)
                    new_ax = blend_start + t * (cuff_limit - blend_start)
                    v.co.x = math.copysign(new_ax, v.co.x)
            long_top.data.update()

    # Partition undecimated body into <=12 cover regions BEFORE adding decorative hoodie hood/pocket
    # and BEFORE decimating, so region seam loops align cleanly 1.2cm inside garment edges!
    garments_for_cover = {
        f"top_jacket__{gender}": suit05,
        f"top_tee__{gender}": suit06,
        f"top_hoodie__{gender}": suit02,
        f"bottom_pants__{gender}": pants_raw,
        f"bottom_shorts__{gender}": shorts_raw,
        f"shoes_sneakers__{gender}": shoes_objs["sneakers"],
        f"shoes_boots__{gender}": shoes_objs["boots"],
    }
    region_specs, gender_covers = partition_body_by_cover(base, gender, garments_for_cover, raw_del_map, inset_m=COVER_INSET_M)

    # Add sculpted hood + kangaroo pocket + drawstrings to hoodie (after cover partitioning!)
    add_hoodie_details(suit02, active_rig)

    # Pull buzz hair slightly closer to scalp for distinct short buzz silhouette
    _, _, buzz_pull = HAIR_ASSETS[("buzz", gender)]
    if abs(buzz_pull) > 1e-5:
        bvh_head = BVHTree.FromObject(base, bpy.context.evaluated_depsgraph_get())
        for v in hairs["buzz"].data.vertices:
            loc, nrm, _, dist = bvh_head.find_nearest(v.co)
            if loc is not None and dist > 0.004:
                target_d = max(0.0035, dist + buzz_pull)
                v.co = loc + (v.co - loc).normalized() * target_d
        hairs["buzz"].data.update()

    # Decimate body while preserving exact material-delimited cover-region seam loops and smooth limbs!
    decimate_body_protecting_face(base, head_bone_pos.z, target_tris=9200, delimit_material=True)

    rp_chars.decimate(suit05, 0.62)  # jacket ~2600 tris
    rp_chars.decimate(suit06, 0.42)  # tee ~2280 tris
    rp_chars.decimate(suit02, 0.85)  # hoodie ~2500 tris
    rp_chars.decimate(pants_raw, 0.85)  # pants ~1450 tris
    if tris_of(shorts_raw) > 1300:
        rp_chars.decimate(shorts_raw, 1200 / tris_of(shorts_raw))
    for opt, (_, ratio) in SHOES_ASSETS.items():
        rp_chars.decimate(shoes_objs[opt], ratio)
    for opt, (_, ratio, _) in ((o, HAIR_ASSETS[(o, gender)]) for o in ("short", "buzz", "long")):
        rp_chars.decimate(hairs[opt], ratio)

    # Keep natural mhclo garment fit (NO skin tucking and NO whole-garment inflation!).
    # Apply only:
    #  1) subtle 3.2mm safety clearance strictly along open boundary rims (collar, sleeve cuffs, shorts hem)
    #     where the 1.2cm non-hidden overlap strip sits underneath the garment edge, and
    #  2) subtle 2.5mm cloth-over-cloth separation at waistband & ankle cuff overlaps.
    deps_rim = bpy.context.evaluated_depsgraph_get()
    bvh_body_rim = BVHTree.FromObject(base, deps_rim)
    for gobj in (suit05, suit06, suit02, pants_raw, shorts_raw):
        bm = bmesh.new()
        bm.from_mesh(gobj.data)
        open_pts = [v.co.copy() for v in bm.verts if v.is_boundary]
        bm.free()
        if not open_pts:
            continue
        from mathutils.kdtree import KDTree as _KD
        kd_open = _KD(len(open_pts))
        for i, op in enumerate(open_pts):
            kd_open.insert(op, i)
        kd_open.balance()
        for v in gobj.data.vertices:
            _, _, d_edge = kd_open.find(v.co)
            if d_edge < 0.028:
                loc, nrm, _, _ = bvh_body_rim.find_nearest(v.co)
                if loc is not None:
                    signed = (v.co - loc).dot(nrm)
                    rim_min = 0.0050 if gobj is shorts_raw else 0.0038
                    if signed < rim_min and (v.co - loc).length < 0.035:
                        v.co = loc + nrm * rim_min
        gobj.data.update()

    # Keep shorts hem vertices locked to body bone weights (eliminates inner-thigh lunge shear on extruded/short hems)
    transfer_bone_weights(shorts_raw, base, active_rig)

    for top_obj in (suit05, suit06, suit02):
        push_clearance(top_obj, pants_raw, min_clearance=0.0025, z_min=0.75, z_max=1.18)
        push_clearance(top_obj, shorts_raw, min_clearance=0.0025, z_min=0.75, z_max=1.18)
    for sh_obj in shoes_objs.values():
        push_clearance(pants_raw, sh_obj, min_clearance=0.0048, z_min=0.0, z_max=0.38)

    # Measure facial landmarks directly from fitted eyes + base mesh (before splitting base)
    landmarks = _face_landmarks(base, eyes, head_bone_pos)

    # Build beards (male only) and fitted dust mask + glasses from base mesh
    beard_objs = {}
    if gender == "m":
        beard_objs["stubble"] = build_beard_stubble(base, head_bone_pos, landmarks, active_rig)
        beard_objs["full"] = build_beard_full(base, head_bone_pos, landmarks, active_rig)

    mask_obj = build_dust_mask(f"acc_mask__{gender}", base, head_bone_pos, landmarks, active_rig)
    glasses_obj = build_glasses(f"acc_glasses__{gender}", landmarks, active_rig)

    # Split decimated body into separate seamless region meshes body_<region>__<m|f>
    body_region_objs = split_body_into_region_meshes(base, gender, region_specs)
    head_obj = body_region_objs["head"]

    # Remap UVs into each material's atlas cell BEFORE assigning materials
    remap_uv_cell(hairs["short"], QUAD_CELLS[0 if gender == "m" else 1])
    remap_uv_cell(hairs["buzz"], QUAD_CELLS[2])
    remap_uv_cell(hairs["long"], QUAD_CELLS[3])
    remap_uv_cell(brow, QUAD_CELLS[0 if gender == "m" else 1])
    if gender == "m":
        remap_uv_cell(beard_objs["stubble"], QUAD_CELLS[2])
        remap_uv_cell(beard_objs["full"], QUAD_CELLS[3])
    remap_uv_cell(suit05, QUAD_CELLS[0])
    remap_uv_cell(suit06, QUAD_CELLS[1])
    remap_uv_cell(suit02, QUAD_CELLS[2])
    remap_uv_cell(pants_raw, QUAD_CELLS[0 if gender == "m" else 1])
    remap_uv_cell(shorts_raw, QUAD_CELLS[0 if gender == "m" else 2])
    remap_uv_cell(shoes_objs["sneakers"], HALF_CELLS[0])
    remap_uv_cell(shoes_objs["boots"], HALF_CELLS[1])

    # Join eyes into body_head__<m|f> as a second material slot ("eye") so skin tinting never tints eyeballs!
    head_obj.data.materials.clear()
    eyes.data.materials.clear()
    m_skin_tmp = bpy.data.materials.get("_tmp_skin") or bpy.data.materials.new("_tmp_skin")
    m_eye_tmp = bpy.data.materials.get("_tmp_eye") or bpy.data.materials.new("_tmp_eye")
    head_obj.data.materials.append(m_skin_tmp)
    eyes.data.materials.append(m_eye_tmp)
    bpy.ops.object.select_all(action="DESELECT")
    head_obj.select_set(True)
    eyes.select_set(True)
    bpy.context.view_layer.objects.active = head_obj
    bpy.ops.object.join()
    head_obj.name = f"body_head__{gender}"
    head_obj.data.name = f"body_head__{gender}"
    for spec in region_specs:
        if spec["region"] == "head":
            spec["faces_final"] = len(head_obj.data.polygons)
            spec["tris_final"] = tris_of(head_obj)

    # Transfer the 5 face/age shape keys ONLY onto body_head__<m|f>, hairs, brow, beards, mask, and glasses (rigid)
    for sk_target in [head_obj, brow, mask_obj] + list(hairs.values()) + list(beard_objs.values()):
        transfer_shape_keys(sk_target, ref_positions, ref_deltas, rigid=False)
    transfer_shape_keys(glasses_obj, ref_positions, ref_deltas, rigid=True)

    # Collect all part meshes under exact `<slot>_<option>__<m|f>` names
    parts = {}
    for rname, robj in body_region_objs.items():
        mname = f"body_{rname}__{gender}"
        parts[mname] = (robj, "body_head" if rname == "head" else "skin")
    parts.update({
        f"hair_short__{gender}": (hairs["short"], "hair"),
        f"hair_buzz__{gender}": (hairs["buzz"], "hair"),
        f"hair_long__{gender}": (hairs["long"], "hair"),
        f"brow_base__{gender}": (brow, "brow"),
        f"top_jacket__{gender}": (suit05, "jacket"),
        f"top_tee__{gender}": (suit06, "jacket"),
        f"top_hoodie__{gender}": (suit02, "jacket"),
        f"bottom_pants__{gender}": (pants_raw, "pants"),
        f"bottom_shorts__{gender}": (shorts_raw, "pants"),
        f"shoes_sneakers__{gender}": (shoes_objs["sneakers"], "shoes"),
        f"shoes_boots__{gender}": (shoes_objs["boots"], "shoes"),
        f"acc_glasses__{gender}": (glasses_obj, "acc"),
        f"acc_mask__{gender}": (mask_obj, "acc"),
    })
    if gender == "m":
        parts["beard_stubble__m"] = (beard_objs["stubble"], "brow")
        parts["beard_full__m"] = (beard_objs["full"], "brow")

    for pname, (obj, _) in parts.items():
        obj.name = pname
        obj.data.name = pname

    # Remove female temporary rig if female
    if shared_bones is not None:
        bpy.data.objects.remove(active_rig, do_unlink=True)
        active_rig = None

    # Measure shape key displacement below collar vs head for reporting
    neck_z = (shared_bones[mixamo.bone("Neck")].z if shared_bones else active_rig.data.bones[mixamo.bone("Neck")].head_local.z)
    body_below_neck_max_mm = 0.0
    head_max_mm = {}
    for sk_name in SHAPE_KEY_NAMES:
        sk_deltas = ref_deltas[sk_name]
        head_max_mm[sk_name] = round(max(d.length for d in sk_deltas) * 1000.0, 2)
        below = [d.length for p, d in zip(ref_positions, sk_deltas) if p.z <= neck_z - 0.015]
        if below:
            body_below_neck_max_mm = max(body_below_neck_max_mm, max(below) * 1000.0)

    shape_info = {
        "head_max_mm": head_max_mm,
        "below_collar_max_mm": round(body_below_neck_max_mm, 4),
    }
    return active_rig, parts, region_specs, gender_covers, landmarks, shape_info


def build_modular_glb(assets_dir, textures_dir, mixamo_dir, out_path, cover_json_path=DEFAULT_COVER_JSON):
    """Build both genders onto one shared Mixamo skeleton and export person_modular.glb + cover JSON."""
    global rp_chars, MODEL_HEIGHT
    import realpilot_characters as rp_chars
    MODEL_HEIGHT = rp_chars.MODEL_HEIGHT
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")

    # Build male first -> produces the shared Mixamo rig + b_hand_r
    shared_rig, m_parts, m_regions, m_covers, m_land, m_shapes = build_gender_parts("m", assets_dir, mixamo_dir, shared_bones=None)
    shared_rig.name = "person_rig"
    shared_rig.data.name = "person_skeleton"
    shared_bones = {b.name: b.head_local.copy() for b in shared_rig.data.bones}

    # Build female in the same scene, gently aligned to shared_bones
    _, f_parts, f_regions, f_covers, f_land, f_shapes = build_gender_parts("f", assets_dir, mixamo_dir, shared_bones=shared_bones)

    # Check if glasses can be shared across m/f (compare nose bridge + eye_z + half_w)
    bridge_diff = (Vector((0, m_land["bridge_y"], m_land["eye_z"])) - Vector((0, f_land["bridge_y"], f_land["eye_z"]))).length * 1000.0
    width_diff = abs(m_land["half_w"] - f_land["half_w"]) * 1000.0
    log(f"Face landmark diff (m vs f): bridge={bridge_diff:.1f}mm, temple_half_w={width_diff:.1f}mm")

    all_parts = {}
    all_parts.update(m_parts)
    all_parts.update(f_parts)

    # Build the 8 shared PBR materials (1024x1024 Albedo + OpenGL Normal + ORM)
    mats = build_all_materials(assets_dir, textures_dir)

    # Assign final materials, clean bone weights, and bind every mesh to shared_rig
    for pname, (obj, mat_key) in all_parts.items():
        if mat_key == "body_head":
            obj.data.materials[0] = mats["skin"]
            obj.data.materials[1] = mats["eye"]
        else:
            obj.data.materials.clear()
            obj.data.materials.append(mats[mat_key])
        rp_chars.keep_bone_weights(obj, shared_rig)
        obj.parent = shared_rig
        arm_mod = obj.modifiers.new("Skeleton", "ARMATURE")
        arm_mod.object = shared_rig

    # Remove temporary placeholder materials
    for tmp in ("_tmp_skin", "_tmp_eye"):
        if tmp in bpy.data.materials:
            bpy.data.materials.remove(bpy.data.materials[tmp])

    # Retarget all Mixamo person clips onto shared_rig (exact same clip set as person.glb)
    strides = mixamo.retarget(shared_rig, mixamo.MODULAR_CLIPS, mixamo_dir)
    log("Strides (m/s):", {k: round(v, 2) for k, v in strides.items()})

    # Export GLB with JPEG image format (opaque albedos, all normals, all ORMs -> JPEG; MASK hair/brow albedo -> PNG)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    shared_rig.select_set(True)
    for obj, _ in all_parts.values():
        obj.select_set(True)
    bpy.context.view_layer.objects.active = shared_rig

    result = bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_materials="EXPORT",
        export_vertex_color="NONE",
        export_all_vertex_colors=False,
        export_morph=True,
        export_morph_normal=True,
        export_skins=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_frame_range=False,
        export_image_format="JPEG",
        export_image_quality=90,
    )
    if result != {"FINISHED"}:
        raise RuntimeError(f"GLB export failed: {result}")

    # Write person_modular_cover.json
    all_covers = {}
    all_covers.update(m_covers)
    all_covers.update(f_covers)
    keep_collar_visible(all_covers)
    cover_payload = {
        "schema_version": 1,
        "covers": dict(sorted(all_covers.items())),
    }
    cover_json_path.parent.mkdir(parents=True, exist_ok=True)
    cover_json_path.write_text(json.dumps(cover_payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    log("Wrote cover table:", cover_json_path)

    # Collect summary metadata (printed to stdout for reporting)
    part_stats = []
    for pname in sorted(all_parts.keys()):
        obj, _ = all_parts[pname]
        part_stats.append({
            "mesh": pname,
            "tris": tris_of(obj),
            "materials": [m.name for m in obj.data.materials],
            "shape_keys": [k.name for k in obj.data.shape_keys.key_blocks if k.name != "Basis"] if obj.data.shape_keys else [],
        })
    summary = {
        "parts": part_stats,
        "body_regions": {"m": m_regions, "f": f_regions},
        "covers": cover_payload["covers"],
        "shape_displacement": {"m": m_shapes, "f": f_shapes},
        "strides": {k: round(v, 3) for k, v in strides.items()},
    }
    log("BUILD_META_JSON_START")
    print(json.dumps(summary, ensure_ascii=False, indent=2), flush=True)
    log("BUILD_META_JSON_END")
    return summary


# ---------------------------------------------------------------- automated verification

def _age_relief(points, male):
    """Local tissue offsets in glTF space. Coordinates in mm relative to the eyes."""
    x, y, z = points.T * 1000
    x = x + (4.7 if male else 1.6)
    u = abs(x)
    h = (1612 if male else 1626) - y
    front = np.clip((z - (20 if male else 5)) / 42, 0, 1)

    def patch(cx, cy, width, height):
        return np.exp(-((u - cx) / width)**2 - ((h - cy) / height)**2)

    temple = patch(64, -3, 14, 28)
    eye = patch(44, 3, 12, 9)
    bag = patch(31, 10, 15, 5)
    trough = patch(31, 16 + (u - 31) * .14, 17, 4)
    cheek = patch(41, 37, 19, 21)
    jaw = patch(39, 74, 18, 23)
    fold = patch(16 + .39 * (h - 36), 51, 4.3, 19)
    lip = patch(24, 67, 7, 10)
    dx = np.sign(x) * (7.0 * jaw - 3.4 * temple - .8 * cheek)
    dy = -3.0 * eye - 2 * bag - 4.2 * cheek - 6.5 * jaw - 2.6 * lip
    dz = 4.6 * bag - 2.7 * trough - 2.6 * cheek + 4 * jaw - 4.0 * fold - 2 * lip
    return np.column_stack((dx, dy, dz)) * (front * .001)[:, None]


def keep_collar_visible(covers):
    """The jacket leaves the neck visible above the lapels in three-quarter views."""
    for gender in ("m", "f"):
        key = "top_jacket__" + gender
        covers[key] = [r for r in covers[key] if r != "body_collar__" + gender]


def _fit_brow(points, skin, triangles):
    """Move only the brow vertices too close to the skin, along the local normal."""
    tree = BVHTree.FromPolygons(skin.tolist(), triangles.tolist(), all_triangles=True)
    result = points.copy()
    for i, v in enumerate(points):
        loc, normal, _, _ = tree.find_nearest(Vector(v))
        distance = (Vector(v) - loc).dot(normal)
        if distance < .00055:
            result[i] = Vector(v) + normal * (.00055 - distance)
    return result


def _fit_mask(points, skin, triangles, male):
    """Wrap the existing 15 x 11 cloth grid and its rolled rim around the fitted face."""
    assert len(points) == 283
    tree = BVHTree.FromPolygons(skin.tolist(), triangles.tolist(), all_triangles=True)
    result = points.copy()
    center = -.0047 if male else -.0016
    eye = 1.612 if male else 1.626
    for row in range(11):
        t = row / 10
        for col in range(15):
            a = (col - 7) * .157
            side = abs(math.sin(a))
            high = eye - .014 - .018 * side
            low = (1.498 if male else 1.501) + .038 * side**2
            h = low + t * (high - low)
            origin = Vector((center, h, .018 if male else .012))
            direction = Vector((math.sin(a), 0, math.cos(a)))
            # Cast from outside the entire skull. A short probe may start inside a cheek.
            hit = tree.ray_cast(origin + .24 * direction, -direction, .24)[0]
            radius = (hit - origin).length if hit is not None else .05
            seam = (.100 if male else .086) - .025 * side - .029 * (1-t)**3
            ease = .005 + .004 * math.sin(t * math.pi)
            result[row*15 + col] = origin + direction * max(seam, radius + ease)
    grid = result[:165].reshape(11, 15, 3)
    # Ease sharp changes over the nose without pulling the cloth inside the face.
    for _ in range(2):
        mid = grid[:, 1:-1, 2]
        mid[:] = np.maximum(mid, (grid[:, :-2, 2] + grid[:, 2:, 2]) * .5)
    rim = np.concatenate((grid[0], grid[1:-1, (0, -1)].reshape(-1, 3), grid[-1]))
    result[165:213] = rim
    result[165:213, 2] -= .0028
    for start, col, sign in ((213, 0, -1), (248, 14, 1)):
        rings = result[start:start+35].reshape(7, 5, 3)
        ear = center + sign * .076
        path = np.array([grid[9, col], (ear, eye, .012), (ear, eye+.009, -.017),
                         (ear, eye-.008, -.032), (ear, eye-.026, -.025),
                         (ear, eye-.055, .006), grid[1, col]])
        if male:
            path[1:-1, 2] += .018
        rings += (path - rings.mean(axis=1))[:, None, :]
    return result


def _mature_face(pos, delta, male, strength):
    """Keep the lip seal and chin profile, concentrate age changes above the mouth."""
    x, y, z = pos.T * 1000
    x = x + (4.7 if male else 1.6)
    u = abs(x)
    h = (1612 if male else 1626) - y
    front = np.clip((z - (23 if male else 7)) / 38, 0, 1)
    def spot(cx, cy, w, r):
        return np.exp(-((u-cx)/w)**2 - ((h-cy)/r)**2)
    mouth = np.clip((h-39)/17, 0, 1) * np.clip((42-u)/17, 0, 1)
    chin = np.clip((h-68)/20, 0, 1)
    jaw = spot(41, 76, 17, 21)
    cheek = spot(46, 40, 14, 16)
    temple = spot(62, -6, 13, 23)
    bag = spot(31, 11, 14, 5)
    lid = spot(42, 2, 12, 9)
    fold = spot(16 + .37*(h-36), 49, 3.8, 15)
    corner = spot(24, 65, 6, 8)
    old = delta * 1000
    d = old.copy()
    d[:, 0] = old[:, 0]*.43 + strength*np.sign(x)*(.75*jaw-2*temple-1.6*cheek)
    d[:, 1] = old[:, 1]*.47 - strength*(2.2*lid+1.95*bag+2.5*cheek+2.6*jaw)
    d[:, 2] = old[:, 2]*.34 + strength*(2.5*bag-2.2*spot(32, 17, 15, 4)
                                        -4.25*cheek-2.75*temple)
    d *= (1-.76*chin)[:, None]
    d *= (1-mouth)[:, None]
    d[:, 2] -= strength*4.35*fold
    d[:, 1] -= strength*1.1*corner
    d[:, 2] = np.minimum(d[:, 2], (1-mouth)*6)
    blend = front * np.any(delta, axis=1)
    return delta + ((d-old)*blend[:, None])*.001


def _ear_path(tree, sign, male, endpoints, mask):
    """Profile in mm. Project a smooth line onto an offset of the triangulated ear."""
    first, last = endpoints * 1000
    y, z = (1643, 11) if male else (1661, -15)
    # Pass above the helix, turn behind it, then tuck under the lobe.
    controls = [(y-20, z+23), (y-6, z+14), (y+3, z+4),
                (y+3, z-5), (y-4, z-14), (y-14, z-20), (y-24, z-22)]
    if mask:
        controls += [(y-44, z-22), (y-61, z-15), (y-72, z-4),
                     (y-78, z+9), last[1:]]
    controls = np.array([first[1:], *controls])
    length = np.r_[0, np.cumsum(np.linalg.norm(np.diff(controls, axis=0), axis=1))]
    # The hinge spans the space between the lens rim and temple.
    steps = np.linspace(0, length[-1], 57 if mask else 36)
    yz = np.array([np.interp(steps, length, axis) for axis in controls.T]).T
    path = []
    gap = .00268 if mask else .00225
    for height, depth in yz:
        direction = Vector((sign, 0, 0))
        hit = tree.ray_cast(Vector((sign*.15, height*.001, depth*.001)), -direction, .15)[0]
        if hit is None:
            path.append(first*.001)
            continue
        p = hit + direction * gap
        for _ in range(4):
            q, n, _, dist = tree.find_nearest(p)
            p += (p-q).normalized() * (gap-dist)
        path.append(tuple(p))
    path = np.array(path)
    if not mask:
        path[0] = first*.001
        # Keep the hinge clear of the orbital hollow.
        k = 10
        path[:k] = np.linspace(path[0], path[k], k+1)[:-1]
    for _ in range(12):
        path[1:-1] = .5*path[1:-1] + .25*(path[:-2]+path[2:])
        for i in range(0 if mask else k, len(path)):
            p = Vector(path[i])
            q, n, _, dist = tree.find_nearest(p)
            v = (p-q).normalized()
            path[i] = q + v*gap
    return path


def _track_skin(path, surfaces, tris, mask):
    """Fit additive shape deltas to the same contact sites, including between rings."""
    trees = [BVHTree.FromPolygons(s.tolist(), tris.tolist(), all_triangles=True) for s in surfaces]
    paths = np.repeat(path[None], len(surfaces), axis=0)
    for j, point in enumerate(path):
        q, _, face, _ = trees[0].find_nearest(Vector(point))
        ids = tris[face]
        a, b, c = surfaces[0][ids]
        u, v = np.linalg.lstsq(np.stack((b-a,c-a), axis=1), np.array(q)-a, rcond=None)[0]
        for i, surface in enumerate(surfaces):
            paths[i,j] += np.array([1-u-v,u,v]) @ (surface[ids]-surfaces[0][ids])
    # Fit the spheres swept by the tube, including chords across the helix.
    target = .00249 if mask else .0025
    for i, tree in enumerate(trees):
        for _ in range(6):
            for j in range(len(path)):
                for t in ((0.,.5) if j+1<len(path) else (0.,)):
                    p = Vector(paths[i,j] if not t else (paths[i,j]+paths[i,j+1])*.5)
                    q, _, _, d = tree.find_nearest(p)
                    move = np.array((p-q).normalized())*(target-d)*.65
                    paths[i,j] += move
                    if t:
                        paths[i,j+1] += move
    return paths



def _tube(path, radius):
    """Parallel-transport the cross section to avoid twists on the return bend."""
    side = Vector((1, 0, 0))
    rings = []
    for tangent in np.gradient(path, axis=0):
        t = Vector(tangent).normalized()
        side = (side - t*side.dot(t)).normalized()
        up = t.cross(side)
        rings.extend(side*math.cos(a)+up*math.sin(a) for a in np.arange(5)*math.tau/5)
    return path.repeat(5, axis=0) + radius*np.array(rings)


def _round_four(parts, vectors, read, write, unit):
    """Repartition neck triangles and rebuild just the two pairs of narrow tubes."""
    def indices(p):
        return read(p["indices"]).reshape(-1, 3)

    def normals(points, faces):
        a, b, c = points[faces].transpose(1, 0, 2)
        sums = np.zeros_like(points)
        for col in faces.T:
            np.add.at(sums, col, np.cross(b-a, c-a))
        return unit(sums)

    original_indices = {p["indices"]: indices(p) for p in parts.values()}
    for gender in ("m", "f"):
        male = gender == "m"
        def part(slot):
            return parts[slot+"__"+gender]
        collar = part("body_collar")
        attrs = {k: read(i) for k, i in collar["attributes"].items()}
        faces = indices(collar)
        for slot in ("body_forearm", "body_torso"):
            src = part(slot)
            tri = indices(src)
            values = {k: read(i) for k, i in src["attributes"].items()}
            x, y, z = values["POSITION"][tri].mean(axis=1).T*1000
            neck = (abs(x+3)<39) & (y > (1478 if male else 1455)) & (z > 0)
            if male:
                neck &= values["POSITION"][tri, 1].min(axis=1) > 1.492
            if not neck.any():
                continue
            ids, inverse = np.unique(tri[neck].ravel(), return_inverse=True)
            faces = np.vstack((faces, inverse.reshape(-1, 3)+len(attrs["POSITION"])))
            for key in attrs:
                attrs[key] = np.vstack((attrs[key], values[key][ids]))
            write(src["indices"], tri[~neck].ravel())
        for key, data in attrs.items():
            write(collar["attributes"][key], data)
        write(collar["indices"], faces.ravel())

        # Fold the jacket lining over the cut at the throat. The lower edge
        # sits inside the lapels. Sample existing cloth UV and skin weights.
        jacket = part("top_jacket")
        ja = jacket["attributes"]
        cloth = read(ja["POSITION"])
        t = np.linspace(-1, 1, 25)
        cx = -2
        rows = []
        for rise, depth in ((-1,-3), (1,0), (0,2), (-4,5), (-12,13), (-24,28), (-38,42)):
            x = cx + t*(42 if male else 34)
            y = (1498 if male else 1482) + rise + (15 if male else 11)*t**2
            z = (19 if male else 24) + depth - ((10 if male else 13)+max(depth,0)*.45)*t**2
            rows.append(np.column_stack((x,y,z))*.001)
        panel = np.vstack(rows)
        strip = []
        w = len(t)
        for r in range(len(rows)-1):
            for c in range(w-1):
                a = r*w+c
                strip.extend(((a,a+w,a+1),(a+1,a+w,a+w+1)))
        strip = np.array(strip)
        near = np.argmin(np.linalg.norm(panel[:,None]-cloth, axis=2), axis=1)
        for key, index in ja.items():
            original = read(index)
            if key == "POSITION":
                patch = panel
            elif key == "NORMAL":
                patch = normals(panel, strip)
            elif key == "TEXCOORD_0":
                patch = original[near[w+w//2]] + panel[:,:2]*.08
            else:
                patch = original[near]
            write(index, np.vstack((original, patch)))
        write(jacket["indices"], np.vstack((indices(jacket), strip+len(cloth))).ravel())

        head = part("body_head")
        skin = vectors(head["attributes"]["POSITION"])
        tris = indices(head)
        surfaces = [skin]
        for i, target in enumerate(head["targets"]):
            delta = vectors(target["POSITION"])
            if i >= 3:
                updated = _mature_face(skin, delta, male, .55 if i == 3 else 1.)
                dn = normals(skin+updated, tris)-normals(skin+delta, tris)
                base = vectors(head["attributes"]["NORMAL"])
                write(target["NORMAL"], unit(base+vectors(target["NORMAL"])+dn)-base)
                write(target["POSITION"], updated)
                delta = updated
            surfaces.append(skin+delta)

        for mask in (True, False):
            p = part("acc_mask" if mask else "acc_glasses")
            attr = p["attributes"]
            pos = vectors(attr["POSITION"])
            starts = (213, 248) if mask else (96, 222)
            rings = 57 if mask else 36
            keep = np.ones(len(pos), bool)
            for start in starts:
                keep[start:start+(35 if mask else 30)] = False
            tri = original_indices[p["indices"]]
            faces = (np.cumsum(keep)-1)[tri[keep[tri].all(axis=1)]].tolist()
            for j in range(2):
                offset = keep.sum()+j*rings*5
                for i in range((rings-1)*5):
                    a = offset+i
                    b = a+1 if i%5 != 4 else a-4
                    faces.extend(((a,b,b+5),(a,b+5,a+5)))
            faces = np.array(faces)
            write(p["indices"], faces.ravel())
            for key, index in attr.items():
                if key in ("POSITION", "NORMAL"):
                    continue
                data = read(index)
                write(index, np.vstack((data[keep], data[list(starts)].repeat(rings*5, axis=0))))
            anchors = {}
            mounts = {}
            for i, surface in enumerate(surfaces):
                tree = BVHTree.FromPolygons(surface.tolist(), tris.tolist(), all_triangles=True)
                points = pos.copy()
                if i:
                    points += vectors(p["targets"][i-1]["POSITION"])
                tubes = []
                for start, sign, col in zip(starts, (-1, 1), (0, 14)):
                    ends = points[start:start+(35 if mask else 30)].reshape(-1,5,3).mean(axis=1)[[0,-1]]
                    if not mask:
                        # Wrap the lateral frame mount in depth only. Preserve the
                        # frontal outline and bridge. Seat hinge on outer ring.
                        rim = points[start-96:start].reshape(16,6,3)
                        centers = rim.mean(axis=1)
                        outer = 8 if sign < 0 else 0
                        mount = centers[outer].copy()
                        mount[1] += .0005
                        hit = tree.ray_cast(Vector((mount[0],mount[1],.2)), Vector((0,0,-1)),.2)[0]
                        assert hit is not None
                        mount[2] = hit.z+.004
                        for _ in range(5):
                            q, _, _, d = tree.find_nearest(Vector(mount))
                            mount[2] += .0028-d
                        depth = centers[outer,2]-mount[2]
                        w = np.clip((abs(centers[:,0])-.012)/(abs(centers[outer,0])-.012),0,1)
                        rim[:,:,2] -= ((depth-.0024)*w**2.3)[:,None]
                        for ring, weight in zip(rim,w):
                            if weight < .1:
                                continue
                            clearance = []
                            for x,y,z in ring:
                                q = tree.ray_cast(Vector((x,y,.20)),Vector((0,0,-1)),.2)[0]
                                if q is not None:
                                    clearance.append(z-q.z)
                            ring[:,2] += max(0,.0012-min(clearance,default=.002))
                        ends[0] = mount
                    if i == 0:
                        path = _ear_path(tree, sign, male, ends, mask)
                        if not mask:
                            for j in range(1,10):
                                v = Vector(path[j])
                                for _ in range(8):
                                    q, n, _, dist = tree.find_nearest(v)
                                    v += n*(.0026-(v-q).dot(n))
                                path[j] = v
                        anchors[sign] = _track_skin(path, surfaces, tris, mask)
                    path = anchors[sign][i]
                    if not mask:
                        if not i:
                            mounts[sign] = rim.copy()
                        shift = path[0]-anchors[sign][0,0]
                        rim[:] = mounts[sign]+w[:,None,None]*shift
                        rim[outer] += path[0]+np.array([0,0,.0015])-rim[outer].mean(axis=0)
                    if mask:
                        # Sew both ends into the rolled hem, easing adjacent edge vertices.
                        for row, anchor in ((9,path[0]),(1,path[-1])):
                            shift = anchor-points[row*15+col]
                            for r, weight in ((row,1),(row-1,.65),(row+1,.65)):
                                points[r*15+col] += weight*shift
                                rim = (165+col if r==0 else 198+col if r==10 else 180+2*(r-1)+col//14)
                                points[rim] += weight*shift
                    tubes.append(_tube(path, .00115 if mask else .00105))
                coords = np.vstack((points[keep], *tubes))
                norm = normals(coords, faces)
                if i == 0:
                    neutral, neutral_n = coords, norm
                    write(attr["POSITION"], coords)
                    write(attr["NORMAL"], norm)
                else:
                    target = p["targets"][i-1]
                    write(target["POSITION"], coords-neutral)
                    write(target["NORMAL"], norm-neutral_n)



def measure_fit(parts, vectors, read):
    """Sample both sides of the final GLB, including additive face + age combinations."""
    for gender in ("m", "f"):
        def part(slot):
            return parts[slot+"__"+gender]
        def shapes(p):
            return [vectors(p["attributes"]["POSITION"])] + [vectors(t["POSITION"]) for t in p["targets"]]
        head = part("body_head")
        skin = shapes(head)
        tris = read(head["indices"]).reshape(-1, 3).tolist()
        measurements = defaultdict(list)
        for mask in (True, False):
            acc = shapes(part("acc_mask" if mask else "acc_glasses"))
            rings = 57 if mask else 36
            radius = 1.15 if mask else 1.35
            for face in (None, 1, 2, 3):
                for age, weight in ((None,0), (4,.5), (4,1), (5,.5), (5,1)):
                    def mix(values):
                        return values[0]+(values[face] if face else 0)+(values[age]*weight if age else 0)
                    tree = BVHTree.FromPolygons(mix(skin).tolist(), tris, all_triangles=True)
                    if not mask:
                        for idx, pt in enumerate(mix(acc)[:-380]):
                            q, n, _, d = tree.find_nearest(Vector(pt))
                            measurements["rim"].append((round(d*1000,3),idx))
                        for side, ring in enumerate((30,114) if 'body_headaged__'+gender in parts else (48,96)):
                            mount = mix(acc)[-10*rings+side*5*rings:][:5].mean(axis=0)
                            ring *= 2 if len(acc[0])==764 else 1
                            rim = mix(acc)[ring:ring+6].mean(axis=0)
                            measurements["joint"].append((round(np.linalg.norm(mount-rim)*1000,3),side))
                    paths = mix(acc)[-10*rings:].reshape(2, rings, 5, 3).mean(axis=2)
                    for side, path in enumerate(paths):
                        for j in range((rings-1)*4+1):
                            k = j//4
                            point = Vector(path[k]+(path[min(k+1,rings-1)]-path[k])*(j%4)*.25)
                            hit, n, _, dist = tree.find_nearest(point)
                            gap = dist*1000-radius
                            label = "strap" if mask else ("arm" if k>=10 else "hinge")
                            measurements[label].append((round(gap,3),str((face,age,weight,side,j/4))))
        # Visible throat and chin, excluding the eye primitive.
        neck = part("body_collar")
        surface = np.vstack((skin[0], read(neck["attributes"]["POSITION"])))
        faces = tris+(read(neck["indices"]).reshape(-1, 3)+len(skin[0])).tolist()
        tree = BVHTree.FromPolygons(surface.tolist(), faces, all_triangles=True)
        jacket = read(part("top_jacket")["attributes"]["POSITION"])
        for i, v in enumerate(jacket):
            x,y,z = v*1000
            if abs(x)<45 and y>(1485 if gender=="m" else 1460) and z>0:
                q, n, _, d = tree.find_nearest(Vector(v))
                measurements["collar"].append((round(d*1000,3),i))
        for key, values in measurements.items():
            log("FIT", gender, key, len(values), min(values), max(values))
            if key in ("hinge","arm") and (min(values)[0]<0 or max(values)[0]>3):
                raise ValueError(f"Glasses {gender} {key} outside 0..3 mm")



def _aged_maps():
    """Sculpt the shared, sideways MakeHuman face island in image pixels (top down)."""
    v, u = np.mgrid[0:1024, 0:1024].astype(np.float32)
    x, y = v-529, u-857
    a = abs(x)
    rng = np.random.default_rng(511)
    grain = rng.standard_normal(u.shape).astype(np.float32)
    def bell(d, width):
        return np.exp(-.5*(d/width)**2)

    # Keep the neck cut and scalp perimeter completely neutral.
    mask = np.clip((107-a)/28,0,1)*np.clip((y+83)/21,0,1)*np.clip((121-y-.004*x*x)/18,0,1)
    relief = np.zeros_like(x)
    shade = np.zeros_like(x)
    ridge = np.zeros_like(x)
    valley = np.zeros_like(x)
    def crease(d, envelope, width, strength):
        # Occluded valley with a softly rolled lit edge, small irregular breaks.
        w = envelope*strength*(.88+.12*np.sin(x*.53+y*.31))
        core = bell(d,width)
        lip = bell(d+1.65*width,1.18*width)
        relief[:] += w*(.35*lip-core)
        shade[:] += .78*w*(core-.24*lip)
        ridge[:] += w*(lip+.86*bell(d-1.6*width,1.05*width))
        valley[:] += w*core

    for i, (level, span) in enumerate(((-24,27),(-32,42),(-43,37),(-50,30))):
        wave = 1.14*np.cos(.115*x+i*.75)+.35*np.sin(.33*x+i)+.18*np.cos(.66*x)
        gap = 1-.98*bell(x-(-11,16,-4,9)[i], (4,5,3,6)[i])
        envelope = gap*np.exp(-((x-(6,-2,3,-7)[i])/span)**4)
        crease(y-level-wave-(.002,.0035,.0018,.003)[i]*x*x, envelope,
               (1.04,1.1,.97,.92)[i], (.039,.087,.061,.031)[i])
    # Keep the broken forehead lines legible mainly through reflected light.
    relief *= 1.06
    shade *= .62
    crease(a-4+.19*(y+14)+.45*np.sin(y*.42),bell(y+15,6),.86,.18)
    # Lower lid, tear trough, orbital shadow and a fan at the outer canthus.
    lid = y-10+.023*(a-37)**2-.01*x
    crease(lid, bell(a-36,13),1.25,.28)
    crease(lid-4.7, bell(a-43,10),.83,.13)
    shade += .115*bell(lid+2,5.2)*bell(a-37,16)
    for i,slope in enumerate((-.47,-.09,.32,.68)):
        crease(y-1-slope*(a-51)-.62*np.sin(.29*a+i+x*.04),bell(a-65,9),.88,.19)
    # Nasolabial folds, marionette lines and shallow submental compression.
    crease(a-16-.59*(y-41)+.006*(y-41)**2+.42*np.sin(.28*y+x*.07),
           bell(y-57,15),1.55,.245)
    crease(a-23-.28*(y-75)+.004*(y-75)**2, bell(y-84,9),1.3,.17)
    crease(y-91+.017*x*x,bell(x,12),1.7,.12)
    for h in (106,112):
        crease(y-h+.006*x*x+1.1*np.sin(.16*x),bell(x,33),1.25,.066)
    for _ in range(58):
        site = rng.choice([-1,1])*rng.uniform(36,81)
        shade += rng.uniform(.016,.068)*bell(x-site,1.55)*bell(y-rng.uniform(-28,74),1.35)
    # Give the wider cheek fold more slope without darkening its pigment.
    fold = bell(a-24,9)*bell(y-57,13)
    height = mask*((3.6+1.35*fold)*relief+.026*grain)
    dv, du = np.gradient(height)
    return mask, mask*(shade+.014*grain), np.stack((-du,dv),axis=-1), mask*valley, mask*ridge


def _aged_jpegs(doc, data, mat):
    from subprocess import run
    mask, shade, slope, valley, ridge = _aged_maps()
    pbr = mat["pbrMetallicRoughness"]
    for role, link in (("albedo",pbr["baseColorTexture"]),("normal",mat["normalTexture"]),
                       ("orm",pbr["metallicRoughnessTexture"])):
        tex = doc["textures"][link["index"]].copy()
        view = doc["bufferViews"][doc["images"][tex["source"]]["bufferView"]]
        start = view["byteOffset"]
        raw = run(["magick","jpg:-","-depth","8","rgb:-"],check=True,capture_output=True,
                  input=data[start:start+view["byteLength"]]).stdout
        rgb = np.frombuffer(raw,np.uint8).reshape(1024,1024,3).astype(np.float32)
        if role == "albedo":
            rgb *= 1-shade[:,:,None]
        elif role == "normal":
            n = rgb/127.5-1
            n[:,:,:2] += 3.7*slope
            normalized = 127.5*(1+n/np.maximum(np.linalg.norm(n,axis=2,keepdims=True),1e-6))
            rgb[mask>0] = normalized[mask>0]
        else:
            rgb[:,:,0] *= 1-.46*valley
            rgb[:,:,1] += 10*mask + 300*valley - 350*ridge
        jpeg = run(["magick","-size","1024x1024","-depth","8","rgb:-","-sampling-factor","4:4:4",
                    "-quality","98","jpg:-"],input=np.clip(rgb.round(),0,255).astype(np.uint8).tobytes(),
                   check=True,capture_output=True).stdout
        yield role, link, tex, jpeg


def _aged_heads(doc, data, extra):
    """Share every geometric accessor, including sparse morphs and the eye primitive."""
    from copy import deepcopy
    mat = deepcopy(next(m for m in doc["materials"] if m["name"]=="skin"))
    mat["name"] = "skin_aged"
    for role, link, tex, jpeg in _aged_jpegs(doc, data, mat):
        link["index"] = len(doc["textures"])
        tex["source"] = len(doc["images"])
        doc["textures"].append(tex)
        doc["images"].append(dict(name="skin_aged_"+role,mimeType="image/jpeg",bufferView=len(doc["bufferViews"])))
        doc["bufferViews"].append(dict(buffer=0,byteOffset=len(data)+len(extra),byteLength=len(jpeg)))
        extra.extend(jpeg)
        extra.extend(bytes(-len(extra)%4))
    mat["occlusionTexture"]["index"] = pbr["metallicRoughnessTexture"]["index"]
    for g in "mf":
        idx = next(i for i,n in enumerate(doc["nodes"]) if n.get("name")=="body_head__"+g)
        node = deepcopy(doc["nodes"][idx])
        mesh = deepcopy(doc["meshes"][node["mesh"]])
        node["name"] = mesh["name"] = "body_headaged__"+g
        mesh["primitives"][0]["material"] = len(doc["materials"])
        node["mesh"] = len(doc["meshes"])
        doc["meshes"].append(mesh)
        parent = next(n for n in doc["nodes"] if idx in n.get("children",[]))
        parent["children"].append(len(doc["nodes"]))
        doc["nodes"].append(node)
    doc["materials"].append(mat)


def _round_five(parts, vectors, read, write, unit):
    def normals(pos, tri):
        a,b,c = pos[tri].transpose(1,0,2)
        out = np.zeros_like(pos)
        for col in tri.T:
            np.add.at(out,col,np.cross(b-a,c-a))
        return unit(out)

    jacket = parts["top_jacket__m"]
    attr = jacket["attributes"]
    pos = read(attr["POSITION"]).copy()
    # Raise the folded lining in front of the cut, blending into both lapels.
    panel = pos[-175:].reshape(7,25,3)
    t = np.linspace(-1,1,25)
    falloff = np.array([1,1,1,1,.85,.45,0])[:,None]
    panel[:,:,1] += falloff*.006
    panel[:,:,2] += falloff*(.022+.006*t*t)
    # Return the outermost column behind the lapels instead of leaving
    # a vertical open edge on either side of the throat.
    turn = (abs(t)>.99).astype(float)
    panel[:,:,2] -= .041*turn
    panel[:,:,1] -= .016*turn
    norm = read(attr["NORMAL"]).copy()
    norm[-175:] = normals(pos,read(jacket["indices"]).reshape(-1,3))[-175:]
    write(attr["POSITION"],pos)
    write(attr["NORMAL"],norm)

    # Seat each rigid rim on the brow. The first ten rings now run from the
    # upper outside of the frame to the existing R4 temple and ear section.
    for g in "mf":
        p = parts["acc_glasses__"+g]
        head = parts["body_head__"+g]
        skin = vectors(head["attributes"]["POSITION"])
        faces = read(head["indices"]).reshape(-1,3).tolist()
        tri = read(p["indices"]).reshape(-1,3)
        base = vectors(p["attributes"]["POSITION"])
        assert len(base)==572
        for i,target in enumerate([p["attributes"]]+p["targets"]):
            surface = skin if not i else skin+vectors(head["targets"][i-1]["POSITION"])
            tree = BVHTree.FromPolygons(surface.tolist(),faces,all_triangles=True)
            pos = base.copy() if not i else base+vectors(target["POSITION"])
            for side, (start,outer,inner) in enumerate(((0,8,0),(96,0,8))):
                rim = pos[start:start+96].reshape(16,6,3)
                centers = rim.mean(axis=1)
                offset = rim-centers[:,None,:]
                centers[outer,1] = centers[inner,1]
                centers[:,2] = centers[inner,2]
                pivot = centers[inner].copy()
                angle = math.radians((-1,1)[side]*(17 if not side else 21))
                c,s = math.cos(angle),math.sin(angle)
                rim[:] = (centers[:,None,:]+offset-pivot) @ np.array([[c,0,-s],[0,1,0],[s,0,c]])+pivot
                clearance = []
                for x,y,z in rim.reshape(-1,3):
                    hit = tree.ray_cast(Vector((x,y,.2)),Vector((0,0,-1)),.2)[0]
                    if hit is not None:
                        clearance.append(z-hit.z)
                shift = .00135-min(clearance)
                rim[:,:,2] += shift
                pos[192+side*10:202+side*10,2] += shift
                ring = (5,3)[side]
                anchor = rim[ring].mean(axis=0)
                j = 212+side*180
                path = pos[j:j+180].reshape(36,5,3).mean(axis=1)
                path[:10] = np.linspace(anchor,path[10],11)[:-1]
                for k in range(10):
                    v = Vector(path[k])
                    axis = Vector(((-1,1)[side]*(.5+k*.13),0,1)).normalized()
                    q,n,_,_ = tree.ray_cast(v+axis*.08,-axis,.16)
                    v = q+axis*.003
                    for _ in range(4):
                        q,n,_,dist = tree.find_nearest(v)
                        v += axis*((.00255 if k!=6 or g=='f' else .00280)-dist)
                    path[k] = v
                pos[j:j+180] = _tube(path,.00105)
            n = normals(pos,tri)
            if not i:
                neutral,neutral_n = pos,n
            write(target["POSITION"],pos-neutral if i else pos)
            write(target["NORMAL"],n-neutral_n if i else n)



def _frame_fit(parts, vectors, read, unit):
    """Refit R6's two 572-vertex frames in glTF axes, working in mm."""
    for gender in "mf":
        head = parts["body_head__"+gender]
        frame = parts["acc_glasses__"+gender]
        tris = read(head["indices"]).reshape(-1,3)
        faces = read(frame["indices"]).reshape(-1,3)
        def states(p):
            base = vectors(p["attributes"]["POSITION"])*1000.
            return [base]+[base+vectors(t["POSITION"])*1000. for t in p["targets"]]
        skins = states(head)
        frames = states(frame)
        male = gender=="m"
        trees = [BVHTree.FromPolygons(s.tolist(),tris.tolist(),all_triangles=True) for s in skins]
        for side, sign in enumerate((-1,1)):
            # Smoothly lift just enough to clear the upper ear attachment.
            y,z = (1643,11) if male else (1661,-15)
            path = []
            for d in np.linspace(z+62,z-18,26):
                h = y-10+11*min(1,(z+62-d)/60) - 16*max(0,(z-4-d)/14)**1.5
                axis = Vector((sign,0,0))
                q = trees[0].ray_cast(Vector((sign*130,h,d)),-axis)[0]
                path.append(tuple(q+axis*2.8))
            path = np.array(path)
            for _ in range(14):
                path[1:-1] = .5*path[1:-1]+.25*(path[:-2]+path[2:])
                for j,v in enumerate(path):
                    q,_,_,dist = trees[0].find_nearest(Vector(v))
                    path[j] = q+(Vector(v)-q).normalized()*2.85
            paths = _track_skin(path*.001,[s*.001 for s in skins],tris,False)*1000.
            for tree,track in zip(trees,paths):
                for j,v in enumerate(track):
                    q,_,_,dist = tree.find_nearest(Vector(v))
                    track[j] += np.array((Vector(v)-q).normalized())*(.26-.92*min(1,max(0,(j-13)/4)))
            for i,(tree,points) in enumerate(zip(trees,frames)):
                rim = points[96*side:96*(side+1)].reshape(16,6,3)
                centers = rim.mean(1)
                # A single depth axis avoids half-turns where a vertical
                # side of the rounded rectangle transitions to the lower edge.
                tangent = unit(np.roll(centers,-1,axis=0)-np.roll(centers,1,axis=0))
                radial = unit(np.cross(tangent,[0.,0.,1.]))
                angle = np.arange(6)*math.tau/6
                offsets = 1.85*radial[:,None,:]*np.sin(angle)[None,:,None]
                offsets[:,:,2] = 1.70*np.cos(angle)
                cx,cy,_ = centers.mean(0)
                # Planar fronts. Keep the lower edge behind the short fringe.
                centers[:,2] = (115.3 if male else 87.6)-(.41 if male else .37)*sign*(centers[:,0]-cx)
                if male:
                    centers[:,2] += .24*(centers[:,1]-cy)
                else:
                    offsets[:,:,2] *= .82
                rim[:] = centers[:,None,:]+offsets
                if male:
                    # Tilt about the optical centre to clear the brow ridge.
                    gaps = []
                    for x,h,d in rim.reshape(-1,3):
                        hit = tree.ray_cast(Vector((x,h,200)),Vector((0,0,-1)))[0]
                        if hit:
                            gaps.append(d-hit.z)
                    rim[:,:,2] += (1.35-min(gaps))*(centers[:,1:2]-cy)/14.5
                mount = rim[(5,3)[side]].mean(0)
                arm = np.vstack([np.linspace(mount,paths[i,0],11)[:-1],paths[i]])
                for k in range(10):
                    axis = Vector((sign*(.45+.13*k),0,1)).normalized()
                    v = Vector(arm[k])
                    q = tree.ray_cast(v+axis*80,-axis)[0]
                    v = q+axis*3
                    for _ in range(6):
                        q,n,_,dist = tree.find_nearest(v)
                        v += axis*((3.85 if k==0 else 2.95)-dist)
                    arm[k] = v
                start = 212+side*180
                points[start:start+180] = _tube(arm,1.35)
                assert np.linalg.norm(mount-arm[0]) < 2.2
        for i,(tree,points,target) in enumerate(zip(trees,frames,[frame["attributes"]]+frame["targets"])):
            # Recess the bridge between the inner rims until it seats on the nose.
            ends = [points[k:k+6].mean(0) for k in (6,138)]
            lo,hi = 0.,24.
            for _ in range(15):
                depth = (lo+hi)/2
                middle = np.linspace(*ends,4)[1:3]+[0,1,-depth]
                bridge = _tube(np.vstack([ends[0],middle,ends[1]]),1.55)
                samples = np.vstack([bridge, (bridge[5:10]+bridge[10:15])*.5])
                gap = min(d-tree.ray_cast(Vector((x,h,200)),Vector((0,0,-1)))[0].z for x,h,d in samples)
                if gap>.18:
                    lo = depth
                else:
                    hi = depth
            points[192:212] = bridge
            a,b,c = points[faces].transpose(1,0,2)
            sums = np.zeros_like(points)
            for col in faces.T:
                np.add.at(sums,col,np.cross(b-a,c-a))
            normals = unit(sums)
            if not i:
                base_n = normals
            vectors(target["POSITION"],(points-frames[0] if i else points)*.001)
            vectors(target["NORMAL"],normals-base_n if i else normals)


def _frame_check(parts, vectors, read, eyes):
    """Check both arms, rims and bridge against the exported surfaces."""
    for g in "mf":
        def part(name):
            return parts[name+"__"+g]
        for keys in [(),(1,),(2,),(3,),(4,),(5,),(1,5),(2,5),(3,5)]:
            def shape(p):
                return 1000*sum((vectors(p["targets"][k-1]["POSITION"]) for k in keys),
                                vectors(p["attributes"]["POSITION"]))
            acc = part("acc_glasses")
            pts = shape(acc)
            faces = read(acc["indices"]).reshape(-1,3)
            frame = BVHTree.FromPolygons(pts.tolist(),faces.tolist(),all_triangles=True)
            def check(p):
                tree = BVHTree.FromPolygons(shape(p).tolist(),read(p["indices"]).reshape(-1,3).tolist(),all_triangles=True)
                hits = frame.overlap(tree)
                distances = [tree.find_nearest(Vector(v))[3] for v in pts]
                return (0 if hits else round(min(distances),3), len(hits), sum(faces[j,0].item()<len(pts)-360 for j,_ in hits))
            eye = shape(eyes[g])
            width = (len(pts)-380)//2
            gaps = [round(float(pts[width*s:width*s+width,2].mean()-(1.7 if g=="m" else 1.394)-eye[eye[:,0]*sign>0,2].max()),2)
                    for s,sign in enumerate((-1,1))]
            skin, cornea = check(part("body_head")), check(eyes[g])
            styles = R8_HAIR if len(pts)==764 else ("short","buzz","long")
            hair_hits = [check(part("hair_"+hair)) for hair in styles]
            if len(pts)==764 and len(keys)<=1:
                def contour(p):
                    # Right/left outline at every arm vertex's projected height.
                    t = read(p["indices"]).reshape(-1,3)
                    edges = shape(p)[t[:,[[0,1],[1,2],[2,0]]].reshape(-1,2)]
                    y0,y1 = edges[:,:,1].T
                    out = []
                    for x,y,_ in pts[-360:]:
                        ids = np.flatnonzero((y0<y)!=(y1<y))
                        u,v = edges[ids,:,0].T
                        at = u+(v-u)*(y-y0[ids])/(y1[ids]-y0[ids])
                        out.append(np.max(np.sign(x)*at,initial=0)-abs(x))
                    return np.array(out)
                head = contour(part("body_head"))
                margins = [float(np.maximum(head,contour(part("hair_"+h))).min()) for h in styles]
                log("OUTLINE",g,keys,margins)
                if min(margins)<0:
                    raise ValueError(f"Arm outside contour: {g} {keys} {margins}")
            log("CLEAR",g,keys,gaps,skin,cornea,*hair_hits)
            if skin[1] or cornea[1]:
                raise ValueError(f"Frame intersects head or eye: {g} {keys}")


R8_HAIR = ("short", "buzz", "long", "crop", "parted", "afro")
R8_BROWS = ("base", "arched", "fine", "thick", "natural")
R8_BEARDS = ("stubble", "full", "mustache", "goatee")


def _r8_frames(states, faces):
    """Periodic cubic interpolation. Preserve the nose contact and both hinge centres."""
    out = []
    for points in states:
        rings = points[:192].reshape(2,16,6,3)
        def shift(k):
            return np.roll(rings, -k, axis=1)
        half = (9*(rings+shift(1))-shift(-1)-shift(2))/16
        rim = np.stack([rings,half],axis=2).reshape(-1,3)
        arms = points[212:].reshape(2,36,5,3).copy()
        # Seat the ear bend closer and taper the final return.
        for side,sign in enumerate((-1,1)):
            path = arms[side].mean(1)
            path[:,0] -= sign*np.interp(np.arange(36),[0,12,23,28,35],[0,.42,.32,.08,.08])
            for _ in range(2):
                path[1:24] = .6*path[1:24]+.2*(path[:23]+path[2:25])
            if side==1 and path[0,1]<1635:
                path[:,0] += np.interp(np.arange(36),[0,31,35],[0,0,.66])
            arms[side] = _tube(path,1.35).reshape(36,5,3)
        out.append(np.vstack([rim,points[192:212],arms.reshape(-1,3)]))
    triangles = []
    for start,count,sides,loop in [(0,32,6,True),(192,32,6,True),(384,4,5,False),
                                    (404,36,5,False),(584,36,5,False)]:
        block = []
        for i in range(count if loop else count-1):
            for j in range(sides):
                a,b = start+i*sides,start+(i+1)%count*sides
                k = (j+1)%sides
                block.extend([(a+j,a+k,b+k),(a+j,b+k,b+j)])
        a,b,c = out[0][list(block[0])]
        if np.dot(np.cross(b-a,c-a),a-out[0][start:start+sides].mean(0))<0:
            block = [t[::-1] for t in block]
        triangles.extend(block)
    assert len(triangles)<=1.5*len(faces)
    return np.array(out),np.array(triangles),np.tile([.25,.75],(len(out[0]),1))


def _r8_obj(path):
    """Read geometry only, splitting UV seams without loading any external material."""
    vertices, uv, corners, tris = [], [], {}, []
    for line in path.read_text(encoding="utf8").splitlines():
        fields = line.split()
        if not fields:
            continue
        if fields[0]=="v":
            vertices.append(list(map(float,fields[1:4])))
        elif fields[0]=="vt":
            u,v = map(float,fields[1:3])
            uv.append((u,1-v))
        elif fields[0]=="f":
            ids = []
            for token in fields[1:]:
                pair = tuple(int(k)-1 for k in token.split("/")[:2])
                ids.append(corners.setdefault(pair,len(corners)))
            tris.extend((ids[0],a,b) for a,b in zip(ids[1:],ids[2:]))
    vi,ti = np.array(list(corners)).T
    return np.array(vertices)[vi],np.array(tris),np.array(uv)[ti]


def _temple_maps():
    """One spare hair cell, projected in side view. Match the swept-back grain."""
    rng = np.random.default_rng(821)
    y,x = np.mgrid[:340,:340]
    z,h = x/2-50,95-y/2
    border = np.interp(z,[0,17,25,31,37,41,48,60,68,85,110],
                        [-78,-16,-26,-33,-37,-34,-14,4,11,17,19])
    # Flow down towards the ear at the tip and sweep back at the temple.
    across = x-.22*y-.0011*y*y
    def fibres(width,length):
        i,j = (across+400)/width,y/length
        a,b = i.astype(int),j.astype(int)
        noise = rng.random((b.max()+2,a.max()+2))
        return ((1-i+a)*noise[b,a]+(i-a)*noise[b,a+1])*(1-j+b)+(
                (1-i+a)*noise[b+1,a]+(i-a)*noise[b+1,a+1])*(j-b)
    grain = fibres(1.6,19)
    tuft = fibres(9,36)
    value = .44+.37*grain+.18*tuft
    fade = np.clip((h-border+7*grain+6*tuft-2)/13,0,1)
    alpha = np.clip(fade+.32*(grain-.5),0,1)
    maps = [np.dstack([value,value,value,alpha]),height_to_normal(value[::-1],1.8)[::-1],
            np.dstack([.83+.16*tuft,.78-.11*grain,x*0,x*0+1])]
    return [(m*255).astype(np.uint8) for m in maps]


def _temple_uv(xyz,tri,uv):
    """Split UVs along the temple without changing triangle positions or count."""
    x,y,z = (xyz[0]-[-4,1640,16]).T
    side = (abs(x)>38)&(y<85)&(y>-70)&(z>-30)&(z<110)
    selected = side[tri].all(1)&(y[tri].min(1)<25)&(z[tri].mean(1)>14)
    ids,indices = np.unique(tri[selected].ravel(),return_inverse=True)
    tri[selected] = indices.reshape(-1,3)+len(x)
    coords = np.column_stack([340+2*(z[ids]+50),680+2*(95-y[ids])])/1024
    used,remap = np.unique(tri.ravel(),return_inverse=True)
    return (np.concatenate([xyz,xyz[:,ids]],axis=1)[:,used],
            remap.reshape(tri.shape),np.vstack([uv,coords])[used])


def _beard_maps(stubble):
    """Separate lip and jaw grain. V increases down the encoded PNG."""
    rng = np.random.default_rng(812+int(stubble))
    maps = [np.zeros((512,512,4)) for _ in range(3)]
    for lip,start,end in ((True,0,128),(False,128,512)):
        y,x = np.mgrid[:end-start,:512]
        u = (x-256)/241
        t = (y-10)/(end-start-20)
        # Fine curved fibres, with slower variations in density across follicles.
        if lip:
            across = y-62*np.log1p(2.4*abs(u))+3*np.sin(x*.052)
            along = x
        else:
            across = x+u*y*.13+2*np.sin(y*.073+u*8)
            along = y
        def noise(a,b):
            xx,yy = across/a+200,along/b
            i,j = xx.astype(int),yy.astype(int)
            r = rng.random((j.max()+2,i.max()+2))
            f,g = xx-i,yy-j
            return ((1-f)*r[j,i]+f*r[j,i+1])*(1-g)+((1-f)*r[j+1,i]+f*r[j+1,i+1])*g
        grain = noise(1.35,17)
        tuft = noise(7,30)
        edge = np.minimum.reduce([(1-abs(u))*5,t*(4 if lip else 2.7),(1-t)*4])
        fade = np.clip(edge+.35*(tuft-.5),0,1)
        if stubble:
            # One short tapered hair per jittered cell, avoiding large clumps.
            a,b = (8,9) if lip else (6,9)
            grid = (y.max()//b+1,x.max()//a+1)
            shifted = (x+rng.integers(0,a,y.max()//b+1)[y//b])%512
            dx = shifted%a-a*.5-rng.uniform(-.28,.28,grid)[y//b,shifted//a]*a
            dy = y%b-b*.5-rng.uniform(-.18,.18,grid)[y//b,x//a]*b
            if lip:
                dx,dy = dy,dx
            dot = np.exp(-((dx+.23*dy)/1.6)**2-(dy/3.45)**2)
            alpha = fade**.43*((.225 if lip else .155)+dot*(1.39 if lip else 1.24))
            relief = dot*.36
            shade = .78+.22*grain
        else:
            alpha = fade**.54*(.17+.86*grain+.37*tuft)
            shade = .15+.80*grain+.37*tuft
            relief = grain*.66+tuft*.3
            if lip:
                # Broader, swept locks survive portrait downsampling. Break the
                # lower contour along the same fibres as the normal map.
                locks = noise(5,46)
                tips = np.clip(edge*.91+.84*(locks-.55)+.38*(grain-.5),0,1)
                part = .45+.55*np.clip(abs(u)*13+.4*t,0,1)
                alpha = tips**.78*part*(.14+.53*grain+.67*locks+.23*tuft)
                shade = .09+.47*grain+.64*locks+.13*tuft
                relief = .32*grain+.66*locks
        maps[0][start:end] = np.dstack([shade,shade,shade,np.clip(alpha,0,1)])
        maps[1][start:end] = height_to_normal(relief[::-1],2.1)[::-1]
        maps[2][start:end] = np.dstack([.84+.15*tuft,.81-.14*grain,x*0,x*0+1])
    return [np.clip(m*255,0,255).astype(np.uint8) for m in maps]


def _r8_atlas(doc,data,extra,assets,slot,additions):
    """Repack only cutout materials. UVs and each of the three PBR maps move together."""
    from subprocess import run
    mat = next(m for m in doc["materials"] if m["name"]==slot)
    pbr = mat["pbrMetallicRoughness"]
    hair = slot=="hair"
    size = 340 if hair else 256
    def origin(i):
        if not hair and i<2:
            return i*512,0
        if not hair:
            return (i-2)%4*256,512+(i-2)//4*256
        return i%3*size,i//3*size
    def map_uv(i,uv):
        uv = np.asarray(uv)
        scale = 512 if not hair and i<2 else size
        return (np.array(origin(i))+uv*scale)/1024
    cells = []
    for path in additions:
        raw = run(["magick",str(path),"-resize",f"{size}x{size}!","-depth","8","rgba:-"],
                  check=True,capture_output=True).stdout
        pixels = np.frombuffer(raw,np.uint8).reshape(size,size,4).astype(float)/255
        lum = pixels[:,:,:3] @ [.3,.59,.11]
        alpha = np.minimum(1,pixels[:,:,3]*(.91 if path.parent.name=="afro01" else (2.8 if hair else 1.85)))
        value = np.clip((lum/max(.08,lum[alpha>.25].mean()))**.68,.38,1.32)*.73
        if path.parent.name=="afro01":
            # Jittered ringlets on the existing hair cards.
            y,x = np.mgrid[:size,:size]
            a = x+2*np.sin(.31*y)+3*np.cos(.17*x+.13*y)
            b = y+3*np.sin(.25*x-.08*y)
            radius = np.hypot(a%15-7.5,b%13-6.5)
            curl = np.exp(-((radius-4.4)/1.6)**2)
            value = np.clip(value*(.78+.52*curl),.17,1)
        cells.append((np.dstack([value*1.02,value,value*.96,alpha]),
                      height_to_normal(value,2.2),np.dstack([.76+.24*value,0*value+.78,0*value])))
    side_maps = _temple_maps() if hair else []
    beard = [] if hair else [_beard_maps(True),_beard_maps(False)]
    for k,link in enumerate([pbr["baseColorTexture"],mat["normalTexture"],pbr["metallicRoughnessTexture"]]):
        im = doc["images"][doc["textures"][link["index"]]["source"]]
        view = doc["bufferViews"][im["bufferView"]]
        start = view["byteOffset"]
        fmt = "jpg:-" if k else "png:-"
        def magick(args,raw):
            return run(["magick",*args],input=raw,check=True,capture_output=True).stdout
        raw = magick([fmt,"-depth","8","rgba:-"],data[start:start+view["byteLength"]])
        old = np.frombuffer(raw,np.uint8).reshape(1024,1024,4)
        out = np.full_like(old,([163,160,155,255],[128,128,255,255],[230,210,0,255])[k])
        for i in range(4+len(cells)):
            x,y = origin(i)
            if i<4:
                tile = old[i//2*512:i//2*512+512,i%2*512:i%2*512+512]
                if not hair and i<2:
                    out[:512,x:x+512] = beard[i][k]
                    continue
                raw = magick(["-size","512x512","-depth","8","rgba:-","-resize",f"{size}x{size}","rgba:-"],tile.tobytes())
                tile = np.frombuffer(raw,np.uint8).reshape(size,size,4)
            else:
                tile = np.clip(cells[i-4][k]*255,0,255).astype(np.uint8)
            if hair and not k and i==2:
                # Preserve the strand pattern but keep a dense base over the scalp.
                tile = tile.copy()
                opaque = tile[:,:,3:4]/255
                tile[:,:,:3] = tile[:,:,:3]*opaque+174*(1-opaque)
                tile[:,:,3] = 176+.30*tile[:,:,3]
            if hair and not k and i==0:
                tile = tile.copy()
                tile[:,:,3] = 255
            out[y:y+size,x:x+size,:tile.shape[2]] = tile
        if hair:
            out[680:1020,340:680] = side_maps[k]
        payload = magick(["-size","1024x1024","-depth","8","rgba:-","-quality","95",fmt],out.tobytes())
        im["bufferView"] = len(doc["bufferViews"])
        doc["bufferViews"].append(dict(buffer=0,byteOffset=len(data)+len(extra),byteLength=len(payload)))
        extra.extend(payload)
        extra.extend(bytes(-len(extra)%4))
    return map_uv


def _r8_tree(vertices,faces):
    return BVHTree.FromPolygons(vertices.tolist(),faces.tolist(),all_triangles=True)


def _r8_pose_trees(source):
    """Bring evaluated R7 heads back into the rigid head-bone coordinate frame."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source.resolve()))
    rig = next(o for o in bpy.data.objects if o.type=="ARMATURE")
    obj = bpy.data.objects["acc_glasses__m"]
    bone = rig.pose.bones[obj.vertex_groups[obj.data.vertices[0].groups[0].group].name]
    result = {"m":[], "f":[]}
    for clip,fr in (("idle",0),("run",6),("swing",10)):
        track = next(t for t in rig.animation_data.nla_tracks if t.name==clip)
        rig.animation_data.action = track.strips[0].action
        bpy.context.scene.frame_set(fr)
        for g in "mf":
            obj = bpy.data.objects["body_head__"+g]
            for i in range(6):
                for j,k in enumerate(SHAPE_KEY_NAMES,1):
                    obj.data.shape_keys.key_blocks[k].value = float(j==i)
                bpy.context.view_layer.update()
                ev = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
                matrix = bone.bone.matrix_local @ bone.matrix.inverted() @ rig.matrix_world.inverted() @ ev.matrix_world
                coords = np.array([matrix@v.co for v in ev.data.vertices])*1000
                triangles = np.array([tuple(p.vertices) for p in ev.data.polygons if p.material_index==0])
                result[g].append((i,_r8_tree(coords[:,[0,2,1]]*[1,1,-1],triangles)))
    return result


def _r8_hair(g,style,xyz,tri,uv,skin,skin_tri,frame,poses):
    """Inflate from inside the skull, keeping the temples underneath the hair."""
    male = g=="m"
    centre = np.array([-4,1640,16] if male else [-4,1660,-10])
    if style=="afro":
        # Compress the crown and roll the front curls in towards the forehead.
        scale = 1 if male else 1.15
        x,y,z = (xyz[0]-centre).T
        original = xyz[0].copy()
        h = y/scale
        front = np.clip((z-50)/48,0,1)*np.clip((126-h)/48,0,1)
        dip = 25*np.exp(-(x/35)**2)+8+2.1*np.sin(x*.21)
        xyz[:,:,1] -= scale*(.34*np.maximum(h-60,0)+front*dip)
        xyz[:,:,2] -= front*(17+10*np.clip(abs(x)/75,0,1))
        xyz[:,:,0] += x*(.08*np.exp(-((h-68)/42)**2)-.12*np.clip((h-90)/65,0,1))
        # Tuck the flared ends towards the nape and soften the temple corners.
        xyz[:,:,0] -= x*.25*np.clip(-h/62,0,1)
        xyz[:,:,1] += 13*front*np.exp(-((abs(x)-72)/14)**2)
        xyz[:,:,1] += 19*np.clip(-h/60,0,1)
        xyz[:,:,1] -= 14*(x/105)**2*np.clip((h-60)/60,0,1)
        # Draw the loose tips behind the ears back into the silhouette.
        xyz[:,:,2] -= 25*np.clip((22-h)/55,0,1)*np.clip((z+48)/60,0,1)
        xyz[:,:,2] -= 9*front*np.clip((h-48)/35,0,1)
        xyz[:,:,2] += np.minimum(z,0)*.05
        # Round the outline across UV seams. Preserve small curl variations.
        _,weld = np.unique(xyz[0].round(3),axis=0,return_inverse=True)
        weld = weld.ravel()
        a = weld[tri].ravel()
        degree = np.bincount(a)
        # Keep the unaveraged curl tips at the forehead.
        smooth = (.065+.27*np.clip((h-76)/60,0,1))[:,None]
        for _ in range(3):
            sums = np.zeros((len(degree),3))
            np.add.at(sums,a,xyz[0, np.roll(tri,1,axis=1).ravel()])
            xyz += smooth*(sums[weld]/degree[weld,None]-xyz[0])
        # Retain the ear-level shell over the tips of the glasses.
        ox,oy,oz = (original-centre).T
        keep = np.clip((48-oy)/36,0,1)*np.clip((abs(ox)-42)/23,0,1)*np.clip((85-oz)/40,0,1)
        xyz += keep[:,None]*(original-xyz[0])
        xyz[:,:,1] -= 5*front*np.exp(-(x/30)**2)
        # Roll both front and side edges onto an ellipsoid. Ease in above
        # the temples and preserve the lower hairline and glasses clearance.
        crown = (xyz[0]-centre)/scale
        offset = crown-[0,34,-4]
        radius = np.linalg.norm(offset/[104,109,128],axis=1)
        blend = np.clip((crown[:,1]-44)/56,0,1)
        blend = blend**2*(3-2*blend)
        xyz += scale*offset*(blend*(1/np.maximum(radius,.1)-1))[:,None]
    if style=="short" and male:
        # Lift the side panels over the ear helix instead of covering the ear.
        x,y,z = (xyz[0]-centre).T
        lift = np.interp(z,[-50,-27,-13,10,22,38],[0,.3,1,1,.5,0])
        xyz[:,:,1] += np.clip((abs(x)-43)/17,0,1)*lift*np.maximum(0,12-y)*.94
        # Shorter, rounded sideburn below the hinge, curving back towards the ear.
        side = np.clip((abs(x)-43)/18,0,1)*np.clip((z-12)/22,0,1)
        xyz[:,:,1] += side*np.clip((-y-22)/42,0,1)*(13+.045*(z-39)**2)
        xyz[:,:,2] -= side*np.clip((36-y)/40,0,1)*np.clip((z-36)/24,0,1)*9
    if style=="short" and not male:
        # The asymmetric fringe crosses the front of the left rim.
        x,y,z = xyz[0].T
        fade = np.clip((z-30)/38,0,1)*np.clip((1740-y)/65,0,1)*np.clip((y-1510)/62,0,1)
        xyz[:,:,2] += fade*(20+.42*(90-z))
    # Leave an outer layer of hair over the ear bend, even in the close cuts.
    if style in ("buzz","crop","short") and (male or style!="short"):
        x,y,z = (xyz[0]-centre).T
        fade = np.clip((abs(x)-42)/23,0,1)*np.clip((65-abs(y))/38,0,1)*np.clip((75-abs(z))/40,0,1)
        xyz[:,:,0] += np.sign(x)*fade*(6 if style=="crop" else 4)
    # All six states share offsets, so intermediate shapes keep the same silhouette.
    v = xyz[0]
    active = np.where(v[:,1]>centre[1]-142)[0]
    direction = v-centre
    direction[:,1] *= np.where(direction[:,1]<0,.14,.74)
    if style=="long":
        direction[:,0] *= 1.5
    direction /= np.maximum(np.linalg.norm(direction,axis=1,keepdims=True),1e-6)
    tree = _r8_tree(skin[0],skin_tri)
    delta = np.zeros(len(v))
    for i in active:
        axis = Vector(direction[i])
        hit = tree.ray_cast(Vector(v[i])+axis*145,-axis,230)[0]
        if hit:
            delta[i] = max(0,(hit-Vector(v[i])).dot(axis)+2.6)
    xyz += delta[None,:,None]*direction
    # Push through the outer side of the wire, including triangles spanning a hinge.
    obstacles = [[_r8_tree(s,skin_tri),_r8_tree(f,frame[1])] for s,f in zip(skin,frame[0])]
    if style=="afro":
        # Check the wire with an extra margin, without changing the glasses.
        for barriers,f in zip(obstacles,frame[0]):
            padded = f.copy()
            arms = padded[404:].reshape(-1,5,3)
            arms += .42*(arms-arms.mean(1,keepdims=True))
            barriers.append(_r8_tree(padded,frame[1]))
    for i,tree in poses:
        obstacles[i].append(tree)
    _,weld = np.unique(v.round(4),axis=0,return_inverse=True)
    for _ in range(24):
        step = np.zeros(len(v))
        for state,barriers in zip(xyz,obstacles):
            tree = _r8_tree(state,tri)
            for barrier in barriers:
                hit = tree.overlap(barrier)
                if hit:
                    ids = np.unique(tri[[a for a,b in hit]])
                    ids = ids[v[ids,1]>centre[1]-160]
                    step[weld[ids]] = 1.25
        if not step.any():
            break
        xyz += step[weld][None,:,None]*direction
    return xyz,tri,uv


def _r8_beard(style,skin,tri):
    """Anchor a tapered upper lip and jaw patch to barycentric skin coordinates in mm."""
    tree = _r8_tree(skin[0],tri)
    points,uv,faces = [],[],[]
    stubble = style=="stubble"
    narrow = style=="goatee"
    def grid(cols,rows,lip):
        for row,t in enumerate(np.linspace(0,1,rows+1)):
            for col,u in enumerate(np.linspace(-1,1,cols+1)):
                w = abs(u)
                if lip:
                    x = u*(29-4*t)
                    y = 1546-11*w**2.7+t*(10+2*w-3*w**4)-2*math.exp(-w*12)
                    direction = Vector((0,0,1))
                    origin = Vector((x-4,y,200))
                else:
                    # Wrap under the chin, widening toward the sideburns.
                    theta = u*((.41+.06*t+.055*math.sin(t*math.pi)) if narrow else (.77+.32*t+.13*math.sin(t*math.pi)))
                    h = 1524+3*math.exp(-w*14)+np.interp(abs(theta),[0,.23,.34,.47,.7,1.35],[0,2,16,23,35,63])-w**10*(9 if narrow else 7)
                    angle = (-.535+.182*w**4)*(1-t)+t*(h-1538)/65
                    direction = Vector((math.sin(theta),math.sin(angle),math.cos(theta)*math.cos(angle))).normalized()
                    origin = Vector((-4,1538,16))+direction*180
                hit,n,idx,_ = tree.ray_cast(origin,-direction)
                if hit is None:
                    raise ValueError((style,u,t))
                abc = skin[:,tri[idx]]
                a,b,c = abc[0]
                s,r = np.linalg.lstsq(np.stack([b-a,c-a],axis=1),np.array(hit)-a,rcond=None)[0]
                base = abc[:,0]*(1-s-r)+abc[:,1]*s+abc[:,2]*r
                taper = min(1.,(1-w)*5,t*5,(1-t)*5)
                bulk = (4.7 if narrow else 6.2)*(1-w*w)**2
                ripple = .5*math.sin(37*u+t*3)+.26*math.cos(61*u)
                depth = 1.32 if stubble else 1.62+taper*((2.4 if lip else .8+bulk)+ripple)
                if style=="mustache":
                    depth += taper*(1.45*(1-w**2)+.6*math.cos(27*u+4*t))
                points.append(base+np.array(direction)*depth)
                uv.append([(256+241*u+(0 if stubble else 512))/1024,
                           ((118-108*t) if lip else (502-364*t))/1024])
                if col and row:
                    d = len(points)-1
                    faces.extend([(d-cols-2,d-cols-1,d),(d-cols-2,d,d-1)])
    grid(28,5,True)
    if style!="mustache":
        grid(40,15,False)
    xyz = np.array(points).transpose(1,0,2)
    faces = np.array(faces)
    # Correct chord sag on the chin and lip at all morph endpoints.
    for pos,surface in zip(xyz,skin):
        head = _r8_tree(surface,tri)
        for _ in range(12):
            hits = _r8_tree(pos,faces).overlap(head)
            if not hits:
                break
            for i in np.unique(faces[[a for a,b in hits]]):
                q,n,_,d = head.find_nearest(Vector(pos[i]))
                pos[i] += np.array(n)*.55
    return xyz,faces,np.array(uv)


def _round_eight(poses,doc, data, extra, assets, parts, vectors, read, write, unit):
    """Append skinned streams to R7. Never mutate a shared accessor or a body material."""
    from copy import deepcopy
    nodes = {n.get("name"):i for i,n in enumerate(doc["nodes"])}
    def states(p):
        base = vectors(p["attributes"]["POSITION"]).astype(float)*1000
        return np.array([base]+[base+vectors(t["POSITION"])*1000 for t in p["targets"]])
    def faces(p):
        return read(p["indices"]).astype(int).reshape(-1,3)
    def emit(name, template, xyz, triangles, uv, weights=None):
        idx = nodes[template]
        node = doc["nodes"][idx]
        mesh = deepcopy(doc["meshes"][node["mesh"]])
        if name!=template:
            parent = next(n for n in doc["nodes"] if idx in n.get("children",[]))
            parent["children"].append(len(doc["nodes"]))
            node = dict(node,name=name,mesh=len(doc["meshes"]))
            doc["nodes"].append(node)
            doc["meshes"].append(mesh)
        else:
            doc["meshes"][node["mesh"]] = mesh
        mesh["name"] = name
        p = mesh["primitives"][0]
        def bind(attr,key,value):
            acc = deepcopy(doc["accessors"][attr[key]])
            attr[key] = len(doc["accessors"])
            doc["accessors"].append(acc)
            write(attr[key],value)
        bind(p,"indices",triangles.ravel())
        attr = p["attributes"]
        if weights is None:
            weights = [np.tile(read(attr[k])[0],(len(uv),1)) for k in ("JOINTS_0","WEIGHTS_0")]
        for k,val in zip(("TEXCOORD_0","JOINTS_0","WEIGHTS_0"),[uv,*weights]):
            bind(attr,k,val)
        for i,(points,dst) in enumerate(zip(xyz,[attr]+p["targets"],strict=True)):
            a,b,c = points[triangles].transpose(1,0,2)
            sums = np.zeros_like(points)
            for col in triangles.T:
                np.add.at(sums,col,unit(np.cross(b-a,c-a)))
            if name=="hair_short__m":
                # UV islands share smooth normals at the sideburn.
                _,group = np.unique(points.round(5),axis=0,return_inverse=True)
                total = np.zeros_like(sums)
                np.add.at(total,group,sums)
                sums = total[group]
            normals = unit(sums)
            if not i:
                base_n = normals
            bind(dst,"POSITION",(points-xyz[0] if i else points)*.001)
            bind(dst,"NORMAL",normals-base_n if i else normals)
        log("R8",name,len(triangles))

    brow_sources = (2,6,9,12)
    brow_uv = _r8_atlas(doc,data,extra,assets,"brow",
                         [assets/("eyebrows/eyebrow%03d/eyebrow%03d.png"%(i,i)) for i in brow_sources])
    sources = ["short02","short03","afro01"]
    hair_uv = _r8_atlas(doc,data,extra,assets,"hair",
                        [next((assets/"hair"/s).glob("*diffuse.png")) for s in sources])
    for g in "mf":
        suffix = "__"+g
        name = "acc_glasses"+suffix
        frame = _r8_frames(states(parts[name]),faces(parts[name]))
        emit(name,name,*frame)
        skin = states(parts["body_head"+suffix])
        skin_tri = faces(parts["body_head"+suffix])
        for j,style in enumerate(R8_HAIR):
            name = "hair_"+style+suffix
            template = name if j<3 else "hair_short"+suffix
            p = parts[template]
            if j<3:
                xyz,tri = states(p),faces(p)
                raw = read(p["attributes"]["TEXCOORD_0"])
                cell = (2 if g=="m" else 3,0,1)[j]
                uv = hair_uv(cell,raw*2-[cell%2,cell//2])
            else:
                asset = sources[j-3]
                v,tri,raw = _r8_obj(assets/"hair"/asset/(asset+".obj"))
                uv = hair_uv(j+1,np.clip(raw,.006,.994))
                # Map each source bounding box onto the R7 crown, ears and forehead.
                lo,hi = [([-90,-78,-111],[87,143,111]),([-105,-91,-115],[91,135,117]),
                         ([-111,-69,-127],[111,183,135])][j-3]
                centre = [-4,1640,16] if g=="m" else [-4,1660,-10]
                base = (v-v.min(0))/np.ptp(v,axis=0)*(np.subtract(hi,lo))+lo
                base *= [1,1,1] if g=="m" else [1.01,1.15,.99]
                base += centre
                tree = _r8_tree(skin[0],skin_tri)
                near = [skin_tri[tree.find_nearest(Vector(q))[2]] for q in base]
                xyz = base+(skin-skin[0])[:,near].mean(2)
            xyz,tri,uv = _r8_hair(g,style,xyz,tri,uv,skin,skin_tri,frame,poses[g])
            if g=="m" and style=="short":
                xyz,tri,uv = _temple_uv(xyz,tri,uv)
            weights = [np.tile(read(parts["acc_glasses"+suffix]["attributes"][k])[0],(len(uv),1))
                       for k in ("JOINTS_0","WEIGHTS_0")]
            if style=="long":
                for k,w in zip(("JOINTS_0","WEIGHTS_0"),weights):
                    below = xyz[0,:,1]<1500
                    w[below] = read(p["attributes"][k])[below]
            emit(name,template,xyz,tri,uv,weights)
        name = "brow_base"+suffix
        p = parts[name]
        raw = (read(p["attributes"]["TEXCOORD_0"])-[0 if g=="m" else .5,.5]-5.5/1024)/(.5-11/1024)
        def brow_mesh(num):
            asset = "eyebrow%03d"%num
            return _r8_obj(assets/"eyebrows"/asset/(asset+".obj"))
        source = brow_mesh(1 if g=="m" else 10)[2]
        dist = np.linalg.norm(raw[:,None]-source,axis=2)
        assert dist.min(1).max()<.001
        order = dist.argmin(1)
        for j,style in reversed(list(enumerate(R8_BROWS))):
            xyz = states(p)
            uv = raw
            if j:
                coords,_,src = brow_mesh(brow_sources[j-1])
                uv = src[order]
                # Preserve the source arch relative to the existing brow bone.
                h = coords[order,1]
                xyz[:,:,1] += (h-h.mean())*65-(xyz[0,:,1]-xyz[0,:,1].mean())*.52
            xyz[:,:,1] += 10 if g=="m" else 9
            for pts,surface in zip(xyz,skin):
                tree = _r8_tree(surface,skin_tri)
                for pt in pts:
                    hit,n,_,_ = tree.ray_cast(Vector((pt[0],pt[1],200)),Vector((0,0,-1)))
                    pt[2] = hit.z+1.15/max(.4,n.z)
                for _ in range(24):
                    hits = _r8_tree(pts,faces(p)).overlap(tree)
                    if not hits:
                        break
                    pts[np.unique(faces(p)[[a for a,b in hits]]),2] += .35
                pts[:,2] += .16
            cell = (2 if g=="m" else 3) if not j else 3+j
            emit("brow_"+style+suffix,name,xyz,faces(p),brow_uv(cell,uv*.978+.011))
        if g=="m":
            for style in ("mustache","goatee","full","stubble"):
                template = "beard_stubble__m" if style=="stubble" else "beard_full__m"
                emit("beard_"+style+"__m",template,*_r8_beard(style,skin,skin_tri))




def _stabilize_body_faces(chunks):
    """Project locally inverted triangles back toward their basis orientation.

    Work on welded positions so UV seams and split cover regions cannot open.
    The gradient of signed area moves the shortest altitude most, which keeps
    corrections local even on narrow cuffs and lapels.
    """
    points = np.concatenate([p for p, _, _ in chunks])
    starts = np.cumsum([0]+[len(p) for p, _, _ in chunks])
    faces = np.concatenate([f.astype(int)+start for start, (_,f,_) in zip(starts,chunks)])
    xyz, first, inv = np.unique(points, axis=0, return_index=True, return_inverse=True)
    inv = inv.ravel()
    tri = inv[faces]
    delta = np.concatenate([d for _,_,d in chunks])[first]
    a,b,c = xyz[tri].transpose(1,0,2)
    ref = np.cross(b-a,c-a).astype(float)
    area = np.linalg.norm(ref,axis=1)
    ref /= np.maximum(area[:,None],1e-16)
    for offsets in delta.transpose(1,0,2):
        for _ in range(40):
            a,b,c = (xyz+offsets)[tri].transpose(1,0,2)
            deficit = .16*area - np.sum(ref*np.cross(b-a,c-a),axis=1)
            bad = np.flatnonzero(deficit > .0001*area)
            if not len(bad):
                break
            for i in bad:
                grad = np.cross([b[i]-c[i],c[i]-a[i],a[i]-b[i]],ref[i])
                offsets[tri[i]] += grad * (deficit[i]/max(np.sum(grad*grad),1e-20))
        else:
            raise ValueError("Body surface correction did not converge")
    for start,(_,_,d) in zip(starts,chunks):
        d[:] = delta[inv[start:start+len(d)]]


def _round_nine(doc, arrays, read, write, unit):
    """Transfer world-space endpoints to glTF streams. Keep existing accessors intact."""
    def append(values, position):
        index = len(doc["accessors"])
        acc = dict(componentType=5126, type="VEC3")
        if position:
            acc["min"] = []
        doc["accessors"].append(acc)
        write(index, values)
        return index

    def normals(points, faces):
        a, b, c = points[faces].transpose(1, 0, 2)
        summed = np.zeros_like(points)
        for col in faces.T:
            np.add.at(summed, col, np.cross(b-a, c-a))
        return unit(summed)

    def gltf(a):
        return a[:, [0, 2, 1]] * [1, 1, -1]

    cache = {}
    if any(not m["name"].endswith(("__m","__f")) for m in doc["meshes"]):
        raise ValueError("Expected gender-specific modular meshes")
    for g in "mf":
        ref = gltf(arrays[g+"_neutral"])
        field = np.stack([gltf(arrays[g+"_"+k]) for k in BODY_ENDPOINTS], axis=1)
        if not np.isfinite(field).all() or not np.isfinite(ref).all():
            raise ValueError("Nonfinite body samples")
        x, y, z = ref.T
        tree = _body_tree(ref)
        head = next(m for m in doc["meshes"] if m["name"]=="body_head__"+g)
        sample = read(head["primitives"][0]["attributes"]["POSITION"])
        median = np.median(_distance_mm(tree,sample))
        if not np.isfinite(median) or median > 1:
            raise ValueError(f"{g}: head and reference mismatch ({median} mm)")
        # Partition the T-pose. Opposite thighs must never attract inseam points.
        regions = {}
        for side in (-1, 1):
            for region, mask in (("leg", y < 1.06), ("arm", (y > 1.21) & (abs(x) > .155))):
                ids = np.flatnonzero(mask & (x*side >= 0))
                regions[region,side] = (_body_tree(ref[ids]), ids)
        ids = np.flatnonzero((abs(x) < .195) & (y > .75) & (y < 1.49))
        regions["trunk",0] = (_body_tree(ref[ids]), ids)
        anchor = field[(y > 1.55) & (abs(x) < .025) & (z > .055)].mean(0)
        # Fixed rig: limit vertical drift of scalp vs. head-weighted cards.
        anchor[:,1] = np.clip(anchor[:,1],-.001,.001)
        if not np.isfinite(anchor).all():
            raise ValueError("Missing bridge anchors: "+g)
        log("Head anchor mm", g, (anchor*1000).round(3))
        pending = defaultdict(list)
        for mesh in doc["meshes"]:
            name = mesh["name"]
            if not name.endswith("__"+g):
                continue
            names = mesh.setdefault("extras", {}).setdefault("targetNames", [])
            if names not in ([], list(SHAPE_KEY_NAMES)):
                raise ValueError("Unexpected input keys: "+name)
            names.extend(BODY_ENDPOINTS)
            mesh.setdefault("weights", []).extend([0.0]*3)
            for prim in mesh["primitives"]:
                targets = prim.setdefault("targets", [])
                attr = prim["attributes"]
                token = (attr["POSITION"], prim["indices"])
                if token in cache:  # aged and regular head share every stream
                    cache[token].append(targets)
                    continue
                points = read(attr["POSITION"])
                faces = read(prim["indices"]).reshape(-1, 3)
                cloth = name.startswith(("top_", "bottom_", "shoes_"))
                delta = np.empty((len(points), 3, 3))
                for i, (px, py, pz) in enumerate(points):
                    local, subset = tree, None
                    if cloth:
                        side = 1 if px >= 0 else -1
                        if not name.startswith("top_"):
                            if py < .86:
                                local, subset = regions["leg",side]
                        elif abs(px) > .18 and py > 1.20:
                            local, subset = regions["arm",side]
                        else:
                            local, subset = regions["trunk",0]
                    near = local.find_n(points[i], 4)
                    idx = [j for _, j, d in near]
                    if subset is not None:
                        idx = subset[idx]
                    if near[0][2] < .0002:
                        delta[i] = field[idx[0]]
                    else:
                        weights = [1/max(d, .0001)**2 for _, j, d in near]
                        delta[i] = np.average(field[idx], axis=0, weights=weights)
                if cloth:
                    # Smooth the offsets across shared UV seams, never the garment itself.
                    unique, inv = np.unique(points, axis=0, return_inverse=True)
                    inv = inv.ravel()
                    a, b, c = inv[faces].T
                    u = np.concatenate([a,b,c])
                    degree = np.maximum(1,np.bincount(u,minlength=len(unique)))[:,None,None]
                    for _ in range(3):
                        avg = np.zeros((len(unique),3,3))
                        np.add.at(avg, u, delta[faces[:,[1,2,0]].T.ravel()])
                        delta = .5*(delta + (avg/degree)[inv])
                # Broad volume corrections continue across the skin/cloth boundary.
                # Keep the pinned collar, inner arms and the boot cuff out of the falloff.
                px, py, pz = points.T
                if cloth or name.startswith("body_"):
                    trunk = np.clip((.24-abs(px))/.07,0,1)
                    waist = trunk*np.exp(-((py-1.095)/.19)**2)
                    front = np.clip((pz+.025)/.115,0,1)
                    delta[:,1,0] += waist*px*.16
                    belly = .034 if g=="m" else .019
                    delta[:,1,2] += waist*(belly*front+.06*pz)
                    delta[:,0,0] -= waist*px*.055
                    delta[:,0,2] -= waist*front*.011
                    chest = trunk*np.exp(-((py-1.308)/.107)**2)
                    delta[:,2,2] += .009*front*chest
                    shoulder = np.exp(-((abs(px)-.205)/.135)**2-((py-1.44)/.12)**2)
                    delta[:,2,0] += np.sign(px)*shoulder*.023
                    delta[:,2,1] += shoulder*.006
                    delta[:,2,2] += shoulder*(pz+.065)*.12
                # Blend to a single rigid bridge translation over the neck. Preserve
                # contact clearances at temples, straps, lashes and beard roots.
                px, py, pz = points.T
                blend = np.clip((py-1.325)/.085, 0, 1)*np.clip((.245-abs(px))/.10, 0, 1)
                if name.startswith(("hair_", "brow_", "beard_", "acc_")):
                    blend[:] = 1
                delta += (anchor-delta)*blend[:,None,None]
                if cloth or name.startswith("body_"):
                    # Carry the outer shoulder through the neck transition.
                    outer = shoulder*np.clip((abs(px)-.09)/.115,0,1)*blend
                    delta[:,2,0] += np.sign(px)*outer*.023
                    delta[:,2,1] += outer*.006
                    # The hit pose folds the male forearm across the outer chest.
                    # Keep fullness at the sternum, taper toward the arm contact.
                    if g=="m":
                        lateral = np.clip((abs(px)-.055)/.045,0,1)*np.clip((.235-abs(px))/.065,0,1)
                        chest_contact = lateral*np.clip((.149-abs(py-1.36))/.075,0,1)*np.clip((pz-.025)/.052,0,1)
                        delta *= (1-chest_contact[:,None,None])
                    # Bind both layers to the same smooth field at the waistband.
                    # Preserve the cut of the original ankle cuffs and inseams.
                    belt = np.clip((.19-abs(py-.956))/.105,0,1)
                    belt_field = np.zeros_like(delta)
                    belt_field[:,0,0] = -.086*px
                    belt_field[:,0,2] = -.075*pz
                    belt_field[:,1,0] = .155*px
                    belt_field[:,1,2] = .155*pz+.009
                    belt_field[:,2,0] = -.022*px
                    belt_field[:,2,2] = .025*pz
                    delta += (belt_field-delta)*belt[:,None,None]
                    cuff = np.clip((.194-abs(py-.22))/.092,0,1)
                    delta *= (1-.96*cuff[:,None,None])
                    # Fixed elbows and wrists shear against the tee and jacket
                    # during hit/crawl. Fade to the original cut beyond the biceps.
                    sleeve = np.clip((abs(px)-.288)/.10,0,1)
                    knee = np.clip((.148-abs(py-.556))/.087,0,1)
                    delta *= (1-np.maximum(sleeve,.96*knee)[:,None,None])
                    # Change girth around the T-pose limb axes without translating
                    # the fixed joints. Use the same field on bare skin and sleeves.
                    arm = np.clip((py-1.29)/.10,0,1)*np.clip((abs(px)-.185)/.105,0,1)
                    upper = arm*np.exp(-((abs(px)-.35)/.105)**2)
                    lower = arm*np.exp(-((abs(px)-.535)/.09)**2)
                    thigh = np.exp(-((py-.707)/.117)**2)
                    calf = np.exp(-((py-.421)/.084)**2)
                    for k, biceps, forearm, quad, shin in (
                            (0,-.17,-.14,-.135,-.13), (2,.19,.075,.095,.065)):
                        radius = biceps*upper + forearm*lower
                        if k == 2:
                            # Keep the inner elbow clear of the chest in hit and swing.
                            inside = np.clip((1.485-py)/.045,0,1)
                            radius *= 1 - inside*np.exp(-((abs(px)-.435)/.125)**2)
                        delta[:,k,1] += radius*(py-1.477)
                        delta[:,k,2] += radius*(pz+.070)
                        delta[:,k,0] += np.sign(px)*(quad*thigh*(abs(px)-.094)
                                                     + shin*calf*(abs(px)-.112))
                        delta[:,k,2] += quad*thigh*(pz-.013) + shin*calf*(pz+.038)
                    # Carry the waistband over the hip flexion crease where the
                    # raised thigh meets the jacket and tee in crouch_walk.
                    if g=="f":
                        fold = np.clip((py-.70)/.085,0,1)*np.clip((.92-py)/.06,0,1)
                        delta[:,2] += (belt_field[:,2]-delta[:,2])*fold[:,None]
                # Ease the paired inner hems to zero around the narrow crotch.
                crotch = np.clip((.114-abs(px))/.075,0,1)*np.clip((.15-abs(py-.816))/.10,0,1)
                delta *= (1-crotch[:,None,None])
                # Local cheek fullness below the frames, fading before the mask strap.
                if name.startswith(("body_head","beard_")):
                    cheek = np.exp(-((py-(1.578 if g=="m" else 1.594))/.024)**2
                                   -((abs(px)-.057)/.019)**2 - ((pz-.058)/.034)**2)
                    delta[:,1,0] += np.sign(px)*cheek*.00035
                    delta[:,0,0] -= np.sign(px)*cheek*.001
                cache[token] = [targets]
                group = "skin" if name.startswith("body_") else name
                pending[group].append((points,faces,delta,token))
        for chunks in pending.values():
            _stabilize_body_faces([(p,f,d) for p,f,d,_ in chunks])
            for points, faces, delta, token in chunks:
                base_n = normals(points, faces)
                added = []
                for offsets in delta.transpose(1,0,2):
                    dn = normals(points+offsets,faces)-base_n
                    if np.ptp(offsets,axis=0).max()<1e-8:
                        dn.fill(0)
                    added.append(dict(POSITION=append(offsets, True), NORMAL=append(dn, False)))
                for targets in cache[token]:
                    targets.extend(added)


def refine_people(source, output, round_four=False, measure=False, round_five=False, round_seven=False, assets_r8=None, body_deltas=None):
    """Edit exported vertex streams without rebaking the skeleton, UVs or clips.

    Only the original MPFB morph support is changed. Sparse zero entries, including
    the collar mask, remain zero. Recompute normal changes from the deformed faces.
    """
    doc, _ = parse_glb_json(source)
    raw = source.read_bytes()
    data = bytearray(raw[28 + struct.unpack_from("<I", raw, 12)[0]:])
    types = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}

    def stream(entry, component, count):
        view = doc["bufferViews"][entry["bufferView"]]
        assert "byteStride" not in view
        offset = view.get("byteOffset", 0) + entry.get("byteOffset", 0)
        return np.frombuffer(data, types[component], count, offset)

    def vectors(index, replacement=None):
        acc = doc["accessors"][index]
        assert acc["type"] == "VEC3" and acc["componentType"] == 5126
        result = np.zeros((acc["count"], 3), np.float32)
        sparse = acc.get("sparse")
        if sparse:
            assert "bufferView" not in acc
            ids = sparse["indices"]
            rows = stream(ids, ids["componentType"], sparse["count"])
            values = stream(sparse["values"], 5126, 3 * sparse["count"])
        elif "bufferView" in acc:
            rows = slice(None)
            values = stream(acc, 5126, result.size)
        else:
            return result
        if replacement is not None:
            values[:] = replacement[rows].ravel()
        result[rows] = values.reshape(-1, 3)
        if replacement is not None and "min" in acc:
            acc.update(min=result.min(axis=0).tolist(), max=result.max(axis=0).tolist())
        return result

    def unit(v):
        return v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-10)

    extra = bytearray()

    def replace_target(index, values):
        # A refitted mask can move vertices outside the old sparse index set.
        acc = doc["accessors"][index]
        if "sparse" not in acc and "bufferView" in acc:
            vectors(index, values)
            return
        payload = values.astype("<f4").tobytes()
        acc.pop("sparse", None)
        acc["bufferView"] = len(doc["bufferViews"])
        doc["bufferViews"].append(dict(buffer=0, byteOffset=len(data)+len(extra), byteLength=len(payload)))
        extra.extend(payload)
        if "min" in acc:
            acc.update(min=values.min(axis=0).tolist(), max=values.max(axis=0).tolist())

    if round_four or round_five or round_seven or measure or assets_r8 or body_deltas:
        widths = dict(SCALAR=1, VEC2=2, VEC3=3, VEC4=4)

        def read(index):
            acc = doc["accessors"][index]
            width = widths[acc["type"]]
            return stream(acc, acc["componentType"], acc["count"]*width).reshape(-1, width)

        def write(index, values):
            acc = doc["accessors"][index]
            payload = values.astype(types[acc["componentType"]]).tobytes()
            acc.pop("sparse", None)
            acc.pop("byteOffset", None)
            acc.update(bufferView=len(doc["bufferViews"]), count=len(values))
            doc["bufferViews"].append(dict(buffer=0, byteOffset=len(data)+len(extra), byteLength=len(payload)))
            extra.extend(payload)
            extra.extend(bytes(-len(extra)%4))
            if "min" in acc:
                array = values.reshape(len(values), -1).astype(types[acc["componentType"]])
                acc.update(min=array.min(axis=0).tolist(), max=array.max(axis=0).tolist())

        parts = {n["name"]: doc["meshes"][n["mesh"]]["primitives"][0] for n in doc["nodes"] if "mesh" in n}
        if body_deltas:
            with np.load(body_deltas, allow_pickle=False) as source_arrays:
                _round_nine(doc, source_arrays, read, write, unit)
            _write_people(output, doc, data + extra)
            return
        if assets_r8:
            _round_eight(_r8_pose_trees(source),doc,data,extra,assets_r8,parts,vectors,read,write,unit)
            _write_people(output,doc,data+extra)
            from subprocess import run
            run(["node",str(ROOT/"tools/glb_reencode_jpeg.mjs"),str(output)],check=True)
            # Input JPEG streams already passed through the compatibility pass.
            _write_people(output,doc,data+extra)
            return
        if round_seven:
            _frame_fit(parts,vectors,read,unit)
            from subprocess import run
            _write_people(output,doc,data)
            # Run the export compatibility pass, then retain all R6 JPEG bytes.
            run(["node",str(ROOT/"tools/glb_reencode_jpeg.mjs"),str(output)],check=True)
            _write_people(output,doc,data)
            return
        if measure:
            eyes = {n["name"][-1]:doc["meshes"][n["mesh"]]["primitives"][1]
                    for n in doc["nodes"] if n.get("name","").startswith("body_head__")}
            _frame_check(parts,vectors,read,eyes)
            return measure_fit(parts, vectors, read)
        if round_five:
            _round_five(parts, vectors, read, write, unit)
            _aged_heads(doc, data, extra)
        if round_four:
            for gender in ("m","f"):
                assert len(vectors(parts["acc_mask__"+gender]["attributes"]["POSITION"])) == 283
                assert len(vectors(parts["acc_glasses__"+gender]["attributes"]["POSITION"])) == 272
                head = next(n for n in doc["nodes"] if n.get("name") == "body_head__"+gender)
                assert doc["meshes"][head["mesh"]]["extras"]["targetNames"] == [
                    "face_round", "face_long", "face_square", "age_middle", "age_old"]
            _round_four(parts, vectors, read, write, unit)

    fitted_parts = ("acc_mask__", "brow_")
    for node in sorted([] if round_four or round_five else doc["nodes"], key=lambda n: n.get("name", "").startswith(fitted_parts)):
        name = node.get("name", "")
        if "mesh" not in node or not name.startswith(("top_tee__", "body_head__", "beard_", "brow_", "acc_", "hair_")):
            continue
        male = name.endswith("__m")
        mesh = doc["meshes"][node["mesh"]]
        prim = mesh["primitives"][0]  # Leave the separate eye surface unchanged.
        attr = prim["attributes"]
        pos = vectors(attr["POSITION"])
        normal = vectors(attr["NORMAL"])
        idx = doc["accessors"][prim["indices"]]
        faces = stream(idx, idx["componentType"], idx["count"]).reshape(-1, 3)

        def normals(coords):
            a, b, c = coords[faces].transpose(1, 0, 2)
            cross = np.cross(b-a, c-a)
            sums = np.zeros_like(coords)
            for col in faces.T:
                np.add.at(sums, col, cross)
            return unit(sums)

        if name.startswith("top_tee__"):
            # The forearm cover group includes two small patches by the back neckline.
            center = (-65, 1504, -31) if male else (54, 1484, -42)
            direction = (-.58, .68, .44) if male else (.90, .35, .26)
            weight = np.exp(-np.sum((pos * 1000 - center)**2, axis=1) / 24**2)
            shifted = pos + weight[:, None] * np.array(direction) * (.009 if male else .0045)
            vectors(attr["POSITION"], shifted)
            vectors(attr["NORMAL"], unit(normal + normals(shifted) - normals(pos)))
            continue

        if name.startswith("acc_glasses__"):
            # The long straight temple segment ends behind the ear. Move the
            # entire curved tip together, leaving the front and bridge rigid.
            adjusted = pos.copy()
            adjusted[pos[:, 2] < 0, 2] += .060 if male else .040
            vectors(attr["POSITION"], adjusted)
            vectors(attr["NORMAL"], unit(normal + normals(adjusted) - normals(pos)))
            continue

        if name.startswith(fitted_parts):
            head = next(n for n in doc["nodes"] if n.get("name") == "body_head__" + name[-1])
            skin = doc["meshes"][head["mesh"]]["primitives"][0]
            base = vectors(skin["attributes"]["POSITION"])
            indices = doc["accessors"][skin["indices"]]
            tris = stream(indices, indices["componentType"], indices["count"]).reshape(-1, 3)
            def fit(points, surface):
                if name.startswith("brow_"):
                    return _fit_brow(points, surface, tris)
                return _fit_mask(points, surface, tris, male)

            fitted = fit(pos, base)
            vectors(attr["POSITION"], fitted)
            fitted_normals = normals(fitted)
            vectors(attr["NORMAL"], fitted_normals)
            for src, dst in zip(skin["targets"], prim["targets"], strict=True):
                points = pos + vectors(dst["POSITION"]) if name.startswith("brow_") else pos
                shaped = fit(points, base + vectors(src["POSITION"]))
                replace_target(dst["POSITION"], shaped - fitted)
                replace_target(dst["NORMAL"], normals(shaped) - fitted_normals)
            continue

        if name.startswith("beard_full"):
            # Smooth the coarse triangle outline along its own boundary only.
            edges = np.sort(np.vstack([faces[:, [i, (i+1)%3]] for i in range(3)]), axis=1)
            unique, counts = np.unique(edges, axis=0, return_counts=True)
            neighbors = defaultdict(list)
            for a, b in unique[counts == 1]:
                neighbors[a].append(b)
                neighbors[b].append(a)
            rim = [i for i, pair in neighbors.items() if len(pair) == 2]
            pairs = np.array([neighbors[i] for i in rim])

            def ease_boundary(points):
                eased = points.copy()
                for _ in range(3):
                    eased[rim] = .55 * eased[rim] + .45 * eased[pairs].mean(axis=1)
                # Allow for curvature along the jaw where a chord cuts inside.
                eased[rim] += normal[rim] * .0015
                return eased

            fitted = ease_boundary(pos)
            fitted_normals = normals(fitted)
            vectors(attr["POSITION"], fitted)
            vectors(attr["NORMAL"], fitted_normals)
            for key, target in zip(mesh["extras"]["targetNames"], prim["targets"], strict=True):
                delta = vectors(target["POSITION"])
                strength = {"age_middle": .55, "age_old": 1.0}.get(key, 0)
                shaped = ease_boundary(pos + delta + _age_relief(pos, male) * strength * np.any(delta, axis=1)[:, None])
                replace_target(target["POSITION"], shaped - fitted)
                replace_target(target["NORMAL"], normals(shaped) - fitted_normals)
            continue

        relief = _age_relief(pos, male)
        if name.startswith("hair_"):
            # Preserve the silhouette of the hairline as the temples recede.
            relief *= .15
            side = np.clip((np.abs(pos[:, 0]) - .045) / .015, 0, 1)
            relief[:, 0] += .003 * np.sign(pos[:, 0]) * side * np.exp(-((pos[:, 1]-1.615)/.045)**2)
        for key, amount in (("age_middle", .55), ("age_old", 1.0)):
            target = prim["targets"][mesh["extras"]["targetNames"].index(key)]
            delta = vectors(target["POSITION"])
            active = np.any(delta != 0, axis=1)
            updated = vectors(target["POSITION"], delta + relief * amount * active[:, None])
            if "NORMAL" in target:
                dn = vectors(target["NORMAL"])
                change = normals(pos + updated) - normals(pos + delta)
                vectors(target["NORMAL"], unit(normal + dn + change) - normal)
            log(name, key, "max mm", np.linalg.norm(updated, axis=1).max())

    _write_people(output, doc, data + extra)


def _round_six(source, output):
    """Replace only the three final JPEGs. Preserve other images across lossy re-encoding."""
    from subprocess import run
    doc, _ = parse_glb_json(source)
    raw = source.read_bytes()
    data = raw[28+struct.unpack_from("<I", raw, 12)[0]:]
    skin = next(m for m in doc["materials"] if m["name"]=="skin")
    views = doc["bufferViews"][-3:]
    prefix = data[:views[0]["byteOffset"]]

    def pack(images):
        buf = bytearray(prefix)
        for view, jpeg in zip(views, images, strict=True):
            view.update(byteOffset=len(buf), byteLength=len(jpeg))
            buf.extend(jpeg)
            buf.extend(bytes(-len(buf)%4))
        _write_people(output, doc, buf)

    for i, role in enumerate(("albedo","normal","orm")):
        image = doc["images"][i-3]
        if image["name"] != "skin_aged_"+role or image["bufferView"] != len(doc["bufferViews"])-3+i:
            raise ValueError("Expected round 5 aged texture layout")
    pack(jpeg for _, _, _, jpeg in _aged_jpegs(doc, data, skin))
    run(["node", str(ROOT/"tools/glb_reencode_jpeg.mjs"), str(output)], check=True)
    encoded, _ = parse_glb_json(output)
    raw = output.read_bytes()
    offset = 28+struct.unpack_from("<I", raw, 12)[0]
    pack(raw[offset+v["byteOffset"]:offset+v["byteOffset"]+v["byteLength"]]
         for v in encoded["bufferViews"][-3:])


def _write_people(output, doc, data):
    doc["buffers"][0]["byteLength"] = len(data)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    output.write_bytes(struct.pack("<4sIII4s", b"glTF", 2, 28+len(header)+len(data), len(header), b"JSON")
                       + header + struct.pack("<I4s", len(data), b"BIN\0") + data)


def parse_glb_json(path):
    raw = path.read_bytes()
    if raw[:4] != b"glTF":
        raise RuntimeError(f"{path} is not a GLB")
    json_len = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20:20 + json_len].decode("utf-8")), len(raw)


def load_cover_table(cover_json_path=DEFAULT_COVER_JSON):
    data = json.loads(Path(cover_json_path).read_text(encoding="utf-8"))
    return data


def _visible_body_meshes(gender, all_body_meshes, top, bottom, shoes, covers):
    """Return sorted list of body_<region>__<g> mesh names NOT hidden by (top, bottom, shoes)."""
    hidden = set()
    for gname in (f"top_{top}__{gender}", f"bottom_{bottom}__{gender}", f"shoes_{shoes}__{gender}"):
        hidden.update(covers.get(gname, []))
    return sorted(m for m in all_body_meshes if m not in hidden)


BODY_CASES = {"base": {}, **{k+str(v): {k:v} for k in BODY_ENDPOINTS for v in (.5, 1)},
              "mix": {"body_heavy":.5, "body_muscle":.5}}


def _body_contacts(meshes, deps, g, summary):
    """Measure intersecting patches in millimetres. Keep intentional layering separate."""
    surfaces = {}
    for name, obj in meshes.items():
        if not name.endswith("__"+g) or not name.startswith(
                ("top_", "bottom_", "shoes_", "body_forearm", "body_shin")):
            continue
        ev = obj.evaluated_get(deps)
        pts = [ev.matrix_world @ v.co * 1000 for v in ev.data.vertices]
        faces = np.array([tuple(f.vertices) for f in ev.data.polygons])
        def surface(label, fs):
            if len(fs):
                surfaces[label] = (BVHTree.FromPolygons(pts, fs, all_triangles=True), pts, fs)
        n = name[:-3]
        surface(n, faces)
        if n.startswith(("top_", "bottom_", "body_forearm", "body_shin")):
            # Classify before posing, with a margin at connected seams.
            x,y,z = np.array([tuple(v.co) for v in obj.data.vertices])[faces].mean(1).T
            if n.startswith(("top_", "body_forearm")):
                surface(n+"_arms", faces[abs(x) > .219])
                surface(n+"_core", faces[abs(x) < .162])
            else:
                leg = (z < .845)&(z > .43)
                surface(n+"_left", faces[(x > .008)&leg])
                surface(n+"_right", faces[(x < -.008)&leg])

    def pair(a,b,label):
        if a not in surfaces or b not in surfaces:
            return
        first, second = surfaces[a], surfaces[b]
        hits = first[0].overlap(second[0])
        # A common edge or vertex of the same mesh is not a self-intersection.
        if first[1] is second[1]:
            hits = [(i,j) for i,j in hits if set(first[2][i]).isdisjoint(second[2][j])]
        depth = 0
        if hits:
            for src, dst, ids in ((first,second,0),(second,first,1)):
                for i in np.unique(src[2][np.array(hits)[:,ids]]):
                    p = src[1][i]
                    q, n, _, _ = dst[0].find_nearest(p)
                    depth = max(depth, (q-p).dot(n))

        row = summary.setdefault(label, [0,0,0])
        row[0] += 1
        row[1] += bool(hits)
        row[2] = max(row[2],round(depth,3))

    for top in ("top_jacket","top_tee","top_hoodie"):
        pair(top+"_arms",top+"_core","arm")
        if top=="top_tee":
            pair("body_forearm_arms",top+"_core","arm")
        for bot in ("bottom_shorts","bottom_pants"):
            pair(top,bot,"waist")
    pair("body_shin_left","body_shin_right","thigh")
    for bot in ("bottom_shorts","bottom_pants"):
        pair(bot+"_left",bot+"_right","thigh")
        for shoe in ("shoes_boots","shoes_sneakers"):
            pair(bot,shoe,"ankle")


def run_penetration_check(glb_path, cover_data, pose_frames=(("idle", 0), ("run", 6), ("swing", 10)),
                          threshold_m=0.001, fps=None):
    """Check every (gender, top, bottom, shoes, pose_frame) combination for non-hidden body vertices
    protruding > threshold_m (1mm) outside any worn garment surface.

    Uses inward ray-casting along -vertex_normal against the evaluated posed garments: a body vertex
    genuinely poking OUT of a garment by >1mm has a same-oriented garment triangle behind it along -n
    at distance d in (threshold_m, 0.022m).
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if fps is not None:
        bpy.context.scene.render.fps = fps
    bpy.ops.import_scene.gltf(filepath=str(glb_path))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    meshes = {o.name: o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Icosphere")}
    covers = cover_data["covers"]

    body_by_g = {
        "m": sorted(n for n in meshes if n.startswith("body_") and n.endswith("__m")),
        "f": sorted(n for n in meshes if n.startswith("body_") and n.endswith("__f")),
    }
    tops = ("jacket", "tee", "hoodie")
    bottoms = ("pants", "shorts")
    shoes_list = ("sneakers", "boots")

    # Pre-evaluate every posed mesh once per (clip, frame) so checking all 24 combos per frame is super fast!
    eval_cache = {}
    head_keys = meshes["body_head__m"].data.shape_keys
    cases = BODY_CASES if head_keys and "body_thin" in head_keys.key_blocks else {"base":{}}
    contacts = defaultdict(dict)
    for case, clip_name, fr in [(c, k, f) for c in cases for k,f in pose_frames]:
        for obj in meshes.values():
            if obj.data.shape_keys:
                for key in BODY_ENDPOINTS:
                    if key in obj.data.shape_keys.key_blocks:
                        obj.data.shape_keys.key_blocks[key].value = cases[case].get(key,0.)
        if rig.animation_data:
            for track in rig.animation_data.nla_tracks:
                if track.name == clip_name and track.strips:
                    rig.animation_data.action = track.strips[0].action
                    break
        bpy.context.scene.frame_set(int(fr), subframe=fr-int(fr))
        bpy.context.view_layer.update()
        deps = bpy.context.evaluated_depsgraph_get()

        if len(cases)>1:
            for g in "mf":
                _body_contacts(meshes, deps, g, contacts[case])
        garment_bvhs = {}
        body_verts = {}
        for name, obj in meshes.items():
            if name.startswith(("top_", "bottom_", "shoes_")):
                ev = obj.evaluated_get(deps)
                # Build BVH in world space
                em = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=False, depsgraph=deps)
                em.transform(ev.matrix_world)
                bm = bmesh.new()
                bm.from_mesh(em)
                bm.normal_update()
                garment_bvhs[name] = BVHTree.FromBMesh(bm)
                bm.free()
                bpy.data.meshes.remove(em)
            elif name.startswith("body_"):
                ev = obj.evaluated_get(deps)
                em = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=False, depsgraph=deps)
                em.transform(ev.matrix_world)
                # Exclude eye material polygons (slot 1 on body_head) from skin penetration check
                skin_vids = set()
                for p in em.polygons:
                    if p.material_index == 0:
                        skin_vids.update(p.vertices)
                body_verts[name] = [(em.vertices[vi].co.copy(), em.vertices[vi].normal.copy(), vi) for vi in skin_vids]
                bpy.data.meshes.remove(em)
        eval_cache[(case,clip_name,fr)] = (garment_bvhs, body_verts)
    for case, stats in contacts.items():
        log("CONTACT",case,stats)
    for obj in meshes.values():
        if obj.data.shape_keys:
            for key in BODY_ENDPOINTS:
                if key in obj.data.shape_keys.key_blocks:
                    obj.data.shape_keys.key_blocks[key].value = 0.
    bpy.context.view_layer.update()

    hit_cache = {}
    results = []
    total_over_1mm = 0
    max_poke_mm = 0.0
    for g in ("m", "f"):
        for top in tops:
            for bot in bottoms:
                for sho in shoes_list:
                    gnames = (f"top_{top}__{g}", f"bottom_{bot}__{g}", f"shoes_{sho}__{g}")
                    vis_bodies = _visible_body_meshes(g, body_by_g[g], top, bot, sho, covers)
                    row = {
                        "gender": g,
                        "combo": f"{top}+{bot}+{sho}",
                        "visible_body_regions": vis_bodies,
                        "frames": {},
                    }
                    for (case,clip_name,fr), (garment_bvhs,body_verts) in eval_cache.items():
                        poke_count = 0
                        frame_max_mm = 0.0
                        by_pair = defaultdict(int)
                        for bname in vis_bodies:
                            seen = set()
                            for gname in gnames:
                                token = (case,clip_name,fr,bname,gname)
                                if token not in hit_cache:
                                    hits = {}
                                    bvh = garment_bvhs[gname]
                                    for p,n,vi in body_verts[bname]:
                                        hit, normal, _, dist = bvh.ray_cast(p,-n,.022)
                                        if hit is not None and dist > threshold_m and normal.dot(n) > .35:
                                            hits[vi] = dist*1000
                                            log("Poke",case,bname,vi,meshes[bname].data.vertices[vi].co,gname,clip_name,dist*1000)
                                    hit_cache[token] = hits
                                for vi, depth in hit_cache[token].items():
                                    frame_max_mm = max(frame_max_mm,depth)
                                    by_pair[f"{bname}->{gname}"] += 1
                                    seen.add(vi)
                            poke_count += len(seen)
                        row["frames"][f"{case}/{clip_name}@{fr}"] = {
                            "verts_over_1mm": poke_count,
                            "max_mm": round(frame_max_mm, 2),
                            "sources": dict(by_pair) if by_pair else {},
                        }
                        total_over_1mm += poke_count
                        max_poke_mm = max(max_poke_mm, frame_max_mm)
                    results.append(row)
    return {
        "threshold_mm": round(threshold_m * 1000.0, 2),
        "total_cases": len(results) * len(eval_cache),
        "total_verts_over_1mm": total_over_1mm,
        "max_poke_mm": round(max_poke_mm, 2),
        "rows": results,
        "contact_counts_hits_max_mm": dict(contacts),
    }


def _r8_min_distance(a,b):
    """Distance in mm for two disjoint triangle surfaces, including interior edge pairs."""
    ta,pa,fa,ea = a
    tb,pb,fb,_ = b
    da = np.array([tb.find_nearest(v)[3] for v in pa])
    best = min(da.min(),min(ta.find_nearest(v)[3] for v in pb))
    # If two edge interiors are closest, the joining line is perpendicular
    # to both. One endpoint and the midpoint of edge A must therefore be
    # within hypot(best, half its length) of the candidate triangle on B.
    p = np.asarray(pa)[ea]
    radii = np.hypot(best,np.linalg.norm(p[:,1]-p[:,0],axis=1)*.5)+1e-4
    pairs = [(i,j) for i in np.flatnonzero(da[ea].min(axis=1)<=radii)
             for _,_,j,_ in tb.find_nearest_range(Vector(p[i].mean(0)),float(radii[i]))]
    if pairs:
        i,j = np.array(pairs).T
        q = np.asarray(pb)[np.asarray(fb)[j]]
        u = (p[i,1]-p[i,0])[:,None,:]
        v = np.roll(q,-1,axis=1)-q
        w = p[i,0,None,:]-q
        def dot(x,y):
            return np.sum(x*y,axis=-1)
        uu,uv,vv,uw,vw = dot(u,u),dot(u,v),dot(v,v),dot(u,w),dot(v,w)
        den = uu*vv-uv*uv
        s,t = uv*vw-vv*uw,uu*vw-uv*uw
        valid = (s>0)&(t>0)&(s<den)&(t<den)
        if valid.any():
            delta = w[valid]+(u*s[:,:,None]-v*t[:,:,None])[valid]/den[valid,None]
            best = min(best,np.linalg.norm(delta,axis=1).min())
    return float(best)


def _r8_check(errors):
    """Evaluate a single rig per pose. Cache geometry per option, never union exclusive options."""
    rig = next(o for o in bpy.data.objects if o.type=="ARMATURE")
    meshes = {o.name:o for o in bpy.data.objects if o.type=="MESH"}
    minima = {}
    cases = 0
    for clip,fr in (("idle",0),("run",6),("swing",10)):
        track = next(t for t in rig.animation_data.nla_tracks if t.name==clip)
        rig.animation_data.action = track.strips[0].action
        bpy.context.scene.frame_set(fr)
        for g in "mf":
            names = ["acc_glasses","acc_mask"]+["hair_"+h for h in R8_HAIR]+["brow_"+b for b in R8_BROWS]
            beards = ["beard_"+b for b in R8_BEARDS] if g=="m" else []
            variants = [(k,"base") for k in ("base",*SHAPE_KEY_NAMES)]
            if "body_thin" in meshes["body_head__"+g].data.shape_keys.key_blocks:
                variants += [("base",c) for c in BODY_CASES if c!="base"]
                variants += [("age_old",k+"1") for k in BODY_ENDPOINTS]+[("face_round","body_heavy1")]
            for key,case in variants:
                head = "body_headaged" if key=="age_old" else "body_head"
                objects = {n:meshes[n+"__"+g] for n in names+beards+[head]}
                for n,obj in objects.items():
                    blocks = obj.data.shape_keys.key_blocks
                    for k in SHAPE_KEY_NAMES:
                        blocks[k].value = float(key==k)
                    for k in BODY_ENDPOINTS:
                        if k in blocks:
                            blocks[k].value = BODY_CASES[case].get(k,0.)
                bpy.context.view_layer.update()
                deps = bpy.context.evaluated_depsgraph_get()
                geom = {}
                for n,obj in objects.items():
                    ev = obj.evaluated_get(deps)
                    pts = [ev.matrix_world@v.co*1000 for v in ev.data.vertices]
                    fs = [tuple(p.vertices) for p in ev.data.polygons if p.material_index==0]
                    edges = None
                    if n.startswith(("acc_glasses","acc_mask","beard_")):
                        edges = np.unique(np.sort(np.array(fs)[:,[[0,1],[1,2],[2,0]]].reshape(-1,2)),axis=0)
                    geom[n] = (BVHTree.FromPolygons(pts,fs),pts,fs,edges)
                def check(a,b,measure=False):
                    nonlocal cases
                    cases += 1
                    hits = geom[a][0].overlap(geom[b][0])
                    label = (g,key if case=="base" else case+"_"+key,a,b)
                    if hits:
                        errors.append(f"{clip} {label} hits={len(hits)}")
                    if measure and (case=="base" or b==head):
                        gap = 0 if hits else _r8_min_distance(geom[a],geom[b])
                        minima[label] = min(minima.get(label,1e6),gap)
                check("acc_glasses",head,True)
                if "body_thin" in blocks:
                    check("acc_mask",head,True)
                for h in R8_HAIR:
                    check("hair_"+h,head)
                    check("acc_glasses","hair_"+h,True)
                for b in R8_BROWS:
                    check("brow_"+b,head)
                for b in beards:
                    for n in [head,"acc_mask"]+["hair_"+h for h in R8_HAIR]:
                        check(b,n,True)
    for label,d in minima.items():
        log("GAP",*label,round(d,3))
    log("Attachment checks",cases)
    return cases


def verify_glb(glb_path, cover_json_path=DEFAULT_COVER_JSON, ref_person_glb=REF_PERSON_GLB, legacy=False):
    """Run all automated checks on the exported (and JPEG-reencoded) GLB + cover JSON."""
    errors = []
    warnings = []

    # 1. Inspect reference person.glb
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(ref_person_glb))
    ref_body = next(o for o in bpy.data.objects if o.type == "MESH" and o.name == "body")
    ref_tris = tris_of(ref_body)
    ref_rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    ref_bones = set(b.name for b in ref_rig.data.bones)
    ref_clips = set(a.name for a in bpy.data.actions)
    max_outfit_tris = int(math.floor(ref_tris * 1.3))

    # 2. Inspect raw GLB JSON (image mimeTypes, material names, texture links)
    gltf, size_bytes = parse_glb_json(glb_path)
    body_keys = list(BODY_ENDPOINTS) if any(
        set(BODY_ENDPOINTS).intersection(m.get("extras", {}).get("targetNames", []))
        for m in gltf["meshes"]) else []
    if body_keys:
        for m in gltf["meshes"]:
            names = m["extras"]["targetNames"]
            if names[-3:] != body_keys or any(len(p["targets"]) != len(names) for p in m["primitives"]):
                errors.append("Invalid body targets: " + m["name"])
    images_meta = gltf.get("images", [])
    mats_meta = gltf.get("materials", [])
    mat_names = {m["name"] for m in mats_meta}
    unknown_mats = mat_names - ALLOWED_MATERIALS
    if unknown_mats:
        errors.append(f"Unexpected material names: {sorted(unknown_mats)}")
    missing_mats = ALLOWED_MATERIALS - mat_names
    if legacy:
        missing_mats.discard("skin_aged")
    else:
        aged_mat = next(m for m in mats_meta if m["name"]=="skin_aged")
        pbr = aged_mat["pbrMetallicRoughness"]
        links = [pbr["baseColorTexture"], aged_mat["normalTexture"], pbr["metallicRoughnessTexture"]]
        sources = {gltf["textures"][link["index"]]["source"] for link in links}
        if (len(sources)!=3 or any(images_meta[k]["mimeType"]!="image/jpeg" for k in sources)
                or links[2]["index"]!=aged_mat["occlusionTexture"]["index"]):
            errors.append("Expected three aged skin JPEGs with packed ORM")
        nodes = {n["name"]: n for n in gltf["nodes"] if "mesh" in n}
        for g in "mf":
            original = nodes["body_head__"+g]
            aged = nodes["body_headaged__"+g]
            mesh = gltf["meshes"][original["mesh"]]
            other = gltf["meshes"][aged["mesh"]]
            expected = json.loads(json.dumps(mesh))
            expected["name"] = aged["name"]
            expected["primitives"][0]["material"] = next(i for i,m in enumerate(mats_meta) if m["name"]=="skin_aged")
            if (other != expected or dict(original, name=aged["name"], mesh=aged["mesh"]) != aged
                    or mesh["extras"]["targetNames"] != list(SHAPE_KEY_NAMES) + body_keys):
                errors.append("Aged head geometry, rig or targets differ: "+g)
    if missing_mats:
        errors.append(f"Missing required material names: {sorted(missing_mats)}")

    mask_albedo_imgs = set()
    textures_meta = gltf.get("textures", [])
    for m in mats_meta:
        if m.get("alphaMode") == "MASK":
            bct = m.get("pbrMetallicRoughness", {}).get("baseColorTexture")
            if bct is not None:
                mask_albedo_imgs.add(textures_meta[bct["index"]]["source"])
        if "normalTexture" not in m:
            errors.append(f"Material {m['name']} missing normalTexture")
        if "occlusionTexture" not in m:
            errors.append(f"Material {m['name']} missing occlusionTexture")
        if "metallicRoughnessTexture" not in m.get("pbrMetallicRoughness", {}):
            errors.append(f"Material {m['name']} missing metallicRoughnessTexture")

    jpeg_count = 0
    png_mask_count = 0
    for idx, im in enumerate(images_meta):
        mime = im.get("mimeType", "")
        if mime == "image/jpeg":
            jpeg_count += 1
        elif mime == "image/png" and idx in mask_albedo_imgs:
            png_mask_count += 1
        else:
            errors.append(f"Image {idx} ({im.get('name')}) has non-JPEG mimeType={mime} (not alpha MASK albedo)")

    # 3. Re-import GLB in Blender to check meshes, bones, clips, image resolutions, and cover JSON
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(glb_path))

    rigs = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    if len(rigs) != 1:
        errors.append(f"Expected 1 armature, found {len(rigs)}")
    rig = rigs[0]
    bones = set(b.name for b in rig.data.bones)
    if bones != ref_bones:
        errors.append(f"Bone set mismatch vs person.glb: diff={bones ^ ref_bones}")
    if "b_hand_r" not in bones:
        errors.append("Missing right-hand socket bone b_hand_r")

    clips = set(a.name for a in bpy.data.actions)
    if any(name.startswith("zombie_") for name in clips):
        ref_clips.update(mixamo.MODULAR_ZOMBIE_CLIPS)
    if clips != ref_clips:
        errors.append(f"Clip set mismatch: missing={ref_clips - clips}, extra={clips - ref_clips}")

    for img in bpy.data.images:
        if list(img.size) != [1024, 1024]:
            errors.append(f"Image {img.name} size is {list(img.size)}, expected [1024, 1024]")
        arr = np.empty(img.size[0] * img.size[1] * 4, np.float32)
        img.pixels.foreach_get(arr)
        rgb_mean = float(arr.reshape(-1, 4)[:, :3].mean())
        if rgb_mean < 0.02:
            errors.append(f"Image {img.name} appears blank/black (rgb_mean={rgb_mean:.4f})")

    meshes = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    mesh_tris = {}
    mesh_faces = {}
    mesh_mats = {}
    bones_used_by_gender = {"m": set(), "f": set()}
    slots_by_gender = {"m": {}, "f": {}}
    collar_limit = rig.data.bones[mixamo.bone("Neck")].head_local.z - .015
    collar_mm = {}

    for obj in meshes:
        name = obj.name
        if not MESH_NAME_RE.match(name):
            errors.append(f"Mesh name '{name}' violates <slot>_<option>[__m|__f] rule")
        t = tris_of(obj)
        if body_keys and (not obj.data.shape_keys or
                          obj.data.shape_keys.key_blocks.keys()[-3:] != body_keys):
            errors.append("Missing imported body keys: " + name)
        mesh_tris[name] = t
        mesh_faces[name] = len(obj.data.polygons)
        mesh_mats[name] = [m.name for m in obj.data.materials if m is not None]
        if obj.parent != rig:
            errors.append(f"Mesh '{name}' is not parented to {rig.name}")
        if name.startswith(("body_head__", "body_headaged__")):
            expected_skin = "skin_aged" if "headaged" in name else "skin"
            if mesh_mats[name] != [expected_skin,"eye"]:
                errors.append("Wrong head materials: "+name)
            sks = {k.name for k in obj.data.shape_keys.key_blocks} if obj.data.shape_keys else set()
            missing_sk = set(SHAPE_KEY_NAMES) - sks
            if missing_sk:
                errors.append(f"Mesh '{name}' missing shape keys: {sorted(missing_sk)}")
            else:
                keys = obj.data.shape_keys.key_blocks
                below = [v.index for v in obj.data.vertices if v.co.z <= collar_limit]
                collar_mm[name] = max((keys[k].data[i].co - keys[0].data[i].co).length
                                      for i in below for k in SHAPE_KEY_NAMES) * 1000
                if collar_mm[name] > 0:
                    errors.append(f"Motion below collar: {name}")
        elif name.startswith("body_"):
            if obj.data.shape_keys and len(obj.data.shape_keys.key_blocks) > 1 + len(body_keys):
                errors.append(f"Non-head body region '{name}' should not carry face shape keys")
            if mesh_mats[name] != ["skin"]:
                errors.append(f"Body region '{name}' materials={mesh_mats[name]}, expected ['skin']")
        g_suffix = name[-1] if name.endswith(("__m", "__f")) else None
        base_part = name[:-3] if g_suffix else name
        slot, opt = base_part.split("_", 1)
        genders = (g_suffix,) if g_suffix else ("m", "f")
        for g in genders:
            slots_by_gender[g].setdefault(slot, {})[opt] = t
            for vg in obj.vertex_groups:
                if vg.name in bones:
                    bones_used_by_gender[g].add(vg.name)

    if bones_used_by_gender["m"] != bones_used_by_gender["f"]:
        diff = bones_used_by_gender["m"] ^ bones_used_by_gender["f"]
        errors.append(f"Deform bone weight diff m vs f: {sorted(diff)}")

    # Check required slots/options & body region cap (<= 12 per gender)
    req_slots = {
        "m": {"body": {"head"}, "hair": {"short", "buzz", "long"}, "brow": {"base"}, "beard": {"stubble", "full"},
              "top": {"jacket", "tee", "hoodie"}, "bottom": {"pants", "shorts"}, "shoes": {"sneakers", "boots"}, "acc": {"glasses", "mask"}},
        "f": {"body": {"head"}, "hair": {"short", "buzz", "long"}, "brow": {"base"},
              "top": {"jacket", "tee", "hoodie"}, "bottom": {"pants", "shorts"}, "shoes": {"sneakers", "boots"}, "acc": {"glasses", "mask"}},
    }
    r8 = any(n.startswith(("hair_crop__", "brow_arched__", "beard_goatee__")) for n in mesh_tris)
    if r8:
        for g in "mf":
            req_slots[g].update(hair=set(R8_HAIR),brow=set(R8_BROWS))
            for name,mats in mesh_mats.items():
                if name.startswith(("brow_","hair_","beard_","acc_glasses")) and name.endswith("__"+g):
                    expected = {"hair":"hair","acc":"acc"}.get(name.split("_")[0],"brow")
                    if mats!=[expected]:
                        errors.append("Attachment material "+name)
            if mesh_tris["acc_glasses__"+g]>1671:
                errors.append("R8 frame budget "+g)
        req_slots["m"]["beard"] = set(R8_BEARDS)
    body_region_counts = {}
    for g, req in req_slots.items():
        body_opts = slots_by_gender[g].get("body", {})
        body_region_counts[g] = len(body_opts)
        if len(body_opts) > MAX_BODY_REGIONS:
            errors.append(f"Gender '{g}' has {len(body_opts)} body regions (limit {MAX_BODY_REGIONS})")
        for slot, opts in req.items():
            have = set(slots_by_gender[g].get(slot, {}).keys())
            if not opts.issubset(have):
                errors.append(f"Gender '{g}' slot '{slot}' missing options: {sorted(opts - have)}")

    # 4. Validate cover JSON
    cover_data = load_cover_table(cover_json_path)
    if cover_data.get("schema_version") != 1:
        errors.append(f"cover JSON schema_version={cover_data.get('schema_version')}, expected 1")
    covers = cover_data.get("covers", {})
    expected_garments = {n for n in mesh_tris if n.startswith(("top_", "bottom_", "shoes_"))}
    if set(covers.keys()) != expected_garments:
        errors.append(f"cover JSON keys mismatch: missing={sorted(expected_garments - set(covers.keys()))}, extra={sorted(set(covers.keys()) - expected_garments)}")
    for gname, rlist in covers.items():
        gsuf = gname[-3:]
        for rname in rlist:
            if rname not in mesh_tris or not rname.startswith("body_") or not rname.endswith(gsuf):
                errors.append(f"cover JSON entry '{gname}' references invalid body region '{rname}'")
            if rname.startswith(("body_head__", "body_headaged__")):
                errors.append(f"cover JSON entry '{gname}' must not hide '{rname}'")

    # 5. Compute exact min/max visible outfit tris AND max visible mesh count (with cover hiding!)
    outfit_bounds = {}
    max_visible_meshes = {}
    for g in ("m", "f"):
        s = slots_by_gender[g]
        all_body_names = sorted(f"body_{opt}__{g}" for opt in s["body"] if opt != "headaged")
        min_t, max_t = 10**9, 0
        max_mcount = 0
        max_mcount_combo = ""
        hair_min, hair_max = min(s["hair"].values()), max(s["hair"].values())
        brow_t = max(s["brow"].values())
        beard_max = max(s["beard"].values()) if "beard" in s else 0
        acc_max = max(s["acc"].values())
        for top_opt, top_t in s["top"].items():
            for bot_opt, bot_t in s["bottom"].items():
                for sho_opt, sho_t in s["shoes"].items():
                    vis_bodies = _visible_body_meshes(g, all_body_names, top_opt, bot_opt, sho_opt, covers)
                    body_t = sum(mesh_tris[b] for b in vis_bodies)
                    lo = body_t + hair_min + min(s["brow"].values()) + top_t + bot_t + sho_t
                    hi = body_t + hair_max + brow_t + beard_max + top_t + bot_t + sho_t + acc_max
                    min_t = min(min_t, lo)
                    max_t = max(max_t, hi)
                    # Visible meshes: visible body regions + hair + brow + top + bottom + shoes + (beard if m) + acc
                    mcount = len(vis_bodies) + 5 + (1 if g == "m" else 0) + 1
                    if mcount > max_mcount:
                        max_mcount = mcount
                        max_mcount_combo = f"{top_opt}+{bot_opt}+{sho_opt} (body={len(vis_bodies)})"
        all_body_sum = sum(mesh_tris[b] for b in all_body_names)
        outfit_bounds[g] = {
            "min": min_t,
            "max": max_t,
            "all_body_regions_sum_tris": all_body_sum,
            "max_visible_meshes": max_mcount,
            "max_visible_meshes_combo": max_mcount_combo,
        }
        max_visible_meshes[g] = max_mcount
        if max_t > max_outfit_tris:
            errors.append(f"Gender '{g}' max outfit tris {max_t} exceeds cap {max_outfit_tris} (1.3x {ref_tris})")

    # 6. Automated penetration check across ALL 24 combos x 3 poses (idle, run, swing)
    penetration = run_penetration_check(glb_path, cover_data)
    if penetration["total_cases"] != 72 * (len(BODY_CASES) if body_keys else 1) or penetration["total_verts_over_1mm"]:
        errors.append("Expected all cover checks without penetration over 1 mm")

    report = {
        "glb_size_mb": round(size_bytes / (1024 * 1024), 2),
        "person_glb_tris": ref_tris,
        "outfit_tri_cap": max_outfit_tris,
        "outfit_tris": outfit_bounds,
        "body_region_counts": body_region_counts,
        "below_collar_max_mm": collar_mm,
        "max_visible_meshes": max_visible_meshes,
        "bones_count": len(bones),
        "has_b_hand_r": "b_hand_r" in bones,
        "clips_count": len(clips),
        "clips": sorted(clips),
        "materials": sorted(mat_names),
        "images_total": len(images_meta),
        "images_jpeg": jpeg_count,
        "images_png_mask_albedo": png_mask_count,
        "mesh_tris": dict(sorted(mesh_tris.items())),
        "mesh_faces": dict(sorted(mesh_faces.items())),
        "attachment_cases": _r8_check(errors) if r8 else 0,
        "penetration": penetration,
        "errors": errors,
        "warnings": warnings,
        "passed": len(errors) == 0,
    }
    log("VERIFY_REPORT_START")
    print(json.dumps(report, ensure_ascii=False, indent=2), flush=True)
    log("VERIFY_REPORT_END")
    return report


# ---------------------------------------------------------------- verification renders (re-imported GLB!)

def _setup_overcast_scene(width, height):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = 0.0

    scene.world = bpy.data.worlds.new("Overcast")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.36, 0.40, 0.44, 1.0)
    bg.inputs["Strength"].default_value = 1.15

    # Soft overcast key sun + cool sky fill + subtle rim
    sun = bpy.data.objects.new("OvercastKey", bpy.data.lights.new("OvercastKey", "SUN"))
    sun.data.energy = 2.1
    sun.data.angle = math.radians(22.0)  # soft overcast shadows
    sun.data.color = (0.96, 0.98, 1.0)
    sun.rotation_euler = (math.radians(52), 0, math.radians(-28))
    scene.collection.objects.link(sun)

    fill = bpy.data.objects.new("OvercastFill", bpy.data.lights.new("OvercastFill", "SUN"))
    fill.data.energy = 0.85
    fill.data.angle = math.radians(35.0)
    fill.data.color = (0.86, 0.91, 1.0)
    fill.rotation_euler = (math.radians(65), 0, math.radians(145))
    scene.collection.objects.link(fill)

    # Neutral matte ground plane so feet contact is readable
    bpy.ops.mesh.primitive_plane_add(size=40.0, location=(0, 0, 0))
    ground = bpy.context.active_object
    ground.name = "Ground"
    gmat = bpy.data.materials.new("GroundMat")
    gmat.use_nodes = True
    gmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.18, 0.19, 0.19, 1.0)
    gmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.92
    ground.data.materials.append(gmat)

    cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    cam.data.type = "ORTHO"
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def _import_modular_instance(glb_path, location=(0, 0, 0), yaw_deg=0.0):
    """Keep an untouched template for each GLB in the current sample scene."""
    key = "template_"+str(glb_path.resolve())
    source = next((o for o in bpy.data.objects if o.get("sample_path")==key),None)
    if source is None:
        source,meshes = _sample_template(glb_path)
        source["sample_path"] = key
        for logical,obj in meshes.items():
            obj["sample_slot"] = logical
    rig = source.copy()
    del rig["sample_path"]
    rig.data = source.data.copy()
    bpy.context.collection.objects.link(rig)
    rig.location = location
    rig.rotation_euler = (0,0,math.radians(yaw_deg))
    meshes = {}
    for obj in source.children:
        if "sample_slot" not in obj:
            continue
        clone = obj.copy()
        clone.data = obj.data.copy()
        clone.parent = rig
        for mod in clone.modifiers:
            if mod.type=="ARMATURE":
                mod.object = rig
        bpy.context.collection.objects.link(clone)
        meshes[obj["sample_slot"]] = clone
    return rig,meshes


def _sample_template(glb_path,location=(0,0,0),yaw_deg=0):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(glb_path))
    made = [o for o in bpy.data.objects if o not in before]
    rig = next(o for o in made if o.type == "ARMATURE")
    rig.location = location
    rig.rotation_euler = (0, 0, math.radians(yaw_deg))
    meshes = {}
    for o in made:
        if o.type == "MESH" and o.name != "Icosphere":
            # Blender appends .001/.002 on duplicate imports; strip numeric suffix for logical lookup
            logical = re.sub(r"\.\d{3}$", "", o.name)
            meshes[logical] = o
            o.hide_render = True
            o.hide_viewport = True
        elif o.name.startswith("Icosphere"):
            o.hide_render = True
    return rig, meshes


def _apply_tint_to_material(mat, srgb_color):
    """Multiply sRGB swatch onto an imported glTF material's Base Color (matches Godot StandardMaterial3D)."""
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    lin = srgb_tuple_to_linear(srgb_color)
    base_in = bsdf.inputs["Base Color"]
    if base_in.is_linked:
        src_socket = base_in.links[0].from_socket
        nt.links.remove(base_in.links[0])
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs["B"].default_value = (lin[0], lin[1], lin[2], 1.0)
        nt.links.new(src_socket, mix.inputs["A"])
        nt.links.new(mix.outputs["Result"], base_in)
    else:
        c = base_in.default_value
        base_in.default_value = (c[0] * lin[0], c[1] * lin[1], c[2] * lin[2], 1.0)


def _configure_instance(rig, meshes, gender, hair="short", beard="", top="jacket", bottom="pants",
                        shoes="boots", acc="", colors=None, shapes=None, clip=None, frame=0, covers=None, brow="base"):
    """Select visible parts (hiding covered body regions per covers table), apply Godot-equivalent color
    tints (instance-local material copies), set shape keys, and optionally pose with a clip."""
    all_body = [n for n in meshes if n.startswith("body_") and n.endswith(f"__{gender}")]
    if covers is not None:
        vis_body = _visible_body_meshes(gender, all_body, top, bottom, shoes, covers)
    else:
        vis_body = all_body

    aged = (shapes or {}).get("age_old",0)>0 and "body_headaged__"+gender in vis_body
    vis_body = [n for n in vis_body if n != ("body_head__" if aged else "body_headaged__")+gender]
    wanted = set(vis_body) | {
        f"hair_{hair}__{gender}",
        f"brow_{brow}__{gender}",
        f"top_{top}__{gender}",
        f"bottom_{bottom}__{gender}",
        f"shoes_{shoes}__{gender}",
    }
    if beard and gender == "m":
        wanted.add(f"beard_{beard}__m")
    if acc:
        if f"acc_{acc}__{gender}" in meshes:
            wanted.add(f"acc_{acc}__{gender}")
        elif f"acc_{acc}" in meshes:
            wanted.add(f"acc_{acc}")

    # Apply color overrides on unique copies of this instance's materials
    mat_copies = {}
    colors = colors or {}
    for logical, obj in meshes.items():
        show = logical in wanted
        obj.hide_render = not show
        obj.hide_viewport = not show
        if not show:
            continue
        for si, mat in enumerate(obj.data.materials):
            if mat is None:
                continue
            mbase = re.sub(r"\.\d{3}$", "", mat.name)
            tint = None
            if mbase in ("skin","skin_aged") and "skin_tone" in colors:
                tint = colors["skin_tone"]
            elif mbase == "hair" and "hair_color" in colors:
                tint = colors["hair_color"]
            elif mbase == "brow" and "hair_color" in colors:
                hc = colors["hair_color"]
                tint = tuple(hc[i] * 0.77 + BROW_LERP_HEX[i] * 0.23 for i in range(3))
            elif mbase == "jacket" and "top_color" in colors:
                tint = colors["top_color"]
            elif mbase == "pants" and "bottom_color" in colors:
                tint = colors["bottom_color"]
            if tint is not None:
                if mbase not in mat_copies:
                    copy_m = mat.copy()
                    _apply_tint_to_material(copy_m, tint)
                    mat_copies[mbase] = copy_m
                obj.data.materials[si] = mat_copies[mbase]
        if obj.data.shape_keys:
            for kb in obj.data.shape_keys.key_blocks:
                if kb.name != "Basis":
                    kb.value = float((shapes or {}).get(kb.name, 0.0))

    if rig.animation_data:
        if clip:
            # Find matching action imported for this rig (might have .001 suffix if imported multiple times)
            # Use NLA track matching exact clip name on this rig!
            for track in rig.animation_data.nla_tracks:
                if track.name == clip and track.strips:
                    rig.animation_data.action = track.strips[0].action
                    break
            bpy.context.scene.frame_set(frame)
        else:
            rig.animation_data.action = None
            for pb in rig.pose.bones:
                pb.rotation_quaternion = (1, 0, 0, 0)
                pb.rotation_euler = (0, 0, 0)
                pb.location = (0, 0, 0)


def _render_to_array(scene, tmp_path):
    scene.render.filepath = str(tmp_path)
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(str(tmp_path))
    w, h = img.size[0], img.size[1]
    pix = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(pix)
    bpy.data.images.remove(img)
    return pix.reshape(h, w, 4).copy()


def _save_array_png(arr, path):
    h, w = arr.shape[:2]
    img = bpy.data.images.new("sheet", w, h, alpha=True)
    img.pixels.foreach_set(np.clip(arr, 0.0, 1.0).astype(np.float32).ravel())
    img.filepath_raw = str(path.resolve())
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def render_all_samples(glb_path, samples_dir, cover_json_path=DEFAULT_COVER_JSON):
    """Render all verification image sets (<=1280px) by re-importing glb_path with cover hiding active."""
    samples_dir.mkdir(parents=True, exist_ok=True)
    (samples_dir / ".gdignore").write_text("", encoding="utf-8")
    covers = load_cover_table(cover_json_path)["covers"]

    skin_swatches = parse_tres_colors(APPEARANCE_DIR / "skin_tone.tres")
    hair_swatches = parse_tres_colors(APPEARANCE_DIR / "hair_color.tres")
    top_swatches = parse_tres_colors(APPEARANCE_DIR / "top_color.tres")
    bot_swatches = parse_tres_colors(APPEARANCE_DIR / "bottom_color.tres")
    skin_map = dict(skin_swatches)
    hair_map = dict(hair_swatches)
    top_map = dict(top_swatches)
    bot_map = dict(bot_swatches)

    # ---- Set 1: 6 male combos + 6 female combos front (2 separate 1280x640 sheets for high detail)
    combos_m = [
        dict(hair="short", beard="", top="jacket", bottom="pants", shoes="boots", acc="",
             colors={"skin_tone": skin_map["tone_3"], "hair_color": hair_map["black"], "top_color": top_map["green"], "bottom_color": bot_map["denim"]}),
        dict(hair="buzz", beard="stubble", top="tee", bottom="shorts", shoes="sneakers", acc="glasses",
             colors={"skin_tone": skin_map["tone_4"], "hair_color": hair_map["dark_brown"], "top_color": top_map["blue"], "bottom_color": bot_map["khaki"]}),
        dict(hair="long", beard="full", top="hoodie", bottom="pants", shoes="boots", acc="",
             colors={"skin_tone": skin_map["tone_2"], "hair_color": hair_map["brown"], "top_color": top_map["red"], "bottom_color": bot_map["charcoal"]}),
        dict(hair="short", beard="stubble", top="jacket", bottom="shorts", shoes="sneakers", acc="mask",
             colors={"skin_tone": skin_map["tone_5"], "hair_color": hair_map["black"], "top_color": top_map["navy"], "bottom_color": bot_map["olive"]}),
        dict(hair="buzz", beard="full", top="hoodie", bottom="shorts", shoes="sneakers", acc="glasses",
             colors={"skin_tone": skin_map["tone_7"], "hair_color": hair_map["gray"], "top_color": top_map["orange"], "bottom_color": bot_map["black"]}),
        dict(hair="long", beard="", top="tee", bottom="pants", shoes="boots", acc="mask",
             colors={"skin_tone": skin_map["tone_1"], "hair_color": hair_map["blonde"], "top_color": top_map["white"], "bottom_color": bot_map["brown"]}),
    ]
    combos_f = [
        dict(hair="long", beard="", top="jacket", bottom="pants", shoes="boots", acc="",
             colors={"skin_tone": skin_map["tone_2"], "hair_color": hair_map["black"], "top_color": top_map["teal"], "bottom_color": bot_map["denim"]}),
        dict(hair="short", beard="", top="tee", bottom="shorts", shoes="sneakers", acc="glasses",
             colors={"skin_tone": skin_map["tone_3"], "hair_color": hair_map["light_brown"], "top_color": top_map["yellow"], "bottom_color": bot_map["navy"]}),
        dict(hair="buzz", beard="", top="hoodie", bottom="pants", shoes="sneakers", acc="mask",
             colors={"skin_tone": skin_map["tone_4"], "hair_color": hair_map["auburn"], "top_color": top_map["purple"], "bottom_color": bot_map["charcoal"]}),
        dict(hair="long", beard="", top="hoodie", bottom="shorts", shoes="boots", acc="glasses",
             colors={"skin_tone": skin_map["tone_6"], "hair_color": hair_map["dark_brown"], "top_color": top_map["green"], "bottom_color": bot_map["khaki"]}),
        dict(hair="short", beard="", top="jacket", bottom="shorts", shoes="sneakers", acc="",
             colors={"skin_tone": skin_map["tone_1"], "hair_color": hair_map["red"], "top_color": top_map["gray"], "bottom_color": bot_map["black"]}),
        dict(hair="long", beard="", top="tee", bottom="pants", shoes="boots", acc="mask",
             colors={"skin_tone": skin_map["tone_8"], "hair_color": hair_map["white"], "top_color": top_map["red"], "bottom_color": bot_map["beige"]}),
    ]
    for g, combos, fname in (("m", combos_m, "01_combos_male.png"), ("f", combos_f, "01_combos_female.png")):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene, cam = _setup_overcast_scene(1280, 640)
        spacing = 0.85
        for idx, cfg in enumerate(combos):
            x = (idx - 2.5) * spacing
            rig, meshes = _import_modular_instance(glb_path, location=(x, 0, 0), yaw_deg=0.0)
            _configure_instance(rig, meshes, g, clip="idle", frame=0, covers=covers, **cfg)
        cam.location = (0.0, -5.5, 0.90)
        cam.rotation_euler = (math.radians(90), 0, 0)
        cam.data.ortho_scale = 5.4
        scene.render.filepath = str(samples_dir / fname)
        bpy.ops.render.render(write_still=True)
        log("Rendered", fname)

    # ---- Set 2: 8 skin tones row (waist-up close view so skin tone progression reads clearly)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene, cam = _setup_overcast_scene(1280, 560)
    spacing = 0.62
    for idx, (opt_id, col) in enumerate(skin_swatches):
        x = (idx - 3.5) * spacing
        g = "m" if idx % 2 == 0 else "f"
        rig, meshes = _import_modular_instance(glb_path, location=(x, 0, 0), yaw_deg=0.0)
        _configure_instance(rig, meshes, g, hair="short", top="tee", bottom="pants", shoes="sneakers",
                            colors={"skin_tone": col, "hair_color": hair_map["black"], "top_color": top_map["gray"], "bottom_color": bot_map["charcoal"]},
                            clip="idle", frame=0, covers=covers)
    cam.location = (0.0, -5.0, 1.32)
    cam.rotation_euler = (math.radians(90), 0, 0)
    cam.data.ortho_scale = 5.15
    scene.render.filepath = str(samples_dir / "02_skin_tones.png")
    bpy.ops.render.render(write_still=True)
    log("Rendered 02_skin_tones.png")

    # ---- Set 3a: 9 hair colors row (head/shoulders close view, alternating hair+beard/female)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene, cam = _setup_overcast_scene(1280, 480)
    spacing = 0.44
    for idx, (opt_id, col) in enumerate(hair_swatches):
        x = (idx - 4.0) * spacing
        g = "m" if idx % 2 == 0 else "f"
        h_opt = ("short", "long", "buzz")[idx % 3]
        b_opt = "full" if (g == "m" and idx % 4 == 0) else ("stubble" if g == "m" else "")
        rig, meshes = _import_modular_instance(glb_path, location=(x, 0, 0), yaw_deg=0.0)
        _configure_instance(rig, meshes, g, hair=h_opt, beard=b_opt, top="tee", bottom="pants", shoes="boots",
                            colors={"skin_tone": skin_map["tone_3"], "hair_color": col, "top_color": top_map["gray"], "bottom_color": bot_map["charcoal"]},
                            clip="idle", frame=0, covers=covers)
    cam.location = (0.0, -4.5, 1.56)
    cam.rotation_euler = (math.radians(90), 0, 0)
    cam.data.ortho_scale = 4.15
    scene.render.filepath = str(samples_dir / "03a_hair_colors.png")
    bpy.ops.render.render(write_still=True)
    log("Rendered 03a_hair_colors.png")

    # ---- Set 3b: 12 top colors (2 rows of 6, cycling jacket / tee / hoodie)
    panels = []
    tmp_png = ROOT / ".tmp_r9e" / "_tmp_panel.png"
    tmp_png.parent.mkdir(exist_ok=True)
    for row_idx in (0, 1):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene, cam = _setup_overcast_scene(1280, 480)
        chunk = top_swatches[row_idx * 6:(row_idx + 1) * 6]
        spacing = 0.72
        for idx, (opt_id, col) in enumerate(chunk):
            x = (idx - 2.5) * spacing
            g = "m" if (row_idx * 6 + idx) % 2 == 0 else "f"
            t_opt = ("jacket", "tee", "hoodie")[(row_idx * 6 + idx) % 3]
            rig, meshes = _import_modular_instance(glb_path, location=(x, 0, 0), yaw_deg=0.0)
            _configure_instance(rig, meshes, g, hair="short", top=t_opt, bottom="pants", shoes="boots",
                                colors={"skin_tone": skin_map["tone_3"], "hair_color": hair_map["black"], "top_color": col, "bottom_color": bot_map["charcoal"]},
                                clip="idle", frame=0, covers=covers)
        cam.location = (0.0, -5.0, 1.24)
        cam.rotation_euler = (math.radians(90), 0, 0)
        cam.data.ortho_scale = 4.55
        panels.append(_render_to_array(scene, tmp_png))
    # Concatenate top row above bottom row (numpy axis 0 is bottom-to-top in Blender images)
    _save_array_png(np.concatenate([panels[1], panels[0]], axis=0), samples_dir / "03b_top_colors.png")
    log("Rendered 03b_top_colors.png")

    # ---- Set 4: Face & age shape keys (base + 5 keys at 1.0, male top row + female bottom row)
    sk_list = [("", {})] + [(k, {k: 1.0}) for k in SHAPE_KEY_NAMES]
    sk_rows = []
    for g in ("m", "f"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene, cam = _setup_overcast_scene(1280, 380)
        spacing = 0.50
        for idx, (_, sk_dict) in enumerate(sk_list):
            x = (idx - 2.5) * spacing
            rig, meshes = _import_modular_instance(glb_path, location=(x, 0, 0), yaw_deg=-10.0)
            _configure_instance(rig, meshes, g, hair="buzz", top="tee", bottom="pants", shoes="boots",
                                colors={"skin_tone": skin_map["tone_3"], "hair_color": hair_map["dark_brown"], "top_color": top_map["gray"], "bottom_color": bot_map["charcoal"]},
                                shapes=sk_dict, clip="idle", frame=0, covers=covers)
        cam.location = (0.0, -4.0, 1.58)
        cam.rotation_euler = (math.radians(90), 0, 0)
        cam.data.ortho_scale = 3.05
        sk_rows.append(_render_to_array(scene, tmp_png))
    _save_array_png(np.concatenate([sk_rows[1], sk_rows[0]], axis=0), samples_dir / "04_face_age_shapes.png")
    log("Rendered 04_face_age_shapes.png")

    # ---- Set 5: Poses idle / walk / run / swing (male top row, female bottom row)
    pose_specs = (("idle", 0), ("walk", 8), ("run", 6), ("swing", 10))
    pose_rows = []
    for g in ("m", "f"):
        row_tiles = []
        for clip_name, fr in pose_specs:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            scene, cam = _setup_overcast_scene(320, 440)
            rig, meshes = _import_modular_instance(glb_path, location=(0, 0, 0), yaw_deg=0.0)
            _configure_instance(
                rig, meshes, g,
                hair="short" if g == "m" else "long",
                beard="stubble" if g == "m" else "",
                top="jacket" if g == "m" else "hoodie",
                bottom="pants" if g == "m" else "shorts",
                shoes="boots" if g == "m" else "sneakers",
                colors={"skin_tone": skin_map["tone_3"], "hair_color": hair_map["dark_brown"],
                        "top_color": top_map["green" if g == "m" else "teal"],
                        "bottom_color": bot_map["denim" if g == "m" else "navy"]},
                clip=clip_name, frame=fr, covers=covers,
            )
            cam.location = (-3.4, -4.6, 0.90)
            cam.rotation_euler = (math.radians(90), 0, math.radians(-36))
            cam.data.ortho_scale = 2.15 if clip_name in ("run", "swing") else 1.95
            row_tiles.append(_render_to_array(scene, tmp_png))
        pose_rows.append(np.concatenate(row_tiles, axis=1))
    _save_array_png(np.concatenate([pose_rows[1], pose_rows[0]], axis=0), samples_dir / "05_poses_male_female.png")
    log("Rendered 05_poses_male_female.png")

    # ---- Set 6: Side-by-side comparison with existing person.glb
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene, cam = _setup_overcast_scene(1280, 720)
    # Left: existing person.glb (idle frame 0)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(REF_PERSON_GLB))
    ref_made = [o for o in bpy.data.objects if o not in before]
    ref_rig = next(o for o in ref_made if o.type == "ARMATURE")
    ref_rig.location = (-0.95, 0, 0)
    for o in ref_made:
        if o.type == "MESH" and ("lod_" in o.name or o.name.startswith("Icosphere")):
            o.hide_render = True
    if ref_rig.animation_data:
        for t in ref_rig.animation_data.nla_tracks:
            if t.name == "idle" and t.strips:
                ref_rig.animation_data.action = t.strips[0].action
                break
    # Center: new modular male (matching jacket+pants+boots+short hair)
    m_rig, m_meshes = _import_modular_instance(glb_path, location=(0.0, 0, 0), yaw_deg=0.0)
    _configure_instance(m_rig, m_meshes, "m", hair="short", beard="stubble", top="jacket", bottom="pants", shoes="boots",
                        colors={"skin_tone": skin_map["tone_3"], "hair_color": hair_map["black"], "top_color": top_map["gray"], "bottom_color": bot_map["denim"]},
                        clip="idle", frame=0, covers=covers)
    # Right: new modular female
    f_rig, f_meshes = _import_modular_instance(glb_path, location=(0.95, 0, 0), yaw_deg=0.0)
    _configure_instance(f_rig, f_meshes, "f", hair="long", top="hoodie", bottom="pants", shoes="sneakers", acc="glasses",
                        colors={"skin_tone": skin_map["tone_2"], "hair_color": hair_map["dark_brown"], "top_color": top_map["teal"], "bottom_color": bot_map["charcoal"]},
                        clip="idle", frame=0, covers=covers)
    scene.frame_set(0)
    cam.location = (0.0, -5.5, 0.90)
    cam.rotation_euler = (math.radians(90), 0, 0)
    cam.data.ortho_scale = 3.55
    scene.render.filepath = str(samples_dir / "06_compare_person_glb.png")
    bpy.ops.render.render(write_still=True)
    log("Rendered 06_compare_person_glb.png")

    # ---- Sets 07..12: Cover verification matrix (ALL 12 top x bottom x shoes combos for male & female
    # across idle@0, run@6, swing@10 with cover table hiding active!)
    all_12_combos = [
        (t, b, s)
        for t in ("jacket", "tee", "hoodie")
        for b in ("pants", "shorts")
        for s in ("sneakers", "boots")
    ]
    cover_sheets = [
        ("m", "idle", 0, "07_cover_male_idle.png", 18.0),
        ("m", "run", 6, "08_cover_male_run.png", 34.0),
        ("m", "swing", 10, "09_cover_male_swing.png", 34.0),
        ("f", "idle", 0, "10_cover_female_idle.png", 18.0),
        ("f", "run", 6, "11_cover_female_run.png", 34.0),
        ("f", "swing", 10, "12_cover_female_swing.png", 34.0),
    ]
    top_palette = {"jacket": top_map["green"], "tee": top_map["blue"], "hoodie": top_map["purple"]}
    bot_palette = {"pants": bot_map["denim"], "shorts": bot_map["charcoal"]}
    for g, clip_name, fr, fname, yaw in cover_sheets:
        row_imgs = []
        for row_idx in (0, 1):
            bpy.ops.wm.read_factory_settings(use_empty=True)
            scene, cam = _setup_overcast_scene(1280, 440)
            chunk = all_12_combos[row_idx * 6:(row_idx + 1) * 6]
            spacing = 0.98 if clip_name in ("run", "swing") else 0.88
            for idx, (t_opt, b_opt, s_opt) in enumerate(chunk):
                x = (idx - 2.5) * spacing
                rig, meshes = _import_modular_instance(glb_path, location=(x, 0, 0), yaw_deg=yaw)
                _configure_instance(
                    rig, meshes, g,
                    hair="short",
                    beard="stubble" if g == "m" else "",
                    top=t_opt, bottom=b_opt, shoes=s_opt,
                    colors={
                        "skin_tone": skin_map["tone_3"],
                        "hair_color": hair_map["dark_brown"],
                        "top_color": top_palette[t_opt],
                        "bottom_color": bot_palette[b_opt],
                    },
                    clip=clip_name, frame=fr, covers=covers,
                )
            cam.location = (0.0, -5.8, 0.88)
            cam.rotation_euler = (math.radians(90), 0, 0)
            cam.data.ortho_scale = 6.2 if clip_name in ("run", "swing") else 5.6
            row_imgs.append(_render_to_array(scene, tmp_png))
        _save_array_png(np.concatenate([row_imgs[1], row_imgs[0]], axis=0), samples_dir / fname)
        log("Rendered", fname)

    if tmp_png.exists():
        tmp_png.unlink()


def _closest_arm_frames(path):
    """Search all integer action frames for the closest bare forearm to tee torso."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rig, meshes = _sample_template(path)
    pairs = []
    for g in "mf":
        arm, top = [meshes[n+"__"+g] for n in ("body_forearm","top_tee")]
        arm.hide_viewport = top.hide_viewport = False
        ids = [v.index for v in arm.data.vertices if .34 < abs(v.co.x) < .72]
        faces = [tuple(p.vertices) for p in top.data.polygons if abs(p.center.x)<.162]
        pairs.append((arm,top,ids,faces))
    result = []
    for clip in ("run","swing"):
        action = next(t.strips[0].action for t in rig.animation_data.nla_tracks if t.name==clip)
        rig.animation_data.action = action
        start,end = map(int,action.frame_range)
        best = (float("inf"),None)
        for key in ("body_heavy","body_muscle"):
            for arm,top,_,_ in pairs:
                for obj in (arm,top):
                    for k in BODY_ENDPOINTS:
                        obj.data.shape_keys.key_blocks[k].value = float(k==key)
            for frame in range(start,end+1):
                bpy.context.scene.frame_set(frame)
                deps = bpy.context.evaluated_depsgraph_get()
                for arm,top,ids,faces in pairs:
                    a,b = arm.evaluated_get(deps),top.evaluated_get(deps)
                    tree = BVHTree.FromPolygons([b.matrix_world@v.co for v in b.data.vertices],faces,all_triangles=True)
                    gap = min(tree.find_nearest(a.matrix_world@a.data.vertices[i].co)[3] for i in ids)
                    best = min(best,(gap,frame))
        log("CLOSEST",clip,start,end,best[1],round(best[0]*1000,3))
        result.append((clip,best[1]))
    return result


def render_body_samples(path, samples, cover_json, previous_body=None, comparison_only=False, before=None,
                        before_refine=None):
    """Columns share the camera, tint and action time within each comparison."""
    covers = load_cover_table(cover_json)["covers"]
    samples.mkdir(parents=True, exist_ok=True)
    tmp = ROOT/".tmp_r9e"/"body_row.png"
    tmp.parent.mkdir(exist_ok=True)
    colors = {slot:dict(parse_tres_colors(APPEARANCE_DIR/(slot+".tres")))[tone]
              for slot,tone in (("skin_tone","tone_3"),("hair_color","dark_brown"),
                                ("top_color","blue"),("bottom_color","charcoal"))}
    def row(cases, yaw, clip="idle", frame=0, jacket=False, height=320, width=168, old_columns=(),
            baseline=previous_body, eye_level=False):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene, cam = _setup_overcast_scene(width*len(cases), height)
        step = (1.35 if eye_level else 2.02)*width/height
        for i,(g,shapes) in enumerate(cases):
            source = baseline if i in old_columns else path
            rig, meshes = _import_modular_instance(source, ((i-(len(cases)-1)/2)*step,0,0),yaw)
            _configure_instance(rig,meshes,g,hair="crop",top="jacket" if jacket else "tee",
                                bottom="pants" if jacket else "shorts",shoes="boots" if jacket else "sneakers",
                                colors=colors,shapes=shapes,covers=covers,clip=clip,frame=frame)
            rig.rotation_mode = "XYZ"
            rig.rotation_euler.z = math.radians(yaw)
        cam.location = (0,-5,.905)
        cam.rotation_euler = (math.pi/2,0,0)
        cam.data.ortho_scale = step*len(cases)
        if eye_level:
            # Keep the optical axis horizontal. Shift the frame to include the shorts.
            cam.location.z = 1.63
            cam.data.shift_y = (1.19 - cam.location.z) / cam.data.ortho_scale
        return _render_to_array(scene,tmp)

    def sheet(filename,rows):
        _save_array_png(np.concatenate(rows[::-1]),samples/filename)
        log("Rendered",filename)

    endpoints = [{k:1.} for k in BODY_ENDPOINTS]
    if before_refine:
        sheet("33_posture_9d_vs_9e.png",
              [row([(g,{}) for g in "mmff"], yaw, jacket=j, height=896, width=520,
                   old_columns=(0,2), baseline=before_refine, eye_level=True)
               for j in (False,True) for yaw in (0,90)])
    if before:
        sheet("32_posture_before_after.png",
              [row([(g,{}) for g in "mmff"], yaw, jacket=j, height=560, width=266,
                   old_columns=(0,2), baseline=before) for j in (False,True) for yaw in (0,90)])
    if previous_body:
        thin, heavy, muscle = endpoints
        sheet("31_body_9b_vs_9c.png",
              [row([(g,s) for s in ({},thin,thin,muscle,muscle,heavy)], yaw,
                   height=460, width=218, old_columns=(1,3))
               for g in "mf" for yaw in (0,90)])
        if comparison_only:
            return
    for g in "mf":
        cases = [(g,shape) for shape in [{},*endpoints]]
        sheet("27_body_types_"+g+".png",
              [row(cases,yaw,jacket=j,height=210,width=120) for j in (False,True) for yaw in (0,40,90)])
    action = [(g,shape) for g in "mf" for shape in endpoints[1:]]
    poses = list(dict.fromkeys([("run",6),("swing",10),*_closest_arm_frames(path)]))
    sheet("28_body_types_anim.png",[row(action,25,clip,fr,width=264,height=300) for clip,fr in poses])
    mixed = [{k:.5} for k in BODY_ENDPOINTS]+[BODY_CASES["mix"]]
    combined = [dict(shape,age_old=1.) for shape in endpoints]+[dict(body_heavy=1.,face_round=1.)]
    sheet("29_body_mix.png",[row([(g,shape) for shape in group],22,height=312)
                             for g in "mf" for group in (mixed,combined)])


def render_age_samples(glb_path, samples_dir, cover_json_path, previous=None):
    """Rows alternate frontal and three-quarter views, male then female."""
    covers = load_cover_table(cover_json_path)["covers"]
    swatch = lambda key: dict(parse_tres_colors(APPEARANCE_DIR / (key + ".tres")))
    colors = dict(skin_tone=swatch("skin_tone")["tone_3"], hair_color=swatch("hair_color")["dark_brown"],
                  top_color=swatch("top_color")["gray"])
    tmp = ROOT / ".tmp_r9e" / "portrait.png"
    tmp.parent.mkdir(exist_ok=True)
    samples_dir.mkdir(exist_ok=True, parents=True)

    def sheet(filename, cases, angles=(0, 38), crop=False, portrait=False, genders="mf", palette=None):
        rows = []
        for gender in genders:
            for tone,yaw in ((c,a) for c in (palette or [None]) for a in angles):
                inks = dict(colors,hair_color=swatch("hair_color")[tone]) if tone else colors
                bpy.ops.wm.read_factory_settings(use_empty=True)
                # Space rest poses a full arm span apart. Crop each portrait
                # before assembling the row so adjacent hands cannot enter it.
                detail = filename.startswith(("18_", "21_"))
                tile, stride = (312, 2808) if detail else ((208, 1872) if crop else (210, 1680))
                if filename.startswith(("21_","25_")):
                    tile,stride = 160,1440
                if filename.startswith("22_"):
                    tile,stride = 208,1248
                scene, cam = _setup_overcast_scene(stride * len(cases), (168 if filename.startswith(("21_","25_")) else 210) if crop else 276)
                spacing = (.205 if detail else (.218 if crop else .247)) * stride / tile
                if filename.startswith("22_"):
                    spacing = .345*stride/tile
                if filename.startswith("25_"):
                    spacing = .166*stride/tile
                if filename.startswith("26_"):
                    spacing = .378*stride/tile
                for i, (path, key, strength, hair, beard, acc, *brows) in enumerate(cases):
                    x = (i - (len(cases)-1)/2) * spacing
                    rig, meshes = _import_modular_instance(path, (x, 0, 0), yaw)
                    _configure_instance(rig, meshes, gender, hair=hair, beard=beard, acc=acc,
                                        top="jacket", colors=inks, shapes={key: strength}, covers=covers, brow=brows[0] if brows else "base")
                    rig.data.pose_position = "REST"
                    rig.rotation_mode = "XYZ"
                    rig.rotation_euler.z = math.radians(yaw)
                    rig.location.x -= (.045 if crop else .028) * math.sin(math.radians(yaw))
                cam.location = (0, -4, 1.623 if gender == "m" else 1.645)
                if crop:
                    cam.location.z = 1.568 if gender == 'm' else 1.575
                if filename.startswith("25_"):
                    cam.location.z = 1.555
                if portrait:
                    cam.location.z = 1.608 if gender=="m" else 1.625
                if filename.startswith("26_"):
                    cam.location.z = 1.66 if gender=="m" else 1.696
                if detail:
                    cam.location.z = 1.619 if gender=="m" else 1.637
                cam.rotation_euler = (math.pi/2, 0, 0)
                cam.data.ortho_scale = spacing * len(cases)
                strip = _render_to_array(scene, tmp)
                start = (stride-tile)//2
                rows.append(np.concatenate([cell[:, start:start+tile] for cell in
                                            np.split(strip, len(cases), axis=1)], axis=1))
        panel = np.concatenate(rows[::-1], axis=0)
        _save_array_png(panel, samples_dir / filename)
        log("Rendered", filename)
        return panel

    if any(n.get("name")=="hair_crop__m" for n in parse_glb_json(glb_path)[0]["nodes"]):
        for g in "mf":
            sheet("22_hair_styles_"+g+".png", [(glb_path,"age_old",0,h,"","glasses") for h in R8_HAIR],
                  angles=(0,38,180),genders=g)
        sheet("23_brows.png", [(glb_path,"age_old",0,"buzz","","",b) for b in R8_BROWS],
              angles=(0,),crop=True,portrait=True)
        for key in ("face_round","face_long","face_square","age_old"):
            sheet("24_beards_"+key+".png",[(glb_path,key,1,"buzz",b,"") for b in R8_BEARDS],
                  angles=(0,38),crop=True,portrait=True,genders="m")
        sheet("24_beards_mask.png",[(glb_path,"age_old",1,"buzz",b,"mask") for b in R8_BEARDS],
              angles=(0,),crop=True,portrait=True,genders="m")
        if previous and any(n.get("name")=="beard_goatee__m" for n in parse_glb_json(previous)[0]["nodes"]):
            beards = sheet("25_beards_compare.png",
                  [(p,"age_old",0,"buzz",b,"") for b in R8_BEARDS for p in (previous,glb_path)],
                  crop=True,genders="m",palette=("black","brown","gray","white"))
            hair_panel = sheet("26_hair_compare.png",
                  [(p,"age_old",0,h,"","glasses") for h in ("short","afro") for p in (previous,glb_path)],
                  angles=(0,38,85),crop=True)
            # Pair each before/after lip crop with its matching 3/4 view.
            lip_rows = np.split(beards[:,640:960],8)
            lips = np.vstack([np.hstack(lip_rows[2::2][::-1]),np.hstack(lip_rows[3::2][::-1])])
            afro_rows = np.split(hair_panel[:,416:],6)
            afro = np.vstack([np.hstack(afro_rows[:3][::-1]),np.hstack(afro_rows[3:][::-1])])
            gutter = (afro.shape[1]-lips.shape[1])//2
            lips = np.pad(lips,((0,0),(gutter,gutter),(0,0)),mode="constant",constant_values=1)
            _save_array_png(np.vstack([afro,lips]), samples_dir/"30_mustache_afro_compare.png")
    # Eight columns keep each swatch in a fixed position across both lights.
    if previous and any(m["name"]=="skin_aged" for m in parse_glb_json(previous)[0]["materials"]):
        colors["hair_color"] = swatch("hair_color")["gray"]
        tones = swatch("skin_tone")
        for compare in (True, False):
            rows = [[], []]
            for gender in "mf":
                for yaw in (0, 38):
                    for age in ((1,) if compare else (0, 1)):
                        cases = ([(p,t) for t in (1,4,7,8) for p in (previous,glb_path)]
                                 if compare else [(glb_path,t) for t in range(1,9)])
                        bpy.ops.wm.read_factory_settings(use_empty=True)
                        tile, stride = 160, 1440
                        scene, cam = _setup_overcast_scene(stride*len(cases),tile)
                        spacing = .222*stride/tile
                        for i,(path,tone) in enumerate(cases):
                            x = (i-3.5)*spacing-.045*math.sin(math.radians(yaw))
                            rig, meshes = _import_modular_instance(path)
                            colors["skin_tone"] = tones[f"tone_{tone}"]
                            _configure_instance(rig, meshes, gender, hair="buzz", colors=colors,
                                                shapes={"age_old":age}, covers=covers)
                            rig.data.pose_position = "REST"
                            rig.rotation_mode = "XYZ"
                            rig.rotation_euler.z = math.radians(yaw)
                            rig.location.x = x
                        cam.location = (0,-4,1.608 if gender=="m" else 1.625)
                        cam.rotation_euler = (math.pi/2,0,0)
                        cam.data.ortho_scale = spacing*len(cases)
                        for light in (0,1):
                            if light:
                                sun = bpy.data.objects["OvercastKey"]
                                sun.rotation_euler = (math.radians(62),0,math.radians(55))
                                sun.data.energy = 3.3
                                sun.data.angle = math.radians(5)
                            strip = _render_to_array(scene,tmp)
                            start = (stride-tile)//2
                            rows[light].append(np.concatenate([c[:,start:start+tile] for c in
                                                               np.split(strip,8,axis=1)],axis=1))
            for light,label in enumerate(("overcast","sun")):
                filename = ("20_compare_" if compare else "19_tones_")+label+".png"
                _save_array_png(np.concatenate(rows[light][::-1],axis=0), samples_dir / filename)
                log("Rendered",filename)
        colors.update(skin_tone=swatch("skin_tone")["tone_3"],hair_color=swatch("hair_color")["dark_brown"])

    keys = ("age_middle", "age_old")
    sheet("13_age_steps.png", [(glb_path, k, v, "buzz", "", "") for k in keys for v in (0, .5, 1)])
    if previous:
        sheet("14_age_comparison.png", [(path, k, 1, "buzz", "", "") for k in keys
                                        for path in (previous, glb_path)])
    sheet("15_age_parts.png", [(glb_path, k, 1, hair, beard, acc) for k in keys
                               for hair, beard, acc in (("buzz", "stubble", "glasses"),
                                                       ("short", "", "mask"), ("long", "full", ""))])
    if previous:
        for suffix, cases in (("a_fit", [("mask", 1), ("glasses", 1), ("", 1)]),
                              ("b_age", [("", .5), ("", 1)])):
            sheet("16"+suffix+".png", [(path, "age_old", v, "buzz", "", acc)
                                      for acc, v in cases for path in (previous, glb_path)],
                  angles=(0, 38, 90), crop=True)
        sheet("16c_long_hair.png", [(path,"age_old",1,"long","","glasses")
                                     for path in (previous,glb_path)], angles=(0,38,90), crop=True)
        sheet("18_collar_glasses.png", [(path,"age_old",0,"buzz","",acc)
              for path,acc in ((glb_path,""),(previous,"glasses"),(glb_path,"glasses"))],
              angles=(0,38,90),crop=True,portrait=True)
        sheet("21_frame_fit.png", [(path,key,1,hair,"","glasses") for key,hair in
              zip(("face_round","face_long","face_square","age_old"),("short","long","buzz","buzz")) for path in (previous,glb_path)],
              angles=(0,90),crop=True,portrait=True)
    colors["hair_color"] = swatch("hair_color")["gray"]
    for tone in (1,4,8):
        colors["skin_tone"] = swatch("skin_tone")["tone_"+str(tone)]
        sheet(f"17_age_tone_{tone}.png", [(glb_path,"age_old",v,"buzz","","") for v in (0,.5,1)],
              angles=(0,38,90),crop=True,portrait=True)
    from subprocess import run
    run(["magick","montage",*[str(samples_dir/f"17_age_tone_{t}.png") for t in (1,4,8)],
         "-geometry","420x850+0+0","-tile","3x1",str(samples_dir/"17_age_overview.png")],check=True)
    tmp.unlink()


def patch_posture(source, output, from_9d=False):
    """Edit private idle outputs in 9c or 9d, preserving even JSON padding."""
    raw = bytearray(source.read_bytes())
    size = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20+size])
    idle = next(a for a in doc["animations"] if a["name"] == "idle")
    nodes = {n["name"]: n for n in doc["nodes"]}
    chain = mixamo.POSTURE_CHAIN
    tracks = {}
    outputs = [s["output"] for a in doc["animations"] for s in a["samplers"]]
    for channel in idle["channels"]:
        target = channel["target"]
        name = doc["nodes"][target["node"]]["name"].removeprefix(mixamo.PREFIX)
        if name not in chain or (target["path"] != "rotation" and
                                 (name, target["path"]) != ("Hips", "translation")):
            continue
        key = "point" if target["path"] == "translation" else name
        sampler = idle["samplers"][channel["sampler"]]
        index = sampler["output"]
        acc = doc["accessors"][index]
        view = doc["bufferViews"][acc["bufferView"]]
        width = 3 if key == "point" else 4
        if (outputs.count(index) != 1 or acc["componentType"] != 5126 or
                acc["type"] != f"VEC{width}" or acc.get("byteOffset", 0) or
                acc["count"] != doc["accessors"][sampler["input"]]["count"] or
                view.get("byteStride", 4*width) != 4*width or view.get("buffer", 0) or
                sampler["input"] != idle["samplers"][0]["input"] or
                view["byteLength"] != acc["count"] * width * 4 or
                sum(a.get("bufferView")==acc["bufferView"] for a in doc["accessors"]) != 1):
            raise ValueError("Expected private packed 9c stream: " + key)
        tracks[key] = np.ndarray((acc["count"], width), "<f4", raw, 28+size+view["byteOffset"])

    # glTF Y-up to Blender Z-up. Joint offsets are constant on the 9c rig.
    to_z = Quaternion((1,0,0), math.pi/2)
    def world(frame=None):
        joints = {}
        for k, parent in chain.items():
            node = nodes[mixamo.bone(k)]
            x,y,z,w = node.get("rotation", (0,0,0,1)) if frame is None else tracks[k][frame]
            offset = Vector(node.get("translation", (0,0,0)))
            if parent is None and frame is not None:
                offset = Vector(tracks["point"][frame])
            pt, rot = joints[parent] if parent else (Vector(), to_z)
            joints[k] = pt + rot @ offset, rot @ Quaternion((w,x,y,z)).normalized()
        return joints

    rest, anchors = world(), {}
    spec = mixamo.MODULAR_CLIPS["idle"]["posture"]
    for frame in range(len(tracks["point"])):
        pose = world(frame)
        if from_9d:
            across = pose["LeftUpLeg"][0] - pose["RightUpLeg"][0]
            across.z = 0
            turns = {k: rotation for k, (_, rotation) in pose.items()}
            mixamo.refine_standing(spec["refine"], across.normalized(), turns)
        else:
            point, turns = mixamo.standing_pose(spec, rest, pose, anchors)
            tracks["point"][frame] = to_z.inverted() @ point
        for k, parent in chain.items():
            if from_9d and k not in ("Neck", "Head") and not k.endswith(("Shoulder", "Arm")):
                continue
            if k.endswith(mixamo.POSTURE_INPUTS):
                continue
            q = (turns[parent] if parent else to_z).inverted() @ turns[k]
            values = np.array((q.x,q.y,q.z,q.w))
            if np.dot(values, tracks[k][max(frame-1,0)]) < 0:
                values *= -1
            tracks[k][frame] = values
    output.write_bytes(raw)


# Round ten uses the exported rest surface, in glTF metres (X across, Y up, Z forward).
_Z_SIZE = 1024
_Z_PREFIX = "person_modular_zombie_"
_Z_BITES = {
    "a": [(.044, 1.514, .039), (-.454, 1.474, -.020)],
    "b": [(-.750, 1.485, -.066), (.112, .405, .018)],
    "c": [(.769, 1.489, -.055), (-.048, 1.511, .027)],
}


def _zombie_surfaces(path):
    doc, _ = parse_glb_json(path)
    raw = path.read_bytes()
    base = 28 + struct.unpack_from("<I", raw, 12)[0]

    def read(index, width):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        assert "byteStride" not in view and "sparse" not in a
        offset = base + view.get("byteOffset", 0) + a.get("byteOffset", 0)
        dtype = {5121:"u1", 5123:"<u2", 5125:"<u4", 5126:"<f4"}[a["componentType"]]
        return np.frombuffer(raw, dtype, a["count"] * width, offset)

    groups = defaultdict(list)
    heads = {}
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        name = node["name"]
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            mat = doc["materials"][prim["material"]]["name"]
            attr = prim["attributes"]
            if mat == "skin_aged":
                assert heads[name.replace("headaged", "head")] == attr["TEXCOORD_0"]
                continue
            if mat not in ("skin", "jacket", "pants", "shoes"):
                continue
            if name.startswith("body_head__"):
                heads[name] = attr["TEXCOORD_0"]
            xyz = read(attr["POSITION"], 3).reshape(-1, 3)
            uv = read(attr["TEXCOORD_0"], 2).reshape(-1, 2) * _Z_SIZE - .5
            tri = read(prim["indices"], 1).reshape(-1, 3)
            groups[mat].append((name, xyz, uv, tri))
    return groups


def _zombie_raster(parts):
    """Use one canonical surface on shared UVs. Keep both sexes for seam testing."""
    pos = np.zeros((_Z_SIZE, _Z_SIZE, 3), np.float32)
    valid = np.zeros(pos.shape[:2], bool)
    edges = {}
    pairs = []
    for name, xyz, uv, tri in sorted(parts, key=lambda p: p[0][-1]):
        keys = [tuple(v) for v in np.rint(xyz*1e5).astype(int)]
        for face in tri.tolist():
            for i, j in zip(face, face[1:] + face[:1]):
                if keys[i] > keys[j]:
                    i, j = j, i
                key = (name[-1], keys[i], keys[j])
                line = uv[[i,j]]
                other = edges.setdefault(key, line)
                if other is not line and np.max(abs(other-line)) > .1:
                    count = max(1, math.ceil(max(np.linalg.norm(l[1]-l[0]) for l in (line,other))))
                    t = ((np.arange(count)+.5)/count)[:,None,None]
                    both = np.stack((line,other))
                    pairs.append(both[:,0] + t*(both[:,1]-both[:,0]))
        # Vectorized barycentric interpolation at texel centres.
        for start in range(0, len(tri), 512):
            faces = tri[start:start+512]
            corners = uv[faces]
            lo = np.ceil(corners.min(1)).astype(int)
            size = np.floor(corners.max(1)).astype(int) - lo + 1
            counts = size.prod(1)
            fid = np.repeat(np.arange(len(faces)), counts)
            k = np.arange(len(fid)) - (counts.cumsum()-counts)[fid]
            x = lo[fid,0] + k % size[fid,0]
            y = lo[fid,1] + k // size[fid,0]
            a,b,c = corners[fid].transpose(1,0,2)
            def cross(p,q):
                return p[:,0]*q[:,1]-p[:,1]*q[:,0]
            v = np.stack((x,y),1)-a
            with np.errstate(invalid="ignore", divide="ignore"):
                u = cross(v,c-a)/cross(b-a,c-a)
                w = cross(b-a,v)/cross(b-a,c-a)
                ok = (u>=0) & (w>=0) & (u+w<=1)
            weights = np.stack((1-u[ok]-w[ok],u[ok],w[ok]),1)
            pos[y[ok],x[ok]] = np.einsum("ij,ijk->ik", weights, xyz[faces[fid[ok]]])
            valid[y[ok],x[ok]] = True
    return pos[valid], valid, np.concatenate(pairs)


def _zombie_marks(points, slot, variant, coarse, grain, fibre):
    """Project marks in rest-space mm. Depth selects the near surface, not a UV island."""
    x,y,z = points.T*1000
    rng = np.random.default_rng(4160+"abc".index(variant))
    fresh = np.zeros_like(x)
    aged = np.zeros_like(x)
    droplets = np.zeros_like(x)

    def dab(cx,cy,cz,rx,ry,depth,angle=0,opacity=.9,old=False,soak=False,drop=False):
        # Work locally so a spray of tiny flecks doesn't evaluate the entire atlas.
        reach = 2*max(rx,ry)+8
        mask = (abs(x-cx)<reach)&(abs(y-cy)<reach)&(abs(z-cz)<depth)
        dx,dy = x[mask]-cx,y[mask]-cy
        c,s = math.cos(angle),math.sin(angle)
        u,v = (c*dx+s*dy)/rx,(c*dy-s*dx)/ry
        g,f = grain[mask],fibre[mask]
        if soak:
            u += .65*coarse[mask]+.39*g
            v += .58*g+.24*f
        radius = np.sqrt(u*u+v*v)
        # A broad capillary fringe with short wicks along the yarn. Avoid holes in the core.
        r = radius + (.21 if soak else .10)*g + .14*f
        fade = np.clip((1.51-r)/1.04,0,1)
        alpha = fade*fade*(3-2*fade)*opacity*(1+.15*f+.12*g)
        alpha *= np.clip((1-abs(z[mask]-cz)/depth)*2.3,0,1)
        layer = droplets if drop else aged if old else fresh
        layer[mask] = np.maximum(layer[mask],alpha)

    def spray(cx,cy,cz,dx,dy,depth,scale=1):
        angle = math.atan2(dy,dx)
        for _ in range(42):
            t = rng.uniform(-.2,1)
            offset = rng.normal(0,(14+28*t)*scale)
            radius = rng.uniform(2.2,8.6)*scale*(1-.52*t)
            dab(cx+dx*t-offset*math.sin(angle),cy+dy*t+offset*math.cos(angle),
                cz,radius*rng.uniform(1,1.83),radius,depth,angle+rng.normal(0,.17),.94,
                drop=radius<4.2)

    def wipe(cx,cy,cz,dx,dy,depth,old=False,width=80,load=.86):
        # Swept contact in mm. The four pads overlap at the knuckles,
        # then lift at different distances along the curve.
        length = math.hypot(dx,dy)
        mask = (abs(x-cx)<abs(dx)+width)&(abs(y-cy)<abs(dy)+width)&(abs(z-cz)<depth)
        a,b = x[mask]-cx,y[mask]-cy
        along = (a*dx+b*dy)/length
        t = np.clip(along/length,0,1)
        cross = (b*dx-a*dy)/length - math.copysign(32,dx)*t*(1-t)
        g,f,h = grain[mask],fibre[mask],coarse[mask]
        cross += 4*h+2*g
        lateral = cross/width
        heel = np.minimum(along,0)/(.34*width)
        palm = np.hypot(2*lateral,heel)
        edge = .065*g+.075*f
        contact = np.clip((1.08-palm-edge)/.18,0,1)*np.clip((.46-t)/.14,0,1)
        lift = np.clip((t-.34)/.51,0,1)
        for offset,tip,radius in ((-.33,.76,.124),(-.11,.94,.14),(.11,1,.144),(.33,.86,.125)):
            centre = offset*(1+.19*lift)
            side = (lateral-centre)/(radius*(1-.36*lift))
            end = np.maximum(along-tip*length,0)/(.10*width)
            pad = np.clip((1.13-np.hypot(side,end)-edge)/.29,0,1)
            tail = np.clip((t-tip+.23)/.23,0,1)
            transfer = np.clip(1+tail*(1.7*f+.95*g-.65),0,1)
            contact = np.maximum(contact,pad*transfer*np.clip((t-.19)/.13,0,1))
        alpha = load*contact*(1-.30*t)*(1+.24*h+.19*g+.22*f)
        alpha *= np.clip((1-abs(z[mask]-cz)/depth)*2.3,0,1)
        layer = aged if old else fresh
        layer[mask] = np.maximum(layer[mask],alpha)

    def run(cx,cy,cz,length,drift,depth):
        for offset,ratio,width in ((0,1,5),(-14,.55,3.8),(19,.32,3)):
            h = length*ratio
            # Short, overlapping segments allow the rivulet to bend before it beads.
            for t in (.1,.32,.54,.76,.93):
                dab(cx+offset+drift*t*t*ratio,cy-h*t,cz,width*(1.6-t),h*.21,
                    depth,math.atan2(2*drift*t,length),.89)
            dab(cx+offset+drift*ratio,cy-h,cz,width,width*1.4,depth)

    if slot == "skin":
        # The arm axis is horizontal in the rest pose. Stop neck marks below the jaw.
        sign = -1 if variant=="b" else 1
        j = "abc".index(variant)
        wipe(sign*(514,592,453)[j],1462,-27,sign*82,(21,-17,9)[j],51,width=76,load=.52)
        spray(-sign*(637,502,572)[j],1468,-30,sign*68,(-14,22,-25)[j],48,.67)
        wipe(-sign*654,1467,-46,-sign*42,10,28,width=72,load=.42)
        dab(sign*33,1474,31,14,7,24,sign*.51,.69)
        spray(-sign*24,1470,35,(-17,16,28)[j],11,31,.43)
        spray(sign*36,1481,26,-sign*22,-18,27,.32)
        spray(sign*625,1475,-40,-sign*49,20,41,.43)
    elif slot == "jacket":
        if variant=="a":
            dab(100,1444,94,35,46,117,-.41,soak=True)
            run(98,1422,114,189,-24,101)
            spray(-287,1464,10,78,39,88)
            spray(-94,1210,114,130,-113,93)
            wipe(-126,1046,104,52,-43,98,True)
            dab(-75,1345,-110,37,29,81,old=True,soak=True)
            spray(-44,1330,-117,150,-78,77)
            wipe(546,1473,-65,68,13,106)
            dab(-98,1390,108,30,39,102,.55,.78,True,True)
            spray(-108,1372,114,98,-68,102,1.17)
            dab(107,1089,115,39,26,92,-.46,soak=True)
            spray(89,1076,114,-64,-104,98,.91)
            wipe(135,1190,-101,-97,-82,80,True)
            spray(-94,1005,-105,64,96,74)
            dab(-520,1468,-19,46,30,87,.24,soak=True)
            spray(274,1481,-15,82,-31,108,1.13)
        elif variant=="b":
            dab(-139,1200,79,39,49,93,.58,soak=True)
            dab(-98,1168,116,23,16,74,old=True,soak=True)
            dab(-147,1150,97,7,34,91,.16,.78,soak=True)
            wipe(115,1356,128,-53,-22,74,True,width=74)
            spray(88,1010,116,-162,-45,86)
            dab(276,1464,9,31,23,87,old=True,soak=True)
            wipe(118,1434,-111,-114,-73,89)
            dab(101,1036,-103,34,42,74,old=True,soak=True)
            spray(-461,1457,-42,-168,43,96)
            dab(-52,1450,109,34,29,94,.54,.85,True,True)
            spray(-72,1443,94,-93,-112,104,1.19)
            wipe(129,1170,108,-84,-49,96,width=76)
            spray(104,1197,115,-60,82,85)
            dab(-94,1221,-109,36,44,87,-.32,soak=True)
            run(-92,1214,-115,109,10,74)
            spray(-124,1241,-118,144,56,88,1.2)
            spray(-284,1477,6,82,-37,87)
            dab(578,1451,-26,38,26,94,old=True,soak=True)
        else:
            spray(90,1010,126,-211,100,99,1.34)
            spray(-50,979,127,176,-7,91)
            wipe(-103,1373,117,83,-94,87)
            dab(-109,1380,115,33,28,83,opacity=.54,old=True,soak=True)
            dab(-78,1398,115,12,27,83,.48,.49,old=True,soak=True)
            spray(127,1425,85,115,26,103)
            spray(-114,1416,-123,239,-160,86,1.46)
            spray(55,1294,-111,21,-128,75)
            wipe(-124,1133,-94,82,-33,86,True)
            dab(-306,1461,-53,21,34,117,soak=True)
            # A vertical drip in the rest pose turns across the lowered sleeve.
            wipe(-568,1492,-35,-64,-36,91,width=78)
            dab(75,1234,132,29,38,89,.56,.79,True,True)
            spray(61,1222,129,86,-64,99,1.19)
            dab(-117,1124,108,32,24,87,.42,soak=True)
            run(-119,1120,110,118,18,96)
            spray(-105,1126,110,71,72,87,.94)
            dab(32,1450,114,19,26,82,-.38,.76,True,True)
            spray(339,1461,-39,186,43,105,1.16)
            wipe(590,1492,-62,45,-28,103,True)
            dab(122,1004,-98,29,38,89,old=True,soak=True)
    elif slot == "pants":
        if variant=="a":
            dab(-108,855,105,29,36,68,old=True,soak=True)
            run(-107,850,91,106,15,72)
            spray(121,722,76,-55,-114,72)
            wipe(69,541,47,35,-48,50,True)
            spray(-109,214,32,26,-91,59)
            dab(92,805,-89,24,19,56,soak=True)
            spray(-124,844,96,66,-167,79,1.28)
            dab(94,742,86,33,39,64,.5,.82,True,True)
            wipe(-136,683,-70,52,-62,64)
            spray(104,795,-83,17,-132,55,1.13)
            dab(-93,515,43,31,35,68,.37,soak=True)
            run(-95,500,38,122,22,68)
            spray(130,380,-70,-48,-132,51,1.3)
            dab(90,143,36,36,27,59,old=True,soak=True)
            dab(121,590,-71,29,41,64,.5,.82,True,True)
            spray(-117,380,-71,51,-181,55,1.12)
        elif variant=="b":
            wipe(-142,571,54,45,-74,67)
            spray(-119,829,104,52,-142,69)
            dab(115,657,81,25,31,57,old=True,soak=True)
            wipe(74,860,-88,38,-46,62,True)
            dab(122,163,27,22,31,56,soak=True)
            dab(124,833,103,37,29,69,-.51,.82,True,True)
            spray(134,826,104,-61,-116,74,1.11)
            dab(-116,780,-78,24,33,57,.34,soak=True)
            spray(-116,763,-78,16,-134,66)
            spray(-102,493,43,31,-98,58,1.04)
            wipe(93,404,-72,28,-81,45,True)
            dab(-86,215,32,24,29,59,.42,.85,True,True)
            spray(114,189,35,-27,128,62)
        else:
            spray(95,854,104,-32,-176,73,1.22)
            wipe(-134,761,81,34,-57,73,True)
            dab(98,485,46,23,31,57,soak=True)
            spray(-96,690,-74,-34,-112,53)
            wipe(-128,208,25,25,-52,62)
            spray(-103,761,82,-18,-126,72,.9)
            dab(107,765,-79,26,29,63,.2,.8,True,True)
            spray(114,215,47,-24,-81,53,.93)
    else:
        if variant=="a":
            spray(-124,53,109,40,39,62,.72)
            dab(132,64,-91,16,19,36,old=True,soak=True)
            spray(125,64,101,-37,48,59,.83)
            dab(-100,96,-90,19,21,42,.4,soak=True)
            spray(114,159,-77,-38,35,46,.94)
        elif variant=="b":
            wipe(81,50,122,34,16,26,width=74,load=.46)
            spray(-131,113,-84,29,-68,51,.58)
            dab(-116,58,111,13,12,54,-.4,soak=True)
            spray(-119,64,104,36,65,62,.54)
            dab(120,102,-88,17,19,52,.48,.83,True,True)
            spray(98,84,-79,22,72,54,.66)
            spray(124,122,40,-23,75,64,.57)
            dab(-96,154,36,14,13,55,.56,.85,True,True)
            spray(-127,174,-71,45,62,49,.65)
        else:
            dab(-116,67,103,18,15,51,soak=True)
            spray(123,90,79,-41,-52,63,.65)
            dab(94,48,-90,14,12,36,old=True,soak=True)
            spray(-114,82,89,36,48,69,.88)
            spray(-96,89,-89,-29,-55,44,.8)
            spray(123,142,-76,9,48,48,.78)
    stain = np.maximum(fresh,aged)
    return np.clip(np.maximum(stain,droplets),0,1), aged>fresh, droplets>stain


def _zombie_paint(points, slot, variant):
    x,y,z = points.T
    i = "abc".index(variant)
    rng = np.random.default_rng(1037+i)
    grid = rng.random((64,64,64), dtype=np.float32)

    def noise(freq):
        coord = points*freq
        low = np.floor(coord).astype(int)
        frac = coord-low
        s = frac*frac*(3-2*frac)
        field = np.zeros_like(x)
        for corner in np.ndindex(2,2,2):
            field += grid[tuple(((low+corner)%64).T)] * np.prod(np.where(corner,s,1-s),1)
        return field-.5

    def sat(a):
        return np.clip(a,0,1)

    def spot(cx,cy,cz,rx,ry,rz):
        return np.exp(-((x-cx)/rx)**2-((y-cy)/ry)**2-((z-cz)/rz)**2)

    coarse, grain, fine = noise(16), noise(67), noise(222)
    broken = coarse*.85 + grain*.72 + fine*.51
    side = (1,-1,1)[i]
    height = np.zeros_like(x)
    if slot == "skin":
        # Subcutaneous discolouration stays below the opaque-mark threshold.
        face = (abs(x)<.081) & (y>1.49) & (z>.027)
        veins = np.exp(-((grain+.35*coarse+.09*fine)/.037)**2)
        dirt = (.17*sat(3*coarse+.25)+.09*veins) * np.where(face,.12,1.)
        under = (81,63,76)
        # Broken upper/lower margins, loaded on one side and a single off-axis run.
        u = abs(x)/.024
        mid = 1.534 - .002*u + .0017*grain
        edge = (.0055+.0007*i)*sat(1-u*u)
        lips = np.exp(-((abs(y-mid)-edge)/.0046)**2-((z-.085)/.017)**2)
        start,drift,length,width = ((.012,-.011,.034,.0058),(-.019,-.008,.025,.0047),
                                   (.003,.019,.031,.0067))[i]
        load = sat(.58+side*x*16+.49*grain+.58*fine)
        blood = lips*sat((1.21-u)*4)*load
        for sign in (-1,1):
            corner = spot(.023*sign,1.531,.079,.009,.007,.015)
            blood = np.maximum(blood,corner*sat(.63+.26*sign*side+broken))
        t = sat((1.53-y)/length)
        axis = start+drift*t**1.45+.005*grain+.002*fine
        run = spot(axis,1.53-.44*length,.077,width*(1-.55*t),.61*length,.024)
        blood = np.maximum(blood,run*sat(1.12+broken))*sat((1.548-y)*300)
        marks,_,_ = _zombie_marks(points,slot,variant,coarse,grain,fine)
        blood = np.maximum(blood,marks*np.where(abs(x)>.1,1,sat((1.49-y)*400)))
        hand = sat((abs(x)-.684)*13)
        blood = np.maximum(blood, hand*sat(.33+broken*1.95+.09*np.sign(x)*side))
        recent = np.zeros_like(x)
        for cx,cy,cz in _Z_BITES[variant]:
            palm = abs(cx)>.65
            dx = x-cx
            dy = (z-cz) if palm else (y-cy)
            depth = ((y-cy) if palm else (z-cz))/.027
            angle = rng.uniform(-.65,.65)
            c,s = math.cos(angle),math.sin(angle)
            width = rng.uniform(.019,.028)
            u = (dx*c+dy*s)/width + .11*grain
            v = (dy*c-dx*s)/rng.uniform(.012,.018) + .21*fine
            bruise = np.exp(-.74*(u*u+v*v)-depth**2)
            dirt = np.maximum(dirt, bruise*sat(.67+.38*broken))
            if palm:
                blood *= 1-.95*sat(bruise*2.4)
            # Offset the two jaws and vary missing teeth, spacing and pressure.
            wound = bruise*sat(.29+.51*broken)
            for sign in (-1,1):
                a = u+rng.uniform(-.16,.16)
                b = v-sign*(rng.uniform(.68,.92)-.32*a*a)-.19*grain
                arc = np.exp(-(b/.25)**2-depth**2)*sat((1.03-abs(a))*4)
                teeth = np.zeros_like(x)
                for center in np.linspace(-.81,.81,rng.integers(5,8)):
                    if rng.random()<.14:
                        continue
                    d = (a-center+rng.uniform(-.07,.07))/rng.uniform(.105,.235)
                    teeth += np.exp(-d*d-((b+rng.uniform(-.18,.18))/.24)**2-depth**2)
                wound += arc*sat(.36+broken)+teeth*1.27
                height += .19*arc-.78*teeth
            blood = np.maximum(blood,sat(wound))
            recent = np.maximum(recent,sat(bruise*2.4))
    else:
        under = (87,65,46)
        if slot == "jacket":
            hem = sat((1.08-y)*7)+sat((abs(x)-.52)*7)
        elif slot == "pants":
            hem = sat((.31-y)*6)+spot(np.sign(x)*.11,.52,.08,.105,.12,.1)
            hem += .7*np.exp(-((y-.815)/.055)**2)
        else:
            hem = sat((.204-y)*6)
        dirt = sat(.16+.34*hem+broken*.99)*.84
        # Longer capillary fibres along the body and along the outstretched sleeves.
        fibre = noise(np.array([295,69,167],np.float32))
        if slot=="jacket":
            fibre = np.where(abs(x)>.22,noise(np.array([69,295,167],np.float32)),fibre)
        blood,old,drop = _zombie_marks(points,slot,variant,coarse,grain,fibre)
    if slot == "skin":
        red = np.array((111,19,20)) + (grain*57+fine*43-coarse*31)[:,None]*[1,.32,.28]
        # Preserve the entire lower face and the colour near the bites.
        red += (1-np.maximum(face,recent))[:,None]*[-19,3,1]
    else:
        edge = np.exp(-((blood-.48)/.19)**2)
        base = np.where(old[:,None],[55,23,17],[70,24,18])
        base = np.where(drop[:,None],[111,21,17],base)
        red = base+(coarse*24+grain*19+fibre*15-edge*21)[:,None]*[1,.36,.28]
    alpha = blood+dirt*(1-blood)
    rgb = np.array(under)+(red-under)*(blood/np.maximum(alpha,1e-6))[:,None]
    return np.column_stack((rgb,alpha*255,height)).astype(np.float32)


def _zombie_pad(values, valid, pairs):
    tex = np.zeros((*valid.shape,5),np.float32)
    tex[valid] = values
    filled = valid.copy()
    for _ in range(5):
        old = filled.copy()
        for shift in (-1,1):
            for axis in (0,1):
                mask = ~filled & np.roll(old,shift,axis)
                y,x = np.where(mask)
                tex[y,x] = tex[(y-shift*(axis==0))%_Z_SIZE,(x-shift*(axis==1))%_Z_SIZE]
                filled[mask] = True
    # Reconcile bilinear footprints across splits, including narrow UV islands.
    ij = np.floor(pairs).astype(int)
    fx,fy = np.moveaxis(pairs-ij,-1,0)
    weights = np.stack(((1-fx)*(1-fy),fx*(1-fy),(1-fx)*fy,fx*fy),2)
    idx = (ij[:,:,1]*_Z_SIZE+ij[:,:,0])[:,:,None] + [0,1,_Z_SIZE,_Z_SIZE+1]
    ids, inv = np.unique(idx.ravel(),return_inverse=True)
    inv = inv.reshape(idx.shape)
    pixels = tex.reshape(-1,5)
    data = pixels[ids]
    norm = np.bincount(inv.ravel(),weights.ravel())[:,None]
    for _ in range(48):
        samples = np.einsum("ijk,ijkl->ijl",weights,data[inv])
        err = samples.mean(1,keepdims=True)-samples
        for c in range(5):
            data[:,c] += .94*np.bincount(inv.ravel(),(weights*err[:,:,c,None]).ravel())/norm[:,0].clip(1e-6)
        # Solve inside the representable PNG gamut. Clipping only at export
        # can undo the match on small islands with shared filter footprints.
        np.clip(data[:,:4],0,255,out=data[:,:4])
    # Prioritise outliers on crowded shoe seams without smoothing whole islands.
    for _ in range(40):
        samples = np.einsum("ijk,ijk->ij",weights,data[:,3][inv])
        active = abs(samples[:,0]-samples[:,1])>5
        if not active.any():
            break
        w = weights[active]
        indices = inv[active].ravel()
        delta = samples[active].mean(1,keepdims=True)-samples[active]
        change = np.bincount(indices,(w*delta[:,:,None]).ravel(),minlength=len(ids))
        data[:,3] += .62*change/np.bincount(indices,w.ravel(),minlength=len(ids)).clip(1e-6)
        np.clip(data[:,3],0,255,out=data[:,3])
    pixels[ids] = data
    alpha = np.rint(tex[:,:,3]).clip(0,255)/255
    a,b = np.einsum("ijk,ijk->ij",weights,alpha.ravel()[idx]).T
    diff = abs(a-b)
    return tex, dict(samples=len(diff), median=float(np.median(diff)), maximum=float(diff.max()))


def _zombie_bake(path):
    from subprocess import run
    folder = path.parent
    def save(name, values):
        fmt = "rgba" if values.shape[2]==4 else "rgb"
        target = folder/(_Z_PREFIX+name)
        run(["magick","-size","1024x1024","-depth","8",fmt+":-","-strip","-quality","96",
             ("PNG32:" if fmt=="rgba" else "JPEG:")+str(target)], check=True,
            input=np.rint(values).clip(0,255).astype(np.uint8).tobytes())
        return target.name

    tones = dict(parse_tres_colors(APPEARANCE_DIR/"skin_tone.tres"))
    def pale(c):
        lum = np.dot(c,[.2126,.7152,.0722])
        return np.round(.22*np.array(c)+.61*lum+[.117,.154,.155],6).tolist()
    info = dict(schema_version=1, space="sRGB 0..1",
                rule="Y=dot(rgb,[0.2126,0.7152,0.0722]); zombie=0.22*rgb+0.61*Y+[0.117,0.154,0.155]",
                skin_tone={k:pale(v) for k,v in tones.items()},
                blend="linear mix(base * tint, detail.rgb, detail.a); same alpha for tangent normal",
                patterns={k:dict(bites_gltf_m=v) for k,v in _Z_BITES.items()})
    eye = run(["magick",str(folder/"person_modular_tex_eye_albedo.jpg"),"-depth","8","rgb:-"],
              capture_output=True,check=True).stdout
    rgb = np.frombuffer(eye,np.uint8).reshape(1024,1024,3)
    # Keep the film's luminance. Only the iris carries a trace of the
    # original brown through the neutral veil. Leave a margin for JPEG.
    mean = rgb.mean(2)
    weights = [.2126,.7152,.0722]
    lum = rgb @ weights
    iris = np.clip((145-mean)/65,0,1)
    pupil = np.clip((22-mean)/9,0,1)
    sclera = .69*lum+.24*mean
    veil = np.dot([147,171,178],weights)+pupil*np.dot([11,-2,-6],weights)
    film = .61*lum+.08*mean+.31*veil
    value = sclera+(film-sclera)*iris
    warmth = np.clip((rgb[:,:,0].astype(float)-rgb[:,:,2])/90,0,1)
    y,x = np.ogrid[:_Z_SIZE,:_Z_SIZE]
    radius = np.minimum(np.hypot(x-721,y-305),np.hypot(x-298,y-727))
    ring = np.clip((radius-38)/12,0,1)*np.clip((124-radius)/15,0,1)
    brown = ring*(.081+.065*warmth)*value
    eye_rgb = value[:,:,None]+brown[:,:,None]*[.54,-.11,-.46]
    info["eye"] = save("eye_albedo.jpg",eye_rgb)
    for slot,parts in _zombie_surfaces(path).items():
        points,valid,pairs = _zombie_raster(parts)
        for variant,entry in info["patterns"].items():
            values = _zombie_paint(points,slot,variant)
            tex,seam = _zombie_pad(values,valid,pairs)
            stem = variant+"_"+slot
            record = dict(albedo=save(stem+"_albedo.png",tex[:,:,:4]),seam=seam)
            if slot=="skin":
                normal = height_to_normal(tex[::-1,:,4],1.15)[::-1,:,:3]
                record["normal"] = save(stem+"_normal.jpg",normal*255)
                x,y,z = points.T
                face = (abs(x)<.075)&(y>=1.49)&(y<1.71)&(z>.034)
                chin = face & (y<1.553)&(abs(x)<.049)
                masks = dict(skin=valid[valid],face=face,chin=chin,rest=face&~chin,hands=abs(x)>.685)
                opaque = np.rint(tex[:,:,3][valid])>76.5
                record["coverage_gt_0_3"] = {k:float(opaque[m].mean()) for k,m in masks.items()}
            entry[slot] = record
            print(stem,record,flush=True)
    (folder/"person_modular_zombie.json").write_text(json.dumps(info,indent=2)+"\n",encoding="utf8")
    return info


def _zombie_detail(meshes, folder, info, variant):
    """Mix the untinted detail after the living material's colour multiplier."""
    copies = {}
    for obj in meshes.values():
        if obj.hide_render:
            continue
        for index,mat in enumerate(obj.data.materials):
            slot = mat.name.split(".")[0].replace("skin_aged","skin")
            if slot not in ("skin","jacket","pants","shoes","eye"):
                continue
            if mat in copies:
                obj.data.materials[index] = copies[mat]
                continue
            copy = copies[mat] = mat.copy()
            obj.data.materials[index] = copy
            tree = copy.node_tree
            def texture(file, normal=False):
                node = tree.nodes.new("ShaderNodeTexImage")
                node.image = bpy.data.images.load(str(folder/file),check_existing=True)
                if normal:
                    node.image.colorspace_settings.name = "Non-Color"
                return node
            base = next(n for n in tree.nodes if n.type=="BSDF_PRINCIPLED").inputs["Base Color"]
            if slot=="eye":
                tree.links.new(texture(info["eye"]).outputs["Color"],base)
                continue
            files = info["patterns"][variant][slot]
            detail = texture(files["albedo"])
            def overlay(target, source):
                mix = tree.nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                tree.links.new(detail.outputs["Alpha"],mix.inputs["Factor"])
                tree.links.new(target.links[0].from_socket,mix.inputs["A"])
                tree.links.new(source.outputs["Color"],mix.inputs["B"])
                tree.links.new(mix.outputs["Result"],target)
            overlay(base,detail)
            if slot=="skin":
                normal = next(n for n in tree.nodes if n.type=="NORMAL_MAP")
                overlay(normal.inputs["Color"],texture(files["normal"],True))


def _zombie_render(opts, info):
    from subprocess import run
    tmp = ROOT/".tmp_r10e"
    tmp.mkdir(exist_ok=True)
    folder = opts.out.parent
    covers = load_cover_table(opts.cover_json)["covers"]
    opts.samples.mkdir(exist_ok=True,parents=True)
    palette = {k:dict(parse_tres_colors(APPEARANCE_DIR/(k+".tres")))
               for k in ("skin_tone","hair_color","top_color","bottom_color")}

    def sheet(filename, layouts, close=False, comparison=False, crops=False, eyes=False):
        rows = []
        # Limit EEVEE readback and rig copies to half a comparison row.
        halves = [(g,y,part,crop) for g,y,c in layouts
                  for crop in (("UPPER","LOWER") if crops else ("",))
                  for part in (c[:len(c)//2],c[len(c)//2:])]
        for r,(gender,yaw,cases,crop) in enumerate(halves):
            bpy.ops.wm.read_factory_settings(use_empty=True)
            width,height = (352,432) if close else (288,704)
            span = .341 if close else 1.96
            center = (1.627 if gender=="m" else 1.641) if close else .91
            if eyes:
                height,span = 168,.074
            if crop:
                width,height = 568,640
                span,center = (.92,1.225) if crop=="UPPER" else (1.07,.495)
            # Keep horizontal camera fit on the two-person comparison strips.
            stride = width*2 if close else max(width, math.ceil(height/len(cases)))
            step = span*stride/height
            scene,cam = _setup_overcast_scene(stride*len(cases),height)
            labels = []
            for col,(tone,variant,long) in enumerate(cases):
                x = (col-(len(cases)-1)/2)*step
                rig,meshes = _import_modular_instance(opts.out,(x,0,0),yaw)
                key = "tone_"+str(tone)
                colors = dict(skin_tone=(info if variant else palette)["skin_tone"][key],
                              hair_color=palette["hair_color"]["dark_brown"],
                              top_color=palette["top_color"]["gray" if long else "blue"],
                              bottom_color=palette["bottom_color"]["charcoal"])
                _configure_instance(rig,meshes,gender,hair="crop" if gender=="m" else "parted",
                                    top="jacket" if long else "tee",bottom="pants" if long else "shorts",
                                    shoes="boots" if long else "sneakers",covers=covers,colors=colors,
                                    clip="idle")
                rig.rotation_mode = "XYZ"
                rig.rotation_euler.z = math.radians(yaw)
                if variant:
                    source = opts.round_ten_backup if comparison and col==0 else folder
                    _zombie_detail(meshes,source,info,variant)
                state = "Z-"+variant.upper() if variant else "ALIVE"
                if comparison:
                    state = "R10D" if col==0 else "R10E"
                label = f"{gender.upper()}   T{tone}   {state}   {yaw:03d}"
                if filename.startswith("35"):
                    label = f"{gender.upper()}   {'JACKET' if long else 'TEE'}   {state}   {yaw:03d}"
                if crop:
                    outfit = "JACKET / PANTS" if long else "TEE / SHORTS"
                    label = f"M T4   {outfit}   {state}   {crop}   {'BACK' if yaw else 'FRONT'}"
                labels.extend(["-fill","#efb195" if variant else "#c0e0e5",
                               "-annotate",f"+{col*width+22}+28",label])
            cam.location = (0,-5,center)
            cam.rotation_euler = (math.pi/2,0,0)
            cam.data.ortho_scale = step*len(cases)
            strip = _render_to_array(scene,tmp/"row.png")
            start = (stride-width)//2
            row = tmp/f"strip{r}.png"
            _save_array_png(np.concatenate([cell[:,start:start+width] for cell in
                                            np.split(strip,len(cases),axis=1)],axis=1),row)
            run(["magick",str(row),"-background","#17212a","-splice","0x42","-font","Arial-Bold",
                 "-pointsize","18",*labels,str(row)],check=True)
            if r%2:
                joined = tmp/f"joined{r}.png"
                run(["magick",str(tmp/f"strip{r-1}.png"),str(row),"+append",str(joined)],check=True)
                rows.append(str(joined))
        target = (tmp if comparison else opts.samples)/filename
        run(["magick",*rows,"-append","-strip",str(target)],check=True)
        print("Rendered",filename,flush=True)

    pairs = [(t,v,False) for t in (1,4,7,8) for v in ("","a")]
    sheet("36_zombie_face_closeup.png",[(g,0,pairs[j:j+4]) for g in "mf" for j in (0,4)],True)
    sheet("34_zombie_alive_vs_zombie.png",[(g,y,pairs) for g in "mf" for y in (0,38)])
    patterns = [(4,v,long) for long in (False,True) for v in "abc"]
    sheet("35_zombie_patterns.png",[(g,y,patterns) for g in "mf" for y in (0,180)])
    sheet("38_zombie_stains_closeup.png",[("m",y,patterns) for y in (0,180)],crops=True)
    if opts.round_ten_backup:
        # Each half-row contains the same person with the two texture sets.
        cases = [(t,"a",False) for t in (1,8) for _ in range(2)]
        rows = []
        for gender in "mf":
            for view in ("body","face","eyes"):
                name = f"compare_{gender}_{view}.png"
                sheet(name,[(gender,0,cases)],view!="body",comparison=True,eyes=view=="eyes")
                rows.append(str(tmp/name))
        run(["magick","(","(",rows[0],"-resize","1408x",")",*rows[1:3],"-append",")",
             "(", "(",rows[3],"-resize","1408x",")",*rows[4:],"-append",")","+append","-strip",
             str(opts.samples/"40_zombie_r10d_vs_r10e.png")],check=True)


# Round eleven. Use the imported skeleton for retargeting and surface measurements
# only. Re-exporting the scene would rewrite the existing animation and mesh data.
_R11_SHAPES = ("base", "body_muscle1", "body_heavy1")
_R11_OLD = REF_PERSON_GLB.with_name("zombie.glb")


def _r11_body(objects, case):
    for obj in objects:
        for name in BODY_ENDPOINTS:
            obj.data.shape_keys.key_blocks[name].value = BODY_CASES[case].get(name, 0.)


def _r11_points(obj, deps):
    # R10 meshes are untransformed children of the rig.
    vertices = obj.evaluated_get(deps).data.vertices
    coords = np.empty(len(vertices)*3, np.float32)
    vertices.foreach_get("co", coords)
    return coords.reshape(-1, 3)


def _r11_floor(rig, frames, spec):
    surfaces = [o for o in rig.children if o.type == "MESH" and
                o.name.startswith(("shoes_", "body_", "top_", "bottom_", "hair_crop", "hair_parted"))
                and not o.name.startswith(("body_headaged", "body_foot"))]
    floor = np.full(len(frames), np.inf)
    for case in _R11_SHAPES:
        _r11_body(surfaces, case)
        for i in frames:
            bpy.context.scene.frame_set(i)
            deps = bpy.context.evaluated_depsgraph_get()
            floor[i] = min(floor[i], min(_r11_points(o, deps)[:,2].min() for o in surfaces))
    lift = spec["ground_margin"] - floor
    if spec["flight"]:
        lift = np.maximum(lift, 0.)
    return lift


def _r11_turn(joint, axis, angle):
    basis = joint.matrix.to_quaternion()
    return (joint.rotation_quaternion @ basis.inverted() @ Quaternion(axis, angle) @ basis).normalized()


def _r11_spread(rig, frames, spec):
    """Open each arm relative to the shoulder line, including when bent over."""
    bones = rig.pose.bones
    turns = []
    for i in frames:
        bpy.context.scene.frame_set(i)
        left, right = [bones[mixamo.bone(side+"Arm")] for side in mixamo.SIDES]
        across = (left.head-right.head).normalized()
        for side, arm, outward in zip(mixamo.SIDES, (left, right), (across, -across)):
            hand = bones[mixamo.bone(side+"Hand")].head
            degrees = spec["spread"]
            if "face_clearance" in spec:
                far, near, extra = spec["face_clearance"]
                distance = (hand-bones[mixamo.bone("Head")].head).length
                degrees += extra*min(1., max(0., (far-distance)/(far-near)))
            if "fade" in spec:
                start, end = spec["fade"]
                degrees *= min(1., max(0., (end-i)/(end-start)))
            # A non-normalized cross product attenuates the turn for outstretched arms.
            axis = (hand-arm.head).normalized().cross(outward)
            if axis.length > 1e-6:
                turns.append((i, arm, _r11_turn(arm, axis.normalized(), math.radians(degrees)*axis.length)))
    for frame, joint, turn in turns:
        joint.rotation_quaternion = turn
        joint.keyframe_insert(data_path="rotation_quaternion", frame=frame)



def _r11_settle(rig, frames, spec, lift):
    """Lower unsupported extremities on the prone body, without horizontal root motion."""
    # Hands are in body_head. Use rest X to keep left/right labels as the body rolls.
    parts = []
    for obj in rig.children:
        if obj.name.startswith(("shoes_", "body_head__")):
            limb = "Leg" if obj.name.startswith("shoes_") else "Arm"
            x = np.array([v.co.x for v in obj.data.vertices])
            limit = 0. if limb == "Leg" else .685
            parts.append((obj, limb, x > limit, x < -limit))
    _r11_body([o for o, *_ in parts], "base")
    turns = []
    for i in frames:
        blend = 1.
        if "blend" in spec:
            start, end = spec["blend"]
            t = min(1., max(0., (i-start)/(end-start)))
            blend = t*t*(3-2*t)
        if not blend:
            continue
        bpy.context.scene.frame_set(i)
        deps = bpy.context.evaluated_depsgraph_get()
        contacts = defaultdict(list)
        for obj, limb, left, right in parts:
            points = _r11_points(obj, deps)
            contacts["Left", limb].append(points[left])
            contacts["Right", limb].append(points[right])
        for (side, limb), arrays in contacts.items():
            joint = rig.pose.bones[mixamo.bone(side+limb)]
            end = rig.pose.bones[mixamo.bone(side+("Foot" if limb=="Leg" else "Hand"))]
            reach = end.head - joint.head
            reach.z = 0
            if reach.length < .1:
                continue
            axis = reach.normalized().cross(Vector((0,0,-1)))
            # Find the largest downward rotation before a shoe or finger touches.
            rel = np.concatenate(arrays) - np.array(joint.head)
            along = rel @ np.array(reach.normalized())
            low, high = 0., math.radians(spec["settle"][limb])
            for _ in range(12):
                mid = (low+high)*.5
                z = rel[:,2]*math.cos(mid) - along*math.sin(mid) + joint.head.z + lift[i]
                if z.min() < spec["ground_margin"]:
                    high = mid
                else:
                    low = mid
            turns.append((i, joint, _r11_turn(joint, axis, low*blend)))
    # Sample the whole unmodified action before inserting any intermediate keys.
    for frame, joint, turn in turns:
        joint.rotation_quaternion = turn
        joint.keyframe_insert(data_path="rotation_quaternion", frame=frame)



def add_zombie_clips(source, output, directory, clips=mixamo.MODULAR_ZOMBIE_CLIPS):
    """Append new packed time/rotation/translation streams to an R10 GLB."""
    doc, _ = parse_glb_json(source)
    raw = source.read_bytes()
    data = bytearray(raw[28 + struct.unpack_from("<I", raw, 12)[0]:])
    names = [a["name"] for a in doc["animations"]]
    if set(names) & set(clips) or not set(mixamo.MODULAR_CLIPS) <= set(names) or len(data) != doc["buffers"][0]["byteLength"]:
        raise ValueError("Expected the modular GLB with 11 human clips and without the new ones")
    nodes = {n["name"]: i for i,n in enumerate(doc["nodes"])}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = mixamo.FPS
    bpy.ops.import_scene.gltf(filepath=str(source.resolve()))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    rig.animation_data_clear()
    bpy.ops.object.select_all(action="DESELECT")
    mixamo.retarget(rig, clips, directory.resolve())

    def stream(values, kind):
        arr = np.asarray(values, "<f4")
        if not np.isfinite(arr).all():
            raise ValueError("Non-finite zombie sampler")
        acc = dict(bufferView=len(doc["bufferViews"]), componentType=5126, type=kind, count=len(arr))
        if kind == "SCALAR":
            acc.update(min=[float(arr[0])], max=[float(arr[-1])])
        doc["accessors"].append(acc)
        doc["bufferViews"].append(dict(buffer=0, byteOffset=len(data), byteLength=arr.nbytes))
        data.extend(arr.tobytes())
        return len(doc["accessors"])-1

    # Undo the importer's bone-axis choices using each joint's world rest frame.
    to_z = Quaternion((1,0,0), math.pi/2)
    bones = [b for b in rig.data.bones if b.name.startswith(mixamo.PREFIX)]
    bind, axes = {}, {}
    hips = mixamo.bone("Hips")
    for bone in bones:
        parent = bind[bone.parent.name] if bone.parent else to_z
        x,y,z,w = doc["nodes"][nodes[bone.name]].get("rotation", (0,0,0,1))
        bind[bone.name] = parent @ Quaternion((w,x,y,z)).normalized()
        axes[bone.name] = bone.matrix_local.to_quaternion().inverted() @ bind[bone.name]
    for clip, spec in clips.items():
        action = bpy.data.actions[clip]
        rig.animation_data.action = action
        frames = range(round(action.frame_range.y)+1)
        if spec.get("spread"):
            _r11_spread(rig, frames, spec)
        lift = _r11_floor(rig, frames, spec)
        if spec.get("settle"):
            _r11_settle(rig, frames, spec, lift)
            lift = _r11_floor(rig, frames, spec)
        log("LIFT_MM", clip, round(lift.min()*1000, 3), round(lift.max()*1000, 3))
        times = stream(np.arange(len(frames))/mixamo.FPS, "SCALAR")
        tracks = {b.name: [] for b in bones}
        positions = []
        for i in frames:
            bpy.context.scene.frame_set(i)
            world = {}
            for bone in bones:
                name = bone.name
                pose = rig.pose.bones[name].matrix
                world[name] = pose.to_quaternion() @ axes[name]
                parent = world[bone.parent.name] if bone.parent else to_z
                q = (parent.inverted() @ world[name]).normalized()
                values = np.array((q.x,q.y,q.z,q.w))
                if i and np.dot(values, tracks[name][-1]) < 0:
                    values *= -1
                tracks[name].append(values)
                if name == hips:
                    p = pose.translation
                    positions.append((p.x, p.z + lift[i], -p.y))
        channels, samplers = [], []
        for name, values in [*tracks.items(), (hips, positions)]:
            path = "translation" if values is positions else "rotation"
            channels.append(dict(sampler=len(samplers), target=dict(node=nodes[name], path=path)))
            samplers.append(dict(input=times, output=stream(values, "VEC3" if values is positions else "VEC4")))
        doc["animations"].append(dict(name=clip, channels=channels, samplers=samplers))
    _write_people(output, doc, data)



def _r11_samples(path):
    doc, _ = parse_glb_json(path)
    samples = {}
    for anim in doc["animations"]:
        if anim["name"] in mixamo.MODULAR_ZOMBIE_CLIPS:
            time = doc["accessors"][anim["samplers"][0]["input"]]
            end = round(time["max"][0]*mixamo.FPS)
            samples[anim["name"]] = (0, end//2 if end > 1 else .5, end)
    if samples.keys() != mixamo.MODULAR_ZOMBIE_CLIPS.keys():
        raise ValueError("Missing zombie actions")
    return samples


def _r11_pokes(path, cover, samples):
    # Batch by action to bound the evaluated-mesh cache.
    for name, frames in samples.items():
        report = run_penetration_check(path, cover, [(name, f) for f in frames], fps=mixamo.FPS)
        for f in frames:
            cases = [v for row in report["rows"] for key,v in row["frames"].items()
                     if key.endswith(f"/{name}@{f}")]
            log("R11_RAY", name, f, sum(bool(v["verts_over_1mm"]) for v in cases),
                len(cases), max(v["max_mm"] for v in cases))



def _r11_render(opts):
    """One synchronized frame per strip so every rig uses the same scene time."""
    from subprocess import run
    tmp = ROOT / ".tmp_r11"
    tmp.mkdir(exist_ok=True)
    opts.samples.mkdir(exist_ok=True, parents=True)
    folder = opts.out.parent
    info = load_cover_table(folder / "person_modular_zombie.json")
    covers = load_cover_table(opts.cover_json)["covers"]
    palette = {k: dict(parse_tres_colors(APPEARANCE_DIR/(k+".tres")))
               for k in ("hair_color", "top_color", "bottom_color")}
    shots = dict(idle=65, walk=31, run=5, attack=11, hit=9, die=48, lie=1, crawl=77, bite=104)

    def strip(name, compare=False):
        frame = shots[name]
        bpy.ops.wm.read_factory_settings(use_empty=True)
        wide = name in ("lie", "crawl", "bite") or compare
        cell = 800 if wide else 400
        height = 340 if name in ("lie", "crawl") else 510 if name=="bite" else 600
        if compare and name!="crawl":
            height = 780
        cases = [("old", True), ("m", True), ("f", True)] if compare else [
            ("m", False), ("f", False), ("m", True), ("f", True)]
        width = cell*len(cases)
        scene, cam = _setup_overcast_scene(width, height)
        scene.render.fps = mixamo.FPS
        actors = []
        for gender, jacket in cases:
            if gender == "old":
                rig, meshes = _sample_template(_R11_OLD)
                meshes["body"].hide_render = meshes["body"].hide_viewport = False
                rig.animation_data.action = next(t.strips[0].action for t in rig.animation_data.nla_tracks
                                                 if t.name == name)
                label = "ORIGINAL"
            else:
                rig, meshes = _import_modular_instance(opts.out)
                colors = dict(skin_tone=info["skin_tone"]["tone_4"],
                              hair_color=palette["hair_color"]["dark_brown"],
                              top_color=palette["top_color"]["gray" if jacket else "blue"],
                              bottom_color=palette["bottom_color"]["charcoal"])
                _configure_instance(rig, meshes, gender, hair="crop" if gender=="m" else "parted",
                                    top="jacket" if jacket else "tee", bottom="pants" if jacket else "shorts",
                                    shoes="boots" if jacket else "sneakers", colors=colors, covers=covers,
                                    clip="zombie_"+name, frame=frame)
                _zombie_detail(meshes, folder, info, "a")
                label = ("MODULAR   " if compare else "") + gender.upper() + ("   JACKET" if jacket else "   TEE")
            rig.rotation_mode = "XYZ"
            rig.rotation_euler.z = math.radians(75 if compare else 90)
            actors.append((rig, meshes, label))
        scene.frame_set(frame)
        bpy.context.view_layer.update()
        deps = bpy.context.evaluated_depsgraph_get()
        bounds = []
        for rig, meshes, label in actors:
            pts = np.concatenate([_r11_points(o, deps) for o in meshes.values() if not o.hide_render])
            world = pts @ np.array(rig.matrix_world.to_3x3()).T
            bounds.append((world[:,0].min(), world[:,0].max(), world[:,2].max()))
        span = max(max(hi-lo+.14, (top+.16)*cell/height) for lo,hi,top in bounds)
        labels = ["-fill", "#f5b599", "-annotate", "+26+33", f"{name.upper()}    /    F{frame:03}"]
        for col, ((rig, _, label), (lo, hi, _)) in enumerate(zip(actors, bounds)):
            rig.location.x = (col-(len(cases)-1)/2)*span - (lo+hi)/2
            inset = 320 if compare else 158
            labels.extend(["-fill", "#cee1e9", "-annotate", f"+{(col+1)*cell-inset}+33", label])
        cam.data.ortho_scale = span*len(cases)
        # A shallow downward angle reveals ground contact and the cast shadows.
        pitch = math.radians(4)
        bpy.data.objects["Ground"].scale *= 2
        cam.location = (0, -6, span*height/cell/2-.085+6*math.tan(pitch))
        cam.rotation_euler = (math.pi/2-pitch, 0, 0)
        file = tmp / (("old_" if compare else "new_")+name+".png")
        scene.render.filepath = str(file)
        bpy.ops.render.render(write_still=True)
        run(["magick", str(file), "-background", "#19252f", "-splice", "0x50", "-font", "Arial-Bold",
             "-pointsize", "22", *labels, str(file)], check=True)
        return str(file)

    rows = []
    for a,b in (("idle","walk"), ("run","attack"), ("hit","die")):
        row = tmp / (a+"_"+b+".png")
        run(["magick", strip(a), strip(b), "+append", str(row)], check=True)
        rows.append(str(row))
    rows += [strip(k) for k in ("lie","crawl","bite")]
    run(["magick", *rows, "-append", "-strip", str(opts.samples/"41_zombie_clips_keyframes.png")], check=True)
    pairs = [strip(k, True) for k in ("walk","attack","crawl")]
    run(["magick", *pairs, "-append", "-strip", str(opts.samples/"42_zombie_vs_old_zombie.png")], check=True)



def _r11_contacts(meshes, points, gender):
    """BVH overlap per posed pair. Split at rest, excluding the shoulder seam."""
    trees = {}
    for name, coords in points.items():
        if not name.endswith("__"+gender) or name.startswith("shoes_"):
            continue
        mesh = meshes[name].data
        faces = np.array([tuple(f.vertices) for f in mesh.polygons])
        x = abs(np.array([v.co.x for v in mesh.vertices])[faces].mean(1))
        def add(key, triangles):
            trees[key] = BVHTree.FromPolygons(coords, triangles, all_triangles=True)
        key = name[:-3]
        if key == "body_head":
            add("hands", faces[x > .685])
            add("head", faces[x < .162])
        elif key == "body_torso":
            add(key, faces[x < .162])
        else:
            add(key, faces)
            if key.startswith("top_"):
                add(key+"_core", faces[x < .162])
            if key == "body_forearm":
                add("arms", faces[x > .219])

    def hits(key, others):
        return [other for other in others if trees[key].overlap(trees[other])]
    body = ["head", "body_torso", "body_waist", "body_thigh", "body_shin"]
    bottoms = ["bottom_shorts", "bottom_pants"]
    return dict(hand_body=hits("hands", body), arm_body=hits("arms", body),
                hand_cloth=hits("hands", ["top_tee", "top_jacket"]+bottoms),
                arm_cloth=hits("arms", ["top_tee_core", "bottom_shorts"]),
                tee=hits("top_tee", ["bottom_shorts"]), jacket=hits("top_jacket", ["bottom_pants"]))


def _r11_motion(path, samples):
    """Measure the imported result, including all integer frames for ground and slip."""
    # Rounded m/s from retarget() for the modular rig, not the game's actor speeds.
    strides = {"zombie_walk": .40, "zombie_run": 2.58, "zombie_crawl": .16}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = mixamo.FPS
    bpy.ops.import_scene.gltf(filepath=str(path.resolve()))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    meshes = {o.name:o for o in rig.children if o.type=="MESH" and
              o.name.startswith(("body_", "shoes_", "top_tee", "top_jacket", "bottom_"))
              and not o.name.startswith(("body_headaged", "body_foot"))}
    for name, keys in samples.items():
        rig.animation_data.action = bpy.data.actions[name]
        for case in _R11_SHAPES:
            _r11_body(meshes.values(), case)
            previous = {}
            for frame in sorted(set(range(keys[-1]+1)).union(keys)):
                bpy.context.scene.frame_set(int(frame), subframe=frame-int(frame))
                deps = bpy.context.evaluated_depsgraph_get()
                points = {k:_r11_points(o, deps) for k,o in meshes.items()}
                for g in "mf":
                    low = {k[:-3]:float(v[:,2].min()*1000) for k,v in points.items() if k.endswith("__"+g)}
                    # In-place horizontal displacement of the same near-ground vertices.
                    slip, planted = [], []
                    for shoe in ("shoes_boots", "shoes_sneakers"):
                        k = shoe+"__"+g
                        now = points[k]
                        if k in previous:
                            prev = previous[k]
                            height = np.maximum(prev[:,2], now[:,2])
                            near = height <= mixamo.STANCE_HEIGHT
                            if near.any():
                                slip.append(float(np.linalg.norm(now[near,:2]-prev[near,:2],axis=1).max()*1000))
                            # Narrower contact band, including nominal forward travel (-Y).
                            contact = height <= .010
                            if contact.any():
                                step = now[contact,:2]-prev[contact,:2]
                                step[:,1] -= strides.get(name, 0.)/mixamo.FPS
                                planted.append(float(np.linalg.norm(step, axis=1).max()*1000))
                        previous[k] = now
                    row = dict(clip=name, case=case, gender=g, frame=frame,
                               sole=min(v for k,v in low.items() if k.startswith("shoes_")),
                               body=min(v for k,v in low.items() if k.startswith("body_")),
                               floor=min(low.values()), slip=max(slip, default=None),
                               planted=max(planted, default=None))
                    if frame in keys:
                        row.update(_r11_contacts(meshes, points, g))
                    log("R11_POSE", json.dumps(row))


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--assets", type=Path)
    parser.add_argument("--textures", type=Path)
    parser.add_argument("--mixamo", type=Path)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--cover-json", type=Path, default=DEFAULT_COVER_JSON)
    parser.add_argument("--samples", type=Path, default=DEFAULT_SAMPLES)
    parser.add_argument("--verify-only", action="store_true")
    parser.add_argument("--export-body-deltas", type=Path)
    parser.add_argument("--test-body-deltas", action="store_true")
    parser.add_argument("--measure-fit", action="store_true")
    parser.add_argument("--round-four", type=Path)
    parser.add_argument("--round-nine", type=Path)
    parser.add_argument("--round-posture", type=Path, help="Patch idle in a distinct 9c GLB")
    parser.add_argument("--refine-posture", type=Path, help="Adjust only upper body idle in a 9d GLB")
    parser.add_argument("--before-posture", type=Path, help="Original 9c GLB for sheet 32")
    parser.add_argument("--before-refine", type=Path, help="Original 9d GLB for sheet 33 in verify mode")
    parser.add_argument("--body-deltas", type=Path)
    parser.add_argument("--round-eight", type=Path)
    parser.add_argument("--round-seven", type=Path)
    parser.add_argument("--round-six", type=Path)
    parser.add_argument("--round-five", type=Path)
    parser.add_argument("--refine-from", type=Path)
    parser.add_argument("--previous", type=Path)
    parser.add_argument("--previous-body", type=Path, help="9b GLB for comparison sheet 31")
    parser.add_argument("--portraits-only", action="store_true")
    parser.add_argument("--skip-renders", action="store_true")
    parser.add_argument("--round-ten", action="store_true")
    zombie_mode = parser.add_mutually_exclusive_group()
    zombie_mode.add_argument("--add-zombie-clips", type=Path, help="Append nine Mixamo actions to a distinct R10 GLB")
    zombie_mode.add_argument("--zombie-samples", action="store_true", help="Render only sheets 41 and 42")
    zombie_mode.add_argument("--measure-zombie-clips", action="store_true")
    parser.add_argument("--round-ten-backup", type=Path, help="Read R10d textures for comparison sheet 40")
    opts = parser.parse_args(args)
    if opts.measure_zombie_clips:
        samples = _r11_samples(opts.out)
        _r11_motion(opts.out, samples)
        _r11_pokes(opts.out, load_cover_table(opts.cover_json), samples)
        return
    if opts.zombie_samples:
        _r11_samples(opts.out)
        _r11_render(opts)
        return
    if opts.add_zombie_clips:
        if (not opts.mixamo or opts.add_zombie_clips.resolve() == opts.out.resolve() or
                opts.verify_only or opts.round_ten or opts.round_posture or opts.refine_posture or
                opts.test_body_deltas or opts.export_body_deltas or opts.body_deltas or opts.refine_from or
                opts.round_four or opts.round_five or opts.round_six or opts.round_seven or
                opts.round_eight or opts.round_nine):
            parser.error("Use a separate R10 input and --mixamo with --add-zombie-clips")
        add_zombie_clips(opts.add_zombie_clips, opts.out, opts.mixamo)
        opts.verify_only = True
    if opts.round_ten:
        info = _zombie_bake(opts.out)
        if not opts.skip_renders:
            _zombie_render(opts, info)
        return
    if opts.test_body_deltas:
        _test_body_deltas()
        return
    if opts.export_body_deltas:
        if not opts.assets or not opts.mixamo or opts.export_body_deltas.suffix.lower() != ".npz":
            parser.error("Body export needs --assets, --mixamo and an .npz destination")
        export_body_deltas(opts)
        return
    opts.samples = opts.samples.resolve()
    if opts.previous:
        opts.previous = opts.previous.resolve()

    if opts.body_deltas and not opts.round_nine:
        parser.error("--body-deltas requires --round-nine")
    if opts.refine_posture:
        if opts.round_posture or opts.verify_only or opts.refine_posture.resolve() == opts.out.resolve():
            parser.error("Use a separate 9d input and a single patch mode")
        patch_posture(opts.refine_posture, opts.out, from_9d=True)
    elif opts.round_posture:
        if opts.verify_only or opts.round_posture.resolve() == opts.out.resolve():
            parser.error("Supply a distinct 9c GLB and omit --verify-only")
        patch_posture(opts.round_posture, opts.out)
        opts.before_posture = opts.round_posture
    elif opts.round_nine:
        if (not opts.body_deltas or opts.verify_only or opts.round_nine.resolve() == opts.out.resolve()
                or opts.body_deltas.resolve() == opts.out.resolve()):
            parser.error("Supply --body-deltas and a distinct pre-body GLB")
        refine_people(opts.round_nine, opts.out, body_deltas=opts.body_deltas)
    elif opts.round_eight:
        if not opts.assets or opts.verify_only or opts.round_eight.resolve()==opts.out.resolve():
            parser.error("Supply --assets and a distinct R7 input")
        refine_people(opts.round_eight,opts.out,assets_r8=opts.assets)
    elif opts.round_seven:
        if opts.verify_only or opts.round_six or opts.round_four or opts.round_five or opts.refine_from or opts.round_seven.resolve()==opts.out.resolve():
            parser.error("Supply a distinct round 6 input")
        refine_people(opts.round_seven, opts.out, round_seven=True)
    elif opts.round_six:
        if (opts.verify_only or opts.round_four or opts.round_five or opts.refine_from
                or opts.round_six.resolve() == opts.out.resolve()):
            parser.error("Supply a distinct round 5 input")
        _round_six(opts.round_six, opts.out)
    elif opts.round_five:
        if opts.verify_only or opts.round_four or opts.refine_from or opts.round_five.resolve()==opts.out.resolve():
            parser.error("Supply a distinct round 4 input")
        refine_people(opts.round_five, opts.out, round_five=True)
    elif opts.round_four:
        if opts.verify_only or opts.refine_from or opts.round_four.resolve() == opts.out.resolve():
            parser.error("Supply a distinct round 3 input")
        refine_people(opts.round_four, opts.out, round_four=True)
    elif opts.refine_from:
        if opts.verify_only or opts.refine_from.resolve() == opts.out.resolve():
            parser.error("Use a distinct round 2 input and omit --verify-only")
        refine_people(opts.refine_from, opts.out)
        cover = load_cover_table(opts.cover_json)
        keep_collar_visible(cover["covers"])
        opts.cover_json.write_text(json.dumps(cover, indent=2) + "\n", encoding="utf-8")
    elif not opts.verify_only:
        if not (opts.assets and opts.textures and opts.mixamo):
            raise SystemExit("--assets, --textures, and --mixamo are required unless --verify-only is set")
        build_modular_glb(opts.assets, opts.textures, opts.mixamo, opts.out, opts.cover_json)
        refine_people(opts.out, opts.out)

    if opts.measure_fit:
        refine_people(opts.out, None, measure=True)
    report = verify_glb(opts.out, opts.cover_json, legacy=not (opts.verify_only or opts.round_five or opts.round_six or opts.round_seven or opts.round_eight or opts.round_nine or opts.round_posture or opts.refine_posture))
    if (opts.round_nine or opts.round_posture or opts.refine_posture) and report["penetration"]["total_cases"] != len(BODY_CASES)*72:
        raise ValueError("Body verification did not run")
    if not opts.skip_renders and not opts.add_zombie_clips:
        if report["penetration"]["total_cases"] > 72:
            render_body_samples(opts.out, opts.samples, opts.cover_json, opts.previous_body,
                                before=opts.before_posture, before_refine=opts.refine_posture or opts.before_refine)
        render_age_samples(opts.out, opts.samples, opts.cover_json, opts.previous)
        if not opts.portraits_only:
            render_all_samples(opts.out, opts.samples, opts.cover_json)
    if not report["passed"]:
        raise SystemExit("Verification failed: " + "; ".join(report["errors"]))
    if opts.add_zombie_clips and not opts.skip_renders:
        _r11_render(opts)
    log("ALL DONE")


if __name__ == "__main__":
    main()
