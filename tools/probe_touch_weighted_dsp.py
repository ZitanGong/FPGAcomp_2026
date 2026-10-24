"""Check unsigned Q8 centroid products in explicit signed-positive DSP stages."""
from pathlib import Path
import json
import subprocess
import re

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/touch-performance-v16/weighted-dsp-probe'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
GOWIN=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE')


def main():
    OUT.mkdir(exist_ok=True)
    code='''module weighted_product(input clk,rst,en,input [15:0] w,input [9:0] x,y,
output [25:0] qx,qy);
(* syn_dspstyle="dsp",syn_preserve=1 *) reg signed [27:0] px,py;
always @(posedge clk)begin
 if(rst)begin px<=0;py<=0;end
 else if(en)begin
  px<=$signed({1'b0,w})*$signed({1'b0,x});
  py<=$signed({1'b0,w})*$signed({1'b0,y});
 end
end
assign qx=px[25:0];assign qy=py[25:0];endmodule
'''
    (OUT/'product.v').write_text(code,encoding='utf-8')
    (OUT/'synth.tcl').write_text('''set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file product.v
set_option -top_module weighted_product
set_option -verilog_std v2001
set_option -output_base_name weighted_product
run syn
''',encoding='utf-8')
    with (OUT/'synthesis.log').open('w',encoding='utf-8') as log:
        subprocess.run([str(GOWIN/'bin/gw_sh.exe'),'synth.tcl'],cwd=OUT,stdout=log,stderr=subprocess.STDOUT,check=True)
    net=OUT/'impl/gwsynthesis/weighted_product.vg'
    bench='''`timescale 1ns/1ps
module tb_product;GSR GSR(.GSRI(1'b1));reg clk=0,rst=1,en=0;always #5 clk=~clk;
reg [15:0] w=0;reg [9:0] x=0,y=0;wire [25:0] qx,qy;reg [31:0] ex=0,ey=0;
integer i,checks=0;weighted_product dut(clk,rst,en,w,x,y,qx,qy);
task compare;begin
 if(en)begin ex=w*x;ey=w*y;end
 @(posedge clk);#1;if(qx!==ex[25:0] || qy!==ey[25:0])$fatal(1,"DSP product mismatch w=%d x=%d y=%d got=%d/%d expected=%d/%d",w,x,y,qx,qy,ex,ey);
 checks=checks+1;@(negedge clk);
end endtask
initial begin repeat(4)@(negedge clk);rst=0;
 for(i=0;i<65536;i=i+1)begin w=i;x=(i*137)&1023;y=(i*61+23)&1023;en=1;compare;end
 for(i=0;i<262144;i=i+1)begin w=(i>>10)<<8;x=i&1023;y=1023-x;en=1;compare;end
 for(i=0;i<4096;i=i+1)begin w=(i*29)&65535;x=i&1023;y=(i*97)&1023;en=i%3!=0;compare;end
 $display("PASS %0d weighted DSP pairs: all65536 Q8 weights, all256x1024 byte/geometry products, signed-positive bounds and enable hold",checks);$finish;
end endmodule
'''
    (OUT/'tb.sv').write_text(bench,encoding='utf-8');image=OUT/'gate.vvp'
    for phase,cmd in [('compile',[ICARUS/'iverilog.exe','-g2012','-s','tb_product','-o',image,net,OUT/'tb.sv',GOWIN/'simlib/gw5a/prim_sim.v']),('replay',[ICARUS/'vvp.exe',image])]:
        with (OUT/f'{phase}.log').open('w',encoding='utf-8') as log:
            subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/'replay.log').read_text(encoding='utf-8');assert 'PASS ' in log
    print(log.strip(),flush=True)
    (OUT/'check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,pairs=331776),indent=2)+'\n',encoding='utf-8')


if __name__=='__main__':main()
