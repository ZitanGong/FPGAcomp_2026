"""Check velocity, notes and coordinates from the actual full-build frontend cone."""
import hashlib
import json
import re
from pathlib import Path
from check_touch_velocity_v18 import ROOT, OUT, run
from fast_lut_sim import verified_library


def main():
    source = ROOT/'impl/gwsynthesis/synth21_touch_performance_v17.vg'
    proof = json.loads((ROOT/'sim_out/v17-synthesis-proof.json').read_text())
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    assert digest == proof['netlist_sha256']
    for rel, want in proof['source_sha256'].items():
        assert hashlib.sha256((ROOT/rel).read_bytes()).hexdigest() == want, rel
    text = source.read_text()
    modules = {re.match(r'module (\w+)', m)[1]: m for m in re.findall(r'(?ms)^module \w+ \(.*?^endmodule', text)}
    keep = set()

    def include(name):
        if name in keep:
            return
        keep.add(name)
        for child in modules:
            if child != name and re.search(r'(?m)^\s*'+re.escape(child)+r'\s+\S+\s*\(', modules[name]):
                include(child)

    include('touch_patch_frontend')
    assert {'touch_patch_frontend', 'touch_patch_tracks', 'touch_patch_input', 'touch_patch_detector', 'touch_patch_cover'} <= keep
    parent = modules['touch_patch_frontend']
    tracker = re.search(r'(?s)touch_patch_tracks\s+tracks\s*\((.*?)\);', parent)[1]
    done_net = re.search(r'\.track_done\((\w+)\)', tracker)[1]
    # These duplicated LUTs implement !rst from the same four NOR4 por groups.
    # Validate the actual cone before substituting reset at the extraction edge.
    for n in range(3, 7):
        assert f"defparam progress_px_10_s{n}.INIT=16'h0001;" in modules['top']
    connections = []
    coords = set()
    for direction, width, name in re.findall(r'(?m)^(input|output)\s+(\[[^]]+\]\s+)?(\w+);', parent):
        width = width.strip()
        if name == 'clk':
            signal = 'clk'
        elif name == 'dbg_rst_d':
            signal = 'rst'
        elif name.startswith('progress_px_'):
            driver = re.search(r'(?ms)^\s*LUT4\s+(\w+)\s*\(\s*\.F\('+re.escape(name)+r'\),(.*?)\);', modules['top'])
            assert driver and f"defparam {driver[1]}.INIT=16'h8000;" in modules['top']
            assert re.findall(r'\.I\d\((\w+)\)', driver[2]) == [f'progress_px_10_{i}' for i in [7, 8, 9, 10]]
            signal = '~rst'
        elif name in ['patch_error', 'patch_calibrated', 'patch_notes', 'patch_velocity']:
            signal = dict(patch_error='error', patch_calibrated='calibrated', patch_notes='notes', patch_velocity='velocity')[name]
        elif name.startswith('display_points_'):
            bit = int(name.rsplit('_', 1)[1]);coords.add(bit);signal = f'points[{bit}]'
        else:
            prefix = next((p for p in ['touch_raw_debug', 'touch_ready', 'touch_fault', 'touch_oor', 'touch_fresh'] if name.startswith(p)), None)
            assert prefix, (direction, width, name)
            signal = dict(touch_raw_debug='raw', touch_ready='ready', touch_fault='fault', touch_oor='oor', touch_fresh='fresh')[prefix]+width
        connections.append(f'.{name}({signal})')
    assert coords == {i for i in range(210) if i % 21 not in [0, 10]}
    wrapper = '''module actual_velocity_frontend(input clk,rst,input [1943:0] raw,
input [8:0] ready,fault,fresh,input [107:0] oor,output [209:0] points,
output [20:0] notes,output [167:0] velocity,output [8:0] calibrated,output [2:0] error,output done);
'''
    for bit in set(range(210))-coords:
        wrapper += f'assign points[{bit}]=0;\n'
    wrapper += 'touch_patch_frontend gate('+',\n'.join(connections)+');\n'
    wrapper += f'assign done=gate.{done_net};\nendmodule\n'
    net = OUT/'actual-velocity-frontend.v'
    net.write_text('\n'.join(modules[n] for n in sorted(keep))+'\n'+wrapper)
    expected = json.loads((OUT/'raw-replay.json').read_text())
    assert expected['passed'] and len(expected['records']) == 90
    velocity_file = OUT/'expected-key-velocity.hex'
    velocity_file.write_text(''.join(f'{sum(v << (8*k) for k,v in enumerate(row["key_velocity"])):042x}\n' for row in expected['records']))
    bench = (ROOT/'docs/validation/v17-localpins-20261021/regressions/frontend/tb_actual_frontend.sv').read_text()
    bench = bench.replace('wire [20:0] notes;', 'reg [167:0] expected_velocity[0:89];wire [167:0] velocity;wire [20:0] notes;')
    bench = bench.replace('actual_frontend_wrapper dut(', 'actual_velocity_frontend dut(')
    bench = bench.replace('.points(points),.notes(notes)', '.velocity(velocity),.points(points),.notes(notes)')
    bench = bench.replace('$display("START', '$readmemh("sim_out/touch-velocity-v18/expected-key-velocity.hex",expected_velocity);\n    $display("START')
    bench = bench.replace('if(!done || error!==0', 'if(velocity!==expected_velocity[c])$fatal(1,"gate velocity case=%0d got=%h expected=%h",c,velocity,expected_velocity[c]);\n        if(!done || error!==0')
    bench = bench.replace('190 displayed coordinate bits and all21 audio notes exact', '190 coordinate bits, 21 notes and all 168 per-key velocity bits exact')
    tb = OUT/'tb_actual_velocity_frontend.sv';tb.write_text(bench)
    primitive = verified_library()
    run('gate-frontend', 'tb_actual_frontend', tb, [net], primitive=primitive)
    result = dict(passed=True, hardware_tested=False, cases=90, calibration_commits=64,
                  retained_coordinate_bits=190, notes_bits=21, velocity_bits=168,
                  actual_full_netlist_sha256=digest, included_modules=sorted(keep),
                  library_sha256=hashlib.sha256(primitive.read_bytes()).hexdigest(),
                  test_only_lut_acceleration=True,
                  expected_velocity_sha256=hashlib.sha256(velocity_file.read_bytes()).hexdigest())
    (OUT/'gate-check.json').write_text(json.dumps(result, indent=2)+'\n')


if __name__ == '__main__':
    main()
