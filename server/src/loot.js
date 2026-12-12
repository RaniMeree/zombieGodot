import { tune } from "./tune.js";
// Items, what can be found where, and the places you can search.

export const ITEMS = {
  canned:  { name: "Canned food",  icon: "🥫", kg: 0.5, use: { food: 35 } },
  chips:   { name: "Crackers",     icon: "🍪", kg: 0.2, use: { food: 15 } },
  water:   { name: "Water bottle", icon: "💧", kg: 0.6, use: { water: 45 } },
  soda:    { name: "Soda",         icon: "🥤", kg: 0.4, use: { water: 25, food: 5 } },
  bandage: { name: "Bandage",      icon: "🩹", kg: 0.1, use: { hp: 25 } },
  pills:   { name: "Painkillers",  icon: "💊", kg: 0.1, use: { hp: 15 } },
  medkit:  { name: "First aid kit", icon: "🧰", kg: 0.6, use: { hp: 50 } },
  energy:  { name: "Energy bar",   icon: "🍫", kg: 0.1, use: { food: 20 } },
  // Raw meat fills you a little and may make you sick; cook it on a campfire first.
  rawmeat: { name: "Raw meat",     icon: "🥩", kg: 0.5, use: { food: 12, sick: 0.5 }, rot: 1 },
  meat:    { name: "Cooked meat",  icon: "🍖", kg: 0.4, use: { food: 50 }, rot: 1.5 },
  rawfish: { name: "Raw fish",     icon: "🐟", kg: 0.4, use: { food: 10, sick: 0.5 }, rot: 1 },
  fish:    { name: "Grilled fish", icon: "🍢", kg: 0.3, use: { food: 40 }, rot: 1.5 },
  // Lake water must be boiled on a fire, or it can make you sick.
  lakewater: { name: "Lake water", icon: "🌊", kg: 0.6, use: { water: 40, sick: 0.5 } },
  boiled:  { name: "Boiled water", icon: "♨️", kg: 0.6, use: { water: 45 } },
  sewing:  { name: "Sewing kit",   icon: "🧵", kg: 0.1, use: { hp: 30 } },   // stitch a wound
  bucket:  { name: "Bucket",       icon: "🪣", kg: 0.8 },
  rod:     { name: "Fishing rod",  icon: "🎣", kg: 0.7 },
  fishtrap: { name: "Fish trap",   icon: "🪤", kg: 1.2, act: "Place" },   // set it in a lake or the river; come back later for the fish
  // Farming (farm.js): dig with a shovel, or set a bag of soil down as a raised bed; plant seeds; water; harvest.
  shovel:  { name: "Shovel",       icon: "🪏", kg: 1.8, act: "Dig" },
  soil:    { name: "Bag of soil",  icon: "🟫", kg: 5, act: "Place" },
  seed_potato: { name: "Seed potatoes", icon: "🌱", kg: 0.2 },
  seed_carrot: { name: "Carrot seeds",  icon: "🌱", kg: 0.02 },
  seed_tomato: { name: "Tomato seeds",  icon: "🌱", kg: 0.02 },
  // 18 Nov: from the countryside. Pick fruit, berries and mushrooms (E); fruit and berries sometimes leave seeds to plant.
  seed_berry:  { name: "Berry cuttings", icon: "🌱", kg: 0.05 },
  seed_apple:  { name: "Apple seedling", icon: "🌱", kg: 0.3 },
  seed_pear:   { name: "Pear seedling",  icon: "🌱", kg: 0.3 },
  seed_plum:   { name: "Plum seedling",  icon: "🌱", kg: 0.3 },
  seed_cherry: { name: "Cherry seedling", icon: "🌱", kg: 0.3 },
  potato:  { name: "Potatoes",     icon: "🥔", kg: 0.4, use: { food: 30 }, rot: 8 },
  carrot:  { name: "Carrots",      icon: "🥕", kg: 0.3, use: { food: 18, water: 4 }, rot: 5 },
  tomato:  { name: "Tomatoes",     icon: "🍅", kg: 0.3, use: { food: 10, water: 12 }, rot: 3 },
  // Bites (main.js infection): antibiotics buy a day each; the army serum cures, but only in the first day.
  antibiotics: { name: "Antibiotics", icon: "🧴", kg: 0.1, act: "Take" },
  serum:   { name: "Army serum",   icon: "💉", kg: 0.1, act: "Inject" },
  map:     { name: "Map",          icon: "🗺️", kg: 0.1 },   // the master map: every survivor has one
  townmap: { name: "Town map",     icon: "🗺️", kg: 0.05 },   // read when picked up: fills in this town on your map
  // Manuals (17 Nov): read one (inventory → Read) to learn the skill (level 1), or get better at it.
  manual_mech: { name: "Car repair manual", icon: "📕", kg: 0.4, act: "Read", manual: "mechanics" },
  manual_farm: { name: "Farming handbook",  icon: "📗", kg: 0.4, act: "Read", manual: "farming" },
  manual_carp: { name: "Carpentry guide",   icon: "📙", kg: 0.4, act: "Read", manual: "carpentry" },
  manual_aid:  { name: "First aid manual",  icon: "📘", kg: 0.3, act: "Read", manual: "firstaid" },
  manual_fish: { name: "Fishing guide",     icon: "📓", kg: 0.3, act: "Read", manual: "fishing" },
  // `act` items do something special when used (see main.js).
  radio:   { name: "Radio",        icon: "📻", kg: 0.6, act: "Listen" },
  generator: { name: "Generator",  icon: "⚡", kg: 18, act: "Place" },
  plank:   { name: "Wood plank",   icon: "🪵", kg: 1.5 },
  nails:   { name: "Nails",        icon: "📌", kg: 0.2 },
  sheetmetal: { name: "Metal sheet", icon: "🔩", kg: 4 },
  // Animals (animals.js): a hen in the bag, a rope to lead a cow, and what they give.
  hen:     { name: "Hen",          icon: "🐔", kg: 2, act: "Release" },
  rope:    { name: "Rope",         icon: "🪢", kg: 0.5 },
  egg:     { name: "Egg",          icon: "🥚", kg: 0.06, use: { food: 12 }, rot: 5 },
  milk:    { name: "Milk",         icon: "🥛", kg: 1.0, use: { food: 12, water: 25 }, rot: 1.5 },
  sparewheel: { name: "Spare wheel", icon: "🛞", kg: 9 },
  patchkit: { name: "Tyre patch kit", icon: "🩹", kg: 0.2 },   // 9 Dec: fixes a bike's flat tyre (X at the bike)     // with a car jack: change a flat tyre (X at the car)
  jack:    { name: "Car jack",     icon: "🗜️", kg: 3 },
  carbattery: { name: "Car battery", icon: "🔌", kg: 12 },   // X at a car whose battery is dead
  repairkit:  { name: "Car repair kit", icon: "🧰", kg: 4 },  // X at a damaged car: body back to 100%
  hide:    { name: "Animal hide",  icon: "🟤", kg: 0.6 },
  // Explosives (boom.js). Parts: "Make" on the part puts one together. Thrown with a click (Q to hold one).
  glassbottle: { name: "Empty bottle", icon: "🍾", kg: 0.4, act: "Make", make: "molotov" },
  rag:     { name: "Rag",          icon: "🧻", kg: 0.1 },
  pipe:    { name: "Metal pipe",   icon: "🔧", kg: 0.8, act: "Make", make: "pipebomb" },
  alarmclock: { name: "Alarm clock", icon: "🕰", kg: 0.4, act: "Make", make: "timerbomb" },
  molotov: { name: "Molotov",      icon: "🍶", kg: 0.6, throw: { light: true } },
  pipebomb: { name: "Pipe bomb",   icon: "🧨", kg: 1.0, throw: { light: true } },
  dynamite: { name: "Dynamite",   icon: "🎇", kg: 0.8, throw: { light: true } },   // 24 Nov: light it, throw it, the fuse burns 2.5 s, the biggest blast you can throw
  grenade:  { name: "Hand grenade", icon: "💣", kg: 0.4, throw: {} },   // 19 Nov (army checkpoint): no lighter needed; it lands, rolls, goes off 1.4 s later
  timerbomb: { name: "Timer bomb", icon: "⏲", kg: 1.3, throw: {} },   // metal walls (build menu, Carpentry 2)
  screws:  { name: "Screws",       icon: "🔩", kg: 0.2 },
  hammer:  { name: "Hammer",       icon: "🔨", kg: 1.0 },
  saw:     { name: "Saw",          icon: "🪚", kg: 1.2 },
  lock:    { name: "Door lock",    icon: "🔒", kg: 0.4 },
  screwdriver: { name: "Screwdriver", icon: "🪛", kg: 0.2 },
  lighter: { name: "Lighter",      icon: "🔥", kg: 0.05 },
  flashlight: { name: "Flashlight", icon: "🔦", kg: 0.3 },
  // Weapons. `melee`: damage per hit, reach (m), seconds per swing, head-hit chance.
  bat:     { name: "Baseball bat", icon: "🏏", kg: 1.0, melee: { dmg: 1, reach: 1.9, time: 0.6, crit: 0.17, uses: 150 } },
  knife:   { name: "Kitchen knife", icon: "🔪", kg: 0.2, melee: { dmg: 1, reach: 1.5, time: 0.35, crit: 0.22, uses: 200 } },
  crowbar: { name: "Crowbar",      icon: "🔧", kg: 1.5, melee: { dmg: 1, reach: 1.9, time: 0.55, crit: 0.25, uses: 400 } },
  esaw:    { name: "Electric saw", icon: "⚡", kg: 3.2, act: "Charge", charged: true, melee: { dmg: 3, reach: 1.8, time: 0.42, crit: 0.45, uses: 120 } },   // a cordless chainsaw: 120 cuts a charge, AA batteries top it up; loud
  axe:     { name: "Fire axe",     icon: "🪓", kg: 2.0, melee: { dmg: 2, reach: 2.0, time: 0.8, crit: 0.32, uses: 250 } },
  // Guns are loud: every shot brings the dead from far around. `noise` is how far (m) they hear it.
  pistol:  { name: "Pistol",       icon: "🔫", kg: 0.9, gun: { ammo: "ammo9", dmg: 2, range: 18, time: 0.15, spread: 0.022, pellets: 1, noise: 40, mag: 15, reload: 2.0, kick: 0.018 } },
  shotgun: { name: "Shotgun",      icon: "💥", kg: 3.2, gun: { ammo: "shells", dmg: 1, range: 10, time: 0.9, spread: 0.2, pellets: 7, noise: 55, mag: 6, reload: 0.5, shell: true, kick: 0.05 } },
  ammo9:   { name: "9mm rounds",   icon: "🟡", kg: 0.012, pack: [6, 15] },
  shells:  { name: "Shotgun shells", icon: "🔴", kg: 0.04, pack: [3, 8] },
  fuel:    { name: "Fuel can",     icon: "⛽", kg: 4.0 },
  battery: { name: "AA batteries", icon: "🔋", kg: 0.2 },
  helibat: { name: "G-HELI battery (charged, 24 V)", icon: "🔋", kg: 12 },   // 4 Dec: the helicopter's battery, in the backpack once charged   // flashlight and radio (cars need a 🔌 car battery)
  // Bags are worn, not carried: a bigger one replaces the one you have. `bag` is how many kg it holds.
  oldbag:   { name: "Old backpack",      icon: "🎒", kg: 0, bag: 12 },
  schoolbag:{ name: "School backpack",   icon: "🎒", kg: 0, bag: 16 },
  hikingbag:{ name: "Hiking backpack",   icon: "🎒", kg: 0, bag: 24 },
  armybag:  { name: "Military backpack", icon: "🎒", kg: 0, bag: 30 },
  // Fresh food goes bad after `rot` days (canned food, crackers and bars keep). A fridge with power slows it.
  bread:   { name: "Bread",        icon: "🍞", kg: 0.3, use: { food: 25 }, rot: 2 },
  apple:   { name: "Apples",       icon: "🍎", kg: 0.3, use: { food: 12, water: 6 }, rot: 3 },
  pear:    { name: "Pears",        icon: "🍐", kg: 0.3, use: { food: 12, water: 7 }, rot: 3 },
  plum:    { name: "Plums",        icon: "🟣", kg: 0.2, use: { food: 9, water: 6 }, rot: 2 },
  cherry:  { name: "Cherries",     icon: "🍒", kg: 0.15, use: { food: 7, water: 5 }, rot: 2 },
  berries: { name: "Wild berries", icon: "🫐", kg: 0.15, use: { food: 8, water: 4 }, rot: 2 },
  mushroom:{ name: "Mushrooms",    icon: "🍄", kg: 0.2, use: { food: 14 }, rot: 2 },
  toadstool:{ name: "Red toadstools", icon: "🍄", kg: 0.1, use: { food: 3, sick: 0.9 } },   // poisonous: you get sick
  rotten:  { name: "Rotten food",  icon: "🤢", kg: 0.3, use: { food: 6, sick: 0.8 } },
  // From the fresh ones at night: police and soldiers carry what the town no longer has.
  vest:    { name: "Police vest",  icon: "🦺", kg: 2.0 },   // in the backpack: bites hurt 40% less
  rifle:   { name: "Army rifle",   icon: "🎯", kg: 3.5, gun: { ammo: "ammo556", dmg: 3, range: 26, time: 0.11, spread: 0.012, pellets: 1, noise: 60, mag: 30, reload: 2.5, auto: true, kick: 0.011, spray: true } },
  ammo556: { name: "Rifle rounds", icon: "🟤", kg: 0.012, pack: [5, 12] },
  // 19 Nov: the rocket launcher (army checkpoint armoury). One rocket a shot; it flies straight and blows up on
  // the first zombie or wall it meets (boom.js launchRocket), a bigger blast than a pipe bomb.
  // 26 Nov: TEST ARMS only. Hold the mouse: a rocket every 0.15 s, never runs out.
  devrpg:  { name: "Special developer rocket launcher", icon: "🚀", kg: 6.5, gun: { ammo: "rocket", dmg: 0, range: 45, time: 0.15, spread: 0.04, pellets: 1, noise: 90, rocket: true, auto: true, infinite: true } },
  // 4 Dec: TEST ARMS: a .50 cal anti-materiel sniper rifle (M107-style) with a thermal scope. One shot kills and goes
  // on through up to 3 more in a line; 160 m; very loud. Right mouse: the scope (main.js). Every player gets one (test).
  sniper50: { name: ".50 cal sniper rifle", icon: "🎯", kg: 6, gun: { ammo: "ammo50", dmg: 250, range: 160, time: 1.3, spread: 0.0015, hip: 0.085, pellets: 1, noise: 120, pierce: 3, scope: true, big: true, infinite: true, mag: 5, reload: 3.5, kick: 0.07 } },
  ammo50:  { name: ".50 BMG rounds", icon: "🟫", kg: 0.115, pack: [3, 8] },
  rpg:     { name: "Rocket launcher", icon: "🚀", kg: 6.5, gun: { ammo: "rocket", dmg: 0, range: 45, time: 0.6, spread: 0, pellets: 1, noise: 90, rocket: true, mag: 1, reload: 3.0 } },
  rocket:  { name: "Rocket",       icon: "🔶", kg: 1.8, pack: [1, 1] },
};

// ---- clothes: "Wear" in the backpack. Colours match the character creator's (look.js CLOTH) by number. ----
export const CLOTH_NAMES = ["charcoal", "grey", "white", "red", "blue", "green", "mustard", "brown", "black", "orange", "purple", "teal"];
CLOTH_NAMES.forEach((c, i) => {
  ITEMS["top_" + i] = { name: `T-shirt (${c})`, icon: "👕", kg: 0.2, act: "Wear", wear: { slot: "top", color: i }, warm: 0.05 };
  ITEMS["bottom_" + i] = { name: `Trousers (${c})`, icon: "👖", kg: 0.5, act: "Wear", wear: { slot: "bottom", color: i }, warm: 0.07 };
  ITEMS["shoes_" + i] = { name: `Sneakers (${c})`, icon: "👟", kg: 0.6, act: "Wear", wear: { slot: "shoes", color: i }, warm: 0.04 };
  ITEMS["cap_" + i] = { name: `Cap (${c})`, icon: "🧢", kg: 0.1, act: "Wear", wear: { slot: "hat", hat: 1, color: i }, warm: 0.03 };
  ITEMS["beanie_" + i] = { name: `Beanie (${c})`, icon: "🧶", kg: 0.1, act: "Wear", wear: { slot: "hat", hat: 2, color: i }, warm: 0.08 };
});
// Tougher clothes: armour = how much less a bite hurts (all you wear adds up, at most 40%).
Object.assign(ITEMS, {
  leather:   { name: "Leather jacket", icon: "🧥", kg: 1.5, act: "Wear", wear: { slot: "top", color: 8 }, armor: 0.1, warm: 0.18 },
  policejkt: { name: "Police jacket",  icon: "🧥", kg: 1.2, act: "Wear", wear: { slot: "top", color: 4 }, armor: 0.1, warm: 0.18 },
  armyjkt:   { name: "Army jacket",    icon: "🧥", kg: 1.6, act: "Wear", wear: { slot: "top", color: 5 }, armor: 0.15, warm: 0.22 },
  workboots: { name: "Work boots",     icon: "🥾", kg: 1.2, act: "Wear", wear: { slot: "shoes", color: 7 }, armor: 0.05, warm: 0.08 },
  armyboots: { name: "Army boots",     icon: "🥾", kg: 1.3, act: "Wear", wear: { slot: "shoes", color: 8 }, armor: 0.05, warm: 0.1 },
  helmet:    { name: "Army helmet",    icon: "🪖", kg: 1.0, act: "Wear", wear: { slot: "hat", hat: 3, color: 5 }, armor: 0.15, warm: 0.03 },
});
// Winter clothes: warm = how much they keep the cold out (all you wear adds up, at most 1). Gloves and a scarf
// do not show on you.
Object.assign(ITEMS, {
  wintercoat:  { name: "Winter coat",      icon: "🧥", kg: 2.0, act: "Wear", wear: { slot: "top", color: 1 }, warm: 0.4 },
  parka:       { name: "Down parka",       icon: "🧥", kg: 1.4, act: "Wear", wear: { slot: "top", color: 3 }, warm: 0.45 },
  sweater:     { name: "Wool sweater",     icon: "🥼", kg: 0.7, act: "Wear", wear: { slot: "top", color: 7 }, warm: 0.2 },
  thermals:    { name: "Thermal trousers", icon: "👖", kg: 0.6, act: "Wear", wear: { slot: "bottom", color: 0 }, warm: 0.15 },
  winterboots: { name: "Winter boots",     icon: "🥾", kg: 1.4, act: "Wear", wear: { slot: "shoes", color: 7 }, warm: 0.15, armor: 0.03 },
  gloves:      { name: "Warm gloves",      icon: "🧤", kg: 0.15, act: "Wear", wear: { slot: "hands" }, warm: 0.08 },
  scarf:       { name: "Scarf",            icon: "🧣", kg: 0.15, act: "Wear", wear: { slot: "neck" }, warm: 0.08 },
  furcoat:     { name: "Fur coat",         icon: "🧥", kg: 2.5, act: "Wear", wear: { slot: "top", color: 7 }, warm: 0.5, armor: 0.05 },   // made from 3 hides and a sewing kit
});
ITEMS.hide.act = "Make"; ITEMS.hide.make = "furcoat";
// "anywinter" in a table: a piece of winter clothing.
export function anyWinter() {
  const r = Math.random();
  return r < 0.22 ? "wintercoat" : r < 0.27 ? "parka" : r < 0.47 ? "sweater" : r < 0.6 ? "thermals" : r < 0.72 ? "winterboots" : r < 0.87 ? "gloves" : "scarf";
}
// "anycloth" in a table: some piece of everyday clothing (now and then a tough one).
export function anyCloth() {
  const r = Math.random(), c = (Math.random() * CLOTH_NAMES.length) | 0;
  if (r < 0.08) return ["leather", "workboots"][(Math.random() * 2) | 0];
  return ["top_", "top_", "bottom_", "bottom_", "shoes_", "cap_", "beanie_"][(Math.random() * 7) | 0] + c;
}

// Each entry: [item, chance]. A search rolls every entry once.
// Rarity (17 Nov): basic tools and building stuff (saw, hammer, nails, planks, lock, screwdriver) are common, so
// nobody gets stuck; guns, ammo and medkits are uncommon; the army serum, rifles and army gear stay rare.
const TABLES = {
  // Greyhaven's quay, piers, market stalls and back yards (harbour.js).
  fishing:  [["rawfish", 0.45], ["rawfish", 0.2], ["rod", 0.15], ["rope", 0.35], ["fishtrap", 0.15], ["knife", 0.12], ["lighter", 0.12], ["bucket", 0.1], ["manual_fish", 0.05], ["water", 0.15], ["anywinter", 0.08]],
  fridge:   [["bread", 0.2], ["apple", 0.3], ["canned", 0.4], ["water", 0.6], ["soda", 0.5], ["chips", 0.3], ["water", 0.25], ["rawmeat", 0.35]],
  // Car trunks: only a crowbar gets them open.
  trunk:    [["sparewheel", 0.35], ["jack", 0.3], ["repairkit", 0.12], ["fuel", 0.3], ["canned", 0.35], ["water", 0.35], ["medkit", 0.12], ["plank", 0.25], ["nails", 0.25], ["hammer", 0.12],
             ["flashlight", 0.15], ["battery", 0.25], ["ammo9", 0.04], ["shells", 0.03], ["shotgun", 0.01], ["hikingbag", 0.04], ["townmap", 0.2], ["rod", 0.1], ["bucket", 0.1], ["saw", 0.1]],
  kitchen:  [["glassbottle", 0.25], ["rag", 0.2], ["bread", 0.3], ["apple", 0.25], ["canned", 0.6], ["chips", 0.4], ["water", 0.4], ["pills", 0.2], ["nails", 0.25], ["battery", 0.2], ["knife", 0.3], ["lighter", 0.2], ["hammer", 0.1], ["bucket", 0.08], ["townmap", 0.05], ["potato", 0.15], ["seed_carrot", 0.02]],
  wardrobe: [["anywinter", 0.4], ["anywinter", 0.12], ["rag", 0.15], ["alarmclock", 0.08], ["anycloth", 0.6], ["anycloth", 0.35], ["anycloth", 0.15], ["bandage", 0.4], ["pills", 0.3], ["screws", 0.25], ["battery", 0.2], ["hammer", 0.15], ["saw", 0.05], ["lock", 0.04], ["flashlight", 0.12], ["screwdriver", 0.15], ["lighter", 0.1],
             ["pistol", 0.01], ["ammo9", 0.03], ["sewing", 0.2], ["rod", 0.06], ["radio", 0.05], ["schoolbag", 0.05], ["hikingbag", 0.03], ["manual_fish", 0.03], ["manual_aid", 0.03], ["manual_farm", 0.02]],
  car:      [["rope", 0.08], ["fuel", 0.35], ["screws", 0.3], ["nails", 0.3], ["hammer", 0.15], ["saw", 0.05], ["water", 0.3], ["chips", 0.25], ["flashlight", 0.2], ["crowbar", 0.1], ["screwdriver", 0.15], ["ammo9", 0.02], ["townmap", 0.3], ["rod", 0.05], ["manual_mech", 0.08]],
  bar:      [["glassbottle", 0.6], ["glassbottle", 0.3], ["rag", 0.3], ["soda", 0.6], ["water", 0.4], ["chips", 0.5], ["lighter", 0.4], ["energy", 0.3], ["canned", 0.2], ["pistol", 0.01], ["ammo9", 0.04], ["knife", 0.1]],
  laundry:  [["anywinter", 0.35], ["rag", 0.5], ["anycloth", 0.5], ["anycloth", 0.25], ["bandage", 0.4], ["sewing", 0.25], ["battery", 0.15], ["soda", 0.2], ["pills", 0.15], ["schoolbag", 0.06], ["hikingbag", 0.03]],
  autoshop: [["patchkit", 0.4], ["carbattery", 0.45], ["carbattery", 0.2], ["repairkit", 0.35], ["sparewheel", 0.5], ["sparewheel", 0.25], ["jack", 0.45], ["pipe", 0.2], ["rag", 0.4], ["fuel", 0.45], ["screws", 0.6], ["screwdriver", 0.4], ["crowbar", 0.25], ["battery", 0.5], ["hammer", 0.35], ["saw", 0.3], ["lock", 0.15], ["flashlight", 0.25], ["bucket", 0.2], ["generator", 0.06], ["manual_mech", 0.4], ["esaw", 0.03]],
  wreck:    [["patchkit", 0.08], ["carbattery", 0.15], ["sparewheel", 0.2], ["jack", 0.1], ["screws", 0.35], ["battery", 0.3], ["fuel", 0.08], ["water", 0.15], ["canned", 0.12], ["bandage", 0.12], ["screwdriver", 0.1], ["crowbar", 0.05], ["flashlight", 0.08], ["ammo9", 0.02]],
  trash:    [["chips", 0.3], ["nails", 0.25], ["soda", 0.2], ["screws", 0.15]],
  wood:     [["plank", 1], ["plank", 0.8], ["plank", 0.6], ["nails", 0.3], ["saw", 0.2], ["hammer", 0.15]],
  tools:    [["patchkit", 0.25], ["rope", 0.3], ["pipe", 0.15], ["sheetmetal", 0.2], ["hammer", 0.7], ["nails", 0.8], ["screws", 0.7], ["plank", 0.5], ["battery", 0.3], ["saw", 0.55], ["lock", 0.3], ["crowbar", 0.3], ["bat", 0.25], ["axe", 0.2], ["screwdriver", 0.4], ["flashlight", 0.2], ["bucket", 0.3], ["rod", 0.15], ["fishtrap", 0.15], ["generator", 0.08], ["esaw", 0.03],
             ["shovel", 0.3], ["soil", 0.2], ["seed_potato", 0.07], ["seed_carrot", 0.07], ["seed_tomato", 0.07], ["manual_farm", 0.12], ["manual_carp", 0.08], ["manual_mech", 0.05]],
  // Town buildings.
  grocery:  [["potato", 0.2], ["carrot", 0.2], ["tomato", 0.15], ["seed_tomato", 0.03], ["bread", 0.35], ["apple", 0.35], ["rawmeat", 0.25], ["canned", 0.6], ["chips", 0.5], ["energy", 0.35], ["soda", 0.3], ["water", 0.35], ["canned", 0.3], ["manual_farm", 0.06]],
  pharmacy: [["bandage", 0.6], ["pills", 0.6], ["medkit", 0.2], ["bandage", 0.3], ["sewing", 0.15], ["antibiotics", 0.25], ["manual_aid", 0.25]],
  medcab:   [["bandage", 0.5], ["pills", 0.4], ["medkit", 0.3], ["antibiotics", 0.15]],
  // Hardware store: the place for tools, nails, saws and door locks.
  hardware: [["dynamite", 0.05], ["carbattery", 0.1], ["repairkit", 0.15], ["jack", 0.15], ["gloves", 0.25], ["rope", 0.35], ["pipe", 0.2], ["sheetmetal", 0.3], ["nails", 0.7], ["screws", 0.6], ["hammer", 0.4], ["saw", 0.35], ["lock", 0.4], ["lock", 0.2], ["plank", 0.5], ["plank", 0.3], ["battery", 0.3], ["axe", 0.2], ["crowbar", 0.25], ["screwdriver", 0.4], ["flashlight", 0.35], ["lighter", 0.3], ["bucket", 0.35], ["rod", 0.2], ["fishtrap", 0.2], ["generator", 0.12], ["townmap", 0.2], ["esaw", 0.06],
             ["shovel", 0.35], ["soil", 0.3], ["seed_potato", 0.11], ["seed_carrot", 0.11], ["seed_tomato", 0.11], ["manual_carp", 0.3], ["manual_farm", 0.2], ["manual_mech", 0.15], ["manual_fish", 0.1]],
  office:   [["battery", 0.3], ["pills", 0.2], ["chips", 0.3], ["water", 0.2], ["energy", 0.2], ["radio", 0.15], ["townmap", 0.2], ["manual_mech", 0.08], ["manual_farm", 0.08], ["manual_carp", 0.08], ["manual_aid", 0.08], ["manual_fish", 0.06]],
  army:     [["canned", 0.5], ["water", 0.4], ["bandage", 0.4], ["medkit", 0.2], ["armyjkt", 0.25], ["armyboots", 0.25], ["helmet", 0.2], ["vest", 0.12], ["ammo556", 0.35],
             ["ammo9", 0.25], ["shells", 0.3], ["flashlight", 0.3], ["battery", 0.4], ["radio", 0.12], ["armybag", 0.08], ["grenade", 0.05], ["rifle", 0.04], ["townmap", 0.2], ["energy", 0.3]],
  gunrack:  [["pistol", 0.5], ["ammo9", 0.7], ["ammo9", 0.35], ["shotgun", 0.12], ["shells", 0.35], ["flashlight", 0.25]],   // 25 Nov: police armoury
  armory:   [["shells", 0.6], ["ammo556", 0.6], ["ammo9", 0.5], ["grenade", 0.2], ["dynamite", 0.15]],
  police:   [["wintercoat", 0.12], ["gloves", 0.2], ["policejkt", 0.25], ["cap_4", 0.2], ["bandage", 0.4], ["medkit", 0.25], ["battery", 0.4], ["canned", 0.2], ["armybag", 0.1],
             ["pistol", 0.06], ["shotgun", 0.04], ["ammo9", 0.2], ["shells", 0.12], ["lock", 0.1], ["flashlight", 0.35], ["axe", 0.06], ["radio", 0.3], ["townmap", 0.2]],
  locker:   [["chips", 0.4], ["soda", 0.3], ["energy", 0.3], ["battery", 0.2], ["pills", 0.15], ["schoolbag", 0.15], ["manual_mech", 0.12], ["manual_farm", 0.12], ["manual_carp", 0.12], ["manual_aid", 0.12], ["manual_fish", 0.1]],
  // Street bins, dumpsters behind shops, rubble of ruined houses.
  bin:      [["chips", 0.25], ["soda", 0.2], ["water", 0.12], ["canned", 0.12], ["bandage", 0.08], ["battery", 0.12], ["nails", 0.15]],
  dumpster: [["glassbottle", 0.3], ["canned", 0.3], ["chips", 0.4], ["water", 0.25], ["plank", 0.35], ["nails", 0.3], ["screws", 0.25], ["pills", 0.1], ["hikingbag", 0.04]],
  rubble:   [["plank", 0.7], ["plank", 0.4], ["nails", 0.4], ["screws", 0.3], ["hammer", 0.12], ["saw", 0.06], ["canned", 0.15], ["medkit", 0.05], ["hikingbag", 0.03]],
  pump:     [["fuel", 0.9], ["fuel", 0.5]],
  casino:   [["lighter", 0.4], ["soda", 0.4], ["water", 0.3], ["flashlight", 0.3], ["battery", 0.35], ["energy", 0.3], ["pistol", 0.08], ["ammo9", 0.25], ["radio", 0.1], ["townmap", 0.25], ["glassbottle", 0.3]],   // the cashier cage and security room
  // Supply drops the radio tells you about: the best loot in town, if you get there first.
  airdrop:  [["pipebomb", 0.15], ["dynamite", 0.1], ["serum", 0.12], ["antibiotics", 0.5], ["medkit", 0.8], ["canned", 0.9], ["canned", 0.7], ["water", 0.9], ["water", 0.6], ["energy", 0.6], ["battery", 0.6],
             ["ammo9", 0.6], ["shells", 0.4], ["pistol", 0.3], ["shotgun", 0.15], ["armybag", 0.12], ["sewing", 0.3], ["townmap", 0.3]],
};

export const containers = [];

export function addContainer(minX, minZ, maxX, maxZ, kind, label) {
  const c = { minX, minZ, maxX, maxZ, x: (minX + maxX) / 2, z: (minZ + maxZ) / 2, kind, label, items: null };
  containers.push(c);
  return c;
}

// Distance from a point to the edge of a container's footprint.
export function reach(c, x, z) {
  const dx = Math.max(c.minX - x, 0, x - c.maxX), dz = Math.max(c.minZ - z, 0, z - c.maxZ);
  return Math.hypot(dx, dz);
}

export function nearestContainer(x, z, maxDist, lv = 0) {
  let best = null, bd = maxDist;
  for (const c of containers) {
    if ((c.lv || 0) !== lv) continue;
    const d = reach(c, x, z);
    if (d < bd) { bd = d; best = c; }
  }
  return best ? { c: best, d: bd } : null;
}

// Bad-luck protection (17 Nov): things you were told you need ("Need: 🪚 Saw") are "wanted". Every search of a
// place that could hold one and didn't makes the next such search likelier (+40% of the chance each time, up to
// 4x); found = back to normal. main.js fills luck.want and luck.has.
export const luck = { want: new Set(), miss: {}, has: () => false };
export function wantItems(ids) { for (const id of ids) if (ITEMS[id] && !luck.has(id)) luck.want.add(id); }

// Contents are decided the first time someone looks inside. c.must: always there (one saw and hammer per hardware
// store and auto shop, set by world.js).
// 20 Nov: the developer's loot settings (tune.js): everything, and weapons and ammo on top.
const lootMul = (id) => { const it = ITEMS[id]; return tune.loot * (it && (it.gun || it.melee || it.throw || it.pack) ? tune.weapons : 1); };
const MANY = new Set(["airdrop", "armory"]), ONE_EMPTY = 0.3;
export function open(c) {
  if (!c.items) {
    const table = TABLES[c.kind] || [];
    for (const id of [...luck.want]) if (luck.has(id)) { luck.want.delete(id); delete luck.miss[id]; }
    const mul = (id) => (luck.want.has(id) ? Math.min(4, 1 + 0.4 * (luck.miss[id] || 0)) : 1);
    c.items = table.filter(([id, p]) => Math.random() < p * mul(id) * lootMul(id)).map(([id]) => (id === "anycloth" ? anyCloth() : id === "anywinter" ? anyWinter() : id));
    // 24 Nov: one thing per place (about 40% hold nothing). Supply drops and the army armoury stay full: they are the big finds.
    if (!MANY.has(c.kind)) c.items = Math.random() < ONE_EMPTY || !c.items.length ? [] : [c.items[(Math.random() * c.items.length) | 0]];
    if (c.must) for (const id of c.must) if (!c.items.includes(id)) c.items.push(id);
    for (const id of luck.want) {
      if (!table.some(([t]) => t === id)) continue;
      if (c.items.includes(id)) delete luck.miss[id]; else luck.miss[id] = (luck.miss[id] || 0) + 1;
    }
  }
  return c.items;
}

// 4. Where to look for things you need (shown with "Need: ...").
export const WHERE = {
  grenade: "the army checkpoint armoury by the stadium, dead soldiers", dynamite: "hardware stores (rare), the army armoury, supply drops", rpg: "the army checkpoint armoury by the stadium", rocket: "the army checkpoint armoury by the stadium",
  saw: "tool benches, sheds, wood piles, hardware & auto shops", esaw: "hardware stores, auto shops, tool benches (rare)", hammer: "tool benches, sheds, kitchens, hardware & auto shops",
  nails: "hardware stores, tool benches, wood piles, dumpsters", plank: "wood piles, rubble, dumpsters, hardware stores",
  lock: "hardware stores, tool benches, auto shops", screwdriver: "auto shops, hardware stores, tool benches, closets",
  screws: "auto shops, hardware stores, car wrecks", lighter: "bars, kitchens, hardware stores", shovel: "tool benches, hardware stores",
  fuel: "gas pumps, auto shops, cars", carbattery: "auto shops, car wrecks", rope: "hardware stores, tool benches",
  sewing: "pharmacies, laundromats, closets",
  manual_mech: "auto shops, school lockers, offices, car glove boxes", manual_farm: "sheds, tool benches, hardware stores, school lockers",
  manual_carp: "hardware stores, sheds, school lockers, offices", manual_aid: "pharmacies, school lockers, offices", manual_fish: "hardware stores, school lockers, closets", antibiotics: "pharmacies, medicine cabinets, supply drops", serum: "supply drops (📻 radio), dead soldiers",
};
export function needText(ids) {
  wantItems(ids);
  const where = ids.filter((id) => WHERE[id]).slice(0, 2).map((id) => `${ITEMS[id].icon} ${WHERE[id]}`);
  return "Need: " + ids.map((id) => `${ITEMS[id].icon} ${ITEMS[id].name}`).join(", ") + (where.length ? `. Look in: ${where.join(" · ")}` : "");
}

// Roll a loot list once: each [item, chance] comes up on its own. `mul` scales every chance.
export function roll(list, mul = 1) { return list.filter(([, p]) => Math.random() < p * mul).map(([id]) => (id === "anycloth" ? anyCloth() : id === "anywinter" ? anyWinter() : id)); }

// Ammo comes in boxes of several rounds; everything else is one.
export function packSize(id) {
  const p = ITEMS[id].pack;
  return p ? p[0] + Math.floor(Math.random() * (p[1] - p[0] + 1)) : 1;
}

export const CAPACITY = 12;   // kg in the starting (old) backpack

export function weight(inv) {
  let kg = 0;
  for (const [id, n] of inv) kg += ITEMS[id].kg * n;
  return kg;
}

// Move what fits from the container into the backpack. Returns [taken, leftOver].
// `onBag(id)` is called for a backpack: it returns true if the player puts it on (a bigger one); a smaller one is left behind.
export function take(c, inv, cap = CAPACITY, onBag = () => false) {
  const taken = [], left = [], skipped = [];
  for (const id of open(c)) {
    if (ITEMS[id].bag) { (onBag(id) ? taken : skipped).push(id); continue; }
    if (weight(inv) + ITEMS[id].kg > cap + 1e-6) { left.push(id); continue; }
    inv.set(id, (inv.get(id) || 0) + packSize(id));
    taken.push(id);
  }
  c.items = left;
  return [taken, left, skipped];
}
