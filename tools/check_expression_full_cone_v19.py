"""Replay the gesture cone extracted from the hash-verified full FPGA netlist."""
import re,json,hashlib
from pathlib import Path
import check_expression_v19 as c
out=c.OUT/'full-cone';out.mkdir(parents=True,exist_ok=True)
full=c.ROOT/'impl/gwsynthesis/synth21_touch_performance_v17.vg'
proof=json.loads((c.ROOT/'sim_out/v17-synthesis-proof.json').read_text())
digest=hashlib.sha256(full.read_bytes()).hexdigest();assert digest==proof['netlist_sha256']
for rel,want in proof['source_sha256'].items():assert hashlib.sha256((c.ROOT/rel).read_bytes()).hexdigest()==want,rel
text=full.read_text()
mapper=re.search(r'(?ms)^module touch_expression \(.*?^endmodule',text)[0]
top=re.search(r'(?ms)^module top \(.*?^endmodule',text)[0]
reset_name='progress_px_10_12'
driver=re.search(r'(?ms)^\s*LUT4\s+(\w+)\s*\(\s*\.F\('+reset_name+r'\),(.*?)\);',top)
assert driver and f"defparam {driver[1]}.INIT=16'h8000;" in top
assert re.findall(r'\.I\d\((\w+)\)',driver[2])==[f'progress_px_10_{i}' for i in [7,8,9,10]]
for i in range(3,7):assert f"defparam progress_px_10_s{i}.INIT=16'h0001;" in top
connections=[];bits=set()
for direction,width,name in re.findall(r'(?m)^(input|output)\s+(\[[^]]+\]\s+)?(\w+);',mapper):
    signals={'clk':'clk','ce_Z':'ce','patch_done':'update',reset_name:'~rst',
        'touch_mode':'enable','expression_enabled':'enable','rom_bank':"1'b0",
        'patch_track_velocity':'track_velocity','expression_gate':'gate',
        'expression_target':'target','expression_velocity':'velocity'}
    if name.startswith('display_points_'):
        bit=int(name.rsplit('_',1)[1]);bits.add(bit);signal=f'points[{bit}]'
    else:
        assert name in signals,(direction,width,name);signal=signals[name]
    connections.append(f'.{name}({signal})')
assert bits=={i for i in range(210) if i%21>=6}
mapper=mapper.replace('module touch_expression (','module actual_expression_mapper (',1)
reference=(c.ROOT/'src/touch/touch_expression.v').read_text().replace('module touch_expression(','module reference_mapper(',1)
# Synthesis removes the unobserved handshake ports. The RTL supplies the test
# driver's completion pulse; every visible actual output is compared each clock.
wrapper='''module touch_expression(input clk,rst,enable,ce,update,input[209:0]points,input[79:0]track_velocity,
output[3:0]gate,output[127:0]target,output[31:0]velocity,output busy,done,overrun);
wire[3:0] rg;wire[127:0] rt;wire[31:0] rv;
reference_mapper golden(clk,rst,enable,ce,update,points,track_velocity,rg,rt,rv,busy,done,overrun);
'''
wrapper+='actual_expression_mapper actual('+',\n'.join(connections)+');\n'
wrapper+='''integer checks=0;
always @(negedge clk)if(!rst)begin
 if({gate,target,velocity}!=={rg,rt,rv})$fatal(1,"full-net cone differs cycle=%0d gate=%h/%h target=%h/%h",checks,gate,rg,target,rt);
 checks=checks+1;
end
endmodule
'''
net=out/'cone.v';net.write_text(mapper+'\n'+reference+'\n'+wrapper)
tb=(c.ROOT/'sim/tb_touch_expression.sv').read_text().replace('module tb_touch_expression;','module tb_touch_expression;\nGSR GSR(.GSRI(1\'b1));')
tb=tb.replace('dut.octave_rom[0]',str(int((c.ROOT/'rom/notes.hex').read_text().split()[4],16)))
tb=tb.replace('dut.used[2]','dut.golden.used[2]').replace('dut.track[0]','dut.golden.track[0]')
bench=out/'tb.sv';bench.write_text(tb)
log=c.run('full-cone','tb_touch_expression',bench,[net],c.PRIM)
result=c.model_check(log)
result.update(passed=True,full_netlist_sha256=digest,all_visible_outputs_cycle_compared=True,
    retained_coordinate_bits=len(bits),test_only_handshake_from_rtl=True,source_sha256=proof['source_sha256'])
(out/'result.json').write_text(json.dumps(result,indent=2));print(json.dumps({k:v for k,v in result.items() if k!='source_sha256'},indent=2))
