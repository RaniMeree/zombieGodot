// Lists every tree the towns and places draw as merged shapes (world.js tree(): x, z, size, kind),
// so Godot can take those shapes out and stand its own trees there (tools/cut_trees.gd, scripts/near_trees.gd).
// Writes export_out/trees/<set>.json per set, then export_out/town_trees.json: [[set, x, z, s, kind], ...]
// ("w" the start world, "t<ID>" a town or place). Resumes; restarts Chrome when it runs out of memory.
import { execFileSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { restart } from "./chrome.mjs";
const OUT = new URL("../../export_out/trees/", import.meta.url);
mkdirSync(OUT, { recursive: true });
const run = (code) => { try { return JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 })); } catch (e) { return "FAIL " + String(e).slice(0, 200); } };
console.log(JSON.stringify(await restart()));
const POST = (set) => `const ex = await import("/export/export.js?v=2"); await ex.post("trees/${set}.json", JSON.stringify(TT)); return TT.length;`;
if (!existsSync(new URL("w.json", OUT))) console.log("w", run(`const W = await import("/src/world.js"); globalThis.TT = W.trees.map((t) => ["w", +t.x.toFixed(2), +t.z.toFixed(2), +t.s.toFixed(3), t.kind]); ${POST("w")}`));
const ids = run(`const L = await import("/src/land.js"); return [...L.TOWNS.filter((t) => t.late).map((t) => t.id), ...L.PLACES.map((p) => p.id)];`);
for (const id of ids) {
  if (existsSync(new URL("t" + id + ".json", OUT))) continue;
  for (let attempt = 0; attempt < 2; attempt++) {
    const heap = run("return performance.memory.usedJSHeapSize / 1e6 | 0;");
    if (typeof heap !== "number" || heap > 2400) console.log("restart", heap, JSON.stringify(await restart()));
    const r = run(`const L = await import("/src/land.js"), W = await import("/src/world.js"), U = await import("/src/unload.js");
      const t = L.TOWNS.find((x) => x.id === ${JSON.stringify(id)}) || L.PLACES.find((x) => x.id === ${JSON.stringify(id)});
      const n0 = W.trees.length;
      try { U.seeded("town" + t.id, () => W.buildLateTown(t)); } catch (e) { return "ERR " + e; }
      globalThis.TT = W.trees.slice(n0).map((t2) => ["t" + t.id, +t2.x.toFixed(2), +t2.z.toFixed(2), +t2.s.toFixed(3), t2.kind]);
      const g = globalThis.LATE_GROUPS?.[${JSON.stringify(id)}]; if (g) { g.parent?.remove(g); g.traverse((o) => o.geometry?.dispose?.()); delete globalThis.LATE_GROUPS[${JSON.stringify(id)}]; }
      ${POST("t" + id)}`);
    console.log(id, JSON.stringify(r));
    if (typeof r === "number") break;
  }
}
const all = [];
for (const f of readdirSync(OUT)) all.push(...JSON.parse(readFileSync(new URL(f, OUT), "utf8")));
writeFileSync(new URL("../town_trees.json", OUT), JSON.stringify(all));
console.log("trees", all.length);
