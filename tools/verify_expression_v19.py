"""Check packaged v19 source/ROM/constraints and bitstream fingerprints."""
from pathlib import Path
import json,hashlib
ROOT=Path(__file__).resolve().parents[1]
path=ROOT/'docs/validation/touch-expression-v19/release-manifest.json'
if not path.exists():raise SystemExit('No packaged v19 manifest. Use the v18 fallback until the v19 build is exported.')
record=json.loads(path.read_text());errors=[]
for name,want in record['files'].items():
    p=ROOT/name
    if not p.is_file() or hashlib.sha256(p.read_bytes()).hexdigest()!=want:errors.append(name)
for folder in ['src','rom','constraints']:
    errors.extend(p.relative_to(ROOT).as_posix() for p in (ROOT/folder).rglob('*') if p.is_file() and p.relative_to(ROOT).as_posix() not in record['files'])
if errors:raise SystemExit('Inputs changed; rebuild before using the packaged bitstream:\n'+'\n'.join(errors))
print('PASS v19 source/ROM/constraints/web/bitstream fingerprints.')
print('Bitstream:',ROOT/record['bitstream'])
print('Ordinary data timing:',record['ordinary_data_timing_pass'])
print('Hardware tested:',record['hardware_tested'])
print('Inherited HDMI reset exception review complete:',record['hdmi_reset_safety_verified'])
