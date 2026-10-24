"""Export a verified v19 candidate and preserve v18; no programming or Git writes."""
from pathlib import Path
import argparse,json,hashlib,shutil,subprocess,sys,zipfile
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'docs/validation/touch-expression-v19'
RAW=ROOT/'sim_out/touch-expression-v19'
FASTRAW=ROOT/'sim_out/touch-expression-v19-fastconfig'
NAME='synth21_touch_expression_v19_20261022'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):return json.loads(p.read_text())
def copy(a,b):
    # Gowin marks some outputs read-only; a repeat verified export need not
    # overwrite identical data or change the original file's attributes.
    if b.is_file() and sha(a)==sha(b):return
    b.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(a,b)

def group_directory(group):
    for base in [RAW,FASTRAW]:
        path=base/(group+'-result.json')
        if not path.exists():continue
        value=read(path)
        if not value.get('passed'):continue
        if not all(sha(ROOT/rel)==want for rel,want in value['source_sha256'].items()):continue
        if value.get('test_only_config_model'):
            import fast_config_sim
            model=fast_config_sim.verified_model()
            assert value['config_model_proof']==fast_config_sim.inputs()
            assert sha(model)==value['config_model_sha256']
        return base
    raise AssertionError('No passing result for current source: '+group)
def main():
    p=argparse.ArgumentParser();p.add_argument('--trial');p.add_argument('--snapshot-only',action='store_true');a=p.parse_args()
    if a.snapshot_only:
        # Preserve development evidence without representing an unfinished build
        # as a release. A later --trial export still requires every full check.
        assert not a.trial,'Choose a development snapshot OR a release trial.'
        tests={}
        for group in ['unit','ble','onset','integration','compat','held']:
            try:base=group_directory(group)
            except AssertionError:base=RAW
            value=read(base/(group+'-result.json'))
            if value.get('passed'):
                value=dict(value)
                if not all(sha(ROOT/rel)==want for rel,want in value['source_sha256'].items()):
                    value.update(passed=False,status='stale_source_result')
            tests[group]={k:v for k,v in value.items() if k!='source_sha256'}
        for base,dest in [(RAW,OUT/'regressions'),(FASTRAW,OUT/'fast-config-regressions'),(ROOT/'sim_out/touch-velocity-v18',OUT/'velocity-unit')]:
            for path in base.rglob('*'):
                if path.is_file() and path.suffix in ['.json','.log','.sv','.tcl','.v']:
                    copy(path,dest/path.relative_to(base))
        proof=read(ROOT/'sim_out/v17-synthesis-proof.json')
        for rel,want in proof['source_sha256'].items():assert sha(ROOT/rel)==want,rel
        copy(ROOT/'sim_out/v17-synthesis-proof.json',OUT/'synthesis-proof.json')
        copy(ROOT/proof['log'],OUT/'synthesis.log')
        files={p.relative_to(ROOT).as_posix():sha(p) for folder in ['src','rom','constraints'] for p in (ROOT/folder).rglob('*') if p.is_file()}
        files['web/index.html']=sha(ROOT/'web/index.html')
        state=dict(status='development_only',release_ready=False,hardware_tested=False,
            bitstream=None,tests=tests,source_sha256=files,
            full_netlist_sha256=proof['netlist_sha256'],
            note='Synthesis/functional evidence only. No v19 bitstream or timing acceptance is implied.')
        (OUT/'development-snapshot.json').write_text(json.dumps(state,indent=2),encoding='utf-8')
        print('Development evidence saved. NO v19 release bitstream exported.')
        return
    if not a.trial:p.error('--trial is required for a release; use --snapshot-only for unfinished work.')
    trial=(ROOT/a.trial).resolve();assert trial.is_relative_to((ROOT/'sim_out/v17-physical').resolve())
    record=read(trial/'pnr-result.json')
    assert record['returncode']==0 and record['fresh_bitstream'] and record['timing']['ordinary_data_timing_pass']
    for rel,want in record['source_sha256'].items():assert sha(ROOT/rel)==want,('Build input changed',rel)
    assert sha(trial/'physical.tcl')==record['script_sha256']
    net=ROOT/'impl/gwsynthesis/synth21_touch_performance_v17.vg'
    assert sha(net)==record['netlist_sha256']
    fs=trial/'impl/pnr/synth21_touch_performance_v17.fs';assert sha(fs)==record['bitstream_sha256']
    tests={}
    for group in ['unit','ble','onset','integration','compat','held']:
        value=read(group_directory(group)/(group+'-result.json'));assert value['passed'],group
        for rel,want in value['source_sha256'].items():assert sha(ROOT/rel)==want,(group,rel)
        tests[group]={k:v for k,v in value.items() if k!='source_sha256'}
    gate=read(RAW/'mapper-gate/result.json');assert gate['passed']
    assert gate['source_sha256']==sha(ROOT/'src/touch/touch_expression.v')
    for name,want in gate['rom_sha256'].items():assert sha(ROOT/'rom'/name)==want
    cone=read(RAW/'full-cone/result.json');assert cone['passed'] and cone['full_netlist_sha256']==record['netlist_sha256']
    for rel,want in cone['source_sha256'].items():assert sha(ROOT/rel)==want,('Full cone source changed',rel)
    velocity_dir=ROOT/'sim_out/touch-velocity-v18'
    velocity_unit=read(velocity_dir/'unit-check.json');assert velocity_unit['passed']
    for rel in ['src/touch/touch_patch_tracks.v','src/touch/touch_patch_tables.vh','src/synth/strike_gain.v']:
        assert sha(ROOT/rel)==velocity_unit['source_sha256'][rel],rel
    for label in ['tracks-p0','tracks-p1','gain']:
        text=(velocity_dir/(label+'-run.log')).read_text();assert 'PASS ' in text and 'FATAL' not in text
    for label,count in [('audio',5268),('held',404)]:
        text=(group_directory('compat' if label=='audio' else 'held')/(label+'-run.log')).read_text()
        assert f'{count} original-engine PCM samples identical' in text and 'FATAL' not in text,label
    subprocess.run(['node',str(ROOT/'sim/test_expression_web.cjs')],cwd=ROOT,check=True)
    # Verify all unchanged original tables and all physical constraints.
    with zipfile.ZipFile(OUT/'v18-baseline-inputs.zip') as z:
        baseline=json.loads(z.read('hashes.json'))
        changed=[rel for rel,want in baseline.items() if sha(ROOT/rel)!=want]
        assert not any(rel.startswith(('rom/','constraints/')) for rel in changed),changed
    proof=read(ROOT/'sim_out/v17-synthesis-proof.json')
    subprocess.run([sys.executable,str(ROOT/'tools/audit_opt_results.py')],cwd=ROOT,check=True,stdout=subprocess.DEVNULL)
    physical=next(r for r in read(ROOT/'sim_out/v17-validation/physical-audit.json') if r['directory']==a.trial)
    target=ROOT/'impl/pnr'/f'{NAME}.fs';copy(fs,target)
    for suffix in ['.tr','.rpt.txt']:
        copy(trial/f'impl/pnr/synth21_touch_performance_v17{suffix}',OUT/f'{NAME}{suffix}')
    for name in ['pnr-result.json','pnr-inputs.json','physical.tcl','gowin-pnr.log']:copy(trial/name,OUT/name)
    copy(ROOT/'sim_out/v17-synthesis-proof.json',OUT/'synthesis-proof.json')
    copy(ROOT/proof['log'],OUT/'synthesis.log')
    copy(ROOT/'impl/gwsynthesis/synth21_touch_performance_v17_syn.rpt.html',OUT/'synthesis-report.html')
    for base,dest in [(RAW,OUT/'regressions'),(FASTRAW,OUT/'fast-config-regressions'),(ROOT/'sim_out/v17-validation/fast-lut-model',OUT/'fast-lut-model')]:
        for path in base.rglob('*'):
            if path.is_file() and path.suffix in ['.json','.log','.sv','.tcl','.v']:
                copy(path,dest/path.relative_to(base))
    # Clearly separate accepted current-source runs from preserved historical
    # failures and intermediate snapshots in the raw development directories.
    for group,label in [('unit','unit'),('ble','ble'),('onset','onset'),('integration','integration'),('compat','audio'),('held','held')]:
        base=group_directory(group)
        for name in [group+'-result.json',label+'-compile-inputs.json',label+'-compile.log',label+'-run.log']:
            copy(base/name,OUT/'accepted-regressions'/name)
        tests[group]['accepted_result']='accepted-regressions/'+group+'-result.json'
    copy(RAW/'mapper-gate/impl/gwsynthesis/touch_expression.vg',OUT/'regressions/mapper-gate/touch_expression.vg')
    copy(RAW/'full-cone/cone.v',OUT/'regressions/full-cone/cone.v')
    for name in ['unit-check.json',*[label+suffix for label in ['tracks-p0','tracks-p1','gain'] for suffix in ['-compile.log','-run.log']]]:
        copy(velocity_dir/name,OUT/'velocity-unit'/name)
    old=ROOT/'impl/pnr/synth21_touch_velocity_v18_20261021.fs'
    assert sha(old)=='8afe4883cb301d64d163dd82ea8477abe482de3b633df89629d7400b5ae491ab'
    files={p.relative_to(ROOT).as_posix():sha(p) for folder in ['src','rom','constraints'] for p in (ROOT/folder).rglob('*') if p.is_file()}
    for name in ['build.tcl','build_opt_syn.tcl','fpga_project1.gprj','web/index.html',
                 'tools/gen_touch_expression_v19.py','tools/build_v17.py',
                 'tools/check_expression_v19.py','tools/check_expression_gate_v19.py',
                 'tools/check_expression_full_cone_v19.py','tools/fast_config_sim.py',
                 'tools/fast_lut_sim.py','tools/package_expression_v19.py',
                 'tools/verify_expression_v19.py','tools/audit_opt_results.py',
                 'sim/tb_touch_expression.sv','sim/tb_expression_top.sv',
                 'sim/tb_expression_onset.sv','sim/tb_ble_expression.sv',
                 'sim/test_expression_web.cjs',
                 'impl/pnr/'+NAME+'.fs','impl/pnr/synth21_touch_velocity_v18_20261021.fs']:
        files[name]=sha(ROOT/name)
    summary=dict(passed=True,hardware_tested=False,ordinary_data_timing_pass=True,
        hdmi_reset_safety_verified=False,inherited_hdmi_reset_exceptions=True,
        resources=physical['resources'],timing=record['timing'],all_reported_path_categories=physical.get('all_path_categories',{}),
        selected_trial=a.trial,bitstream=str(target.relative_to(ROOT)).replace('\\','/'),
        bitstream_sha256=sha(target),baseline_archive_sha256=sha(OUT/'v18-baseline-inputs.zip'),
        changed_existing_baseline_inputs=changed,tests=tests,mapper_gate=gate,
        full_netlist_cone={k:v for k,v in cone.items() if k!='source_sha256'},
        original_velocity_unit_checked=True,files=files)
    (OUT/'release-manifest.json').write_text(json.dumps(summary,indent=2))
    print(json.dumps({k:v for k,v in summary.items() if k not in ['files','tests']},indent=2))
if __name__=='__main__':main()
