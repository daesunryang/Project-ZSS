"""Build single-surface ground versions of the survivor wardrobe with Blender.

Run after build_survivor_parts.py. Pass -- --out <folder> to stage for review.
Positions are metres, Blender Z up. No armature, animations or images in output.
"""
import argparse
from pathlib import Path
import sys

import bpy
from mathutils import Matrix
import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import assets_style_a_items as style
from survivor_rig import Glb, OUTPUT

DEST = Path("assets/models/style_a/items")
FOLDS = ("jacket", "tee", "hoodie", "cargo_pants", "shorts")
PARTS = {
    "cap": "hat_cap", "beanie": "hat_beanie", "trail_hat": "hat_trail",
    "round_glasses": "glasses_round", "square_glasses": "glasses_square",
    "sunglasses": "glasses_sun", "goggles": "glasses_goggles", "cloth_mask": "mask_cloth",
    "backpack": "bag_pack", "sling_bag": "bag_sling", "hip_bag": "bag_hip",
    "work_gloves": "gloves_work",
    "scarf": "neck_scarf", "chain": "neck_chain", "stud_earrings": "ears_stud",
    "watch": "wrist_watch", "wristband": "wrist_band",
}
style.SWATCHES.update(canvas="207d91", faded="489ca3", teal_dark="195464",
                      jersey="486885", rib="2d455c", denim="535853", seam="333b39",
                      khaki="89785b", wax="594f42", fleece="cb8e48", cuff="8f562b")


def folded(name, palette):
    """Fold garments into thirds. The collar, fly and pockets face up."""
    mesh = style.MeshParts()
    base, trim, edge = {
        "jacket": ("canvas", "teal_dark", "faded"), "tee": ("jersey", "rib", "light_blue"),
        "hoodie": ("fleece", "cuff", "jacket_light"), "cargo_pants": ("denim", "seam", "stone"),
        "shorts": ("khaki", "wax", "box_light"),
    }[name]
    leg = name in ("cargo_pants", "shorts")
    w = .31 if leg else .35
    length = .30 if name in ("shorts", "tee") else .38
    h = {"tee": .037, "hoodie": .083, "jacket": .068, "shorts": .045, "cargo_pants": .070}[name]

    def panel(x, y, width, depth, bottom, top, key, cut=.009, inset=.055):
        shape = style.offset(style.chamfer(width, depth, min(cut, width*.3, depth*.3)), x, y)
        style.outline(mesh, shape, bottom, top, key, inset)

    def stud(x, y, z, size=.005):
        style.tube(mesh, size, z, z+.003, "brass", 10, x, y)
        style.tube(mesh, size*.48, z+.003, z+.0035, trim, 8, x, y)

    def cord(path, thickness, key):
        for a,b in zip(path, path[1:]):
            mesh.limb(a,b,thickness,thickness,key,sides=7)

    def pocket(x,y,width,depth,flap):
        t = h+.006
        panel(x,y,width,depth,h-.002,t,base)
        for side in (-1,1):
            mesh.box((x+side*(width*.5-.008),y,t),(.0018,depth-.018,.0015),edge)
        if flap:
            panel(x,y+depth*.36,width+.005,depth*.30,t-.001,t+.004,trim)
            panel(x,y+depth*.38,width+.004,depth*.25,t+.003,t+.006,base)
            stud(x,y+depth*.34,t+.006)

    # Roll one fold under the next. Leave a fine dark line down the selvedge.
    panel(.004,-.006,w-.013,length,.0,h*.52,trim,.024)
    panel(-.004,.007,w,length-.004,h*.32,h*.77,base,.023)
    panel(.0,.0,w-.004,length,h*.61,h,base,.019)
    top = length*.5
    panel(0,-top+.019,w-.029,.014,h-.001,h+.0015,trim)
    if leg:
        panel(0,top-.032,w-.013,.05,h-.002,h+.008,trim)
        panel(0,top-.029,w-.014,.041,h+.006,h+.011,base)
        for x in (-.119,-.054,.057,.118):
            panel(x,top-.034,.016,.055,h+.006,h+.015,base)
        panel(.002,top-.091,.025,.147,h-.001,h+.005,trim)
        panel(-.001,top-.091,.023,.145,h+.004,h+.008,base)
        stud(.005,top-.03,h+.011,.007)
        for s in (-1,1):
            cord([(s*.071,top-.064,h+.002),(s*.135,top-.123,h+.002)],.003,trim)
        if name=="cargo_pants":
            pocket(-.072,-.054,.103,.116,True)
            panel(.088,-.053,.037,.023,h,h+.003,"boot")
        else:
            pocket(.078,-.044,.092,.078,False)
            panel(-.084,-.046,.082,.019,h,h+.003,trim)
    elif name=="jacket":
        panel(0,-.024,.035,length-.066,h-.002,h+.003,trim)
        panel(-.002,-.024,.029,length-.067,h+.003,h+.006,base)
        for y in np.linspace(-.146,.085,5):
            stud(-.002,y,h+.006)
        for s in (-1,1):
            pocket(.089*s,.012,.092,.095,True)
            style.outline(mesh,[(s*x,y) for x,y in
                          [(0,.081),(.057,.171),(.104,.115),(.082,.061),(.046,.091)]],
                          h+.002,h+.019,trim,.09,edge)
        style.outline(mesh,[(-.061,.166),(.061,.166),(0,.074)],h,h+.010,"cream")
        panel(0,.156,.14,.045,h+.010,h+.024,trim)
    elif name=="tee":
        mesh.oval((0,.098,h),(.071,.046,.008),trim,24)
        mesh.oval((0,.102,h+.002),(.059,.036,.007),"text",24)
        panel(0,.121,.036,.012,h+.008,h+.010,"paper")
        pocket(.09,.019,.077,.078,False)
        panel(.099,.053,.029,.012,h+.006,h+.008,"tomato")
    else:
        mesh.oval((0,.128,h),(.151,.097,.045),trim,24)
        mesh.oval((0,.139,h+.015),(.134,.078,.038),base,24)
        mesh.oval((0,.116,h+.043),(.086,.042,.009),trim,24)
        style.outline(mesh,[(-.121,-.134),(.121,-.134),(.115,-.092),(.076,-.041),
                            (-.076,-.041),(-.115,-.092)],h,h+.007,trim,.05,base)
        for s in (-1,1):
            stud(s*.038,.075,h+.036,.007)
            end = -.038+.017*s
            cord([(.038*s,.075,h+.039),(.039*s,.039,h+.01),
                  (.034*s,.009,h+.004),(.042*s,end,h+.011)],.003,"cream")
            style.tube(mesh,.004,h+.008,h+.014,"steel",8,s*.042,end)
    obj=style.mesh_object("wear_"+name,mesh,palette)
    style.polish_mesh(obj, budget_fraction=.46)
    return obj


def footwear(name, palette):
    """Close the ankle with a padded collar instead of exposing the leg cut."""
    mesh = style.MeshParts()
    boot = name=="boots"
    leather, welt, laces = ("box_wood","sole","egg") if boot else ("blue","cream","paper")
    height = .133 if boot else .095
    for s in (-1,1):
        start = len(mesh.vertices)
        # Broad toe, tapered instep and an indented sock liner.
        mesh.rings([(0,0,.0,.055,.142),(0,0,.007,.058,.146),
                    (0,0,.022,.058,.146),(0,0,.028,.056,.144)],welt,22)
        mesh.rings([(0,0,.024,.056,.144),(0,0,.031,.057,.145),
                    (0,0,.034,.056,.144)],"toast" if boot else "stone",22)
        mesh.rings([(0,0,.031,.056,.144),(0,0,.054,.056,.141),
                    (0,0,.065,.054,.134),(0,.045,.080,.049,.09),
                    (0,.072,height-.012,.047,.064)],leather,22)
        mesh.rings([(0,.075,height-.02,.047,.062),(0,.075,height-.008,.05,.064),
                    (0,.075,height,.047,.06),(0,.075,height+.002,.036,.047)],
                   "boot" if boot else "light_blue",22)
        mesh.rings([(0,.075,height+.001,.036,.047),(0,.075,height+.0022,.035,.046)],
                   "text",22)
        # Tongue, crossed laces, metal eyelets and a pull tab.
        def point(side,t):
            return (.021*side,-.066+.092*t,.076+.009*t+(height-.085)*t**2)
        for t in np.linspace(0,1,6):
            x,y,z=point(0,t)
            mesh.box((x,y,z-.010),(.047,.023,.021), "boot" if boot else "teal_dark")
        for side in (-1,1):
            for t in np.linspace(0,1,6):
                x,y,z=point(side,t)
                style.tube(mesh,.0046,z-.006,z+.002,"brass" if boot else "steel",8,x,y)
                if t<1:
                    mesh.limb((x,y,z+.002),point(-side,t+.2),.0026,.0026,laces,sides=6)
        mesh.box((0,.135,height-.013),(.017,.008,.045),"wax" if boot else "tomato")
        for v in mesh.vertices[start:]:
            v.rotate(Matrix.Rotation(.12*s,3,"Z"))
            v.x += s*.070
            v.y -= s*.011
    return style.mesh_object("wear_"+name,mesh,palette)


def fingerless(palette):
    mesh=style.MeshParts()
    for s in (-1,1):
        cx=s*.076
        mesh.oval((cx,0,.019),(.049,.059,.018),"boot",18)
        mesh.box((cx,.043,.019),(.088,.035,.035),"text")
        mesh.box((cx,.041,.038),(.075,.019,.006),"wax")
        style.tube(mesh,.005,.041,.044,"brass",9,cx+s*.027,.041)
        for i in range(4):
            x=cx+s*(i-1.5)*.0215
            y=-.061+.004*(i-1)**2
            mesh.limb((x,-.017,.018),(x,y,.018),.012,.010,"boot",sides=9)
            mesh.limb((x,y+.009,.018),(x,y,.018),.011,.011,"text",sides=9)
            mesh.oval((x,-.018,.033),(.009,.018,.005),"toast",9)
        mesh.limb((cx-.027*s,.012,.017),(cx-.057*s,-.022,.017),.019,.014,"boot",sides=9)
        mesh.limb((cx-.053*s,-.018,.017),(cx-.06*s,-.025,.017),.015,.014,"text",sides=9)
    return style.mesh_object("wear_half_gloves",mesh,palette)


def grounded(name, glb, meshes, palette):
    """Rest the prop on the ground instead of keeping the body's bind pose."""
    prim = meshes[PARTS[name]]["primitives"][0]
    p,rgb = [glb.array(prim["attributes"][k]).astype(float) for k in ("POSITION","COLOR_0")]
    rgb = rgb[:,:3]  # The worn model's optional fourth channel stores bind depth.
    faces = glb.array(prim["indices"]).reshape(-1,3).astype(int)
    x,y,z = p.T
    if name=="work_gloves":
        # Weld the UV splits, or the finger seams shade as hard edges.
        _,keep,back = np.unique(p.round(6),axis=0,return_index=True,return_inverse=True)
        p,rgb,faces = p[keep],rgb[keep],back.reshape(-1)[faces]
        for s in (-1,1):
            # Close the empty cuff with a dark lining that sinks into the glove.
            a = s*p[:,0]
            ring = np.flatnonzero((a>0)&(a<a[a>0].min()+1.e-5))
            center = p[ring].mean(0)
            ring = ring[np.argsort(-s*np.arctan2(*(p[ring]-center)[:,[2,1]].T))]
            first,count = len(p),len(ring)
            p = np.vstack([p,p[ring],center+[s*.022,0,0]])
            rgb = np.vstack([rgb,rgb[ring]*.5,rgb[ring[:1]]*.2])
            step = np.arange(count)
            faces = np.vstack([faces,np.column_stack([np.full(count,first+count),first+step,first+(step+1)%count])])
        # Rotate each forearm into the page and let the empty palm collapse.
        q = np.empty_like(p)
        for s in (-1,1):
            ids = s*p[:,0]>0
            a,b,c = p[ids].T
            q[ids] = np.column_stack([.081*s-s*(c+.066),-s*a,(b-1.47)*.53])
    elif name=="stud_earrings":
        # Studs and hoops on a small jewellery card, pins through the back.
        q=p.copy()
        for s in (-1,1):
            ids=s*x>0
            local=x[ids]-np.mean(x[ids])
            q[ids,0]=local+s*.021
            q[ids,2]=.004+(z[ids]-np.min(z[ids]))*.54
        q[:,1]-=np.mean(q[:,1])
        card = style.MeshParts()
        style.outline(card,style.chamfer(.084,.071,.006),0,.006,"teal_dark",.04)
        card.box((0,.027,.006),(.063,.0018,.001),"brass")
        obj=style.mesh_object("Card",card,palette)
        card_rgb=[style.color(key)[:3] for key in card.material_keys]
        # Use separate loops for the paper and stripe so the pin colours stay intact.
        indices=np.zeros((len(card.vertices),3))
        for polygon,color in zip(card.faces,card_rgb):
            indices[list(polygon)]=color
        obj.data.calc_loop_triangles()
        extra=np.array([tuple(t.vertices) for t in obj.data.loop_triangles])
        bpy.data.objects.remove(obj,do_unlink=True)
        faces=np.vstack((faces,extra+len(p)))
        q=np.vstack((q,np.array(card.vertices)))
        rgb=np.vstack((rgb,indices))
    elif name=="backpack":
        q=np.column_stack((-x,y,-z))
    elif name in ("sling_bag","hip_bag","goggles","cloth_mask","chain"):
        # Lay the soft loops down, keeping the pouch and lens relief.
        q=p.copy()
        if name=="chain":
            q[:,2] -= .89*np.minimum(z,.16)
        else:
            depth={"sling_bag":.079,"hip_bag":.106,"goggles":.066,"cloth_mask":.068}[name]
            loose=np.minimum(z-depth,0.)
            q[:,2] -= .93*loose
            q[:,1] -= loose*.66
    else:
        q=np.column_stack((x,-z,y))
        if name in ("round_glasses","square_glasses","sunglasses"):
            q=q@np.array(Matrix.Rotation(-.20,3,'X')).T
        if name=="wristband":
            q=np.column_stack((y,-z,-x))
        if name=="scarf":
            q[:,2]*=.64
    rgb=np.clip(rgb*1.10+.005,0,1)
    data=bpy.data.meshes.new("wear_"+name)
    data.from_pydata(q.tolist(),[],faces.tolist())
    data.materials.append(palette)
    data.update()
    attr=data.color_attributes.new(name="Palette",type="BYTE_COLOR",domain="POINT")
    attr.data.foreach_set('color',np.column_stack((rgb,np.ones(len(rgb)))).astype(np.float32).ravel())
    data.polygons.foreach_set("use_smooth",np.ones(len(faces),dtype=bool))
    obj=bpy.data.objects.new(data.name,data)
    bpy.context.scene.collection.objects.link(obj)
    count=len(faces)
    bpy.context.view_layer.objects.active=obj
    if name=="work_gloves":
        # The worn fingertips are coarse and look cut off when lying still.
        mod=obj.modifiers.new("Round fingertips","SUBSURF")
        mod.levels=1
        bpy.ops.object.modifier_apply(modifier=mod.name)
        count*=6  # Three quads for each triangle.
    if count>3500:
        mod=obj.modifiers.new("Ground detail","DECIMATE")
        mod.ratio=3200/count
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def build(out):
    out.mkdir(exist_ok=True,parents=True)
    glb=Glb(OUTPUT.parent/"survivor_parts"/"parts_male.glb")
    meshes={m["name"]:m for m in glb.doc["meshes"]}
    names=[*FOLDS,"boots","sneakers","half_gloves",*PARTS]
    expected={f.stem for f in Path("resources/definitions/items").glob("wear_*.tres")}
    if {"wear_"+name for name in names}!=expected:
        raise ValueError("Wearable catalog differs from the model list")
    palette=style.material("Worn cloth and leather",(1,1,1,1),vertex_colors=True)
    bpy.ops.object.select_all(action="DESELECT")
    for name in names:
        if name in FOLDS:
            obj=folded(name,palette)
        elif name in ("boots","sneakers"):
            obj=footwear(name,palette)
        elif name=="half_gloves":
            obj=fingerless(palette)
        else:
            obj=grounded(name,glb,meshes,palette)
        low,high=style.bounds([v.co for v in obj.data.vertices])
        center=(low+high)*.5
        center.z=low.z
        for v in obj.data.vertices:
            v.co-=center
        obj.data.update()
        obj.select_set(True)
        bpy.context.view_layer.objects.active=obj
        if bpy.ops.export_scene.gltf(filepath=str((out/("wear_"+name+".glb")).resolve()),
                export_format="GLB",use_selection=True,export_texcoords=False,
                export_animations=False,export_yup=True)!={"FINISHED"}:
            raise ValueError(name)
        bpy.data.objects.remove(obj,do_unlink=True)
    for stem in sorted(expected):
        obj=style.import_item(out.resolve(),stem)
        mesh=obj.data
        low,high=style.bounds([v.co for v in mesh.vertices])
        if len(mesh.materials)!=1 or len(mesh.color_attributes)!=1 or mesh.uv_layers:
            raise ValueError(f"{stem} must have a single colour surface")
        if max(abs(low.z),abs(high.x+low.x),abs(high.y+low.y))>1.e-5:
            raise ValueError(f"{stem} ground origin")
        if not all(.005<length<1. for length in high-low):
            raise ValueError(f"{stem} invalid size {high-low}")
        print("CHECK",stem,len(mesh.polygons),tuple(round(v,3) for v in high-low))
        bpy.data.objects.remove(obj,do_unlink=True)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out",type=Path,default=DEST)
    args=parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    build(args.out)
