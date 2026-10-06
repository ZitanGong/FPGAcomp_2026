"""Envelope-only comparison; not a perceptual or end-to-end audio score."""
import json
from pathlib import Path
import numpy as np

ROOT=Path(__file__).resolve().parents[1]
fit=json.loads((ROOT/'docs/piano-register-fit.json').read_text(encoding='utf-8'))
fs=fit['sample_rate']
old=[int(s,16) for s in (ROOT/'piano_multiregister_before_20261006/piano_modes.hex').read_text().splitlines()[:12]]
def curves(words,times,attack):
    result=[]
    for w in words:
        fast=(w&0xffffff)/256; slow=((w>>24)&0xffffff)/256
        rf=(w>>48)&0xffff; rs=(w>>64)&0xffff
        curve=fast*np.exp(times*fs*np.log1p(-rf/(1<<24)))+slow*np.exp(times*fs*np.log1p(-rs/(1<<24)))
        if attack: curve*=np.minimum(times*fs*((w>>136)&0xffff)/65535,1)
        result.append(curve)
    return np.array(result).T
results=[]
for anchor,slot in zip(fit['sources'][1:],[4,11,18]):
    times=np.array(anchor['measurement_times_s'])
    target=np.array([p['measured_amplitudes'] for p in anchor['partials']]).T
    weights=np.where(times<=.1,.7,1.)[:,None]
    baseline=np.column_stack([curves(old,times,False),np.zeros((len(times),4))])
    words=[int(s,16) for s in (ROOT/f'rom/piano_{slot:02d}.hex').read_text().splitlines()]
    current=curves(words,times,True)
    def error(model):
        a=model*weights; b=target*weights
        gain=np.sum(a*b)/np.sum(a*a)
        return float(np.linalg.norm((model*gain-target)*weights)/np.linalg.norm(target*weights))
    r=dict(source=anchor['source'],old_relative_envelope_error=error(baseline),new_relative_envelope_error=error(current))
    results.append(r); print(r)
out=ROOT/'sim_out/piano_reference'; out.mkdir(parents=True,exist_ok=True)
(out/'envelope_comparison.json').write_text(json.dumps(results,indent=2),encoding='utf-8')
