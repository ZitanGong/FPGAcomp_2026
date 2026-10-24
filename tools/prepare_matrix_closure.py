"""Prepare (never apply) a source patch from the independently verified probes.

Use --verify AFTER applying that patch to check the exact normalized text.
No clocks, constraints, ROMs or legacy instrument arithmetic are changed.
"""
from pathlib import Path
import hashlib,json,difflib,argparse
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/matrix32-v20/closure-plan'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def normalized(text):return hashlib.sha256(text.encode('utf-8')).hexdigest()
def read(p):return json.loads(p.read_text(encoding='utf-8'))
def checked(rel):
 row=read(ROOT/rel);assert row['passed'],rel
 for name,h in row['inputs'].items():
  p=Path(name);p=p if p.is_absolute() else ROOT/p
  assert sha(p)==h,('Probe input changed',name)
 return row
def main():
 parser=argparse.ArgumentParser();parser.add_argument('--verify',action='store_true');args=parser.parse_args()
 OUT.mkdir(parents=True,exist_ok=True)
 if args.verify:
  plan=read(OUT/'plan.json')
  for rel,h in plan['after_normalized_sha256'].items():assert normalized((ROOT/rel).read_text(encoding='utf-8'))==h,rel
  print('PASS production text exactly matches all five planned source transformations')
  return
 for name in ['phase-ram','mailbox-probe','pitch-pipeline-probe']:
  checked(f'sim_out/matrix32-v20/{name}/result.json')
 checked('sim_out/matrix32-v20/phase-ram/gate-result.json')
 changes={}
 rel='src/matrix32/shared_synth32.v'
 changes[rel]=(ROOT/'sim_out/matrix32-v20/phase-ram/variant.v').read_text(encoding='utf-8').replace(
  'module shared_synth32_phase_ram #(parameter INDEXED=1)','module shared_synth32 #(parameter INDEXED=0)',1)
 rel='src/matrix32/matrix_expression.v'
 changes[rel]=(ROOT/'sim_out/matrix32-v20/pitch-pipeline-probe/variant.v').read_text(encoding='utf-8').replace('module matrix_expression_probe(','module matrix_expression(',1)
 rel='src/touch/touch_snapshot_cdc.v';text=(ROOT/rel).read_text(encoding='utf-8')
 edits={
 'module touch_snapshot_cdc #(parameter WIDTH=990)':'// DIRECT_COMMIT=1 requires common reset assertion, as used by the matrix HDMI top.\nmodule touch_snapshot_cdc #(parameter WIDTH=990,parameter DIRECT_COMMIT=0)',
 'begin back<=held; back_valid<=1;':'begin if(!DIRECT_COMMIT)back<=held; back_valid<=1;',
 'front<=back;':'front<=DIRECT_COMMIT?held:back;',
 }
 for old,new in edits.items():assert text.count(old)==1,old;text=text.replace(old,new,1)
 changes[rel]=text
 rel='src/hdmi/spectrum_scope_hdmi.v';text=(ROOT/rel).read_text(encoding='utf-8');old='touch_snapshot_cdc #(.WIDTH(TOUCH_BASE+37))'
 assert text.count(old)==1;changes[rel]=text.replace(old,'touch_snapshot_cdc #(.WIDTH(TOUCH_BASE+37),.DIRECT_COMMIT(MATRIX_EN))',1)
 rel='src/matrix32/matrix_grid_hdmi.v';text=(ROOT/rel).read_text(encoding='utf-8');old='glyph4[14-(gy4*3+gx4)]'
 assert text.count(old)==1;changes[rel]=text.replace(old,"glyph4[14-(({2'd0,gy4}<<1)+{2'd0,gy4}+{2'd0,gx4})]",1)
 patch=['*** Begin Patch\n'];before={}
 for rel,new in changes.items():
  path=ROOT/rel;old=path.read_text(encoding='utf-8');before[rel]=sha(path)
  delta=list(difflib.unified_diff(old.splitlines(keepends=True),new.splitlines(keepends=True),n=4))
  assert delta,rel
  patch.append('*** Update File: '+path.as_posix()+'\n')
  patch.extend('@@\n' if s.startswith('@@') else s for s in delta[2:])
 patch.append('*** End Patch\n')
 (OUT/'candidate.patch').write_text(''.join(patch),encoding='utf-8')
 (OUT/'plan.json').write_text(json.dumps(dict(before_sha256=before,after_normalized_sha256={k:normalized(v) for k,v in changes.items()},applied=False),indent=2))
 print('Prepared only; production files unchanged:',OUT/'candidate.patch')
if __name__=='__main__':main()
