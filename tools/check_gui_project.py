"""Check v40 GUI project against the frozen build script (no FPGA build)."""
from pathlib import Path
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
mapping={'top_module':('TopModule','top_natural35_board'),
 'output_base_name':('OUTPUT_BASE_NAME','synth_natural35_v40'),
 'place_option':('Place_Option','4'),'route_option':('Route_Option','0'),
 'route_maxfan':('Route_Maxfan','25')}
for opt,(key,value) in mapping.items():
    assert f'set_option -{opt} {value}' in tcl and cfg[key]==value
for opt,key,value in [('use_cpu_as_gpio','CPU',True),('use_sspi_as_gpio','SSPI',True),
 ('gen_text_timing_rpt','Generate_Plain_Text_Timing_Report',True),
 ('replicate_resources','Replicate_Resources',False)]:
    assert f'set_option -{opt} {int(value)}' in tcl and cfg[key] is value
assert cfg['Verilog_Standard']=='Vlg_Std_2001' and 'set_option -verilog_std v2001' in tcl
manifest=json.loads((root/'artifacts/v40/build-result.json').read_text())
for p,h in manifest['inputs'].items():
    assert hashlib.sha256((root/p).read_bytes()).hexdigest()==h,p
print(f'PASS GUI project: {len(actual)} files, relative paths, device/top/options, frozen v40 input hashes')
print('Static/native-load validation only; no new synthesis, timing or hardware qualification.')
