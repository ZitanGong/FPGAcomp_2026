"""Noise/sample accounting regressions using explicitly simulated data."""
import copy
import json
from pathlib import Path
from analyze_touch_capture import analyze

ROOT=Path(__file__).resolve().parents[1]
record=json.loads((ROOT/'sim_out/touch_capture_v13/simulation-example.json').read_text(encoding='utf-8'))
s,rows=analyze(record)
assert s['missing_frames']==0 and s['span_ms']==15
assert rows[5]['independent_valid_samples']==0  # OOR electrode is excluded.
assert rows[0]['independent_valid_samples']==4
r=copy.deepcopy(record);r['expectedFrames']=4;r['frames']=r['frames'][1:3]
assert analyze(r)[0]['missing_frames']==2
r=copy.deepcopy(record)
for f in r['frames']:
    f['ageTicks']=[f['tick']-r['frames'][0]['tick']]*9
s,rows=analyze(r)
assert s['duplicate_snapshots_per_chip']==[3]*9
assert rows[0]['independent_valid_samples']==1
r=copy.deepcopy(record)
r['frames'][2]['fault']=1
r['frames'][3]['ageTicks'][0]=201
s,rows=analyze(r)
assert rows[0]['independent_valid_samples']==2
assert s['invalid_or_stale_frames_per_chip'][0]==2
assert rows[12]['independent_valid_samples']==4
r=copy.deepcopy(record)
for f,v in zip(r['frames'],[0,1,-1,0]):
    f['baseline']=[150]*108
    f['filtered']=[600-v]*108
s,rows=analyze(r,idle=True)
assert rows[0]['median']==0 and rows[0]['idle_noise_sigma_mad']==.7413
assert rows[0]['suggested_noise_floor']>4
for mutation in ['duplicate','mixed','invalid','provenance']:
    r=copy.deepcopy(record)
    if mutation=='duplicate':r['frames'][1]['index']=0
    if mutation=='mixed':r['frames'][1]['session']=2
    if mutation=='invalid':r['frames'][1]['filtered'][0]=1024
    if mutation=='provenance':del r['source']
    try:analyze(r)
    except ValueError:pass
    else:raise AssertionError(mutation)
print('PASS capture analysis: repeated sensor samples deduplicated, OOR/fault/stale excluded, per-chip independence, idle MAD, invalid recordings rejected')
