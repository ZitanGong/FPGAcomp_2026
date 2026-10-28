"""Actual UART capability and complete board routing with real Gowin primitives."""
from pathlib import Path
import os,subprocess,json,hashlib,xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/pitch-integration'
def main():
 OUT.mkdir(parents=True,exist_ok=True);binary=Path(os.environ['IVERILOG_BIN'])
 prim=Path(os.environ['GOWIN_PRIM'])
 project=[ROOT/f.attrib['path'] for f in ET.parse(ROOT/'fpga_v40.gprj').iter('File') if f.attrib.get('enable')=='1' and f.attrib['path'].endswith('.v')]
 tests={'tb_physical_capability':[ROOT/p for p in ['src/natural35/natural35_ble_link.v','src/uart/uart_rx.v','src/uart/uart_tx.v']], 'tb_physical_top':project+[prim]}
 results={}
 for top,files in tests.items():
  files=files+[ROOT/f'sim/{top}.sv']
  tracked=files+list((ROOT/'rom').glob('*.hex'))+[Path(__file__)]
  sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
  frozen={str(p):sha(p) for p in tracked}
  for stage,cmd in [('compile',[binary/'iverilog.exe','-g2012','-grelative-include','-s',top,'-o',OUT/(top+'.vvp'),*files]),('run',[binary/'vvp.exe',OUT/(top+'.vvp')])]:
   with (OUT/(top+'-'+stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
  log=(OUT/(top+'-run.log')).read_text();assert 'PASS' in log and 'FATAL' not in log
  assert frozen=={str(p):sha(p) for p in tracked}
  results[top]=dict(passed=True,inputs=frozen,log=log);print(log,flush=True)
  (OUT/'result.json').write_text(json.dumps(dict(hardware_tested=False,tests=results,complete=len(results)==len(tests)),indent=2))
if __name__=='__main__':main()
