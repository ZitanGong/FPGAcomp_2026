import runpy,shutil
from pathlib import Path
from controls_v32 import apply
ROOT=Path(__file__).resolve().parents[1]
if __name__=='__main__':
 runpy.run_path(str(ROOT/'tools/gen_natural35_v31.py'),run_name='__main__')
 apply(ROOT)
 for p in (ROOT/'tools/v32-assets').iterdir():shutil.copy2(p,ROOT/'web'/p.name)
