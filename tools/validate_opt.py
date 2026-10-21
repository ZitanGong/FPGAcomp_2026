"""Validate candidate against the untouched local v16 snapshot (no Git needed)."""
import hashlib
import json
from pathlib import Path
import subprocess
import re
import argparse
import os
import shutil
import zipfile

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT.parent/'FPGAcomp_2026-1020/FPGAcomp_2026-10.19-'
OUT = ROOT/'sim_out/v17-validation'
BIN = Path(os.environ.get('IVERILOG_BIN',str(ROOT.parent/'tmp/iverilog12/app/bin')))
if not (BIN/'iverilog.exe').exists() and shutil.which('iverilog'):
    BIN=Path(shutil.which('iverilog')).parent
PRIM = Path(os.environ.get('GOWIN_PRIM','D:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v'))

def baseline():
    """Prefer the original snapshot; otherwise use its checked-in archive."""
    global BASE
    if BASE.is_dir():return
    archive=ROOT/'docs/validation/touch-performance-v16/build-inputs.zip'
    expected='d0867e18fc8eda585f168e25c1bbda39da0dfca555268dd72ca8434134b1d4f5'
    if not archive.exists() or hashlib.sha256(archive.read_bytes()).hexdigest()!=expected:
        raise SystemExit('Missing or changed v16 golden build-inputs.zip.')
    BASE=ROOT/'sim_out/v17-golden-v16'
    with zipfile.ZipFile(archive) as z:
        for name in z.namelist():
            rel=Path(name)
            if rel.is_absolute() or '..' in rel.parts:raise ValueError('Unsafe archive path')
            if not name.startswith(('src/','rom/')) or name.endswith('/'):continue
            dest=BASE/rel;dest.parent.mkdir(parents=True,exist_ok=True)
            dest.write_bytes(z.read(name))

def same_text(a,b):
    # Git may normalize CRLF. Values and HDL characters must still match.
    return a.read_bytes().replace(b'\r\n',b'\n')==b.read_bytes().replace(b'\r\n',b'\n')

def run(name, bench, extra=()):
    image = OUT/(name+'.vvp')
    for stage, cmd in [('compile', [BIN/'iverilog.exe','-g2012','-s',name,'-o',image,
            *sorted((ROOT/'src').rglob('*.v')),PRIM,*extra,bench]),
            ('run',[BIN/'vvp.exe','-i',image])]:
        with (OUT/f'{name}-{stage}.log').open('w') as log:
            subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    result=(OUT/f'{name}-run.log').read_text()
    assert 'PASS' in result and 'FATAL' not in result,result
    print(result,flush=True)

def main():
    global OUT,PRIM
    p=argparse.ArgumentParser();p.add_argument('--group',choices=['audio','held','video','heatmap','latency','manifest'],required=True)
    p.add_argument('--label',default='')
    p.add_argument('--fast-luts',action='store_true',help='Use previously verified test-only LUT models; never affects synthesis.')
    args=p.parse_args()
    if args.fast_luts:
        from fast_lut_sim import verified_library
        PRIM=verified_library()
    if args.group in ['audio','held','heatmap','manifest']:baseline()
    if args.label:
        assert re.fullmatch(r'[a-z0-9-]+',args.label)
        OUT=OUT/args.label
    OUT.mkdir(parents=True,exist_ok=True)
    if args.group in ['audio','held']:
        extra=[]
        for name in ['synth21','voice','sine_rom','piano_bank']:
            source=(BASE/f'src/synth/{name}.v').read_text(encoding='utf-8')
            for old in ['synth21','voice','sine_rom','piano_bank']:
                source=re.sub(r'\b'+old+r'\b','reference_'+old,source)
            path=OUT/f'reference_{name}.v';path.write_text(source,encoding='utf-8');extra.append(path)
        # Shared arithmetic and tables must remain exactly identical to baseline.
        for path in (BASE/'src/synth').glob('*.v'):
            if path.name!='piano_bank.v':
                assert same_text(path,ROOT/'src/synth'/path.name),path
        for path in (BASE/'rom').glob('*.hex'):
            assert same_text(path,ROOT/'rom'/path.name),path
        source=(ROOT/('sim/tb_touch_performance_audio.sv' if args.group=='audio' else 'sim/tb_touch_performance_held.sv')).read_text(encoding='utf-8')
        source=source.replace('command(8\'h01,1,style);', 'command(8\'h01,1,style); $display("PROGRESS style=%0d samples=%0d time=%0t",style,checks,$time);$fflush();')
        # Icarus 12 Windows rejects the existing 256-bit typed filename
        # parameter. Seed the identical score fixtures explicitly in the bench;
        # production RTL and synthesized ROM data are not changed.
        source=source.replace('force dut.patch_notes=logical_notes;',
            '$readmemh("rom/song_little_star.hex",dut.u_song0.mem);\n'
            '$readmemh("rom/song_normal_no_more.hex",dut.u_song1.mem);\n'
            'force dut.patch_notes=logical_notes;')
        bench=OUT/'tb_audio_progress.sv';bench.write_text(source,encoding='utf-8')
        run('tb_touch_performance_audio' if args.group=='audio' else 'tb_touch_style_held',bench,extra)
    elif args.group=='heatmap':
        source=(BASE/'src/hdmi/touch_heatmap.v').read_text(encoding='utf-8').replace('module touch_heatmap(', 'module reference_heatmap(')
        ref=OUT/'reference_heatmap.v';ref.write_text(source,encoding='utf-8')
        run('tb_opt_heatmap',ROOT/'sim/tb_opt_heatmap.sv',[ref])
    elif args.group=='video':
        for name in ['tb_touch_xy_view','tb_touch_patch_video']:
            run(name,ROOT/f'sim/{name}.sv')
    elif args.group=='latency':
        import check_touch_performance_v16 as config
        config.PRIM=PRIM;config.ICARUS=BIN;config.RAW=OUT
        import check_touch_latency_v16 as latency
        import sys
        sys.argv=[sys.argv[0],'--group','audio'];latency.main()
    else:
        records={}
        for folder in ['src','rom','constraints']:
            for path in sorted((ROOT/folder).rglob('*')):
                if path.is_file():records[path.relative_to(ROOT).as_posix()]=hashlib.sha256(path.read_bytes()).hexdigest()
        (OUT/'inputs.json').write_text(json.dumps(records,indent=2))
        changed=[key for key,value in records.items() if (BASE/key).exists() and hashlib.sha256((BASE/key).read_bytes()).hexdigest()!=value]
        print('Changed existing inputs:',changed)

if __name__=='__main__':main()
