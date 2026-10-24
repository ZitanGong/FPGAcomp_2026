"""Test-only piano parameter ROM model, exhaustively checked against vendor RTL.

Never used for synthesis. Invalid addresses/control values fail rather than
inventing values. The installed vendor library and hardware sources are intact.
"""
from pathlib import Path
import hashlib,json,subprocess
import check_expression_v19 as c
OUT=c.ROOT/'sim_out/touch-expression-v19/fast-config'
HELPER=Path(__file__)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def inputs():
    paths=[HELPER,c.ROOT/'src/synth/piano_config_rom.v',c.ROOT/'src/synth/piano_config_blocks.vh',c.PRIM]
    paths += [c.ROOT/f'rom/piano_{i:02}.hex' for i in range(21)]
    return {str(p):sha(p) for p in paths}
def verified_model():
    result=json.loads((OUT/'result.json').read_text())
    assert result['passed'] and result['inputs']==inputs(),'Rerun fast_config_sim.py after changing inputs.'
    model=OUT/'piano_config_rom.v';assert sha(model)==result['model_sha256']
    return model
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    loads='\n'.join(f'if(ENGINE=={e})begin\n'+ '\n'.join(f'$readmemh("rom/piano_{e*3+k:02}.hex",mem,{k*16},{k*16+15});' for k in range(3))+'\nend' for e in range(7))
    model='''module piano_config_rom #(parameter ENGINE=0)(input clk,rst,en,input[5:0]addr,output reg[207:0]q);
reg[207:0]mem[0:47];
initial begin
'''+loads+'''
end
always @(posedge clk)begin
 if(rst!==1'b0 && rst!==1'b1)$fatal(1,"Unknown config ROM reset");
 if(rst)q<=0;
 else begin
  if(en!==1'b0 && en!==1'b1)$fatal(1,"Unknown config ROM enable outside reset");
  if(en)begin
  if((^addr)===1'bx || addr>=48)$fatal(1,"Invalid config ROM address %h",addr);
  q<=mem[addr];
  end
 end
end
endmodule
'''
    path=OUT/'piano_config_rom.v';path.write_text(model)
    renamed=OUT/'fast.v';renamed.write_text(model.replace('module piano_config_rom','module fast_config_rom',1))
    bench='''`timescale 1ns/1ps
module tb;
GSR GSR(.GSRI(1'b1));reg clk=0,rst=1,en=0;reg[5:0]addr=0;always #5 clk=~clk;
wire[1455:0]a,b;genvar e;generate for(e=0;e<7;e=e+1)begin:G
piano_config_rom #(.ENGINE(e)) actual(clk,rst,en,addr,a[e*208+:208]);
fast_config_rom #(.ENGINE(e)) fast(clk,rst,en,addr,b[e*208+:208]);end endgenerate
integer i,j,checks=0;
task compare;begin @(posedge clk);#1;if(a!==b)$fatal(1,"Config mismatch addr=%0d rst=%b en=%b",addr,rst,en);checks=checks+7;@(negedge clk);end endtask
initial begin
@(negedge clk);compare;en=1'bx;addr=6'bxxxxxx;compare;en=0;addr=0;rst=0;
for(i=0;i<48;i=i+1)begin
 addr=i;en=1;compare;
 en=0;addr=47-i;compare;
 // Reset must win even when enabled; then restore a live word.
 rst=1;en=1;compare;rst=0;compare;
end
for(i=0;i<48;i=i+1)begin
 addr=i;en=1;compare;
 for(j=0;j<64;j=j+1)begin en=0;addr=j;compare;end
end
$display("PASS fast config: %0d 208-bit comparisons, all 336 records, enable hold and synchronous reset priority",checks);$finish;
end
endmodule
'''
    tb=OUT/'tb.sv';tb.write_text(bench);image=OUT/'proof.vvp';frozen=inputs()
    for label,cmd in [('compile',[c.BIN/'iverilog.exe','-g2012','-s','tb','-o',image,c.ROOT/'src/synth/piano_config_rom.v',renamed,tb,c.PRIM]),('run',[c.BIN/'vvp.exe','-i',image])]:
        with (OUT/(label+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=c.ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    text=(OUT/'run.log').read_text();assert 'PASS fast config' in text and 'FATAL' not in text
    assert frozen==inputs()
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,test_only=True,inputs=frozen,model_sha256=sha(path),log=text),indent=2))
    print(text)
if __name__=='__main__':main()
