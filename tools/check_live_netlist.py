"""Reject synthesis which optimizes away or disconnects the live audio path."""
from pathlib import Path
import re,json,hashlib
ROOT=Path(__file__).resolve().parents[1]
net=ROOT/'impl/gwsynthesis/synth_natural35_v40.vg'
proof=ROOT/'sim_out/touch-menu-build/build-result.json'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
record=json.loads(proof.read_text());assert record['source_unchanged']
assert all(sha(ROOT/p)==h for p,h in record['inputs'].items())
assert sha(net)==record['netlist_sha256']
text=net.read_text(encoding='utf-8')
def module(name):
 match=re.search(r'^module '+name+r'\s*\([\s\S]*?^endmodule',text,re.M);assert match,name
 return match.group()
portrait=module('audio_lissajous');stream=module('audio_xy_telemetry')
recorder=module('performance_recorder');assert len(re.findall(r'^\s+SDPB ',recorder,re.M))==96,'Three 64 KiB recording banks missing'
assert len(re.findall(r'^\s+SDPB bitmap_',portrait,re.M))==4,'64 Kib double buffer missing'
assert len(re.findall(r'^\s+SDPB memory_',stream,re.M))==1,'snapshot RAM missing'
instance=re.search(r'audio_lissajous \\live_portrait\.portrait\s+\([\s\S]*?\);',text).group()
for port in ['pixel_clk','clk','frame_commit_q','valid']:
 assert f'.{port}({port})' in instance,('disconnected live clock/data',port)
if record.get('physical_script'):
 proof=ROOT/record['directory']/'synthesis-proof.json'
 synthesis=json.loads(proof.read_text())
 assert synthesis['source_unchanged'] and synthesis['inputs']==record['inputs']
 assert synthesis['netlist_sha256']==record['netlist_sha256']
 logfile=proof.parent/'synthesis.log'
else:
 logfile=ROOT/record['log']
 proof=ROOT/record['log'].replace('build-','result-').replace('.log','.json')
log=logfile.read_text(encoding='utf-8',errors='replace')
assert 'GowinSynthesis finish' in log,'Completed synthesis required'
assert not re.search(r"WARN[^\n]*(live_portrait|audio_lissajous)[^\n]*(does not have a driver|swept)",log)
inputs={p.relative_to(ROOT).as_posix():sha(p) for p in [net,proof,logfile,Path(__file__)]}
result={'passed':True,'bitmap_bsram':4,'recording_bsram':96,'stream_bsram':1,'live_clocks_connected':True,'inputs':inputs}
output=ROOT/'sim_out/live-tools/netlist.json';output.parent.mkdir(parents=True,exist_ok=True)
output.write_text(json.dumps(result,indent=2))
print('PASS live netlist: 4 bitmap BSRAM + 1 stream BSRAM; real pixel/audio clocks, PCM valid and frame commit connected')
