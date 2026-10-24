"""Create an isolated, reproducible six-slot candidate from frozen v24 inputs."""
from pathlib import Path
import json,hashlib,shutil,zipfile,subprocess,sys
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/night-20261023/v25-six-slot'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    probe=ROOT/'sim_out/night-20261023/schedule-probe-v25'
    proof=json.loads((probe/'result.json').read_text())
    assert proof['passed'] and sha(probe/'natural38_piano_bank.v')==proof['candidate_sha256']
    assert all(sha(ROOT/p)==h for p,h in proof['inputs'].items())
    OUT.mkdir(parents=True,exist_ok=False)
    for folder in ['src','rom','constraints','tools','sim','web','test']:
        shutil.copytree(ROOT/folder,OUT/folder,ignore=shutil.ignore_patterns('__pycache__'))
    for p in ['build.tcl','build_natural35.tcl','android/build.ps1','scores/normal_no_more_original.mid']:
        dst=OUT/p;dst.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(ROOT/p,dst)
    for p in ['sim_out/v17-validation/fast-lut-model','sim_out/natural35-config-proof']:
        shutil.copytree(ROOT/p,OUT/p)
    paths=[p for f in ['src','rom','constraints','tools','sim'] for p in (OUT/f).rglob('*') if p.is_file()]+[OUT/'build_natural35.tcl']
    baseline={p.relative_to(OUT).as_posix():sha(p) for p in paths}
    (OUT/'baseline.json').write_text(json.dumps(baseline,indent=2))
    with zipfile.ZipFile(OUT/'baseline.zip','w',zipfile.ZIP_DEFLATED) as z:
        for p in paths:z.write(p,p.relative_to(OUT))
    # The independently proven fast FSM is a frozen generation template.
    template=OUT/'tools/templates/v25_fast_bank.v';template.parent.mkdir(exist_ok=True)
    shutil.copy2(probe/'natural38_piano_bank.v',template)
    gen=(ROOT/'tools/gen_natural35_v24.py').read_text()
    gen=gen.replace('[3,0,7,3,3]','[3,0,7,3,3,3,3]').replace('len(refs)==40','len(refs)==42')
    gen=gen.replace("    put('src/natural35/natural38_piano_bank.v',bank)",'''    bank=read('tools/templates/v25_fast_bank.v')
    bank=bank.replace('NVOX = 40','NVOX = 42').replace('VPV  = 5','VPV  = 6')
    bank=bank.replace('S4=ks_delay(e*VPV+4);','S4=ks_delay(e*VPV+4),S5=ks_delay(e*VPV+5);')
    bank=bank.replace('[79:0] LOCAL_SEEDS={S4,S3,S2,S1,S0}', '[95:0] LOCAL_SEEDS={S5,S4,S3,S2,S1,S0}')
    bank=bank.replace('pcm_hold[4]<=0;', 'pcm_hold[4]<=0;pcm_hold[5]<=0;')
    bank=bank.replace('assign v_pcm[(VPV*e+4)*16 +: 16] = pcm_hold[4];', 'assign v_pcm[(VPV*e+4)*16 +: 16] = pcm_hold[4];\\n        assign v_pcm[(VPV*e+5)*16 +: 16] = pcm_hold[5];')
    put('src/natural35/natural38_piano_bank.v',bank)''')
    gen=gen.replace('range(8)','range(7)').replace('refs[e*5:e*5+5]','refs[e*6:e*6+6]').replace('[0]*48','[0]*32')
    gen=gen.replace('40*16','42*16').replace('40*32','42*32').replace('35*32+:160','35*32+:224').replace("{64'd0,extra_fcw", "{128'd0,extra_fcw")
    gen=gen.replace("{2'd0,EXTRA_EN", "{4'd0,EXTRA_EN").replace("{2'd0,{3{EXTRA_EN", "{4'd0,{3{EXTRA_EN")
    gen=gen.replace('synth_natural35_v24','synth_natural35_v25')
    gen=gen.replace("    put('build_natural35.tcl',s)","    s=s.replace('set_option -route_option 1','set_option -route_option 0').replace('set_option -replicate_resources 1','set_option -replicate_resources 0')\n    put('build_natural35.tcl',s)")
    gen=gen.replace('Generated v24: eight five-slot piano engines, unchanged model arithmetic.','Generated v25: seven six-slot engines, parallel envelope scheduling.')
    (OUT/'tools/gen_natural35_v25.py').write_text(gen)
    fast=(ROOT/'tools/fast_natural38_config.py').read_text().replace('natural35-v24','natural35-v25')
    fast=fast.replace('[3,0,7,3,3]','[3,0,7,3,3,3,3]').replace('range(8)','range(7)').replace('refs[e*5:e*5+5]','refs[e*6:e*6+6]').replace("['0']*48","['0']*32").replace('[1663:0]','[1455:0]').replace('e<8','e<7').replace('all8x128','all7x128')
    (OUT/'tools/fast_natural38_config.py').write_text(fast)
    bench=(ROOT/'sim/tb_natural38_shared.sv').read_text().replace('[1279:0]','[1343:0]').replace('[639:0]','[671:0]').replace('n<40','n<42').replace("{2'd0,gate}","{4'd0,gate}").replace("{2'd0,enable}","{4'd0,enable}").replace('[7:0]busy','[6:0]busy').replace('n<8','n<7').replace('five-slot','six-slot')
    (OUT/'sim/tb_natural38_shared.sv').write_text(bench)
    for name in ['check_natural35_v24.py','build_natural35_v24.py','check_natural35_v24_repro.py']:
        (OUT/'tools'/name.replace('v24','v25')).write_text((ROOT/'tools'/name).read_text().replace('v24','v25'))
    runner='''"""Run proofs in order, then a fresh isolated full build only after all pass."""
from pathlib import Path
import sys,subprocess,json,hashlib
import check_natural35 as engine,fast_natural38_config as cfg,check_natural35_v25 as checks
import check_natural35_v25_repro as repro
ROOT=Path(__file__).resolve().parents[1]
BIN=Path("C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin")
engine.BIN=BIN;cfg.BIN=BIN;engine.OUT=ROOT/'sim_out/natural35-v25'
if __name__=='__main__':
    cfg.main()
    checks.shared()
    engine.SIM_MODELS={'natural38_config_rom.v':cfg.verified_model()}
    sys.argv=[sys.argv[0],'--whole'];engine.main()
    sys.argv=[sys.argv[0]];engine.main()
    repro.main()
    subprocess.run(['node','test/natural35-v23.test.cjs'],cwd=ROOT,check=True)
    print('ALL V25 DIGITAL CHECKS PASSED; starting isolated physical build',flush=True)
    subprocess.run([sys.executable,'-X','utf8','tools/build_natural35_v25.py'],cwd=ROOT,check=True)
'''
    (OUT/'tools/run_natural35_v25.py').write_text(runner)
    subprocess.run([sys.executable,'-X','utf8','tools/gen_natural35_v25.py'],cwd=OUT,check=True)
    (OUT/'prepared.json').write_text(json.dumps(dict(baseline=baseline,probe_sha256=sha(probe/'result.json'),generator_sha256=sha(OUT/'tools/gen_natural35_v25.py'),preparation_sha256=sha(Path(__file__))),indent=2))
    print(OUT)
if __name__=='__main__':main()
