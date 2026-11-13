// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// The VS Code side of the parity harness (docs/decisions/WP7-FE3-vscode-harness.md): starts the
// pinned scratch copy of VS Code, drives it over the Chrome DevTools protocol on a loopback port with
// the installed Playwright (connectOverCDP; no OS input, no global tap, no AppleScript), measures the
// parity metrics M1-M12 of docs/PLAN-7.md section 3.1 and writes one JSON per session.
//   node drive.mjs --exe <Code executable> --out <dir> --session <name> --do <m,..> [options]
// Run it through run.sh, which takes the timing and GUI locks, isolates HOME and the environment,
// and wraps the session in vscode_guard.py's before/after check. Contract:
// - every launch uses a fresh APFS clone of the prepared profile (<scratch>/data-template) as
//   --user-data-dir, the scratch --extensions-dir, --disable-workspace-trust, --skip-welcome,
//   --use-mock-keychain (never the login keychain) and --remote-debugging-port on 127.0.0.1;
// - HOME must be a scratch home (/tmp/ideil-home.*), else the run refuses to start;
// - only processes this script started are signalled (its own process group); every few seconds
//   the open files of that tree are checked against the owner's VS Code folders (vscode_guard.py);
// - times are wall-clock ms (performance.timeOrigin + performance.now() in the page, Date.now() here)
//   and Chromium trace microseconds; lengths are CSS px, which are points at zoom 0.
// Node, not Lean: it drives an Electron app through Playwright, an npm package already installed
// under tests/harness/node_modules; nothing of it ships in IDEiL.
import { createRequire } from 'node:module';
import { spawn, execFileSync } from 'node:child_process';
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(path.join(here, '../../harness/node_modules/'));
const { chromium } = require('playwright');

const sleep = (ms) => new Promise((r) => setTimeout(r, ms)); // waits ms milliseconds
const now = () => Date.now(); // wall-clock ms

// Command-line options: --key value pairs, flags without a value are "1".
function options(argv) {
  const o = {};
  for (let i = 2; i < argv.length; i++) {
    if (!argv[i].startsWith('--')) continue;
    const k = argv[i].slice(2);
    const v = argv[i + 1] && !argv[i + 1].startsWith('--') ? argv[++i] : '1';
    o[k] = v;
  }
  return o;
}

// Median, percentiles, min and max of a list of numbers (null when empty).
function stats(xs) {
  const a = xs.filter((x) => Number.isFinite(x)).sort((p, q) => p - q);
  if (!a.length) return null;
  const q = (f) => a[Math.min(a.length - 1, Math.floor(f * (a.length - 1) + 0.5))];
  const r3 = (x) => Math.round(x * 1000) / 1000;
  return { n: a.length, median: r3(q(0.5)), p90: r3(q(0.9)), p95: r3(q(0.95)),
    min: r3(a[0]), max: r3(a[a.length - 1]) };
}

// A free TCP port on the loopback interface.
function freePort() {
  return new Promise((res, rej) => {
    const s = net.createServer();
    s.listen(0, '127.0.0.1', () => { const p = s.address().port; s.close(() => res(p)); });
    s.on('error', rej);
  });
}

// The process table: pid, ppid, rss (KiB), cpu time (s) and command, from ps (read only).
function psTable() {
  const out = execFileSync('ps', ['-axo', 'pid=,ppid=,rss=,time=,comm='], { encoding: 'utf8' });
  return out.trim().split('\n').map((l) => {
    const m = l.trim().match(/^(\d+)\s+(\d+)\s+(\d+)\s+(\S+)\s+(.*)$/);
    if (!m) return null;
    const t = m[4].split(':').map(Number); // [[h:]m:]s.cc
    const secs = t.reduce((acc, x) => acc * 60 + x, 0);
    return { pid: +m[1], ppid: +m[2], rssKiB: +m[3], cpuS: secs, comm: m[5] };
  }).filter(Boolean);
}

// The process `root` and all its descendants.
function tree(root, table = psTable()) {
  const kids = new Map();
  for (const p of table) { if (!kids.has(p.ppid)) kids.set(p.ppid, []); kids.get(p.ppid).push(p); }
  const out = [];
  const visit = (pid) => { for (const c of kids.get(pid) || []) { out.push(c); visit(c.pid); } };
  const self = table.find((p) => p.pid === root);
  if (self) out.push(self);
  visit(root);
  return out;
}

// A short role name for one process of the VS Code tree (for the memory table).
function role(p) {
  const c = p.comm;
  if (/Helper \(Renderer\)/.test(c)) return 'renderer';
  if (/Helper \(GPU\)/.test(c)) return 'gpu';
  if (/Helper \(Plugin\)/.test(c)) return 'plugin';
  if (/Helper/.test(c)) return 'helper';
  if (/\/lake$/.test(c) || c === 'lake') return 'lake';
  if (/\/lean$/.test(c) || c === 'lean') return 'lean';
  if (/MacOS\/Code$/.test(c)) return 'main';
  return path.basename(c);
}

// Refuses to run outside a scratch HOME, so nothing below can write the owner's home.
function checkHome() {
  const h = process.env.HOME || '';
  if (!/^\/(private\/)?tmp\/ideil-home\./.test(h) || h === process.env.IDEIL_REAL_HOME) {
    throw new Error(`HOME is ${h}: run through run.sh (scripts/home-isolate.sh)`);
  }
}

// The user settings of every run: no telemetry, updates, sync, experiments or AI features.
function settings(o, leanLog) {
  return {
    'telemetry.telemetryLevel': 'off', 'telemetry.feedback.enabled': false,
    'update.mode': 'none', 'update.showReleaseNotes': false,
    'extensions.autoUpdate': false, 'extensions.autoCheckUpdates': false,
    'extensions.ignoreRecommendations': true, 'workbench.enableExperiments': false,
    'workbench.settings.enableNaturalLanguageSearch': false, 'workbench.startupEditor': 'none',
    'workbench.tips.enabled': false, 'workbench.welcomePage.walkthroughs.openOnInstall': false,
    'security.workspace.trust.enabled': false, 'workbench.secondarySideBar.defaultVisibility': 'hidden', 'chat.disableAIFeatures': true,
    'settingsSync.keybindingsPerPlatform': true, 'window.restoreWindows': 'none',
    'window.newWindowDimensions': 'default', 'files.hotExit': 'off', 'git.autofetch': false,
    'git.openRepositoryInParentFolders': 'never', 'npm.autoDetect': 'off',
    'typescript.disableAutomaticTypeAcquisition': true, 'workbench.colorTheme': o.theme || 'Default Dark Modern',
    'lean4.alwaysAskBeforeInstallingLeanVersions': true,
    'lean4.automaticallyBuildDependencies': false,
    'lean4.logging.enabled': true, 'lean4.logging.dir': leanLog,
    'lean4.logging.allowedMethods': ['$/lean/fileProgress', 'textDocument/publishDiagnostics',
      'textDocument/didOpen', 'textDocument/didClose'],
  };
}

// The seatbelt profile every process of the copy runs in (sandbox-exec; children inherit it): all
// allowed except (1) any preferences write (cfprefsd writes the real ~/Library/Preferences whatever
// HOME and CFFIXED_USER_HOME say, so a defaults write is refused at its source), (2) any file write
// under the real ~/Library, ~/.vscode, ~/.vscode-shared and /Applications, and (3) any read of the
// owner's VS Code data and app. The scratch HOME, the scratch folder and /tmp stay writable.
// macOS refuses a second seatbelt profile inside this one, so Chromium's own per-process sandbox is
// off (--no-sandbox): its helpers run inside this fence instead.
function fence() {
  const h = process.env.IDEIL_REAL_HOME;
  if (!h || !h.startsWith('/Users/')) throw new Error('IDEIL_REAL_HOME unset: run through run.sh');
  const q = (p) => JSON.stringify(p);
  return ['(version 1)', '(allow default)', '(deny user-preference-write)',
    `(deny file-write* (subpath ${q(h + '/Library')}) (subpath ${q(h + '/.vscode')}) (subpath ${q(h + '/.vscode-shared')}) (subpath "/Applications"))`,
    `(deny file-read* (subpath ${q(h + '/Library/Application Support/Code')}) (subpath ${q(h + '/.vscode')}) (subpath ${q(h + '/.vscode-shared')}) (subpath "/Applications/Visual Studio Code.app"))`,
  ].join('\n');
}

// Starts one VS Code session: clones the profile (`o.keepData`: keeps the profile of an earlier launch
// of the same name, so a later start sees what the earlier one left), writes settings and argv.json,
// spawns the copy, connects over CDP and returns { browser, page, pid, t0, dir, port, ... }.
async function launch(o, name, args) {
  checkHome();
  const scratch = o.scratch;
  const dir = path.join(o.out, 'runs', name);
  const data = path.join(dir, 'data');
  const keep = !!o.keepData && fs.existsSync(data);
  if (!keep) fs.rmSync(dir, { recursive: true, force: true });
  fs.mkdirSync(dir, { recursive: true });
  if (!keep && fs.existsSync(path.join(scratch, 'data-template'))) {
    execFileSync('cp', ['-c', '-R', path.join(scratch, 'data-template'), data]);
  }
  fs.mkdirSync(path.join(data, 'User'), { recursive: true });
  const leanLog = path.join(dir, 'leanlog');
  fs.mkdirSync(leanLog, { recursive: true });
  fs.writeFileSync(path.join(data, 'User', 'settings.json'),
    JSON.stringify({ ...settings(o, leanLog), ...(o.extraSettings || {}) }, null, 1));
  const vsHome = path.join(process.env.HOME, '.vscode');
  fs.mkdirSync(vsHome, { recursive: true });
  fs.writeFileSync(path.join(vsHome, 'argv.json'),
    JSON.stringify({ 'enable-crash-reporter': false, 'disable-hardware-acceleration': false }));
  const port = await freePort();
  const argv = [...args, '--user-data-dir', data, '--extensions-dir', path.join(scratch, 'ext'),
    '--disable-workspace-trust', '--skip-welcome', '--skip-release-notes', '--disable-telemetry',
    '--disable-updates', '--use-mock-keychain', '--no-sandbox', '--new-window', `--remote-debugging-port=${port}`];
  const log = fs.openSync(path.join(dir, 'code.log'), 'w');
  const t0 = now();
  const child = spawn('/usr/bin/sandbox-exec', ['-p', fence(), o.exe, ...argv],
    { detached: true, stdio: ['ignore', log, log], env: process.env });
  const s = { child, pid: child.pid, t0, dir, port, leanLog, name, hits: [], exited: null };
  child.on('exit', (code, sig) => { s.exited = `exit ${code} ${sig || ''}`; });
  s.guard = setInterval(() => sampleOpenFiles(o, s), 5000);
  let up = false;
  for (let i = 0; i < 600 && !up; i++) {
    if (s.exited) throw new Error(`the copy ended at start (${s.exited}); see ${dir}/code.log`);
    try { up = (await fetch(`http://127.0.0.1:${port}/json/version`)).ok; } catch { /* not up yet */ }
    if (!up) await sleep(25);
  }
  if (!up) throw new Error(`no DevTools endpoint on 127.0.0.1:${port}`);
  s.browser = await chromium.connectOverCDP(`http://127.0.0.1:${port}`);
  s.page = await workbenchPage(s.browser);
  s.cdp = await s.page.context().newCDPSession(s.page);
  await s.cdp.send('Emulation.setFocusEmulationEnabled', { enabled: true });
  return s;
}

// The workbench window's page (waits until it exists).
async function workbenchPage(browser) {
  for (let i = 0; i < 400; i++) {
    for (const c of browser.contexts()) {
      for (const p of c.pages()) if (/workbench\.html/.test(p.url())) return p;
    }
    await sleep(50);
  }
  throw new Error('no workbench page');
}

// Records open files of the session's process tree under the owner's VS Code folders.
function sampleOpenFiles(o, s) {
  try {
    const pids = tree(s.pid).map((p) => String(p.pid));
    if (!pids.length) return;
    const out = execFileSync('python3', ['-I', path.join(here, 'vscode_guard.py'), 'lsof', ...pids],
      { encoding: 'utf8' });
    for (const l of out.split('\n')) if (l.trim()) s.hits.push(l.trim());
  } catch { /* a sample may race with exiting processes */ }
}

// Ends a session: SIGTERM to the copy, then SIGKILL to its process group; writes the lsof hits.
async function quit(o, s) {
  clearInterval(s.guard);
  sampleOpenFiles(o, s);
  try { await s.browser.close(); } catch { /* already gone */ }
  try { process.kill(s.pid, 'SIGTERM'); } catch { /* gone */ }
  for (let i = 0; i < 100 && tree(s.pid).length; i++) await sleep(50);
  try { process.kill(-s.pid, 'SIGKILL'); } catch { /* group gone */ }
  const left = psTable().filter((p) => p.comm.startsWith(path.dirname(path.dirname(o.exe))));
  for (const p of left) { try { process.kill(p.pid, 'SIGKILL'); } catch { /* gone */ } }
  fs.appendFileSync(path.join(o.out, 'lsof-hits.txt'), s.hits.map((h) => h + '\n').join(''));
}

// Runs `fn` in the page and returns its value (a thin wrapper that names the call in errors).
async function inPage(s, fn, arg) {
  return s.page.evaluate(fn, arg);
}

// Waits until an editor shows `text`; returns the wall-clock ms of that animation frame.
async function waitText(s, text, timeoutMs = 60000) {
  return inPage(s, ({ text, timeoutMs }) => new Promise((res) => {
    const t0 = performance.now();
    const tick = () => {
      const eds = [...document.querySelectorAll('.monaco-editor .view-lines')];
      if (eds.some((ed) => ed.textContent.replace(/\u00a0/g, ' ').includes(text))) return res(performance.timeOrigin + performance.now());
      if (performance.now() - t0 > timeoutMs) return res(null);
      requestAnimationFrame(tick);
    };
    tick();
  }), { text, timeoutMs });
}

// Editor geometry now: text left x, side bar and editor widths, scroll top in px, window size.
async function geometry(s) {
  return inPage(s, () => {
    const ed = document.querySelector('.editor-group-container.active .monaco-editor');
    const r = (el) => (el ? el.getBoundingClientRect() : null);
    const nums = ed ? [...ed.querySelectorAll('.margin-view-overlays .line-numbers')] : [];
    let scrollTop = null; let lineH = null;
    const top = r(ed && ed.querySelector('.overflow-guard'));
    for (const n of nums) {
      const k = parseInt(n.textContent, 10);
      if (!Number.isFinite(k)) continue;
      const rr = n.getBoundingClientRect();
      lineH = rr.height;
      const st = (k - 1) * rr.height - (rr.top - top.top);
      if (scrollTop === null || st < scrollTop) scrollTop = st;
      break;
    }
    const span = ed && ed.querySelector('.view-lines .view-line span');
    return { textX: span ? r(span).left : null, linesX: r(ed && ed.querySelector('.lines-content'))?.left,
      sidebarW: r(document.querySelector('.part.sidebar'))?.width ?? 0,
      editorW: r(ed)?.width, groups: [...document.querySelectorAll('.editor-group-container')].map((g) => Math.round(r(g).width)),
      scrollTop, lineH, winW: window.innerWidth, winH: window.innerHeight, dpr: window.devicePixelRatio,
      visibility: document.visibilityState };
  });
}

// Records requestAnimationFrame times in the page for `ms` while `work` runs; returns intervals.
async function rafDuring(s, ms, work) {
  await inPage(s, (ms) => {
    window.__fe3raf = [];
    const t0 = performance.now();
    const tick = (t) => {
      const ed = document.querySelector('.editor-group-container.active .monaco-editor');
      const n = ed && ed.querySelector('.margin-view-overlays .line-numbers');
      window.__fe3raf.push([t, n ? n.getBoundingClientRect().top : null, n ? n.textContent : null]);
      if (performance.now() - t0 < ms) requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  }, ms);
  await work();
  await sleep(Math.max(0, ms - 0));
  return inPage(s, () => window.__fe3raf);
}

// Starts Chromium tracing with the frame, input-latency and timeline categories.
async function traceStart(s) {
  s.btrace = await s.browser.newBrowserCDPSession();
  s.traceEvents = [];
  s.btrace.on('Tracing.dataCollected', (e) => { s.traceEvents.push(...e.value); });
  await s.btrace.send('Tracing.start', {
    traceConfig: { recordMode: 'recordAsMuchAsPossible', includedCategories: [
      'devtools.timeline', 'disabled-by-default-devtools.timeline', 'disabled-by-default-devtools.timeline.frame',
      'input', 'latencyInfo', 'benchmark', 'cc', 'viz', 'gpu', 'blink.user_timing', 'toplevel'] },
    transferMode: 'ReportEvents' });
}

// Stops tracing and returns the events (saved under the session folder when `file` is given).
async function traceStop(s, file) {
  const done = new Promise((r) => s.btrace.once('Tracing.tracingComplete', r));
  await s.btrace.send('Tracing.end');
  await done;
  if (file) fs.writeFileSync(file, JSON.stringify({ traceEvents: s.traceEvents }));
  return s.traceEvents;
}

// From trace events: per EventLatency (by event type) the ms from the event's creation to its
// presentation (`ms`) and to the end of the swap (`toSwap`: the LatchToSwapEnd stage's end), and
// the start times (µs) of presented and dropped frames (PipelineReporter).
function traceStats(ev) {
  const open = new Map(); const lat = {}; const presented = []; let dropped = 0;
  const key = (e) => `${e.pid}:${e.id2?.local || e.id2?.global || e.id}`;
  for (const e of [...ev].sort((x, y) => x.ts - y.ts)) {
    if (e.name === 'EventLatency' && e.ph === 'b') {
      open.set(key(e), { b: e.ts, type: e.args?.event_latency?.event_type || 'unknown' });
    } else if (e.name === 'LatchToSwapEnd' && e.ph === 'e' && open.has(key(e))) {
      open.get(key(e)).swap = e.ts;
    } else if (e.name === 'EventLatency' && e.ph === 'e' && open.has(key(e))) {
      const r = open.get(key(e)); open.delete(key(e));
      (lat[r.type] ||= []).push({ ms: (e.ts - r.b) / 1000, toSwap: r.swap ? (r.swap - r.b) / 1000 : null, ts: r.b });
    } else if (e.name === 'PipelineReporter' && e.ph === 'b') {
      const st = e.args?.chrome_frame_reporter?.state;
      if (st && /DROPPED/.test(st)) dropped++; else presented.push(e.ts);
    }
  }
  return { lat, presented: presented.sort((a, b) => a - b), dropped,
    names: [...new Set(ev.map((e) => e.name))].length };
}

// Presses keys through CDP Input (Playwright's keyboard); `k` is a Playwright key name.
async function key(s, k) { await s.page.keyboard.press(k); }

// Opens a file by Quick Open (Cmd-P, its absolute path, so no file index is needed, Enter) once
// the picker is open and lists the file; returns the time of the Enter (ms). Retries the picker once if it did not open.
async function quickOpen(s, rel) {
  const base = rel.split('/').pop();
  for (let attempt = 0; attempt < 3; attempt++) {
    await key(s, 'Meta+P');
    try {
      await s.page.waitForSelector('.quick-input-widget:not([style*="display: none"]) input', { timeout: 3000 });
    } catch { await key(s, 'Escape'); continue; }
    await sleep(300);
    const focused = await inPage(s, () => !!document.activeElement?.closest('.quick-input-widget'));
    if (!focused) { await key(s, 'Escape'); await sleep(300); continue; }
    await s.page.keyboard.type(rel, { delay: 5 });
    try {
      await s.page.waitForFunction((b) => [...document.querySelectorAll('.quick-input-list .monaco-list-row')]
        .some((r) => r.textContent.includes(b)), base, { timeout: 20000 });
    } catch { await key(s, 'Escape'); continue; }
    await sleep(100);
    const t = now();
    await key(s, 'Enter');
    return t;
  }
  throw new Error(`Quick Open did not list ${rel}`);
}

// Goes to line:col with Ctrl-G.
async function gotoLine(s, line, col) {
  await key(s, 'Control+G');
  await sleep(250);
  await s.page.keyboard.type(`${line}:${col}`);
  await key(s, 'Enter');
  await sleep(250);
}

// Memory (RSS MiB) and CPU time of the session's tree, summed per role.
function treeUsage(s) {
  const t = tree(s.pid);
  const byRole = {};
  for (const p of t) {
    const r = role(p);
    byRole[r] ||= { n: 0, rssMiB: 0, cpuS: 0 };
    byRole[r].n++; byRole[r].rssMiB += p.rssKiB / 1024; byRole[r].cpuS += p.cpuS;
  }
  const total = t.reduce((a, p) => a + p.rssKiB, 0) / 1024;
  const cpu = t.reduce((a, p) => a + p.cpuS, 0);
  return { totalRssMiB: Math.round(total), cpuS: cpu, byRole, procs: t.length };
}

// Writes the fixtures a session needs into the session folder: big5k, a wide-line file, 500k lines.
function fixtures(o) {
  const dir = path.join(o.out, 'fixtures', 'proj');
  fs.mkdirSync(dir, { recursive: true });
  const big = fs.readFileSync(path.join(here, '../../fixtures/big5k.lean'), 'utf8');
  fs.writeFileSync(path.join(dir, 'big5k.lean'), big);
  const lines = big.split('\n');
  lines[9] = '-- wide ' + 'abcdefghij'.repeat(30);
  fs.writeFileSync(path.join(dir, 'wide.lean'), lines.join('\n'));
  if (o.big500k) {
    const out = fs.openSync(path.join(dir, 'big500k.lean'), 'w');
    for (let i = 1; i <= 500000; i += 1000) {
      let chunk = '';
      for (let j = i; j < i + 1000; j++) chunk += `-- line ${j}\n`;
      fs.writeSync(out, chunk);
    }
    fs.writeSync(out, 'theorem t500k : 1 + 1 = 2 := rfl\n');
    fs.closeSync(out);
  }
  return dir;
}

export { fence, options, stats, freePort, psTable, tree, role, checkHome, settings, launch, workbenchPage,
  sampleOpenFiles, quit, inPage, waitText, geometry, rafDuring, traceStart, traceStop, traceStats,
  key, quickOpen, gotoLine, treeUsage, fixtures, sleep, now };
