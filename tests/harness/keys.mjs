// Copyright (c) 2026 Eric Vergo. All rights reserved.
// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo
// Named-key vocabulary shared by daemon.mjs, cli.mjs and monkey.mjs: the bytes a terminal sends for
// each key name, and signal-name normalisation.
// Keep in sync with KEYS in tests/pty/harness_py.py (there the names are written <C-s>).
// Node, not Lean: it is imported by the Node harness that drives the TUI from outside the process.

export const KEYS = {
  Enter: "\r",
  Tab: "\t",
  "S-Tab": "\x1b[Z",
  Space: " ",
  BS: "\x7f",
  Backspace: "\x7f",
  Del: "\x1b[3~",
  Ins: "\x1b[2~",
  Delete: "\x1b[3~",
  Ins: "\x1b[2~",
  Up: "\x1b[A",
  Down: "\x1b[B",
  Right: "\x1b[C",
  Left: "\x1b[D",
  "C-Up": "\x1b[1;5A",
  "C-Down": "\x1b[1;5B",
  "C-Right": "\x1b[1;5C",
  "C-Left": "\x1b[1;5D",
  Home: "\x1b[H",
  End: "\x1b[F",
  "C-Home": "\x1b[1;5H",
  "C-End": "\x1b[1;5F",
  PgUp: "\x1b[5~",
  PgDn: "\x1b[6~",
  Esc: "\x1b",
  F1: "\x1bOP",
  F2: "\x1bOQ",
  F3: "\x1bOR",
  F4: "\x1bOS",
  F5: "\x1b[15~",
  F6: "\x1b[17~",
  F7: "\x1b[18~",
  F8: "\x1b[19~",
  F9: "\x1b[20~",
  F10: "\x1b[21~",
  F11: "\x1b[23~",
  F12: "\x1b[24~",
  // WP2-C / WP2-P1 (xterm modifier parameters: 2 Shift, 3 Alt, 5 Ctrl, 6 Ctrl-Shift)
  "S-Right": "\x1b[1;2C",
  "S-Left": "\x1b[1;2D",
  "S-Up": "\x1b[1;2A",
  "S-Down": "\x1b[1;2B",
  "S-Home": "\x1b[1;2H",
  "S-End": "\x1b[1;2F",
  "C-S-Right": "\x1b[1;6C",
  "C-S-Left": "\x1b[1;6D",
  "C-S-Up": "\x1b[1;6A",
  "C-S-Down": "\x1b[1;6B",
  "C-PgUp": "\x1b[5;5~",
  "C-PgDn": "\x1b[6;5~",
  "S-F3": "\x1b[1;2R",
  "S-F6": "\x1b[17;2~",
  "S-F8": "\x1b[19;2~",
  "S-F12": "\x1b[24;2~",
  "S-F10": "\x1b[21;2~",  // WP3-U2: context menu
  "S-F10-VT": "\x1b[32~",  // F-V (QA6-519): Terminal.app's Shift-F10
  "A-Left": "\x1b[1;3D",
  "A-Right": "\x1b[1;3C",
  "A-Up": "\x1b[1;3A",
  "A-Down": "\x1b[1;3B",
  "A-BS": "\x1b\x7f",
  "A-Enter": "\x1b\r",
  "A-Grave": "\x1b`",
  "C-Space": "\x00",
  "C-Slash": "\x1f",
  "C-]": "\x1d",
  PasteStart: "\x1b[200~",
  PasteEnd: "\x1b[201~",
};
for (const c of "abcdefghijklmnopqrstuvwxyz") {
  KEYS[`C-${c}`] = String.fromCharCode(c.charCodeAt(0) - 96);
}
// F1b (QA5-16): the names harness_py.py has and this file lacked: Alt-1..9 (tab by number)
// and the Alt word keys
for (const d of "123456789") KEYS[`A-${d}`] = "\x1b" + d;
KEYS["A-b"] = "\x1bb";
KEYS["A-f"] = "\x1bf";
KEYS["A-d"] = "\x1bd";
KEYS["A-F"] = "\x1bF";  // WP3-U5: Alt-Shift-F, find in files


/** Resolve one key name. Accepts the names above, `<C-s>` style, `M-x` (Esc prefix)
 *  and single characters. Returns undefined for unknown names. */
export function keyBytes(name) {
  let n = name;
  if (n.startsWith("<") && n.endsWith(">") && n.length > 2) n = n.slice(1, -1);
  if (n in KEYS) return KEYS[n];
  const lower = n.length === 3 && n.startsWith("C-") ? `C-${n[2].toLowerCase()}` : null;
  if (lower && lower in KEYS) return KEYS[lower];
  if (n.startsWith("M-") && n.length > 2) {
    const rest = keyBytes(n.slice(2));
    return rest === undefined ? undefined : "\x1b" + rest;
  }
  if ([...n].length === 1) return n;
  return undefined;
}

export const SIGNALS = ["SIGHUP", "SIGINT", "SIGQUIT", "SIGKILL", "SIGTERM", "SIGSTOP",
  "SIGCONT", "SIGTSTP", "SIGWINCH", "SIGUSR1", "SIGUSR2", "SIGSEGV", "SIGABRT", "SIGPIPE"];

// normSignal(name): the canonical signal name: upper case with a SIG prefix (`int` gives SIGINT).
export function normSignal(name) {
  const s = String(name).toUpperCase();
  return s.startsWith("SIG") ? s : "SIG" + s;
}
