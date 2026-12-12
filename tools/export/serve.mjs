// Serves the browser game (ZombieGame, read only) on http://localhost:8097 for
// the map export, with empty account settings (so it plays offline) and no
// multiplayer. POST /out/<name> saves what the export page sends into
// DeadCityGodot/export_out/ (never into the ZombieGame folder).
// node tools/export/serve.mjs
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const game = path.resolve(here, "../../../ZombieGame");
const out = path.resolve(here, "../../export_out");
const types = { ".html": "text/html", ".js": "application/javascript", ".css": "text/css", ".png": "image/png", ".jpg": "image/jpeg", ".json": "application/json", ".glb": "model/gltf-binary", ".gltf": "model/gltf+json", ".bin": "application/octet-stream", ".mp3": "audio/mpeg", ".ogg": "audio/ogg", ".m4a": "audio/mp4", ".webp": "image/webp", ".svg": "image/svg+xml" };

http.createServer((req, res) => {
  const rel = decodeURIComponent(new URL(req.url, "http://localhost").pathname);
  const save = /^\/out\/((?:[a-z0-9_]+\/)?[A-Za-z0-9_.,-]+)$/.exec(rel);
  if (req.method === "POST" && save) {
    fs.mkdirSync(path.dirname(path.join(out, save[1])), { recursive: true });
    if (req.headers["x-keep"] && fs.existsSync(path.join(out, save[1]))) { req.resume(); res.writeHead(200); return res.end("kept"); }
    const chunks = [];
    req.on("data", (c) => chunks.push(c));
    req.on("end", () => { fs.writeFileSync(path.join(out, save[1]), Buffer.concat(chunks)); res.writeHead(200); res.end("saved"); });
    return;
  }
  if (rel === "/env.js") { res.writeHead(200, { "Content-Type": "application/javascript" }); return res.end('export const SUPABASE_URL = "";\nexport const SUPABASE_ANON_KEY = "";\n'); }
  if (/^\/\.env/.test(rel) || rel.startsWith("/db")) { res.writeHead(404); return res.end("no"); }
  if (rel.startsWith("/export/")) {
    const f = path.join(here, rel.slice(8));
    if (f.startsWith(here) && fs.existsSync(f)) { res.writeHead(200, { "Content-Type": types[path.extname(f)] || "text/plain", "Cache-Control": "no-store" }); return fs.createReadStream(f).pipe(res); }
  }
  const file = path.join(game, rel === "/" ? "index.html" : rel);
  if (!file.startsWith(game) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) { res.writeHead(404); return res.end("not found"); }
  res.writeHead(200, { "Content-Type": types[path.extname(file)] || "application/octet-stream", "Cache-Control": "no-store" });
  // The bottles' own list is private to bottles.js: let the export page read it (served copy only; the file is untouched).
  if (rel === "/src/bottles.js") return res.end(fs.readFileSync(file, "utf8") + "\nglobalThis.__bottles = all;\n");
  fs.createReadStream(file).pipe(res);
}).listen(8097, "127.0.0.1", () => console.log("export server on http://127.0.0.1:8097"));
