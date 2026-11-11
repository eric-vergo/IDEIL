/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo */
/* Declarations shared by the Objective-C files of ideil-gui (c/ideil_gui_*.m). They cannot include
 * c/ideil_gui.h: raylib.h's names (Rectangle, Color, CloseWindow, ...) clash with AppKit's. Declarations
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
void *GetWindowHandle(void);              /* raylib: the editor's NSWindow */
/* The editor's (raylib / GLFW) window as an NSWindow; main thread only. */
#define IDEIL_NSWINDOW() ((__bridge NSWindow *)GetWindowHandle())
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
