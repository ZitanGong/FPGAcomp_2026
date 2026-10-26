"""Finger-controlled pitch RTL regression and listening preview; no PnR."""
from pathlib import Path
import argparse
import hashlib
import json
import math
import subprocess
import wave
import xml.etree.ElementTree as ET
import numpy as np

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/organ-vibrato'
FS=52500000/1024

def vectors():
    rng=np.random.default_rng(20261026)
    rows=[];started=False
    for n in range(0,round(8*FS)+601,600):
        t=n/FS
        x=[365,658,804,73];ys=[288]*4;active=[False]*4;en=1
        if .4<=t<4.1:
            active=[True]*4
            if started:x[0]+=int(rng.integers(-2,3))
            started=True
            if 1<=t<2.1:x[0]=365+round(8*math.sin(2*math.pi*4.2*(t-1)))+int(rng.integers(-1,2))
            if 2.1<=t<3.5:x[0]=365+round(14*math.sin(2*math.pi*5*(t-2.1)))+int(rng.integers(-1,2))
            if 1<=t<3.5:x[2]+=round(12*math.sin(2*math.pi*6*(t-1)))
            if 3.5<=t<3.8:x[0]=375
            ys[0]+=int(rng.integers(-4,5))
        elif 4.1<=t<5.8:
            active[0]=True
            if t<4.7:x[0]=round(365+(804-365)*(t-4.1)/.6)
            else:x[0]=804
            if t>=5:x[0]+=round(12*math.sin(2*math.pi*6*(t-5)))
        elif 6.1<=t<6.6:
            active[0]=int((t-6.1)*20)%2==0;x[0]=73 if t<6.35 else 219
        elif 6.8<=t:
            en=0;active[0]=True;x[0]=365+round(14*math.sin(2*math.pi*6*t))
        packed=sum(((int(a)<<20)|(xx<<10)|yy)<<(21*i) for i,(a,xx,yy) in enumerate(zip(active,x,ys)))
        rows.append(f'{n} {en} {packed:021x}')
    (OUT/'input.txt').write_text('\n'.join(rows)+'\n')

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--modelsim',type=Path,default=Path('D:/altera/14.1/modelsim_ase/win32aloem'))
    p.add_argument('--analyze-only',action='store_true')
    args=p.parse_args();OUT.mkdir(parents=True,exist_ok=True)
    result=dict(passed=False,hardware_tested=False,pnr_run=False,bitstream_generated=False)
    (OUT/'result.json').write_text(json.dumps(result))
    def run(cmd,label):
        with (OUT/(label+'.log')).open('w') as f:
            subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=f,stderr=subprocess.STDOUT,check=True)
    if not args.analyze_only:
        vectors();work=OUT/'work'
        if not work.exists():run([args.modelsim/'vlib.exe',work],'vlib')
        src=[ROOT/f.attrib['path'] for f in ET.parse(ROOT/'fpga_v40.gprj').getroot().findall('FileList/File') if f.attrib['path'].endswith('.v')]
        prim=Path('E:/Program Files/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')
        run([args.modelsim/'vlog.exe','-quiet','-work',work,'+incdir+'+str(ROOT),prim,*src],'compile_rtl')
        tests=['tb_natural35_mapping','tb_natural35_warp','tb_organ_rub_edges','tb_organ_vibrato']
        run([args.modelsim/'vlog.exe','-quiet','-sv','-work',work,*[ROOT/'sim'/(t+'.sv') for t in tests]],'compile_tb')
        for name in tests:
            run([args.modelsim/'vsim.exe','-c','-quiet','-lib',work,name,'-do',
                'onbreak {quit -f -code 1}; onerror {quit -f -code 1}; run -all; quit -f -code 0'],name)
            log=(OUT/(name+'.log')).read_text(errors='replace')
            assert 'PASS ' in log and '** Fatal' not in log and '** Error' not in log,log[-3000:]
            print('\n'.join(s for s in log.splitlines() if 'PASS ' in s),flush=True)
    a=np.loadtxt(OUT/'control.csv',delimiter=',',dtype=np.int64)
    t=a[:,0]/FS
    def sel(lo,hi):return (t>=lo)&(t<hi)
    center=a[sel(.5,.6),4][0]
    cents=1200*np.log2(np.maximum(a[:,4],1)/center)
    for lo,hi in [(.5,.95),(3.9,4.05)]:
        assert np.max(abs(cents[sel(lo,hi)]))<.15,(lo,'stationary detune')
    assert np.ptp(cents[sel(3.6,3.78)])<.02,'stopped finger still oscillates'
    motions=[]
    for lo,hi,hz in [(1.2,2,4.2),(2.4,3.4,5),(5.2,5.75,6)]:
        s=sel(lo,hi);y=cents[s]
        assert np.ptp(y)>10,(lo,'finger bend is inaudible')
        assert np.ptp(y)<43,(lo,'depth exceeds limit')
        motion=a[s,5];correlation=float(np.corrcoef(motion,y)[0,1])
        assert correlation>.96,(lo,'pitch does not follow finger',correlation)
        trials=np.linspace(hz-1,hz+1,401)
        # Fit measured pitch to sinusoidal candidates; the input rate must win.
        ts=t[s][::20];ys=y[::20].copy();ys-=ys.mean()
        scores=[np.linalg.norm([np.dot(ys,np.sin(2*np.pi*f*ts)),np.dot(ys,np.cos(2*np.pi*f*ts))]) for f in trials]
        measured=float(trials[np.argmax(scores)])
        assert abs(measured-hz)<.16,(hz,measured)
        motions.append(dict(finger_hz=hz,measured_hz=measured,correlation=correlation,peak_to_peak_cents=float(np.ptp(y))))
    for v in [1,3]:
        assert np.ptp(a[sel(.5,4),4+v*4])==0,'stationary voices cross-coupled'
    assert np.all(a[sel(7,7.9),4]==a[sel(7,7.9),3]),'non-organ bypass changed'
    release=a[sel(5.82,6.05),4]
    assert np.ptp(release)==0,'release pitch is unstable'
    glide=a[sel(4.1,4.7),4]
    assert np.min(np.diff(glide))>=0,'glide reverses at rubbing boundary'
    oldc=1200*np.log2(np.maximum(a[:,3],1)/center)
    inputs=[ROOT/'src/natural35/organ_rub.v',ROOT/'src/natural35/natural35_expression.v',
            ROOT/'src/natural35/top_natural35.v',ROOT/'src/touch/touch_glide.v',
            ROOT/'sim/tb_organ_vibrato.sv',ROOT/'sim/tb_organ_rub_edges.sv',
            ROOT/'sim/tb_natural35_mapping.sv',ROOT/'sim/tb_natural35_warp.sv',
            Path(__file__),ROOT/'fpga_v40.gprj',ROOT/'build_natural35.tcl']
    result.update(passed=True,samples=len(a),motions=motions,
        inputs={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in inputs},
        old_peak_to_peak_cents=float(np.ptp(oldc[sel(2.4,3.4)])),
        new_peak_to_peak_cents=float(np.ptp(cents[sel(2.4,3.4)])))
    # Listening preview: RTL FCWs driving the existing organ's 1:1/2:1/4:1/8 harmonics.
    # This is offline rendering, not a DAC recording or a substitute for PCM RTL tests.
    for name,col in [('rub_before',3),('rub_after',4)]:
        phase=np.cumsum(a[:,col],dtype=np.uint64)%(1<<32)
        theta=phase.astype(float)*(2*math.pi/(1<<32))
        y=sum(np.sin(k*theta)/(2**(k-1)) for k in range(1,5))
        env=0.;amps=[]
        for g in a[:,2]&1:
            env=min(1,env+256/65535) if g else max(0,env-13/65535)
            amps.append(env)
        y*=np.array(amps)*11000
        ts=np.arange(round(len(y)*48000/FS))/48000
        data=np.interp(ts,t,y).astype('<i2')
        with wave.open(str(OUT/(name+'.wav')),'wb') as w:
            w.setnchannels(1);w.setsampwidth(2);w.setframerate(48000);w.writeframes(data.tobytes())
    (OUT/'result.json').write_text(json.dumps(result,indent=2))
    print(json.dumps(result),flush=True)

if __name__=='__main__':main()
