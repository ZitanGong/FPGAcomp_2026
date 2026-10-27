"""Check widened reverb arithmetic, serial deadlines and unchanged BLE protocol."""
from pathlib import Path
import hashlib,json,os,subprocess

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/reverb-organ-fix/precision-extra'

def main():
    OUT.mkdir(parents=True,exist_ok=True)
    binary=Path(os.environ['IVERILOG_BIN'])
    sources=['src/natural35/room_reverb.v','src/natural35/short_delay.v',
             'src/audio/i2s_tx.v','src/audio/pt8211_tx.v',
             'src/natural35/natural35_ble_link.v','src/uart/uart_rx.v','src/uart/uart_tx.v']
    tests=['tb_reverb_arithmetic','tb_reverb_rounding','tb_reverb_dac','tb_reverb_ble']
    paths=[ROOT/p for p in sources]+[ROOT/f'sim/{t}.sv' for t in tests]
    sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
    frozen={str(p):sha(p) for p in paths}
    logs={}
    for top in tests:
        image=OUT/f'{top}.vvp'
        for stage,args in [('compile',[binary/'iverilog.exe','-g2012','-s',top,'-o',image,
                                      *[ROOT/p for p in sources],ROOT/f'sim/{top}.sv']),
                           ('run',[binary/'vvp.exe',image])]:
            with (OUT/f'{top}-{stage}.log').open('w') as log:
                subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        log=(OUT/f'{top}-run.log').read_text()
        assert 'PASS reverb' in log and 'FATAL' not in log
        logs[top]=log
        print(log,flush=True)
    assert frozen=={str(p):sha(p) for p in paths}
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,inputs=frozen,logs=logs),indent=2))

if __name__=='__main__':main()
