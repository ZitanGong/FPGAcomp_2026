from pathlib import Path
import subprocess,json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/v34-unit'
BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 OUT.mkdir(parents=True,exist_ok=True)
 ref=ROOT.parent/'v32-shared-bend-adsr/src/natural35/natural35_voice.v'
 (OUT/'reference32.v').write_text(ref.read_text().replace('module natural35_voice','module reference_voice32'))
 files=[ROOT/p for p in ['src/natural35/natural35_voice.v','src/natural35/natural35_wave_rom.v','src/natural35/natural35_adsr.v','src/synth/div16.v','sim/tb_envelope_retime34.sv']]+[OUT/'reference32.v']
 frozen={str(p.relative_to(ROOT)):sha(p) for p in files}
 for stage,args in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_envelope_retime34','-o',OUT/'test.vvp',*files]),('run',[BIN/'vvp.exe',OUT/'test.vvp'])]:
  with (OUT/(stage+'.log')).open('w') as log:subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/'run.log').read_text();assert 'PASS v34' in log and 'FATAL' not in log
 assert all(sha(ROOT/p)==h for p,h in frozen.items())
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,reference_sha256=sha(ref),inputs=frozen,log=log,hardware_tested=False),indent=2));print(log)
if __name__=='__main__':main()
