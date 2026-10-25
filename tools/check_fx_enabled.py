"""Actual top audio to shared FX, compared with independent sample history.
Forced controls are deliberately NOT evidence of a working UART FX protocol.
"""
from pathlib import Path
import subprocess,hashlib,json,sys
import fast_lut_sim,fast_natural35_config,fast_natural38_config
ROOT=Path(__file__).resolve().parents[1]
LIVE='--uart' in sys.argv
OUT=ROOT/('sim_out/fx-live' if LIVE else 'sim_out/fx-enabled');OUT.mkdir(parents=True,exist_ok=True)
BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
bench=(ROOT/'sim/tb_natural35_whole.sv').read_text(encoding='utf-8')
bench=bench.replace('if(dut.pcm!==expected_pcm)', 'if(1\'b0)')
bench=bench.replace('if({rb,rw,rs}!==', "if(1'b0 && {rb,rw,rs}!==")
bench=bench.replace('if({eb,ew,es,em}!==', "if(1'b0 && {eb,ew,es,em}!==")
bench=bench.replace('PASS FX integrated bypass:', 'PASS FX enabled schedule:')
bench=bench.replace('both DAC serial streams exact','serial equality checked separately in bypass test')
insert='''
integer fx_log,fx_n=0;reg enable_test=0;reg[13:0]delay_test=3;
reg[15:0]feedback_test=8192,wet_test=512;
initial begin
 fx_log=$fopen("sim_out/fx-enabled/samples.txt","w");
 force dut.fx_enable=enable_test;force dut.fx_delay=delay_test;
 force dut.fx_feedback=feedback_test;force dut.fx_wet=wet_test;
end
always @(negedge dut.clk)if(!dut.rst)begin
 if(dut.dry_valid)begin
  fx_n=fx_n+1;
  enable_test=(fx_n>=30 && fx_n<900);
  delay_test=fx_n<300?3:fx_n<600?63:1;
  feedback_test=fx_n<500?8192:24576;
  wet_test=fx_n<700?512:8192;
  $fwrite(fx_log,"I %0d %0d %0d %0d %0d\\n",$signed(dut.dry_pcm),enable_test,delay_test,feedback_test,wet_test);
 end
 if(dut.valid)$fwrite(fx_log,"O %0d\\n",$signed(dut.pcm));
end
'''
if LIVE:
 insert='''
integer fx_log;
initial fx_log=$fopen("sim_out/fx-live/samples.txt","w");
always @(negedge dut.clk)if(!dut.rst)begin
 if(dut.dry_valid)$fwrite(fx_log,"I %0d %0d %0d %0d %0d\\n",$signed(dut.dry_pcm),dut.fx_enable,dut.fx_delay,dut.fx_feedback,dut.fx_wet);
 if(dut.valid)$fwrite(fx_log,"O %0d\\n",$signed(dut.pcm));
end
'''
 bench=bench.replace('command(8\'h02,1,2);', '''command(8'h02,1,2);
command(8'h29,2,3);command(8'h2b,2,512);command(8'h28,1,1);''')
 bench=bench.replace('command(8\'h01,1,t);command(8\'h21', '''command(8'h29,2,t==0?3:t==1?63:1);
 command(8'h2a,2,t<2?8192:24576);command(8'h28,1,t==2?0:1);
 command(8'h01,1,t);command(8'h21''')
 bench=bench.replace("command(8'h04,0,0);frames(3);", "command(8'h28,1,0);command(8'h04,0,0);frames(16);")
bench=bench.replace('reg[31:0]p;',insert+'\nreg[31:0]p;')
tb=OUT/'tb.sv';tb.write_text(bench,encoding='utf-8')
library=fast_lut_sim.verified_library()
models={'natural35_config_rom.v':fast_natural35_config.verified_model(),
        'natural38_config_rom.v':fast_natural38_config.verified_model()}
files=[models.get(p.name,p) for p in (ROOT/'src').rglob('*.v')]+[tb,library]
hashes={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_natural35_whole','-o',OUT/'test.vvp',*files]),('run',[BIN/'vvp.exe','-i',OUT/'test.vvp'])]:
 with (OUT/(stage+'.log')).open('w') as f:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=f,stderr=subprocess.STDOUT,check=True)
def sat(v,b):return min((1<<(b-1))-1,max(-(1<<(b-1)),v))
def trunc(v):return (-1 if v<0 else 1)*(abs(v)//32768)
history=[];active=False;delay=1;wn=0;fn=0;expected=None;n=0;changed=0
for row in (OUT/'samples.txt').read_text().splitlines():
 parts=row.split()
 if parts[0]=='I':
  assert expected is None,'lost output'
  x,en,length,fb,wet=map(int,parts[1:]);wanted=max(1,length)
  change=en!=active or wanted!=delay
  target=min(wet,32768) if en and not change and len(history)>=delay else 0
  newwet=wn+max(-64,min(64,target-wn))
  tap=history[-delay] if active and len(history)>=delay else 0
  if change and wn==0:active=bool(en);delay=wanted;history=[];tap=0;newwet=0
  wn=newwet;fn+=max(-64,min(64,min(fb,24576)-fn))
  if active:
   history.append(sat(x+trunc(tap*fn),18))
   if len(history)>16384:history.pop(0)
  expected=sat(x+trunc((tap-x)*wn),16);changed+=expected!=x
 else:
  assert expected is not None and int(parts[1])==expected,(n,parts,expected)
  n+=1;expected=None
assert n>=1000 and changed>20,(n,changed)
assert all(hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h for p,h in hashes.items())
result=dict(passed=True,hardware_tested=False,forced_controls=not LIVE,samples=n,non_dry_samples=changed,inputs=hashes)
(OUT/'result.json').write_text(json.dumps(result,indent=2))
print('PASS enabled FX integer reference',n,'samples;',changed,'non-dry samples')
