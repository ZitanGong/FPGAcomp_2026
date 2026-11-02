"""Decode the full RTL recording in both shipped clients and compare exported WAVs."""
from pathlib import Path
import hashlib,json,subprocess,wave,math,struct,zlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/recording'
JDK=ROOT.parent/'tmp/android-tools/jdk/jdk-21.0.12.1+1/bin'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
tracked=[ROOT/'web/recording-codec.js',ROOT/'web/recording-codec.test.cjs',ROOT/'android/src/com/zitan/fpga/matrix/RecordingTransfer.java',ROOT/'android/src/com/zitan/fpga/matrix/InstrumentProtocol.java',ROOT/'android/tests/RecordingTransferTest.java',OUT/'capture.hex',OUT/'filtered.hex',OUT/'result.json',Path(__file__)]
inputs={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
record=json.loads((OUT/'result.json').read_text());assert record['passed'] and record['samples']==384512
raw=bytes(int(x,16) for x in (OUT/'capture.hex').read_text().split());(OUT/'capture.bin').write_bytes(raw);assert f'{zlib.crc32(raw):08x}'==record['crc32']
commands=[['node','--test','web/recording-codec.test.cjs'],[JDK/'javac.exe','-encoding','UTF-8','-d',OUT,*tracked[2:5]],[JDK/'java.exe','-cp',OUT,'com.zitan.fpga.matrix.RecordingTransferTest',OUT/'capture.bin',OUT/'java.wav'],['node','-e',"const fs=require('fs'),r=require('./web/recording-codec.js'),b=fs.readFileSync('sim_out/recording/capture.bin');fs.writeFileSync('sim_out/recording/web.wav',r.wav(b,{bytes:b.length,samples:b.length*2,rate:12817,crc:r.crc32(b)}));"]]
logs=[]
for cmd in commands:
 r=subprocess.run(list(map(str,cmd)),cwd=ROOT,capture_output=True,text=True,encoding='utf-8',errors='replace');logs.append(r.stdout+r.stderr);assert r.returncode==0,logs[-1]
(OUT/'clients.log').write_text('\n'.join(logs),encoding='utf-8')
assert (OUT/'java.wav').read_bytes()==(OUT/'web.wav').read_bytes()
with wave.open(str(OUT/'web.wav')) as w:
 assert w.getnchannels()==1 and w.getsampwidth()==2 and w.getframerate()==12817 and w.getnframes()==384512
 samples=struct.unpack('<384512h',w.readframes(w.getnframes()))
filtered=[int(x,16) for x in (OUT/'filtered.hex').read_text().split()];filtered=[x if x<32768 else x-65536 for x in filtered]
snr=10*math.log10(sum(x*x for x in filtered[64:])/sum((x-y)**2 for x,y in zip(filtered[64:],samples[64:])));assert snr>24
assert inputs=={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
inputs.update({p.relative_to(ROOT).as_posix():sha(p) for p in [OUT/'java.wav',OUT/'web.wav',OUT/'capture.bin',OUT/'clients.log']})
(OUT/'clients-result.json').write_text(json.dumps({'passed':True,'samples':384512,'client_wavs_identical':True,'snr_db':round(snr,2),'wav_sha256':sha(OUT/'web.wav'),'inputs':inputs},indent=2))
print('PASS full RTL recording -> Java and web: identical WAV, 384512 samples, SNR %.2f dB'%snr)
