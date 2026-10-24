"""Verify v19 mapper, end-to-end control and compatibility against frozen v18."""
from pathlib import Path
import argparse,subprocess,json,os,re,zipfile,hashlib,math,sys
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/touch-expression-v19'
WORKSPACE=ROOT.parents[1]
BIN=Path(os.environ.get('IVERILOG_BIN',str(WORKSPACE/'tmp/iverilog12/app/bin')))
PRIM=Path(os.environ.get('GOWIN_PRIM','D:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v'))
def run(label,top,bench,files,prim=None):
    OUT.mkdir(parents=True,exist_ok=True);image=OUT/(label+'.vvp')
    inputs=[*files,bench,*([prim] if prim else [])]
    frozen={str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in inputs}
    (OUT/(label+'-compile-inputs.json')).write_text(json.dumps(frozen,indent=2))
    for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s',top,'-o',image,*files,*([prim] if prim else []),bench]),('run',[BIN/'vvp.exe','-i',image])]:
        with (OUT/(label+'-'+stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/(label+'-run.log')).read_text();assert 'PASS ' in log and 'FATAL' not in log,log[-2000:]
    assert all(hashlib.sha256(Path(p).read_bytes()).hexdigest()==h for p,h in frozen.items()),'A simulation input changed during the run; rerun this test.'
    print('\n'.join(s for s in log.splitlines() if s.startswith(('PASS ','PROGRESS '))),flush=True)
    return log
def model_check(log):
    sweep=[tuple(map(int,m)) for m in re.findall(r'SWEEP (\d+) (\d+)',log)]
    assert len(sweep)==1024
    centres=[(2*k+1)*1024//14 for k in range(7)];notes=[0,2,4,5,7,9,11]
    c3=int((ROOT/'rom/notes.hex').read_text().split()[4],16);errors=[]
    def coordinate(x):
        k=0 if x<centres[0] else 5 if x>=centres[-1] else next(i for i in range(6) if centres[i]<=x<centres[i+1])
        p=notes[k]+(x-centres[k])*(notes[k+1]-notes[k])/(centres[k+1]-centres[k])
        return p
    for x,actual in sweep:
        expected=c3*2**((12+coordinate(x))/12)
        errors.append(abs(1200*math.log2(actual/expected)))
    assert max(errors)<0.4,max(errors)
    wraps=[tuple(map(int,m)) for m in re.findall(r'WRAP (\d+) (\d+) (\d+)',log)]
    assert len(wraps)==248
    wrap_errors=[]
    for a,x,actual in wraps:
        onset=[12,0,11,35][a];anchor=100 if a<2 else 900
        p=max(0,min(35,onset+coordinate(x)-coordinate(anchor)))
        wrap_errors.append(abs(1200*math.log2(actual/(c3*2**(p/12)))))
    assert max(wrap_errors)<0.8,max(wrap_errors)
    return dict(x_positions=1024,max_pitch_error_cents=max(errors),octave_boundary_cases=len(wraps),max_anchored_error_cents=max(wrap_errors))
def references():
    z=zipfile.ZipFile(ROOT/'docs/validation/touch-expression-v19/v18-baseline-inputs.zip')
    hashes=json.loads(z.read('hashes.json'));paths=[]
    for name in ['synth21','voice','sine_rom','piano_bank']:
        rel=f'src/synth/{name}.v';raw=z.read(rel);assert hashlib.sha256(raw).hexdigest()==hashes[rel]
        text=raw.decode()
        for old in ['synth21','voice','sine_rom','piano_bank']:text=re.sub(r'\b'+old+r'\b','reference_'+old,text)
        dest=OUT/('reference_'+name+'.v');dest.write_text(text);paths.append(dest)
    return paths
def main():
    global OUT
    p=argparse.ArgumentParser();p.add_argument('--group',choices=['unit','integration','onset','compat','held','ble'],required=True);p.add_argument('--fast-luts',action='store_true');p.add_argument('--fast-config',action='store_true');a=p.parse_args()
    config_model=None
    if a.fast_config:
        assert a.group in ['integration','onset','compat','held']
        import fast_config_sim
        config_model=fast_config_sim.verified_model()
        OUT=ROOT/'sim_out/touch-expression-v19-fastconfig'
    OUT.mkdir(parents=True,exist_ok=True);primitive=PRIM
    (OUT/(a.group+'-result.json')).write_text(json.dumps(dict(passed=False,status='running',group=a.group)))
    if a.fast_luts:
        import fast_lut_sim as fast
        fast.config.PRIM=PRIM;fast.config.BIN=BIN
        primitive=fast.verified_library()
    result=dict(group=a.group,hardware_tested=False)
    files=list((ROOT/'src').rglob('*.v'))
    if config_model:files=[f for f in files if f.name!='piano_config_rom.v']+[config_model]
    if a.group=='unit':
        log=run('unit','tb_touch_expression',ROOT/'sim/tb_touch_expression.sv',[ROOT/'src/touch/touch_expression.v'])
        result.update(model_check(log))
    elif a.group=='ble':
        log=run('ble','tb_ble_expression',ROOT/'sim/tb_ble_expression.sv',list((ROOT/'src/uart').glob('*.v')))
    elif a.group=='integration':
        log=run('integration','tb_expression_top',ROOT/'sim/tb_expression_top.sv',files,primitive)
    elif a.group=='onset':
        log=run('onset','tb_expression_onset',ROOT/'sim/tb_expression_onset.sv',files,primitive)
        counts=[int(n) for _,n in re.findall(r'EDGE (\d+) (\d+)',log)];assert len(counts)==14
        result.update(edge_cases=14,max_mapper_input_to_gate_clocks=max(counts),max_mapper_input_to_gate_us=max(counts)/52.5,
                      latency_scope='Mapper update to prepared engine gate; excludes sensor acquisition, synthesis sample and I2S/DAC')
    else:
        refs=references();file='audio' if a.group=='compat' else 'held'
        source=(ROOT/f'sim/tb_touch_performance_{file}.sv').read_text()
        source=source.replace('force dut.patch_notes=logical_notes;', '$readmemh("rom/song_little_star.hex",dut.u_song0.mem);$readmemh("rom/song_normal_no_more.hex",dut.u_song1.mem);force dut.patch_notes=logical_notes;')
        source=source.replace("command(8'h01,1,style);", "command(8'h01,1,style);$display(\"PROGRESS style=%0d samples=%0d\",style,checks);$fflush();")
        bench=OUT/(file+'-bench.sv');bench.write_text(source)
        files=list((ROOT/'src').rglob('*.v'))+refs
        if config_model:files=[f for f in files if f.name!='piano_config_rom.v']+[config_model]
        log=run(file,'tb_touch_performance_audio' if file=='audio' else 'tb_touch_style_held',bench,files,primitive)
    result.update(passed=True,simulation_library=str(primitive),source_sha256={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in (ROOT/'src').rglob('*') if p.is_file()})
    if config_model:
        result.update(test_only_config_model=str(config_model),config_model_proof=fast_config_sim.inputs(),config_model_sha256=hashlib.sha256(config_model.read_bytes()).hexdigest())
    (OUT/(a.group+'-result.json')).write_text(json.dumps(result,indent=2));print(json.dumps({k:v for k,v in result.items() if k!='source_sha256'},indent=2))
if __name__=='__main__':main()
