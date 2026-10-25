from pathlib import Path
import subprocess,json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/fx-uart';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
files=[ROOT/p for p in ['src/natural35/natural35_ble_link.v','src/uart/uart_rx.v','src/uart/uart_tx.v','sim/tb_fx_ble.sv']]
hashes={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_fx_ble','-o',OUT/'test.vvp',*files]),('run',[BIN/'vvp.exe',OUT/'test.vvp'])]:
 with (OUT/(stage+'.log')).open('w') as f:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=f,stderr=subprocess.STDOUT,check=True)
log=(OUT/'run.log').read_text();assert 'PASS FX UART' in log
assert all(hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h for p,h in hashes.items())
(OUT/'result.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,inputs=hashes,log=log),indent=2));print(log)
