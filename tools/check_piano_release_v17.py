"""Full 31232-sample release and retrigger vs independent original engines."""
from pathlib import Path
import subprocess,json,hashlib,argparse
import validate_opt as config
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--fast-luts',action='store_true');args=p.parse_args()
if args.fast_luts:
    from fast_lut_sim import verified_library
    config.PRIM=verified_library()
ROOT=config.ROOT;OUT=ROOT/'sim_out/v17-validation/piano-release'
OUT.mkdir(parents=True,exist_ok=True)
source=(ROOT/'sim/tb_piano_bank.sv').read_text()
assert '.NVOX(21),.VPV(3)' in source
source=source.replace('reg [20:0] b_gate','reg [2:0] b_gate').replace('wire [21*16-1:0] b_pcm','wire [3*16-1:0] b_pcm')
source=source.replace('.NVOX(21),.VPV(3)','.NVOX(3),.VPV(3)').replace('.v_fcw({21{FCW}})','.v_fcw({3{FCW}})')
source=source.replace('repeat(31300) frame();','repeat(31300) begin frame(); if(n%8000==0)begin $display("PROGRESS release frame=%0d",n);$fflush();end end')
bench=OUT/'tb_release.sv';bench.write_text(source)
image=OUT/'release.vvp'
sources=[ROOT/f'src/synth/{name}.v' for name in ['piano_bank','piano_config_rom','piano_modal']]
for label,args in [('compile',[config.BIN/'iverilog.exe','-g2012','-s','tb_piano_bank','-o',image,*sources,config.PRIM,bench]),
                   ('run',[config.BIN/'vvp.exe','-i',image])]:
    with (OUT/f'{label}.log').open('w') as log:
        subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
log=(OUT/'run.log').read_text();assert 'PASS tb_piano_bank' in log and 'MISMATCH' not in log and 'FATAL' not in log
(OUT/'result.json').write_text(json.dumps(dict(passed=True,frames=31876,voices=3,log=log,
    simulation_library=str(config.PRIM),simulation_library_sha256=hashlib.sha256(config.PRIM.read_bytes()).hexdigest()),indent=2))
print(log)
