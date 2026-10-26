"""Run the production whole-system regression with the installed ModelSim."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'sim_out/resource-whole'
MSIM = Path('D:/altera/14.1/modelsim_ase/win32aloem')
PRIM = Path('E:/Program Files/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(cmd, label):
    with (OUT / (label + '.log')).open('w') as log:
        subprocess.run([str(x) for x in cmd], cwd=ROOT, stdout=log,
                       stderr=subprocess.STDOUT, check=True)


def fast38():
    folder = ROOT / 'sim_out/config-resource-eq'
    proof_file = folder / 'result.json'
    proof = json.loads(proof_file.read_text())
    assert proof['passed'] and not proof['hardware_tested']
    for file, digest in proof['inputs'].items():
        assert sha(Path(file)) == digest, f'Config proof is stale: {file}'
    source = ROOT / 'src/natural35/natural38_config_rom.v'
    expected = folder / 'expected.hex'
    assert str(source) in proof['inputs'] and str(expected) in proof['inputs']
    words = expected.read_text().split()
    assert len(words) == 7 * 128
    model = OUT / 'natural38_config_rom_model.v'
    text = ('module natural38_config_rom #(parameter ENGINE=0)'
            '(input clk,rst,en,input[6:0]addr,output reg[207:0]q);\n'
            'reg[207:0]mem[0:127];\ngenerate\n')
    for eng in range(7):
        text += f'if(ENGINE=={eng})begin initial begin\n'
        for i in range(128):
            text += f"mem[{i}]=208'h{words[eng*128+i]};\n"
        text += 'end end\n'
    text += ('endgenerate\nalways @(posedge clk)if(rst)q<=0;'
             'else if(en)q<=mem[addr];\nendmodule\n')
    model.write_text(text)
    return model, {str(proof_file): sha(proof_file),
                   **proof['inputs'], str(model): sha(model)}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--fast-config38', action='store_true')
    p.add_argument('--compile-only', action='store_true')
    args = p.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    sources = sorted((ROOT / 'src').rglob('*.v'))
    extras = {}
    model = None
    if args.fast_config38:
        model, extras = fast38()
    actual = [model if model and f.name == 'natural38_config_rom.v' else f
              for f in sources]
    bench = ROOT / 'sim/tb_natural35_whole.sv'
    frozen = {str(f): sha(f) for f in sources + [PRIM, bench, Path(__file__)] +
              sorted((ROOT / 'src').rglob('*.vh')) +
              sorted((ROOT / 'rom').glob('*.hex'))}
    frozen.update(extras)
    (OUT / 'inputs.json').write_text(json.dumps(frozen, indent=2))
    started = time.time()
    result = dict(passed=False, status='running', inputs=frozen,
                  fast_config38=args.fast_config38, hardware_tested=False)
    result_path = OUT / 'result.json'
    result_path.write_text(json.dumps(result, indent=2))
    work = OUT / 'work'
    if not work.exists():
        run([MSIM / 'vlib.exe', work], 'vlib')
    run([MSIM / 'vlog.exe', '-quiet', '-sv', '-work', work,
         '+incdir+' + str(ROOT), PRIM, *actual, bench], 'compile')
    if not args.compile_only:
        run([MSIM / 'vsim.exe', '-c', '-quiet', '-novopt', '-lib', work,
             'tb_natural35_whole', '-do',
             'onbreak {quit -f -code 1}; onerror {quit -f -code 1}; '
             'run -all; quit -f -code 0'], 'run')
        log = (OUT / 'run.log').read_text(errors='replace')
        assert 'PASS natural35 whole' in log and '** Fatal' not in log, log[-4000:]
        assert 'PASS FX integrated bypass' in log, log[-4000:]
        result['passed'] = True
        result['log'] = log
        print('\n'.join(line for line in log.splitlines() if 'PASS ' in line))
    assert all(sha(Path(file)) == digest for file, digest in frozen.items()), \
        'A source/proof input changed during the regression; rerun after freeze'
    result['status'] = 'compiled' if args.compile_only else 'passed'
    result['seconds'] = round(time.time() - started, 2)
    result_path.write_text(json.dumps(result, indent=2))
    print(f'Whole-system {result["status"]} in {result["seconds"]} s; {result_path}')


if __name__ == '__main__':
    main()
