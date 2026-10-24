"""Replay all actual 108-channel records through the hardware patch front end."""
from collections import Counter
import hashlib
import json
from pathlib import Path
import subprocess
import numpy as np
from check_touch_patch_core import components,dense
from touch_patch_model import PatchModel

ROOT=Path(__file__).resolve().parents[1];RAW=ROOT/'sim_out/touch-patches-v15';OUT=ROOT/'docs/validation/touch-patches-v15'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'


def expected(y,model):
    global_patches=[];largest=0
    for p in components(y,model):
        ids=p['channels'];largest=max(largest,len(ids));options=[]
        for ch in ids:
            opts=[]
            for g in model.groups:
                if ch in g:
                    opts.append(sum(1<<j for j,k in enumerate(ids) if k in g and y[k]>=7) if max(y[list(g)])>=12 and model.legal_group(g,y) else 0)
            options.append(opts)
        result=dense(dict(energy=p['energy'],options=options))
        for m in result['patches']:global_patches.append(sum(1<<ch for i,ch in enumerate(ids) if m>>i&1))
    return global_patches,largest


def run(cmd,name):
    with (OUT/f'{name}.log').open('w',encoding='utf-8') as f:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=f,stderr=subprocess.STDOUT,check=True)
    print(name+' completed',flush=True)


def main():
    RAW.mkdir(parents=True,exist_ok=True);OUT.mkdir(parents=True,exist_ok=True)
    model=PatchModel();files=sorted((ROOT/'test').glob('*.json'),key=lambda p:int(p.name.split('-')[2]))
    records=[json.loads(p.read_text(encoding='utf-8-sig')) for p in files]
    idle=next(r for r in records if r['frames'][0]['session']==8)
    offset=np.median([np.array(f['baseline'])*4-np.array(f['filtered']) for f in idle['frames']],axis=0).astype(int)
    vectors=[];summaries=[];largest=0;frame_cases=[]
    for r in records:
        counts=Counter();s=r['frames'][0]['session']
        for index,f in enumerate(r['frames']):
            healthy=sum(1<<i for i in range(108) if (f['ready']>>(i//12)&1) and not(f['fault']>>(i//12)&1) and not f['oor'][i] and f['ageTicks'][i//12]<200)
            y=np.clip(np.array(f['baseline'])*4-np.array(f['filtered'])-offset,0,255).astype(int)
            y=np.array([y[i] if healthy>>i&1 else 0 for i in range(108)])
            patches,m=expected(y,model);largest=max(largest,m);counts[len(patches)]+=1
            word=sum(int(v)<<(i*8) for i,v in enumerate(y))|(healthy<<864)|(len(patches)<<972)
            for i,mask in enumerate(patches):word|=mask<<(976+i*108)
            vectors.append(f'{word:0514x}\n');frame_cases.append(dict(session=s,index=index,patches=[f'{m:027x}' for m in patches]))
        summaries.append(dict(session=s,annotation=r['annotation'],integer_count_histogram=dict(counts)))
        print(s,dict(counts),flush=True)
    (RAW/'detector-vectors.hex').write_text(''.join(vectors),encoding='ascii')
    (RAW/'detector-cases.json').write_text(json.dumps(frame_cases),encoding='utf-8')
    image=RAW/'detector.vvp'
    run([ICARUS/'iverilog.exe','-g2012','-s','tb_touch_patch_detector',f'-Ptb_touch_patch_detector.CASES={len(vectors)}','-o',image,
         ROOT/'src/touch/touch_patch_cover.v',ROOT/'src/touch/touch_patch_detector.v',ROOT/'sim/tb_touch_patch_detector.sv'],'detector-compile')
    run([ICARUS/'vvp.exe',image],'detector-replay')
    log=(OUT/'detector-replay.log').read_text(encoding='utf-8');assert 'PASS ' in log
    report=dict(passed=True,hardware_tested=False,full_bitstream_built=False,frames=len(vectors),maximum_real_component_cells=largest,
        sessions=summaries,source_sha256={str(p.relative_to(ROOT)).replace('\\','/'):hashlib.sha256(p.read_bytes()).hexdigest()
        for p in [ROOT/'src/touch/touch_patch_cover.v',ROOT/'src/touch/touch_patch_detector.v',ROOT/'src/touch/touch_patch_tables.vh']})
    (OUT/'detector-check.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print(log.strip(),flush=True)


if __name__=='__main__':main()
