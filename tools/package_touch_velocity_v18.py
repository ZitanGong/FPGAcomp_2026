"""Publish a verified local v18 candidate; no programming or Git operations."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import zipfile
from build_touch_performance_pnr import timing

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT/'sim_out/touch-velocity-v18'
OUT = ROOT/'docs/validation/touch-velocity-v18-flat-20261021'
BASE = 'synth21_touch_performance_v17'
RELEASE = ROOT/'impl/pnr/synth21_touch_velocity_v18_20261021.fs'


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def pin_rows(text):
    return {m[1]: [part.strip() for part in m[2].split('|')]
            for line in text.splitlines()
            if (m := re.match(r'^\s*([\w\[\]]+)\s*\|(.*)$', line)) and 'LVCMOS' in line}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--candidate', type=Path, required=True)
    args = p.parse_args()
    directory = args.candidate.resolve()
    assert directory.is_relative_to((ROOT/'sim_out/v17-physical').resolve())
    record = read(directory/'pnr-result.json')
    assert record['returncode'] == 0 and record['fresh_bitstream']
    assert record['timing']['ordinary_data_timing_pass'] and record['timing_driven']
    assert sha(directory/'physical.tcl') == record['script_sha256']
    proof = read(ROOT/'sim_out/v17-synthesis-proof.json')
    assert record['netlist_sha256'] == proof['netlist_sha256'] == sha(ROOT/f'impl/gwsynthesis/{BASE}.vg')
    assert record['source_sha256'] == proof['source_sha256']
    for rel, expected in record['source_sha256'].items():
        assert sha(ROOT/rel) == expected, rel
    for group in ['unit', 'replay', 'audio', 'compat']:
        result = read(RAW/f'{group}-check.json')
        assert result['passed']
        assert all(sha(ROOT/rel) == value for rel, value in result['source_sha256'].items()), group
    gate = read(RAW/'gate-check.json')
    assert gate['passed'] and gate['actual_full_netlist_sha256'] == proof['netlist_sha256']
    assert gate['cases'] == 90 and gate['velocity_bits'] == 168
    gain = read(RAW/'gain-probe/result.json')
    assert gain['passed'] and gain['source_sha256'] == sha(ROOT/'src/synth/strike_gain.v')
    task_start = read(RAW/'baseline-hashes.json')
    changes = [rel for rel, expected in task_start.items() if sha(ROOT/rel) != expected]
    assert set(changes) == {'src/top.v', 'src/touch/touch_patch_tracks.v', 'src/touch/touch_patch_frontend.v'}, changes
    protected = {
        'synth21_touch_performance_v17_localpins_20261021.fs': '9d0d159ba6340ecc95915d79406abf441eca2953cc680fbe71e52cf65c32a528',
        'synth21_touch_performance_v16_pins_20261021.fs': 'bf05a17a99e310f6a186d5edab8d8145db8d2474fb08604760d9992ac33504bc',
        'synth21_touch_performance_v17_localpins_hdmirst_20261021.fs': '8e6e0b05ba2813e753924b29b3c67519b82ad7ddb3d1b2f9892571dba38573f2',
    }
    for name, expected in protected.items():
        assert sha(ROOT/'impl/pnr'/name) == expected, name
    tr = directory/f'impl/pnr/{BASE}.tr'
    text = tr.read_text(encoding='utf-8-sig')
    actual = timing(tr)
    assert actual['ordinary_data_timing_pass'] and actual == record['timing']
    summary = text.split('2.4 Total Negative Slack Summary')[-1].split('3. Timing Details')[0]
    tns = re.findall(r'^\s*(\S+)\s+(setup|hold)\s+(-?\d+\.\d+)\s+(\d+)\s*$', summary, re.M)
    assert len(tns) == 8 and all(not value.startswith('-') and float(value) == 0 and int(n) == 0 for _, _, value, n in tns)
    report = (directory/f'impl/pnr/{BASE}.rpt.txt').read_text(encoding='utf-8-sig')
    old_pins = pin_rows((ROOT/'docs/validation/v17-localpins-20261021/pinout.txt').read_text(encoding='utf-8-sig'))
    pins = pin_rows(report)
    assert len(pins) == 34 and pins == old_pins, 'Pinout changed'
    resources = {name: int(re.search(r'^\s*'+name+r'\s*\|\s*(\d+)/', report, re.M)[1])
                 for name in ['Logic', 'Register', 'CLS', 'BSRAM', 'DSP']}
    source = directory/f'impl/pnr/{BASE}.fs'
    digest = sha(source)
    assert digest == record['bitstream_sha256'] and 1000000 < source.stat().st_size < 50000000
    if RELEASE.exists():
        assert sha(RELEASE) == digest, 'Refusing to overwrite another release'
    else:
        shutil.copy2(source, RELEASE)
    OUT.mkdir(parents=True, exist_ok=True)
    for src, name in [(tr, 'timing.tr'), (directory/f'impl/pnr/{BASE}.rpt.txt', 'pnr.rpt.txt'),
                      (directory/'pnr-result.json', 'pnr-result.json'), (directory/'pnr-inputs.json', 'pnr-inputs.json'),
                      (directory/'physical.tcl', 'physical.tcl'), (directory/'gowin-pnr.log', 'gowin-pnr.log')]:
        shutil.copy2(src, OUT/name)
    with zipfile.ZipFile(OUT/'build-inputs.zip', 'w', zipfile.ZIP_DEFLATED) as z:
        for rel in proof['source_sha256']:
            z.writestr(rel, (ROOT/rel).read_bytes())
    (OUT/'synthesis-proof.json').write_text(json.dumps(proof, indent=2)+'\n', encoding='utf-8')
    for name in ['unit-check.json', 'replay-check.json', 'raw-replay.json', 'audio-check.json', 'compat-check.json',
                 'gate-check.json', 'tracks-p0-run.log', 'tracks-p1-run.log', 'gain-run.log',
                 'dynamic-audio-run.log', 'gate-frontend-run.log', 'gate-frontend-compile.log',
                 'tb_actual_velocity_frontend.sv', 'expected-key-velocity.hex', 'tb_touch_velocity_audio.sv']:
        shutil.copy2(RAW/name, OUT/name)
    raw_log = (RAW/'raw-replay-run.log').read_text(encoding='utf-8')
    (OUT/'raw-replay-run.log').write_text('\n'.join(line for line in raw_log.splitlines() if not line.startswith('VELOCITY '))+'\n', encoding='utf-8')
    for group, name in [('audio', 'tb_touch_performance_audio'), ('held', 'tb_touch_style_held')]:
        shutil.copy2(RAW/f'unity-compat/{group}/{name}-run.log', OUT/f'unity-{group}-run.log')
    provenance = dict(record, bitstream=RELEASE.relative_to(ROOT).as_posix(), bytes=source.stat().st_size,
        hardware_tested=False, ordinary_tns_zero=True, pinout_34_verified=True, resources=resources,
        data_timing=actual, source_changes_since_task_start=changes,
        hdmi_reset_checks='Excluded by inherited DeepSeek SDC; reset safety not proven by this release',
        validation='Final-source unit/replay/audio/compat plus actual full-build frontend velocity check',
        preserved_baseline_bitstreams=protected, published_files_sha256={p.name: sha(p) for p in OUT.iterdir() if p.is_file() and p.name != 'verified-result.json'})
    (OUT/'verified-result.json').write_text(json.dumps(provenance, indent=2)+'\n', encoding='utf-8')
    print(json.dumps(dict(bitstream=str(RELEASE), sha256=digest, resources=resources, timing=actual), indent=2))


if __name__ == '__main__':
    main()
