"""Verify v20 evidence and optionally export ONE successful physical candidate.

Never flashes a device. A passing report does not certify inherited reset exceptions.
"""
from pathlib import Path
import argparse, hashlib, json, shutil, subprocess, zipfile
from datetime import datetime
from build_v17 import inputs as fpga_inputs
from build_touch_performance_pnr import timing

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'docs/validation/matrix32-v20'
BASE = 'synth21_touch_performance_v17'
FS = 'impl/pnr/synth_matrix32_v20_20261023.fs'

def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p): return json.loads(p.read_text(encoding='utf-8-sig'))
def hashes(mapping):
    for name, digest in mapping.items():
        p = Path(name)
        if not p.is_absolute(): p = ROOT / p
        assert p.is_file() and sha(p) == digest, ('Changed evidence input', name)

def validate():
    evidence = {}
    unit = read(ROOT/'sim_out/matrix32-v20/unit-results.json')
    assert set(unit) == {'keymap','expression','hdmi','ble','mux','engine','spectrum'}
    for name, row in unit.items():
        assert row['passed'], name
        hashes(row.get('inputs', {}))
    assert unit['spectrum']['samples'] == 32768
    assert sha(ROOT/'sim_out/matrix32-v20/sine32.txt') == unit['spectrum']['pcm_sha256']
    evidence['unit'] = 'sim_out/matrix32-v20/unit-results.json'
    for label, name in {
        'whole':'sim_out/matrix32-v20/whole-result.json',
        'gate':'sim_out/matrix32-v20/gate-core/result.json',
        'geometry':'sim_out/matrix32-v20/geometry/result.json',
        'keymap_history':'sim_out/matrix32-v20/keymap-history/result.json',
        'compat':'sim_out/touch-expression-v19-fastconfig/compat-result.json',
        'held':'sim_out/touch-expression-v19-fastconfig/held-result.json',
        'apk_package':'sim_out/matrix32-v20/apk-package-check.json',
    }.items():
        row = read(ROOT/name)
        assert row['passed'], label
        hashes(row.get('inputs', {})); hashes(row.get('source_sha256', {}))
        if label in ['compat','held']:
            stem='audio' if label=='compat' else 'held'
            hashes(read(ROOT/f'sim_out/touch-expression-v19-fastconfig/{stem}-compile-inputs.json'))
            hashes(row.get('config_model_proof', {}))
        evidence[label] = name
    geometry = read(ROOT/evidence['geometry'])
    assert sha(OUT/'pre-indexed-inputs.zip') == geometry['archive_sha256']
    assert sha(OUT/'pre-indexed-inputs.zip') == read(ROOT/evidence['keymap_history'])['archive_sha256']
    # The closure transforms must remain tied to the frozen pre-closure model,
    # not merely compare two copies of the newly edited production algorithm.
    transforms=[]
    if 'ctx_mem' in (ROOT/'src/matrix32/shared_synth32.v').read_text(encoding='utf-8'):
        transforms += [('context_model','phase-ram/result.json','production_equivalence_checked'),
                       ('context_gate','phase-ram/gate-result.json',None)]
    if 'SUM_PITCH=10' in (ROOT/'src/matrix32/matrix_expression.v').read_text(encoding='utf-8'):
        transforms += [('split_pitch','pitch-pipeline-probe/result.json','production_equivalence_checked')]
    if 'DIRECT_COMMIT' in (ROOT/'src/touch/touch_snapshot_cdc.v').read_text(encoding='utf-8'):
        transforms += [('mailbox','mailbox-probe/result.json','production_tested')]
        assert '.DIRECT_COMMIT(MATRIX_EN)' in (ROOT/'src/hdmi/spectrum_scope_hdmi.v').read_text(encoding='utf-8')
    if 'ramp(target,s_lv,d_n);' not in (ROOT/'src/synth/adsr.v').read_text(encoding='utf-8'):
        transforms += [('adsr_target','adsr-target-probe/result.json','production_tested')]
    if 'match_point_q' in (ROOT/'src/touch/touch_patch_tracks.v').read_text(encoding='utf-8'):
        transforms += [('track_prefetch','track-prefetch-probe/result.json','production_tested')]
    for label,sub,flag in transforms:
        rel='sim_out/matrix32-v20/'+sub;row=read(ROOT/rel)
        assert row['passed'] and (not flag or row.get(flag)), ('Stale/nonproduction transform proof',label)
        if label=='mailbox':
            assert row['legacy_independent_resets_checked'] and row['destination_reset_checked'] and row['staggered_release_checked']
        hashes(row['inputs']);evidence[label]=rel
    proof = read(ROOT/'sim_out/v17-synthesis-proof.json')
    assert proof['source_sha256'] == fpga_inputs(), 'Stale synthesis'
    assert sha(ROOT/f'impl/gwsynthesis/{BASE}.vg') == proof['netlist_sha256']
    gate = read(ROOT/evidence['gate'])
    assert gate['full_netlist_sha256'] == proof['netlist_sha256'], 'Stale gate test'
    # Preserve all pre-existing waveform/parameter ROMs and timing constraints.
    with zipfile.ZipFile(OUT/'v19-inputs.zip') as z:
        for name in z.namelist():
            if name.startswith(('rom/', 'constraints/')) and not name.endswith('/'):
                assert (ROOT/name).read_bytes() == z.read(name), ('Baseline changed', name)
    for name, digest in {
        'impl/pnr/synth21_touch_expression_v19_20261022.fs':'a5039a96140a2418bcc6e40e9ebcd6ee2adc03d958363f0870f0a0131648398e',
        'impl/pnr/synth21_touch_velocity_v18_20261021.fs':'8afe4883cb301d64d163dd82ea8477abe482de3b633df89629d7400b5ae491ab',
    }.items(): assert sha(ROOT/name) == digest, 'Fallback bitstream changed'
    apk = read(ROOT/'android/dist/build-manifest.json')
    assert apk['passed'] and apk['min_sdk'] == 26 and apk['target_sdk'] == 35
    hashes(apk['source_sha256'])
    assert sha(ROOT/apk['apk']) == apk['apk_sha256']
    signature = str(apk['signature_report']).lower()
    assert 'verified using v2 scheme (apk signature scheme v2): true' in signature
    with zipfile.ZipFile(ROOT/apk['apk']) as z:
        assert 'classes.dex' in z.namelist()
        for p in (ROOT/'web').rglob('*'):
            if p.is_file():
                assert z.read('assets/'+p.relative_to(ROOT/'web').as_posix()) == p.read_bytes(), p
    web = subprocess.run(['node', 'sim/test_matrix_web.cjs'], cwd=ROOT,
                         capture_output=True, text=True, check=True)
    browser = subprocess.run(['node', 'sim/test_matrix_browser.cjs'], cwd=ROOT,
                             capture_output=True, text=True, check=True)
    legacy = subprocess.run(['node', 'sim/test_expression_web.cjs'], cwd=ROOT,
                            capture_output=True, text=True, check=True)
    return evidence, proof, apk, web.stdout+browser.stdout+legacy.stdout

def source_set():
    paths = [ROOT/'build.tcl', ROOT/'build_opt_syn.tcl', ROOT/'android/AndroidManifest.xml', ROOT/'android/build.ps1']
    paths += list(ROOT.glob('*.gprj'))
    for folder in ['src','rom','constraints','web','android/src','tools','sim']:
        paths += [p for p in (ROOT/folder).rglob('*') if p.is_file() and '__pycache__' not in p.parts]
    return {p.relative_to(ROOT).as_posix(): sha(p) for p in sorted(set(paths))}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--candidate', type=Path)
    parser.add_argument('--verify', action='store_true')
    parser.add_argument('--snapshot', type=Path, help='Save source-only recovery ZIP under this validation directory; never includes signing keys.')
    args = parser.parse_args()
    if sum([args.verify, bool(args.candidate), bool(args.snapshot)])>1:parser.error('Choose only one action')
    if args.verify:
        manifest = read(OUT/'release-manifest.json')
        assert manifest['source_sha256'] == source_set(), 'Release sources changed'
        hashes(manifest['artifacts_sha256'])
        assert manifest['ordinary_data_timing_pass']
        print('PASS portable v20 source/artifact fingerprints. Stored reports are not rerun; no hardware/phone verification.')
        return
    evidence, proof, apk, web_log = validate()
    if args.snapshot:
        dest=args.snapshot.resolve()
        assert dest.is_relative_to(OUT.resolve()) and not dest.exists(), 'Snapshot must be a new validation file'
        frozen=source_set()
        with zipfile.ZipFile(dest,'x',compression=zipfile.ZIP_DEFLATED,compresslevel=8) as z:
            for rel in frozen:z.write(ROOT/rel,rel)
            z.writestr('hashes.json',json.dumps(frozen,indent=2))
            z.writestr('evidence/synthesis-proof.json',json.dumps(proof,indent=2))
            for name,rel in evidence.items():z.write(ROOT/rel,'evidence/'+name+'.json')
        assert source_set()==frozen, 'Source changed during snapshot'
        print(f'Saved source-only snapshot: {dest}; {len(frozen)} files; SHA256={sha(dest)}')
        return
    if not args.candidate:
        print('PASS current digital/app evidence; no physical candidate exported.')
        return
    candidate = args.candidate.resolve()
    assert candidate.is_relative_to((ROOT/'sim_out/v17-physical').resolve())
    record = read(candidate/'pnr-result.json')
    assert record['returncode'] == 0 and record['fresh_bitstream'] and record['timing_driven']
    assert record['source_sha256'] == fpga_inputs()
    assert record['netlist_sha256'] == proof['netlist_sha256']
    assert sha(candidate/'physical.tcl') == record['script_sha256']
    if record.get('incremental_place'):
        assert record['incremental_place']['netlist_sha256']==proof['netlist_sha256']
        assert sha(candidate/'placement-input.p')==record['incremental_place']['sha256']
    tr = candidate/f'impl/pnr/{BASE}.tr'
    assert timing(tr) == record['timing'] and record['timing']['ordinary_data_timing_pass']
    fs = candidate/f'impl/pnr/{BASE}.fs'
    assert sha(fs) == record['bitstream_sha256']
    # Unique export only: do not silently overwrite a previously different release.
    dest = ROOT/FS
    if dest.exists(): assert sha(dest) == sha(fs), 'Different v20 export already exists'
    else: shutil.copyfile(fs, dest)
    physical = OUT/'physical'
    physical.mkdir(exist_ok=True)
    if record.get('incremental_place'):shutil.copyfile(candidate/'placement-input.p',physical/'placement-input.p')
    for p in [candidate/'pnr-result.json', candidate/'pnr-inputs.json', candidate/'physical.tcl',
              candidate/'gowin-pnr.log', tr, candidate/f'impl/pnr/{BASE}.rpt.txt',
              ROOT/'sim_out/v17-synthesis-proof.json', ROOT/proof['log']]:
        shutil.copyfile(p, physical/p.name)
    evidence_dir = OUT/'evidence'
    evidence_dir.mkdir(exist_ok=True)
    for name, rel in evidence.items(): shutil.copyfile(ROOT/rel, evidence_dir/(name+'.json'))
    (evidence_dir/'web.log').write_text(web_log, encoding='utf-8')
    shutil.copyfile(ROOT/'android/dist/build-manifest.json', evidence_dir/'apk.json')
    report = (candidate/f'impl/pnr/{BASE}.rpt.txt').read_text(errors='replace')
    import re
    resources = {n:float(m[1]) for n in ['Logic','Register','CLS','BSRAM','DSP']
                 if (m:=re.search(r'^\s*'+n+r'\s*\|\s*(\d+(?:\.\d+)?)/',report,re.M))}
    artifacts = [ROOT/FS, ROOT/apk['apk']]
    artifacts += [p for folder in [physical,evidence_dir] for p in folder.iterdir() if p.is_file()]
    # Published reports/benches are portable; source/ROM inputs are already in
    # source_set(). Generated test inputs stay under evidence/inputs rather than
    # making a release verifier depend on ignored build caches being present.
    for rel in evidence.values():
        row = read(ROOT/rel)
        groups = row.values() if rel.endswith('unit-results.json') else [row]
        for group in groups:
            if isinstance(group,dict):
                for name in group.get('inputs',{}):
                    p = Path(name);p=p if p.is_absolute() else ROOT/p
                    relative=p.relative_to(ROOT)
                    if relative.parts[0]=='sim_out':
                        copied=evidence_dir/'inputs'/relative
                        copied.parent.mkdir(parents=True,exist_ok=True)
                        shutil.copyfile(p,copied);artifacts.append(copied)
    for stem in ['audio','held']:
        cache=ROOT/'sim_out/touch-expression-v19-fastconfig'
        frozen=read(cache/(stem+'-compile-inputs.json'));hashes(frozen)
        for suffix in ['-run.log','-compile.log','-compile-inputs.json','-bench.sv']:
            p=cache/(stem+suffix);copied=evidence_dir/p.name
            shutil.copyfile(p,copied);artifacts.append(copied)
    for sub in ['keymap-history','geometry','gate-core']:
        p=ROOT/'sim_out/matrix32-v20'/sub/'run.log';copied=evidence_dir/(sub+'-run.log')
        shutil.copyfile(p,copied);artifacts.append(copied)
    pcm=evidence_dir/'sine32.txt'
    shutil.copyfile(ROOT/'sim_out/matrix32-v20/sine32.txt',pcm)
    artifacts += [pcm, OUT/'pre-indexed-inputs.zip', OUT/'v19-inputs.zip']
    if (OUT/'pre-closure-inputs.zip').exists():artifacts.append(OUT/'pre-closure-inputs.zip')
    manifest = dict(version='matrix32-v20', created_at=datetime.now().isoformat(),
        physical_options=dict(place=record['place_option'],route=record['route_option'],route_maxfan=record.get('route_maxfan',23),replicate_resources=record.get('replicate_resources',0),incremental_place=record.get('incremental_place')),
        ordinary_data_timing_pass=True, timing=record['timing'], resources=resources,
        hardware_tested=False, android_phone_tested=False, hdmi_reset_safety_verified=False,
        full_timing_closed=None, candidate=record['directory'],
        source_sha256=source_set(),
        artifacts_sha256={p.relative_to(ROOT).as_posix():sha(p) for p in sorted(set(artifacts))})
    (OUT/'release-manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in manifest.items() if not k.endswith('sha256')},indent=2))
    print('Exported:',dest)

if __name__ == '__main__': main()
