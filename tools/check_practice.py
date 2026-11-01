from pathlib import Path
import hashlib,json,subprocess,os
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/practice';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
tests={'tb_practice_engine':['practice_engine'], 'tb_practice_ble':['practice_engine','natural35_ble_link','natural35_note_tuning']}
files=sorted(set(['src/natural35/'+m+'.v' for modules in tests.values() for m in modules]+['sim/'+t+'.sv' for t in tests]+['src/uart/uart_rx.v','src/uart/uart_tx.v']))
tracked=files+['src/natural35/practice_songs.vh','rom/practice_songs.hex','rom/note_cents.hex','tools/check_practice.py','tools/gen_practice_songs.py']
sha=lambda p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest()
before={p:sha(p) for p in tracked}
for test in tests:
 for stage,args in [('compile',[BIN/'iverilog.exe','-g2012','-s',test,'-o',OUT/(test+'.vvp'),*files]),('run',[BIN/'vvp.exe',OUT/(test+'.vvp')])]:
  path=OUT/f'{test}-{stage}.log'
  with path.open('w') as log:
   result=subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT)
  print(path.read_text(),flush=True)
  if result.returncode:raise SystemExit(result.returncode)
 assert 'PASS' in path.read_text() and 'FATAL' not in path.read_text()
assert before=={p:sha(p) for p in tracked}
(OUT/'result.json').write_text(json.dumps({'passed':True,'inputs':before},indent=2))
