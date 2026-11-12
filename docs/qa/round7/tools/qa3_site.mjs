#!/usr/bin/env node
// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// QA tool for built static sites (the IDEiL manual, Verso blueprint sites): link and anchor check
// (static parse of every *.html plus a browser sample), offline check (no remote requests, console
// and page errors), render check (overflow at 900/1200/1600 px, light/dark, sample screenshots),
// and search-box check (suggestions per query).
// Usage: node qa3_site.mjs <site-dir> <out-dir> [--mode links|offline|render|search|all] [--pages N] [--queries "a|b|c"]
// QA3_PREFIX="User-Guide/|Architecture/" limits render to pages under those paths (up to 200).
// Outputs: <out>/links.json, offline.json, render.json, search.json, shots/<slug>-<w>-<scheme>.jpg; a summary on stdout.
// Node, not Lean: it drives a headless browser (Playwright) over built static sites from outside IDEiL.
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
// Playwright from this checkout's harness (QA3_PLAYWRIGHT overrides the path).
const PW = process.env.QA3_PLAYWRIGHT ||
  path.resolve(path.dirname(new URL(import.meta.url).pathname), "../../../../tests/harness/node_modules/playwright");
const MIME = { ".html": "text/html; charset=utf-8", ".css": "text/css", ".js": "text/javascript", ".mjs": "text/javascript",
  ".json": "application/json", ".png": "image/png", ".svg": "image/svg+xml", ".woff": "font/woff", ".woff2": "font/woff2",
  ".ttf": "font/ttf", ".map": "application/json", ".jpg": "image/jpeg", ".ico": "image/x-icon", ".txt": "text/plain" };
const DEFAULT_QUERIES = "Ideil.Core.Regex.compile|Regex.compile|Buffer|Find in Files|Command Palette|Cmd-Shift-P|helpDocs|IDEIL_DOCS|Toggle Infoview|F12";

// parseArgs(argv): positional site-dir/out-dir plus the --mode, --pages and --queries options.
function parseArgs(argv) {
  const a = { pos: [], mode: "all", pages: Infinity, queries: DEFAULT_QUERIES };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--mode") a.mode = argv[++i];
    else if (argv[i] === "--pages") a.pages = parseInt(argv[++i], 10);
    else if (argv[i] === "--queries") a.queries = argv[++i];
    else a.pos.push(argv[i]);
  }
  return a;
}

// walk(dir): every file below dir, as absolute paths.
function walk(dir) {
  const out = [];
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) out.push(...walk(p)); else out.push(p);
  }
  return out;
}

// startServer(root): static HTTP server on 127.0.0.1 and a random port; resolves to {server, origin}.
function startServer(root) {
  // handler(req, res): serve one file below root, directories via index.html.
  const handler = (req, res) => {
    let p;
    try { p = decodeURIComponent(new URL(req.url, "http://x").pathname); } catch { res.writeHead(400); res.end(); return; }
    let f = path.join(root, p);
    if (!f.startsWith(root)) { res.writeHead(403); res.end(); return; }
    try { if (fs.statSync(f).isDirectory()) f = path.join(f, "index.html"); } catch {}
    fs.readFile(f, (err, buf) => {
      if (err) { res.writeHead(404); res.end("not found"); return; }
      res.writeHead(200, { "content-type": MIME[path.extname(f).toLowerCase()] || "application/octet-stream" });
      res.end(buf);
    });
  };
  return new Promise((resolve) => {
    const server = http.createServer(handler);
    server.listen(0, "127.0.0.1", () => resolve({ server, origin: `http://127.0.0.1:${server.address().port}` }));
  });
}

// relOf(root, file): the site-relative path (forward slashes) of an absolute file path.
function relOf(root, file) { return path.relative(root, file).split(path.sep).join("/"); }

// urlOf(origin, rel): the page URL for a site-relative html path (index.html collapses to its directory).
function urlOf(origin, rel) { return origin + "/" + rel.replace(/(^|\/)index\.html$/, "$1").split("/").map(encodeURIComponent).join("/").replace(/%2F/g, "/"); }

// slugOf(rel): a filename-safe slug for a page path.
function slugOf(rel) { return rel.replace(/(^|\/)index\.html$/, "").replace(/\.html$/, "").replace(/[^A-Za-z0-9._-]+/g, "_") || "root"; }

// staticScan(html): the ids/anchor names and the link-ish references of one html text.
function staticScan(html) {
  const ids = new Set(), refs = [];
  for (const m of html.matchAll(/\sid\s*=\s*(?:"([^"]*)"|'([^']*)')/gi)) ids.add(m[1] ?? m[2]);
  for (const m of html.matchAll(/<a\b[^>]*?\sname\s*=\s*(?:"([^"]*)"|'([^']*)')/gi)) ids.add(m[1] ?? m[2]);
  for (const m of html.matchAll(/<(a|link)\b[^>]*?\shref\s*=\s*(?:"([^"]*)"|'([^']*)')/gi)) refs.push({ tag: m[1], ref: m[2] ?? m[3] });
  for (const m of html.matchAll(/<(script|img|source)\b[^>]*?\ssrc\s*=\s*(?:"([^"]*)"|'([^']*)')/gi)) refs.push({ tag: m[1], ref: m[2] ?? m[3] });
  return { ids, refs };
}

// decodeEnt(s): decode the few html entities that occur in attribute values.
function decodeEnt(s) { return s.replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">"); }

// resolveFile(root, pathname): the disk file a site path maps to, or null when absent.
function resolveFile(root, pathname) {
  let p;
  try { p = decodeURIComponent(pathname); } catch { p = pathname; }
  let f = path.join(root, p);
  if (!f.startsWith(root)) return null;
  try { const st = fs.statSync(f); if (st.isDirectory()) { f = path.join(f, "index.html"); return fs.existsSync(f) ? f : null; } return f; } catch { return null; }
}

// modeLinks(ctx): the static link/anchor crawl over all html files, plus a browser sample of 40 pages.
async function modeLinks(ctx) {
  const { root, origin, htmlRels, out, browser } = ctx;
  const scan = new Map();
  for (const rel of htmlRels) scan.set(rel, staticScan(fs.readFileSync(path.join(root, rel), "utf8")));
  const idCache = new Map(); // abs file -> Set of ids
  // idsOf(file): ids of a target html file, cached (read from disk when not among the scanned pages).
  const idsOf = (file) => {
    if (idCache.has(file)) return idCache.get(file);
    const s = staticScan(fs.readFileSync(file, "utf8")).ids; idCache.set(file, s); return s;
  };
  const stats = { pages: htmlRels.length, linksTotal: 0, internal: 0, external: 0, externalByHost: {}, brokenFiles: 0, brokenAnchors: 0 };
  const brokenFiles = [], brokenAnchors = [];
  for (const rel of htmlRels) {
    const html0 = fs.readFileSync(path.join(root, rel), "utf8");
    const bm = html0.match(/<base\b[^>]*?\shref\s*=\s*(?:"([^"]*)"|'([^']*)')/i);
    const pageUrl = new URL(urlOf(origin, rel));
    const base = bm ? new URL(decodeEnt(bm[1] ?? bm[2]), pageUrl) : pageUrl;
    for (const { tag, ref } of scan.get(rel).refs) {
      const r = decodeEnt(ref).trim();
      if (r === "" ) continue;
      if (/^(mailto:|tel:|javascript:|data:|blob:)/i.test(r)) continue;
      stats.linksTotal++;
      let u;
      try { u = new URL(r, base); } catch { brokenFiles.push({ source: rel, tag, href: ref, why: "unparseable" }); stats.brokenFiles++; continue; }
      if (u.origin !== origin) { stats.external++; const hk = u.host || u.protocol; stats.externalByHost[hk] = (stats.externalByHost[hk] || 0) + 1; continue; }
      stats.internal++;
      const f = resolveFile(root, u.pathname);
      if (!f) { brokenFiles.push({ source: rel, tag, href: ref, target: u.pathname }); stats.brokenFiles++; continue; }
      if (u.hash.length > 1 && f.endsWith(".html")) {
        let frag = u.hash.slice(1);
        try { frag = decodeURIComponent(frag); } catch {}
        if (!idsOf(f).has(frag)) { brokenAnchors.push({ source: rel, tag, href: ref, target: relOf(root, f), fragment: frag }); stats.brokenAnchors++; }
      }
    }
  }
  // Browser sample: 40 pages spread evenly; resolved hrefs checked against the static id sets.
  const sample = htmlRels.filter((_, i) => i % Math.max(1, Math.floor(htmlRels.length / 40)) === 0).slice(0, 40);
  const bctx = await browser.newContext(); const page = await bctx.newPage();
  const browserBroken = []; let browserChecked = 0;
  for (const rel of sample) {
    await page.goto(urlOf(origin, rel), { waitUntil: "load" }).catch(() => {});
    const hrefs = await page.$$eval("a[href]", (as) => as.map((a) => a.href));
    for (const h of hrefs) {
      let u; try { u = new URL(h); } catch { continue; }
      if (u.origin !== origin) continue;
      browserChecked++;
      const f = resolveFile(root, u.pathname);
      if (!f) { browserBroken.push({ source: rel, href: h, why: "file" }); continue; }
      if (u.hash.length > 1 && f.endsWith(".html")) {
        let frag = u.hash.slice(1); try { frag = decodeURIComponent(frag); } catch {}
        if (!idsOf(f).has(frag)) browserBroken.push({ source: rel, href: h, why: "anchor" });
      }
    }
  }
  await bctx.close();
  stats.brokenAnchorsUniqueTargets = new Set(brokenAnchors.map((b) => b.target + "#" + b.fragment)).size;
  const result = { note: "primary: static regex parse of all pages; browser sample of 40 pages checked against static id sets", stats, brokenFiles, brokenAnchors, browserSample: { pages: sample.length, internalHrefsChecked: browserChecked, broken: browserBroken } };
  fs.writeFileSync(path.join(out, "links.json"), JSON.stringify(result, null, 1));
  console.log("LINKS", JSON.stringify(stats), "browser sample:", sample.length, "pages,", browserChecked, "hrefs,", browserBroken.length, "broken");
  console.log("broken files (first 30):"); for (const b of brokenFiles.slice(0, 30)) console.log("  ", b.source, "->", b.href);
  console.log("broken anchors (first 30):"); for (const b of brokenAnchors.slice(0, 30)) console.log("  ", b.source, "->", b.href);
}

// modeOffline(ctx): load pages with every non-local request aborted; record requests and errors.
async function modeOffline(ctx) {
  const { origin, htmlRels, out, browser, maxPages } = ctx;
  const rels = htmlRels.slice(0, maxPages);
  const bctx = await browser.newContext();
  let cur = "";
  const remote = [], errors = []; let total = 0, local = 0;
  await bctx.route("**/*", (route) => {
    const req = route.request(); const u = req.url(); total++;
    if (u.startsWith(origin + "/") || u.startsWith("data:") || u.startsWith("blob:")) { local++; return route.continue(); }
    remote.push({ url: u, resourceType: req.resourceType(), page: cur });
    return route.abort();
  });
  const page = await bctx.newPage();
  page.on("console", (m) => { if (m.type() === "error") errors.push({ page: cur, kind: "console", text: m.text() }); });
  page.on("pageerror", (e) => errors.push({ page: cur, kind: "pageerror", text: String(e) }));
  let loaded = 0;
  for (const rel of rels) {
    cur = rel;
    try { await page.goto(urlOf(origin, rel), { waitUntil: "load", timeout: 30000 }); await page.waitForTimeout(500); loaded++; }
    catch (e) { errors.push({ page: rel, kind: "goto", text: String(e).slice(0, 200) }); }
  }
  await bctx.close();
  const uniq = [...new Set(remote.map((r) => r.url))];
  fs.writeFileSync(path.join(out, "offline.json"), JSON.stringify({ pagesLoaded: loaded, totalRequests: total, localRequests: local, remoteRequests: remote.length, uniqueRemoteUrls: uniq, remote, errors }, null, 1));
  console.log("OFFLINE pages loaded", loaded, "of", rels.length, "| requests", total, "local", local, "remote", remote.length, "unique remote", uniq.length, "| errors", errors.length);
  for (const u of uniq) console.log("  remote:", u);
  for (const e of errors.slice(0, 60)) console.log("  error:", e.page, e.kind, e.text.slice(0, 200));
}

// modeRender(ctx): overflow check at three widths and two color schemes, plus sample screenshots.
async function modeRender(ctx) {
  const { origin, htmlRels, out, browser, maxPages } = ctx;
  const pre = (process.env.QA3_PREFIX || "").split("|").filter(Boolean);
  let rels = htmlRels.filter((r) => /(^|\/)index\.html$/.test(r) && r.split("/").length <= 4)
    .filter((r) => pre.length === 0 || pre.some((p) => r.startsWith(p))).slice(0, Math.min(pre.length ? 200 : 80, maxPages));
  const shotsDir = path.join(out, "shots"); fs.mkdirSync(shotsDir, { recursive: true });
  const shotSet = new Set();
  if (rels.length) { shotSet.add(rels[0]); for (let k = 1; k <= 6; k++) shotSet.add(rels[Math.floor((k * rels.length) / 7)]); }
  const rows = [];
  for (const scheme of ["light", "dark"]) {
    for (const w of [900, 1200, 1600]) {
      const bctx = await browser.newContext({ viewport: { width: w, height: 1000 }, colorScheme: scheme });
      const page = await bctx.newPage();
      for (const rel of rels) {
        await page.goto(urlOf(origin, rel), { waitUntil: "load", timeout: 30000 }).catch(() => {});
        await page.waitForTimeout(150);
        const r = await page.evaluate(() => {
          const vw = window.innerWidth;
          const pageOverflow = document.documentElement.scrollWidth > vw;
          const bad = [];
          for (const el of document.querySelectorAll("pre, table, svg, img, code, .katex-display")) {
            const cs = getComputedStyle(el); const bb = el.getBoundingClientRect();
            if (bb.width === 0 && bb.height === 0) continue;
            const clipped = el.scrollWidth > el.clientWidth + 2 && !/auto|scroll/.test(cs.overflowX) && el.clientWidth > 0;
            const beyond = bb.right > vw + 1;
            if (clipped || beyond) bad.push({ tag: el.tagName.toLowerCase(), cls: String(el.getAttribute("class") || "").slice(0, 60), why: clipped ? "clipped" : "beyond-viewport", scrollWidth: el.scrollWidth, clientWidth: el.clientWidth, right: Math.round(bb.right), overflowX: cs.overflowX });
          }
          return { innerWidth: vw, docScrollWidth: document.documentElement.scrollWidth, pageOverflow, bad: bad.slice(0, 20), badCount: bad.length };
        });
        rows.push({ page: rel, width: w, scheme, ...r });
        if (shotSet.has(rel)) await page.screenshot({ path: path.join(shotsDir, `${slugOf(rel)}-${w}-${scheme}.jpg`), type: "jpeg", quality: 60, fullPage: false }).catch(() => {});
      }
      await bctx.close();
    }
  }
  fs.writeFileSync(path.join(out, "render.json"), JSON.stringify({ pages: rels, rows }, null, 1));
  const probs = rows.filter((r) => r.pageOverflow || r.badCount);
  console.log("RENDER pages", rels.length, "combos", rows.length, "with problems", probs.length);
  for (const p of probs) {
    console.log(`  ${p.page} ${p.width} ${p.scheme}: pageOverflow=${p.pageOverflow} (scrollWidth ${p.docScrollWidth} > ${p.innerWidth}) badElements=${p.badCount}`);
    for (const b of p.bad.slice(0, 5)) console.log(`      <${b.tag} class="${b.cls}"> ${b.why} scrollWidth=${b.scrollWidth} clientWidth=${b.clientWidth} right=${b.right} overflowX=${b.overflowX}`);
  }
}

// modeSearch(ctx): type each query into the site search box and record the visible suggestions.
async function modeSearch(ctx) {
  const { origin, out, browser, queries } = ctx;
  const bctx = await browser.newContext({ viewport: { width: 1400, height: 900 } });
  const page = await bctx.newPage();
  await page.goto(origin + "/", { waitUntil: "load" });
  await page.waitForTimeout(1500);
  const sels = ["#cb1-input", "[role=searchbox]", "#search-wrapper input", "[role=combobox]", ".search-box input", "input[type=search]", "input[type=text]"];
  let sel = null;
  for (const s of sels) { if (await page.$(s)) { sel = s; break; } }
  const results = [];
  if (!sel) {
    const dom = await page.evaluate(() => [...document.querySelectorAll("input")].map((i) => i.outerHTML.slice(0, 200)));
    fs.writeFileSync(path.join(out, "search.json"), JSON.stringify({ error: "no search input found", inputs: dom }, null, 1));
    console.log("SEARCH: no search input found; inputs:", JSON.stringify(dom));
    await bctx.close(); return;
  }
  console.log("SEARCH input selector:", sel);
  for (const q of queries) {
    await page.goto(origin + "/", { waitUntil: "load" });
    await page.waitForTimeout(1200);
    const box = page.locator(sel).first();
    await box.click().catch(() => {});
    
    await box.pressSequentially(q, { delay: 15 });
    await page.waitForTimeout(800);
    const items = await page.evaluate(() => {
      const cands = document.querySelectorAll("#search-wrapper li, #search-wrapper [role=option], [role=listbox] [role=option], [role=listbox] li, .search-result, .search-results li, .search-suggestions li, ul.search-results > *");
      const seen = [];
      for (const c of cands) {
        const r = c.getBoundingClientRect(); const cs = getComputedStyle(c);
        if (r.width > 0 && r.height > 0 && cs.visibility !== "hidden" && cs.display !== "none") { const t = (c.innerText || "").replace(/\s+/g, " ").trim(); if (t && !seen.includes(t)) seen.push(t); }
      }
      return seen.slice(0, 8);
    });
    results.push({ query: q, results: items });
    console.log(`  "${q}" ->`, items.length ? items.map((t) => t.slice(0, 120)).join(" || ") : "(none)");
  }
  fs.writeFileSync(path.join(out, "search.json"), JSON.stringify({ selector: sel, results }, null, 1));
  await bctx.close();
}

// main(): parse arguments, start the server and browser, run the chosen modes.
async function main() {
  const a = parseArgs(process.argv.slice(2));
  if (a.pos.length < 2) { console.error("usage: qa3_site.mjs <site-dir> <out-dir> [--mode links|offline|render|search|all] [--pages N] [--queries a|b|c]"); process.exit(2); }
  const root = path.resolve(a.pos[0]); const out = path.resolve(a.pos[1]);
  fs.mkdirSync(out, { recursive: true });
  if (!process.env.PLAYWRIGHT_BROWSERS_PATH && fs.existsSync("/opt/pw-browsers")) process.env.PLAYWRIGHT_BROWSERS_PATH = "/opt/pw-browsers";
  const { chromium } = require(PW);
  const htmlRels = walk(root).filter((f) => f.endsWith(".html")).map((f) => relOf(root, f)).sort();
  const { server, origin } = await startServer(root);
  const browser = await chromium.launch({ headless: true });
  const ctx = { root, out, origin, htmlRels, browser, maxPages: a.pages, queries: a.queries.split("|") };
  console.log("site", root, "html pages", htmlRels.length, "origin", origin);
  const modes = a.mode === "all" ? ["links", "offline", "render", "search"] : [a.mode];
  try {
    for (const m of modes) {
      const t = Date.now();
      if (m === "links") await modeLinks(ctx);
      else if (m === "offline") await modeOffline(ctx);
      else if (m === "render") await modeRender(ctx);
      else if (m === "search") await modeSearch(ctx);
      console.log(`(${m}: ${Math.round((Date.now() - t) / 1000)} s)`);
    }
  } finally { await browser.close(); server.close(); }
}

main().catch((e) => { console.error(e); process.exit(1); });
