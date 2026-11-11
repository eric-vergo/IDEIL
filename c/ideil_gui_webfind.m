/* IDEiL web tabs: find in page (round 5 B7), ideil-gui only. Objective-C, ARC, under 100 lines;
 * docs/PURITY.md. WKWebView on macOS has no find bar of its own (`performTextFinderAction:` reaches no
 * responder: B8's Cmd-F did nothing), so Cmd-F with a page focused runs this script in the page: a small
 * bar (input, "n of m") fixed at the top right; typing marks every match (CSS Custom Highlight API: the
 * page's DOM and selection are untouched, the focus stays in the input), Enter / Shift-Enter go to the
 * next / previous match (scrolled to the centre), Esc closes the bar and clears the marks. Hidden text
 * (folded proofs, closed <details>) is skipped. Cmd-F again focuses the bar and selects its text. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
/* Round 5 V7: styled as the editor's find widget (PxFind: VS Code's `.find-widget`): 8 radius, the widget
 * shadow, 34 high, a 24 high input (radius 2, the focus border), the count ("1 of 3", "No results" in the error
 * colour), up / down / close icon buttons (20 square, radius 4, hover background); Dark 2026 / Light 2026
 * colours by the page's colour scheme (the window's appearance follows the theme). */
static NSString *const kFind =
  @"(function(){var d=document,b=d.getElementById('ideil-find');"
  "if(!b){var L=!matchMedia('(prefers-color-scheme: dark)').matches,"
  "P=L?{bg:'#FAFAFD',bd:'#E2E2E5',ib:'#FFFFFF',fg:'#202020',ic:'#606060',fo:'#0069CC',er:'#ad0707',hv:'rgba(0,0,0,.12)',m:'rgba(0,105,204,.10)',c:'rgba(0,105,204,.25)'}"
  ":{bg:'#202122',bd:'#2A2B2C',ib:'#191A1B',fg:'#bfbfbf',ic:'#8C8C8C',fo:'rgba(57,148,188,.7)',er:'#f48771',hv:'rgba(90,93,94,.31)',m:'rgba(39,103,130,.5)',c:'rgba(39,103,130,.56)'};"
  "b=d.createElement('div');b.id='ideil-find';"
  "b.style.cssText='position:fixed;top:4px;right:14px;z-index:2147483647;display:flex;gap:2px;align-items:center;box-sizing:border-box;"
  "height:34px;padding:0 4px 0 8px;border-radius:8px;font:13px -apple-system,system-ui,sans-serif;background:'+P.bg+';color:'+P.fg+';"
  "border:1px solid '+P.bd+';box-shadow:0 0 12px rgba(0,0,0,.14)';"
  "var sv=function(p){return '<button data-a=\"'+p[0]+'\" title=\"'+p[1]+'\" style=\"width:20px;height:20px;padding:2px;border:0;border-radius:4px;"
  "background:none;color:'+P.ic+';display:flex\"><svg width=16 height=16 viewBox=\"0 0 16 16\" fill=\"none\" stroke=\"currentColor\" stroke-width=1.2>"
  "<path d=\"'+p[2]+'\"/></svg></button>'};"
  "b.innerHTML='<input type=\"text\" placeholder=\"Find\" aria-label=\"Find in page\" spellcheck=\"false\" "
  "style=\"width:220px;height:24px;box-sizing:border-box;font:inherit;color:inherit;background:'+P.ib+';border:1px solid '+P.fo+';"
  "border-radius:2px;padding:0 4px;outline:none;caret-color:'+P.fg+'\"><span style=\"min-width:69px;margin:0 6px 0 4px;font-size:12px\"></span>'"
  "+[['p','Previous Match (Shift+Enter)','M8 13V3M3.5 7.5L8 3l4.5 4.5'],['n','Next Match (Enter)','M8 3v10M3.5 8.5L8 13l4.5-4.5'],"
  "['x','Close (Escape)','M4 4l8 8M12 4l-8 8']].map(sv).join('');"
  "var st=d.createElement('style');st.textContent='::highlight(ideil-find){background:'+P.m+'}"
  "::highlight(ideil-find-cur){background:'+P.c+'}#ideil-find button:hover{background:'+P.hv+'!important}';b.appendChild(st);"
  "d.documentElement.appendChild(b);"
  "var q=b.firstChild,n=q.nextSibling,R=[],i=0,H=window.CSS&&CSS.highlights;"
  "var vis=function(x){var p=x.parentElement;if(!p||b.contains(p)||p.closest('script,style'))return false;"
  "return p.checkVisibility?p.checkVisibility():p.offsetParent!==null};"
  "var A=H&&window.Highlight?new Highlight():null,C=A?new Highlight():null;"
  "if(A){H.set('ideil-find',A);H.set('ideil-find-cur',C)}"
  "var show=function(){if(A){A.clear();C.clear();R.forEach(function(r){A.add(r)});if(R[i])C.add(R[i])}"
  "n.textContent=!q.value?'No results':R.length?(i+1)+' of '+R.length:'No results';n.style.color=q.value&&!R.length?P.er:'';"
  "if(R[i]){var e=R[i].startContainer.parentElement;if(e)e.scrollIntoView({block:'center'})}};"
  "var run=function(){R=[];i=0;var t=q.value.toLowerCase();if(t){"
  "var w=d.createTreeWalker(d.body,NodeFilter.SHOW_TEXT),x;while((x=w.nextNode())){if(!vis(x))continue;"
  "var v=x.data.toLowerCase(),k=v.indexOf(t);while(k>=0){var r=d.createRange();r.setStart(x,k);"
  "r.setEnd(x,k+t.length);R.push(r);k=v.indexOf(t,k+t.length)}}}show()};"
  "var go=function(a){if(a==='x'){if(A){A.clear();C.clear();H.delete('ideil-find');H.delete('ideil-find-cur')}b.remove()}"
  "else if(R.length){i=(i+(a==='p'?R.length-1:1))%R.length;show()}};"
  "q.addEventListener('input',run);show();"
  "b.addEventListener('mousedown',function(e){var t=e.target.closest('button');if(t){e.preventDefault();go(t.dataset.a)}});"
  "q.addEventListener('keydown',function(e){if(e.key==='Enter'){e.preventDefault();go(e.shiftKey?'p':'n')}"
  "else if(e.key==='Escape'){e.preventDefault();go('x')}})}"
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
