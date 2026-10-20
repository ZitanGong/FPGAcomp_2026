"""Exact Q8 electrode allocation, ten-track IDs and same-key ownership replay."""
from collections import Counter
import json
from pathlib import Path
import subprocess
import numpy as np

ROOT=Path(__file__).resolve().parents[1];RAW=ROOT/'sim_out/touch-patches-v15';OUT=ROOT/'docs/validation/touch-patches-v15'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
XY=[((int(w,16)>>10)&1023,int(w,16)&1023) for w in (ROOT/'rom/touch_xy.hex').read_text(encoding='ascii').split()]


class Reference:
    def __init__(self):self.live={};self.keys={};self.notes=0
    def step(self,y,masks):
        sums=[[0,0,0] for _ in masks]
        for ch,v in enumerate(y):
            users=[i for i,m in enumerate(masks) if m>>ch&1]
            if not users:continue
            q,r=divmod(int(v)<<8,len(users));x,yy=XY[ch]
            weights=[q+(i<r) for i in range(len(users))]
            assert sum(weights)==int(v)<<8
            for i,w in zip(users,weights):sums[i][0]+=w*x;sums[i][1]+=w*yy;sums[i][2]+=w
        candidates=[(a//s,b//s,s>>8) for a,b,s in sums]
        assigned={};used=set()
        while True:
            choices=[(abs(p[0]-old[0])+abs(p[1]-old[1]),ci,slot)
                for ci,p in enumerate(candidates) if ci not in assigned for slot,old in self.live.items() if slot not in used]
            if not choices:break
            distance,ci,slot=min(choices)
            if distance>128:break
            assigned[ci]=slot;used.add(slot)
        matched=set(used)
        for ci in range(len(candidates)):
            if ci not in assigned:
                slot=next(i for i in range(10) if i not in used);used.add(slot);assigned[ci]=slot
        live={slot:candidates[ci] for ci,slot in assigned.items()};owners=0;notes=0
        for slot,p in live.items():
            x,yy,_=p;col=x*7//1024;row=yy//192
            if slot in matched:
                c,r=self.keys[slot]
                if x+8>=c*1024//7 and x<(c+1)*1024//7+8:col=c
                if yy+8>=r*192 and yy<(r+1)*192+8:row=r
            self.keys[slot]=(col,row);key=row*7+col
            owners|=1<<(key*10+slot);notes|=1<<key
        points=sum(((1<<20)|(x<<10)|yy)<<(slot*21) for slot,(x,yy,_) in live.items())
        strength=sum(s<<(slot*16) for slot,(_,_,s) in live.items())
        on=notes&~self.notes;off=self.notes&~notes;self.live=live;self.notes=notes
        return points,strength,owners,notes,on,off


def encode(y,masks,result,reset):
    word=sum(int(v)<<(8*i) for i,v in enumerate(y))|(len(masks)<<864)
    for i,m in enumerate(masks):word|=m<<(868+i*108)
    shift=1948
    for value,width in zip(result,[210,160,210,21,21,21]):word|=value<<shift;shift+=width
    word|=int(reset)<<2591
    return f'{word:0648x}\n'


def main():
    cases=json.loads((RAW/'detector-cases.json').read_text(encoding='utf-8'))
    files=sorted((ROOT/'test').glob('*.json'),key=lambda p:int(p.name.split('-')[2]));records=[json.loads(p.read_text(encoding='utf-8-sig')) for p in files]
    by_session={r['frames'][0]['session']:r for r in records};idle=by_session[8]
    offset=np.median([np.array(f['baseline'])*4-np.array(f['filtered']) for f in idle['frames']],axis=0).astype(int)
    vectors=[];previous=None;metrics={};examples={}
    for c in cases:
        s=c['session'];reset=s!=previous
        if reset:ref=Reference();metrics[s]=dict(active_slot_sets=Counter(),key_sets=Counter());previous=s
        f=by_session[s]['frames'][c['index']]
        y=np.clip(np.array(f['baseline'])*4-np.array(f['filtered'])-offset,0,255).astype(int)
        masks=[int(m,16) for m in c['patches']];result=ref.step(y,masks)
        vectors.append(encode(y,masks,result,reset))
        metrics[s]['active_slot_sets'][','.join(map(str,sorted(ref.live)))]+=1
        metrics[s]['key_sets'][','.join(str(i) for i in range(21) if result[3]>>i&1)]+=1
        if s in [46,47] and c['index']==48:examples[s]=(y,masks)
    for s,(y,masks) in examples.items():
        # Same-key note must survive either finger lifting, then release only
        # when the final finger leaves. Synthetic ownership transition test.
        for leave in [0,1]:
            ref=Reference();both=ref.step(y,masks);one=ref.step(y,[masks[leave]]);none=ref.step(y,[])
            assert both[3].bit_count()==1 and one[3]==both[3] and one[5]==0 and none[5]==both[3]
            ref=Reference()
            for j,ms in enumerate([masks,[masks[leave]],[]]):vectors.append(encode(y,ms,ref.step(y,ms),j==0))
    # Capacity/precision boundary checks are synthetic allocator inputs, not a
    # claim that ten physical fingers are separable on one electrode.
    y=np.zeros(108,dtype=int);cells=[0,3,6,10,13,15,21,24,30,33]
    for j,ch in enumerate(cells):y[ch]=20+5*j
    masks=[1<<ch for ch in cells];ref=Reference()
    for j,ms in enumerate([masks,masks,masks[1:],[]]):vectors.append(encode(y,ms,ref.step(y,ms),j==0))
    y=np.zeros(108,dtype=int);y[23]=254;masks=[1<<23]*10;ref=Reference()
    for j,ms in enumerate([masks,masks,[]]):vectors.append(encode(y,ms,ref.step(y,ms),j==0))
    (RAW/'tracks-vectors.hex').write_text(''.join(vectors),encoding='ascii')
    image=RAW/'tracks.vvp'
    commands=[('tracks-compile',[ICARUS/'iverilog.exe','-g2012','-s','tb_touch_patch_tracks',f'-Ptb_touch_patch_tracks.CASES={len(vectors)}','-o',image,ROOT/'src/touch/touch_patch_tracks.v',ROOT/'sim/tb_touch_patch_tracks.sv']),
        ('tracks-replay',[ICARUS/'vvp.exe',image])]
    for name,cmd in commands:
        with (OUT/f'{name}.log').open('w',encoding='utf-8') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        print(name+' completed',flush=True)
    text=(OUT/'tracks-replay.log').read_text(encoding='utf-8');assert 'PASS ' in text
    (OUT/'tracks-check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,cases=len(vectors),
        charge_conservation_Q8_exact=True,same_key_both_lift_orders_tested=True,sessions=metrics),indent=2)+'\n',encoding='utf-8')
    print(text.strip(),flush=True)


if __name__=='__main__':main()
