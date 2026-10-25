// usage: node api.mjs type FILE [delayMs] | paste FILE | raw FILE
import fs from 'fs';
const W = process.cwd(); // run from the repo root
const port = process.env.IDEIL_HARNESS_PORT || fs.readFileSync(W + '/tests/harness/.port', 'utf8').trim();
const [cmd, file, delay] = process.argv.slice(2);
let text = fs.readFileSync(file, 'utf8');
if (text.endsWith('\n')) text = text.slice(0, -1);
let path, body;
if (cmd === 'type') { path = '/type'; body = { text, delayMs: Number(delay ?? 20) }; }
else if (cmd === 'paste') { path = '/keys'; body = { text: '\x1b[200~' + text + '\x1b[201~' }; }
else { path = '/keys'; body = { text }; }
const t0 = Date.now();
const r = await fetch(`http://127.0.0.1:${port}${path}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) });
console.log(r.status, (await r.text()).slice(0, 200), `${Date.now() - t0}ms`);
