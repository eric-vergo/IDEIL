#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Check a built manual in WebKit and Chromium: its width on a phone, and its search box.

  PYTHON scripts/site-browser-check.py [--engines webkit,chromium] [SITE]

SITE is the folder of the site (default: manual/_out/html-multi); a local server on a free port of
127.0.0.1 serves it. PYTHON is a Python with the package `playwright` and its WebKit and Chromium
(`python3 -m venv DIR`, `DIR/bin/pip install playwright`, `DIR/bin/playwright install webkit
chromium`). Neither the build nor the gate of IDEiL needs that package, so this is a step of a
release (docs/MAC-APP.md) and not a stage of the gate. In each engine:

  - every page in a window of 390 x 844 points is no wider than the window (a table or a code block
    can scroll inside its own box). A page that is wider is listed with the elements that widen it;
  - on the first page, at 390 and at 1280 points, the search box is there, takes the keys, and shows
    results for a word of the manual.

It exits with 0 when every check passes, with 1 when one fails, and with 2 when it cannot run (no
package `playwright`, no browser, no site): it never passes for a check that it did not do.
Python, not Lean: the interface of the browsers is the package `playwright`.
"""
import argparse
import functools
import http.server
import os
import sys
import threading

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PHONE = {"width": 390, "height": 844}
DESKTOP = {"width": 1280, "height": 900}
QUERY = "buffer"
# The excess width of the page, and the first texts and pictures past the right edge of the window
# that no box around them cuts off or scrolls.
WIDTH = """() => {
  const over = document.documentElement.scrollWidth - innerWidth;
  if (over <= 0) return [0, []];
  const boxed = e => {
    for (; e && e !== document.body; e = e.parentElement)
      if (getComputedStyle(e).overflowX !== 'visible' && getComputedStyle(e).display !== 'inline')
        return true;
    return false;
  };
  const past = r => r.width > 0 && r.right > innerWidth + 1;
  const out = [], walk = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  while (walk.nextNode() && out.length < 3) {
    const t = walk.currentNode, r = document.createRange();
    r.selectNodeContents(t);
    if ([...r.getClientRects()].some(past) && !boxed(t.parentElement))
      out.push(t.parentElement.tagName.toLowerCase() + ' ' + JSON.stringify(t.data.trim().slice(0, 70)));
  }
  for (const e of document.querySelectorAll('img, svg, table, pre'))
    if (out.length < 3 && past(e.getBoundingClientRect()) && !boxed(e.parentElement))
      out.push(e.tagName.toLowerCase());
  return [over, out];
}"""


class Quiet(http.server.SimpleHTTPRequestHandler):
    """A file server that writes no log."""

    def log_message(self, *args):
        """Write nothing: the check prints its own lines only."""


class Server(http.server.ThreadingHTTPServer):
    """The local server; a browser that leaves a page drops its open requests, which is no error."""

    def handle_error(self, request, client_address):
        """Report every error but a dropped connection."""
        if not isinstance(sys.exc_info()[1], ConnectionError):
            super().handle_error(request, client_address)


def pages_of(site):
    """The paths of the site's pages below site, sorted."""
    out = []
    for folder, _, files in os.walk(site):
        out += [os.path.relpath(os.path.join(folder, f), site) for f in files if f.endswith(".html")]
    return sorted(out)


def widths(page, base, paths):
    """The problems of the pages paths at the phone's width."""
    bad = []
    page.set_viewport_size(PHONE)
    for p in paths:
        page.goto(base + p, wait_until="load")
        over, who = page.evaluate(WIDTH)
        if over:  # a picture or a font that is still arriving can widen a page for a moment
            page.wait_for_timeout(500)
            over, who = page.evaluate(WIDTH)
        if over:
            bad.append(f"{p}: {over} points wider than the window: {'; '.join(who) or 'no element found'}")
    return bad


def search(page, base, size):
    """The problems of the search box of the first page in a window of the given size."""
    from playwright.sync_api import Error
    at = f"the search box at {size['width']} points"
    page.set_viewport_size(size)
    page.goto(base + "index.html", wait_until="load")
    box = page.locator("header [contenteditable=true]")
    try:
        box.first.wait_for(state="visible", timeout=15000)
    except Error:
        return [f"{at}: not on the page"]
    try:
        box.first.click(timeout=5000)
        page.keyboard.type(QUERY)
        if box.first.inner_text().strip() != QUERY:
            return [f"{at}: does not take the keys (it holds {box.first.inner_text()!r})"]
        page.locator("header [role=option]").first.wait_for(state="visible", timeout=15000)
    except Error as e:
        return [f"{at}: no results for {QUERY!r} ({str(e).splitlines()[0]})"]
    return []


def main():
    """Run the checks; the exit status."""
    ap = argparse.ArgumentParser(description="Check a built manual in WebKit and Chromium.")
    ap.add_argument("site", nargs="?", default=os.path.join(ROOT, "manual", "_out", "html-multi"))
    ap.add_argument("--engines", default="webkit,chromium")
    args = ap.parse_args()
    try:
        from playwright.sync_api import Error, sync_playwright
    except ImportError:
        print("site-browser-check: NOT RUN (this Python has no package playwright)", file=sys.stderr)
        return 2
    paths = pages_of(args.site)
    if "index.html" not in paths:
        print(f"site-browser-check: NOT RUN (no site at {args.site})", file=sys.stderr)
        return 2
    server = Server(("127.0.0.1", 0), functools.partial(Quiet, directory=args.site))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    base, fails = f"http://127.0.0.1:{server.server_port}/", 0
    with sync_playwright() as p:
        for name in args.engines.split(","):
            try:
                browser = getattr(p, name).launch()
            except (AttributeError, Error) as e:
                print(f"site-browser-check: NOT RUN ({name}: {str(e).splitlines()[0]})", file=sys.stderr)
                return 2
            page = browser.new_page()
            bad = widths(page, base, paths)
            print(f"{name} {browser.version}: {len(paths)} pages at {PHONE['width']} points, {len(bad)} too wide")
            found = search(page, base, PHONE) + search(page, base, DESKTOP)
            print(f"{name}: the search box: {'FAIL' if found else 'ok'}")
            for line in bad + found:
                print(f"   FAIL {name}: {line}")
            fails += len(bad + found)
            browser.close()
    server.shutdown()
    print(f"site-browser-check: {'FAIL (' + str(fails) + ')' if fails else 'PASS'}")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
