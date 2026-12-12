// Downloads Poly Haven (CC0) models as glTF with 1k textures into downloads_raw/ph/<id>/.
// Usage: node ph_get.mjs <out_dir> id1 id2 ...
import fs from "fs"; import path from "path";
const out = process.argv[2];
for (const id of process.argv.slice(3)) {
  const dir = path.join(out, id);
  if (fs.existsSync(path.join(dir, "done"))) { console.log("have", id); continue; }
  const f = await (await fetch("https://api.polyhaven.com/files/" + id)).json();
  const g = (f.gltf["1k"] || f.gltf["2k"]).gltf;
  const jobs = [[id + ".gltf", g.url], ...Object.entries(g.include).map(([k, v]) => [k, v.url])];
  let bytes = 0;
  for (const [rel, url] of jobs) {
    const p = path.join(dir, rel); fs.mkdirSync(path.dirname(p), { recursive: true });
    const b = Buffer.from(await (await fetch(url)).arrayBuffer()); fs.writeFileSync(p, b); bytes += b.length;
  }
  fs.writeFileSync(path.join(dir, "done"), "");
  console.log("got", id, (bytes / 1e6).toFixed(1), "MB");
}
