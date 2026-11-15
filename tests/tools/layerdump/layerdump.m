/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * A test-only probe of IDEiL's windows, linked into no product: tests/tools/layerdump/build.sh builds it
 * into a dylib, and tests/gui/flicker_run.sh (FLICKER_LAYERDUMP=1) starts the instance with
 * DYLD_INSERT_LIBRARIES (the app has no hardened runtime). With IDEIL_LAYERDUMP=<file> it appends to that
 * file the tree of every window's views and layers with what decides how a window resizes: the window's
 * backing, opacity and preservesContentDuringLiveResize; per view its class, frame, autoresizing mask,
 * layer backing, layerContentsPlacement, layerContentsRedrawPolicy, wantsUpdateLayer, the GL surface's
 * best-resolution flag; per layer its class, bounds, contentsGravity, needsDisplayOnBoundsChange, the
 * kind of its contents and its scale; and the current NSOpenGLContext's view, swap interval and surface
 * order and opacity. Dumps: 3 s after the start, at the first size change inside a live resize, and each
 * time <file>.req appears (the request is removed). Reads only; it changes nothing in the app.
 * Objective-C (ARC): AppKit and Core Animation have no C interface. */
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static NSString *g_out;
static int g_live_dumped;

/* emit(fmt, ...): append one formatted line to the dump file. */
static void emit(NSString *fmt, ...) {
  va_list ap; va_start(ap, fmt);
  NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
  va_end(ap);
  NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:g_out];
  if (!h) { [[NSFileManager defaultManager] createFileAtPath:g_out contents:nil attributes:nil];
    h = [NSFileHandle fileHandleForWritingAtPath:g_out]; }
  [h seekToEndOfFile]; [h writeData:[[s stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
  [h closeFile];
}

/* contentsKind(c): what a layer's contents object is (none, CGImage, IOSurface, or its class). */
static NSString *contentsKind(id c) {
  if (!c) return @"none";
  CFTypeID t = CFGetTypeID((__bridge CFTypeRef)c);
  if (t == CGImageGetTypeID()) return @"CGImage";
  return NSStringFromClass([c class]);
}

/* dumpLayer(l, depth): one line for the layer and its sublayers, indented by depth. */
static void dumpLayer(CALayer *l, int depth) {
  NSString *pad = [@"" stringByPaddingToLength:depth * 2 withString:@" " startingAtIndex:0];
  emit(@"%@layer %@ bounds=%@ gravity=%@ needsDisplayOnBoundsChange=%d contents=%@ scale=%.1f opaque=%d async=%d",
    pad, NSStringFromClass([l class]), NSStringFromRect(NSRectFromCGRect(l.bounds)), l.contentsGravity,
    l.needsDisplayOnBoundsChange, contentsKind(l.contents), l.contentsScale, l.opaque, l.drawsAsynchronously);
  for (CALayer *s in l.sublayers) dumpLayer(s, depth + 1);
}

/* dumpView(v, depth): one line for the view (and its layer tree), then its subviews. */
static void dumpView(NSView *v, int depth) {
  NSString *pad = [@"" stringByPaddingToLength:depth * 2 withString:@" " startingAtIndex:0];
  int best = [v respondsToSelector:@selector(wantsBestResolutionOpenGLSurface)] ? (int)v.wantsBestResolutionOpenGLSurface : -1;
  emit(@"%@view %@ frame=%@ autoresizing=0x%lx subviewsResize=%d wantsLayer=%d layer=%@ placement=%ld "
    @"redrawPolicy=%ld wantsUpdateLayer=%d opaque=%d preservesContent=%d inLiveResize=%d bestResGL=%d",
    pad, NSStringFromClass([v class]), NSStringFromRect(v.frame), (unsigned long)v.autoresizingMask,
    v.autoresizesSubviews, v.wantsLayer, v.layer ? NSStringFromClass([v.layer class]) : @"none",
    (long)v.layerContentsPlacement, (long)v.layerContentsRedrawPolicy, v.wantsUpdateLayer, v.isOpaque,
    v.preservesContentDuringLiveResize, v.inLiveResize, best);
  if (v.layer && depth < 3) dumpLayer(v.layer, depth + 1);
  for (NSView *s in v.subviews) dumpView(s, depth + 1);
}

/* dump(why): the whole report for every window, headed by the reason. */
static void dump(NSString *why) {
  emit(@"== layerdump %@ t=%.3f", why, CACurrentMediaTime());
  for (NSWindow *w in NSApp.windows) {
    emit(@"window %@ \"%@\" frame=%@ visible=%d backing=%ld opaque=%d preservesContent=%d inLiveResize=%d "
      @"scale=%.1f style=0x%lx", NSStringFromClass([w class]), w.title, NSStringFromRect(w.frame), w.isVisible,
      (long)w.backingType, w.isOpaque, w.preservesContentDuringLiveResize, w.inLiveResize,
      w.backingScaleFactor, (unsigned long)w.styleMask);
    if (w.contentView.superview) dumpView(w.contentView.superview, 1);
  }
  NSOpenGLContext *c = [NSOpenGLContext currentContext];
  if (c) {
    GLint swap = -1, order = -9, opaque = -1;
    [c getValues:&swap forParameter:NSOpenGLContextParameterSwapInterval];
    [c getValues:&order forParameter:NSOpenGLContextParameterSurfaceOrder];
    [c getValues:&opaque forParameter:NSOpenGLContextParameterSurfaceOpacity];
    emit(@"glcontext view=%@ swapInterval=%d surfaceOrder=%d surfaceOpacity=%d", c.view ? NSStringFromClass([c.view class]) : @"none",
      swap, order, opaque);
  } else emit(@"glcontext none current on the main thread");
}

/* The probe's start (a constructor): read IDEIL_LAYERDUMP, then on the main queue observe size changes
 * and poll for requests. */
__attribute__((constructor)) static void start(void) {
  const char *e = getenv("IDEIL_LAYERDUMP");
  if (!e || !e[0]) return;
  g_out = [NSString stringWithUTF8String:e];
  dispatch_async(dispatch_get_main_queue(), ^{
    [[NSNotificationCenter defaultCenter] addObserverForName:NSWindowDidResizeNotification object:nil queue:nil
      usingBlock:^(NSNotification *n) {
        NSWindow *w = n.object;
        if (w.inLiveResize && !g_live_dumped) { g_live_dumped = 1; dump(@"live-resize"); }
      }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ dump(@"start"); });
    [NSTimer scheduledTimerWithTimeInterval:0.2 repeats:YES block:^(NSTimer *t) {
      NSString *req = [g_out stringByAppendingString:@".req"];
      if ([[NSFileManager defaultManager] fileExistsAtPath:req]) {
        [[NSFileManager defaultManager] removeItemAtPath:req error:nil]; dump(@"request"); }
    }];
  });
}
