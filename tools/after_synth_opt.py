"""Wait for the already running isolated synthesis, then run one physical trial."""
from pathlib import Path
import time
import subprocess
import sys
ROOT=Path(__file__).resolve().parents[1]
log=ROOT/'synthesis-v17.log'
deadline=time.monotonic()+3600
while True:
    text=log.read_text(encoding='utf-8',errors='replace') if log.exists() else ''
    if 'ERROR ' in text:raise SystemExit('Synthesis has errors; physical trial not started.')
    if 'GowinSynthesis finish' in text:break
    if time.monotonic()>deadline:raise SystemExit('Synthesis wait timeout; inspect log.')
    time.sleep(5)
print('Synthesis complete; launching isolated physical trial.',flush=True)
subprocess.run([sys.executable,'tools/run_opt_pnr.py','--place','3','--route','0'],cwd=ROOT,check=True)
