#!/usr/bin/env node
// Copyright (c) 2026 Eric Vergo. All rights reserved.
// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo
// Command-line client for daemon.mjs: the commands (start, keys, key, tokens, type, text, attrs,
// expect, shot, resize, signal, proc, status, stop) become HTTP calls to the harness daemon, which
// runs the TUI under node-pty and reads its screen with xterm-headless. Run
// `node tests/harness/cli.mjs help` for the usage.
// Environment: IDEIL_HARNESS_PORT (the daemon's port; else the port file), IDEIL_HARNESS_PORT_FILE
// (default tests/harness/.port).
// Exit status: 0 on success; 1 when an `expect` fails or the daemon is not running; 2 on an error
// or an unknown command.
// Node, not Lean: the harness drives the TUI from outside the process through node-pty and
// xterm-headless, which are npm packages; this file is the thin client the shell scripts call.

import fs from "node:fs";
import path from "node:path";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "..", "..");
const PORT_FILE = process.env.IDEIL_HARNESS_PORT_FILE || path.join(HERE, ".port");
const LOG_FILE = path.join(HERE, ".daemon.log");
// sleep(ms): a promise that resolves after ms milliseconds.
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const USAGE = `usage: node tests/harness/cli.mjs <command> [args]
  start [--cols N] [--rows N] [--env K=V ...] [--no-browser] -- <cmd> [args...]
  keys "<text>"            raw bytes; C escapes \\r \\n \\t \\e \\xNN \\uNNNN \\\\ are decoded
  key <Name> [<Name>...]   named keys: Enter Tab BS Del Up Down Left Right Home End
                           C-Home C-End PgUp PgDn Esc F1..F12 Space S-Tab C-a..C-z M-x
  tokens "<text>"          text with <Name> tokens, e.g. "def a<Enter>x<C-s>"
  type "<text>" [--delay MS]  one char at a time (default 20 ms); \\n is sent as Enter
  text [--plain]           print the screen with a column ruler and row numbers
  attrs <row> [<to>]       attribute runs (fg/bg/bold/underline) of rows
  expect [--timeout MS] [--not] "<regex>"   wait until the screen matches; exit 0/1
  shot <name>              PNG of the browser rendering -> tests/harness/shots/<name>.png
  resize <cols> <rows>
  signal <SIG> [app|child:<name>|<pid>]
  proc                     RSS/CPU/threads of the app and its descendants
  status                   daemon health / app exit status
  stop                     stop the app and the daemon
env: IDEIL_HARNESS_PORT (port; overrides .port file)`;

// port(): the daemon's TCP port: $IDEIL_HARNESS_PORT when set, else the number in the port file;
// null when neither gives one.
function port() {
  if (process.env.IDEIL_HARNESS_PORT) return Number(process.env.IDEIL_HARNESS_PORT);
  try { return Number(fs.readFileSync(PORT_FILE, "utf8").trim()); } catch { return null; }
}

// call(method, p, body, opts): one HTTP request to the daemon at 127.0.0.1 (path p, JSON body when
// given); returns the parsed JSON reply. Throws when there is no port, on a timeout
// (opts.timeoutMs, default 120000 ms) or when the reply is not ok and carries an error (unless
// opts.quiet).
async function call(method, p, body, { quiet = false, timeoutMs = 120000 } = {}) {
  const pt = port();
  if (!pt) throw new Error(`no daemon: ${PORT_FILE} missing (run start first)`);
  const ctl = new AbortController();
  const t = setTimeout(() => ctl.abort(), timeoutMs);
  try {
    const r = await fetch(`http://127.0.0.1:${pt}${p}`, {
      method, signal: ctl.signal,
      headers: body ? { "content-type": "application/json" } : {},
      body: body ? JSON.stringify(body) : undefined,
    });
    const j = await r.json();
    if (!j.ok && !quiet && j.error) throw new Error(j.error);
    return j;
  } finally { clearTimeout(t); }
}

// alive(): true when the daemon answers GET /health within 2 s, else false.
async function alive() {
  try { const j = await call("GET", "/health", null, { quiet: true, timeoutMs: 2000 }); return j.ok; }
  catch { return false; }
}

// ensureDaemon(noBrowser): unless a daemon already answers, start daemon.mjs detached (its output
// appended to .daemon.log; --no-browser when noBrowser) and wait up to 15 s for it; throws when it
// does not come up.
async function ensureDaemon(noBrowser) {
  if (await alive()) return;
  try { fs.unlinkSync(PORT_FILE); } catch {}
  const out = fs.openSync(LOG_FILE, "a");
  const args = [path.join(HERE, "daemon.mjs"), "--port-file", PORT_FILE];
  if (process.env.IDEIL_HARNESS_PORT) args.push("--port", process.env.IDEIL_HARNESS_PORT);
  if (noBrowser) args.push("--no-browser");
  // The Linux container has its browsers preinstalled at /opt/pw-browsers; elsewhere (macOS)
  // Playwright's own cache (~/Library/Caches/ms-playwright) is the right default.
  const env = { ...process.env };
  if (!env.PLAYWRIGHT_BROWSERS_PATH && fs.existsSync("/opt/pw-browsers")) env.PLAYWRIGHT_BROWSERS_PATH = "/opt/pw-browsers";
  const child = spawn(process.execPath, args, { detached: true, stdio: ["ignore", out, out], cwd: ROOT, env });
  child.unref();
  const deadline = Date.now() + 15000;
  while (Date.now() < deadline) {
    if (port() && (await alive())) return;
    await sleep(50);
  }
  throw new Error(`daemon did not come up; see ${LOG_FILE}`);
}

// unescape(s): decode the C-style escapes of s: \r \n \t \e \0 \\ \xNN \uNNNN; an unknown escape
// stays as written.
function unescape(s) {
  return s.replace(/\\(x[0-9a-fA-F]{2}|u[0-9a-fA-F]{4}|.)/g, (_, e) => {
    if (e[0] === "x" && e.length === 3) return String.fromCharCode(parseInt(e.slice(1), 16));
    if (e[0] === "u" && e.length === 5) return String.fromCharCode(parseInt(e.slice(1), 16));
    return { r: "\r", n: "\n", t: "\t", e: "\x1b", "\\": "\\", 0: "\0" }[e] ?? "\\" + e;
  });
}

// grid(t, plain): render a /text reply as text: with plain, just the rows; otherwise a column
// ruler, the rows numbered between bars and a last line with the cursor (cells), the size (columns
// x rows) and the app's state (alive with its pid, or exit code and signal).
function grid(t, plain = false) {
  if (plain) return t.rows.join("\n");
  const w = t.cols;
  let tens = "    ", ones = "    ";
  for (let c = 0; c < w; c++) { tens += c % 10 === 0 ? String(Math.floor(c / 10) % 10) : " "; ones += String(c % 10); }
  const lines = [tens, ones];
  t.rows.forEach((r, i) => lines.push(String(i).padStart(3) + "|" + r.padEnd(w) + "|"));
  lines.push(`cursor x=${t.cursor.x} y=${t.cursor.y}  size ${t.cols}x${t.nrows}  ` +
    (t.exited ? `EXITED code=${t.exited.code} signal=${t.exited.signal}` : `alive pid=${t.pid}`));
  return lines.join("\n");
}

// runs(row): describe one row of an /attrs reply, one line per run of cells with equal colours and
// style flags: `[from-to] fg=.. bg=.. flags "text"` (column indices from 0).
function runs(row) {
  const out = [];
  let cur = null;
  const key = (c) => JSON.stringify([c.fg, c.bg, c.bold, c.underline, c.inverse, c.italic, c.dim]);
  row.cells.forEach((c, i) => {
    const k = key(c);
    if (cur && cur.k === k) { cur.text += c.ch; cur.to = i; }
    else { cur = { k, from: i, to: i, text: c.ch, a: c }; out.push(cur); }
  });
  return out.map((r) => {
    const f = [`fg=${r.a.fg}`, `bg=${r.a.bg}`];
    for (const n of ["bold", "underline", "inverse", "italic", "dim"]) if (r.a[n]) f.push(n);
    return `  [${r.from}-${r.to}] ${f.join(" ")} ${JSON.stringify(r.text)}`;
  }).join("\n");
}

// takeFlag(args, name, hasValue): remove the flag `name` (and the value after it when hasValue, the
// default) from the array args in place; returns the value (true for a bare flag) or undefined when
// the flag is absent.
function takeFlag(args, name, hasValue = true) {
  const i = args.indexOf(name);
  if (i < 0) return undefined;
  const v = hasValue ? args[i + 1] : true;
  args.splice(i, hasValue ? 2 : 1);
  return v;
}

// main(): dispatch the command in process.argv[2] against the daemon (see USAGE), print its result,
// and return the exit status: 0 on success, 1 for a failed expect or a daemon that is not running,
// 2 for an unknown command.
async function main() {
  const [cmd, ...args] = process.argv.slice(2);
  switch (cmd) {
    case "start": {
      const dd = args.indexOf("--");
      const opts = dd >= 0 ? args.slice(0, dd) : args;
      const rest = dd >= 0 ? args.slice(dd + 1) : [];
      if (!rest.length) throw new Error("start: need -- <cmd> [args]");
      const cols = Number(takeFlag(opts, "--cols") ?? 120);
      const rows = Number(takeFlag(opts, "--rows") ?? 40);
      const noBrowser = !!takeFlag(opts, "--no-browser", false);
      const env = {};
      let e;
      while ((e = takeFlag(opts, "--env")) !== undefined) {
        const i = e.indexOf("="); env[e.slice(0, i)] = e.slice(i + 1);
      }
      await ensureDaemon(noBrowser);
      const r = await call("POST", "/start", { cmd: rest[0], args: rest.slice(1), cols, rows, env, cwd: process.cwd() });
      console.log(`started pid=${r.pid} ${r.cols}x${r.rows} (daemon port ${port()})`);
      return 0;
    }
    case "keys":
      await call("POST", "/keys", { text: unescape(args.join(" ")) });
      return 0;
    case "key":
      await call("POST", "/keys", { named: args });
      return 0;
    case "tokens":
      await call("POST", "/keys", { tokens: args.join(" ") });
      return 0;
    case "type": {
      const delay = Number(takeFlag(args, "--delay") ?? 20);
      const text = unescape(args.join(" "));
      await call("POST", "/type", { text, delayMs: delay }, { timeoutMs: 600000 });
      return 0;
    }
    case "text": {
      const plain = !!takeFlag(args, "--plain", false);
      const json = !!takeFlag(args, "--json", false);
      const t = await call("GET", "/text");
      console.log(json ? JSON.stringify(t) : grid(t, plain));
      return 0;
    }
    case "attrs": {
      const from = Number(args[0] ?? 0), to = Number(args[1] ?? args[0] ?? 0);
      const j = await call("GET", `/attrs?from=${from}&to=${to}`);
      for (const r of j.rows) console.log(`row ${r.row}:\n${runs(r)}`);
      return 0;
    }
    case "expect": {
      const timeout = Number(takeFlag(args, "--timeout") ?? 10000);
      const neg = !!takeFlag(args, "--not", false);
      const re = args.join(" ");
      if (!re) throw new Error("expect: need a regex");
      if (neg) {
        const deadline = Date.now() + timeout;
        for (;;) {
          const t = await call("GET", "/text");
          if (!new RegExp(re).test(t.rows.join("\n"))) { console.log(`ok: /${re}/ absent`); return 0; }
          if (Date.now() > deadline) { console.log(`FAIL: /${re}/ still present after ${timeout} ms\n${grid(t)}`); return 1; }
          await sleep(50);
        }
      }
      const r = await call("POST", "/expect", { regex: re, timeout }, { quiet: true, timeoutMs: timeout + 10000 });
      if (r.error) throw new Error(r.error);
      if (r.ok) { console.log(`ok: /${re}/`); return 0; }
      console.log(`FAIL: /${re}/ not seen within ${timeout} ms\n${grid(r)}`);
      return 1;
    }
    case "shot": {
      const r = await call("GET", `/shot?name=${encodeURIComponent(args[0] || "shot")}`);
      console.log(r.path);
      return 0;
    }
    case "resize": {
      const r = await call("POST", "/resize", { cols: Number(args[0]), rows: Number(args[1]) });
      console.log(`resized ${r.cols}x${r.rows}`);
      return 0;
    }
    case "signal": {
      const r = await call("POST", "/signal", { name: args[0] || "SIGTERM", target: args[1] || "app" });
      console.log(`sent ${r.signal} to ${r.pids.join(",")}`);
      return 0;
    }
    case "proc":
      console.log(JSON.stringify(await call("GET", "/proc", null, { quiet: true }), null, 2));
      return 0;
    case "status":
    case "health":
      if (!(await alive())) { console.log("daemon not running"); return 1; }
      console.log(JSON.stringify(await call("GET", "/health"), null, 2));
      return 0;
    case "stop": {
      if (!(await alive())) { console.log("daemon not running"); return 0; }
      const r = await call("POST", "/stop", {});
      console.log(`stopped${r.exited ? ` (app had exited: code=${r.exited.code})` : ""}`);
      for (let i = 0; i < 40 && (await alive()); i++) await sleep(50);
      return 0;
    }
    case undefined:
    case "help":
    case "--help":
      console.log(USAGE);
      return 0;
    default:
      console.error(`unknown command ${cmd}\n${USAGE}`);
      return 2;
  }
}

main().then((code) => process.exit(code), (e) => { console.error("error:", e.message); process.exit(2); });
