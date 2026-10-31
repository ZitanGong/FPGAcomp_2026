"""Raster-check the production menu renderer and retain matching input hashes."""
from pathlib import Path
import hashlib,json,os,subprocess
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/touch-menu';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
sources=[ROOT/p for p in ['src/natural35/touch_menu_hdmi.v','src/natural35/envelope_plot.v','sim/tb_menu_hdmi.sv']]
tracked=sources+[ROOT/'rom/menu_font.hex',ROOT/'rom/menu_text.hex',Path(__file__)]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
before={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_menu_hdmi','-o',OUT/'hdmi.vvp',*sources]),('run',[BIN/'vvp.exe',OUT/'hdmi.vvp'])]:
 with (OUT/f'hdmi-{stage}.log').open('w') as log:
  subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
log=(OUT/'hdmi-run.log').read_text()
assert 'PASS HDMI menu' in log and 'FATAL' not in log
assert before=={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
result={'passed':True,'pixels_checked':1843200,'inputs':before,'log':log}
(OUT/'hdmi-result.json').write_text(json.dumps(result,indent=2))
print(log)
