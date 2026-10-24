"""Export only a fresh source-matched, timing-qualified shared-engine build."""
from datetime import datetime
import json,shutil,zipfile,subprocess
from build_natural35 import ROOT,inputs,sha
OUT=ROOT/'sim_out/natural35-v24';BASE='synth_natural35_v24'
def main():
    r=json.loads((OUT/'build-result.json').read_text())
    assert r['qualified'] and r['inputs']==inputs(),'No current qualified physical build'
    fs=ROOT/f'impl/pnr/{BASE}.fs';net=ROOT/f'impl/gwsynthesis/{BASE}.vg'
    assert sha(fs)==r['bitstream_sha256'] and sha(net)==r['netlist_sha256']
    proofs=[OUT/n for n in ['shared-result.json','config-proof/result.json','whole-result.json','engine-result.json','repro-result.json']]
    proofs+=[ROOT/'sim_out/natural35-v23/assets-result.json']
    for p in proofs:
        t=json.loads(p.read_text());assert t['passed'],p
        for f,h in t['inputs'].items():assert sha(ROOT/f)==h,('Stale evidence',p,f)
    subprocess.run(['node','test/natural35-v23.test.cjs'],cwd=ROOT,check=True)
    stamp=datetime.now().strftime('%Y%m%d-%H%M%S');dest=OUT/f'release-{stamp}';dest.mkdir(exist_ok=False)
    published=ROOT/f'impl/pnr/{BASE}_{stamp}.fs';shutil.copy2(fs,published)
    for p in (ROOT/'impl/pnr').glob(BASE+'.*'):
        if p.suffix in ['.fs','.tr','.txt','.html','.log']:shutil.copy2(p,dest/p.name)
    for i,p in enumerate(proofs):shutil.copy2(p,dest/f'proof-{i}-{p.name}')
    apk=ROOT/'android/dist/natural35-v23-debug.apk';shutil.copy2(apk,dest/apk.name)
    shutil.copy2(ROOT/'docs/natural35-v24.md',dest/'README.md')
    paths=set(r['inputs'])
    for folder in ['tools','sim','web','scores','test','docs']:
        paths.update(p.relative_to(ROOT).as_posix() for p in (ROOT/folder).rglob('*') if p.is_file() and '__pycache__' not in str(p) and p.suffix not in ['.zip','.fs'])
    with zipfile.ZipFile(dest/'source-snapshot.zip','w',zipfile.ZIP_DEFLATED) as z:
        for path in sorted(paths):z.write(ROOT/path,path)
    manifest=dict(build=r,bitstream=published.relative_to(ROOT).as_posix(),apk=apk.relative_to(ROOT).as_posix(),apk_sha256=sha(apk),hardware_tested=False,
                  timing_scope='ordinary setup/hold/pulse; inherited serializer reset exceptions not recertified',
                  files={p.name:sha(p) for p in dest.iterdir() if p.is_file()})
    (dest/'manifest.json').write_text(json.dumps(manifest,indent=2))
    result={k:manifest[k] for k in ['bitstream','apk','hardware_tested']};result['directory']=dest.relative_to(ROOT).as_posix()
    (OUT/'release-result.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
if __name__=='__main__':main()
