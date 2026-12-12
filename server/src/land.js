// ---- The world map (17 Nov): our town in the middle of a region of towns joined by country roads ----
// Pure data and simple tests, no three.js: world.js, edges.js, wild.js and stream.js all read it.
// Metres; x = east, z = north. Our town ("main") is at 0, 0 and spans ±360 (HALF), its edges reach ±420.
// The other towns are empty sites for now (a street grid, nothing built): they get filled later.

export const BOUNDS = { x0: -4900, x1: 3700, z0: -3050, z1: 2560 };
export const TOWN_HALF = 360;
const MAIN_EDGE = 420;

export const TOWNS = [
  { id: "main", x: 0, z: 0 },
  { id: "A", x: -3750, z: 1500, style: "village", name: "Farm Village", late: true }, { id: "B", x: -2063, z: 1163, style: "city", name: "The City", late: true }, { id: "C", x: -225, z: 1125, style: "market", name: "Market Town", late: true },   // late: built when you come near
  { id: "D", x: 1988, z: 1125, style: "walled", name: "Walled City", late: true }, { id: "E", x: -3563, z: -1275, style: "mining", name: "Mining Town", late: true }, { id: "F", x: -1800, z: -375, style: "mill", name: "Mill Town", late: true },
  { id: "G", x: -413, z: -1988, style: "suburb", name: "Suburb", late: true }, { id: "H", x: 2640, z: -563, style: "harbour", name: "Fishing Harbour", late: true },   // H: moved to the sea 18 Nov
];
const T = Object.fromEntries(TOWNS.map((t) => [t.id, t]));

// ---- water ----
// The river: from the waterfall in the north-west hills east, then south, then east past our town to the sea.
// 9 Dec ("drawn with a ruler: make it natural"): a winding line (RIVER_PATH, built below the hills) of points every
// 6 m, each with its half width and the kind of bank on each side. Straight only along our town's north edge.
export const RIVER_W = 28;   // its width where it passes our town (and at the waterfall)
const RZ = 343;   // our town's stretch (edges.js builds it: EDGE + 3)
export const SEA_X = 3040;   // the sea starts here (a beach in front of it)
export const WATERFALL = { x: -3300, z: 2300, h: 14 };
export const LAKES = [
  { x: -2550, z: -200, w: 400, d: 300 },
  { x: 600, z: -2300, w: 500, d: 300 },
  { x: -225 + 200, z: 1125 + 190, w: 110, d: 70, town: "C" },   // Ashford's park pond (19 Nov)
  { x: -1800 - 232, z: -375 + 280, w: 150, d: 56, town: "F" },   // Millbrook's millpond
  { x: -2063 + 243, z: 1163 + 268, w: 104, d: 52, town: "B" },   // Norbury's boating lake
  { x: -3750 + 22, z: 1500 + 6, w: 36, d: 18, town: "A" },   // Fernley's duck pond
];
// 9 Dec: lakes are not ovals. lakeR(l, a): how far the shore is at angle a, as a share of the oval (0.62-1: it only
// ever pulls in, so nothing placed clear of the oval ends up in the water); bays and points from a few waves per lake.
export function lakeR(l, a) {
  const p = l.x * 0.013 + l.z * 0.007;
  const w = 0.5 * Math.sin(2 * a + p) + 0.3 * Math.sin(3 * a + p * 2.3 + 1) + 0.2 * Math.sin(5 * a + p * 3.7 + 2) + 0.12 * Math.sin(8 * a + p * 5.1);
  return 1 - 0.38 * (0.5 + 0.5 * w / 1.12);
}
// inside lake l, the shore moved out by pad metres
export function inLake(l, x, z, pad = 0) {
  const rx = l.w / 2, rz = l.d / 2, u = (x - l.x) / rx, v = (z - l.z) / rz, r = Math.hypot(u, v);
  if (r > 1 + pad / Math.min(rx, rz)) return false;
  const a = Math.atan2(v, u), e = lakeR(l, a), ux = Math.cos(a) * rx, uz = Math.sin(a) * rz;
  return r * Math.hypot(ux, uz) < e * Math.hypot(ux, uz) + pad;
}
// The lighthouse stands on a cape poking out into the sea.
export const CAPE = { x0: SEA_X - 10, z0: 1960, x1: 3210, z1: 2040 };
export const LIGHTHOUSE = { x: 3175, z: 2000 };
// 22 Nov: the shore's seaward edge (x for a given z) and the cape's half-widths north and south of its middle line,
// wandering a few metres so they don't look ruled. Smooth sums of sines: the same everywhere, cheap to ask.
export const coastX = (z) => SEA_X + 5 + 3.2 * Math.sin(z / 37) + 2.2 * Math.sin(z / 13 + 1.7) + 1.2 * Math.sin(z / 5.3 + 0.4);
export function capeHW(x) {
  const tipX = CAPE.x1 + 8, k = x > tipX - 34 ? Math.sqrt(Math.max(0, 1 - ((x - (tipX - 34)) / 34) ** 2)) : 1;
  return { n: (34 + 4 * Math.sin(x / 11) + 2.5 * Math.sin(x / 4.1 + 2)) * k, s: (34 + 4 * Math.sin(x / 9 + 1) + 2.5 * Math.sin(x / 3.7)) * k };
}
const MISSION_HILLS_OFF = typeof location !== "undefined" && location.pathname.startsWith("/mission");
// Mountains along the south edge and hills in the north-west (behind the waterfall).
export const RANGES = [
  { x0: BOUNDS.x0, z0: BOUNDS.z0, x1: SEA_X, z1: -2750, open: "n" },   // foot on its north side
  { x0: BOUNDS.x0, z0: 2050, x1: -3300, z1: BOUNDS.z1, open: "es" },   // foot on its east and south sides
];
// 22 Nov: the world's edges: mountains along the south (above) and now the west, deep forest along the north
// (stream.js), the sea to the east. And twelve round grassy hills in the open land between the towns (too steep to
// climb; found clear of roads, water, towns, farms, places and safe zones). hill: round, h: how high.
RANGES.push({ x0: BOUNDS.x0, z0: -2750, x1: BOUNDS.x0 + 170, z1: 2050, open: "e" });
// 4 Dec: the story's regions, sealed by mountains (mission mode only; survival keeps the open map). Chapter 1 (the
// City, Farm Village, Mill Town, Mining Town) is everything west of a ridge running the whole height of the map,
// from the south mountains to the north edge: the roads east (to Market Town, Hometown, the Suburb) run into it.
// Nothing to blow or mend: you leave by helicopter. A second ridge, south of Farm Village, from the west mountains
// to where the river turns: the only way to the village is the west road's bridge (the rockslide).
export const MISSION_MAP = typeof location !== "undefined" && location.pathname.startsWith("/mission");
export const CH1_RIDGE = { x0: -1420, z0: -2760, x1: -1250, z1: BOUNDS.z1, open: "ew", h: 62 };
export const CH1_SOUTH = { x0: BOUNDS.x0 + 160, z0: 250, x1: -2600, z1: 430, open: "ns", h: 48 };
if (MISSION_MAP) RANGES.push(CH1_RIDGE, CH1_SOUTH);
for (const [cx, cz, w, d] of [[1497, -645, 160, 122], [-2200, -2055, 200, 219], [-1905, 2126, 241, 210], [-1185, 2114, 212, 167], [-1595, -1396, 179, 216], [435, -2003, 256, 151],
  [-1267, 548, 183, 152], [-1236, -1290, 186, 179], [1134, 1788, 258, 126], [-2288, -2528, 161, 138], [1550, 64, 269, 164], [-3521, 825, 217, 181]])
  if (!(MISSION_HILLS_OFF && cx + w / 2 > -1440 && cx - w / 2 < -1230)) RANGES.push({ x0: cx - w / 2, z0: cz - d / 2, x1: cx + w / 2, z1: cz + d / 2, open: "", hill: true, h: 26 + (Math.abs(cx * 7 + cz) % 18) });   // 4 Dec: not inside the chapter 1 ridge

// 10 Dec ("mountains must look like mountains, with bends and curves"; "the map must show them where they are"):
// a range's foot winds in and out along each open side. One rule for the 3D mountains (wild.js), their walls and the
// maps (mapart.js, minimap.js), so the map and the world agree. A ridge open on two opposite sides winds less, so it
// never gets thin enough to pass.
export function footWind(r, side, t) {
  if (r.hill || r.straight) return 0;
  const deep = side === "n" || side === "s" ? r.z1 - r.z0 : r.x1 - r.x0, both = r.open === "ew" || r.open === "ns";
  const amp = Math.min(deep * (both ? 0.28 : 0.45), 120), k = (r.x0 * 0.013 + r.z0 * 0.007) % 6.28 + side.charCodeAt(0);
  return amp * Math.max(0, Math.min(1, 0.42 + 0.3 * Math.sin(t / 173 + k) + 0.2 * Math.sin(t / 71 + k * 2.1) + 0.12 * Math.sin(t / 29 + k * 3.7)));
}
// How far (x, z) is in from the range's winding foot (below 0: outside it).
export function rangeInto(r, x, z) {
  let d = Infinity;
  for (const s of r.open) d = Math.min(d, s === "n" ? r.z1 - z - footWind(r, "n", x) : s === "s" ? z - r.z0 - footWind(r, "s", x) : s === "e" ? r.x1 - x - footWind(r, "e", z) : x - r.x0 - footWind(r, "w", z));
  return d;
}
// The range's outline as a polygon [[x, z], ...]: its rectangle with each open side walked in to the foot.
export function rangeOutline(r, step = 15) {
  if (r._poly) return r._poly;
  const P = [], walk = (x, z, nx, nz, side) => { if (!r.open.includes(side)) { P.push([x, z]); return; } let t = 0; while (t < 400 && rangeInto(r, x + nx * t, z + nz * t) < 0 && x + nx * t >= r.x0 - 1 && x + nx * t <= r.x1 + 1 && z + nz * t >= r.z0 - 1 && z + nz * t <= r.z1 + 1) t += 2; P.push([x + nx * t, z + nz * t]); };
  for (let x = r.x0; x < r.x1; x += step) walk(x, r.z0, 0, 1, "s");
  for (let z = r.z0; z < r.z1; z += step) walk(r.x1, z, -1, 0, "e");
  for (let x = r.x1; x > r.x0; x -= step) walk(x, r.z1, 0, -1, "n");
  for (let z = r.z1; z > r.z0; z -= step) walk(r.x0, z, 1, 0, "w");
  return (r._poly = P);
}
// 10 Dec ("I went to the edge of Hometown and there is a mountain, not on the map"): the ridge south of Hometown
// (edges.js builds it, with its pass at x -160), for the maps only.
export const MAP_RIDGES = [{ x0: -1200, z0: -416, x1: 1300, z1: -343, open: "ns", straight: true, pass: -160, h: 40 }];

// ---- the river's course (9 Dec) ----
// RIVER_PATH: [{ x, z, hw: half width, ux, uz: the way it flows, nx, nz: to its left bank, s: metres from the
// waterfall, bank: [left, right] kinds ("sand" bar on the inside of a bend, "rock" on the outside, "mud", "reeds",
// "grass"), bw: [left, right] bank widths }]. riverNear(x, z): the nearest point and how far its centre line is.
export const RIVER_PATH = [];
export const RIVER_MOUTH = { x: SEA_X, z: RZ + RIVER_W / 2 };
{
  const CZ = RZ + RIVER_W / 2, ctl = [[-3300, 2300], [-3050, 2304], [-2820, 2270], [-2660, 2150], [-2605, 1950], [-2600, 1500], [-2600, 900], [-2600, 560], [-2600, 430], [-2560, CZ + 8], [-2400, CZ], [SEA_X + 40, CZ]];
  // round the corners (Chaikin), keeping the ends
  let p = ctl;
  for (let it = 0; it < 4; it++) { const q = [p[0]]; for (let i = 0; i + 1 < p.length; i++) { const [a, b] = [p[i], p[i + 1]]; q.push([a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25], [a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75]); } q.push(p[p.length - 1]); p = q; }
  // even steps of 6 m
  const base = [p[0]]; let carry = 0;
  for (let i = 0; i + 1 < p.length; i++) { const [ax, az] = p[i], [bx, bz] = p[i + 1], L = Math.hypot(bx - ax, bz - az); let d = 6 - carry; while (d <= L) { base.push([ax + (bx - ax) * d / L, az + (bz - az) * d / L]); d += 6; } carry = L - (d - 6); }
  const n = base.length, sm = (a, b, t) => { const k = Math.max(0, Math.min(1, (t - a) / (b - a))); return k * k * (3 - 2 * k); };
  const wave = (sv, ph) => Math.sin(sv / 300 + 1.3 + ph) * 0.62 + Math.sin(sv / 131 + 0.4 + ph * 2) * 0.28 + Math.sin(sv / 57 + 2 + ph * 3) * 0.1;
  const hills = RANGES.filter((r) => r.hill), clear = (x, z, pad) => toTown(x, z) > pad + 60 && !hills.some((r) => x > r.x0 - pad && x < r.x1 + pad && z > r.z0 - pad && z < r.z1 + pad);
  // how free it is to wander: not at the waterfall, along our town, at the south turn (the chapter 1 ridge meets it) or at the sea
  const free = base.map(([x, z], i) => { const sv = i * 6; return sm(0, 220, sv) * (z > CZ + 60 ? 1 : sm(460, 720, Math.abs(x))) * sm(250, 460, Math.hypot(x + 2600, z - CZ)) * (1 - sm(SEA_X - 300, SEA_X - 100, x)); });
  const off = base.map(([x, z], i) => {
    if (!free[i]) return 0;
    const a = i ? base[i - 1] : base[0], b = base[Math.min(n - 1, i + 1)], L = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1, nx = -(b[1] - a[1]) / L, nz = (b[0] - a[0]) / L;
    let o = 115 * free[i] * wave(i * 6, 0);
    for (let k = 0; k < 4 && !clear(x + nx * o, z + nz * o, 40); k++) o *= 0.5;   // keep off towns and hills
    return o;
  });
  const offS = off.map((_, i) => { let t = 0, c = 0; for (let j = Math.max(0, i - 8); j <= Math.min(n - 1, i + 8); j++) { t += off[j]; c++; } return t / c; });   // smooth out any kink
  const pts = base.map(([x, z], i) => { const a = i ? base[i - 1] : base[0], b = base[Math.min(n - 1, i + 1)], L = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1; return [x - (b[1] - a[1]) / L * offS[i], z + (b[0] - a[0]) / L * offS[i]]; });
  const H = (a, b) => { let h = Math.imul(Math.round(a) ^ 0x51ed27, 2654435761) ^ Math.imul(Math.round(b) + 77, 40503); h ^= h >>> 15; return ((h >>> 0) % 10000) / 10000; };
  const KINDS = ["mud", "reeds", "grass", "mud", "reeds", "grass", "rock"];
  for (let i = 0; i < n; i++) {
    const [x, z] = pts[i], a = pts[Math.max(0, i - 1)], b = pts[Math.min(n - 1, i + 1)], L = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1, ux = (b[0] - a[0]) / L, uz = (b[1] - a[1]) / L;
    const sv = i * 6, f = free[i];
    // bend: + to the left. Wider at the bends and here and there.
    const a2 = pts[Math.max(0, i - 8)], b2 = pts[Math.min(n - 1, i + 8)], l1 = Math.hypot(x - a2[0], z - a2[1]) || 1, l2 = Math.hypot(b2[0] - x, b2[1] - z) || 1, cv = (((x - a2[0]) * (b2[1] - z) - (z - a2[1]) * (b2[0] - x)) / (l1 * l2)) * 4;   // 4x the sine of the turn over 96 m
    const hw = 14 * (1 + f * (0.26 * Math.sin(sv / 410 + 0.7) + 0.1 * Math.sin(sv / 97) + Math.min(0.35, Math.abs(cv) * 0.25)));
    const seg = (side) => KINDS[Math.floor(H(Math.floor(sv / 140) * 7 + side, side * 31) * KINDS.length)];
    const bank = [seg(0), seg(1)], bw = [2 + H(sv, 3) * 3, 2 + H(sv, 9) * 3];
    if (f > 0.3 && Math.abs(cv) > 0.6) { const inner = cv > 0 ? 0 : 1; bank[inner] = "sand"; bw[inner] = 5 + Math.min(14, Math.abs(cv) * 5); bank[1 - inner] = "rock"; }
    if (f < 0.05 && Math.abs(x) < 700) { bank[0] = bank[1] = "mud"; bw[0] = bw[1] = 3.6; }   // our town's stretch (edges.js adds its reeds)
    RIVER_PATH.push({ x, z, hw, ux, uz, nx: -uz, nz: ux, s: sv, bank, bw });
  }
}
// The nearest point of the river (a grid of 100 m squares) and the distance to its centre line.
const RG = new Map(), rgk = (i, j) => i * 100000 + j;
RIVER_PATH.forEach((p, i) => { const k = rgk(Math.floor(p.x / 100), Math.floor(p.z / 100)); (RG.get(k) || RG.set(k, []).get(k)).push(i); });
export function riverNear(x, z) {
  const ci = Math.floor(x / 100), cj = Math.floor(z / 100); let best = null, bd = Infinity;
  for (let i = ci - 1; i <= ci + 1; i++) for (let j = cj - 1; j <= cj + 1; j++) for (const k of RG.get(rgk(i, j)) || []) { const p = RIVER_PATH[k], d = (p.x - x) ** 2 + (p.z - z) ** 2; if (d < bd) { bd = d; best = p; } }
  if (!best) return { p: null, d: Infinity, edge: Infinity };
  const d = Math.abs((x - best.x) * best.nx + (z - best.z) * best.nz), along = Math.abs((x - best.x) * best.ux + (z - best.z) * best.uz);
  const dd = along > 6 ? Math.sqrt(bd) : d;   // past the ends
  return { p: best, d: dd, edge: dd - best.hw };   // edge < 0: in the water
}
export const inRiver = (x, z, pad = 0) => riverNear(x, z).edge < pad;

// ---- roads ----
// Each town's way in: the ends of its main cross streets. Ours are fixed: the bridge north, the pass south,
// the forest track west, the quarantine gate east.
function exitOf(id, toward) {
  const t = T[id], o = T[toward], dx = o.x - t.x, dz = o.z - t.z;
  if (id === "main") {
    if (Math.abs(dx) > Math.abs(dz)) return dx > 0 ? [MAIN_EDGE + 10, 0] : [-MAIN_EDGE - 10, 0];
    return dz > 0 ? [45, RZ + RIVER_W + 9] : [-160, -MAIN_EDGE - 10];
  }
  if (Math.abs(dx) > Math.abs(dz)) return [t.x + Math.sign(dx) * TOWN_HALF, t.z];
  return [t.x, t.z + Math.sign(dz) * TOWN_HALF];
}
const LINKS = [["A", "B"], ["A", "E"], ["B", "C"], ["B", "F"], ["B", "E"], ["C", "main"], ["C", "F"], ["C", "D"], ["main", "F"],
  ["main", "G"], ["main", "D"], ["main", "H"], ["D", "H"], ["F", "E"], ["F", "G"], ["G", "H"]];

// Where a road meets the river it turns to cross straight over (a bridge 90 m long, square to the water).
export const BRIDGES = [];   // { x, z, axis: the way the deck runs, len }
// 9 Dec: the river winds now: the road turns to cross square to the water where it meets it.
// A bridge: { x, z, dx, dz: the way the deck runs, len, axis (the nearer of "x"/"z"), river: { main: by our town } }.
function crossRiver(ax, az, bx, bz) {
  const P = RIVER_PATH;
  for (let i = 0; i + 1 < P.length; i++) {
    const p = P[i], q = P[i + 1];
    if (Math.max(p.x, q.x) < Math.min(ax, bx) - 1 || Math.min(p.x, q.x) > Math.max(ax, bx) + 1 || Math.max(p.z, q.z) < Math.min(az, bz) - 1 || Math.min(p.z, q.z) > Math.max(az, bz) + 1) continue;
    const d1x = bx - ax, d1z = bz - az, d2x = q.x - p.x, d2z = q.z - p.z, den = d1x * d2z - d1z * d2x;
    if (Math.abs(den) < 1e-9) continue;
    const t = ((p.x - ax) * d2z - (p.z - az) * d2x) / den, u = ((p.x - ax) * d1z - (p.z - az) * d1x) / den;
    if (t > 0 && t < 1 && u >= 0 && u <= 1) return { t, p };
  }
  return null;
}
function routeOver(pts) {
  for (let k = 0; k + 1 < pts.length; k++) {
    const [ax, az] = pts[k], [bx, bz] = pts[k + 1], c = crossRiver(ax, az, bx, bz);
    if (!c) continue;
    const p = c.p, x = ax + (bx - ax) * c.t, z = az + (bz - az) * c.t, s = Math.sign((bx - ax) * p.nx + (bz - az) * p.nz) || 1, half = p.hw + 22;
    pts.splice(k + 1, 0, [x - p.nx * s * half, z - p.nz * s * half], [x + p.nx * s * half, z + p.nz * s * half]);
    BRIDGES.push({ x, z, dx: p.nx, dz: p.nz, len: p.hw * 2 + 10, axis: Math.abs(p.nx) > Math.abs(p.nz) ? "x" : "z", river: { main: Math.abs(x) < 700 && Math.abs(z - RIVER_MOUTH.z) < 30 } });
    k += 2;
  }
  return pts;
}
// Country roads between the towns, as straight pieces: { x0, z0, x1, z1, kind }.
// kind: "asphalt" (old and cracked: the roads out of our town to the near towns), "gravel", or "dirt" (a track
// with grass up the middle, muddy in places).
const KIND = { "C-main": "asphalt", "main-D": "asphalt", "main-H": "asphalt", "main-F": "asphalt", "main-G": "gravel", "B-C": "gravel", "C-D": "gravel",
  "D-H": "gravel", "F-G": "gravel", "B-F": "gravel", "G-H": "dirt", "A-B": "dirt", "A-E": "dirt", "B-E": "dirt", "C-F": "dirt", "F-E": "dirt" };
export const SEGS = [];
for (const [a, b] of LINKS) {
  const pts = routeOver([exitOf(a, b), exitOf(b, a)]), kind = KIND[a + "-" + b] || "gravel";
  for (let k = 0; k + 1 < pts.length; k++) SEGS.push({ x0: pts[k][0], z0: pts[k][1], x1: pts[k + 1][0], z1: pts[k + 1][1], kind, link: a + "-" + b });   // link: which towns it joins (story.js blocks some)
}
SEGS.push({ x0: T.D.x + TOWN_HALF, z0: T.D.z, x1: SEA_X - 60, z1: LIGHTHOUSE.z, kind: "gravel" },   // the coast road to the lighthouse,
  { x0: SEA_X - 60, z0: LIGHTHOUSE.z, x1: LIGHTHOUSE.x - 12, z1: LIGHTHOUSE.z, kind: "gravel" });   // then out along the cape
// Our town's roads run to ±360; short pieces join them to its four ways out.
SEGS.push({ x0: 45, z0: TOWN_HALF, x1: 45, z1: RZ + RIVER_W + 9, kind: "asphalt" }, { x0: -160, z0: -TOWN_HALF, x1: -160, z1: -MAIN_EDGE - 10, kind: "asphalt" },
  { x0: -TOWN_HALF, z0: 0, x1: -MAIN_EDGE - 10, z1: 0, kind: "asphalt" }, { x0: TOWN_HALF, z0: 0, x1: MAIN_EDGE + 10, z1: 0, kind: "asphalt" });
// ---- shortcuts (19 Nov): dirt and gravel tracks joining one country road to another across the land between, so
// you can cut across instead of always going round by a town. Picked from points along each road to the nearest
// point on another road: 250-900 m long, clear of towns, lakes and mountains, not too close to another shortcut.
{
  const roads = LINKS.map(([a, b]) => { const p = [exitOf(a, b), exitOf(b, a)]; return { a: p[0], b: p[1], id: a + b }; });
  const at = (r, t) => [r.a[0] + (r.b[0] - r.a[0]) * t, r.a[1] + (r.b[1] - r.a[1]) * t];
  const nearOn = (r, x, z) => { const dx = r.b[0] - r.a[0], dz = r.b[1] - r.a[1], L2 = dx * dx + dz * dz; const t = Math.max(0.12, Math.min(0.88, ((x - r.a[0]) * dx + (z - r.a[1]) * dz) / L2)); return [at(r, t), t]; };
  const blocked = (x, z) => Object.values(T).some((t) => Math.abs(x - t.x) < TOWN_HALF + 60 && Math.abs(z - t.z) < TOWN_HALF + 60)
    || LAKES.some((l) => Math.abs(x - l.x) < l.w / 2 + 25 && Math.abs(z - l.z) < l.d / 2 + 25)
    || RANGES.some((r) => x > r.x0 - 40 && x < r.x1 + 40 && z > r.z0 - 40 && z < r.z1 + 40) || x > SEA_X - 80;
  const cands = [];
  for (const r of roads) for (const t of [0.3, 0.5, 0.7]) {
    const [x, z] = at(r, t);
    for (const o of roads) {
      if (o === r || o.id[0] === r.id[0] && o.id[1] === r.id[1]) continue;
      const [[qx, qz]] = nearOn(o, x, z), L = Math.hypot(qx - x, qz - z);
      if (L < 250 || L > 900) continue;
      const nearRiver = (px, pz) => inRiver(px, pz, 70);
      if (nearRiver(x, z) || nearRiver(qx, qz)) continue;   // the bridge needs room on both banks
      let ok = true;
      for (let k = 0.05; k < 0.96 && ok; k += 0.05) if (blocked(x + (qx - x) * k, z + (qz - z) * k)) ok = false;
      if (ok) cands.push({ x0: x, z0: z, x1: qx, z1: qz, L });
    }
  }
  cands.sort((p, q) => Math.abs(p.L - 560) - Math.abs(q.L - 560));   // long enough to be worth it, not a trek
  const picked = [];
  for (const c of cands) {
    if (picked.length >= 9) break;
    const mx = (c.x0 + c.x1) / 2, mz = (c.z0 + c.z1) / 2;
    if (picked.some((p) => Math.hypot((p.x0 + p.x1) / 2 - mx, (p.z0 + p.z1) / 2 - mz) < 550 || Math.hypot(p.x0 - c.x0, p.z0 - c.z0) < 300)) continue;
    picked.push(c);
  }
  picked.forEach((c, i) => {
    const pts = routeOver([[c.x0, c.z0], [c.x1, c.z1]]), kind = i % 3 === 0 ? "gravel" : "dirt";
    for (let k = 0; k + 1 < pts.length; k++) SEGS.push({ x0: pts[k][0], z0: pts[k][1], x1: pts[k + 1][0], z1: pts[k + 1][1], kind, shortcut: true, sc: "sc" + i });
  });
}
// 10 Dec ("remove those roads that go to the mountain"): in mission mode the chapter ridges cut across country roads.
// A road that would run into one is left out whole (each town-to-town road, each shortcut), and its bridges with it.
if (MISSION_MAP) {
  const inR = (x, z, r) => x > r.x0 - 6 && x < r.x1 + 6 && z > r.z0 - 6 && z < r.z1 + 6;
  const crosses = (s) => [CH1_RIDGE, CH1_SOUTH].some((r) => { for (let t = 0; t <= 1; t += 0.02) if (inR(s.x0 + (s.x1 - s.x0) * t, s.z0 + (s.z1 - s.z0) * t, r)) return true; return false; });
  const keyOf = (s) => s.link || s.sc || s, dead = new Set(SEGS.filter(crosses).map(keyOf)), kept = SEGS.filter((s) => !dead.has(keyOf(s)));
  SEGS.length = 0; SEGS.push(...kept);
  const onRoad = (b) => SEGS.some((s) => { const dx = s.x1 - s.x0, dz = s.z1 - s.z0, L = dx * dx + dz * dz || 1, t = Math.max(0, Math.min(1, ((b.x - s.x0) * dx + (b.z - s.z0) * dz) / L)); return Math.hypot(s.x0 + dx * t - b.x, s.z0 + dz * t - b.z) < 20; });
  const br = BRIDGES.filter((b) => b.town || onRoad(b)); BRIDGES.length = 0; BRIDGES.push(...br);
}
// Our bridge north, on the town's own road at x = 45.
BRIDGES.push({ x: 45, z: RZ + RIVER_W / 2, dx: 0, dz: 1, len: RIVER_W + 8, axis: "z", river: { main: true }, town: true });

// ---- Greyhaven (town H, 18 Nov): a fishing harbour. One asphalt road in from the west, a crooked cobbled road
// down from the north, narrow cobbled lanes between the houses, a market square, the quay along the water and
// wooden piers out into the sea. Plan in metres from the town centre; harbour.js builds it.
const HX = T.H.x, HZ = T.H.z;
export const HARBOUR = {
  x: HX, z: HZ,
  quayX: HX + 330,                       // the quay road runs north-south here
  edgeX: SEA_X + 6,                      // the stone quay ends over the water here
  z0: HZ - 270, z1: HZ + 270,            // how far the waterfront runs
  square: { x0: HX + 150, z0: HZ - 26, x1: HX + 235, z1: HZ + 26 },   // the market square
  piers: [{ z: HZ - 190, len: 70 }, { z: HZ - 60, len: 95 }, { z: HZ + 70, len: 80 }, { z: HZ + 200, len: 55 }],
  spawn: { x: HX + 192, z: HZ + 6 },     // where you start when you pick this region
};
// 22 Nov: a small island out in the sea east of Greyhaven (island.js), reached by motor boat. A jetty on its west side;
// one boat waits at the end of Greyhaven's middle pier, one at the island's jetty. DOCKS: where you step off a boat.
// 22 Nov: a safe zone (an army camp) just outside every town, its gate facing the town (safezones.js builds them).
// Found clear of roads, water, farms and places (stadium.js inSafe covers them with the stadium; mp.mjs too).
export const TOWN_SAFES = [["A", -3774, 1880], ["B", -2087, 1543], ["C", -249, 1505], ["D", 1964, 1505], ["E", -3991, -1286], ["F", -1968, 6], ["G", -841, -1999], ["H", 2599, -983]]
  .map(([town, x0, z0]) => ({ town, x0, z0, x1: x0 + 56, z1: z0 + 40 }));
export const ISLAND = { x: 3480, z: -600, rx: 62, rz: 46 };
export const JETTY = { x0: ISLAND.x - ISLAND.rx - 24, x1: ISLAND.x - ISLAND.rx + 6, z: ISLAND.z };
export const DOCKS = [{ x: HARBOUR.edgeX + HARBOUR.piers[1].len - 1.2, z: HARBOUR.piers[1].z }, { x: JETTY.x0 + 1.2, z: JETTY.z }];
// Open water a boat may float on: past the shallows, clear of the cape, the piers, the island and its jetty.
export function seaOK(x, z) {
  if (x < SEA_X + 14 || x > BOUNDS.x1 + 600 || z < BOUNDS.z0 + 20 || z > BOUNDS.z1 - 20) return false;
  if (x < CAPE.x1 + 16 && z > CAPE.z0 - 16 && z < CAPE.z1 + 16) return false;
  for (const p of HARBOUR.piers) if (x < HARBOUR.edgeX + p.len + 1 && Math.abs(z - p.z) < 3.2) return false;
  if (((x - ISLAND.x) / (ISLAND.rx + 5)) ** 2 + ((z - ISLAND.z) / (ISLAND.rz + 5)) ** 2 < 1) return false;
  return !(x > JETTY.x0 - 1 && x < ISLAND.x && Math.abs(z - JETTY.z) < 3.2);
}
const H_LINES = [
  ["asphalt", [-360, 0], [150, 0]],                                     // Harbour Road, in from the west
  ["cobble", [0, 360], [30, 250], [60, 160], [100, 70], [150, 30]],      // down from the north, winding
  ["cobble", [330, -265], [330, 265]],                                  // the quay road
  ["cobble", [235, 0], [330, 0]],                                       // square to the quay
  ["lane", [-140, 150], [-20, 135], [60, 160], [175, 172], [250, 150], [330, 158]],
  ["lane", [-140, -150], [-10, -118], [95, -140], [175, -165], [250, -140], [330, -150]],
  ["lane", [-140, 150], [-150, 40], [-140, 0], [-150, -60], [-140, -150]],
  ["lane", [235, 30], [262, 85], [330, 92]],
  ["lane", [235, -30], [268, -78], [330, -84]],
  ["lane", [30, 250], [120, 262], [210, 240], [330, 232]],
  ["lane", [-10, -118], [20, -205], [120, -250], [210, -232], [330, -238]],
  ["lane", [60, 160], [95, 100], [150, 40]],
  ["lane", [95, -140], [120, -70], [150, -30]],
  ["lane", [-20, 135], [-60, 60], [-80, 0]],
  ["lane", [-80, 0], [-50, -70], [-10, -118]],
  // 19 Nov: more lanes into the empty corners, so the whole town is packed.
  ["lane", [-340, 90], [-250, 110], [-150, 40]],
  ["lane", [-340, -90], [-240, -110], [-150, -60]],
  ["lane", [-250, 110], [-262, 235], [-140, 298], [30, 250]],
  ["lane", [-240, -110], [-252, -238], [-120, -300], [20, -205]],
  ["lane", [120, 262], [150, 330], [330, 318]],
  ["lane", [120, -250], [160, -322], [330, -310]],
  ["lane", [175, 172], [205, 105], [235, 30]],
  ["lane", [175, -165], [205, -98], [235, -30]],
  ["lane", [-60, 60], [-50, -70]],
  ["lane", [-262, 235], [-330, 300]],
  ["lane", [-252, -238], [-330, -300]],
  ["lane", [-140, 298], [-120, 345], [60, 340], [150, 330]],
  ["lane", [-120, -300], [-100, -345], [60, -340], [160, -322]],
];

// ---- Ashford (town C, 19 Nov): a market town. Main Street (asphalt) east-west through the middle, the road from
// the south up to it, a paved square north of the crossing with the church and graveyard behind it, a park with
// a pond in the north-east, the school and its playing field in the south-west, the hospital in the south-east,
// shops all along Main Street, and narrow lanes of houses everywhere else (blocks about 70 m). towns.js builds it
// (only when you come near). Plan in metres from the town centre.
const CX = T.C.x, CZ = T.C.z;
export const ASHFORD = {
  x: CX, z: CZ,
  square: { x0: CX - 50, z0: CZ + 7, x1: CX + 50, z1: CZ + 66 },
  church: { x0: CX - 30, z0: CZ + 74, x1: CX + 92, z1: CZ + 138 },     // church and graveyard
  park: { x0: CX + 100, z0: CZ + 90, x1: CX + 300, z1: CZ + 290 },
  school: { x0: CX - 300, z0: CZ - 250, x1: CX - 158, z1: CZ - 98 },
  hospital: { x0: CX + 128, z0: CZ - 176, x1: CX + 262, z1: CZ - 74 },
  spawn: { x: CX + 10, z: CZ + 30 },
};
const C_LINES = [
  ["asphalt", [-360, 0], [360, 0]],              // Main Street
  ["asphalt", [0, -360], [0, -4]],               // the road from the south
  ["lane", [-345, -60], [345, -60]],
  ["lane", [-150, -130], [120, -130]], ["lane", [270, -130], [345, -130]],
  ["lane", [-150, -200], [345, -200]],
  ["lane", [-345, -270], [345, -270]],
  ["lane", [-345, -335], [345, -335]],
  ["lane", [-345, 60], [-56, 60]], ["lane", [56, 60], [345, 60]],
  ["lane", [-345, 150], [95, 150]],
  ["lane", [-345, 220], [95, 220]],
  ["lane", [-345, 290], [95, 290]],
  ["lane", [-345, 330], [345, 330]],
  ["lane", [-320, -345], [-320, 345]],
  ["lane", [-240, -92], [-240, 345]],
  ["lane", [-150, -345], [-150, 345]],
  ["lane", [-75, -345], [-75, 345]],
  ["lane", [75, -345], [75, 60]],
  ["lane", [150, -345], [150, -182]], ["lane", [150, -68], [150, 84]],
  ["lane", [230, -345], [230, -182]], ["lane", [230, -68], [230, 84]],
  ["lane", [320, -345], [320, 345]],
  ["cobble", [0, 66], [0, 72]],                  // the square up to the church gate
];
// The other towns' street grids (empty sites): a cross through the middle and two more each way.
export const STREETS = [];
for (const [kind, ...pts] of C_LINES)
  for (let k = 0; k + 1 < pts.length; k++) STREETS.push({ x0: CX + pts[k][0], z0: CZ + pts[k][1], x1: CX + pts[k + 1][0], z1: CZ + pts[k + 1][1], kind, town: "C" });
for (const [kind, ...pts] of H_LINES)
  for (let k = 0; k + 1 < pts.length; k++) STREETS.push({ x0: HX + pts[k][0], z0: HZ + pts[k][1], x1: HX + pts[k + 1][0], z1: HZ + pts[k + 1][1], kind, town: "H" });

// ---- Millbrook (town F, 19 Nov): a mill town. A cobbled High Street east-west, Mill Road north-south, and
// narrow terraced streets every 34 m (two rows of houses back to back, yards and an alley between). The mill and
// its chimney with the millpond behind it in the north-west, the railway goods yard and station in the north-east
// with a container and scrap depot behind, the market place by the crossing, the rec ground and the chapel in the
// south-east, allotments and the gasworks in the south-west, a works estate in the south. towns.js builds it.
const FX = T.F.x, FZ = T.F.z;
const fz = (x0, z0, x1, z1) => ({ x0: FX + x0, z0: FZ + z0, x1: FX + x1, z1: FZ + z1 });
export const MILLBROOK = {
  x: FX, z: FZ,
  mill: fz(-345, 40, -118, 210), pond: fz(-345, 218, -118, 348),
  yard: fz(10, 150, 345, 262), depot: fz(10, 272, 345, 348),
  market: fz(-96, -66, -12, -8), rec: fz(140, -205, 345, -40), chapel: fz(150, -345, 335, -238),
  allot: fz(-345, -338, -165, -208), gas: fz(-155, -338, -12, -220), works: fz(10, -345, 135, -250),
  school: fz(250, 40, 345, 140),
  spawn: { x: FX - 54, z: FZ - 37 },   // the market place
};
{
  const zs = Object.entries(MILLBROOK).filter(([k, v]) => v && v.x1 !== undefined).map(([, v]) => ({ x0: v.x0 - FX, z0: v.z0 - FZ, x1: v.x1 - FX, z1: v.z1 - FZ }));
  const line = (kind, a, b) => STREETS.push({ x0: FX + a[0], z0: FZ + a[1], x1: FX + b[0], z1: FZ + b[1], kind, town: "F" });
  line("cobble", [-360, 0], [360, 0]);   // High Street
  line("asphalt", [0, -360], [0, -4]); line("asphalt", [0, 4], [0, 360]);   // Mill Road
  // A street at `at` along x (or z), cut where it would cross a zone; pieces under 25 m are dropped.
  const cut = (along, at, lo, hi) => {
    let parts = [[lo, hi]];
    for (const r of zs) {
      const [a0, a1, b0, b1] = along === "x" ? [r.z0, r.z1, r.x0, r.x1] : [r.x0, r.x1, r.z0, r.z1];
      if (at < a0 - 7 || at > a1 + 7) continue;
      parts = parts.flatMap(([p, q]) => [[p, Math.min(q, b0 - 7)], [Math.max(p, b1 + 7), q]]).filter(([p, q]) => q - p >= 25);
    }
    for (const [p, q] of parts) along === "x" ? line("lane", [p, at], [q, at]) : line("lane", [at, p], [at, q]);
  };
  for (let k = 1; k <= 10; k++) for (const s of [-1, 1]) cut("x", s * k * 34, -346, 346);
  for (const x of [-235, -120, 120, 235]) { cut("z", x, -346, -4); cut("z", x, 4, 346); }
}

// ---- Kingsbridge (town D, 19 Nov): an old walled city. A square city wall (300 m, towers, four gates) with a
// ring road round it; inside, cobbled streets in a cross lined with shops, narrow lanes of timber-framed houses,
// the castle (north-west), the cathedral and its close (north-east), the market place (south-west). Outside, town
// streets of houses with gardens, the college (north-east), the castle gardens (north-west), the cemetery
// (south-east), the theatre quarter (south-west). towns.js builds it.
const DX = T.D.x, DZ = T.D.z;
const dz = (x0, z0, x1, z1) => ({ x0: DX + x0, z0: DZ + z0, x1: DX + x1, z1: DZ + z1 });
export const KINGSBRIDGE = {
  x: DX, z: DZ, wall: 150, gates: [[-150, 0], [150, 0], [0, -150], [0, 150]],
  castle: dz(-146, 56, -40, 146), close: dz(16, 44, 146, 146), market: dz(-62, -62, -8, -8),
  college: dz(180, 180, 346, 346), gardens: dz(-346, 180, -180, 346), cemetery: dz(180, -346, 346, -195), theatre: dz(-346, -346, -180, -195),
  spawn: { x: DX - 35, z: DZ - 35 },   // the market place
};
{
  const K = KINGSBRIDGE, zs = ["castle", "close", "market", "college", "gardens", "cemetery", "theatre"].map((k) => ({ x0: K[k].x0 - DX, z0: K[k].z0 - DZ, x1: K[k].x1 - DX, z1: K[k].z1 - DZ }));
  const line = (kind, a, b) => STREETS.push({ x0: DX + a[0], z0: DZ + a[1], x1: DX + b[0], z1: DZ + b[1], kind, town: "D" });
  const cut = (along, at, lo, hi, kind = "lane") => {
    let parts = [[lo, hi]];
    for (const r of zs) {
      const [a0, a1, b0, b1] = along === "x" ? [r.z0, r.z1, r.x0, r.x1] : [r.x0, r.x1, r.z0, r.z1];
      if (at < a0 - 6 || at > a1 + 6) continue;
      parts = parts.flatMap(([p, q]) => [[p, Math.min(q, b0 - 6)], [Math.max(p, b1 + 6), q]]).filter(([p, q]) => q - p >= 20);
    }
    for (const [p, q] of parts) along === "x" ? line(kind, [p, at], [q, at]) : line(kind, [at, p], [at, q]);
  };
  // The cross: asphalt outside the walls, cobbles inside (through the gates).
  for (const s of [-1, 1]) { line("asphalt", [s * 360, 0], [s * 150, 0]); line("asphalt", [0, s * 360], [0, s * 150]); }
  line("cobble", [-150, 0], [-4, 0]); line("cobble", [4, 0], [150, 0]); line("cobble", [0, -150], [0, -4]); line("cobble", [0, 4], [0, 150]);
  // The ring road round the walls.
  const r = 166;
  line("asphalt", [-r, -r], [r, -r]); line("asphalt", [r, -r], [r, r]); line("asphalt", [r, r], [-r, r]); line("asphalt", [-r, r], [-r, -r]);
  // Inside: narrow lanes every 35 m.
  for (const z of [-140, -105, -70, -35, 35, 70, 105, 140]) cut("x", z, -146, 146);
  for (const x of [-75, 75]) cut("z", x, -146, 146);
  // Outside: streets every 40 m beyond the ring road.
  for (const s of [-1, 1]) for (const z of [205, 245, 285, 325]) cut("x", s * z, -346, 346);
  for (const s of [-1, 1]) for (const x of [210, 275, 340]) cut("z", s * x, -346, 346);
  for (const s of [-1, 1]) for (const z of [-125, -85, -45, 45, 85, 125]) cut("x", z, s > 0 ? 172 : -346, s > 0 ? 346 : -172);   // east and west of the walls
}

// ---- Norbury (town B, 19 Nov): a modern city centre. A grid of avenues every 65 m; downtown (inside ±130) office
// towers, the city square, the shopping centre, a multi-storey car park, the bus station. Outside: the hospital
// (south-east), the university (north-west), the city park and boating lake (north-east), the football ground
// (south-west), blocks of flats and streets of houses. towns.js builds it.
const BX = T.B.x, BZ = T.B.z;
const bz = (x0, z0, x1, z1) => ({ x0: BX + x0, z0: BZ + z0, x1: BX + x1, z1: BZ + z1 });
export const NORBURY = {
  x: BX, z: BZ, core: 130,
  square: bz(-60, 6, -6, 60), mall: bz(6, 6, 60, 60), carpark: bz(70, 6, 126, 60), buses: bz(-126, -60, -70, -6),
  hospital: bz(140, -346, 346, -200), uni: bz(-346, 200, -140, 346), park: bz(140, 200, 346, 346), ground: bz(-346, -346, -140, -200),
  spawn: { x: BX - 33, z: BZ + 33 },   // the city square
};
{
  const N = NORBURY, zs = ["square", "mall", "carpark", "buses", "hospital", "uni", "park", "ground"].map((k) => ({ x0: N[k].x0 - BX, z0: N[k].z0 - BZ, x1: N[k].x1 - BX, z1: N[k].z1 - BZ }));
  const line = (kind, a, b) => STREETS.push({ x0: BX + a[0], z0: BZ + a[1], x1: BX + b[0], z1: BZ + b[1], kind, town: "B" });
  const cut = (along, at, lo, hi, kind = "lane") => {
    let parts = [[lo, hi]];
    for (const r of zs) {
      const [a0, a1, b0, b1] = along === "x" ? [r.z0, r.z1, r.x0, r.x1] : [r.x0, r.x1, r.z0, r.z1];
      if (at < a0 - 6 || at > a1 + 6) continue;
      parts = parts.flatMap(([p, q]) => [[p, Math.min(q, b0 - 6)], [Math.max(p, b1 + 6), q]]).filter(([p, q]) => q - p >= 20);
    }
    for (const [p, q] of parts) along === "x" ? line(kind, [p, at], [q, at]) : line(kind, [at, p], [at, q]);
  };
  line("asphalt", [-360, 0], [-4, 0]); line("asphalt", [4, 0], [360, 0]); line("asphalt", [0, -360], [0, -4]); line("asphalt", [0, 4], [0, 360]);
  for (const o of [-65, 65]) { line("asphalt", [-130, o], [130, o]); line("asphalt", [o, -130], [o, 130]); }   // downtown
  for (const o of [-130, 130]) { line("asphalt", [-346, o], [346, o]); line("asphalt", [o, -346], [o, 346]); }   // the inner ring
  for (const s of [-1, 1]) for (const z of [166, 202, 238, 274, 310, 342]) cut("x", s * z, -346, 346);   // north and south
  for (const s of [-1, 1]) for (const z of [-100, -65, -30, 30, 65, 100]) cut("x", z, s > 0 ? 134 : -346, s > 0 ? 346 : -134);   // east and west
  for (const s of [-1, 1]) for (const x of [200, 270, 340]) cut("z", s * x, -346, 346);
}

// ---- Fernley (town A, 19 Nov): a farming village under the hills. The green with its duck pond in the middle,
// lanes of thatched and stone cottages round it; the church and churchyard, two farms, the fields, the orchard,
// the caravan park, the cricket ground, the garden centre. towns.js builds it.
const AX = T.A.x, AZ = T.A.z;
const az = (x0, z0, x1, z1) => ({ x0: AX + x0, z0: AZ + z0, x1: AX + x1, z1: AZ + z1 });
export const FERNLEY = {
  x: AX, z: AZ,
  // 3 Dec ("still too big, make it 20 %, a pattern, no look-alike houses"): a small farming village on one main
  // street (the road from the City). North of it: the green, the post office, the garage and a lane of ten
  // cottages, each different. South of it: the farm shop, the riding stables and Meadow Farm.
  green: az(-26, 9, 26, 35), stables: az(-96, -84, -14, -22), farm: az(14, -112, 134, -22),
  spawn: { x: AX - 10, z: AZ + 24 },   // on the green
};
{
  const line = (kind, a, b) => STREETS.push({ x0: AX + a[0], z0: AZ + a[1], x1: AX + b[0], z1: AZ + b[1], kind, town: "A" });
  line("asphalt", [360, 0], [-74, 0]);                // the main street: the road in from the City runs through the village
  line("asphalt", [0, -360], [0, -6]);                // the road in from the south, meeting it at the green
  line("lane", [-74, 56], [74, 56]);                  // Orchard Row, the cottages' lane
  for (const s of [-1, 1]) line("lane", [s * 60, 6], [s * 60, 52]);   // two lanes up to it, round the green
}

// ---- Blackrock (town E, 19 Nov): a coal-mining town toward the southern mountains. The square in the middle,
// grey stone miners' terraces on every lane; the colliery and its slag heap (south-east), the coal sidings and the
// station (north-west), the steelworks (north-east), the industrial estate (north-west), the quarry (south-west),
// the rugby ground, the allotments. towns.js builds it.
const EX = T.E.x, EZ = T.E.z;
const ez = (x0, z0, x1, z1) => ({ x0: EX + x0, z0: EZ + z0, x1: EX + x1, z1: EZ + z1 });
export const BLACKROCK = {
  x: EX, z: EZ,
  square: ez(-40, -40, 40, 40), colliery: ez(130, -346, 346, -150), tip: ez(200, -130, 346, -50), sidings: ez(-346, 96, -12, 140),
  works: ez(150, 150, 346, 346), estate: ez(-346, 170, -160, 346), quarry: ez(-346, -346, -170, -170), rugby: ez(-120, -346, 30, -250),
  allotments: ez(-150, -130, -60, -60),
  spawn: { x: EX - 20, z: EZ + 20 },   // the square
};
{
  const B = BLACKROCK, zs = ["square", "colliery", "tip", "sidings", "works", "estate", "quarry", "rugby", "allotments"].map((k) => ({ x0: B[k].x0 - EX, z0: B[k].z0 - EZ, x1: B[k].x1 - EX, z1: B[k].z1 - EZ }));
  const line = (kind, a, b) => STREETS.push({ x0: EX + a[0], z0: EZ + a[1], x1: EX + b[0], z1: EZ + b[1], kind, town: "E" });
  const cut = (along, at, lo, hi, kind = "lane") => {
    let parts = [[lo, hi]];
    for (const r of zs) {
      const [a0, a1, b0, b1] = along === "x" ? [r.z0, r.z1, r.x0, r.x1] : [r.x0, r.x1, r.z0, r.z1];
      if (at < a0 - 6 || at > a1 + 6) continue;
      parts = parts.flatMap(([p, q]) => [[p, Math.min(q, b0 - 6)], [Math.max(p, b1 + 6), q]]).filter(([p, q]) => q - p >= 20);
    }
    for (const [p, q] of parts) along === "x" ? line(kind, [p, at], [q, at]) : line(kind, [at, p], [at, q]);
  };
  line("asphalt", [-360, 0], [-48, 0]); line("asphalt", [48, 0], [360, 0]); line("asphalt", [0, -360], [0, -48]); line("asphalt", [0, 48], [0, 360]);
  for (const s of [-1, 1]) { line("lane", [-100, s * 48], [100, s * 48]); line("lane", [s * 48, -44], [s * 48, 44]); }   // round the square
  for (const s of [-1, 1]) for (const z of [78, 114, 150, 186, 222, 258, 294, 334]) cut("x", s * z, -346, 346);
  for (const s of [-1, 1]) for (const sx of [-1, 1]) cut("x", s * 24, sx > 0 ? 56 : -346, sx > 0 ? 346 : -56);
  for (const s of [-1, 1]) for (const x of [120, 220, 320]) cut("z", s * x, -346, 346);
}

// ---- Oakfield (town G, 19 Nov): a modern suburb. Two avenues cross in the middle; housing estates of closes
// (dead-end streets with a turning circle) north and south; in the middle band the shopping precinct, the
// retail park, the business park, the leisure centre and the academy. towns.js builds it.
const GX = T.G.x, GZ = T.G.z;
const gz = (x0, z0, x1, z1) => ({ x0: GX + x0, z0: GZ + z0, x1: GX + x1, z1: GZ + z1 });
export const OAKFIELD = {
  x: GX, z: GZ,
  precinct: gz(-104, 12, -12, 92), retail: gz(14, 14, 345, 168), business: gz(14, -168, 345, -14),
  leisure: gz(-345, 14, -150, 168), school: gz(-345, -168, -150, -14), green: gz(-140, -150, -14, -90),
  spawn: { x: GX - 58, z: GZ + 50 },   // the precinct
  closes: [],   // [x, z]: the turning circles at the dead ends
};
{
  const line = (kind, a, b) => STREETS.push({ x0: GX + a[0], z0: GZ + a[1], x1: GX + b[0], z1: GZ + b[1], kind, town: "G" });
  line("asphalt", [-360, 0], [-4, 0]); line("asphalt", [4, 0], [360, 0]);   // the avenues
  line("asphalt", [0, -360], [0, -4]); line("asphalt", [0, 4], [0, 360]);
  // Each housing band: a road along its inner edge, feeder roads up from it, and closes (dead ends with a turning
  // circle) off the feeders every 38 m (front 4.5 m, house 9 m, back garden 3.5 m: two rows back to back fit exactly), east-west so every house faces one (houses face north or south).
  for (const s of [-1, 1]) {
    line("lane", [-345, s * 180], [-4, s * 180]); line("lane", [4, s * 180], [345, s * 180]);
    const feeders = [-345, -175, 0, 175, 345];
    for (const x of feeders) if (x !== 0) line("lane", [x, s * 180], [x, s * 346]);
    for (let k = 0; k + 1 < feeders.length; k++) {
      const a = feeders[k] + (feeders[k] === 0 ? 4 : 0), b = feeders[k + 1] - (feeders[k + 1] === 0 ? 4 : 0), half = (b - a) / 2 - 9;
      for (const z of [218, 256, 294, 332]) {
        line("lane", [a, s * z], [a + half, s * z]); OAKFIELD.closes.push([GX + a + half, GZ + s * z]);
        line("lane", [b, s * z], [b - half, s * z]); OAKFIELD.closes.push([GX + b - half, GZ + s * z]);
      }
    }
    for (const x of [-145, 145]) line("lane", [x, s * 10], [x, s * 176]);   // service roads into the middle band
  }
}
for (const t of TOWNS) {
  if (t.id === "main" || t.style) continue;
  for (const o of [-180, 0, 180]) {
    STREETS.push({ x0: t.x - TOWN_HALF, z0: t.z + o, x1: t.x + TOWN_HALF, z1: t.z + o, kind: "asphalt" });
    STREETS.push({ x0: t.x + o, z0: t.z - TOWN_HALF, x1: t.x + o, z1: t.z + TOWN_HALF, kind: "asphalt" });
  }
}
// Every road piece outside our town (for "is this on a road?").
export const ALL_SEGS = [...SEGS, ...STREETS].map((s) => ({ ...s, minX: Math.min(s.x0, s.x1), maxX: Math.max(s.x0, s.x1), minZ: Math.min(s.z0, s.z1), maxZ: Math.max(s.z0, s.z1) }));

export const ROAD_W = { asphalt: 4, gravel: 3.5, dirt: 2.8, cobble: 3.2, lane: 1.9 };   // half widths
export function onLandRoad(x, z, pad = 0) {
  for (const s of ALL_SEGS) {
    const w = ROAD_W[s.kind] + 2 + pad;
    if (x < s.minX - w || x > s.maxX + w || z < s.minZ - w || z > s.maxZ + w) continue;
    const dx = s.x1 - s.x0, dz = s.z1 - s.z0, L = dx * dx + dz * dz || 1;
    const t = Math.max(0, Math.min(1, ((x - s.x0) * dx + (z - s.z0) * dz) / L));
    if (Math.hypot(x - s.x0 - dx * t, z - s.z0 - dz * t) < w) return true;
  }
  return false;
}

// ---- tests used when filling the land ----
export const inRect = (x, z, r, pad = 0) => x > r.x0 - pad && x < r.x1 + pad && z > r.z0 - pad && z < r.z1 + pad;
export function inWater(x, z, pad = 0) {
  if (x > SEA_X - 30 - pad && !inRect(x, z, CAPE, -pad) && !(x < HARBOUR.edgeX && z > HARBOUR.z0 && z < HARBOUR.z1)) return true;   // sea and beach (not the quay)
  if (inRiver(x, z, 4 + pad)) return true;
  return LAKES.some((l) => inLake(l, x, z, 4 + pad));
}
export const inRange = (x, z, pad = 0) => RANGES.some((r) => (r.hill ? ((x - (r.x0 + r.x1) / 2) / ((r.x1 - r.x0) / 2 + pad)) ** 2 + ((z - (r.z0 + r.z1) / 2) / ((r.z1 - r.z0) / 2 + pad)) ** 2 < 1 : inRect(x, z, r, pad)));
// Which town (if any) this point is in; `pad` widens them.
export function townAt(x, z, pad = 0) {
  for (const t of TOWNS) if (Math.abs(x - t.x) < TOWN_HALF + pad && Math.abs(z - t.z) < TOWN_HALF + pad) return t;
  return null;
}
// Distance to the nearest town's edge (0 inside one).
export function toTown(x, z) {
  let best = Infinity;
  for (const t of TOWNS) best = Math.min(best, Math.max(0, Math.max(Math.abs(x - t.x), Math.abs(z - t.z)) - TOWN_HALF));
  return best;
}

// ---- farmsteads (19 Nov): a farmhouse with a barn or shed every few hundred metres along the country roads,
// set back from the road. { x, z, x0, z0, x1, z1, front: the side facing the road ("N"/"S"), seed }. roadside.js builds them.
export const FARMSTEADS = [];
{
  const H = (a, b) => { let h = Math.imul(Math.round(a) ^ 0x9e3779b9, 2654435761) ^ Math.imul(Math.round(b), 40503); h ^= h >>> 15; return ((h >>> 0) % 10000) / 10000; };
  for (const s of SEGS) {
    const dx = s.x1 - s.x0, dz = s.z1 - s.z0, L = Math.hypot(dx, dz);
    if (L < 260) continue;
    const ux = dx / L, uz = dz / L;
    for (let d = 140; d < L - 120; d += 300 + H(s.x0 + d, s.z0) * 200) {
      const side = H(d, s.z1 + s.x1) < 0.5 ? -1 : 1, off = 34;
      const x = s.x0 + ux * d - uz * side * off, z = s.z0 + uz * d + ux * side * off, hw = 22, hd = 19;
      const x0 = x - hw, z0 = z - hd, x1 = x + hw, z1 = z + hd;
      if (Math.max(Math.abs(x), Math.abs(z)) < 520 || toTown(x, z) < 70) continue;
      if (inWater(x, z, 30) || inRange(x, z, 30) || inRect(x, z, CAPE, 60)) continue;
      if (BRIDGES.some((b) => Math.hypot(b.x - x, b.z - z) < 90)) continue;
      if (FARMSTEADS.some((f) => Math.hypot(f.x - x, f.z - z) < 160)) continue;
      let hit = false;
      for (let px = x0; px <= x1 && !hit; px += 4) for (let pz = z0; pz <= z1 && !hit; pz += 4) if (onLandRoad(px, pz, 0.5)) hit = true;
      if (hit) continue;
      FARMSTEADS.push({ x, z, x0, z0, x1, z1, front: (s.z0 + uz * d) < z ? "S" : "N", seed: Math.round(x * 7 + z * 13) });
    }
  }
}
export const inFarmstead = (x, z, pad = 0) => FARMSTEADS.some((f) => x > f.x0 - pad && x < f.x1 + pad && z > f.z0 - pad && z < f.z1 + pad);

// ---- places out in the country (19 Nov): villas, a mansion, cabins, tree houses, windmills, a fire lookout, a ruined
// chapel, roadside petrol stations with a diner, an army roadblock and a crashed coach. Each is found near a wanted
// spot: on dry, open land, off every road (or right beside one), away from towns, farms and each other.
// { id, place: kind, style, x, z, r (half size of its square), front: "N"/"S" (the side its gate or road is on),
//   rot (on a road: the road's direction), seed }. places.js builds them when you come near (main.js lateTowns).
export const PLACES = [];
{
  const PL = [
    ["villa", "modern", 1150, 2050, 30], ["villa", "med", 2780, 250, 30], ["villa", "tudor", -2950, 520, 30], ["villa", "colonial", -1050, -1150, 30],
    ["mansion", "manor", 950, -1350, 48],
    ["cabin", "log", -4300, -350, 15], ["cabin", "hunter", -1350, 2250, 15], ["cabin", "lake", -2450, -380, 15, "lake"],
    ["treehouse", "kids", -3150, -560, 11], ["treehouse", "hunter", 2400, 2200, 11], ["treehouse", "survivor", -150, -2560, 11],
    ["windmill", "white", -3000, 1900, 13], ["windmill", "stone", 480, 2300, 13], ["windmill", "wood", -2700, -2350, 13], ["windmill", "white", 2350, -1700, 13],
    ["lookout", "fire", -1500, -2560, 10], ["chapel", "ruin", 1320, 560, 15],
    ["petrol", "a", -1150, -250, 30, "road"], ["petrol", "b", 1450, 1050, 30, "road"],
    ["roadblock", "army", -600, 700, 0, "on"], ["buscrash", "coach", -2900, 1300, 0, "on"],
  ];
  // 19 Nov: two more just outside every town (150-400 m from its edge), so there is something to find near each.
  const NEAR = [["A", "farmshop", "", 18, 0.8], ["A", "rvcamp", "", 24, 3.5], ["B", "motel", "", 28, 0.3, "nroad"],
    ["C", "villa", "modern", 30, 2.2], ["C", "picnic", "", 14, 5.0], ["D", "villa", "tudor", 30, 1.0], ["D", "burned", "", 15, 4.2],
    ["E", "scrapyard", "", 28, 0.5], ["E", "radio", "", 13, 3.0], ["F", "petrol", "a", 30, 1.5, "nroad"], ["F", "ranger", "", 15, 4.4],
    ["G", "villa", "colonial", 30, 2.8], ["G", "picnic", "", 14, 0.2], ["H", "rvcamp", "", 24, 2.6], ["H", "radio", "", 13, 4.0],
    ["main", "petrol", "b", 30, 2.0, "nroad"], ["main", "ranger", "", 15, 5.2]];
  for (const [id, place, style, r, a, want] of NEAR) { const t = T[id], d = (id === "main" ? 420 : TOWN_HALF) + 160 + r; PL.push([place, style, t.x + Math.cos(a) * d, t.z + Math.sin(a) * d, r, want || "near"]); }
  // 22 Nov: the emptiest land between the towns got 18 more (found by distance to every town, place and farm; added
  // last so the ones above keep their numbers). Three more climbable tree houses among them.
  PL.push(["cabin", "log", -4600, -2600, 15], ["lookout", "fire", 1400, -2600, 10], ["treehouse", "hunter", -3900, -2600, 11], ["radio", "", 2800, -2600, 13],
    ["burned", "", -3600, -2000, 15], ["cabin", "hunter", 2100, -2600, 15], ["scrapyard", "", -2000, -1800, 28], ["chapel", "ruin", -4600, 500, 15],
    ["treehouse", "survivor", -4600, -1900, 11], ["rvcamp", "", -2200, 2200, 24], ["ranger", "", 700, -2600, 15], ["villa", "med", 1600, -1900, 30],
    ["treehouse", "kids", -300, 2300, 11], ["windmill", "stone", -4600, 1900, 13], ["picnic", "", -2700, -1700, 14], ["mansion", "manor", 1800, 2000, 48],
    ["lookout", "fire", -2100, -2500, 10], ["farmshop", "", 2800, -1300, 18]);
  const H = (a, b) => { let h = Math.imul(Math.round(a) ^ 0x9e3779b9, 2654435761) ^ Math.imul(Math.round(b), 40503); h ^= h >>> 15; return ((h >>> 0) % 10000) / 10000; };
  const clearOfRoads = (x, z, r) => { for (let px = x - r; px <= x + r; px += 4) for (let pz = z - r; pz <= z + r; pz += 4) if (onLandRoad(px, pz, 1)) return false; return true; };
  const open = (x, z, r) => x > BOUNDS.x0 + r + 40 && x < Math.min(BOUNDS.x1, SEA_X) - r - 40 && z > BOUNDS.z0 + r + 40 && z < BOUNDS.z1 - r - 40
    && Math.max(Math.abs(x), Math.abs(z)) > 820 + r && toTown(x, z) > r + 70 && !inRange(x, z, r + 25) && !inRect(x, z, CAPE, r + 60)
    && !inFarmstead(x, z, r + 30) && !BRIDGES.some((b) => Math.hypot(b.x - x, b.z - z) < r + 90) && !PLACES.some((p) => Math.hypot(p.x - x, p.z - z) < p.r + r + 70);
  for (const [place, style, tx, tz, r, want] of PL) {
    let got = null;
    if (want === "on") {   // on a country road: the nearest straight bit, away from towns and bridges
      let best = 1e9;
      for (const s of SEGS) {
        const L = Math.hypot(s.x1 - s.x0, s.z1 - s.z0);
        for (let d = 60; d < L - 60; d += 20) {
          const x = s.x0 + ((s.x1 - s.x0) * d) / L, z = s.z0 + ((s.z1 - s.z0) * d) / L, far = Math.hypot(x - tx, z - tz);
          if (far >= best || Math.max(Math.abs(x), Math.abs(z)) < 800 || toTown(x, z) < 120 || inWater(x, z, 40) || BRIDGES.some((b) => Math.hypot(b.x - x, b.z - z) < 140) || inFarmstead(x, z, 40)) continue;
          if (PLACES.some((p) => Math.hypot(p.x - x, p.z - z) < p.r + 120)) continue;
          best = far; got = { x, z, rot: Math.atan2(s.x1 - s.x0, s.z1 - s.z0), front: "S" };
        }
      }
      if (got) got.r = 26;
    } else {
      for (let ring = 0; ring <= (want === "road" ? 1600 : want === "nroad" ? 800 : want === "near" ? 520 : 900) && !got; ring += want === "near" || want === "nroad" ? 15 : 25) {
        const n = Math.max(1, Math.round(ring / 12));
        for (let k = 0; k < n && !got; k++) {
          const a = (k / n) * Math.PI * 2 + H(tx, tz) * 6, x = Math.round(tx + Math.cos(a) * ring), z = Math.round(tz + Math.sin(a) * ring);
          if (!open(x, z, r)) continue;
          if (want === "lake") { if (inWater(x, z, r + 2) || !inWater(x, z, r + 22)) continue; }
          else if (inWater(x, z, r + 20)) continue;
          if (!clearOfRoads(x, z, r + 2)) continue;
          let front = null;
          if (want === "road" || want === "nroad") {   // right beside a road, to the north or south
            if (onLandRoad(x, z + r + 9, 3)) front = "S"; else if (onLandRoad(x, z - r - 9, 3)) front = "N"; else continue;
          }
          let water;
          if (want === "lake") {   // which way the water is: the jetty goes that way
            for (let i = 0; i < 32 && water === undefined; i++) { const b = (i / 32) * Math.PI * 2; for (let q = r + 4; q < r + 26; q += 3) if (inWater(x + Math.sin(b) * q, z + Math.cos(b) * q, 0)) { water = b; break; } }
            front = Math.cos(water ?? 0) > 0 ? "S" : "N";
          } else if (!front) front = H(x, z) < 0.5 ? "S" : "N";
          got = { x, z, r, front, rot: 0, water };
        }
      }
    }
    if (got) PLACES.push({ id: "P" + PLACES.length, place, style, ...got, seed: Math.round(got.x * 7 + got.z * 13), late: true });
  }
}
export const inPlace = (x, z, pad = 0) => PLACES.some((p) => p.r && x > p.x - p.r - pad && x < p.x + p.r + pad && z > p.z - p.r - pad && z < p.z + p.r + pad);

// 10 Dec: standing inside a mountain range or a hill (an old save, a gap that was in its wall): the nearest spot just
// outside its foot, or null when (x, z) is not deep inside one.
export function rangeExit(x, z) {
  for (const r of RANGES) {
    if (r.hill) {
      const cx = (r.x0 + r.x1) / 2, cz = (r.z0 + r.z1) / 2, rx = (r.x1 - r.x0) / 2, rz = (r.z1 - r.z0) / 2, e = Math.hypot((x - cx) / rx, (z - cz) / rz);
      if (e < 0.97) { const a = Math.atan2((z - cz) / rz, (x - cx) / rx); return { x: cx + Math.cos(a) * (rx + 5), z: cz + Math.sin(a) * (rz + 5) }; }
      continue;
    }
    if (!r.open || x < r.x0 || x > r.x1 || z < r.z0 || z > r.z1 || rangeInto(r, x, z) < 9) continue;
    let best = null;   // out the nearest way, to just past the winding foot
    for (const s of r.open) {
      const [nx, nz] = { n: [0, 1], s: [0, -1], e: [1, 0], w: [-1, 0] }[s]; let t = 0;
      while (t < 900 && rangeInto(r, x + nx * t, z + nz * t) >= -4) t += 2;
      if (!best || t < best.t) best = { t, x: x + nx * t, z: z + nz * t };
    }
    if (best) return { x: best.x, z: best.z };
  }
  return null;
}
