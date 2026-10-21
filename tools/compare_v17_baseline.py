"""Report exact scope and compare measured simulation latency to packaged v16."""
from pathlib import Path
import json,hashlib,zipfile
import validate_opt as config
ROOT=config.ROOT;OUT=ROOT/'sim_out/v17-validation'
config.baseline();BASE=config.BASE
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
changed=[];unchanged=[]
for folder in ['src','rom','constraints']:
    # Zip fallback extracts src/rom only; constraints are checked directly
    # against the golden archive below rather than silently omitted.
    if not (BASE/folder).exists():continue
    for p in sorted((BASE/folder).rglob('*')):
        if p.is_file():
            rel=p.relative_to(BASE).as_posix();candidate=ROOT/rel
            (unchanged if candidate.is_file() and config.same_text(p,candidate) else changed).append(rel)
expected={'src/hdmi/touch_heatmap.v','src/hdmi/touch_xy_view.v','src/synth/piano_bank.v'}
assert set(changed)==expected,changed
archive=ROOT/'docs/validation/touch-performance-v16/build-inputs.zip'
if not archive.exists():archive=BASE/'docs/validation/touch-performance-v16/build-inputs.zip'
with zipfile.ZipFile(archive) as z:
    constraints=[n for n in z.namelist() if n.startswith('constraints/') and not n.endswith('/')]
    for name in constraints:assert z.read(name).replace(b'\r\n',b'\n')==(ROOT/name).read_bytes().replace(b'\r\n',b'\n'),name
gold=ROOT/'docs/validation/touch-performance-v16/latency-packaging-check.json'
if not gold.exists():gold=BASE/'docs/validation/touch-performance-v16/latency-packaging-check.json'
before=json.loads(gold.read_text())['audio']['cases']
after=json.loads((OUT/'latency-clean/latency/packaged-audio-check.json').read_text())['audio']['cases']
assert len(before)==len(after)==24 and before==after
audio=(OUT/'audio-clean/tb_touch_performance_audio-run.log').read_text()
assert '5268 original-engine PCM samples identical' in audio and 'FATAL' not in audio
result=dict(passed=True,changed_existing_inputs=changed,unchanged_original_inputs=len(unchanged),
            original_constraints_identical=constraints,pcm_samples_identical=5268,
            latency_cases_identical=24,i2s_min_us=min(r['i2s_us'] for r in after),i2s_max_us=max(r['i2s_us'] for r in after),
            scope='Core gate to first decoded nonzero I2S word; not sensor or analog latency',hardware_measured=False)
(OUT/'baseline-comparison.json').write_text(json.dumps(result,indent=2))
print(json.dumps(result,indent=2))
