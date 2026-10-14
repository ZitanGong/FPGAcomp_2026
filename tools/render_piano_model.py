"""Bit-quantized modal preview and reference diagnostics; not a hardware test."""
from pathlib import Path
import json
import numpy as np
from scipy.io import wavfile
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

ROOT=Path(__file__).resolve().parents[1]
FS=52500000/1024


def render(frequency,hold,duration,slot=11,noise_seed=None,transient=True,legacy=False):
    directory=ROOT/'piano_hybrid_before_20261006' if legacy else ROOT/'rom'
    words=[int(s,16) for s in (directory/f'piano_{slot:02d}.hex').read_text().splitlines()]
    fraction_bits=8 if legacy else 12
    cutoff=1<<(fraction_bits-3)
    ef=np.array([(w&0xffffff)<<(fraction_bits-8) for w in words],dtype=np.int64)
    es=np.array([((w>>24)&0xffffff)<<(fraction_bits-8) for w in words],dtype=np.int64)
    rf=np.array([(w>>48)&0xffff for w in words],dtype=np.int64)
    rs=np.array([(w>>64)&0xffff for w in words],dtype=np.int64)
    ratio=np.array([(w>>80)&0xffffff for w in words],dtype=np.int64)
    phase=np.array([(w>>104)&0xffffffff for w in words],dtype=np.int64)
    ai=np.array([(w>>136)&0xffff for w in words],dtype=np.int64)
    attack_modes=ai.copy()
    rr=np.array([(w>>152)&0xffff for w in words],dtype=np.int64)
    noise_env=((words[0]>>168)&0xffff)*256 if transient else 0
    noise_rate=(words[0]>>184)&0xffff
    delays=[293,261,232,207,391,348,310,146,130,116,103,195,174,155,73,65,58,51,97,87,77]
    lfsr=(0xace1^delays[slot]) if noise_seed is None else noise_seed
    noise_previous=0; noise_lowpass=0
    fcw=round(frequency/FS*(1<<32))
    step=(fcw*ratio)>>16
    sine=np.round(32767*np.sin(np.arange(1024)*2*np.pi/1024)).astype(np.int64)
    result=np.zeros(round(duration*FS),dtype=np.int16)
    release=0xffff0000
    release_step=0xffff0000//31232
    for n in range(len(result)):
        frame_noise=max(-32768,min(32767,noise_lowpass))
        if n:
            value=lfsr if lfsr<32768 else lfsr-65536
            noise_lowpass+=((value-noise_previous-noise_lowpass)>>1)
            noise_previous=value
            bit=((lfsr>>15)^(lfsr>>13)^(lfsr>>12)^(lfsr>>10))&1
            lfsr=((lfsr<<1)|bit)&65535
        if n<round(hold*FS): gain=min(65535,(n+1)*1285)
        else:
            release=max(0,release-release_step)
            if n-round(hold*FS)>=31231: release=0
            gain=release>>16
        level=(((ef+es)>>fraction_bits)*attack_modes)>>16
        sample=int(np.sum((sine[phase>>22]*level)>>15))
        sample+=(frame_noise*(noise_env>>8))>>16
        result[n]=np.clip((sample*gain)>>16,-32768,32767)
        phase=(phase+step)&0xffffffff
        extra=rr if n>=round(hold*FS) else 0
        df=np.maximum(1,(ef*(rf+extra))>>24)
        ds=np.maximum(1,(es*(rs+extra))>>24)
        ef=np.where((gain==0)|(ef<cutoff)|(df>=ef),0,ef-df)
        es=np.where((gain==0)|(es<cutoff)|(ds>=es),0,es-ds)
        dn=max(1,(noise_env*noise_rate)>>24)
        noise_env=0 if gain==0 or noise_env<32 or dn>=noise_env else noise_env-dn
        attack_modes=np.minimum(65535,attack_modes+ai)
    assert np.all(result[round((hold+.62)*FS):]==0), 'release must end at exact silence'
    return result


if __name__=='__main__':
    out=ROOT/'sim_out/piano_reference'
    out.mkdir(parents=True,exist_ok=True)
    fit=json.loads((ROOT/'docs/piano-register-fit.json').read_text(encoding='utf-8'))['sources'][2]
    long=render(261.625565,2.3,3.5)
    short=render(261.625565,.01,1.0)
    wavfile.write(out/'piano_model_preview.wav',round(FS),np.concatenate((long,np.zeros(round(FS/3),dtype=np.int16),short)))
    preview=[]
    for slot,f in [(4,130.812783),(11,261.625565),(18,523.251131)]:
        preview.extend([render(f,2.,2.8,slot),np.zeros(round(FS*.25),dtype=np.int16),render(f,.03,1.,slot),np.zeros(round(FS*.4),dtype=np.int16)])
    wavfile.write(out/'piano_hybrid_preview.wav',round(FS),np.concatenate(preview))
    ab=[]
    for slot,f in [(4,130.812783),(11,261.625565),(18,523.251131)]:
        for legacy in (True,False):
            ab.extend([render(f,1.,1.8,slot,legacy=legacy),np.zeros(round(FS*.3),dtype=np.int16)])
    wavfile.write(out/'piano_hybrid_ab.wav',round(FS),np.concatenate(ab))
    # Test keyboard extremes and sum ceiling under independently evolving phases.
    for f in (130.8128,1046.5023):
        render(f,.03,.7)
    fs,ref=wavfile.read(ROOT.parent/fit['source'])
    ref=ref.mean(axis=1).astype(float)
    def rms(x,fs):
        n=round(fs/100); x=x[:len(x)//n*n].reshape(-1,n)
        return np.arange(len(x))*.01,np.sqrt(np.mean(x*x,axis=1))
    fig,ax=plt.subplots(2,1,figsize=(10,6))
    t,r=rms(ref,fs); ax[0].plot(t,20*np.log10(r/max(r)+1e-8),label='reference (two notes)')
    ax[0].set(xlabel='Time (s)',ylabel='Relative RMS (dB)',ylim=(-70,3)); ax[0].legend(); ax[0].grid()
    for label,x in [('model: held 2.3 s',long),('model: held 10 ms',short)]:
        t,r=rms(x.astype(float),FS); ax[1].plot(t,20*np.log10(r/max(r)+1e-8),label=label)
    ax[1].set(xlabel='Time after trigger (s)',ylabel='Relative RMS (dB)',ylim=(-70,3)); ax[1].legend(); ax[1].grid()
    fig.tight_layout(); fig.savefig(out/'reference_envelopes.png',dpi=160)
    print('PASS numerical model: C3/C4/C6, bounded output, exact release silence; preview saved')
