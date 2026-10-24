"""Archive final v15 build evidence; refuse stale sources or failed data timing."""
import hashlib
import json
from pathlib import Path
import re

ROOT=Path(__file__).resolve().parents[1];RAW=ROOT/'sim_out/touch-patches-v15';OUT=ROOT/'docs/validation/touch-patches-v15'
BASE='synth21_touch_patches_v15'


def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()


def main():
    inputs=json.loads((RAW/'build-inputs.json').read_text(encoding='utf-8'))
    for name,h in inputs.items():assert sha(ROOT/name)==h,('Build input changed',name)
    protected={
        'impl/pnr/synth21_pluck_gain_fold_v10.fs':'c4e0707440ed66322fd5b17804ae2b1bab207e56d9f820ceb72787bbce3bbfcd',
        'impl/pnr/synth21_touch_audio_integrated_v12.fs':'6f2d8513e3dae62ff2f8e926e1046c6c9b75728e1d5b78b4c9abd5b57841376b',
        'impl/pnr/synth21_touch_capture_v13.fs':'84d5139d310d7cb148e7bcc1e6ef89331e2fa9cb511b7b39301d6e2e3bdb5ca9'}
    for name,h in protected.items():assert sha(ROOT/name)==h,('Historical bitstream changed',name)
    tests={}
    for name in ['core-check','detector-check','tracks-check','frontend-check','frontend-gate-check','video-check','gate-check','gate-stress-check','track-gate-check','actual-tracks-check','rtl-check']:
        tests[name]=json.loads((OUT/f'{name}.json').read_text(encoding='utf-8'));assert tests[name]['passed'],name
    assert 'PASS input:' in (OUT/'input-replay.log').read_text(encoding='utf-8')
    assert 'PASS snapshot:' in (OUT/'snapshot-replay.log').read_text(encoding='utf-8')
    assert 'PASS input:' in (OUT/'input-coherent-replay.log').read_text(encoding='utf-8')
    assert 'PASS commit:' in (OUT/'commit-replay.log').read_text(encoding='utf-8')
    records=tests['frontend-check']['all_input_record_sha256']
    assert len(records)==30
    for name,h in records.items():assert sha(ROOT/'test'/name)==h,('Input recording changed',name)
    for name,h in tests['frontend-check']['source_sha256'].items():assert sha(ROOT/name)==h,('Stale RTL check',name)
    for name,h in tests['frontend-gate-check']['source_sha256'].items():assert sha(ROOT/name)==h,('Stale frontend gate check',name)
    assert tests['frontend-check']['source_sha256']['src/touch/touch_patch_cover.v']==sha(ROOT/'src/touch/touch_patch_cover.v')
    assert tests['gate-check']['netlist_sha256']==sha(ROOT/'impl/gwsynthesis/touch_patch_detector_v15probe.vg')
    assert tests['track-gate-check']['source_sha256']==sha(ROOT/'src/touch/touch_patch_tracks.v')
    assert tests['actual-tracks-check']['actual_full_netlist_sha256']==sha(ROOT/f'impl/gwsynthesis/{BASE}.vg')
    full_netlist=(ROOT/f'impl/gwsynthesis/{BASE}.vg').read_text(encoding='utf-8')
    ram_modes=re.findall(r"defparam (?:sums_sums|offset_offset)\w*\.WRITE_MODE=2'b([01]{2});",full_netlist)
    assert len(ram_modes)==2 and all(m in ['00','01'] for m in ram_modes),('Unsupported calibration RAM mode',ram_modes)
    tr=(ROOT/f'impl/pnr/{BASE}.tr').read_text(encoding='utf-8',errors='replace')
    clock_section=re.split(r'(?m)^2\.2 Clock Summary\s*$',tr)[1].split('2.3 Max Frequency Summary')[0]
    clocks={name:float(freq) for name,freq in re.findall(r'(?m)^\s*\d+\s+(\S+)\s+Base\s+[\d.]+\s+([\d.]+)MHz',clock_section)}
    for name,frequency in {'hdmi_clk':50,'pixel_clk':75,'pixel_clk_5x':375,'u_top/u_osc/OSCOUT.default_clk':52.5}.items():
        assert name in clocks and abs(clocks[name]-frequency)<0.02,('Missing or changed hardware clock constraint',name,clocks)
    rpt=(ROOT/f'impl/pnr/{BASE}.rpt.txt').read_text(encoding='utf-8',errors='replace')
    log=(RAW/'gowin-build-v15.log').read_text(encoding='utf-8',errors='replace')
    fs=ROOT/f'impl/pnr/{BASE}.fs';assert 42000000<fs.stat().st_size<44000000
    assert fs.stat().st_mtime>(RAW/'build-inputs.json').stat().st_mtime,'Stale bitstream predates frozen build inputs'
    selection=None
    if (RAW/'selected-pnr.json').exists():
        selection=json.loads((RAW/'selected-pnr.json').read_text(encoding='utf-8'))
        assert selection['returncode']==0 and selection['fresh_bitstream']
        assert selection['source_sha256']==inputs
        assert selection['netlist_sha256']==sha(ROOT/f'impl/gwsynthesis/{BASE}.vg')
        assert selection['bitstream_sha256']==sha(fs)
        assert selection['timing_driven'] is True
        assert selection['script_sha256']==sha(ROOT/selection['directory']/'physical.tcl')
    def section(a,b):return re.split(r'(?m)^'+re.escape(a)+r'\s*$',tr)[1].split(b)[0]
    def slacks(a,b):return [float(v) for v in re.findall(r'(?m)^\s*\d+\s+(-?\d+\.\d+)\s',section(a,b))]
    setup=slacks('3.1.1 Setup Paths Table','3.1.2 Hold Paths Table')
    hold=slacks('3.1.2 Hold Paths Table','3.1.3 Recovery Paths Table')
    rec=slacks('3.1.3 Recovery Paths Table','3.1.4 Removal Paths Table')
    rem=slacks('3.1.4 Removal Paths Table','3.2 Minimum Pulse Width Table')
    pulse=slacks('3.2 Minimum Pulse Width Table','3.3 Timing Report')
    assert setup and hold and pulse
    ordinary=all(v>=0 for v in setup+hold+pulse)
    assert ordinary,dict(data_setup=min(setup),data_hold=min(hold),pulse=min(pulse))
    resources={}
    for name in ['Logic','Register','BSRAM','DSP','CLS']:
        m=re.search(r'(?m)^\s*'+name+r'\s*\|\s*([\d.]+)/(\d+)',rpt)
        resources[name]=dict(used=float(m[1]),available=int(m[2]))
    # Hardware feedback is separate from numerical replay evidence. Bind it to
    # this exact bitstream so a later rebuild cannot inherit old acceptance.
    feedback_path=OUT/'hardware-feedback.json'
    feedback=json.loads(feedback_path.read_text(encoding='utf-8')) if feedback_path.exists() else {}
    feedback_matches=feedback.get('bitstream_sha256')==sha(fs)
    hardware_tested=feedback_matches and feedback.get('hardware_tested',False)
    accepted=hardware_tested and feedback.get('position_baseline_accepted',False)
    record=dict(version='touch-patches-v15',task_date='2026-10-19',
        built_at=re.search(r'<Created Time>:\s*(.+)',tr)[1],bitstream=f'impl/pnr/{BASE}.fs',bytes=fs.stat().st_size,
        sha256=sha(fs),hardware_tested=hardware_tested,position_baseline_accepted=accepted,
        hardware_feedback='docs/validation/touch-patches-v15/hardware-feedback.json' if feedback_matches else None,
        touch_audio_enabled=False,full_six_finger_acceptance_complete=False,
        max_tracks=10,max_overlap_component_cells=12,physical_electrodes=104,layout='three rows C3-B5',
        calibration_ram_write_modes=ram_modes,active_snapshot_isolation_tested=True,
        clock_frequencies_mhz=clocks,
        physical_strategy={k:selection[k] for k in ['place_option','route_option','timing_driven','netlist_sha256','script_sha256']} if selection else None,
        source_sha256=inputs,protected_bitstreams=protected,input_record_sha256=records,tests=list(tests),
        data_setup_min_ns=min(setup),data_hold_min_ns=min(hold),reset_recovery_min_ns=min(rec) if rec else None,
        min_pulse_width_slack_ns=min(pulse),resources=resources,ordinary_data_timing_pass=ordinary,
        all_timing_closed=all(v>=0 for v in setup+hold+rec+rem+pulse),
        pr1014_remains='PR1014' in log or 'PR1014' in rpt,
        debug_status=dict(amber='initial calibration incomplete',green='calibrated, last detection valid',red='detector/track error'),
        limitations=['Development records are not an unseen physical acceptance test',
            'Dense touches may exceed 12-cell local-component capacity',
            'Relative capacitance strength is not physical force',
            'Single-electrode response does not resolve arbitrary motion inside that electrode'])
    (OUT.parent/'touch-patches-v15.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    a=tr.index('2. Timing Summaries',tr.index('Note:Core Timing Report'));b=tr.index('3.3 Timing Report By Analysis Type',a)
    (OUT/'sta-summary.txt').write_text(tr[a:b],encoding='utf-8')
    (OUT/'pnr-summary.txt').write_text(rpt.split('4. I/O Bank Usage Summary')[0],encoding='utf-8')
    (OUT/'build-tail.txt').write_text('\n'.join(log.splitlines()[-55:])+'\n',encoding='utf-8')
    print(json.dumps({k:v for k,v in record.items() if k not in ['source_sha256','protected_bitstreams']},indent=2))


if __name__=='__main__':main()
