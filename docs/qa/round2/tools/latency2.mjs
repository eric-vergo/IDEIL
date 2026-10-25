// QA round 2 latency over the harness HTTP API, default debounce (IDEIL_DEBOUNCE_MS unset).
//   node docs/qa/round2/tools/latency2.mjs <workdir> <built-lakeproj-copy>
// Run from the repo root with a daemon started (`node tests/harness/cli.mjs start ...` once).
// Every figure includes the app's 100 ms tick and this script's ~5 ms polling.
import fs from "fs";
import path from "path";
const ROOT = process.cwd();
const BIN = path.join(ROOT, ".lake/build/bin/ideil");
const [WORK, PROJ] = process.argv.slice(2);
const port = fs.readFileSync(ROOT + "/tests/harness/.port", "utf8").trim();
const base = `http://127.0.0.1:${port}`;
const post = (p, b) => fetch(base + p, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(b) }).then((r) => r.json());
const text = () => fetch(base + "/text").then((r) => r.json());
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const joined = (s) => s.rows.join("\n");
async function waitFor(pred, timeout = 30000) {
  const t0 = performance.now();
  while (performance.now() - t0 < timeout) { const s = await text(); if (pred(s)) return performance.now() - t0; await sleep(5); }
  return NaN;
}
const status = (s) => s.rows[s.rows.length - 1];
const idle = (s) => /(embedded|external) ✓/.test(status(s));
async function start(file, args = [], env = {}, cols = 120, rows = 30) {
  const t0 = performance.now();
  await post("/start", { cmd: BIN, args: [...args, file], cols, rows, env, cwd: ROOT });
  return t0;
}
const med = (a) => { const b = a.filter((x) => !isNaN(x)).sort((x, y) => x - y); return b.length ? Math.round(b[Math.floor(b.length / 2)]) : NaN; };
const fmt = (a) => `[${a.map((x) => Math.round(x)).join(", ")}] median ${med(a)}`;
const out = {};

// 1. key echo (embedded, small file): keystroke -> status bar column changes
fs.writeFileSync(`${WORK}/lat_echo.lean`, "def a := 1\n\n");
await start(`${WORK}/lat_echo.lean`, ["--engine", "embedded"]);
await waitFor(idle);
await post("/keys", { named: ["C-End"] }); await sleep(300);
const echo = [];
for (let i = 0; i < 15; i++) {
  const before = status(await text());
  const t0 = performance.now(); await post("/keys", { text: "x" });
  await waitFor((s) => status(s) !== before, 3000);
  echo.push(performance.now() - t0);
  await sleep(120 + Math.random() * 100);
}
out.echo = fmt(echo);

// 2. open -> first diagnostic (E marker), outside and inside a project, both engines
const te = `${WORK}/lat_te.lean`;
fs.copyFileSync(ROOT + "/tests/fixtures/type_error.lean", te);
const hasE = (s) => s.rows.some((r) => /^ +\d+ E/.test(r));
for (const eng of ["embedded", "external"]) {
  for (const [label, file] of [["tmp", te], ["project", `${PROJ}/Lakeproj/Bad.lean`], ["in IDEIL repo", ROOT + "/tests/fixtures/type_error.lean"]]) {
    const xs = [];
    for (let i = 0; i < 3; i++) { const t0 = await start(file, ["--engine", eng]); await waitFor(hasE); xs.push(performance.now() - t0); await sleep(300); }
    out[`open->diag ${eng} ${label}`] = fmt(xs);
  }
}

// 3. Ctrl-B round trip (built project; Lake replays the cached log)
{
  const xs = [];
  await start(`${PROJ}/Lakeproj/B.lean`, ["--engine", "embedded"]); await waitFor(idle);
  for (let i = 0; i < 3; i++) {
    await post("/keys", { named: ["Esc"] }); await sleep(400);
    const t0 = performance.now(); await post("/keys", { named: ["C-b"] });
    await waitFor((s) => /Build: exit \d+ in/.test(joined(s)), 60000); xs.push(performance.now() - t0);
  }
  out["Ctrl-B -> Build: exit (cached)"] = fmt(xs);
}

// 4. goals pane after a cursor move (B.lean line 8 `exact double_eq m` <-> line 1)
for (const eng of ["embedded", "external"]) {
  const xs = [];
  await start(`${PROJ}/Lakeproj/B.lean`, ["--engine", eng]); await waitFor(idle);
  await post("/keys", { named: ["C-g"] }); await sleep(500);
  for (let i = 0; i < 3; i++) {
    const t0 = performance.now();
    await post("/keys", { named: ["Down", "Down", "Down", "Down", "Down", "Down", "Down", "Right", "Right"] });
    await waitFor((s) => /⊢ m \+ m = 2 \* m/.test(joined(s)), 10000); xs.push(performance.now() - t0);
    await post("/keys", { named: ["C-Home"] });
    await waitFor((s) => !/⊢ m \+ m/.test(joined(s)), 10000); await sleep(300);
  }
  out[`goals after cursor move ${eng}`] = fmt(xs);
}

// 5. interp: appearance after typing an #eval (embedded, guard off)
{
  const f = `${WORK}/lat_interp.lean`;
  fs.writeFileSync(f, "def double (n : Nat) : Nat := 2 * n\n\n");
  const xs = [];
  await start(f, ["--engine", "embedded"], { IDEIL_EVAL_GUARD: "off" }); await waitFor(idle);
  for (let i = 0; i < 3; i++) {
    await post("/keys", { named: ["C-End"] });
    const k = 20 + i;
    const t0 = performance.now(); await post("/keys", { text: `#eval double ${k}` });
    await waitFor((s) => new RegExp(`interp: ${2 * k}`).test(joined(s)), 15000); xs.push(performance.now() - t0);
    await post("/keys", { named: ["Home"] }); await post("/keys", { text: "-- " }); await sleep(800);
    await post("/keys", { named: ["End", "Enter"] }); await sleep(500);
  }
  out["type #eval -> interp: shown"] = fmt(xs);
}
await post("/stop", { keepDaemon: true }).catch(() => {});
console.log(JSON.stringify(out, null, 2));
