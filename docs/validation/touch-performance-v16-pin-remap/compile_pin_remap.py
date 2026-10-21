from pathlib import Path
import argparse
import hashlib
import json
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[2]
WORK = Path(__file__).resolve().parent
BASE = 'synth21_touch_performance_v16_pins_20261021'
GOWIN = Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe')

def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

parser = argparse.ArgumentParser()
parser.add_argument('--place', type=int, default=3)
parser.add_argument('--route', type=int, default=0)
args = parser.parse_args()
old = json.loads((ROOT/'docs/validation/touch-performance-v16.json').read_text(encoding='utf-8'))
changes = [p for p,h in old['source_sha256'].items() if sha(ROOT/p) != h]
assert changes == ['constraints/neo31005.cst'], changes
net = ROOT/'impl/gwsynthesis/synth21_touch_performance_v16.vg'
assert sha(net) == old['netlist_sha256']
assert sha(ROOT/old['bitstream']) == old['sha256']
out = WORK/f'p{args.place}-r{args.route}'
out.mkdir(exist_ok=False)
(out/'impl/gwsynthesis').mkdir(parents=True)
(out/'constraints').mkdir()
netcopy = out/f'impl/gwsynthesis/{BASE}.vg'
shutil.copy2(net, netcopy)
for name in ['neo31005.cst','audio.sdc','hdmi_capture.sdc']:
    shutil.copy2(ROOT/'constraints'/name, out/'constraints'/name)
inputs = {p:sha(ROOT/p) for p in old['source_sha256']}
script = 'set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0\n'
script += f'add_file {{{netcopy.as_posix()}}}\n'
for name in ['neo31005.cst','audio.sdc','hdmi_capture.sdc']:
    script += f'add_file {{{(out/"constraints"/name).as_posix()}}}\n'
script += f'''set_option -top_module top_touch_performance
set_option -output_base_name {BASE}
set_option -verilog_std v2001
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -gen_text_timing_rpt 1
set_option -timing_driven 1
set_option -place_option {args.place}
set_option -route_option {args.route}
run pnr
'''
tcl = out/'physical.tcl'
tcl.write_text(script, encoding='utf-8')
record = dict(date='2026-10-21', netlist_sha256=sha(netcopy),
    previous_bitstream=old['bitstream'], previous_bitstream_sha256=old['sha256'],
    source_sha256=inputs, script_sha256=sha(tcl),
    place_option=args.place, route_option=args.route, timing_driven=True,
    constraints_sha256={p.name:sha(p) for p in (out/'constraints').iterdir()},
    output_directory=out.relative_to(ROOT).as_posix(), hardware_tested=False)
(out/'build-inputs.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
print('Physical build:',out,flush=True)
start=time.time()
with (out/'gowin-pnr.log').open('w',encoding='utf-8') as log:
    result=subprocess.run([str(GOWIN),str(tcl)],cwd=out,stdout=log,stderr=subprocess.STDOUT)
record['returncode']=result.returncode
record['elapsed_seconds']=round(time.time()-start,2)
record['inputs_unchanged']=all(sha(ROOT/p)==h for p,h in inputs.items())
record['old_bitstream_unchanged']=sha(ROOT/old['bitstream'])==old['sha256']
fs=out/f'impl/pnr/{BASE}.fs'
record['fresh_bitstream']=fs.exists() and fs.stat().st_mtime>=start
if record['fresh_bitstream']:
    record['bitstream_sha256']=sha(fs)
    record['bitstream_bytes']=fs.stat().st_size
(out/'build-result.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
print(json.dumps({k:v for k,v in record.items() if k not in ['source_sha256']},indent=2),flush=True)
assert result.returncode==0 and record['fresh_bitstream'] and record['inputs_unchanged'] and record['old_bitstream_unchanged']
