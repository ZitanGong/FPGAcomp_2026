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
 # GUI settings must match the released physical run, whose overrides are
 # intentionally separate from the frozen synthesis TCL.
 options=build.get('physical_options',{'place':4,'route':0,'replicate':0})
 cfg=json.loads((ROOT/'impl/fpga_v40_process_config.json').read_text())
 assert cfg['Place_Option']==str(options['place']) and cfg['Route_Option']==str(options['route'])
 assert cfg['Route_Maxfan']==str(options.get('maxfan',25))
 assert cfg['Replicate_Resources'] is bool(options.get('replicate',0))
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
 assert set(film)=={'tb_audio_prefetch','tb_film_frontend','tb_touch_velocity_tracks','tb_keyboard_led42','tb_voice_control_pipeline','tb_video_timing_pipeline','tb_rub_pipeline','tb_delay_controls_pipeline'}
 for record in film.values():check(record)
 sensor=json.loads((ROOT/'sim_out/mpr-film/result.json').read_text())
 assert set(sensor)=={'tb_touch_scan_film0','tb_touch_scan_film1'}
 for record in sensor.values():check(record)
 check(json.loads((ROOT/'sim_out/touch-menu/hdmi-result.json').read_text()))
 check(json.loads((ROOT/'sim_out/studio-web/result.json').read_text()))
 check(json.loads((ROOT/'sim_out/practice/result.json').read_text()))
 check(json.loads((ROOT/'sim_out/practice-clients/result.json').read_text()))
 check(json.loads((ROOT/'sim_out/practice-clients/download-api.json').read_text()))
 upgrade=json.loads((ROOT/'sim_out/practice-clients/apk-upgrade.json').read_text(encoding='utf-8-sig'));check(upgrade);assert upgrade['same_signer']
 app_build=json.loads((ROOT/'android/dist/xianyu-native-build.json').read_text(encoding='utf-8-sig'))
 app_test=json.loads((ROOT/'android/dist/xianyu-native-verification.json').read_text(encoding='utf-8-sig'))
 assert app_build['passed'] and app_test['passed'] and app_test['emulator_tested']
 assert sha(ROOT/'android/dist/xianyu-native-v1.8.apk')==app_build['apk_sha256']==app_test['apk_sha256']
 for inputs in [app_build['source_sha256'],app_test['inputs']]:
  for name,digest in inputs.items():assert sha(ROOT/'android'/name)==digest,('Android input changed',name)

 files=set()
 if build.get('physical_script'):
  script=ROOT/build['physical_script'];assert sha(script)==build['physical_script_sha256']
  files.add(script);files.add(ROOT/'tools/try_touch_menu_physical.py')
  files.add(ROOT/build['directory']/'pnr-result.json')
  for name in ['synth_natural35_v40.vg','synthesis-proof.json','synthesis.log']:
   files.add(ROOT/build['directory']/name)
  synthesis=json.loads((ROOT/build['directory']/'synthesis-proof.json').read_text())
  if synthesis.get('synthesis_origin'):
   origin=synthesis['synthesis_origin'];record_path=ROOT/origin['record']
   assert sha(record_path)==origin['sha256']
   original=json.loads(record_path.read_text())
   assert original['source_unchanged'] and original['inputs']==build['inputs'] and original['netlist_sha256']==build['netlist_sha256']
   files.add(record_path);files.add(ROOT/synthesis['log'])
 if build.get('incremental_pnr'):
  previous=ROOT/build['incremental_pnr']['path']
  assert sha(previous)==build['incremental_pnr']['sha256']
  files.add(previous)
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
 for name in ['AndroidManifest.xml','build-native.ps1','test-native.ps1','build-v32.ps1','README.md','RHYTHM.md','dist/xianyu-native-v1.8.apk','dist/xianyu-native-build.json','dist/xianyu-native-verification.json','build-native/ui-tests/instrumentation.log']:
  files.add(ROOT/'android'/name)
 for name in ['build_touch_menu.py','rebuild_touch_menu_release.py','build_natural35.py','build_touch_performance_pnr.py','gen_touch_menu.py','report_touch_menu.py','package_touch_menu.py','check_touch_menu.py','check_menu_board.py','check_menu_hdmi.py','check_film_led.py','check_ten_touch.py','check_studio_web.py']:
  files.add(ROOT/'tools'/name)
 files.add(ROOT/'tools/check_mpr_film.py')
 for name in ['check_gui_project.py','diagnose_ble_windows.py','summarize_ble_hci.py','make_web_ble_fixture.py']:files.add(ROOT/'tools'/name)
 for name in ['check_practice.py','check_practice_clients.py','check_download_api.py','gen_practice_songs.py','serve_practice.py']:files.add(ROOT/'tools'/name)
 for folder in ['touch-menu','menu-board','studio-web','film-led','mpr-film','practice','practice-clients']:
  files.update(p for p in (ROOT/'sim_out'/folder).iterdir() if p.suffix in ['.json','.log','.png','.jpg'])
 files.update(p for p in (ROOT/'sim_out/catalog').iterdir() if p.suffix in ['.json','.mid','.bin'])
 files.update(p for p in (ROOT/'sim_out/practice-clients/android-review').iterdir() if p.suffix=='.png')
 for name in ['build-result.json','summary.json']:
  files.add(ROOT/'sim_out/touch-menu-build'/name)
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
 archive=destination/f'TouchStudio-Practice-42-{stamp}.zip'
 top='TouchStudio-Practice-42'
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
 apk=destination/(archive.stem+'-Android-1.8.apk')
 with (ROOT/'android/dist/xianyu-native-v1.8.apk').open('rb') as source,apk.open('xb') as output:shutil.copyfileobj(source,output)
 assert sha(apk)==app_build['apk_sha256']
 record={'archive':str(archive),'archive_sha256':sha(archive),'bitstream':str(bitstream),'apk':str(apk),'apk_sha256':sha(apk),'files':len(manifest),'bitstream_sha256':build['bitstream_sha256'],'qualified':True,'hardware_tested':False}
 (ROOT/'sim_out/touch-menu-build/delivery.json').write_text(json.dumps(record,indent=2))
 (destination/(archive.stem+'.json')).write_text(json.dumps(record,indent=2))
 print(json.dumps(record,indent=2))

if __name__=='__main__':main()
