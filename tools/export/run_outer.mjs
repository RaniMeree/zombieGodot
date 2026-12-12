// Exports the browser game's outer land (stream.js OuterLand: the countryside trees,
// bushes, rocks, fields, fruit, wrecks, springs, in 48 m squares) for Godot:
//   okinds.gltf + okinds.json  one mesh per kind (the shared shapes), in order
//   o_<i>_<j>.inst.json         per 120 m square: { kind: [count, base64 Float32 (12 transform + 4 colour)] }
//   o_<i>_<j>.gltf/.bin         the wrecks and springs there; o_<i>_<j>.boxes.json their solid boxes
//   o_<i>_<j>.picks.json        fruit trees, berry bushes and mushrooms you can pick (picks.gd hides each one
//                               till it grows back): [{ id, kind, x, z, inst: { kind: [count, base64] } }]
import { execFileSync } from "node:child_process";
import { restart } from "./chrome.mjs";
console.log(JSON.stringify(await restart()));
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 }));
console.log(JSON.stringify(run(`
  const ex = await import("/export/export.js?v=2"), THREE = await import("three"), outer = game.outer;
  if (globalThis.OUT) return "resume";
  // The shapes: one mesh per kind, through collect() so they are plain floats with stub materials.
  const kinds = Object.keys(outer.meshes), g = new THREE.Group();
  for (const k of kinds) { const im = outer.meshes[k]; g.add(new THREE.Mesh(im.geometry, im.material)); }
  const list = [...ex.collect(g).values()].flat();
  await ex.writeTile("okinds", list);
  await ex.post("okinds.json", JSON.stringify(kinds));
  await ex.saveMats();
  const L = await import("/src/land.js"), W = await import("/src/world.js");
  const SQ = 48, B = L.BOUNDS, NX = Math.ceil((B.x1 - B.x0) / SQ), NZ = Math.ceil((B.z1 - B.z0) / SQ);
  const todo = [];
  for (let i = 0; i < NX; i++) for (let j = 0; j < NZ; j++) {
    const cx = B.x0 + (i + 0.5) * SQ, cz = B.z0 + (j + 0.5) * SQ;
    if (Math.abs(cx) < W.HALF - SQ / 2 && Math.abs(cz) < W.HALF - SQ / 2) continue;
    todo.push([i, j, i * NZ + j, cx, cz]);
  }
  globalThis.OUT = { todo, k: 0, inst: new Map(), objs: new Map(), boxes: new Map(), picks: new Map(), kinds, written: 0 };
  return [kinds.length, list.length, todo.length];`)));
for (;;) {
  const r = run(`
    const ex = await import("/export/export.js?v=2"), THREE = await import("three"), outer = game.outer, O = globalThis.OUT, t0 = performance.now();
    const tk = (x, z) => ex.tileOf(x, z).join("_");
    while (O.k < O.todo.length && performance.now() - t0 < 70000) {
      const [i, j, key, cx, cz] = O.todo[O.k++];
      for (let n = 0; n < 40 && !outer.loaded.has(key); n++) outer.update(1, cx, cz);
      const sq = outer.loaded.get(key); if (!sq) continue;
      const add = (items, into) => { for (const [kind, it] of Object.entries(items || {})) {
        const n = it.m.length / 16;
        for (let a = 0; a < n; a++) {
          const m = it.m, o = a * 16, t = tk(m[o + 12], m[o + 14]);
          let T = into; if (!T) { T = O.inst.get(t); if (!T) O.inst.set(t, (T = {})); }
          const arr = (T[kind] ||= []);
          // Godot's MultiMesh layout: rows of the 3 x 4 transform, then RGBA
          arr.push(m[o], m[o + 4], m[o + 8], m[o + 12], m[o + 1], m[o + 5], m[o + 9], m[o + 13], m[o + 2], m[o + 6], m[o + 10], m[o + 14], it.c[a * 3], it.c[a * 3 + 1], it.c[a * 3 + 2], 1);
        } } };
      add(sq.items);
      for (const p of sq.picks) {   // each pick on its own, so Godot can hide it once picked
        const into = {}; add(p.items, into);
        const t = tk(p.x, p.z); let l = O.picks.get(t); if (!l) O.picks.set(t, (l = []));
        l.push({ id: p.id, kind: p.kind, x: Math.round(p.x * 100) / 100, z: Math.round(p.z * 100) / 100, inst: into });
      }
      if (sq.objs.length) {
        const g = new THREE.Group(); for (const o of sq.objs) { o.updateMatrixWorld(true); g.add(o.clone()); }
        for (const [t, list] of ex.collect(g)) { let l = O.objs.get(t); if (!l) O.objs.set(t, (l = [])); l.push(...list); }
      }
      for (const [t, list] of ex.boxTiles(sq.live || [])) { let l = O.boxes.get(t); if (!l) O.boxes.set(t, (l = [])); l.push(...list); }
    }
    if (O.k < O.todo.length) return ["squares", O.k, O.todo.length];
    // Write it all out.
    const b64 = (f) => { const u = new Uint8Array(new Float32Array(f).buffer); let s = ""; for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode(...u.subarray(i, i + 0x8000)); return btoa(s); };
    O.wl ||= [...new Set([...O.inst.keys(), ...O.objs.keys(), ...O.boxes.keys(), ...O.picks.keys()])];
    while (O.written < O.wl.length && performance.now() - t0 < 70000) {
      const t = O.wl[O.written++];
      const T = O.inst.get(t);
      if (T) await ex.post("o_" + t + ".inst.json", JSON.stringify(Object.fromEntries(Object.entries(T).map(([k, a]) => [k, [a.length / 16, b64(a)]]))));
      if (O.objs.get(t)?.length) await ex.writeTile("o_" + t, O.objs.get(t));
      if (O.boxes.get(t)?.length) await ex.post("o_" + t + ".boxes.json", JSON.stringify(O.boxes.get(t)));
      if (O.picks.get(t)?.length) await ex.post("o_" + t + ".picks.json", JSON.stringify(O.picks.get(t).map((p) => ({ ...p, inst: Object.fromEntries(Object.entries(p.inst).map(([k, a]) => [k, [a.length / 16, b64(a)]])) }))));
    }
    if (O.written >= O.wl.length) await ex.saveMats();
    return ["written", O.written, O.wl.length];`);
  console.log(new Date().toISOString().slice(11, 19), JSON.stringify(r));
  if (!Array.isArray(r) || (r[0] === "written" && r[1] >= r[2])) break;
}
