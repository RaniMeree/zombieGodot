import { NodeIO } from "@gltf-transform/core"; import fs from "fs"; import path from "path";
const io = new NodeIO();
for (const id of fs.readdirSync(process.argv[2])) { if (!fs.existsSync(path.join(process.argv[2], id, id + ".gltf"))) continue;
  const doc = await io.read(path.join(process.argv[2], id, id + ".gltf"));
  let tris = 0; const mats = new Set(); const bb=[1e9,1e9,1e9,-1e9,-1e9,-1e9];
  for (const m of doc.getRoot().listMeshes()) for (const p of m.listPrimitives()) { const i = p.getIndices(); tris += (i ? i.getCount() : p.getAttribute("POSITION").getCount()) / 3; mats.add(p.getMaterial()?.getName() + (p.getMaterial()?.getAlphaMode()==="OPAQUE"?"":"("+p.getMaterial()?.getAlphaMode()+")")); }
  for (const n of doc.getRoot().listNodes()) { const m=n.getMesh(); if(!m) continue; for(const p of m.listPrimitives()){const a=p.getAttribute("POSITION");const mn=a.getMin([]),mx=a.getMax([]);const s=n.getWorldMatrix();for(let k=0;k<3;k++){bb[k]=Math.min(bb[k],mn[k]*s[k*5]+s[12+k]);bb[k+3]=Math.max(bb[k+3],mx[k]*s[k*5]+s[12+k]);}}}
  console.log(id.padEnd(24), String(Math.round(tris)).padStart(8), "size", [bb[3]-bb[0],bb[4]-bb[1],bb[5]-bb[2]].map(v=>v.toFixed(2)).join("x"), [...mats].join(","));
}
