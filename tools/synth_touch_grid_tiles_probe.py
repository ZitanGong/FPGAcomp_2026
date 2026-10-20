"""Measure resources of the pixel-verified tiled renderer in an isolated project."""
import hashlib
import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
PROBE = ROOT/'sim_out/touch-patches-v15/grid-tiles-probe'
OUT = ROOT/'sim_out/v15tiles_syn'


def main():
    check = json.loads((PROBE/'check.json').read_text())
    source = PROBE/'touch_xy_view.v'
    assert check['passed'] and hashlib.sha256(source.read_bytes()).hexdigest() == check['source_sha256']
    OUT.mkdir(parents=True, exist_ok=True)
    text = re.sub(r'\$readmemh\("([^"]+)"',
                  lambda m: '$readmemh("'+(ROOT/m[1]).as_posix()+'"', source.read_text())
    (OUT/'touch_xy_view.v').write_text(text)
    (OUT/'top.v').write_text('''module tilegrid_probe(
        input clk,input rst,input [13:0] x,input [13:0] y,
        input [209:0] points,input [11:0] status,
        output [23:0] color,output region);
        touch_xy_view #(.MAX_TOUCH(10)) render(.clk(clk),.rst(rst),.x(x),.y(y),
            .points(points),.status(status),.color(color),.region(region));
        endmodule
''')
    tcl = OUT/'synth.tcl'
    tcl.write_text('''set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file touch_xy_view.v
add_file top.v
set_option -top_module tilegrid_probe
set_option -verilog_std v2001
set_option -output_base_name tilegrid_probe
run syn
''')
    with (OUT/'synthesis.log').open('w') as log:
        subprocess.run(['C:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe', str(tcl)],
                       cwd=OUT, stdout=log, stderr=subprocess.STDOUT, check=True)
    print('Synthesis completed:', OUT)
    bench = (ROOT/'sim/tb_touch_patch_video.sv').read_text().replace(
        'touch_xy_view #(.MAX_TOUCH(10)) dut', 'tilegrid_probe dut')
    (OUT/'tb_gate.sv').write_text(bench)
    image = OUT/'gate.vvp'
    icarus = ROOT.parent/'tmp/piano-iverilog/bin'
    netlist = OUT/'impl/gwsynthesis/tilegrid_probe.vg'
    for suffix, command in [
        ('compile', [icarus/'iverilog.exe', '-g2012', '-s', 'tb_touch_patch_video', '-o', image,
                     netlist, 'C:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v', OUT/'tb_gate.sv']),
        ('replay', [icarus/'vvp.exe', image])]:
        with (OUT/f'gate-{suffix}.log').open('w') as log:
            subprocess.run(list(map(str,command)), cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, check=True)
    assert 'PASS 691200 pixels' in (OUT/'gate-replay.log').read_text()
    (OUT/'gate-check.json').write_text(json.dumps(dict(passed=True, pixels=691200,
        netlist_sha256=hashlib.sha256(netlist.read_bytes()).hexdigest(),
        source_sha256=check['source_sha256'], pipeline_cycles=8), indent=2)+'\n')
    print('PASS synthesized tiled renderer: 691200 pixels', flush=True)


if __name__ == '__main__':
    main()
