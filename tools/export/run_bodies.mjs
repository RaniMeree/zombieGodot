// Exports where the dead lie (corpses.js corpse(): in homes, shops, on the streets):
// export_out/bodies.json = [[x, z, rot, eaten, y], ...] in old-world metres. The export
// skips skinned meshes, so the bodies are placed again in Godot (story.gd's sibling bodies.gd).
// The start world first, then each town in turn (read before the town is taken down).
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { restart } from "./chrome.mjs";
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 }));
const big = (code) => {
  const r = run(`const ex = await import("/export/export.js?v=2"); const v = await (async () => { ${code} })(); await ex.post("bodies_tmp.json", JSON.stringify(v)); return 1;`);
  return r === 1 ? JSON.parse(readFileSync("../../export_out/bodies_tmp.json", "utf8")) : r;
};
console.log(JSON.stringify(await restart()));
run(`globalThis.frontOf ||= () => {}; globalThis.budget ||= { out: { n: 15, drive: 4 }, park: { n: 35, drive: 6 } }; globalThis.pool ??= null; return 1;`);
// ONLY=B: just those towns, added to the bodies.json already made.
const ONLY = process.env.ONLY ? process.env.ONLY.split(",") : null;
const ids = ONLY || run(`const L = await import("/src/land.js"); return L.TOWNS.filter((t) => t.late && t.id !== "B").map((t) => t.id);`);
const seen = new Set(), boxes = [];
const GRAB = `if (ID === "none") { ex.uncull(); await new Promise((r) => setTimeout(r, 8000)); } const THREE = await import("three"); const out = []; const v = new THREE.Vector3(), q = new THREE.Quaternion(), e = new THREE.Euler();
  const root = globalThis.LATE_GROUPS?.[ID] || game.outer.scene;
  root.traverse((o) => { if (o.name === "corpse" || o.name === "eaten") { o.getWorldPosition(v); o.getWorldQuaternion(q); e.setFromQuaternion(q, "YXZ"); out.push([Math.round(v.x * 100) / 100, Math.round(v.z * 100) / 100, Math.round(e.y * 1000) / 1000, o.name === "eaten" ? 1 : 0, Math.round(v.y * 100) / 100]); } });
  return out;`;
const take = (id) => {
  const list = big(GRAB.replaceAll("ID", JSON.stringify(id)));
  if (!Array.isArray(list)) { console.log("grab failed", String(list).slice(0, 200)); return; }
  for (const b of list) { const k = b[0] + "," + b[1]; if (!seen.has(k)) { seen.add(k); boxes.push(b); } }
};
if (ONLY) for (const b of JSON.parse(readFileSync("../../export_out/bodies.json", "utf8"))) { seen.add(b[0] + "," + b[1]); boxes.push(b); }
else take("none");
console.log("w", boxes.length);
for (const id of ids) {
  const heap = run("return performance.memory.usedJSHeapSize / 1e6 | 0;");
  if (heap > 2600) console.log("restart", heap, JSON.stringify(await restart()));
  const r = run(`const L = await import("/src/land.js"), W = await import("/src/world.js"), U = await import("/src/unload.js"), C = await import("/src/cars.js");
    const t = L.TOWNS.find((x) => x.id === ${JSON.stringify(id)}), n0 = C.cars.length;
    try { U.seeded("town" + t.id, () => W.buildLateTown(t)); } catch (e) { return "ERR " + e; }
    return 1;`);
  if (r !== 1) { console.log("FAILED", id, String(r).slice(0, 200)); continue; }
  take(id);
  run(`const L = await import("/src/land.js"), C = await import("/src/cars.js"); const n0 = 0;
    const g = globalThis.LATE_GROUPS?.[${JSON.stringify(id)}]; if (g) { g.parent?.remove(g); g.traverse((o) => o.geometry?.dispose?.()); delete globalThis.LATE_GROUPS[${JSON.stringify(id)}]; }
    return 1;`);
  console.log(id, boxes.length);
}
writeFileSync("../../export_out/bodies.json", JSON.stringify(boxes));
console.log("bodies done", boxes.length);
