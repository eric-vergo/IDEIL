/* IDEIL web tabs: find in page (round 5 B7), ideil-gui only. Objective-C, ARC, under 100 lines;
 * docs/PURITY.md. WKWebView on macOS has no find bar of its own (`performTextFinderAction:` reaches no
 * responder: B8's Cmd-F did nothing), so Cmd-F with a page focused runs this script in the page: a small
 * bar (input, "n of m") fixed at the top right; typing marks every match (CSS Custom Highlight API: the
 * page's DOM and selection are untouched, the focus stays in the input), Enter / Shift-Enter go to the
 * next / previous match (scrolled to the centre), Esc closes the bar and clears the marks. Hidden text
 * (folded proofs, closed <details>) is skipped. Cmd-F again focuses the bar and selects its text. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
static NSString *const kFind =
  @"(function(){var d=document,b=d.getElementById('ideil-find');"
  "if(!b){b=d.createElement('div');b.id='ideil-find';"
  "b.style.cssText='position:fixed;top:8px;right:20px;z-index:2147483647;display:flex;gap:6px;align-items:center;"
  "padding:4px 6px;border-radius:5px;font:13px -apple-system,system-ui,sans-serif;background:#252526;color:#ccc;"
  "border:1px solid #454545;box-shadow:0 2px 8px rgba(0,0,0,.36)';"
  "b.innerHTML='<input type=\"text\" placeholder=\"Find\" aria-label=\"Find in page\" spellcheck=\"false\" "
  "style=\"width:220px;font:inherit;color:inherit;background:#3c3c3c;border:1px solid #3c3c3c;border-radius:3px;"
  "padding:2px 6px;outline:none\"><span style=\"min-width:76px;opacity:.85\"></span>';"
  "var st=d.createElement('style');st.textContent='::highlight(ideil-find){background:rgba(234,92,0,.33)}"
  "::highlight(ideil-find-cur){background:#f8c94a;color:#000}';b.appendChild(st);"
  "d.documentElement.appendChild(b);"
  "var q=b.firstChild,n=q.nextSibling,R=[],i=0,H=window.CSS&&CSS.highlights;"
  "var vis=function(x){var p=x.parentElement;if(!p||b.contains(p)||p.closest('script,style'))return false;"
  "return p.checkVisibility?p.checkVisibility():p.offsetParent!==null};"
  "var A=H&&window.Highlight?new Highlight():null,C=A?new Highlight():null;"
  "if(A){H.set('ideil-find',A);H.set('ideil-find-cur',C)}"
  "var show=function(){if(A){A.clear();C.clear();R.forEach(function(r){A.add(r)});if(R[i])C.add(R[i])}"
  "n.textContent=!q.value?'':R.length?(i+1)+' of '+R.length:'No results';"
  "if(R[i]){var e=R[i].startContainer.parentElement;if(e)e.scrollIntoView({block:'center'})}};"
  "var run=function(){R=[];i=0;var t=q.value.toLowerCase();if(t){"
  "var w=d.createTreeWalker(d.body,NodeFilter.SHOW_TEXT),x;while((x=w.nextNode())){if(!vis(x))continue;"
  "var v=x.data.toLowerCase(),k=v.indexOf(t);while(k>=0){var r=d.createRange();r.setStart(x,k);"
  "r.setEnd(x,k+t.length);R.push(r);k=v.indexOf(t,k+t.length)}}}show()};"
  "q.addEventListener('input',run);"
  "q.addEventListener('keydown',function(e){if(e.key==='Enter'){e.preventDefault();"
  "if(R.length){i=(i+(e.shiftKey?R.length-1:1))%R.length;show()}}"
  "else if(e.key==='Escape'){e.preventDefault();if(A){A.clear();C.clear();H.delete('ideil-find');H.delete('ideil-find-cur')}"
  "b.remove()}})}"
  "var f=b.firstChild;f.focus();f.select();return 1})()";

/* The WKWebView holding the key window's first responder, if any. */
static WKWebView *focusedPage(void) {
  NSResponder *f = NSApp.keyWindow.firstResponder;
  if (![f isKindOfClass:NSView.class]) return nil;
  for (NSView *v = (NSView *)f; v; v = v.superview) if ([v isKindOfClass:WKWebView.class]) return (WKWebView *)v;
  return nil;
}

/* The find bar in page `w` (also the scripted GUI's `web <id> find`, c/ideil_gui_webtest.m). */
void ideil_webview_find_on(WKWebView *w) {
  [w evaluateJavaScript:kFind completionHandler:^(id r, NSError *e) {
    if (e && getenv("IDEIL_WEB_TRACE")) NSLog(@"ideil web find: %@", e);
  }];
}

/* Cmd-F on a focused page: show (or focus) the find bar. NO when no page has the keys. */
BOOL ideil_webview_find(void) {
  WKWebView *w = focusedPage();
  if (!w) return NO;
  ideil_webview_find_on(w);
  return YES;
}
#endif
