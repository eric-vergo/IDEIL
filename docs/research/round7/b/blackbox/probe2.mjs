// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// Throwaway probe 2 (round-7 research B): the Dependency-Graph page as reached from the search box
// (`?terms=`), and the graph canvas's resize grip; screenshots of the bottom-right corner.
// Usage: node probe2.mjs <base-url> <out-dir>
import { createRequire } from 'module';
const require = createRequire('/Users/eric/Github/IDEIL/tests/harness/package.json');
const { chromium } = require('playwright');
const [base, out] = process.argv.slice(2);
const b = await chromium.launch();
for (const scheme of ['light', 'dark']) {
  const p = await b.newPage({ viewport: { width: 1440, height: 900 }, colorScheme: scheme });
  await p.goto(base + 'Dependency-Graph/?terms=graph', { waitUntil: 'networkidle' });
  await p.waitForTimeout(2500);
  await p.screenshot({ path: `${out}/terms-${scheme}.png` });
  const info = await p.evaluate(() => {
    const hc = document.getElementById('highlight-controls');
    const c = document.querySelector('.bp_graph_canvas');
    const r = x => x && x.getBoundingClientRect();
    const cs = c && getComputedStyle(c);
    return { highlightControls: hc ? [r(hc).x, r(hc).y, r(hc).width, r(hc).height, getComputedStyle(hc).backgroundColor] : null,
             canvas: c ? [r(c).x, r(c).y, r(c).width, r(c).height, cs.resize, cs.overflow, cs.backgroundColor, cs.colorScheme] : null };
  });
  console.log(scheme, JSON.stringify(info));
  await p.close();
}
await b.close();
