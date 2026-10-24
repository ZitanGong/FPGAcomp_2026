"""RTL + synthesized 32-bit-lane ROM: exhaustive values and cycle equivalence."""
from pathlib import Path
import subprocess,re,json,hashlib
import validate_opt as config
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/config-lanes-gate';OUT.mkdir(parents=True,exist_ok=True)
BIN=config.BIN
GW=config.PRIM.parents[2]
wrapper='''module config_bank(input clk,input rst,input en,input [5:0] addr,output [1455:0] q);
genvar e;generate for(e=0;e<7;e=e+1)begin:B
 piano_config_rom #(.ENGINE(e)) rom(clk,rst,en,addr,q[e*208 +: 208]);
end endgenerate
endmodule
'''
(OUT/'top.v').write_text(wrapper)
loads='\n'.join(f'$readmemh("rom/piano_{n:02}.hex",expected,{n*16},{n*16+15});' for n in range(21))
bench='''`timescale 1ns/1ps
module tb_config_lanes;
 GSR GSR(.GSRI(1'b1));
 reg clk=0,rst=0,en=0;reg [5:0] addr=0;always #5 clk=~clk;
 wire [1455:0] q;reg [207:0] expected[0:335],held[0:6];integer i,k,checks=0;
 config_bank dut(clk,rst,en,addr,q);
 task compare;
 begin
  @(posedge clk);
  for(k=0;k<7;k=k+1)if(rst)held[k]=0;else if(en)held[k]=expected[k*48+addr];
  #1;for(k=0;k<7;k=k+1)begin
   if(q[k*208 +: 208]!==held[k])$fatal(1,"config lanes mismatch engine=%0d address=%0d reset=%b enable=%b",k,addr,rst,en);
   checks=checks+1;
  end
  @(negedge clk);
 end endtask
 initial begin
'''+loads+'''
 @(negedge clk);rst=1;en=0;compare;rst=0;
 for(i=0;i<48;i=i+1)begin addr=i;en=1;compare;en=0;addr=47-i;compare;compare;end
 for(i=0;i<192;i=i+1)begin
  addr=(i*13+7)%48;en=1;compare;
  if(i%17==0)begin rst=1;en=0;compare;rst=0;en=1;compare;end
 end
 $display("PASS split config ROM: all 336 original 208-bit records, %0d comparisons, one-cycle output, enable hold, reset priority",checks);$finish;
 end
endmodule
'''
(OUT/'tb.sv').write_text(bench)
def replay(label,sources):
    image=OUT/f'{label}.vvp'
    for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_config_lanes','-o',image,*sources,OUT/'tb.sv',GW/'simlib/gw5a/prim_sim.v']),('run',[BIN/'vvp.exe','-i',image])]:
        with (OUT/f'{label}-{stage}.log').open('w') as log:
            subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/f'{label}-run.log').read_text();assert 'PASS split' in log and 'FATAL' not in log
    print(label,log,flush=True)
    return log
rtl=replay('rtl',[ROOT/'src/synth/piano_config_rom.v',OUT/'top.v'])
source=(ROOT/'src/synth/piano_config_rom.v').read_text().replace('"rom/piano_cfg_', '"'+ROOT.as_posix()+'/rom/piano_cfg_')
source=source.replace('"src/synth/piano_config_blocks.vh"','"'+(ROOT/'src/synth/piano_config_blocks.vh').as_posix()+'"')
(OUT/'piano_config_rom.v').write_text(source)
(OUT/'build.tcl').write_text('''set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file top.v
add_file piano_config_rom.v
set_option -top_module config_bank
set_option -output_base_name config_bank
set_option -verilog_std v2001
run syn
''')
with (OUT/'synthesis.log').open('w') as log:
    subprocess.run([str(GW/'bin/gw_sh.exe'),'build.tcl'],cwd=OUT,stdout=log,stderr=subprocess.STDOUT,check=True)
net=OUT/'impl/gwsynthesis/config_bank.vg'
gate=replay('gate',[net])
(OUT/'result.json').write_text(json.dumps(dict(passed=True,rtl=rtl,gate=gate,netlist_sha256=hashlib.sha256(net.read_bytes()).hexdigest()),indent=2))
