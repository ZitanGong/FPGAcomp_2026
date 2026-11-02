"""Check v40 GUI project against the frozen build script (no FPGA build)."""
from pathlib import Path
import argparse
import hashlib,json,re,xml.etree.ElementTree as ET
root=Path(__file__).resolve().parents[1]
tcl=(root/'build_natural35.tcl').read_text()
assert 'set touch_patch_build 1' in tcl and 'set touch_performance_build 1' in tcl
expected=re.findall(r'^\s*add_file (\S+)\s*$',tcl,re.M)
# Both flags above select natural35_hdmi_capture, never the legacy else branch.
expected=[p for p in expected if p!='constraints/hdmi.sdc']
project=ET.parse(root/'fpga_v40.gprj').getroot()
dev=project.find('Device')
assert dev.attrib==dict(name='GW5AST-138B',pn='GW5AST-LV138PG484AC1/I0')
actual=[f.attrib['path'] for f in project.findall('FileList/File')]
assert actual==expected and len(actual)==len(set(actual))
for f in project.findall('FileList/File'):
    p=f.attrib['path'];assert not Path(p).is_absolute() and '..' not in Path(p).parts
    assert (root/p).is_file() and f.attrib['enable']=='1'
    assert f.attrib['type']=='file.'+('verilog' if p.endswith('.v') else p.rsplit('.',1)[1])
cfg=json.loads((root/'impl/fpga_v40_process_config.json').read_text())
from rebuild_touch_menu_release import PHYSICAL_OPTIONS
mapping={'top_module':('TopModule','top_natural35_board'),
 'output_base_name':('OUTPUT_BASE_NAME','synth_natural35_v40')}
for opt,(key,value) in mapping.items():
    assert f'set_option -{opt} {value}' in tcl and cfg[key]==value
for opt,key,value in [('use_cpu_as_gpio','CPU',True),('use_sspi_as_gpio','SSPI',True),
 ('gen_text_timing_rpt','Generate_Plain_Text_Timing_Report',True),
 ]:
    assert f'set_option -{opt} {int(value)}' in tcl and cfg[key] is value
assert cfg['Place_Option']==str(PHYSICAL_OPTIONS['place'])
assert cfg['Route_Option']==str(PHYSICAL_OPTIONS['route'])
assert cfg['Route_Maxfan']==str(PHYSICAL_OPTIONS.get('maxfan',25))
assert cfg['Replicate_Resources'] is bool(PHYSICAL_OPTIONS['replicate'])
assert int(cfg['Clock_Route_Order'])==PHYSICAL_OPTIONS.get('clock_order',0)
assert cfg['Convert_SDP32_36_to_SDP16_18'] is bool(PHYSICAL_OPTIONS.get('split_ram',1))
assert cfg['Correct_Hold_Violation'] is True
map_setting=re.search(r'^\s*set_option -map_option ([1-4])\s*$',tcl,re.M)
goal_setting=re.search(r'^\s*set_option -opt_goal (auto|area|timing)\s*$',tcl,re.M)
assert cfg['Map_Option']==(map_setting.group(1) if map_setting else '1')
assert cfg['Optimization_Goal'].lower()==(goal_setting.group(1) if goal_setting else 'auto')
assert cfg['Verilog_Standard']=='Vlg_Std_2001' and 'set_option -verilog_std v2001' in tcl
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--manifest',type=Path,help='Compare GUI inputs with this synthesis/build manifest')
parser.add_argument('--structure-only',action='store_true',help='Check current project files/options without comparing an older build')
args=parser.parse_args()
if args.structure_only:
    print(f'PASS GUI project structure: {len(actual)} files, relative paths, device/top/options; no build hashes checked.')
    raise SystemExit(0)
current=root/'artifacts/touch-studio-41.2-20261031/build-result.json'
if not current.is_file():current=root/'artifacts/touch-studio-20261031/build-result.json'
if not current.is_file():current=root/'artifacts/reverb-precision-organ-20261027/validation.json'
if not current.is_file():current=root/'artifacts/reverb-controls-20261026/validation.json'
if not current.is_file():current=root/'artifacts/organ-rub-20261026/validation.json'
if not current.is_file():current=root/'artifacts/waveform-20261026/validation.json'
if not current.is_file():current=root/'artifacts/reverb-20261026/validation.json'
if not current.is_file():current=root/'artifacts/resource-opt-20261025/validation.json'
if not current.is_file():current=root/'sim_out/touch-menu-build/build-result.json'
manifest_path=args.manifest or (current if current.is_file() else root/'artifacts/v40/build-result.json')
manifest=json.loads(manifest_path.read_text())
for p,h in manifest['inputs'].items():
    assert hashlib.sha256((root/p).read_bytes()).hexdigest()==h,p
print(f'PASS GUI project: {len(actual)} files, relative paths, device/top/options, frozen input hashes: {manifest_path}')
print('Static/native-load validation only; no new synthesis, timing or hardware qualification.')
