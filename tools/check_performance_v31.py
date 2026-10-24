from pathlib import Path
import subprocess,json,hashlib,sys
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/controls-test'
BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
def main():
 OUT.mkdir(parents=True,exist_ok=True)
 for top,files in [
  ('tb_performance_pitch',['src/natural35/natural35_voice.v','src/natural35/natural35_wave_rom.v','src/natural35/natural35_adsr.v','sim/tb_performance_pitch.sv']),
  ('tb_performance_ble',['src/natural35/natural35_ble_link.v','src/uart/uart_rx.v','src/uart/uart_tx.v','sim/tb_performance_ble.sv']),
  ('tb_natural35_adsr',['src/natural35/natural35_adsr.v','src/natural35/natural35_divbank.v','src/synth/adsr.v','src/synth/div16.v','sim/tb_natural35_adsr.sv'])]:
  files=[ROOT/p for p in files]; image=OUT/(top+'.vvp')
  for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s',top,'-o',image,*files]),('run',[BIN/'vvp.exe',image])]:
   with (OUT/(top+'-'+stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
  log=(OUT/(top+'-run.log')).read_text();assert 'PASS' in log and 'FATAL' not in log;print(log)
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,inputs={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in (ROOT/'src').rglob('*.v')}),indent=2))
if __name__=='__main__':main()
