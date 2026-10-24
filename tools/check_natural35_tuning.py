"""Measure the seven new high plucked-string pitches from simulated samples."""
from pathlib import Path
import subprocess,json,hashlib,math
import numpy as np
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/natural35-v22/tuning';BIN=ROOT.parents[1]/'tmp/iverilog12/app/bin'
def main():
 OUT.mkdir(parents=True,exist_ok=True)
 meta=json.loads((ROOT/'rom/natural35_model.json').read_text());notes=[int(x,16) for x in (ROOT/'rom/natural35_fcw.hex').read_text().split()]
 text='''`timescale 1ns/1ps
module tb;reg clk=0,rst=1,ce=0,gate=0;always #10 clk=~clk;
'''
 for j,p in enumerate(meta['high_pluck_tuning']):
  text+=f'''natural35_voice #(.KS_DELAY({p['delay']}),.KS_BLEND({p['blend_q12']}),.KS_LOSS_SHIFT(9)) v{j}(
 .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(2'd2),.pitch_bend(16'sd0),.fcw(32'd{notes[p['key']]}),.piano_in(16'sd0),
 .a_n(16'd0),.d_n(16'd0),.s_lv(16'd65535),.r_n(16'd0),.div_quo(16'd0),.div_rem(16'd0));
'''
 text+='integer f,fd;initial begin fd=$fopen("sim_out/natural35-v22/tuning/pcm.csv","w");repeat(5)@(negedge clk);rst=0;gate=1;\n'
 #64 fabric clocks suffice for these <50-cell strings; sample-index/Fs stays
 #the production Fs. This is an audio-algorithm test, not a latency test.
 text+='for(f=0;f<16384;f=f+1)begin ce=1;@(negedge clk);ce=0;repeat(63)@(negedge clk);\n'
 text+='$fwrite(fd,"%d,%d,%d,%d,%d,%d,%d\\n",'+','.join(f'$signed(v{j}.ks_out)' for j in range(7))+');end\n$fclose(fd);$finish;end endmodule\n'
 (OUT/'tb.sv').write_text(text)
 files=[ROOT/'src/natural35/natural35_voice.v',ROOT/'src/natural35/natural35_wave_rom.v',ROOT/'src/natural35/natural35_adsr.v',OUT/'tb.sv']
 frozen={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in files+[ROOT/'rom/natural35_model.json',ROOT/'rom/natural35_fcw.hex']}
 for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb','-o',OUT/'test.vvp',*files]),('run',[BIN/'vvp.exe',OUT/'test.vvp'])]:
  with (OUT/(stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 data=np.loadtxt(OUT/'pcm.csv',delimiter=',');assert data.shape==(16384,7) and np.isfinite(data).all()
 fs=52500000/1024;nfft=262144;freq=np.fft.rfftfreq(nfft,1/fs);results=[]
 for j,p in enumerate(meta['high_pluck_tuning']):
  target=notes[p['key']]*fs/(1<<32);x=data[256:,j];x=x-x.mean();amp=abs(np.fft.rfft(x*np.hanning(len(x)),nfft))
  candidates=np.flatnonzero((freq>target*.95)&(freq<target*1.05));k=int(candidates[np.argmax(amp[candidates])]);assert amp[k]>1
  a,b,c=np.log(amp[k-1:k+2]+1e-30);offset=.5*(a-c)/(a-2*b+c);measured=(k+offset)*fs/nfft
  cents=1200*math.log2(measured/target);assert abs(cents)<2,(j,target,measured,cents)
  original=fs/(p['delay']+.5)
  results.append(dict(key=p['key'],target_hz=target,measured_hz=measured,error_cents=cents,integer_only_error_cents=1200*math.log2(original/target)))
 assert all(hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h for p,h in frozen.items())
 out=dict(passed=True,hardware_tested=False,inputs=frozen,pitches=results)
 (OUT/'result.json').write_text(json.dumps(out,indent=2));print(json.dumps(out['pitches'],indent=2))
if __name__=='__main__':main()
