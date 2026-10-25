"""Compile actual old/new label cones; compare their existing output stages."""
from pathlib import Path
import hashlib,json,re,subprocess
ROOT=Path(__file__).resolve().parents[1]
OLD=ROOT.parent/'v38-short-delay/src/natural35/natural35_scope_hdmi.v'
NEW=ROOT/'src/natural35/natural35_scope_hdmi.v'
OUT=ROOT/'sim_out/label-proof'
BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
OUT.mkdir(parents=True,exist_ok=True)
def cone(path,name):
    s=path.read_text(encoding='utf-8')
    funcs=s[s.index('    function [3:0] freq_digit'):s.index('    endfunction',s.index('    function digit_pixel'))+len('    endfunction')]
    start=s.index('    integer label_i;') if name=='old' else s.index('    wire [34:0] label_columns;')
    logic=s[start:s.index('    wire in_panel',start)]
    return f'''module {name}(input pixel_clk,input [13:0] pixel_x,pixel_y,output reg q);
localparam X_START=14'd44,BAR_PITCH=14'd34,LABEL_Y=14'd676;
reg [13:0] draw_x,draw_y;
always @(posedge pixel_clk) begin draw_x<=pixel_x;draw_y<=pixel_y;q<=label_on;end
{funcs}
{logic}
endmodule
'''
tb='''module tb;
reg clk=0;always #5 clk=~clk;
reg [13:0] x=0,y=0;wire a,b;
old o(clk,x,y,a);candidate n(clk,x,y,b);
integer i,j,count=0;
task step(input [13:0] xx,yy);begin
 @(negedge clk);x=xx;y=yy;@(posedge clk);#1;
 if(count>2 && a!==b) $fatal(1,"pixel mismatch at %d,%d",xx,yy);
 count=count+1;
end endtask
initial begin
 // Full horizontal domain for every glyph row and adjacent blank rows.
 for(j=675;j<=683;j=j+1) for(i=0;i<16384;i=i+1) step(i,j);
 // Entire vertical domain at glyph/boundary locations; randomized jumps
 // exercise latency independently from normal raster ordering.
 for(j=0;j<16384;j=j+1) begin step(47,j);step(1235,j);end
 for(i=0;i<20000;i=i+1) step($random,$random);
 step(0,0);step(0,0);
 $display("PASS label equivalence cycles=%0d",count);$finish;
end
endmodule
'''
source=OUT/'labels.sv'
source.write_text(cone(OLD,'old')+cone(NEW,'candidate')+tb,encoding='utf-8')
subprocess.run([str(BIN/'iverilog.exe'),'-g2012','-s','tb','-o',str(OUT/'labels.vvp'),str(source)],check=True)
p=subprocess.run([str(BIN/'vvp.exe'),str(OUT/'labels.vvp')],capture_output=True,text=True,check=True)
assert 'PASS label equivalence' in p.stdout
result={'passed':True,'output':p.stdout,'inputs':{str(f):hashlib.sha256(f.read_bytes()).hexdigest() for f in (OLD,NEW)}}
(OUT/'result.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
print(p.stdout)
