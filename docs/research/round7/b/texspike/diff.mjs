// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// Throwaway (round-7 research B): the differential test of the spike. Renders each formula of
// corpus.txt with IDEiL's vendored KaTeX 0.19.1 in headless Chromium, reads KaTeX's height and depth
// (the strut) and measures the width in em, and compares with `spike corpus.txt` (one `h d w` line).
// Usage: node diff.mjs <corpus> <spike-output> [display]
import { createRequire } from 'module';
import { readFileSync } from 'fs';
const require = createRequire('/Users/eric/Github/IDEIL/tests/harness/package.json');
const { chromium } = require('playwright');
const [corpus, spikeOut, mode] = process.argv.slice(2);
const kdir = '/Users/eric/Github/IDEIL-wt-r7b/vendor/katex';
const tex = readFileSync(corpus, 'utf8').split('\n').filter(Boolean);
const ours = readFileSync(spikeOut, 'utf8').split('\n').filter(Boolean).map(l => l.split(' ').map(Number));
const b = await chromium.launch(); const p = await b.newPage();
await p.goto('file://' + process.cwd() + '/katex-host.html');
await p.waitForFunction(() => typeof katex !== 'undefined');
await p.evaluate(() => document.fonts.ready);
const theirs = await p.evaluate(async ([tex, display]) => {
  const out = [];
  for (const t of tex) {
    const d = document.createElement('div'); d.style.fontSize = '40px'; document.body.appendChild(d);
    katex.render(t, d, { displayMode: display, output: 'html' });
    await document.fonts.ready;
    const k = d.querySelector('.katex'); const em = parseFloat(getComputedStyle(k).fontSize);
    let h = 0, dp = 0, w = 0;
    for (const base of d.querySelectorAll('.katex-html > .katex-base')) {
      const s = base.querySelector('.katex-strut');
      h = Math.max(h, parseFloat(s.style.height) + parseFloat(s.style.verticalAlign || '0'));
      dp = Math.max(dp, -parseFloat(s.style.verticalAlign || '0'));
      w += base.getBoundingClientRect().width / em;
    }
    out.push([h, dp, w]); d.remove();
  }
  return out;
}, [tex, mode === 'display']);
await b.close();
let worst = [0, 0, 0];
console.log('formula | KaTeX h d w | spike h d w | Δ');
tex.forEach((t, i) => {
  const k = theirs[i], o = ours[i]; const dd = k.map((x, j) => Math.abs(x - o[j]));
  dd.forEach((x, j) => worst[j] = Math.max(worst[j], x));
  const f = a => a.map(x => x.toFixed(4)).join(' ');
  console.log(`${t} | ${f(k)} | ${f(o)} | ${f(dd)}`);
});
console.log('worst |Δ| h d w (em):', worst.map(x => x.toFixed(4)).join(' '));
