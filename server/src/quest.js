// 24 Nov: locked places and the things that open them, like in Resident Evil. Data first: add a town by adding rows.
// A lock is on every door of one building (found by its sign and corner). It opens with:
//   key:   a key you picked up (quest pickups below: a gold glint, E to take, it goes in your journal, weighs nothing)
//   code:  typed on a keypad; the code is written somewhere (a note you find)
//   tool:  an item from your backpack (the crowbar pries a garage open: slow and loud)
//   needs: things you must have found first (ids in quest.have), e.g. "f_radio" once you heard the radio
// Locks without a house (gates, the rockslide) are story.js blockers; a pickup next to them opens them (`opens`).
// Pickups can be locked the same way (a safe with a code, a cupboard to pry, a cabinet with no power), can give real
// items (`give`), take things you had (`takes`), or run a special scene (`fn`: radio, levers, charger, heli...).
// Each player has their own keys and notes and their own list of what they unlocked (saved with the character).
// `ch`: only counts while you play that story chapter (quest.ch); for everyone else that lock is open and the pickup
// isn't there. Rows without `ch` are always on (Hometown).
// Hometown chain: crowbar (any hardware store) -> GARAGE -> police key -> POLICE -> duty officer's note -> ARMS STORE code.
// Chapter 1 "The Broadcast" (The City, Mining Town, Farm Village): see PROJECT_MAP.md for the whole chain.

export const LOCKS = [
  { id: "ht_garage", town: "Hometown", house: ["GARAGE", 69], name: "Garage roller door", tool: "crowbar", toolText: "🔧 Jammed shut. A crowbar could pry it open", time: 4 },
  { id: "ht_police", town: "Hometown", house: ["POLICE", 52], name: "Police station", key: "key_police", keyText: "🗝 Locked. Needs the police station key" },
  { id: "ht_arms", town: "Hometown", house: ["ARMS STORE", 194], name: "Arms store", code: "4719", codeText: "🔢 A keypad: 4 digits" },
  // ---- Chapter 1 ----
  { id: "c1_hotel", ch: 1, town: "The City", house: ["PREMIER HOTEL", -2249], name: "Hotel door (your barricade)", needs: [], how: "you pull the barricade off",   // 9 Dec: the intro already plays the broadcast: you can go straight out
    needText: "🪵 You barricaded this door last night" },
  { id: "c1_base", ch: 1, town: "The City", name: "Army base gate", key: "key_base", keyText: "🔒 ARMY BASE. A heavy padlock. The colonel has the key" },
  { id: "c1_rock", ch: 1, town: "The City", name: "Rockslide on the west road" },
  // 5 Dec: the fuse is in the Army Vehicle Depot's stores (Mining Town, the industrial estate). Maj. Bryn Davies has the key.
  { id: "c1_depot", ch: 1, town: "Mining Town", house: ["ARMY VEHICLE DEPOT", -3887], name: "Army Vehicle Depot", key: "key_depot", keyText: "🔒 ARMY VEHICLE DEPOT. Steel doors, an army padlock. The depot commander has the key" },
  { id: "c1_shed", ch: 1, town: "Farm Village", house: ["FARM SHOP", -3716], name: "Farm shop", code: "2214", codeText: "🔢 A keypad on the farm shop door: 4 digits" },   // 3 Dec: a can of fuel for the charger's generator (the machinery shed went with the outer ring)
  // 3 Dec: the garage shutter is electric and the village power is off. Trying it gives Tom's diary page (taped to it),
  // which sends you to the substation by the east road (the feeder panel there: fn "feeders" gives f_vpower).
  { id: "c1_garage", ch: 1, town: "Farm Village", house: ["VILLAGE GARAGE", -3675], name: "Garage shutter", needs: ["f_vpower"], how: "the shutter rolls up", note: "c1_diary",
    needText: "⚡ An electric shutter, and the village has no power. A page from Tom's diary is taped to it" },
  // 3 Dec (small village, no school): the flight manual is in the Meadow Farm farmhouse; its key hangs in the stables.
  { id: "c1_farmhouse", ch: 1, town: "Farm Village", house: ["MEADOW FARM", -3716], name: "Meadow Farm farmhouse", key: "key_farm", keyText: "🔒 The farmhouse is locked. The key must be somewhere on the farm... or with the horses" },
];

// Things to find. `in`: inside which building (its middle, nudged by dx, dz), or x, z on the map (story.js fills in
// the spots of the gates, the rockslide and the helicopters).
const C = 1;
export const PICKS = [
  { id: "key_police", in: ["GARAGE", 69], dx: -3, dz: 1, kind: "key", icon: "🗝", name: "Police station key",
    text: "A brass key on a red tag: POLICE STATION, FRONT DOOR. Someone left it in the patrol car's glovebox." },
  { id: "note_arms", in: ["POLICE", 52], dx: 3, dz: -2, kind: "note", icon: "📝", name: "Duty officer's note",
    text: "Army changed the arms store keypad again: 4719. Do NOT write it down. (Too late.) Sgt. Hale" },

  // ---- Chapter 1 · The City ----
  { id: "c1_radio", ch: C, in: ["PREMIER HOTEL", -2249], spot: "radioSpot", lv: 1, kind: "key", icon: "📻", name: "Emergency radio", prop: "radio", give: [["radio", 1]], gives: ["f_radio"],   // 9 Dec: take it with you; Listen in the backpack
    text: "A wind-up emergency radio. In your backpack: Listen, any time." },
  { id: "c1_map1", ch: C, in: ["PREMIER HOTEL", -2249], spot: "receptionSpot", prop: "none", gy: 1.2, sy: 1.16, kind: "note", icon: "🗺", name: "City tourist map (torn half)", pins: "heli",
    text: "Half of the hotel's tourist map of the City, torn across the middle. 'HELIPAD - city tours' is printed by the army camp north of the centre." },
  { id: "c1_crowbar", ch: C, in: ["TYRES & EXHAUSTS", -1892], kind: "use", icon: "🔧", name: "Crowbar", prop: "toolbox", give: [["crowbar", 1]],
    text: "A long crowbar from the tyre bay. Good for doors, toolboxes and heads." },
  { id: "c1_map2", ch: C, in: ["POLICE HEADQUARTERS", -2174], dx: -7, dz: 3, kind: "note", icon: "🗺", name: "City tourist map (other half)", pins: "map",
    text: "The other half of the tourist map, on the front desk. On the back, in police marker: ARMY BASE off the south road, an arrow down the south road to the MINES. The west road to the FARM is crossed out: 'ROCKSLIDE'." },
  { id: "c1_duty", ch: C, in: ["POLICE HEADQUARTERS", -2174], dx: -9, dz: -4, kind: "note", icon: "📋", name: "Duty board", prop: "board",
    text: "Lobby duty board. Under 'Chief Ward' in marker: PC LOGIN 3852. 'Stop forgetting it, sir.'" },
  { id: "c1_chief", ch: C, in: ["POLICE HEADQUARTERS", -2174], dx: 8, dz: -4, kind: "note", icon: "📁", name: "Chief's computer", prop: "computer", code: "3852", pc: "CHIEF C. WARD",
    lockText: "💻 The chief's computer. It wants a password", pins: "reed",
    text: "Army liaison: Col. J. Reed. Base keys kept in his liaison office, CITY HALL, ground floor. 'Locked desk. He keeps the desk key in the tool box, of all places.'" },
  { id: "c1_toolbox", ch: C, in: ["CITY HALL", -2118], dx: -12, dz: 2, kind: "key", icon: "🗝", name: "Desk key", prop: "strongbox", tool: "crowbar", time: 3,
    lockText: "🔒 Reed's army strongbox. Hardened steel: the dents show bullets just bounce off. Pry the hasp off with a crowbar (TYRES & EXHAUSTS has one)", text: "Under a pistol cleaning kit: a small key, 'DESK'." },
  { id: "c1_reed", ch: C, in: ["CITY HALL", -2118], dx: -10.3, dz: 2, kind: "note", icon: "🗝", name: "Army base key + Reed's note", key: "c1_toolbox",
    lockText: "🔒 Reed's desk. Locked. The desk key is in his toolbox, here in the office", gives: ["key_base"],
    pins: "office",
    text: "A heavy key, 'BASE GATE'. And a note: 'Armoury code changed. First half 58. Second half on my desk in the BASE OFFICE, inside the army base south of the city, by the armoury.'" },
  { id: "c1_gate_base", ch: C, kind: "use", icon: "🔓", name: "Army base gate", opens: "c1_base", key: "key_base", lockText: "🔒 ARMY BASE. A heavy padlock. The colonel has the key" },
  { id: "c1_office", ch: C, in: ["BASE OFFICE", -1960], kind: "note", icon: "📝", name: "Colonel's desk note",
    text: "Sticky note on the colonel's screen: '...26'. With Reed's half: 58 then 26." },
  { id: "c1_armoury", ch: C, in: ["ARMOURY", -1925], kind: "use", icon: "🔫", name: "Armoury locker", prop: "cabinet", code: "5826",
    lockText: "🔢 Armoury locker: 4 digits", give: [["rpg", 1], ["rocket", 4], ["rifle", 1], ["ammo556", 30]],
    text: "A rocket launcher with 4 rockets, a rifle and ammo." },
  // 3 Dec: the road west is cleared with the army's dynamite (base office) and a lighter. It is a journal item, not a
  // weapon: it only goes off at the rockslide (story.js rock).
  { id: "c1_dynamite", ch: C, in: ["BASE OFFICE", -1960], dx: 3, dz: -2, kind: "key", icon: "🧨", name: "Army dynamite (road clearance)",
    text: "A crate marked 'ROAD CLEARANCE - WEST ROAD'. Dynamite with fuse cord, but nothing to light it. Pinned to it: 'Hale, bring your lighter back. It's on your desk at POLICE HQ.' (Only for the rockslide.)" },
  { id: "c1_lighter", ch: C, in: ["POLICE HEADQUARTERS", -2174], dx: -9, dz: 1, kind: "key", icon: "🔥", name: "Sgt. Hale's lighter", prop: "none", give: [["lighter", 1]],
    text: "A brass petrol lighter, engraved 'H'. It still lights." },
  { id: "c1_rock", ch: C, kind: "use", icon: "🪨", name: "Rockslide", fn: "rock", needs: ["c1_dynamite"],
    lockText: "🪨 Rocks the size of cars block the road west. Dynamite would clear it: the army keeps some in the BASE OFFICE. And you'll need a lighter" },

  // ---- Mining Town ---- 5 Dec: the pilot, Capt. Rees, lies dead in the Miners Arms with the ignition key. His kneeboard:
  // the spare fuse is at the Army Vehicle Depot, and Bryn (its commander) was meeting him here. The Gazette on a table
  // shows Bryn and Meg at their red door on Chapel Row; the chemist's bag says No. 7. On their kitchen table, Bryn's
  // letter to Meg (bitten; the key is in Dad's snap tin in the coal bunker). The tin: the depot key. The depot: the fuse.
  { id: "c1_ignkey", ch: C, in: ["THE MINERS ARMS", -3512], dx: 3, dz: 2, kind: "part", icon: "🔑", name: "Ignition key", prop: "pilot",
    text: "In the dead pilot's hand, still clutched: a helicopter ignition key on a red fob, 'G-HELI · REES AVIATION'. Part 2 of 4." },
  { id: "c1_kneeboard", ch: C, in: ["THE MINERS ARMS", -3512], dx: 1.9, dz: 2.8, kind: "note", icon: "📋", name: "Pilot's kneeboard", prop: "none", sy: 0.055,
    text: "Strapped to his leg, the pilot's kneeboard. Pencil notes: G-HELI grounded. F3 main bus fuse blown, no spare at the pad. Bryn says the ARMY VEHICLE DEPOT here has them (same as the Lynx). Bryn has the depot key. Meet him at the Arms, 18:00. 18:40. 19:30. Where is he?" },
  { id: "c1_news", ch: C, in: ["THE MINERS ARMS", -3512], spot: "tableSpot", kind: "note", icon: "📰", name: "Blackrock Gazette", prop: "none", sy: 0.76,
    text: "Last week's Blackrock Gazette, folded open at page 5. GALA DAY: 'Maj. Bryn Davies, commander of the Army Vehicle Depot, and his wife Meg on their doorstep on Chapel Row, by Bethel Chapel, where Meg has done the chapel flowers for 30 years.' The photo: the two of them at a red front door." },
  { id: "c1_bag", ch: C, in: ["CHEMIST", -3478], dx: 0.6, dz: 0.4, kind: "note", icon: "💊", name: "Prescription bag", prop: "none", sy: 0.04,
    text: "A paper prescription bag waiting to be collected, dropped on the floor: 'MR B. DAVIES · 7 CHAPEL ROW · BLACKROCK'." },
  { id: "c1_letter", ch: C, in: ["7 CHAPEL ROW", -3706], spot: "tableSpot", kind: "note", icon: "✉", name: "Bryn's letter to Meg", prop: "none", sy: 0.755,
    text: "A letter on the kitchen table, in a shaky hand. It is to Meg, from Bryn." },
  { id: "c1_tin", ch: C, in: ["7 CHAPEL ROW", -3706], spot: "bunker", kind: "key", icon: "🥫", name: "Snap tin", prop: "none", sy: 0.98, inner: "key_depot",   // 5 Dec: take the tin, open it in the backpack (Keys & clues), take the key
    text: "Pushed down in the coal, a dented oval snap tin, its lid shut tight. Scratched in the lid: B.D. Something rattles inside.",
    open: ["🥫", "Snap tin", "You prise the lid open. Inside: brass pit tokens stamped BLACKROCK COLLIERY 1147, and a heavy key on a green tag: 'MOD · VEHICLE DEPOT · MAIN DOOR'."],
    look: ["🗝", "Army depot key", "A heavy brass key on a green army tag: 'MOD · VEHICLE DEPOT · MAIN DOOR'. It was in the snap tin from the coal bunker at 7 Chapel Row."] },
  { id: "c1_fuse", ch: C, in: ["ARMY VEHICLE DEPOT", -3887], dx: 9.5, dz: -5.6, kind: "part", icon: "🔌", name: "Fuse", prop: "stores",
    text: "From the stores cage, a box: 'FUSE, MAIN BUS, 150 A · LYNX / R44'. One left. Part 1 of 4 for the helicopter." },
  // looks only (no E): the pilot's cap on the pub step, his car at the kerb, the pub's lit window
  { id: "c1_cap", ch: C, in: ["THE MINERS ARMS", -3512], spot: "capSpot", deco: true, prop: "cap" },
  { id: "c1_car", ch: C, in: ["THE MINERS ARMS", -3512], spot: "carSpot", deco: true, prop: "reescar" },
  { id: "c1_lit", ch: C, in: ["THE MINERS ARMS", -3512], spot: "winSpot", deco: true, prop: "litwin" },

  // ---- Farm Village ----
  { id: "c1_feed", ch: C, in: ["RIDING STABLES", -3828], kind: "note", icon: "📋", name: "Feed sheet", prop: "board",
    text: "'Farm shop code for the hay: 2214. Lock it, the Morgans keep taking our bales.'" },
  { id: "c1_fuelcan", ch: C, in: ["FARM SHOP", -3716], kind: "key", icon: "⛽", name: "Can of fuel", prop: "none", give: [["fuel", 1]],
    text: "A full red jerrycan. Enough for the garage generator." },
  // 3 Dec: the helicopter's battery is at the village garage (the logbook at the helipad says so): Tom fixes batteries.
  { id: "c1_mech", ch: C, in: ["VILLAGE GARAGE", -3675], dx: -3, kind: "note", icon: "📋", name: "Tom's job board", prop: "board",
    text: "'G-HELI battery: flat. On the charger. Generator's DRY. Fuel can in the FARM SHOP (code on the stables feed sheet).'" },
  { id: "c1_charger", ch: C, in: ["VILLAGE GARAGE", -3675], kind: "use", icon: "🔋", name: "Battery charger (G-HELI battery)", prop: "charger", fn: "charger" },
  // 3 Dec: the substation chain. Diary (from the garage shutter) → substation hut: booklet + fault log → feeder panel.
  { id: "c1_diary", ch: C, kind: "note", icon: "📔", name: "Tom's diary page", pins: "sub",
    text: "'Day 12. Power's out across the village again. The SUBSTATION by the east road tripped. Shutter's dead, the G-HELI battery is stuck inside on the charger. Walk up and reset it, the booklet's in the hut.'" },
  { id: "c1_sub_book", ch: C, kind: "note", icon: "📘", name: "Operator's booklet", prop: "desk",
    text: "'RESTART AFTER A TRIP: 1. Switch ALL feeders OFF. 2. Close the MAIN breaker. 3. Switch the feeders back ON, one at a time. Never close a feeder with a fault on it.'" },
  { id: "c1_sub_log", ch: C, kind: "note", icon: "📋", name: "Fault log", prop: "board",
    text: "'Day 12, 03:10. Main tripped. FEEDER 3 (Mill Lane): cable fault, burnt through. Do NOT re-close F3 until the cable is replaced.'" },
  { id: "c1_feeders", ch: C, kind: "use", icon: "⚡", name: "Substation switch panel", prop: "switchgear", fn: "feeders", gives: ["f_vpower"] },
  { id: "c1_farmkey", ch: C, in: ["RIDING STABLES", -3828], dx: 5, dz: 2, kind: "key", icon: "🗝", name: "Farmhouse key", prop: "cabinet", gives: ["key_farm"],
    text: "In the tack room, on a hook by the saddles. The tag: 'MEADOW FARM · house'. The farmer's brother flies the charter helicopter." },
  { id: "c1_manual", ch: C, in: ["MEADOW FARM", -3716], dx: 3, dz: -2, kind: "part", icon: "📘", name: "Flight manual",
    text: "On the farmer's desk: 'R44 Pilot's Operating Handbook', a gift from his brother, the charter pilot. Part 4 of 4." },

  // ---- the helipad ----
  // 3 Dec: the pilots' logbook, on a table by the helicopters: where the battery went, and a road map with an X.
  { id: "c1_log", ch: C, kind: "note", icon: "📒", name: "Pilot's logbook + road map", prop: "desk", pins: "farm",
    text: "Charter logbook, G-HELI. Pilot: Capt. D. Rees, Rees Aviation, Blackrock. Last entry: 'Battery dead again. Took it to Tom at the VILLAGE GARAGE in FARM VILLAGE (the west road out of the City). He fixes batteries.' Folded inside: a road map of the region, towns only. A red X on Farm Village: GARAGE." },
  // 3 Dec: the village map, at the post office: the whole of Farm Village on your map.
  { id: "c1_vmap", ch: C, in: ["VILLAGE STORES & POST OFFICE", -3800], kind: "note", icon: "🗺", name: "Farm Village map", prop: "desk",
    text: "A tourist map of Farm Village from the post office counter: the green, the garage, the farm shop, the riding stables, Meadow Farm and Orchard Row." },
  { id: "c1_heli", ch: C, kind: "use", icon: "🚁", name: "Helicopter (get in)", fn: "heli", reach: 3.6, prop: "none" },   // 25 Nov: the cockpit panel shows what is wrong (story.js)
];
export const PART_NAMES = { c1_fuse: "🔌 fuse", c1_ignkey: "🔑 ignition key", battery: "🔋 charged battery", c1_manual: "📘 flight manual" };

export const quest = { have: new Set(), open: new Set(), ch: 0 };   // what you carry (keys, notes), what you unlocked, your story chapter
export function questSave() { return { have: [...quest.have], open: [...quest.open], ch: quest.ch }; }
export function questLoad(s) { quest.have = new Set(s?.have || []); quest.open = new Set(s?.open || []); quest.ch = s?.ch || 0;
  if (quest.have.has("explosives")) quest.have.add("c1_dynamite");   // 3 Dec: a save from before: the armoury's charges count as the dynamite
  if (quest.have.has("c1_battery_dead")) quest.have.add("c1_fuelcan");
  if (quest.have.has("c1_quarry")) quest.have.add("c1_ignkey"); }   // 5 Dec: the old quarry-safe key counts as the pilot's
export const pickById = (id) => PICKS.find((p) => p.id === id);
export const live = (r) => !r.ch || r.ch === quest.ch;
export const isOpen = (lock) => quest.open.has(lock.id) || !live(lock);
export const lockById = (id) => LOCKS.find((l) => l.id === id);
// A new run of a chapter: forget what you found and opened in it.
export function questReset(ch) {
  for (const r of [...LOCKS, ...PICKS]) if (r.ch === ch) { quest.open.delete(r.id); quest.have.delete(r.id); for (const g of [...(r.gives || []), ...(r.inner ? [r.inner] : [])]) quest.have.delete(g); }
  quest.have.delete("battery"); quest.have.delete("inst_battery"); quest.have.delete("c1_battery_dead"); quest.ch = ch;
}
