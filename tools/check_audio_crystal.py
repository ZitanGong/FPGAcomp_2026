"""Check the real Gowin PLL model, I2S cadence and equal-tempered FCW tables.

Requires Python 3, Icarus 12 and the Gowin GW5A simulation library.
Set IVERILOG_BIN and GOWIN_PRIM; no board programming is performed.
"""
from pathlib import Path
import hashlib
import json
import math
import os
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'sim_out/pitch-fix'

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    binary = os.environ.get('IVERILOG_BIN')
    iv = str(Path(binary) / 'iverilog.exe') if binary else shutil.which('iverilog')
    vv = str(Path(binary) / 'vvp.exe') if binary else shutil.which('vvp')
    prim = Path(os.environ['GOWIN_PRIM'])
    if not iv or not vv or not prim.is_file():
        raise SystemExit('Set IVERILOG_BIN and GOWIN_PRIM to installed tools.')
    files = [ROOT / p for p in ('sim/tb_audio_crystal.sv',
             'src/hdmi/gowin_pll_hdmi.v', 'src/audio/i2s_tx.v')]
    tables = [ROOT / 'rom/natural35_fcw.hex', ROOT / 'rom/expression_octave_v19.hex']
    sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
    frozen = {str(p): sha(p) for p in files + tables + [prim]}
    for stage, command in [('compile', [iv, '-g2012', '-s', 'tb_audio_crystal',
                            '-o', str(OUT / 'clock.vvp'), *map(str, files), str(prim)]),
                           ('run', [vv, str(OUT / 'clock.vvp')])]:
        with (OUT / ('clock-' + stage + '.log')).open('w') as log:
            subprocess.run(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, check=True)
    log = (OUT / 'clock-run.log').read_text()
    assert 'PASS audio crystal' in log and 'FATAL' not in log
    fs = 52500000 / 1024
    words = [int(x, 16) for x in tables[0].read_text().split()]
    scale = (0, 2, 4, 5, 7, 9, 11)
    results = []
    for i, word in enumerate(words[:35]):
        midi = 36 + 12 * (i // 7) + scale[i % 7]
        expected = 440 * 2 ** ((midi - 69) / 12)
        nominal = word * fs / 2 ** 32
        cents = 1200 * math.log2(nominal / expected)
        assert abs(cents) < .01, (i, cents)
        results.append(dict(key=i, midi=midi, nominal_hz=nominal, error_cents=cents))
    assert frozen == {str(p): sha(p) for p in files + tables + [prim]}
    result = dict(passed=True, hardware_tested=False, sample_rate_hz=fs,
                  clock_log=log, pitches=results, inputs=frozen)
    (OUT / 'clock-result.json').write_text(json.dumps(result, indent=2))
    print(log.strip())
    print('PASS 35 fixed-key FCWs: maximum error %.6f cents' %
          max(abs(p['error_cents']) for p in results))

if __name__ == '__main__':
    main()
