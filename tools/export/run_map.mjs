// Paints the world map (mapart.js drawMap: land, water, mountains, roads, town streets,
// farms and country places, the 1 km grid) plus the start world's houses as roofs into
// export_out/map.png, north up, PPM pixels a metre over land.js BOUNDS. map.gd shows it
// (the corner map and M) and draws the Godot City and the late towns' houses on top.
// Run when no other export is using the browser.
import { execFileSync } from "node:child_process";
import { writeFileSync } from "node:fs";
const PPM = 0.6;
const code = `
const A = await import("/src/mapart.js"), L = await import("/src/land.js");
const B = L.BOUNDS, PPM = ${PPM}, W = Math.round((B.x1 - B.x0) * PPM), H = Math.round((B.z1 - B.z0) * PPM);
const c = document.createElement("canvas"); c.width = W; c.height = H;
const ctx = c.getContext("2d");
const to = (x, z) => [(x - B.x0) * PPM, (B.z1 - z) * PPM];
A.drawMap(ctx, { to, k: PPM }, { grid: false });
const list = (globalThis.game?.houses || []).filter((h) => h.w && h.d).map((h) => ({ x0: h.x0, z0: h.z0, w: h.w, d: h.d, color: "#8a8478" }));
A.drawBuildings(ctx, to, list, 1);
const blob = await new Promise((r) => c.toBlob(r, "image/png"));
const ex = await import("/export/export.js?v=2");
await ex.post("map.png", blob);
return [W, H, list.length];`;
const out = execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 24 });
console.log(out.trim());
writeFileSync("../../export_out/map.json", JSON.stringify({ ppm: PPM, bounds: { x0: -4900, x1: 3700, z0: -3050, z1: 2560 } }));
