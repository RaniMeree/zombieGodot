// Starts (or restarts) the export's own headless Chrome and opens the browser game
// offline in Hometown, with drawing slowed to a frame every 2 s.
import { execFileSync, spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
const DATA = fileURLToPath(new URL("../../export_out/chrome", import.meta.url));
const CHROME = "C:/Program Files/Google/Chrome/Application/chrome.exe";
const cdp = (code) => JSON.parse(execFileSync("node", [fileURLToPath(new URL("cdp.mjs", import.meta.url)), "-e", code], { encoding: "utf8", maxBuffer: 1 << 24 }));
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
export async function restart() {
  try {   // only the Chrome started with our own profile folder
    execFileSync("powershell.exe", ["-NoProfile", "-Command", `Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { $_.CommandLine -like '*export_out\\chrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }`]);
  } catch {}
  await wait(2000);
  spawn(CHROME, ["--headless=new", "--remote-debugging-port=9333", "--user-data-dir=" + DATA, "--window-size=1280,720", "--use-angle=d3d11", "--enable-gpu", "--ignore-gpu-blocklist", "--enable-unsafe-swiftshader", "--js-flags=--max-old-space-size=8192", "http://127.0.0.1:8097/"], { detached: true, stdio: "ignore" }).unref();
  for (let i = 0; i < 30; i++) { await wait(1000); try { await (await fetch("http://127.0.0.1:9333/json")).json(); break; } catch {} }
  await wait(3000);
  return cdp(`const w = (ms) => new Promise((r) => setTimeout(r, ms)), vis = (e) => e.offsetParent !== null;
    for (let i = 0; i < 30 && !document.getElementById("lg-off"); i++) await w(500);
    document.getElementById("lg-off").click(); await w(2500);
    [...document.querySelectorAll("button")].filter(vis).find((b) => b.textContent.includes("Hometown")).click(); await w(1500);
    [...document.querySelectorAll("button")].filter(vis).find((b) => /START/i.test(b.textContent))?.click();
    for (let i = 0; i < 180 && !globalThis.game?.outer; i++) await w(1000);
    await w(5000);
    const R = requestAnimationFrame; window.requestAnimationFrame = (f) => setTimeout(() => R(f), 2000);
    globalThis.frontOf ||= () => {}; globalThis.budget ||= { out: { n: 15, drive: 4 }, park: { n: 35, drive: 6 } }; globalThis.pool ??= null;
    return [!!globalThis.game?.outer, performance.memory.usedJSHeapSize / 1e6 | 0];`);
}
if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) console.log(await restart());
