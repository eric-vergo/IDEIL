# WP7-FX-BP: the site server's content policy, and the fixes to generated sites

Status: accepted (round 7, package FX-BP), from the task brief (the review RV-BP's findings on
IDEiL's side). Evidence: `docs/status/WP7-FX-BP.md`.

## 1. A content policy on every served page

Every response of `Ideil.Project.Serve` carries a `Content-Security-Policy` (`Serve.contentPolicy`,
added in `Serve.head`, so no answer leaves without it). It is defence in depth for every site IDEiL
serves: the manual, the bundled books, Verso blueprint sites and sites generated from code.

```
default-src 'self'; script-src 'self' 'wasm-unsafe-eval' <hashes>; script-src-attr 'none';
style-src 'self' 'unsafe-inline'; object-src 'none'; base-uri 'self'; form-action 'none';
frame-src 'none'; frame-ancestors 'none'
```

`<hashes>` are the `'sha256-…'` sources of the inline script elements of the page being answered
(`Serve.inlineScriptHashes`, computed by the server from the bytes it sends; none for any other
file).

### How it was measured

In IDEiL's own web view (a hidden instance, `Open URL in Web View`), against a scratch server outside
the repository that sent each candidate policy, and then through IDEiL's server itself:

- a probe page that tries an inline handler attribute, a `javascript:` link, an image and a script
  from another origin, plug-in content, a frame, a base address elsewhere and a form post, and
  records what ran and the `securitypolicyviolation` events;
- the real sites: the Rokicki and Noperthedron Verso blueprint sites, a site generated from the
  Rokicki project's code, the manual and the Lean Language Reference, each page loaded with a
  violation recorder in front of it, its function checked (the dependency graph laid out, node
  views, hovers, formulas typeset, the search pages' results);
- every site flow (section 4 of the status file).

### The choices

1. **Hashes, not `'unsafe-inline'`, for inline script elements.** Verso's pages carry inline
   script elements (5 to 11 distinct ones per page). With `script-src 'self' 'unsafe-inline'`
   and `script-src-attr 'none'`, the probe page's `javascript:` link ran in IDEiL's web view: a
   script address is checked as an inline script element, not as an attribute (WebKit follows the
   specification there). Hashing the page's own inline scripts keeps every one of them running and
   blocks every script address and every inline script added later. Nonces would need the pages
   rewritten as they are served; hashes leave the bytes as they are. The server hashes only script
   elements a browser would run inline (no `src`; no type, a JavaScript type, `module` or
   `importmap`), each once, over its text with its line ends as the parser leaves them; at most 11
   per page on the measured sites, so the header stays under a kilobyte. The digest is
   `Ideil.Rt.sha256Bytes` (CommonCrypto).
2. **`script-src-attr 'none'`.** No inline event-handler attribute runs. Measured consequence:
   Verso's theme puts one inline handler on every page, the backdrop behind the contents panel in
   narrow windows (`document.getElementById('toggle-toc-click')?.click()`; 26, 17, 363 and 235 pages
   on the four Verso sites). A click on that backdrop no longer closes the panel; the panel's own
   toggle still does. Listed for the owner below (`'unsafe-hashes'` with that one handler's hash
   would keep it).
3. **Script addresses are blocked.** Measured consequence: the Language Reference's "Live" links
   are `javascript:openLiveLink(…)` addresses (407 on 235 pages); in IDEiL's web view they do
   nothing. The Open in Scratchpad link IDEiL adds beside each example still works.
4. **`'wasm-unsafe-eval'`.** Without it the dependency graph of a Verso blueprint site stays empty
   (0 nodes drawn against 58); with it the graph lays itself out. No worker from a `blob:` address
   was needed (with `worker-src` left at `'self'` the graph drew all 58 nodes), so none is allowed.
5. **`style-src 'self' 'unsafe-inline'`.** Every site sets styles inline (style attributes and
   elements on every page, typeset formulas among them). A style loads nothing from elsewhere:
   `default-src 'self'` covers images and fonts.
6. **`base-uri 'self'`, not `'none'`.** Every Verso page sets `<base href="./…/">` to the site's
   root (27, 18, 364 and 236 pages); `'none'` would break every relative link. `'self'` keeps the
   base inside the site.
7. **No `data:` sources.** No page loaded an image or a font from a `data:` address.
8. **`frame-src 'none'`, `frame-ancestors 'none'`, `object-src 'none'`, `form-action 'none'`.**
   No measured site has a frame, plug-in content or a form.
9. **One policy for every site.** The sites differ only in what they use of it; a per-site policy
   would buy nothing measurable.

The proofs about the server (`proofs/IdeilProofs/Project/Serve.lean`: reads inside the served
roots, nothing read for a refused request) hold unchanged; the policy adds no read.

## 2. A generated site's headline and its Comparator challenge

The Project Stats page's headline compares the compiled challenge with its solution, and shows the
statement from the challenge's current source. `CodeSite.generate` now builds the challenge module
with the project's own Lake (`lake build <module>`: the module `comparator.json` names, else
`Comparator.Challenge`, when its source exists; only in a trusted folder) before the extraction
and the generator, so the module keys recorded already include the rebuilt challenge. When the
build fails or cannot run, the generator runs with `--no-comparator`, and IDEiL replaces the
page's headline band with "Not compared: the challenge module could not be built. (<module>:
<why>)" (`CodeSite.notComparedHtml`); the build message says so too.

Alternatives: building the challenge inside the fork's `vbp code-site` (as `vbp build` does) was
out of this package (no fork work), and the bundled generator runs on IDEiL's runtime, where
loading another toolchain's workspace may not work. Relying on Lake deleting the `.olean` of a
failed build was rejected: a failure before the module compiles (a broken import) keeps the old
one. With `--no-comparator` alone the page says "Not compared" with a wrong reason (the solution
not imported), hence the rewrite; a fork flag that takes the reason would make it unnecessary
(noted for the overseer).

## 3. One project root, and what the freshness record covers

`AutoBlueprint.projectRoot` (the rule `AutoBlueprint.run` used: the enclosing Lake workspace's root
for a path package, else the folder) is the one place the project of a folder is decided;
`CodeSite.folder?` / `folderIn`, `existing?`, `check` (and with it the keys and the stats inputs)
and `generate` use it. The reducer keeps the open folder as its answer key.

The record (`site.json`, format `ideil-code-site-2`; an older format counts as no record, so the
site is generated again) also holds each file the informal statements were read from with its
size and modification time (the Verso blueprint's manifest, HTML cache and front page, looked for
whether present or not, so a blueprint built later is seen; the leanblueprint TeX files read), and
the generator's identity (its program and library paths with their stamps). Stamps, not content
hashes: the check runs after every Lake build while the site is shown, and the manifest and HTML
cache reach 64 MB.

## Defaults taken, pending the owner's review

1. The backdrop behind Verso's contents panel no longer closes it on a click (inline handlers are
   blocked everywhere); the alternative is `script-src-attr 'unsafe-hashes' '<hash of that
   handler>'`, which would let exactly that handler text run.
2. The Language Reference's "Live" links do nothing in IDEiL's web view (script addresses are
   blocked); Open in Scratchpad remains.
3. `frame-ancestors 'none'` and `frame-src 'none'` (no site uses frames).
