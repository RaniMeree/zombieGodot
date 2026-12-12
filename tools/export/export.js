// Runs inside the browser game (offline, on the export server: serve.mjs) and
// sends its world to /out/ for the Godot copy, in 120 m tiles:
//   <set>_<i>_<j>.gltf/.bin  the static meshes whose centre is in the tile
//                            (meshes spanning the world are cut per triangle);
//                            each material is a stub named by its id
//   <set>_<i>_<j>.boxes.json the solid boxes there: [x0,z0,x1,z1,h,lv,flags]
//   mats.json                every material: colour, pictures, settings
//   tex/<hash>.jpg|png       every picture once
// Sets: "w" the world as it starts (Hometown, roads, rivers, hills...), "t<ID>"
// each town or place built on its own; outer land squares: "o" (instances).
import * as THREE from "three";
import { GLTFExporter } from "three/addons/exporters/GLTFExporter.js";
import { FarCull } from "/src/cull.js";
import { mergeVertices } from "three/addons/utils/BufferGeometryUtils.js";
import { boxes } from "/src/collide.js";
import { cars } from "/src/cars.js";
import { doors as DOORLIST, windows as WINLIST } from "/src/doors.js";

export const TILE = 120, GX0 = -5040, GZ0 = -3240;
export const tileOf = (x, z) => [Math.floor((x - GX0) / TILE), Math.floor((z - GZ0) / TILE)];

export function uncull() {
  FarCull.prototype.update = function () { for (const it of this.items) if (!it.on) { it.on = true; this.scene.add(it.o); } };
}
export async function post(name, data, keep = false) {
  for (let k = 0; k < 4; k++) {
    try { const r = await fetch("/out/" + name, { method: "POST", body: data, headers: keep ? { "x-keep": "1" } : {} }); if (r.ok) return true; } catch {}
    await new Promise((r) => setTimeout(r, 500));
  }
  throw new Error("could not save " + name);
}
const b64 = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
async function hash(bytes) {
  const h = new Uint8Array(await crypto.subtle.digest("SHA-1", bytes));
  return [...h.slice(0, 8)].map((x) => x.toString(16).padStart(2, "0")).join("");
}

// ---- pictures: each one encoded and saved once ----
const texKey = new WeakMap(), texSent = new Set();
async function picture(t) {
  if (!t) return null;
  const src = t.image || t.source?.data;
  if (!src) return null;
  if (texKey.has(src)) return texKey.get(src);
  let w = src.width, h = src.height;
  if (!w || !h) return null;
  const k = Math.min(1, 1024 / Math.max(w, h)); w = Math.max(1, Math.round(w * k)); h = Math.max(1, Math.round(h * k));
  const cv = document.createElement("canvas"); cv.width = w; cv.height = h;
  const g = cv.getContext("2d");
  try {
    if (src.data) {   // a DataTexture
      const sw = src.width, sh = src.height, d = src.data, img = new ImageData(sw, sh);
      const ch = d.length / (sw * sh);
      for (let i = 0; i < sw * sh; i++) {
        const f = d instanceof Float32Array ? 255 : 1;
        img.data[i * 4] = d[i * ch] * f; img.data[i * 4 + 1] = d[i * ch + (ch > 1 ? 1 : 0)] * f; img.data[i * 4 + 2] = d[i * ch + (ch > 2 ? 2 : 0)] * f; img.data[i * 4 + 3] = ch > 3 ? d[i * ch + 3] * f : 255;
      }
      const c2 = document.createElement("canvas"); c2.width = sw; c2.height = sh; c2.getContext("2d").putImageData(img, 0, 0);
      g.drawImage(c2, 0, 0, w, h);
    } else g.drawImage(src, 0, 0, w, h);
  } catch (e) { texKey.set(src, null); return null; }
  const px = g.getImageData(0, 0, w, h).data;
  let alpha = false; for (let i = 3; i < px.length; i += 4) if (px[i] < 250) { alpha = true; break; }
  const blob = await new Promise((r) => cv.toBlob(r, alpha ? "image/png" : "image/jpeg", 0.88));
  const bytes = new Uint8Array(await blob.arrayBuffer());
  const key = (await hash(bytes)) + (alpha ? ".png" : ".jpg");
  if (!texSent.has(key)) { await post("tex/" + key, bytes, true); texSent.add(key); }
  texKey.set(src, key);
  return key;
}
const uvOf = (t) => t ? [t.repeat.x, t.repeat.y, t.offset.x, t.offset.y, t.rotation, t.wrapS === THREE.RepeatWrapping ? 1 : 0, t.flipY ? 1 : 0] : null;

// ---- materials: a stub in the glTF (named by id), the real settings in mats.json ----
export const MATS = {};
const stubs = new Map();
async function stub(m) {
  if (stubs.has(m)) return stubs.get(m);
  const c = m.color ? "#" + m.color.getHexString() : "#ffffff";
  const d = {
    type: m.type, color: c, map: await picture(m.map), uv: uvOf(m.map), normal: await picture(m.normalMap),
    emissive: m.emissive ? "#" + m.emissive.getHexString() : null, ei: m.emissiveIntensity ?? 1, emap: await picture(m.emissiveMap),
    alpha: await picture(m.alphaMap), transparent: !!m.transparent, opacity: m.opacity, alphaTest: m.alphaTest || 0, side: m.side,
    vc: !!m.vertexColors, rough: m.roughness ?? (m.type === "MeshPhongMaterial" ? 0.6 : 1), metal: m.metalness ?? 0, flat: !!m.flatShading,
    shader: m.isShaderMaterial ? true : undefined, fog: m.fog, depthWrite: m.depthWrite, name: m.name || undefined,
  };
  // Named by what it is (a hash of its settings), so every export session agrees on the names.
  const id = "m" + (await hash(new TextEncoder().encode(JSON.stringify(d))));
  MATS[id] = d;
  const s = new THREE.MeshBasicMaterial({ name: id });
  stubs.set(m, s);
  return s;
}
// Each session writes its own table (mats/<session>.json); Godot reads them all.
const SESSION = Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
export async function saveMats() {
  await saveDoors();
  await post("mats/" + SESSION + ".json", JSON.stringify(MATS));
}

// ---- doors (Godot doors.gd swings them): street-level doors are left out of the tiles
// (their panel, the boards nailed on, a spray mark) and written to doors/<session>.json:
// { doors: [{ id, x, y, z, yaw, w, oa, open, broken, boards, mat }], houses: [{ x0, z0, w, d, label, kind, doors: [id], edge: [id] }] }
const DOORS = new Map(), HOUSES = new Set(), wv = new THREE.Vector3(), wq = new THREE.Quaternion(), ax = new THREE.Vector3();
export function noteHouses(list) { for (const h of list || []) if (h.doors?.length) HOUSES.add(h); }
// Street-level windows too (Godot windows.gd: the dead smash the glass and climb in, B boards them up):
// the glass and any boards are left out of the tiles; windows: [{ x, y, z, yaw, w, broken, boards, nailed }]
// (the solid box stays in the boxes: nobody walks through a window).
const WINS = new Map();
function markWindows() {
  for (const w of WINLIST) {
    if (WINS.has(w) || !w.glass.parent) continue;
    w.glass.updateWorldMatrix(true, false);
    w.glass.getWorldPosition(wv);
    if (wv.y > 2.2) continue;   // upstairs windows stay as they are
    w.glass.getWorldQuaternion(wq);
    ax.set(w.axis === "x" ? 1 : 0, 0, w.axis === "x" ? 0 : 1).applyQuaternion(wq);
    w.glass.userData.moves = true;
    for (const b of w.boards) b.mesh.userData.moves = true;
    const r2 = (v) => Math.round(v * 100) / 100;
    WINS.set(w, { x: r2(wv.x), y: r2(wv.y), z: r2(wv.z), yaw: Math.round(Math.atan2(-ax.z, ax.x) * 1000) / 1000, w: r2(w.width), broken: !!w.broken,
      boards: w.boards.length, nailed: !!w.nailed, saved: false });
  }
}
function markDoors() {
  markWindows();
  for (const d of DOORLIST) {
    if (DOORS.has(d) || !d.pivot.parent) continue;
    d.pivot.updateWorldMatrix(true, false);
    d.pivot.getWorldPosition(wv);
    if (wv.y > 1) continue;   // upstairs doors stay in the floor files as they are
    d.pivot.getWorldQuaternion(wq);
    ax.set(d.axis === "x" ? 1 : 0, 0, d.axis === "x" ? 0 : 1).applyQuaternion(wq);
    d.pivot.userData.moves = true;
    for (const b of d.boards) b.mesh.userData.moves = true;
    for (const c of d.parent.children) if (c.isMesh && c.geometry?.type === "PlaneGeometry" && c.geometry.parameters?.width === 1.05 && Math.hypot(c.position.x - d.x, c.position.z - d.z) < 0.6) c.userData.moves = true;   // the spray mark
    const r2 = (v) => Math.round(v * 100) / 100;
    DOORS.set(d, { id: Math.round(wv.x * 10) + "_" + Math.round(wv.z * 10), x: r2(wv.x), y: r2(wv.y), z: r2(wv.z), yaw: Math.round(Math.atan2(-ax.z, ax.x) * 1000) / 1000,
      w: r2(d.width), oa: Math.round(d.openAngle * 1000) / 1000, open: !!d.open, broken: !!d.broken, boards: Math.max(0, d.boards.length - (d.nailed ? 3 : 0)), m: d.material, saved: false });
  }
}
async function saveDoors() {
  const out = { doors: [], houses: [], windows: [] };
  for (const rec of WINS.values()) { if (rec.saved) continue; rec.saved = true; const { saved, ...r } = rec; out.windows.push(r); }
  for (const rec of DOORS.values()) {
    if (rec.saved) continue;
    rec.saved = true;
    const { m, saved, ...r } = rec;
    r.mat = (await stub(m)).name;
    out.doors.push(r);
  }
  for (const h of HOUSES) {
    const ids = h.doors.filter((d) => DOORS.has(d)).map((d) => DOORS.get(d).id);
    if (!ids.length || h.claimed || h.owner) continue;
    const t = 0.4, edge = h.doors.filter((d) => DOORS.has(d) && (Math.abs(d.x - h.x0) < t || Math.abs(d.x - h.x0 - h.w) < t || Math.abs(d.z - h.z0) < t || Math.abs(d.z - h.z0 - h.d) < t)).map((d) => DOORS.get(d).id);
    out.houses.push({ x0: Math.round(h.x0 * 100) / 100, z0: Math.round(h.z0 * 100) / 100, w: Math.round(h.w * 100) / 100, d: Math.round(h.d * 100) / 100, label: h.label || "", kind: h.kind || "", doors: ids, edge });
  }
  HOUSES.clear();
  if (out.doors.length || out.houses.length || out.windows.length) await post("doors/" + SESSION + "_" + Date.now().toString(36) + ".json", JSON.stringify(out));
}

// ---- geometry: plain floats (Godot reads no packed vertex data) ----
const plain = new WeakMap();
const KEEP = ["position", "normal", "uv", "color"];
export function floatGeo(g) {
  if (plain.has(g)) return plain.get(g);
  let out = new THREE.BufferGeometry();
  for (const k of KEEP) {
    const a = g.attributes[k]; if (!a) continue;
    const f = new Float32Array(a.count * a.itemSize);
    if (!a.isInterleavedBufferAttribute && a.array instanceof Float32Array && !a.normalized) f.set(a.array.subarray(0, f.length));
    else for (let i = 0; i < a.count; i++) for (let j = 0; j < a.itemSize; j++) f[i * a.itemSize + j] = a.getComponent(i, j);
    out.setAttribute(k, new THREE.BufferAttribute(f, a.itemSize));
  }
  if (g.index) out.setIndex(g.index.clone());
  for (const gr of g.groups) out.addGroup(gr.start, gr.count, gr.materialIndex);
  if (!g.index && out.attributes.position.count > 300) out = mergeVertices(out, 1e-4);   // share the corners (about half the size)
  plain.set(g, out);
  return out;
}

// A mesh spanning many tiles: its triangles (in world space) split by tile, per material.
function cutByTile(o) {
  const g = o.geometry, pos = g.attributes.position, idx = g.index, mats = Array.isArray(o.material) ? o.material : [o.material];
  const groups = g.groups.length ? g.groups : [{ start: 0, count: idx ? idx.count : pos.count, materialIndex: 0 }];
  const names = Object.keys(g.attributes).filter((k) => KEEP.includes(k));
  const v = new THREE.Vector3(), nm = new THREE.Matrix3().getNormalMatrix(o.matrixWorld), tiles = new Map();
  const at = (i) => (idx ? idx.getX(i) : i);
  for (const gr of groups) {
    const mat = mats[gr.materialIndex ?? 0] || mats[0];
    for (let t = gr.start; t + 2 < gr.start + gr.count; t += 3) {
      let cx = 0, cz = 0;
      for (let k = 0; k < 3; k++) { v.fromBufferAttribute(pos, at(t + k)).applyMatrix4(o.matrixWorld); cx += v.x; cz += v.z; }
      const [ti, tj] = tileOf(cx / 3, cz / 3), key = ti + "_" + tj;
      let byMat = tiles.get(key); if (!byMat) tiles.set(key, (byMat = new Map()));
      let L = byMat.get(mat); if (!L) byMat.set(mat, (L = Object.fromEntries(names.map((n) => [n, []]))));
      for (let k = 0; k < 3; k++) {
        const i = at(t + k);
        for (const n of names) {
          const a = g.attributes[n];
          if (n === "position") { v.fromBufferAttribute(a, i).applyMatrix4(o.matrixWorld); L[n].push(v.x, v.y, v.z); }
          else if (n === "normal") { v.fromBufferAttribute(a, i).applyMatrix3(nm).normalize(); L[n].push(v.x, v.y, v.z); }
          else for (let c = 0; c < a.itemSize; c++) L[n].push(a.getComponent(i, c));
        }
      }
    }
  }
  const out = new Map();
  for (const [key, byMat] of tiles) {
    const list = [];
    for (const [mat, L] of byMat) {
      const geo = new THREE.BufferGeometry();
      for (const n of names) geo.setAttribute(n, new THREE.BufferAttribute(new Float32Array(L[n]), g.attributes[n].itemSize));
      list.push([mergeVertices(geo, 1e-4), mat]);
    }
    out.set(key, list);
  }
  return out;
}

const BIG = 90;   // a mesh wider than this (half size, m) is cut by tile
const box3 = new THREE.Box3(), cv3 = new THREE.Vector3(), sv3 = new THREE.Vector3();

// Sort every static mesh under `root` into tiles: key -> [[geo, material, matrix|null], ...].
export function collect(root, skip = new Set()) {
  const tiles = new Map(), add = (k, e) => { let l = tiles.get(k); if (!l) tiles.set(k, (l = [])); l.push(e); };
  root.updateMatrixWorld(true);
  markDoors();
  skip = new Set(skip);
  for (const c of root.children) { let m = false; c.traverse((q) => { if (q.isSkinnedMesh) m = true; }); if (m) skip.add(c); }   // bodies
  for (const sq of globalThis.game?.outer?.loaded?.values() || []) for (const o of sq.objs) skip.add(o);   // the outer land's own (exported apart)
  for (const c of cars) skip.add(c.obj);   // cars, boats and bikes: they drive off (run_cars.mjs exports them apart)
  root.traverse((o) => {
    if (!o.isMesh || o.isSkinnedMesh || o.isInstancedMesh) return;
    for (let p = o; p; p = p.parent) if (!p.visible || skip.has(p) || p.userData.moves) return;
    if (o.renderOrder < 0 && o.material?.isShaderMaterial) return;   // the sky dome
    if (o.material?.isShaderMaterial && o.material.blending === THREE.AdditiveBlending) return;   // sun through windows (sunlight.js): a glow Godot can't draw
    box3.setFromObject(o); if (box3.isEmpty()) return;
    box3.getCenter(cv3); box3.getSize(sv3);
    if (Math.max(sv3.x, sv3.z) / 2 > BIG) {
      for (const [k, list] of cutByTile(o)) for (const [geo, mat] of list) add(k, [geo, mat, null]);
    } else {
      const [i, j] = tileOf(cv3.x, cv3.z);
      add(i + "_" + j, [floatGeo(o.geometry), o.material, o.matrixWorld.clone()]);
    }
  });
  return tiles;
}

// Write one tile's meshes.
export async function writeTile(name, list) {
  const sc = new THREE.Scene();
  for (const [geo, mat, mx] of list) {
    const mats = Array.isArray(mat) ? await Promise.all(mat.map(stub)) : await stub(mat);
    const m = new THREE.Mesh(geo, mats);
    if (mx) mx.decompose(m.position, m.quaternion, m.scale);
    sc.add(m);
  }
  // As GLB (no base64), then split into .gltf + .bin so Godot finds the shared pictures by name.
  const glb = new Uint8Array(await new GLTFExporter().parseAsync(sc, { binary: true, onlyVisible: false }));
  const dv = new DataView(glb.buffer), jlen = dv.getUint32(12, true);
  const json = JSON.parse(new TextDecoder().decode(glb.subarray(20, 20 + jlen)));
  if (json.buffers?.length) {
    const off = 20 + jlen, blen = dv.getUint32(off, true);
    await post(name + ".bin", glb.subarray(off + 8, off + 8 + blen));
    json.buffers[0].uri = name + ".bin";
  }
  await post(name + ".gltf", JSON.stringify(json));
}

// Solid boxes (not moving ones, not the outer land's) sorted into tiles.
export function boxTiles(list) {
  const tiles = new Map();
  for (const b of list) {
    if (b.dyn || b.wild) continue;
    const f = (b.door ? 1 : 0) | (b.window ? 2 : 0) | (b.low ? 4 : 0) | (b.stair ? 8 : 0) | (b.off ? 16 : 0) | (b.over ? 32 : 0) | (b.small ? 64 : 0);
    const [i, j] = tileOf((b.minX + b.maxX) / 2, (b.minZ + b.maxZ) / 2), k = i + "_" + j;
    let l = tiles.get(k); if (!l) tiles.set(k, (l = []));
    const r = (x) => Math.round(x * 1000) / 1000;
    l.push([r(b.minX), r(b.minZ), r(b.maxX), r(b.maxZ), b.h ?? 0, b.lv ?? 0, f]);
  }
  return tiles;
}

// Export a set: meshes under root and the given boxes, tile by tile. Returns {tiles, meshes}.
export async function exportSet(set, root, boxList, { skip, log } = {}) {
  const tiles = collect(root, skip), bt = boxTiles(boxList), keys = new Set([...tiles.keys(), ...bt.keys()]);
  let n = 0, done = 0;
  for (const k of keys) {
    const list = tiles.get(k);
    if (list?.length) { await writeTile(`${set}_${k}`, list); n += list.length; }
    if (bt.get(k)?.length) await post(`${set}_${k}.boxes.json`, JSON.stringify(bt.get(k)));
    if (log && ++done % 10 === 0) console.log(set, done, "/", keys.size);
  }
  await saveMats();
  return { tiles: keys.size, meshes: n };
}
export { boxes };
