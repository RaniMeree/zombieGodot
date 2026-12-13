// Exports what the browser game draws as InstancedMeshes in and round the towns (the
// grass, trees, rocks, kerb stones, tyres, pots and the many small things the towns
// repeat): export.js collect() leaves those out. For each set ("w" the start world, "t<ID>"
// a town or place):
//   ik_<set>.gltf + ik_<set>.json   one mesh per kind (the shared shapes), in order
//   i<set>_<i>_<j>.inst.json         per 120 m square: { kind: [count, base64 Float32 (12 transform + 4 colour)] }
// Godot's world_tiles.gd draws them as MultiMeshes. ONLY=B,C... for some sets only.
import { execFileSync } from "node:child_process";
import { restart } from "./chrome.mjs";
import { existsSync } from "node:fs";
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 }));
console.log(JSON.stringify(await restart()));
const GRAB = (rootExpr, set) => `
  const ex = await import("/export/export.js?v=2"), THREE = await import("three"), outer = game.outer;
  const root = ${rootExpr}; if (!root) return "no root";
  const skip = new Set(Object.values(outer.meshes || {}));
  for (const sq of outer.loaded?.values() || []) for (const o of sq.objs) skip.add(o);
  const ims = [];
  root.traverse((o) => { if (o.isInstancedMesh && o.count > 0) ims.push(o); });
  const keep = ims.filter((o) => { for (let p = o; p; p = p.parent) if (!p.visible || skip.has(p) || p.userData.moves) return false; return true; });
  if (!keep.length) return [${JSON.stringify(set)}, 0, 0];
  const names = keep.map((im, i) => "k" + i);
  const list = keep.map((im) => [ex.floatGeo(im.geometry), im.material, null]);   // one mesh per kind, in order
  await ex.writeTile("ik_${set}", list);
  await ex.post("ik_${set}.json", JSON.stringify(names));
  await ex.saveMats();
  const tiles = new Map(), M = new THREE.Matrix4(), W = new THREE.Matrix4(), c = new THREE.Color();
  let n = 0;
  keep.forEach((im, i) => {
    im.updateWorldMatrix(true, false);
    for (let a = 0; a < im.count; a++) {
      im.getMatrixAt(a, M); W.multiplyMatrices(im.matrixWorld, M); const m = W.elements;
      if (im.instanceColor) im.getColorAt(a, c); else c.setRGB(1, 1, 1);
      const t = ex.tileOf(m[12], m[14]).join("_");
      let T = tiles.get(t); if (!T) tiles.set(t, (T = {}));
      (T["k" + i] ||= []).push(m[0], m[4], m[8], m[12], m[1], m[5], m[9], m[13], m[2], m[6], m[10], m[14], c.r, c.g, c.b, 1);
      n++;
    }
  });
  const b64 = (arr) => { const u = new Uint8Array(new Float32Array(arr).buffer); let s = ""; for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode.apply(null, u.subarray(i, i + 0x8000)); return btoa(s); };
  for (const [t, T] of tiles) {
    const out = {}; for (const k in T) out[k] = [T[k].length / 16, b64(T[k])];
    await ex.post("i${set}_" + t + ".inst.json", JSON.stringify(out));
  }
  return [${JSON.stringify(set)}, keep.length, n];`;
const ONLY = process.env.ONLY ? process.env.ONLY.split(",") : null;
if (!ONLY && !existsSync(new URL("../../export_out/ik_w.json", import.meta.url))) {
  run(`const ex = await import("/export/export.js?v=2"); ex.uncull(); await new Promise((r) => setTimeout(r, 8000)); return 1;`);
  console.log(JSON.stringify(run(GRAB("game.outer.scene", "w"))));
}
const ids = ONLY || run(`const L = await import("/src/land.js"); return [...L.TOWNS.filter((t) => t.late).map((t) => t.id), ...L.PLACES.map((p) => p.id)];`);
for (const id of ids) {
  if (existsSync(new URL("../../export_out/ik_t" + id + ".json", import.meta.url))) continue;   // done before (resume)
  const heap = run("return performance.memory.usedJSHeapSize / 1e6 | 0;");
  if (heap > 2600) console.log("restart", heap, JSON.stringify(await restart()));
  const r = run(`const L = await import("/src/land.js"), W = await import("/src/world.js"), U = await import("/src/unload.js");
    const t = L.TOWNS.find((x) => x.id === ${JSON.stringify(id)}) || L.PLACES.find((x) => x.id === ${JSON.stringify(id)});
    try { U.seeded("town" + t.id, () => W.buildLateTown(t)); } catch (e) { return "ERR " + e; }
    return 1;`);
  if (r !== 1) { console.log("FAILED", id, String(r).slice(0, 200)); continue; }
  console.log(JSON.stringify(run(GRAB(`globalThis.LATE_GROUPS?.[${JSON.stringify(id)}]`, "t" + id))));
  run(`const g = globalThis.LATE_GROUPS?.[${JSON.stringify(id)}]; if (g) { g.parent?.remove(g); g.traverse((o) => o.geometry?.dispose?.()); delete globalThis.LATE_GROUPS[${JSON.stringify(id)}]; } return 1;`);
}
console.log("inst done");
