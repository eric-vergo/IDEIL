// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// The parity metrics on the VS Code side (docs/PLAN-7.md section 3.1, M1-M12), one session per call:
//   node metrics.mjs <session> --exe <exe> --scratch <dir> --out <dir> [--runs 5] [--project <dir>]
// Sessions: prepare (first start: profile template), launch (M4), feel (M1 M2 M3 on big5k / wide),
// large (M6), lean (M5 M7 M8 M9 M10 on a Rokicki copy), load (M10 alone, same copy), pnt (M11 M12 M8
// on a PrimeNumberTheoremAnd copy), probe (prints what the page and the trace expose; for adapting selectors to a new pin).
// Each writes <out>/<session>.json: { session, pin, display, metrics: { Mx: {...} } } with the raw
// samples, their stats (median, p90, p95, min, max) and a `method` / `sees` / `blind` text per metric.
// Contract: see drive.mjs (it launches, isolates and guards); this file only decides what to do in a
// session and how to reduce the samples. Times in ms, lengths in CSS px (points at zoom 0).
// Node, not Lean: it is the Playwright side of the harness (see drive.mjs).
import fs from 'node:fs';
import path from 'node:path';
import { spawn, execFileSync } from 'node:child_process';
import * as d from './drive.mjs';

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

// Frames per second and interval stats from requestAnimationFrame times (ms).
function rafRate(ts) {
  const iv = []; for (let i = 1; i < ts.length; i++) iv.push(ts[i] - ts[i - 1]);
  const span = ts.length > 1 ? ts[ts.length - 1] - ts[0] : 0;
  const refresh = 1000 / 120;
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
      const m = ed && [...ed.textContent.matchAll(/-- line (\d+)/g)].some((x) => +x[1] >= from);
      if (m) return res(performance.timeOrigin + performance.now());
      if (performance.now() - t0 > timeoutMs) return res(null);
      requestAnimationFrame(tick);
    };
    tick();
  }), { from, timeoutMs });
}

// Far jumps in the 500,001-line file (M6, FX7): C-End (Cmd-Down), Go to Line 375000 (Ctrl-G),
// and the vertical scroll bar's slider dragged past the end of its track, each from the top; the
// time from the input (the drag's move) to the first frame that shows the lines there.
async function farJumps(o, s, res) {
  step('M6 far jumps');
  const runs = { cEnd: [], goLine: [], thumb: [] };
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
    await d.key(s, 'Meta+ArrowUp'); await sleep(800);
    const at = await d.inPage(s, () => {
      const sb = document.querySelector('.editor-group-container.active .monaco-editor .scrollbar.vertical');
      const b = sb.getBoundingClientRect(); const sl = sb.querySelector('.slider').getBoundingClientRect();
      return { x: Math.round(b.left + b.width / 2), y: Math.round(sl.top + sl.height / 2), end: Math.round(b.bottom + 40) };
    });
    await s.cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: at.x, y: at.y });
    await s.cdp.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: at.x, y: at.y, button: 'left', clickCount: 1 });
    await sleep(200);
    t = now();
    await s.cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: at.x, y: at.end, button: 'left', buttons: 1 });
    f = await waitLineFrom(s, 499000);
    await s.cdp.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: at.x, y: at.end, button: 'left', clickCount: 1 });
    runs.thumb.push(f ? Math.round(f - t) : null);
  }
  await d.key(s, 'Meta+ArrowUp'); await sleep(500);
  res.M6far = { cEnd: { runs: runs.cEnd, ...stats(runs.cEnd) }, goLine: { runs: runs.goLine, ...stats(runs.goLine) },
    thumb: { runs: runs.thumb, ...stats(runs.thumb) },
    method: 'CDP keys (Cmd-Down; Ctrl-G 375000 Enter) and a CDP drag of the vertical scroll bar slider past the end of its track, each from the top; input to the first requestAnimationFrame whose view lines show the target lines',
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
  } else {
    let args; let file;
    if (session === 'feel' || session === 'large' || session === 'prepare' || session === 'probe') {
      o.project = d.fixtures({ ...o, big500k: session === 'large' });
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
