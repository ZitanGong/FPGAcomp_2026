"""Compare counter pipeline with its pre-change engine on complete protocol scenarios."""
from pathlib import Path
import hashlib,json,os,subprocess
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/practice';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
rtl=['src/natural35/practice_engine.v','sim/reference/practice_engine_before_counter_stage.v','sim/tb_practice_counter_stage.sv']
tracked=rtl+['src/natural35/practice_songs.vh','rom/practice_songs.hex','tools/check_counter_stage.py']
sha=lambda p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest();frozen={p:sha(p) for p in tracked}
vvp=OUT/'tb_practice_counter_stage.vvp'
for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_practice_counter_stage','-o',vvp,*rtl]),('run',[BIN/'vvp.exe',vvp])]:
 with (OUT/f'counter-{stage}.log').open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
text=(OUT/'counter-run.log').read_text();assert 'PASS counter equivalence' in text and 'FATAL' not in text
assert frozen=={p:sha(p) for p in tracked}
(OUT/'counter-equivalence.json').write_text(json.dumps({'passed':True,'inputs':frozen,'counter_delay_clocks':1,'other_status_and_guidance_cycle_exact':True,'log':text},indent=2))
print(text)
