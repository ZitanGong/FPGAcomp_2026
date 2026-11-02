"""Isolated physical build of the exact current synthesized netlist."""
from pathlib import Path
from datetime import datetime
import argparse,hashlib,json,shutil,subprocess,time,stat
import build_natural35 as build
from build_touch_performance_pnr import timing

ROOT=Path(__file__).resolve().parents[1]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()

def adopt(path):
 path=path.resolve();assert path.is_relative_to(ROOT/'sim_out') and path.name=='pnr-result.json'
 result=json.loads(path.read_text());assert result['qualified'] and result['source_unchanged'] and result['fresh_bitstream']
 assert build.inputs()==result['inputs']
 assert sha(ROOT/'impl/gwsynthesis/synth_natural35_v40.vg')==result['netlist_sha256']
 folder=ROOT/result['directory'];assert folder.resolve()==path.parent
 proof=json.loads((folder/'synthesis-proof.json').read_text())
 assert proof['source_unchanged'] and proof['inputs']==result['inputs'] and proof['netlist_sha256']==result['netlist_sha256']
 assert proof['qualified'] or 'GowinSynthesis finish' in (folder/'synthesis.log').read_text(encoding='utf-8',errors='replace')
 pnr=folder/'impl/pnr';fs=pnr/'synth_natural35_v40.fs';tr=fs.with_suffix('.tr')
 assert sha(fs)==result['bitstream_sha256'] and timing(tr)==result['timing']
 assert sha(ROOT/result['physical_script'])==result['physical_script_sha256']
 for key in ['incremental_place','incremental_pnr']:
  if result.get(key):
   seed=result[key];assert sha(ROOT/seed['path'])==seed['sha256']
   if seed.get('source_result'):assert sha(ROOT/seed['source_result'])==seed['source_result_sha256']
 header=fs.open('rb').read(400);assert b'GW5AST-138' in header
 backup=ROOT/'artifacts'/('before-physical-export-'+datetime.now().strftime('%Y%m%d-%H%M%S'));backup.mkdir(parents=True)
 for suffix in ['fs','tr','rpt.txt']:
  old=ROOT/f'impl/pnr/synth_natural35_v40.{suffix}'
  if old.exists():shutil.copy2(old,backup/old.name)
 current=ROOT/'sim_out/touch-menu-build/build-result.json'
 if current.exists():shutil.copy2(current,backup/'build-result.json')
 (ROOT/'impl/pnr').mkdir(parents=True,exist_ok=True)
 for output in pnr.glob('synth_natural35_v40.*'):
  if output.is_file():
   target=ROOT/'impl/pnr'/output.name
   # Gowin marks generated outputs read-only on Windows. Backups above keep
   # the original files; clear only this generated destination's flag.
   if target.exists():target.chmod(target.stat().st_mode | stat.S_IWRITE)
   shutil.copy2(output,target)
 result['adopted_from']=path.relative_to(ROOT).as_posix();result['origin_result_sha256']=sha(path)
 current.parent.mkdir(parents=True,exist_ok=True);current.write_text(json.dumps(result,indent=2))
 print('Exported matching timing-qualified bitstream:',result['bitstream_sha256'])

def main():
 ap=argparse.ArgumentParser();ap.add_argument('--place',type=int,choices=range(5),default=4);ap.add_argument('--route',type=int,choices=range(3),default=0);ap.add_argument('--replicate',type=int,choices=[0,1],default=0);ap.add_argument('--maxfan',type=int,choices=range(1,101),default=25);ap.add_argument('--clock-order',type=int,choices=[0,1],default=0);ap.add_argument('--split-ram',type=int,choices=[0,1],default=1);ap.add_argument('--inc-place',type=Path);ap.add_argument('--inc-pnr',type=Path,help='Reuse a completed routed revision; device/build script and constraints must match.');ap.add_argument('--adopt',type=Path);a=ap.parse_args()
 if a.inc_place and a.inc_pnr:ap.error('Choose only one incremental mode')
 if a.adopt:adopt(a.adopt);return
 frozen=build.inputs();stamp=datetime.now().strftime('%Y%m%d-%H%M%S')
 out=ROOT/'sim_out'/f'physical-final-{stamp}';out.mkdir()
 net=ROOT/'impl/gwsynthesis/synth_natural35_v40.vg';net_hash=sha(net)
 proofpath=ROOT/'sim_out/touch-menu-build/build-result.json';proof=json.loads(proofpath.read_text())
 assert proof['source_unchanged'] and proof['inputs']==frozen and proof['netlist_sha256']==net_hash,'Run matching synthesis before physical trials'
 synthesis_log=(ROOT/proof['log']).read_bytes()
 assert proof['qualified'] or b'GowinSynthesis finish' in synthesis_log,'Completed synthesis evidence required'
 shutil.copy2(proofpath,out/'synthesis-proof.json');(out/'synthesis.log').write_bytes(synthesis_log)
 imported=out/net.name;shutil.copy2(net,imported);assert sha(imported)==net_hash
 seed=None
 if a.inc_place:
  prior=a.inc_place.resolve();assert prior.is_relative_to(ROOT/'sim_out') and prior.suffix=='.p'
  prior_result=prior.parents[2]/'pnr-result.json';record=json.loads(prior_result.read_text())
  assert record['source_unchanged'] and record['inputs']==frozen and record['netlist_sha256']==net_hash,'Placement seed must match exact netlist and constraints'
  assert record['physical_options'].get('split_ram',1)==a.split_ram,'Placement seed must use the same RAM mapping'
  seed_file=out/'placement-seed.p';shutil.copy2(prior,seed_file)
  seed={'path':seed_file.relative_to(ROOT).as_posix(),'sha256':sha(seed_file),'source_result':prior_result.relative_to(ROOT).as_posix(),'source_result_sha256':sha(prior_result)}
 routed_seed=None
 if a.inc_pnr:
  prior=a.inc_pnr.resolve();assert prior.is_relative_to(ROOT/'sim_out') and prior.suffix=='.pr'
  prior_result=prior.parents[2]/'pnr-result.json';record=json.loads(prior_result.read_text())
  assert record['returncode']==0 and record['source_unchanged'] and record['fresh_bitstream'],'Routed seed requires a completed, provenance-checked build'
  assert record['physical_options'].get('split_ram',1)==a.split_ram,'Routed seed must use the same RAM mapping'
  for name in set(frozen)|set(record['inputs']):
   if name=='build_natural35.tcl' or name.startswith('constraints/'):
    assert record['inputs'].get(name)==frozen.get(name),('Incremental seed device/build/constraint mismatch',name)
  old_net=prior.parents[2]/'synth_natural35_v40.vg';old_fs=prior.with_suffix('.fs')
  assert sha(old_net)==record['netlist_sha256'] and sha(old_fs)==record['bitstream_sha256']
  assert b'GW5AST-138' in old_fs.open('rb').read(400)
  route_seed_file=out/'routing-seed.pr';shutil.copy2(prior,route_seed_file)
  routed_seed={'path':route_seed_file.relative_to(ROOT).as_posix(),'sha256':sha(route_seed_file),
   'source_result':prior_result.relative_to(ROOT).as_posix(),'source_result_sha256':sha(prior_result),
   'source_netlist_sha256':record['netlist_sha256'],
   'changed_inputs':sorted(name for name in set(frozen)|set(record['inputs']) if frozen.get(name)!=record['inputs'].get(name))}
 script='set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0\n'
 for p in [imported,*[ROOT/'constraints'/n for n in ['neo31005.cst','audio.sdc','natural35_hdmi_capture.sdc']]]:
  assert not any(c in p.as_posix() for c in '{}\n\r')
  script+='add_file {'+p.as_posix()+'}\n'
 script+=f'''set_option -top_module top_natural35_board
set_option -output_base_name synth_natural35_v40
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -gen_text_timing_rpt 1
set_option -timing_driven 1
set_option -place_option {a.place}
set_option -route_option {a.route}
set_option -route_maxfan {a.maxfan}
set_option -replicate_resources {a.replicate}
set_option -clock_route_order {a.clock_order}
set_option -convert_sdp32_36_to_sdp16_18 {a.split_ram}
set_option -correct_hold_violation 1
'''
 if seed:
  assert not any(c in seed_file.as_posix() for c in '{}\n\r')
  script+='set_option -inc_place {'+seed_file.as_posix()+'}\n'
 if routed_seed:
  assert not any(c in route_seed_file.as_posix() for c in '{}\n\r')
  script+='set_option -inc_pnr {'+route_seed_file.as_posix()+'}\n'
 script+='run pnr\n'
 tcl=out/'physical.tcl';tcl.write_text(script);script_hash=sha(tcl)
 logpath=out/'physical.log';start=time.time()
 with logpath.open('w',encoding='utf-8') as log:r=subprocess.run([str(build.GW),str(tcl)],cwd=out,stdout=log,stderr=subprocess.STDOUT)
 fs=out/'impl/pnr/synth_natural35_v40.fs';tr=fs.with_suffix('.tr')
 fresh=fs.exists() and fs.stat().st_mtime>=start
 unchanged=build.inputs()==frozen and sha(net)==net_hash and sha(imported)==net_hash and sha(tcl)==script_hash
 if seed:unchanged=unchanged and sha(ROOT/seed['path'])==seed['sha256'] and sha(ROOT/seed['source_result'])==seed['source_result_sha256']
 if routed_seed:unchanged=unchanged and sha(ROOT/routed_seed['path'])==routed_seed['sha256'] and sha(ROOT/routed_seed['source_result'])==routed_seed['source_result_sha256']
 result=dict(returncode=r.returncode,source_unchanged=unchanged,inputs=frozen,elapsed_seconds=time.time()-start,
  log=logpath.relative_to(ROOT).as_posix(),fresh_bitstream=fresh,hardware_tested=False,synthesis_only=False,constraint_refresh=False,
  netlist_sha256=net_hash,incremental_pnr=routed_seed,incremental_place=seed,physical_script=tcl.relative_to(ROOT).as_posix(),physical_script_sha256=script_hash,
  physical_options={'place':a.place,'route':a.route,'replicate':a.replicate,'maxfan':a.maxfan,'clock_order':a.clock_order,'split_ram':a.split_ram},directory=out.relative_to(ROOT).as_posix())
 if tr.exists() and tr.stat().st_mtime>=start:result['timing']=timing(tr)
 if fresh:result['bitstream_sha256']=sha(fs)
 result['qualified']=bool(r.returncode==0 and unchanged and fresh and result.get('timing',{}).get('ordinary_data_timing_pass'))
 (out/'pnr-result.json').write_text(json.dumps(result,indent=2))
 print(json.dumps({k:v for k,v in result.items() if k!='inputs'},indent=2),flush=True)

if __name__=='__main__':main()
