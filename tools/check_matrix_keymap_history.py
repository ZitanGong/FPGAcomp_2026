"""Compare pipelined keymap publication with the frozen combinational mapper."""
import hashlib,json,subprocess,zipfile
from pathlib import Path
import check_expression_v19 as c
OUT=c.ROOT/'sim_out/matrix32-v20/keymap-history'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 OUT.mkdir(parents=True,exist_ok=True)
 archive=c.ROOT/'docs/validation/matrix32-v20/pre-indexed-inputs.zip'
 with zipfile.ZipFile(archive) as z:original=z.read('src/matrix32/matrix_keymap.v').decode()
 ref=OUT/'reference.v';ref.write_text(original.replace('module matrix_keymap(','module keymap_reference(',1))
 bench=OUT/'tb.sv';bench.write_text('''`timescale 1ns/1ps
module tb;
reg clk=0,rst=1,update=0;always #5 clk=~clk;
reg[1:0]layout=1;reg[209:0]points=0;reg[79:0]velocity=0;
wire[34:0]a,b;wire[279:0]ag,bg;wire ad,bd;
integer trial,i,j,x,y,ticks,seed=81723;
matrix_keymap actual(clk,rst,layout,update,points,velocity,a,ag,ad);
keymap_reference reference(clk,rst,layout,update,points,velocity,b,bg,bd);
initial begin
repeat(5)@(negedge clk);rst=0;repeat(5)@(negedge clk);
for(trial=0;trial<10000;trial=trial+1)begin
 if(trial%100==0)begin layout=layout==1?2:1;repeat(3)@(negedge clk);end
 for(i=0;i<10;i=i+1)begin
  // Mix arbitrary jumps, stationary history, small jitter and same-key gains.
  if(trial%3==0)begin x=$urandom(seed)%1024;y=$urandom(seed)%576;end
  else begin x=points[i*21+10+:10]+($urandom(seed)%9)-4;
   y=points[i*21+:10]+($urandom(seed)%9)-4;end
  if(trial%11==0)begin x=73;y=50;end
  if(x<0)x=0;if(x>1023)x=1023;if(y<0)y=0;if(y>575)y=575;
  points[i*21+:21]={1'(($urandom(seed)%5)!=0),10'(x),10'(y)};
  velocity[i*8+:8]=$urandom(seed)%256;
 end
 @(negedge clk);update=1;@(negedge clk);update=0;
 ticks=0;while(!ad)begin @(negedge clk);ticks=ticks+1;if(ticks>100)$fatal(1,"keymap timeout");end
 if(a!==b || ag!==bg)$fatal(1,"publication mismatch trial=%0d actual=%h reference=%h",trial,a,b);
 @(negedge clk);
end
$display("PASS pipelined keymap: 10000 ten-track snapshots, history/jitter/collisions/velocity/layout; identical atomic publications");$finish;
end
endmodule
''')
 files=[c.ROOT/'src/matrix32/matrix_keymap.v',ref,bench]
 frozen={str(p):sha(p) for p in files};image=OUT/'test.vvp'
 for label,cmd in [('compile',[c.BIN/'iverilog.exe','-g2012','-s','tb','-o',image,*files]),('run',[c.BIN/'vvp.exe','-i',image])]:
  with (OUT/(label+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=c.ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/'run.log').read_text();assert 'PASS pipelined keymap' in log and 'FATAL' not in log
 assert all(sha(Path(p))==v for p,v in frozen.items())
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=frozen,archive_sha256=sha(archive),log=log),indent=2))
 print(log)
if __name__=='__main__':main()
