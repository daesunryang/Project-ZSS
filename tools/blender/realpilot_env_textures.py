"""realpilot env textures: rebuild assets/models/realpilot/env/textures/ from CC0 downloads.

Run (from the repository root, Blender 5.3, no add-ons needed):

    "/c/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
        --python tools/blender/realpilot_env_textures.py -- \
        "C:/Users/<user>/Desktop/클로드/Project-ZSS-downloads" \
        assets/models/realpilot/env/textures

    optional 3rd argument: comma separated keys to rebuild only those (e.g. "siding,leaves").

Arguments: <downloads folder> <output folder> [keys].
The downloads folder must contain
    ambientcg/<AssetId>_1K-JPG/<AssetId>_1K-JPG_Color.jpg (+ _Opacity.jpg for the cutout maps)
    polyhaven/<name>/<name>_diff_1k.jpg
exactly as unpacked from https://ambientcg.com/get?file=<AssetId>_1K-JPG.zip and
https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/<name>/... (all CC0, see
assets/models/realpilot/env/LICENSES.md).

Output per material key (contract: realpilot env material table):
    <key>_albedo.jpg   sRGB, 512x512 (every file is one layer of the game texture array), JPEG q88,
                       toned down for the overcast look
    <key>_albedo.png   RGBA 512 for leaves / needles / chain_link (colour bled into holes)
No normal maps: the game does not use them any more (round 2, no added graphics load).
Every tiling map stays seamless: only per-pixel tone changes, periodic (FFT) blurs,
whole-image 90 degree turns and wrap-around compositing are used.
The script prints one "RESULT" line per file (size, mean sRGB luminance, seam ratio).
"""
import os
import sys

import bpy
import numpy as np

# --------------------------------------------------------------------------- table
# src: ("acg", AssetId) or ("ph", name).  size: output albedo size.  lum: target mean
# sRGB luminance.  sat: saturation multiplier.  con: contrast multiplier around the mean.
# tint: sRGB multiply before the luminance fit.  rot: quarter turns, clockwise as seen.
# stain: (strength, colour) soft multiply of ambientCG Leaking003 streaks.
# mottle: (src, strength) multiply by the relative luminance of another tiling map (blotches, cracks).
# recolor: ((r, g, b) 0..255, amount) pull the mean colour towards this hue (per channel multiply).
# special "metal_panel": flat painted sheet metal with drawn horizontal seams (ribs per repeat),
#   paint = sRGB paint colour, rust taken from the source photo and gathered under the seams.
STAIN_GREY = (0.50, 0.49, 0.44)
STAIN_RUST = (0.56, 0.36, 0.22)
TABLE = {
    "siding":       dict(src=("acg", "WoodSiding009"), size=512, lum=0.47, sat=0.22, con=1.00, tint=(1.00, 0.985, 0.95), stain=(0.34, STAIN_GREY)),
    "brick":        dict(src=("acg", "Bricks097"), size=512, lum=0.33, sat=0.80, con=0.90),
    "panel":        dict(src=("ph", "painted_plaster_wall"), size=512, lum=0.43, sat=0.50, con=1.10, tint=(1.00, 1.00, 0.97), stain=(0.55, STAIN_GREY)),
    "logs":         dict(src=("acg", "Wood076"), size=512, lum=0.30, sat=0.70, con=1.10),
    "metal_siding": dict(src=("ph", "rusty_metal_02"), size=512, lum=0.46, special="metal_panel", ribs=6,
                         paint=(0.80, 0.83, 0.85), stain=(0.20, STAIN_RUST)),
    "corrugated":   dict(src=("ph", "worn_corrugated_iron"), size=512, lum=0.34, sat=1.00, con=1.00, tint=(1.00, 0.93, 0.86)),
    "plaster":      dict(src=("acg", "PaintedPlaster017"), size=512, lum=0.49, sat=0.80, con=1.60, tint=(1.00, 0.98, 0.93), stain=(0.18, STAIN_GREY)),
    "trim":         dict(src=("acg", "PaintedWood009C"), size=512, lum=0.50, sat=0.55, con=1.00),
    "door":         dict(src=("acg", "Door001"), size=512, lum=0.33, sat=0.75, con=1.00, special="door"),
    "roof_tile":    dict(src=("acg", "RoofingTiles014B"), size=512, lum=0.33, sat=0.80, con=1.00),
    "roof_slate":   dict(src=("ph", "grey_roof_tiles_02"), size=512, lum=0.31, sat=0.80, con=1.00),
    "roof_tar":     dict(src=("ph", "bitumen"), size=512, lum=0.24, sat=0.80, con=1.00),
    "floor_wood":   dict(src=("acg", "WoodFloor067B"), size=512, lum=0.32, sat=0.55, con=1.00),
    "floor_tile":   dict(src=("acg", "Tiles141"), size=512, lum=0.42, sat=0.70, con=1.00, tint=(1.00, 0.98, 0.93)),
    "concrete":     dict(src=("acg", "Concrete040"), size=512, lum=0.40, sat=0.55, con=1.15),
    "grass":        dict(src=("acg", "Grass004"), size=512, lum=0.33, sat=0.62, con=1.00, tint=(1.00, 0.97, 0.90), special="grass", mix=("acg", "Ground037", 0.55)),
    "forest_floor": dict(src=("acg", "Ground023"), size=512, lum=0.27, sat=0.85, con=1.00),
    "dirt":         dict(src=("acg", "Ground054"), size=512, lum=0.31, sat=0.85, con=1.30, tint=(1.00, 0.93, 0.84)),
    "asphalt":      dict(src=("acg", "Asphalt027C"), size=512, lum=0.26, sat=0.80, con=1.10),
    "sidewalk":     dict(src=("acg", "PavingStones136"), size=512, lum=0.40, sat=0.35, con=1.00),
    "gravel":       dict(src=("acg", "Gravel022"), size=512, lum=0.37, sat=0.70, con=1.00),
    "bark":         dict(src=("acg", "Bark012"), size=512, lum=0.27, sat=0.45, con=1.15, tint=(1.00, 0.95, 0.88)),
    "rock":         dict(src=("acg", "Rock057"), size=512, lum=0.32, sat=0.50, con=0.90),
    "planks":       dict(src=("acg", "Planks012"), size=512, lum=0.30, sat=0.65, con=1.00),
    "rust_metal":   dict(src=("acg", "PaintedMetal013"), size=512, lum=0.40, sat=0.85, con=0.85),
    # round 2 keys (Korean town: facade tile, render, green rooftop coating, furniture)
    "ext_tile":     dict(src=("ph", "long_white_tiles"), size=512, lum=0.47, sat=0.70, con=1.00, rot=1, tint=(1.00, 0.97, 0.90), stain=(0.26, STAIN_GREY)),
    "dryvit":       dict(src=("ph", "white_stucco_02"), size=512, lum=0.48, sat=0.60, con=1.20, tint=(1.00, 0.95, 0.85),
                         mottle=(("ph", "concrete_wall_003"), 0.20), stain=(0.36, STAIN_GREY)),
    "roof_green":   dict(src=("ph", "painted_concrete"), size=512, lum=0.34, sat=0.62, con=0.80, recolor=((60, 120, 80), 0.70)),
    "fabric":       dict(src=("ph", "rough_linen"), size=512, lum=0.46, sat=0.00, con=1.40, tint=(1.00, 0.96, 0.90)),
    "wood_furniture": dict(src=("ph", "walnut_veneer_02"), size=512, lum=0.33, sat=0.90, con=1.00),
    # Busan buildings and streets (branch art-real-busan, 2026-12-04)
    "shutter":      dict(src=("ph", "painted_metal_shutter"), size=512, lum=0.42, sat=0.55, con=1.10),
    "conc_wall":    dict(src=("ph", "concrete_wall_004"), size=512, lum=0.42, sat=0.45, con=1.25, stain=(0.30, STAIN_GREY)),
    "dirty_conc":   dict(src=("ph", "dirty_concrete"), size=512, lum=0.40, sat=0.50, con=1.00),
    "asphalt_fine": dict(src=("ph", "tarred_gravel"), size=512, lum=0.25, sat=0.60, con=1.10),
    "brick_red":    dict(src=("acg", "Bricks085"), size=512, lum=0.31, sat=0.85, con=0.95),
    "paver":        dict(src=("acg", "PavingStones142"), size=512, lum=0.40, sat=0.50, con=1.00),
    # Poly Haven 2K sets the user approved on 2026-12-04 (read at 2K, written at 512)
    "tile_brown":   dict(src=("ph", "rectangular_facade_tiles_02"), size=512, lum=0.36, sat=0.85, con=1.05),
    "tile_stripe":  dict(src=("ph", "square_tiled_wall"), size=512, lum=0.42, sat=0.80, con=1.00),
    "tile_olive":   dict(src=("ph", "rectangular_facade_tiles"), size=512, lum=0.40, sat=0.75, con=1.10),
    "precast":      dict(src=("ph", "precast_concrete_wall"), size=512, lum=0.42, sat=0.45, con=1.00),
    "asphalt_road": dict(src=("ph", "asphalt_04"), size=512, lum=0.27, sat=0.50, con=1.15),
    "leather":      dict(src=("ph", "brown_leather"), size=512, lum=0.26, sat=0.85, con=1.00),
    # asked for by the furniture branch (2026-12-04): no new downloads
    "steel":        dict(src=("synth", "brushed"), size=512, lum=0.50, special="brushed", seed=5),
    "cardboard":    dict(src=("ph", "rough_linen"), size=512, lum=0.40, sat=0.00, con=0.70, recolor=((176, 138, 92), 1.00)),
    "straw":        dict(src=("acg", "Grass001"), size=512, lum=0.42, sat=0.00, con=1.25, recolor=((204, 172, 98), 1.00)),
    # RGBA (alpha scissor) maps
    "leaves":       dict(src=("acg", "LeafSet024"), size=512, lum=0.29, sat=0.62, special="scatter",
                         sprite=(0.20, 0.27), cover=0.80, angle=(0.0, 180.0), seed=7, tint=(1.00, 0.98, 0.84)),
    "needles":      dict(src=("acg", "LeafSet019"), size=512, lum=0.22, sat=0.70, special="scatter",
                         sprite=(0.42, 0.62), cover=0.66, angle=(90.0, 40.0), seed=11, tint=(0.92, 1.00, 0.90)),
    "chain_link":   dict(src=("acg", "Fence003"), size=512, lum=0.42, sat=0.50, special="fence"),
}
STAIN_SRC = ("acg", "Leaking003")
JPEG_Q = 88
LUMA = np.array([0.2126, 0.7152, 0.0722], np.float32)

# --------------------------------------------------------------------------- io


def src_path(dl, src, kind):
    """kind: color | normal | opacity | disp"""
    lib, name = src
    if lib == "acg":
        suffix = {"color": "Color", "normal": "NormalGL", "opacity": "Opacity", "disp": "Displacement"}[kind]
        return os.path.join(dl, "ambientcg", name + "_1K-JPG", "%s_1K-JPG_%s.jpg" % (name, suffix))
    folder = os.path.join(dl, "polyhaven", name)
    stems = {"color": ("_diff_1k.jpg", "_diffuse_1k.jpg", "_diff_2k.jpg", "_albedo_2k.jpg"), "normal": ("_nor_gl_1k.jpg", "_nor_gl_2k.jpg")}[kind]
    for s in stems:
        p = os.path.join(folder, name + s)
        if os.path.isfile(p):
            return p
    raise FileNotFoundError(folder + " " + kind)


def load(path):
    """-> float32 (H, W, 4), row 0 = bottom (Blender order), raw sRGB bytes / 255."""
    im = bpy.data.images.load(path, check_existing=False)
    im.colorspace_settings.name = "Non-Color"
    w, h = im.size
    px = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(px)
    bpy.data.images.remove(im)
    return px.reshape(h, w, 4)


def save(arr, path, alpha=False):
    h, w = arr.shape[:2]
    out = np.ones((h, w, 4), np.float32)
    out[..., :arr.shape[2]] = np.clip(arr, 0.0, 1.0)
    im = bpy.data.images.new("out", w, h, alpha=alpha)
    im.colorspace_settings.name = "Non-Color"
    im.alpha_mode = "STRAIGHT"
    im.pixels.foreach_set(out.ravel())
    im.filepath_raw = path
    im.file_format = "PNG" if alpha else "JPEG"
    if alpha:
        im.save(filepath=path)
    else:
        im.save(filepath=path, quality=JPEG_Q)
    bpy.data.images.remove(im)

# --------------------------------------------------------------------------- maths


def resize(a, size):
    """box filter down to (size, size) for integer factors, else bilinear with wrap."""
    h, w = a.shape[:2]
    if h == size and w == size:
        return a
    if h % size == 0 and w % size == 0:
        fy, fx = h // size, w // size
        return a.reshape(size, fy, size, fx, -1).mean(axis=(1, 3))
    ys = (np.arange(size) + 0.5) * h / size - 0.5
    xs = (np.arange(size) + 0.5) * w / size - 0.5
    y0 = np.floor(ys).astype(int); x0 = np.floor(xs).astype(int)
    ty = (ys - y0)[:, None, None]; tx = (xs - x0)[None, :, None]
    y0c, y1c = np.clip(y0, 0, h - 1), np.clip(y0 + 1, 0, h - 1)
    x0c, x1c = np.clip(x0, 0, w - 1), np.clip(x0 + 1, 0, w - 1)
    top = a[y0c][:, x0c] * (1 - tx) + a[y0c][:, x1c] * tx
    bot = a[y1c][:, x0c] * (1 - tx) + a[y1c][:, x1c] * tx
    return top * (1 - ty) + bot * ty


def luma(rgb):
    return (rgb[..., :3] * LUMA).sum(-1)


def blur_wrap(a, sigma):
    """periodic gaussian blur (keeps a tiling map tiling)."""
    h, w = a.shape[:2]
    fy = np.fft.fftfreq(h)[:, None]; fx = np.fft.fftfreq(w)[None, :]
    g = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    if a.ndim == 2:
        return np.fft.ifft2(np.fft.fft2(a) * g).real.astype(np.float32)
    return np.stack([blur_wrap(a[..., i], sigma) for i in range(a.shape[2])], -1)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def tone(rgb, sat=1.0, con=1.0, tint=None):
    g = luma(rgb)[..., None]
    rgb = g + (rgb - g) * sat
    m = rgb.mean(axis=(0, 1), keepdims=True)
    rgb = m + (rgb - m) * con
    if tint is not None:
        rgb = rgb * np.array(tint, np.float32)
    return np.clip(rgb, 0.0, 1.0)


def fit_lum(rgb, target, weight=None):
    """scale sRGB values so the (weighted) mean luminance hits target."""
    for _ in range(4):
        l = luma(rgb)
        cur = float((l * weight).sum() / weight.sum()) if weight is not None else float(l.mean())
        rgb = np.clip(rgb * (target / max(cur, 1e-4)), 0.0, 1.0)
    return rgb


def seam_ratio(rgb):
    """wrap step across the image edge / 99th percentile of the interior line-to-line steps.
    <= about 1.0: the edge is no stronger than joints the picture already has (seamless)."""
    g = luma(rgb)
    worst = 0.0
    for axis in (0, 1):
        steps = np.abs(np.diff(g, axis=axis)).mean(axis=1 - axis)     # one value per interior line
        a = np.moveaxis(g, axis, 0)
        edge = np.abs(a[0] - a[-1]).mean()
        worst = max(worst, float(edge / max(np.percentile(steps, 99), 1e-6)))
    return worst


def stain_mask(dl, size):
    """tileable streak mask (0..1) from Leaking003: soft start, two shifted layers."""
    op = load(src_path(dl, STAIN_SRC, "opacity"))[..., 0]
    h, w = op.shape
    v = (np.arange(h, dtype=np.float32) + 0.5) / h          # 0 bottom .. 1 top
    win = smoothstep(0.0, 0.10, 1.0 - v) * smoothstep(0.0, 0.05, v)
    a = op * win[:, None]
    b = np.roll(np.roll(a[:, ::-1], int(0.37 * w), axis=1), h // 3, axis=0)
    c = np.roll(np.roll(a, int(0.71 * w), axis=1), (2 * h) // 3, axis=0)
    m = np.clip(a * 0.75 + b * 0.60 + c * 0.50, 0.0, 1.0)
    return resize(m[..., None], size)[..., 0]

# --------------------------------------------------------------------------- builders


def build_tiling(dl, key, cfg):
    rgb = load(src_path(dl, cfg["src"], "color"))[..., :3]
    rot = cfg.get("rot", 0)
    if rot:
        rgb = np.rot90(rgb, rot)
    rgb = resize(rgb, cfg["size"])
    rgb = tone(rgb, cfg.get("sat", 1.0), cfg.get("con", 1.0), cfg.get("tint"))
    if cfg.get("special") == "grass":
        lib, name, strength = cfg["mix"]
        other = resize(load(src_path(dl, (lib, name), "color"))[..., :3], cfg["size"])
        bare = other[..., 0] - other[..., 1]                      # red minus green = bare earth
        low = blur_wrap(bare, cfg["size"] * 0.035)
        m = smoothstep(np.percentile(low, 45), np.percentile(low, 92), low) * strength
        other = tone(other, 0.55, 0.9, (0.95, 0.92, 0.80))
        other = other * (luma(rgb).mean() / luma(other).mean()) * 0.92
        rgb = rgb * (1.0 - m[..., None]) + other * m[..., None]
    if cfg.get("mottle"):
        other, strength = cfg["mottle"]
        l = luma(resize(load(src_path(dl, other, "color"))[..., :3], cfg["size"]))
        rgb = rgb * np.clip(1.0 + strength * (l / l.mean() - 1.0), 0.5, 1.3)[..., None]
    if cfg.get("recolor"):
        target, amount = cfg["recolor"]
        target = np.array(target, np.float32) / 255.0
        mean = rgb.mean(axis=(0, 1))
        gain = (target / target.mean()) / (mean / mean.mean())
        rgb = rgb * (1.0 + amount * (gain - 1.0))
    return fit_lum(apply_stain(dl, rgb, cfg), cfg["lum"])


def apply_stain(dl, rgb, cfg):
    if not cfg.get("stain"):
        return rgb
    strength, col = cfg["stain"]
    m = stain_mask(dl, cfg["size"]) * strength
    return rgb * (1.0 + m[..., None] * (np.array(col, np.float32) - 1.0))


def build_brushed(cfg):
    """Brushed stainless steel without a photo: grey noise drawn out along x, tiling."""
    size = cfg["size"]
    rng = np.random.default_rng(cfg.get("seed", 1))
    spectrum = np.fft.fft2(rng.standard_normal((size, size)).astype(np.float32))
    fx = np.fft.fftfreq(size)[None, :] * size
    fy = np.fft.fftfreq(size)[:, None] * size
    streak = np.fft.ifft2(spectrum * np.exp(-(fx / 5.0) ** 2) * np.exp(-(fy / 150.0) ** 2)).real
    cloud = np.fft.ifft2(spectrum * np.exp(-(fx / 4.0) ** 2 - (fy / 4.0) ** 2)).real
    l = 1.0 + 0.07 * streak / streak.std() + 0.05 * cloud / cloud.std()
    rgb = np.clip(l, 0.6, 1.4)[..., None] * np.array((0.98, 1.0, 1.02), np.float32)
    return fit_lum(rgb.astype(np.float32), cfg["lum"])


def build_metal_panel(dl, cfg):
    """painted sheet metal wall of a trailer / container office: flat paint, crisp horizontal
    seams, rust bleeding down from every seam, chipped spots. Tiles (whole seams per repeat)."""
    size = cfg["size"]
    src = resize(load(src_path(dl, cfg["src"], "color"))[..., :3], size)
    rust = smoothstep(0.10, 0.32, src[..., 0] - src[..., 2])            # warm = rust in the photo
    l = luma(src)
    detail = np.clip(l / np.maximum(blur_wrap(l, 8.0), 1e-3), 0.85, 1.10)
    paint = np.array(cfg["paint"], np.float32) * (1.0 + 0.4 * (detail - 1.0))[..., None]
    ph = size / float(cfg["ribs"])                                       # rows per panel (85.33 at 512 / 6)
    row = np.arange(size)
    i = row - np.ceil(np.floor(row / ph) * ph).astype(int)               # 0 = seam row, rows are bottom-up
    last = np.roll(i, -1) == 0                                           # the row just under the next seam
    t = np.where(i == 0, 0.0, 1.0 - i / ph).astype(np.float32)           # 0 at the seam, grows downwards
    weight = 0.02 + 0.98 * np.exp(-t * 5.0)
    patch = blur_wrap(rust, size * 0.07)
    patch = smoothstep(np.percentile(patch, 30), np.percentile(patch, 95), patch)
    m = np.clip(rust * weight[:, None] * (0.12 + 1.9 * patch), 0.0, 1.0)[..., None]
    rgb = paint * (1.0 - m) + src * np.array([0.80, 0.70, 0.62], np.float32) * m
    shade = 1.0 - 0.06 * t                                               # each panel a little darker under its seam ... to the next
    shade[i == 0] = 0.42; shade[i == 1] = 0.60                           # the seam groove (2 rows)
    shade[last] = 0.80                                                   # soft shadow under it
    shade[i == 2] = 1.08                                                 # lit lip above it
    rgb = rgb * shade[:, None, None]
    return fit_lum(apply_stain(dl, rgb, cfg), cfg["lum"])


def build_door(dl, cfg):
    col = load(src_path(dl, cfg["src"], "color"))[..., :3]
    op = load(src_path(dl, cfg["src"], "opacity"))[..., 0]
    ys, xs = np.where(op > 0.5)
    y0, y1, x0, x1 = ys.min() + 2, ys.max() - 1, xs.min() + 2, xs.max() - 1
    col = col[y0:y1, x0:x1]
    h, w = col.shape[:2]
    mx, mn = col.max(-1), col.min(-1)
    pane = ((mx - mn) < 0.06) & (mx > 0.30) & (mx < 0.75)        # grey glass
    k = 3                                                        # close small gaps, grow 3 px
    grown = pane.copy()
    for dy in range(-k, k + 1):
        for dx in range(-k, k + 1):
            grown |= np.roll(np.roll(pane, dy, 0), dx, 1)
    cnt = blur_wrap(grown.astype(np.float32), 6.0)
    pane = grown & (cnt > 0.35)                                   # drop paint chips, keep the six panes
    # recessed wooden panels instead of glass: plank detail from the lower panel of the same door
    sy0, sy1, sx0, sx1 = int(h * 0.10), int(h * 0.22), int(w * 0.22), int(w * 0.78)
    sample = col[sy0:sy1, sx0:sx1]
    yy, xx = np.mgrid[0:h, 0:w]
    fill = sample[yy % sample.shape[0], xx % sample.shape[1]] * 0.80
    edge = 1.0 - smoothstep(0.55, 1.0, blur_wrap(pane.astype(np.float32), 3.0)) * 1.0
    fill = fill * (0.72 + 0.28 * (1.0 - edge))[..., None]
    soft = blur_wrap(pane.astype(np.float32), 1.0)[..., None]
    col = col * (1.0 - soft) + fill * soft
    col = resize(col, cfg["size"])
    col = tone(col, cfg["sat"], cfg["con"])
    return fit_lum(col, cfg["lum"])


def label_sprites(mask):
    """connected components (4-neighbour) of a bool mask -> list of (y0, y1, x0, x1)."""
    h, w = mask.shape
    lab = np.where(mask, np.arange(1, h * w + 1, dtype=np.int64).reshape(h, w), 0)
    while True:
        new = lab.copy()
        new[1:] = np.maximum(new[1:], lab[:-1]); new[:-1] = np.maximum(new[:-1], lab[1:])
        new[:, 1:] = np.maximum(new[:, 1:], lab[:, :-1]); new[:, :-1] = np.maximum(new[:, :-1], lab[:, 1:])
        new[~mask] = 0
        if np.array_equal(new, lab):
            break
        lab = new
    boxes = []
    for v in np.unique(lab):
        if v == 0:
            continue
        ys, xs = np.where(lab == v)
        if ys.size >= 0.004 * h * w:
            boxes.append((ys.min(), ys.max() + 1, xs.min(), xs.max() + 1))
    return boxes


def bleed(rgb, alpha, steps=24):
    """push opaque colour into transparent texels (wrap), rest = mean colour."""
    filled = alpha > 0.5
    out = np.where(filled[..., None], rgb, 0.0)
    for _ in range(steps):
        acc = np.zeros_like(out); cnt = np.zeros(filled.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            acc += np.roll(np.roll(out, dy, 0), dx, 1) * 1.0
            cnt += np.roll(np.roll(filled, dy, 0), dx, 1)
        grow = (~filled) & (cnt > 0)
        out[grow] = acc[grow] / cnt[grow][:, None]
        filled = filled | grow
    mean = out[filled].mean(axis=0)
    out[~filled] = mean
    return out


def build_scatter(dl, cfg):
    """wrap-around scatter of the atlas sprites: a dense tiling leaf surface with holes."""
    size = cfg["size"]
    col = load(src_path(dl, cfg["src"], "color"))[..., :3]
    op = load(src_path(dl, cfg["src"], "opacity"))[..., 0]
    small = resize(op[..., None], 256)[..., 0] > 0.5
    f = op.shape[0] // 256
    sprites = []
    for (y0, y1, x0, x1) in label_sprites(small):
        y0, y1, x0, x1 = max(y0 * f - 4, 0), y1 * f + 4, max(x0 * f - 4, 0), x1 * f + 4
        sprites.append((col[y0:y1, x0:x1], op[y0:y1, x0:x1]))
    rng = np.random.default_rng(cfg["seed"])
    rgb = np.zeros((size, size, 3), np.float32)
    alpha = np.zeros((size, size), np.float32)
    lo, hi = cfg["sprite"]
    a_mid, a_spread = cfg["angle"]
    placements = []
    for i in range(400):
        placements.append((int(rng.integers(len(sprites))), rng.uniform(lo, hi) * size,
                           np.radians(a_mid + rng.uniform(-a_spread, a_spread)),
                           rng.uniform(0, size), rng.uniform(0, size), rng.uniform(0.86, 1.10), rng.uniform(-0.05, 0.05)))
    n_used = 0
    for i, (si, length, ang, cx, cy, bright, warm) in enumerate(placements):
        if (alpha > 0.5).mean() >= cfg["cover"]:
            break
        n_used += 1
        scol, sop = sprites[si]
        sh, sw = sop.shape
        scale = length / max(sh, sw)                       # output px per source px
        d = int(np.ceil(np.hypot(sh, sw) * scale)) + 2
        yy, xx = np.mgrid[0:d, 0:d].astype(np.float32)
        u = (xx - d / 2.0) / scale; v = (yy - d / 2.0) / scale
        ca, sa = np.cos(ang), np.sin(ang)
        sx = ca * u + sa * v + sw / 2.0; sy = -sa * u + ca * v + sh / 2.0
        inside = (sx >= 0) & (sx < sw - 1) & (sy >= 0) & (sy < sh - 1)
        # box-ish prefilter: blur the sprite once when it is shrunk a lot
        if scale < 0.6:
            sig = 0.5 / scale
            pc = blur_wrap(scol, sig); pa = blur_wrap(sop, sig)
        else:
            pc, pa = scol, sop
        x0 = np.clip(np.floor(sx).astype(int), 0, sw - 2); y0 = np.clip(np.floor(sy).astype(int), 0, sh - 2)
        tx = np.clip(sx - x0, 0, 1)[..., None]; ty = np.clip(sy - y0, 0, 1)[..., None]
        def samp(img):
            img = img if img.ndim == 3 else img[..., None]
            return ((img[y0, x0] * (1 - tx) + img[y0, x0 + 1] * tx) * (1 - ty)
                    + (img[y0 + 1, x0] * (1 - tx) + img[y0 + 1, x0 + 1] * tx) * ty)
        a = samp(pa)[..., 0] * inside
        a = smoothstep(0.30, 0.70, a)
        depth = 0.50 + 0.50 * min(1.0, (i + 1) / 60.0) ** 0.8          # first sprites lie deep = darker
        c = samp(pc) * bright * depth * np.array([1.0 + warm, 1.0, 1.0 - warm], np.float32)
        iy = (np.arange(d) + int(cy)) % size; ix = (np.arange(d) + int(cx)) % size
        sel = np.ix_(iy, ix)
        # soft contact shadow under the new sprite
        sh_a = blur_wrap(a, 3.0) * 0.35
        rgb[sel] *= (1.0 - sh_a * (1.0 - a))[..., None]
        rgb[sel] = rgb[sel] * (1.0 - a[..., None]) + c * a[..., None]
        alpha[sel] = alpha[sel] * (1.0 - a) + a
    rgb = tone(rgb, cfg["sat"], 1.0, cfg.get("tint"))
    rgb = fit_lum(rgb, cfg["lum"], weight=(alpha > 0.5).astype(np.float32))
    rgb = bleed(rgb, alpha)
    out = np.concatenate([rgb, np.maximum(alpha, 1.0 / 255.0)[..., None]], -1)
    return out, n_used


def build_fence(dl, cfg):
    size = cfg["size"]
    col = load(src_path(dl, cfg["src"], "color"))[..., :3]
    op = load(src_path(dl, cfg["src"], "opacity"))[..., 0]
    wire = op > 0.5
    # the atlas colour is only valid on the wires: bleed it out first, then shrink
    col = bleed(col, wire.astype(np.float32), steps=10)
    a = op
    for _ in range(2):                                           # thicken thin wires (1K px)
        a = np.maximum.reduce([a, np.roll(a, 1, 0), np.roll(a, -1, 0), np.roll(a, 1, 1), np.roll(a, -1, 1)])
    a = resize(a[..., None], size)[..., 0]
    a = np.clip(blur_wrap(a, 0.6) * 1.9, 0.0, 1.0)
    rgb = resize(col, size)
    rgb = blur_wrap(rgb, 1.5)
    rgb = tone(rgb, cfg["sat"], 1.0, (1.0, 0.97, 0.92))
    rgb = fit_lum(rgb, cfg["lum"], weight=(a > 0.5).astype(np.float32))
    return np.concatenate([rgb, np.maximum(a, 1.0 / 255.0)[..., None]], -1)

# --------------------------------------------------------------------------- main


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    dl, out = args[0], os.path.abspath(args[1])
    only = set(args[2].split(",")) if len(args) > 2 else None
    os.makedirs(out, exist_ok=True)
    for key, cfg in TABLE.items():
        if only and key not in only:
            continue
        special = cfg.get("special")
        extra = ""
        if special == "scatter":
            img, n = build_scatter(dl, cfg)
            extra = " sprites=%d" % n
        elif special == "fence":
            img = build_fence(dl, cfg)
        elif special == "metal_panel":
            img = build_metal_panel(dl, cfg)
        elif special == "door":
            img = build_door(dl, cfg)
        elif special == "brushed":
            img = build_brushed(cfg)
        else:
            img = build_tiling(dl, key, cfg)
        rgba = img.shape[2] == 4
        name = "%s_albedo.%s" % (key, "png" if rgba else "jpg")
        save(img, os.path.join(out, name), alpha=rgba)
        if rgba:
            opaque = img[..., 3] > 0.5
            lum = float(luma(img)[opaque].mean())
            extra += " coverage=%.3f" % float(opaque.mean())
        else:
            lum = float(luma(img).mean())
        print("RESULT %s %dx%d lum=%.3f seam=%.2f src=%s%s" % (name, img.shape[1], img.shape[0], lum,
                                                         seam_ratio(img), cfg["src"][1], extra))


main()
