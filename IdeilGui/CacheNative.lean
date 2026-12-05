/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# The native calls of the texture caches

The C functions that the texture caches of the window (`IdeilGui.Caches`) call: the texture
commands carried out on the main thread, the glyphs and text metrics from CoreText, the window's
scale, and the pictures decoded (`c/ideil_gui_imgmem.c`, `c/ideil_gui_raster.c`,
`c/ideil_gui_image.c`). They are in their own module because the proofs check holds the module of
the caches' reference to Lean code only: nothing there has compiled code of its own
(`ProofsCheck.guarded`).

## Main definitions

* `rlTexRun`: the texture commands carried out.
* `rlGlyphRaster`, `rlTextMetrics`, `rlMonoMetrics`, `rlDpi`: glyphs, metrics and the scale.
* `rlImageDecode`, `rlImageLoad`: pictures decoded from bytes or from a file.
-/

namespace IdeilGui.CacheNative

/-- Carries out the texture commands `cmds` (`IdeilGui.TexCmd.Cmds`) on the main thread. The
result is the ids of the textures that `new` could not make. -/
@[extern "ideil_gui_tex_run"] opaque rlTexRun (cmds : @& ByteArray) : IO (Array UInt32)

/-- The glyphs of the requests `req` (`CacheState.rasterReq`) rasterized by CoreText on the main
thread, in the form that `CacheState.State.glyphs` reads (`c/ideil_gui_raster.c`). -/
@[extern "ideil_gui_glyph_raster"] opaque rlGlyphRaster (req : @& ByteArray) : IO ByteArray

/-- For each (em in points, weight) of `req` (two 32-bit words), the line box and the ascent of the
UI text in points, as the bits of two 32-bit floats. Main thread. -/
@[extern "ideil_gui_text_metrics"] opaque rlTextMetrics (req : @& ByteArray) : IO ByteArray

/-- The editor font's em in canvas pixels, then its line box and ascent there (the bits of 32-bit
floats). Main thread. -/
@[extern "ideil_gui_mono_metrics"] opaque rlMonoMetrics : IO (Array UInt32)

/-- The window's device pixels per point (`ideil_gui_dpi`), as the bits of a 32-bit float. Main
thread. -/
@[extern "ideil_gui_dpi_bits"] opaque rlDpi : IO UInt32

/-- `bytes` decoded as the format of extension `ext`: the width and height (32-bit words), then the
RGBA pixels, rows from the top. The result is empty when they do not decode. Any thread. -/
@[extern "ideil_gui_image_decode"]
opaque rlImageDecode (ext : @& String) (bytes : @& ByteArray) : IO ByteArray

/-- The picture at `path` decoded, as `rlImageDecode` gives it. The file is read only when it is a
regular file of at most 64 MiB, opened without a wait (`c/ideil_gui_image.c`). Any thread. -/
@[extern "ideil_gui_image_load"] opaque rlImageLoad (path : @& String) : IO ByteArray

end IdeilGui.CacheNative
