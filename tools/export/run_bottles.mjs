// Exports every breakable bottle and glass (vessels.js -> bottles.js): export_out/bottles.json =
// [[x, y, z, r, h, colour], ...] in old-world metres. The bottles stay in the exported tile meshes;
// Godot's bottles.gd folds a broken one's triangles away and throws the glass.
// serve.mjs hands the export page bottles.js's own list as globalThis.__bottles.
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { restart } from "./chrome.mjs";
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 }));
console.log(JSON.stringify(await restart()));
// --places: only the country places, added to the bottles.json already made.
const PLACES = process.argv.includes("--places") || !!process.env.ONLY;
const ids = process.env.ONLY ? process.env.ONLY.split(",") : run(PLACES ? `const L = await import("/src/land.js"); return L.PLACES.map((p) => p.id);` : `const L = await import("/src/land.js"); return L.TOWNS.filter((t) => t.late && t.id !== "B").map((t) => t.id);`);
// The middle of each one is worked out while its mesh is in the scene (bottles.js settle()).
const SETTLE = `const B = await import("/src/bottles.js"), THREE = await import("three"); B.bottlesInSwing(0, 0, 0, 0.1, 0);
  const r2 = (v) => Math.round(v * 1000) / 1000, out = [];
  for (const b of globalThis.__bottles || []) if (b.x !== undefined && !b.taken) { b.taken = 1; out.push([r2(b.x), r2(b.y), r2(b.z), r2(b.r), r2(b.h), "#" + new THREE.Color(b.color).getHexString()]); }
  const ex = await import("/export/export.js?v=2"); await ex.post("bottles_tmp.json", JSON.stringify(out)); return 1;`;
const grab = () => run(SETTLE) === 1 ? JSON.parse(readFileSync("../../export_out/bottles_tmp.json", "utf8")) : [];
const all = [], seen = new Set();
if (PLACES) for (const b of JSON.parse(readFileSync("../../export_out/bottles.json", "utf8"))) { seen.add(b[0] + "," + b[1] + "," + b[2]); all.push(b); }
const keep = (l) => { for (const b of l) { const k = b[0] + "," + b[1] + "," + b[2]; if (!seen.has(k)) { seen.add(k); all.push(b); } } return all.length; };
run(`const ex = await import("/export/export.js?v=2"); ex.uncull(); await new Promise((r) => setTimeout(r, 8000)); return 1;`);
console.log("w", keep(grab()));
for (const id of ids) {
  const heap = run("return performance.memory.usedJSHeapSize / 1e6 | 0;");
  if (heap > 2600) console.log("restart", heap, JSON.stringify(await restart()));
  const r = run(`const L = await import("/src/land.js"), W = await import("/src/world.js"), U = await import("/src/unload.js");
    const t = L.TOWNS.find((x) => x.id === ${JSON.stringify(id)}) || L.PLACES.find((x) => x.id === ${JSON.stringify(id)});
    try { U.seeded("town" + t.id, () => W.buildLateTown(t)); } catch (e) { return "ERR " + e; }
    return 1;`);
  if (r !== 1) { console.log("FAILED", id, String(r).slice(0, 200)); continue; }
  const n = keep(grab());
  if (process.env.ONLY) {   // the City's lamps too (their pools of light at night): [x, y, z, colour, intensity, distance]
    run(`const ex = await import("/export/export.js?v=2"), THREE = await import("three"), v = new THREE.Vector3(), out = [];
      globalThis.LATE_GROUPS?.[${JSON.stringify(id)}]?.traverse((o) => { if (o.isPointLight || o.isSpotLight) { o.getWorldPosition(v); out.push([Math.round(v.x * 100) / 100, Math.round(v.y * 100) / 100, Math.round(v.z * 100) / 100, "#" + o.color.getHexString(), o.intensity, o.distance]); } });
      await ex.post("lights_${id}.json", JSON.stringify(out)); return out.length;`);
  }
  run(`const g = globalThis.LATE_GROUPS?.[${JSON.stringify(id)}]; if (g) { g.parent?.remove(g); g.traverse((o) => o.geometry?.dispose?.()); delete globalThis.LATE_GROUPS[${JSON.stringify(id)}]; } return 1;`);
  console.log(id, n);
}
writeFileSync("../../export_out/bottles.json", JSON.stringify(all));
console.log("bottles done", all.length);
