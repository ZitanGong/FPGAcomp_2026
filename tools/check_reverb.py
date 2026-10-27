"""Fixed-point room reverb, serial outputs, UART and browser protocol; no PnR."""
import hashlib
import json
import math
from pathlib import Path
import random
import subprocess
from collections import deque

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/reverb'
MSIM=Path('D:/altera/14.1/modelsim_ase/win32aloem')

def trunc(x,n):
    return (-1 if x<0 else 1)*(abs(x)//(1<<n))

def sat(x,b):
    return max(-(1<<(b-1)),min((1<<(b-1))-1,x))

class Room:
    def __init__(self, fraction=4):
        self.fraction=fraction
        self.active=False
        self.wet=0
        self.clear()
    def clear(self):
        self.buf=[deque([0]*n,maxlen=n) for n in (1559,1619,1747,1861,257,389)]
        self.lp=[0]*4
    def step(self,x,en,wet,decay=0,damping=1):
        if en!=self.active and self.wet==0:
            self.active=bool(en)
            self.clear()
        target=min(wet,32768) if en else 0
        self.wet+=max(-64,min(64,target-self.wet))
        q=[b[0] for b in self.buf]
        self.lp=[trunc((3*q[i]+self.lp[i]) if damping==0 else
                       (q[i]+3*self.lp[i]) if damping==2 else
                       2*(q[i]+self.lp[i]),2) for i in range(4)]
        numerator,shift=((3,2),(7,3),(29,5),(15,4))[decay]
        injected=trunc(x,2) if not self.fraction else x << (self.fraction-2)
        write=[sat(injected+trunc(numerator*p,shift),18+self.fraction) for p in self.lp]
        a=trunc(sum(q[:4]),2)
        for j in (4,5):
            w=sat(a+trunc(q[j],1),18+self.fraction)
            a=sat(q[j]-trunc(w,1),18+self.fraction)
            write.append(w)
        if self.active:
            for b,v in zip(self.buf,write): b.append(v)
        returned=(4*trunc(a*self.wet,15) if not self.fraction else
                  trunc(a*self.wet,15+self.fraction-2))
        return sat(x+returned,16)

def vectors():
    rng=random.Random(20261026)
    m=Room();n=0;ir=[];neg=[];clip=0
    f=(OUT/'vectors.txt').open('w')
    def put(x,en=1,wet=8192,reset=0):
        nonlocal m,n,clip
        if reset:m=Room()
        y=m.step(x,en,wet)
        f.write(f'{reset} {en} {wet} {x} {y} {int(m.active)} {m.wet}\n')
        n+=1;clip+=abs(y)>=32767
        return y
    for _ in range(1000):
        x=rng.randrange(-32768,32768)
        assert put(x,0)==x
    for polarity,record in ((1,ir),(-1,neg)):
        put(0,reset=1)
        for _ in range(600):put(0,wet=32768)
        for k in range(90000):record.append(put(30000*polarity if k==0 else 0,wet=32768))
    assert all(a==-b for a,b in zip(ir,neg)), 'polarity bias'
    assert all(x==0 for x in ir[1:1559]) and ir[1559]!=0, 'first reflection'
    assert all(any(ir[n:n+30]) for n in (1559,1619,1747,1861))
    assert sum(x!=0 for x in ir[4000:14000])>2500, 'tail too sparse'
    assert sum(x*x for x in ir[20000:30000])<sum(x*x for x in ir[2000:12000]), 'tail not decaying'
    assert not any(ir[-10000:]), 'persistent fixed-point idle noise'
    put(0,reset=1)
    for k in range(18000):
        x=sat(int(sum(9000*math.sin(2*math.pi*hz*k/(52500000/1024)) for hz in (261.63,329.63,392,493.88))),16)
        put(x,wet=32768 if k>9000 else 8192)
    for k in range(15000):put(32767 if k<7500 else -32768,wet=65535)
    for k in range(5000):put(rng.randrange(-32768,32768),en=(k//700)%2,wet=(k*37)%65536)
    put(0,0,reset=1)
    for _ in range(4000):assert put(0,1)==0, 'stale RAM after reset'
    for _ in range(2000):put(30000,1)
    for _ in range(1000):put(0,0)
    for _ in range(4000):assert put(0,1)==0, 'old tail after disable/re-enable'
    f.close()
    return dict(samples=n,saturated_samples=clip,tail_nonzero=sum(x!=0 for x in ir[1:]),
                first_reflection=1559,final_silence_samples=10000)

def run(args,name):
    with (OUT/(name+'.log')).open('w') as log:
        subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)

def main():
    OUT.mkdir(parents=True,exist_ok=True)
    result=dict(passed=False,hardware_tested=False,pnr_run=False)
    path=OUT/'result.json';path.write_text(json.dumps(result))
    result.update(vectors())
    work=OUT/'work'
    if not work.exists():run([MSIM/'vlib.exe',work],'vlib')
    src=[ROOT/p for p in ['src/natural35/room_reverb.v','src/natural35/short_delay.v',
        'src/audio/i2s_tx.v','src/audio/pt8211_tx.v','src/natural35/natural35_ble_link.v',
        'src/uart/uart_rx.v','src/uart/uart_tx.v','sim/tb_room_reverb.sv',
        'sim/tb_reverb_dac.sv','sim/tb_reverb_ble.sv','sim/tb_fx_ble.sv']]
    inputs={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in src+[Path(__file__)]}
    run([MSIM/'vlog.exe','-quiet','-sv','-work',work,*src],'compile')
    result['tests']={}
    for tb in ('tb_room_reverb','tb_reverb_dac','tb_reverb_ble','tb_fx_ble'):
        run([MSIM/'vsim.exe','-c','-quiet','-lib',work,tb,'-do',
             'onbreak {quit -f -code 1}; onerror {quit -f -code 1}; run -all; quit -f -code 0'],tb)
        log=(OUT/(tb+'.log')).read_text(errors='replace')
        assert 'PASS ' in log and '** Fatal' not in log,log[-3000:]
        result['tests'][tb]=[s for s in log.splitlines() if 'PASS ' in s]
        print('\n'.join(result['tests'][tb]),flush=True)
    assert all(hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h for p,h in inputs.items())
    result.update(passed=True,inputs=inputs)
    path.write_text(json.dumps(result,indent=2))
    print(path)

if __name__=='__main__':main()
