"""Render and check the restored HDL note-level columns, not a mock image."""
from pathlib import Path
import subprocess,json,hashlib
from PIL import Image
import fast_lut_sim,fast_natural35_config
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/natural35-v23/bars'
BIN=ROOT.parents[1]/'tmp/iverilog12/app/bin'
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    bench='''`timescale 1ns/1ps
module tb;
GSR GSR(.GSRI(1'b1));reg clk=0,rst=1,edge_en=0;always #5 clk=~clk;
reg[13:0]x=0,y=0;reg[1307:0]front=0;
natural35_scope_hdmi #(.MAX_TOUCH(10),.MATRIX_EN(1)) d(
 .hdmi_clk(clk),.touch_clk(clk),.touch_rst(rst),.ext_rst(!rst),.touch_data(1008'd0),.touch_points(210'd0),.touch_status(12'd0),
 .matrix_layout(2'd1),.matrix_keys(35'd0),.keys(21'd0),.amp(8'd128),.output_db(6'd0),.sounding_keys(35'd0),
 .sample_toggle(1'b0),.timbre(2'd3),.auto_mode(1'b0),.song_sel(1'b0),.elapsed_ms(20'd0),.total_ms(20'd204060),
 .progress_px(11'd0),.spec_idx_i(5'd0),.spec_req_i(1'b0));
integer f,i,n;reg[23:0]rgb;
initial begin
 force d.pixel_clk=clk;force d.hdmi_rst=rst;force d.pixel_x=x;force d.pixel_y=y;
 force d.touch_front=front;force d.sample_edge=edge_en;
 front[1230+:35]=35'h410204081;front[1265+:2]=1;
 repeat(5)@(negedge clk);rst=0;edge_en=1;repeat(50)@(negedge clk);edge_en=0;
 for(n=0;n<35;n=n+1)begin
  x=50+n*34;y=620;repeat(12)@(negedge clk);
  if(d.pixel_color!==(front[1230+n]?24'h00d8ff:24'h152230))$fatal(1,"column%0d not restored",n);
 end
 if(d.freq_digit(14,0)!=0 || d.freq_digit(14,1)!=2 || d.freq_digit(14,2)!=6 || d.freq_digit(14,3)!=2)$fatal(1,"central C label wrong");
 f=$fopen("sim_out/natural35-v23/bars/preview.ppm","w");$fwrite(f,"P3\\n1280 330\\n255\\n");
 for(i=0;i<1280*330+7;i=i+1)begin
  x=i%1280;y=380+i/1280;@(negedge clk);
  if(i>=7)begin rgb=d.pixel_color;$fwrite(f,"%0d %0d %0d\\n",rgb[23:16],rgb[15:8],rgb[7:0]);end
 end
 $fclose(f);$display("PASS natural35 bars:35 columns,central C262Hz,label/render8 clocks");$finish;
end
endmodule
'''
    (OUT/'tb.sv').write_text(bench)
    files=[p for p in (ROOT/'src').rglob('*.v') if p.name!='natural35_config_rom.v']+[fast_natural35_config.verified_model(),fast_lut_sim.verified_library(),OUT/'tb.sv']
    frozen={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
    for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb','-o',OUT/'test.vvp',*files]),('run',[BIN/'vvp.exe',OUT/'test.vvp'])]:
        with (OUT/f'{stage}.log').open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/'run.log').read_text();assert 'PASS natural35 bars' in log
    Image.open(OUT/'preview.ppm').save(OUT/'preview.png')
    assert all(hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h for p,h in frozen.items())
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=frozen,log=log),indent=2));print(log)
if __name__=='__main__':main()
