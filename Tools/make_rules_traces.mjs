// Records how the web build's rules play a set of programs, as a fixture the Swift rules are tested
// against (Tests/RulesTests/WebTraces.swift).
//
//     node Tools/make_rules_traces.mjs <web project> > PatchworkDispatch.swiftpm/Tests/RulesTests/WebTraces.swift
//
// For each level it plays the built-in solution, random programs, and the solution with a few cards
// changed, the way the web game plays them (src/game.js advance): a program with a loop or Stitch
// problem is not run, and a run that ends without a win gets the "Program ended" message. The web
// build runs Loop and End loop cards as steps of their own; the Swift rules unroll loops instead, so
// those steps are left out of the trace.
import path from "node:path";
import { pathToFileURL } from "node:url";

const web = process.argv[2];
if (!web) {
  console.error("usage: node Tools/make_rules_traces.mjs <web project>");
  process.exit(1);
}
const load = (file) => import(pathToFileURL(path.resolve(web, "src", file)).href);
const P = await load("puzzle.js");
const T = await load("terraces.js");

const palettes = {
  garden: P.commands, canal: P.canalCommands, meadow: P.meadowCommands,
  terraces: P.terraceCommands, crates: P.commands,
};
const solutions = {
  garden: [["move", "move", "pick", "move", "left", "move", "move", "left", "move", "drop"], []],
  canal: [["move", "pick", "left", "move", "right", "lever", "move", "move", "move", "left", "move", "move", "left", "move", "drop"], []],
  meadow: [["move", "pick", "loop3", "left", "move", "right", "move", "endloop", "left", "move", "drop"], []],
  terraces: [["move", "pick", "right", "stitch", "left", "stitch", "right", "stitch", "drop"], ["move", "left", "move", "right", "move", "move"]],
  crates: ["move move left move pick move move left move left move move right move left move left move move move move move move drop".split(" "), []],
};
const PROGRAMS_PER_KIND = 24;

let seed = 20261201;
const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
const below = (n) => Math.floor(random() * n);
const pick = (list) => list[below(list.length)];

/** A plain card from the palette: Move half the time, otherwise any card that is not a loop card. */
function card(keys) {
  const plain = keys.filter((k) => k !== "loop" && k !== "endloop");
  return random() < 0.5 ? "move" : pick(plain);
}

function randomQueue(keys, max, inRoutine) {
  const usable = inRoutine ? keys.filter((k) => k !== "stitch") : keys;
  const loops = usable.includes("loop");
  const queue = [];
  const length = 1 + below(max);
  while (queue.length < length) {
    const roll = random();
    if (loops && roll < 0.12 && length - queue.length >= 3) {
      queue.push(`loop${2 + below(4)}`);
      for (let i = 1 + below(2); i > 0; i--) queue.push(card(usable));
      queue.push("endloop");
    } else if (loops && roll < 0.15) {
      queue.push(pick(["endloop", `loop${2 + below(4)}`])); // usually leaves a loop problem
    } else {
      queue.push(card(usable));
    }
  }
  return queue;
}

function mutate(queue, keys, inRoutine) {
  const usable = (inRoutine ? keys.filter((k) => k !== "stitch") : keys).filter((k) => k !== "loop" && k !== "endloop");
  const out = [...queue];
  for (let edits = 1 + below(3); edits > 0; edits--) {
    const at = below(out.length + 1);
    switch (below(4)) {
      case 0: if (at < out.length && !/loop/.test(out[at])) out[at] = pick(usable); break;
      case 1: out.splice(at, 0, pick(usable)); break;
      case 2: if (at < out.length && !/loop/.test(out[at])) out.splice(at, 1); break;
      default: if (at + 1 < out.length) [out[at], out[at + 1]] = [out[at + 1], out[at]];
    }
  }
  return out;
}

function play(level, main, routine) {
  const terraces = level.id === "terraces";
  const problem = terraces ? T.checkStitch(main, routine, P.checkProgram) : P.checkProgram(main);
  if (problem) return { problem };
  const flat = terraces ? T.flatten(main, routine) : main.map((cmd) => ({ cmd }));
  let sim = P.initial(level);
  const steps = [];
  while (sim.result === "ready" && sim.ip < flat.length && steps.length < 400) {
    const cmd = flat[sim.ip].cmd;
    sim = P.execute(sim, cmd, level);
    if (sim.result === "ready" && sim.ip === flat.length) {
      sim = { ...sim, message: "Program ended before delivery. Edit it or reset to try again." };
    }
    if (P.loopCount(cmd) || cmd === "endloop") continue;
    steps.push([
      cmd, sim.x, sim.z, Math.round(-sim.angle / (Math.PI / 2)), sim.load, sim.result, sim.message,
      sim.bridgeDown ? 1 : 0,
      (sim.crates ?? []).map((c) => (c ? c.join(",") : "-")).join(" "),
      [...(sim.filled ?? [])].sort().join(" "),
    ]);
  }
  return { steps, result: sim.result, message: sim.message };
}

const cases = [];
for (const [id, level] of Object.entries(P.levels)) {
  const keys = Object.keys(palettes[id]);
  const limit = level.limit ?? 40;
  const [solution, solutionRoutine] = solutions[id];
  const programs = [["solution", solution, solutionRoutine]];
  for (let i = 0; i < PROGRAMS_PER_KIND; i++) {
    programs.push(["random", randomQueue(keys, Math.min(limit, 20), false), level.routineLimit ? randomQueue(keys, level.routineLimit, true) : []]);
    programs.push(["changed", mutate(solution, keys, false), level.routineLimit ? (random() < 0.5 ? mutate(solutionRoutine, keys, true) : solutionRoutine) : []]);
  }
  for (const [kind, main, routine] of programs) {
    cases.push({ level: id, kind, main: main.join(" "), routine: routine.join(" "), ...play(level, main, routine) });
  }
}

const json = JSON.stringify(cases);
process.stdout.write(`// Generated by Tools/make_rules_traces.mjs from the web build's rules. Do not edit.
//
// Each case is a program the web build played: its level, main queue and routine (space-separated
// command keys), then either the loop or Stitch problem it reported, or every step it took as
// [command, x, z, heading, load, result, message, bridgeDown, crates, filled] and how the run ended.

let webTracesJSON = #"""
${json}
"""#
`);
console.error(`${cases.length} cases, ${cases.reduce((n, c) => n + (c.steps?.length ?? 0), 0)} steps, ${cases.filter((c) => c.result === "won").length} wins, ${cases.filter((c) => c.problem).length} with problems`);
