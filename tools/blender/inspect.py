import bpy, sys, json
argv = sys.argv[sys.argv.index("--")+1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=argv[0])
out = []
for o in bpy.data.objects:
    if o.type != 'MESH': continue
    me = o.data
    mats = {}
    for p in me.polygons:
        m = me.materials[p.material_index].name if me.materials else "-"
        mats[m] = mats.get(m, 0) + 1
    out.append({"name": o.name, "faces": len(me.polygons), "dims": [round(x,2) for x in o.dimensions], "loc": [round(x,2) for x in o.location], "mats": mats})
print("INSPECT", json.dumps(out))
