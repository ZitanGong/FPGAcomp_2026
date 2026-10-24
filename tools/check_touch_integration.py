"""Reproducible integration regressions; keeps v10 validation logs intact."""
import argparse,json,subprocess
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch_integration_v11'
REPORT=ROOT/'docs/validation/touch-integration-v11'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
GOWIN=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE')

def run(name, extra=()):
    RAW.mkdir(parents=True,exist_ok=True);REPORT.mkdir(parents=True,exist_ok=True)
    image=RAW/f'{name}.vvp'
    sources=list((ROOT/'src').rglob('*.v'))
    params=['-Ptb_touch_fast_scan.CLK_HZ=8000000','-Ptb_touch_fast_scan.BUS_HZ=200000'] if name=='tb_touch_fast_scan' else []
    with (REPORT/f'{name}_compile.log').open('w',encoding='utf-8') as log:
        subprocess.run([str(ICARUS/'iverilog.exe'),'-g2012','-s',name,'-I',str(RAW),*params,'-o',str(image),
                        *map(str,sources),*map(str,extra),str(ROOT/f'sim/{name}.sv')],
                       cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    with (REPORT/f'{name}.log').open('w',encoding='utf-8') as log:
        subprocess.run([str(ICARUS/'vvp.exe'),'-i',str(image)],cwd=ROOT,
                       stdout=log,stderr=subprocess.STDOUT,check=True)
    lines=(REPORT/f'{name}.log').read_text().strip().splitlines()
    print(name+': '+next((s for s in reversed(lines) if s.startswith('PASS')),lines[-1]),flush=True)
    (REPORT/f'{name}_result.json').write_text(json.dumps(dict(test=name,passed=True,parameters=params),indent=2)+'\n')

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--icarus',type=Path,default=ICARUS)
    parser.add_argument('--gowin',type=Path,default=GOWIN)
    args=parser.parse_args();ICARUS=args.icarus;GOWIN=args.gowin
    baseline=subprocess.check_output(['git','-c',f'safe.directory={ROOT.as_posix()}',
        'show','644ed95:src/touch/touch_piano.v'],cwd=ROOT).decode('utf-8').replace('\r\n','\n')
    if (ROOT/'src/touch/touch_piano.v').read_text(encoding='utf-8')!=baseline:
        raise SystemExit('Historical v11 mapping differs from current RTL. Use tools/check_touch_neighbours.py for v12; v11 logs have not been changed.')
    from gen_touch_diagnosis import generate
    generate()
    run('tb_gain_fold_synth',[ROOT/'sim/reference/voice_v9.v',ROOT/'sim/reference/synth21_v9.v'])
    prim=GOWIN/'simlib/gw5a/prim_sim.v'
    run('tb_web_audio_top',[prim])
    run('tb_touch_audio_handoff',[prim])
    run('tb_touch_mapping_diagnosis')
    run('tb_touch_piano_health')
    run('tb_touch_xy_view')
    run('tb_synth_velocity_compat',[ROOT/'sim/reference/voice_v9.v',ROOT/'sim/reference/synth21_v9.v'])
    run('tb_touch_cdc')
    run('tb_tmds_reset',[prim])
    run('tb_touch_fast_scan',[ROOT/'sim/mpr_model.sv'])
    run('tb_touch_hdmi',[prim])
