"""Run proofs in order, then a fresh isolated full build only after all pass."""
from pathlib import Path
import sys,subprocess,json,hashlib
import check_natural35 as engine,fast_natural38_config as cfg,check_natural35_v29 as checks
import check_natural35_v29_repro as repro
ROOT=Path(__file__).resolve().parents[1]
BIN=Path("C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin")
engine.BIN=BIN;cfg.BIN=BIN;engine.OUT=ROOT/'sim_out/natural35-v29'
if __name__=='__main__':
    subprocess.run([sys.executable,'-X','utf8','tools/check_local_v29.py'],cwd=ROOT,check=True)
    subprocess.run([sys.executable,'-X','utf8','tools/check_telemetry_v29.py'],cwd=ROOT,check=True)
    subprocess.run([sys.executable,'-X','utf8','tools/check_ce_v29.py'],cwd=ROOT,check=True)
    subprocess.run([sys.executable,'-X','utf8','tools/check_layout_v29.py'],cwd=ROOT,check=True)
    cfg.main()
    checks.shared()
    engine.SIM_MODELS={'natural38_config_rom.v':cfg.verified_model()}
    sys.argv=[sys.argv[0],'--whole'];engine.main()
    sys.argv=[sys.argv[0]];engine.main()
    repro.main()
    subprocess.run(['node','test/natural35-v23.test.cjs'],cwd=ROOT,check=True)
    print('ALL V29 DIGITAL CHECKS PASSED; starting isolated physical build',flush=True)
    subprocess.run([sys.executable,'-X','utf8','tools/build_natural35_v29.py'],cwd=ROOT,check=True)
