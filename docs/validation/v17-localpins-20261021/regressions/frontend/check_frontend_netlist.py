"""Replay the complete frontend extracted from the actual v16 netlist."""
import hashlib
import json
from pathlib import Path
import re
import subprocess

ROOT=Path.cwd()
RAW=ROOT/'sim_out/integration-v17-local-pins/frontend'
OUT=RAW
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
import sys
sys.path.insert(0,str(ROOT/'tools'))
from fast_lut_sim import verified_library
PRIM=verified_library()


def main():
    source=ROOT/'impl/gwsynthesis/synth21_touch_performance_v17.vg'
    text=source.read_text(encoding='utf-8')
    modules={re.match(r'module (\w+)',m)[1]:m for m in re.findall(r'(?ms)^module \w+ \(.*?^endmodule',text)}
    keep=set()
    def include(name):
        if name in keep:return
        keep.add(name)
        for child in modules:
            if child!=name and re.search(r'(?m)^\s*'+re.escape(child)+r'\s+\S+\s*\(',modules[name]):include(child)
    include('touch_patch_frontend')
    assert {'touch_patch_frontend','touch_patch_input','touch_patch_detector','touch_patch_tracks','touch_patch_cover'}<=keep,keep
    parent=modules['touch_patch_frontend']
    tracker=re.search(r'(?s)touch_patch_tracks\s+tracks\s*\((.*?)\);',parent)[1]
    done_net=re.search(r'\.track_done\((\w+)\)',tracker)[1]
    assert re.search(r'\bwire '+done_net+r';',parent)
    assert "defparam progress_px_10_s8.INIT=16'h8000;" in text
    for n in range(3,7):assert f"defparam progress_px_10_s{n}.INIT=16'h0001;" in text
    connections=[];coords=set()
    for direction,width,name in re.findall(r'(?m)^(input|output)\s+(\[[^]]+\]\s+)?(\w+);',parent):
        width=width.strip()
        if name=='clk':signal='clk'
        elif name=='dbg_rst_d':signal='rst'
        elif name=='progress_px_10_12':signal='~rst'
        elif name=='patch_error':signal='error'
        elif name=='patch_calibrated':signal='calibrated'
        elif name=='patch_notes':signal='notes'
        elif name.startswith('display_points_'):
            bit=int(name.rsplit('_',1)[1]);coords.add(bit);signal=f'points[{bit}]'
        else:
            prefix=next((p for p in ['touch_raw_debug','touch_ready','touch_fault','touch_oor','touch_fresh'] if name.startswith(p)),None)
            assert prefix,(direction,width,name)
            base={'touch_raw_debug':'raw','touch_ready':'ready','touch_fault':'fault','touch_oor':'oor','touch_fresh':'fresh'}[prefix]
            signal=base+width
        connections.append(f'.{name}({signal})')
    assert coords=={i for i in range(210) if i%21 not in [0,10]}
    wrapper='''module actual_frontend_wrapper(input clk,rst,input [1943:0] raw,
input [8:0] ready,fault,fresh,input [107:0] oor,output [209:0] points,
output [20:0] notes,output [8:0] calibrated,output [2:0] error,output done);
'''
    for bit in set(range(210))-coords:wrapper+=f'assign points[{bit}]=0;\n'
    wrapper+='touch_patch_frontend gate('+',\n'.join(connections)+');\n'
    wrapper+=f'assign done=gate.{done_net};\nendmodule\n'
    net=RAW/'actual-frontend.v';net.write_text('\n'.join(modules[n] for n in sorted(keep))+'\n'+wrapper,encoding='utf-8')
    vectors=ROOT/'sim_out/touch-patches-v15/gate-frontend-vectors.hex'
    count=len(vectors.read_text(encoding='ascii').splitlines());assert count==90
    bench='''`timescale 1ns/1ps
module tb_actual_frontend;
GSR GSR(.GSRI(1'b1));
reg clk=0,rst=1;always #10 clk=~clk;
reg [1943:0] raw=0,cal[0:63];reg [2547:0] vec[0:89],v;
reg [8:0] fresh=0;wire [8:0] calibrated;wire [209:0] points;
wire [20:0] notes;wire [2:0] error;wire done;
reg [209:0] mask;integer c,b,waits;
actual_frontend_wrapper dut(.clk(clk),.rst(rst),.raw(raw),.ready(9'h1ff),.fault(9'd0),
.fresh(fresh),.oor(108'd0),.points(points),.notes(notes),.calibrated(calibrated),.error(error),.done(done));
initial begin
    $display("START actual frontend gate replay");$fflush();
    $readmemh("sim_out/touch-patches-v15/calibration-vectors.hex",cal);
    $readmemh("sim_out/touch-patches-v15/gate-frontend-vectors.hex",vec);
    mask={210{1'b1}};for(b=0;b<210;b=b+1)if(b%21==0 || b%21==10)mask[b]=0;
    repeat(4)@(negedge clk);rst=0;
    for(c=0;c<64;c=c+1)begin
        raw=cal[c];fresh=511;@(negedge clk);fresh=0;repeat(335)@(negedge clk);
        if(c%8==7)begin $display("CAL actual frontend %0d calibrated=%h time=%0t",c,calibrated,$time);$fflush();end
    end
    if(calibrated!==511)$fatal(1,"actual frontend calibration failed %h",calibrated);
    for(c=0;c<90;c=c+1)begin
        v=vec[c];raw=v[1943:0];fresh=511;@(negedge clk);fresh=0;waits=0;
        while(!done && waits<250000)begin @(negedge clk);waits=waits+1;end
        if(!done || error!==0 || (points&mask)!==(v[2153:1944]&mask) || notes!==v[2544:2524])
            $fatal(1,"actual frontend mismatch case=%0d error=%h notes=%h/%h points=%h/%h",c,error,notes,v[2544:2524],points&mask,v[2153:1944]&mask);
        if(c%15==14)begin $display("MATCH actual raw frontend %0d",c);$fflush();end
        repeat(3)@(negedge clk);
    end
    $display("PASS actual full-netlist frontend: 64 distinct calibration commits, all90 raw snapshots, 190 displayed coordinate bits and all21 audio notes exact");$finish;
end
endmodule
'''
    tb=RAW/'tb_actual_frontend.sv';tb.write_text(bench,encoding='utf-8');image=RAW/'actual-frontend.vvp'
    for phase,command in [('compile',[ICARUS/'iverilog.exe','-g2012','-s','tb_actual_frontend','-o',image,net,tb,PRIM]),
                          ('replay',[ICARUS/'vvp.exe',image])]:
        with (OUT/f'actual-frontend-{phase}.log').open('w',encoding='utf-8') as log:
            subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/'actual-frontend-replay.log').read_text(encoding='utf-8');assert 'PASS actual ' in log
    (OUT/'actual-frontend-check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,
        cases=count,calibration_commits=64,retained_coordinate_bits=190,audio_note_bits=21,
        actual_full_netlist_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),
        included_modules=sorted(keep),simulation_library=str(PRIM),simulation_library_sha256=hashlib.sha256(PRIM.read_bytes()).hexdigest(),test_only_lut_acceleration=True),indent=2)+'\n',encoding='utf-8')
    print(log.strip(),flush=True)


if __name__=='__main__':main()
