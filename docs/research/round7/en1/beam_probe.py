#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Research probe of lean-beam on the beam436 fixture: talks to the Lean server with Beam's plugin
loaded (LSP over stdio) or to `lean-beam-mcp` (MCP over stdio), times every request, samples the
memory of the server's process tree and writes a transcript of every message.

    python3 -I beam_probe.py lsp ROOT OUT -- CMD...   # CMD starts the Lean server (run in ROOT)
    python3 -I beam_probe.py mcp ROOT OUT -- CMD...   # CMD starts lean-beam-mcp (run in ROOT)

ROOT is a copy of tests/fixtures/beam436 (built with `lake build`), OUT a new directory: it gets
`transcript.jsonl` (one line per message, `dir` ">" sent / "<" received, `ms` since the spawn),
`summary.json` (timings in milliseconds, memory in KiB, the answers in short) and `stderr.txt`.
Positions are found by searching the fixture's text, so the fixture can change without editing
this file. The findings are written up in docs/decisions/WP7-EN1-lean-beam.md.

Run by hand, never shipped in the app. Python because it is a throwaway experiment that drives a
foreign server from outside IDEiL with the standard library only, and IDEiL's own LSP client is
what EN2 builds on afterwards.
"""
import json
import os
import pathlib
import statistics
import subprocess
import sys
import threading
import time


class Child:
    """A server process spoken to with JSON-RPC over its stdin and stdout, in one of two framings:
    `lsp` (`Content-Length` headers) or `line` (one JSON object per line, as MCP's stdio)."""

    def __init__(self, cmd, cwd, out, framing):
        """Start `cmd` in `cwd`; transcript and stderr go into the directory `out`."""
        self.t0 = time.monotonic()
        self.framing = framing
        self.err = open(out / "stderr.txt", "wb")
        self.proc = subprocess.Popen(cmd, cwd=cwd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                     stderr=self.err)
        self.log = open(out / "transcript.jsonl", "w")
        self.lock = threading.Lock()
        self.next_id = 0
        self.waiting = {}
        self.notes = []
        self.server_requests = []
        self.reader = threading.Thread(target=self.read_loop, daemon=True)
        self.reader.start()

    def ms(self):
        """Milliseconds since the spawn."""
        return round((time.monotonic() - self.t0) * 1000, 1)

    def record(self, direction, msg):
        """Append one message to the transcript."""
        with self.lock:
            self.log.write(json.dumps({"dir": direction, "ms": self.ms(), "msg": msg}) + "\n")
            self.log.flush()

    def send(self, msg):
        """Write one message in the child's framing."""
        self.record(">", msg)
        body = json.dumps(msg).encode()
        if self.framing == "lsp":
            data = b"Content-Length: %d\r\n\r\n" % len(body) + body
        else:
            data = body + b"\n"
        self.proc.stdin.write(data)
        self.proc.stdin.flush()

    def read_one(self):
        """The next message from the child's stdout, or None at its end."""
        out = self.proc.stdout
        if self.framing == "line":
            line = out.readline()
            return json.loads(line) if line else None
        length = None
        while True:
            line = out.readline()
            if not line:
                return None
            if line in (b"\r\n", b"\n"):
                break
            if line.lower().startswith(b"content-length:"):
                length = int(line.split(b":")[1])
        return json.loads(out.read(length))

    def read_loop(self):
        """Reader thread: responses resolve their waiter; notifications and server requests are
        kept (a server request gets an empty result, as a client without the feature would)."""
        while True:
            try:
                msg = self.read_one()
            except (ValueError, OSError):
                msg = None
            if msg is None:
                for ev in list(self.waiting.values()):
                    ev[1] = {"error": {"message": "server ended"}}
                    ev[0].set()
                return
            self.record("<", msg)
            if "id" in msg and "method" in msg:
                self.server_requests.append(msg)
                self.send({"jsonrpc": "2.0", "id": msg["id"], "result": None})
            elif "id" in msg:
                ev = self.waiting.get(msg["id"])
                if ev:
                    ev[1] = msg
                    ev[0].set()
            else:
                self.notes.append((self.ms(), msg))

    def request(self, method, params, timeout=120):
        """Send a request and wait for its response: (milliseconds, response or None)."""
        self.next_id += 1
        rid = self.next_id
        ev = [threading.Event(), None]
        self.waiting[rid] = ev
        start = time.monotonic()
        self.send({"jsonrpc": "2.0", "id": rid, "method": method, "params": params})
        ev[0].wait(timeout)
        del self.waiting[rid]
        return round((time.monotonic() - start) * 1000, 1), ev[1]

    def notify(self, method, params):
        """Send the notification `method` with `params` (no response is awaited)."""
        self.send({"jsonrpc": "2.0", "method": method, "params": params})

    def stop(self, wait=10):
        """Close stdin, wait for the exit, kill after `wait` seconds; the exit code."""
        try:
            self.proc.stdin.close()
        except OSError:
            pass
        try:
            return self.proc.wait(wait)
        except subprocess.TimeoutExpired:
            self.proc.kill()
            return self.proc.wait()


def tree_rss(pid):
    """Resident memory of `pid` and all its descendants, in KiB, with each process's command."""
    rows = subprocess.run(["ps", "-axo", "pid=,ppid=,rss=,comm="], capture_output=True,
                          text=True).stdout.splitlines()
    procs = {}
    for r in rows:
        p = r.split(None, 3)
        if len(p) == 4:
            procs[int(p[0])] = (int(p[1]), int(p[2]), p[3])
    keep, todo = [], [pid]
    while todo:
        cur = todo.pop()
        if cur in procs:
            keep.append((cur, procs[cur][1], procs[cur][2]))
            todo += [c for c, v in procs.items() if v[0] == cur]
    return sum(k[1] for k in keep), [{"pid": k[0], "kib": k[1], "cmd": k[2]} for k in keep]


def find(text, needle, offset=0, nth=0):
    """LSP position (zero-based line, UTF-16 character) of `needle`'s `nth` occurrence plus
    `offset` characters in `text`."""
    i = -1
    for _ in range(nth + 1):
        i = text.index(needle, i + 1)
    i += offset
    line = text.count("\n", 0, i)
    col = i - (text.rfind("\n", 0, i) + 1)
    return {"line": line, "character": len(text[i - col:i].encode("utf-16-le")) // 2}


def short(resp, limit=600):
    """A response cut to `limit` characters of JSON for the summary."""
    s = json.dumps(resp)
    return s if len(s) <= limit else s[:limit] + "..."


def timed(ch, method, params, reps=1, timeout=120):
    """Run a request `reps` times: its first response and the median and all latencies."""
    times, first = [], None
    for _ in range(reps):
        ms, resp = ch.request(method, params, timeout)
        times.append(ms)
        first = first or resp
    return {"method": method, "median_ms": statistics.median(times), "ms": times,
            "response": short(first)}


def lsp_probe(root, out, cmd):
    """The LSP session: initialize, open the two fixture modules, wait for their diagnostics,
    then every standard request IDEiL's engine interface uses and Beam's own methods, an unsaved
    edit, error cases and the shutdown."""
    res = {"cmd": cmd}
    ch = Child(cmd, root, out, "lsp")
    uri = lambda p: (root / p).resolve().as_uri()
    ms, init = ch.request("initialize", {"processId": os.getpid(),
                                         "rootUri": root.resolve().as_uri(),
                                         "capabilities": {}, "initializationOptions": {}})
    res["initialize_ms"] = ms
    res["server_info"] = (init or {}).get("result", {}).get("serverInfo")
    res["capabilities"] = (init or {}).get("result", {}).get("capabilities")
    ch.notify("initialized", {})
    files = {p: (root / p).read_text() for p in ["Beam436/Uses.lean", "Beam436/Broken.lean"]}
    t_open = time.monotonic()
    for p, text in files.items():
        ch.notify("textDocument/didOpen", {"textDocument": {"uri": uri(p), "languageId": "lean4",
                                                             "version": 1, "text": text}})
    for p in files:
        ms, r = ch.request("textDocument/waitForDiagnostics", {"uri": uri(p), "version": 1}, 300)
        res[f"diagnostics_ready_ms[{p}]"] = round((time.monotonic() - t_open) * 1000, 1)
    res["spawn_to_diagnostics_ms"] = ch.ms()
    res["rss_after_open_kib"], res["procs_after_open"] = tree_rss(ch.proc.pid)
    diags = {}
    for _, n in ch.notes:
        if n.get("method") == "textDocument/publishDiagnostics":
            diags[n["params"]["uri"]] = [(d["range"]["start"], d.get("severity"),
                                          d["message"][:120]) for d in n["params"]["diagnostics"]]
    res["diagnostics"] = diags
    res["notification_methods"] = sorted({n.get("method") for _, n in ch.notes})
    u, t = uri("Beam436/Uses.lean"), files["Beam436/Uses.lean"]
    doc = {"uri": u}
    vdoc = {"uri": u, "version": 1}
    use_pos = find(t, "double (double n)", 1)
    tac_pos = find(t, "omega")
    sorry_pos = find(t, "  sorry", 2)
    reqs = [
        ("$/lean/plainGoal", {"textDocument": doc, "position": tac_pos}),
        ("$/lean/plainTermGoal", {"textDocument": doc, "position": use_pos}),
        ("textDocument/hover", {"textDocument": doc, "position": use_pos}),
        ("textDocument/definition", {"textDocument": doc, "position": use_pos}),
        ("textDocument/declaration", {"textDocument": doc, "position": use_pos}),
        ("textDocument/typeDefinition", {"textDocument": doc, "position": use_pos}),
        ("textDocument/references", {"textDocument": doc, "position": use_pos,
                                     "context": {"includeDeclaration": True}}),
        ("textDocument/documentHighlight", {"textDocument": doc, "position": use_pos}),
        ("textDocument/completion", {"textDocument": doc,
                                     "position": find(t, "double (double n)", 3)}),
        ("textDocument/signatureHelp", {"textDocument": doc,
                                        "position": find(t, "double (double n)", 7)}),
        ("textDocument/documentSymbol", {"textDocument": doc}),
        ("workspace/symbol", {"query": "double"}),
        ("textDocument/semanticTokens/full", {"textDocument": doc}),
        ("textDocument/foldingRange", {"textDocument": doc}),
        ("textDocument/codeAction", {"textDocument": doc, "range": {"start": sorry_pos,
                                     "end": sorry_pos}, "context": {"diagnostics": []}}),
        ("textDocument/prepareRename", {"textDocument": doc, "position": use_pos}),
        ("textDocument/rename", {"textDocument": doc, "position": use_pos, "newName": "twice"}),
        ("textDocument/inlayHint", {"textDocument": doc, "range": {"start": {"line": 0,
                                    "character": 0}, "end": {"line": 40, "character": 0}}}),
        ("$/lean/goalsPrev", {"textDocument": vdoc, "position": tac_pos}),
        ("$/lean/goalsAfter", {"textDocument": vdoc, "position": tac_pos}),
        ("$/lean/runAt", {"textDocument": vdoc, "position": sorry_pos, "text": "omega"}),
        ("$/lean/runAt", {"textDocument": vdoc, "position": sorry_pos,
                          "text": "unfold double; omega"}),
        ("$/lean/todo", {"textDocument": vdoc}),
        ("$/beam/waitForDiagnostics", {"uri": u, "version": 1}),
    ]
    res["requests"] = [timed(ch, m, p, reps=5) for m, p in reqs]
    # an unsaved edit: the server works on the text it is sent, not the file on disk
    new = t.replace("  sorry", "  unfold double\n  omega", 1)
    ch.notify("textDocument/didChange", {"textDocument": {"uri": u, "version": 2},
                                         "contentChanges": [{"text": new}]})
    ms, _ = ch.request("textDocument/waitForDiagnostics", {"uri": u, "version": 2}, 300)
    res["edit_rediagnose_ms"] = ms
    last = [n for _, n in ch.notes if n.get("method") == "textDocument/publishDiagnostics"
            and n["params"]["uri"] == u]
    res["diagnostics_after_edit"] = last[-1]["params"] if last else None
    res["errors"] = [
        timed(ch, "$/lean/runAt", {"textDocument": vdoc, "position": sorry_pos, "text": "omega"}),
        timed(ch, "$/lean/runAt", {"textDocument": {"uri": u, "version": 2},
                                   "position": {"line": 999, "character": 0}, "text": "omega"}),
        timed(ch, "$/lean/noSuchMethod", {"textDocument": doc}),
        timed(ch, "textDocument/hover", {"textDocument": {"uri": uri("Nope.lean")},
                                         "position": use_pos}, timeout=20),
    ]
    res["rss_end_kib"], res["procs_end"] = tree_rss(ch.proc.pid)
    res["crash"] = crash_worker(ch, u, doc, use_pos, new)
    res["server_requests"] = [r.get("method") for r in ch.server_requests]
    ms, _ = ch.request("shutdown", None, 30)
    ch.notify("exit", None)
    res["shutdown_ms"] = ms
    res["exit_code"] = ch.stop()
    return res


def crash_worker(ch, u, doc, pos, text):
    """Kill the file worker of `u` with SIGKILL, then ask for a hover, send an edit (version 3)
    and wait for its diagnostics: what the server answers at each step."""
    _, procs = tree_rss(ch.proc.pid)
    rows = subprocess.run(["ps", "-axo", "pid=,command="], capture_output=True,
                          text=True).stdout.splitlines()
    mine = {q["pid"] for q in procs}
    pids = [int(r.split(None, 1)[0]) for r in rows
            if " --worker " in r and r.rstrip().endswith(" " + u)]
    pids = [p for p in pids if p in mine]
    res = {"killed": pids}
    for p in pids:
        os.kill(p, 9)
    time.sleep(1)
    n0 = len(ch.notes)
    res["hover_after_kill"] = timed(ch, "textDocument/hover", {"textDocument": doc,
                                                              "position": pos}, timeout=30)
    ch.notify("textDocument/didChange", {"textDocument": {"uri": u, "version": 3},
                                         "contentChanges": [{"text": text + "\n"}]})
    res["wait_after_edit"] = timed(ch, "textDocument/waitForDiagnostics",
                                   {"uri": u, "version": 3}, timeout=120)
    res["hover_after_edit"] = timed(ch, "textDocument/hover", {"textDocument": doc,
                                                              "position": pos}, timeout=30)
    res["notes"] = [short(n, 400) for _, n in ch.notes[n0:]
                    if n.get("method") != "$/lean/fileProgress"]
    return res


def mcp_call(ch, name, args, timeout=300):
    """One MCP `tools/call`: its latency and response."""
    return ch.request("tools/call", {"name": name, "arguments": args}, timeout)


def mcp_probe(root, out, cmd):
    """The MCP session: initialize (the 2025-11-25 lifecycle), list the tools, then sync, goals,
    hover, definition, references, symbols, todo and runAt on the fixture, and EOF."""
    res = {"cmd": cmd}
    ch = Child(cmd, root, out, "line")
    ms, init = ch.request("initialize", {"protocolVersion": "2025-11-25", "capabilities": {},
                                         "clientInfo": {"name": "probe", "version": "0"}}, 60)
    res["initialize_ms"], res["initialize"] = ms, short(init, 2000)
    ch.notify("notifications/initialized", {})
    ms, tools = ch.request("tools/list", {}, 60)
    res["tools_list_ms"] = ms
    tl = (tools or {}).get("result", {}).get("tools", [])
    res["tools"] = {t["name"]: t.get("inputSchema", {}).get("required", []) for t in tl}
    (out / "tools.json").write_text(json.dumps(tl, indent=1))
    ws = {"root": str(root.resolve())}
    path = "Beam436/Uses.lean"
    t = (root / path).read_text()
    calls = []
    ms, r = mcp_call(ch, "lean_sync", {"workspace": ws, "path": path})
    calls.append(("lean_sync (cold)", ms, short(r, 1500)))
    res["rss_after_sync_kib"], res["procs_after_sync"] = tree_rss(ch.proc.pid)
    ver = (((r or {}).get("result") or {}).get("structuredContent") or {}).get("version", 1)
    pos = lambda p: {"line": p["line"], "character": p["character"]}
    use_pos = find(t, "double (double n)", 1)
    tac_pos, sorry_pos = find(t, "omega"), find(t, "  sorry", 2)
    plan = [
        ("lean_sync", {"workspace": ws, "path": path}),
        ("lean_goals", {"workspace": ws, "path": path, "version": ver, **pos(tac_pos),
                        "mode": "before"}),
        ("lean_hover", {"workspace": ws, "path": path, "version": ver, **pos(use_pos)}),
        ("lean_definition", {"workspace": ws, "path": path, "version": ver, **pos(use_pos)}),
        ("lean_references", {"workspace": ws, "path": path, "version": ver, **pos(use_pos)}),
        ("lean_document_symbols", {"workspace": ws, "path": path, "version": ver}),
        ("lean_workspace_symbols", {"workspace": ws, "query": "double"}),
        ("lean_todo", {"workspace": ws, "path": path, "version": ver}),
        ("lean_run_at", {"workspace": ws, "path": path, "version": ver, **pos(sorry_pos),
                         "text": "omega"}),
    ]
    for name, args in plan:
        times, first = [], None
        for _ in range(5):
            ms, r = mcp_call(ch, name, args)
            times.append(ms)
            first = first or r
        calls.append((name, statistics.median(times), short(first, 1500)))
    res["calls"] = [{"tool": c[0], "median_ms": c[1], "response": c[2]} for c in calls]
    res["rss_end_kib"], res["procs_end"] = tree_rss(ch.proc.pid)
    t_eof = time.monotonic()
    res["exit_code"] = ch.stop(30)
    res["eof_to_exit_ms"] = round((time.monotonic() - t_eof) * 1000, 1)
    return res


def main(argv):
    """Command-line entry: run one probe and write its summary; exit status 0."""
    mode, root, out = argv[1], pathlib.Path(argv[2]), pathlib.Path(argv[3])
    cmd = argv[argv.index("--") + 1:]
    out.mkdir(parents=True, exist_ok=False)
    res = (lsp_probe if mode == "lsp" else mcp_probe)(root, out, cmd)
    res["load_average"] = os.getloadavg()
    (out / "summary.json").write_text(json.dumps(res, indent=1))
    print(json.dumps({k: v for k, v in res.items() if k.endswith("_ms") or k.endswith("_kib")},
                     indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
