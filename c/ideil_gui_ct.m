/* IDEiL GUI UI glyphs through CoreText (round 5 V4, docs/decisions/WP5-V4-text.md), linked only
 * into ideil-gui. Under 100 lines; see docs/PURITY.md. VS Code's UI text is Chromium's: the system
 * font (`-apple-system`: SF Pro, its optical size for the point size: SF Pro Text at 13) laid out
 * with the font's tracking and rasterised by CoreText with font smoothing (the stem darkening macOS
 * applies). stb_truetype reads only SFNS.ttf's default instance, without hinting or smoothing, so
 * the same text came out thinner and wider. Here one glyph at a time: the system font at `pt`
 * points and `weight` (400 regular, 600 semibold, 700 bold), or the font CoreText's cascade picks
 * for a character it lacks, drawn black on white with smoothing in an RGB bitmap at `k` device
 * pixels per point; the coverage mask is 255 - green (Skia's way of keeping CoreText's smoothing
 * for text on any background). The advance is a one-character line's width (with the size's
 * tracking). Thread-safe (CoreText); called from the main thread. */
#import <Cocoa/Cocoa.h>
#import <CoreText/CoreText.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
typedef struct { float adv, asc, desc; int w, h, ox, oy; unsigned char *mask; } IdeilCtGlyph;
static char g_file[3][1024];
/* Font `fid`'s file (a .ttc: its first face): 1 the editor font, 2 the Codicons; 0 is the system font. */
void ideil_ct_set_font(int fid, const char *path) { if (fid > 0 && fid < 3) snprintf(g_file[fid], 1024, "%s", path ? path : ""); }
static NSFont *base(float pt, int weight, int fid) {
  NSFontWeight w = weight >= 650 ? NSFontWeightBold : weight >= 500 ? NSFontWeightSemibold : NSFontWeightRegular;
  if (fid == 0) return [NSFont systemFontOfSize:pt weight:w];
  CTFontRef f = NULL;
  const char *p = g_file[fid < 3 ? fid : 1];
  CFArrayRef ds = p[0] ? CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)[NSURL fileURLWithPath:@(p)]) : NULL;
  if (ds && CFArrayGetCount(ds) > 0) f = CTFontCreateWithFontDescriptor(CFArrayGetValueAtIndex(ds, 0), pt, NULL);
  if (ds) CFRelease(ds);
  if (!f && fid == 1) f = CTFontCreateWithName(CFSTR("Menlo-Regular"), pt, NULL);
  if (!f) return nil;
  if (f && weight >= 600) { CTFontRef b = CTFontCreateCopyWithSymbolicTraits(f, pt, NULL, kCTFontBoldTrait, kCTFontBoldTrait); if (b) { CFRelease(f); f = b; } }
  return (__bridge_transfer NSFont *)f;
}
/* 1 and the glyph, or 0 (no font has it). `mask` (w x h bytes, malloc'd, may be NULL for a blank
 * glyph) belongs to the caller. ox / oy: the bitmap's left edge from the pen and its top edge above
 * the baseline, in device pixels; adv, asc, desc in points (asc / desc: the base font's). */
int ideil_ct_glyph(int cp, float pt, float k, int weight, int fid, IdeilCtGlyph *g) {
  @autoreleasepool {
    memset(g, 0, sizeof *g);
    NSFont *nf = base(pt, weight, fid); if (!nf) return 0;
    CTFontRef f = (__bridge CTFontRef)nf;
    g->asc = CTFontGetAscent(f); g->desc = CTFontGetDescent(f);
    UniChar u[2]; CFIndex n = 1;
    if (cp > 0xFFFF) { u[0] = 0xD800 + ((cp - 0x10000) >> 10); u[1] = 0xDC00 + ((cp - 0x10000) & 0x3FF); n = 2; }
    else u[0] = (UniChar)cp;
    CFStringRef str = CFStringCreateWithCharacters(NULL, u, n);
    CTFontRef use = CTFontCreateForString(f, str, CFRangeMake(0, n));
    CGGlyph gl[2] = {0, 0};
    int ok = use && CTFontGetGlyphsForCharacters(use, u, gl, n) && gl[0] != 0;
    if (ok) {
      NSDictionary *at = @{(id)kCTFontAttributeName: (__bridge id)use};
      NSAttributedString *as = [[NSAttributedString alloc] initWithString:(__bridge NSString *)str attributes:at];
      CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)as);
      g->adv = (float)CTLineGetTypographicBounds(line, NULL, NULL, NULL);
      CFRelease(line);
      CGRect bb = CTFontGetBoundingRectsForGlyphs(use, kCTFontOrientationHorizontal, gl, NULL, 1);
      if (bb.size.width > 0 && bb.size.height > 0) {
        int x0 = (int)floor(bb.origin.x * k) - 2, y0 = (int)floor(bb.origin.y * k) - 2;
        int x1 = (int)ceil((bb.origin.x + bb.size.width) * k) + 2, y1 = (int)ceil((bb.origin.y + bb.size.height) * k) + 2;
        int w = x1 - x0, h = y1 - y0;
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, w * 4, cs, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
        CGColorSpaceRelease(cs);
        if (c) {
          CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, CGRectMake(0, 0, w, h));
          CGContextSetAllowsFontSmoothing(c, true); CGContextSetShouldSmoothFonts(c, true);
          CGContextSetAllowsAntialiasing(c, true); CGContextSetShouldAntialias(c, true);
          CGContextSetRGBFillColor(c, 0, 0, 0, 1);
          CGContextTranslateCTM(c, -x0, -y0); CGContextScaleCTM(c, k, k);
          CGPoint p = CGPointZero; CTFontDrawGlyphs(use, gl, &p, 1, c);
          const unsigned char *px = CGBitmapContextGetData(c);
          g->mask = malloc((size_t)w * h);
          if (g->mask) /* the bitmap's first row is its top */
            for (int i = 0; i < w * h; i++) g->mask[i] = (unsigned char)(255 - px[i * 4 + 1]);
          g->w = w; g->h = h; g->ox = x0; g->oy = y1;
          CGContextRelease(c);
        }
      }
    }
    if (use) CFRelease(use);
    CFRelease(str);
    return ok;
  }
}
/* The line box of font `fid` at `pt` (ascent + descent, points) and its ascent. */
void ideil_ct_metrics(float pt, int weight, int fid, float *box, float *asc) {
  @autoreleasepool {
    CTFontRef f = (__bridge CTFontRef)base(pt, weight, fid);
    *asc = f ? CTFontGetAscent(f) : pt; *box = f ? CTFontGetAscent(f) + CTFontGetDescent(f) : pt * 1.2f;
  }
}
