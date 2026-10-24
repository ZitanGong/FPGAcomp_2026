"""Isolated exact ADSR ATT-target invariant experiment; no production edits."""
from pathlib import Path
import argparse, hashlib, json, subprocess, zipfile, xml.etree.ElementTree as ET
import check_expression_v19 as c

OUT=c.ROOT/'sim_out/matrix32-v20/adsr-target-probe'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 p=argparse.ArgumentParser();p.add_argument('--production',action='store_true');p.add_argument('--synth',action='store_true');args=p.parse_args()
 OUT.mkdir(parents=True,exist_ok=True)
 archive=c.ROOT/'docs/validation/matrix32-v20/pre-closure-inputs.zip'
 with zipfile.ZipFile(archive) as z:
  old=z.read('src/synth/adsr.v');assert hashlib.sha256(old).hexdigest()==json.loads(z.read('hashes.json'))['src/synth/adsr.v']
 text=old.decode();before='ramp(target,s_lv,d_n);';after="ramp(16'hffff,s_lv,d_n);"
 assert text.count(before)==1
 new=text.replace(before,after)
 production=c.ROOT/'src/synth/adsr.v'
 if args.production:assert production.read_text()==new,'Production must match the one proven transformation'
 reference=OUT/'reference.v';reference.write_text(text.replace('module adsr(','module adsr_reference(',1))
 variant=OUT/'variant.v';variant.write_text(new.replace('module adsr(','module adsr_variant(',1))
 bench=OUT/'tb.sv';bench.write_text('''`timescale 1ns/1ps
module tb;
reg clk=0,rst=1,ce=0,gate=0;always #5 clk=~clk;
reg[15:0]a=5,d=16,s=32768,r=8;
wire[15:0]ea,eb;wire[2:0]sa,sb;
adsr_variant actual(clk,rst,ce,gate,a,d,s,r,ea,sa);
adsr_reference reference(clk,rst,ce,gate,a,d,s,r,eb,sb);
integer seed=72199,n,k,checks=0,att=0,dec=0,sus=0,rel=0;
always @(negedge clk)if(!rst)begin
 if(reference.state==1)begin att=att+1;if(reference.target!==16'hffff)$fatal(1,"ATT target invariant broken");end
 if(reference.state==2)dec=dec+1;if(reference.state==3)sus=sus+1;if(reference.state==4)rel=rel+1;
 checks=checks+1;
 if({ea,sa,actual.old_gate,actual.go,actual.up,actual.span,actual.den,actual.left,actual.target,actual.err,actual.quo,actual.rem,actual.busy,actual.done} !==
    {eb,sb,reference.old_gate,reference.go,reference.up,reference.span,reference.den,reference.left,reference.target,reference.err,reference.quo,reference.rem,reference.busy,reference.done})
 $fatal(1,"ADSR differs at clock %0d",checks);
end
initial begin
 repeat(5)@(negedge clk);rst=0;
 // Includes zero durations, arbitrary live configuration changes, retriggers,
 // short gates and soft reset. CE spacing exceeds the iterative divider time.
 for(n=0;n<24000;n=n+1)begin
  @(negedge clk);ce=0;
  if(n%71==0)gate=~gate;
  if(n%197==0)begin a=$urandom(seed)%7;d=$urandom(seed)%32;s=$urandom(seed);r=$urandom(seed)%20;end
  if(n%13==0 && n>12000)begin gate=$urandom(seed);a=$urandom(seed)%8;d=$urandom(seed)%16;r=$urandom(seed)%16;s=$urandom(seed);end
  repeat(30)@(negedge clk);ce=1;@(negedge clk);ce=0;
  if(n==7999 || n==16000)begin rst=1;repeat(5)@(negedge clk);rst=0;end
 end
 if(att<100 || dec<100 || sus<100 || rel<100)$fatal(1,"missing state coverage");
 $display("PASS ADSR ATT target: %0d clocks, 24000 sample enables, all internal ramp/divider state equal; ATT/DEC/SUS/REL=%0d/%0d/%0d/%0d",checks,att,dec,sus,rel);$finish;
end
endmodule
''')
 if args.production:
  bench.write_text(bench.read_text().replace('adsr_variant actual','adsr actual',1))
 actual=production if args.production else variant
 files=[reference,actual,c.ROOT/'src/synth/div16.v',bench]
 inputs={str(f):sha(f) for f in files};inputs[str(archive)]=sha(archive)
 image=OUT/'test.vvp'
 for name,cmd in [('compile',[c.BIN/'iverilog.exe','-g2012','-s','tb','-o',image,*files]),('run',[c.BIN/'vvp.exe','-i',image])]:
  with (OUT/(name+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=c.ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/'run.log').read_text();assert 'PASS ADSR' in log and 'FATAL' not in log
 assert all(sha(Path(f))==h for f,h in inputs.items())
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=inputs,production_tested=args.production,production_changed=False,log=log),indent=2))
 print(log)
 if args.synth:
  resources={}
  for label,module,rtl in [('reference','adsr_reference',reference),('candidate','adsr' if args.production else 'adsr_variant',actual)]:
   folder=OUT/label;folder.mkdir(exist_ok=True)
   tcl=folder/'synth.tcl';tcl.write_text('set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0\n'+
    f'add_file {{{rtl.as_posix()}}}\nadd_file {{{(c.ROOT/"src/synth/div16.v").as_posix()}}}\n'+
    f'set_option -top_module {module}\nset_option -output_base_name adsr_probe\nset_option -verilog_std v2001\nrun syn\n')
   with (folder/'synth.log').open('w') as log:subprocess.run(['D:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe',str(tcl)],cwd=folder,stdout=log,stderr=subprocess.STDOUT,check=True)
   resources[label]=ET.parse(folder/'impl/gwsynthesis/adsr_probe_syn_rsc.xml').getroot().attrib
  (OUT/'resources.json').write_text(json.dumps(dict(resources=resources,production_changed=False),indent=2))
  print(json.dumps(resources,indent=2))
if __name__=='__main__':main()
