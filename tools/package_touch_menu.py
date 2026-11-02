"""Export only a matching, timing-qualified build with regression evidence."""
from pathlib import Path
from datetime import datetime
import hashlib,json,subprocess,sys,zipfile,shutil,re,xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def check(record):
 assert record['passed']
 for name,digest in record['inputs'].items():
  path=Path(name)
  if not path.is_absolute():path=ROOT/path
  assert sha(path)==digest,('Regression input changed',name)

def main():
 subprocess.run([sys.executable,ROOT/'tools/report_touch_menu.py'],cwd=ROOT,check=True)
 build=json.loads((ROOT/'sim_out/touch-menu-build/build-result.json').read_text())
 assert build['qualified'] and build['source_unchanged'] and build['fresh_bitstream'],'Timing-qualified build required'
 subprocess.run([sys.executable,ROOT/'tools/check_gui_project.py','--manifest',ROOT/'sim_out/touch-menu-build/build-result.json'],cwd=ROOT,check=True)
 # GUI settings must match the released physical run, whose overrides are
 # intentionally separate from the frozen synthesis TCL.
 options=build.get('physical_options',{'place':4,'route':0,'replicate':0})
 cfg=json.loads((ROOT/'impl/fpga_v40_process_config.json').read_text())
 assert cfg['Place_Option']==str(options['place']) and cfg['Route_Option']==str(options['route'])
 assert cfg['Route_Maxfan']==str(options.get('maxfan',25))
 assert cfg['Replicate_Resources'] is bool(options.get('replicate',0))
 assert int(cfg['Clock_Route_Order'])==options.get('clock_order',0)
 assert cfg['Convert_SDP32_36_to_SDP16_18'] is bool(options.get('split_ram',1))
 assert cfg['Correct_Hold_Violation'] is True
 expected=[p for p in re.findall(r'^\s*add_file (\S+)\s*$',(ROOT/'build_natural35.tcl').read_text(),re.M) if p!='constraints/hdmi.sdc']
 actual=[f.attrib['path'] for f in ET.parse(ROOT/'fpga_v40.gprj').findall('FileList/File')]
 assert actual==expected and len(actual)==len(set(actual))
 unit=json.loads((ROOT/'sim_out/touch-menu/result.json').read_text())
 assert set(unit)=={'tb_touch_menu','tb_note_tuning','tb_menu_ble','tb_menu_display'}
 for record in unit.values():check(record)
 board=json.loads((ROOT/'sim_out/menu-board/result.json').read_text())
 assert set(board)=={'tb_ten_touch','tb_menu_board','tb_ten_semitones'}
 for record in board.values():check(record)
 film=json.loads((ROOT/'sim_out/film-led/result.json').read_text())
 assert set(film)=={'tb_keymap_guard','tb_audio_prefetch','tb_film_frontend','tb_touch_velocity_tracks','tb_keyboard_led42','tb_voice_control_pipeline','tb_video_timing_pipeline','tb_rub_pipeline','tb_delay_controls_pipeline'}
 for record in film.values():check(record)
 sensor=json.loads((ROOT/'sim_out/mpr-film/result.json').read_text())
 assert set(sensor)=={'tb_touch_scan_film0','tb_touch_scan_film1'}
 for record in sensor.values():check(record)
 check(json.loads((ROOT/'sim_out/touch-menu/hdmi-result.json').read_text()))
 check(json.loads((ROOT/'sim_out/hdmi-composite/result.json').read_text()))
 check(json.loads((ROOT/'sim_out/video-coord-width/result.json').read_text()))
 # The default image intentionally changes in 44; complete real-PCM rasters
 # above replace the historical static-reference pixel-equivalence check.
 live=json.loads((ROOT/'sim_out/live-tools/result.json').read_text())
 assert set(live)=={'tb_live_ble','tb_key_test_controller','tb_audio_xy_telemetry','tb_audio_lissajous','tb_lissajous_gain'}
 for record in live.values():check(record)
 check(json.loads((ROOT/'sim_out/live-tools/netlist.json').read_text()))
 recording=json.loads((ROOT/'sim_out/recording/result.json').read_text());check(recording);assert recording['samples']==384512
 for name in ['ble-result.json','clients-result.json']:
  proof=json.loads((ROOT/'sim_out/recording'/name).read_text());check(proof)

 check(json.loads((ROOT/'sim_out/live-tools/web-review.json').read_text()))
 check(json.loads((ROOT/'sim_out/studio-web/result.json').read_text()))
 check(json.loads((ROOT/'sim_out/practice/result.json').read_text()))
 promotion_path=ROOT/'sim_out/touch-menu-build/promotion.json'
 promotion=json.loads(promotion_path.read_text()) if promotion_path.exists() else {}
 changed=promotion.get('changed_hdl',[])
 extra_proofs=[('practice','counter-equivalence.json','check_counter_stage.py'),('physical-params','result.json','check_physical_params.py')]
 for folder,name,script in extra_proofs:check(json.loads((ROOT/'sim_out'/folder/name).read_text()))
 check(json.loads((ROOT/'sim_out/practice-clients/result.json').read_text()))
 check(json.loads((ROOT/'sim_out/practice-clients/download-api.json').read_text()))
 upgrade=json.loads((ROOT/'sim_out/practice-clients/apk-upgrade.json').read_text(encoding='utf-8-sig'));check(upgrade);assert upgrade['same_signer']
 app_build=json.loads((ROOT/'android/dist/xianyu-native-build.json').read_text(encoding='utf-8-sig'))
 app_test=json.loads((ROOT/'android/dist/xianyu-native-verification.json').read_text(encoding='utf-8-sig'))
 assert app_build['passed'] and app_test['passed'] and app_test['emulator_tested']
 assert sha(ROOT/'android/dist/xianyu-native-v1.12.apk')==app_build['apk_sha256']==app_test['apk_sha256']
 for inputs in [app_build['source_sha256'],app_test['inputs']]:
  for name,digest in inputs.items():assert sha(ROOT/'android'/name)==digest,('Android input changed',name)

 files=set()
 for name in ['result.json','ble-result.json','clients-result.json']:
  p=ROOT/'sim_out/recording'/name;files.add(p)
  for input_path in json.loads(p.read_text())['inputs']:
   candidate=ROOT/input_path
   if candidate.is_relative_to(ROOT):files.add(candidate)

 for proof_name in ['netlist.json','web-review.json']:
  for name in json.loads((ROOT/'sim_out/live-tools'/proof_name).read_text(encoding='utf-8'))['inputs']:files.add(ROOT/name)
 if build.get('physical_script'):
  script=ROOT/build['physical_script'];assert sha(script)==build['physical_script_sha256']
  files.add(script);files.add(ROOT/'tools/try_touch_menu_physical.py')
  files.add(ROOT/build['directory']/'pnr-result.json')
  for name in ['synth_natural35_v40.vg','synthesis-proof.json','synthesis.log']:
   files.add(ROOT/build['directory']/name)
  synthesis=json.loads((ROOT/build['directory']/'synthesis-proof.json').read_text())
  if synthesis.get('log'):files.add(ROOT/synthesis['log'])
  if synthesis.get('synthesis_origin'):
   origin=synthesis['synthesis_origin'];record_path=ROOT/origin['record']
   assert sha(record_path)==origin['sha256']
   original=json.loads(record_path.read_text())
   assert original['source_unchanged'] and original['inputs']==build['inputs'] and original['netlist_sha256']==build['netlist_sha256']
   files.add(record_path);files.add(ROOT/synthesis['log'])
 if build.get('incremental_pnr'):
  seed=build['incremental_pnr'];previous=ROOT/seed['path']
  assert sha(previous)==seed['sha256'];files.add(previous)
  prior=ROOT/seed['source_result'];assert sha(prior)==seed['source_result_sha256'];files.add(prior)
  prior_record=json.loads(prior.read_text())
  # A completely routed seed may still miss timing. The new exported build
  # must independently satisfy the strict qualification checks above.
  assert prior_record['returncode']==0 and prior_record['source_unchanged'] and prior_record['fresh_bitstream']
  assert prior_record['netlist_sha256']==seed['source_netlist_sha256']
  for name in set(build['inputs'])|set(prior_record['inputs']):
   if name=='build_natural35.tcl' or name.startswith('constraints/'):
    assert build['inputs'].get(name)==prior_record['inputs'].get(name)
  for name,digest in [('synth_natural35_v40.vg',seed['source_netlist_sha256']),
                      ('impl/pnr/synth_natural35_v40.pr',seed['sha256']),
                      ('impl/pnr/synth_natural35_v40.fs',prior_record['bitstream_sha256'])]:
   p=prior.parent/name;assert sha(p)==digest;files.add(p)
  for name in ['physical.tcl','synthesis-proof.json','synthesis.log','impl/pnr/synth_natural35_v40.tr','impl/pnr/synth_natural35_v40.rpt.txt']:
   files.add(prior.parent/name)
  files.add(ROOT/prior_record['log'])
 if build.get('incremental_place'):
  seed=build['incremental_place'];previous=ROOT/seed['path'];assert sha(previous)==seed['sha256'];files.add(previous)
  prior=ROOT/seed['source_result'];assert sha(prior)==seed['source_result_sha256'];files.add(prior)
  prior_record=json.loads(prior.read_text());assert prior_record['inputs']==build['inputs'] and prior_record['netlist_sha256']==build['netlist_sha256']
  prior_placement=prior.parent/'impl/pnr/synth_natural35_v40.p';assert sha(prior_placement)==seed['sha256'];files.add(prior_placement)
  files.add(ROOT/prior_record['log'])
  files.add(prior.parent/'impl/pnr/synth_natural35_v40.rpt.txt')
 for folder in ['src','rom','constraints','web','sim','docs']:
  files.update(p for p in (ROOT/folder).rglob('*') if p.is_file() and '__pycache__' not in p.parts)
 for name in ['.gitignore','README.md','CHANGELOG.md','Start-Practice.cmd','fpga_v40.gprj','impl/fpga_v40_process_config.json','build_natural35.tcl','android/assets/rhythm-library.json']:
  files.add(ROOT/name)
 for folder in ['src','res','tests','tools','scores','assets']:
  files.update(p for p in (ROOT/'android'/folder).rglob('*') if p.is_file())
 for name in ['AndroidManifest.xml','build-native.ps1','test-native.ps1','build-v32.ps1','README.md','RHYTHM.md','dist/xianyu-native-v1.12.apk','dist/xianyu-native-build.json','dist/xianyu-native-verification.json','build-native/ui-tests/instrumentation.log']:
  files.add(ROOT/'android'/name)
 for name in ['build_touch_menu.py','rebuild_touch_menu_release.py','build_natural35.py','build_touch_performance_pnr.py','gen_touch_menu.py','report_touch_menu.py','package_touch_menu.py','check_touch_menu.py','check_menu_board.py','check_menu_hdmi.py','check_hdmi_composite.py','check_film_led.py','check_ten_touch.py','check_studio_web.py']:
  files.add(ROOT/'tools'/name)
 for name in ['check_mpr_film.py','check_live_tools.py','check_live_netlist.py','make_live_review.py','check_recording.py','check_recording_clients.py','gen_physical_params.py','collect_board_tests.py','check_video_coord_width.py']:files.add(ROOT/'tools'/name)
 for name in ['check_gui_project.py','diagnose_ble_windows.py','summarize_ble_hci.py','make_web_ble_fixture.py']:files.add(ROOT/'tools'/name)
 for name in ['check_practice.py','check_practice_clients.py','check_download_api.py','check_apk_upgrade.py','gen_practice_songs.py','serve_practice.py']:files.add(ROOT/'tools'/name)
 for folder,name,script in extra_proofs:
  files.add(ROOT/'tools'/script)
  files.update(p for p in (ROOT/'sim_out'/folder).iterdir() if p.suffix in ['.json','.log'])
 if 'src/natural35/natural35_synth.v' in changed:files.add(ROOT/'tools/gen_physical_params.py')
 for folder in ['hdmi-composite','video-coord-width','recording','live-tools','physical-params','touch-menu','menu-board','studio-web','film-led','mpr-film','practice','practice-clients']:
  files.update(p for p in (ROOT/'sim_out'/folder).iterdir() if p.suffix in ['.json','.log','.png','.jpg'])
 files.update(p for p in (ROOT/'sim_out/catalog').iterdir() if p.suffix in ['.json','.mid','.bin'])
 files.update(p for p in (ROOT/'sim_out/practice-clients/android-review').iterdir() if p.suffix=='.png')
 for name in ['build-result.json','summary.json']:
  files.add(ROOT/'sim_out/touch-menu-build'/name)
 attempts_path=ROOT/'sim_out/touch-menu-build/attempts.json'
 if attempts_path.exists():
  files.add(attempts_path)
  for attempt in json.loads(attempts_path.read_text())['attempts']:
   record_path=ROOT/attempt['record'];assert sha(record_path)==attempt['sha256'];files.add(record_path)
   for name in ['physical.tcl','physical.log','impl/pnr/synth_natural35_v40.tr','impl/pnr/synth_natural35_v40.rpt.txt']:
    p=record_path.parent/name
    if p.exists():files.add(p)
 interim_path=ROOT/'sim_out/touch-menu-build/interim-delivery.json'
 if interim_path.exists():files.add(interim_path)
 if (ROOT/'sim_out/touch-menu-build/promotion.json').exists():files.add(ROOT/'sim_out/touch-menu-build/promotion.json')
 files.add(ROOT/build['log'])
 for suffix in ['fs','tr','rpt.txt']:
  files.add(ROOT/f'impl/pnr/synth_natural35_v40.{suffix}')
 files.add(ROOT/'impl/gwsynthesis/synth_natural35_v40_syn.rpt.html')
 files.add(ROOT/'impl/gwsynthesis/synth_natural35_v40.vg')
 assert all(p.exists() for p in files)
 assert not any(p.suffix.lower() in ['.keystore','.jks','.p12','.pem'] for p in files),'Signing secrets must stay local'
 manifest={p.relative_to(ROOT).as_posix():sha(p) for p in sorted(files)}
 assert all(manifest[p]==h for p,h in build['inputs'].items())
 stamp=datetime.now().strftime('%Y%m%d-%H%M%S')
 destination=ROOT.parent/'deliverables';destination.mkdir(exist_ok=True)
 archive=destination/f'TouchStudio-HDMI-Fix-46-{stamp}.zip'
 top='TouchStudio-HDMI-Fix-46'
 with zipfile.ZipFile(archive,'x',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
  for p in sorted(files):z.write(p,top+'/'+p.relative_to(ROOT).as_posix())
  z.writestr(top+'/MANIFEST.sha256.json',json.dumps(manifest,indent=2))
 assert all(sha(ROOT/p)==h for p,h in manifest.items()),'Inputs changed while packaging'
 with zipfile.ZipFile(archive) as z:
  assert z.testzip() is None
  for name,digest in manifest.items():assert hashlib.sha256(z.read(top+'/'+name)).hexdigest()==digest
 bitstream=destination/(archive.stem+'.fs')
 with (ROOT/'impl/pnr/synth_natural35_v40.fs').open('rb') as source,bitstream.open('xb') as output:shutil.copyfileobj(source,output)
 assert sha(bitstream)==build['bitstream_sha256']
 apk=destination/(archive.stem+'-Android-1.12.apk')
 with (ROOT/'android/dist/xianyu-native-v1.12.apk').open('rb') as source,apk.open('xb') as output:shutil.copyfileobj(source,output)
 assert sha(apk)==app_build['apk_sha256']
 record={'archive':str(archive),'archive_sha256':sha(archive),'bitstream':str(bitstream),'apk':str(apk),'apk_sha256':sha(apk),'files':len(manifest),'bitstream_sha256':build['bitstream_sha256'],'qualified':True,'hardware_tested':False}
 (ROOT/'sim_out/touch-menu-build/delivery.json').write_text(json.dumps(record,indent=2))
 (destination/(archive.stem+'.json')).write_text(json.dumps(record,indent=2))
 print(json.dumps(record,indent=2))

if __name__=='__main__':main()
