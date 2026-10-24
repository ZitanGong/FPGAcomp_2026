"""Exhaustive HDMI raster comparison against the frozen divider-based source."""
from pathlib import Path
import zipfile,hashlib,subprocess,json
import check_expression_v19 as c
OUT=c.ROOT/'sim_out/matrix32-v20/geometry';OUT.mkdir(parents=True,exist_ok=True)
def main():
 archive=c.ROOT/'docs/validation/matrix32-v20/pre-indexed-inputs.zip'
 with zipfile.ZipFile(archive) as z:original=z.read('src/matrix32/matrix_grid_hdmi.v').decode()
 assert original.count('module matrix_grid_hdmi(')==1
 reference=OUT/'reference.v';reference.write_text(original.replace('module matrix_grid_hdmi(','module matrix_grid_reference(',1))
 bench=OUT/'tb.sv';bench.write_text('''`timescale 1ns/1ps
module tb;
reg clk=0,rst=1;always #5 clk=~clk;reg[13:0]x=0,y=0;reg[1:0]layout=0;reg[34:0]keys=0;
wire[23:0]a,b;wire ar,br;integer mode,xx,yy,compares=0;
matrix_grid_hdmi actual(clk,rst,x,y,layout,keys,a,ar);
matrix_grid_reference reference(clk,rst,x,y,layout,keys,b,br);
always @(negedge clk)if(!rst)begin
 if(ar!==br || (ar && a!==b))$fatal(1,"geometry/color mismatch mode=%0d x=%0d y=%0d got=%h expected=%h",layout,x,y,a,b);
 if(ar)compares=compares+1;
end
initial begin
repeat(5)@(negedge clk);rst=0;
for(mode=1;mode<=2;mode=mode+1)begin
 layout=mode;keys=mode==1?35'h555555555:35'h0aaaaaaaa;
 for(yy=0;yy<720;yy=yy+1)for(xx=0;xx<1280;xx=xx+1)begin
  @(negedge clk);x=xx;y=yy;
 end
end
repeat(10)@(negedge clk);
$display("PASS HDMI geometry: both complete1280x720 rasters, %0d visible matrix pixels identical to frozen divider-based source",compares);$finish;
end
endmodule
''')
 actual=c.ROOT/'src/matrix32/matrix_grid_hdmi.v';inputs=[actual,reference,bench]
 frozen={str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in inputs}
 image=OUT/'compare.vvp'
 for label,cmd in [('compile',[c.BIN/'iverilog.exe','-g2012','-s','tb','-o',image,*inputs]),('run',[c.BIN/'vvp.exe','-i',image])]:
  with (OUT/(label+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=c.ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/'run.log').read_text();assert 'PASS HDMI geometry' in log and 'FATAL' not in log
 assert all(hashlib.sha256(Path(p).read_bytes()).hexdigest()==v for p,v in frozen.items())
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=frozen,archive_sha256=hashlib.sha256(archive.read_bytes()).hexdigest(),log=log),indent=2))
 print(log)
if __name__=='__main__':main()
