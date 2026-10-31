from pathlib import Path
import subprocess,os,json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/touch-menu';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
tests={'tb_touch_menu':['touch_menu'], 'tb_note_tuning':['natural35_note_tuning','natural38_tuning_bank'],
 'tb_menu_ble':['natural35_ble_link','natural35_note_tuning'],
 'tb_menu_display':['menu_value','envelope_plot']}
results={}
for name,modules in tests.items():
 files=[ROOT/'src/natural35'/f'{m}.v' for m in modules]+[ROOT/'sim'/f'{name}.sv']
 if name=='tb_menu_ble':files += [ROOT/'src/uart/uart_rx.v',ROOT/'src/uart/uart_tx.v']
 tracked=files+list((ROOT/'rom').glob('*.hex'))+[ROOT/'src/natural35/touch_menu_layout.vh',Path(__file__)];sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
 frozen={str(p.relative_to(ROOT)):sha(p) for p in tracked}
 subprocess.run([str(BIN/'iverilog.exe'),'-g2012','-s',name,'-o',str(OUT/f'{name}.vvp'),*map(str,files)],cwd=ROOT,check=True)
 r=subprocess.run([str(BIN/'vvp.exe'),str(OUT/f'{name}.vvp')],cwd=ROOT,text=True,capture_output=True)
 (OUT/f'{name}.log').write_text(r.stdout+r.stderr);print(r.stdout+r.stderr,flush=True)
 assert r.returncode==0 and 'PASS' in r.stdout
 assert frozen=={str(p.relative_to(ROOT)):sha(p) for p in tracked}
 results[name]={'passed':True,'inputs':frozen}
(OUT/'result.json').write_text(json.dumps(results,indent=2))
