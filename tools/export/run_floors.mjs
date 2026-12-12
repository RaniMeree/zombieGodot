// Exports the upper floors (floors.js): every building with stairs, its stair spots
// and the paths you climb, and each upper floor's rooms (floor groups, hidden in the
// browser game until you are on that floor) as its own file f_<building>_<floor>.
// The start world first, then each town and country place built in turn as run_late
// does. Writes export_out/floors.json ([building, ...]). Resumes with floors.part.json.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { restart } from "./chrome.mjs";
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 }));
const PART = "../../export_out/floors.part.json", OUT = "../../export_out/floors.json", TMP = "../../export_out/floors_tmp.json";
const got = existsSync(PART) ? JSON.parse(readFileSync(PART, "utf8")) : { done: [], list: [] };
console.log(JSON.stringify(await restart()));
// Exports the buildings of stairSpots[from..]: returns how many, and posts their records to floors_tmp.json.
const step = (from) => `
  const F = await import("/src/floors.js"), ex = await import("/export/export.js?v=2");
  const r2 = (x) => Math.round(x * 100) / 100, CX = -2063, CZ = 1163;
  const seen = new Map();
  for (const s of F.stairSpots.slice(${from})) { if (!seen.has(s.b)) seen.set(s.b, []); seen.get(s.b).push(s); }
  const out = [];
  for (const [b, spots] of seen) {
    const s0 = spots.find((s) => s.lv === 0) || spots[0];
    if (Math.abs(s0.x - CX) < 192 && Math.abs(s0.z - CZ) < 162) continue;   // the old City: the Godot City is there
    const id = Math.round(s0.x * 10) + "_" + Math.round(s0.z * 10);
    const rec = { id, label: b.label || "", reach: b.reach ?? 0, floors: b.floors ?? 1, sealed: !!b.sealed, blocked: !!b.blocked, hop: b.hop || 0,
      climb: b.climbDur || 2.6, hint: b.upHint || "", rect: b.x0 != null ? [r2(b.x0), r2(b.z0), r2(b.w), r2(b.d)] : null,
      spots: spots.map((s) => [s.lv, r2(s.x), r2(s.z), s.lift ? 1 : 0]), paths: {}, levels: [] };
    for (let k = 0; k < (b.reach ?? 0); k++) {
      const to = b.hop ? b.hop : k + 1;
      const p = b.stairPath?.(k, to); if (p) rec.paths[k + ">" + to] = p.map((q) => [r2(q.x), r2(q.y), r2(q.z)]);
      if (b.hop) break;
    }
    for (let k = 1; k < (b.levels?.length || 0); k++) {
      const g = b.levels[k]; if (!g) continue;
      const lz = g.userData.lazy; if (lz) { delete g.userData.lazy; for (const f of lz) f(); }
      const v0 = g.visible, u = g.userData; g.visible = true;
      if (u.tops) { u.tops.visible = true; u.lows.visible = false; }   // full walls and a ceiling (the Godot camera is close behind you)
      const list = [...ex.collect(g).values()].flat();
      g.visible = v0; if (u.tops) { u.tops.visible = false; u.lows.visible = true; }
      if (list.length) { await ex.writeTile("f_" + id + "_" + k, list); rec.levels.push(k); }
    }
    out.push(rec);
  }
  await ex.saveMats();
  await ex.post("floors_tmp.json", JSON.stringify(out));
  return out.length;`;
const take = (tag) => { const part = JSON.parse(readFileSync(TMP, "utf8")); got.list.push(...part); got.done.push(tag); writeFileSync(PART, JSON.stringify(got)); return part.length; };
if (!got.done.includes("w")) {
  const n = run(step(0));
  if (typeof n !== "number") { console.log("FAILED w", JSON.stringify(n).slice(0, 300)); process.exit(1); }
  console.log("w", take("w"));
}
run(`globalThis.frontOf ||= () => {}; globalThis.budget ||= { out: { n: 15, drive: 4 }, park: { n: 35, drive: 6 } }; globalThis.pool ??= null; return 1;`);
const ids = run(`const L = await import("/src/land.js"); return [...L.TOWNS.filter((t) => t.late && t.id !== "B").map((t) => t.id), ...L.PLACES.map((p) => p.id)];`);
for (const id of ids) {
  if (got.done.includes(id)) continue;
  const heap = run("return performance.memory.usedJSHeapSize / 1e6 | 0;");
  if (heap > 2600) console.log("restart", heap, JSON.stringify(await restart()));
  const n0 = run(`const F = await import("/src/floors.js"), L = await import("/src/land.js"), W = await import("/src/world.js"), U = await import("/src/unload.js");
    const t = L.TOWNS.find((x) => x.id === ${JSON.stringify(id)}) || L.PLACES.find((x) => x.id === ${JSON.stringify(id)});
    const n0 = F.stairSpots.length;
    try { U.seeded("town" + t.id, () => W.buildLateTown(t)); } catch (e) { return ["ERR", String(e)]; }
    globalThis.FL_N0 = n0; return n0;`);
  if (typeof n0 !== "number") { console.log("FAILED", id, JSON.stringify(n0).slice(0, 300)); continue; }
  const n = run(step(n0) .replace("return out.length;", `
    const g = globalThis.LATE_GROUPS?.[${JSON.stringify(id)}]; if (g) { g.parent?.remove(g); g.traverse((o) => o.geometry?.dispose?.()); delete globalThis.LATE_GROUPS[${JSON.stringify(id)}]; }
    for (const s of F.stairSpots.slice(${n0})) { const lv = s.b.levels; if (lv) for (const q of lv) if (q) { q.parent?.remove(q); q.traverse((o) => o.geometry?.dispose?.()); } }
    F.stairSpots.length = ${n0};
    return out.length;`));
  if (typeof n !== "number") { console.log("FAILED", id, JSON.stringify(n).slice(0, 300)); continue; }
  console.log(id, take(id));
}
writeFileSync(OUT, JSON.stringify(got.list));
console.log("all done", got.list.length, "buildings", got.list.reduce((a, b) => a + b.levels.length, 0), "floors");
