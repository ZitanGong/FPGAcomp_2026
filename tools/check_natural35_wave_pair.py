from pathlib import Path
import argparse
import hashlib
import json
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--modelsim', type=Path, default=Path('D:/altera/14.1/modelsim_ase/win32aloem'))
    args = parser.parse_args()
    out = ROOT / 'sim_out/wave-pair-resource'
    out.mkdir(parents=True, exist_ok=True)
    prim = Path('E:/Program Files/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')
    files = [ROOT / 'src/natural35/natural35_wave_rom.v',
             ROOT / 'src/natural35/natural35_wave_pair.v',
             ROOT / 'sim/tb_natural35_wave_pair.sv', prim]
    hashes = {str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in files + [ROOT / 'rom/natural35_body.hex']}
    commands = [
        ('library', [args.modelsim / 'vlib.exe', out / 'work']),
        ('compile', [args.modelsim / 'vlog.exe', '-sv', '-work', out / 'work', *files]),
        ('run', [args.modelsim / 'vsim.exe', '-c', '-quiet', '-l', out / 'transcript',
                 '-lib', out / 'work', 'tb_natural35_wave_pair',
                 '-do', 'onerror {quit -code 1}; run -all; quit -code 0'])]
    for name, cmd in commands:
        with (out / (name + '.log')).open('w') as log:
            subprocess.run(list(map(str, cmd)), cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, check=True)
    log = (out / 'run.log').read_text()
    assert 'PASS wave pair:' in log and '** Fatal:' not in log and '** Error:' not in log, log
    assert all(hashlib.sha256(Path(p).read_bytes()).hexdigest() == h for p, h in hashes.items())
    (out / 'result.json').write_text(json.dumps(dict(passed=True, hardware_tested=False,
        bitstream_generated=False, inputs=hashes, log=log), indent=2))
    print(log)


if __name__ == '__main__':
    main()
