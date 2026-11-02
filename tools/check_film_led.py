from pathlib import Path
import hashlib,json,subprocess,os,xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/film-led';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
PRIM=Path('D:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')
project=[ROOT/f.attrib['path'] for f in ET.parse(ROOT/'fpga_v40.gprj').iter('File') if f.attrib.get('enable')=='1' and f.attrib['path'].endswith('.v')]+[PRIM]
tests=[('tb_keymap_guard',[]),('tb_audio_prefetch',[]),('tb_delay_controls_pipeline',[]),('tb_voice_control_pipeline',[]),('tb_rub_pipeline',[]),('tb_film_frontend',[]),('tb_touch_velocity_tracks',['-Ptb_touch_velocity_tracks.FILM=1']),('tb_keyboard_led42',[]),('tb_video_timing_pipeline',[])]
result={}
for name,options in tests:
 files=project+[ROOT/'sim'/f'{name}.sv']
 if name=='tb_keymap_guard':files+=[ROOT/'sim/reference/natural35_keymap_before_guard.v']
 if name=='tb_audio_prefetch':files+=[ROOT/'sim/reference/natural38_mix_before_onehot.v',ROOT/'sim/reference/natural38_piano_bank_before_prefetch.v']
 if name=='tb_rub_pipeline':files+=[ROOT/'sim/reference/organ_rub_before_context.v']
 if name=='tb_delay_controls_pipeline':files+=[ROOT/'sim/reference/short_delay_before_controls.v']
 tracked=files+list((ROOT/'rom').glob('*.hex'))+[Path(__file__)]
 sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();frozen={p.relative_to(ROOT).as_posix() if p.is_relative_to(ROOT) else str(p):sha(p) for p in tracked}
 for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-grelative-include','-s',name,*options,'-o',OUT/f'{name}.vvp',*files]),('run',[BIN/'vvp.exe',OUT/f'{name}.vvp'])]:
  with (OUT/f'{name}-{stage}.log').open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/f'{name}-run.log').read_text();print(log,flush=True);assert 'PASS' in log and 'FATAL' not in log
 assert frozen=={p.relative_to(ROOT).as_posix() if p.is_relative_to(ROOT) else str(p):sha(p) for p in tracked}
 result[name]={'passed':True,'inputs':frozen,'log':log};(OUT/'result.json').write_text(json.dumps(result,indent=2))
