"""Freeze v16 build inputs before synthesis; never replace an active manifest."""
import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / 'sim_out/touch-performance-v16/build-inputs.json'


def collect():
    files = set()
    for folder, suffixes in [('src', {'.v', '.vh'}), ('rom', {'.hex'}),
                             ('constraints', {'.cst', '.sdc'})]:
        files.update(p for p in (ROOT / folder).rglob('*') if p.suffix in suffixes)
    files.update(ROOT / name for name in [
        'build.tcl', 'build_touch_performance_v16.tcl', 'build_touch_performance_v16_syn.tcl',
        'tools/build_touch_performance_pnr.py', 'tools/freeze_touch_performance_build.py'])
    return {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(files)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='Check an existing manifest without changing it')
    args = parser.parse_args()
    current = collect()
    if args.check:
        recorded = json.loads(MANIFEST.read_text(encoding='utf-8'))
        changed = [name for name, h in recorded.items() if current.get(name) != h]
        if changed:
            raise SystemExit('Frozen inputs changed: ' + ', '.join(changed))
        print(f'PASS: {len(recorded)} recorded build inputs match')
        return
    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    # Exclusive creation prevents an accidental re-freeze from legitimizing
    # source edits during a running synthesis or physical build.
    with MANIFEST.open('x', encoding='utf-8') as stream:
        json.dump(current, stream, indent=2)
        stream.write('\n')
    print(f'Frozen {len(current)} build inputs: {MANIFEST}')


if __name__ == '__main__':
    main()
