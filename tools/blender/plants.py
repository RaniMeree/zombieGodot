# Bushes and the grass picture, for the game (same card method as tree_build.py).
#   bush:  blender -b --factory-startup --python plants.py -- bush <leaf.png> <out.glb> <width m> <height m> <seed> [cards]
#          A round bush of leaf-cluster cards filling an egg shape, light from its own
#          round shape (normals point out from its middle), cut flat at the ground.
#   grass: blender -b --factory-startup --python plants.py -- grass <src.gltf> <out.png>
#          A side picture of a scanned grass clump (Poly Haven), its true colour, no light.
import bpy, sys, math, random, os
import numpy as np
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
MODE = argv[0]
bpy.ops.wm.read_factory_settings(use_empty=True)


def card_material(name, png):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    tx = nt.nodes.new("ShaderNodeTexImage"); tx.image = bpy.data.images.load(png)
    nt.links.new(tx.outputs["Color"], b.inputs["Base Color"])
    gt = nt.nodes.new("ShaderNodeMath"); gt.operation = "GREATER_THAN"; gt.inputs[1].default_value = 0.5
    nt.links.new(tx.outputs["Alpha"], gt.inputs[0]); nt.links.new(gt.outputs[0], b.inputs["Alpha"])
    b.inputs["Roughness"].default_value = 0.85
    return m


if MODE == "bush":
    png, out, W, H, seed = argv[1], argv[2], float(argv[3]), float(argv[4]), int(argv[5])
    N = int(argv[6]) if len(argv) > 6 else 70
    rnd = random.Random(seed)
    rx, rz = W / 2, H / 2
    cen = Vector((0, 0, rz * 0.85))
    verts, norms, uvs, faces = [], [], [], []

    def nrm(p):
        d = Vector(((p.x - cen.x) / rx, (p.y - cen.y) / rx, (p.z - cen.z) / rz + 0.3))
        return d.normalized()

    for i in range(N):
        # mostly near the surface of the egg: a full outline, a hollow middle
        while True:
            v = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
            if 0.05 < v.length <= 1:
                break
        v = v.normalized() * (rnd.random() ** 0.35)
        c = cen + Vector((v.x * rx * 0.85, v.y * rx * 0.85, v.z * rz * 0.85))
        if c.z < 0.12:
            c.z = 0.12 + rnd.uniform(0, 0.1)
        s = min(W, H) * rnd.uniform(0.28, 0.4)
        n = (Vector((c.x, c.y, 0)).normalized() * 0.7 + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.3, 1)))).normalized()
        a = n.cross(Vector((0, 0, 1)) if abs(n.z) < 0.9 else Vector((1, 0, 0))).normalized()
        a = (Matrix.Rotation(rnd.uniform(0, math.tau), 3, n) @ a).normalized()
        b = n.cross(a).normalized()
        for (ax, bx) in ((a, b), (a, n)):
            corners = [c - ax * s - bx * s, c + ax * s - bx * s, c + ax * s + bx * s, c - ax * s + bx * s]
            corners = [Vector((q.x, q.y, max(q.z, 0.0))) for q in corners]
            rot = rnd.randrange(4)
            uvq = [(0, 0), (1, 0), (1, 1), (0, 1)]
            uvq = uvq[rot:] + uvq[:rot]
            for side in (0, 1):
                i0 = len(verts)
                for k in range(4):
                    verts.append(corners[k]); uvs.append(uvq[k]); norms.append(nrm(corners[k]))
                faces.append((i0, i0 + 1, i0 + 2, i0 + 3) if side == 0 else (i0 + 3, i0 + 2, i0 + 1, i0))
    me = bpy.data.meshes.new("bush")
    me.from_pydata([tuple(v) for v in verts], [], faces)
    uvl = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for li in poly.loop_indices:
            uvl.data[li].uv = uvs[me.loops[li].vertex_index]
    me.normals_split_custom_set_from_vertices([tuple(n) for n in norms])
    me.materials.append(card_material(os.path.basename(out).split(".")[0], png))
    ob = bpy.data.objects.new(os.path.basename(out).split(".")[0], me)
    bpy.context.scene.collection.objects.link(ob)
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_normals=True, export_yup=True)
    print("PLANT bush", out, "quads", len(faces))

elif MODE == "grass":
    # A strip of grass, blade by blade: a few hundred thin curved blades, darker at the
    # foot, lighter at the tip, some dry. (The scanned grass's blades are too thin for a
    # card: drawn small they average into their black background.)
    out = argv[2]
    rnd = random.Random(5)
    W = 1.6
    verts, faces, cols = [], [], []
    for i in range(170):   # sparse: many cards overlap in the game
        x = rnd.uniform(-W / 2 + 0.03, W / 2 - 0.03)
        y = rnd.uniform(-0.2, 0.2)
        h = rnd.uniform(0.22, 0.62) * (1.25 if rnd.random() < 0.15 else 1.0)
        w = rnd.uniform(0.006, 0.012)
        lean = rnd.uniform(-0.35, 0.35)
        dry = rnd.random() < 0.14
        base = (0.12, 0.2, 0.05) if not dry else (0.32, 0.28, 0.14)
        tip = (rnd.uniform(0.33, 0.45), rnd.uniform(0.45, 0.56), rnd.uniform(0.14, 0.22)) if not dry else (0.62, 0.56, 0.34)
        segs = 4
        ring = []
        for s in range(segs + 1):
            t = s / segs
            px = x + lean * h * t * t
            pz = h * t
            ww = w * (1 - t) + 0.0005
            ring.append(((px - ww, y, pz), (px + ww, y, pz), t))
        for s in range(segs):
            i0 = len(verts)
            a, b = ring[s], ring[s + 1]
            for p, t in ((a[0], a[2]), (a[1], a[2]), (b[1], b[2]), (b[0], b[2])):
                verts.append(p)
                c = tuple((base[k] + (tip[k] - base[k]) * t) ** 2.2 for k in range(3))   # sRGB -> linear
                cols.append(c + (1.0,))
            faces.append((i0, i0 + 1, i0 + 2, i0 + 3))
    me = bpy.data.meshes.new("grass")
    me.from_pydata(verts, [], faces)
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, c in enumerate(cols):
        ca.data[i].color = c
    ob = bpy.data.objects.new("grass", me)
    bpy.context.scene.collection.objects.link(ob)
    m = bpy.data.materials.new("g"); m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    at = nt.nodes.new("ShaderNodeVertexColor"); at.layer_name = "Col"
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(at.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs[0], nt.nodes["Material Output"].inputs["Surface"])
    me.materials.append(m)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"; sc.render.film_transparent = True
    sc.render.resolution_x = 1024; sc.render.resolution_y = 512
    sc.view_settings.view_transform = "Standard"
    sc.world = bpy.data.worlds.new("W")
    cam = bpy.data.objects.new("C", bpy.data.cameras.new("C")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = W
    cam.location = Vector((0, -50, W / 4))
    cam.rotation_mode = "QUATERNION"; cam.rotation_quaternion = Vector((0, 1, 0)).to_track_quat("-Z", "Y")
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print("PLANT grass picture", out)
