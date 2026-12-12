// The places to search (loot.js containers: [x, z, floor, kind, label]) of Hometown and of every
// town and country place, each built once (seeded as the game does) -> export_out/containers.json
import { execFileSync } from "node:child_process";
import { writeFileSync, existsSync, readFileSync } from "node:fs";
import { restart } from "./chrome.mjs";
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 }));
const OUT = "../../export_out/containers.json", PART = "../../export_out/containers.part.json";
const got = existsSync(PART) ? JSON.parse(readFileSync(PART, "utf8")) : { done: [], list: [] };
const row = `(c) => [Math.round(c.x * 100) / 100, Math.round(c.z * 100) / 100, c.lv || 0, c.kind, c.label || ""]`;
if (!got.done.includes("home")) {
  console.log(JSON.stringify(await restart()));
  run(`const Lo = await import("/src/loot.js"), ex = await import("/export/export.js?v=2"); await ex.post("cont_part.json", JSON.stringify(Lo.containers.filter((c) => c.kind && !c.pile).map(${row}))); return 1;`);
  got.list.push(...JSON.parse(readFileSync("../../export_out/cont_part.json", "utf8")));
  got.done.push("home"); writeFileSync(PART, JSON.stringify(got));
}
const ids = run(`const L = await import("/src/land.js"); return [...L.TOWNS.filter((t) => t.late && t.id !== "B").map((t) => t.id), ...L.PLACES.map((p) => p.id)];`);
for (const id of ids) {
  if (got.done.includes(id)) continue;
  const heap = run("return performance.memory.usedJSHeapSize / 1e6 | 0;");
  if (heap > 2600) console.log("restart", heap, JSON.stringify(await restart()));
  const r = run(`
    const L = await import("/src/land.js"), W = await import("/src/world.js"), U = await import("/src/unload.js"), Lo = await import("/src/loot.js");
    const t = L.TOWNS.find((x) => x.id === ${JSON.stringify(id)}) || L.PLACES.find((x) => x.id === ${JSON.stringify(id)});
    const n0 = Lo.containers.length;
    try { U.seeded("town" + t.id, () => W.buildLateTown(t)); } catch (e) { return ["ERR", String(e)]; }
    const g = globalThis.LATE_GROUPS[t.id]; g?.parent?.remove(g); delete globalThis.LATE_GROUPS[t.id];
    const out = Lo.containers.slice(n0).filter((c) => c.kind && !c.pile).map(${row});
    Lo.containers.length = n0;
    const ex = await import("/export/export.js?v=2"); await ex.post("cont_part.json", JSON.stringify(out));
    return [out.length];`);
  if (!Array.isArray(r) || r[0] === "ERR") { console.log("FAILED", id, JSON.stringify(r).slice(0, 200)); continue; }
  const part = JSON.parse(readFileSync("../../export_out/cont_part.json", "utf8"));
  got.list.push(...part); got.done.push(id); writeFileSync(PART, JSON.stringify(got));
  console.log(id, part.length);
}
writeFileSync(OUT, JSON.stringify(got.list));
console.log("all done", got.list.length);
