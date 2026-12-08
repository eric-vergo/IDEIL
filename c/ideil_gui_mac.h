/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic) */
/* Declarations shared by the Objective-C files of ideil-gui (c/ideil_gui_*.m), the ones with AppKit and
 * WebKit types; the C files' are in c/ideil_gui.h, and a file that draws includes c/ideil_r.h. Declarations
 * only; each function is documented where it is defined. All AppKit and WebKit objects here belong to
 * the main thread; `ideil_gui_on_main` is how any other thread gets there. Objective-C because the
 * declarations use AppKit and WebKit types. */
#ifndef IDEIL_GUI_MAC_H
#define IDEIL_GUI_MAC_H
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c: run b on the main thread, wait for it */
void ideil_gui_wake(void);                /* c/ideil_gui_idle.m: end a running idle wait (any thread) */
void *ideil_gui_nswindow(void);           /* the editor window: c/ideil_gui_nwin.m */
void ideil_native_mark_commit(void);      /* c/ideil_native_mark.m: marked text committed as typed */
/* The editor's window as an NSWindow; main thread only. */
#define IDEIL_NSWINDOW() ((__bridge NSWindow *)ideil_gui_nswindow())
/* Whether `v` is the editor window's content view (the native view of c/ideil_native.h), known by its
 * class, so also while the window is being made. */
static inline BOOL ideil_gui_editor_view(NSView *v) { return [NSStringFromClass(v.class) isEqualToString:@"IdeilView"]; }
/* Web tabs, c/ideil_gui_webview.m: the event queue Lean drains (`kind \t id \t arg`, any thread), a
 * view's tab id, the view of a tab, the editor window, a new view for a tab, its first load, forgetting it. */
void ideil_webview_push(NSString *kind, long i, NSString *arg);
long ideil_webview_id(WKWebView *v);
WKWebView *ideil_webview_get(long i);
NSWindow *ideil_webview_main(void);
WKWebView *ideil_webview_make(long i, NSString *u);
void ideil_webview_load(WKWebView *v, NSString *u);
void ideil_webview_forget(long i);
/* c/ideil_gui_webview3.m: a tab's host view (made on first use), dropping it, page key handling. */
NSView *ideil_webview_host(long i);
void ideil_webview_host_drop(long i);
BOOL ideil_webview_focused(void);
BOOL ideil_webview_edit(NSString *key, NSEventModifierFlags m);
BOOL ideil_webview_key(NSMenuItem *it);
/* c/ideil_gui_webfind.m: the in-page find bar. */
BOOL ideil_webview_find(void);
void ideil_webview_find_on(WKWebView *w);
/* c/ideil_gui_webview4.m: the data store, a failed load, raising the editor window, focus after an overlay. */
WKWebsiteDataStore *ideil_webview_store(void);
void ideil_webview_failed(WKWebView *v, long i, NSError *e);
void ideil_webview_raise_main(void);
void ideil_webview_refocus(void);
/* c/ideil_gui_webview5.m: the shared navigation delegate and a tab's home origin. */
id ideil_webview_delegate(void);
void ideil_webview_set_home(WKWebView *v, NSURL *u);
#endif
#endif
