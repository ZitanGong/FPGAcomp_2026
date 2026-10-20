"""Archive real-data audit and development-model results without touching test/.

Run analyze_touch_dataset.py first. This is a descriptive report, not certification
of six-finger hardware performance or absolute position/force accuracy.
"""
from collections import Counter
import hashlib
import json
from pathlib import Path
import shutil

import numpy as np

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'docs/validation/touch-dataset-20261019'
MODEL=ROOT/'reports/touch-dataset-20261019'
RAW=ROOT/'sim_out/touch_dataset_20261019'


def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    summary=json.loads((MODEL/'summary.json').read_text(encoding='utf-8'))
    assert not summary['quick'] and all(s['fully_replayed'] for s in summary['sessions_detail'])
    frames=[];files=[];strength={};empty=[]
    for p in sorted((ROOT/'test').glob('*.json'),key=lambda p:int(p.name.split('-')[2])):
        r=json.loads(p.read_text(encoding='utf-8-sig'));fs=r['frames'];frames+=fs
        assert r['source']=='hardware'
        delta=np.array([np.array(f['baseline'])*4-np.array(f['filtered']) for f in fs])
        s=fs[0]['session']
        if s in [8,9]:empty.append(delta)
        if s in [15,16,17,18,19,20]:
            peak=delta.max(axis=1);total=np.maximum(delta,0).sum(axis=1)
            strength[s]=dict(annotation=r['annotation'],peak_min=int(peak.min()),
                peak_median=float(np.median(peak)),peak_max=int(peak.max()),sum_median=float(np.median(total)))
        files.append(dict(file=p.name,sha256=sha(p),session=s,frames=len(fs),annotation=r['annotation']))
    audit=dict(source='hardware',files=len(files),frames=len(frames),
        all_sessions_96_frames=all(f['frames']==96 for f in files),
        missing_frames=sum(s['quality']['missing_frames'] for s in summary['sessions_detail']),
        invalid_or_stale_snapshots=sum(sum(s['quality']['invalid_or_stale_frames_per_chip']) for s in summary['sessions_detail']),
        ready_histogram=dict(Counter(f['ready'] for f in frames)),
        fault_histogram=dict(Counter(f['fault'] for f in frames)),
        reason_histogram=dict(Counter(f['reason'] for f in frames)),
        transport_warnings=[dict(session=f['session'],index=f['index'],reason=f['reason'],
            chip_zero_based=ch,code=(f['reason']>>(ch*2))&3)
            for f in frames for ch in range(9) if (f['reason']>>(ch*2))&3],
        oor_flags=sum(sum(f['oor']) for f in frames),
        maximum_chip_age_ms=max(max(f['ageTicks']) for f in frames)*.1,
        idle_signed_delta_min=int(np.min(empty)),idle_signed_delta_max=int(np.max(empty)),
        actual_min_interval_ms=min(s['quality']['min_interval_ms'] for s in summary['sessions_detail']),
        actual_max_interval_ms=max(s['quality']['max_interval_ms'] for s in summary['sessions_detail']),
        maximum_valid_observed_delta=max(s['peak_delta'] for s in summary['sessions_detail']),
        same_note_trials_not_position_ground_truth=True,
        count_annotations_are_trial_targets_not_per_frame_transitions=True,
        strength_trials=strength,input_files=files)
    (OUT/'raw-audit.json').write_text(json.dumps(audit,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    for name in ['summary.json','sessions.csv','spatial-examples.png','count-traces.png']:
        shutil.copyfile(MODEL/name,OUT/name)
    for name in ['gate_replay.log','gate_romfixed.log','geometry_trace.log','safe_gate.log','gate_vectors.hex']:
        shutil.copyfile(RAW/name,OUT/name)
    evidence=dict(original_bitstream='impl/pnr/synth21_touch_capture_v13.fs',
        original_bitstream_sha256=sha(ROOT/'impl/pnr/synth21_touch_capture_v13.fs'),
        original_synthesized_module_sha256=sha(RAW/'touch_piano_gate.v'),
        vendor_primitives_sha256=sha(Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')),
        original_five_sessions=[10,11,13,24,48],original_frame_index=40,
        rom_only_intervention_is_diagnostic_not_source_fix=True,
        weighted_sum_example=dict(session=11,frame=40,rtl=dict(sx=6832,sy=35080,sw=121),
            old_synthesized=dict(sx=2736,sy=6912,sw=121)),
        model_sources={str(p.relative_to(ROOT)).replace('\\','/'):sha(p) for p in
            [ROOT/'tools/touch_contact_model.py',ROOT/'tools/analyze_touch_dataset.py',ROOT/'web/board-layout.js']},
        full_bitstream_built_for_fix=False,hardware_fix_tested=False,
        prototype_is_PC_only=True,independent_position_or_force_ground_truth=False)
    (OUT/'evidence.json').write_text(json.dumps(evidence,indent=2)+'\n',encoding='utf-8')
    print(json.dumps({k:v for k,v in audit.items() if k not in ['input_files','strength_trials']},indent=2))


if __name__=='__main__':main()
