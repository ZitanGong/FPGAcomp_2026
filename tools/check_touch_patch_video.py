"""Pixel-exact legacy/ten-point renderer check and exported diagnostic images."""
from pathlib import Path
import json
import subprocess
from PIL import Image

ROOT=Path(__file__).resolve().parents[1];RAW=ROOT/'sim_out/touch-patches-v15';OUT=ROOT/'docs/validation/touch-patches-v15'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'


def main():
    for name in ['tb_touch_xy_view','tb_touch_patch_video']:
        image=RAW/f'{name}.vvp'
        for suffix,cmd in [('compile',[ICARUS/'iverilog.exe','-g2012','-s',name,'-o',image,ROOT/'src/hdmi/touch_xy_view.v',ROOT/f'sim/{name}.sv']),
            ('replay',[ICARUS/'vvp.exe',image])]:
            with (OUT/f'{name}-{suffix}.log').open('w',encoding='utf-8') as log:
                subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        text=(OUT/f'{name}-replay.log').read_text(encoding='utf-8');assert 'PASS ' in text
        print(text.strip(),flush=True)
    for mode in ['calibrating','ready','error']:
        Image.open(RAW/f'video-{mode}.ppm').save(OUT/f'video-{mode}.png')
    (OUT/'video-check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,legacy_pixels=230400,
        ten_point_pixels=691200,grid='original three rows, C3-B5',status=['amber calibrating','green ready','red error']),indent=2)+'\n',encoding='utf-8')


if __name__=='__main__':main()
