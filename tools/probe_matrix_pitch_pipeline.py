"""Isolated split of the measured slot -> held pitch -> clamp critical path."""
from pathlib import Path
import subprocess,json,hashlib,argparse,zipfile
import check_expression_v19 as c
OUT=c.ROOT/'sim_out/matrix32-v20/pitch-pipeline-probe'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 parser=argparse.ArgumentParser();parser.add_argument('--production',action='store_true');args=parser.parse_args()
 OUT.mkdir(parents=True,exist_ok=True);source=c.ROOT/'src/matrix32/matrix_expression.v';production=source;archive=None;text=source.read_text()
 if args.production:
  archive=c.ROOT/'docs/validation/matrix32-v20/pre-closure-inputs.zip'
  with zipfile.ZipFile(archive) as z:
   raw=z.read('src/matrix32/matrix_expression.v');assert hashlib.sha256(raw).hexdigest()==json.loads(z.read('hashes.json'))['src/matrix32/matrix_expression.v']
  source=OUT/'frozen-expression.v';source.write_bytes(raw);text=source.read_text()
 edits={
 'module matrix_expression(':'module matrix_expression_probe(',
 'PUBLISH=9;':'PUBLISH=9,SUM_PITCH=10,CLAMP_PITCH=11;',
 'reg [12:0] pitch_q;':'reg [12:0] pitch_q;reg signed[14:0]anchor_delta,row_delta,moving_q;reg[10:0]pos_delta;',
 'point_q<=0;gain_q<=128;':'point_q<=0;gain_q<=128;anchor_delta<=0;row_delta<=0;moving_q<=0;pos_delta<=0;',
 "pitch_q<=moving_pitch<0 ? 13'd0 : moving_pitch>$signed({2'b0,limit_pitch}) ? limit_pitch : moving_pitch[12:0];":
 "anchor_delta<=$signed({2'b00,anchor_pitch[slot]})-$signed({4'b0000,anchor_position[slot]});row_delta<=row_pitch;pos_delta<=stable_position;",
 'state<=OCTAVE;':'state<=live[slot] && !new_voice[slot]?SUM_PITCH:OCTAVE;',
 'OCTAVE:begin':'''SUM_PITCH:begin moving_q<=anchor_delta+row_delta+$signed({4'b0000,pos_delta});state<=CLAMP_PITCH;end
                CLAMP_PITCH:begin pitch_q<=moving_q<0?13'd0:moving_q>$signed({2'b0,limit_pitch})?limit_pitch:moving_q[12:0];state<=OCTAVE;end
                OCTAVE:begin''',
 }
 for old,new in edits.items():assert text.count(old)==1,old;text=text.replace(old,new,1)
 variant=OUT/'variant.v';variant.write_text(text)
 if args.production:assert production.read_text()==text.replace('module matrix_expression_probe(','module matrix_expression(',1),'Production is not the verified split-pitch transform'
 bench=OUT/'tb.sv';bench.write_text('''`timescale 1ns/1ps
module tb;
reg clk=0,rst=1,enable=1,ce=0,update=0;always #5 clk=~clk;
reg[209:0]points=0;reg[79:0]velocity=0;reg[1:0]layout=0;
wire[3:0]ag,bg;wire[127:0]at,bt;wire[31:0]av,bv;wire ab,bb,ad,bd,ao,bo;wire[34:0]ak,bk;
integer ticks=0,seed=613,n,i,x,y,checks=0;
matrix_expression_probe actual(clk,rst,enable,ce,update,points,velocity,ag,at,av,ab,ad,ao,layout,ak);
matrix_expression reference(clk,rst,enable,ce,update,points,velocity,bg,bt,bv,bb,bd,bo,layout,bk);
always @(negedge clk)begin ce=ticks==0;ticks=(ticks+1)%1024;end
initial begin
repeat(8)@(negedge clk);rst=0;
for(n=0;n<2000;n=n+1)begin
 if(n%100==0)begin layout=(layout+1)%3;repeat(4)@(negedge clk);end
 for(i=0;i<10;i=i+1)begin
  if(n%3==0)begin x=$urandom(seed)%1024;y=$urandom(seed)%576;end
  else begin x=points[i*21+10+:10]+($urandom(seed)%9)-4;y=points[i*21+:10]+($urandom(seed)%9)-4;end
  if(x<0)x=0;if(x>1023)x=1023;if(y<0)y=0;if(y>575)y=575;
  points[i*21+:21]={1'(($urandom(seed)%5)!=0),10'(x),10'(y)};velocity[i*8+:8]=$urandom(seed)%256;
 end
 @(negedge clk);update=1;@(negedge clk);update=0;wait(ad);@(negedge clk);
 if({ag,at,av,ak,ao}!=={bg,bt,bv,bk,bo})$fatal(1,"split pitch changed snapshot %0d layout=%0d",n,layout);
 checks=checks+1;
 // The real sensor frame is much slower than audio CE. Ensure each mapper's
 // released gate is observed by a common audio sample before the next update.
 @(posedge ce);@(negedge ce);repeat(20)@(negedge clk);
end
$display("PASS split pitch: %0d ten-track snapshots, three layouts, jumps/jitter/releases, identical targets/gates/velocity/highlights",checks);$finish;
end
initial begin #50000000;$fatal(1,"timeout");end
endmodule
''')
 files=[source,variant,bench];inputs={str(p):sha(p) for p in files}
 if args.production:inputs.update({str(production):sha(production),str(archive):sha(archive)})
 for name in ['expression_octave_v19.hex','expression_position_v19.hex']:inputs[str(c.ROOT/'rom'/name)]=sha(c.ROOT/'rom'/name)
 image=OUT/'probe.vvp'
 for stage,cmd in [('compile',[c.BIN/'iverilog.exe','-g2012','-s','tb','-o',image,*files]),('run',[c.BIN/'vvp.exe','-i',image])]:
  with (OUT/(stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=c.ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/'run.log').read_text();assert 'PASS split pitch' in log and 'FATAL' not in log
 assert all(sha(Path(p))==v for p,v in inputs.items())
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=inputs,log=log,production_changed=False,production_equivalence_checked=args.production),indent=2));print(log)
if __name__=='__main__':main()
