"""Validate v13 raw recordings and summarize actual samples, not repeated UI frames.

python tools/analyze_touch_capture.py <record.json> --out <report-folder>
Use --idle only for a genuinely untouched board; no force/position ground truth
is inferred from the old four-point detector.
"""
import argparse
import csv
import json
import statistics
from pathlib import Path


def validate(record):
    if record.get('schema') != 'fpga-touch-capture/v1' or record.get('tickUs') != 100:
        raise ValueError('Unsupported recording format/time unit')
    if record.get('source') not in ('hardware', 'simulation', 'synthetic'):
        raise ValueError('Missing explicit data provenance')
    frames = record.get('frames')
    if not isinstance(frames, list) or not frames:
        raise ValueError('No frames')
    previous = -1
    session = frames[0]['session']
    for f in frames:
        if not isinstance(f['index'], int) or not previous < f['index'] < 65535:
            raise ValueError('Duplicate, reordered or preview frame')
        if f['session'] != session:
            raise ValueError('Mixed capture sessions')
        previous = f['index']
        for name, size, maximum in [('baseline', 108, 255), ('filtered', 108, 1023), ('ageTicks', 9, 65535)]:
            a = f[name]
            if len(a) != size or any(type(v) is not int or not 0 <= v <= maximum for v in a):
                raise ValueError(f'Invalid {name}')
        if type(f['tick']) is not int or not 0 <= f['tick'] <= 0xffffffff:
            raise ValueError('Invalid timestamp')
        if len(f['oor']) != 108 or any(type(v) is not bool for v in f['oor']):
            raise ValueError('Invalid OOR flags')
        for name, maximum in [('ready',511),('fault',511),('reason',262143)]:
            if type(f[name]) is not int or not 0 <= f[name] <= maximum:
                raise ValueError(f'Invalid {name}')
    return frames


def percentile(a, p):
    if not a:
        return None
    a = sorted(a)
    x = (len(a)-1)*p
    lo = int(x)
    return a[lo]+(a[min(lo+1, len(a)-1)]-a[lo])*(x-lo)


def analyze(record, idle=False):
    frames = validate(record)
    samples = [[] for _ in range(108)]
    previous = [None]*9
    duplicates = [0]*9
    stale = [0]*9
    for f in frames:
        for chip in range(9):
            age = f['ageTicks'][chip]
            good = (f['ready'] >> chip & 1) and not (f['fault'] >> chip & 1) and age <= 200
            if not good:
                stale[chip] += 1
                continue
            # Commit timestamp reconstructed at 100us resolution; do not treat a
            # repeated latest snapshot as a new independent sensor measurement.
            stamp = (f['tick']-age) & 0xffffffff
            if stamp == previous[chip]:
                duplicates[chip] += 1
                continue
            previous[chip] = stamp
            for ch in range(chip*12, chip*12+12):
                if not f['oor'][ch]:
                    samples[ch].append(f['baseline'][ch]*4-f['filtered'][ch])
    rows = []
    for ch, a in enumerate(samples):
        med = statistics.median(a) if a else None
        mad = statistics.median(abs(v-med) for v in a) if a else None
        rows.append(dict(channel=ch, chip=ch//12, electrode=ch%12, independent_valid_samples=len(a),
                         minimum=min(a) if a else None, maximum=max(a) if a else None,
                         median=med, p01=percentile(a,.01), p99=percentile(a,.99),
                         idle_noise_sigma_mad=1.4826*mad if idle and a else None,
                         suggested_noise_floor=med+max(4,6*1.4826*mad) if idle and a else None))
    intervals = [((b['tick']-a['tick']) & 0xffffffff)*.1 for a,b in zip(frames,frames[1:])]
    missing = frames[0]['index']+sum(b['index']-a['index']-1 for a,b in zip(frames,frames[1:]))
    if type(record.get('expectedFrames')) is int:
        missing += max(0,record['expectedFrames']-frames[-1]['index']-1)
    summary = dict(source=record['source'], annotation=record.get('annotation'), frames=len(frames),
                   span_ms=((frames[-1]['tick']-frames[0]['tick']) & 0xffffffff)*.1,
                   min_interval_ms=min(intervals,default=0),max_interval_ms=max(intervals,default=0),
                   missing_frames=missing, duplicate_snapshots_per_chip=duplicates,
                   invalid_or_stale_frames_per_chip=stale,
                   idle_calibration=idle, channels_with_valid_samples=sum(bool(a) for a in samples),
                   limitations=['No physical force/position or true finger-count accuracy without ground truth',
                                'age timestamps describe validated FPGA commit, not MPR internal conversion time',
                                'Raw centroid debug registers can be mid-update; displayed points are published results'])
    return summary, rows


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('record',type=Path)
    p.add_argument('--out',type=Path,required=True)
    p.add_argument('--idle',action='store_true')
    a = p.parse_args()
    record = json.loads(a.record.read_text(encoding='utf-8-sig'))
    summary, rows = analyze(record,a.idle)
    a.out.mkdir(parents=True,exist_ok=True)
    (a.out/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    with (a.out/'channels.csv').open('w',newline='',encoding='utf-8-sig') as f:
        w = csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
    print(json.dumps(summary,ensure_ascii=False,indent=2))


if __name__ == '__main__':
    main()
