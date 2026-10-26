"""Compare Gowin hierarchy reports; optionally run fresh synthesis (no bitstream)."""
import argparse
from datetime import datetime
import hashlib
import json
from pathlib import Path
import re
import subprocess
import time
import xml.etree.ElementTree as ET

from tool_paths import gowin

ROOT = Path(__file__).resolve().parents[1]
BASE = 'synth_natural35_v40'
FIELDS = ('Register', 'Lut', 'Alu', 'Bsram', 'MULT12X12', 'MULT27X36', 'MULTALU27X18')


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def inputs(root):
    files = [root / 'build_natural35.tcl']
    files += [p for folder in ('src', 'rom', 'constraints')
              for p in (root / folder).rglob('*') if p.is_file()]
    return {p.relative_to(root).as_posix(): sha(p) for p in sorted(files)}


def hierarchy(root):
    path = root / f'impl/gwsynthesis/{BASE}_syn_rsc.xml'
    tree = ET.parse(path).getroot()
    rows = []

    def walk(node, parent=''):
        name = parent + '/' + node.get('name') if parent else node.get('name')
        own = {k: int(node.get(k, '0')) for k in FIELDS}
        total = {k: int(re.match(r'\d+', node.get('T_' + k, '0')).group()) for k in FIELDS}
        own['Logic'] = own['Lut'] + own['Alu']
        total['Logic'] = total['Lut'] + total['Alu']
        rows.append(dict(path=name, own=own, total=total))
        for child in node:
            walk(child, name)

    walk(tree)
    return dict(xml_sha256=sha(path), totals=rows[0]['total'], modules=rows)


def physical(path):
    text = path.read_text(encoding='utf-8', errors='replace')
    result = {}
    for key in ('Logic', 'Register', 'CLS', 'BSRAM', 'DSP', 'LW'):
        match = re.search(r'^\s*' + key + r'\s*\|\s*(\d+)/(\d+)', text, re.M)
        if match:
            used, cap = map(int, match.groups())
            result[key] = dict(used=used, capacity=cap, percent=round(100 * used / cap, 2))
    if not result:
        raise ValueError(f'No physical resource table: {path}')
    return dict(path=str(path), sha256=sha(path), resources=result)


def markdown(data):
    lines = ['# Resource comparison', '',
             'Synthesis hierarchy counts are compared with the same Gowin mapping stage. '
             'Bsram is the synthesis primitive count, not physical 18Kb block usage. '
             'CLS, routed timing and physical RAM/DSP utilization require PnR.', '',
             '| Synthesis resource | Baseline | Candidate | Change |',
             '| --- | ---: | ---: | ---: |']
    cur = data['current']['totals']
    old = data.get('baseline', {}).get('totals', {})
    for key, value in cur.items():
        before = old.get(key)
        delta = f'{value - before:+d}' if before is not None else '—'
        lines.append(f'| {key} | {before if before is not None else "—"} | {value} | {delta} |')
    lines += ['', 'Largest local logic users (children excluded):', '',
              '| Module | Logic | FF |', '| --- | ---: | ---: |']
    rows = sorted(data['current']['modules'], key=lambda row: row['own']['Logic'], reverse=True)
    for row in rows[:20]:
        lines.append(f'| {row["path"]} | {row["own"]["Logic"]} | {row["own"]["Register"]} |')
    if 'module_changes' in data:
        lines += ['', 'Changes by module (local counts):', '',
                  '| Module | Logic change | FF change |', '| --- | ---: | ---: |']
        for row in data['module_changes'][:20]:
            lines.append(f'| {row["path"]} | {row["Logic"]:+d} | {row["Register"]:+d} |')
    for name in ('baseline_physical', 'current_physical'):
        if name in data:
            lines += ['', f'{name}: `{data[name]["path"]}`', '',
                      '| Physical resource | Used | Capacity | % |', '| --- | ---: | ---: | ---: |']
            for key, value in data[name]['resources'].items():
                lines.append(f'| {key} | {value["used"]} | {value["capacity"]} | {value["percent"]} |')
    lines += ['', 'No hardware verification is implied by this report.', '']
    return '\n'.join(lines)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--root', type=Path, default=ROOT)
    ap.add_argument('--baseline', type=Path)
    ap.add_argument('--synth', action='store_true')
    ap.add_argument('--gowin', type=Path)
    ap.add_argument('--baseline-pnr', type=Path)
    ap.add_argument('--current-pnr', type=Path)
    ap.add_argument('--out', type=Path)
    args = ap.parse_args()
    root = args.root.resolve()
    stamp = datetime.now().strftime('%Y%m%d-%H%M%S')
    out = (args.out or root / 'sim_out/resource-audit' / stamp).resolve()
    out.mkdir(parents=True, exist_ok=True)
    frozen = inputs(root)
    data = dict(root=str(root), inputs=frozen, hardware_tested=False,
                synth_run=False, source_provenance_verified=False, created_at=datetime.now().isoformat())
    if args.synth:
        exe = gowin(args.gowin)
        script = out / 'synth.tcl'
        script.write_text('set touch_patch_syn_only 1\nsource build_natural35.tcl\n', encoding='utf-8')
        start = time.time()
        with (out / 'synth.log').open('w', encoding='utf-8') as log:
            run = subprocess.run([str(exe), str(script)], cwd=root, stdout=log, stderr=subprocess.STDOUT)
        xml = root / f'impl/gwsynthesis/{BASE}_syn_rsc.xml'
        vg = root / f'impl/gwsynthesis/{BASE}.vg'
        data.update(synth_run=True, tool=str(exe), returncode=run.returncode,
                    elapsed_seconds=round(time.time() - start, 3),
                    source_unchanged=inputs(root) == frozen,
                    fresh_netlist=all(p.exists() and p.stat().st_mtime >= start for p in (xml, vg)))
        (out / 'run.json').write_text(json.dumps(data, indent=2) + '\n', encoding='utf-8')
        if run.returncode or not data['source_unchanged'] or not data['fresh_netlist']:
            raise SystemExit(f'Synthesis failed or inputs changed; see {out / "run.json"}')
        data['source_provenance_verified'] = True
        data['netlist_sha256'] = sha(vg)
    data['current'] = hierarchy(root)
    if args.baseline:
        data['baseline'] = hierarchy(args.baseline.resolve())
        before = {row['path']: row['own'] for row in data['baseline']['modules']}
        after = {row['path']: row['own'] for row in data['current']['modules']}
        changes = [dict(path=path, **{k: after.get(path, {}).get(k, 0) - before.get(path, {}).get(k, 0)
                                    for k in ('Logic', 'Register', 'Bsram')})
                   for path in sorted(before.keys() | after.keys())]
        data['module_changes'] = sorted((row for row in changes if any(row[k] for k in ('Logic', 'Register', 'Bsram'))),
                                        key=lambda row: abs(row['Logic']), reverse=True)
    if args.baseline_pnr:
        data['baseline_physical'] = physical(args.baseline_pnr.resolve())
    if args.current_pnr:
        data['current_physical'] = physical(args.current_pnr.resolve())
    (out / 'resources.json').write_text(json.dumps(data, indent=2) + '\n', encoding='utf-8')
    (out / 'resources.md').write_text(markdown(data), encoding='utf-8')
    print(json.dumps(dict(report=str(out / 'resources.md'), totals=data['current']['totals']), indent=2))


if __name__ == '__main__':
    main()
