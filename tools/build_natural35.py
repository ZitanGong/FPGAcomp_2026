"""Provenance-checked v21 build. No hardware programming or release export."""
from pathlib import Path
import hashlib,json,subprocess,time,argparse
from datetime import datetime
from build_touch_performance_pnr import timing
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/natural35-v22'
GW=Path('D:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe')
BASE='synth_natural35_v22'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def inputs():
    paths=[ROOT/'build_natural35.tcl']+[p for folder in ['src','rom','constraints'] for p in (ROOT/folder).rglob('*') if p.is_file()]
    return {p.relative_to(ROOT).as_posix():sha(p) for p in sorted(paths)}
def main():
    ap=argparse.ArgumentParser();ap.add_argument('--pnr-only',action='store_true');ap.add_argument('--constraint-refresh',action='store_true');a=ap.parse_args()
    OUT.mkdir(parents=True,exist_ok=True);frozen=inputs();net=ROOT/f'impl/gwsynthesis/{BASE}.vg'
    if a.pnr_only:
        proof=json.loads((OUT/'build-result.json').read_text());assert proof['netlist_sha256']==sha(net)
        if a.constraint_refresh:
            def logic(d):return {p:h for p,h in d.items() if p!='build_natural35.tcl' and not p.startswith('constraints/')}
            assert logic(proof['inputs'])==logic(frozen), 'HDL/ROM changed: full synthesis required'
            old=(OUT/'pre-constraint-refresh.tcl').read_text()
            assert hashlib.sha256((OUT/'pre-constraint-refresh.tcl').read_bytes()).hexdigest()==proof['inputs']['build_natural35.tcl']
            assert (ROOT/'build_natural35.tcl').read_text()==old.replace('constraints/hdmi_capture.sdc','constraints/natural35_hdmi_capture.sdc')
        else:assert proof['inputs']==frozen
    else:assert not a.constraint_refresh
    stamp=datetime.now().strftime('%Y%m%d-%H%M%S');logpath=OUT/f'build-{stamp}.log'
    script=OUT/f'build-{stamp}.tcl'
    script.write_text(('set touch_capture_pnr_only 1\n' if a.pnr_only else '')+'source build_natural35.tcl\n')
    (OUT/f'inputs-{stamp}.json').write_text(json.dumps(frozen,indent=2))
    start=time.time()
    with logpath.open('w',encoding='utf-8') as log:r=subprocess.run([str(GW),str(script)],cwd=ROOT,stdout=log,stderr=subprocess.STDOUT)
    fs=ROOT/f'impl/pnr/{BASE}.fs';tr=ROOT/f'impl/pnr/{BASE}.tr'
    unchanged=inputs()==frozen;fresh=fs.exists() and fs.stat().st_mtime>=start
    result=dict(returncode=r.returncode,source_unchanged=unchanged,inputs=frozen,elapsed_seconds=time.time()-start,
        log=logpath.relative_to(ROOT).as_posix(),fresh_bitstream=fresh,hardware_tested=False,constraint_refresh=a.constraint_refresh,
        netlist_sha256=sha(net) if net.exists() else None)
    if tr.exists() and tr.stat().st_mtime>=start:result['timing']=timing(tr)
    result['qualified']=bool(r.returncode==0 and unchanged and fresh and result.get('timing',{}).get('ordinary_data_timing_pass'))
    if fresh:result['bitstream_sha256']=sha(fs)
    (OUT/'build-result.json').write_text(json.dumps(result,indent=2))
    (OUT/f'result-{stamp}.json').write_text(json.dumps(result,indent=2))
    print(json.dumps({k:v for k,v in result.items() if k!='inputs'},indent=2))
if __name__=='__main__':main()
