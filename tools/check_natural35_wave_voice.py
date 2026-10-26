"""Compare two independent voices with local and shared waveform storage."""
from pathlib import Path
import argparse
import hashlib
import json
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--modelsim', type=Path, default=Path('D:/altera/14.1/modelsim_ase/win32aloem'))
    ap.add_argument('--primitive', type=Path, default=Path(
        'E:/Program Files/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v'))
    args = ap.parse_args()
    out = ROOT / 'sim_out/wave-voice-resource'
    out.mkdir(parents=True, exist_ok=True)
    files = [ROOT / p for p in (
        'src/natural35/natural35_voice.v', 'src/natural35/natural35_adsr.v',
        'src/natural35/natural35_wave_rom.v', 'src/natural35/natural35_wave_pair.v',
        'src/synth/div16.v', 'sim/tb_natural35_wave_voice.sv')]
    files.append(args.primitive)
    def sha(p):
        return hashlib.sha256(p.read_bytes()).hexdigest()
    hashes = {str(p): sha(p) for p in files + [ROOT / 'rom/natural35_body.hex']}
    cmds = [
        ('library', [args.modelsim / 'vlib.exe', out / 'work']),
        ('compile', [args.modelsim / 'vlog.exe', '-sv', '-work', out / 'work', *files]),
        ('run', [args.modelsim / 'vsim.exe', '-c', '-quiet', '-l', out / 'transcript',
                 '-lib', out / 'work', 'tb_natural35_wave_voice', '-do',
                 'onbreak {quit -f -code 1}; onerror {quit -f -code 1}; run -all; quit -f -code 0'])]
    for label, cmd in cmds:
        with (out / (label + '.log')).open('w') as log:
            subprocess.run(list(map(str, cmd)), cwd=ROOT, stdout=log,
                           stderr=subprocess.STDOUT, check=True)
    log = (out / 'run.log').read_text()
    assert 'PASS paired wave voices:' in log and '** Fatal:' not in log and '** Error:' not in log
    assert all(sha(Path(p)) == h for p, h in hashes.items()), 'Simulation inputs changed'
    (out / 'result.json').write_text(json.dumps(dict(passed=True, hardware_tested=False,
        inputs=hashes, log=log), indent=2), encoding='utf-8')
    print('\n'.join(s for s in log.splitlines() if 'PASS' in s))


if __name__ == '__main__':
    main()
