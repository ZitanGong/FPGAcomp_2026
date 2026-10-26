from pathlib import Path
import argparse
import hashlib
import json
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / 'sim_out/resource-opt-base'
OUT = ROOT / 'sim_out/voice-bend-resource'
BIN = Path('D:/altera/14.1/modelsim_ase/win32aloem')


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    ap = argparse.ArgumentParser(description='Compare optimized and original voice RTL cycle by cycle')
    ap.add_argument('--baseline', type=Path, default=BASE)
    ap.add_argument('--modelsim', type=Path, default=BIN)
    args = ap.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    baseline = args.baseline / 'src/natural35/natural35_voice.v'
    reference = OUT / 'reference_voice.v'
    reference.write_text(baseline.read_text(encoding='utf-8').replace('module natural35_voice #(', 'module reference_voice #(', 1), encoding='utf-8')
    files = [reference, ROOT / 'src/natural35/natural35_voice.v',
             ROOT / 'src/natural35/natural35_adsr.v', ROOT / 'src/natural35/natural35_divbank.v',
             ROOT / 'src/natural35/natural35_wave_rom.v', ROOT / 'src/synth/div16.v',
             ROOT / 'sim/tb_voice_bend_resource.sv']
    inputs = {str(p): sha(p) for p in files + [baseline, ROOT / 'rom/natural35_body.hex']}
    library = OUT / 'work'
    commands = [('library', [args.modelsim / 'vlib.exe', library]),
                ('compile', [args.modelsim / 'vlog.exe', '-sv', '-work', library, *files]),
                ('run', [args.modelsim / 'vsim.exe', '-c', '-quiet', '-l', OUT / 'transcript', '-lib', library, 'tb_voice_bend_resource',
                         '-do', 'onbreak {quit -f -code 1}; onerror {quit -f -code 1}; run -all; quit -f -code 0'])]
    for name, command in commands:
        with (OUT / (name + '.log')).open('w') as log:
            subprocess.run(list(map(str, command)), cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, check=True)
    log = (OUT / 'run.log').read_text()
    assert 'PASS voice bend resource:' in log and '** Fatal:' not in log and '** Error:' not in log, log
    assert all(sha(Path(p)) == h for p, h in inputs.items())
    result = dict(passed=True, hardware_tested=False, bitstream_generated=False,
                  baseline_dir=str(args.baseline.resolve()), inputs=inputs, log=log)
    (OUT / 'result.json').write_text(json.dumps(result, indent=2))
    print(log)


if __name__ == '__main__':
    main()
