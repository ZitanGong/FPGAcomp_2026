"""Build tiled-background fallback without changing the frozen main project."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
PROBE = ROOT/'sim_out/touch-patches-v15/grid-tiles-probe'
OUT = ROOT/'sim_out/v15tiles_full'


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--fold',action='store_true',help='Also use the exhaustively verified folded wavetable')
    parser.add_argument('--lean',action='store_true',help='Exclude the unused preserved legacy mapper in TOUCH_PATCH builds')
    args=parser.parse_args()
    global OUT
    if args.fold:OUT=ROOT/'sim_out/v15fold_full'
    if args.lean:OUT=ROOT/'sim_out/v15lean_full'
    check = json.loads((PROBE/'check.json').read_text())
    assert check['passed']
    assert hashlib.sha256((PROBE/'touch_xy_view.v').read_bytes()).hexdigest() == check['source_sha256']
    OUT.mkdir(exist_ok=False)
    for name in ['src', 'rom', 'constraints']:
        shutil.copytree(ROOT/name, OUT/name)
    for name in ['build.tcl', 'build_touch_patches_v15.tcl', 'build_touch_patches_v15_syn.tcl']:
        shutil.copy2(ROOT/name, OUT/name)
    (OUT/'tools').mkdir()
    for name in ['build_touch_patch_pnr.py', 'freeze_touch_patch_build.py']:
        shutil.copy2(ROOT/'tools'/name, OUT/'tools'/name)
    text = (PROBE/'touch_xy_view.v').read_text()
    for source, target in [('tile_map.hex','touch_grid10_map.hex'), ('tile_pixels.hex','touch_grid10_pixels.hex')]:
        shutil.copy2(PROBE/source, OUT/'rom'/target)
        text = text.replace('sim_out/touch-patches-v15/grid-tiles-probe/'+source, 'rom/'+target)
    (OUT/'src/hdmi/touch_xy_view.v').write_text(text)
    if args.fold:
        fold=ROOT/'sim_out/touch-patches-v15/sine-fold-probe'
        proof=json.loads((fold/'check.json').read_text())
        assert proof['passed']
        assert hashlib.sha256((fold/'sine_rom.v').read_bytes()).hexdigest()==proof['source_sha256']
        assert hashlib.sha256((ROOT/'rom/timbres4.hex').read_bytes()).hexdigest()==proof['original_rom_sha256']
        assert hashlib.sha256((fold/'timbres4_half.hex').read_bytes()).hexdigest()==proof['folded_rom_sha256']
        shutil.copy2(fold/'timbres4_half.hex',OUT/'rom/timbres4_half.hex')
        text=(fold/'sine_rom.v').read_text().replace('sim_out/touch-patches-v15/sine-fold-probe/timbres4_half.hex','rom/timbres4_half.hex')
        (OUT/'src/synth/sine_rom.v').write_text(text)
    if args.lean:
        path=OUT/'src/top.v';text=path.read_text(encoding='utf-8')
        first=text.index('    touch_piano #(')
        last=text.index('    localparam DISPLAY_TOUCHES',first)
        instance=text[first:last]
        assert instance.count('u_touch_piano(')==1
        text=text[:first]+'''    // v15 does not consume the legacy mapper. Its preserved debug nets
    // otherwise keep the entire unused four-touch solver in the netlist.
    generate if(!TOUCH_PATCH)begin: legacy_touch
'''+instance+'''    end else begin: no_legacy_touch
        assign touch_gate=21'd0;
        assign touch_vel=168'd0;
        assign touch_points=84'd0;
        assign touch_target=128'd0;
        assign touch_notes=21'd0;
        assign touch_raw_points=84'd0;
        assign touch_update=1'b0;
    end endgenerate
'''+text[last:]
        path.write_text(text,encoding='utf-8')
    print('Isolated full tiled candidate:', OUT, flush=True)
    subprocess.run(['python', 'tools/freeze_touch_patch_build.py'], cwd=OUT, check=True)
    with (OUT/'synthesis.log').open('w') as log:
        subprocess.run(['C:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe',
                        str(OUT/'build_touch_patches_v15_syn.tcl')],
                       cwd=OUT, stdout=log, stderr=subprocess.STDOUT, check=True)
    print('Full synthesis completed', flush=True)
    subprocess.run(['python', 'tools/build_touch_patch_pnr.py', '--place', '0', '--route', '0'],
                   cwd=OUT, check=True)


if __name__ == '__main__':
    main()
