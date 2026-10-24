"""Small direct RTL tests for the new experimental matrix engine."""
from pathlib import Path
import subprocess,json,hashlib
ROOT=Path(__file__).resolve().parents[1]
BIN=ROOT.parents[1]/'tmp/iverilog12/app/bin'
OUT=ROOT/'sim_out/matrix32-v20';OUT.mkdir(parents=True,exist_ok=True)
def main():
 results={}
 for label,top,files in [('keymap','tb_matrix_keymap',['src/matrix32/matrix_keymap.v']),('expression','tb_matrix_expression',['src/matrix32/matrix_expression.v']),('hdmi','tb_matrix_hdmi',['src/matrix32/matrix_grid_hdmi.v']),('ble','tb_matrix_ble',['src/uart/ble_link.v','src/uart/uart_rx.v','src/uart/uart_tx.v']),('mux','tb_sample_source_mux',['src/matrix32/sample_source_mux.v','src/audio/pt8211_tx.v','src/audio/i2s_tx.v']),('engine','tb_matrix32',['src/matrix32/matrix_allocator.v','src/matrix32/shared_synth32.v'])]:
  bench=ROOT/('sim/'+top+'.sv');image=OUT/(label+'.vvp')
  inputs=[ROOT/f for f in files]+[bench]
  evidence=inputs+([ROOT/'rom/matrix35_fcw.hex',ROOT/'rom/piano_sine.hex'] if label=='engine' else [ROOT/'rom/expression_octave_v19.hex',ROOT/'rom/expression_position_v19.hex'] if label=='expression' else [])
  frozen={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in evidence}
  for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s',top,'-o',image,*inputs]),('run',[BIN/'vvp.exe','-i',image])]:
   with (OUT/(label+'-'+stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
  log=(OUT/(label+'-run.log')).read_text();assert 'PASS ' in log and 'FATAL' not in log
  assert all(hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==v for p,v in frozen.items())
  results[label]=dict(passed=True,inputs=frozen,log=log);print(log)
 import numpy as np
 pcm=np.loadtxt(OUT/'sine32.txt');assert len(pcm)>=32760 and np.max(np.abs(pcm))<32767
 fs=52500000/1024
 mag=np.abs(np.fft.rfft(pcm*np.hanning(len(pcm))))
 frequencies=np.fft.rfftfreq(len(pcm),1/fs)
 peaks=np.where((mag[1:-1]>mag[:-2]) & (mag[1:-1]>mag[2:]))[0]+1
 words=[int(x,16) for x in (ROOT/'rom/matrix35_fcw.hex').read_text().split()][:32]
 found=[]
 for index,word in enumerate(words):
  expected=word*fs/2**32
  candidates=[int(k) for k in peaks if abs(frequencies[k]-expected)<2.5]
  assert candidates,('Missing independently audible fundamental',index,expected)
  k=max(candidates,key=lambda k:mag[k]);found.append(dict(voice=index,expected_hz=expected,observed_hz=float(frequencies[k]),magnitude=float(mag[k]),bin=k))
 assert len({v['bin'] for v in found})==32
 median=np.median([v['magnitude'] for v in found]);assert min(v['magnitude'] for v in found)>median*.3
 results['spectrum']=dict(passed=True,samples=len(pcm),sample_rate_hz=fs,independent_fundamentals=32,frequencies=found,pcm_sha256=hashlib.sha256((OUT/'sine32.txt').read_bytes()).hexdigest())
 baseline=ROOT/'docs/validation/matrix32-v20/pre-indexed-unit-results.json'
 if baseline.exists():assert results['spectrum']['pcm_sha256']==json.loads(baseline.read_text())['spectrum']['pcm_sha256'],'Indexed optimization changed captured PCM'
 print('PASS spectrum: 32 distinct audible fundamental peaks in',len(pcm),'PCM samples; no clipping')
 (OUT/'unit-results.json').write_text(json.dumps(results,indent=2))
if __name__=='__main__':main()
