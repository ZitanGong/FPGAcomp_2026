"""Archive v12 build evidence without changing earlier bitstreams or reports."""
import hashlib,json,re,subprocess
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
BASE='synth21_touch_audio_integrated_v12'
REPORT=ROOT/'docs/validation/touch-integration-v12'
TESTS=['tb_touch_neighbours','tb_touch_piano_health','tb_touch_audio_handoff','tb_web_audio_top']

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def snapshot(p,s):p.write_text('\n'.join(line.rstrip() for line in s.splitlines()).rstrip()+'\n',encoding='utf-8')

def main():
    git=['git','-c',f'safe.directory={ROOT.as_posix()}']
    def show(ref,p):return subprocess.check_output(git+['show',f'{ref}:{p}'],cwd=ROOT).decode('utf-8').replace('\r\n','\n')
    protected={}
    for folder in ['src','rom','constraints']:
        for p in (ROOT/folder).rglob('*'):
            if not p.is_file() or p.suffix not in ['.v','.hex','.cst','.sdc']:continue
            rel=p.relative_to(ROOT).as_posix()
            ref='5c7609d' if rel=='src/touch/touch_piano.v' else '6a01229'
            assert p.read_text(encoding='utf-8')==show(ref,rel),f'Unexpected production change: {rel}'
            protected[rel]=sha(p)
    old={
        'impl/pnr/synth21_touch_audio_integrated_v11.fs':'3758ac6226b9f87339a245838c168971c33ecfbb4eb35d64a3fc34dd95d63980',
        'impl/pnr/synth21_pluck_gain_fold_v10.fs':'c4e0707440ed66322fd5b17804ae2b1bab207e56d9f820ceb72787bbce3bbfcd'}
    for p,digest in old.items():assert sha(ROOT/p)==digest,p
    passes={}
    for name in TESTS:
        s=(REPORT/f'{name}.log').read_text(encoding='utf-8')
        assert 'PASS ' in s and 'FATAL' not in s,name
        passes[name]=next(line for line in s.splitlines() if line.startswith('PASS'))
    tr=(ROOT/f'impl/pnr/{BASE}.tr').read_text(encoding='utf-8',errors='replace')
    pnr=(ROOT/f'impl/pnr/{BASE}.rpt.txt').read_text(encoding='utf-8',errors='replace')
    log=(ROOT/'sim_out/touch_integration_v12/gowin_build.log').read_text(encoding='utf-8',errors='replace')
    fs=ROOT/f'impl/pnr/{BASE}.fs';assert 42000000<fs.stat().st_size<44000000
    def section(a,b):return re.split(r'(?m)^'+re.escape(a)+r'\s*$',tr)[1].split(b)[0]
    def slacks(a,b):return [float(s) for s in re.findall(r'(?m)^\s*\d+\s+(-?\d+\.\d+)\s',section(a,b))]
    setup=slacks('3.1.1 Setup Paths Table','3.1.2 Hold Paths Table')
    hold=slacks('3.1.2 Hold Paths Table','3.1.3 Recovery Paths Table')
    rec=slacks('3.1.3 Recovery Paths Table','3.1.4 Removal Paths Table')
    rem=slacks('3.1.4 Removal Paths Table','3.2 Minimum Pulse Width Table')
    pulse=slacks('3.2 Minimum Pulse Width Table','3.3 Timing Report')
    resources={}
    for key in ['Logic','Register','BSRAM','DSP','CLS']:
        m=re.search(r'(?m)^\s*'+key+r'\s*\|\s*([\d.]+)/(\d+)',pnr)
        resources[key]=dict(used=float(m[1]),available=int(m[2]))
    for p in ['build.tcl','build_touch_hdmi.tcl','build_touch_audio_integrated_v12.tcl']:protected[p]=sha(ROOT/p)
    record=dict(version='touch-audio-integration-v12',upstream='5c7609d',previous_integration='6a01229',
        task_date='2026-10-19',built_at=re.search(r'<Created Time>:\s*(.+)',tr)[1],
        bitstream=f'impl/pnr/{BASE}.fs',bytes=fs.stat().st_size,sha256=sha(fs),
        hardware_tested=False,pushed=False,position_algorithm_identical_to_upstream=True,
        other_audio_hdmi_constraints_unchanged=True,preserved_bitstreams=old,
        source_hashes=protected,tests=passes,diagnosis=json.loads((REPORT/'diagnosis.json').read_text()),
        data_setup_min_ns=min(setup),data_hold_min_ns=min(hold),
        reset_recovery_min_ns=min(rec) if rec else None,min_pulse_width_slack_ns=min(pulse),resources=resources,
        ordinary_data_timing_pass=all(s>=0 for s in setup+hold+pulse),
        all_timing_closed=all(s>=0 for s in setup+hold+rec+rem+pulse),
        pr1014_remains='PR1014' in log or 'PR1014' in pnr,sample_rate_hz=52500000/1024,touch_bus_hz=200000)
    (REPORT.parent/'touch-integration-v12.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    a=tr.index('2. Timing Summaries',tr.index('Note:Core Timing Report'));b=tr.index('3.3 Timing Report By Analysis Type',a)
    snapshot(REPORT/'sta-summary.txt',tr[a:b]);snapshot(REPORT/'pnr-summary.txt',pnr.split('4. I/O Bank Usage Summary')[0])
    snapshot(REPORT/'build-tail.txt','\n'.join(log.splitlines()[-45:]))
    print(json.dumps({k:v for k,v in record.items() if k not in ['source_hashes','tests','diagnosis']},indent=2))

if __name__=='__main__':main()
