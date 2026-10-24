"""Actual UART and actual audio outputs; only parameter-ROM/LUT models accelerated."""
from pathlib import Path
import subprocess,json,hashlib
import check_expression_v19 as c
import fast_config_sim,fast_lut_sim
def main():
 out=c.ROOT/'sim_out/matrix32-v20';out.mkdir(parents=True,exist_ok=True)
 library=fast_lut_sim.verified_library();model=fast_config_sim.verified_model()
 files=[p for p in (c.ROOT/'src').rglob('*.v') if p.name!='piano_config_rom.v']+[model,c.ROOT/'sim/tb_matrix_whole.sv',library]
 frozen={str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in files+list((c.ROOT/'rom').glob('*.hex'))}
 image=out/'whole.vvp'
 for label,cmd in [('compile',[c.BIN/'iverilog.exe','-g2012','-s','tb_matrix_whole','-o',image,*files]),('run',[c.BIN/'vvp.exe','-i',image])]:
  with (out/('whole-'+label+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=c.ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(out/'whole-run.log').read_text();assert 'PASS whole matrix' in log and 'FATAL' not in log
 assert all(hashlib.sha256(Path(p).read_bytes()).hexdigest()==v for p,v in frozen.items())
 (out/'whole-result.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,inputs=frozen,log=log,config_proof=fast_config_sim.inputs()),indent=2))
 print(log)
if __name__=='__main__':main()
