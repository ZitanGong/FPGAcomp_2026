import runpy
from pathlib import Path
from performance_controls_v31 import apply
ROOT=Path(__file__).resolve().parents[1]
if __name__=='__main__':
    runpy.run_path(str(ROOT/'tools/gen_natural35_v30.py'),run_name='__main__')
    apply(ROOT)
    import shutil
    for p in (ROOT/'tools/v31-assets').iterdir():
        shutil.copy2(p,ROOT/'web'/p.name)
