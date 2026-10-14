"""Fit user-labelled reference pitches. No PCM is emitted to hardware ROMs."""
import json
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy.signal import find_peaks
from scipy.optimize import nnls

ROOT=Path(__file__).resolve().parents[1]
FS=52500000/1024
SOURCES=[('C-1.wav',36),('C.wav',48),('C1.wav',60),('C2.wav',72)]

def fit(name,midi):
    fs,raw=wavfile.read(ROOT.parent/name)
    x=raw.mean(axis=1).astype(float); x-=np.mean(x[:fs//10])
    hop=fs//1000
    rms=np.sqrt(np.mean(x[:len(x)//hop*hop].reshape(-1,hop)**2,axis=1))
    active=rms>rms.max()*.015
    starts=np.flatnonzero(active & ~np.r_[False,active[:-1]])
    onsets=[int(s) for s in starts if not np.any(active[max(0,s-120):s])]
    start=onsets[1]*hop  # All four user files contain short, then held note.
    note=x[start:]
    nfft=524288
    y=note[int(.1*fs):int(1.1*fs)]
    spec=abs(np.fft.rfft(y*np.hanning(len(y)),nfft)); freqs=np.fft.rfftfreq(nfft,1/fs)
    peaks,_=find_peaks(spec,distance=int(10*nfft/fs))
    def peak(expected,radius):
        near=peaks[abs(freqs[peaks]-expected)<radius]
        if not len(near): return expected,0
        k=near[np.argmax(spec[near])]
        z=np.log(spec[k-1:k+2]+1e-25)
        d=.5*(z[0]-z[2])/(z[0]-2*z[1]+z[2])
        return float((k+d)*fs/nfft),float(spec[k]/spec.max())
    nominal=440*2**((midi-69)/12)
    f0,_=peak(nominal,nominal*.04)
    bs=[]
    for h in range(2,9):
        f,power=peak(h*f0,f0*.2)
        if power>.02: bs.append(((f/(h*f0))**2-1)/(h*h-1))
    B=max(0,float(np.median(bs)))
    modes=[]
    for h in range(1,17):
        target=h*f0*np.sqrt((1+B*h*h)/(1+B))
        f,strength=peak(target,f0*.18)
        modes.append(dict(harmonic=h,frequency_hz=f,ratio=f/f0,spectral_strength=strength))
    # Joint weighted sinusoid projection separates adjacent tracked partials.
    # 40 ms windows limit onset resolution; don't claim hammer identification.
    times=np.r_[np.arange(.005,.101,.005),np.arange(.15,2.501,.05)]
    amps=[]; phases=[]
    for t in times:
        a=max(0,int((t-.02)*fs)); b=int((t+.02)*fs)
        tt=np.arange(a,b)/fs; window=np.hanning(b-a)
        columns=[]
        for p in modes:
            angle=2*np.pi*p['frequency_hz']*tt
            columns.extend([np.sin(angle),np.cos(angle)])
        design=np.array(columns).T
        coef=np.linalg.lstsq(design*np.sqrt(window[:,None]),note[a:b]*np.sqrt(window),rcond=None)[0]
        amps.append(np.hypot(coef[0::2],coef[1::2]))
        phases.append(np.arctan2(coef[1::2],coef[0::2]))
    amps=np.array(amps); phases=np.array(phases)
    for j,p in enumerate(modes):
        measured=amps[:,j]
        best=None
        # Balance the dense onset windows against sustained windows.
        weights=np.where(times<=.1,.7,1.)
        for attack in (.001,.003,.006,.01,.02,.03,.05,.08):
            ramp=np.minimum(times/attack,1.)
            for tf in (.025,.05,.08,.12,.2,.35,.6):
                for ts in (.4,.7,1.,1.5,2.5,4.,6.):
                    if ts<=tf: continue
                    basis=ramp[:,None]*np.column_stack([np.exp(-times/tf),np.exp(-times/ts)])
                    coef,error=nnls(basis*weights[:,None],measured*weights)
                    # Prevent extrapolated coefficients from creating unmeasured spikes.
                    if coef.sum()>max(measured.max()*2.5,1e-7): continue
                    if best is None or error<best[0]: best=(error,coef,attack,tf,ts)
        assert best is not None
        if measured.max()<amps.max()*.001: best=(best[0],np.zeros(2),best[2],best[3],best[4])
        p.update(fast_amplitude=float(best[1][0]),slow_amplitude=float(best[1][1]),
            attack_s=best[2],fast_tau_s=best[3],slow_tau_s=best[4],
            initial_phase_radians=float(phases[4,j]),
            relative_fit_error=float(best[0]/max(np.linalg.norm(measured*weights),1e-12)),
            measured_amplitudes=measured.tolist())
    print(name, 'label',midi,'f0',round(f0,4),'B',round(B,7),
          'median envelope error',round(float(np.median([p['relative_fit_error'] for p in modes])),3))
    return dict(source=name,midi_note=midi,fundamental_hz=f0,stiffness_B=B,
        onsets_s=[s/1000 for s in onsets],measurement_times_s=times.tolist(),partials=modes)

if __name__=='__main__':
    result=dict(sample_rate=FS,sources=[fit(*s) for s in SOURCES],
        limitations='Web piano, unknown processing/velocity/key-up. 40ms analysis windows limit attack precision. Off-series low-frequency components excluded, not automatically detuned strings. Release remains inferred.')
    (ROOT/'docs/piano-register-fit.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
