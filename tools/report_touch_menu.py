"""Summarize a finished, matching build. Never labels stale output qualified."""
from pathlib import Path
import hashlib,json,re
ROOT=Path(__file__).resolve().parents[1]
BASE='synth_natural35_v40'
report=json.loads((ROOT/'sim_out/touch-menu-build/build-result.json').read_text())
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert all(sha(ROOT/p)==h for p,h in report['inputs'].items()),'Build inputs changed'
assert sha(ROOT/f'impl/gwsynthesis/{BASE}.vg')==report['netlist_sha256'],'Build netlist changed'
if report.get('fresh_bitstream'):assert sha(ROOT/f'impl/pnr/{BASE}.fs')==report['bitstream_sha256']
pnr=(ROOT/f'impl/pnr/{BASE}.rpt.txt').read_text(encoding='utf-8',errors='replace')
resources={}
baseline={'Logic':110243,'Register':57574,'CLS':65496,'BSRAM':325,'DSP':178.5}
for name,old in baseline.items():
 match=re.search(r'^\s*'+name+r'\s*\|\s*([\d.]+)/([\d.]+)',pnr,re.M);assert match,name
 used,total=map(float,match.groups());resources[name]={'used':used,'available':total,'baseline':old,'change':used-old}
summary={k:report[k] for k in ['qualified','source_unchanged','fresh_bitstream','timing','bitstream_sha256','hardware_tested'] if k in report}
summary['resources']=resources
summary['baseline_version']='Touch Studio 41.2 (7260d0c)'
(ROOT/'sim_out/touch-menu-build/summary.json').write_text(json.dumps(summary,indent=2))
print(json.dumps(summary,indent=2))
