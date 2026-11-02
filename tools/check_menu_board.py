from pathlib import Path
import subprocess,hashlib,json,xml.etree.ElementTree as ET,sys,os
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/menu-board';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')));PRIM=Path('D:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')
files=[ROOT/f.attrib['path'] for f in ET.parse(ROOT/'fpga_v40.gprj').iter('File') if f.attrib.get('enable')=='1' and f.attrib['path'].endswith('.v')]+[PRIM]
results={}
for name in (sys.argv[1:] or ['tb_ten_touch','tb_menu_board','tb_ten_semitones']):
 sources=files+[ROOT/'sim'/f'{name}.sv'];tracked=sources+list((ROOT/'rom').glob('*.hex'))+[ROOT/'src/natural35/touch_menu_layout.vh'];sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();before={p.relative_to(ROOT).as_posix() if p.is_relative_to(ROOT) else str(p):sha(p) for p in tracked}
 for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-grelative-include','-s',name,'-o',OUT/f'{name}.vvp',*sources]),('run',[BIN/'vvp.exe',OUT/f'{name}.vvp'])]:
  with (OUT/f'{name}-{stage}.log').open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/f'{name}-run.log').read_text();print(log,flush=True);assert 'PASS' in log and 'FATAL' not in log;assert before=={p.relative_to(ROOT).as_posix() if p.is_relative_to(ROOT) else str(p):sha(p) for p in tracked}
 results[name]={'passed':True,'inputs':before,'log':log};(OUT/(name+'-result.json')).write_text(json.dumps(results[name],indent=2))
 if len(results)==3:(OUT/'result.json').write_text(json.dumps(results,indent=2))
