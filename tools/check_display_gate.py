"""Synthesize isolated display cones, then replay their actual vendor netlists."""
import subprocess
from pathlib import Path
import re
import hashlib
import json
import sys
import validate_opt as config
ROOT=Path(__file__).resolve().parents[1]
config.baseline()
BASE=config.BASE
BIN=config.BIN
GW=config.PRIM.parents[2]
OUT=ROOT/'sim_out/display-gate'
OUT.mkdir(parents=True,exist_ok=True)
(ROOT/'sim_out/touch-patches-v15').mkdir(parents=True,exist_ok=True)
results={}
for module,bench in [('touch_heatmap','tb_opt_heatmap'),('touch_xy_view','tb_touch_patch_video')]:
    out=OUT/module;out.mkdir(exist_ok=True)
    source=(ROOT/f'src/hdmi/{module}.v').read_text(encoding='utf-8')
    source=re.sub(r'\$readmemh\("([^"]+)"',lambda m:'$readmemh("'+(ROOT/m[1]).as_posix()+'"',source)
    if module=='touch_xy_view':source=source.replace('parameter MAX_TOUCH=4','parameter MAX_TOUCH=10')
    reuse='--reuse-synthesis' in sys.argv and (out/f'impl/gwsynthesis/{module}.vg').exists()
    if reuse:assert (out/'design.v').read_text(encoding='utf-8')==source,'Cached netlist source changed'
    else:(out/'design.v').write_text(source,encoding='utf-8')
    (out/'build.tcl').write_text(f'''set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file design.v
set_option -top_module {module}
set_option -output_base_name {module}
set_option -verilog_std v2001
run syn
''')
    if not reuse:
        with (out/'synthesis.log').open('w') as log:
            subprocess.run([str(GW/'bin/gw_sh.exe'),'build.tcl'],cwd=out,stdout=log,stderr=subprocess.STDOUT,check=True)
    extras=[]
    if module=='touch_heatmap':
        ref=out/'reference_heatmap.v'
        ref.write_text((BASE/'src/hdmi/touch_heatmap.v').read_text(encoding='utf-8').replace('module touch_heatmap(', 'module reference_heatmap('),encoding='utf-8')
        extras.append(ref)
    tb=(ROOT/f'sim/{bench}.sv').read_text(encoding='utf-8').replace(f'module {bench};',f'module {bench};\n GSR GSR(.GSRI(1\'b1));')
    if module=='touch_xy_view':tb=tb.replace('touch_xy_view #(.MAX_TOUCH(10)) dut','touch_xy_view dut')
    (out/'tb.sv').write_text(tb,encoding='utf-8')
    net=out/f'impl/gwsynthesis/{module}.vg';image=out/'gate.vvp'
    for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s',bench,'-o',image,net,GW/'simlib/gw5a/prim_sim.v',*extras,out/'tb.sv']),('replay',[BIN/'vvp.exe',image])]:
        with (out/f'{stage}.log').open('w') as log:
            subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(out/'replay.log').read_text();assert 'PASS' in log and 'FATAL' not in log,log
    results[module]=dict(passed=True,log=log,netlist_sha256=hashlib.sha256(net.read_bytes()).hexdigest())
    (OUT/'results.json').write_text(json.dumps(results,indent=2))
    print(module,log,flush=True)
