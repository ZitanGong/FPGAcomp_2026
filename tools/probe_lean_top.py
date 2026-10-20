"""Check the conditional legacy-mapper exclusion in legacy and v15 top builds."""
import hashlib
import json
from pathlib import Path
import subprocess

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/touch-patches-v15/lean-top-check'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
PRIM=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    top=ROOT/'sim_out/v15lean_full/src/top.v'
    excluded={ROOT/'src/top.v',ROOT/'src/synth/sine_rom.v',ROOT/'src/hdmi/touch_xy_view.v'}
    sources=[p for p in (ROOT/'src').rglob('*.v') if p not in excluded]
    sources += [top,ROOT/'sim_out/touch-patches-v15/sine-fold-probe/sine_rom.v',
                ROOT/'sim_out/touch-patches-v15/grid-tiles-probe/touch_xy_view.v']
    results={}
    names=['tb_touch_mapper_math','tb_touch_piano_health','tb_touch_capture',
           'tb_touch_audio_handoff','tb_web_audio_top','tb_web_audio_top_v15']
    for name in names:
        original_name='tb_web_audio_top' if name.endswith('_v15') else name
        bench=ROOT/f'sim/{original_name}.sv'
        if name.endswith('_v15'):
            text=bench.read_text(encoding='utf-8').replace('top dut(','top #(.TOUCH_PATCH(1)) dut(')
            assert '.TOUCH_PATCH(1)' in text
            bench=OUT/f'{name}.sv';bench.write_text(text,encoding='utf-8')
        image=OUT/f'{name}.vvp'
        for phase,command in [('compile',[ICARUS/'iverilog.exe','-g2012','-s',original_name,'-o',image,
                                          *sources,PRIM,ROOT/'sim/mpr_model.sv',bench]),
                              ('replay',[ICARUS/'vvp.exe',image])]:
            with (OUT/f'{name}-{phase}.log').open('w',encoding='utf-8') as log:
                subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        log=(OUT/f'{name}-replay.log').read_text(encoding='utf-8')
        assert 'PASS ' in log and 'FATAL' not in log,name
        results[name]=next(s for s in log.splitlines() if s.startswith('PASS '))
        print(name+': '+results[name],flush=True)
    (OUT/'check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,
        source_sha256={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in sources},
        tests=results),indent=2)+'\n',encoding='utf-8')


if __name__=='__main__':main()
