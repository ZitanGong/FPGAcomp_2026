"""Empirical damping and conservative broadband onset estimates, not mechanics."""
import json
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy.ndimage import median_filter

ROOT=Path(__file__).resolve().parents[1]
fit=json.loads((ROOT/'docs/piano-register-fit.json').read_text(encoding='utf-8'))
for source in fit['sources']:
    fs,raw=wavfile.read(ROOT.parent/source['source'])
    x=raw.mean(axis=1).astype(float)
    short=x[round(source['onsets_s'][0]*fs):]
    held=x[round(source['onsets_s'][1]*fs):]
    times=np.arange(.04,.451,.01)
    frequencies=np.array([p['frequency_hz'] for p in source['partials']])
    amplitudes=[]
    for t in times:
        a=int((t-.02)*fs); b=int((t+.02)*fs)
        tt=np.arange(a,b)/fs; w=np.hanning(b-a)
        design=np.array([v for f in frequencies for v in (np.sin(2*np.pi*f*tt),np.cos(2*np.pi*f*tt))]).T
        coef=np.linalg.lstsq(design*np.sqrt(w[:,None]),short[a:b]*np.sqrt(w),rcond=None)[0]
        amplitudes.append(np.hypot(coef[0::2],coef[1::2]))
    amplitudes=np.array(amplitudes)
    for j,p in enumerate(source['partials']):
        natural=np.minimum(times/p['attack_s'],1)*(p['fast_amplitude']*np.exp(-times/p['fast_tau_s'])+p['slow_amplitude']*np.exp(-times/p['slow_tau_s']))
        # Retain finite fade as safety termination. Actual key-up was not recorded.
        finite=np.maximum(1-np.maximum(times-.01,0)/.61,.001)
        ratio=amplitudes[:,j]/np.maximum(natural*finite,1e-10)
        valid=(amplitudes[:,j]>amplitudes[:,j].max()*.03)&(natural>1e-6)
        if np.count_nonzero(valid)>=10:
            design=np.column_stack([np.ones(valid.sum()),-(times[valid]-.01)])
            coef=np.linalg.lstsq(design,np.log(np.maximum(ratio[valid],1e-8)),rcond=None)[0]
            rate=float(np.clip(coef[1],0,30))
        else: rate=0.
        p['release_extra_rate_per_s']=rate
    # Median spectral floor suppresses narrow peaks; it is not a perfect separation.
    def floor_rms(signal,t):
        a=max(0,int((t-.01)*fs)); b=int((t+.01)*fs)
        y=signal[a:b]; w=np.hanning(len(y)); nfft=4096
        power=abs(np.fft.rfft(y*w,nfft))**2
        freq=np.fft.rfftfreq(nfft,1/fs)
        floor=median_filter(power,size=31,mode='nearest')
        # Match approximate passband of shift-only highpass/lowpass in hardware.
        omega=2*np.pi*freq/(52500000/1024)
        z=np.exp(-1j*omega)
        hp=1-z
        lp=(1/2)/(1-(1/2)*z)
        band=(freq>=3500)&(freq<=14000)
        return float(np.sqrt(2*np.sum(floor[band]*abs(hp[band]*lp[band])**2)/(nfft*np.sum(w*w))))
    nt=np.arange(.01,.101,.005)
    late=np.mean([floor_rms(held,t)**2 for t in (.2,.25,.3)])
    measured=np.sqrt(np.maximum([floor_rms(held,t)**2-late for t in nt],0))
    best=None
    for tau in (.005,.008,.012,.02,.03,.05,.08):
        basis=np.exp(-nt/tau)
        amplitude=max(0,float(np.dot(basis,measured)/np.dot(basis,basis)))
        err=float(np.linalg.norm(amplitude*basis-measured))
        if best is None or err<best[0]: best=(err,amplitude,tau)
    source['transient']=dict(floor_initial_rms=best[1],tau_s=best[2],
        relative_error=best[0]/max(float(np.linalg.norm(measured)),1e-12),
        estimated_keyup_s=.01,method='20ms Hann spectral median floor minus held floor, conservative broadband estimate')
    print(source['source'],'release extra rates',np.round([p['release_extra_rate_per_s'] for p in source['partials']],2).tolist(),
          'transient floor',round(best[1],6),'tau',best[2])
fit['hybrid_limitations']='Release assumes 10ms short hold; velocity/effects unknown. Spectral median floor is not measured hammer force. No coupling or soundboard transfer identified.'
(ROOT/'docs/piano-hybrid-fit.json').write_text(json.dumps(fit,ensure_ascii=False,indent=2),encoding='utf-8')
