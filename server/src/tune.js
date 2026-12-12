// Developer settings (20 Nov 2026). The server keeps one set for the whole world (world.cfg, saved with the town)
// and sends it to every player when they join and whenever a developer changes it (Settings -> Developer; the
// user name and password live on the server, in Render's environment, never in this code). Without a server the
// defaults apply. Loaded by the browser (main.js, loot.js, cars.js) and by the server (mp.mjs: cleanTune).
//
// [key, label, min, max, step, default, group heading (on the first of each group)]
export const TUNE = [
  ["zHome", "Hometown & Greyhaven", 0, 4, 0.1, 1, "Zombies per region (× normal)"],
  ["zVillage", "Farm Village", 0, 4, 0.1, 1],
  ["zCity", "The City", 0, 4, 0.1, 1],
  ["zMarket", "Market Town", 0, 4, 0.1, 1],
  ["zWalled", "Walled City", 0, 4, 0.1, 1],
  ["zMining", "Mining Town", 0, 4, 0.1, 1],
  ["zMill", "Mill Town", 0, 4, 0.1, 1],
  ["zSuburb", "Suburb", 0, 4, 0.1, 1],
  ["zHarbour", "Fishing Harbour", 0, 4, 0.1, 1],
  ["zCountry", "Countryside (roads, farms, places)", 0, 4, 0.1, 1],
  ["maxZ", "Most zombies in the world at once", 500, 6000, 100, 2600, "Zombies"],
  ["zFresh", "Fast ones asleep in buildings (×)", 0, 3, 0.1, 1],
  ["zRespawn", "Respawn: new ones per zombie killed (1 = every one replaced)", 0, 2, 0.1, 1],   // 26 Nov: they walk in out of sight, 70-130 m away
  ["zSpeed", "Speed (×)", 0.5, 2, 0.05, 1, "How aggressive"],
  ["zSense", "How far they see and hear you (×)", 0.5, 2.5, 0.05, 1],
  ["zBite", "Bite damage (×)", 0, 3, 0.1, 1],
  ["loot", "Items in containers (×)", 0.2, 3, 0.1, 1, "Resources"],
  ["weapons", "Weapons and ammo, on top of that (×)", 0, 3, 0.1, 1],
  ["cars", "Parked cars whose battery works", 0, 1, 0.05, 0.85, "Cars"],
];
const DEFAULTS = Object.fromEntries(TUNE.map((t) => [t[0], t[5]]));
export const tune = { ...DEFAULTS };

// Only known keys, only numbers, kept inside their range (the server runs every change through this).
export function cleanTune(v) {
  const o = {};
  if (!v || typeof v !== "object") return o;
  for (const [k, , min, max, step] of TUNE) {
    const x = v[k];
    if (typeof x === "number" && isFinite(x)) o[k] = +Math.max(min, Math.min(max, Math.round(x / step) * step)).toFixed(3);
  }
  return o;
}

const subs = [];
export function onTune(f) { subs.push(f); }
// The whole set from the server: anything it leaves out goes back to the default.
export function setTune(v) {
  Object.assign(tune, DEFAULTS, cleanTune(v));
  for (const f of subs) f(tune);
}
// The zombie setting for each region (land.js town styles; "home" = Hometown and Greyhaven, "country" = the rest).
export const REGION_KEY = { home: "zHome", village: "zVillage", city: "zCity", market: "zMarket", walled: "zWalled", mining: "zMining", mill: "zMill", suburb: "zSuburb", harbour: "zHarbour", country: "zCountry" };
export const regionMul = (r) => tune[REGION_KEY[r] || "zCountry"] ?? 1;
