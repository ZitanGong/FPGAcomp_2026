"""Isolated, source-fingerprinted physical-only trials; never modify RTL/constraints."""
import argparse,json,shutil,subprocess,time,re,zipfile
from datetime import datetime
from build_natural35 import ROOT,inputs,sha,GW
from build_touch_performance_pnr import timing
def main():
    ap=argparse.ArgumentParser();ap.add_argument('--place',type=int,choices=range(5),default=3);ap.add_argument('--route',type=int,choices=range(3),default=0)
    ap.add_argument('--replicate',type=int,choices=[0,1],default=1);ap.add_argument('--fanout',type=int,default=50);a=ap.parse_args()
    assert 1<=a.fanout<=100
    base='synth_natural35_v29';proof=json.loads((ROOT/'sim_out/natural35-v29/build-result.json').read_text());frozen=inputs()
    net=ROOT/f'impl/gwsynthesis/{base}.vg'
    assert proof['source_unchanged'] and proof['inputs']==frozen and sha(net)==proof['netlist_sha256'],'Stale synthesis'
    out=ROOT/'sim_out/night-20261023'/f'p{a.place}-r{a.route}-rep{a.replicate}-fan{a.fanout}-{datetime.now():%Y%m%d-%H%M%S}'
    (out/'impl/gwsynthesis').mkdir(parents=True,exist_ok=False);shutil.copy2(net,out/'impl/gwsynthesis'/net.name)
    for folder in ['constraints','rom']:shutil.copytree(ROOT/folder,out/folder)
    with zipfile.ZipFile(out/'source-inputs.zip','w',zipfile.ZIP_DEFLATED) as z:
        for p in frozen:z.write(ROOT/p,p)
    script=f'''set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file {{{(out/'impl/gwsynthesis'/net.name).as_posix()}}}
add_file constraints/neo31005.cst
add_file constraints/audio.sdc
add_file constraints/natural35_hdmi_capture.sdc
set_option -top_module top_natural35_board
set_option -output_base_name {base}
set_option -verilog_std v2001
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -gen_text_timing_rpt 1
set_option -timing_driven 1
set_option -place_option {a.place}
set_option -route_option {a.route}
set_option -replicate_resources {a.replicate}
set_option -route_maxfan {a.fanout}
run pnr
'''
    tcl=out/'physical.tcl';tcl.write_text(script)
    copies={p.relative_to(out).as_posix():sha(p) for folder in ['rom','constraints','impl/gwsynthesis'] for p in (out/folder).rglob('*') if p.is_file()}
    info=dict(inputs=frozen,copied_inputs=copies,options=vars(a),script_sha256=sha(tcl),netlist_sha256=sha(net),directory=out.relative_to(ROOT).as_posix(),started_at=datetime.now().isoformat())
    (out/'inputs.json').write_text(json.dumps(info,indent=2));print('Trial: '+str(out),flush=True)
    start=time.time()
    with (out/'build.log').open('w',encoding='utf-8') as log:r=subprocess.run([str(GW),str(tcl)],cwd=out,stdout=log,stderr=subprocess.STDOUT)
    fs=out/f'impl/pnr/{base}.fs';tr=out/f'impl/pnr/{base}.tr'
    header=fs.open('rb').read(400) if fs.exists() else b''
    fresh=fs.exists() and fs.stat().st_mtime>=start and 1000000<fs.stat().st_size<50000000 and b'//Device: GW5AST-138' in header and b'//Part Number: GW5AST-LV138PG484AC1/I0' in header
    local_ok=all(sha(out/p)==h for p,h in copies.items()) and sha(tcl)==info['script_sha256']
    log=(out/'build.log').read_text(errors='replace');unrouted=re.findall(r'total (\d+) unrouted nets',log)
    sta=timing(tr) if tr.exists() and tr.stat().st_mtime>=start else None
    result=dict(info,returncode=r.returncode,elapsed_seconds=time.time()-start,source_current=inputs()==frozen,isolated_inputs_unchanged=local_ok,fresh_bitstream=fresh,unrouted_nets=int(unrouted[-1]) if unrouted else None,timing=sta,hardware_tested=False)
    result['qualified']=bool(r.returncode==0 and fresh and local_ok and sta and sta['ordinary_data_timing_pass'])
    if fresh:result['bitstream_sha256']=sha(fs)
    (out/'result.json').write_text(json.dumps(result,indent=2));print(json.dumps({k:v for k,v in result.items() if k not in ['inputs','copied_inputs']},indent=2))
if __name__=='__main__':main()
