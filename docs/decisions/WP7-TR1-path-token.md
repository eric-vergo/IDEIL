# WP7-TR1: the site server's path token, its scope, and what a refusal looks like

## Problem
SECURITY S-2: the in-process site server (`Ideil/Project/Serve.lean`) is reachable by any web page on the machine
once that page's name resolves to `127.0.0.1` (DNS rebinding), and its port is predictable
(`preferredPort`, a hash of the root). The `Host` check stops the rebinding case; PLAN-7 TR1 also asks for "a
per-run random path token" so that knowing the port is not enough to read a site. The token has to reach every
URL IDEiL opens — the web tabs (blueprint, manual), "Open in Browser", the terminal's viewer — without breaking
the sites' own links, and without changing the origin (a page's `localStorage` keeps the blueprint's light / dark
choice and sidebar state across restarts, which is why the port is stable).

## Options for carrying the token

| option | how | for | against |
|---|---|---|---|
| **path prefix** `http://127.0.0.1:<port>/<token>/…` | `Server.url` includes it; `respond` strips it | every consumer already treats `Server.url` as the site's base (`sitePage?`, `nodeUrl`, `BlueprintState.pageOf`, the docs tab's `reuse`), so no UI code changes; works in the system browser and the viewer; same origin, so storage survives | visible in the toolbar's URL; a site with root-absolute links (`href="/x"`) would break |
| query parameter `?t=<token>` | checked on every request | URL path unchanged | relative links and sub-resources do not carry the query: every image, script and stylesheet request would lack it |
| cookie set on the first request | `Set-Cookie` after a tokened first URL | URLs clean after the first load | a second mechanism (cookie state in WebKit's store, shared with other loopback sites on the same host), and the first URL still needs the token; the system browser keeps the cookie |
| custom request header | the web view adds it | invisible | the system browser and the viewer cannot add it; sub-resource loads from WebKit do not carry it without Objective-C (none may be added this round) |

**Chosen: the path prefix.** Checked against the built sites: the manual (`manual/_out/html-multi`) and a real
blueprint (`/tmp/noper5/_out/site/html-multi`) have no root-absolute `href` / `src` / `action` and no root-absolute
`url(…)` in their stylesheets; their scripts fetch relative names (`xref.json`, `-verso-docs.json`), and the
search resolves its `/`-addresses against `<base href>` (`resolveAgainstBase` in `-verso-search/search-box.js`),
so both work below the prefix.

## Scope of a token
- **Per server** (chosen): `listen` draws 16 bytes from `IO.getRandomBytes` for each server, so the manual and a
  blueprint served at once have different tokens, and a URL of one does not open the other. A server is started
  once per site and kept (`start` reuses it), so a tab's URL stays valid as long as its server runs.
- Per process: one token shared by every site. Simpler, but a leaked URL of one site opens all of them.
- No session file stores web tab URLs, so nothing goes stale across restarts.

## Refusals
Every refusal of "who may ask" (wrong or missing `Host`, foreign `Origin`, `Sec-Fetch-Site: cross-site`, no or
wrong token) and a real path outside the root is **403**; a full server is **503** (closed at once); a request
head that does not arrive within the deadline gets no answer. 403 rather than 404 for a missing token: the
server is loopback-only and gives no information away either way, and 403 is what a test or a person reading
the trace expects for "not allowed".

## Left to the owner
How the toolbar shows the URL: today it shows the whole URL, token included (unchanged by this package). Hiding
the token in the toolbar's text is a product-visible choice, reported in the hand-back as a question.

## References
- `docs/research/round7/SECURITY.md` S-2, S-3; `docs/PLAN-7.md` TR1.
