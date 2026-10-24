"""Reproduce the coordinate fix against actual Gowin synthesized primitives.

Uses HEAD 65fb993's unchanged behavioral algorithm as the numerical reference.
Does not build a full bitstream or change project process configuration.
"""
import argparse
import hashlib
import json
from pathlib import Path
import random
import subprocess

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch_dataset_20261019'
OUT=ROOT/'docs/validation/touch-mapper-20261019'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
GOWIN=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE')
BASE='65fb993'


def run(cmd,name):
    with (OUT/f'{name}.log').open('w',encoding='utf-8') as f:
        subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=f,stderr=subprocess.STDOUT,check=True)
    print(name+' completed',flush=True)


def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--reuse-synthesis',action='store_true')
    args=parser.parse_args();RAW.mkdir(parents=True,exist_ok=True);OUT.mkdir(parents=True,exist_ok=True)
    baseline=subprocess.check_output(['git','-c',f'safe.directory={ROOT.as_posix()}',
        'show',f'{BASE}:src/touch/touch_piano.v'],cwd=ROOT).decode('utf-8')
    (RAW/'touch_piano_ref.v').write_text(baseline.replace('module touch_piano #','module touch_piano_ref #',1),encoding='utf-8')
    cases=[];source_files=[]
    for p in sorted((ROOT/'test').glob('*.json'),key=lambda p:int(p.name.split('-')[2])):
        r=json.loads(p.read_text(encoding='utf-8-sig'));source_files.append(dict(file=p.name,sha256=sha(p)))
        for i in [0,48,95]:
            f=r['frames'][i]
            d=[max(0,min(255,b*4-v)) for b,v in zip(f['baseline'],f['filtered'])]
            cases.append(dict(session=f['session'],frame=i,values=d))
    rng=random.Random(20261019)
    for i in range(32):
        d=[0]*108
        for j in rng.sample(range(108),rng.randint(1,18)):d[j]=rng.randint(0,255)
        cases.append(dict(synthetic=i,values=d))
    (RAW/'equivalence_vectors.hex').write_text(''.join(f'{sum(v<<(8*i) for i,v in enumerate(c["values"])):0216x}\n' for c in cases),encoding='ascii')
    wrapper='''module touch_probe_top(input clk,rst,input [863:0] delta,input [8:0] fresh,
output [83:0] points,raw_points,output update,output [20:0] notes);
touch_piano dut(.clk(clk),.rst(rst),.enable(1'b1),.delta(delta),.oor(108'd0),
.ready(9'h1ff),.fault(9'd0),.fresh(fresh),.points(points),
.debug_raw_points(raw_points),.update(update),.note_mask(notes));
endmodule
'''
    (RAW/'touch_probe_top.v').write_text(wrapper,encoding='ascii')
    prefix='touch_mapper_verified_v14probe'
    tcl=f'''set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file src/touch/touch_piano.v
add_file sim_out/touch_dataset_20261019/touch_probe_top.v
set_option -top_module touch_probe_top
set_option -verilog_std v2001
set_option -output_base_name {prefix}
run syn
'''
    (RAW/'synth_verified.tcl').write_text(tcl,encoding='ascii')
    stamp=RAW/'verified-synthesis-source.json'
    source_hash=sha(ROOT/'src/touch/touch_piano.v')
    if not args.reuse_synthesis:
        run([GOWIN/'bin/gw_sh.exe',RAW/'synth_verified.tcl'],'synthesis')
        stamp.write_text(json.dumps(dict(source_sha256=source_hash)),encoding='utf-8')
    else:
        assert json.loads(stamp.read_text(encoding='utf-8'))['source_sha256']==source_hash,'Synthesis source changed'
    netlist=ROOT/f'impl/gwsynthesis/{prefix}.vg'
    if not netlist.exists():raise FileNotFoundError(netlist)
    image=RAW/'equivalence.vvp'
    run([ICARUS/'iverilog.exe','-g2012','-s','tb_touch_mapper_equivalence',
         f'-Ptb_touch_mapper_equivalence.CASES={len(cases)}','-o',image,
         ROOT/'sim/tb_touch_mapper_equivalence.sv',netlist,RAW/'touch_piano_ref.v',GOWIN/'simlib/gw5a/prim_sim.v'],'compile')
    run([ICARUS/'vvp.exe',image],'equivalence')
    log=(OUT/'equivalence.log').read_text(encoding='utf-8')
    assert f'PASS {len(cases)*4} synthesized/RTL updates' in log
    report=dict(passed=True,full_bitstream_built=False,hardware_tested=False,
        baseline_commit=BASE,real_capture_cases=3*len(source_files),synthetic_cases=32,updates=len(cases)*4,
        compared=['published points','unfiltered points','note masks'],
        stimulus=['reset','perturbed data with retained tracks','repeated data','release'],
        source_sha256=sha(ROOT/'src/touch/touch_piano.v'),netlist_sha256=sha(netlist),
        inputs=source_files)
    (OUT/'synthesis-check.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
    print(log.strip(),flush=True)


if __name__=='__main__':main()
