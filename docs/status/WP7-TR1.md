# WP7-TR1 status: site server hardening (SECURITY S-2, S-3)

Branch `wt-tr1` in `../IDEIL-wt-tr1`, from `ae46c73d`. Model: Opus.

## Note for BP1 (and anyone driving web tabs)

The site server's URLs change shape: `Server.url` is now `http://127.0.0.1:<port>/<token>/`, where
`<token>` is 32 lowercase hex characters, random per server start. Every page of a served site is
below that prefix; a request without it is refused (403), as is a `Host` other than
`127.0.0.1:<port>` / `localhost:<port>`, a foreign `Origin` and `Sec-Fetch-Site: cross-site`.
The UI code needs no change (it treats `Server.url` as the site's base), and Verso's pages
resolve their links against `<base href>`, so they work below the prefix. Probes and scripts that
build a server URL by hand (`http://127.0.0.1:<port>/…`) must take the base from the server
(`Probe site`) instead.

## Steps

- [x] 1. Pure request checks (Host, Origin, Sec-Fetch-Site, token) and `respond` over an `FS` record
- [x] 2. Real-path containment; connection cap 32 and a whole-request deadline (`9845a47e`)
- [x] 3. Tests `LeanTests/ServeHardening.lean` (model + real server); the real-server checks run on
      `ae46c73d` in a throw-away worktree: 6 of 6 fail there (links 200 / 200 200 301, foreign Host
      200 200, Origin / cross-site 200, no token 200 200 404, 33rd connection 200); all pass here
- [x] 4. Docs: SECURITY.md rows, module docstring, architecture chapter, guide, decision file
      `docs/decisions/WP7-TR1-path-token.md`, BUGS rows (`a9dab21f`); URL patterns in
      `scripts/gui-smoke.sh`, scenarios 96–98 and `tests/pty/test_b1.py` take the token
- [x] 5. main merged (main still `ae46c73d`), `accept.sh` → ACCEPT PASS at `294cc23f` (14 checks; first
      run: pty `test_b8` viewer pattern fixed; second: home-guard tripped by FE3's
      `org.ideil.harness.vscode.plist` written at 16:03:39, the re-run's guard window clean)
