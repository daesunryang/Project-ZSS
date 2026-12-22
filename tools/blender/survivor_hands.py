"""Bare hands with real finger weights, from the CC0 body on the same rig.

The scanned hands follow the wrist bone only, so no clip can close them.
"""
import numpy as np

from survivor_rig import Glb
from survivor_wardrobe import LEGACY, _read

# The donor mesh holds the head and both hands. Nothing else is this far out.
OUTSIDE = .6


def hands(sex):
    piece = _read(Glb(LEGACY), "body_head", sex)
    tri = piece["tri"]
    used, local = np.unique(tri[(abs(piece["p"][tri,0]) > OUTSIDE).all(axis=1)], return_inverse=True)
    for key in ("p","n","uv","j","w"):
        piece[key] = piece[key][used]
    piece["name"] = "hands"
    piece["tri"] = local.reshape(-1,3)
    # The same warmth as the forearm that continues this skin.
    piece["rgb"] = np.tile([.55,.305,.20] if sex == "male" else [.66,.395,.316], (len(used),1))
    return piece
