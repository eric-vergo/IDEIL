// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// Tests of the VS Code harness's own safety (drive.mjs, isolate.sh), without launching VS Code:
// - the seatbelt profile (fence()) refuses an outbound connection to a non-loopback address (TEST-NET-1,
//   192.0.2.1, which no host has: the refusal is immediate, and nothing would answer without it) and
//   allows one to a loopback server the test runs;
// - the scratch and output folders are refused inside the account's home, also through a link from /tmp;
//   isolate.sh refuses such a VSCODE_SCRATCH;
// - endTree ends the stand-in session's tree (a shell and a small program compiled with cc into the copy's folder) (its group, and a child that left the group) and leaves
//   alone a process that runs the same program but was not started by the session.
//   node tests/parity/vscode/test_drive.mjs      prints one line per check and PASS or FAIL; exit 0 or 1
// Node, not Lean: it tests the Node driver's functions directly.
import { spawn, execFileSync } from 'node:child_process';
import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { fence, realHome, checkPaths, endTree, noteTree, sleep } from './drive.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
let fails = 0;
// Records one check's result.
function check(name, ok, detail = '') {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${ok ? '' : ': ' + detail}`);
  if (!ok) fails++;
}

// Whether `p` (a pid) is alive and not a zombie.
function alive(p) {
  try { return !/^Z/.test(execFileSync('ps', ['-o', 'stat=', '-p', String(p)], { encoding: 'utf8' }).trim()); } catch { return false; }
}

const tmp = fs.realpathSync(fs.mkdtempSync('/tmp/ideil-test-drive.'));
const started = [];
try {
  // 1. the fence
  const prof = fence();
  check('the profile denies outbound IP and allows loopback',
    prof.includes('(deny network-outbound (remote ip "*:*"))') && prof.includes('(allow network-outbound (remote ip "localhost:*"))')
      && prof.includes('(deny user-preference-write)'), prof);
  const server = net.createServer((c) => { c.on('error', () => {}); c.end('hello\n'); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const port = server.address().port;
  // connect(host, port) inside the fence: prints `ok`, or the error's errno name
  const probe = (host, p) => new Promise((res) => {
    const code = `import socket, errno, sys
s = socket.socket(); s.settimeout(3)
try:
    s.connect((sys.argv[1], int(sys.argv[2]))); print("ok")
except OSError as e:
    print(errno.errorcode.get(e.errno, "timeout") if e.errno else "timeout")`;
    const c = spawn('/usr/bin/sandbox-exec', ['-p', prof, 'python3', '-I', '-c', code, host, String(p)], { stdio: ['ignore', 'pipe', 'pipe'] });
    started.push(c.pid);
    let out = '';
    c.stdout.on('data', (d) => { out += d; });
    c.stderr.on('data', (d) => { out += d; });
    c.on('exit', () => res(out.trim()));
  });
  const outward = await probe('192.0.2.1', 9);
  check('inside the fence an outbound connection is refused at once', outward === 'EPERM', outward);
  const loop = await probe('127.0.0.1', port);
  check('inside the fence a loopback connection is made', loop === 'ok', loop);
  server.close();
  // 2. folders inside the home
  const h = realHome();
  check('the real home is the account database\'s', h === fs.realpathSync(os.userInfo().homedir), h);
  const refuses = (o) => { try { checkPaths(o); return false; } catch { return true; } };
  check('a scratch folder in the home is refused', refuses({ scratch: path.join(h, 'ideil-vscode-not-made') }));
  check('an output folder in the home is refused', refuses({ out: path.join(h, 'Desktop', 'results-not-made') }));
  const link = path.join(tmp, 'to-home');
  fs.symlinkSync(h, link);
  check('a folder reached through a link into the home is refused', refuses({ out: path.join(link, 'x') }));
  fs.unlinkSync(link);  // the link only: nothing is ever removed through it
  check('folders under /tmp are accepted', !refuses({ scratch: path.join(tmp, 's'), out: path.join(tmp, 'o') }));
  const iso = (dir) => {
    try {
      execFileSync('bash', ['-c', `VSCODE_SCRATCH="$1" source "${here}/isolate.sh"`, 'iso', dir], { stdio: 'ignore' });
      return 0;
    } catch (e) { return e.status; }
  };
  check('isolate.sh refuses a VSCODE_SCRATCH in the home and keeps one under /tmp',
    iso(path.join(h, 'ideil-vscode-not-made')) === 1 && iso(path.join(tmp, 'scratch')) === 0);
  // 3. ending the session's processes only
  const app = path.join(tmp, 'app', 'VSCode-0.app', 'Contents');
  fs.mkdirSync(path.join(app, 'MacOS'), { recursive: true });
  fs.mkdirSync(path.join(app, 'Frameworks'), { recursive: true });
  const prog = path.join(app, 'Frameworks', 'helper');
  // a program of its own under the copy's folder (a copied system binary is not allowed to run)
  execFileSync('cc', ['-x', 'c', '-', '-o', prog], { input: '#include <stdlib.h>\n#include <unistd.h>\n'
    + 'int main(int c, char **v) { sleep(c > 1 ? atoi(v[1]) : 60); return 0; }\n' });
  const main = path.join(app, 'MacOS', 'Code');
  // the stand-in copy: a child in its group, and one that leaves the group (as a daemonising helper does)
  fs.writeFileSync(main, `#!/bin/sh\n"${prog}" 61 &\npython3 -I -c 'import os, sys; os.setsid(); os.execv(sys.argv[1], [sys.argv[1], "62"])' "${prog}" &\nwait\n`);
  fs.chmodSync(main, 0o755);
  const other = spawn(prog, ['63'], { stdio: 'ignore' });  // the same program, not the session's
  started.push(other.pid);
  const root = spawn(main, [], { detached: true, stdio: 'ignore' });
  started.push(root.pid);
  const s = { pid: root.pid, seen: new Set([root.pid]) };
  for (let i = 0; i < 100 && s.seen.size < 3; i++) { await sleep(50); noteTree(s); }
  const kids = [...s.seen];
  started.push(...kids);
  check('the stand-in session has its two children', kids.length === 3, JSON.stringify(kids));
  await endTree(s, path.dirname(app));
  await sleep(200);
  check('endTree ends the session\'s processes, the one outside its group too', kids.every((p) => !alive(p)),
    JSON.stringify(kids.filter(alive)));
  check('endTree leaves alone the same program started by someone else', alive(other.pid));
} finally {
  for (const p of started) { try { process.kill(p, 'SIGKILL'); } catch { /* gone */ } }
  fs.rmSync(tmp, { recursive: true, force: true });
}
console.log(`test_drive: ${fails ? 'FAIL' : 'PASS'}`);
process.exit(fails ? 1 : 0);
