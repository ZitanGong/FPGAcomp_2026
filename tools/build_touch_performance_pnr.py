"""Isolated physical build of the v16 performance netlist; no HDL or SDC changes.

Use official place_option / route_option choices with timing_driven=1.
Independent directories permit parallel trials without shared Gowin caches.
Only a fresh bitstream with passing setup/hold/pulse checks may be exported.
"""
import argparse
from datetime import datetime
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import time

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch-performance-v16'
BASE='synth21_touch_performance_v16'
GOWIN=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe')


def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()


def timing(path):
    text=path.read_text(encoding='utf-8',errors='replace')
    def slacks(a,b):
        section=re.split(r'(?m)^'+re.escape(a)+r'\s*$',text)[1].split(b)[0]
        return re.findall(r'(?m)^\s*\d+\s+(-?\d+\.\d+)\s',section)
    setup=slacks('3.1.1 Setup Paths Table','3.1.2 Hold Paths Table')
    hold=slacks('3.1.2 Hold Paths Table','3.1.3 Recovery Paths Table')
    pulse=slacks('3.2 Minimum Pulse Width Table','3.3 Timing Report')
    assert setup and hold and pulse
    setup_violations=int(re.search(r'<Numbers of Setup Violated Endpoints>:(\d+)',text).group(1))
    hold_violations=int(re.search(r'<Numbers of Hold Violated Endpoints>:(\d+)',text).group(1))
    return dict(setup_violated_endpoints=setup_violations,hold_violated_endpoints=hold_violations,setup_min_ns=min(map(float,setup)),hold_min_ns=min(map(float,hold)),pulse_min_ns=min(map(float,pulse)),
                ordinary_data_timing_pass=setup_violations==0 and hold_violations==0 and all(not v.startswith('-') and float(v)>=0 for v in setup+hold+pulse))


def export_result(directory):
    directory=Path(directory).resolve()
    assert directory.is_relative_to(RAW.resolve())
    record=json.loads((directory/'pnr-result.json').read_text(encoding='utf-8'))
    if not (record['fresh_bitstream'] and record['timing']['ordinary_data_timing_pass']):
        raise SystemExit('Not exported: '+json.dumps(dict(fresh=record['fresh_bitstream'],timing=record['timing'])))
    assert sha(ROOT/f'impl/gwsynthesis/{BASE}.vg')==record['netlist_sha256']
    for name,h in record['source_sha256'].items():assert sha(ROOT/name)==h,('Source changed',name)
    assert sha(directory/f'impl/pnr/{BASE}.fs')==record['bitstream_sha256']
    for path in (directory/'impl/pnr').glob(BASE+'*'):
        if path.is_file():shutil.copy2(path,ROOT/'impl/pnr'/path.name)
    shutil.copy2(directory/'gowin-pnr.log',RAW/'gowin-build-v15.log')
    (RAW/'selected-pnr.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    print('Exported verified physical build:',directory,flush=True)


def main():
    p=argparse.ArgumentParser()
    p.add_argument('--place',type=int,choices=range(5),default=1)
    p.add_argument('--route',type=int,choices=range(3),default=1)
    p.add_argument('--route-maxfan',type=int,default=23)
    p.add_argument('--replicate-resources',type=int,choices=[0,1],default=0)
    p.add_argument('--inc-place',type=Path,help='Completed trial .p with identical source/netlist; copied into the isolated trial.')
    p.add_argument('--export',action='store_true')
    args=p.parse_args()
    if not 1<=args.route_maxfan<=100:p.error('--route-maxfan must be within 1..100.')
    inputs=json.loads((RAW/'build-inputs.json').read_text(encoding='utf-8'))
    for name,h in inputs.items():assert sha(ROOT/name)==h,('Frozen source changed',name)
    net=ROOT/f'impl/gwsynthesis/{BASE}.vg';net_hash=sha(net)
    incremental=None
    if args.inc_place:
        previous=args.inc_place.resolve()
        assert previous.is_relative_to(RAW.resolve()) and previous.name==BASE+'.p' and previous.is_file()
        origin=previous.parents[2]
        meta=json.loads((origin/'pnr-result.json').read_text(encoding='utf-8'))
        assert meta['netlist_sha256']==net_hash and meta['source_sha256']==inputs,'Incremental placement must match the exact current source/netlist'
        incremental=dict(source=previous.relative_to(ROOT).as_posix(),sha256=sha(previous),netlist_sha256=net_hash)
    stamp=datetime.now().strftime('%Y%m%d-%H%M%S')
    replica='-rep1' if args.replicate_resources else ''
    reuse='-inc' if incremental else ''
    fanout=f'-fan{args.route_maxfan}' if args.route_maxfan!=23 else ''
    out=RAW/f'pnr-p{args.place}-r{args.route}{replica}{fanout}{reuse}-{stamp}'
    (out/'impl/gwsynthesis').mkdir(parents=True,exist_ok=False)
    shutil.copy2(net,out/f'impl/gwsynthesis/{BASE}.vg')
    if incremental:
        shutil.copyfile(previous,out/'placement-input.p')
        assert sha(out/'placement-input.p')==incremental['sha256']
    # Braced Tcl paths preserve spaces without shell interpolation.
    root=ROOT.as_posix();assert '{' not in root and '}' not in root
    script='set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0\n'
    # Import the technology netlist as the design, so this is a physical-only
    # project and Gowin does not attempt to synthesize a partial RTL file list.
    script+=f'add_file {{{(out / f"impl/gwsynthesis/{BASE}.vg").as_posix()}}}\n'
    for name in ['neo31005.cst','audio.sdc','hdmi_capture.sdc']:
        script+=f'add_file {{{root}/constraints/{name}}}\n'
    script+=f'''set_option -top_module top_touch_performance
set_option -output_base_name {BASE}
set_option -verilog_std v2001
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -gen_text_timing_rpt 1
set_option -timing_driven 1
set_option -replicate_resources {args.replicate_resources}
set_option -place_option {args.place}
set_option -route_option {args.route}
set_option -route_maxfan {args.route_maxfan}
'''
    if incremental:script+=f'set_option -inc_place {{{(out/"placement-input.p").as_posix()}}}\n'
    script+='run pnr\n'
    tcl=out/'physical.tcl';tcl.write_text(script,encoding='utf-8')
    started=time.time()
    provenance=dict(place_option=args.place,route_option=args.route,route_maxfan=args.route_maxfan,replicate_resources=args.replicate_resources,timing_driven=True,
        incremental_place=incremental,
        directory=out.relative_to(ROOT).as_posix(),netlist_sha256=net_hash,source_sha256=inputs,
        script_sha256=sha(tcl),started_at=datetime.now().isoformat())
    (out/'pnr-inputs.json').write_text(json.dumps(provenance,indent=2)+'\n',encoding='utf-8')
    print('Physical trial:',out,flush=True)
    with (out/'gowin-pnr.log').open('w',encoding='utf-8') as log:
        result=subprocess.run([str(GOWIN),str(tcl)],cwd=out,stdout=log,stderr=subprocess.STDOUT)
    if incremental:assert sha(out/'placement-input.p')==incremental['sha256'],'Incremental input changed during the physical run'
    fs=out/f'impl/pnr/{BASE}.fs';tr=out/f'impl/pnr/{BASE}.tr'
    header=fs.open('rb').read(400) if fs.exists() else b''
    fresh=(fs.exists() and fs.stat().st_mtime>=started and 1000000<fs.stat().st_size<50000000
           and b'//Device: GW5AST-138' in header and b'//Part Number: GW5AST-LV138PG484AC1/I0' in header)
    record=dict(provenance,returncode=result.returncode,fresh_bitstream=fresh,
        bitstream_sha256=sha(fs) if fresh else None,
        timing=timing(tr) if fresh and tr.exists() else None)
    (out/'pnr-result.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    print(json.dumps({k:v for k,v in record.items() if k!='source_sha256'},indent=2),flush=True)
    if args.export:export_result(out)
    return record


if __name__=='__main__':main()
