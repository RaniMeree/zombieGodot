// The browser game's City (town B), exported like the other towns: squares, doors and
// windows, upstairs floors, containers, cars, bodies and bottles. Each step resumes or
// adds to what is already in export_out.
import { execFileSync } from "node:child_process";
const step = (f, env = {}) => { console.log("==", f); execFileSync("node", [f], { stdio: "inherit", env: { ...process.env, ...env } }); };
step("run_late.mjs");
step("run_floors.mjs");
step("run_loot.mjs");
step("run_cars.mjs");
step("run_bodies.mjs", { ONLY: "B" });
step("run_bottles.mjs", { ONLY: "B" });
console.log("city done");
