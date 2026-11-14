# WP7-FE16 status: Go to Symbol in Workspace

Branch `wt-fe16` in `/Users/eric/Github/IDEIL-wt-fe16`, from `bcb115b9`. Model: Opus. Spec: `docs/PLAN-7.md`
§3.1 FE16 (SCALE-PNT-10) and the brief. Test copy `/tmp/pnt7-fe16` (APFS copy of `/tmp/pnt7`; delete when
done). Scratch `/tmp/fe16-*`.

## Plan

1. `Ideil/Project/WorkspaceSymbols.lean` (new): the index of the built modules' declarations from their
   `.ilean` files (only the `decls` object is read; the format version is checked), cached per workspace and
   refreshed by modification time, queried with Lean's own fuzzy matcher as Lean's server does.
2. `Engine.workspaceSymbols` (new field, default none); the external engine answers it with the server's
   `workspace/symbol` (switched off once with a note when a server lacks it).
3. Bridge: a single-flight workspace-symbol request (`State.wsSymReq?`) answered off the main thread by the
   engine's own search (external routes) or the index, merged with the open documents' live outlines.
4. UI: `#` in quick open and the command *Go to Symbol in Workspace…* (Cmd-T in the macOS app), rows as VS
   Code's (name, relative path), the missing-modules row, Enter opens the declaration at its line.
5. Tests: stub test on a small fixture; external engine (fake server, real servers on the lanes); GUI run on
   `/tmp/pnt7-fe16` (a never-opened file's declaration lands on its line), query timing, load time.
6. Docs: FEATURES row, guide, architecture, decision file, BUGS; gates; main merged.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned; baseline build green.
