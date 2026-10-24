"""Hash-guarded builds: reuse synthesis and physical results only if unchanged.

No device programming, Git writes, or automatic replacement of release files.
Negative HDMI reset recovery remains visible in the full timing audit.
"""
import argparse,hashlib,json,subprocess,sys,time
from datetime import datetime
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
BASE='synth21_touch_performance_v17'
RAW=ROOT/'sim_out/v17-physical'
PROOF=ROOT/'sim_out/v17-synthesis-proof.json'
NET=ROOT/f'impl/gwsynthesis/{BASE}.vg'

def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def inputs():
    paths=[ROOT/'build.tcl',ROOT/'build_opt_syn.tcl']
    for folder in ['src','rom','constraints']:
        paths.extend(p for p in (ROOT/folder).rglob('*') if p.is_file())
    return {p.relative_to(ROOT).as_posix():sha(p) for p in sorted(paths)}

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--gowin',type=Path)
    parser.add_argument('--place',type=int,choices=range(5),default=3)
    parser.add_argument('--route',type=int,choices=range(3),default=0)
    parser.add_argument('--route-maxfan',type=int,default=23,help='Official route resource fanout limit 1..100 (138-device default 23).')
    parser.add_argument('--replicate-resources',type=int,choices=[0,1],default=0)
    parser.add_argument('--inc-place',type=Path,help='Reuse identical-netlist completed-trial .p; requires --pnr-only and forces a fresh physical trial.')
    parser.add_argument('--synth-only',action='store_true')
    parser.add_argument('--pnr-only',action='store_true')
    parser.add_argument('--force-synthesis',action='store_true')
    parser.add_argument('--reroute',action='store_true')
    args=parser.parse_args()
    if not 1<=args.route_maxfan<=100:parser.error('--route-maxfan must be within 1..100.')
    if args.synth_only and args.pnr_only:parser.error('Choose at most one stage-only option.')
    if args.pnr_only and args.force_synthesis:parser.error('--pnr-only conflicts with --force-synthesis.')
    if args.inc_place:
        if not args.pnr_only:parser.error('--inc-place requires --pnr-only.')
        args.reroute=True
    gw=args.gowin or next((p for p in [Path('D:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe'),Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe')] if p.is_file()),None)
    if not gw or not gw.is_file():parser.error('Pass --gowin with the absolute path to gw_sh.exe.')
    # Never compile old derived INITs after someone edits the source model/maps.
    for generator in ['gen_piano_logic.py','gen_display_assets_v17.py','gen_touch_expression_v19.py','gen_matrix32.py']:
        subprocess.run([sys.executable,str(ROOT/'tools'/generator),'--check'],cwd=ROOT,check=True)
    frozen=inputs();tool_hash=sha(gw)
    proof=json.loads(PROOF.read_text()) if PROOF.exists() else {}
    reusable=(proof.get('source_sha256')==frozen and proof.get('gowin_sha256')==tool_hash
              and NET.exists() and proof.get('netlist_sha256')==sha(NET))
    if args.pnr_only and (not reusable or args.force_synthesis):
        raise SystemExit('Source/tool/netlist changed or no proof: run without --pnr-only first.')
    RAW.mkdir(parents=True,exist_ok=True)
    if not reusable or args.force_synthesis:
        stamp=datetime.now().strftime('%Y%m%d-%H%M%S')
        started=time.time();logpath=RAW/f'synthesis-{stamp}.log'
        with logpath.open('w',encoding='utf-8') as log:
            subprocess.run([str(gw),str(ROOT/'build_opt_syn.tcl')],cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        if inputs()!=frozen:raise SystemExit('Inputs changed during synthesis; refusing reuse.')
        if not NET.exists() or NET.stat().st_mtime<started:raise SystemExit('No fresh netlist.')
        proof=dict(source_sha256=frozen,gowin_sha256=tool_hash,netlist_sha256=sha(NET),
                   log=logpath.relative_to(ROOT).as_posix(),elapsed_seconds=time.time()-started)
        PROOF.write_text(json.dumps(proof,indent=2),encoding='utf-8')
        print('Fresh synthesis completed.',flush=True)
    else:print('Reusing hash-verified synthesis; synthesis skipped.',flush=True)
    if args.synth_only:return
    # Reuse only successful ordinary-data timing results, with verified files.
    # Recovery is intentionally NOT hidden by this ordinary-data pass check.
    if not args.reroute:
        for path in sorted(RAW.glob('pnr-*/pnr-result.json'),reverse=True):
            result=json.loads(path.read_text(encoding='utf-8'))
            fs=path.parent/f'impl/pnr/{BASE}.fs'
            recorded=result.get('source_sha256',{})
            required={k:v for k,v in frozen.items() if k.startswith(('src/','rom/','constraints/'))}
            same_inputs=bool(recorded) and all(recorded.get(k)==v for k,v in required.items())
            script=path.parent/'physical.tcl'
            if (result.get('returncode')==0 and result.get('fresh_bitstream') and same_inputs
                and result.get('timing_driven') is True
                and script.exists() and sha(script)==result.get('script_sha256')
                and result.get('netlist_sha256')==proof['netlist_sha256']
                and (result.get('place_option'),result.get('route_option'))==(args.place,args.route)
                and result.get('replicate_resources',0)==args.replicate_resources
                and result.get('route_maxfan',23)==args.route_maxfan
                and (result.get('timing') or {}).get('ordinary_data_timing_pass')
                and fs.exists() and sha(fs)==result.get('bitstream_sha256')):
                print('Reusing physical candidate:',fs)
                print('This does not assert full timing closure: inspect recovery/removal in the .tr report.')
                return
    (RAW/'build-inputs.json').write_text(json.dumps(frozen,indent=2),encoding='utf-8')
    import build_touch_performance_pnr as driver
    driver.RAW=RAW;driver.BASE=BASE;driver.GOWIN=gw
    sys.argv=[sys.argv[0],'--place',str(args.place),'--route',str(args.route),'--route-maxfan',str(args.route_maxfan),'--replicate-resources',str(args.replicate_resources)]
    if args.inc_place:sys.argv+=['--inc-place',str(args.inc_place)]
    result=driver.main()
    subprocess.run([sys.executable,str(ROOT/'tools/audit_opt_results.py')],cwd=ROOT,check=True)
    if not (result.get('returncode')==0 and result.get('fresh_bitstream')
            and (result.get('timing') or {}).get('ordinary_data_timing_pass')):
        raise SystemExit('Physical candidate failed ordinary data timing or did not produce a fresh bitstream; not selected.')
    print('Candidate:',ROOT/result['directory']/f'impl/pnr/{BASE}.fs')
    print('Not automatically flashed or exported. Inspect the full timing audit: ordinary setup/hold passing does not imply reset recovery closure.')

if __name__=='__main__':main()
