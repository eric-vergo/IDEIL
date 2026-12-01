// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// The hot-exit observations on the VS Code side (docs/design/recovery-and-hot-exit.md): what VS Code does
// with its default `files.hotExit: onExit` to unsaved buffers after a hard kill (SIGKILL), on a save of a file
// changed on disk since, for a file deleted meanwhile, on closing one unsaved tab, on a quit, with a damaged
// backup, and with twenty unsaved buffers; and (session `quitdialog`, `quitDialog`) a quit while a modal
// dialog is open, with VS Code's dialogs drawn in the page and with its native ones. One session (`node metrics.mjs hotexit`, through run.sh), several
// launches of the pinned copy on one profile (drive.mjs `keepData`); it records what the window shows and the
// backup files, and judges nothing. Workspace trust stays off (the harness's launch flags), so the restricted
// case is not observed here.
// Node, not Lean: it is the Playwright side of the harness (drive.mjs).
import fs from 'node:fs';
import path from 'node:path';
import * as d from './drive.mjs';

const { sleep } = d;

// VS Code's defaults for what is observed (the harness's base settings switch hot exit and window restore
// off), and its dialogs drawn in the page, where they can be read.
const extra = { 'files.hotExit': 'onExit', 'window.restoreWindows': 'all', 'window.dialogStyle': 'custom' };

// The window's editor tabs: their label and whether VS Code marks them modified.
async function tabs(s) {
  return d.inPage(s, () => [...document.querySelectorAll('.tabs-container .tab')].map((t) => ({
    label: t.getAttribute('aria-label') || t.textContent, dirty: t.classList.contains('dirty') })));
}

// The notifications, dialogs and the active editor's first line, as text.
async function shown(s) {
  return d.inPage(s, () => ({
    notes: [...document.querySelectorAll('.notifications-toasts .notification-list-item, .notification-toast')]
      .map((n) => n.innerText.slice(0, 300)),
    dialog: [...document.querySelectorAll('.monaco-dialog-box')].map((n) => n.innerText.slice(0, 300)),
    line: (document.querySelector('.editor-instance .view-line') || {}).textContent || '' }));
}

// Opens `file` (absolute) and types `text` at its start.
async function typeInto(s, file, text) {
  await d.quickOpen(s, file);
  await d.waitText(s, 'def ', 10000);
  await sleep(400);
  await d.key(s, 'Meta+ArrowUp');
  await s.page.keyboard.type(text, { delay: 10 });
}

// Kills the copy at once (SIGKILL to its process group, so nothing of it runs after) and waits until it is
// gone; then the harness's end of session (its guard samples, leftovers).
async function kill(o, s) {
  try { process.kill(-s.pid, 'SIGKILL'); } catch { /* gone */ }
  for (let i = 0; i < 200 && d.tree(s.pid).length; i++) await sleep(50);
  await d.quit(o, s);
}

// The profile's backup files (VS Code's `Backups/` folder): their paths under it and sizes.
function backups(o) {
  const root = path.join(o.out, 'runs', 'hotexit', 'data', 'Backups');
  const out = [];
  // Every file below `dir`, recursively.
  const walk = (dir) => {
    for (const e of fs.existsSync(dir) ? fs.readdirSync(dir, { withFileTypes: true }) : []) {
      const p = path.join(dir, e.name);
      if (e.isDirectory()) walk(p); else out.push({ file: path.relative(root, p), bytes: fs.statSync(p).size });
    }
  };
  walk(root);
  return out;
}

// Starts the copy on `proj` with the session's profile and waits for its window to settle.
async function start(o, proj) {
  const s = await d.launch({ ...o, keepData: true, extraSettings: extra }, 'hotexit', [proj]);
  await sleep(6000);
  return s;
}

// The session: each step's observations go into `res.hotexit`.
export async function hotexit(o, res) {
  const r = (res.hotexit = {});
  const proj = path.join(o.out, 'fixtures', 'hotexit');
  fs.rmSync(proj, { recursive: true, force: true });
  fs.mkdirSync(proj, { recursive: true });
  for (const n of ['a', 'b', 'c']) fs.writeFileSync(path.join(proj, `${n}.lean`), `def ${n} := 1\n`);
  fs.rmSync(path.join(o.out, 'runs', 'hotexit'), { recursive: true, force: true });
  // 1. three saved files and a new one typed into, killed two and a half seconds after the last key
  let s = await start(o, proj);
  for (const [n, t] of [['a', '-- kept '], ['b', '-- mine '], ['c', '-- orphan ']]) {
    await typeInto(s, path.join(proj, `${n}.lean`), t);
  }
  await d.key(s, 'Meta+N');
  await sleep(600);
  await s.page.keyboard.type('new words', { delay: 10 });
  await sleep(2500);
  r.killed = { tabs: await tabs(s), backups: backups(o) };
  await kill(o, s);
  // while it is down: b.lean changed on disk, c.lean deleted
  const b = path.join(proj, 'b.lean');
  fs.writeFileSync(b, 'def b := 2 -- someone else\n');
  const later = Date.now() / 1000 + 5;
  fs.utimesSync(b, later, later);
  fs.rmSync(path.join(proj, 'c.lean'));
  // 2. the next start; a save of the changed file; closing one unsaved tab; a quit
  s = await start(o, proj);
  r.restarted = { tabs: await tabs(s), shown: await shown(s) };
  await d.quickOpen(s, b);
  await sleep(800);
  r.changedFile = { line: (await shown(s)).line };
  await d.key(s, 'Meta+S');
  await sleep(2500);
  r.changedFile.onSave = await shown(s);
  await d.key(s, 'Escape');
  await d.quickOpen(s, path.join(proj, 'a.lean'));
  await sleep(800);
  await d.key(s, 'Meta+W');
  await sleep(1500);
  r.closeTab = await shown(s);
  await d.key(s, 'Escape');
  await sleep(500);
  const tq = Date.now();
  await d.key(s, 'Meta+Q');
  for (let i = 0; i < 300 && !s.exited; i++) await sleep(50);
  r.quit = { exited: s.exited, ms: Date.now() - tq, shown: s.exited ? null : await shown(s).catch(() => null),
    backups: backups(o) };
  await kill(o, s);
  // 3. after the quit; then a damaged backup (every backup file of a.lean cut to its first 20 bytes)
  s = await start(o, proj);
  r.afterQuit = { tabs: await tabs(s) };
  await kill(o, s);
  const cut = [];
  for (const f of backups(o)) {
    const p = path.join(o.out, 'runs', 'hotexit', 'data', 'Backups', f.file);
    if (fs.readFileSync(p, 'utf8').includes('-- kept')) { fs.writeFileSync(p, fs.readFileSync(p).subarray(0, 20)); cut.push(f.file); }
  }
  s = await start(o, proj);
  r.damaged = { cut, tabs: await tabs(s), shown: await shown(s) };
  // 4. twenty new files with text, killed, started again
  for (let i = 0; i < 20; i++) {
    await d.key(s, 'Meta+N');
    await sleep(300);
    await s.page.keyboard.type(`buffer ${i}`, { delay: 5 });
  }
  await sleep(2500);
  r.twenty = { before: (await tabs(s)).filter((t) => t.dirty).length };
  await kill(o, s);
  s = await start(o, proj);
  const t20 = await tabs(s);
  r.twenty.after = t20.filter((t) => t.dirty).length;
  r.twenty.labels = t20.map((t) => t.label);
  await d.quit(o, s);
}

// The session `quitdialog`: a quit (Cmd-Q) while the question of closing an unsaved tab is open, with the
// dialog drawn in the page (`window.dialogStyle: custom`) and as a native sheet (`native`, the macOS default);
// for each, whether the copy exited, how long it took, what was shown and the backups it left.
export async function quitDialog(o, res) {
  const r = (res.quitdialog = {});
  const proj = path.join(o.out, 'fixtures', 'quitdialog');
  fs.rmSync(proj, { recursive: true, force: true });
  fs.mkdirSync(proj, { recursive: true });
  fs.writeFileSync(path.join(proj, 'a.lean'), 'def a := 1\n');
  for (const style of ['custom', 'native']) {
    fs.rmSync(path.join(o.out, 'runs', 'hotexit'), { recursive: true, force: true });
    const s = await d.launch({ ...o, keepData: true, extraSettings: { ...extra, 'window.dialogStyle': style } },
      'hotexit', [proj]);
    await sleep(6000);
    await typeInto(s, path.join(proj, 'a.lean'), '-- unsaved ');
    await sleep(1500);
    await d.key(s, 'Meta+W');
    await sleep(1500);
    const before = await shown(s);
    const tq = Date.now();
    await d.key(s, 'Meta+Q');
    for (let i = 0; i < 300 && !s.exited; i++) await sleep(50);
    r[style] = { dialog: before.dialog, exited: s.exited, ms: Date.now() - tq,
      shown: s.exited ? null : await shown(s).catch(() => null), backups: backups(o) };
    await kill(o, s);
  }
}
