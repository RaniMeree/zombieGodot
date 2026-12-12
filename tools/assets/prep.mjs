// Poly Haven glTF -> a game-ready .glb: welded, simplified to a triangle budget (meshoptimizer),
// textures kept at 1k; leaf/grass materials get their separate alpha map merged into the colour (PNG).
// Usage: node prep.mjs <raw_dir> <out_dir> id:tris[:name] ...
import { NodeIO } from "@gltf-transform/core";
import { ALL_EXTENSIONS } from "@gltf-transform/extensions";
import { weld, simplify, dedup, prune } from "@gltf-transform/functions";
import { MeshoptSimplifier } from "meshoptimizer";
import sharp from "sharp"; import fs from "fs"; import path from "path";
await MeshoptSimplifier.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const [raw, out] = process.argv.slice(2, 4);
fs.mkdirSync(out, { recursive: true });
const tris = (doc) => { let t = 0; for (const m of doc.getRoot().listMeshes()) for (const p of m.listPrimitives()) { const i = p.getIndices(); t += (i ? i.getCount() : p.getAttribute("POSITION").getCount()) / 3; } return Math.round(t); };
for (const spec of process.argv.slice(4)) {
  const [id, budget, name] = spec.split(":");
  const doc = await io.read(path.join(raw, id, id + ".gltf"));
  const t0 = tris(doc);
  await doc.transform(weld(), dedup());
  const target = Number(budget);
  if (t0 > target) {
    // simplify() works by ratio with an error bound; step the ratio until under budget.
    let ratio = target / t0;
    for (let k = 0; k < 6 && tris(doc) > target * 1.1; k++) {
      await doc.transform(simplify({ simplifier: MeshoptSimplifier, ratio, error: 0.02 + k * 0.03, lockBorder: false }));
      ratio *= 0.7;
    }
  }
  // alpha maps: Poly Haven ships them apart from the colour for MASK/BLEND leaves and grass.
  const alphaPng = path.join(raw, id, "alpha_1k.png");
  for (const mat of doc.getRoot().listMaterials()) {
    if (mat.getAlphaMode() === "OPAQUE") continue;
    const tex = mat.getBaseColorTexture();
    if (!tex || !fs.existsSync(alphaPng)) continue;
    const a = await sharp(alphaPng).greyscale().resize(1024, 1024).raw().toBuffer();
    const rgb = await sharp(Buffer.from(tex.getImage())).resize(1024, 1024).removeAlpha().raw().toBuffer();
    const rgba = Buffer.alloc(1024 * 1024 * 4);
    for (let i = 0; i < 1024 * 1024; i++) { rgba[i * 4] = rgb[i * 3]; rgba[i * 4 + 1] = rgb[i * 3 + 1]; rgba[i * 4 + 2] = rgb[i * 3 + 2]; rgba[i * 4 + 3] = a[i]; }
    tex.setImage(await sharp(rgba, { raw: { width: 1024, height: 1024, channels: 4 } }).png().toBuffer()).setMimeType("image/png").setURI(id + "_diff_alpha.png");
    mat.setAlphaMode("MASK").setAlphaCutoff(0.5).setDoubleSided(true);
  }
  await doc.transform(prune());
  const file = path.join(out, (name || id) + ".glb");
  await io.write(file, doc);
  console.log((name || id).padEnd(22), t0, "->", tris(doc), "tris", (fs.statSync(file).size / 1e6).toFixed(2), "MB");
}
