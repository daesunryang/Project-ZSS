"""Furniture round 3 (2026-12-05): the texture layer taken from a CC BY 4.0 model on Fab.

Source: "Abandoned Room Interior" by Jimbogies, CC BY 4.0
(https://www.fab.com/listings/f64db0d5-d098-412b-9a93-92114d915af2). The download (a 159 MB GLB
with 4K base colour images) is NOT in the repository. Only what this script writes is:

    <out>/enamel_aged_albedo.jpg   512x512, from the base colour of the material "WallPaint01"
                                   (cracked, chipped pale paint): desaturated, contrast raised,
                                   brightness fitted. The layer "enamel_aged" of layers.json.
    <candidates png> (optional)    1536x512: "WallPaint01", "WallPaint02" and "Floor" side by side,
                                   only reduced to 512. Candidates that are not layers (yet).

Run from the repository root with Blender 5.3:
    blender -b --disable-autoexec --factory-startup --python-exit-code 1 \
        --python tools/blender/realpilot_env_textures_fab.py -- \
        D:/LAST-HAVEN/Project-ZSS-downloads/fab/abandoned-room-interior/abandoned_room_interior_style_5.glb \
        assets/models/realpilot/env/textures [art/samples/realpilot/furniture/layer_candidates_r3.png]

The GLB is not imported as a scene: its JSON chunk is read and the JPEG bytes of the wanted
images are copied to the temporary folder (TMP), nothing in the file is executed.
"""
import json
import os
import struct
import sys
import tempfile

import bpy
import numpy as np

SIZE = 512
JPEG_Q = 88
LUMA = np.array([0.2126, 0.7152, 0.0722], np.float32)
# material name in the GLB -> key
ENAMEL_SOURCE = "WallPaint01"
CANDIDATES = ["WallPaint01", "WallPaint02", "Floor"]
# enamel_aged: mean sRGB luminance, saturation, contrast, warm tint
ENAMEL_LUM = 0.80
ENAMEL_SAT = 0.30
ENAMEL_CON = 2.4
ENAMEL_TINT = (1.0, 0.985, 0.95)


def base_colour_images(path, names):
    """Copy the base colour image of each named material out of the GLB. -> {name: file}"""
    files = {}
    with open(path, "rb") as glb:
        magic, _version, _length = struct.unpack("<4sII", glb.read(12))
        if magic != b"glTF":
            raise ValueError(path + " is not a GLB")
        size, _kind = struct.unpack("<II", glb.read(8))
        document = json.loads(glb.read(size))
        _size, _kind = struct.unpack("<II", glb.read(8))
        start = glb.tell()
        folder = tempfile.mkdtemp(prefix="rp_fab_")
        for material in document["materials"]:
            name = material.get("name", "")
            if name not in names:
                continue
            texture = material.get("pbrMetallicRoughness", {}).get("baseColorTexture")
            if texture is None:
                continue
            image = document["images"][document["textures"][texture["index"]]["source"]]
            view = document["bufferViews"][image["bufferView"]]
            glb.seek(start + view.get("byteOffset", 0))
            target = os.path.join(folder, name + (".png" if "png" in image.get("mimeType", "") else ".jpg"))
            with open(target, "wb") as out:
                out.write(glb.read(view["byteLength"]))
            files[name] = target
    missing = [name for name in names if name not in files]
    if missing:
        raise ValueError("materials without a base colour image: " + ", ".join(missing))
    return files


def load(path):
    """-> float32 (H, W, 3), row 0 = bottom (Blender order), raw sRGB bytes / 255."""
    image = bpy.data.images.load(path, check_existing=False)
    image.colorspace_settings.name = "Non-Color"
    width, height = image.size
    pixels = np.empty(width * height * 4, np.float32)
    image.pixels.foreach_get(pixels)
    bpy.data.images.remove(image)
    return pixels.reshape(height, width, 4)[..., :3]


def save(array, path):
    height, width = array.shape[:2]
    out = np.ones((height, width, 4), np.float32)
    out[..., :3] = np.clip(array, 0.0, 1.0)
    image = bpy.data.images.new("out", width, height, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(out.ravel())
    image.filepath_raw = path
    image.file_format = "PNG" if path.lower().endswith(".png") else "JPEG"
    if image.file_format == "PNG":
        image.save(filepath=path)
    else:
        image.save(filepath=path, quality=JPEG_Q)
    bpy.data.images.remove(image)


def shrink(array, size):
    height, width = array.shape[:2]
    if height % size or width % size:
        raise ValueError("source size %dx%d is not a multiple of %d" % (width, height, size))
    return array.reshape(size, height // size, size, width // size, -1).mean(axis=(1, 3))


def luma(rgb):
    return (rgb * LUMA).sum(-1)


def seam_ratio(rgb):
    """Step across the image edge / 99th percentile of the steps inside (about 1 = it tiles)."""
    grey = luma(rgb)
    inside = max(float(np.percentile(np.abs(np.diff(grey, axis=0)), 99)), 1e-4)
    return float(max(np.abs(grey[0] - grey[-1]).mean(), np.abs(grey[:, 0] - grey[:, -1]).mean())) / inside


def enamel_aged(source):
    rgb = shrink(source, SIZE)
    grey = luma(rgb)[..., None]
    rgb = grey + (rgb - grey) * ENAMEL_SAT
    mean = rgb.mean(axis=(0, 1), keepdims=True)
    rgb = np.clip(mean + (rgb - mean) * ENAMEL_CON, 0.0, 1.0) * np.array(ENAMEL_TINT, np.float32)
    for _ in range(4):
        rgb = np.clip(rgb * (ENAMEL_LUM / max(float(luma(rgb).mean()), 1e-4)), 0.0, 1.0)
    return rgb


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:]
    source, out = arguments[0], os.path.abspath(arguments[1])
    sheet = os.path.abspath(arguments[2]) if len(arguments) > 2 else None
    if not os.path.isfile(source):
        raise SystemExit("[textures_fab] original missing: %s. Nothing was changed." % source)
    files = base_colour_images(source, set(CANDIDATES) | {ENAMEL_SOURCE})
    image = enamel_aged(load(files[ENAMEL_SOURCE]))
    save(image, os.path.join(out, "enamel_aged_albedo.jpg"))
    print("RESULT enamel_aged_albedo.jpg %dx%d lum=%.3f seam=%.2f src=%s" % (
        image.shape[1], image.shape[0], float(luma(image).mean()), seam_ratio(image), ENAMEL_SOURCE))
    if sheet:
        tiles = [shrink(load(files[name]), SIZE) for name in CANDIDATES]
        for name, tile in zip(CANDIDATES, tiles):
            print("RESULT candidate %s lum=%.3f seam=%.2f" % (name, float(luma(tile).mean()), seam_ratio(tile)))
        save(np.concatenate(tiles, axis=1), sheet)
    for path in files.values():
        os.remove(path)
    os.rmdir(os.path.dirname(next(iter(files.values()))))


main()
