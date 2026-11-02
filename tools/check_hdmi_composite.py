"""Check the real RGB compositor, including the spectrum hidden by release 45."""
from pathlib import Path
import hashlib,json,os,subprocess
from PIL import Image
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/hdmi-composite';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
names=['src/natural35/natural35_scope_hdmi.v','src/natural35/touch_menu_hdmi.v','src/natural35/audio_lissajous.v','src/natural35/natural35_grid_hdmi.v','src/natural35/envelope_plot.v','src/hdmi/pcm_wave_hdmi.v','src/hdmi/pcm_capture.v','src/hdmi/video_timing_ctrl.v','src/touch/touch_snapshot_cdc.v','src/clock/reset_sync.v','src/uart/spec_snapshot.v','sim/tb_hdmi_composite.sv']
sources=[ROOT/name for name in names]
references=[ROOT/'sim/reference'/f'{name}_45_overlap.v' for name in ['natural35_scope_hdmi','touch_menu_hdmi']]
tracked=sources+references+list((ROOT/'rom').glob('*.hex'))+[ROOT/'src/natural35/touch_menu_layout.vh',Path(__file__)]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
inputs={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
def run(label,files,limit=3):
 for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_hdmi_composite',f'-Ptb_hdmi_composite.CAPTURES={limit}','-o',OUT/f'{label}.vvp',*files]),('run',[BIN/'vvp.exe',OUT/f'{label}.vvp'])]:
  with (OUT/f'{label}-{stage}.log').open('w') as log:r=subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT)
  if stage=='compile':assert r.returncode==0,(r.returncode,(OUT/f'{label}-{stage}.log').read_text())
 return r.returncode,(OUT/f'{label}-run.log').read_text()
rc,log=run('overlap45',references+sources[2:],1)
assert rc!=0 and 'spectrum overlay:' in log,'The previous defect must be reproduced'
Image.open(OUT/'hdmi-composite-5x7.ppm').save(OUT/'overlap45-5x7.png')
print('Confirmed release 45 failure: '+log,flush=True)
rc,log=run('fixed',sources)
assert rc==0 and 'PASS full HDMI composition: 3 rasters, 1227600 unoccluded spectrum pixels' in log,log
for p in OUT.glob('hdmi-composite-*.ppm'):Image.open(p).save(p.with_suffix('.png'))
assert inputs=={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
for p in OUT.glob('*.png'):inputs[p.relative_to(ROOT).as_posix()]=sha(p)
(OUT/'result.json').write_text(json.dumps({'passed':True,'hardware_tested':False,'serializer_tested':False,'rasters':3,'spectrum_pixels_compared':1227600,'previous_overlap_reproduced':True,'inputs':inputs,'log':log},indent=2))
print(log)
