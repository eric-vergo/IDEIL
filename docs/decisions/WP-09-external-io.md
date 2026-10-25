# WP-09: the external LSP child stays on the runtime's `IO.Process` (for now)

## Decision

`Ideil/Engine/External.lean` (the `lean --server` child of the external engine) keeps
`IO.Process.spawn`, `IO.Process.Child` and `IO.FS.Stream`/`IO.FS.Handle` for its pipes. Every
other subprocess (`lake setup-file`, `lake env printenv`, the streaming `lake build`,
`con-leche`/`leanchecker`) and the document load/save, mtime and existence checks now run on
`Ideil.Rt.IO`. The site is on the allow list in `docs/PURITY.md`.

## The concrete obstacle

1. **LSP framing is typed on `IO.FS.Stream`.** The plan reuses the toolchain's LSP framing
   (`src/Lean/Data/Lsp/Communication.lean`: `IO.FS.Stream.readLspMessage`,
   `IO.FS.Stream.writeLspMessage`) instead of reimplementing it. Those functions take an
   `IO.FS.Stream`, so the move needs an adapter that builds an `IO.FS.Stream` record (`read`,
   `getLine`, `write`, `putStr`, `flush`, `isTty`) over an `Ideil.Rt.IO.Fd`, with its own read
   buffer for `getLine` plus exact-length `read`s for the message body. Writing and testing it
   against the 63 engine tests and the PTY kill/restart tests did not fit the 90-minute box
   next to the bignum and the other moves.
2. **WP-08 runs in parallel on the same child.** WP-08 (crash handling) changes what happens
   when this child dies (`kill -9`, restart). A rewrite of its spawn/reader/waiter here would
   collide with that work.

The "two pipes plus writes" part is not the obstacle: `Ideil.Rt.IO` handles it with one
dedicated reader thread per pipe (`Fd.readSome`/`LineReader` block on their own thread) while
the writer writes stdin, which is how `Ideil.Project.Build` now streams `lake build`.

## Follow-up

Add `Ideil.Rt.IO.Fd.toStream : Fd → IO IO.FS.Stream` (buffered, `Ideil/Rt/Stream.lean`), switch
`External.spawn` to `Ideil.Rt.IO.spawn` with `stdin := .piped`, keep the waiter task on
`Child.wait`, and drop the row from the allow list. `IO.FS.Stream` will still be named (it is
the record type the LSP framing takes, not a runtime primitive), so the allow-list row would
shrink to those type mentions.

## Other WP-09 design choices

- **Division base.** `Big.divMod` runs Knuth's Algorithm D in base 2^32 over the 64-bit limbs
  split into halves, so every two-digit-by-one-digit quotient step is a native `UInt64`
  division (Lean has no 128/64 division). It is correct on 10,529 differential cases, but about
  17x slower than GMP at 512/256 bits; base 2^64 with a Lean `div128by64` is the faster option.
- **Process output is decoded lossily.** `run`/`LineReader` replace each invalid UTF-8 byte with
  U+FFFD instead of failing: build and checker output is diagnostic text, and one bad byte must
  not lose the log. `readFile` (documents) stays strict and names the path and byte offset.
- **Errors.** The C wrappers turn `errno` into an `IO.Error` with the runtime's
  `lean_decode_io_error`, so user-visible messages are the same as before the move.
- **`realpath` not wrapped.** Two `IO.FS.realPath` sites remain (`EngineBridge`, `Engine/Types`):
  one more C function would take `c/ideil_sys.c` to 100 lines.
- **Close-on-exec on macOS.** macOS has no `pipe2`, so `ideil_sys_pipe` sets `FD_CLOEXEC` right
  after `pipe`. Another thread spawning a child in between could leak a pipe end into that
  child (the runtime's `IO.Process` has the same window). See open issues in
  `docs/status/WP-09.md`.
