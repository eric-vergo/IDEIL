# WP6-F1: an idle timeout for the resident blueprint session

**Context.** S5's resident build session (`lake exe vbp build --resident`, `Ideil/Project/Build.lean`)
keeps the generator and the chapters' environments in memory: about 6.5 GB physical footprint on
Rokicki (`vmmap`, `docs/status/WP6-S5.md`). It ended only when IDEiL quit or built another
workspace, so a user who built once and went on editing Lean kept 6.5 GB for the whole day.

**Decision.** A watchdog task per session (started with it) ends the session when no request and no
`prepare` hint reached it for `IDEIL_BLUEPRINT_RESIDENT_IDLE` minutes (default **20**; `off`: never),
and no build is running. It checks every 10 s and stops only its own session (sessions are numbered),
so a newer session is never touched. The next build starts a new session (`resident (new session)` in
the trace): the first chapter edit then costs the session start (8.3 s on Rokicki with an unprepared
chapter, `docs/decisions/WP6-S5-incremental.md`) instead of 2.2–2.4 s.

Rejected: "no blueprint tab open for N minutes" (the brief's example). A prose edit rebuilds the site in
the background whether or not its tab is open (the reload happens when the tab is shown), so tab
presence is a weaker signal than use; and the IO layer (`Build.lean`) does not see the tabs (it would
need a new bridge call each frame). Time since the last use is simple, local and covers the case that
matters (the session sitting unused).

**Found on the way.** The session's stdin was closed twice (by `stopResident` and again by the
process waiter). When a new session started right after (`startResidentBuild` stops the old one and
spawns), the second `close` could hit the new session's pipe, which had reused the descriptor number:
the idle test reproduced it as `uncaught exception: bad file descriptor`. stdin is now closed once
(`closeIn`, a flag per session).

**Tests.** `LeanTests/ResidentBuilds.lean`: with a 600 ms timeout (test hook `residentIdleTest`) the fake
session ends after 1.5 s without a request (the session ref cleared, the process gone), and three
following builds each start a new session (no descriptor error over three cycles; three full runs of
`ideil-gui-test`).
