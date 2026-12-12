// Exports where the water is (town.js WATERS: lakes, ponds, the river, the sea, as boxes)
// for fishing, the bucket and fish traps (water.gd): export_out/water.json =
// { boxes: [[x0, z0, x1, z1], ...], island: {x, z, rx, rz} } in old-world metres.
// The start world first, then each town in turn (their ponds join WATERS as they are built).
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { restart } from "./chrome.mjs";
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 }));
const big = (code) => {
  const r = run(`const ex = await import("/export/export.js?v=2"); const v = await (async () => { ${code} })(); await ex.post("water_tmp.json", JSON.stringify(v)); return 1;`);
  return r === 1 ? JSON.parse(readFileSync("../../export_out/water_tmp.json", "utf8")) : r;
};
console.log(JSON.stringify(await restart()));
run(`globalThis.frontOf ||= () => {}; globalThis.budget ||= { out: { n: 15, drive: 4 }, park: { n: 35, drive: 6 } }; globalThis.pool ??= null; return 1;`);
const ids = run(`const L = await import("/src/land.js"); return L.TOWNS.filter((t) => t.late && t.id !== "B").map((t) => t.id);`);
const seen = new Set(), boxes = [];
const take = () => {
  const list = big(`const T = await import("/src/town.js"); return T.WATERS.map((w) => w.slice(0, 4).map((v) => Math.round(v * 10) / 10));`);
  for (const b of list) { const k = b.join(","); if (!seen.has(k)) { seen.add(k); boxes.push(b); } }
};
take();
console.log("w", boxes.length);
for (const id of ids) {
  const heap = run("return performance.memory.usedJSHeapSize / 1e6 | 0;");
  if (heap > 2600) console.log("restart", heap, JSON.stringify(await restart()));
  const r = run(`const L = await import("/src/land.js"), W = await import("/src/world.js"), U = await import("/src/unload.js"), C = await import("/src/cars.js");
    const t = L.TOWNS.find((x) => x.id === ${JSON.stringify(id)}), n0 = C.cars.length;
    try { U.seeded("town" + t.id, () => W.buildLateTown(t)); } catch (e) { return "ERR " + e; }
    const g = globalThis.LATE_GROUPS?.[${JSON.stringify(id)}]; if (g) { g.parent?.remove(g); g.traverse((o) => o.geometry?.dispose?.()); delete globalThis.LATE_GROUPS[${JSON.stringify(id)}]; }
    for (const c of C.cars.slice(n0)) c.obj.parent?.remove(c.obj);
    C.cars.length = n0;
    return 1;`);
  if (r !== 1) { console.log("FAILED", id, String(r).slice(0, 200)); continue; }
  take();
  console.log(id, boxes.length);
}
const island = run(`const L = await import("/src/land.js"); return L.ISLAND;`);
writeFileSync("../../export_out/water.json", JSON.stringify({ boxes, island }));
console.log("water done", boxes.length, "boxes");
