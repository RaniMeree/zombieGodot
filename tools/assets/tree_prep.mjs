// A scanned Poly Haven tree (millions of triangles) -> a game tree.
// Simplifying the leaves the normal way shreds them into loose triangles, so instead:
// each leaf spray (one connected piece of the leaf mesh) is kept or dropped whole, the
// kept ones grown a little so the crown stays as full, and each kept spray is simplified
// on its own. Trunk and branches are simplified normally. The leaf picture has a black
// background and no alpha map: the alpha is made from the picture itself.
// Usage: node tree_prep.mjs <raw_dir> <id> <out.glb> <keep_fraction> <wood_tris>
import { NodeIO } from "@gltf-transform/core";
import { ALL_EXTENSIONS } from "@gltf-transform/extensions";
import { weld, simplify, prune, dedup, compactPrimitive } from "@gltf-transform/functions";
import { MeshoptSimplifier } from "meshoptimizer";
import sharp from "sharp"; import fs from "fs"; import path from "path";
await MeshoptSimplifier.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const [raw, id, out, keepS, woodS, growS] = process.argv.slice(2);
const keep = Number(keepS), woodTris = Number(woodS);
const doc = await io.read(path.join(raw, id, id + ".gltf"));
const root = doc.getRoot();
const mesh = root.listMeshes()[0];
// some files hold several trees side by side: keep the first
for (const n of root.listNodes()) if (n.getMesh() && n.getMesh() !== mesh) n.dispose();
for (const m of root.listMeshes()) if (m !== mesh) m.dispose();
for (const n of root.listNodes()) if (n.getMesh() === mesh) { n.setTranslation([0, 0, 0]); }
const prims = mesh.listPrimitives();
const isLeaf = (p) => p.getMaterial().getAlphaMode() !== "OPAQUE";
let rnd = 12345; const rand = () => ((rnd = (rnd * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff);

for (const p of prims) {
  if (!isLeaf(p)) continue;
  const pos = p.getAttribute("POSITION").getArray();
  const idx = p.getIndices().getArray();
  const nV = pos.length / 3;
  // connected pieces by shared vertex index
  const par = new Int32Array(nV); for (let i = 0; i < nV; i++) par[i] = i;
  const find = (a) => { while (par[a] !== a) { par[a] = par[par[a]]; a = par[a]; } return a; };
  for (let t = 0; t < idx.length; t += 3) { const a = find(idx[t]), b = find(idx[t + 1]), c = find(idx[t + 2]); par[b] = a; par[find(c)] = a; }
  const comp = new Map();
  for (let t = 0; t < idx.length; t += 3) { const r = find(idx[t]); if (!comp.has(r)) comp.set(r, []); comp.get(r).push(t); }
  const grow = growS ? Number(growS) : Math.min(1.9, Math.pow(1 / keep, 0.35));
  const attrs = p.listSemantics().map((sem) => [sem, p.getAttribute(sem)]);
  const outA = Object.fromEntries(attrs.map(([sem, acc]) => [sem, []]));
  const out_idx = [];
  let kept = 0, nOut = 0;
  for (const [, tris] of comp) {
    if (rand() > keep) continue;
    kept++;
    const map = new Map(); const lpos = [];
    const local = [];
    for (const t of tris) for (let j = 0; j < 3; j++) {
      const v = idx[t + j];
      if (!map.has(v)) { map.set(v, map.size); lpos.push(pos[v * 3], pos[v * 3 + 1], pos[v * 3 + 2]); }
      local.push(map.get(v));
    }
    let cx = 0, cy = 0, cz = 0; const nv = map.size;
    for (let i = 0; i < nv; i++) { cx += lpos[i * 3]; cy += lpos[i * 3 + 1]; cz += lpos[i * 3 + 2]; }
    cx /= nv; cy /= nv; cz /= nv;
    const P = new Float32Array(lpos);
    for (let i = 0; i < nv; i++) { P[i * 3] = cx + (P[i * 3] - cx) * grow; P[i * 3 + 1] = cy + (P[i * 3 + 1] - cy) * grow; P[i * 3 + 2] = cz + (P[i * 3 + 2] - cz) * grow; }
    let L = new Uint32Array(local);
    if (L.length > 12) {
      const target = Math.max(6, Math.floor(L.length * 0.12 / 3) * 3);
      [L] = MeshoptSimplifier.simplify(L, P, 3, target, 0.25, []);
    }
    const olds = [...map.keys()];
    for (let i = 0; i < nv; i++) {
      for (const [sem, acc] of attrs) {
        const sz = acc.getElementSize();
        if (sem === "POSITION") outA[sem].push(P[i * 3], P[i * 3 + 1], P[i * 3 + 2]);
        else { const arr = acc.getArray(); for (let c = 0; c < sz; c++) outA[sem].push(arr[olds[i] * sz + c]); }
      }
    }
    for (const i of L) out_idx.push(i + nOut);
    nOut += nv;
  }
  for (const [sem, acc] of attrs) acc.setArray(new Float32Array(outA[sem]));
  p.getIndices().setArray(new Uint32Array(out_idx));
  console.log("leaf sprays", comp.size, "kept", kept, "grown x" + grow.toFixed(2), "tris", out_idx.length / 3, "verts", nOut);
  // alpha from the picture (black background)
  const mat = p.getMaterial();
  const tex = mat.getBaseColorTexture();
  const { data, info } = await sharp(Buffer.from(tex.getImage())).removeAlpha().raw().toBuffer({ resolveWithObject: true });
  const n = info.width * info.height, rgba = Buffer.alloc(n * 4);
  // Poly Haven's own alpha map when there is one (the fir's twig picture has no black background)
  const amap = path.join(raw, id, "textures", mat.getName() + "_alpha_1k.jpg");
  const alpha = fs.existsSync(amap) ? await sharp(amap).greyscale().resize(info.width, info.height).raw().toBuffer() : null;
  if (alpha) console.log("alpha map", path.basename(amap));
  for (let i = 0; i < n; i++) {
    const r = data[i * 3], g = data[i * 3 + 1], b = data[i * 3 + 2];
    rgba[i * 4] = r; rgba[i * 4 + 1] = g; rgba[i * 4 + 2] = b;
    rgba[i * 4 + 3] = alpha ? alpha[i] : (Math.max(r, g, b) > 22 ? 255 : 0);
  }
  tex.setImage(await sharp(rgba, { raw: { width: info.width, height: info.height, channels: 4 } }).png().toBuffer()).setMimeType("image/png").setURI(id + "_leaves_alpha.png");
  mat.setAlphaMode("MASK").setAlphaCutoff(0.5).setDoubleSided(true);
}

// trunk and branches: split them into their own mesh, simplify, put back
const wood = prims.filter((p) => !isLeaf(p));
const woodT0 = wood.reduce((s, p) => s + p.getIndices().getCount() / 3, 0);
for (const p of wood) {
  const pos = p.getAttribute("POSITION").getArray();
  const idx = p.getIndices().getArray();
  const share = (p.getIndices().getCount() / 3) / woodT0;
  const target = Math.floor(woodTris * share) * 3;
  let [simp] = MeshoptSimplifier.simplify(new Uint32Array(idx), pos, 3, target, 0.02, []);
  if (simp.length > target * 4) [simp] = MeshoptSimplifier.simplifySloppy(new Uint32Array(idx), pos, 3, null, target, 0.05);
  p.getIndices().setArray(new Uint32Array(simp));
  compactPrimitive(p);
  console.log("wood", p.getMaterial().getName(), idx.length / 3, "->", simp.length / 3);
}
await doc.transform(prune(), dedup());
await io.write(out, doc);
console.log(out, (fs.statSync(out).size / 1e6).toFixed(2), "MB");
