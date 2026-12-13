// Simplifies the bark (opaque parts) of a tree made by tools/blender/tree_build.py.
// Blender's own simplifier tears scanned bark into slivers; meshoptimizer keeps its shape.
// Usage: node wood_simplify.mjs <in.glb> <out.glb> <wood_tris>
import { NodeIO } from "@gltf-transform/core";
import { ALL_EXTENSIONS } from "@gltf-transform/extensions";
import { prune, dedup, compactPrimitive } from "@gltf-transform/functions";
import { MeshoptSimplifier } from "meshoptimizer";
import fs from "fs";
await MeshoptSimplifier.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const [inp, out, trisS] = process.argv.slice(2);
const doc = await io.read(inp);
const prims = doc.getRoot().listMeshes().flatMap((m) => m.listPrimitives());
const wood = prims.filter((p) => !p.getMaterial() || p.getMaterial().getAlphaMode() === "OPAQUE");
const t0 = wood.reduce((s, p) => s + p.getIndices().getCount() / 3, 0);
for (const p of wood) {
  const pos = p.getAttribute("POSITION").getArray();
  const idx = p.getIndices().getArray();
  const target = Math.floor(Number(trisS) * (idx.length / 3) / t0) * 3;
  // seams split the scan's vertices: let the simplifier see them as one surface
  let [simp] = MeshoptSimplifier.simplifyWithAttributes
    ? MeshoptSimplifier.simplify(new Uint32Array(idx), pos, 3, target, 0.02, [])
    : MeshoptSimplifier.simplify(new Uint32Array(idx), pos, 3, target, 0.02, []);
  if (simp.length > target * 3) [simp] = MeshoptSimplifier.simplifySloppy(new Uint32Array(idx), pos, 3, null, target, 0.05);
  p.getIndices().setArray(new Uint32Array(simp));
  compactPrimitive(p);
  console.log("wood", idx.length / 3, "->", simp.length / 3);
}
await doc.transform(prune(), dedup());
await io.write(out, doc);
console.log(out, (fs.statSync(out).size / 1e6).toFixed(2), "MB");
