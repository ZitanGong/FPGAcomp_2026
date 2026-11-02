"""Summarize a finished, matching build. Never labels stale output qualified."""
from pathlib import Path
import hashlib,json,re
from build_touch_performance_pnr import timing
ROOT=Path(__file__).resolve().parents[1]
BASE='synth_natural35_v40'
report=json.loads((ROOT/'sim_out/touch-menu-build/build-result.json').read_text())
assert report.get('qualified') and report.get('fresh_bitstream') and report.get('source_unchanged'), 'Adopt a matching timing-qualified build before reporting exported resources'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert all(sha(ROOT/p)==h for p,h in report['inputs'].items()),'Build inputs changed'
assert sha(ROOT/f'impl/gwsynthesis/{BASE}.vg')==report['netlist_sha256'],'Build netlist changed'
if report.get('fresh_bitstream'):assert sha(ROOT/f'impl/pnr/{BASE}.fs')==report['bitstream_sha256']
assert timing(ROOT/f'impl/pnr/{BASE}.tr')==report['timing'], 'Exported timing report does not match the adopted build'
if report.get('directory'):
 assert sha(ROOT/f'impl/pnr/{BASE}.rpt.txt')==sha(ROOT/report['directory']/f'impl/pnr/{BASE}.rpt.txt'), 'Exported resource report does not match the adopted build'
pnr=(ROOT/f'impl/pnr/{BASE}.rpt.txt').read_text(encoding='utf-8',errors='replace')
resources={}
baseline={'Logic':114302,'Register':60231,'CLS':66621,'BSRAM':327,'DSP':178.5}
for name,old in baseline.items():
 match=re.search(r'^\s*'+name+r'\s*\|\s*([\d.]+)/([\d.]+)',pnr,re.M);assert match,name
 used,total=map(float,match.groups());resources[name]={'used':used,'available':total,'baseline':old,'change':used-old}
summary={k:report[k] for k in ['qualified','source_unchanged','fresh_bitstream','timing','bitstream_sha256','hardware_tested'] if k in report}
summary['resources']=resources
summary['baseline_version']='Touch Studio 45 (20261102-122313)'
(ROOT/'sim_out/touch-menu-build/summary.json').write_text(json.dumps(summary,indent=2))
print(json.dumps(summary,indent=2))
