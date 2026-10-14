"""Compile measured modal parameters and a mathematical sine ROM, no PCM."""
import json
from math import exp, pi, sin, log, atan2, cos
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]


def main():
    fit=json.loads((ROOT/'docs/piano-hybrid-fit.json').read_text(encoding='utf-8'))
    anchors=fit['sources']; fs=fit['sample_rate']
    for anchor in anchors:
        scale=30000/sum(p['fast_amplitude']+p['slow_amplitude'] for p in anchor['partials'])
        anchor['noise_initial_gain']=min(4096,round(anchor['transient']['floor_initial_rms']*scale*65536/11000))
        for p in anchor['partials']:
            p['fast_amplitude']*=scale; p['slow_amplitude']*=scale
    # Physical scan order; twelve semitones per octave, seven white keys.
    pitches=[53,55,57,59,48,50,52,65,67,69,71,60,62,64,77,79,81,83,72,74,76]
    for slot,midi in enumerate(pitches):
        lo=max([a for a in anchors if a['midi_note']<=midi],key=lambda a:a['midi_note'])
        hi=min([a for a in anchors if a['midi_note']>=midi],key=lambda a:a['midi_note'],default=lo)
        t=0 if lo is hi else (midi-lo['midi_note'])/(hi['midi_note']-lo['midi_note'])
        words=[]
        for a,b in zip(lo['partials'],hi['partials']):
            p={}
            for k in ['fast_amplitude','slow_amplitude','ratio','attack_s','release_extra_rate_per_s']:
                p[k]=(1-t)*a[k]+t*b[k]
            for k in ['fast_tau_s','slow_tau_s']:
                p[k]=exp((1-t)*log(a[k])+t*log(b[k]))
            phase_angle=a['initial_phase_radians']+t*atan2(sin(b['initial_phase_radians']-a['initial_phase_radians']),cos(b['initial_phase_radians']-a['initial_phase_radians']))
            fast=round(p['fast_amplitude']*256); slow=round(p['slow_amplitude']*256)
            rf=round((1-exp(-1/(fs*p['fast_tau_s'])))*(1<<24))
            rs=round((1-exp(-1/(fs*p['slow_tau_s'])))*(1<<24))
            ratio=round(p['ratio']*65536)
            phase=round((phase_angle/(2*pi)%1)*(1<<32))&0xffffffff
            attack=max(1,min(65535,round(65535/(fs*p['attack_s']))))
            release=round((1-exp(-p['release_extra_rate_per_s']/fs))*(1<<24))
            noise_gain=round((1-t)*lo['noise_initial_gain']+t*hi['noise_initial_gain']) if len(words)==0 else 0
            noise_tau=exp((1-t)*log(lo['transient']['tau_s'])+t*log(hi['transient']['tau_s']))
            noise_rate=round((1-exp(-1/(fs*noise_tau)))*(1<<24)) if len(words)==0 else 0
            word=fast|(slow<<24)|(rf<<48)|(rs<<64)|(ratio<<80)|(phase<<104)|(attack<<136)|(release<<152)|(noise_gain<<168)|(noise_rate<<184)
            words.append(f'{word:052x}\n')
        (ROOT/f'rom/piano_{slot:02d}.hex').write_text(''.join(words),encoding='ascii')
        if slot==11: (ROOT/'rom/piano_modes.hex').write_text(''.join(words),encoding='ascii')
    sine=[round(32767*sin(2*pi*i/1024))&0xffff for i in range(1024)]
    (ROOT/'rom/piano_sine.hex').write_text(''.join(f'{v:04x}\n' for v in sine),encoding='ascii')
    print('21 per-key tables, 16 modes, independent attack/release damping; capped broadband transient')


if __name__=='__main__':
    main()
