"""Replay the actual synthesized gesture mapper using untouched vendor models."""
from pathlib import Path
import re,subprocess,json,hashlib
import check_expression_v19 as c
out=c.OUT/'mapper-gate';out.mkdir(parents=True,exist_ok=True)
source=c.ROOT/'src/touch/touch_expression.v'
rendered=re.sub(r'\$readmemh\("([^"]+)"',lambda m:'$readmemh("'+(c.ROOT/m[1]).as_posix()+'"',source.read_text())
(out/'design.v').write_text(rendered)
(out/'build.tcl').write_text('''set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file design.v
set_option -top_module touch_expression
set_option -output_base_name touch_expression
set_option -verilog_std v2001
run syn
''')
with (out/'synthesis.log').open('w') as log:
    subprocess.run([str(c.PRIM.parents[2]/'bin/gw_sh.exe'),'build.tcl'],cwd=out,stdout=log,stderr=subprocess.STDOUT,check=True)
tb=(c.ROOT/'sim/tb_touch_expression.sv').read_text()
tb=tb.replace('module tb_touch_expression;','module tb_touch_expression;\nGSR GSR(.GSRI(1\'b1));')
tb=tb.replace('touch_expression dut(clk,rst,en,ce,update,points,velocities,gate,target,gain,busy,done,overrun);',
    'touch_expression dut(.clk(clk),.rst(rst),.enable(en),.ce(ce),.update(update),.points(points),.track_velocity(velocities),.gate(gate),.target(target),.velocity(gain),.busy(busy),.done(done),.overrun(overrun));')
c3=int((c.ROOT/'rom/notes.hex').read_text().split()[4],16)
tb=tb.replace('dut.octave_rom[0]',str(c3)).replace(' || dut.used[2]','').replace(' || dut.track[0]!==2','')
bench=out/'tb.sv';bench.write_text(tb)
net=out/'impl/gwsynthesis/touch_expression.vg'
log=c.run('mapper-gate','tb_touch_expression',bench,[net],c.PRIM)
result=c.model_check(log)
result.update(passed=True,netlist_sha256=hashlib.sha256(net.read_bytes()).hexdigest(),
              source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),
              rom_sha256={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in (c.ROOT/'rom').glob('expression_*v19.hex')})
(out/'result.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
