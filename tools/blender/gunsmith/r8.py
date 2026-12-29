"""R8 long-barrelled revolver: stainless, eight chambers, a rubber grip, a barrel of 17 cm with a collar for a suppressor."""
import revolver


def materials(material):
    bare = ((0.40, 0.392, 0.375), 0.36, 1.0, (0.62, 0.61, 0.59), dict(brushed=0.12, dust=0.42, smears=0.10))
    drum = ((0.44, 0.432, 0.415), 0.30, 1.0, (0.64, 0.63, 0.61), dict(brushed=0.08, dust=0.40, smears=0.10))
    grip = material("grip", (0.0150, 0.0150, 0.0155), 0.74, 0.0, (0.050, 0.050, 0.050), 0.56, 0.0, 0.45, 0.6, grain=0.02, grain_mm=0.42, pads=(1.9, 0.40, 0.55, 0.40), dust=0.45)
    return revolver.finishes(material, bare, drum, bare, grip)


globals().update(revolver.gun(
    ID="gun_r8_longbarrel", chambers=8, ring=14.9, radius=22.0, muzzle=244.0, fluted=True, slab=False, collar=True, flare=0.0, fingers=1.5, wood=False,
    rails=(78.0, 132.0, 60.8, 28.6), front_y=228.0, materials=materials,
    marks={"l": [("R8", 218, 48.6, 5.2), ("357", 201, 48.9, 3.2)], "r": [("R8-0 61 527", 150, 48.6, 2.8)]},
))
