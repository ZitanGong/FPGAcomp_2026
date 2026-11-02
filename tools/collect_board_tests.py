from pathlib import Path
import json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/menu-board'
results={}
for name in ['tb_menu_board','tb_ten_touch','tb_ten_semitones']:
 r=json.loads((OUT/(name+'-result.json')).read_text());assert r['passed']
 for p,h in r['inputs'].items():assert hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h,p
 results[name]=r
(OUT/'result.json').write_text(json.dumps(results,indent=2));print('PASS all three current board simulations collected')
