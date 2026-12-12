// Drives a headless Chrome over its debugging port: node cdp.mjs <file.js | -e "code">
// Runs the code in the export page (opening the game offline first if needed)
// and prints the result. Chrome is started by start_chrome (see README in this folder).
import fs from "node:fs";
const arg = process.argv[2] === "-e" ? process.argv[3] : fs.readFileSync(process.argv[2], "utf8");
const list = await (await fetch("http://127.0.0.1:9333/json")).json();
const page = list.find((p) => p.type === "page");
const ws = new WebSocket(page.webSocketDebuggerUrl);
let id = 0; const wait = new Map();
ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id && wait.has(m.id)) { wait.get(m.id)(m); wait.delete(m.id); } if (m.method === "Runtime.consoleAPICalled") console.log("[page]", m.params.args.map((a) => a.value ?? a.description).join(" ").slice(0, 300)); };
const call = (method, params = {}) => new Promise((r) => { const i = ++id; wait.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
await new Promise((r) => (ws.onopen = r));
if (process.env.LOGS) await call("Runtime.enable");
const r = await call("Runtime.evaluate", { expression: `(async () => { ${arg} })()`, awaitPromise: true, returnByValue: true, timeout: 3600000 });
console.log(JSON.stringify(r.result?.result?.value ?? r.result?.exceptionDetails ?? r, null, 1).slice(0, 4000));
ws.close();
