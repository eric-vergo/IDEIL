/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The Metal backend's shaders, in the Metal Shading Language, compiled when the backend starts
 * (c/ideil_r_metal_enc.m: newLibraryWithSource:): the machine builds with the Command Line Tools, which have
 * no Metal compiler (`xcrun metal`), so a `.metal` file cannot be compiled when IDEiL is built. The
 * vertex shader maps a pass's units to clip space (x right, y down, from the target's top-left). `draw`
 * is the fragment shader of every primitive: a vertex whose shape z is 1 or less draws its texture times its
 * colour (a grey and alpha texture reads (g, g, g, a) through the texture's swizzle); a larger z is a
 * rounded box: its signed distance d per device pixel, the coverage of d < 0 for a fill, of -thick < d < 0
 * for an outline (inside the box, as CSS borders are), and for a shadow CSS's `box-shadow: 0 0 blur`
 * outside the box (sigma = blur / 2, coverage 1/2 erfc(d / sigma sqrt 2), erf by an approximation).
 * `opaque` copies a texture with alpha 1 (the window's frame into an IOSurface). C: a string constant. */
#ifdef __APPLE__
const char *ideil_m_msl =
  "#include <metal_stdlib>\n"
  "using namespace metal;\n"
  "struct V { float2 p; float2 t; packed_float3 s; uchar4 c; };\n"
  "struct O { float4 pos [[position]]; float2 t; float4 c; float3 s [[flat]]; };\n"
  "vertex O vs(const device V *v [[buffer(0)]], constant float2 &k [[buffer(1)]], uint i [[vertex_id]]) {\n"
  "  V x = v[i]; O o; o.pos = float4(x.p.x * k.x - 1.0, 1.0 - x.p.y * k.y, 0.0, 1.0);\n"
  "  o.t = x.t; o.c = float4(x.c) / 255.0; o.s = float3(x.s); return o; }\n"
  "fragment float4 draw(O in [[stage_in]], texture2d<float> tx [[texture(0)]], sampler sm [[sampler(0)]]) {\n"
  "  if (in.s.z < 1.5) return tx.sample(sm, in.t) * in.c;\n"
  "  float z = in.s.z - 2.0, hi = floor(z / 16384.0), rad = (z - hi * 16384.0) * 0.25, th = (hi - 512.0) * 0.25;\n"
  "  float2 q = abs(in.t) - in.s.xy + rad;\n"
  "  float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad;\n"
  "  float a = clamp(0.5 - d, 0.0, 1.0);\n"
  "  if (th > 0.0) a *= clamp(d + th + 0.5, 0.0, 1.0);\n"
  "  if (th < 0.0) { float x = d / (-th * 0.7071), x2 = x * x;\n"
  "    float e = sign(x) * sqrt(1.0 - exp(-x2 * (1.2732 + 0.147 * x2) / (1.0 + 0.147 * x2)));\n"
  "    a = (0.5 - 0.5 * e) * clamp(d + 0.5, 0.0, 1.0); }\n"
  "  return float4(in.c.rgb, in.c.a * a); }\n"
  "fragment float4 opaque(O in [[stage_in]], texture2d<float> tx [[texture(0)]], sampler sm [[sampler(0)]]) {\n"
  "  return float4(tx.sample(sm, in.t).rgb, 1.0); }\n";
#endif
