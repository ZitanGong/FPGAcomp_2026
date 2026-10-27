"""Cycle-equivalence checks for timing edits, against the pre-change commit."""
from pathlib import Path
import hashlib,json,os,shutil,subprocess

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/reverb-structural'
BASE='d1030dd17efc9f7eb883c0d74e46ccbfffadb84e'

def tool(name):
    folder=os.environ.get('IVERILOG_BIN')
    value=shutil.which(str(Path(folder)/name) if folder else name)
    if not value:raise RuntimeError('Set IVERILOG_BIN to the Icarus bin directory')
    return value

def old(path):
    return subprocess.check_output(['git','show',BASE+':'+path],cwd=ROOT).decode('utf-8').replace('\r\n','\n')

def main():
    OUT.mkdir(parents=True,exist_ok=True)
    modules={
        'natural38_mix':'src/natural35/natural38_mix.v',
        'touch_glide':'src/touch/touch_glide.v',
        'touch_patch_detector':'src/touch/touch_patch_detector.v',
        'touch_patch_tracks':'src/touch/touch_patch_tracks.v',
        'dvi_tx_tmds_enc':'src/hdmi/dvi-tx/dvi_tx_tmds_enc.v'}
    references={}
    for module,path in modules.items():
        p=OUT/(module+'_reference.v')
        p.write_text(old(path).replace('module '+module,'module '+module+'_reference',1),encoding='utf-8')
        references[module]=p
    voice=ROOT/'src/natural35/natural35_voice.v'
    assert voice.read_text(encoding='utf-8').replace('(* syn_preserve=1,syn_keep=1 *) ','')==old('src/natural35/natural35_voice.v')
    cases=[
        ('tb_pipeline_arithmetic',['natural38_mix','touch_glide'],'tb_reverb_pipeline_arithmetic.sv'),
        ('tb_detector_pipeline',['touch_patch_detector'],'tb_reverb_detector_pipeline.sv'),
        ('tb_tracks_cache',['touch_patch_tracks'],'tb_reverb_track_cache.sv'),
        ('tb_tmds_equivalence',['dvi_tx_tmds_enc'],'tb_reverb_tmds_equivalence.sv')]
    paths=[ROOT/p for p in modules.values()]+[voice,ROOT/'src/touch/touch_patch_cover.v',ROOT/'src/touch/touch_patch_tables.vh']
    paths += [ROOT/'sim'/bench for _,_,bench in cases]
    sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
    frozen={p.relative_to(ROOT).as_posix():sha(p) for p in paths}
    logs={}
    for top,names,bench in cases:
        files=[ROOT/modules[n] for n in names]+[references[n] for n in names]+[ROOT/'sim'/bench]
        if top=='tb_detector_pipeline':files.insert(0,ROOT/'src/touch/touch_patch_cover.v')
        image=OUT/(top+'.vvp')
        commands=[('compile',[tool('iverilog'),'-g2012','-s',top,'-o',image,*files]),('run',[tool('vvp'),image])]
        for stage,args in commands:
            p=subprocess.run(list(map(str,args)),cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
            (OUT/(top+'-'+stage+'.log')).write_text(p.stdout,encoding='utf-8')
            if p.returncode or (stage=='run' and ('PASS' not in p.stdout or 'FATAL' in p.stdout)):raise RuntimeError(p.stdout)
        logs[top]=p.stdout
        print(p.stdout,flush=True)
    assert frozen=={p.relative_to(ROOT).as_posix():sha(p) for p in paths}
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,baseline_commit=BASE,inputs=frozen,
        voice_synthesis_attributes_only=True,logs=logs),indent=2),encoding='utf-8')

if __name__=='__main__':main()
