"""Check ground contacts, rest weights, jaw rigidity and motion after GLB packing."""
import sys
from pathlib import Path
import numpy as np
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from survivor_rig import Glb, OUTPUT
from survivor_ground import transforms_for, minimum_y, CONTACT_ROLES


def verify(sex):
    source = Glb(OUTPUT / f"survivor_{sex}.glb")
    skin = source.doc["skins"][0]
    assert len(skin["joints"]) == 53
    mesh = source.doc["meshes"][0]
    a,eyes = [p["attributes"] for p in mesh["primitives"]]
    p,j,w = [source.array(a[k]) for k in ("POSITION","JOINTS_0","WEIGHTS_0")]
    assert np.allclose(w.sum(axis=1),1.) and w.min() >= 0. and j.max() < 53
    head = skin["joints"].index(next(i for i,n in enumerate(source.doc["nodes"]) if n["name"] == "mixamorig:Head"))
    assert np.all(source.array(eyes["JOINTS_0"])[:,0] == head)
    assert np.all(source.array(eyes["WEIGHTS_0"])[:,0] == 1.)
    jaw = (abs(p[:,0])<.045) & (p[:,1]>1.54) & (p[:,1]<1.61) & (p[:,2]>.072)
    assert jaw.any() and ((j[jaw]==head)*w[jaw]).sum(axis=1).min() > .97
    assert len(source.doc["animations"]) == 20
    for clip in source.doc["animations"]:
        role = clip["name"]
        mat = transforms_for(source,clip)
        assert np.isfinite(mat).all()
        floor = minimum_y(p,j,w,mat)
        print(sex,role,len(mat),"keys min/max mm",np.round(1000*floor.min(),3),np.round(1000*floor.max(),3),flush=True)
        assert floor.min() >= -.0001, (sex,role,"buried")
        if role in CONTACT_ROLES:
            assert floor.max() < .002, (sex,role,"hovering")
        if role == "run":
            assert floor.max() > .02 and floor.min() < .005
        if role in ("walk","run","crouch_walk"):
            assert np.ptp(mat[:,3,2,3]) > .1, (sex,role,"stationary")


for sex in ("male","female"):
    verify(sex)

