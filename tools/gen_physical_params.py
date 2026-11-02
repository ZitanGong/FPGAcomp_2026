"""Losslessly split the existing 82-bit table without changing its read latency."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
BITS=list(range(6))+list(range(22,26))+list(range(27,39))+list(range(40,78))
words=[int(s,16) for s in (ROOT/'rom/expression_physical.hex').read_text().split()]
assert len(words)==64 and all(w>>78==0 and ((w>>39)&1)==0 and ((w>>26)&1)==0 for w in words)
core=[sum(((w>>b)&1)<<i for i,b in enumerate(BITS)) for w in words]
gain=[(w>>6)&65535 for w in words]
for original,c,g in zip(words,core,gain):
    assert original==sum(((c>>i)&1)<<b for i,b in enumerate(BITS))+(g<<6)
(ROOT/'rom/expression_physical_core.hex').write_text(''.join(f'{w:015x}\n' for w in core))
(ROOT/'rom/expression_physical_gain.hex').write_text(''.join(f'{w:04x}\n' for w in gain))
print('64 original parameter words reconstructed exactly')
