"""Persist control, scheduling and exact arithmetic regression evidence."""
from pathlib import Path
import subprocess,hashlib,json,sys
import fast_natural35_config
import fast_lut_sim
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/natural35-v22/control';BIN=ROOT.parents[1]/'tmp/iverilog12/app/bin'
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    groups={
      'extra_config':['src/natural35/natural35_extra_config_rom.v'],
      'mix_extra':['src/natural35/natural38_mix.v','src/natural35/natural35_mix.v'],
      'score':['src/natural35/natural35_score_player.v'],
      'extra':['src/natural35/natural35_extra_synth.v','src/natural35/natural35_extra_piano_bank.v','src/natural35/natural35_extra_config_rom.v','src/natural35/natural35_voice.v','src/natural35/natural35_wave_pair.v','src/natural35/natural35_wave_rom.v','src/natural35/natural35_adsr.v','src/natural35/natural35_divbank.v','src/synth/div16.v'],
      'layout':['src/natural35/natural35_layout_adapter.v','src/natural35/natural35_keymap.v'],
      'hdmi':['src/natural35/natural35_grid_hdmi.v'],
      'meter':['src/natural35/natural35_peak_meter.v','src/natural35/natural35_meter_hdmi.v'],
      'activity':['src/natural35/natural35_activity.v'],
      'mapping':['src/natural35/natural35_keymap.v','src/natural35/natural35_expression.v'],
      'warp':['src/natural35/natural35_expression.v'],
      'divbank':['src/natural35/natural35_divbank.v','src/synth/div16.v'],
      'adsr':['src/natural35/natural35_divbank.v','src/natural35/natural35_adsr.v','src/synth/adsr.v','src/synth/div16.v'],
      'piano_schedule':['src/natural35/natural35_piano_bank.v',str(fast_natural35_config.verified_model().relative_to(ROOT)),'src/synth/piano_modal.v'],
      'mix':['src/natural35/natural35_mix.v']}
    groups['voice_exact']=['src/natural35/natural35_voice.v','src/natural35/natural35_wave_rom.v','src/natural35/natural35_adsr.v','src/natural35/natural35_divbank.v','src/synth/voice.v','src/synth/sine_rom.v','src/synth/adsr.v','src/synth/div16.v']
    selected=set(sys.argv[1:]);previous=json.loads((OUT/'result.json').read_text()) if selected and (OUT/'result.json').exists() else {}
    for group in ['extra_config','extra']:
        groups[group].append(fast_lut_sim.verified_library().relative_to(ROOT).as_posix())
    inputs=previous.get('inputs',{});logs=previous.get('logs',{})
    for p in ['rom/song_normal_full.hex','rom/natural35_extra_piano.hex','rom/natural35_extra_fcw.hex','rom/natural35_layout_y.hex','rom/natural35_y_pitch.hex','rom/expression_position_v19.hex','rom/expression_octave_v19.hex','rom/natural35_meter_threshold.hex']:
        inputs[p]=hashlib.sha256((ROOT/p).read_bytes()).hexdigest()
    for name,files in groups.items():
        if selected and name not in selected:continue
        top='tb_natural35_'+name;files.append('sim/'+top+'.sv')
        for p in files:inputs[p]=hashlib.sha256((ROOT/p).read_bytes()).hexdigest()
        image=OUT/(name+'.vvp')
        for stage,cmd in [('compile',[BIN/'iverilog.exe','-g2012','-s',top,'-o',image,*files]),('run',[BIN/'vvp.exe','-i',image])]:
            with (OUT/(name+'-'+stage+'.log')).open('w') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        logs[name]=(OUT/(name+'-run.log')).read_text();assert 'PASS natural35' in logs[name]
        print(logs[name],flush=True)
    assert all(hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h for p,h in inputs.items())
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=inputs,logs=logs),indent=2))
if __name__=='__main__':main()
