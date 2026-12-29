"""RX hunting revolver: blued, a smooth drum of six, walnut, a slab-sided ported barrel of 19 cm under a long rail."""
import revolver


def materials(material):
    edge = (0.42, 0.415, 0.40)
    blued = ((0.020, 0.0225, 0.029), 0.30, 0.94, edge, dict(brushed=0.06, dust=0.40, smears=0.10))
    drum = ((0.024, 0.0265, 0.033), 0.26, 0.94, edge, dict(brushed=0.05, dust=0.36, smears=0.10))
    bright = ((0.36, 0.352, 0.335), 0.34, 1.0, (0.60, 0.59, 0.57), dict(brushed=0.10, dust=0.35))
    grip = material("grip", (0.265, 0.112, 0.045), 0.36, 0.0, (0.34, 0.175, 0.085), 0.32, 0.0, 0.35, 0.5, pads=(1.45, 0.36, 0.52, 0.44), dust=0.35, smears=0.08, wood=(0.070, 0.024, 0.011))
    return revolver.finishes(material, blued, drum, bright, grip)


globals().update(revolver.gun(
    ID="gun_rx_hunter", chambers=6, ring=13.4, radius=22.4, muzzle=261.0, fluted=False, slab=True, collar=False, flare=3.0, fingers=0.0, wood=True,
    rails=(78.0, 182.0, 62.6, 28.4), front_y=256.0, materials=materials,
    marks={"l": [("RX HUNTER", 118, 53.4, 3.2), ("357 MAGNUM", 118, 33.0, 2.4)], "r": [("RX-H 20 8841", 78, 53.4, 2.6)]},
))
