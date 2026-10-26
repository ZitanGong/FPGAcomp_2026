"""Short packet-boundary baseline/candidate reproduction of whole score routing."""
from pathlib import Path
import hashlib
import json
import subprocess
import re
import check_resource_whole

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'sim_out/resource-score-diag'
MSIM = Path('D:/altera/14.1/modelsim_ase/win32aloem')
PRIM = Path('E:/Program Files/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    template = (ROOT / 'sim/tb_natural35_whole.sv').read_text()
    template = template.replace('integer count=0,t;',
        'integer count=0,t; reg[7:0]byte_data=0;reg byte_valid=0;')
    template = re.sub(r'task byte_tx\(input\[7:0\]b\);.*?endtask',
        '''task byte_tx(input[7:0]b);begin
@(negedge dut.clk);byte_data=b;byte_valid=1;
@(negedge dut.clk);byte_valid=0;@(negedge dut.clk);
end endtask''', template, flags=re.S)
    template = template.replace('initial begin\nforce dut.display_points',
        '''initial begin
dut.por=16'd4;
force dut.performance_link.u_ble.rx_byte=byte_data;
force dut.performance_link.u_ble.rx_byte_valid=byte_valid;
force dut.display_points''')
    template = template.replace('if(fx_count<1000 ||', 'if(fx_count<100 ||')
    template = template.replace('$fatal(1,"score route timbre%0d",t);',
        '''$fatal(1,"score route timbre%0d auto=%b song=%b paused=%b requests=%h extra=%h remote=%h expr=%b full=%h bad=%d",t,
dut.auto_mode,dut.song_sel,dut.paused,dut.matrix_requests,dut.u_core.extra_gate,
dut.matrix_remote,dut.expression_mode,dut.full_song_gate,dut.ble_bad);''')
    bench = OUT / 'tb.sv'
    bench.write_text(template)
    model38, proof38 = check_resource_whole.fast38()
    result = dict(passed=False, description='Direct UART decoded-byte boundary, real CRC parser; shortened power-on reset', cases={})
    for label, source_root in [('baseline', ROOT / 'sim_out/resource-opt-base'),
                               ('candidate', ROOT)]:
        folder = OUT / label
        folder.mkdir(exist_ok=True)
        work = folder / 'work'
        sources = sorted((source_root / 'src').rglob('*.v'))
        frozen = {str(f): sha(f) for f in sources + [bench, PRIM]}
        frozen.update(proof38)
        actual = [model38 if f.name == 'natural38_config_rom.v' else f
                  for f in sources]
        def run(cmd, stage):
            with (folder / (stage + '.log')).open('w') as log:
                return subprocess.run(list(map(str, cmd)), cwd=ROOT,
                    stdout=log, stderr=subprocess.STDOUT).returncode
        if not work.exists():
            assert run([MSIM / 'vlib.exe', work], 'library') == 0
        assert run([MSIM / 'vlog.exe', '-sv', '-quiet', '-work', work,
                    '+incdir+' + str(source_root), *actual, PRIM, bench], 'compile') == 0
        code = run([MSIM / 'vsim.exe', '-c', '-quiet', '-novopt', '-lib', work,
                    'tb_natural35_whole', '-do',
                    'onbreak {quit -f -code 1}; onerror {quit -f -code 1}; run -all; quit -f -code 0'], 'run')
        log = (folder / 'run.log').read_text(errors='replace')
        assert all(sha(Path(f)) == digest for f, digest in frozen.items())
        result['cases'][label] = dict(exit_code=code, inputs=frozen, log=log)
        (OUT / 'result.json').write_text(json.dumps(result, indent=2))
        print(label, '\n'.join(line for line in log.splitlines() if 'PASS' in line or '** Fatal' in line), flush=True)
    result['passed'] = all(case['exit_code'] == 0 and 'PASS natural35 whole' in case['log']
                           for case in result['cases'].values())
    (OUT / 'result.json').write_text(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
