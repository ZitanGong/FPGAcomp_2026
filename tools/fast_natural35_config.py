"""Verify a simulation-only parameter ROM against every synthesized truth table.
Never include the model in a Gowin build.
"""
from pathlib import Path
import json,hashlib,subprocess
import fast_lut_sim
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/natural35-config-proof'
BIN=ROOT.parents[1]/'tmp/iverilog12/app/bin'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def inputs():
    paths=[ROOT/'src/natural35/natural35_config_rom.v',ROOT/'src/natural35/natural35_config_blocks.vh',Path(__file__)]+list((ROOT/'rom').glob('natural35_piano_*.hex'))
    return {str(p.relative_to(ROOT)):sha(p) for p in paths}
def verified_model():
    data=json.loads((OUT/'result.json').read_text());model=OUT/'model.v'
    assert data['passed'] and data['inputs']==inputs() and data['model_sha256']==sha(model)
    return model
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    model='module natural35_config_rom #(parameter ENGINE=0)(input clk,rst,en,input[5:0]addr,output reg[207:0]q);\nreg[207:0]mem[0:63];\ngenerate\n'
    for e in range(9):model+=f'if(ENGINE=={e})begin initial $readmemh("rom/natural35_piano_{e:02}.hex",mem);end\n'
    model+='endgenerate\nalways @(posedge clk)if(rst)q<=0;else if(en)q<=mem[addr];\nendmodule\n'
    (OUT/'model.v').write_text(model)
    (OUT/'reference.v').write_text(model.replace('module natural35_config_rom','module reference_config'))
    bench='''`timescale 1ns/1ps
module tb;GSR GSR(.GSRI(1'b1));reg clk=0,rst=1,en=0;reg[5:0]addr=0;always #10 clk=~clk;
wire[1871:0]a,b;genvar e;generate for(e=0;e<9;e=e+1)begin
natural35_config_rom #(.ENGINE(e)) actual(clk,rst,en,addr,a[e*208+:208]);
reference_config #(.ENGINE(e)) expected(clk,rst,en,addr,b[e*208+:208]);end endgenerate
integer i;
initial begin
 for(i=0;i<1024;i=i+1)begin @(negedge clk);rst=i<4 || i==512;en=i<256 || (i%3!=0);addr=i%64;
 @(posedge clk);#1;if(a!==b)$fatal(1,"config mismatch cycle %0d",i);end
 $display("PASS natural35 config: all 9 engines x 64 addresses, reset, enable and hold");$finish;end
endmodule
'''
    (OUT/'tb.sv').write_text(bench)
    cmds=[[BIN/'iverilog.exe','-g2012','-s','tb','-o',OUT/'test.vvp',ROOT/'src/natural35/natural35_config_rom.v',OUT/'reference.v',OUT/'tb.sv',fast_lut_sim.verified_library()], [BIN/'vvp.exe',OUT/'test.vvp']]
    for i,cmd in enumerate(cmds):
        with (OUT/f'{i}.log').open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/'1.log').read_text();assert 'PASS natural35 config' in log
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=inputs(),model_sha256=sha(OUT/'model.v'),log=log),indent=2))
    print(log)
if __name__=='__main__':main()
