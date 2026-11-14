# WP7-FX16a: the small Trust and web items after QA-TR1

The QA pass QA-TR1 left small defects in the web tabs, the trust dialog, the quit question and the site
server; the review RV-TR1 left one test missing (B7). The records are `docs/qa/BUGS.md` QA10-QATR1-*,
RV-TR1-B7, QA10-DOC501, QA10-DOC502.

## A pressed `mailto:` link

WebKit reports a `mailto:` link, with or without a target, as the page's own navigation of the main frame
(`nav`), which the Lean side refused as a load in the tab.

| option | for | against |
|---|---|---|
| **Lean only** (chosen): the `nav` arm shows the tab's page again and sends the address to the same press gate and verdict as a link to another site (`State.webAskOutside`) | no Objective-C changes (the round's rule: existing Objective-C may only lose lines or change a constant) | the page loads again after the press, as it did for the refusal |
| the delegate pushes `open` and cancels for a main-frame `mailto:` (one condition in `c/ideil_gui_webview5.m`) | the page is not loaded again | changes a line of Objective-C beyond a constant |

A `fail` of that navigation (WebKit cannot show a `mailto:` address) changes nothing, so the message
"Opening mailto:… in the browser" stays.

## The Scratchpad's input at a quit

The quit question names "the Scratchpad's input" after the unsaved tabs when recovery copies are on but
cannot be written now (`State.scratchUnkept`: `recoveryOn`, not `backupsOn`, the input not empty and not a
page's code). It also asks when no tab is unsaved. When copies are written but the Scratchpad's copy is not
current at the quit, the dialog for tabs without a copy (`uncopied`) names it the same way.

## Defaults taken, pending the owner's review

1. **A page script's `mailto:` navigation without a press opens nothing and says nothing** (before: the
   refusal message "The page tried to load a mailto: address…"), as a script's link to another site.
2. **A pressed `mailto:` link loads the tab's page again** before the address goes to the system (the
   Objective-C alternative above would keep the page as it is).
3. **With copies switched off by choice, the Scratchpad's input is still not asked about at a quit** (it
   was never kept in that mode); only the case "copies on but not writable" asks.
4. **Save All in a quit question that names only the Scratchpad's input saves nothing and stays**; Discard
   quits. The input cannot be saved to a file from the question.
5. **A message line over the engine's line cap ends the busy mark** (`Supervised.readerLoop`): the status
   it may have carried is lost with it; a worker still checking sends its next status anyway.
6. **A request head's size counts its blank line**: a head of exactly 64 KiB including `CR LF CR LF` is read,
   one byte more is 431, whether its end arrived or not.

## References

- `/tmp/ideil-qa/PASS-QA-TR1.md` (the pass and its fix notes); `docs/decisions/WP7-FX-TR1-page-trust.md`
  ("Addresses a page asks for"); `docs/decisions/WP7-FX-TR2a-unsaved-work.md` (default 4).
