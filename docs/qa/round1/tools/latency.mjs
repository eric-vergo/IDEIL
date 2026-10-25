// Keystroke -> echo latency and keystroke -> diagnostic marker latency over the harness HTTP API.
// Assumes the app is open on a file whose last line is empty and the cursor is there, engine ready.
import fs from 'fs';
const W = process.cwd(); // run from the repo root
const port = fs.readFileSync(W + '/tests/harness/.port', 'utf8').trim();
const base = `http://127.0.0.1:${port}`;
const post = (p, b) => fetch(base + p, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(b) }).then(r => r.json());
const text = () => fetch(base + '/text').then(r => r.json());
async function waitFor(pred, timeout = 10000) {
  const t0 = performance.now();
  while (performance.now() - t0 < timeout) { const s = await text(); if (pred(s)) return performance.now() - t0; await new Promise(r => setTimeout(r, 5)); }
  return NaN;
}
const echo = [];
for (let i = 0; i < 10; i++) {
  const s0 = await text(); const before = s0.rows[s0.rows.length - 1];
  const t0 = performance.now(); await post('/keys', { text: 'x' });
  await waitFor(s => s.rows[s.rows.length - 1] !== before);
  echo.push(performance.now() - t0);
  await new Promise(r => setTimeout(r, 150 + Math.random() * 100));
}
// clean up the x's
await post('/keys', { text: '\x7f'.repeat(10) });
await waitFor(s => !s.rows.some(r => /x{3,}/.test(r)));
await waitFor(s => /✓/.test(s.rows[s.rows.length - 1]), 15000);
await new Promise(r => setTimeout(r, 500));
// marker latency: type an erroring token on the empty last line, measure until an E appears on that row
const marker = [];
for (let i = 0; i < 5; i++) {
  const t0 = performance.now(); await post('/keys', { text: '#' });
  const dt = await waitFor(s => s.rows.some(r => /^ +\d+ E#$/.test(r.trimEnd())));
  marker.push(dt);
  await post('/keys', { text: '\x7f' });
  await waitFor(s => !s.rows.some(r => /^ +\d+ E#?$/.test(r.trimEnd())), 15000);
  await waitFor(s => /✓/.test(s.rows[s.rows.length - 1]), 15000);
  await new Promise(r => setTimeout(r, 400));
}
const fmt = a => a.map(x => Math.round(x)).join(', ');
const med = a => { const b = [...a].sort((x, y) => x - y); return Math.round(b[Math.floor(b.length / 2)]); };
console.log(`echo ms: [${fmt(echo)}] median ${med(echo)}`);
console.log(`marker ms: [${fmt(marker)}] median ${med(marker)}`);
