"""Verify every physical key's parameter ROM and arithmetic against RTL."""
import numpy as np
from render_piano_model import ROOT,FS,render

actual=np.loadtxt(ROOT/'sim_out/piano_registers_pcm.txt',dtype=np.int32)
fcws=[int(s,16) for s in (ROOT/'rom/notes.hex').read_text().splitlines()]
assert actual.shape==(1024,21)
for slot,fcw in enumerate(fcws):
    expected=render(fcw*FS/(1<<32),512/FS,1024/FS,slot).astype(np.int32)
    assert np.array_equal(actual[:,slot],expected), f'key {slot}: mismatch {np.max(abs(actual[:,slot]-expected))}'
print('PASS all 21 parameter ROMs: 21504 samples bit-exact, including key-up')
