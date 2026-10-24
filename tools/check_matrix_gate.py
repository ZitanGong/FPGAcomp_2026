"""Replay the actual shared32 cone extracted from the complete production netlist."""
from pathlib import Path
import re,json,hashlib,subprocess
import check_expression_v19 as c
import fast_lut_sim
OUT=c.ROOT/'sim_out/matrix32-v20/gate-core';OUT.mkdir(parents=True,exist_ok=True)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 full=c.ROOT/'impl/gwsynthesis/synth21_touch_performance_v17.vg'
 proof=json.loads((c.ROOT/'sim_out/v17-synthesis-proof.json').read_text())
 assert sha(full)==proof['netlist_sha256']
 for rel,digest in proof['source_sha256'].items():assert sha(c.ROOT/rel)==digest,rel
 text=full.read_text();top=re.search(r'(?ms)^module top \(.*?^endmodule',text)[0]
 actual=re.search(r'(?ms)^module shared_synth32 \(.*?^endmodule',text)[0]
 # Prove the two hoisted reset polarities rather than guessing anonymous nets.
 assert "defparam n5865_s1.INIT=16'h7FFF;" in top
 nand=re.search(r'(?s)LUT4 n5865_s1 \((.*?)\);',top)[1]
 assert re.findall(r'\.I\d\((\w+)\)',nand)==[f'progress_px_10_{i}' for i in [7,8,9,10]]
 assert '.F(n5865_5)' in nand
 for i in range(3,7):assert f"defparam progress_px_10_s{i}.INIT=16'h0001;" in top
 reset=re.search(r'(?s)LUT4\s+(\w+)\s*\(\s*\.F\(progress_px_10_12\),(.*?)\);',top)
 assert reset and f"defparam {reset[1]}.INIT=16'h8000;" in top
 assert re.findall(r'\.I\d\((\w+)\)',reset[2])==[f'progress_px_10_{i}' for i in [7,8,9,10]]
 ports=set(re.findall(r'(?m)^(?:input|output)\s+(?:\[[^]]+\]\s+)?(\w+);',actual))
 expected={'clk','n5865_5','matrix_expression_active','progress_px_10_12','ce_Z','matrix_gate','matrix_gain','volume','matrix_note_ids','expression_fcw','rom_bank','timbre','matrix_valid','matrix_fault','matrix_pcm','matrix_audible','a_cfg'}
 assert ports==expected,ports
 net=OUT/'actual.v';net.write_text(actual.replace('module shared_synth32 (','module actual_shared32 (',1))
 bench=OUT/'tb.sv';bench.write_text('''`timescale 1ns/1ps
module tb;
GSR GSR(.GSRI(1'b1));reg clk=0,rst=1,ce=0,organ=0,expr=0;always #5 clk=~clk;
reg[31:0]gate=0;reg[191:0]ids=0;reg[127:0]ep=0;reg[255:0]gain={32{8'd128}};reg[2:0]volume=2;
wire[15:0]a,b;wire av,bv,ao,bo;wire[31:0]aa,ba;
integer tick=0,samples=0,i;
actual_shared32 actual(.clk(clk),.n5865_5(rst),.matrix_expression_active(expr),.progress_px_10_12(~rst),.ce_Z(ce),
 .matrix_gate(gate),.matrix_gain(gain),.volume(volume),.matrix_note_ids(ids),.expression_fcw(ep),.rom_bank(1'b0),.timbre(organ),
 .matrix_valid(av),.matrix_fault(ao),.matrix_pcm(a),.matrix_audible(aa),.a_cfg());
shared_synth32 #(.INDEXED(1)) reference(.clk(clk),.rst(rst),.ce(ce),.gate(gate),.fcw(1024'd0),.gain(gain),.organ(organ),.volume(volume),
 .pcm(b),.valid(bv),.overrun(bo),.active(ba),.note_ids(ids),.expression_mode(expr),.expression_fcw(ep));
always @(negedge clk)begin
 ce=tick==0;tick=(tick+1)%1024;
 if(!rst)begin
  if({av,a,aa,ao}!=={bv,b,ba,bo})$fatal(1,"actual shared32 netlist differs at sample %0d actual=%h/%b reference=%h/%b",samples,a,av,b,bv);
  if(av)samples=samples+1;
 end
end
task frames(input integer n);repeat(n)begin @(posedge ce);@(negedge ce);end endtask
initial begin
for(i=0;i<32;i=i+1)ids[i*6+:6]=i;
repeat(8)@(negedge clk);rst=0;gate=32'hffffffff;frames(128);
organ=1;frames(64);gate=0;frames(16);
ep={32'd43838000,32'd32844000,32'd24602000,32'd16422000};expr=1;gate=15;frames(32);
volume=7;frames(16);
gate=0;frames(2);expr=0;organ=1;
for(i=0;i<32;i=i+1)gain[i*8+:8]=i*9;
gain[0+:8]=0;gain[8+:8]=1;gain[16+:8]=127;gain[24+:8]=128;gain[32+:8]=129;gain[40+:8]=255;
gate=32'hffffffff;frames(16);gain=0;frames(16);
if(samples<250 || ao)$fatal(1,"netlist did not sustain audio deadline");
$display("PASS actual shared32 netlist: %0d PCM frames, all32 voices, independent chromatic frequencies, sine/organ/release, expression, volume, gain boundaries and held-gain latching; PCM/valid/active/overrun identical every clock",samples);$finish;
end
initial begin #4000000;$fatal(1,"gate test timeout");end
endmodule
''')
 library=fast_lut_sim.verified_library();files=[net,bench,c.ROOT/'src/matrix32/shared_synth32.v',library]
 frozen={str(p):sha(p) for p in files};image=OUT/'test.vvp'
 for label,cmd in [('compile',[c.BIN/'iverilog.exe','-g2012','-s','tb','-o',image,*files]),('run',[c.BIN/'vvp.exe','-i',image])]:
  with (OUT/(label+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=c.ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/'run.log').read_text();assert 'PASS actual shared32' in log and 'FATAL' not in log
 assert all(sha(Path(p))==v for p,v in frozen.items())
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,full_netlist_sha256=proof['netlist_sha256'],source_sha256=proof['source_sha256'],inputs=frozen,log=log,test_only_fast_luts=True),indent=2))
 print(log)
if __name__=='__main__':main()
