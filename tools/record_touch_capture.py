"""Archive v13 evidence after the exact matching build and regressions finish."""
import hashlib
import json
import re
import subprocess
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
BASE='synth21_touch_capture_v13'
OUT=ROOT/'docs/validation/touch-capture-v13'


def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()


def snapshot(p,text):
    p.write_text('\n'.join(line.rstrip() for line in text.splitlines()).rstrip()+'\n',encoding='utf-8')


def main():
    checks=json.loads((OUT/'checks.json').read_text())
    assert checks['passed'] and checks['page_tested'] and not checks['hardware_tested']
    for p,digest in checks['source_sha256'].items():assert sha(ROOT/p)==digest,f'Stale tests: {p}'
    preserved={
        'impl/pnr/synth21_touch_audio_integrated_v12.fs':'6f2d8513e3dae62ff2f8e926e1046c6c9b75728e1d5b78b4c9abd5b57841376b',
        'impl/pnr/synth21_pluck_gain_fold_v10.fs':'c4e0707440ed66322fd5b17804ae2b1bab207e56d9f820ceb72787bbce3bbfcd'}
    for p,digest in preserved.items():assert sha(ROOT/p)==digest
    git=['git','-c',f'safe.directory={ROOT.as_posix()}']
    protected={}
    files=list((ROOT/'src/synth').glob('*.v'))+list((ROOT/'rom').glob('*.hex'))
    files += [ROOT/p for p in ['src/audio_core.v','src/audio/i2s_tx.v','src/audio/pt8211_tx.v',
                               'constraints/neo31005.cst','constraints/audio.sdc','constraints/hdmi.sdc']]
    for p in files:
        rel=p.relative_to(ROOT).as_posix()
        old=subprocess.check_output(git+['show',f'dad70b5:{rel}'],cwd=ROOT).decode('utf-8').replace('\r\n','\n')
        assert p.read_text(encoding='utf-8')==old,f'Unexpected audio/pin change: {rel}'
        protected[rel]=sha(p)
    tests={}
    for name in ['tb_touch_capture','tb_touch_capture_scan','tb_touch_audio_handoff','tb_web_audio_top','protocol','analysis','page']:
        s=(OUT/f'{name}.log').read_text(encoding='utf-8')
        assert 'PASS ' in s and 'FATAL' not in s,name
        tests[name]=next(l for l in s.splitlines() if l.startswith('PASS'))
    fs=ROOT/f'impl/pnr/{BASE}.fs'
    assert 42000000<fs.stat().st_size<45000000
    tr=(ROOT/f'impl/pnr/{BASE}.tr').read_text(encoding='utf-8',errors='replace')
    pnr=(ROOT/f'impl/pnr/{BASE}.rpt.txt').read_text(encoding='utf-8',errors='replace')
    log=(ROOT/'sim_out/touch_capture_v13/gowin-pnr.log').read_text(encoding='utf-8',errors='replace')
    assert 'ERROR ' not in log and 'Bitstream' in log
    def slacks(a,b):
        s=re.split(r'(?m)^'+re.escape(a)+r'\s*$',tr)[1].split(b)[0]
        return [float(x) for x in re.findall(r'(?m)^\s*\d+\s+(-?\d+\.\d+)\s',s)]
    setup=slacks('3.1.1 Setup Paths Table','3.1.2 Hold Paths Table')
    hold=slacks('3.1.2 Hold Paths Table','3.1.3 Recovery Paths Table')
    rec=slacks('3.1.3 Recovery Paths Table','3.1.4 Removal Paths Table')
    rem=slacks('3.1.4 Removal Paths Table','3.2 Minimum Pulse Width Table')
    pulse=slacks('3.2 Minimum Pulse Width Table','3.3 Timing Report')
    assert setup and hold and rec and pulse,'Missing required timing analysis'
    resources={}
    for key in ['Logic','Register','BSRAM','DSP','CLS']:
        m=re.search(r'(?m)^\s*'+key+r'\s*\|\s*([\d.]+)/(\d+)',pnr)
        resources[key]=dict(used=float(m[1]),available=int(m[2]))
        assert float(m[1])<=int(m[2])
    sources={p.relative_to(ROOT).as_posix():sha(p) for folder in ['src','rom','constraints']
             for p in (ROOT/folder).rglob('*') if p.suffix in ['.v','.hex','.cst','.sdc']}
    for name in ['build.tcl','build_touch_capture_v13.tcl','build_touch_capture_v13_pnr.tcl',
                 'web/capture-protocol.js','web/touch-capture.js','web/touch-capture.html','web/board-layout.js']:
        sources[name]=sha(ROOT/name)
    record=dict(version='touch-capture-v13',task_date='2026-10-19',base_checkpoint='dad70b5',
        built_at=re.search(r'<Created Time>:\s*(.+)',tr)[1],bitstream=fs.relative_to(ROOT).as_posix(),
        bytes=fs.stat().st_size,sha256=sha(fs),hardware_tested=False,pushed=False,
        touch_algorithm_changed=False,recording_only=True,frames=96,period_ms_options=[5,10,20],
        baud=115200,ram_bytes=32768,chip_age_tick_us=100,touch_bus_hz=200000,
        source_sha256=sources,preserved_audio_rom_pin_sha256=protected,preserved_bitstreams=preserved,tests=tests,
        data_setup_min_ns=min(setup),data_hold_min_ns=min(hold),reset_recovery_min_ns=min(rec),
        min_pulse_width_slack_ns=min(pulse),ordinary_data_timing_pass=all(x>=0 for x in setup+hold+pulse),
        all_timing_closed=all(x>=0 for x in setup+hold+rec+rem+pulse),resources=resources,
        pr1014_remains='PR1014' in log or 'PR1014' in pnr,
        first_attempt_constraint_path_error_corrected=True)
    (OUT.parent/'touch-capture-v13.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    a=tr.index('2. Timing Summaries',tr.index('Note:Core Timing Report'))
    b=tr.index('3.3 Timing Report By Analysis Type',a)
    snapshot(OUT/'sta-summary.txt',tr[a:b])
    snapshot(OUT/'pnr-summary.txt',pnr.split('4. I/O Bank Usage Summary')[0])
    snapshot(OUT/'build-tail.txt','\n'.join(log.splitlines()[-45:]))
    print(json.dumps({k:v for k,v in record.items() if k not in ['source_sha256','preserved_audio_rom_pin_sha256','tests']},indent=2))


if __name__=='__main__':main()
