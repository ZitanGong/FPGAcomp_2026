"""Regenerate integration in an isolated temporary tree, never during build in place."""
from pathlib import Path
import tempfile,shutil,hashlib,json
import gen_natural35_integration as gen
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/natural35-v23'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    with tempfile.TemporaryDirectory(prefix='repro-',dir=OUT) as name:
        temp=Path(name).resolve();assert temp.is_relative_to(OUT.resolve())
        for folder in ['src','rom','constraints','web']:shutil.copytree(ROOT/folder,temp/folder)
        for path in ['build.tcl','android/build.ps1','scores/normal_no_more_original.mid']:
            p=temp/path;p.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(ROOT/path,p)
        gen.ROOT=temp;gen.OUT=temp/'src/natural35';gen.main()
        paths=[p.relative_to(ROOT).as_posix() for p in (ROOT/'src/natural35').glob('*') if p.is_file()]
        paths+=['build_natural35.tcl','constraints/natural35_hdmi_capture.sdc','web/natural35.js','web/natural35.html','android/build-natural35.ps1','scores/normal_no_more_full.json','rom/song_normal_full.hex','rom/natural35_layout_y.hex','rom/natural35_extra_fcw.hex','rom/natural35_extra_piano.hex']
        diffs=[p for p in paths if sha(ROOT/p)!=sha(temp/p)]
        assert not diffs, diffs
        result=dict(passed=True,files=len(paths),inputs={p:sha(ROOT/p) for p in paths})
        (OUT/'repro-result.json').write_text(json.dumps(result,indent=2));print('PASS reproducible integration:',len(paths),'files')
if __name__=='__main__':main()
