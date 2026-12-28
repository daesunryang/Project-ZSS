"""Makes the ammo_762x39 boxes out of the ammo_762 ones: shorter (the cartridge
is 39 mm, not 51 mm) and the green band red. Plain Python, no Blender needed:

    python tools/blender/ammo_762x39.py
"""
import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "assets/models"
SCALE = (0.86, 0.80, 0.86)
COMPONENTS = {5123: ("H", 2), 5126: ("f", 4)}
WIDTHS = {"VEC3": 3, "VEC4": 4}

for folder in ("realpilot/env/items", "style_a/items"):
    data = bytearray((ROOT / folder / "ammo_762.glb").read_bytes())
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + size])
    base = 20 + size + 8
    attributes = doc["meshes"][0]["primitives"][0]["attributes"]

    def rows(name):
        accessor = doc["accessors"][attributes[name]]
        letter, width = COMPONENTS[accessor["componentType"]]
        layout = "<%d%s" % (WIDTHS[accessor["type"]], letter)
        view = doc["bufferViews"][accessor["bufferView"]]
        step = view.get("byteStride", WIDTHS[accessor["type"]] * width)
        start = base + view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        for index in range(accessor["count"]):
            yield start + index * step, layout, struct.unpack_from(layout, data, start + index * step)

    for at, layout, value in rows("POSITION"):
        struct.pack_into(layout, data, at, *(v * s for v, s in zip(value, SCALE)))
    banded = 0
    for at, layout, value in rows("COLOR_0"):
        if value[1] > value[0] * 1.2:
            struct.pack_into(layout, data, at, value[1], value[0], *value[2:])
            banded += 1
    assert banded, folder
    box = doc["accessors"][attributes["POSITION"]]
    for key in ("min", "max"):
        box[key] = [v * s for v, s in zip(box[key], SCALE)]
    head = json.dumps(doc, separators=(",", ":")).replace("ammo_762", "ammo_762x39").encode()
    head += b" " * (-len(head) % 4)
    body = bytes(data[20 + size:])
    out = struct.pack("<4sII", b"glTF", 2, 20 + len(head) + len(body)) + struct.pack("<I4s", len(head), b"JSON") + head + body
    (ROOT / folder / "ammo_762x39.glb").write_bytes(out)
    print(folder, banded, "vertices of the band")
