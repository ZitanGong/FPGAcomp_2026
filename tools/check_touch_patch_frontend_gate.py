"""Check the synthesized shared-snapshot pipeline and calibration block RAM.

Independent synthesis in a dedicated directory avoids the full build's files.
Each trial contributes its real idle separator and first two measured frames.
The first 64 real idle commits exercise warm-up and RAM sum/offset learning.
"""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import re
import argparse

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch-patches-v15';OUT=ROOT/'docs/validation/touch-patches-v15'
PROBE=RAW/'frontend-probe'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
GOWIN=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE')


def main():
    parser=argparse.ArgumentParser();parser.add_argument('--reuse-synthesis',action='store_true');args=parser.parse_args()
    (PROBE/'src/touch').mkdir(parents=True,exist_ok=True)
    sources=[f'touch_patch_{name}.v' for name in ['cover','detector','tracks','input','frontend']]
    for name in sources+['touch_patch_tables.vh']:
        if args.reuse_synthesis:
            assert (ROOT/'src/touch'/name).read_bytes()==(PROBE/'src/touch'/name).read_bytes(),('Stale probe source',name)
        else:shutil.copyfile(ROOT/'src/touch'/name,PROBE/'src/touch'/name)
    tcl='set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0\n'
    tcl+=''.join(f'add_file src/touch/{name}\n' for name in sources)
    tcl+='set_option -top_module touch_patch_frontend\nset_option -verilog_std v2001\nset_option -output_base_name touch_patch_frontend_v15probe\nrun syn\n'
    (PROBE/'synth.tcl').write_text(tcl,encoding='ascii')
    if not args.reuse_synthesis:
        with (OUT/'frontend-synthesis.log').open('w',encoding='utf-8') as log:
            subprocess.run([str(GOWIN/'bin/gw_sh.exe'),'synth.tcl'],cwd=PROBE,stdout=log,stderr=subprocess.STDOUT,check=True)
    print('frontend synthesis completed',flush=True)
    net=PROBE/'impl/gwsynthesis/touch_patch_frontend_v15probe.vg'
    net_text=net.read_text(encoding='utf-8')
    ram_modes=re.findall(r"defparam (?:sums_sums|offset_offset)\w*\.WRITE_MODE=2'b([01]{2});",net_text)
    assert len(ram_modes)==2 and all(m in ['00','01'] for m in ram_modes),('Unsupported calibration RAM mode',ram_modes)
    rows=(RAW/'frontend-vectors.hex').read_text(encoding='ascii').splitlines()
    assert len(rows)==2910
    selected=[rows[s*97+i] for s in range(30) for i in range(3)]
    vectors=RAW/'gate-frontend-vectors.hex';vectors.write_text('\n'.join(selected)+'\n',encoding='ascii')
    image=RAW/'gate-frontend.vvp'
    cmds=[('gate-frontend-compile',[ICARUS/'iverilog.exe','-g2012','-DGATE','-s','tb_touch_patch_frontend',
        f'-Ptb_touch_patch_frontend.CASES={len(selected)}',
        '-Ptb_touch_patch_frontend.VECTOR_FILE="sim_out/touch-patches-v15/gate-frontend-vectors.hex"',
        '-o',image,net,GOWIN/'simlib/gw5a/prim_sim.v',ROOT/'sim/tb_touch_patch_frontend.sv']),
        ('gate-frontend-replay',[ICARUS/'vvp.exe',image])]
    for name,cmd in cmds:
        with (OUT/f'{name}.log').open('w',encoding='utf-8') as log:
            subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        print(name+' completed',flush=True)
    log=(OUT/'gate-frontend-replay.log').read_text(encoding='utf-8');assert 'PASS ' in log
    record=dict(passed=True,hardware_tested=False,cases=len(selected),real_idle_calibration_commits=64,
        source_sha256={f'src/touch/{name}':hashlib.sha256((PROBE/'src/touch'/name).read_bytes()).hexdigest() for name in sources},
        netlist_sha256=hashlib.sha256(net.read_bytes()).hexdigest(),
        exact_comparisons=['points','relative strength','key owners','notes'],
        calibration_ram_write_modes=ram_modes,stale_release_checked_here=False)
    (OUT/'frontend-gate-check.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    print(log.strip(),flush=True)


if __name__=='__main__':main()
