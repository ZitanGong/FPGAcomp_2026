"""Check the split table at the real synthesizer's ten parameter ports."""
from pathlib import Path
import hashlib,json,os,subprocess,xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/physical-params';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
PRIM=Path('D:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')
files=[ROOT/f.attrib['path'] for f in ET.parse(ROOT/'fpga_v40.gprj').iter('File') if f.attrib.get('enable')=='1' and f.attrib['path'].endswith('.v')]
files += [PRIM,ROOT/'sim/tb_physical_params_packed.sv']
tracked=files+list((ROOT/'rom').glob('*.hex'))+[Path(__file__),ROOT/'tools/gen_physical_params.py']
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def inputs():return {p.relative_to(ROOT).as_posix() if p.is_relative_to(ROOT) else str(p):sha(p) for p in tracked}
before=inputs();binary=OUT/'params.vvp'
for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-grelative-include','-s','tb_physical_params_packed','-o',binary,*files]),('run',[BIN/'vvp.exe',binary])]:
 with (OUT/f'{stage}.log').open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
log=(OUT/'run.log').read_text();assert 'PASS packed physical parameters' in log and 'FATAL' not in log;assert inputs()==before
(OUT/'result.json').write_text(json.dumps({'passed':True,'inputs':before,'log':log,'full_word_checks':81930,'address_transitions':4096,'ports':10},indent=2))
print(log)
