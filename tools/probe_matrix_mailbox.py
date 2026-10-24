"""Isolated two-copy bundled-data mailbox comparison, no production changes.

Contract: common reset assertion, as in the matrix HDMI top. The source-held
payload is immutable until a new synchronized request; a new request immediately
invalidates destination readiness. Front publication remains on commit only.
This simulation checks logical timing, not analogue metastability/reset safety.
"""
import hashlib,json,subprocess,argparse,zipfile,xml.etree.ElementTree as ET
from pathlib import Path
import check_expression_v19 as c
OUT=c.ROOT/'sim_out/matrix32-v20/mailbox-probe'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 parser=argparse.ArgumentParser();parser.add_argument('--synth',action='store_true');parser.add_argument('--production',action='store_true');args=parser.parse_args()
 OUT.mkdir(parents=True,exist_ok=True)
 baseline=c.ROOT/'src/touch/touch_snapshot_cdc.v';production=baseline;archive=None;text=baseline.read_text()
 if args.production:
  assert 'DIRECT_COMMIT' in text,'Production DIRECT_COMMIT parameter is not present'
  archive=c.ROOT/'docs/validation/matrix32-v20/pre-closure-inputs.zip'
  with zipfile.ZipFile(archive) as z:
   raw=z.read('src/touch/touch_snapshot_cdc.v');assert hashlib.sha256(raw).hexdigest()==json.loads(z.read('hashes.json'))['src/touch/touch_snapshot_cdc.v']
  text=raw.decode();baseline=OUT/'reference.v'
  baseline.write_text(text.replace('module touch_snapshot_cdc #','module touch_snapshot_reference #',1))
 edits={'module touch_snapshot_cdc #':'module matrix_mailbox_probe #',
 'reg [WIDTH-1:0] held, back;':'reg [WIDTH-1:0] held;',
 'front<=0; back<=0;':'front<=0;',
 'begin back<=held; back_valid<=1;':'begin back_valid<=1;',
 'front<=back;':'front<=held;'}
 for old,new in edits.items():assert text.count(old)==1,old;text=text.replace(old,new,1)
 variant=OUT/'variant.v';variant.write_text(text)
 bench=OUT/'tb.sv';bench.write_text('''`timescale 1ns/1ps
module tb;
parameter HS=10,HD=7;localparam W=1267;
reg sc=0,dc=0,sr=1,dr=1,request=0,commit=0;always #HS sc=~sc;always #HD dc=~dc;
reg[W-1:0]data=1;wire[W-1:0]a,b;integer seed=7541,n,checks=0,publications=0;
realtime changed=0;reg[W-1:0]old_a=0;
matrix_mailbox_probe #(.WIDTH(W)) actual(sc,sr,data,dc,dr,request,commit,a);
touch_snapshot_cdc #(.WIDTH(W)) reference(sc,sr,data,dc,dr,request,commit,b);
always @(posedge sc)if(sr)data<=1;else data<={data[W-2:0],data[W-1]^data[W-3]^data[0]};
always @(actual.held)changed=$realtime;
always @(posedge dc)if(!dr && commit && actual.back_valid)begin
 if($realtime-changed<4*HD)$fatal(1,"bundled payload was not stable for two destination clocks");
 publications=publications+1;
end
always @(negedge dc)begin
 if(!dr)begin
  checks=checks+1;if(a!==b)$fatal(1,"mailbox publication changed at check %0d",checks);
  if(a!==old_a && !reference.front)$fatal(1,"unexpected reset publication");
 end
 old_a=a;
end
initial begin
repeat(10)@(negedge dc);sr=0;dr=0;
for(n=0;n<100000;n=n+1)begin
 @(negedge dc);request=($urandom(seed)%3)==0;commit=($urandom(seed)%4)==0;
 if(n==3456)begin sr=1;dr=1;repeat(6)@(negedge dc);sr=0;repeat(5)@(negedge dc);dr=0;end
 // Pixel PLL can reset only the destination. Hold it through source handshake
 // settling, as a real PLL restart does; this is not a metastability proof.
 if(n==8000)begin dr=1;repeat(20)@(negedge dc);dr=0;end
end
repeat(10)@(negedge dc);
if(checks<99990 || publications<1000)$fatal(1,"insufficient stress coverage");
$display("PASS mailbox HS=%0d HD=%0d: %0d full1267-bit comparisons, %0d atomic commits, source-held stable >=2 destination clocks",HS,HD,checks,publications);$finish;
end
endmodule
''')
 if args.production:
  tb=bench.read_text().replace('matrix_mailbox_probe #(.WIDTH(W)) actual','touch_snapshot_cdc #(.WIDTH(W),.DIRECT_COMMIT(1)) actual',1)
  tb=tb.replace('touch_snapshot_cdc #(.WIDTH(W)) reference','touch_snapshot_reference #(.WIDTH(W)) reference',1)
  tb=tb.replace('realtime changed=0;', '''reg lsr=1,ldr=1;wire[W-1:0]la,lb;
touch_snapshot_cdc #(.WIDTH(W),.DIRECT_COMMIT(0)) legacy(sc,lsr,data,dc,ldr,request,commit,la);
touch_snapshot_reference #(.WIDTH(W)) old_legacy(sc,lsr,data,dc,ldr,request,commit,lb);
always @(negedge dc)if(!ldr && la!==lb)$fatal(1,"default legacy mailbox changed under independent resets");
realtime changed=0;''',1)
  tb=tb.replace('sr=0;dr=0;\nfor','sr=0;dr=0;lsr=0;ldr=0;\nfor',1)
  tb=tb.replace('if(n==3456)', '''if(n==5000)begin lsr=1;repeat(6)@(negedge dc);lsr=0;end
 if(n==6500)begin ldr=1;repeat(6)@(negedge dc);ldr=0;end
 if(n==3456)''',1)
  bench.write_text(tb)
 actual_rtl=production if args.production else variant
 files=[baseline,actual_rtl,bench];frozen={str(p):sha(p) for p in files};logs=[]
 if args.production:frozen[str(archive)]=sha(archive)
 for hs,hd in [(10,7),(3,11),(11,3)]:
  image=OUT/f'{hs}-{hd}.vvp'
  for stage,cmd in [('compile',[c.BIN/'iverilog.exe','-g2012','-s','tb',f'-Ptb.HS={hs}',f'-Ptb.HD={hd}','-o',image,*files]),('run',[c.BIN/'vvp.exe','-i',image])]:
   with (OUT/f'{hs}-{hd}-{stage}.log').open('w') as log:subprocess.run(list(map(str,cmd)),cwd=c.ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
  log=(OUT/f'{hs}-{hd}-run.log').read_text();assert 'PASS mailbox' in log and 'FATAL' not in log
  logs.append(log);print(log)
 assert all(sha(Path(p))==v for p,v in frozen.items())
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=frozen,logs=logs,production_changed=False,production_tested=args.production,legacy_independent_resets_checked=args.production,common_reset_required=True,destination_reset_checked=True,staggered_release_checked=True,hardware_tested=False),indent=2))
 if args.synth:
  resources={}
  models=[('three','touch_snapshot_reference' if args.production else 'touch_snapshot_cdc',baseline),('two','touch_snapshot_cdc' if args.production else 'matrix_mailbox_probe',actual_rtl)]
  for label,module,rtl in models:
   project=OUT/label;project.mkdir(exist_ok=True)
   wrapper=project/'wrapper.v';wrapper.write_text('''module mailbox_probe(input sc,dc,sr,dr,req,commit,serial_data,output[31:0]checksum);
reg[1266:0]data;always @(posedge sc)if(sr)data<=1;else data<={data[1265:0],serial_data};wire[1266:0]front;
'''+module+' #(.WIDTH(1267)'+(',.DIRECT_COMMIT(1)' if args.production and label=='two' else '')+''') mb(sc,sr,data,dc,dr,req,commit,front);
genvar k;generate for(k=0;k<32;k=k+1)begin: bits
wire[39:0]fold;genvar j;for(j=0;j<40;j=j+1)begin: words
if(j*32+k<1267)assign fold[j]=front[j*32+k];else assign fold[j]=0;
end assign checksum[k]=^fold;end endgenerate
endmodule
''')
   tcl=project/'synth.tcl';tcl.write_text('set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0\n'+
    f'add_file {{{rtl.as_posix()}}}\nadd_file {{{wrapper.as_posix()}}}\n'+
    'set_option -top_module mailbox_probe\nset_option -output_base_name mailbox_probe\nset_option -verilog_std v2001\nrun syn\n')
   with (project/'synth.log').open('w') as log:subprocess.run(['D:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe',str(tcl)],cwd=project,stdout=log,stderr=subprocess.STDOUT,check=True)
   resources[label]=ET.parse(project/'impl/gwsynthesis/mailbox_probe_syn_rsc.xml').getroot().attrib
  (OUT/'resources.json').write_text(json.dumps(dict(resources=resources,production_changed=False),indent=2))
  print(json.dumps(resources,indent=2))
if __name__=='__main__':main()
