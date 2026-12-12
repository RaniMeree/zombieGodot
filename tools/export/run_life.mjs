// Exports what the animals and the farm need (animals.js, main.js readySoil):
// life.json = { barns: [[x0, z0, w, d], ...], plots: [[x, z, raised], ...],
//   grid: { x0, z0, cell, nx, nz, rows: [string, ...] } } where each grid cell (20 m) is
//   "w" wolf woods, "s" settled (a town, a farm: wild ones but no wolves), "o" open
//   countryside, "h" the home town (rabbits, no deer near the middle), "." nothing lives there.
// Plots also go to plots.json (farm.gd). The start world first, then each town in turn.
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { restart } from "./chrome.mjs";
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 }));
// Big answers go through a file (cdp cuts long ones): the code returns a value, it is posted and read back.
const big = (code) => {
  const r = run(`const ex = await import("/export/export.js?v=2"); const v = await (async () => { ${code} })(); if (Array.isArray(v) && v[0] === "ERR") return v; await ex.post("life_tmp.json", JSON.stringify(v)); return 1;`);
  return r === 1 ? JSON.parse(readFileSync("../../export_out/life_tmp.json", "utf8")) : r;
};
console.log(JSON.stringify(await restart()));
const r2 = "const r2 = (x) => Math.round(x * 100) / 100;";
const CITY = "const inCity = (x, z) => Math.abs(x + 2063) < 192 && Math.abs(z - 1163) < 162;";
const out = { barns: [], plots: [], grid: null };
const w = big(`${r2} ${CITY}
  const G = window.game;
  const barns = G.houses.filter((h) => h.kind === "barn" && !inCity(h.x0, h.z0)).map((h) => [r2(h.x0), r2(h.z0), r2(h.w), r2(h.d)]);
  const plots = G.plots.filter((p) => !inCity(p.x, p.z)).map((p) => [r2(p.x), r2(p.z), p.raised ? 1 : 0]);
  return { barns, plots };`);
out.barns.push(...w.barns); out.plots.push(...w.plots);
console.log("w", w.barns.length, "barns", w.plots.length, "plots");
run(`globalThis.frontOf ||= () => {}; globalThis.budget ||= { out: { n: 15, drive: 4 }, park: { n: 35, drive: 6 } }; globalThis.pool ??= null; return 1;`);
const ids = run(`const L = await import("/src/land.js"); return L.TOWNS.filter((t) => t.late && t.id !== "B").map((t) => t.id);`);
for (const id of ids) {
  const heap = run("return performance.memory.usedJSHeapSize / 1e6 | 0;");
  if (heap > 2600) console.log("restart", heap, JSON.stringify(await restart()));
  const b = big(`${r2} const L = await import("/src/land.js"), W = await import("/src/world.js"), U = await import("/src/unload.js"), C = await import("/src/cars.js");
    const t = L.TOWNS.find((x) => x.id === ${JSON.stringify(id)}), n0 = C.cars.length;
    let list;
    try { list = U.seeded("town" + t.id, () => W.buildLateTown(t)); } catch (e) { return ["ERR", String(e)]; }
    const g = globalThis.LATE_GROUPS?.[${JSON.stringify(id)}]; if (g) { g.parent?.remove(g); g.traverse((o) => o.geometry?.dispose?.()); delete globalThis.LATE_GROUPS[${JSON.stringify(id)}]; }
    for (const c of C.cars.slice(n0)) c.obj.parent?.remove(c.obj);
    C.cars.length = n0;
    return (list || []).filter((h) => h.kind === "barn").map((h) => [r2(h.x0), r2(h.z0), r2(h.w), r2(h.d)]);`);
  if (!Array.isArray(b) || b[0] === "ERR") { console.log("FAILED", id, JSON.stringify(b).slice(0, 300)); continue; }
  out.barns.push(...b);
  console.log(id, b.length, "barns");
}
out.grid = big(`const L = await import("/src/land.js"), S = await import("/src/stream.js"), Wd = await import("/src/world.js"), St = await import("/src/stadium.js");
  const B = L.BOUNDS, HALF = Wd.HALF, CELL = 20, nx = Math.ceil((B.x1 - B.x0) / CELL), nz = Math.ceil((B.z1 - B.z0) / CELL), rows = [];
  const outside = (x, z) => Math.abs(x) > HALF + 40 || Math.abs(z) > HALF + 40;
  for (let j = 0; j < nz; j++) {
    let s = "";
    for (let i = 0; i < nx; i++) {
      const x = B.x0 + (i + 0.5) * CELL, z = B.z0 + (j + 0.5) * CELL;
      let c = ".";
      if (Math.abs(x + 2063) < 200 && Math.abs(z - 1163) < 170) c = ".";
      else if (Math.abs(x) < HALF - 6 && Math.abs(z) < HALF - 6) c = St.inSafe(x, z, 6) ? "." : "h";
      else if (L.inWater(x, z, 1)) c = ".";
      else if (L.townAt(x, z)) c = "s";
      else if (S.freeLand(x, z, 0)) {
        const settled = !outside(x, z) || L.toTown(x, z) < 8 || L.inFarmstead(x, z, 6);
        const wolf = outside(x, z) && L.toTown(x, z) > 30 && !L.inFarmstead(x, z, 25) && S.landAt(x, z) === "forest";
        c = wolf ? "w" : settled ? "s" : "o";
      } else if (L.inFarmstead(x, z, 0)) c = "s";
      s += c;
    }
    rows.push(s);
  }
  return { x0: B.x0, z0: B.z0, cell: CELL, nx, nz, rows };`);
writeFileSync("../../export_out/life.json", JSON.stringify(out));
writeFileSync("../../export_out/plots.json", JSON.stringify(out.plots));
console.log("life done", out.barns.length, "barns", out.plots.length, "plots", out.grid.nx + "x" + out.grid.nz);
