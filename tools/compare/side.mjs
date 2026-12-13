// Two pictures side by side (browser game left, Godot right): node side.mjs <left.png> <right.png> <out.jpg>
import { createRequire } from "node:module";
const require = createRequire(new URL("../assets/package.json", import.meta.url));
const sharp = require("sharp");
const [a, b, out] = process.argv.slice(2);
const W = 960, H = 505;
const la = await sharp(a).resize(W, H, { fit: "cover" }).toBuffer();
const lb = await sharp(b).resize(W, H, { fit: "cover" }).toBuffer();
const label = (t, x) => ({ input: Buffer.from(`<svg width="${W}" height="40"><rect width="${t.length * 13 + 24}" height="34" rx="6" fill="rgba(0,0,0,0.6)"/><text x="12" y="24" font-family="Segoe UI,Arial" font-size="20" fill="white">${t}</text></svg>`), left: x + 10, top: 10 });
await sharp({ create: { width: W * 2 + 8, height: H, channels: 3, background: "#111" } })
  .composite([{ input: la, left: 0, top: 0 }, { input: lb, left: W + 8, top: 0 }, label("Browser game", 0), label("Godot (new)", W + 8)])
  .jpeg({ quality: 88 }).toFile(out);
console.log("saved", out);
