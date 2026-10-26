"""Route exactly the audited netlist in an isolated folder; never resynthesize."""
import argparse
from datetime import datetime
import json
from pathlib import Path
import re
import shutil
import subprocess
import time

from build_touch_performance_pnr import timing
from resource_audit import BASE, ROOT, inputs, physical, sha
from tool_paths import gowin


def collect(out, record, start, returncode, elapsed=None):
    # Gowin versions may name physical output after the imported netlist.
    base = out / f'impl/pnr/{BASE}'
    if not base.with_suffix('.rpt.txt').exists() and (out / 'impl/pnr/audited.rpt.txt').exists():
        base = out / 'impl/pnr/audited'
    rpt = base.with_suffix('.rpt.txt')
    tr = base.with_suffix('.tr')
    fs = base.with_suffix('.fs')
    frozen_net = out / (BASE + '.vg')
    if not frozen_net.exists():
        frozen_net = out / 'audited.vg'
    record.update(returncode=returncode, elapsed_seconds=elapsed if elapsed is not None else round(time.time() - start, 3),
                  collected_at=datetime.now().isoformat(),
                  source_unchanged=inputs(ROOT) == record['inputs'],
                  netlist_unchanged=frozen_net.exists() and sha(frozen_net) == record['netlist_sha256'],
                  script_unchanged=sha(out / 'physical.tcl') == record['script_sha256'],
                  fresh_reports=all(p.exists() and p.stat().st_mtime >= start for p in (rpt, tr)),
                  fresh_bitstream=fs.exists() and fs.stat().st_mtime >= start)
    if rpt.exists():
        record['physical'] = physical(rpt)
    if tr.exists():
        record['timing'] = timing(tr)
        record['timing_path'] = str(tr)
        record['timing_sha256'] = sha(tr)
    if record['fresh_bitstream']:
        record['bitstream_sha256'] = sha(fs)
        record['bitstream_path'] = str(fs)
    record['qualified'] = bool(returncode == 0 and record['source_unchanged'] and
                               record['netlist_unchanged'] and record['script_unchanged'] and record['fresh_reports'] and
                               record['fresh_bitstream'] and record.get('timing', {}).get('ordinary_data_timing_pass'))
    (out / 'result.json').write_text(json.dumps(record, indent=2) + '\n', encoding='utf-8')
    print(json.dumps({k: v for k, v in record.items() if k != 'inputs'}, indent=2))


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--audit', type=Path, default=ROOT / 'sim_out/resource-audit/optimized-final/resources.json')
    ap.add_argument('--out', type=Path)
    ap.add_argument('--gowin', type=Path)
    ap.add_argument('--report-only', action='store_true', help='Re-read completed trial reports without launching tools')
    args = ap.parse_args()
    if args.report_only:
        if not args.out:
            ap.error('--report-only requires --out')
        out = args.out.resolve()
        record = json.loads((out / 'inputs.json').read_text(encoding='utf-8'))
        previous = json.loads((out / 'result.json').read_text(encoding='utf-8'))
        start = datetime.fromisoformat(record['started_at']).timestamp()
        collect(out, record, start, previous['returncode'], previous['elapsed_seconds'])
        return
    proof = json.loads(args.audit.read_text(encoding='utf-8'))
    assert proof['synth_run'] and proof['returncode'] == 0 and proof['fresh_netlist'] and proof['source_unchanged']
    assert proof['inputs'] == inputs(ROOT), 'Synthesis inputs changed'
    options = dict(place_option=4, route_option=0, route_maxfan=25, replicate_resources=0)
    build_tcl = (ROOT / 'build_natural35.tcl').read_text(encoding='utf-8')
    for key, value in options.items():
        actual = re.findall(r'^set_option\s+-' + key + r'\s+(\d+)\s*$', build_tcl, re.M)
        assert actual == [str(value)], f'Physical options differ from build TCL: {key}'
    net = ROOT / f'impl/gwsynthesis/{BASE}.vg'
    assert proof['netlist_sha256'] == sha(net), 'Synthesis netlist changed'
    stamp = datetime.now().strftime('%Y%m%d-%H%M%S')
    out = (args.out or ROOT / f'sim_out/resource-audit/physical-{stamp}').resolve()
    out.mkdir(parents=True, exist_ok=False)
    frozen_net = out / (BASE + '.vg')
    shutil.copy2(net, frozen_net)
    assert sha(frozen_net) == proof['netlist_sha256']
    files = [frozen_net] + [ROOT / 'constraints' / name for name in
                           ('neo31005.cst', 'audio.sdc', 'natural35_hdmi_capture.sdc')]
    assert all('{' not in str(p) and '}' not in str(p) for p in files)
    tcl = 'set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0\n'
    tcl += ''.join('add_file {' + p.as_posix() + '}\n' for p in files)
    tcl += f'''set_option -top_module top_natural35_board
set_option -output_base_name {BASE}
set_option -verilog_std v2001
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -gen_text_timing_rpt 1
set_option -place_option 4
set_option -route_option 0
set_option -route_maxfan 25
set_option -replicate_resources 0
run pnr
'''
    script = out / 'physical.tcl'
    script.write_text(tcl, encoding='ascii')
    exe = gowin(args.gowin)
    record = dict(audit_sha256=sha(args.audit), inputs=proof['inputs'],
                  netlist_sha256=sha(frozen_net), script_sha256=sha(script),
                  tool=str(exe), pnr_options=options, hardware_tested=False, started_at=datetime.now().isoformat())
    (out / 'inputs.json').write_text(json.dumps(record, indent=2) + '\n', encoding='utf-8')
    print(str(out), flush=True)
    start = time.time()
    with (out / 'pnr.log').open('w', encoding='utf-8') as log:
        result = subprocess.run([str(exe), str(script)], cwd=out, stdout=log, stderr=subprocess.STDOUT)
    collect(out, record, start, result.returncode)
    if result.returncode:
        raise SystemExit(result.returncode)


if __name__ == '__main__':
    main()
