// Exports the towns and country places the browser game builds when you come near
// (world.js buildLateTown), one at a time: set "t<ID>", same squares as set "w".
// Skips the City (town B): the Godot City takes its place. Resumes: a place whose
// marker file (export_out/done_<ID>) exists is skipped.
import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import { restart } from "./chrome.mjs";
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 24 }));
run(`globalThis.frontOf ||= () => {}; globalThis.budget ||= { out: { n: 15, drive: 4 }, park: { n: 35, drive: 6 } }; globalThis.pool ??= null; return 1;`);   // and Millbrook (towns.js buildMillbrook) uses `budget`, defined only in the City builder   // the browser game has a bug (towns.js buildFernley calls frontOf, defined only inside the Mining Town's builder): Fernley's shop-front trim is left out
const ids = run(`const L = await import("/src/land.js"); return [...L.TOWNS.filter((t) => t.late && t.id !== "B").map((t) => t.id), ...L.PLACES.map((p) => p.id)];`);
console.log("to export:", ids.join(" "));
for (const id of ids) {
  if (existsSync(`../../export_out/done_${id}`)) continue;
  const heap = run("return performance.memory.usedJSHeapSize / 1e6 | 0;");
  if (heap > 2600) console.log("restarting Chrome (heap " + heap + " MB)", JSON.stringify(await restart()));
  const t0 = Date.now();
  const b = run(`
    const L = await import("/src/land.js"), W = await import("/src/world.js"), U = await import("/src/unload.js"), ex = await import("/export/export.js?v=2");
    const t = L.TOWNS.find((x) => x.id === ${JSON.stringify(id)}) || L.PLACES.find((x) => x.id === ${JSON.stringify(id)});
    const n0 = globalThis.LATE_N0?.[t.id] ?? ex.boxes.length;
    if (!globalThis.LATE_GROUPS?.[t.id]) {
      try { ex.noteHouses(U.seeded("town" + t.id, () => W.buildLateTown(t))); } catch (e) { return ["ERR", String(e)]; }
    }
    const g = globalThis.LATE_GROUPS[t.id];
    const tiles = ex.collect(g), bt = ex.boxTiles(ex.boxes.slice(n0));
    globalThis.LATE = { id: t.id, g, tiles, bt, keys: [...new Set([...tiles.keys(), ...bt.keys()])], i: 0, n0 };
    return [t.id, t.name || t.place, globalThis.LATE.keys.length];`);
  if (!Array.isArray(b) || b[0] === "ERR") { console.log("FAILED", id, JSON.stringify(b).slice(0, 300)); continue; }
  for (;;) {
    const r = run(`
      const ex = await import("/export/export.js?v=2"), E = globalThis.LATE, t0 = performance.now();
      while (E.i < E.keys.length && performance.now() - t0 < 80000) {
        const k = E.keys[E.i], list = E.tiles.get(k), set = "t" + E.id;
        if (list?.length) await ex.writeTile(set + "_" + k, list);
        if (E.bt.get(k)?.length) await ex.post(set + "_" + k + ".boxes.json", JSON.stringify(E.bt.get(k)));
        E.i++;
      }
      if (E.i >= E.keys.length) {
        await ex.saveMats();
        E.g.parent?.remove(E.g);
        E.g.traverse((o) => { o.geometry?.dispose?.(); });
        ex.boxes.length = E.n0;   // its walls out again (they are in the files)
        delete globalThis.LATE_GROUPS[E.id];
        await ex.post("done_" + E.id, "1");
      }
      return [E.i, E.keys.length];`);
    if (!Array.isArray(r) || r[0] >= r[1]) { if (!Array.isArray(r)) console.log("FAILED writing", id, JSON.stringify(r).slice(0, 300)); break; }
  }
  console.log(new Date().toISOString().slice(11, 19), b[0], b[1], b[2], "squares", Math.round((Date.now() - t0) / 1000) + " s");
}
console.log("all done");
