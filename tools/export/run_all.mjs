// The whole export, start to end: the start world, the towns and places, the countryside, the places to search.
import { execFileSync } from "node:child_process";
for (const s of ["run_w.mjs", "run_late.mjs", "run_outer.mjs", "run_floors.mjs", "run_cars.mjs"]) {
  console.log(new Date().toISOString().slice(11, 19), "==", s);
  execFileSync("node", [s], { stdio: "inherit" });
}
console.log("ALL EXPORTED");
