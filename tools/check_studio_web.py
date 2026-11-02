"""Run existing web regressions and retain exact source provenance."""
from pathlib import Path
import hashlib,json,subprocess
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/studio-web';OUT.mkdir(parents=True,exist_ok=True)
tracked=sorted(p for p in (ROOT/'web').rglob('*') if p.is_file())+[ROOT/'android/assets/rhythm-library.json',Path(__file__)]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
inputs={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
tests=['recording-codec','live-tools','playback-state','studio-controls','rhythm-core','effects-controls','reverb-controls','practice-ui']
r=subprocess.run(['node','--test',*[f'web/{name}.test.cjs' for name in tests]],cwd=ROOT,capture_output=True,text=True,encoding='utf-8')
log=r.stdout+r.stderr;(OUT/'tests.log').write_text(log,encoding='utf-8')
assert r.returncode==0,log
assert inputs=={p.relative_to(ROOT).as_posix():sha(p) for p in tracked}
(OUT/'result.json').write_text(json.dumps({'passed':True,'inputs':inputs,'log':'tests.log'},indent=2))
print('PASS web regressions: '+', '.join(tests))
