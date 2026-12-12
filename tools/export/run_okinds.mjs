// Re-exports only okinds.gltf/okinds.json (the countryside's shared shapes) with the
// meshes in exactly the order of the names. run_outer.mjs went through collect(),
// which sorts meshes into 120 m squares by their centre: shapes centred a hair west
// or north of 0 landed in another square, so names and meshes got out of step
// (a cone drawn where a wheat stalk should be).
import { execFileSync } from "node:child_process";
import { restart } from "./chrome.mjs";
console.log(JSON.stringify(await restart()));
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 }));
console.log(JSON.stringify(run(`
  const ex = await import("/export/export.js?v=2"), outer = game.outer;
  const kinds = Object.keys(outer.meshes);
  const list = kinds.map((k) => [ex.floatGeo(outer.meshes[k].geometry), outer.meshes[k].material, null]);
  await ex.writeTile("okinds", list);
  await ex.post("okinds.json", JSON.stringify(kinds));
  await ex.saveMats();
  return kinds;`)));
