"""Exhaustively check actual 8x128 ROM before using a simulation-only shortcut."""
from pathlib import Path
import json,hashlib,subprocess
import fast_lut_sim
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/natural35-v29/config-proof'
BIN=ROOT.parents[1]/'tmp/iverilog12/app/bin'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def inputs():return {p.relative_to(ROOT).as_posix():sha(p) for p in [Path(__file__),ROOT/'src/natural35/natural38_config_rom.v']+sorted((ROOT/'rom').glob('piano_??.hex'))}
def verified_model():
    r=json.loads((OUT/'result.json').read_text());p=OUT/'model.v'
    assert r['passed'] and r['inputs']==inputs() and r['model_sha256']==sha(p)
    return p
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    refs=[4,5,6,0,1,2,3]*2+[11,12,13,7,8,9,10]+[18,19,20,14,15,16,17]*2+[3,0,7,3,3,3,3]
    s='module natural38_config_rom #(parameter ENGINE=0)(input clk,rst,en,input[6:0]addr,output reg[207:0]q);\nreg[207:0]mem[0:127];generate\n'
    for e in range(7):
        words=sum(((ROOT/f'rom/piano_{r:02}.hex').read_text().split() for r in refs[e*6:e*6+6]),[])+['0']*32
        s+=f'if(ENGINE=={e})begin initial begin\n'+''.join(f"mem[{i}]=208'h{w};\n" for i,w in enumerate(words))+'end end\n'
    s+='endgenerate\nalways @(posedge clk)if(rst)q<=0;else if(en)q<=mem[addr];endmodule\n'
    (OUT/'model.v').write_text(s);(OUT/'reference.v').write_text(s.replace('module natural38_config_rom','module ref_config'))
    bench='''module tb;GSR GSR(1'b1);reg clk=0,rst=1,en=0;reg[6:0]addr=0;always #10 clk=~clk;
wire[1455:0]a,b;genvar e;generate for(e=0;e<7;e=e+1)begin
natural38_config_rom #(.ENGINE(e)) actual(clk,rst,en,addr,a[e*208+:208]);
ref_config #(.ENGINE(e)) expected(clk,rst,en,addr,b[e*208+:208]);end endgenerate
integer i;initial begin for(i=0;i<1024;i=i+1)begin @(negedge clk);rst=i<4||i==512;en=i<256||(i%3!=0);addr=i%128;
@(posedge clk);#1;if(a!==b)$fatal(1,"ROM mismatch %0d",i);end
$display("PASS config38: all7x128 addresses/reset/hold");$finish;end endmodule'''
    (OUT/'tb.sv').write_text(bench)
    for phase,args in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb','-o',OUT/'test.vvp',ROOT/'src/natural35/natural38_config_rom.v',OUT/'reference.v',OUT/'tb.sv',fast_lut_sim.verified_library()]),('run',[BIN/'vvp.exe',OUT/'test.vvp'])]:
        with (OUT/f'{phase}.log').open('w') as log:subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/'run.log').read_text();assert 'PASS config38' in log
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=inputs(),model_sha256=sha(OUT/'model.v'),log=log),indent=2));print(log)
if __name__=='__main__':main()
