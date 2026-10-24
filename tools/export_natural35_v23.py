"""Export a source-matched v23 build only after STA and regression qualification."""
from datetime import datetime
from pathlib import Path
import json,shutil,zipfile,subprocess
from build_natural35 import ROOT,inputs,sha
OUT=ROOT/'sim_out/natural35-v23';BASE='synth_natural35_v23'
def main():
    record=json.loads((OUT/'build-result.json').read_text())
    assert record['qualified'] and record['inputs']==inputs(),'Build not qualified/current'
    fs=ROOT/f'impl/pnr/{BASE}.fs';net=ROOT/f'impl/gwsynthesis/{BASE}.vg'
    assert sha(fs)==record['bitstream_sha256'] and sha(net)==record['netlist_sha256']
    evidence={}
    for name in ['engine-result.json','whole-result.json','control/result.json','extra-tuning/result.json','assets-result.json','geometry-result.json','bars/result.json','repro-result.json']:
        p=OUT/name;r=json.loads(p.read_text());assert r['passed'],name
        for path,digest in r.get('inputs',{}).items():assert sha(ROOT/path)==digest,('stale test',name,path)
        evidence[name]=sha(p)
    subprocess.run(['node','test/natural35-v23.test.cjs'],cwd=ROOT,check=True)
    apk=ROOT/'android/dist/natural35-v23-debug.apk'
    assert sha(apk)==json.loads((OUT/'assets-result.json').read_text())['apk_sha256']
    stamp=datetime.now().strftime('%Y%m%d-%H%M%S');dest=OUT/f'release-{stamp}';dest.mkdir(exist_ok=False)
    exported=ROOT/f'impl/pnr/{BASE}_{stamp}.fs';assert not exported.exists();shutil.copy2(fs,exported)
    for p in (ROOT/'impl/pnr').glob(BASE+'*'):
        if p.is_file() and p.suffix in ['.fs','.tr','.txt','.html','.log']:shutil.copy2(p,dest/p.name)
    for name in evidence:
        p=dest/name;p.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(OUT/name,p)
    shutil.copy2(apk,dest/apk.name);shutil.copy2(ROOT/'docs/natural35-v23.md',dest/'README.md')
    paths=set(record['inputs'])
    for folder in ['tools','sim','web','scores','test']:
        paths.update(p.relative_to(ROOT).as_posix() for p in (ROOT/folder).rglob('*') if p.is_file() and '__pycache__' not in str(p))
    with zipfile.ZipFile(dest/'source-snapshot.zip','w',zipfile.ZIP_DEFLATED) as z:
        for path in sorted(paths):z.write(ROOT/path,path)
    manifest=dict(build=record,evidence=evidence,bitstream=exported.relative_to(ROOT).as_posix(),
       apk=apk.relative_to(ROOT).as_posix(),apk_sha256=sha(apk),hardware_tested=False,
       timing_scope='ordinary setup/hold/pulse only; inherited serializer reset exceptions are not recertified',
       files={p.relative_to(dest).as_posix():sha(p) for p in dest.rglob('*') if p.is_file()})
    (dest/'manifest.json').write_text(json.dumps(manifest,indent=2))
    result={k:manifest[k] for k in ['bitstream','apk','hardware_tested']};result['directory']=dest.relative_to(ROOT).as_posix()
    (OUT/'release-result.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
if __name__=='__main__':main()
