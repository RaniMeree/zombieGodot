// 1 Dec: things left on the ground don't stay forever (both games, offline and online; the server uses this too).
//  - A pile nobody has touched for 15 minutes is cleared (touching = taking or adding anything).
//  - Piles inside your home (a claimed building) are your storage: they never go.
//  - Mission items (what a lock or a story pickup needs, e.g. the crowbar) are never cleared: they stay in the pile.
//  - Rare guns are not lost and not copied: each one goes back into a box somewhere else, 30-60 minutes later,
//    at least 200 m away. So the number of them in the world stays the same.
//  - Everything else (food, ammo, tools, clothes...) is simply gone.
import { ITEMS } from "./loot.js";
import { LOCKS, PICKS } from "./quest.js";

export const PILE_LIFE = 15 * 60 * 1000;
export const RETURN_MIN = 30 * 60 * 1000, RETURN_MAX = 60 * 60 * 1000, RETURN_DIST = 200;

export const MISSION_ITEMS = new Set([...LOCKS, ...PICKS].flatMap((q) => [q.tool, ...(q.needs || [])]).filter((id) => id && ITEMS[id]));
export const isRare = (id) => !!ITEMS[id]?.gun && !id.startsWith("dev");

// What happens to a pile's things when it expires.
export function sortPile(items) {
  const keep = [], rare = [], gone = [];
  for (const id of items || []) (MISSION_ITEMS.has(id) ? keep : isRare(id) ? rare : gone).push(id);
  return { keep, rare, gone };
}
export const returnAt = (now, R = Math.random) => now + RETURN_MIN + R() * (RETURN_MAX - RETURN_MIN);
