from pathlib import Path
import subprocess,json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/practice-clients';OUT.mkdir(parents=True,exist_ok=True)
JDK=ROOT.parent/'tmp/android-tools/jdk/jdk-21.0.12.1+1/bin'
classes=['OfflineScore','MidiScore','RhythmEngine','InstrumentProtocol','PracticeTransfer']
java=[ROOT/'android/src/com/zitan/fpga/matrix'/f'{c}.java' for c in classes]+[ROOT/'android/tests/OfflinePracticeTest.java']
tracked=java+[ROOT/'web'/p for p in ['practice-codec.js','practice-codec.test.cjs','practice-transfer.js','online-scores.json']]+[Path(__file__),ROOT/'android/assets/online-scores.json']+list((ROOT/'sim_out/catalog').glob('*.mid'))
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();before={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
commands=[['node','--test','web/practice-codec.test.cjs'],[JDK/'javac.exe','-encoding','UTF-8','-d',OUT,*java],[JDK/'java.exe','-cp',OUT,'com.zitan.fpga.matrix.OfflinePracticeTest',ROOT/'sim_out/catalog']]
for i,args in enumerate(commands):
 with (OUT/f'{i}.log').open('w',encoding='utf-8') as log:r=subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT)
 print((OUT/f'{i}.log').read_text(encoding='utf-8',errors='replace'),flush=True)
 if r.returncode:raise SystemExit(r.returncode)
assert before=={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
(OUT/'result.json').write_text(json.dumps({'passed':True,'inputs':before},indent=2))
