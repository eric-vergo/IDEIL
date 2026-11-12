// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// Throwaway probe (round-7 research B): load a blueprint site's Dependency-Graph page headless and list
// every visible element whose box touches the bottom-right corner, with its colours; take screenshots.
// Usage: node probe.mjs <base-url> <out-dir>
import { createRequire } from 'module';
const require = createRequire('/Users/eric/Github/IDEIL/tests/harness/package.json');
const { chromium } = require('playwright');
const [base, out] = process.argv.slice(2);
const browser = await chromium.launch();
for (const scheme of ['light', 'dark']) {
  for (const [w, h] of [[1440, 900], [1000, 700]]) {
    const page = await browser.newPage({ viewport: { width: w, height: h }, colorScheme: scheme });
    const errs = [];
    page.on('console', m => { if (m.type() === 'error') errs.push(m.text()); });
    page.on('pageerror', e => errs.push(String(e)));
    await page.goto(base + 'Dependency-Graph/', { waitUntil: 'networkidle' });
    await page.waitForTimeout(2500);
    await page.screenshot({ path: `${out}/graph-${scheme}-${w}.png` });
    const hits = await page.evaluate(([W, H]) => {
      const r = [];
      for (const el of document.querySelectorAll('body *')) {
        const b = el.getBoundingClientRect();
        if (b.width < 4 || b.height < 4) continue;
        if (b.right < W - 260 || b.bottom < H - 200 || b.left > W || b.top > H) continue;
        if (b.width > W * 0.6 && b.height > H * 0.6) continue; // the big containers
        const cs = getComputedStyle(el);
        if (cs.visibility === 'hidden' || cs.display === 'none') continue;
        r.push({ tag: el.tagName, id: el.id, cls: String(el.className && el.className.baseVal !== undefined ? el.className.baseVal : el.className).slice(0, 80),
          box: [Math.round(b.left), Math.round(b.top), Math.round(b.width), Math.round(b.height)],
          bg: cs.backgroundColor, fill: cs.fill, pos: cs.position, z: cs.zIndex });
      }
      return r;
    }, [w, h]);
    console.log(`== ${scheme} ${w}x${h}`); for (const x of hits) console.log(JSON.stringify(x));
    if (errs.length) console.log('errors:', errs.slice(0, 5));
    await page.close();
  }
}
await browser.close();
