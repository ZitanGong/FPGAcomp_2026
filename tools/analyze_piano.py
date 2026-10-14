"""Measure isolated notes; retain model parameters, never audio in FPGA ROM."""
import argparse
import json
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import find_peaks
from scipy.optimize import nnls


def analyze(path):
    fs, raw = wavfile.read(path)
    x = raw.astype(float)
    if raw.dtype.kind in "iu":
        x /= np.iinfo(raw.dtype).max
    if x.ndim == 2:
        x = x.mean(axis=1)
    x -= np.mean(x[:min(len(x), fs // 10)])
    hop = max(1, fs // 1000)
    rms = np.sqrt(np.mean(x[:len(x)//hop*hop].reshape(-1, hop)**2, axis=1))
    active = rms > max(np.max(rms)*0.015, 1e-5)
    starts = np.flatnonzero(active & ~np.r_[False, active[:-1]])
    onsets = [int(s) for s in starts
              if s == starts[0] or not np.any(active[max(0,s-100):s])]
    start = onsets[0]*hop
    end = (onsets[1]*hop if len(onsets)>1 else len(x))
    note = x[start:end]
    nfft = 262144
    seg = note[int(.15*fs):int(1.15*fs)]
    spec = np.abs(np.fft.rfft(seg*np.hanning(len(seg)), nfft))
    freq = np.fft.rfftfreq(nfft, 1/fs)
    peaks, _ = find_peaks(spec, distance=max(1, int(20*nfft/fs)))
    peaks = peaks[(freq[peaks]>70)&(freq[peaks]<12000)]
    strong = peaks[spec[peaks] > spec.max()*.12]
    print("Strong peaks:", [(round(freq[k],2),round(float(spec[k]/spec.max()),3)) for k in strong[:30]])
    f0 = float(freq[strong[0]])
    # Refine the fundamental, then fit stiffness from reliably strong low modes.
    k = strong[0]
    y = np.log(spec[k-1:k+2]+1e-20)
    offset = .5*(y[0]-y[2])/(y[0]-2*y[1]+y[2])
    f0 = float((k+offset)*fs/nfft)
    stiffness=[]
    for h in range(2,9):
        near=peaks[np.abs(freq[peaks]-h*f0)<f0*.15]
        if len(near):
            k=near[np.argmax(spec[near])]
            stiffness.append(((freq[k]/(h*f0))**2-1)/(h*h-1))
    B=max(0.,float(np.median(stiffness)))
    times = np.arange(.04, min(2.6,len(note)/fs-.13), .05)
    measured = []
    for h in range(1,13):
        expected=h*f0*np.sqrt((1+B*h*h)/(1+B))
        near = peaks[np.abs(freq[peaks]-expected)<f0*.10]
        if not len(near):
            continue
        k = near[np.argmax(spec[near])]
        # Parabolic interpolation of a zero-padded spectrum.
        y = np.log(spec[k-1:k+2]+1e-20)
        offset = .5*(y[0]-y[2])/(y[0]-2*y[1]+y[2])
        f = float((k+offset)*fs/nfft)
        amps=[]
        for t in times:
            a = int((t-.03)*fs); b = int((t+.03)*fs)
            chunk=note[a:b]; window=np.hanning(len(chunk))
            z=np.exp(-2j*np.pi*f*np.arange(a,b)/fs)
            amps.append(float(2*abs(np.sum(chunk*window*z))/window.sum()))
        amps=np.array(amps)
        a=int(.02*fs); b=int(.08*fs)
        w=np.hanning(b-a)
        initial_phase=float(np.angle(np.sum(note[a:b]*w*np.exp(-2j*np.pi*f*np.arange(a,b)/fs)))+np.pi/2)
        best=None
        for tau_fast in (.03,.05,.08,.12,.18,.25,.4,.6):
            for tau_slow in (.35,.5,.75,1.,1.5,2.,3.,4.,6.):
                if tau_slow<=tau_fast: continue
                basis=np.column_stack((np.exp(-times/tau_fast),np.exp(-times/tau_slow)))
                coef,error=nnls(basis,amps)
                if best is None or error<best[0]: best=(float(error),coef,tau_fast,tau_slow)
        measured.append(dict(harmonic=h,frequency_hz=f,ratio=f/f0,
            initial_phase_radians=initial_phase,
            fast_amplitude=float(best[1][0]),slow_amplitude=float(best[1][1]),
            fast_tau_s=best[2],slow_tau_s=best[3],
            fit_relative_error=best[0]/max(float(np.linalg.norm(amps)),1e-12)))
    # Infer a release model from the short note relative to held-note modal decay.
    release_fit=None
    release_finite=None
    if len(onsets)>1:
        short=x[onsets[1]*hop:]
        st=np.arange(.04,min(.5,len(short)/fs-.04),.01)
        sa=[]
        for t in st:
            a=int((t-.015)*fs); b=int((t+.015)*fs)
            w=np.hanning(b-a)
            sa.append(2*abs(np.sum(short[a:b]*w*np.exp(-2j*np.pi*f0*np.arange(a,b)/fs)))/w.sum())
        sa=np.array(sa)
        p=measured[0]
        held=p['fast_amplitude']*np.exp(-st/p['fast_tau_s'])+p['slow_amplitude']*np.exp(-st/p['slow_tau_s'])
        for off in np.arange(.01,.201,.005):
            for tau in np.arange(.015,.201,.005):
                candidate=held*np.exp(-np.maximum(st-off,0)/tau)
                scale=np.dot(candidate,sa)/np.dot(candidate,candidate)
                err=np.linalg.norm(candidate*scale-sa)
                if release_fit is None or err<release_fit['error']:
                    release_fit=dict(inferred_keyup_s=float(off),additional_tau_s=float(tau),
                        amplitude_scale=float(scale),error=float(err))
        for off in np.arange(0,.151,.01):
            for duration in np.arange(.25,.701,.01):
                for power in (1.,1.5,2.,3.):
                    candidate=held*np.maximum(1-np.maximum(st-off,0)/duration,0)**power
                    scale=np.dot(candidate,sa)/max(np.dot(candidate,candidate),1e-12)
                    err=np.linalg.norm(candidate*scale-sa)
                    if release_finite is None or err<release_finite['error']:
                        release_finite=dict(inferred_keyup_s=float(off),duration_s=float(duration),
                            power=power,amplitude_scale=float(scale),error=float(err))
    result=dict(source=path.name,sample_rate=fs,duration_s=len(x)/fs,
        onsets_s=[s*hop/fs for s in onsets],fundamental_hz=f0,
        midi_note=69+12*np.log2(f0/440),stiffness_B=B,partials=measured,
        short_release_fit=release_fit,
        short_release_finite_fit=release_finite,
        limitations="One pitch/velocity; release time is not directly labelled. Stereo/room beating is not identified as string detuning.")
    return result


if __name__ == "__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("wav",type=Path)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    result=analyze(args.wav)
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(result,indent=2,ensure_ascii=False),encoding="utf-8")
    print(json.dumps(result,indent=2,ensure_ascii=False))
