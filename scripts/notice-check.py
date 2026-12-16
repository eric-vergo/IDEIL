#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
"""Check the LeAnTeX credit in the manual and the About panel.

    python3 -I scripts/notice-check.py manual|credits FILE

Check list text in the HTML that Verso and the app supply. This checks markup only.
Python, not Lean: the build scripts use the standard HTML parser without a browser.
"""
import argparse
from html.parser import HTMLParser
from pathlib import Path


class Notices(HTMLParser):
    """Read list items and their links, ignoring metadata, scripts and hidden subtrees."""

    def __init__(self):
        """Start outside the list."""
        super().__init__()
        self.items = []
        self.hidden = []
        self.current = None

    def handle_starttag(self, tag, attrs):
        """Collect each item's text and links together, including inline markup."""
        if tag in ("area", "base", "br", "col", "embed", "hr", "img", "input", "link",
                   "meta", "param", "source", "track", "wbr"):
            return
        fields = dict(attrs)
        excluded = ("head", "script", "style", "template", "noscript")
        if self.hidden or tag in excluded or "hidden" in fields:
            self.hidden.append(tag)
        elif tag == "li":
            self.current = ([], set())
            self.items.append(self.current)
        elif tag == "a" and self.current:
            self.current[1].add(fields.get("href"))

    def handle_endtag(self, tag):
        """Resume after an excluded element or finish the item."""
        if self.hidden:
            if self.hidden[-1] == tag:
                self.hidden.pop()
        elif tag == "li":
            self.current = None

    def handle_data(self, data):
        """Keep text nodes only. Attributes and comments cannot supply a credit."""
        if self.current and not self.hidden:
            self.current[0].append(data)

    def credits_leantex(self, manual):
        """Require the name as a word and, in the manual, the license link in the same item."""
        for parts, links in self.items:
            if manual and "licenses/IDEiL-Apache-2.0.txt" not in links:
                continue
            if any(word.strip(".,:;()") == "LeAnTeX" for word in "".join(parts).split()):
                return True
        return False


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kind", choices=["manual", "credits"])
    parser.add_argument("file", type=Path)
    args = parser.parse_args()
    page = Notices()
    page.feed(args.file.read_text(encoding="utf-8"))
    page.close()
    if not page.credits_leantex(args.kind == "manual"):
        raise SystemExit(f"{args.file} omits LeAnTeX from the license credit")
