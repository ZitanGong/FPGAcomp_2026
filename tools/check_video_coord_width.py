"""Compare narrowed coordinate outputs against the unchanged 46 timing RTL."""
from pathlib import Path
import hashlib,json,os,subprocess
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/video-coord-width';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
sources=[ROOT/name for name in ['src/hdmi/video_timing_ctrl.v','sim/reference/video_timing_ctrl_46_before_width.v','sim/tb_video_coord_width.sv']]
tracked=sources+[Path(__file__)]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
inputs={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
for stage,args in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_video_coord_width','-o',OUT/'test.vvp',*sources]),('run',[BIN/'vvp.exe',OUT/'test.vvp'])]:
 with (OUT/f'{stage}.log').open('w') as log:r=subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT)
 assert r.returncode==0,(stage,(OUT/f'{stage}.log').read_text())
log=(OUT/'run.log').read_text()
assert 'PASS video coordinate width: 21600060 cycle comparisons' in log
assert inputs=={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
(OUT/'result.json').write_text(json.dumps({'passed':True,'hardware_tested':False,'cycle_comparisons':21600060,'inputs':inputs,'log':log},indent=2))
print(log)
