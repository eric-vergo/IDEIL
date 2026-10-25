# WP-01: stdin read latency and the Esc timeout

No extra C was added. `IO.FS.Stream.read` on stdin is `fread`, which keeps calling
`read(2)` until it has the requested 1024 bytes or a read returns 0. With VMIN=0/VTIME=1
a read that got data returns ~100 ms after the data arrived, and an idle read returns
after 100 ms. Consequences:

- Keystroke-to-screen latency is up to ~200 ms (measured ~145 ms for one key). Usable
  and fine for tests, but soft for fast typing.
- Bare Esc is detected when a read returns no new bytes while a partial escape sequence
  is pending, so after ~100 ms rather than ~50 ms.
- glibc does not make EOF sticky here (verified: reads keep returning data after an
  empty read), so the loop works.

Fix if needed: a ~10-line `ideil_term_read` C shim that calls `read(2)` once (add a
PURITY.md row), or poll(2) with a 50 ms timeout.
