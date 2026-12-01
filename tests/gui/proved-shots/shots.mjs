// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// The headless-browser half of tests/gui/proved-shots/run.sh.
//
//   node shots.mjs crop <src.png> <dest.png> <x0,y0,x1,y1> [<x0,y0,x1,y1> …]
//     cut the boxes (points) out of a shot the app took at two pixels per point, stack them and
//     write them at one pixel per point
//   node shots.mjs sites <list> <out-dir>
//     <list>: lines `<row>\t<folder of a site's html-multi>`; each site is served on 127.0.0.1 and
//     the pictures of its row of docs/proved/MATRIX.md are taken in Chromium (1100 × 800 viewport,
//     900 high for the graph's side panel, one pixel per point, light theme unless the name says
//     dark), each the element the name describes
//
// Exit status: 0 when every picture was written, 1 when one failed, 2 on a usage error.
// Node, not Lean: Playwright, which drives Chromium, is an npm package (tests/harness/node_modules).
import { createRequire } from 'module';
import fs from 'fs';
import http from 'http';
import path from 'path';
import { fileURLToPath } from 'url';

const here = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(path.join(here, '..', '..', 'harness') + '/');
const { chromium } = require('playwright');

// The element of a Project Stats band, by its class.
const BAND = {
  headline: 'section.bp_stats_headline', replay: 'section.bp_stats_replay',
  progress: 'section.bp_stats_progress', ledger: 'section.bp_stats_trust',
  meaning: 'section.bp_stats_meaning',
};

// The pictures of each row: [file name, page, what to take]. What to take: a band of the Project
// Stats page, `node:<label>` (the node view after a click on the node in the graph), `panel:<label>`
// (the graph's side panel after that click), `card:<selector>` (the chapter's card around the
// element), `graph` (the graph's canvas), `summary` (the Blueprint Summary's cards), `hint` (the
// headline band or its hint when there is no headline).
const ROWS = {
  M1: [['m1-proved-headline.png', 'stats', 'headline'], ['m1-proved-progress.png', 'stats', 'progress'],
       ['m1-proved-meaning.png', 'stats', 'meaning'], ['m1-proved-replay.png', 'stats', 'replay'],
       ['m1-proved-nodeview.png', 'graph', 'node:Demo.double_eq'],
       ['m1-proved-card.png', 'Demo___Basic/', 'card:p.bp_statement_source'],
       ['m1-proved-graph.png', 'graph', 'graph'], ['m1-proved-summary.png', 'summary', 'summary']],
  M2: [['m2-differs-headline.png', 'stats', 'headline']],
  M3: [['m3-notbuilt-headline.png', 'stats', 'headline']],
  M4: [['m4-nochallenge-headline.png', 'stats', 'hint']],
  M5: [['m5-axiom-headline.png', 'stats', 'headline'], ['m5-axiom-ledger.png', 'stats', 'ledger'],
       ['m5-axiom-progress.png', 'stats', 'progress'],
       ['m5-axiom-nodeview-warning.png', 'graph', 'node:Cmp.double_even'],
       ['m5-axiom-nodeview-native.png', 'graph', 'node:Demo.double_big']],
  M6: [['m6-fc-headline.png', 'stats', 'headline'], ['m6-fc-progress.png', 'stats', 'progress'],
       ['m6-fc-meaning.png', 'stats', 'meaning'], ['m6-fc-headline-dark.png', 'stats', 'headline'],
       ['m6-fc-nodeview.png', 'graph', 'panel:graph_criterion']],
  M7: [['m7-created-headline.png', 'stats', 'headline'], ['m7-created-progress.png', 'stats', 'progress']],
  M8: [['m8-rokicki-headline.png', 'stats', 'headline'], ['m8-rokicki-progress.png', 'stats', 'progress'],
       ['m8-rokicki-replay.png', 'stats', 'replay'],
       ['m8-rokicki-card.png', 'Rokickis-constant/', 'card:p.bp_statement_source']],
  M9: [['m9-demo-card.png', 'Demo___Basic/', 'card:.bp_claim[data-bp-claim="Theorem 2.2"]']],
  M10: [['m10-forged-headline.png', 'stats', 'headline'], ['m10-forged-replay.png', 'stats', 'replay'],
        ['m10-forged-progress.png', 'stats', 'progress'],
        ['m10-forged-nodeview.png', 'graph', 'node:Cmp.double_even'],
        ['m10-forged-graph.png', 'graph', 'graph'], ['m10-forged-summary.png', 'summary', 'summary']],
  M11: [['m11-nochecker-headline.png', 'stats', 'headline'], ['m11-nochecker-replay.png', 'stats', 'replay'],
        ['m11-nochecker-progress.png', 'stats', 'progress'],
        ['m11-nochecker-nodeview.png', 'graph', 'node:Cmp.double_even'],
        ['m11-nochecker-graph.png', 'graph', 'graph'], ['m11-nochecker-summary.png', 'summary', 'summary']],
  M12: [['m12-forgeddep-headline.png', 'stats', 'headline'], ['m12-forgeddep-replay.png', 'stats', 'replay']],
  M13: [['m13-namesake-headline.png', 'stats', 'headline'], ['m13-namesake-replay.png', 'stats', 'replay']],
  M20: [['m20-sourcechanged-headline.png', 'stats', 'headline'],
        ['m20-sourcechanged-replay.png', 'stats', 'replay']],
};
const PAGES = { stats: 'Project-Stats/', graph: 'Dependency-Graph/', summary: 'Blueprint-Summary/' };
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css', '.json': 'application/json',
  '.svg': 'image/svg+xml', '.png': 'image/png', '.woff2': 'font/woff2', '.woff': 'font/woff', '.ttf': 'font/ttf',
  '.otf': 'font/otf' };

// serve(dir): a static server of `dir` on 127.0.0.1 at a free port; resolves to [server, port].
function serve(dir) {
  const root = fs.realpathSync(dir);
  const srv = http.createServer((req, res) => {
    let p = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    let f = path.join(root, p);
    if (!f.startsWith(root)) { res.writeHead(403); return res.end(); }
    if (fs.existsSync(f) && fs.statSync(f).isDirectory()) f = path.join(f, 'index.html');
    if (!fs.existsSync(f)) { res.writeHead(404); return res.end(); }
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] || 'application/octet-stream' });
    fs.createReadStream(f).pipe(res);
  });
  return new Promise((ok) => srv.listen(0, '127.0.0.1', () => ok([srv, srv.address().port])));
}

// open(browser, base, page, dark, height): a new page at base + page, settled, in the light or dark
// theme, in a viewport 1100 points wide and `height` high.
async function open(browser, base, page, dark, height = 800) {
  const ctx = await browser.newContext({ viewport: { width: 1100, height }, deviceScaleFactor: 1,
    colorScheme: dark ? 'dark' : 'light' });
  const p = await ctx.newPage();
  await p.goto(base + (PAGES[page] || page), { waitUntil: 'load' });
  if (dark) {
    await p.evaluate(() => { try { localStorage.setItem('theme', 'dark'); } catch (e) { }
      document.documentElement.setAttribute('data-theme', 'dark'); });
    const d = p.locator('button:has-text("Dark")').first();
    if (await d.count()) await d.click().catch(() => { });
  }
  await p.waitForTimeout(800);
  return p;
}

// element(p, loc, file): a picture of the element `loc`.
async function element(p, loc, file) {
  await loc.scrollIntoViewIfNeeded();
  await loc.screenshot({ path: file });
}

// clickNode(p, label): a click on the graph's node labelled `label` (a real click; dispatched when
// the node is covered).
async function clickNode(p, label) {
  await p.waitForTimeout(1000);
  const n = p.locator('svg g.node', { hasText: label }).first();
  try { await n.click({ timeout: 5000 }); } catch (e) { await n.dispatchEvent('click'); }
  await p.waitForTimeout(1200);
}

// card(p, sel, file): the chapter card around the element `sel`: from the block before it to the
// block after it, the width of its section.
async function card(p, sel, file) {
  const r = await p.evaluate((sel) => {
    const a = document.querySelector(sel); a.scrollIntoView({ block: 'center' });
    const first = a.previousElementSibling || a, last = a.nextElementSibling || a;
    const t = first.getBoundingClientRect(), b = last.getBoundingClientRect();
    const s = (a.closest('section') || a.parentElement).getBoundingClientRect();
    return { x: s.left + window.scrollX, y: t.top + window.scrollY - 8, w: s.width, h: b.bottom - t.top + 16 };
  }, sel);
  await p.screenshot({ path: file, fullPage: true, clip: { x: r.x, y: r.y, width: r.w, height: Math.min(r.h, 900) } });
}

// take(browser, base, [name, page, what], out): one picture.
async function take(browser, base, [name, page, what], out) {
  const file = path.join(out, name);
  // the graph's side panel is as high as the window allows: 900 points hold a whole node view
  const p = await open(browser, base, page, name.includes('-dark'), what.startsWith('panel:') ? 900 : 800);
  try {
    if (BAND[what]) await element(p, p.locator(BAND[what]).first(), file);
    else if (what === 'hint') await element(p, p.locator(`${BAND.headline}, .bp_stats_headline_hint`).first(), file);
    else if (what.startsWith('node:')) {
      await clickNode(p, what.slice(5));
      await element(p, p.locator('article.bp_node_view').first(), file);
    } else if (what.startsWith('panel:')) {
      await clickNode(p, what.slice(6));
      await element(p, p.locator('aside.bp_graph_preview').first(), file);
    } else if (what.startsWith('card:')) await card(p, what.slice(5), file);
    else if (what === 'graph') {
      await p.waitForTimeout(1000);
      await element(p, p.locator('.bp_graph_canvas, #graph, .bp_graph').first(), file);
    } else if (what === 'summary') await element(p, p.locator('.bp_summary_cards, .bp_summary_grid').first(), file);
    else throw new Error(`unknown picture kind ${what}`);
  } finally { await p.context().close(); }
}

// crop(src, dest, boxes): see the header.
async function crop(src, dest, boxes) {
  const b = await chromium.launch();
  try {
    const p = await (await b.newContext()).newPage();
    const data = 'data:image/png;base64,' + fs.readFileSync(src).toString('base64');
    const png = await p.evaluate(async ({ data, boxes }) => {
      const img = new Image(); img.src = data; await img.decode();
      const w = Math.max(...boxes.map((b) => b[2] - b[0])), h = boxes.reduce((s, b) => s + b[3] - b[1], 0);
      const c = document.createElement('canvas'); c.width = w; c.height = h;
      const g = c.getContext('2d'); g.imageSmoothingEnabled = true; g.imageSmoothingQuality = 'high';
      let y = 0;
      for (const [x0, y0, x1, y1] of boxes) {
        g.drawImage(img, 2 * x0, 2 * y0, 2 * (x1 - x0), 2 * (y1 - y0), 0, y, x1 - x0, y1 - y0); y += y1 - y0;
      }
      return c.toDataURL('image/png');
    }, { data, boxes });
    fs.writeFileSync(dest, Buffer.from(png.split(',')[1], 'base64'));
  } finally { await b.close(); }
}

// sites(list, out): see the header.
async function sites(list, out) {
  const b = await chromium.launch();
  let failed = 0;
  try {
    for (const line of fs.readFileSync(list, 'utf8').split('\n').filter((l) => l.trim())) {
      const [row, dir] = line.split('\t');
      const [srv, port] = await serve(dir);
      for (const job of ROWS[row] || []) {
        try { await take(b, `http://127.0.0.1:${port}/`, job, out); console.log(`shot ${job[0]}`); }
        catch (e) { failed = 1; console.log(`FAIL ${job[0]}: ${String(e.message).split('\n')[0]}`); }
      }
      srv.close();
    }
  } finally { await b.close(); }
  return failed;
}

const [mode, ...args] = process.argv.slice(2);
if (mode === 'crop' && args.length >= 3) {
  await crop(args[0], args[1], args.slice(2).map((s) => s.split(',').map(Number)));
} else if (mode === 'sites' && args.length === 2) {
  process.exitCode = await sites(args[0], args[1]);
} else {
  console.error('usage: shots.mjs crop <src> <dest> <box>… | shots.mjs sites <list> <out-dir>');
  process.exitCode = 2;
}
