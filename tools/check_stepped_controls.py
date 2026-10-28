"""Check physical piano samples/deadlines and mapper semitone quantization."""
from pathlib import Path
import os,subprocess,json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/stepped-controls'
def main():
 OUT.mkdir(parents=True,exist_ok=True);binary=Path(os.environ['IVERILOG_BIN'])
 tests={
  'tb_stepped_mapper':['src/natural35/natural35_expression.v'],
  'tb_piano_semitones':['src/natural35/natural38_piano_bank.v','src/synth/piano_modal.v'],
 }
 results={}
 for top,sources in tests.items():
  files=[ROOT/p for p in sources]+[ROOT/f'sim/{top}.sv']
  tracked=files+list((ROOT/'rom').glob('*.hex'))+[Path(__file__)]
  sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
  frozen={str(p):sha(p) for p in tracked}
  for stage,command in [('compile',[binary/'iverilog.exe','-g2012','-s',top,'-o',OUT/(top+'.vvp'),*files]),('run',[binary/'vvp.exe',OUT/(top+'.vvp')])]:
   with (OUT/(top+'-'+stage+'.log')).open('w') as log:subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
  log=(OUT/(top+'-run.log')).read_text();assert 'PASS' in log and 'FATAL' not in log
  assert frozen=={str(p):sha(p) for p in tracked}
  results[top]=dict(passed=True,inputs=frozen,log=log);print(log,flush=True)
  (OUT/'result.json').write_text(json.dumps(dict(hardware_tested=False,tests=results,complete=len(results)==len(tests)),indent=2))
if __name__=='__main__':main()
