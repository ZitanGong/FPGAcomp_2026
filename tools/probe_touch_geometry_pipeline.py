"""Find a logic-only registered geometry implementation; check actual gates."""
from pathlib import Path
import json
import re
import subprocess

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch-performance-v16/geometry-probe'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
GOWIN=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE')


def main():
    RAW.mkdir(exist_ok=True)
    words=[int(x,16)&((1<<20)-1) for x in (ROOT/'rom/touch_xy.hex').read_text().split()]
    assert len(words)==108
    results=[]
    for kind in ['unprotected','preserve','keep','onehot']:
        out=RAW/kind;out.mkdir(exist_ok=True)
        source='''module geometry_probe(input clk,rst,en,input [6:0] ch,output [19:0] q);
'''
        if kind!='onehot':
            source+='`include "'+(ROOT/'src/touch/touch_patch_tables.vh').as_posix()+'"\n'
            source+=('' if kind=='unprotected' else '(* syn_preserve=1 *) ')+'reg [20:0] xy_q;\n'
            if kind=='keep':
                source+='(* syn_keep=1 *) wire [20:0] decoded=patch_xy(ch);\n'
                expr='decoded'
            else:expr='patch_xy(ch)'
            source+=f'always @(posedge clk)if(rst)xy_q<=0;else if(en)xy_q<={expr};\nassign q=xy_q[19:0];\n'
        else:
            source+='(* syn_keep=1 *) wire [107:0] sel;\ngenvar i;generate for(i=0;i<108;i=i+1)begin assign sel[i]=ch==i;end endgenerate\n'
            source+='(* syn_keep=1 *) wire [19:0] decoded;\n'
            for bit in range(20):
                mask=sum(1<<i for i,w in enumerate(words) if w>>bit&1)
                source+=f"assign decoded[{bit}]=|(sel & 108'h{mask:027x});\n"
            source+='(* syn_preserve=1 *) reg [19:0] xy_q;\nalways @(posedge clk)if(rst)xy_q<=0;else if(en)xy_q<=decoded;\nassign q=xy_q;\n'
        source+='endmodule\n';(out/'probe.v').write_text(source,encoding='utf-8')
        tcl='''set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file probe.v
set_option -top_module geometry_probe
set_option -verilog_std v2001
set_option -output_base_name geometry_probe
run syn
'''
        (out/'synth.tcl').write_text(tcl,encoding='utf-8')
        with (out/'synthesis.log').open('w',encoding='utf-8') as log:
            subprocess.run([str(GOWIN/'bin/gw_sh.exe'),'synth.tcl'],cwd=out,stdout=log,stderr=subprocess.STDOUT,check=True)
        net=out/'impl/gwsynthesis/geometry_probe.vg';data=net.read_text(encoding='utf-8')
        brams=len(re.findall(r'(?m)^\s*(?:pROM|SP|SPX9|SDPB)\s+\w+\s*\(',data))
        bench='''`timescale 1ns/1ps
module tb_geo;GSR GSR(.GSRI(1'b1));reg clk=0,rst=1,en=0;reg [6:0] ch=0;always #5 clk=~clk;
wire [19:0] q;reg [20:0] mem[0:107];reg [19:0] expected=0;integer i;
geometry_probe dut(clk,rst,en,ch,q);
initial begin $readmemh("'''+(ROOT/'rom/touch_xy.hex').as_posix()+'''",mem);repeat(4)@(negedge clk);rst=0;
for(i=0;i<512;i=i+1)begin
 ch=(i*29+7)%128;en=i%5!=0;
 if(en)expected=ch<108 ? mem[ch][19:0] : 20'd0;
 @(posedge clk);#1;if(q!==expected)$fatal(1,"geometry mismatch ch=%d en=%b got=%h expected=%h",ch,en,q,expected);
 @(negedge clk);
end
$display("PASS registered geometry all128 channels,512 enabled/held reads");$finish;end endmodule
'''
        (out/'tb.sv').write_text(bench,encoding='utf-8');image=out/'gate.vvp'
        commands=[('compile',[ICARUS/'iverilog.exe','-g2012','-s','tb_geo','-o',image,net,out/'tb.sv',GOWIN/'simlib/gw5a/prim_sim.v']),('replay',[ICARUS/'vvp.exe',image])]
        rc=0
        for phase,command in commands:
            with (out/f'{phase}.log').open('w',encoding='utf-8') as log:
                p=subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT)
            rc=p.returncode
            if rc:break
        result=dict(kind=kind,block_rams=brams,passed=rc==0)
        print(result,flush=True);results.append(result)
    (RAW/'results.json').write_text(json.dumps(results,indent=2)+'\n',encoding='utf-8')


if __name__=='__main__':main()
