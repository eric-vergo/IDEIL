# WP7-FX-ENb: a worker that stops, crash blame, bounded writes

Status: accepted (round 7, package FX-ENb). Inputs: the QA pass QA-EN (QA10-QAEN-01 to -07), the
review RV-EN (A5, A6/B2, A7/B9, A11/B10, A12-A15, B3, B6, B8, B11, B12), EN2's recovery and EN4's
stopped-worker rule (`docs/decisions/WP7-EN2-lsp-client.md`, `WP7-EN4-other-toolchains.md`).

## 1. Telling a dead worker from an alive one

Lean's watchdog reports every worker that exits with an error (a kill, a crash, a stack overflow)
with the same `fatalError` progress a worker sends itself when the file's imports do not build;
the two cannot be told apart by the report. EN2 re-sent the document after a kill; EN4 made every
report mean "stopped until an edit", which undid EN2.

Chosen: **ask the worker** (`External.probeStopped`): after a report the document is `probing`
(requests answer nothing at once, the status is busy) and the engine sends
`textDocument/waitForDiagnostics` with a 2 s deadline. A dead worker never answers (the watchdog
queues requests for a crashed worker until the next `didChange`), an alive one answers at once.
Alive: stopped until the next edit, one note (EN4's behaviour). Dead: the document is sent again
as a new version, which starts a new worker; once per text within 60 s, so a file that crashes
its worker every time stops after the second crash with its own note.

Alternatives not taken:

- *Judge by the diagnostics* (an import error on the first line means alive): the order of the
  diagnostics and the report differs between versions (4.34.1 can publish after the report), and a
  file with an error on its first line that is killed mid-check would never recover.
- *Always re-send once*: an alive import failure would run `lake setup-file` again and its requests
  would wait for it; EN4 measured that as the behaviour to remove.
- *Restart the whole server*: EN4's reason stands (it ends every other open document's worker).

Lean 4.8's worker exits after reporting failed imports, so on 4.8 a failed import costs one more
`lake setup-file` before the stop; its note is the import note (an error on the first line).

## 2. Blaming a request for a crash

A feature is switched off only when its own request was answered `workerCrashed` / `workerExited`
for its own document, at the text it was sent for, twice; it is off for that document until the
document is edited, closed or the engine restarts. A timeout never blames, and a crash of another
document never does. The crash a switched-off request caused is not counted against the text (the
document is sent again).

## 3. Writes with a deadline

A watch per connection (`Client.Link.watchWrites`) kills the server when one frame has waited
10 s for it; the blocked write then fails at once and frees the write lock. A writer task with a
queue (the review's direction) was not built: it would reorder `didClose` and `didOpen` of the
same document unless the queue also carried the UI thread's ordering, and the watch bounds every
writer, the UI thread's `didClose` included, at the same deadline. The quit kills a server whose
frame is being written instead of an orderly shutdown through the full pipe.

## Defaults taken, pending the owner's review

1. **A stopped document shows `✗ stopped`** in the engine item (`external ✗ stopped [v4.34.1 ·
   Lean server]`) and the infoview says "The worker for this file stopped: no goals until the file
   is edited or the engine restarts". VS Code's Lean extension shows a red bar in the gutter and a
   "Restart File" button; IDEiL's item already uses `✗` for a failed engine.
2. **A killed worker is started again by itself, once per text within 60 s, without a note**;
   VS Code's extension waits for an edit or "Restart File". The owner's QA asked for recovery
   without an edit.
3. **A crashed request's feature is off per document after two crashes, until an edit**, with
   the note "<Feature> is off for this file until it is edited or the engine restarts: …".
4. **The write deadline is 10 s**; the server is then stopped and reported as exited ("… stopped
   reading its input (a message waited 10000 ms), so it was stopped").
5. **A toolchain's own sources ask no trust question**: a file whose real path lies under
   `<elan home>/toolchains/<name>/src/` or IDEiL's own toolchain's `src/` has no trust subject.
6. **A message on several rows in the terminal wraps right of the side bar**, so the OUTLINE
   section's last rows stay visible.
7. **The engine CLI's `--engine external` asks the server** for hover, definition, references,
   rename, tokens, completion, code actions, structured goals and the scratchpad; only
   `--decl-status`, `--audit` and `--hover-goal` print `unavailable`; a feature the server lacks
   prints `unavailable: <why>`.
