"""Verify that packaged HDL/ROM/constraints still match the selected bitstream."""
from pathlib import Path
import hashlib,json,sys
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
record=ROOT/'docs/validation/optimization-v17/release-manifest.json'
if not record.exists():raise SystemExit('Release manifest missing; this is not the packaged candidate.')
data=json.loads(record.read_text(encoding='utf-8'))
errors=[]
for name,expected in data['files'].items():
    path=ROOT/name
    if not path.is_file():errors.append('Missing: '+name)
    elif sha(path)!=expected:errors.append('Changed since selected build: '+name)
tracked=set(data['files'])
for folder in ['src','rom','constraints']:
    for p in (ROOT/folder).rglob('*'):
        if p.is_file() and p.relative_to(ROOT).as_posix() not in tracked:
            errors.append('New build input since selected build: '+p.relative_to(ROOT).as_posix())
if errors:
    print('\n'.join(errors));raise SystemExit('Do not assume the packaged .fs contains these changes. Rebuild.')
print('PASS: packaged sources and selected bitstream match the release SHA-256 manifest.')
print('Ordinary data timing:',data['ordinary_data_timing_pass'])
print('Full timing closure:',data['full_timing_closed'])
print('Hardware tested:',data['hardware_tested'])
print('See docs/optimization-v17.md for the existing HDMI reset recovery limitation.')
