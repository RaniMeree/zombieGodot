// Sketchfab car (glTF) -> game glb: turned so the nose is +X, centred, wheels on y=0, real length in metres,
// textures 1024 JPEG, one node tree. Usage (from tools/assets):
//   node prep_cars.mjs ../../downloads_raw/cars_sf ../../assets/vehicles/real [name,name]
// Sources: the Sketchfab glTF zips unpacked into downloads_raw/cars_sf/<folder>/ (credits in CREDITS.md).
// FLIPS turns a model round when its nose came out at -X (default: hatch_wreck and van_old need it).
import { NodeIO, getBounds } from "@gltf-transform/core";
import { ALL_EXTENSIONS } from "@gltf-transform/extensions";
import { dedup, prune, weld } from "@gltf-transform/functions";
import sharp from "sharp"; import fs from "fs"; import path from "path";
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const [raw, out] = process.argv.slice(2);
fs.mkdirSync(out, { recursive: true });
// name: [source folder, body regex, front regex, length m, frontFlip(for single-mesh: +1 keep PCA sign of +axis, -1 flip)]
const CARS = {
  sedan_a: ["abandoned_generic_sedan_1_-_game_ready", /^KUZA_/, /^(KAPOT|Engine)/, 4.6],
  sedan_b: ["abandoned_generic_sedan_2_-_game_ready", /^Bottom_/, /^(Hood|Engine|Bumper_front)/, 4.7],
  suv_wreck: ["crashed_abandoned_car_-_game_ready", /^KUZA_/, /^(KAPOT|FRONT-BUFER)/, 4.5],
  pickup_wreck: ["crashed_abandoned_truck_-_game_ready", /^KUZA_/, /^(KAPOT|ENGINE|ON-BUFER_)/, 5.2],
  pickup_rusty: ["rusty_abandoned_truck_with_interior_-_game_ready", /^KUZA_/, /^(KAPOT|ENGINE|ON-BUFER_)/, 5.2],
  hatch_wreck: ["lowpoly_abandoned_simple_car_prop_-_game_ready", /./, null, 4.0, +1],
  van_old: ["marmon_herrington_delivery_van", /./, null, 4.9, +1],
};
const only = process.argv[4] ? process.argv[4].split(",") : Object.keys(CARS);
const flips = JSON.parse(process.env.FLIPS || "{\"hatch_wreck\":1,\"van_old\":1}");
function worldVerts(node) {
  const m = node.getWorldMatrix(); const pts = [];
  for (const p of node.getMesh().listPrimitives()) {
    const a = p.getAttribute("POSITION"); const v = [0, 0, 0];
    for (let i = 0; i < a.getCount(); i++) { a.getElement(i, v);
      pts.push([m[0]*v[0]+m[4]*v[1]+m[8]*v[2]+m[12], m[1]*v[0]+m[5]*v[1]+m[9]*v[2]+m[13], m[2]*v[0]+m[6]*v[1]+m[10]*v[2]+m[14]]); }
  }
  return pts;
}
const info = {};
for (const name of only) {
  const [src, bodyRe, frontRe, len, flip0] = CARS[name];
  const doc = await io.read(path.join(raw, src, "scene.gltf"));
  const root = doc.getRoot(); const scene = root.listScenes()[0];
  const meshNodes = root.listNodes().filter((n) => n.getMesh());
  const label = (n) => n.getParentNode()?.getName() || n.getName() || "";
  const body = meshNodes.filter((n) => bodyRe.test(label(n))).flatMap(worldVerts);
  const all = meshNodes.flatMap(worldVerts);
  // PCA in XZ on the body
  let mx = 0, mz = 0; for (const p of body) { mx += p[0]; mz += p[2]; } mx /= body.length; mz /= body.length;
  let sxx = 0, szz = 0, sxz = 0; for (const p of body) { const x = p[0]-mx, z = p[2]-mz; sxx += x*x; szz += z*z; sxz += x*z; }
  const ang = 0.5 * Math.atan2(2*sxz, sxx - szz); let dx = Math.cos(ang), dz = Math.sin(ang);
  let sign = flip0 || 1;
  if (frontRe) {
    const fr = meshNodes.filter((n) => frontRe.test(label(n))).flatMap(worldVerts);
    let fx = 0, fz = 0; for (const p of fr) { fx += p[0]; fz += p[2]; } fx /= fr.length; fz /= fr.length;
    sign = ((fx - mx) * dx + (fz - mz) * dz) >= 0 ? 1 : -1;
  }
  if (flips[name]) sign *= -1;
  dx *= sign; dz *= sign;
  // rotate (x,z) so that (dx,dz) -> (1,0): x' = x*dx + z*dz, z' = -x*dz + z*dx
  const rot = (p) => [p[0]*dx + p[2]*dz, p[1], -p[0]*dz + p[2]*dx];
  const rb = body.map(rot), ra = all.map(rot);
  const mn = (arr, k) => arr.reduce((a, p) => Math.min(a, p[k]), Infinity), mxv = (arr, k) => arr.reduce((a, p) => Math.max(a, p[k]), -Infinity);
  // length from the body's 2nd..98th percentile along X (ignores stray bits)
  const xs = rb.map((p) => p[0]).sort((a, b) => a - b), zs = rb.map((p) => p[2]).sort((a, b) => a - b);
  const q = (s, f) => s[Math.floor(f * (s.length - 1))];
  const L0 = q(xs, 0.995) - q(xs, 0.005), W0 = q(zs, 0.995) - q(zs, 0.005);
  const cx = (q(xs, 0.995) + q(xs, 0.005)) / 2, cz = (q(zs, 0.995) + q(zs, 0.005)) / 2, y0 = mn(ra, 1);
  const s = len / L0;
  // new parent node: T * S * R(about Y)
  const phi = Math.atan2(dz, dx); // rotation that maps d to +X is -phi about Y in right-handed (x'=x cos+z sin)
  const pivot = doc.createNode("car").setScale([s, s, s]).setRotation([0, Math.sin(phi / 2), 0, Math.cos(phi / 2)]);
  // check direction: R_y(phi) maps (x,z) -> (x cos phi + z sin phi, -x sin phi + z cos phi) — matches rot()
  pivot.setTranslation([-cx * s, -y0 * s, -cz * s]);
  for (const c of scene.listChildren()) { scene.removeChild(c); pivot.addChild(c); }
  scene.addChild(pivot);
  // textures -> 1024 jpeg
  for (const t of root.listTextures()) {
    const img = t.getImage(); if (!img) continue;
    const buf = await sharp(Buffer.from(img)).resize(1024, 1024).removeAlpha().jpeg({ quality: 88 }).toBuffer();
    t.setImage(buf).setMimeType("image/jpeg").setURI(name + "_" + t.getName() + ".jpg");
  }
  for (const m of root.listMaterials()) { if (m.getAlphaMode() !== "OPAQUE" && !/glass/i.test(m.getName())) m.setAlphaMode("OPAQUE"); }
  await doc.transform(dedup(), prune());
  const file = path.join(out, name + ".glb");
  await io.write(file, doc);
  const b = getBounds(scene);
  info[name] = { L: len, W: +(W0 * s).toFixed(2), H: +((mxv(ra, 1) - y0) * s).toFixed(2), size_kb: Math.round(fs.statSync(file).size / 1024), bounds: [b.min.map((v) => +v.toFixed(2)), b.max.map((v) => +v.toFixed(2))], alpha: root.listMaterials().map((m) => m.getAlphaMode()) };
  console.log(name, JSON.stringify(info[name]));
}
fs.writeFileSync(path.join(out, "info.json"), JSON.stringify(info, null, 1));
