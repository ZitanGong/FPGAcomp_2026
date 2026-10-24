"""Isolated, generated phase-RAM experiment; never edits production HDL.

Compare sample values AND common DAC commit times with the current FF design.
"""
from pathlib import Path
import subprocess,json,hashlib,argparse,shutil,re,zipfile,xml.etree.ElementTree as ET
import check_expression_v19 as c
OUT=c.ROOT/'sim_out/matrix32-v20/phase-ram'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 parser=argparse.ArgumentParser();parser.add_argument('--synth',action='store_true');parser.add_argument('--gate',action='store_true');parser.add_argument('--baseline',type=Path);parser.add_argument('--production',action='store_true');args=parser.parse_args()
 if args.gate and not args.synth:parser.error('--gate requires --synth to guarantee fresh netlist inputs')
 OUT.mkdir(parents=True,exist_ok=True)
 source=args.baseline.resolve() if args.baseline else c.ROOT/'src/matrix32/shared_synth32.v';text=source.read_text()
 production=c.ROOT/'src/matrix32/shared_synth32.v';archive=None
 if args.production:
  assert not args.baseline,'Use only --production or --baseline'
  archive=c.ROOT/'docs/validation/matrix32-v20/pre-closure-inputs.zip'
  with zipfile.ZipFile(archive) as z:
   raw=z.read('src/matrix32/shared_synth32.v');assert hashlib.sha256(raw).hexdigest()==json.loads(z.read('hashes.json'))['src/matrix32/shared_synth32.v']
  source=OUT/'frozen-ff.v';source.write_bytes(raw);text=source.read_text()
 edits={
 'reg[4:0]idx;reg[2:0]state;':'reg[4:0]idx;reg[3:0]state;',
 'module shared_synth32 #(parameter INDEXED=0)': 'module shared_synth32_phase_ram #(parameter INDEXED=1)',
 'reg[31:0]phase[0:31];reg[15:0]env[0:31];reg[7:0]strike[0:31];': '''reg[55:0]ctx_mem[0:31] /* synthesis syn_ramstyle="block_ram" */;
 reg[55:0]ctx_q;reg[31:0]ctx_valid,step_q;
 wire[31:0]phase_value=ctx_valid[idx]?ctx_q[31:0]:32'd0;
 wire[15:0]env_value=ctx_valid[idx]?ctx_q[47:32]:16'd0;
 wire[7:0]strike_value=ctx_valid[idx]?ctx_q[55:48]:8'd128;
 wire[7:0]next_strike=gates[idx] && !old_gate[idx] ? (velocities[idx*8+:8]>128?128:velocities[idx*8+:8]) : strike_value;
 // synthesis translate_off
 wire[31:0]phase[0:31];genvar pi;generate for(pi=0;pi<32;pi=pi+1)begin: debug_phase
  assign phase[pi]=ctx_valid[pi]?ctx_mem[pi][31:0]:32'd0;
 end endgenerate
 // synthesis translate_on''',
 'always @(posedge clk)q<=sine[address];': '''always @(posedge clk)q<=sine[address];
 always @(posedge clk)begin
  step_q<=step_fcw;
  if(!rst && state==1)ctx_mem[idx]<={next_strike,level,((!old_gate[idx] && gates[idx]?32'd0:phase_value)+step_q)};
  else ctx_q<=ctx_mem[idx];
 end''',
 'idx<=0;state<=0;harmonic<=0;': 'idx<=0;state<=0;ctx_valid<=0;harmonic<=0;',
 'for(i=0;i<32;i=i+1)begin phase[i]<=0;env[i]<=0;strike[i]<=128;end':'',
 "wire[16:0]attack={1'b0,env[idx]}+":"wire[16:0]attack={1'b0,env_value}+",
 "(env[idx]>13?env[idx]-16'd13:16'd0)":"(env_value>13?env_value-16'd13:16'd0)",
 'e<=level;env[idx]<=level;active[idx]<=level!=0;':'e<=level;active[idx]<=level!=0;',
 'if(gates[idx] && !old_gate[idx])strike[idx]<=velocities[idx*8+:8]>128?128:velocities[idx*8+:8];':'',
 'g<=gates[idx] && !old_gate[idx] ? (velocities[idx*8+:8]>128?128:velocities[idx*8+:8]) : strike[idx];':'g<=next_strike;',
 'idx<=0;sum<=0;state<=1;':'idx<=0;sum<=0;state<=8;',
 "p<=!old_gate[idx] && gates[idx]?32'd0:phase[idx];": "p<=!old_gate[idx] && gates[idx]?32'd0:phase_value;",
 "phase[idx]<=(!old_gate[idx] && gates[idx]?32'd0:phase[idx])+step_fcw;": "ctx_valid[idx]<=1;",
 "idx<=idx+1'b1;state<=1;":"idx<=idx+1'b1;state<=8;",
 'endcase\n  end\n end\nendmodule':'8:state<=1;\n   endcase\n  end\n end\nendmodule',
 }
 for old,new in edits.items():
  assert text.count(old)==1,old
  text=text.replace(old,new,1)
 variant=OUT/'variant.v';variant.write_text(text)
 if args.production:
  expected=text.replace('module shared_synth32_phase_ram #(parameter INDEXED=1)','module shared_synth32 #(parameter INDEXED=0)',1)
  assert production.read_text()==expected,'Production is not the verified context-RAM transform'
 bench=OUT/'tb.sv';bench.write_text('''`timescale 1ns/1ps
module tb;
reg clk=0,rst=1,ce=0,organ=0,expr=0;always #5 clk=~clk;
reg[31:0]gate=0;reg[191:0]ids=0;reg[127:0]ep=0;reg[255:0]gain={32{8'd128}};reg[2:0]volume=2;
wire[15:0]a,b,ca,cb;wire av,bv,ao,bo,cav,cbv;wire[31:0]aa,ba;
integer tick=0,frames=0,seed=6123,i,checks=0,elapsed=0,max_latency=0;
reg[15:0]expected;reg[31:0]expected_active;
shared_synth32_phase_ram #(.INDEXED(1)) actual(.clk(clk),.rst(rst),.ce(ce),.gate(gate),.fcw(1024'd0),.gain(gain),.organ(organ),.volume(volume),.pcm(a),.valid(av),.overrun(ao),.active(aa),.note_ids(ids),.expression_mode(expr),.expression_fcw(ep));
shared_synth32 #(.INDEXED(1)) reference(.clk(clk),.rst(rst),.ce(ce),.gate(gate),.fcw(1024'd0),.gain(gain),.organ(organ),.volume(volume),.pcm(b),.valid(bv),.overrun(bo),.active(ba),.note_ids(ids),.expression_mode(expr),.expression_fcw(ep));
sample_source_mux ma(clk,rst,ce,1'b1,16'd0,1'b0,a,av,ca,cav);
sample_source_mux mb(clk,rst,ce,1'b1,16'd0,1'b0,b,bv,cb,cbv);
always @(negedge clk)begin
 ce=tick==0;tick=(tick+1)%1024;elapsed=ce?0:elapsed+1;
 if(!rst)begin
  if({ca,cav}!=={cb,cbv})$fatal(1,"common DAC sample or output timing changed");
  if(ao||bo)$fatal(1,"deadline missed");
  if(bv)begin expected=b;expected_active=ba;end
  if(av)begin
   checks=checks+1;if(elapsed>max_latency)max_latency=elapsed;
   if(a!==expected || aa!==expected_active)$fatal(1,"sample/active mismatch frame=%0d got=%h expected=%h",frames,a,expected);
   for(i=0;i<32;i=i+1)if(actual.phase[i]!==reference.phase[i])$fatal(1,"phase mismatch slot=%0d",i);
  end
 end
end
initial begin
for(i=0;i<32;i=i+1)ids[i*6+:6]=i;repeat(8)@(negedge clk);rst=0;gate=32'hffffffff;
for(frames=0;frames<2000;frames=frames+1)begin
 @(posedge ce);@(negedge ce);
 if(frames==777)begin repeat(13)@(negedge clk);rst=1;repeat(3)@(negedge clk);rst=0;end
 if(frames>128)begin
  if(frames%5==0)gate=$urandom(seed);if(frames%7==0)organ=!organ;
  if(frames%31==0)begin volume=$urandom(seed)%8;expr=!expr;end
  for(i=0;i<4;i=i+1)ep[i*32+:32]=$urandom(seed)>>4;
  if(frames%19==0)for(i=0;i<32;i=i+1)begin ids[i*6+:6]=$urandom(seed)%64;gain[i*8+:8]=$urandom(seed)%256;end
 end
end
repeat(1024)@(negedge clk);
if(checks<1900 || max_latency>600)$fatal(1,"insufficient samples or excessive latency");
$display("PASS phase RAM: %0d samples, PCM/active/all32 phases identical; common DAC samples AND output times unchanged, max %0d clocks",checks,max_latency);$finish;
end
endmodule
''')
 files=[variant,source,bench,c.ROOT/'src/matrix32/sample_source_mux.v']
 frozen={str(p):sha(p) for p in files};image=OUT/'probe.vvp'
 if args.production:frozen.update({str(production):sha(production),str(archive):sha(archive)})
 for stage,cmd in [('compile',[c.BIN/'iverilog.exe','-g2012','-s','tb','-o',image,*files]),('run',[c.BIN/'vvp.exe','-i',image])]:
  with (OUT/(stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=c.ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/'run.log').read_text();assert 'PASS phase RAM' in log and 'FATAL' not in log
 assert all(sha(Path(p))==v for p,v in frozen.items())
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=frozen,log=log,production_changed=False,production_equivalence_checked=args.production),indent=2))
 print(log)
 if args.synth:
  resources={}
  for label,module,rtl in [('ff','shared_synth32',source),('ram','shared_synth32_phase_ram',variant)]:
   project=OUT/label;project.mkdir(exist_ok=True);(project/'rom').mkdir(exist_ok=True)
   for name in ['piano_sine.hex','matrix35_fcw.hex']:shutil.copyfile(c.ROOT/'rom'/name,project/'rom'/name)
   wrapper=project/'wrapper.v';wrapper.write_text('''module phase_probe(input clk,rst,ce,input[31:0]gate,input[191:0]ids,
input[127:0]ep,input expr,organ,input[2:0]volume,output[15:0]pcm,output valid,overrun,output[31:0]active);
'''+module+''' #(.INDEXED(1)) dut(.clk(clk),.rst(rst),.ce(ce),.gate(gate),.fcw(1024'd0),.gain({32{8'd128}}),
.organ(organ),.volume(volume),.pcm(pcm),.valid(valid),.overrun(overrun),.active(active),.note_ids(ids),.expression_mode(expr),.expression_fcw(ep));endmodule
''')
   tcl=project/'synth.tcl';tcl.write_text('set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0\n'+
    f'add_file {{{rtl.as_posix()}}}\nadd_file {{{wrapper.as_posix()}}}\n'+
    'set_option -top_module phase_probe\nset_option -output_base_name phase_probe\nset_option -verilog_std v2001\nrun syn\n')
   with (project/'synth.log').open('w') as log:subprocess.run(['D:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe',str(tcl)],cwd=project,stdout=log,stderr=subprocess.STDOUT,check=True)
   xml=project/'impl/gwsynthesis/phase_probe_syn_rsc.xml'
   resources[label]=ET.parse(xml).getroot().attrib
  (OUT/'resource-probe.json').write_text(json.dumps(dict(resources=resources,production_changed=False),indent=2))
  print(json.dumps(resources,indent=2))
  if args.gate:
   import fast_lut_sim
   full=OUT/'ram/impl/gwsynthesis/phase_probe.vg'
   cone=re.search(r'(?ms)^module shared_synth32_phase_ram \(.*?^endmodule',full.read_text())[0]
   actual=OUT/'actual.v';actual.write_text(cone.replace('module shared_synth32_phase_ram (','module context_gate (',1))
   tb=bench.read_text().replace("module tb;","module tb;GSR GSR(.GSRI(1'b1));",1)
   tb,n=re.subn(r'shared_synth32_phase_ram #\(\.INDEXED\(1\)\) actual\(.*?\);',
    '''context_gate actual(.clk_d(clk),.rst_d(rst),.ce_d(ce),.organ_d(organ),.expr_d(expr),.gate_d(gate),.ids_d(ids),.ep_d(ep),.volume_d(volume),.pcm_d(a),.valid_d(av),.overrun_d(ao),.active_d(aa));''',tb,count=1,flags=re.S)
   assert n==1
   tb=tb.replace('.gain(gain)',".gain({32{8'd128}})")
   tb,n=re.subn(r'   for\(i=0;i<32;i=i\+1\)if\(actual.phase\[i\].*?;\n','',tb,count=1)
   assert n==1
   tb=tb.replace('PASS phase RAM: %0d samples, PCM/active/all32 phases identical; common DAC samples AND output times unchanged, max %0d clocks',
    'PASS context gate: %0d samples, fixed gain128, PCM/active and common DAC values/times identical, max %0d clocks')
   gatebench=OUT/'gate-tb.sv';gatebench.write_text(tb)
   library=fast_lut_sim.verified_library();files=[actual,gatebench,source,c.ROOT/'src/matrix32/sample_source_mux.v',library]
   guarded={str(p):sha(p) for p in files};image=OUT/'gate.vvp'
   for stage,cmd in [('compile',[c.BIN/'iverilog.exe','-g2012','-s','tb','-o',image,*files]),('run',[c.BIN/'vvp.exe','-i',image])]:
    with (OUT/('gate-'+stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=c.ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
   log=(OUT/'gate-run.log').read_text();assert 'PASS context gate' in log and 'FATAL' not in log
   assert all(sha(Path(p))==v for p,v in guarded.items())
   (OUT/'gate-result.json').write_text(json.dumps(dict(passed=True,inputs=guarded,netlist_sha256=sha(full),log=log,production_changed=False,hardware_tested=False),indent=2))
   print(log)
if __name__=='__main__':main()
