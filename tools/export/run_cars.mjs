// Exports every car, boat and bike (cars.js): their own shapes (car_<id>.gltf, at
// the origin, facing as the model does) and cars.json: [{id, kind, name, x, z, rot,
// front, fuel, eng, dead, flat, L, W, H, max, accel, grip, two, pedal, boat}].
// The start world first, then each town and country place built in turn.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { restart } from "./chrome.mjs";
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 }));
const PART = "../../export_out/cars.part.json", OUT = "../../export_out/cars.json", TMP = "../../export_out/cars_tmp.json";
const got = existsSync(PART) ? JSON.parse(readFileSync(PART, "utf8")) : { done: [], list: [] };
console.log(JSON.stringify(await restart()));
const step = (from) => `
  const C = await import("/src/cars.js"), ex = await import("/export/export.js?v=2"), THREE = await import("three");
  const r2 = (x) => Math.round(x * 100) / 100, out = [];
  for (const c of C.cars.slice(${from})) {
    if (Math.abs(c.x + 2063) < 192 && Math.abs(c.z - 1163) < 162) continue;   // the old City
    const id = Math.round(c.x * 10) + "_" + Math.round(c.z * 10);
    const o = c.obj.clone(true); o.position.set(0, 0, 0); o.rotation.set(0, 0, 0); o.visible = true;
    const g = new THREE.Group(); g.add(o);
    const list = [...ex.collect(g).values()].flat();
    if (!list.length) continue;
    await ex.writeTile("car_" + id, list);
    out.push({ id, kind: c.type, name: c.name, x: r2(c.x), z: r2(c.z), rot: r2(c.rot * 1000) / 1000, front: c.front, fuel: r2(c.fuel), eng: c.eng0 || 0, dead: c.dead0 || 0, flat: c.flat || 0,
      L: r2(c.L), W: r2(c.W), H: r2(c.obj.userData.height || 1.45), max: c.max, accel: c.accel, grip: c.grip, two: !!c.two, pedal: !!c.pedal, boat: !!c.boat });
  }
  await ex.saveMats();
  await ex.post("cars_tmp.json", JSON.stringify(out));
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
  const n0 = run(`const C = await import("/src/cars.js"), L = await import("/src/land.js"), W = await import("/src/world.js"), U = await import("/src/unload.js");
    const t = L.TOWNS.find((x) => x.id === ${JSON.stringify(id)}) || L.PLACES.find((x) => x.id === ${JSON.stringify(id)});
    const n0 = C.cars.length;
    try { U.seeded("town" + t.id, () => W.buildLateTown(t)); } catch (e) { return ["ERR", String(e)]; }
    return n0;`);
  if (typeof n0 !== "number") { console.log("FAILED", id, JSON.stringify(n0).slice(0, 300)); continue; }
  const n = run(step(n0).replace("return out.length;", `
    const g = globalThis.LATE_GROUPS?.[${JSON.stringify(id)}]; if (g) { g.parent?.remove(g); g.traverse((o) => o.geometry?.dispose?.()); delete globalThis.LATE_GROUPS[${JSON.stringify(id)}]; }
    for (const c of C.cars.slice(${n0})) c.obj.parent?.remove(c.obj);
    C.cars.length = ${n0};
    return out.length;`));
  if (typeof n !== "number") { console.log("FAILED", id, JSON.stringify(n).slice(0, 300)); continue; }
  console.log(id, take(id));
}
writeFileSync(OUT, JSON.stringify(got.list));
console.log("all done", got.list.length, "cars");
