# A scanned Poly Haven tree (millions of triangles) -> a full-looking game tree.
#
# The usual game-tree trick: instead of keeping the scanned leaves one by one (thinning
# them made the crowns look bare), a patch of the real crown is photographed once into a
# "leaf cluster" picture, and the crown is rebuilt from a few hundred cards that carry
# that picture, placed wherever the scan had leaves. Each card's light comes from the
# crown's own round shape (normals point out from the crown's middle), so the crown
# shades as one volume: lit on the sun side, dark underneath. The trunk and big branches
# are the scan's own, simplified. A far version is two crossed pictures of the finished
# tree (4 triangles a side).
#
# Run: blender -b --factory-startup --python tree_build.py -- <src.gltf> <object> <out_dir> <name> <broad|fir> [card m] [wood tris] [seed]
import bpy, bmesh, sys, os, math, random
import numpy as np
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OBJ, OUT, NAME, KIND = argv[:5]
CARD = float(argv[5]) if len(argv) > 5 else (1.6 if KIND == "broad" else 1.4)
WOOD_TRIS = int(argv[6]) if len(argv) > 6 else 2500
SEED = int(argv[7]) if len(argv) > 7 else 7
rnd = random.Random(SEED)
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
src = bpy.data.objects[OBJ]
for o in list(bpy.data.objects):
    if o != src:
        bpy.data.objects.remove(o, do_unlink=True)
src.parent = None
src.data.transform(src.matrix_world)
src.matrix_world = Matrix.Identity(4)
me = src.data

def is_leaf(m):
    n = m.name.lower()
    return "lea" in n or "twig" in n

def is_dead(m):
    return "dead" in m.name.lower()

# ---- split into leaves and wood -------------------------------------------------
mi = np.zeros(len(me.polygons), dtype=np.int32)
me.polygons.foreach_get("material_index", mi)
leaf_ids = [i for i, m in enumerate(me.materials) if is_leaf(m)]
co = np.zeros(len(me.vertices) * 3, dtype=np.float32)
me.vertices.foreach_get("co", co)
co = co.reshape(-1, 3)
lv = np.zeros(len(me.loops), dtype=np.int32)
me.loops.foreach_get("vertex_index", lv)
ls = np.zeros(len(me.polygons), dtype=np.int32)
me.polygons.foreach_get("loop_start", ls)
leaf_poly = np.isin(mi, leaf_ids)
leaf_pts = co[lv[ls[leaf_poly]]]          # one point per leaf triangle
base_xy = co[:, :2][co[:, 2] < co[:, 2].min() + 0.3].mean(axis=0)
ground = co[:, 2].min()
print("TREE leaf tris", int(leaf_poly.sum()), "points", len(leaf_pts), "base", base_xy, "ground", ground)

def keep_only(obj, poly_mask):
    """Delete every polygon not in poly_mask (edit-mode delete, fast on big meshes)."""
    m = obj.data
    sel = np.logical_not(poly_mask)
    m.polygons.foreach_set("select", sel)
    m.vertices.foreach_set("select", np.zeros(len(m.vertices), dtype=bool))
    m.edges.foreach_set("select", np.zeros(len(m.edges), dtype=bool))
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.view_layer.objects:
        o.select_set(o == obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.object.mode_set(mode="OBJECT")
    m.polygons.foreach_set("select", sel)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="FACE")
    bpy.ops.object.mode_set(mode="OBJECT")

def dup(obj, name):
    o = obj.copy()
    o.data = obj.data.copy()
    o.name = name
    bpy.context.scene.collection.objects.link(o)
    return o

# ---- 1. the leaf cluster picture --------------------------------------------------
# The densest patch of the crown, photographed straight on with no light (its true
# colour); the game lights it.
vox = CARD * 0.8
keys = np.floor(leaf_pts / vox).astype(np.int64)
uniq, inv, cnt = np.unique(keys, axis=0, return_inverse=True, return_counts=True)
inv = inv.reshape(-1)
# a dense patch on the outside of the crown (not the trunk's middle)
cent = leaf_pts.mean(axis=0)
cell_c = (uniq + 0.5) * vox
rad = np.linalg.norm((cell_c - cent)[:, :2], axis=1)
score = cnt * (0.5 + rad / max(rad.max(), 1e-3))
best = int(np.argmax(score))
pc = Vector(leaf_pts[inv == best].mean(axis=0))
R = CARD * 0.55

def emission_material(mat):
    """Same picture and cut-out, but drawn as pure colour (no light) for the photograph."""
    nt = mat.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    col = bsdf.inputs["Base Color"].links[0].from_socket if bsdf and bsdf.inputs["Base Color"].links else None
    alp = bsdf.inputs["Alpha"].links[0].from_socket if bsdf and bsdf.inputs["Alpha"].links else None
    em = nt.nodes.new("ShaderNodeEmission")
    if col:
        nt.links.new(col, em.inputs["Color"])
    else:
        em.inputs["Color"].default_value = bsdf.inputs["Base Color"].default_value
    if alp:
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        mx = nt.nodes.new("ShaderNodeMixShader")
        gt = nt.nodes.new("ShaderNodeMath"); gt.operation = "GREATER_THAN"; gt.inputs[1].default_value = 0.75
        nt.links.new(alp, gt.inputs[0])
        nt.links.new(gt.outputs[0], mx.inputs[0])
        nt.links.new(tr.outputs[0], mx.inputs[1])
        nt.links.new(em.outputs[0], mx.inputs[2])
        nt.links.new(mx.outputs[0], out.inputs["Surface"])
    else:
        nt.links.new(em.outputs[0], out.inputs["Surface"])
    try:
        mat.surface_render_method = "DITHERED"
    except Exception:
        pass

def setup_render(w, h):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.film_transparent = True
    sc.render.resolution_x = w
    sc.render.resolution_y = h
    sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    try:
        sc.eevee.taa_render_samples = 16
    except Exception:
        pass
    if sc.world is None:
        sc.world = bpy.data.worlds.new("W")
    sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[1].default_value = 0.0

def ortho_cam(target, direction, scale, up=Vector((0, 0, 1)), aspect=1.0):
    cam = bpy.data.objects.get("CapCam")
    if cam is None:
        cam = bpy.data.objects.new("CapCam", bpy.data.cameras.new("CapCam"))
        bpy.context.scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = scale
    cam.data.clip_start = 0.01
    cam.data.clip_end = 500
    d = direction.normalized()
    cam.location = target - d * 100
    q = (-d).to_track_quat("-Z", "Y") if abs(d.z) < 0.99 else Matrix.Rotation(0, 4, "Z").to_quaternion()
    if abs(d.z) >= 0.99:
        cam.rotation_mode = "XYZ"
        cam.rotation_euler = (0, 0, 0) if d.z < 0 else (math.pi, 0, 0)
    else:
        cam.rotation_mode = "QUATERNION"
        cam.rotation_quaternion = d.to_track_quat("-Z", "Y")
    bpy.context.scene.camera = cam
    return cam

def render_to(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)

LEAF = argv[8] if len(argv) > 8 else ""
leaf_png = os.path.join(OUT, NAME + "_leaf.png")
if LEAF:
    import shutil
    if os.path.abspath(LEAF) != os.path.abspath(leaf_png): shutil.copyfile(LEAF, leaf_png)
else:
    leafobj = dup(src, "cap_leaves")
    pmid = co[lv[ls]]
    near = leaf_poly & (np.linalg.norm(pmid - np.array(pc), axis=1) < R * 1.15)
    keep_only(leafobj, near)
    for m in leafobj.data.materials:
        pass
    setup_render(1024, 1024)
    cap_mats = {}
    for i, m in enumerate(leafobj.data.materials):
        c = m.copy()
        emission_material(c)
        leafobj.data.materials[i] = c
    src.hide_render = True
    # photograph from outside the crown (broadleaf) or from above (fir: its twigs lie flat)
    if KIND == "fir":
        view = Vector((0, 0, -1))
    else:
        out_dir = (pc - Vector(cent)); out_dir.z = 0
        view = -(out_dir.normalized() if out_dir.length > 0.01 else Vector((1, 0, 0)))
    ortho_cam(pc, view, R * 2)
    leaf_png = os.path.join(OUT, NAME + "_leaf.png")
    render_to(leaf_png)
    bpy.data.objects.remove(leafobj, do_unlink=True)
def bleed(path):
    """Gaps in a cut-out picture take the leaves' own colour, not black, so the edges of
    the leaves do not get dark outlines when the picture is drawn smaller."""
    im = bpy.data.images.load(path)
    w, h = im.size
    px = np.array(im.pixels[:]).reshape(h, w, 4)
    solid = px[..., 3] > 0.5
    if solid.any():
        rgb = px[..., :3].copy()
        filled = solid.copy()
        for _ in range(12):   # grow the colour outwards a few pixels
            acc = np.zeros_like(rgb); n = np.zeros((h, w, 1))
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                sh = np.roll(np.roll(rgb * filled[..., None], dy, 0), dx, 1)
                sf = np.roll(np.roll(filled, dy, 0), dx, 1)[..., None]
                acc += sh; n += sf
            grow = (~filled) & (n[..., 0] > 0)
            rgb[grow] = (acc[grow] / n[grow])
            filled |= grow
        rgb[~filled] = px[solid][:, :3].mean(axis=0)
        px[..., :3] = rgb
        im.pixels[:] = px.reshape(-1)
        im.filepath_raw = path; im.file_format = "PNG"; im.save()
    bpy.data.images.remove(im)

bleed(leaf_png)
print("TREE leaf picture", leaf_png, "centre", tuple(pc))

# ---- 2. the cards -------------------------------------------------------------------
cell_vox = CARD * (0.62 if KIND == "broad" else 0.55)
keys = np.floor(leaf_pts / cell_vox).astype(np.int64)
uniq, inv, cnt = np.unique(keys, axis=0, return_inverse=True, return_counts=True)
inv = inv.reshape(-1)
sums = np.zeros((len(uniq), 3))
np.add.at(sums, inv, leaf_pts)
cents = sums / cnt[:, None]
thr = max(3, np.percentile(cnt, 25))
cards = cents[cnt >= thr]
if KIND == "broad":
    # no leaves hanging down to your head: the crown starts a third of the way up
    zhi = leaf_pts[:, 2].max()
    cards = cards[cards[:, 2] > ground + (zhi - ground) * 0.4]
print("TREE cells", len(uniq), "cards", len(cards))

lo = leaf_pts.min(axis=0); hi = leaf_pts.max(axis=0)
ccen = (lo + hi) / 2
crad = np.maximum((hi - lo) / 2, 0.5)

verts, norms, uvs, faces = [], [], [], []

def crown_normal(p):
    d = (np.array(p) - ccen) / crad
    if KIND == "fir":
        d[2] = d[2] * 0.4 + 0.6   # a fir's skirt faces out and a little up
    else:
        d[2] += 0.25
    n = Vector(d)
    return n.normalized() if n.length > 1e-4 else Vector((0, 0, 1))

def quad(c, a, b, n_dir):
    """A two-sided card: centre c, half-axes a and b; both sides carry the crown normal."""
    rot = rnd.randrange(4); fl = rnd.random() < 0.5
    uvq = [(0, 0), (1, 0), (1, 1), (0, 1)]
    uvq = uvq[rot:] + uvq[:rot]
    if fl:
        uvq = [(1 - u, v) for u, v in uvq]
    corners = [c - a - b, c + a - b, c + a + b, c - a + b]
    for side in (0, 1):
        i0 = len(verts)
        for k in range(4):
            verts.append(corners[k]); uvs.append(uvq[k])
            norms.append(crown_normal(corners[k]) * 0.75 + n_dir * 0.25)
        faces.append((i0, i0 + 1, i0 + 2, i0 + 3) if side == 0 else (i0 + 3, i0 + 2, i0 + 1, i0))

for p in cards:
    c = Vector(p)
    s = CARD * rnd.uniform(0.8, 1.15) / 2
    radial = Vector(((p - ccen)[0], (p - ccen)[1], 0))
    radial = radial.normalized() if radial.length > 0.05 else Vector((1, 0, 0))
    if KIND == "fir":
        # twigs droop out from the trunk: a card tilted down and away, plus a thin upright one
        n = (Vector((0, 0, 1)) + radial * rnd.uniform(0.35, 0.7) + Vector((rnd.uniform(-.2, .2), rnd.uniform(-.2, .2), 0))).normalized()
    else:
        n = (radial * 0.8 + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.6, 1)))).normalized()
    a = n.cross(Vector((0, 0, 1)) if abs(n.z) < 0.9 else Vector((1, 0, 0))).normalized()
    ang = rnd.uniform(0, math.tau)
    a = (Matrix.Rotation(ang, 3, n) @ a).normalized()
    b = n.cross(a).normalized()
    quad(c, a * s, b * s, crown_normal(p))
    if rnd.random() < (0.5 if KIND == "broad" else 0.3):
        # the crossing card, so the patch never goes edge-on to you
        quad(c, a * s, n * s * (0.8 if KIND == "broad" else 0.5), crown_normal(p))

cm = bpy.data.meshes.new(NAME + "_leaves")
cm.from_pydata([tuple(v) for v in verts], [], faces)
uvl = cm.uv_layers.new(name="UVMap")
for poly in cm.polygons:
    for li in poly.loop_indices:
        uvl.data[li].uv = uvs[cm.loops[li].vertex_index]
cm.normals_split_custom_set_from_vertices([tuple(n.normalized()) for n in norms])
cards_obj = bpy.data.objects.new(NAME + "_leaves", cm)
bpy.context.scene.collection.objects.link(cards_obj)

lm = bpy.data.materials.new(NAME + "_leaves")
lm.use_nodes = True
nt = lm.node_tree
bsdf = nt.nodes["Principled BSDF"]
img = bpy.data.images.load(leaf_png)
tx = nt.nodes.new("ShaderNodeTexImage"); tx.image = img
nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
gt = nt.nodes.new("ShaderNodeMath"); gt.operation = "GREATER_THAN"; gt.inputs[1].default_value = 0.5
nt.links.new(tx.outputs["Alpha"], gt.inputs[0])
nt.links.new(gt.outputs[0], bsdf.inputs["Alpha"])
bsdf.inputs["Roughness"].default_value = 0.8
cm.materials.append(lm)

# ---- 3. the wood ----------------------------------------------------------------------
wood = dup(src, NAME + "_wood")
wood_mask = np.logical_not(leaf_poly)
keep_only(wood, wood_mask)
n0 = len(wood.data.polygons)
bpy.context.view_layer.objects.active = wood
# weld the scan's seams first, or simplifying tears the bark apart along them
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.002)
bpy.ops.object.mode_set(mode="OBJECT")
# the scan's twigs are thousands of loose little pieces the crown hides anyway: keep
# only the trunk and the real limbs (pieces longer than a share of the tree's height)
wm = wood.data
nv = len(wm.vertices)
ev = np.zeros(len(wm.edges) * 2, dtype=np.int64); wm.edges.foreach_get("vertices", ev); ev = ev.reshape(-1, 2)
lab = np.arange(nv)
for _ in range(200):
    a, b = lab[ev[:, 0]], lab[ev[:, 1]]
    m = np.minimum(a, b)
    np.minimum.at(lab, ev[:, 0], m); np.minimum.at(lab, ev[:, 1], m)
    np.minimum.at(lab, a, m); np.minimum.at(lab, b, m)
    lab = lab[lab]
    if np.array_equal(lab[ev[:, 0]], lab[ev[:, 1]]):
        break
wc = np.zeros(nv * 3, dtype=np.float32); wm.vertices.foreach_get("co", wc); wc = wc.reshape(-1, 3)
roots, li = np.unique(lab, return_inverse=True)
mn = np.full((len(roots), 3), 1e9); mx = np.full((len(roots), 3), -1e9)
np.minimum.at(mn, li, wc); np.maximum.at(mx, li, wc)
ext = np.linalg.norm(mx - mn, axis=1)
treeH = wc[:, 2].max() - wc[:, 2].min()
big = ext > treeH * (0.18 if KIND == "broad" else 0.08)
wls = np.zeros(len(wm.polygons), dtype=np.int32); wm.polygons.foreach_get("loop_start", wls)
wlv = np.zeros(len(wm.loops), dtype=np.int32); wm.loops.foreach_get("vertex_index", wlv)
keep_only(wood, big[li[wlv[wls]]])
print("TREE wood pieces", len(roots), "kept", int(big.sum()), "faces now", len(wood.data.polygons))
bpy.context.view_layer.objects.active = wood
# (simplified afterwards by tools/assets/wood_simplify.mjs: meshoptimizer keeps scanned bark whole)
print("TREE wood", n0, "->", len(wood.data.polygons))
# drop the original textures' loose dead-branch material slots that ended unused
bpy.data.objects.remove(src, do_unlink=True)

# move the trunk's foot to the origin
for o in (wood, cards_obj):
    o.data.transform(Matrix.Translation((-base_xy[0], -base_xy[1], -ground)))

# ---- 4. the far version: two crossed pictures of the finished tree ---------------------
cap = []
for o in (wood, cards_obj):
    d = dup(o, o.name + "_cap")
    d.hide_render = False
    for i, m in enumerate(d.data.materials):
        c = m.copy(); emission_material(c); d.data.materials[i] = c
    cap.append(d)
wood.hide_render = True; cards_obj.hide_render = True
bb = np.array([v.co[:] for v in cards_obj.data.vertices] + [v.co[:] for v in wood.data.vertices])
H = float(bb[:, 2].max()) * 1.02
W = float(np.abs(bb[:, :2]).max()) * 2 * 1.03      # centred on the trunk
PW, PH = 512, int(round(512 * H / W / 8)) * 8
if PH > 1024:
    PW, PH = int(round(1024 * W / H / 8)) * 8, 1024
PH = max(PH, 64); PW = max(PW, 64)
setup_render(PW, PH)
far_pngs = []
for k, dv in enumerate((Vector((0, 1, 0)), Vector((1, 0, 0)))):
    ortho_cam(Vector((0, 0, H / 2)), dv, max(W, H))
    p = os.path.join(OUT, NAME + "_far%d.png" % k)
    render_to(p); far_pngs.append(p)
for d in cap:
    bpy.data.objects.remove(d, do_unlink=True)
wood.hide_render = False; cards_obj.hide_render = False

# the two views side by side in one picture
a = bpy.data.images.load(far_pngs[0]); b = bpy.data.images.load(far_pngs[1])
atlas = bpy.data.images.new(NAME + "_far", PW * 2, PH, alpha=True)
pa = np.array(a.pixels[:]).reshape(PH, PW, 4); pb = np.array(b.pixels[:]).reshape(PH, PW, 4)
atlas.pixels[:] = np.concatenate([pa, pb], axis=1).reshape(-1)
far_png = os.path.join(OUT, NAME + "_far.png")
atlas.filepath_raw = far_png; atlas.file_format = "PNG"; atlas.save()
bleed(far_png)
for p in far_pngs:
    os.remove(p)

fv, fn, fu, ff = [], [], [], []
for k, (ax, u0) in enumerate(((Vector((1, 0, 0)), 0.0), (Vector((0, -1, 0)), 0.5))):
    hw = W / 2
    cs = [(-hw, 0.0), (hw, 0.0), (hw, H), (-hw, H)]
    uv = [(u0, 0), (u0 + 0.5, 0), (u0 + 0.5, 1), (u0, 1)]
    for side_ in (0, 1):
        i0 = len(fv)
        for (x, z), t in zip(cs, uv):
            p = ax * x + Vector((0, 0, z))
            fv.append(p); fu.append(t)
            nn = Vector((p.x, p.y, 0)) / max(hw, 0.1) * 0.6 + Vector((0, 0, 0.5 + (z / H - 0.5) * 0.8))
            fn.append(nn.normalized())
        ff.append((i0, i0 + 1, i0 + 2, i0 + 3) if side_ == 0 else (i0 + 3, i0 + 2, i0 + 1, i0))
fm = bpy.data.meshes.new(NAME + "_far")
fm.from_pydata([tuple(v) for v in fv], [], ff)
ful = fm.uv_layers.new(name="UVMap")
for poly in fm.polygons:
    for li in poly.loop_indices:
        ful.data[li].uv = fu[fm.loops[li].vertex_index]
fm.normals_split_custom_set_from_vertices([tuple(n) for n in fn])
fmat = bpy.data.materials.new(NAME + "_far")
fmat.use_nodes = True
fnt = fmat.node_tree; fb = fnt.nodes["Principled BSDF"]
ftx = fnt.nodes.new("ShaderNodeTexImage"); ftx.image = bpy.data.images.load(far_png)
fnt.links.new(ftx.outputs["Color"], fb.inputs["Base Color"])
fg = fnt.nodes.new("ShaderNodeMath"); fg.operation = "GREATER_THAN"; fg.inputs[1].default_value = 0.5
fnt.links.new(ftx.outputs["Alpha"], fg.inputs[0]); fnt.links.new(fg.outputs[0], fb.inputs["Alpha"])
fb.inputs["Roughness"].default_value = 0.85
fm.materials.append(fmat)
far_obj = bpy.data.objects.new(NAME + "_far", fm)
bpy.context.scene.collection.objects.link(far_obj)

# ---- 5. export ----------------------------------------------------------------------------
def export(objs, path):
    for o in bpy.context.view_layer.objects:
        o.select_set(o in objs)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_normals=True, export_yup=True, export_image_format="AUTO")

export([wood, cards_obj], os.path.join(OUT, NAME + ".glb"))
export([far_obj], os.path.join(OUT, NAME + "_far.glb"))
print("TREE done", NAME, "wood tris", len(wood.data.polygons), "card quads", len(cm.polygons), "height", round(H, 2), "width", round(W, 2))
