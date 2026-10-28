"""Measure stepped pluck tuning from RTL PCM, not from FCWs alone."""
from pathlib import Path
import os,subprocess,json,hashlib,math
import numpy as np
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/physical-semitones'
def main():
 OUT.mkdir(parents=True,exist_ok=True)
 binary=Path(os.environ['IVERILOG_BIN'])
 files=[ROOT/p for p in ['sim/tb_physical_semitones.sv','src/natural35/natural35_voice.v','src/natural35/natural35_adsr.v','src/natural35/natural35_wave_rom.v']]
 tracked=files+[ROOT/'rom/expression_physical.hex',Path(__file__)]
 sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
 frozen={str(p):sha(p) for p in tracked}
 for stage,command in [('compile',[binary/'iverilog.exe','-g2012','-s','tb_physical_semitones','-o',OUT/'test.vvp',*files]),('run',[binary/'vvp.exe',OUT/'test.vvp'])]:
  with (OUT/(stage+'.log')).open('w') as log:subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
 data=np.loadtxt(OUT/'pluck.csv').reshape(60,16384);fs=52500000/1024;nfft=262144
 frequencies=np.fft.rfftfreq(nfft,1/fs);results=[]
 for n,x in enumerate(data):
  target=440*2**((36+n-69)/12);x=x[256:];x=x-x.mean()
  spectrum=abs(np.fft.rfft(x*np.hanning(len(x)),nfft))
  indices=np.flatnonzero((frequencies>target*.97)&(frequencies<target*1.03));k=int(indices[np.argmax(spectrum[indices])])
  assert spectrum[k]>1,(n,'silent')
  a,b,c=np.log(spectrum[k-1:k+2]+1e-30);offset=.5*(a-c)/(a-2*b+c)
  measured=(k+offset)*fs/nfft;cents=1200*math.log2(measured/target)
  results.append(dict(midi=36+n,target_hz=target,simulated_hz=measured,cents=cents))
 assert frozen=={str(p):sha(p) for p in tracked}
 passed=all(abs(r['cents'])<2 for r in results)
 (OUT/'result.json').write_text(json.dumps(dict(passed=passed,hardware_tested=False,inputs=frozen,pitches=results),indent=2))
 assert passed,sorted(results,key=lambda r:-abs(r['cents']))[:5]
 print('PASS 60 pluck pitches: max absolute error %.4f cents'%max(abs(r['cents']) for r in results))
if __name__=='__main__':main()
