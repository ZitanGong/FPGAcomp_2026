"""Isolated existing-cycle track-coordinate prefetch; production is read-only."""
from pathlib import Path
import argparse,hashlib,json,subprocess,zipfile
import check_expression_v19 as c
OUT=c.ROOT/'sim_out/matrix32-v20/track-prefetch-probe'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 p=argparse.ArgumentParser();p.add_argument('--production',action='store_true');args=p.parse_args()
 OUT.mkdir(parents=True,exist_ok=True)
 archive=c.ROOT/'docs/validation/matrix32-v20/pre-closure-inputs.zip'
 with zipfile.ZipFile(archive) as z:
  raw=z.read('src/touch/touch_patch_tracks.v');assert hashlib.sha256(raw).hexdigest()==json.loads(z.read('hashes.json'))['src/touch/touch_patch_tracks.v']
 text=raw.decode();new=text
 edits={
  'wire [9:0] old_x=old_point[slot][19:10],old_y=old_point[slot][9:0];':
  '''reg [20:0] match_point_q;
    wire [20:0] match_point=PIPELINED ? match_point_q : old_point[slot];
    wire [9:0] old_x=match_point[19:10],old_y=match_point[9:0];''',
  'xy_q<=0;wx_q<=0;':'match_point_q<=0;xy_q<=0;wx_q<=0;',
  'MATCH_RESET:begin ci<=0;slot<=0;nearest<=TRACK_R+1;best_slot<=10;state<=MATCH_SCAN;end':
  'MATCH_RESET:begin ci<=0;slot<=0;nearest<=TRACK_R+1;best_slot<=10;if(PIPELINED)match_point_q<=old_point[0];state<=MATCH_SCAN;end',
  'MATCH_SCAN:begin\n':'''MATCH_SCAN:begin
                    if(PIPELINED)match_point_q<=old_point[slot==9 ? 4'd0 : slot+4'd1];
''',
  '!cused[ci] && old_point[slot][20] &&':'!cused[ci] && match_point[20] &&',
 }
 for old,replacement in edits.items():assert new.count(old)==1,old;new=new.replace(old,replacement,1)
 production=c.ROOT/'src/touch/touch_patch_tracks.v'
 if args.production:assert production.read_text()==new,'Production differs from the proven prefetch transform'
 reference=OUT/'reference.v';reference.write_text(text.replace('module touch_patch_tracks #(','module tracks_reference #(',1))
 variant=OUT/'variant.v';variant.write_text(new.replace('module touch_patch_tracks #(','module tracks_variant #(',1))
 bench=OUT/'tb.sv';bench.write_text('''`timescale 1ns/1ps
module tb;
parameter PIPE=1,SNAP=0;
reg clk=0,rst=1,start=0;always #5 clk=~clk;
reg[3:0]count=0;reg[863:0]delta=0;reg[1079:0]patches=0;
wire ba,da,ea,bb,db,eb;
wire[209:0]pa,oa,pb,ob;wire[159:0]sa,sb;
wire[20:0]na,ona,offa,nb,onb,offb;wire[19:0]ca,cb;
wire[167:0]va,vb;wire[79:0]ta,tb;
tracks_variant #(.PIPELINED(PIPE),.SNAPSHOT(SNAP),.VELOCITY_EN(1)) actual(clk,rst,start,count,delta,patches,ba,da,ea,pa,sa,oa,na,ona,offa,ca,va,ta);
tracks_reference #(.PIPELINED(PIPE),.SNAPSHOT(SNAP),.VELOCITY_EN(1)) reference(clk,rst,start,count,delta,patches,bb,db,eb,pb,sb,ob,nb,onb,offb,cb,vb,tb);
integer seed=77811,n,j,ch,k,checks=0,scans=0,waited;
always @(negedge clk)if(!rst)begin
 checks=checks+1;
 if({ba,da,ea,pa,sa,oa,na,ona,offa,ca,va,ta,actual.state,actual.slot,actual.ci,actual.nearest,actual.best_ci,actual.best_slot,actual.cused,actual.tused} !==
    {bb,db,eb,pb,sb,ob,nb,onb,offb,cb,vb,tb,reference.state,reference.slot,reference.ci,reference.nearest,reference.best_ci,reference.best_slot,reference.cused,reference.tused})
 $fatal(1,"track state/output/latency differs frame=%0d clock=%0d",n,checks);
 if(PIPE && actual.state==12)begin
  scans=scans+1;
  if(actual.match_point_q!==actual.old_point[actual.slot])$fatal(1,"coordinate prefetch invariant broken");
 end
end
initial begin
repeat(5)@(negedge clk);rst=0;
for(n=0;n<1200;n=n+1)begin
 @(negedge clk);count=$urandom(seed)%11;if(n%113==0)count=11;
 patches=0;delta=0;
 for(ch=0;ch<108;ch=ch+1)delta[ch*8 +: 8]=$urandom(seed);
 for(j=0;j<count && j<10;j=j+1)begin
  ch=(j*9+(n/8)+($urandom(seed)%5))%108;
  patches[j*108+ch]=1;
  if(n%3==0 && ch<107)patches[j*108+ch+1]=1;
  if(n%17==0)patches[j*108+27]=1;
 end
 start=1;@(negedge clk);start=0;waited=0;
 while(!da && waited<20000)begin @(negedge clk);waited=waited+1;end
 if(!da)$fatal(1,"track timeout");
 if(n==399 || n==800)begin rst=1;repeat(5)@(negedge clk);rst=0;end
end
if(checks<100000 || (PIPE && scans<1000))$fatal(1,"insufficient coverage");
$display("PASS track prefetch PIPE=%0d SNAP=%0d: 1200 histories, %0d clocks, %0d matching scans; all positions/velocity/ownership/gates AND completion cycles identical",PIPE,SNAP,checks,scans);$finish;
end
endmodule
''')
 if args.production:bench.write_text(bench.read_text().replace('tracks_variant #','touch_patch_tracks #',1))
 actual=production if args.production else variant
 inputs={str(f):sha(f) for f in [reference,actual,bench,c.ROOT/'src/touch/touch_patch_tables.vh',archive]}
 logs=[]
 for pipe,snap in [(1,0),(1,1),(0,0)]:
  image=OUT/f'{pipe}-{snap}.vvp'
  for stage,cmd in [('compile',[c.BIN/'iverilog.exe','-g2012','-s','tb',f'-Ptb.PIPE={pipe}',f'-Ptb.SNAP={snap}','-o',image,reference,actual,bench]),('run',[c.BIN/'vvp.exe','-i',image])]:
   with (OUT/f'{pipe}-{snap}-{stage}.log').open('w') as log:subprocess.run(list(map(str,cmd)),cwd=c.ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
  log=(OUT/f'{pipe}-{snap}-run.log').read_text();assert 'PASS track prefetch' in log and 'FATAL' not in log;logs.append(log);print(log,flush=True)
 assert all(sha(Path(f))==h for f,h in inputs.items())
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=inputs,production_tested=args.production,production_changed=False,logs=logs),indent=2))
if __name__=='__main__':main()
