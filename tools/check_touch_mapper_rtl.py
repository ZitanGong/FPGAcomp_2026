"""Regression of mapper math, touch health, capture and audio handoff.

Writes new evidence only; preserves historical v12/v13 validation files.
"""
import hashlib
import json
from pathlib import Path
import subprocess

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch_dataset_20261019'
OUT=ROOT/'docs/validation/touch-mapper-20261019'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
PRIM=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')


def run(cmd,name):
    with (OUT/f'{name}.log').open('w',encoding='utf-8') as f:
        subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=f,stderr=subprocess.STDOUT,check=True)
    return (OUT/f'{name}.log').read_text(encoding='utf-8')


def main():
    OUT.mkdir(parents=True,exist_ok=True);RAW.mkdir(parents=True,exist_ok=True)
    sources=list((ROOT/'src').rglob('*.v'));passed={}
    for name in ['tb_touch_mapper_math','tb_touch_piano_health','tb_touch_capture',
                 'tb_touch_audio_handoff','tb_web_audio_top']:
        image=RAW/f'{name}.vvp'
        run([ICARUS/'iverilog.exe','-g2012','-s',name,'-o',image,*sources,
             PRIM,ROOT/'sim/mpr_model.sv',ROOT/f'sim/{name}.sv'],name+'_compile')
        log=run([ICARUS/'vvp.exe',image],name)
        assert 'PASS ' in log and 'FATAL' not in log,name
        passed[name]=next(line for line in log.splitlines() if line.startswith('PASS '))
        print(passed[name],flush=True)
    (OUT/'rtl-check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,
        tests=passed,source_sha256=hashlib.sha256((ROOT/'src/touch/touch_piano.v').read_bytes()).hexdigest()),indent=2)+'\n',encoding='utf-8')


if __name__=='__main__':main()
