"""Onset touch velocity checks; local outputs only, no historical evidence overwrite."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'sim_out/touch-velocity-v18'
BIN = Path(os.environ.get('IVERILOG_BIN', str(ROOT.parent / 'tmp/piano-iverilog/bin')))
PRIM = Path(os.environ.get('GOWIN_PRIM', 'C:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v'))


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(label, top, bench, sources, params=(), primitive=None):
    OUT.mkdir(parents=True, exist_ok=True)
    tmp = OUT / 'tmp'
    tmp.mkdir(exist_ok=True)
    env = dict(os.environ, TMPDIR=str(tmp), TMP=str(tmp), TEMP=str(tmp))
    image = OUT / (label + '.vvp')
    commands = [('compile', [BIN / 'iverilog.exe', '-g2012', '-s', top, *params,
                            '-o', image, *sources, *([primitive] if primitive else []), bench]),
                ('run', [BIN / 'vvp.exe', '-i', image])]
    for stage, command in commands:
        with (OUT / f'{label}-{stage}.log').open('w', encoding='utf-8') as log:
            subprocess.run(list(map(str, command)), cwd=ROOT, env=env,
                           stdout=log, stderr=subprocess.STDOUT, check=True)
    log = (OUT / f'{label}-run.log').read_text(encoding='utf-8')
    assert 'PASS ' in log and 'FATAL' not in log, log[-3000:]
    print('\n'.join(line for line in log.splitlines() if line.startswith(('PASS ', 'PROGRESS '))), flush=True)
    return log


def unit():
    for pipeline in [0, 1]:
        run(f'tracks-p{pipeline}', 'tb_touch_velocity_tracks', ROOT/'sim/tb_touch_velocity_tracks.sv',
            [ROOT/'src/touch/touch_patch_tracks.v'], [f'-Ptb_touch_velocity_tracks.PIPELINED={pipeline}'])
    run('gain', 'tb_touch_velocity_gain', ROOT/'sim/tb_touch_velocity_gain.sv', [ROOT/'src/synth/strike_gain.v'])


def replay():
    # This archive was captured BEFORE implementation; do not replace it with
    # the new RTL. It includes the user's existing HDMI work at task start.
    archive = OUT/'baseline-inputs.zip'
    baseline_hashes = OUT/'baseline-hashes.json'
    if not archive.exists():
        published = ROOT/'docs/validation/touch-velocity-v18-20261021'
        archive = published/'baseline-inputs.zip'
        baseline_hashes = published/'baseline-hashes.json'
    hashes = json.loads(baseline_hashes.read_text())
    with zipfile.ZipFile(archive) as z:
        refs = []
        for name in ['touch_patch_frontend', 'touch_patch_tracks']:
            rel = f'src/touch/{name}.v'
            data = z.read(rel)
            assert hashlib.sha256(data).hexdigest() == hashes[rel]
            source = data.decode('utf-8')
            for old in ['touch_patch_frontend', 'touch_patch_tracks']:
                source = re.sub(r'\b'+old+r'\b', 'baseline_'+old, source)
            dest = OUT/f'baseline_{name}.v'
            dest.write_text(source, encoding='utf-8')
            refs.append(dest)
    source = (ROOT/'docs/validation/v17-localpins-20261021/regressions/frontend/tb_actual_frontend.sv').read_text()
    source = source.replace('wire [20:0] notes;', 'wire [159:0] strength;wire [209:0] owners;wire [167:0] velocity;wire [20:0] notes;')
    source = source.replace('actual_frontend_wrapper dut(', 'touch_patch_frontend #(.PIPELINED_READ(1),.VELOCITY_EN(1)) dut(')
    source = source.replace('PASS actual full-netlist frontend:', 'PASS RTL raw frontend:')
    source = source.replace('.points(points),.notes(notes)', '.strength(strength),.owners(owners),.velocity(velocity),.points(points),.notes(notes)')
    source = source.replace('initial begin', '''wire [209:0] bp,bo;wire [159:0] bs;wire [20:0] bn;wire [8:0] bc;wire [2:0] be;wire bd;
baseline_touch_patch_frontend #(.PIPELINED_READ(1)) old(
 .clk(clk),.rst(rst),.raw(raw),.ready(9'h1ff),.fault(9'd0),.fresh(fresh),.oor(108'd0),
 .points(bp),.strength(bs),.owners(bo),.notes(bn),.calibrated(bc),.error(be),.done(bd));
always @(negedge clk)if(!rst &&
 {points,strength,owners,notes,calibrated,error,done,dut.tracks.cycles} !==
 {bp,bs,bo,bn,bc,be,bd,old.tracks.cycles})$fatal(1,"baseline position/gate/strength/latency mismatch");
initial begin''', 1)
    source = source.replace('        if(c%15==14)', '''        $display("VELOCITY %0d %042h %053h %053h %0270h %0216h %0d",c,velocity,points,owners,dut.detector.patches,dut.job_level,dut.count);
        if(c%15==14)''')
    bench = OUT/'tb_velocity_raw.sv'
    bench.write_text(source, encoding='utf-8')
    files = [ROOT/'src/touch'/f for f in ['touch_patch_frontend.v', 'touch_patch_tracks.v',
             'touch_patch_input.v', 'touch_patch_detector.v', 'touch_patch_cover.v']]
    log = run('raw-replay', 'tb_actual_frontend', bench, files+refs, primitive=PRIM)
    geometry = {int(ch): int(value, 16) for ch, value in re.findall(
        r"7'd(\d+):patch_xy=21'h([0-9a-fA-F]+)", (ROOT/'src/touch/touch_patch_tables.vh').read_text())}
    assert len(geometry) == 108
    records = []
    for match in re.findall(r'VELOCITY (\d+) (\w+) (\w+) (\w+) (\w+) (\w+) (\d+)', log):
        case, velocity, points, owners, patches, levels, count = match
        velocity, points, owners, patches, levels = map(lambda x: int(x, 16), [velocity, points, owners, patches, levels])
        count = int(count)
        masks = [(patches >> (i*108)) & ((1 << 108)-1) for i in range(count)]
        candidates = {}
        for j, mask in enumerate(masks):
            sx = sy = sw = peak = 0
            for ch in range(108):
                if not (mask >> ch) & 1:
                    continue
                n = sum((m >> ch) & 1 for m in masks)
                rank = sum((m >> ch) & 1 for m in masks[:j])
                q, rem = divmod(((levels >> (ch*8)) & 255)*256, n)
                q += rank < rem
                peak = max(peak, q//256)
                xy = geometry[ch]
                sx += q*((xy >> 10) & 1023)
                sy += q*(xy & 1023)
                sw += q
            assert sw
            center = (sx//sw, sy//sw)
            candidates[center] = max(candidates.get(center, 0), peak)
        expected = [0]*21
        peaks = []
        for slot in range(10):
            point = (points >> (slot*21)) & ((1 << 21)-1)
            if not (point >> 20) & 1:
                continue
            center = ((point >> 10) & 1023, point & 1023)
            peak = candidates[center]
            gain = 32 if peak <= 16 else 128 if peak >= 80 else 32+(peak-16)*3//2
            peaks.append(peak)
            for key in range(21):
                if (owners >> (key*10+slot)) & 1:
                    expected[key] = max(expected[key], gain)
        actual = [(velocity >> (key*8)) & 255 for key in range(21)]
        assert actual == expected, (case, actual, expected)
        records.append(dict(case=int(case), peaks=peaks, key_velocity=actual))
    assert len(records) == 90
    result = dict(passed=True, cases=90, exact_baseline_coordinates_owners_strength_gates_cycles=True,
                  independent_Q8_peak_and_velocity=True, records=records,
                  baseline_archive_sha256=sha(archive))
    (OUT/'raw-replay.json').write_text(json.dumps(result, indent=2)+'\n', encoding='utf-8')
    print('PASS 90 captured snapshots: unchanged full coordinates/gates/completion cycle, independent per-key velocity oracle', flush=True)


def audio():
    import validate_opt as original
    from fast_lut_sim import verified_library
    original.baseline()
    primitive = verified_library()
    refs = []
    for name in ['synth21', 'voice', 'sine_rom', 'piano_bank']:
        source = (original.BASE/f'src/synth/{name}.v').read_text(encoding='utf-8')
        for old in ['synth21', 'voice', 'sine_rom', 'piano_bank']:
            source = re.sub(r'\b'+old+r'\b', 'reference_'+old, source)
        dest = OUT/f'reference_{name}.v'
        dest.write_text(source, encoding='utf-8')
        refs.append(dest)
    # Compare the unmodified engine against separately reordered velocity bytes;
    # never use dut.key_vel as the oracle for the routing under test.
    source = (ROOT/'sim/tb_touch_performance_audio.sv').read_text()
    source = source.replace('module tb_touch_performance_audio;', 'module tb_touch_velocity_audio;')
    source = source.replace('reg [20:0] logical_notes=0;', '''reg [20:0] logical_notes=0;
reg [167:0] logical_velocity={21{8'd128}};
function [167:0] expected_order(input [167:0] values);
 integer k,e;begin expected_order=0;for(k=0;k<21;k=k+1)begin
 e=(k/7)*7+(k%7<3 ? k%7+4 : k%7-3);expected_order[e*8 +: 8]=values[k*8 +: 8];end end
endfunction
wire [167:0] expected_velocity=dut.touch_active_q ? expected_order(logical_velocity) : {21{8'd128}};''')
    source = source.replace('.key_vel({21{8\'d128}})', '.key_vel(expected_velocity)')
    source = source.replace('force dut.patch_velocity={21{8\'d128}};', 'force dut.patch_velocity=logical_velocity;')
    source = source.replace('force dut.patch_notes=logical_notes;', '''$readmemh("rom/song_little_star.hex",dut.u_song0.mem);
        $readmemh("rom/song_normal_no_more.hex",dut.u_song1.mem);
        force dut.patch_notes=logical_notes;''')
    source = source.replace('command(8\'h01,1,style);', 'command(8\'h01,1,style);$display("PROGRESS dynamic style=%0d samples=%0d",style,checks);$fflush();')
    source = source.replace('@(negedge dut.clk);logical_notes=21\'d1<<note;frames(4);', '''@(negedge dut.clk);
                logical_velocity={21{8'd128}};logical_velocity[note*8 +: 8]=32+(note%7)*16;
                logical_notes=21'd1<<note;frames(4);
                if(dut.key_vel!==expected_velocity)$fatal(1,"per-key velocity byte order mismatch");''')
    source = source.replace('frames(48);logical_notes=0;', '''// Changing contact intensity after onset must not change latched gain.
                logical_velocity={21{8'd32}};
                frames(48);logical_notes=0;''')
    source = source.replace('// Spread six-finger chord;', '''for(i=0;i<21;i=i+1)logical_velocity[i*8 +: 8]=32+(i%7)*16;
            // Spread six-finger chord;''')
    source = source.replace('PASS touch performance:', 'PASS dynamic touch velocity:')
    bench = OUT/'tb_touch_velocity_audio.sv'
    bench.write_text(source, encoding='utf-8')
    run('dynamic-audio', 'tb_touch_velocity_audio', bench, sorted((ROOT/'src').rglob('*.v'))+refs, primitive=primitive)


def compat(groups=('audio', 'held')):
    import sys
    import validate_opt as original
    saved = {key: os.environ.get(key) for key in ['TMP', 'TEMP', 'TMPDIR']}
    for key in saved:
        os.environ[key] = str(OUT/'tmp')
    try:
        for group in groups:
            # validate_opt.main replaces its PRIM with the accelerated library;
            # restore the vendor path before the next independent invocation.
            original.PRIM = PRIM
            original.BIN = BIN
            original.OUT = OUT/'unity-compat'
            sys.argv = [sys.argv[0], '--group', group, '--label', group, '--fast-luts']
            original.main()
    finally:
        for key, value in saved.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--group', choices=['unit', 'replay', 'audio', 'compat', 'held', 'all'], default='all')
    args = p.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    if args.group == 'held':
        compat(('held',))
    for name, fn in [('unit', unit), ('replay', replay), ('audio', audio), ('compat', compat)]:
        if args.group in [name, 'all']:
            fn()
    (OUT/f'{args.group}-check.json').write_text(json.dumps(dict(passed=True, group=args.group,
        hardware_tested=False, source_sha256={p.relative_to(ROOT).as_posix(): sha(p) for p in (ROOT/'src').rglob('*') if p.is_file()}), indent=2)+'\n')


if __name__ == '__main__':
    main()
