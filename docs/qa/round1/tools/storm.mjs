// Resize storm: N resizes over T ms via the harness HTTP API, ending at a given size.
// usage: node storm.mjs N T finalCols finalRows
import fs from 'fs';
const W = process.cwd(); // run from the repo root
const port = fs.readFileSync(W + '/tests/harness/.port', 'utf8').trim();
const [n, t, fc, fr] = process.argv.slice(2).map(Number);
const post = (p, b) => fetch(`http://127.0.0.1:${port}${p}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(b) }).then(r => r.json());
let seed = 13; const rnd = () => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648;
for (let i = 0; i < n - 1; i++) {
  const cols = 40 + Math.floor(rnd() * 120), rows = 8 + Math.floor(rnd() * 42);
  await post('/resize', { cols, rows });
  await new Promise(r => setTimeout(r, t / n));
}
await post('/resize', { cols: fc, rows: fr });
console.log(`done ${n} resizes, final ${fc}x${fr}`);
