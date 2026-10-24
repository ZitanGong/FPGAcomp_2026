"""Record only a fresh, data-timing-passing v16 image and matched evidence."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import zipfile

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch-performance-v16'
OUT=ROOT/'docs/validation/touch-performance-v16'
BASE='synth21_touch_performance_v16'


def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    inputs=json.loads((RAW/'build-inputs.json').read_text(encoding='utf-8'))
    for name,h in inputs.items():assert sha(ROOT/name)==h,('Build input changed',name)
    v15=json.loads((ROOT/'docs/validation/touch-patches-v15.json').read_text(encoding='utf-8'))
    protected=dict(v15['protected_bitstreams']);protected[v15['bitstream']]=v15['sha256']
    for name,h in protected.items():assert sha(ROOT/name)==h,('Historical image changed',name)
    recordings=v15['input_record_sha256'];assert len(recordings)==30
    for name,h in recordings.items():assert sha(ROOT/'test'/name)==h,('Original recording changed',name)
    evidence={}
    rtl_names=['input','audio','raw','tracks','legacy']
    if (OUT/'all-check.json').exists():
        combined=json.loads((OUT/'all-check.json').read_text(encoding='utf-8'))
        if combined.get('passed') and all(sha(ROOT/name)==h for name,h in combined['source_sha256'].items()):
            groups={
                'tracks':['tb_tracks_pipeline'],
                'input':['tb_touch_patch_input','tb_touch_patch_snapshot','tb_touch_patch_commit','tb_touch_patch_frontend','tb_input_coherent'],
                'audio':['tb_touch_performance_audio'],
                'raw':['tb_touch_performance_raw'],
                'legacy':['tb_touch_mapper_math','tb_touch_piano_health','tb_touch_capture','tb_touch_audio_handoff','tb_web_audio_top']}
            required={test for tests in groups.values() for test in tests}
            assert required<=set(combined['tests']),('Incomplete combined RTL suite',combined['tests'])
            for group,names in groups.items():
                data=dict(passed=True,hardware_tested=False,derived_from='all-check.json',
                    tests={name:combined['tests'][name] for name in names},source_sha256=combined['source_sha256'])
                (OUT/f'{group}-check.json').write_text(json.dumps(data,indent=2)+'\n',encoding='utf-8')
            rtl_names=['all']
    for name in rtl_names:
        p=OUT/f'{name}-check.json';data=json.loads(p.read_text(encoding='utf-8'));assert data['passed'],name
        for source,h in data['source_sha256'].items():assert sha(ROOT/source)==h,('Stale RTL evidence',name,source)
        evidence[name]=data
    for name in ['actual-roms-v16','actual-tracks-v16','actual-frontend']:
        data=json.loads((OUT/f'{name}-check.json').read_text(encoding='utf-8'));assert data['passed'],name
        assert data['actual_full_netlist_sha256']==sha(ROOT/f'impl/gwsynthesis/{BASE}.vg'),name
        evidence[name]=data
    assert evidence['actual-tracks-v16']['note_outputs_verified']
    held=json.loads((OUT/'held-style-check.json').read_text(encoding='utf-8'));assert held['passed']
    for source,h in held['source_sha256'].items():assert sha(ROOT/source)==h,('Stale held-style evidence',source)
    assert held['bench_sha256']==sha(ROOT/'sim/tb_touch_performance_held.sv')
    # These two stages retain the existing supported calibration RAM mode.
    net=(ROOT/f'impl/gwsynthesis/{BASE}.vg').read_text(encoding='utf-8')
    modes=re.findall(r"defparam (?:sums_sums|offset_offset)\w*\.WRITE_MODE=2'b([01]{2});",net)
    assert len(modes)==2 and all(m in ['00','01'] for m in modes),modes
    fs=ROOT/f'impl/pnr/{BASE}.fs'
    selected=json.loads((RAW/'selected-pnr.json').read_text(encoding='utf-8'))
    assert selected['returncode']==0 and selected['fresh_bitstream']
    assert selected['source_sha256']==inputs and selected['bitstream_sha256']==sha(fs)
    assert selected['netlist_sha256']==sha(ROOT/f'impl/gwsynthesis/{BASE}.vg')
    assert selected['script_sha256']==sha(ROOT/selected['directory']/'physical.tcl')
    assert selected['timing_driven'] is True
    tr=(ROOT/f'impl/pnr/{BASE}.tr').read_text(encoding='utf-8',errors='replace')
    rpt=(ROOT/f'impl/pnr/{BASE}.rpt.txt').read_text(encoding='utf-8',errors='replace')
    def section(a,b):return re.split(r'(?m)^'+re.escape(a)+r'\s*$',tr)[1].split(b)[0]
    def slacks(a,b):return [float(x) for x in re.findall(r'(?m)^\s*\d+\s+(-?\d+\.\d+)\s',section(a,b))]
    setup=slacks('3.1.1 Setup Paths Table','3.1.2 Hold Paths Table')
    hold=slacks('3.1.2 Hold Paths Table','3.1.3 Recovery Paths Table')
    rec=slacks('3.1.3 Recovery Paths Table','3.1.4 Removal Paths Table')
    rem=slacks('3.1.4 Removal Paths Table','3.2 Minimum Pulse Width Table')
    pulse=slacks('3.2 Minimum Pulse Width Table','3.3 Timing Report')
    assert setup and hold and pulse and min(setup+hold+pulse)>=0
    # A displayed -0.000ns must not hide a rounded negative path. The clock
    # summaries must also show zero data TNS and zero violating endpoints.
    data_summary=[dict(clock=n,analysis=a,tns_ns=float(t),violating_endpoints=int(e))
        for n,a,t,e in re.findall(r'(?m)^\s*(\S+)\s+(setup|hold)\s+(-?\d+\.\d+)\s+(\d+)\s*$',section('2.4 Total Negative Slack Summary','3. Timing Details'))]
    assert data_summary and all(row['tns_ns']>=0 and row['violating_endpoints']==0 for row in data_summary),data_summary
    clocks={name:float(freq) for name,freq in re.findall(r'(?m)^\s*\d+\s+(\S+)\s+Base\s+[\d.]+\s+([\d.]+)MHz',section('2.2 Clock Summary','2.3 Max Frequency Summary'))}
    for name,f in {'hdmi_clk':50,'pixel_clk':75,'pixel_clk_5x':375,'u_top/u_osc/OSCOUT.default_clk':52.5}.items():
        assert name in clocks and abs(clocks[name]-f)<.02,('Clock constraint changed',name,clocks)
    resources={}
    for name in ['Logic','Register','BSRAM','DSP','CLS']:
        m=re.search(r'(?m)^\s*'+name+r'\s*\|\s*([\d.]+)/(\d+)',rpt)
        resources[name]=dict(used=float(m[1]),available=int(m[2]))
    record=dict(version='touch-performance-v16',date='2026-10-20',
        built_at=re.search(r'<Created Time>:\s*(.+)',tr)[1],bitstream=f'impl/pnr/{BASE}.fs',
        bytes=fs.stat().st_size,sha256=sha(fs),hardware_tested=False,touch_audio_enabled=True,
        existing_engine_reference_commit='7e5ff10',timbres=[0,1,2,3],layout='three rows C3-B5',
        logical_notes=21,max_tracks=10,max_overlap_component_cells=12,
        fixed_velocity=128,continuous_touch_pitch_enabled=False,
        source_sha256=inputs,netlist_sha256=sha(ROOT/f'impl/gwsynthesis/{BASE}.vg'),
        input_record_sha256=recordings,
        protected_bitstreams=protected,physical_strategy={k:selected[k] for k in ['place_option','route_option','timing_driven','script_sha256']},
        clock_frequencies_mhz=clocks,calibration_ram_write_modes=modes,tests=list(evidence)+['held-style'],
        data_setup_min_ns=min(setup),data_hold_min_ns=min(hold),
        reset_recovery_min_ns=min(rec) if rec else None,min_pulse_width_slack_ns=min(pulse),
        ordinary_data_timing_pass=True,all_timing_closed=min(setup+hold+rec+rem+pulse)>=0,
        data_tns_per_clock=data_summary,
        resources=resources,
        limitations=['Physical user audition still required','Dense overlap component limit retained',
                    'Unity velocity for this first key-to-engine integration','No new end-to-end analog latency measurement'])
    (OUT.parent/'touch-performance-v16.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    start=tr.index('2. Timing Summaries',tr.index('Note:Core Timing Report'))
    end=tr.index('3.3 Timing Report By Analysis Type',start)
    (OUT/'sta-summary.txt').write_text(tr[start:end],encoding='utf-8')
    (OUT/'pnr-summary.txt').write_text(rpt.split('4. I/O Bank Usage Summary')[0],encoding='utf-8')
    rows='\n'.join(f"| {name} | {v['used']:g}/{v['available']} | {100*v['used']/v['available']:.1f}% |"
                   for name,v in resources.items())
    reset=f"{min(rec):+.3f} ns" if rec else '未报告'
    closure='完整时序通过本次报告检查' if record['all_timing_closed'] else '完整时序未闭合'
    (OUT/'result.md').write_text(f'''# v16 构建结果

硬件试听尚未进行。下载文件：`{record['bitstream']}`，{record['bytes']:,} 字节。

普通数据 setup **{min(setup):+.3f} ns**、hold **{min(hold):+.3f} ns**；全部时钟的数据 TNS 和违规端点均为零。HDMI 复位 recovery 最差 **{reset}**，{closure}。

| 资源 | 已用/总量 | 占用 |
| --- | --- | --- |
{rows}

四音色、全部21音符、六音及21音和弦、按住切音色、网页/自动演奏交接通过RTL回归；触摸实际网表和原始数据回放、全部折叠ROM地址检查通过。PCM与提交`7e5ff10`的原音频引擎逐采样一致。

SHA-256：`{record['sha256']}`。

详细证据：[构建清单](../touch-performance-v16.json)、[时序摘要](sta-summary.txt)、[资源摘要](pnr-summary.txt)、[源码快照](build-inputs.zip)。
''',encoding='utf-8')
    shutil.copy2(RAW/'build-inputs.json',OUT/'build-inputs.json')
    with zipfile.ZipFile(OUT/'build-inputs.zip','w',zipfile.ZIP_DEFLATED,compresslevel=9) as archive:
        for name in sorted(inputs):
            item=zipfile.ZipInfo(name,date_time=(2026,10,20,0,0,0));item.compress_type=zipfile.ZIP_DEFLATED
            archive.writestr(item,(ROOT/name).read_bytes())
    print(json.dumps({k:v for k,v in record.items() if k not in ['source_sha256','protected_bitstreams']},indent=2))


if __name__=='__main__':main()
