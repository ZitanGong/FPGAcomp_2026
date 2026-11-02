"""Check final-PCM capture against a separate FIR model and standard IMA decoder."""
from pathlib import Path
import hashlib,json,math,os,subprocess,zlib,struct,sys
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/recording';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
N=384512 if '--full' in sys.argv else 4096
values=[int(22000*math.sin(2*math.pi*440*n/(52500000/1024))+4000*math.sin(2*math.pi*1760*n/(52500000/1024))) for n in range(N*4)]
(OUT/'input.hex').write_text('\n'.join(f'{n&65535:04x}' for n in values)+'\n')
files=[ROOT/'src/natural35/performance_recorder.v',ROOT/'src/natural35/ima_record_encoder.v',ROOT/'sim/tb_performance_recorder.sv']
tracked=files+[ROOT/'rom/ima_steps.hex',Path(__file__)];sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
inputs={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_performance_recorder',f'-Ptb_performance_recorder.N={N}','-o',OUT/'test.vvp',*files]),('run',[BIN/'vvp.exe',OUT/'test.vvp'])]:
 with (OUT/(stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
log=(OUT/'run.log').read_text();assert 'PASS' in log and 'FATAL' not in log;print(log)
filtered=[int(x,16) for x in (OUT/'filtered.hex').read_text().split()];filtered=[x-65536 if x>=32768 else x for x in filtered]
kernel=[1,2,3,4,3,2,1]
expected=[sum(k*values[n-2-j] for j,k in enumerate(kernel) if n-2-j>=0)//16 for n in range(3,N*4,4)]
assert filtered==expected,'CIC2 differs from independent triangular FIR'
data=bytes(int(x,16) for x in (OUT/'capture.hex').read_text().split())
assert len(data)==N//2 and zlib.crc32(data)==int((OUT/'metadata.txt').read_text(),16)
steps=[int(x,16) for x in (ROOT/'rom/ima_steps.hex').read_text().split()][:89]
predictor=0;index=0;decoded=[];expected_codes=[]
for x in filtered:
 step=steps[index];difference=x-predictor;code=8 if difference<0 else 0;magnitude=abs(difference);delta=step//8
 for bit,threshold in [(4,step),(2,step//2),(1,step//4)]:
  if magnitude>=threshold:code|=bit;magnitude-=threshold;delta+=threshold
 predictor=max(-32768,min(32767,predictor+(-delta if code&8 else delta)))
 index=max(0,min(88,index+[-1,-1,-1,-1,2,4,6,8][code&7]));decoded.append(predictor);expected_codes.append(code)
assert data==bytes(expected_codes[n]|expected_codes[n+1]<<4 for n in range(0,len(expected_codes),2))
error=sum((a-b)**2 for a,b in zip(filtered[64:],decoded[64:]));signal=sum(a*a for a in filtered[64:])
snr=10*math.log10(signal/error);assert snr>24,snr
assert inputs=={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
result={'passed':True,'samples':N,'snr_db':round(snr,2),'crc32':f'{zlib.crc32(data):08x}','inputs':inputs}
(OUT/'result.json').write_text(json.dumps(result,indent=2));print('PASS independent FIR, IMA codes, CRC32, SNR',round(snr,2),'dB')

ble_files=[ROOT/'src/natural35'/f'{n}.v' for n in ['natural35_ble_link','natural35_note_tuning','audio_xy_telemetry','key_test_controller','performance_recorder','ima_record_encoder']]+[ROOT/'src/uart/uart_rx.v',ROOT/'src/uart/uart_tx.v',ROOT/'sim/tb_record_ble.sv']
ble_inputs={p.relative_to(ROOT).as_posix():sha(p) for p in ble_files+[ROOT/'rom/ima_steps.hex',Path(__file__)]}
for stage,cmd in [('ble-compile',[BIN/'iverilog.exe','-g2012','-s','tb_record_ble','-o',OUT/'ble.vvp',*ble_files]),('ble-run',[BIN/'vvp.exe',OUT/'ble.vvp'])]:
 with (OUT/(stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
log=(OUT/'ble-run.log').read_text();assert 'PASS' in log and 'FATAL' not in log;print(log)
assert ble_inputs=={p.relative_to(ROOT).as_posix():sha(p) for p in ble_files+[ROOT/'rom/ima_steps.hex',Path(__file__)]}
(OUT/'ble-result.json').write_text(json.dumps({'passed':True,'inputs':ble_inputs,'log':log},indent=2))
