"""Check programmed thresholds and bus fault recovery in both sensor profiles."""
from pathlib import Path
import hashlib,json,subprocess,os
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/mpr-film';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',ROOT.parent/'tmp/iverilog12/app/bin'))
files=[ROOT/p for p in ['src/touch/mpr121_bus_scan.v','src/touch/i2c_reg.v','sim/mpr_model.sv','sim/tb_touch_scan.sv']]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
frozen={str(p):sha(p) for p in files+[Path(__file__)]}
results={}
for film in [0,1]:
 name=f'tb_touch_scan_film{film}'
 for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_touch_scan',f'-Ptb_touch_scan.FILM={film}','-o',OUT/f'{name}.vvp',*files]),('run',[BIN/'vvp.exe',OUT/f'{name}.vvp'])]:
  with (OUT/f'{name}-{stage}.log').open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/f'{name}-run.log').read_text();print(log,flush=True)
 assert 'PASS' in log and 'FATAL' not in log
 assert all(sha(Path(p))==h for p,h in frozen.items())
 results[name]={'passed':True,'inputs':frozen,'log':log}
 (OUT/'result.json').write_text(json.dumps(results,indent=2))
