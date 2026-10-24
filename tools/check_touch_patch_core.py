"""Real-data replay of integer local cover against the FPGA RTL core.

The 10ms captures supply observed signals. This checks numerical implementation
and measured input cases; there is no new hardware/position-ground-truth claim.
"""
from collections import Counter
import hashlib
import json
from pathlib import Path
import subprocess

import numpy as np
from scipy.optimize import milp,Bounds,LinearConstraint
from threadpoolctl import threadpool_limits
from touch_patch_model import PatchModel

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch-patches-v15'
OUT=ROOT/'docs/validation/touch-patches-v15'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
CELLS=12;OPTIONS=5


def components(y,model):
    subsets=set(tuple(i for i in g if y[i]>=7) for g in model.groups if max(y[list(g)])>=12 and model.legal_group(g,y))
    subsets=sorted(s for s in subsets if s)
    masks=[sum(1<<i for i in s) for s in subsets]
    left=0
    for m in masks:left|=m
    result=[]
    while left:
        comp=left&-left
        while True:
            expanded=comp
            for m in masks:
                if m&comp:expanded|=m
            if expanded==comp:break
            comp=expanded
        ids=[i for i in range(108) if comp>>i&1]
        options=[]
        for i in ids:
            options.append([sum(1<<j for j,k in enumerate(ids) if k in s) for s in subsets if i in s])
        assert max(map(len,options))<=OPTIONS
        assert len(ids)<=CELLS,('component exceeds hardware capacity',len(ids))
        result.append(dict(channels=ids,energy=[int(y[i])**2 for i in ids],options=options))
        left&=~comp
    return result


def dense(problem):
    n=len(problem['energy']);full=(1<<n)-1
    dp=[(0,0,0)]*(full+1)
    for bits in range(1,full+1):
        bit=(bits&-bits).bit_length()-1
        sub=dp[bits&~(1<<bit)];best=(sub[0]+problem['energy'][bit],sub[1],0)
        for j,m in enumerate(problem['options'][bit]):
            if not m:continue
            sub=dp[bits&~m];candidate=(sub[0]+128,sub[1]+1,j+1)
            if candidate[:2]<best[:2]:best=candidate
        dp[bits]=best
    chosen=[];bits=full
    while bits:
        bit=(bits&-bits).bit_length()-1;choice=dp[bits][2]
        if not choice:bits&=~(1<<bit)
        else:
            mask=problem['options'][bit][choice-1];chosen.append(mask);bits&=~mask
    return dict(cost=dp[full][0],count=dp[full][1],patches=chosen)


def oracle(problem,expected):
    groups=sorted(set(m for opts in problem['options'] for m in opts));n=len(problem['energy'])
    a=np.array([[int(m>>i&1) for m in groups] for i in range(n)],dtype=float)
    weights=np.r_[np.full(len(groups),128.),problem['energy']]
    constraints=LinearConstraint(np.c_[a,np.eye(n)],1,np.inf)
    # First independently check the exact primary cost, then minimum count at
    # that cost. This avoids interpreting MILP's arbitrary equal-cost solution.
    r=milp(weights,integrality=np.ones(len(weights)),bounds=Bounds(0,1),constraints=constraints)
    assert r.success and round(r.fun)==expected['cost'],(r.message,r.fun,expected)
    r2=milp(np.r_[np.ones(len(groups)),np.zeros(n)],integrality=np.ones(len(weights)),bounds=Bounds(0,1),
        constraints=[constraints,LinearConstraint(weights[None,:],expected['cost'],expected['cost'])])
    assert r2.success and round(r2.fun)==expected['count']


def encode(problem,result):
    n=len(problem['energy']);value=n;shift=4
    for i in range(CELLS):
        value|=(problem['energy'][i] if i<n else 0)<<shift;shift+=16
    masks=0;valid=0
    for i,opts in enumerate(problem['options']):
        for j,m in enumerate(opts):masks|=m<<((i*OPTIONS+j)*CELLS);valid|=1<<(i*OPTIONS+j)
    value|=masks<<shift;shift+=CELLS*OPTIONS*CELLS
    value|=valid<<shift;shift+=CELLS*OPTIONS
    value|=result['cost']<<shift;shift+=12
    value|=result['count']<<shift;shift+=4
    for m in result['patches']:value|=m<<shift;shift+=CELLS
    return f'{value:0278x}\n'


def run(cmd,name):
    with (OUT/f'{name}.log').open('w',encoding='utf-8') as f:
        subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=f,stderr=subprocess.STDOUT,check=True)
    print(name+' completed',flush=True)


def main():
    RAW.mkdir(parents=True,exist_ok=True);OUT.mkdir(parents=True,exist_ok=True)
    model=PatchModel();files=sorted((ROOT/'test').glob('*.json'),key=lambda p:int(p.name.split('-')[2]))
    records=[json.loads(p.read_text(encoding='utf-8-sig')) for p in files]
    idle=next(r for r in records if r['frames'][0]['session']==8)
    offset=np.median([np.array(f['baseline'])*4-np.array(f['filtered']) for f in idle['frames']],axis=0)
    vectors=[];meta=[];summaries=[];oracle_cases=0
    with threadpool_limits(limits=1):
        for r in records:
            s=r['frames'][0]['session'];counts=Counter()
            for index,f in enumerate(r['frames']):
                y=np.clip(np.array(f['baseline'])*4-np.array(f['filtered'])-offset,0,255).astype(int)
                problems=components(y,model);count=0
                for problem in problems:
                    result=dense(problem);count+=result['count']
                    if index in [0,48,95]:oracle(problem,result);oracle_cases+=1
                    vectors.append(encode(problem,result));meta.append(dict(session=s,index=index,cells=len(problem['energy']),expected=result))
                counts[count]+=1
            summaries.append(dict(session=s,annotation=r['annotation'],integer_count_histogram=dict(counts)))
            print(s,dict(counts),flush=True)
    # Boundary case: all 12 local cells, mixed full-scale energy, three legal
    # four-cell patches plus singleton fallbacks; exercises the entire RAM.
    for n in [1,7,12]:
        problem=dict(channels=list(range(n)),energy=[65025 if i%2 else 144 for i in range(n)],options=[])
        groups=[1<<i for i in range(n)]+[sum(1<<j for j in range(i,min(i+4,n))) for i in range(0,n,4)]
        problem['options']=[[m for m in groups if m>>i&1] for i in range(n)]
        result=dense(problem);oracle(problem,result);oracle_cases+=1
        vectors.append(encode(problem,result));meta.append(dict(synthetic=True,cells=n,expected=result))
    (RAW/'core-vectors.hex').write_text(''.join(vectors),encoding='ascii')
    (RAW/'core-cases.json').write_text(json.dumps(meta),encoding='utf-8')
    image=RAW/'core.vvp'
    run([ICARUS/'iverilog.exe','-g2012','-s','tb_touch_patch_cover',f'-Ptb_touch_patch_cover.CASES={len(vectors)}',
         '-o',image,ROOT/'src/touch/touch_patch_cover.v',ROOT/'sim/tb_touch_patch_cover.sv'],'core-compile')
    run([ICARUS/'vvp.exe',image],'core-replay')
    log=(OUT/'core-replay.log').read_text(encoding='utf-8');assert 'PASS ' in log
    report=dict(passed=True,hardware_tested=False,full_bitstream_built=False,input_frames=2880,
        rtl_component_cases=len(vectors),independent_milp_oracle_cases=oracle_cases,
        maximum_local_cells=max(m['cells'] for m in meta),
        board_patches=len(model.groups),maximum_patches_per_electrode=max(sum(i in g for g in model.groups) for i in range(108)),
        core_sha256=hashlib.sha256((ROOT/'src/touch/touch_patch_cover.v').read_bytes()).hexdigest(),
        sessions=summaries)
    (OUT/'core-check.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print(log.strip(),flush=True)


if __name__=='__main__':main()
