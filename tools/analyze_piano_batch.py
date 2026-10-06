"""Offline diagnostics only. Does not modify HDL or synthesis parameters."""
import json
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy.signal import find_peaks
from scipy.optimize import nnls
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'sim_out' / 'piano_batch'
OUT.mkdir(parents=True, exist_ok=True)

def analyze(path, labelled_midi):
    fs, raw = wavfile.read(path)
    stereo = raw.astype(np.float64)
    if raw.dtype.kind in 'iu':
        stereo /= 2 ** (8 * raw.dtype.itemsize - 1)
    x = stereo.mean(axis=1) if stereo.ndim == 2 else stereo.copy()
    x -= np.mean(x[:fs//10])
    hop = fs//1000
    rms = np.sqrt(np.mean(x[:len(x)//hop*hop].reshape(-1, hop)**2, axis=1))
    active = rms > max(rms.max()*.015, 1e-5)
    starts = np.flatnonzero(active & ~np.r_[False, active[:-1]])
    onsets = [int(s) for s in starts if not np.any(active[max(0,s-120):s])]
    events = []
    for i,s in enumerate(onsets):
        stop = onsets[i+1] if i+1<len(onsets) else len(rms)
        indices = np.flatnonzero(active[s:stop])
        events.append(dict(onset_s=s/1000, active_duration_s=(indices[-1]+1)/1000))
    longest = int(np.argmax([e['active_duration_s'] for e in events]))
    start = onsets[longest]*hop
    stop = onsets[longest+1]*hop if longest+1<len(onsets) else len(x)
    note=x[start:stop]
    seg=note[int(.1*fs):min(int(1.1*fs),len(note))]
    nfft=524288
    spectrum=np.abs(np.fft.rfft(seg*np.hanning(len(seg)),nfft))
    freq=np.fft.rfftfreq(nfft,1/fs)
    peaks,_=find_peaks(spectrum,distance=int(12*nfft/fs))
    peaks=peaks[(freq[peaks]>20)&(freq[peaks]<16000)]
    strong=peaks[spectrum[peaks]>spectrum.max()*.08]
    f0=float(freq[strong[0]])
    def refine(k):
        z=np.log(spectrum[k-1:k+2]+1e-25)
        delta=.5*(z[0]-z[2])/(z[0]-2*z[1]+z[2])
        return float((k+delta)*fs/nfft)
    nominal=440*2**((labelled_midi-69)/12)
    near=peaks[np.abs(freq[peaks]-nominal)<nominal*.04]
    if not len(near): raise ValueError(f'No peak near user-labelled pitch: {path.name}')
    f0=refine(near[np.argmax(spectrum[near])])
    bs=[]
    for h in range(2,9):
        near=peaks[np.abs(freq[peaks]-h*f0)<f0*.18]
        if len(near):
            k=near[np.argmax(spectrum[near])]
            if spectrum[k]>spectrum.max()*.015:
                bs.append(((refine(k)/(h*f0))**2-1)/(h*h-1))
    B=max(0,float(np.median(bs)))
    # Exclude the obvious terminal cutoff: it is not held-note natural decay.
    times=np.arange(.04,min(2.5,events[longest]['active_duration_s']-.3),.05)
    modes=[]
    for h in range(1,33):
        predicted=h*f0*np.sqrt((1+B*h*h)/(1+B))
        near=peaks[np.abs(freq[peaks]-predicted)<f0*.18]
        if not len(near): continue
        k=near[np.argmax(spectrum[near])]
        f=refine(k)
        amps=[]
        for t in times:
            a=int((t-.03)*fs); b=int((t+.03)*fs)
            w=np.hanning(b-a)
            amps.append(float(2*abs(np.sum(note[a:b]*w*np.exp(-2j*np.pi*f*np.arange(a,b)/fs)))/w.sum()))
        amps=np.array(amps)
        best=None
        for tf in (.015,.03,.05,.08,.12,.18,.25,.4,.6):
            for ts in (.35,.5,.75,1,1.5,2,3,4,6,8):
                if ts<=tf: continue
                basis=np.column_stack((np.exp(-times/tf),np.exp(-times/ts)))
                coef,err=nnls(basis,amps)
                if best is None or err<best[0]: best=(err,coef,tf,ts)
        modes.append(dict(harmonic=h,frequency_hz=f,ratio=f/f0,
            amplitudes=amps.tolist(),fast_amplitude=float(best[1][0]),slow_amplitude=float(best[1][1]),
            fast_tau_s=best[2],slow_tau_s=best[3],relative_fit_error=float(best[0]/max(np.linalg.norm(amps),1e-12))))
    midi=69+12*np.log2(f0/440)
    rounded=int(round(midi))
    names=['C','C#','D','D#','E','F','F#','G','G#','A','A#','B']
    # Spectral energy ratios are windowed FFT measurements, not perceptual scores.
    energy=[]
    for a,b in [(0,.04),(.04,.15),(.15,.5),(.5,1.5)]:
        y=note[int(a*fs):int(b*fs)]
        if len(y)<8: continue
        p=np.abs(np.fft.rfft(y*np.hanning(len(y)),65536))**2
        ff=np.fft.rfftfreq(65536,1/fs)
        energy.append(dict(window_s=[a,b],rms=float(np.sqrt(np.mean(y*y))),
            energy_above_3500_fraction=float(p[ff>3500].sum()/max(p.sum(),1e-20))))
    result=dict(file=path.name,sample_rate=fs,duration_s=len(x)/fs,peak=float(np.abs(stereo).max()),
        samples_at_or_over_full_scale=int(np.count_nonzero(np.abs(stereo)>=1)),
        stereo_correlation=float(np.corrcoef(stereo.T)[0,1]) if stereo.ndim==2 else None,
        events=events,analyzed_event_index=longest,fundamental_hz=f0,midi_note=float(midi),labelled_midi_note=labelled_midi,
        strong_spectral_peaks=[dict(frequency_hz=refine(int(k)),relative_amplitude=float(spectrum[k]/spectrum.max())) for k in strong[:40]],
        note_name=names[rounded%12]+str(rounded//12-1),cents_from_equal_temperament=float((midi-rounded)*100),
        stiffness_B_search_estimate=B,measurement_times_s=times.tolist(),partials=modes,window_energy=energy,
        limitations='User-labelled octave anchors select f0. Web piano effects and key-up unknown. Off-series low-frequency peaks require separate analysis. B and weak high partials are provisional.')
    fig,axes=plt.subplots(3,1,figsize=(10,9),constrained_layout=True)
    axes[0].plot(np.arange(len(rms))/1000,20*np.log10(rms+1e-9)); axes[0].set(ylabel='RMS dBFS',title=f'{path.name}: {result["note_name"]}, {f0:.3f} Hz')
    axes[1].plot(freq,20*np.log10(spectrum/spectrum.max()+1e-9)); axes[1].set(xlim=(0,min(12000,32*f0)),ylim=(-80,3),xlabel='Hz',ylabel='Relative dB')
    for m in modes[:12]: axes[2].plot(times,20*np.log10(np.array(m['amplitudes'])+1e-9),label=str(m['harmonic']))
    axes[2].set(xlabel='Seconds after onset',ylabel='Partial amplitude dBFS'); axes[2].legend(ncol=6,title='Partial',fontsize=8)
    fig.savefig(OUT/(path.stem+'_analysis.png'),dpi=140); plt.close(fig)
    return result

results=[]
for name,label in [('C-1.wav',36),('C.wav',48),('C1.wav',60),('C2.wav',72)]:
    r=analyze(ROOT.parent/name,label); results.append(r)
    (OUT/(Path(name).stem+'.json')).write_text(json.dumps(r,ensure_ascii=False,indent=2),encoding='utf-8')
    print(json.dumps({k:r[k] for k in ['file','duration_s','peak','stereo_correlation','events','note_name','fundamental_hz','cents_from_equal_temperament','window_energy']},ensure_ascii=False))
(OUT/'summary.json').write_text(json.dumps(results,ensure_ascii=False,indent=2),encoding='utf-8')
