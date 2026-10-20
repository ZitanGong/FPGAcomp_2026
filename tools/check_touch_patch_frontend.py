"""Real raw baseline/filtered replay through calibration, detection and tracking."""
import hashlib
import json
from pathlib import Path
import subprocess
import numpy as np
from check_touch_patch_detector import expected
from check_touch_patch_tracks import Reference
from touch_patch_model import PatchModel

ROOT=Path(__file__).resolve().parents[1];RAW=ROOT/'sim_out/touch-patches-v15';OUT=ROOT/'docs/validation/touch-patches-v15'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'


def raw_word(f):return sum(((v<<8)|b)<<(18*i) for i,(b,v) in enumerate(zip(f['baseline'],f['filtered'])))


def main():
    model=PatchModel();files=sorted((ROOT/'test').glob('*.json'),key=lambda p:int(p.name.split('-')[2]))
    records=[json.loads(p.read_text(encoding='utf-8-sig')) for p in files]
    idle=next(r for r in records if r['frames'][0]['session']==8)['frames']
    a=np.array([np.array(f['baseline'])*4-np.array(f['filtered']) for f in idle[32:64]])
    means=a.mean(axis=0);offset=(np.sign(means)*np.floor(np.abs(means)+.5)).astype(int)
    (RAW/'calibration-vectors.hex').write_text(''.join(f'{raw_word(f):0486x}\n' for f in idle[:64]),encoding='ascii')
    (RAW/'calibration-offset.hex').write_text(f'{sum((int(v)&63)<<(6*i) for i,v in enumerate(offset)):0162x}\n',encoding='ascii')
    vectors=[];ref=Reference();metrics=[]
    for r in records:
        counts={};keys={}
        # Separate physical trials contain an unrecorded lift. Supply a real
        # measured idle snapshot rather than carrying tracks across that gap.
        for index,f in enumerate([idle[95]]+r['frames']):
            y=np.clip(np.array(f['baseline'])*4-np.array(f['filtered'])-offset,0,255).astype(int)
            patches,_=expected(y,model);result=ref.step(y,patches)
            word=raw_word(f)|(result[0]<<1944)|(result[1]<<2154)|(result[2]<<2314)|(result[3]<<2524)
            vectors.append(f'{word:0637x}\n')
            if index:
                counts[len(patches)]=counts.get(len(patches),0)+1
                k=str(result[3]);keys[k]=keys.get(k,0)+1
        metrics.append(dict(session=r['frames'][0]['session'],counts=counts,key_masks=keys))
    (RAW/'frontend-vectors.hex').write_text(''.join(vectors),encoding='ascii')
    image=RAW/'frontend.vvp'
    sources=[ROOT/f'src/touch/touch_patch_{name}.v' for name in ['cover','detector','tracks','input','frontend']]
    source_hashes={str(p.relative_to(ROOT)).replace('\\','/'):hashlib.sha256(p.read_bytes()).hexdigest() for p in sources}
    commands=[('frontend-compile',[ICARUS/'iverilog.exe','-g2012','-s','tb_touch_patch_frontend',f'-Ptb_touch_patch_frontend.CASES={len(vectors)}','-o',image,*sources,ROOT/'sim/tb_touch_patch_frontend.sv']),
        ('frontend-replay',[ICARUS/'vvp.exe',image])]
    for name,cmd in commands:
        with (OUT/f'{name}.log').open('w',encoding='utf-8') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        print(name+' completed',flush=True)
    text=(OUT/'frontend-replay.log').read_text(encoding='utf-8');assert 'PASS ' in text
    (OUT/'frontend-check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,cases=len(vectors),
        calibration='32 distinct untouched warmup commits + 32 averaged commits per chip',
        calibration_trial=8,all_input_record_sha256={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in files},
        source_sha256=source_hashes,
        sessions=metrics),indent=2)+'\n',encoding='utf-8')
    print(text.strip(),flush=True)


if __name__=='__main__':main()
