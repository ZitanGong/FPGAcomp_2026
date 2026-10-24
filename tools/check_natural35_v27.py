"""v27 validation with separate evidence; never relabel v23 tests."""
import sys,json,hashlib,subprocess
import check_natural35 as engine
import fast_natural35_config,fast_lut_sim,fast_natural38_config
ROOT=engine.ROOT;OUT=ROOT/'sim_out/natural35-v27'
def shared():
    OUT.mkdir(parents=True,exist_ok=True)
    files=[ROOT/'src/natural35'/f for f in ['natural38_piano_bank.v','natural38_config_rom.v','natural35_piano_bank.v','natural35_extra_piano_bank.v','natural35_extra_config_rom.v']]
    files += [fast_natural35_config.verified_model(),fast_lut_sim.verified_library(),ROOT/'sim/tb_natural38_shared.sv']
    hashes={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in files+list((ROOT/'rom').glob('*.hex'))}
    model=fast_natural38_config.verified_model()
    files=[model if p.name=='natural38_config_rom.v' else p for p in files]
    hashes[model.relative_to(ROOT).as_posix()]=hashlib.sha256(model.read_bytes()).hexdigest()
    image=OUT/'shared.vvp'
    for phase,args in [('compile',[engine.BIN/'iverilog.exe','-g2012','-s','tb_natural38_shared','-o',image,*files]),('run',[engine.BIN/'vvp.exe','-i',image])]:
        with (OUT/f'shared-{phase}.log').open('w') as log:subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/'shared-run.log').read_text();assert 'PASS shared38' in log
    assert all(hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h for p,h in hashes.items())
    (OUT/'shared-result.json').write_text(json.dumps(dict(passed=True,inputs=hashes,log=log),indent=2));print(log)
if __name__=='__main__':
    engine.OUT=OUT
    if '--shared' in sys.argv:shared()
    else:
        engine.SIM_MODELS={'natural38_config_rom.v':fast_natural38_config.verified_model()}
        engine.main()
