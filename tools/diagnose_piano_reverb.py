"""Offline attribution of piano transient noise; not a board measurement."""
import json
import math
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from render_piano_model import render, FS
from check_reverb import Room
from check_reverb import trunc, sat
from collections import deque

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'sim_out/piano-reverb-diagnosis'

def db(x):
    return float(20 * np.log10(max(np.sqrt(np.mean(np.asarray(x, dtype=float)**2)), 1e-12)))

class PrecisionRoom:
    def __init__(self, floating=False):
        self.buf=[deque([0]*n,maxlen=n) for n in (1559,1619,1747,1861,257,389)]
        self.lp=[0]*4
        self.floating=floating
    def step(self, x):
        q=[b[0] for b in self.buf]
        shift=(lambda x,n:x/(1<<n)) if self.floating else trunc
        self.lp=[shift(q[i]+self.lp[i],1) for i in range(4)]
        write=[sat((x*4)+shift(15*p,4),22) for p in self.lp]
        a=shift(sum(q[:4]),2)
        for j in (4,5):
            w=sat(a+shift(q[j],1),22)
            a=sat(q[j]-shift(w,1),22)
            write.append(w)
        for b,v in zip(self.buf,write):b.append(v)
        return sat(x+shift(a*24576,17),16)

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    # C4 reference slot 11, full strike, mixer volume 7, GAIN=3 SHIFT=6.
    # This is a numerical preview; RTL capture is validated separately.
    captures = {}
    for transient in (True, False):
        voice = render(261.625565, .12, 2.0, transient=transient).astype(np.int64)
        voice = (voice * 18022 + 16384) >> 15
        dry = (voice * 72 + 256 - (voice < 0)) >> 9
        room = Room(fraction=0)
        for _ in range(600): room.step(0, 1, 24576, 3, 1)
        y = np.array([room.step(int(x), 1, 24576, 3, 1) for x in dry], dtype=np.int16)
        captures[transient] = (dry, y)
        wavfile.write(OUT / ('piano_full.wav' if transient else 'piano_no_hammer.wav'), round(FS), y)
    dry0, wet0 = captures[False]
    dry1, wet1 = captures[True]
    difference = wet1.astype(np.int64) - wet0.astype(np.int64)
    fine, ideal = PrecisionRoom(), PrecisionRoom(True)
    fine_y=np.array([fine.step(int(x)) for x in dry1],dtype=np.int16)
    ideal_y=np.array([ideal.step(int(x)) for x in dry1])
    wavfile.write(OUT/'piano_precision_preview.wav',round(FS),fine_y)
    ranges = {}
    for start, stop in ((0, .05), (.1, .3), (.4, .8), (.8, 1.2)):
        sl = slice(round(start*FS), round(stop*FS))
        ranges[f'{start}-{stop}s'] = dict(total_rms_dbfs=db(wet1[sl])-db([32768]),
            transient_difference_dbfs=db(difference[sl])-db([32768]),
            transient_relative_db=db(difference[sl])-db(wet1[sl]),
            old_arithmetic_error_dbfs=db(wet1[sl]-ideal_y[sl])-db([32768]),
            precise_arithmetic_error_dbfs=db(fine_y[sl]-ideal_y[sl])-db([32768]))
    words = [int(x,16) for x in (ROOT/'rom/piano_11.hex').read_text().split()]
    rate = (words[0] >> 184) & 65535
    result = dict(kind='numerical preview, not hardware proof', sample_rate=FS,
        noise_envelope_time_constant_ms=-1000/FS/math.log(1-rate/(1<<24)),
        clipped_samples=int(np.count_nonzero((wet1==32767)|(wet1==-32768))), ranges=ranges)
    (OUT/'result.json').write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2), flush=True)

if __name__ == '__main__': main()
