from pathlib import Path
import hashlib,json,os,subprocess,sys
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/live-tools';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
tests={'tb_live_ble':['natural35_ble_link','natural35_note_tuning','audio_xy_telemetry','key_test_controller','performance_recorder','ima_record_encoder'],'tb_key_test_controller':['key_test_controller'],'tb_audio_xy_telemetry':['audio_xy_telemetry'],'tb_audio_lissajous':['audio_lissajous'],'tb_lissajous_gain':['audio_lissajous']}
results={}
for name in (sys.argv[1:] or tests):
 files=[ROOT/'src/natural35'/f'{n}.v' for n in tests[name]]+[ROOT/'sim'/f'{name}.sv']
 if name=='tb_live_ble':files += [ROOT/'src/uart/uart_rx.v',ROOT/'src/uart/uart_tx.v']
 tracked=files+[Path(__file__),ROOT/'rom/ima_steps.hex'];sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();frozen={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
 for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s',name,'-o',OUT/f'{name}.vvp',*files]),('run',[BIN/'vvp.exe',OUT/f'{name}.vvp'])]:
  with (OUT/f'{name}-{stage}.log').open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/f'{name}-run.log').read_text();print(log,flush=True);assert 'PASS' in log and 'FATAL' not in log
 assert frozen=={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
 results[name]={'passed':True,'inputs':frozen,'log':log};(OUT/'result.json').write_text(json.dumps(results,indent=2))
