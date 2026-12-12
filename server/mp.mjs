// Multiplayer relay (step 4a: see each other). A tiny WebSocket server written by hand, no packages.
// Each player sends its state ~10 times a second; the server passes it on to everyone else.
import crypto from "node:crypto";
import fs from "node:fs";
import { cleanTune } from "./src/tune.js";
import { TOWN_SAFES, HARBOUR, ASHFORD, MILLBROOK, OAKFIELD, KINGSBRIDGE, NORBURY, FERNLEY, BLACKROCK } from "./src/land.js";
import { PILE_LIFE, RETURN_DIST, sortPile, returnAt } from "./src/expire.js";
import { TUNE } from "./src/tune.js";
import { ITEMS } from "./src/loot.js";

// Step 4b: one shared world. The server keeps the clock and every changed door, window, container,
// pile, wall and cleared house, plus every zombie. On Render (no lasting disk) they're kept in Supabase,
// table `world`, row "main"; anywhere else in world.json (delete it to reset the town).
// The stadium safe zone (same rectangle as src/stadium.js SAFE).
// 22 Nov: plus the camps outside the other towns (src/land.js TOWN_SAFES).
const inSafe = (s) => (s.x > 54 && s.x < 152 && s.z > -150 && s.z < -10) || TOWN_SAFES.some((r) => s.x > r.x0 && s.x < r.x1 && s.z > r.z0 && s.z < r.z1);
const WORLD_FILE = new URL("./world.json", import.meta.url);
const MAX_OBJS = 30000;
const SB = (process.env.SUPABASE_URL || "").replace(/\/$/, ""), SK = process.env.SUPABASE_SECRET_KEY || "";
const CLOUD = !!(process.env.RENDER && SB && SK);
const sbHead = () => ({ apikey: SK, ...(SK.startsWith("eyJ") ? { Authorization: "Bearer " + SK } : {}) });
let world = { start: Date.now() - 50 * 1000, objs: {}, words: {}, cfg: {}, ret: [] };   // ret: rare guns waiting to go back into a box (expire.js)   // cfg: the developer settings (src/tune.js)   // a new town starts mid-morning
let ready = false;      // no players until the world is loaded
let canSave = true;     // false if loading failed: never overwrite a saved world with an empty one
let dirty = false;
const saveWorld = () => { dirty = true; };

async function loadWorld() {
  if (!CLOUD) { try { return JSON.parse(fs.readFileSync(WORLD_FILE, "utf8")); } catch { return null; } }
  for (let i = 0; i < 4; i++) {
    try {
      const r = await fetch(`${SB}/rest/v1/world?id=eq.main&select=data`, { headers: sbHead(), signal: AbortSignal.timeout(10000) });
      if (!r.ok) throw new Error(r.status + " " + (await r.text()).slice(0, 200));
      const rows = await r.json();
      console.log(rows.length ? "world loaded from Supabase" : "no saved world yet: a new town");
      return rows[0]?.data || null;
    } catch (e) { console.error("world load failed:", e.message); await new Promise((f) => setTimeout(f, 3000)); }
  }
  canSave = false;
  console.error("could not load the world: playing a fresh town and NOT saving it");
  return null;
}

async function writeWorld() {
  if (!dirty || !canSave || !ready) return;
  dirty = false;
  const data = { start: world.start, objs: world.objs, words: world.words, cfg: world.cfg, ret: world.ret, zoff: !!world.zoff, bossoff: !!world.bossoff, z: [...zmap].map(([id, z]) => [id, z.d, z.s]) };
  try {
    if (!CLOUD) return void fs.writeFileSync(WORLD_FILE, JSON.stringify(data));
    const r = await fetch(`${SB}/rest/v1/world`, {
      method: "POST", signal: AbortSignal.timeout(15000),
      headers: { ...sbHead(), "Content-Type": "application/json", Prefer: "resolution=merge-duplicates,return=minimal" },
      body: JSON.stringify({ id: "main", data, updated_at: new Date().toISOString() }),
    });
    if (!r.ok) throw new Error(r.status + " " + (await r.text()).slice(0, 200));
  } catch (e) { dirty = true; console.error("world save failed:", e.message); }
}
setInterval(writeWorld, 30000);

// 1 Dec (src/expire.js): once a minute, piles nobody touched for 15 minutes are cleared, except piles in a home (h)
// and mission items (they stay in the pile). Rare guns wait 30-60 minutes, then go into a searched box in Hometown
// (always built in every game) at least 200 m from where they lay, not next to anyone's home. The count never grows.
const toAll = (msg) => { const f = frame(JSON.stringify(msg)); for (const o of peers.values()) if (!o.sock.destroyed) o.sock.write(f); };
const setObj = (k, v) => { if (v === null) delete world.objs[k]; else world.objs[k] = v; saveWorld(); toAll({ t: "w", k, v }); };
function pileTick() {
  if (!ready) return;
  const now = Date.now();
  for (const [k, v] of Object.entries(world.objs)) {
    if (k[0] !== "p" || !v || v.h || !Array.isArray(v.i) || now - (v.t || now) < PILE_LIFE) continue;
    const { keep, rare } = sortPile(v.i);
    if (keep.length === v.i.length) { v.t = now; continue; }
    for (const id of rare) world.ret.push({ id, x: v.x, z: v.z, at: returnAt(now) });
    setObj(k, keep.length ? { ...v, i: keep, t: now } : null);
  }
  if (!world.ret.length) return;
  const homes = Object.entries(world.objs).filter(([k, v]) => k[0] === "h" && v).map(([k]) => k.slice(1).split(",").map((n) => n / 10));
  const boxes = Object.entries(world.objs).filter(([k, v]) => k[0] === "c" && Array.isArray(v)).map(([k]) => { const m = k.match(/^c(-?\d+),(-?\d+)/); return m && { k, x: m[1] / 100, z: m[2] / 100 }; })
    .filter((b) => b && Math.abs(b.x) < 340 && Math.abs(b.z) < 340 && !homes.some(([hx, hz]) => Math.abs(hx - b.x) < 25 && Math.abs(hz - b.z) < 25));
  world.ret = world.ret.filter((r) => {
    if (r.at > now) return true;
    const far = boxes.filter((b) => Math.hypot(b.x - r.x, b.z - r.z) > RETURN_DIST);
    if (!far.length) return true;   // no searched box far enough yet: later
    const b = far[(Math.random() * far.length) | 0];
    setObj(b.k, [...world.objs[b.k], r.id]);
    return false;
  });
  saveWorld();
}
setInterval(pileTick, 60000);
for (const sig of ["SIGTERM", "SIGINT"]) process.on(sig, async () => { dirty = true; await writeWorld(); process.exit(0); });

const GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
const MAX_FRAME = 32 * 1024;
const MAX_WORDS = 20, MAX_WORDS_LEN = 15000;   // Last Words clips kept, and the longest one (~6 s)
const peers = new Map();
let nextId = 1;

// Step 4c: one set of zombies for everyone. The server keeps the list (what each one is, where it is)
// and gives each zombie to the nearest player: that player's game moves it and sends where it went;
// everyone else sees a copy. The town's walls and paths live in the browsers, so the thinking happens there.
const BOOT = Date.now().toString(36);   // makes zombie ids from this run of the server unique
const zmap = new Map();                 // id -> { d, s, o: owner peer id }
loadWorld().then((d) => {
  if (d) {
    if (d.start) world.start = d.start;
    if (d.objs) world.objs = d.objs;
    if (d.words) world.words = d.words;
    if (d.cfg) world.cfg = cleanTune(d.cfg);
    if (Array.isArray(d.ret)) world.ret = d.ret;
    world.zoff = !!d.zoff; world.bossoff = !!d.bossoff;
    for (const k in world.objs) if (k[0] === "p" && world.objs[k] && !world.objs[k].t) world.objs[k].t = Date.now();   // piles from before 1 Dec: their 15 minutes start now
    for (const [id, dd, st] of d.z || []) if (st && zmap.size < maxZ()) zmap.set(id, { d: dd, s: st, o: 0 });   // the oldest (the town fill) first
  }
  townSeeded = zmap.size >= 400;   // thin (cleared, or never filled): the next player refills it
  ready = true;
});
// An empty town is filled by one player's zombies (the "seeder"). If that player's game doesn't send them
// within a few seconds (a hidden tab is paused), another active player is asked instead.
let seeder = 0, seedAt = 0, townSeeded = false;
// The seeder gets 4 s once its game is running (a page can take ~20 s to load: up to 45 s for that).
const seederOk = () => {
  const p = peers.get(seeder);
  if (!p) return false;
  return p.firstS ? Date.now() - Math.max(seedAt, p.firstS) < 4000 : Date.now() - seedAt < 45000;
};
const SWITCH = 4, maxZ = () => world.cfg?.maxZ || 2600;   // maxZ: the developer can change it (was MAX_Z = 2600)   // 2600 (19 Nov: towns ~2.5x), 1800 (19 Nov, was 1300): Greyhaven ~240, farmsteads, more on the roads; SWITCH: metres closer before a zombie changes hands
const active = (p) => p && p.state && Date.now() - p.lastS < 5000;
// Night waves keep coming, so the town would only grow (and slow every game down). Over the limit,
// the slow ones farthest from every player wander off: gone for everyone.
function thin(n) {
  if (n <= 0) return;
  const ps = [...peers.values()].filter((p) => p.state);
  const far = [];
  for (const [id, z] of zmap) {
    if (!z.s || z.d?.[5]) continue;   // keep the fresh (fast) ones
    let bd = Infinity;
    for (const p of ps) bd = Math.min(bd, Math.hypot(p.state.x - z.s[0], p.state.z - z.s[1]));
    far.push([bd, id]);
  }
  const ids = far.sort((a, b) => b[0] - a[0]).slice(0, n).map((e) => e[1]);
  for (const id of ids) zmap.delete(id);
  if (!ids.length) return;
  const f = frame(JSON.stringify({ t: "zgone", ids }));
  for (const o of peers.values()) if (!o.sock.destroyed) o.sock.write(f);
}
function assignOwners() {
  const ps = [...peers.values()].filter(active);
  if (!ps.length) return;
  // Ask the newest player: most likely a fresh page with a full town.
  if (!townSeeded && !seederOk()) { const q = ps[ps.length - 1]; seeder = q.id; seedAt = Date.now(); send(q, { t: "seed" }); }
  const gain = new Map(), lose = new Map();
  for (const [id, z] of zmap) {
    if (!z.s) continue;
    let best = null, bd = Infinity;
    for (const p of ps) { const d = Math.hypot(p.state.x - z.s[0], p.state.z - z.s[1]); if (d < bd) { bd = d; best = p; } }
    const cur = peers.get(z.o);
    if (active(cur)) { const cd = Math.hypot(cur.state.x - z.s[0], cur.state.z - z.s[1]); if (best === cur || cd - bd < SWITCH) continue; }
    if (cur) (lose.get(cur) || lose.set(cur, []).get(cur)).push(id);
    (gain.get(best) || gain.set(best, []).get(best)).push(id);
    z.o = best.id;
  }
  for (const [p, ids] of lose) send(p, { t: "own", lose: ids });
  for (const [p, ids] of gain) send(p, { t: "own", gain: ids });
}
setInterval(assignOwners, 1000);

function frame(text) {
  const data = Buffer.from(text);
  const n = data.length;
  let head;
  if (n < 126) head = Buffer.from([0x81, n]);
  else if (n < 65536) head = Buffer.from([0x81, 126, n >> 8, n & 255]);
  else { head = Buffer.alloc(10); head[0] = 0x81; head[1] = 127; head.writeBigUInt64BE(BigInt(n), 2); }   // the whole world, on joining
  return Buffer.concat([head, data]);
}
const send = (p, msg) => { if (!p.sock.destroyed) p.sock.write(frame(JSON.stringify(msg))); };
const others = (p, msg) => { const f = frame(JSON.stringify(msg)); for (const o of peers.values()) if (o !== p && !o.sock.destroyed) o.sock.write(f); };

// One whole frame from the buffer, or null if it hasn't all arrived yet.
function readFrame(p) {
  const b = p.buf;
  if (b.length < 2) return null;
  const op = b[0] & 15, fin = b[0] & 128, masked = b[1] & 128;
  let len = b[1] & 127, off = 2;
  if (len === 126) { if (b.length < 4) return null; len = b.readUInt16BE(2); off = 4; }
  else if (len === 127) { p.sock.destroy(); return null; }   // far too big for a game message
  if (len > MAX_FRAME || !masked) { p.sock.destroy(); return null; }   // clients must mask
  if (b.length < off + 4 + len) return null;
  const mask = b.subarray(off, off + 4), data = Buffer.from(b.subarray(off + 4, off + 4 + len));
  for (let i = 0; i < len; i++) data[i] ^= mask[i & 3];
  p.buf = b.subarray(off + 4 + len);
  return { op, fin, data };
}

// A trade ends without a swap: both games put the offered items back in the backpack.
function endTrade(tr, why, n) {
  for (const id of [tr.a, tr.b]) { const q = peers.get(id); if (q && q.trade === tr) { q.trade = null; send(q, { t: "tclose", why, n }); } }
}
function tradeState(tr) {
  for (const [me, them] of [[tr.a, tr.b], [tr.b, tr.a]]) {
    const q = peers.get(me);
    if (q) send(q, { t: "tstate", them: tr.off[them], meOk: !!tr.ok[me], themOk: !!tr.ok[them], v: tr.v });
  }
}
const num = (v, lim) => (typeof v === "number" && isFinite(v) ? Math.max(-lim, Math.min(lim, v)) : 0);
const SHOUTS = new Set(["help", "follow", "wait", "go", "run", "food", "water", "medicine", "ammo"]);
const ANIMS = new Set(["Idle", "Run", "Swing", "Death", "Walk"]);

// Developer login (20 Nov): the user name and password come from Render's environment (DEV_USER, DEV_PASS),
// never from the code. Run locally (not on Render) with no DEV_PASS set, the password is "devtest" for testing.
const DEV_USER = process.env.DEV_USER || "admin";
const DEV_PASS = process.env.DEV_PASS || (process.env.RENDER ? "" : "devtest");
function devCheck(u, pw) {
  if (!DEV_PASS || typeof u !== "string" || typeof pw !== "string" || u.length > 100 || pw.length > 200) return false;
  const h = (s) => crypto.createHash("sha256").update(s).digest();
  return crypto.timingSafeEqual(h(u + "\n" + pw), h(DEV_USER + "\n" + DEV_PASS));
}

function onMessage(p, text) {
  let m;
  try { m = JSON.parse(text); } catch { return; }
  if (m.t === "devlogin") {   // 5 tries per connection
    p.devTries = (p.devTries || 0) + 1;
    const ok = p.devTries <= 5 && devCheck(m.u, m.p);
    if (ok) p.dev = true;
    console.log(ok ? `player ${p.id} logged in as developer` : `player ${p.id}: wrong developer login`);
    return send(p, { t: "devok", ok, cfg: world.cfg, tries: Math.max(0, 5 - p.devTries) });
  }
  if (m.t === "carsreset") {   // 26 Nov: the developer puts every car back as it was parked
    if (!p.dev) return;
    for (const k of Object.keys(world.objs)) if (/^[vb]/.test(k)) delete world.objs[k];
    saveWorld();
    console.log(`player ${p.id} reset all cars`);
    for (const o of peers.values()) send(o, { t: "carsreset" });
    return;
  }
  if (m.t === "zoff") {   // 2 Dec: the developer turns the zombies off (or on) for every player; kept over restarts
    if (!p.dev) return;
    world.zoff = !!m.on;
    saveWorld();
    console.log(`player ${p.id} turned zombies ${world.zoff ? "off" : "on"}`);
    return toAll({ t: "zoff", on: world.zoff });
  }
  if (m.t === "devset") {
    if (!p.dev) return;
    world.cfg = cleanTune(m.cfg);
    saveWorld();
    console.log(`player ${p.id} changed the developer settings`);
    for (const o of peers.values()) send(o, { t: "cfg", cfg: world.cfg, by: p.id });
    return;
  }
  if (m.t === "w") {
    // A changed object: `k` names it (kind + position), `v` is its whole new state, or null when it's gone.
    if (typeof m.k !== "string" || m.k.length > 64) return;
    if (m.k[0] === "p" && m.v && typeof m.v === "object") m.v.t = Date.now();   // 1 Dec: when a pile was last touched (pileTick)
    if (m.v === null) delete world.objs[m.k];
    else if (m.k in world.objs || Object.keys(world.objs).length < MAX_OBJS) world.objs[m.k] = m.v;
    else return;
    saveWorld();
    return others(p, { t: "w", k: m.k, v: m.v });
  }
  if (m.t === "clock") {
    // Test key N: jump to the next sunset or sunrise, for everyone.
    if (typeof m.e !== "number" || !isFinite(m.e) || m.e < 0) return;
    world.start = Date.now() - m.e * 1000;
    saveWorld();
    return others(p, { t: "clock", start: world.start });
  }
  if (m.t === "zadd" && Array.isArray(m.z)) {
    // New zombies made by this player's game (the first fill of the town, a night wave...). It runs them.
    const add = [];
    if (townSeeded) thin(zmap.size + Math.min(200, m.z.length) - maxZ());   // make room for the night wave
    for (const e of m.z.slice(0, 200)) {
      if (!Array.isArray(e) || typeof e[0] !== "string" || !e[0].startsWith(BOOT) || zmap.has(e[0]) || zmap.size >= maxZ()) continue;
      zmap.set(e[0], { d: e[1], s: e[2], o: p.id }); add.push(e);
    }
    if (add.length) saveWorld();
    const town = p.id === seeder && add.length > 0;
    if (town) seeder = 0;                                        // too few: someone else is asked
    if (zmap.size >= 400) { townSeeded = true; seeder = 0; }      // filled (a town is ~930), by whoever
    return add.length && others(p, { t: "zadd", z: add, ...(town ? { town: 1 } : {}) });
  }
  if (m.t === "zs" && Array.isArray(m.u)) {
    // Where this player's zombies went. Only the owner's word counts.
    const u = m.u.filter((e) => Array.isArray(e) && zmap.get(e[0])?.o === p.id);
    for (const [id, st] of u) zmap.get(id).s = st;
    if (u.length) saveWorld();
    return u.length && others(p, { t: "zs", u });
  }
  if (m.t === "zgone" && Array.isArray(m.ids)) {
    const ids = m.ids.filter((id) => zmap.get(id)?.o === p.id);
    for (const id of ids) zmap.delete(id);
    if (ids.length) saveWorld();
    return ids.length && others(p, { t: "zgone", ids });
  }
  if (m.t === "zhit" && Array.isArray(m.h)) {
    // You hit a zombie someone else runs: their game takes the hit.
    const by = new Map();
    for (const h of m.h.slice(0, 50)) { const z = Array.isArray(h) && zmap.get(h[0]); const o = z && peers.get(z.o); if (o && o !== p) (by.get(o) || by.set(o, []).get(o)).push(h); }
    for (const [o, h] of by) send(o, { t: "zhit", h });
    return;
  }
  if (m.t === "lw") {
    // Last Words: a dead player's short voice clip, kept with their old self (id) for everyone. The 20 newest stay.
    if (typeof m.id !== "string" || m.id.length > 40 || typeof m.a !== "string" || m.a.length > MAX_WORDS_LEN || !/^data:audio\/[a-z0-9.;=+-]+;base64,[A-Za-z0-9+/=]+$/i.test(m.a)) return;
    const n = typeof m.n === "string" && m.n.trim() ? m.n.trim().slice(0, 24) : "Someone";
    world.words[m.id] = { n, a: m.a, at: Date.now() };
    const ids = Object.keys(world.words).sort((a, b) => world.words[a].at - world.words[b].at);
    for (const id of ids.slice(0, Math.max(0, ids.length - MAX_WORDS))) delete world.words[id];
    saveWorld();
    return others(p, { t: "lw", id: m.id, n, a: m.a });
  }
  if (m.t === "zalert" && Array.isArray(m.a)) return others(p, { t: "zalert", a: m.a.slice(0, 10) });
  // Step 4d: knocking on someone's locked door, and players hurting players.
  if (m.t === "knock" && typeof m.ow === "string" && typeof m.k === "string") {
    if (Date.now() - (p.knockT || 0) < 2000) return;
    p.knockT = Date.now();
    const to = [...peers.values()].filter((o) => o !== p && o.tag === m.ow);
    if (!to.length) return send(p, { t: "noanswer" });
    for (const o of to) send(o, { t: "knock", k: m.k.slice(0, 40), n: p.state?.n || "Someone", from: p.id });
    return;
  }
  if (m.t === "blast" && typeof m.ow === "string") {
    for (const o of peers.values()) if (o !== p && o.tag === m.ow) send(o, { t: "blast", x: Math.round(+m.x || 0), z: Math.round(+m.z || 0), gone: !!m.gone, n: p.state?.n || "Someone" });
    return;
  }
  if (m.t === "knockans") { const o = peers.get(m.to); if (o) send(o, { t: "knockans", ok: !!m.ok, n: p.state?.n || "Someone" }); return; }
  // Shouts (H, Tab): everyone hears them; their game decides how loud.
  if (m.t === "shout" && SHOUTS.has(m.s) && p.state) {
    if (Date.now() - (p.shoutT || 0) < 1200) return;
    p.shoutT = Date.now();
    return others(p, { t: "shout", s: m.s, from: p.id, n: p.state.n, x: p.state.x, z: p.state.z, lv: p.state.lv });
  }
  // Typed chat (Enter): whisper, talk or shout. Everyone gets it; their game shows it only if they are close enough.
  if (m.t === "chat" && ["w", "t", "s"].includes(m.m) && typeof m.x === "string" && p.state) {
    const text = m.x.replace(/[ -]/g, "").trim().slice(0, 160);
    if (!text || Date.now() - (p.chatT || 0) < 600) return;
    p.chatT = Date.now();
    return others(p, { t: "chat", m: m.m, x: text, from: p.id, n: p.state.n, px: p.state.x, pz: p.state.z, lv: p.state.lv });
  }
  // Voice chat setup (voice.js): notes on how to reach each other, passed to one player. The sound itself never comes here.
  if (m.t === "rtc") {
    const o = peers.get(m.to);
    if (!o || o === p || !m.d || typeof m.d !== "object" || JSON.stringify(m.d).length > 16000) return;
    return send(o, { t: "rtc", from: p.id, d: m.d });
  }
  // Teaming up: an invite, then a yes or no. Teammates can't hurt each other and can hand over items.
  if (m.t === "team") {
    const o = peers.get(m.to);
    if (!o || o === p || !p.state || Date.now() - (p.teamT || 0) < 2000) return;
    p.teamT = Date.now();
    (o.invites ||= new Set()).add(p.id);
    return send(o, { t: "team", from: p.id, n: p.state.n });
  }
  if (m.t === "teamans") {
    const o = peers.get(m.to);
    if (!o || !p.invites?.has(o.id)) return;   // only an answer to a real invite
    p.invites.delete(o.id);
    if (m.ok) { (p.team ||= new Set()).add(o.id); (o.team ||= new Set()).add(p.id); }
    return send(o, { t: "teamans", ok: !!m.ok, from: p.id, n: p.state?.n || "Someone" });
  }
  if (m.t === "give") {
    const o = peers.get(m.to);
    if (!o || !p.team?.has(o.id) || !p.state || !o.state || typeof m.id !== "string" || m.id.length > 24) return;
    if (Math.hypot(p.state.x - o.state.x, p.state.z - o.state.z) > 5) return;
    return send(o, { t: "gift", from: p.id, n: p.state.n, id: m.id });
  }
  // Treating someone else's wounds with a bandage or first aid kit: anyone, not only teammates.
  if (m.t === "heal") {
    const o = peers.get(m.to);
    if (!o || o === p || !p.state || !o.state || typeof m.hp !== "number" || Date.now() - (p.healT || 0) < 2000) return;
    if (Math.hypot(p.state.x - o.state.x, p.state.z - o.state.z) > 5) return;
    p.healT = Date.now();
    return send(o, { t: "healed", from: p.id, n: p.state.n, hp: Math.max(0, Math.min(80, m.hp)) });
  }
  // Trading: an invite, then both put items on the table. Any change and both must accept again.
  // The items themselves live in each player's game; the server only makes sure both agreed to the same table.
  if (m.t === "trade") {
    const o = peers.get(m.to);
    if (!o || o === p || !p.state || !o.state || p.trade || Date.now() - (p.tradeT || 0) < 2000) return;
    if (Math.hypot(p.state.x - o.state.x, p.state.z - o.state.z) > 5) return;
    p.tradeT = Date.now();
    (o.tinv ||= new Set()).add(p.id);
    return send(o, { t: "trade", from: p.id, n: p.state.n });
  }
  if (m.t === "tradeans") {
    const o = peers.get(m.to);
    if (!o || !p.tinv?.has(o.id)) return;
    p.tinv.delete(o.id);
    if (!m.ok || p.trade || o.trade) return send(o, { t: "tclose", why: m.ok ? "busy" : "no", n: p.state?.n || "Someone" });
    const tr = { a: o.id, b: p.id, off: { [o.id]: {}, [p.id]: {} }, ok: {}, v: 0 };
    p.trade = o.trade = tr;
    send(o, { t: "topen", with: p.id, n: p.state?.n || "Someone" });
    send(p, { t: "topen", with: o.id, n: o.state?.n || "Someone" });
    return;
  }
  if (m.t === "toffer" || m.t === "tok" || m.t === "tcancel") {
    const tr = p.trade;
    if (!tr) return;
    const o = peers.get(tr.a === p.id ? tr.b : tr.a);
    if (m.t === "tcancel") return endTrade(tr, "cancel", p.state?.n);
    if (!o?.state || !p.state || Math.hypot(p.state.x - o.state.x, p.state.z - o.state.z) > 6) return endTrade(tr, "far");
    if (m.t === "toffer") {
      const off = {};
      if (m.items && typeof m.items === "object") for (const [id, n] of Object.entries(m.items).slice(0, 16))
        if (id.length <= 24 && Number.isInteger(n) && n > 0) off[id] = Math.min(99, n);
      tr.off[p.id] = off; tr.ok = {}; tr.v++;
    } else if (m.v === tr.v) tr.ok[p.id] = true;   // an accept of an older table doesn't count
    if (tr.ok[tr.a] && tr.ok[tr.b]) {
      for (const [me, them] of [[tr.a, tr.b], [tr.b, tr.a]]) { const q = peers.get(me); if (q) { q.trade = null; send(q, { t: "tdone", get: tr.off[them] }); } }
      return;
    }
    return tradeState(tr);
  }
  if (m.t === "pvp") {
    const o = peers.get(m.to);
    if (!o || o === p || !p.state || !o.state || typeof m.dmg !== "number") return;
    if (p.team?.has(o.id)) return;   // teammates
    const now = Date.now();
    p.pvp = (p.pvp || []).filter((t) => now - t < 1000);
    if (p.pvp.length >= 12) return;   // no more than a shotgun's worth a second
    p.pvp.push(now);
    // Close enough for that weapon? (positions as the server last heard them)
    const d = Math.hypot(p.state.x - o.state.x, p.state.z - o.state.z);
    if (d > (m.w === "gun" || m.w === "blast" ? 80 : m.w === "car" ? 7 : 4) || p.state.lv !== o.state.lv) return;   // 26 Nov: blasts (rockets, bombs) from far   // car: run over (17 Nov)
    if (inSafe(p.state) || inSafe(o.state)) return;   // the stadium: nobody gets hurt in there
    const part = m.w === "gun" && ["head", "torso", "arm", "leg"].includes(m.part) ? m.part : undefined;   // 7 Dec: where the bullet hit
    return send(o, { t: "hurt", dmg: Math.max(0, Math.min(m.w === "car" || m.w === "blast" ? 110 : part === "head" ? 250 : 40, m.dmg)), n: p.state.n, x: p.state.x, z: p.state.z, w: m.w === "car" ? "car" : undefined, part });
  }
  // 2 Dec: rockets and blasts, so the others see them (only the look: each game does its own damage).
  if (m.t === "fx" && p.state && (m.k === "rk" || m.k === "bm")) {
    const now = Date.now();
    p.fx = (p.fx || []).filter((t) => now - t < 1000);
    if (p.fx.length >= 20) return;
    p.fx.push(now);
    const n = (v, lim) => Math.max(-lim, Math.min(lim, +v || 0));
    if (m.k === "rk") return others(p, { t: "fx", k: "rk", x: n(m.x, 5000), y: n(m.y, 200), z: n(m.z, 5000), a: n(m.a, 20), r: Math.max(0, n(m.r, 200)), dy: n(m.dy, 5) });
    return others(p, { t: "fx", k: "bm", x: n(m.x, 5000), z: n(m.z, 5000), p: Math.max(0.1, Math.min(2, +m.p || 1)) });
  }
  if (m.t !== "s") return;
  p.lastS = Date.now(); p.firstS ||= p.lastS;
  if (typeof m.o === "string") p.tag = m.o.slice(0, 16);   // who owns the locks this player fits
  // Only these fields are passed on, checked and clamped.
  p.state = {
    x: num(m.x, 1000), z: num(m.z, 1000), f: num(m.f, 10), lv: Math.round(num(m.lv, 9)),
    a: ANIMS.has(m.a) ? m.a : "Idle", ts: num(m.ts, 4), c: !!m.c,
    n: typeof m.n === "string" ? m.n.slice(0, 20) : "Survivor", v: !!m.v,   // v: talking (voice chat)
    k: Array.isArray(m.k) ? m.k.slice(0, 8).map((v) => Math.max(0, Math.min(31, v | 0))) : undefined,   // their look (colours, hat)
    h: typeof m.h === "number" ? Math.round(Math.max(0, Math.min(100, m.h))) : 100,   // health, shown over their head
    hc: Math.max(0, Math.min(1e9, m.hc | 0)),
    y: num(m.y, 30), cr: !!m.cr, g: num(m.g, 2),   // 8 Dec g: held by a zombie (1) or down under them (2)   // 8 Dec: height above their floor (jumps, windows, stairs), crouching
    wp: typeof m.wp === "string" && /^[a-z0-9]{1,16}$/.test(m.wp) ? m.wp : undefined,   // 2 Dec: what they hold, so the others see it   // times they were hurt: the others see them flinch
  };
  others(p, { t: "s", id: p.id, ...p.state });
}

export function attachMultiplayer(server) {
  server.on("upgrade", (req, sock) => {
    const key = req.headers["sec-websocket-key"];
    if (new URL(req.url, "http://x").pathname !== "/mp" || !key || !ready) return sock.destroy();
    const accept = crypto.createHash("sha1").update(key + GUID).digest("base64");
    sock.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
    sock.setNoDelay(true);
    const p = { id: nextId++, sock, buf: Buffer.alloc(0), state: null };
    peers.set(p.id, p);
    const seed = !townSeeded && !seederOk();
    if (seed) { seeder = p.id; seedAt = Date.now(); }
    send(p, { t: "hi", id: p.id, now: Date.now(), start: world.start, objs: world.objs, words: world.words, cfg: world.cfg, zoff: !!world.zoff, bossoff: !!world.bossoff,
      zp: BOOT + p.id.toString(36) + "_", seed, z: [...zmap].map(([id, z]) => [id, z.d, z.s, z.o]) });
    for (const o of peers.values()) if (o !== p && o.state) send(p, { t: "s", id: o.id, ...o.state });
    console.log(`player ${p.id} joined (${peers.size} online)`);

    const bye = () => {
      if (!peers.delete(p.id)) return;
      for (const o of peers.values()) { o.team?.delete(p.id); o.invites?.delete(p.id); o.tinv?.delete(p.id); }
      if (p.trade) endTrade(p.trade, "left");
      others(p, { t: "bye", id: p.id });
      // The car they were driving stays where it is, free for anyone.
      for (const [k, v] of Object.entries(world.objs)) if (k[0] === "v" && v?.dr === p.id) { v.dr = 0; v.sp = 0; others(p, { t: "w", k, v }); saveWorld(); }
      console.log(`player ${p.id} left (${peers.size} online)`);
    };
    sock.on("data", (d) => {
      p.buf = p.buf.length ? Buffer.concat([p.buf, d]) : d;
      let f;
      while ((f = readFrame(p))) {
        // Proxies (Render) may split a big message into pieces: a first frame without FIN, then continuations (op 0).
        if (f.op === 1 && f.fin) onMessage(p, f.data.toString());
        else if (f.op === 1) { p.frag = [f.data]; p.fragLen = f.data.length; }
        else if (f.op === 0 && p.frag) {
          p.frag.push(f.data); p.fragLen += f.data.length;
          if (p.fragLen > 4 * MAX_FRAME) { sock.destroy(); break; }
          if (f.fin) { const all = Buffer.concat(p.frag); p.frag = null; onMessage(p, all.toString()); }
        }
        else if (f.op === 8) { sock.end(Buffer.from([0x88, 0])); break; }
        else if (f.op === 9) sock.write(Buffer.concat([Buffer.from([0x8a, f.data.length]), f.data]));
      }
      // Whole frames are read above, so what's left is one unfinished frame (at most MAX_FRAME).
      if (p.buf.length > 2 * MAX_FRAME) sock.destroy();
    });
    sock.on("close", bye);
    sock.on("error", bye);
  });
}

// ---- 2 Dec: the admin page (/admin, admin.html) ----
// Its own page, so the login is not in the game's settings. It talks to POST /admin/api with JSON { a: action, ... }.
// Log in with the developer user name and password (Render: DEV_USER, DEV_PASS) -> a token for 12 hours.
// Every change goes out to the players at once over their open connection: nobody has to reload.
const adminTokens = new Map();   // token -> expires (ms)
const adminFails = new Map();    // ip -> [times of wrong logins]
const START = Date.now();
const ITEM_LIST = Object.entries(ITEMS).map(([id, it]) => [id, it.name, it.icon || ""]);
// 2 Dec: bosses the admin can put in the world (src/zombies.js TYPES with a `boss`), and places to put them.
const BOSS_KINDS = [];   // 2 Dec: the Abomination was removed (it looked like any zombie); real bosses come with their own models
const PLACES = [["Stadium gate", 40, -80], ["Hometown centre", -6, -1], ["Army base", -1954, 774],
  ["Fishing Harbour", HARBOUR.spawn.x, HARBOUR.spawn.z], ["Market Town", ASHFORD.spawn.x, ASHFORD.spawn.z], ["Mill Town", MILLBROOK.spawn.x, MILLBROOK.spawn.z],
  ["Suburb", OAKFIELD.spawn.x, OAKFIELD.spawn.z], ["Walled City", KINGSBRIDGE.spawn.x, KINGSBRIDGE.spawn.z], ["The City", NORBURY.spawn.x, NORBURY.spawn.z],
  ["Farm Village", FERNLEY.spawn.x, FERNLEY.spawn.z], ["Mining Town", BLACKROCK.spawn.x, BLACKROCK.spawn.z]];
const adminState = () => ({
  up: Math.round((Date.now() - START) / 1000), zoff: !!world.zoff, bossoff: !!world.bossoff, cfg: world.cfg, zombies: zmap.size,
  players: [...peers.values()].filter((p) => p.state).map((p) => ({ id: p.id, n: p.state.n, x: Math.round(p.state.x), z: Math.round(p.state.z), lv: p.state.lv, h: p.state.h, a: p.state.a, c: p.state.c, wp: p.state.wp || null, dev: !!p.dev, on: Math.round((Date.now() - (p.firstS || Date.now())) / 1000) })),
});
function adminDo(m) {
  const target = () => peers.get(m.id | 0);
  switch (m.a) {
    case "state": return m.meta ? { tune: TUNE, items: ITEM_LIST, bosses: BOSS_KINDS, places: PLACES, ...adminState() } : adminState();   // meta: the page was reopened (its saved lists may be from an older version)
    case "setcfg":
      world.cfg = cleanTune(m.cfg); saveWorld();
      for (const o of peers.values()) send(o, { t: "cfg", cfg: world.cfg, by: 0 });
      console.log("admin changed the settings"); return adminState();
    case "zoff":
      world.zoff = !!m.on; saveWorld(); toAll({ t: "zoff", on: world.zoff });
      console.log(`admin turned zombies ${world.zoff ? "off" : "on"}`); return adminState();
    case "carsreset":
      for (const k of Object.keys(world.objs)) if (/^[vb]/.test(k)) delete world.objs[k];
      saveWorld(); for (const o of peers.values()) send(o, { t: "carsreset" }); return adminState();
    case "say": {
      const text = String(m.text || "").trim().slice(0, 160);
      if (!text) return { err: "Write a message" };
      toAll({ t: "ann", x: text }); return adminState();
    }
    case "give": {
      const o = target(), n = Math.max(1, Math.min(50, m.n | 0 || 1));
      if (!o) return { err: "That player left" };
      if (!ITEMS[m.item]) return { err: "No such item" };
      send(o, { t: "adm", k: "give", item: m.item, n }); return adminState();
    }
    case "heal": { const o = target(); if (!o) return { err: "That player left" }; send(o, { t: "adm", k: "heal" }); return adminState(); }
    case "stadium": { const o = target(); if (!o) return { err: "That player left" }; send(o, { t: "adm", k: "stadium" }); return adminState(); }
    case "boss": {   // the nearest player's game makes it (and runs it, like any zombie near them); everyone sees it
      if (!BOSS_KINDS.some(([k]) => k === m.kind)) return { err: "No such boss" };
      let x, z;
      if (m.id) { const o = target(); if (!o?.state) return { err: "That player left" }; const a = Math.random() * 6.28; x = o.state.x + Math.sin(a) * 22; z = o.state.z + Math.cos(a) * 22; }
      else { x = num(m.x, 6000); z = num(m.z, 6000); }
      let host = null, hd = Infinity;
      for (const o of peers.values()) if (o.state) { const d = Math.hypot(o.state.x - x, o.state.z - z); if (d < hd) { hd = d; host = o; } }
      if (!host) return { err: "Nobody is online to host it: a player has to be in the game" };
      send(host, { t: "adm", k: "boss", kind: m.kind, x: Math.round(x), z: Math.round(z) });
      console.log(`admin put a boss (${m.kind}) at ${Math.round(x)}, ${Math.round(z)}`);
      return { ...adminState(), msg: `Boss sent to ${Math.round(x)}, ${Math.round(z)}` };
    }
    case "bossoff":   // 2 Dec: bosses have their own switch, apart from the zombies
      world.bossoff = !!m.on; saveWorld(); toAll({ t: "bossoff", on: world.bossoff });
      console.log(`admin turned bosses ${world.bossoff ? "off" : "on"}`); return adminState();
    case "bossgone": toAll({ t: "adm", k: "bossgone" }); return { ...adminState(), msg: "Every boss removed" };
    case "kick": {
      const o = target(); if (!o) return { err: "That player left" };
      send(o, { t: "adm", k: "kick" }); setTimeout(() => o.sock.destroy(), 300);
      console.log(`admin kicked player ${o.id}`); return adminState();
    }
  }
  return { err: "Unknown action" };
}
export function adminApi(req, res) {
  const out = (code, o) => { res.writeHead(code, { "Content-Type": "application/json", "Cache-Control": "no-store" }); res.end(JSON.stringify(o)); };
  if (req.method !== "POST") return out(405, { err: "POST only" });
  let body = "";
  req.on("data", (c) => { body += c; if (body.length > 20000) req.destroy(); });
  req.on("end", () => {
    let m; try { m = JSON.parse(body); } catch { return out(400, { err: "Bad request" }); }
    const now = Date.now();
    for (const [t, e] of adminTokens) if (e < now) adminTokens.delete(t);
    if (m.a === "login") {
      const ip = String(req.headers["x-forwarded-for"] || req.socket.remoteAddress || "").split(",")[0].trim();
      const fails = (adminFails.get(ip) || []).filter((t) => now - t < 10 * 60 * 1000);
      if (fails.length >= 5) return out(429, { err: "Too many wrong logins: wait 10 minutes" });
      if (!devCheck(m.u, m.p)) { fails.push(now); adminFails.set(ip, fails); console.log("admin page: wrong login"); return out(401, { err: `Wrong user name or password (${5 - fails.length} tries left)` }); }
      const token = crypto.randomBytes(24).toString("hex");
      adminTokens.set(token, now + 12 * 3600 * 1000);
      console.log("admin page: logged in");
      return out(200, { token, tune: TUNE, items: ITEM_LIST, bosses: BOSS_KINDS, places: PLACES, ...adminState() });
    }
    if (typeof m.token !== "string" || !adminTokens.has(m.token)) return out(401, { err: "Log in again", login: true });
    if (m.a === "logout") { adminTokens.delete(m.token); return out(200, { ok: true }); }
    const r = adminDo(m);
    return out(r.err ? 400 : 200, r);
  });
}
