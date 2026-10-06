"""Compare simulator PCM to the integer model, sample by sample."""
import numpy as np
from scipy.io import wavfile
from render_piano_model import ROOT,FS,render

actual=np.loadtxt(ROOT/'sim_out/piano_modal_pcm.txt',dtype=np.int32)
assert len(actual)==31812, 'expected complete testbench output'
expected=render(21949333*FS/(1<<32),512/FS,len(actual)/FS,noise_seed=0xace1).astype(np.int32)
assert np.array_equal(actual,expected), f'PCM mismatch: max {np.max(abs(actual-expected))}'
(ROOT/'sim_out/piano_reference').mkdir(parents=True,exist_ok=True)
wavfile.write(ROOT/'sim_out/piano_reference/piano_rtl_short.wav',round(FS),actual.astype(np.int16))
print(f'PASS bit-exact RTL: {len(actual)} samples, zero mismatches')
