// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// The parity metrics on the VS Code side (M1-M12 of docs/measurements/vscode-parity.md), one session per call:
//   node metrics.mjs <session> --exe <exe> --scratch <dir> --out <dir> [--runs 5] [--project <dir>]
// Sessions: prepare (first start: profile template), launch (M4), feel (M1 M2 M3 on big5k / wide),
// large (M6), lean (M5 M7 M8 M9 M10 on a Rokicki copy), load (M10 alone, same copy), pnt (M11 M12 M8
// on a PrimeNumberTheoremAnd copy), probe (prints what the page and the trace expose; for adapting selectors to a new pin),
// scrollobs (observations of scrolling and layout details: partly visible rows, presses on them, sash drags, panel height),
// smoothobs (editor.smoothScrolling on: which inputs are eased, the duration, the curve, a notch during an ease),
// hotexit (what VS Code does with unsaved buffers on a kill, a quit and a restart: hotexit.mjs); quitdialog (a
// quit while a modal dialog is open: hotexit.mjs).
// Each writes <out>/<session>.json: { session, pin, display, metrics: { Mx: {...} } } with the raw
// samples, their stats (median, p90, p95, min, max) and a `method` / `sees` / `blind` text per metric.
// Contract: see drive.mjs (it launches, isolates and guards); this file only decides what to do in a
// session and how to reduce the samples. Times in ms, lengths in CSS px (points at zoom 0).
// Node, not Lean: it is the Playwright side of the harness (see drive.mjs).
import fs from 'node:fs';
import path from 'node:path';
import { spawn, execFileSync } from 'node:child_process';
import * as d from './drive.mjs';
import { hotexit, quitDialog } from './hotexit.mjs';

const { sleep, now, stats } = d;

// `p`, or null after `ms` (a frame that went away must not stall a session).
function within(p, ms) {
  return Promise.race([p.catch(() => null), new Promise((r) => setTimeout(() => r(null), ms))]);
}

// A progress line on stderr (the session log says where a session spent its time).
function step(what) { console.error(`[${new Date().toISOString().slice(11, 23)}] ${what}`); }

// The Lean server log, read incrementally: every fileProgress line with its arrival time.
class LeanLog {
  // Starts polling the log folder of session `s` every 10 ms.
  constructor(s) {
    this.s = s; this.off = new Map(); this.rest = new Map(); this.events = [];
    this.timer = setInterval(() => this.poll(), 10);
  }

  // Reads what was appended to each log file since the last poll.
  poll() {
    let names = [];
    try { names = fs.readdirSync(this.s.leanLog); } catch { return; }
    for (const n of names) {
      const f = path.join(this.s.leanLog, n);
      let size; try { size = fs.statSync(f).size; } catch { continue; }
      const off = this.off.get(f) || 0;
      if (size <= off) continue;
      const fd = fs.openSync(f, 'r');
      const buf = Buffer.alloc(size - off);
      fs.readSync(fd, buf, 0, buf.length, off);
      fs.closeSync(fd);
      this.off.set(f, size);
      const txt = (this.rest.get(f) || '') + buf.toString('utf8');
      const lines = txt.split('\n');
      this.rest.set(f, lines.pop());
      const t = now();
      for (const l of lines) {
        if (!l.includes('$/lean/fileProgress')) continue;
        const uri = (l.match(/"uri"\s*:\s*"([^"]+)"/) || [])[1] || '';
        this.events.push({ t, uri, done: /"processing"\s*:\s*\[\s*\]/.test(l) });
      }
    }
  }

  // Number of fileProgress events so far for a file name.
  count(file) { return this.events.filter((e) => e.uri.endsWith(file)).length; }

  // Number of "still processing" events so far for a file name (re-elaboration evidence).
  busy(file) { return this.events.filter((e) => e.uri.endsWith(file) && !e.done).length; }

  // Waits for a "processing: []" event of `file` after the first `after` events; its time or null.
  async done(file, after, timeoutMs = 900000) {
    const t0 = now();
    while (now() - t0 < timeoutMs) {
      const ev = this.events.filter((e) => e.uri.endsWith(file)).slice(after);
      const hit = ev.find((e) => e.done);
      if (hit && ev.some((e) => !e.done)) return hit.t;
      await sleep(10);
    }
    return null;
  }

  // Stops polling.
  stop() { clearInterval(this.timer); }
}

// Sets the window to 1440 x 900 points at a fixed place (window.resizeTo / moveTo in the page:
// Electron's DevTools endpoint has no Browser.setWindowBounds).
async function windowSize(s, w = 1440, h = 900, left = 400, top = 200) {
  await d.inPage(s, ({ w, h, left, top }) => { window.moveTo(left, top); window.resizeTo(w, h); }, { w, h, left, top });
  await sleep(400);
  const g = await d.inPage(s, () => [window.outerWidth, window.outerHeight]);
  s.windowId = g[0] === w && g[1] === h ? 'page' : null;
  if (!s.windowId) s.windowError = `window is ${g[0]} x ${g[1]} after resizeTo(${w}, ${h})`;
  return { ok: !!s.windowId, outer: g };
}

// Resizes the window from the page (one CDP round trip).
async function resizeTo(s, w, h = 900) {
  await d.inPage(s, ({ w, h }) => window.resizeTo(w, h), { w, h });
}

// Waits until the workbench is up and the lean4 extension has had time to settle.
async function settle(s, ms = 3000) {
  await s.page.waitForSelector('.monaco-workbench', { timeout: 60000 });
  await sleep(ms);
}

// The point in the middle of the active editor (for wheel events).
async function editorCentre(s) {
  return d.inPage(s, () => {
    const r = document.querySelector('.editor-group-container.active .monaco-editor').getBoundingClientRect();
    return { x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2) };
  });
}

// One wheel event over CDP at (x, y) with a vertical pixel delta (not awaited when `fire`).
function wheel(s, at, deltaY, fire = false) {
  const p = s.cdp.send('Input.dispatchMouseEvent',
    { type: 'mouseWheel', x: at.x, y: at.y, deltaX: 0, deltaY, pointerType: 'mouse' });
  return fire ? p.catch(() => {}) : p;
}

// The editor's scroll top in px after the frame that follows `ms` of quiet.
async function scrollTopAfter(s, ms = 300) {
  await sleep(ms);
  return (await d.geometry(s)).scrollTop;
}

// Scrolls the active editor back to the top (Cmd-Up) and returns the scroll top it reports.
async function toTop(s) {
  await d.key(s, 'Meta+ArrowUp');
  return scrollTopAfter(s, 300);
}

// Sends `deltas` as wheel events at times `atMs` (ms from now), each fired without waiting.
async function wheelTrace(s, at, deltas, atMs) {
  const t0 = performance.now();
  const sent = [];
  for (let i = 0; i < deltas.length; i++) {
    while (performance.now() - t0 < atMs[i]) {
      const left = atMs[i] - (performance.now() - t0);
      if (left > 3) await sleep(left - 2); else await new Promise((r) => setImmediate(r));
    }
    sent.push(wheel(s, at, deltas[i], true));
  }
  await Promise.all(sent);
}

// The display's refresh rate (Hz) for one-refresh shares: IDEIL_PARITY_REFRESH_HZ, else the common rate
// nearest to the 10th percentile of the frame intervals (a moving page draws most frames one refresh apart).
function displayHz(iv) {
  const fixed = Number(process.env.IDEIL_PARITY_REFRESH_HZ);
  if (fixed >= 24 && fixed <= 480) return fixed;
  if (!iv.length) return 120;
  const p10 = [...iv].sort((a, b) => a - b)[Math.floor(iv.length / 10)];
  const rates = [48, 50, 60, 75, 90, 100, 120, 144, 165, 240];
  return rates.reduce((b, r) => (Math.abs(1000 / r - p10) < Math.abs(1000 / b - p10) ? r : b), 120);
}

// Frames per second and interval stats from requestAnimationFrame times (ms).
function rafRate(ts) {
  const iv = []; for (let i = 1; i < ts.length; i++) iv.push(ts[i] - ts[i - 1]);
  const span = ts.length > 1 ? ts[ts.length - 1] - ts[0] : 0;
  const refresh = 1000 / displayHz(iv);
  const oneRefresh = iv.filter((x) => x < refresh * 1.5).length;
  return { frames: ts.length, fps: span ? Math.round(((ts.length - 1) * 1000 / span) * 10) / 10 : 0,
    oneRefreshShare: iv.length ? Math.round(oneRefresh / iv.length * 1000) / 10 : null, interval: stats(iv) };
}

// Presented frames per second inside [t0, t1] (trace µs) from PipelineReporter starts.
function tracedRate(tr, t0, t1) {
  const p = tr.presented.filter((t) => t >= t0 && t <= t1);
  const iv = []; for (let i = 1; i < p.length; i++) iv.push((p[i] - p[i - 1]) / 1000);
  return { frames: p.length, fps: p.length > 1 ? Math.round((p.length - 1) * 1e7 / (p[p.length - 1] - p[0])) / 10 : 0,
    interval: stats(iv) };
}

// Precise (trackpad-like) scrolling: CDP Input.synthesizeScrollGesture, which Chromium turns into
// precise-delta wheel events with phases; distance per gesture and the frame rate of a long one.
async function gestures(o, s, at) {
  const dist = {};
  for (const px of [100, 400]) {
    const runs = [];
    for (let r = 0; r < o.runs; r++) {
      const a = await toTop(s);
      await s.cdp.send('Input.synthesizeScrollGesture', { x: at.x, y: at.y, xDistance: 0, yDistance: -px, speed: 800, gestureSourceType: 'mouse', preventFling: true });
      runs.push((await scrollTopAfter(s, 400)) - a);
    }
    dist[px] = { runs, ...stats(runs) };
  }
  const long = [];
  for (let r = 0; r < o.runs; r++) {
    await toTop(s);
    await d.traceStart(s);
    const raf = await d.rafDuring(s, 1500, () => s.cdp.send('Input.synthesizeScrollGesture',
      { x: at.x, y: at.y, xDistance: 0, yDistance: -2400, speed: 2000, gestureSourceType: 'mouse', preventFling: true }));
    const tr = d.traceStats(await d.traceStop(s));
    const moved = raf.filter((x, i) => i > 0 && (x[1] !== raf[i - 1][1] || x[2] !== raf[i - 1][2])).map((x) => x[0]);
    long.push({ raf: rafRate(moved), types: Object.fromEntries(Object.entries(tr.lat).map(([k, v]) => [k, v.length])),
      toSwap: stats(Object.values(tr.lat).flat().map((x) => x.toSwap)) });
  }
  return { distance: dist, long: long, fps: stats(long.map((l) => l.raf.fps)),
    note: 'gestureSourceType mouse, speed 800 / 2000 px/s; preventFling (no momentum)' };
}

// Drags the side bar's sash over CDP mouse events until the side bar is `w` px wide.
async function restoreSidebar(s, w = 300) {
  const g = await d.inPage(s, () => { const r = document.querySelector('.part.sidebar').getBoundingClientRect(); return { x: r.right, y: r.top + r.height / 2, left: r.left }; });
  const to = g.left + w;
  await s.cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: g.x, y: g.y });
  await s.cdp.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: g.x, y: g.y, button: 'left', clickCount: 1 });
  for (let i = 1; i <= 10; i++) await s.cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: g.x + (to - g.x) * i / 10, y: g.y, button: 'left', buttons: 1 });
  await s.cdp.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: to, y: g.y, button: 'left', clickCount: 1 });
  await sleep(300);
  return d.inPage(s, () => document.querySelector('.part.sidebar').getBoundingClientRect().width);
}

// M2: wheel distance per delta, N notches in one frame, small steps, trace replay, rate while moving.
async function m2(o, s, res) {
  step('M2');
  const at = await editorCentre(s);
  await s.cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: at.x, y: at.y });
  const per = {};
  for (const dy of [4, 10, 40, 100, 120]) {
    const runs = [];
    for (let r = 0; r < o.runs; r++) {
      const a = await toTop(s); await wheel(s, at, dy); runs.push((await scrollTopAfter(s)) - a);
    }
    per[dy] = { runs, ...stats(runs) };
  }
  const burst = {};
  for (const n of [1, 3, 5, 10]) {
    const runs = [];
    for (let r = 0; r < o.runs; r++) {
      const a = await toTop(s);
      await Promise.all(Array.from({ length: n }, () => wheel(s, at, 40, true)));
      runs.push((await scrollTopAfter(s, 400)) - a);
    }
    burst[n] = { runs, ...stats(runs), perNotch: Math.round(stats(runs).median / n * 100) / 100 };
  }
  const small = [];
  for (let r = 0; r < o.runs; r++) {
    const a = await toTop(s);
    await wheelTrace(s, at, Array(100).fill(4), Array.from({ length: 100 }, (_, i) => i * 8.333));
    small.push((await scrollTopAfter(s, 400)) - a);
  }
  const fling = Array.from({ length: 60 }, (_, k) => Math.round(30 * 0.93 ** k * 100) / 100);
  const flingSum = fling.reduce((a, b) => a + b, 0);
  const replay = {};
  for (const [hz, dt] of [[120, 8.333], [60, 16.667]]) {
    const runs = [];
    for (let r = 0; r < o.runs; r++) {
      const a = await toTop(s);
      await wheelTrace(s, at, fling, fling.map((_, i) => i * dt));
      runs.push((await scrollTopAfter(s, 400)) - a);
    }
    replay[hz] = { runs, ...stats(runs) };
  }
  const moving = [];
  for (let r = 0; r < o.runs; r++) {
    await toTop(s);
    await d.traceStart(s);
    const raf = await d.rafDuring(s, 1300, () => wheelTrace(s, at, Array(120).fill(10),
      Array.from({ length: 120 }, (_, i) => i * 8.333)));
    const ev = await d.traceStop(s, r === 0 ? path.join(s.dir, 'm2-moving.trace.json') : null);
    const tr = d.traceStats(ev);
    const ts = raf.map((x) => x[0]);
    const tops = raf.map((x) => x[1]).filter((x) => x !== null);
    let mono = true; for (let i = 1; i < tops.length; i++) if (tops[i] > tops[i - 1] + 0.5 && raf[i][2] === raf[i - 1][2]) mono = false;
    const first = tr.presented.length ? tr.presented[0] : 0;
    moving.push({ raf: rafRate(ts.slice(1, -1)), traced: tracedRate(tr, first, first + 1.2e6),
      wheelLatency: stats((tr.lat.MOUSE_WHEEL || []).map((x) => x.ms)),
      wheelToSwap: stats((tr.lat.MOUSE_WHEEL || []).map((x) => x.toSwap)),
      latencyTypes: Object.fromEntries(Object.entries(tr.lat).map(([k, v]) => [k, v.length])), monotone: mono });
  }
  res.M2 = {
    perDelta: per, burst, small100x4: { runs: small, ...stats(small) },
    replay: { trace: 'synthetic fling: 60 deltas 30 px x 0.93^k', sum: Math.round(flingSum * 100) / 100, ...replay },
    moving: { runs: moving, rafFps: stats(moving.map((m) => m.raf.fps)), tracedFps: stats(moving.map((m) => m.traced.fps)),
      wheelToPresentMs: stats(moving.flatMap((m) => (m.wheelLatency ? [m.wheelLatency.median] : []))),
      wheelToSwapMs: stats(moving.flatMap((m) => (m.wheelToSwap ? [m.wheelToSwap.median] : []))) },
    precise: await gestures(o, s, at),
    method: 'CDP Input.dispatchMouseEvent mouseWheel (pixel deltas) over the editor; distance from the line-number gutter positions; frames from requestAnimationFrame in the page and PipelineReporter in the Chromium trace',
    sees: 'how VS Code maps a delivered delta to distance (no lost events, sub-line), frame production and presentation while scrolling, wheel event to presented frame',
    blind: 'the macOS input path (NSEvent phases, momentum, precise flag: CDP events carry none), the compositor and the panel after presentation; what a physical notch delivers (a hand check)',
  };
}

// M3: 40 keystrokes 60 ms apart at the end of big5k.lean; key to presented frame, key to drawn frame.
async function m3(o, s, res) {
  step('M3');
  const runs = [];
  for (let r = 0; r < o.runs; r++) {
    await d.key(s, 'Meta+ArrowDown'); await d.key(s, 'End'); await d.key(s, 'Enter');
    await sleep(300);
    await d.inPage(s, () => {
      window.__fe3keys = [];
      if (window.__fe3keysOn) return;
      window.__fe3keysOn = true;
      const ed = () => document.querySelector('.editor-group-container.active .monaco-editor .view-lines');
      window.addEventListener('keydown', (e) => {
        const t = e.timeStamp; const len = ed().textContent.length;
        const tick = (ft) => { if (ed().textContent.length !== len) window.__fe3keys.push([t, ft, performance.now()]); else requestAnimationFrame(tick); };
        requestAnimationFrame(tick);
      }, { capture: true });
    });
    await d.traceStart(s);
    for (let i = 0; i < 40; i++) { const t = now(); await s.page.keyboard.press('x'); await sleep(Math.max(0, 60 - (now() - t))); }
    await sleep(300);
    const ev = await d.traceStop(s, r === 0 ? path.join(s.dir, 'm3-typing.trace.json') : null);
    const tr = d.traceStats(ev);
    const keys = await d.inPage(s, () => window.__fe3keys);
    runs.push({ keyToPresented: stats((tr.lat.KEY_PRESSED || tr.lat.CHAR || []).map((x) => x.ms)),
      keyToSwap: stats((tr.lat.KEY_PRESSED || []).map((x) => x.toSwap)),
      keyToDrawnFrame: stats(keys.map((k) => k[1] - k[0])), n: keys.length,
      latencyTypes: Object.fromEntries(Object.entries(tr.lat).map(([k, v]) => [k, v.length])) });
    await d.key(s, 'Meta+Z'); await sleep(200);
  }
  res.M3 = { runs, keyToPresentedMedian: stats(runs.map((r) => r.keyToPresented?.median)),
    keyToPresentedP95: stats(runs.map((r) => r.keyToPresented?.p95)),
    keyToSwapMedian: stats(runs.map((r) => r.keyToSwap?.median)), keyToSwapP95: stats(runs.map((r) => r.keyToSwap?.p95)),
    keyToDrawnFrameMedian: stats(runs.map((r) => r.keyToDrawnFrame?.median)),
    method: 'CDP Input.dispatchKeyEvent (Playwright keyboard) into the focused editor; Chromium trace EventLatency (event creation to presentation feedback) and, in the page, keydown timeStamp to the requestAnimationFrame of the frame whose DOM holds the character',
    sees: 'app-level latency from the injected key to the presented frame, including the renderer, compositor and GPU process up to the swap acknowledgement',
    blind: 'the OS input path before Chromium (HID, WindowServer, NSEvent) and the display after the swap (no capture tool); a key injected over CDP skips the native menu-key handling',
  };
}

// Waits until the active editor shows a line `-- line <k>` with k at least `from`; returns the
// wall-clock ms of that animation frame (null after `timeoutMs`).
async function waitLineFrom(s, from, timeoutMs = 20000) {
  return d.inPage(s, ({ from, timeoutMs }) => new Promise((res) => {
    const t0 = performance.now();
    const tick = () => {
      const ed = document.querySelector('.editor-group-container.active .monaco-editor .view-lines');
      const m = ed && [...ed.textContent.replace(/\u00a0/g, ' ').matchAll(/-- line (\d+)/g)].some((x) => +x[1] >= from);
      if (m) return res(performance.timeOrigin + performance.now());
      if (performance.now() - t0 > timeoutMs) return res(null);
      requestAnimationFrame(tick);
    };
    tick();
  }), { from, timeoutMs });
}

// Far jumps in the 500,001-line file (M6, FX7): C-End (Cmd-Down) and Go to Line 375000 (Ctrl-G),
// each from the top; the time from the input to the first frame that shows the lines there. (A
// drag of the scroll bar's slider over CDP did not move VS Code's view, so that jump has no figure.)
async function farJumps(o, s, res) {
  step('M6 far jumps');
  const runs = { cEnd: [], goLine: [] };
  for (let r = 0; r < o.runs; r++) {
    await d.key(s, 'Meta+ArrowUp'); await sleep(800);
    let t = now(); await d.key(s, 'Meta+ArrowDown');
    let f = await waitLineFrom(s, 499000);
    runs.cEnd.push(f ? Math.round(f - t) : null);
    await d.key(s, 'Meta+ArrowUp'); await sleep(800);
    await d.key(s, 'Control+G'); await sleep(250); await s.page.keyboard.type('375000'); await sleep(250);
    t = now(); await d.key(s, 'Enter');
    f = await waitLineFrom(s, 374980);
    runs.goLine.push(f ? Math.round(f - t) : null);
  }
  await d.key(s, 'Meta+ArrowUp'); await sleep(500);
  res.M6far = { cEnd: { runs: runs.cEnd, ...stats(runs.cEnd) }, goLine: { runs: runs.goLine, ...stats(runs.goLine) },
    method: 'CDP keys (Cmd-Down; Ctrl-G 375000 Enter), each from the top; input to the first requestAnimationFrame whose view lines show the target lines',
    sees: 'VS Code with its large-file optimisations (no tokenisation over 300k lines): the jump and the first frame of the new lines',
    blind: 'the frame after that one (presentation); colours (VS Code shows the file uncoloured)' };
}

// M1: window width steps 1500 -> 600 pt over CDP with the caret at column 5 and at column 200.
async function m1(o, s, res) {
  step('M1');
  if (!s.windowId) { res.M1 = { error: s.windowError || 'no window id' }; return; }
  const out = {};
  for (const col of [5, 200]) {
    const runs = [];
    for (let r = 0; r < o.runs; r++) {
      await resizeTo(s, 1500);
      await sleep(500);
      const side0 = await restoreSidebar(s, 300);
      await d.gotoLine(s, 10, col); await sleep(300);
      await d.inPage(s, () => {
        window.__fe3rs = [];
        const tick = (t) => {
          const ed = document.querySelector('.editor-group-container .monaco-editor');
          const span = ed && ed.querySelector('.view-lines .view-line span');
          const wb = document.querySelector('.monaco-workbench');
          window.__fe3rs.push([t, window.innerWidth, wb ? wb.getBoundingClientRect().width : null,
            span ? span.getBoundingClientRect().left : null,
            document.querySelector('.part.sidebar')?.getBoundingClientRect().width ?? 0,
            ed ? ed.getBoundingClientRect().width : null]);
          if (!window.__fe3stop) requestAnimationFrame(tick);
        };
        window.__fe3stop = false; requestAnimationFrame(tick);
      });
      await d.traceStart(s);
      const t0 = performance.now();
      for (let i = 0, w = 1500; w >= 600; i++, w -= 10) {
        while (performance.now() - t0 < i * 8.333) await new Promise((r2) => setImmediate(r2));
        await resizeTo(s, w);
      }
      await sleep(300);
      const ev = await d.traceStop(s, r === 0 && col === 5 ? path.join(s.dir, 'm1-resize.trace.json') : null);
      const fr = await d.inPage(s, () => { window.__fe3stop = true; return window.__fe3rs; });
      const moving = fr.filter((f, i) => i > 0 && f[1] !== fr[0][1] && f[1] > 600);
      const stale = moving.filter((f) => f[2] !== null && Math.abs(f[2] - f[1]) > 0.5).length;
      const full = fr.filter((f) => Math.abs(f[4] - side0) < 0.5);
      const xs = full.map((f) => f[3]).filter((x) => x !== null);
      const side = fr.map((f) => f[4]);
      const shrink = fr.find((f) => f[4] < side0 - 0.5);
      const tr = d.traceStats(ev);
      runs.push({ raf: rafRate(moving.map((f) => f[0])), staleShare: moving.length ? Math.round(stale / moving.length * 1000) / 10 : null,
        textXRange: xs.length ? Math.round((Math.max(...xs) - Math.min(...xs)) * 10) / 10 : null,
        sidebarRange: [Math.min(...side), Math.max(...side)],
        sidebarStart: Math.round(side0), sidebarShrinkAt: shrink ? { windowW: shrink[1], editorW: Math.round(shrink[5]) } : null,
        tracedFrames: tr.presented.length, steps: 91 });
    }
    out[`col${col}`] = { runs, fps: stats(runs.map((r) => r.raf.fps)), staleShare: stats(runs.map((r) => r.staleShare)),
      textXRange: stats(runs.map((r) => r.textXRange)) };
  }
  await windowSize(s);
  res.M1 = { ...out,
    method: 'window.resizeTo from the page over CDP: 91 width steps 1500 -> 600 pt, one per 8.3 ms; per animation frame the window width, the workbench width, the first text span x, the side bar and editor widths',
    textX: 'range of the first text span\'s x over the frames in which the side bar still had its starting width (the editor above its minimum)',
    sees: 'layout stability (text x, side bar width, where the side bar starts to shrink) and frame production while the window size changes programmatically',
    blind: 'a real live resize (AppKit live-resize mode, the user dragging the edge, the window server); the rate here is bounded by the CDP round trip per step, not by a drag',
  };
}

// M4: launch to the first paint and to the restored editor (renderer performance marks), N launches.
async function launchRuns(o, res) {
  const runs = [];
  for (let r = 0; r < o.runs + 1; r++) {
    const s = await d.launch(o, `launch-${r}`, [o.project, path.join(o.project, 'big5k.lean')]);
    try {
      const textAt = await d.waitText(s, '-- line 1');
      await sleep(1500);
      const m = await d.inPage(s, () => ({ origin: performance.timeOrigin,
        marks: performance.getEntriesByType('mark').map((e) => [e.name, e.startTime]),
        paint: performance.getEntriesByType('paint').map((e) => [e.name, e.startTime]) }));
      const at = (name) => { const x = m.marks.find((e) => e[0] === name); return x ? Math.round(m.origin + x[1] - s.t0) : null; };
      const fcp = m.paint.find((e) => e[0] === 'first-contentful-paint');
      runs.push({ warm: r > 0, rendererStart: Math.round(m.origin - s.t0),
        firstContentfulPaint: fcp ? Math.round(m.origin + fcp[1] - s.t0) : null,
        didStartWorkbench: at('code/didStartWorkbench'), didRestoreEditors: at('code/didRestoreEditors') ?? at('code/didRestoreEditors'),
        textSeenBy: textAt ? Math.round(textAt - s.t0) : null, marks: m.marks.map((e) => e[0]) });
    } finally { await d.quit(o, s); }
    await sleep(1000);
  }
  const warm = runs.filter((r) => r.warm);
  res.M4 = { runs: runs.map(({ marks, ...r }) => r), marksSeen: runs[0]?.marks,
    firstContentfulPaint: stats(warm.map((r) => r.firstContentfulPaint)),
    didRestoreEditors: stats(warm.map((r) => r.didRestoreEditors)), textSeenBy: stats(warm.map((r) => r.textSeenBy)),
    cold: runs[0],
    method: 'spawn of the copy (Date.now) to the renderer\'s first-contentful-paint and to VS Code\'s code/didRestoreEditors performance mark (performance.timeOrigin + startTime); run 0 is the first start of a fresh profile clone and is reported apart',
    sees: 'process start to the first painted workbench and to the restored editor with the file, as the renderer timeline records them',
    blind: 'the time until the window server shows the pixels; Launch Services and dock activation (the copy is exec\'d, not opened); a cold start after a reboot (the OS file cache is warm)',
  };
}

// M5: Quick Open of a Lean file to its text and to the end of its elaboration, N times.
async function m5(o, s, res, log, file, firstLine) {
  step('M5');
  const runs = [];
  for (let r = 0; r < o.runs; r++) {
    const before = log.count(file);
    const t = await d.quickOpen(s, path.join(o.project, 'RokickiConstant', file));
    const text = await d.waitText(s, firstLine, 30000);
    if (!text) {
      // The page's own rendering (CDP Page.captureScreenshot), kept in the run folder to debug a stuck open.
      await within(s.page.screenshot({ path: path.join(s.dir, `m5-no-text-${r}.png`) }), 5000);
      step(`M5 run ${r}: no text; title ${await within(s.page.title(), 2000)}`);
    }
    const done = await log.done(file, before, 240000);
    runs.push({ text: text ? Math.round(text - t) : null, diagnostics: done ? done - t : null });
    if (r < o.runs - 1) { await d.key(s, 'Meta+W'); await sleep(2500); }
  }
  res.M5 = { file, runs, text: stats(runs.map((r) => r.text)), diagnostics: stats(runs.map((r) => r.diagnostics)),
    method: 'Enter of Quick Open (Cmd-P) to the first animation frame whose editor DOM holds the file\'s first line; and to the Lean server\'s $/lean/fileProgress with an empty processing list (server log, LEAN_SERVER_LOG_DIR, polled every 10 ms)',
    sees: 'the editor\'s time to show the text, and the full elaboration as the server reports it (all diagnostics are published before it)',
    blind: 'when the squiggles are painted (the decorations follow the diagnostics within a frame or so; not traced); the log poll adds up to 10 ms',
  };
}

// M7: cursor Down / Up between two lines with different goals; key to the infoview showing the change.
async function m7(o, s, res, key = 'M7') {
  step('M7');
  await d.gotoLine(s, 60, 3); await sleep(1500);
  const info = await infoviewFrame(s);
  if (!info) { res[key] = { error: 'infoview frame not found' }; return; }
  // Warm-up: the infoview shows the goal at 60:3 (its webview may still be loading after the open).
  const ready = await within(info.evaluate(() => new Promise((ok) => {
    const t0 = performance.now();
    const tick = () => { const t = document.body.innerText; if (t.includes('Tactic state') && !t.includes('hN :')) return ok(true); if (performance.now() - t0 > 60000) return ok(false); setTimeout(tick, 50); };
    tick();
  })), 65000);
  step(`M7 infoview ready: ${ready}`);
  const runs = [];
  for (let r = 0; r < o.runs * 2; r++) {
    const want = r % 2 === 0; // Down: hN appears; Up: it goes
    const before = await within(info.evaluate(() => /hN\s*:/.test(document.body.innerText)), 2000);
    if (before === want) { runs.push({ dom: null, skipped: 'already in the target state' }); await d.key(s, want ? 'ArrowDown' : 'ArrowUp'); await sleep(800); continue; }
    const p = within(info.evaluate((want) => new Promise((ok) => {
      // A MutationObserver, not requestAnimationFrame: Chromium throttles animation frames in this
      // cross-origin webview frame, so a rAF loop there can stall for seconds.
      const has = () => /hN\s*:/.test(document.body.innerText);
      const done = () => { mo.disconnect(); clearInterval(iv); ok({ dom: performance.timeOrigin + performance.now() }); };
      const mo = new MutationObserver(() => { if (has() === want) done(); });
      mo.observe(document.body, { subtree: true, childList: true, characterData: true });
      const iv = setInterval(() => { if (has() === want) done(); }, 20);
      setTimeout(() => { mo.disconnect(); clearInterval(iv); ok(null); }, 20000);
    }), want), 25000);
    await sleep(30);
    const keyAt = d.inPage(s, () => new Promise((ok) => window.addEventListener('keydown', (e) => ok(performance.timeOrigin + e.timeStamp), { capture: true, once: true })));
    await sleep(20);
    await d.key(s, want ? 'ArrowDown' : 'ArrowUp');
    const [k, seen] = await Promise.all([within(keyAt, 5000), p]);
    runs.push(seen && k ? { dom: Math.round(seen.dom - k) } : { dom: null });
    await sleep(400);
  }
  res[key] = { runs, dom: stats(runs.map((r) => r.dom)),
    method: 'cursor Down / Up (CDP key) between PartialSums.lean lines 60 and 61 (column 3), which differ by the hypothesis hN; keydown timeStamp in the workbench to the infoview webview\'s DOM mutation that shows (or removes) hN (MutationObserver; epoch clocks of the two processes)',
    sees: 'the round trip editor -> extension host -> Lean server -> infoview webview -> its DOM and the next frame',
    blind: 'the painting of the webview frame and its compositing into the window (animation frames in the webview are throttled by Chromium, so no frame time is taken there) and the display',
  };
}

// The lean4 infoview's innermost frame (the one that renders goals).
async function infoviewFrame(s, timeoutMs = 20000) {
  const t0 = now();
  while (now() - t0 < timeoutMs) {
    for (const f of s.page.frames()) {
      try {
        const ok = await within(f.evaluate(() => !!document.querySelector('#react_root') || /Tactic state|No info found|goals?/.test(document.body?.innerText || '')), 2000);
        if (ok && f !== s.page.mainFrame()) return f;
      } catch { /* detached */ }
    }
    await sleep(250);
  }
  return null;
}

// M8 and M9: memory of the tree by role, and CPU over five 10 s windows of idling.
async function m8m9(o, s, res, label) {
  step(`M8 M9 ${label}`);
  const mem = d.treeUsage(s);
  res[`M8${label}`] = { ...mem, method: 'ps rss of the copy\'s whole process tree (main, renderer, GPU, utility and plugin helpers, extension host, lake serve, the Lean watchdog and file workers), summed and per role',
    sees: 'resident memory per process, as for IDEiL', blind: 'shared pages are counted once per process (RSS); no footprint / compressed memory' };
  const cpu = [];
  await sleep(20000); // let layout, the extension host and the Lean worker settle first
  for (let r = 0; r < o.runs; r++) {
    const a = d.treeUsage(s).cpuS; await sleep(10000); const b = d.treeUsage(s).cpuS;
    cpu.push(Math.round((b - a) / 10 * 1000) / 10);
  }
  res[`M9${label}`] = { runs: cpu, ...stats(cpu), unit: '% of one core',
    method: 'cpu time of the whole tree (ps time) over 10 s windows, 20 s after the last action, with the file open, elaboration finished, the editor focused (focus emulation: the caret blinks)',
    sees: 'CPU of every process the copy runs', blind: 'the window server\'s and the GPU driver\'s share outside the tree' };
}

// M10: the goal after "Lean 4: Server: Restart File" (the file re-elaborated from its imports, the
// caret kept at 61:3) and keystroke latency, idle and beside 24 default-QoS burners.
async function m10(o, s, res, log) {
  step('M10');
  await d.gotoLine(s, 61, 3); await sleep(1500);
  const phase = async (label) => {
    const goals = [];
    for (let r = 0; r < o.runs; r++) {
      step(`M10 ${label} restart ${r}`);
      const before = log.count('PartialSums.lean');
      await d.key(s, 'Meta+Shift+P'); await sleep(400);
      await s.page.keyboard.type('Lean 4: Server: Restart File', { delay: 5 });
      try {
        await s.page.waitForFunction(() => [...document.querySelectorAll('.quick-input-list .monaco-list-row.focused')]
          .some((r) => r.textContent.includes('Restart File')), null, { timeout: 15000 });
      } catch { await d.key(s, 'Escape'); goals.push(null); step('M10 palette did not list Restart File'); continue; }
      const t = now();
      await d.key(s, 'Enter');
      const done = await log.done('PartialSums.lean', before, 300000);
      goals.push(done ? done - t : null);
      await sleep(1500);
    }
    // Keys on a new last line (a comment), then the file reverted; the caret goes back to 61:3.
    await d.key(s, 'Meta+ArrowDown'); await d.key(s, 'End'); await d.key(s, 'Enter');
    await s.page.keyboard.type('-- ', { delay: 20 });
    await d.traceStart(s);
    for (let i = 0; i < 20; i++) { await s.page.keyboard.press('x'); await sleep(60); }
    await sleep(300);
    const tr = d.traceStats(await d.traceStop(s));
    await d.key(s, 'Meta+Shift+P'); await sleep(400);
    await s.page.keyboard.type('File: Revert File', { delay: 5 }); await sleep(600); await d.key(s, 'Enter'); await sleep(1500);
    await d.gotoLine(s, 61, 3); await sleep(1500);
    const keys = tr.lat.KEY_PRESSED || [];
    return { goals, goal: stats(goals), keys: stats(keys.map((x) => x.ms)), keysToSwap: stats(keys.map((x) => x.toSwap)) };
  };
  const idle = await phase('idle');
  const burners = Array.from({ length: 24 }, () => spawn('/usr/bin/yes', [], { stdio: 'ignore' }));
  let loaded;
  try { await sleep(1000); loaded = await phase('loaded'); } finally { for (const b of burners) b.kill('SIGKILL'); }
  res.M10 = { idle, loaded, goalRatio: idle.goal && loaded.goal ? Math.round(loaded.goal.median / idle.goal.median * 100) / 100 : null,
    method: 'PartialSums.lean open; "Lean 4: Server: Restart File" from the command palette (the worker restarts and re-elaborates from the imports): its Enter to the Lean server\'s fileProgress with nothing left (the log, polled every 10 ms); then 20 keys 60 ms apart on a new comment line (EventLatency; the file reverted after); idle, then beside 24 /usr/bin/yes at default QoS',
    sees: 'how much a saturated machine slows the Lean server (a full re-elaboration from the imports) and the editor under VS Code', blind: 'QoS of VS Code\'s own threads is VS Code\'s; nothing is changed; the machine\'s other load adds to both phases' };
}

// M11 and M12 on a PrimeNumberTheoremAnd copy: elaboration to done; return to an elaborated tab.
async function pnt(o, s, res, log) {
  step('M11');
  const files = [['ZetaAppendix.lean', 'PrimeNumberTheoremAnd/IEANTN/ZetaAppendix.lean'], ['Wiener.lean', 'PrimeNumberTheoremAnd/Wiener.lean']];
  const m11 = {};
  for (const [name, rel] of files) {
    const runs = [];
    for (let r = 0; r < o.runs; r++) {
      const before = log.count(name);
      const t = await d.quickOpen(s, path.join(o.project, rel));
      const done = await log.done(name, before);
      runs.push(done ? Math.round(done - t) : null);
      await sleep(1000);
      if (r < o.runs - 1) { await d.key(s, 'Meta+W'); await sleep(3000); }
    }
    m11[name] = { runs, ...stats(runs) };
  }
  res.M11 = { ...m11, method: 'Quick Open Enter to the Lean server\'s fileProgress with an empty processing list (the full diagnostics), each run a fresh open after closing the tab (the worker ends with the tab)',
    sees: 'the Lean server\'s (lean --server through lake serve, Elab.async on) time to finish the file under VS Code', blind: 'when the last squiggle is painted (follows within a frame)' };
  await m8m9({ ...o, runs: 1 }, s, res, 'pnt');
  // M12: ZetaAppendix and Wiener both open and done; switch between the tabs.
  const sw = [];
  for (let r = 0; r < o.runs * 2; r++) {
    const [name, rel] = files[r % 2 === 0 ? 0 : 1];
    const busy = log.busy(name);
    const t = await d.quickOpen(s, path.join(o.project, rel));
    const text = await d.waitText(s, '', 10000);
    await sleep(3000);
    sw.push({ to: name, shown: text ? Math.round(text - t) : null, reElaborated: log.busy(name) > busy });
  }
  res.M12 = { runs: sw, shown: stats(sw.map((x) => x.shown)), reElaborations: sw.filter((x) => x.reElaborated).length,
    method: 'with both files open and elaborated, Quick Open to the other tab; time to its first frame; the Lean log is checked for new "processing" notifications of that file in the 3 s after',
    sees: 'whether VS Code\'s Lean server keeps the file\'s worker (no re-elaboration) and how fast the finished state is back', blind: 'the painting of the restored squiggles (they are in the editor model already)' };
}

// The `probe` session: what the page, the frames and a short trace expose (to adapt selectors).
async function probe(o, s, res) {
  res.probe = await d.inPage(s, () => ({ title: document.title, url: location.href,
    marks: performance.getEntriesByType('mark').map((e) => e.name),
    editors: document.querySelectorAll('.monaco-editor').length,
    groups: document.querySelectorAll('.editor-group-container').length,
    sidebar: !!document.querySelector('.part.sidebar'),
    notifications: [...document.querySelectorAll('.notification-toast, .notifications-toasts .monaco-list-row')].map((n) => n.innerText.slice(0, 200)),
    statusbar: [...document.querySelectorAll('.statusbar-item')].map((n) => n.innerText).filter(Boolean).slice(0, 30) }));
  res.probe.geometry = await d.geometry(s);
  res.probe.frames = s.page.frames().map((f) => f.url().slice(0, 160));
  await d.traceStart(s);
  await s.page.keyboard.press('x'); await sleep(200); await s.page.keyboard.press('Backspace'); await sleep(300);
  const ev = await d.traceStop(s, path.join(s.dir, 'probe.trace.json'));
  const tr = d.traceStats(ev);
  res.probe.trace = { events: ev.length, names: tr.names, lat: Object.fromEntries(Object.entries(tr.lat).map(([k, v]) => [k, v.map((x) => x.ms)])), presented: tr.presented.length };
  res.probe.leanLogs = fs.existsSync(s.leanLog) ? fs.readdirSync(s.leanLog) : [];
  res.probe.window = { ok: !!s.windowId, error: s.windowError || null };
  res.probe.usage = d.treeUsage(s);
}

// The observation session's extra files: 120 small files (a tree longer than its view) and a file of
// 80 distinct words (a suggestion list longer than its view).
function obsFixtures(dir) {
  const many = path.join(dir, 'many'); fs.mkdirSync(many, { recursive: true });
  for (let i = 1; i <= 120; i++) fs.writeFileSync(path.join(many, `f${String(i).padStart(3, '0')}.lean`), `-- file ${i}\n`);
  fs.writeFileSync(path.join(dir, 'words.lean'), Array.from({ length: 80 }, (_, i) => `-- word${String(i).padStart(3, '0')}`).join('\n') + '\n');
}

// A CDP mouse event of `type` at (x, y).
async function mouse(s, type, x, y, button = 'left', buttons = 0) {
  await s.cdp.send('Input.dispatchMouseEvent', { type, x, y, button, buttons, clickCount: 1 });
}

// A left press at (x, y), moves to (x + dx, y + dy) in ten steps, and the release there.
async function dragBy(s, x, y, dx, dy) {
  await mouse(s, 'mouseMoved', x, y);
  await mouse(s, 'mousePressed', x, y, 'left', 1);
  for (let i = 1; i <= 10; i++) await mouse(s, 'mouseMoved', x + dx * i / 10, y + dy * i / 10, 'left', 1);
  await mouse(s, 'mouseReleased', x + dx, y + dy, 'left', 0);
  await sleep(400);
}

// The rows of the list (or tree) whose root matches `sel`: the list's view rectangle, its rows'
// tops and heights relative to it, and whether the last drawn row is cut by the bottom.
async function listRows(s, sel) {
  return d.inPage(s, (sel) => {
    const list = document.querySelector(sel);
    if (!list) return null;
    const v = (list.querySelector('.monaco-scrollable-element') || list).getBoundingClientRect();
    const rows = [...list.querySelectorAll('.monaco-list-row')].map((r) => {
      const b = r.getBoundingClientRect();
      return { top: Math.round((b.top - v.top) * 100) / 100, h: b.height, text: r.innerText.split('\n')[0].slice(0, 40) };
    }).sort((a, b) => a.top - b.top);
    const shown = rows.filter((r) => r.top + r.h > 0 && r.top < v.height);
    const last = shown[shown.length - 1];
    const rowsEl = list.querySelector('.monaco-list-rows');
    return { viewH: v.height, viewTop: v.top, viewLeft: v.left, viewW: v.width, rowH: rows[0]?.h ?? null,
      first: shown[0] ?? null, last: last ?? null, shownCount: shown.length,
      lastCut: !!last && last.top + last.h > v.height + 0.5, rowsTop: rowsEl ? rowsEl.style.top : null };
  }, sel);
}

// An editor's view: the view rectangle, the line height, the first and last drawn lines, whether
// the last is cut by the bottom, and the caret's place from the status bar.
async function editorView(s, sel = '.editor-group-container.active .monaco-editor') {
  return d.inPage(s, (sel) => {
    const ed = document.querySelector(sel);
    if (!ed) return null;
    const g = ed.querySelector('.overflow-guard').getBoundingClientRect();
    const ls = [...ed.querySelectorAll('.view-lines .view-line')].map((l) => {
      const b = l.getBoundingClientRect();
      return { top: Math.round((b.top - g.top) * 100) / 100, h: b.height, text: l.textContent.replace(/ /g, ' ').slice(0, 30) };
    }).sort((a, b) => a.top - b.top);
    const shown = ls.filter((l) => l.top + l.h > 0 && l.top < g.height);
    const caret = [...document.querySelectorAll('.statusbar-item')].map((n) => n.innerText).find((t) => /Ln \d+/.test(t)) || null;
    return { viewTop: g.top, viewLeft: g.left, viewW: g.width, viewH: g.height, lineH: ls[0]?.h ?? null,
      first: shown[0] ?? null, last: shown[shown.length - 1] ?? null, shownCount: shown.length,
      lastCut: shown.length ? shown[shown.length - 1].top + shown[shown.length - 1].h > g.height + 0.5 : null, caret };
  }, sel);
}

// The rectangle of the first element matching `sel` (null when none).
async function rectOf(s, sel) {
  return d.inPage(s, (sel) => { const e = document.querySelector(sel); if (!e) return null;
    const b = e.getBoundingClientRect(); return { x: b.left, y: b.top, w: b.width, h: b.height }; }, sel);
}

// The vertical or horizontal sash whose centre line is nearest to `at`.
async function sashNear(s, orient, at) {
  return d.inPage(s, ({ orient, at }) => {
    const ss = [...document.querySelectorAll(`.monaco-sash.${orient}`)].map((e) => e.getBoundingClientRect())
      .filter((b) => b.width > 0 && b.height > 0);
    const c = (b) => (orient === 'vertical' ? b.left + b.width / 2 : b.top + b.height / 2);
    ss.sort((a, b) => Math.abs(c(a) - at) - Math.abs(c(b) - at));
    const b = ss[0]; return b ? { x: b.left, y: b.top, w: b.width, h: b.height } : null;
  }, { orient, at });
}

// Drags the sash nearest to `at` by `delta`, pressed `off` px into it at `cross` along it; the
// measured size before and after.
async function sashDrag(s, orient, at, cross, off, delta, measure) {
  const sh = await sashNear(s, orient, at);
  if (!sh) return null;
  const m0 = await measure();
  const x = orient === 'vertical' ? sh.x + off : cross; const y = orient === 'vertical' ? cross : sh.y + off;
  await dragBy(s, x, y, orient === 'vertical' ? delta : 0, orient === 'vertical' ? 0 : delta);
  const m1 = await measure();
  return { sash: sh, pressOffset: off, pointerMoved: delta, before: m0, after: m1, change: Math.round((m1 - m0) * 100) / 100 };
}

// The terminal's view: its first DOM row, the rows' transform, the row height, the scroll top of
// its scrolled element and the slider's place.
async function termView(s) {
  return d.inPage(s, () => {
    const t = document.querySelector('.terminal-wrapper.active .xterm') || document.querySelector('.xterm');
    if (!t) return null;
    const rows = t.querySelector('.xterm-rows');
    const sc = [...t.querySelectorAll('*')].find((e) => e.scrollHeight > e.clientHeight + 4);
    const sl = t.querySelector('.slider');
    const b = t.getBoundingClientRect();
    return { firstRow: rows?.firstElementChild?.textContent ?? null, rowsTransform: rows ? getComputedStyle(rows).transform : null,
      rowH: rows?.firstElementChild?.getBoundingClientRect().height ?? null, scrollTop: sc ? sc.scrollTop : null,
      sliderTop: sl ? sl.style.top : null, rect: { x: b.left, y: b.top, w: b.width, h: b.height } };
  });
}

// The Welcome page's container, its header, the element that scrolls and its scroll top.
async function welcomeView(s) {
  return d.inPage(s, () => {
    const c = document.querySelector('.gettingStartedContainer');
    const h = c && c.querySelector('.header, h1');
    const sc = c ? [...c.querySelectorAll('*')].find((e) => e.scrollHeight > e.clientHeight + 4 && getComputedStyle(e).overflowY !== 'visible') : null;
    const r = (e) => { if (!e) return null; const b = e.getBoundingClientRect(); return { x: b.left, y: b.top, w: b.width, h: b.height }; };
    return { container: r(c), header: r(h), headerText: h ? h.innerText.slice(0, 40) : null, scroller: sc ? String(sc.className).slice(0, 60) : null,
      scrollerRect: r(sc), scrollTop: sc ? sc.scrollTop : null };
  });
}

// A left click at (x, y) (move, press, release) and a short wait.
async function click(s, x, y, wait = 500) {
  await mouse(s, 'mouseMoved', x, y); await mouse(s, 'mousePressed', x, y, 'left', 1);
  await mouse(s, 'mouseReleased', x, y, 'left', 0); await sleep(wait);
}

// Observation session for scrolling and layout details: the partly visible row at rest in the
// editor and the lists, a press on it, which surfaces scroll by pixels (suggest, Output, terminal,
// menus), the Welcome page, a divider drag from an off-centre press, the panel's first height.
async function scrollObs(o, s, res) {
  const shots = path.join(o.out, 'scrollobs'); fs.mkdirSync(shots, { recursive: true });
  const shot = async (name) => { try { await s.page.screenshot({ path: path.join(shots, `${name}.png`) }); } catch { /* optional */ } };
  const ob = {};
  const at = await editorCentre(s);
  const st = async () => (await d.geometry(s)).scrollTop;
  const tryStep = async (name, f) => { step(name); try { await f(); } catch (e) { ob[`${name}Error`] = String(e).slice(0, 300); } };
  await tryStep('editor', async () => {
    ob.editorRest = await editorView(s); await shot('editor-rest');
    const v = ob.editorRest; const cut = v.viewH - v.last.top;
    const k = ((v.lineH / 2 - cut) % v.lineH + v.lineH) % v.lineH;
    if (Math.round(k) > 0) await wheel(s, at, Math.round(k));
    await sleep(300);
    const before = await editorView(s); const top0 = await st();
    await click(s, at.x, before.viewTop + before.last.top + (before.viewH - before.last.top) / 2);
    const after = await editorView(s); await shot('editor-press-bottom');
    ob.editorPressBottom = { wheel: Math.round(k), scrollBefore: top0, before: before.last, caretBefore: before.caret,
      scrollAfter: await st(), caretAfter: after.caret, lastAfter: after.last };
    await toTop(s); await wheel(s, at, Math.round(3.5 * v.lineH)); await sleep(300);
    const b2 = await editorView(s); const t2 = await st();
    await click(s, at.x, b2.viewTop + Math.max(1, (b2.first.top + b2.first.h) / 2), 1000);
    ob.editorPressTop = { scrollBefore: t2, first: b2.first, scrollAfter: await st(), caretAfter: (await editorView(s)).caret };
    // the same line pressed again lower in its visible part, 1.5 s after the first press
    await sleep(1000); await toTop(s); await wheel(s, at, Math.round(3.5 * v.lineH)); await sleep(300);
    const b3 = await editorView(s);
    await click(s, at.x, b3.viewTop + Math.max(1, b3.first.top + b3.first.h - 1), 1000);
    ob.editorPressTop2 = { scrollBefore: await st(), first: b3.first, caretAfter: (await editorView(s)).caret, firstAfter: (await editorView(s)).first };
  });
  const tree = '.explorer-folders-view .monaco-list';
  await tryStep('tree', async () => {
    // the folder of 120 files opened, so the tree is longer than its view
    const many = await d.inPage(s, () => { const r = [...document.querySelectorAll('.explorer-folders-view .monaco-list-row')].find((e) => e.innerText.trim() === 'many');
      if (!r) return null; const b = r.getBoundingClientRect(); return { x: b.left + 40, y: b.top + b.height / 2 }; });
    if (many) await click(s, many.x, many.y, 800);
    ob.treeRest = await listRows(s, tree); await shot('tree-rest');
    const t = ob.treeRest;
    if (t && t.lastCut) {
      await click(s, t.viewLeft + 60, t.viewTop + t.last.top + (t.viewH - t.last.top) / 2, 700);
      ob.treePressBottom = { pressedRow: t.last, after: await listRows(s, tree) }; await shot('tree-press-bottom');
    }
    const tw = await listRows(s, tree);
    await wheel(s, { x: Math.round(tw.viewLeft + 60), y: Math.round(tw.viewTop + 100) }, 7); await sleep(300);
    ob.treeWheel7 = await listRows(s, tree);
    if (ob.treeWheel7 && ob.treeWheel7.first && ob.treeWheel7.first.top < 0) {
      const f = ob.treeWheel7.first;
      await click(s, tw.viewLeft + 60, tw.viewTop + (f.top + f.h) / 2, 700);
      ob.treePressTop = { pressedRow: f, after: await listRows(s, tree) };
    }
  });
  await tryStep('panel', async () => {
    ob.windowInner = await d.inPage(s, () => ({ w: window.innerWidth, h: window.innerHeight }));
    ob.workbench = await rectOf(s, '.monaco-workbench');
    ob.editorPartBefore = await rectOf(s, '.part.editor');
    await d.key(s, 'Meta+J'); await sleep(900);
    ob.panelFirst = await rectOf(s, '.part.panel'); ob.editorPartWithPanel = await rectOf(s, '.part.editor');
    await shot('panel-first');
    const p0 = ob.panelFirst; const panelH = async () => (await rectOf(s, '.part.panel')).h;
    ob.panelSash = [];
    for (const off of [0, 3]) ob.panelSash.push(await sashDrag(s, 'horizontal', p0.y, p0.x + p0.w / 2, off, -40, panelH));
  });
  await tryStep('terminal', async () => {
    await d.key(s, 'Meta+Shift+P'); await sleep(600); await s.page.keyboard.type('Terminal: Create New Terminal', { delay: 10 });
    await sleep(800); await d.key(s, 'Enter'); await sleep(3500);
    await s.page.keyboard.type('seq 1 600\n', { delay: 10 }); await sleep(1500);
    const t0 = await termView(s);
    if (!t0) return;
    const tat = { x: Math.round(t0.rect.x + t0.rect.w / 2), y: Math.round(t0.rect.y + t0.rect.h / 2) };
    const seq = [t0];
    for (const dy of [-5, -5, -10, -30]) { await wheel(s, tat, dy); await sleep(250); seq.push(await termView(s)); }
    ob.terminal = { steps: [-5, -5, -10, -30], seq }; await shot('terminal');
  });
  await tryStep('output', async () => {
    await d.key(s, 'Meta+Shift+U'); await sleep(1500);
    await d.key(s, 'Meta+Shift+P'); await sleep(600); await s.page.keyboard.type('Output: Show Output Channels', { delay: 10 });
    await sleep(800); await d.key(s, 'Enter'); await sleep(800); await s.page.keyboard.type('Main', { delay: 10 });
    await sleep(600); await d.key(s, 'Enter'); await sleep(1500);
    const outSel = '.part.panel .monaco-editor';
    // the panel made short enough for the log to scroll
    const pp = await rectOf(s, '.part.panel');
    await sashDrag(s, 'horizontal', pp.y, pp.x + pp.w / 2, 1, 230, async () => 0);
    ob.outputRest = await editorView(s, outSel); await shot('output-rest');
    if (!ob.outputRest) return;
    const oat = { x: Math.round(ob.outputRest.viewLeft + 200), y: Math.round(ob.outputRest.viewTop + ob.outputRest.viewH / 2) };
    await wheel(s, oat, -2000); await sleep(300); ob.outputTop = await editorView(s, outSel);
    await wheel(s, oat, 7); await sleep(300); ob.outputWheel7 = await editorView(s, outSel); await shot('output');
  });
  await d.key(s, 'Meta+J'); await sleep(500);
  await tryStep('suggest', async () => {
    await d.quickOpen(s, path.join(o.project, 'words.lean')); await sleep(1500);
    await d.key(s, 'Meta+ArrowDown'); await d.key(s, 'Enter'); await s.page.keyboard.type('w'); await sleep(200);
    await d.key(s, 'Control+Space'); await sleep(1500);
    const sug = '.suggest-widget .monaco-list';
    ob.suggestRest = await listRows(s, sug); await shot('suggest-rest');
    if (!ob.suggestRest) return;
    const sat = { x: Math.round(ob.suggestRest.viewLeft + 40), y: Math.round(ob.suggestRest.viewTop + 30) };
    await wheel(s, sat, 7); await sleep(300); ob.suggestWheel7 = await listRows(s, sug);
    await wheel(s, sat, 7); await sleep(300); ob.suggestWheel14 = await listRows(s, sug); await shot('suggest-wheel');
    const sr = ob.suggestWheel14;
    if (sr && sr.lastCut) {
      await mouse(s, 'mouseMoved', sat.x, sr.viewTop + sr.last.top + (sr.viewH - sr.last.top) / 2);
      await mouse(s, 'mousePressed', sat.x, sr.viewTop + sr.last.top + (sr.viewH - sr.last.top) / 2, 'left', 1);
      await sleep(300);
      ob.suggestPressBottom = { pressedRow: sr.last, afterPress: await listRows(s, sug) };
      await mouse(s, 'mouseReleased', sat.x, sr.viewTop + sr.last.top + (sr.viewH - sr.last.top) / 2, 'left', 0);
    }
    await d.key(s, 'Escape'); await sleep(200); await d.key(s, 'Escape'); await sleep(200);
  });
  await tryStep('menu', async () => {
    const ec = await editorCentre(s);
    await mouse(s, 'mouseMoved', ec.x, ec.y); await mouse(s, 'mousePressed', ec.x, ec.y, 'right', 2);
    await mouse(s, 'mouseReleased', ec.x, ec.y, 'right', 0); await sleep(800);
    ob.contextMenu = await d.inPage(s, () => {
      const all = (root) => [root, ...[...root.querySelectorAll('*')].flatMap((e) => (e.shadowRoot ? all(e.shadowRoot) : []))];
      const m = all(document).map((r) => r.querySelector('.monaco-menu')).find(Boolean);
      if (!m) return null;
      const sc = m.querySelector('.monaco-scrollable-element') || m;
      const b = m.getBoundingClientRect();
      return { rect: { x: b.left, y: b.top, w: b.width, h: b.height }, scrollH: sc.scrollHeight, clientH: sc.clientHeight,
        items: m.querySelectorAll('.action-item').length, scrollbar: !!m.querySelector('.scrollbar.vertical') };
    });
    await shot('context-menu');
    await d.key(s, 'Escape'); await sleep(300);
  });
  await tryStep('sashes', async () => {
    const sideW = async () => (await rectOf(s, '.part.sidebar')).w;
    const sb = await rectOf(s, '.part.sidebar');
    ob.sideSash = [];
    for (const off of [0, 3]) ob.sideSash.push(await sashDrag(s, 'vertical', sb.x + sb.w, sb.y + 200, off, 40, sideW));
    await d.key(s, 'Meta+Backslash'); await sleep(900);
    const leftW = async () => d.inPage(s, () => document.querySelector('.editor-group-container').getBoundingClientRect().width);
    const g0 = await rectOf(s, '.editor-group-container');
    ob.groupSash = [];
    for (const off of [0, 3]) ob.groupSash.push(await sashDrag(s, 'vertical', g0.x + g0.w, g0.y + 200, off, 40, leftW));
    await shot('sashes');
  });
  await tryStep('welcome', async () => {
    await resizeTo(s, 1440, 520); await sleep(700);
    await d.key(s, 'Meta+Shift+P'); await sleep(600); await s.page.keyboard.type('Help: Welcome', { delay: 10 });
    await sleep(800); await d.key(s, 'Enter'); await sleep(3000);
    ob.welcomeRest = await welcomeView(s); await shot('welcome-rest');
    const w = ob.welcomeRest && ob.welcomeRest.container;
    if (w) {
      await wheel(s, { x: Math.round(w.x + w.w / 2), y: Math.round(w.y + w.h / 2) }, 40); await sleep(500);
      ob.welcomeWheel40 = await welcomeView(s); await shot('welcome-wheel');
    }
    await windowSize(s);
  });
  res.scrollobs = { ...ob, shots,
    method: 'CDP mouse and wheel events and DOM rectangles in the page: list rows from .monaco-list-row, editor lines from .view-line, sashes pressed at their edge (offset 0) and 3 px into them' };
}

// Samples, every animation frame for `ms`, the scroll position of `kind` ('editor': the active
// editor's lines, 'tree': the Explorer's rows) while `work` runs: [[ms from the sampler's start,
// px], ...] (the position is minus the CSS `top` the scrollable element gives its content).
async function sampleDuring(s, kind, ms, work) {
  await d.inPage(s, ({ kind, ms }) => {
    const sel = kind === 'editor' ? '.editor-group-container.active .monaco-editor .lines-content'
      : '.explorer-folders-view .monaco-list-rows';
    window.__fe17 = []; const t0 = performance.now();
    const read = () => { const e = document.querySelector(sel); return e ? -parseFloat(e.style.top || '0') : null; };
    const f = () => { const t = performance.now() - t0; window.__fe17.push([Math.round(t * 100) / 100, read()]); if (t < ms) requestAnimationFrame(f); };
    window.__fe17.push([0, read()]); requestAnimationFrame(f);
  }, { kind, ms });
  const t0 = performance.now();
  await work(t0);
  await sleep(Math.max(0, ms - (performance.now() - t0)) + 50);
  return d.inPage(s, () => window.__fe17);
}

// The frames of a sample that moved: the first and last change, the travel, the duration, and the
// progress (0..1 of the travel) of every frame between, with the cubic ease-out's value at the same
// time fraction beside it (VS Code's `easeOutCubic`, measured against the first and last change).
function easeOf(samples) {
  const ps = samples.filter((p) => p[1] !== null);
  if (ps.length < 2) return null;
  const p0 = ps[0][1]; const pn = ps[ps.length - 1][1];
  let a = ps.findIndex((p) => p[1] !== p0); if (a < 0) return { travel: 0, frames: 0 };
  let z = ps.length - 1; while (z > 0 && ps[z - 1][1] === pn) z--;
  const t0 = ps[a - 1][0]; const dur = ps[z][0] - t0; const travel = pn - p0;
  const prog = ps.slice(a - 1, z + 1).map((p) => {
    const f = dur > 0 ? (p[0] - t0) / dur : 1;
    return { t: Math.round((p[0] - t0) * 10) / 10, pos: p[1], progress: Math.round((p[1] - p0) / travel * 1000) / 1000,
      easeOutCubic: Math.round((1 - (1 - f) ** 3) * 1000) / 1000 };
  });
  return { from: p0, to: pn, travel, frames: z - a + 1, firstChangeMs: Math.round((ps[a][0]) * 10) / 10,
    durationMs: Math.round(dur * 10) / 10, progress: prog };
}

// Observation session for `editor.smoothScrolling` (and `workbench.list.smoothScrolling`) on: which
// inputs are eased (a wheel notch, two and three notches during an ease, a trackpad fling, Page Down,
// Cmd-Down, Go to Line, a press on the scroll bar's track, a notch over the Explorer), the duration,
// the curve, the frames between the first and last position.
async function smoothObs(o, s, res) {
  const ob = {}; const runs = Math.max(1, o.runs);
  const at = await editorCentre(s);
  await mouse(s, 'mouseMoved', at.x, at.y);
  const tryStep = async (name, f) => { step(name); try { ob[name] = []; for (let r = 0; r < runs; r++) ob[name].push(await f()); } catch (e) { ob[`${name}Error`] = String(e).slice(0, 300); } };
  const ed = (ms, work) => sampleDuring(s, 'editor', ms, work).then(easeOf);
  const notchAt = async (t0, ms) => { while (performance.now() - t0 < ms) await sleep(1); await wheel(s, at, 7); };
  await tryStep('notch', async () => { await toTop(s); return ed(600, async (t0) => notchAt(t0, 40)); });
  await tryStep('notchUp', async () => { await toTop(s); await wheel(s, at, 7 * 6); await sleep(600);
    return ed(600, async (t0) => { while (performance.now() - t0 < 40) await sleep(1); await wheel(s, at, -7); }); });
  await tryStep('twoNotches60', async () => { await toTop(s); return ed(700, async (t0) => { await notchAt(t0, 40); await notchAt(t0, 100); }); });
  await tryStep('threeNotches30', async () => { await toTop(s); return ed(700, async (t0) => { await notchAt(t0, 40); await notchAt(t0, 70); await notchAt(t0, 100); }); });
  await tryStep('reverse', async () => { await toTop(s); await wheel(s, at, 7 * 6); await sleep(600);
    return ed(700, async (t0) => { await notchAt(t0, 40); while (performance.now() - t0 < 100) await sleep(1); await wheel(s, at, -7); }); });
  const fling = Array.from({ length: 60 }, (_, k) => Math.round(30 * 0.93 ** k * 100) / 100);
  await tryStep('trackpadFling', async () => { await toTop(s);
    return sampleDuring(s, 'editor', 1200, async () => wheelTrace(s, at, fling, fling.map((_, i) => 40 + i * 8.333))).then((sm) => ({ ...easeOf(sm), raw: sm.length })); });
  await tryStep('trackpadSmall', async () => { await toTop(s);
    return sampleDuring(s, 'editor', 900, async () => wheelTrace(s, at, Array(40).fill(1.37), Array.from({ length: 40 }, (_, i) => 40 + i * 8.333))).then((sm) => ({ ...easeOf(sm), raw: sm.length })); });
  await tryStep('pageDown', async () => { await toTop(s); return ed(600, async () => { await sleep(40); await d.key(s, 'PageDown'); }); });
  await tryStep('cmdDown', async () => { await toTop(s); return ed(700, async () => { await sleep(40); await d.key(s, 'Meta+ArrowDown'); }); });
  await tryStep('goToLine', async () => { await toTop(s); await d.key(s, 'Control+g'); await sleep(500); await s.page.keyboard.type('400', { delay: 5 });
    return ed(700, async () => { await sleep(40); await d.key(s, 'Enter'); }); });
  await tryStep('scrollbarTrack', async () => { await toTop(s);
    const sb = await d.inPage(s, () => { const e = document.querySelector('.editor-group-container.active .monaco-editor .scrollbar.vertical'); if (!e) return null; const b = e.getBoundingClientRect(); return { x: b.left + b.width / 2, y: b.top + b.height * 0.5 }; });
    if (!sb) return null;
    const r = await ed(700, async () => { await sleep(40); await mouse(s, 'mouseMoved', sb.x, sb.y); await mouse(s, 'mousePressed', sb.x, sb.y, 'left', 1); await mouse(s, 'mouseReleased', sb.x, sb.y, 'left', 0); });
    await mouse(s, 'mouseMoved', at.x, at.y); return r; });
  await tryStep('treeNotch', async () => {
    const many = await d.inPage(s, () => { const r = [...document.querySelectorAll('.explorer-folders-view .monaco-list-row')].find((e) => e.innerText.trim() === 'many');
      if (!r) return null; const b = r.getBoundingClientRect(); return { x: b.left + 40, y: b.top + b.height / 2, open: r.getAttribute('aria-expanded') }; });
    if (many && many.open !== 'true') await click(s, many.x, many.y, 800);
    const tw = await listRows(s, '.explorer-folders-view .monaco-list');
    const tat = { x: Math.round(tw.viewLeft + 60), y: Math.round(tw.viewTop + 100) };
    await wheel(s, tat, -2000); await sleep(600);
    return sampleDuring(s, 'tree', 600, async (t0) => { while (performance.now() - t0 < 40) await sleep(1); await wheel(s, tat, 7); }).then(easeOf); });
  res.smoothobs = { ...ob, settings: o.extraSettings,
    method: 'CDP wheel (deltaY 7: a notch, 50 px) and key events; the scroll position read every animation frame from the CSS top of .lines-content (editor) and .monaco-list-rows (Explorer)' };
}

// Main: runs one session and writes its JSON.
async function main() {
  const session = process.argv[2];
  const o = d.options(process.argv);
  o.runs = +(o.runs || 5);
  fs.mkdirSync(o.out, { recursive: true });
  const res = {};
  const meta = { session, started: new Date().toISOString(), runs: o.runs, exe: o.exe,
    pin: fs.readFileSync(path.join(path.dirname(new URL(import.meta.url).pathname), 'pins.txt'), 'utf8')
      .split('\n').filter((l) => /^(vscode_version|lean4_version) /.test(l)).join('; '),
    load: execFileSync('sysctl', ['-n', 'vm.loadavg'], { encoding: 'utf8' }).trim() };
  if (session === 'launch') {
    o.project = d.fixtures(o);
    await launchRuns(o, res);
  } else if (session === 'hotexit') {
    try { await hotexit(o, res); } catch (e) { res.error = String(e && e.stack || e); }
  } else if (session === 'quitdialog') {
    try { await quitDialog(o, res); } catch (e) { res.error = String(e && e.stack || e); }
  } else {
    let args; let file;
    if (session === 'feel' || session === 'large' || session === 'prepare' || session === 'probe' || session === 'scrollobs' ||
        session === 'smoothobs') {
      o.project = d.fixtures({ ...o, big500k: session === 'large' });
      if (session === 'scrollobs') {
        obsFixtures(o.project);
        o.extraSettings = { 'terminal.integrated.gpuAcceleration': 'off', 'window.menuStyle': 'custom' };
      }
      if (session === 'smoothobs') {
        obsFixtures(o.project);
        o.extraSettings = { 'editor.smoothScrolling': true, 'workbench.list.smoothScrolling': true };
      }
      fs.writeFileSync(path.join(o.project, 'lean-toolchain'), 'leanprover/lean4:v4.35.0\n');
      file = session === 'large' ? null : 'big5k.lean';
      args = [o.project, ...(file ? [path.join(o.project, file)] : [])];
    } else {
      if (!o.project || !fs.existsSync(o.project)) throw new Error(`${session}: --project <copy of the fixture> is required`);
      args = [o.project];
    }
    const s = await d.launch(o, session, args);
    const log = new LeanLog(s);
    try {
      await settle(s, session === 'prepare' ? 20000 : 4000);
      res.window = await windowSize(s);
      res.geometry = await d.geometry(s);
      if (session === 'probe' || session === 'prepare') await probe(o, s, res);
      if (session === 'feel') {
        await m2(o, s, res); await m3(o, s, res);
        await d.quickOpen(s, path.join(o.project, 'wide.lean')); await d.waitText(s, 'abcdefghij'); await sleep(500);
        await m1(o, s, res);
        await m8m9(o, s, res, 'feel');
      }
      if (session === 'large') {
        const runs = [];
        for (let r = 0; r < o.runs; r++) {
          const t = await d.quickOpen(s, path.join(o.project, 'big500k.lean'));
          const text = await d.waitText(s, '-- line 1', 60000);
          runs.push(text ? Math.round(text - t) : null);
          await sleep(1500);
          if (r < o.runs - 1) { await d.key(s, 'Meta+W'); await sleep(1500); }
        }
        await farJumps({ ...o, runs: Math.min(o.runs, 3) }, s, res);
        const sub = {}; await m3({ ...o, runs: Math.min(o.runs, 3) }, s, sub);
        res.M6 = { open: { runs, ...stats(runs) }, typing: sub.M3, lines: 500001,
          method: 'Quick Open Enter to the first frame showing the 500k-line file\'s text; 40 keys at its end (EventLatency)',
          sees: 'VS Code with its large-file optimisations (over 300k lines: no tokenisation, some features off)', blind: 'as M3 and M5' };
        await m8m9({ ...o, runs: 1 }, s, res, 'large');
      }
      if (session === 'lean') {
        await m5(o, s, res, log, 'PartialSums.lean', 'Partial sums of eventually periodic');
        await m7(o, s, res);
        await m8m9(o, s, res, '');
        await m10(o, s, res, log);
      }
      if (session === 'load') {
        const before = log.count('PartialSums.lean');
        await d.quickOpen(s, path.join(o.project, 'RokickiConstant', 'PartialSums.lean'));
        await log.done('PartialSums.lean', before, 240000);
        await m10(o, s, res, log);
      }
      if (session === 'pnt') await pnt(o, s, res, log);
      if (session === 'scrollobs') await scrollObs(o, s, res);
      if (session === 'smoothobs') await smoothObs(o, s, res);
    } catch (e) {
      res.error = String(e && e.stack || e);
    } finally {
      log.stop();
      await d.quit(o, s);
    }
    if (session === 'prepare') {
      const tpl = path.join(o.scratch, 'data-template');
      fs.rmSync(tpl, { recursive: true, force: true });
      execFileSync('cp', ['-c', '-R', path.join(s.dir, 'data'), tpl]);
      for (const sub of ['logs', 'Crashpad', 'Backups', 'User/workspaceStorage']) fs.rmSync(path.join(tpl, sub), { recursive: true, force: true });
    }
  }
  meta.ended = new Date().toISOString();
  fs.writeFileSync(path.join(o.out, `${session}.json`), JSON.stringify({ ...meta, metrics: res }, null, 1));
  console.log(JSON.stringify({ session, keys: Object.keys(res), error: res.error || null }));
}

main().catch((e) => { console.error(e); process.exit(1); });
