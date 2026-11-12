# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Throwaway (round-7 research B): write Metrics.lean, a slice of KaTeX 0.19.1's fontMetricsData.js
# (MIT, Khan Academy) for the TeX spike: Main-Regular and Math-Italic, the code points it uses.
# Usage: python3 -I gen_metrics.py <fontMetricsData.js> > Metrics.lean
import json, re, sys
src = open(sys.argv[1]).read()
body = src[src.index('{'):src.rindex('}') + 1]
data = json.loads(re.sub(r',(\s*[}\]])', r'\1', body))
cps = list(range(32, 127)) + list(range(0x3b1, 0x3ca)) + [0x2212, 0x22c5, 0x393, 0x394]
print('/-\nReleased under Apache 2.0 license as described in the file LICENSE.\nAuthors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)\n-/\n')
print('/-!\n# KaTeX metrics slice\n\nGenerated from KaTeX 0.19.1 (MIT): `[depth, height, italic, skew, width]` in em.\n-/\n')
print('namespace TexSpike')
for font, name in [('Main-Regular', 'mainRegular'), ('Math-Italic', 'mathItalic')]:
    rows = []
    for c in cps:
        m = data[font].get(str(c))
        if m: rows.append('(%d, #[%s])' % (c, ', '.join(repr(float(x)) for x in m)))
    print('def %s : Array (Nat × Array Float) := #[\n  %s]' % (name, ',\n  '.join(rows)))
print('end TexSpike')
