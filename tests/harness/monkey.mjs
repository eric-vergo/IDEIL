#!/usr/bin/env node
// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// Random keystroke soak against the real ideil binary, through its own private daemon.
//
//   node tests/harness/monkey.mjs --seconds 30 --seed 1 [--file F] [--cols 120 --rows 40]
//        [--bin ./.lake/build/bin/ideil] [--allow-quit-save] [--no-shot] [--env K=V ...]
//
// Never sends Ctrl-Q / Ctrl-S unless --allow-quit-save. Every 2 s: checks the screen is
// non-empty and the app is alive, samples RSS. Prints a JSON summary at the end and
// exits 0 only if the app is still alive and every check passed (1 otherwise, 2 on an error).
// --seed makes a run repeatable; --rss-log FILE writes the RSS samples (kB) one per line.
// Node, not Lean: it drives the TUI from outside the process through the harness daemon
// (node-pty, xterm-headless), which is a set of npm packages.

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "..", "..");
// sleep(ms): a promise that resolves after ms milliseconds.
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const argv = process.argv.slice(2);
// opt(name, d): the value following the option `name` on the command line, or the default d.
const opt = (name, d) => { const i = argv.indexOf(name); return i >= 0 ? argv[i + 1] : d; };
// flag(name): true when the switch `name` is on the command line.
const flag = (name) => argv.includes(name);
const SECONDS = Number(opt("--seconds", 30));
const SEED = Number(opt("--seed", Date.now() % 100000));
const COLS = Number(opt("--cols", 120));
const ROWS = Number(opt("--rows", 40));
const BIN = path.resolve(ROOT, opt("--bin", ".lake/build/bin/ideil"));
const ALLOW_QS = flag("--allow-quit-save");
const NO_SHOT = flag("--no-shot");
const env = {};
argv.forEach((a, i) => { if (a === "--env") { const kv = argv[i + 1]; const j = kv.indexOf("="); env[kv.slice(0, j)] = kv.slice(j + 1); } });
// Workspace trust: a launch under scripts/home-isolate.sh inherits IDEIL_TRUST, the file that trusts the
// fixture roots; without it the app would stop at the trust prompt, so the soak refuses to start.
if (!process.env.IDEIL_TRUST && !env.IDEIL_TRUST) {
  console.error("monkey: IDEIL_TRUST is unset: source scripts/home-isolate.sh first (or pass --env IDEIL_TRUST=<file>)");
  process.exit(2);
}

// mulberry32: small seeded PRNG so a failing seed can be replayed.
function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const rand = rng(SEED);
// pick(xs): a random element of the array xs, drawn from the seeded generator.
const pick = (xs) => xs[Math.floor(rand() * xs.length)];

const work = fs.mkdtempSync(path.join(os.tmpdir(), "ideil-monkey-"));
const file = opt("--file") ? path.resolve(opt("--file")) : path.join(work, "monkey.lean");
if (!opt("--file")) fs.copyFileSync(path.join(ROOT, "tests", "fixtures", "big5k.lean"), file);
const portFile = path.join(work, "port");

let port = null;
// call(method, p, body): one JSON HTTP request to this run's private daemon (the global `port`);
// returns the parsed reply (a failure comes back as {ok: false, error}, it is not thrown).
async function call(method, p, body) {
  const r = await fetch(`http://127.0.0.1:${port}${p}`, {
    method, headers: body ? { "content-type": "application/json" } : {},
    body: body ? JSON.stringify(body) : undefined,
  });
  return r.json();
}

const PRINTABLE = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 :=()[]{}.,;'\"-+*/<>_|∀∃→λ⟨⟩";
// [weight, kind]
const ACTIONS = [
  [40, "char"], [6, "word"], [16, "arrow"], [7, "Enter"], [7, "BS"], [2, "Del"],
  [3, "page"], [2, "homeend"], [5, "undo"], [3, "redo"], [1.5, "goals"], [0.7, "help"],
  [0.5, "esc"], [0.4, "redraw"], [0.6, "resize"], [0.3, "paste"],
];
if (ALLOW_QS) ACTIONS.push([0.3, "save"], [0.05, "quit"]);
const TOTAL = ACTIONS.reduce((s, [w]) => s + w, 0);
// chooseAction(): a random action kind drawn by weight from ACTIONS (seeded; "char" as the
// fallback).
function chooseAction() {
  let x = rand() * TOTAL;
  for (const [w, k] of ACTIONS) { if ((x -= w) < 0) return k; }
  return "char";
}

const stats = { keystrokes: 0, resizes: 0, actions: {}, checks: 0, failures: [], rssKb: [], exits: [] };

// act(kind): send one action of that kind to the app through the daemon (a character, a word, an
// arrow, a paste, a resize, ...) and count it in stats; returns the daemon's reply.
async function act(kind) {
  stats.actions[kind] = (stats.actions[kind] || 0) + 1;
  switch (kind) {
    case "char": stats.keystrokes++; return call("POST", "/keys", { text: pick([...PRINTABLE]) });
    case "word": {
      const w = Array.from({ length: 2 + Math.floor(rand() * 8) }, () => pick([...PRINTABLE])).join("");
      stats.keystrokes += w.length; return call("POST", "/keys", { text: w });
    }
    case "arrow": stats.keystrokes++; return call("POST", "/keys", { named: [pick(["Up", "Down", "Left", "Right"])] });
    case "Enter": case "BS": case "Del": stats.keystrokes++; return call("POST", "/keys", { named: [kind] });
    case "page": stats.keystrokes++; return call("POST", "/keys", { named: [pick(["PgUp", "PgDn"])] });
    case "homeend": stats.keystrokes++; return call("POST", "/keys", { named: [pick(["Home", "End", "C-Home", "C-End"])] });
    case "undo": stats.keystrokes++; return call("POST", "/keys", { named: ["C-z"] });
    case "redo": stats.keystrokes++; return call("POST", "/keys", { named: ["C-y"] });
    case "goals": stats.keystrokes++; return call("POST", "/keys", { named: ["F9"] });
    case "help": stats.keystrokes++; return call("POST", "/keys", { named: ["F1", "Esc"] });  // the palette (WP2-P1): open and close
    case "esc": stats.keystrokes++; return call("POST", "/keys", { named: ["Esc"] });
    case "redraw": stats.keystrokes++; return call("POST", "/keys", { named: ["C-l"] });
    case "save": stats.keystrokes++; return call("POST", "/keys", { named: ["C-s"] });
    case "quit": stats.keystrokes++; return call("POST", "/keys", { named: ["C-q"] });
    case "paste": {
      const n = 20 + Math.floor(rand() * 400);
      const body = Array.from({ length: n }, () => (rand() < 0.05 ? "\n" : pick([...PRINTABLE]))).join("");
      stats.keystrokes++;
      return call("POST", "/keys", { text: "\x1b[200~" + body + "\x1b[201~" });
    }
    case "resize": {
      stats.resizes++;
      const cols = 40 + Math.floor(rand() * 121), rows = 8 + Math.floor(rand() * 43);
      return call("POST", "/resize", { cols, rows });
    }
  }
}

// check(final): one health check: the app is still alive (GET /proc; its RSS in kB goes to
// stats.rssKb) and the screen is not blank (polled for up to 1 s, a resize can blank it briefly).
// Failures are recorded in stats.failures. Returns true when both held.
async function check(final = false) {
  stats.checks++;
  const p = await call("GET", "/proc");
  if (!p.alive) {
    stats.exits.push(p.exited || { error: p.error });
    stats.failures.push({ t: Date.now(), what: "app not alive", detail: p.exited || p.error });
    return false;
  }
  stats.rssKb.push(p.rssKb);
  // A resize can momentarily leave a blank grid; allow ~1 s for the repaint.
  for (let i = 0; i < 20; i++) {
    const t = await call("GET", "/text");
    if (t.rows.some((r) => r.trim() !== "")) return true;
    await sleep(50);
  }
  stats.failures.push({ t: Date.now(), what: "screen empty", final });
  return false;
}

// Bounded-RSS judgement (WP-13): first/max/last of the final third of the samples, plus
// whether that third grows monotonically (every sample >= the previous one).
function thirdStats(rss) {
  const t = rss.slice(Math.floor((rss.length * 2) / 3));
  if (!t.length) return null;
  const monotonic = t.length > 2 && t.every((x, i) => i === 0 || x >= t[i - 1]) && t.at(-1) > t[0];
  return { first: t[0], max: Math.max(...t), min: Math.min(...t), last: t.at(-1), monotonic };
}
if (opt("--rss-log")) process.on("exit", () => { try { fs.writeFileSync(opt("--rss-log"), stats.rssKb.join("\n") + "\n"); } catch {} });

// main(): start the private daemon and the app, send random actions for --seconds seconds with a
// check every 2 s, then print a JSON summary (keystrokes, resizes, RSS samples, failures, ...).
// Returns the exit status (0 when the app is alive and every check passed, else 1); stops the
// daemon at the end.
async function main() {
  const log = fs.openSync(path.join(work, "daemon.log"), "a");
  const daemonArgs = [path.join(HERE, "daemon.mjs"), "--port", "0", "--port-file", portFile];
  if (NO_SHOT) daemonArgs.push("--no-browser");
  const d = spawn(process.execPath, daemonArgs, { stdio: ["ignore", log, log], env: process.env });
  try {
    for (let i = 0; i < 300 && !port; i++) {
      try { port = Number(fs.readFileSync(portFile, "utf8").trim()) || null; } catch {}
      if (!port) await sleep(50);
    }
    if (!port) throw new Error("daemon did not start; see " + path.join(work, "daemon.log"));
    await call("POST", "/start", { cmd: BIN, args: [file], cols: COLS, rows: ROWS, env, cwd: ROOT });
    const ready = await call("POST", "/expect", { regex: "IDEiL  ", timeout: 15000 });
    if (!ready.ok) throw new Error("app never drew its status bar");
    await check();
    const t0 = Date.now();
    let nextCheck = t0 + 2000;
    while (Date.now() - t0 < SECONDS * 1000) {
      const r = await act(chooseAction());
      if (r && r.ok === false && /exited/.test(r.error || "")) { await check(); break; }
      if (Date.now() >= nextCheck) { nextCheck += 2000; if (!(await check())) { if (stats.exits.length) break; } }
      await sleep(5 + Math.floor(rand() * 20));
    }
    await sleep(400);
    // document size at the end (RSS is judged against it): Ctrl-End, then the status bar's Ln
    let docLines = null;
    try {
      await call("POST", "/keys", { named: ["Esc", "C-End"] }); await sleep(300);
      const m = /Ln (\d+), Col/.exec((await call("GET", "/text")).rows.join("\n"));
      docLines = m ? Number(m[1]) : null;
    } catch {}
    const alive = await check(true);
    let shot = null;
    if (!NO_SHOT) {
      try { shot = (await call("GET", `/shot?name=monkey-seed${SEED}`)).path || null; } catch {}
    }
    const rss = stats.rssKb.filter((x) => typeof x === "number");
    const summary = {
      seed: SEED, seconds: SECONDS, file, keystrokes: stats.keystrokes, resizes: stats.resizes,
      checks: stats.checks, alive, docLines, exits: stats.exits, failures: stats.failures,
      rssKb: { first: rss[0] ?? null, max: rss.length ? Math.max(...rss) : null, last: rss.at(-1) ?? null, samples: rss.length,
               lastThird: thirdStats(rss) },
      actions: stats.actions, shot,
    };
    const ok = alive && stats.failures.length === 0;
    summary.workDir = ok ? null : work; // kept (edited file + daemon.log) only on failure
    console.log(JSON.stringify(summary, null, 2));
    if (ok) setTimeout(() => { try { fs.rmSync(work, { recursive: true, force: true }); } catch {} }, 0);
    return ok ? 0 : 1;
  } finally {
    try { await call("POST", "/stop", {}); } catch {}
    await sleep(200);
    try { d.kill("SIGTERM"); } catch {}
  }
}

main().then((c) => process.exit(c), (e) => { console.error("monkey error:", e.message); process.exit(2); });
