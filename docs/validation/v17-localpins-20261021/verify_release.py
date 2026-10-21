from pathlib import Path
import argparse,hashlib,json,re,shutil,subprocess,zipfile

ROOT=Path.cwd()
BASE='synth21_touch_performance_v17'
RELEASE='synth21_touch_performance_v17_localpins_20261021'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
p=argparse.ArgumentParser();p.add_argument('candidate');p.add_argument('--publish',action='store_true');args=p.parse_args()
trial=(ROOT/args.candidate).resolve();assert trial.is_relative_to((ROOT/'sim_out/v17-physical').resolve())
d=json.loads((trial/'pnr-result.json').read_text(encoding='utf-8'))
proof=json.loads((ROOT/'sim_out/v17-synthesis-proof.json').read_text(encoding='utf-8'))
assert d['returncode']==0 and d['fresh_bitstream']
assert d['source_sha256']==proof['source_sha256']
assert all(sha(ROOT/n)==h for n,h in d['source_sha256'].items())
assert sha(ROOT/f'impl/gwsynthesis/{BASE}.vg')==d['netlist_sha256']==proof['netlist_sha256']
net=(ROOT/f'impl/gwsynthesis/{BASE}.vg').read_text(encoding='utf-8')
tracks=re.search(r'(?ms)^module touch_patch_tracks \(.*?^endmodule',net)[0]
assert not re.search(r'(?m)^\s*pROM\s+xy_q',tracks),'Unexpected geometry ROM inference'
assert sha(trial/'physical.tcl')==d['script_sha256']
assert sha(Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe'))==proof['gowin_sha256']
fs=trial/f'impl/pnr/{BASE}.fs';assert sha(fs)==d['bitstream_sha256']
assert b'//Part Number: GW5AST-LV138PG484AC1/I0' in fs.read_bytes()[:400]
tr=(trial/f'impl/pnr/{BASE}.tr').read_text(encoding='utf-8',errors='replace')
rpt=(trial/f'impl/pnr/{BASE}.rpt.txt').read_text(encoding='utf-8',errors='replace')
def section(a,b):return re.split(r'(?m)^'+re.escape(a)+r'\s*$',tr)[1].split(b)[0]
def slacks(a,b):return re.findall(r'(?m)^\s*\d+\s+(-?\d+\.\d+)\s',section(a,b))
setup=slacks('3.1.1 Setup Paths Table','3.1.2 Hold Paths Table')
hold=slacks('3.1.2 Hold Paths Table','3.1.3 Recovery Paths Table')
rec=slacks('3.1.3 Recovery Paths Table','3.1.4 Removal Paths Table')
rem=slacks('3.1.4 Removal Paths Table','3.2 Minimum Pulse Width Table')
pulse=slacks('3.2 Minimum Pulse Width Table','3.3 Timing Report')
assert setup and hold and pulse
assert all(not x.startswith('-') for x in setup+hold+pulse),'Negative ordinary data timing'
tns=[dict(clock=n,analysis=a,tns_ns=float(t),violating_endpoints=int(e)) for n,a,t,e in re.findall(r'(?m)^\s*(\S+)\s+(setup|hold)\s+(-?\d+\.\d+)\s+(\d+)\s*$',section('2.4 Total Negative Slack Summary','3. Timing Details'))]
assert len(tns)==8 and all(x['tns_ns']>=0 and x['violating_endpoints']==0 for x in tns)
clocks={n:float(f) for n,f in re.findall(r'(?m)^\s*\d+\s+(\S+)\s+Base\s+[\d.]+\s+([\d.]+)MHz',section('2.2 Clock Summary','2.3 Max Frequency Summary'))}
for n,f in {'hdmi_clk':50,'pixel_clk':75,'pixel_clk_5x':375,'u_top/u_osc/OSCOUT.default_clk':52.5}.items():assert n in clocks and abs(clocks[n]-f)<.02
resources={}
for n in ['Logic','Register','BSRAM','DSP','CLS']:
    m=re.search(r'(?m)^\s*'+n+r'\s*\|\s*([\d.]+)/(\d+)',rpt);assert m
    resources[n]=dict(used=float(m[1]),available=int(m[2]))
cst=(ROOT/'constraints/neo31005.cst').read_text(encoding='utf-8')
assigned={n:[b.strip() for b in v.split(',')] for n,v in re.findall(r'^\s*IO_LOC\s+"([^"]+)"\s+([^;]+);',cst,re.M)}
pin_section=rpt.split('7. Pinout by Port Name')[1].split('8. All Package Pins')[0]
pins={}
for line in pin_section.splitlines():
    c=[v.strip() for v in line.split('|')]
    if len(c)>9 and re.fullmatch(r'[A-Z]+\d+/\d+',c[2]):pins[c[0]]=dict(ball=c[2].split('/')[0],constrained=c[3],direction=c[4],io_type=c[7],drive=c[8],pull=c[9])
assert len(pins)==34 and len({v['ball'] for v in pins.values()})==34
for n,balls in assigned.items():
    assert pins[n]['ball']==balls[0] and pins[n]['constrained']=='Y',(n,balls,pins.get(n))
    if len(balls)==2:assert pins[n.replace('_p_','_n_')]['ball']==balls[1]
for n,b in {'touch_scl[0]':'T18','touch_sda[0]':'P16','touch_scl[1]':'T21','touch_sda[1]':'U21','touch_scl[2]':'R19','touch_sda[2]':'Y21','dbg_err':'P19'}.items():
    assert pins[n]['ball']==b
    if n.startswith('touch_'):assert pins[n]['direction']=='io' and pins[n]['io_type']=='LVCMOS33' and pins[n]['pull']=='UP'
saved=json.loads((ROOT/'sim_out/integration-v17-local-pins/local-before-integration.json').read_text())
for n in ['fpga_project1.gprj.user','impl/fpga_project1_process_config.json']:assert sha(ROOT/n)==saved[n],('User settings changed',n)
protected={n:h for n,h in saved.items() if n.endswith('.fs')}
old=json.loads((ROOT/'docs/validation/touch-performance-v16.json').read_text())
protected[old['bitstream']]=old['sha256']
team=json.loads((ROOT/'docs/validation/optimization-v17/release-manifest.json').read_text())
protected[f'impl/pnr/{BASE}.fs']=team['bitstream_sha256']
assert all(sha(ROOT/n)==h for n,h in protected.items())
g=['git','-c','safe.directory='+ROOT.as_posix()]
assert not subprocess.check_output(g+['diff','HEAD','--','src','rom','web']), 'Unexpected RTL/ROM/web edits beyond teammate commit'
front_path=ROOT/'sim_out/integration-v17-local-pins/frontend/actual-frontend-check.json'
front=json.loads(front_path.read_text())
assert front['passed'] and front['actual_full_netlist_sha256']==d['netlist_sha256'] and front['cases']==90
logs=['sim_out/v17-validation/integration-audio/tb_touch_performance_audio-run.log','sim_out/v17-validation/integration-held/tb_touch_style_held-run.log','sim_out/config-lanes-gate/rtl-run.log','sim_out/config-lanes-gate/gate-run.log','sim_out/display-gate/touch_heatmap/replay.log','sim_out/display-gate/touch_xy_view/replay.log','sim_out/integration-v17-local-pins/frontend/actual-frontend-replay.log']
for n in logs:
    s=(ROOT/n).read_text(encoding='utf-8');assert 'PASS' in s and 'FATAL' not in s,n
record=dict(d,date='2026-10-21',origin_commit=subprocess.check_output(g+['rev-parse','HEAD']).decode().strip(),
    bitstream=f'impl/pnr/{RELEASE}.fs',bytes=fs.stat().st_size,hardware_tested=False,
    ordinary_data_timing_pass=True,all_timing_closed=all(not x.startswith('-') for x in setup+hold+rec+rem+pulse),
    data_setup_min_ns=min(map(float,setup)),data_hold_min_ns=min(map(float,hold)),
    reset_recovery_min_ns=min(map(float,rec)) if rec else None,min_pulse_width_slack_ns=min(map(float,pulse)),
    data_tns_per_clock=tns,clock_frequencies_mhz=clocks,resources=resources,pinout=pins,pinout_verified=True,
    protected_bitstreams=protected,actual_frontend_check=front,regression_logs={n:sha(ROOT/n) for n in logs},
    private_vector_sha256={n:sha(ROOT/n) for n in ['sim_out/touch-patches-v15/calibration-vectors.hex','sim_out/touch-patches-v15/gate-frontend-vectors.hex']},
    golden_v16_source_archive_sha256=sha(ROOT/'docs/validation/touch-performance-v16/build-inputs.zip'))
(trial/'integration-verified.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
print(json.dumps({k:v for k,v in record.items() if k not in ['source_sha256','pinout','regression_logs']},indent=2),flush=True)
if args.publish:
    target=ROOT/record['bitstream'];assert not target.exists();shutil.copy2(fs,target);assert sha(target)==d['bitstream_sha256']
    docs=ROOT/'docs/validation/v17-localpins-20261021';docs.mkdir(exist_ok=False)
    for n in ['pnr-inputs.json','pnr-result.json','integration-verified.json','physical.tcl','gowin-pnr.log']:
        shutil.copy2(trial/n,docs/n)
    shutil.copy2(ROOT/'sim_out/v17-synthesis-proof.json',docs/'synthesis-proof.json')
    shutil.copy2(ROOT/proof['log'],docs/'synthesis.log')
    shutil.copy2(trial/f'impl/pnr/{BASE}.tr',docs/'timing.tr')
    shutil.copy2(trial/f'impl/pnr/{BASE}.rpt.txt',docs/'pnr.rpt.txt')
    (docs/'pinout.txt').write_text(pin_section,encoding='utf-8')
    with zipfile.ZipFile(docs/'build-inputs.zip','x',zipfile.ZIP_DEFLATED) as z:
        for n in sorted(d['source_sha256']):z.writestr(n,(ROOT/n).read_bytes())
    for n in logs:
        dest=docs/'regressions'/Path(n).relative_to('sim_out');dest.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(ROOT/n,dest)
    for n in ['sim_out/config-lanes-gate/result.json','sim_out/display-gate/results.json','sim_out/v17-validation/fast-lut-model/result.json']:
        dest=docs/'regressions'/Path(n).relative_to('sim_out');dest.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(ROOT/n,dest)
    for folder,bench in [('integration-audio','tb_touch_performance_audio'),('integration-held','tb_touch_style_held')]:
        dest=docs/'regressions/v17-validation'/folder
        for n in ['tb_audio_progress.sv',bench+'-compile.log']:
            shutil.copy2(ROOT/'sim_out/v17-validation'/folder/n,dest/n)
    front_out=docs/'regressions/frontend';front_out.mkdir(exist_ok=True)
    for n in ['actual-frontend-check.json','actual-frontend-compile.log','actual-frontend-replay.log','tb_actual_frontend.sv']:
        shutil.copy2(front_path.parent/n,front_out/n)
    shutil.copy2(ROOT/'sim_out/integration-v17-local-pins/check_frontend_netlist.py',front_out/'check_frontend_netlist.py')
    shutil.copy2(Path(__file__),docs/'verify_release.py')
    print('Published:',target,flush=True)
