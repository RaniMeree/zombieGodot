// Picture of the browser game (reference only) at the same spot as a Godot test picture.
// Needs the read-only export server (node tools/export/serve.mjs, port 8097).
// Starts its own headless Chrome (own profile folder, port 9334), opens the game
// offline, moves the survivor to old-map x,z facing the way Godot's --yaw faces,
// sets the clock, waits for the land to load, and saves the picture.
// Usage: node browser_shot.mjs <x> <z> <godot yaw deg> <hour> <out.png>
import { spawn, execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import fs from "node:fs";
const [x, z, yawDeg, hour, out] = process.argv.slice(2);
const DATA = fileURLToPath(new URL("../../export_out/chrome_shot", import.meta.url));
const CHROME = "C:/Program Files/Google/Chrome/Application/chrome.exe";
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
try {
  execFileSync("powershell.exe", ["-NoProfile", "-Command", `Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { $_.CommandLine -like '*chrome_shot*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }`]);
} catch {}
await wait(1500);
spawn(CHROME, ["--headless=new", "--remote-debugging-port=9334", "--user-data-dir=" + DATA, "--window-size=1920,1009", "--use-angle=d3d11", "--enable-gpu", "--ignore-gpu-blocklist", "http://127.0.0.1:8097/"], { detached: true, stdio: "ignore" }).unref();
let page;
for (let i = 0; i < 40 && !page; i++) { await wait(1000); try { page = (await (await fetch("http://127.0.0.1:9334/json")).json()).find((p) => p.type === "page"); } catch {} }
const ws = new WebSocket(page.webSocketDebuggerUrl);
let id = 0; const pend = new Map();
ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id && pend.has(m.id)) { pend.get(m.id)(m); pend.delete(m.id); } };
const call = (method, params = {}) => new Promise((r) => { const i = ++id; pend.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
await new Promise((r) => (ws.onopen = r));
const run = async (code) => { const r = (await call("Runtime.evaluate", { expression: `(async () => { ${code} })()`, awaitPromise: true, returnByValue: true, timeout: 600000 })).result; return r?.exceptionDetails ? r.exceptionDetails.exception?.description : r?.result?.value; };
// Godot's yaw turns -Z: it faces (-sin y, -cos y). The browser faces (sin f, cos f).
const y = (Number(yawDeg) * Math.PI) / 180, face = Math.atan2(-Math.sin(y), -Math.cos(y));
// one small step at a time: a click can reload the page and end a running script
const step = `const w = (ms) => new Promise((r) => setTimeout(r, ms)), vis = (e) => e.offsetParent !== null;
  const btn = (re) => [...document.querySelectorAll("button")].filter(vis).find((b) => re.test(b.textContent));
  if (globalThis.game?.outer) return "in";
  const nm = [...document.querySelectorAll("input")].filter(vis).find((e) => /name/i.test(e.placeholder || ""));
  if (nm && btn(/^\\s*Start\\s*$/)) { nm.value = "Compare"; nm.dispatchEvent(new Event("input", { bubbles: true })); await w(300); btn(/^\\s*Start\\s*$/).click(); return "made survivor"; }
  if (btn(/Play offline/)) { btn(/Play offline/).click(); return "offline"; }
  if (btn(/START IN/i)) { btn(/START IN/i).click(); return "start"; }
  if (btn(/Hometown/)) { btn(/Hometown/).click(); return "town"; }
  return "waiting";`;
for (let i = 0; i < 400; i++) {
  let r; try { r = await run(step); } catch (e) { r = String(e); }
  if (i % 10 === 0 || r !== "waiting") console.log(i, r);
  if (r === "in") break;
  await wait(1500);
}
console.log(await run(`const w = (ms) => new Promise((r) => setTimeout(r, ms));
  await w(4000);
  const p = game.player; p.x = ${Number(x)}; p.z = ${Number(z)}; p.facing = ${face}; p.hp = 1e9;
  game.look(${face}, 0);
  if (game.clock?.set) game.clock.set(${Number(hour)});
  for (let i = 0; i < 40; i++) { p.x = ${Number(x)}; p.z = ${Number(z)}; p.facing = ${face}; await w(500); }
  return [!!game.outer, p.x, p.z, Object.keys(game).filter((k) => /clock|time|night|weather/i.test(k))];`));
const shot = await call("Page.captureScreenshot", { format: "png" });
fs.writeFileSync(out, Buffer.from(shot.result.data, "base64"));
console.log("saved", out);
ws.close();
execFileSync("powershell.exe", ["-NoProfile", "-Command", `Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { $_.CommandLine -like '*chrome_shot*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }`]);
process.exit(0);
