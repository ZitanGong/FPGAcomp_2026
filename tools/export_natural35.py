"""Export only the source-matched, timing-qualified v21 candidate. No upload/programming."""
from pathlib import Path
from datetime import datetime
import json,shutil
from build_natural35 import ROOT,OUT,BASE,inputs,sha

def main():
    record=json.loads((OUT/'build-result.json').read_text())
    assert record['qualified'] and record['returncode']==0, 'No qualified build'
    assert record['inputs']==inputs(), 'Source changed after build'
    fs=ROOT/f'impl/pnr/{BASE}.fs'
    assert sha(fs)==record['bitstream_sha256']
    assert sha(ROOT/f'impl/gwsynthesis/{BASE}.vg')==record['netlist_sha256']
    header=fs.read_bytes()[:500]
    assert b'GW5AST-138' in header and b'GW5AST-LV138PG484AC1/I0' in header
    evidence={}
    for name in ['engine-result.json','whole-result.json','control/result.json','tuning/result.json','assets-result.json','geometry-result.json']:
        p=OUT/name; result=json.loads(p.read_text())
        assert result['passed'], name
        for path,digest in result.get('inputs',{}).items():
            assert sha(ROOT/path)==digest, ('Stale test',name,path)
        evidence[name]=sha(p)
    apk=ROOT/'android/dist/natural35-v21-debug.apk'
    assert sha(apk)==json.loads((OUT/'assets-result.json').read_text())['apk_sha256']
    stamp=datetime.now().strftime('%Y%m%d-%H%M%S')
    destination=OUT/f'release-{stamp}'
    destination.mkdir(exist_ok=False)
    for p in (ROOT/'impl/pnr').glob(BASE+'*'):
        if p.suffix in ['.fs','.tr','.txt','.html','.log']:
            shutil.copy2(p,destination/p.name)
    shutil.copy2(ROOT/f'impl/gwsynthesis/{BASE}_syn.rpt.html',destination/'synthesis.html')
    for name in evidence:
        target=destination/name;target.parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(OUT/name,target)
    shutil.copy2(apk,destination/apk.name)
    shutil.copy2(ROOT/'docs/natural35-v22.md',destination/'README.md')
    export=ROOT/f'impl/pnr/{BASE}_{stamp}.fs'
    assert not export.exists()
    shutil.copy2(fs,export)
    manifest=dict(build=record,test_evidence=evidence,bitstream=export.relative_to(ROOT).as_posix(),
                  apk=apk.relative_to(ROOT).as_posix(),apk_sha256=sha(apk),hardware_tested=False,
                  generator_sha256={p.relative_to(ROOT).as_posix():sha(p) for p in [*(ROOT/'tools').glob('gen_natural35*.py'),ROOT/'tools/natural35_piano_memory.py',ROOT/'tools/natural35_interaction_v22.py',ROOT/'tools/natural35_monotone_glide.py']},
                  timing_scope='ordinary setup/hold/pulse; not full CDC/reset signoff',
                  exported_files={p.relative_to(destination).as_posix():sha(p) for p in destination.rglob('*') if p.is_file()})
    (destination/'manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
    (OUT/'release-result.json').write_text(json.dumps(dict(directory=destination.relative_to(ROOT).as_posix(),bitstream=manifest['bitstream'],apk=manifest['apk'],hardware_tested=False),indent=2))
    print(json.dumps(dict(directory=str(destination),bitstream=str(export),apk=str(apk)),indent=2))

if __name__=='__main__':main()
