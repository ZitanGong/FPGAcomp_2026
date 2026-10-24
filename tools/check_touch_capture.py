"""v13 capture regression; writes only its own validation directory."""
import argparse
import hashlib
import json
import subprocess
import sys
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch_capture_v13'
OUT=ROOT/'docs/validation/touch-capture-v13'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
GOWIN=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE')


def run(command,name):
    with (OUT/f'{name}.log').open('w',encoding='utf-8') as log:
        subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    lines=(OUT/f'{name}.log').read_text(encoding='utf-8').strip().splitlines()
    print(name+': '+next((line for line in reversed(lines) if line.startswith('PASS')),lines[-1] if lines else 'completed'),flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--page',action='store_true')
    args=p.parse_args();RAW.mkdir(parents=True,exist_ok=True);OUT.mkdir(parents=True,exist_ok=True)
    sources=list((ROOT/'src').rglob('*.v'))
    prim=GOWIN/'simlib/gw5a/prim_sim.v'
    for name in ['tb_touch_capture','tb_touch_capture_scan','tb_touch_audio_handoff','tb_web_audio_top']:
        image=RAW/f'{name}.vvp'
        run([ICARUS/'iverilog.exe','-g2012','-s',name,'-o',image,*sources,prim,
             ROOT/'sim/mpr_model.sv',ROOT/f'sim/{name}.sv'],name+'_compile')
        run([ICARUS/'vvp.exe','-i',image],name)
    run(['node',ROOT/'tools/check_capture_protocol.cjs'],'protocol')
    run([sys.executable,ROOT/'tools/check_capture_analysis.py'],'analysis')
    if args.page:run(['node',ROOT/'tools/check_capture_page.cjs'],'page')
    for name in ['protocol-result.json','simulation-example.json','page-result.json','capture-page.png','capture-page-mobile.png']:
        if (RAW/name).exists() and (name not in ['page-result.json','capture-page.png','capture-page-mobile.png'] or args.page):
            (OUT/name).write_bytes((RAW/name).read_bytes())
    evidence={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
              for p in sources+[ROOT/'web/capture-protocol.js',ROOT/'web/touch-capture.js']}
    (OUT/'checks.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,page_tested=args.page,
        source_sha256=evidence),indent=2)+'\n',encoding='utf-8')


if __name__=='__main__':main()
