"""Isolated tracker synthesis, then vendor-primitive replay of real data windows."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import numpy as np
from check_touch_patch_tracks import Reference,encode

ROOT=Path(__file__).resolve().parents[1];RAW=ROOT/'sim_out/touch-patches-v15';OUT=ROOT/'docs/validation/touch-patches-v15'
PROBE=RAW/'track-probe';ICARUS=ROOT.parent/'tmp/piano-iverilog/bin';GOWIN=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE')


def main():
    (PROBE/'src/touch').mkdir(parents=True,exist_ok=True)
    for name in ['touch_patch_tracks.v','touch_patch_tables.vh']:shutil.copyfile(ROOT/'src/touch'/name,PROBE/'src/touch'/name)
    tcl='''set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file src/touch/touch_patch_tracks.v
set_option -top_module touch_patch_tracks
set_option -verilog_std v2001
set_option -output_base_name touch_patch_tracks_v15probe
run syn
'''
    (PROBE/'synth.tcl').write_text(tcl,encoding='ascii')
    with (OUT/'tracks-synthesis.log').open('w',encoding='utf-8') as log:
        subprocess.run([str(GOWIN/'bin/gw_sh.exe'),'synth.tcl'],cwd=PROBE,stdout=log,stderr=subprocess.STDOUT,check=True)
    print('tracks synthesis completed',flush=True)
    frames=json.loads((RAW/'detector-cases.json').read_text(encoding='utf-8'));by_case={(c['session'],c['index']):c for c in frames}
    records=[json.loads(p.read_text(encoding='utf-8-sig')) for p in sorted((ROOT/'test').glob('*.json'),key=lambda p:int(p.name.split('-')[2]))]
    idle=next(r for r in records if r['frames'][0]['session']==8)['frames']
    offset=np.median([np.array(f['baseline'])*4-np.array(f['filtered']) for f in idle],axis=0).astype(int)
    vectors=[]
    for r in records:
        s=r['frames'][0]['session']
        for first in [0,44,88]:
            ref=Reference()
            for i in range(first,first+8):
                f=r['frames'][i];y=np.clip(np.array(f['baseline'])*4-np.array(f['filtered'])-offset,0,255).astype(int)
                masks=[int(m,16) for m in by_case[s,i]['patches']]
                vectors.append(encode(y,masks,ref.step(y,masks),i==first))
    (RAW/'gate-tracks-vectors.hex').write_text(''.join(vectors),encoding='ascii')
    net=PROBE/'impl/gwsynthesis/touch_patch_tracks_v15probe.vg';image=RAW/'gate-tracks.vvp'
    commands=[('gate-tracks-compile',[ICARUS/'iverilog.exe','-g2012','-DGATE','-s','tb_touch_patch_tracks',
        f'-Ptb_touch_patch_tracks.CASES={len(vectors)}','-Ptb_touch_patch_tracks.VECTOR_FILE="sim_out/touch-patches-v15/gate-tracks-vectors.hex"',
        '-o',image,net,GOWIN/'simlib/gw5a/prim_sim.v',ROOT/'sim/tb_touch_patch_tracks.sv']),
        ('gate-tracks-replay',[ICARUS/'vvp.exe',image])]
    for name,cmd in commands:
        with (OUT/f'{name}.log').open('w',encoding='utf-8') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        print(name+' completed',flush=True)
    log=(OUT/'gate-tracks-replay.log').read_text(encoding='utf-8');assert 'PASS ' in log
    (OUT/'track-gate-check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,cases=len(vectors),
        stimulus='three eight-frame windows per trial, reset between windows',
        source_sha256=hashlib.sha256((PROBE/'src/touch/touch_patch_tracks.v').read_bytes()).hexdigest(),
        netlist_sha256=hashlib.sha256(net.read_bytes()).hexdigest()),indent=2)+'\n',encoding='utf-8')
    print(log.strip(),flush=True)


if __name__=='__main__':main()
