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

- [ ] 1. Pure request checks (Host, Origin, Sec-Fetch-Site, token) and `respond` over an `FS` record
- [ ] 2. Real-path containment; connection cap 32 and a whole-request deadline
- [ ] 3. Tests (pure model + real server: symlinks, Host, Origin, token, flood), run before / after
- [ ] 4. Docs: SECURITY.md rows, module docstring, architecture chapter, decision file, BUGS rows
- [ ] 5. main merged, `accept.sh` → ACCEPT PASS
