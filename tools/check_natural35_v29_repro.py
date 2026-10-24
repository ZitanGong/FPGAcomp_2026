"""Regenerate in a private scratch checkout; compare every relevant output."""
from pathlib import Path
import tempfile,shutil,subprocess,sys,json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/natural35-v29'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    with tempfile.TemporaryDirectory(prefix='repro-',dir=OUT) as name:
        temp=Path(name).resolve();assert temp.is_relative_to(OUT.resolve())
        for folder in ['src','rom','constraints','web','tools']:
            shutil.copytree(ROOT/folder,temp/folder,ignore=shutil.ignore_patterns('__pycache__'))
        for p in ['build.tcl','android/build.ps1','scores/normal_no_more_original.mid']:
            target=temp/p;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(ROOT/p,target)
        with (OUT/'repro.log').open('w') as log:
            subprocess.run([sys.executable,'-X','utf8',str(temp/'tools/gen_natural35_v29.py')],cwd=temp,stdout=log,stderr=subprocess.STDOUT,check=True)
        paths=[p.relative_to(ROOT).as_posix() for p in (ROOT/'src/natural35').glob('*') if p.is_file()]
        paths+=['src/audio/pt8211_tx.v','src/hdmi/touch_heatmap.v','build_natural35.tcl','constraints/natural35_hdmi_capture.sdc','web/natural35.js','web/natural35.html','android/build-natural35.ps1','scores/normal_no_more_full.json']
        paths += [p.relative_to(ROOT).as_posix() for p in (ROOT/'rom').glob('*.hex')]
        diffs=[p for p in paths if sha(ROOT/p)!=sha(temp/p)];assert not diffs,diffs
        (OUT/'repro-result.json').write_text(json.dumps(dict(passed=True,inputs={p:sha(ROOT/p) for p in paths}),indent=2))
        print('PASS v29 regeneration:',len(paths),'files unchanged')
if __name__=='__main__':main()
