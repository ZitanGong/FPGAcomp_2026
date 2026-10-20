"""Functional replay of the actual synthesized detector with vendor primitives."""
import hashlib
import argparse
import json
from pathlib import Path
import subprocess

ROOT=Path(__file__).resolve().parents[1];RAW=ROOT/'sim_out/touch-patches-v15';OUT=ROOT/'docs/validation/touch-patches-v15'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin';GOWIN=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE')


def main():
    p=argparse.ArgumentParser();p.add_argument('--stress-only',action='store_true');args=p.parse_args()
    prefix='gate-detector-stress' if args.stress_only else 'gate-detector'
    if args.stress_only:
        import numpy as np
        from touch_patch_model import PatchModel
        from check_touch_patch_detector import expected
        model=PatchModel();cells=[];queue=[0]
        while queue and len(cells)<12:
            ch=queue.pop(0)
            if ch in cells:continue
            cells.append(ch);queue.extend(sorted(model.edge_neighbors[ch]))
        assert len(cells)==12
        y=np.zeros(108,dtype=int);y[cells]=255
        patches,largest=expected(y,model);assert largest==12
        word=sum(int(v)<<(i*8) for i,v in enumerate(y))|(((1<<108)-1)<<864)|(len(patches)<<972)
        for i,mask in enumerate(patches):word|=mask<<(976+i*108)
        selected=[f'{word:0514x}']
    else:
        lines=(RAW/'detector-vectors.hex').read_text(encoding='ascii').splitlines()
        selected=[lines[s*96+i] for s in range(30) for i in [0,48,95]]
    vectors=RAW/f'{prefix}-vectors.hex';vectors.write_text('\n'.join(selected)+'\n',encoding='ascii')
    netlist=ROOT/'impl/gwsynthesis/touch_patch_detector_v15probe.vg';image=RAW/f'{prefix}.vvp'
    commands=[(prefix+'-compile',[ICARUS/'iverilog.exe','-g2012','-DGATE','-s','tb_touch_patch_detector',
        f'-Ptb_touch_patch_detector.CASES={len(selected)}',
        f'-Ptb_touch_patch_detector.VECTOR_FILE="{vectors.relative_to(ROOT).as_posix()}"',
        '-o',image,netlist,GOWIN/'simlib/gw5a/prim_sim.v',ROOT/'sim/tb_touch_patch_detector.sv']),
        (prefix+'-replay',[ICARUS/'vvp.exe',image])]
    for name,cmd in commands:
        with (OUT/f'{name}.log').open('w',encoding='utf-8') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        print(name+' completed',flush=True)
    log=(OUT/f'{prefix}-replay.log').read_text(encoding='utf-8');assert 'PASS ' in log
    (OUT/('gate-stress-check.json' if args.stress_only else 'gate-check.json')).write_text(json.dumps(dict(passed=True,hardware_tested=False,frames=len(selected),
        netlist_sha256=hashlib.sha256(netlist.read_bytes()).hexdigest(),
        exact_comparisons=['count','global electrode allocation masks']),indent=2)+'\n',encoding='utf-8')
    print(log.strip(),flush=True)


if __name__=='__main__':main()
