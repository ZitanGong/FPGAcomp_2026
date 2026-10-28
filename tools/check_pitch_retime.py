"""Bit/cycle equivalence for the two timing changes against bfd7485."""
from pathlib import Path
import os,subprocess,json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/pitch-retime'
def main():
 OUT.mkdir(parents=True,exist_ok=True);binary=Path(os.environ['IVERILOG_BIN'])
 files=[ROOT/p for p in ['src/natural35/room_reverb.v','src/hdmi/dvi-tx/dvi_tx_tmds_enc.v','sim/references/pitch_1027/room_reverb_reference.v','sim/references/pitch_1027/dvi_tx_tmds_enc_reference.v','sim/tb_pitch_retime.sv']]
 sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
 frozen={str(p):sha(p) for p in files}
 for stage,cmd in [('compile',[binary/'iverilog.exe','-g2012','-s','tb_pitch_retime','-o',OUT/'test.vvp',*files]),('run',[binary/'vvp.exe',OUT/'test.vvp'])]:
  with (OUT/(stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/'run.log').read_text();assert 'PASS retime' in log and 'FATAL' not in log
 assert frozen=={str(p):sha(p) for p in files}
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,inputs=frozen,log=log),indent=2))
 print(log)
if __name__=='__main__':main()
