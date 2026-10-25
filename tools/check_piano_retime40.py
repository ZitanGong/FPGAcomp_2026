from pathlib import Path
import hashlib,json,subprocess,sys
import fast_natural38_config,fast_lut_sim
ROOT=Path(__file__).resolve().parents[1]
RESET_TEST='--reset' in sys.argv
OUT=ROOT/('sim_out/piano-retime40-reset2' if RESET_TEST else 'sim_out/piano-retime40')
BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 OUT.mkdir(parents=True,exist_ok=True)
 original=ROOT.parent/'v39-label-retime/src/natural35/natural38_piano_bank.v'
 ref=OUT/'reference.v';ref.write_text(original.read_text().replace('module natural38_piano_bank','module reference_bank'))
 tb=OUT/'tb.sv'
 tb.write_text('''`timescale 1ns/1ps
module tb;
GSR GSR(1'b1);reg clk=0,rst=1,ce=0;always #10 clk=~clk;
reg [41:0] gates=0,enables=0;reg [1343:0]fcw=0;
wire[671:0]a,b;reg[31:0]notes[0:34],extras[0:2];
natural38_piano_bank dut(clk,rst,ce,gates,enables,fcw,a);
reference_bank refbank(clk,rst,ce,gates,enables,fcw,b);
wire[6:0]busy;genvar k;
generate for(k=0;k<7;k=k+1)begin
 assign busy[k]=dut.ENG[k].ephase!=0;
 always @(posedge clk)begin #1;
  if(!rst && (dut.ENG[k].ephase!==refbank.ENG[k].ephase || dut.ENG[k].state!==refbank.ENG[k].state || dut.ENG[k].slot!==refbank.ENG[k].slot)) $fatal(1,"schedule %d",k);
 end
end endgenerate
integer f,c,j,count=0,edge0=0,edge1=0,nonzero=0,max_busy=0;
reg[31:0]rng=32'h102540;
task tick;begin
 @(posedge clk);#2;
 if(!rst && a!==b)$fatal(1,"PCM mismatch frame%0d cycle%0d",f,c);
 if(!rst && |a)nonzero=nonzero+1;
 count=count+1;@(negedge clk);
end endtask
initial begin
 $readmemh("rom/natural35_fcw.hex",notes);$readmemh("rom/natural35_extra_fcw.hex",extras);
 for(j=0;j<42;j=j+1)fcw[j*32+:32]=j<35?notes[j]:j<38?extras[j-35]:notes[j-38];
 repeat(5)tick();rst=0;
 for(f=0;f<240;f=f+1)begin
  // Sustained all-on, releases/retriggers, then cycle-level control changes.
  gates=f<60?{42{1'b1}}:f<100?0:{42{1'b1}};
  enables={42{1'b1}};ce=1;
  for(c=0;c<1024;c=c+1)begin
   if(f>=120)begin
    rng={rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
    gates={rng,rng[9:0]};enables=f[0]?{42{1'b1}}:{rng[9:0],rng};
    if(dut.ENG[0].ephase==2 && dut.ENG[0].state==0)edge0=edge0+1;
    if(dut.ENG[0].ephase==2 && dut.ENG[0].state==1)edge1=edge1+1;
   end
   tick();ce=0;if(|busy && c>max_busy)max_busy=c;
  end
  if(|busy)$fatal(1,"deadline %d",f);
 end
 if(edge0==0 || edge1==0 || nonzero==0)$fatal(1,"missing coverage");
 $display("PASS piano retime cycles=%0d state0_edges=%0d state1_edges=%0d nonzero=%0d max_busy=%0d",count,edge0,edge1,nonzero,max_busy);$finish;
end
endmodule
''')
 if RESET_TEST:
  # Interrupt across all scheduler phases, with FCW changing during active
  # frame processing. Keep the original proof in its own output directory.
  s=tb.read_text()
  assert s.count('tick();ce=0;')==1
  s=s.replace('tick();ce=0;', '''rst=(f>=120 && (c==((f*17)%950) || c==((f*17)%950)+1));
   if(f>=120)for(j=0;j<42;j=j+1)fcw[j*32+:32]=(j<35?notes[j]:notes[j-35])+(rng[7:0]<<4);
   tick();ce=0;''')
  tb.write_text(s)
 files=[ROOT/'src/natural35/natural38_piano_bank.v',ref,tb,fast_natural38_config.verified_model(),fast_lut_sim.verified_library()]
 inputs={str(p):sha(p) for p in files+[original]+list((ROOT/'rom').glob('*.hex'))}
 for phase,args in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb','-o',OUT/'test.vvp',*files]),('run',[BIN/'vvp.exe',OUT/'test.vvp'])]:
  with (OUT/(phase+'.log')).open('w') as log:subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 log=(OUT/'run.log').read_text();assert 'PASS piano retime' in log
 assert all(sha(Path(p))==h for p,h in inputs.items())
 (OUT/'result.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,inputs=inputs,log=log),indent=2));print(log)
if __name__=='__main__':main()
