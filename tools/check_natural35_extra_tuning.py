"""Frequency measurement of the extra plucked voices, using simulated PCM."""
from pathlib import Path
import json,subprocess,hashlib,math
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/natural35-v23/extra-tuning'
BIN=ROOT.parents[1]/'tmp/iverilog12/app/bin'
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    pitches=json.loads((ROOT/'scores/normal_no_more_full.json').read_text())['extra_pitches']
    s='`timescale 1ns/1ps\nmodule tb;reg clk=0,rst=1,ce=0,gate=0;always #5 clk=~clk;\n'
    for i,p in enumerate(pitches):
        s+=f'''natural35_voice #(.KS_DELAY({p['delay']}),.KS_BLEND({p['blend']}),.KS_LOSS_SHIFT(9)) v{i}(
 .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(2'd2),.pitch_bend(16'sd0),.fcw(32'd{p['fcw']}),.piano_in(16'sd0),
 .a_n(16'd0),.d_n(16'd0),.s_lv(16'd65535),.r_n(16'd0),.div_quo(16'd0),.div_rem(16'd0));
'''
    s+='''integer f,fd;initial begin
 fd=$fopen("sim_out/natural35-v23/extra-tuning/pcm.csv","w");
 repeat(5)@(negedge clk);rst=0;gate=1;
 // Initialization gets a full real frame; subsequent audio-only steps use64 clocks.
 ce=1;@(negedge clk);ce=0;repeat(1023)@(negedge clk);
 for(f=0;f<32768;f=f+1)begin ce=1;@(negedge clk);ce=0;repeat(63)@(negedge clk);
 $fwrite(fd,"%d,%d,%d\\n",$signed(v0.ks_out),$signed(v1.ks_out),$signed(v2.ks_out));end
 $fclose(fd);$finish;end endmodule
'''
    (OUT/'tb.sv').write_text(s)
    files=[ROOT/'src/natural35'/n for n in ['natural35_voice.v','natural35_wave_rom.v','natural35_adsr.v']]+[OUT/'tb.sv']
    frozen={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
    for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb','-o',OUT/'test.vvp',*files]),('run',[BIN/'vvp.exe',OUT/'test.vvp'])]:
        with (OUT/f'{stage}.log').open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    data=np.loadtxt(OUT/'pcm.csv',delimiter=',');assert data.shape==(32768,3)
    fs=52500000/1024;nfft=1048576;frequency=np.fft.rfftfreq(nfft,1/fs);results=[]
    for i,p in enumerate(pitches):
        target=fs*p['fcw']/2**32;x=data[2048:,i];x=x-x.mean()
        amp=abs(np.fft.rfft(x*np.hanning(len(x)),nfft))
        band=np.flatnonzero((frequency>target*.95)&(frequency<target*1.05));k=band[np.argmax(amp[band])]
        a,b,c=np.log(amp[k-1:k+2]+1e-30);offset=.5*(a-c)/(a-2*b+c)
        measured=(k+offset)*fs/nfft;cents=1200*math.log2(measured/target)
        assert abs(cents)<1,(p,measured,cents)
        results.append(dict(midi=p['midi'],target_hz=target,measured_hz=measured,cents=cents))
    assert all(hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h for p,h in frozen.items())
    result=dict(passed=True,hardware_tested=False,inputs=frozen,pitches=results)
    (OUT/'result.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
if __name__=='__main__':main()
