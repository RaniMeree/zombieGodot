// Exports set "w" (the world as it starts) tile by tile, in calls of ~90 s, resuming where it stopped.
import { execFileSync } from "node:child_process";
import { restart } from "./chrome.mjs";
console.log(JSON.stringify(await restart()));
const step = `
const ex = await import("/export/export.js?v=2");
if (!globalThis.EXPW) {
  ex.uncull(); await new Promise((r) => setTimeout(r, 8000));   // everything back in the scene (a few slowed frames)
  ex.noteHouses(game.houses);
  const tiles = ex.collect(game.outer.scene);
  const bt = ex.boxTiles(ex.boxes);
  const keys = [...new Set([...tiles.keys(), ...bt.keys()])].sort();
  globalThis.EXPW = { tiles, bt, keys, i: 0, meshes: 0 };
}
const E = globalThis.EXPW, t0 = performance.now();
while (E.i < E.keys.length && performance.now() - t0 < 90000) {
  const k = E.keys[E.i], list = E.tiles.get(k);
  if (list?.length) { await ex.writeTile("w_" + k, list); E.meshes += list.length; }
  if (E.bt.get(k)?.length) await ex.post("w_" + k + ".boxes.json", JSON.stringify(E.bt.get(k)));
  E.i++;
}
await ex.saveMats();
return [E.i, E.keys.length, E.meshes];`;
for (;;) {
  const out = execFileSync("node", ["cdp.mjs", "-e", step], { encoding: "utf8", maxBuffer: 1 << 24 });
  const r = JSON.parse(out);
  console.log(new Date().toISOString().slice(11, 19), JSON.stringify(r));
  if (!Array.isArray(r) || r[0] >= r[1]) break;
}
