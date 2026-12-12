import { NodeIO } from "@gltf-transform/core";
const doc = await new NodeIO().read(process.argv[2]);
const names = JSON.parse((await import("fs")).readFileSync(process.argv[3]));
doc.getRoot().listMeshes().forEach((m, i) => { const p = m.listPrimitives()[0]; const a = p.getAttribute("POSITION"); const mn = a.getMin([]), mx = a.getMax([]);
  console.log(String(names[i]).padEnd(10), a.getCount(), mn.map(v=>v.toFixed(2)).join(","), "|", mx.map(v=>v.toFixed(2)).join(","), p.getMaterial()?.getName()); });
