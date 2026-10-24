"""Candidate checks. This does not certify placement, hardware or acoustics."""
from pathlib import Path
import subprocess,hashlib,json,sys
import fast_lut_sim
import fast_natural35_config
ROOT=Path(__file__).resolve().parents[1]
BIN=ROOT.parents[1]/'tmp/iverilog12/app/bin'
OUT=ROOT/'sim_out/natural35-v22'
SIM_MODELS={}
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    library=fast_lut_sim.verified_library()
    whole='--whole' in sys.argv
    bench='tb_natural35_whole' if whole else 'tb_natural35'
    label_prefix='whole' if whole else 'engine'
    sources=[p for p in (ROOT/'src').rglob('*.v') if p.name!='natural35_config_rom.v']+[fast_natural35_config.verified_model()]
    files=[SIM_MODELS.get(p.name,p) for p in sources]+[ROOT/f'sim/{bench}.sv',library]
    hashes={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sources+[ROOT/f'sim/{bench}.sv']+list((ROOT/'rom').glob('*.hex'))}
    hashes.update({str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in SIM_MODELS.values()})
    image=OUT/(label_prefix+'.vvp')
    for label,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s',bench,'-o',image,*files]),('run',[BIN/'vvp.exe','-i',image])]:
        with (OUT/(label_prefix+'-'+label+'.log')).open('w',encoding='utf-8') as log:
            subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/(label_prefix+'-run.log')).read_text()
    assert ('PASS natural35 whole' in log if whole else log.count('PASS natural35 timbre=')==4) and 'FATAL' not in log,log
    assert all(hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h for p,h in hashes.items()),'Sources changed during test'
    (OUT/(label_prefix+'-result.json')).write_text(json.dumps(dict(passed=True,hardware_tested=False,inputs=hashes,log=log),indent=2))
    print(log)
if __name__=='__main__':main()
