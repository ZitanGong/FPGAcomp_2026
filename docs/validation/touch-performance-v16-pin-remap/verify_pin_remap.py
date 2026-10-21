from pathlib import Path
import argparse
import hashlib
import json
import re
import shutil

ROOT=Path(__file__).resolve().parents[2]
WORK=Path(__file__).resolve().parent
BASE='synth21_touch_performance_v16_pins_20261021'
parser=argparse.ArgumentParser()
parser.add_argument('trial')
parser.add_argument('--publish',action='store_true')
args=parser.parse_args()
out=WORK/args.trial
data=json.loads((out/'build-result.json').read_text(encoding='utf-8'))
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
assert data['returncode']==0 and data['fresh_bitstream'] and data['inputs_unchanged'] and data['old_bitstream_unchanged']
assert all(sha(ROOT/p)==h for p,h in data['source_sha256'].items())
assert sha(ROOT/data['previous_bitstream'])==data['previous_bitstream_sha256']
fs=out/f'impl/pnr/{BASE}.fs'
assert sha(fs)==data['bitstream_sha256']
assert b'//Part Number: GW5AST-LV138PG484AC1/I0' in fs.read_bytes()[:400]
tr=(out/f'impl/pnr/{BASE}.tr').read_text(encoding='utf-8',errors='replace')
rpt=(out/f'impl/pnr/{BASE}.rpt.txt').read_text(encoding='utf-8',errors='replace')
def section(a,b):return re.split(r'(?m)^'+re.escape(a)+r'\s*$',tr)[1].split(b)[0]
def slacks(a,b):return [float(v) for v in re.findall(r'(?m)^\s*\d+\s+(-?\d+\.\d+)\s',section(a,b))]
setup=slacks('3.1.1 Setup Paths Table','3.1.2 Hold Paths Table')
hold=slacks('3.1.2 Hold Paths Table','3.1.3 Recovery Paths Table')
rec=slacks('3.1.3 Recovery Paths Table','3.1.4 Removal Paths Table')
rem=slacks('3.1.4 Removal Paths Table','3.2 Minimum Pulse Width Table')
pulse=slacks('3.2 Minimum Pulse Width Table','3.3 Timing Report')
assert setup and hold and pulse
data.update(data_setup_min_ns=min(setup),data_hold_min_ns=min(hold),
    min_pulse_width_slack_ns=min(pulse),reset_recovery_min_ns=min(rec) if rec else None,
    all_timing_closed=min(setup+hold+rec+rem+pulse)>=0)
summaries=[dict(clock=n,analysis=a,tns_ns=float(t),violating_endpoints=int(e))
    for n,a,t,e in re.findall(r'(?m)^\s*(\S+)\s+(setup|hold)\s+(-?\d+\.\d+)\s+(\d+)\s*$',section('2.4 Total Negative Slack Summary','3. Timing Details'))]
assert len(summaries)==8,summaries
data['data_tns_per_clock']=summaries
data['ordinary_data_timing_pass']=min(setup+hold+pulse)>=0 and all(x['tns_ns']>=0 and x['violating_endpoints']==0 for x in summaries)
clocks={name:float(freq) for name,freq in re.findall(r'(?m)^\s*\d+\s+(\S+)\s+Base\s+[\d.]+\s+([\d.]+)MHz',section('2.2 Clock Summary','2.3 Max Frequency Summary'))}
for n,f in {'hdmi_clk':50,'pixel_clk':75,'pixel_clk_5x':375,'u_top/u_osc/OSCOUT.default_clk':52.5}.items():assert n in clocks and abs(clocks[n]-f)<.02,(n,clocks)
data['clock_frequencies_mhz']=clocks
resources={}
for name in ['Logic','Register','BSRAM','DSP','CLS']:
    m=re.search(r'(?m)^\s*'+name+r'\s*\|\s*([\d.]+)/(\d+)',rpt)
    assert m,name
    resources[name]=dict(used=float(m[1]),available=int(m[2]))
data['resources']=resources
cst=(out/'constraints/neo31005.cst').read_text(encoding='utf-8')
assigned={port:balls.split(',') for port,balls in re.findall(r'^\s*IO_LOC\s+"([^"]+)"\s+([^;]+);',cst,re.M)}
pin_section=rpt.split('7. Pinout by Port Name')[1].split('8. All Package Pins')[0]
pins={}
for line in pin_section.splitlines():
    cols=[x.strip() for x in line.split('|')]
    if len(cols)>9 and re.fullmatch(r'[A-Z]+\d+/\d+',cols[2]):
        pins[cols[0]]=dict(ball=cols[2].split('/')[0],bank=cols[2].split('/')[1],constrained=cols[3],direction=cols[4],io_type=cols[7],drive=cols[8],pull=cols[9])
for port,balls in assigned.items():
    assert port in pins,(port,'absent')
    assert pins[port]['ball']==balls[0].strip() and pins[port]['constrained']=='Y',(port,pins[port],balls)
    if len(balls)==2:
        neg=port.replace('_p_','_n_')
        assert pins[neg]['ball']==balls[1].strip(),(neg,pins[neg],balls)
assert len(pins)==34 and len({v['ball'] for v in pins.values()})==34
expected={'touch_scl[0]':'T18','touch_sda[0]':'P16','touch_scl[1]':'T21','touch_sda[1]':'U21','touch_scl[2]':'R19','touch_sda[2]':'Y21','dbg_err':'P19'}
for n,b in expected.items():
    assert pins[n]['ball']==b
    if n.startswith('touch_'):assert pins[n]['direction']=='io' and pins[n]['io_type']=='LVCMOS33' and pins[n]['pull']=='UP'
data['pinout_verified']=True
data['pinout']=pins
data['rtl_changed']=False
data['inherited_logic_validation']='docs/validation/touch-performance-v16.json; identical synthesized netlist hash, no new RTL regression required for pin-only change'
data['warnings']=[line.strip() for line in (out/'gowin-pnr.log').read_text(encoding='utf-8',errors='replace').splitlines() if 'WARN' in line or 'ERROR' in line]
data['bitstream']=f'impl/pnr/{BASE}.fs'
(out/'verified-result.json').write_text(json.dumps(data,indent=2)+'\n',encoding='utf-8')
print(json.dumps({k:v for k,v in data.items() if k not in ['source_sha256','pinout','warnings']},indent=2),flush=True)
assert data['ordinary_data_timing_pass'],'Not published: ordinary data timing did not pass'
if args.publish:
    dest=ROOT/'impl/pnr';dest.mkdir(exist_ok=True)
    target=dest/f'{BASE}.fs'
    assert not target.exists(),'Keep existing output intact'
    shutil.copy2(fs,target)
    assert sha(target)==data['bitstream_sha256']
    docs=ROOT/'docs/validation/touch-performance-v16-pin-remap'
    docs.mkdir(exist_ok=False)
    for name in ['build-inputs.json','build-result.json','verified-result.json','physical.tcl','gowin-pnr.log']:
        shutil.copy2(out/name,docs/name)
    for name in ['neo31005.cst','audio.sdc','hdmi_capture.sdc']:
        shutil.copy2(out/'constraints'/name,docs/name)
    start=tr.index('2. Timing Summaries',tr.index('Note:Core Timing Report'))
    end=tr.index('3.3 Timing Report By Analysis Type',start)
    (docs/'sta-summary.txt').write_text(tr[start:end],encoding='utf-8')
    (docs/'pnr-summary.txt').write_text(rpt.split('4. I/O Bank Usage Summary')[0],encoding='utf-8')
    (docs/'pinout.txt').write_text(pin_section,encoding='utf-8')
    for name in ['compile_pin_remap.py','verify_pin_remap.py']:
        shutil.copy2(WORK/name,docs/name)
    print('Published:',target,flush=True)
