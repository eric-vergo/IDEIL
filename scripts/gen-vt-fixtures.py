#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Writer of the VT emulator fixtures tests/fixtures/vt/ for `Ideil/Term/Vt.lean`'s tests.

Run from the repository root with `python3 -I scripts/gen-vt-fixtures.py [--record]`. A developer
and test tool, never shipped in the app. Python because the recorded cases need a real pty
(os.openpty, subprocess) and the expected screens come from the pyte terminal model, neither of
which exists in Lean here.

Writes `tests/fixtures/vt/<name>.bin` (raw pty output), `<name>.txt` (first line `cols rows`, then
the expected screen rows, trailing blanks stripped) and, for reply checks, `<name>.reply`.

- Hand-written cases (`*_hand`): the bytes and the expected screen are authored here (the
  semantics pyte gets wrong or does not model: regions, 1049, deferred wrap, IRM, DSR, ...).
- Recorded cases (`ls_G`, `git_log`, `zsh_echo`, `vim_1049`): `--record` runs each program through
  a real pty at 80x24 and overwrites its `.bin` (`git log` in a sample repository the script
  makes, `sample_repo`). Without `--record` the committed `.bin` is
  reused, so the fixtures are deterministic (dates, hashes and the shell's timing never leak into
  a regeneration). Their `.txt` comes from pyte (`pyte.Screen` + `ByteStream`) for the pyte-safe
  ones; `vim_1049` uses a hand expectation because pyte 0.8 ignores the alternate screen.
"""

import os
import select
import site
import subprocess
import sys
import tempfile
import time

sys.path.append(site.getusersitepackages())  # pyte lives in the user site; -I hides it

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "tests", "fixtures", "vt")
ESC = b"\x1b"
CSI = b"\x1b["


def write(name, data, cols, rows, expect=None, reply=None):
    """Write fixture `name`: the raw bytes `data` to <name>.bin, the expected `rows` screen lines
    (if `expect` is given) via write_txt, and the expected terminal replies (if `reply` is given) to
    <name>.reply.
    """
    with open(os.path.join(OUT, name + ".bin"), "wb") as f:
        f.write(data)
    if expect is not None:
        write_txt(name, cols, rows, expect)
    if reply is not None:
        with open(os.path.join(OUT, name + ".reply"), "wb") as f:
            f.write(reply)


def write_txt(name, cols, rows, lines):
    """Write <name>.txt: a `cols rows` line, then exactly `rows` screen lines (trailing blanks
    stripped, short lists padded with empty lines).
    """
    lines = [l.rstrip(" ") for l in lines] + [""] * (rows - len(lines))
    assert len(lines) == rows, name
    with open(os.path.join(OUT, name + ".txt"), "w", encoding="utf-8") as f:
        f.write(f"{cols} {rows}\n")
        for l in lines:
            f.write(l + "\n")


def pyte_rows(data, cols, rows):
    """The screen rows pyte displays after feeding it `data` on a `cols` x `rows` screen."""
    import pyte

    scr = pyte.Screen(cols, rows)
    pyte.ByteStream(scr).feed(data)
    return scr.display


# --- hand-written cases -----------------------------------------------------------------------

def psp(cols):
    """zsh PROMPT_SP: reverse `%`, cols-1 spaces, then CR, space, CR."""
    return CSI + b"7m%" + CSI + b"27m" + b" " * (cols - 1) + b"\r \r"


def hand():
    """Write all the hand-authored fixtures (`*_hand`), each with the bytes and the screen its
    comment describes.
    """
    # SU/SD inside a region: rows 2..5 scroll, rows 1 and 6 stay.
    write("su_sd_region_hand", b"1\r\n2\r\n3\r\n4\r\n5\r\n6" + CSI + b"2;5r" + CSI + b"S" + CSI + b"2T",
          10, 6, ["1", "", "", "3", "4", "6"])
    # 1049: the main grid and cursor come back.
    write("alt1049_hand", b"main1\r\nmain2" + CSI + b"?1049h" + b"alt text" + CSI + b"2J" + b"xx" +
          CSI + b"?1049l" + b"!", 10, 4, ["main1", "main2!"])
    # PROMPT_SP: after a partial line the `%` stays; after a full line the deferred wrap keeps
    # the prompt on its own row.
    write("prompt_sp_hand", b"partial" + psp(10) + b"$ echo\r\n" + psp(10) + b"$ ", 10, 4,
          ["partial%", "$ echo", "$"])
    # ICH, DCH, ECH, IL, DL.
    ops = (b"abcdefghij" + CSI + b"1;3H" + CSI + b"2@" +
           CSI + b"2;1H0123456789" + CSI + b"2;3H" + CSI + b"2P" +
           CSI + b"3;1HABCDEFGHIJ" + CSI + b"3;2H" + CSI + b"3X" +
           CSI + b"4;1Hline3" + CSI + b"5;1Hline4" +
           CSI + b"4;1H" + CSI + b"L" + CSI + b"2;1H" + CSI + b"M")
    write("edit_ops_hand", ops, 10, 5, ["ab  cdefgh", "A   EFGHIJ", "", "line3", ""])
    # IRM: inserted text shifts the row right; the overflow drops at the margin.
    write("irm_hand", b"abcdef" + CSI + b"1;3H" + CSI + b"4hXY" + CSI + b"4lZ" +
          CSI + b"2;1H0123456789" + CSI + b"2;1H" + CSI + b"4hab" + CSI + b"4l", 10, 2,
          ["abXYZdef", "ab01234567"])
    # RI at the top row scrolls the screen down.
    write("ri_top_hand", b"one\r\ntwo\r\nthree" + CSI + b"H" + ESC + b"Mtop", 10, 4,
          ["top", "one", "two", "three"])
    # Colon SGR forms (styles checked in vtTests).
    write("sgr_colon_hand", CSI + b"38:2::255:0:0mR" + CSI + b"38:5:208mO" + CSI + b"4:3mU" + CSI +
          b"48:2:1:2:3mB" + CSI + b"0m.", 10, 2, ["ROUB."])
    # A wide glyph that does not fit in the last column wraps whole.
    write("wide_margin_hand", b"123456789" + "中".encode() + b"ab", 10, 3, ["123456789", "中ab"])
    # A combining mark (width 0) is dropped.
    write("combining_hand", "éx ü".encode(), 10, 2, ["ex ü"])
    # OSC title by BEL and by ST (the chunked feeds split it everywhere); title checked in vtTests.
    write("osc_split_hand", ESC + b"]0;my title\x07after" + ESC + b"]2;t2" + ESC + b"\\!", 10, 2,
          ["after!"])
    # DSR / DA / window-size replies.
    write("dsr_hand", b"abc" + CSI + b"6n" + CSI + b"5n" + CSI + b"c" + CSI + b">c" + CSI + b"18t" +
          CSI + b"2;3H" + CSI + b"6n" + CSI + b"?6n", 10, 3, ["abc"],
          reply=b"\x1b[1;4R\x1b[0n\x1b[?62;22c\x1b[>0;0;0c\x1b[8;3;10t\x1b[2;3R\x1b[?2;3R")


# --- recorded cases ---------------------------------------------------------------------------

def record(argv, env, cwd, cols=80, rows=24, script=(), timeout=10.0):
    """Run argv on a fresh pty; `script` is a list of (wait_for_bytes, send_bytes)."""
    import fcntl
    import struct
    import termios

    m, s = os.openpty()
    fcntl.ioctl(s, termios.TIOCSWINSZ, struct.pack("HHHH", rows, cols, 0, 0))

    def child():
        """Pre-exec hook of the recorded program: start a new session and make the pty its
        controlling terminal.
        """
        os.setsid()
        fcntl.ioctl(0, termios.TIOCSCTTY, 0)

    p = subprocess.Popen(argv, stdin=s, stdout=s, stderr=s, env=env, cwd=cwd, preexec_fn=child,
                         close_fds=True)
    os.close(s)
    out = b""
    steps = list(script)
    deadline = time.time() + timeout
    while time.time() < deadline:
        if steps and steps[0][0] in out[getattr(record, "mark", 0):]:
            record.mark = len(out)
            os.write(m, steps.pop(0)[1])
        r, _, _ = select.select([m], [], [], 0.1)
        if r:
            try:
                b = os.read(m, 65536)
            except OSError:
                break
            if not b:
                break
            out += b
        elif p.poll() is not None and not steps:
            # drain what is left
            try:
                while select.select([m], [], [], 0.2)[0]:
                    b = os.read(m, 65536)
                    if not b:
                        break
                    out += b
            except OSError:
                pass
            break
    record.mark = 0
    p.kill() if p.poll() is None else None
    p.wait()
    os.close(m)
    return out


def sample_repo(tmp, env):
    """A small git repository in `tmp`/repo for the `git_log` recording, the same on every machine
    (fixed names, identity and dates, so fixed hashes): five commits with subjects longer than a
    screen row, two local branches and a remote's refs. Returns its path.
    """
    d = os.path.join(tmp, "repo")
    os.makedirs(d)
    who = dict(env, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1",
               GIT_AUTHOR_NAME="A. Author", GIT_AUTHOR_EMAIL="author@example.org",
               GIT_COMMITTER_NAME="A. Author", GIT_COMMITTER_EMAIL="author@example.org")

    def git(*args, day=1):
        """Run git in the repository with the fixed identity, dated on `day` of January 2000."""
        when = f"2000-01-{day:02d}T12:00:00+0000"
        subprocess.run(["/usr/bin/git", *args], cwd=d, check=True, stdout=subprocess.DEVNULL,
                       env=dict(who, GIT_AUTHOR_DATE=when, GIT_COMMITTER_DATE=when))

    git("init", "-q", "-b", "main")
    subjects = [
        "Parser: accept a trailing comma in every bracketed list",
        "Screen: a write in the last column defers the wrap until the next printable cell",
        "Scrolling: a region keeps the rows outside it, with unit tests and two recorded cases",
        "Colours: the 256-colour and direct forms of SGR 38 and 48, colon and semicolon",
        "Merge the scrolling work: regions, reverse index at the top row, insert and delete lines",
    ]
    for i, s in enumerate(subjects):
        git("commit", "-q", "--allow-empty", "-m", s, day=i + 1)
        if i == 0:
            git("branch", "feature/an-older-branch-with-a-long-name")
    git("update-ref", "refs/remotes/origin/feature/terminal-scrolling-regions", "HEAD")
    git("symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/feature/terminal-scrolling-regions")
    git("branch", "feature/terminal-scrolling-regions")
    git("checkout", "-q", "-b", "work/terminal-scrolling-regions-review")
    return d


def do_record():
    """Record the four real programs (ls, git log, zsh, vim) through a pty into their .bin files and
    print their sizes.
    """
    base = {"PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "TERM": "xterm-256color", "LANG": "en_US.UTF-8"}
    with tempfile.TemporaryDirectory() as tmp:
        d = os.path.join(tmp, "lsdir")
        os.makedirs(os.path.join(d, "subdir"))
        for n in ("alpha.txt", "beta.lean", "gamma"):
            open(os.path.join(d, n), "w").close()
        sh = os.path.join(d, "run.sh")
        open(sh, "w").close()
        os.chmod(sh, 0o755)
        os.symlink("alpha.txt", os.path.join(d, "link"))
        bins = {
            "ls_G": record(["/bin/ls", "-G"], dict(base, CLICOLOR_FORCE="1"), d),
            "git_log": record(["/usr/bin/git", "--no-pager", "log", "--color=always", "-5", "--oneline"],
                              dict(base, HOME=tmp, GIT_PAGER="cat", GIT_CONFIG_GLOBAL="/dev/null",
                                   GIT_CONFIG_NOSYSTEM="1"), sample_repo(tmp, base)),
            "zsh_echo": record(["/bin/zsh", "-f", "-i"], dict(base, HOME=tmp, ZDOTDIR=tmp, PS1="$ "),
                               tmp, script=[(b"$ ", b"echo hi\r"), (b"hi", b"exit\r")]),
            "vim_1049": record(["/bin/sh", "-c", "echo before; /usr/bin/vim -u NONE -c q; echo after"],
                               dict(base, HOME=tmp), tmp),
        }
    for n, b in bins.items():
        with open(os.path.join(OUT, n + ".bin"), "wb") as f:
            f.write(b)
        print(f"recorded {n}: {len(b)} bytes")


def recorded_txt():
    """Write the .txt screens of the recorded cases: from pyte for ls_G, git_log and zsh_echo, by
    hand for vim_1049.
    """
    for n in ("ls_G", "git_log", "zsh_echo"):
        with open(os.path.join(OUT, n + ".bin"), "rb") as f:
            data = f.read()
        write_txt(n, 80, 24, pyte_rows(data, 80, 24))
    # pyte 0.8 ignores ?1049, so the restored main screen is a hand expectation.
    write_txt("vim_1049", 80, 24, ["before", "after"])


def main():
    """Command-line entry: write the hand cases, record the programs when `--record` is given or no
    recording exists, then write the recorded cases' screens.
    """
    os.makedirs(OUT, exist_ok=True)
    hand()
    if "--record" in sys.argv or not os.path.exists(os.path.join(OUT, "ls_G.bin")):
        do_record()
    recorded_txt()
    print("fixtures in", OUT)


if __name__ == "__main__":
    main()
