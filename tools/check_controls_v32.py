from pathlib import Path
import subprocess,json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/v32-unit'
BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
def main():
 OUT.mkdir(parents=True,exist_ok=True)
 ref=ROOT.parent/'v31-performance-controls/src/natural35/natural35_voice.v'
 (OUT/'reference.v').write_text(ref.read_text().replace('module natural35_voice','module reference_voice'))
 groups={
 'tb_shared_bend32':['src/natural35/natural38_bend_bank.v','sim/tb_shared_bend32.sv'],
 'tb_outer_adsr32':['src/natural35/natural35_voice.v','src/natural35/natural35_wave_rom.v','src/natural35/natural35_adsr.v','src/synth/div16.v','sim/tb_outer_adsr32.sv','sim_out/v32-unit/reference.v']}
 results={}
 for name,files in groups.items():
  for stage,args in [('compile',[BIN/'iverilog.exe','-g2012','-s',name,'-o',OUT/(name+'.vvp'),*files]),('run',[BIN/'vvp.exe',OUT/(name+'.vvp')])]:
   with (OUT/(name+'-'+stage+'.log')).open('w') as log:subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
  log=(OUT/(name+'-run.log')).read_text();assert 'PASS' in log and 'FATAL' not in log;print(log,flush=True);results[name]=log
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,tests=results,inputs={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in (ROOT/'src').rglob('*.v')}),indent=2))
if __name__=='__main__':main()
