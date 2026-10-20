"""v16 regression without rewriting historical v15 evidence."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch-performance-v16'
OUT=ROOT/'docs/validation/touch-performance-v16'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
PRIM=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')


def run(name,bench,top=None,params=(),extra=()):
    image=RAW/f'{name}.vvp'
    sources=list((ROOT/'src').rglob('*.v'))
    cmd=[ICARUS/'iverilog.exe','-g2012','-s',top or name,*params,'-o',image,
         *sources,PRIM,ROOT/'sim/mpr_model.sv',*extra,bench]
    for phase,command in [('compile',cmd),('replay',[ICARUS/'vvp.exe',image])]:
        with (OUT/f'{name}-{phase}.log').open('w',encoding='utf-8') as log:
            subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    lines=(OUT/f'{name}-replay.log').read_text(encoding='utf-8')
    assert 'PASS ' in lines and 'FATAL' not in lines,name
    result=next(s for s in lines.splitlines() if s.startswith('PASS '))
    print(name+': '+result,flush=True)
    return result


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--group',choices=['input','audio','raw','tracks','legacy','all'],default='all')
    args=parser.parse_args()
    RAW.mkdir(parents=True,exist_ok=True);OUT.mkdir(parents=True,exist_ok=True)
    sources={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
             for p in (ROOT/'src').rglob('*.v')}
    tests={}
    if args.group in ['tracks','all']:
        text=(ROOT/'sim/tb_touch_patch_tracks.sv').read_text(encoding='utf-8')
        assert 'touch_patch_tracks dut(' in text
        text=text.replace('touch_patch_tracks dut(','touch_patch_tracks #(.PIPELINED(1)) dut(')
        bench=RAW/'tb_tracks_pipeline.sv';bench.write_text(text,encoding='utf-8')
        tests['tb_tracks_pipeline']=run('tb_tracks_pipeline',bench,top='tb_touch_patch_tracks',params=['-Ptb_touch_patch_tracks.CASES=2899'])
    if args.group in ['input','all']:
        for name in ['tb_touch_patch_input','tb_touch_patch_snapshot','tb_touch_patch_commit','tb_touch_patch_frontend']:
            text=(ROOT/f'sim/{name}.sv').read_text(encoding='utf-8')
            if name=='tb_touch_patch_frontend':
                assert '#(.CLK_HZ(5250000))' in text
                text=text.replace('#(.CLK_HZ(5250000))','#(.CLK_HZ(5250000),.PIPELINED_READ(1))')
                params=['-Ptb_touch_patch_frontend.CASES=2910']
            else:
                assert '#(.CLK_HZ(' in text
                text=text.replace('#(.CLK_HZ(','#(.PIPELINED_READ(1),.CLK_HZ(')
                params=[]
            bench=RAW/f'{name}-pipelined.sv';bench.write_text(text,encoding='utf-8')
            tests[name]=run(name,bench,params=params)
        # Coherent scanner bank mode also needs negative/positive recalibration.
        tests['tb_input_coherent']=run('tb_input_coherent',RAW/'tb_touch_patch_input-pipelined.sv',
            top='tb_touch_patch_input',params=['-Ptb_touch_patch_input.COHERENT_RAW=1'])
    if args.group in ['audio','all']:
        refs=[]
        git=['git','-c','safe.directory='+ROOT.as_posix()]
        for name in ['piano_bank','mix21','strike_gain','adsr','div16']:
            old=subprocess.check_output(git+['show',f'7e5ff10:src/synth/{name}.v'],cwd=ROOT)
            assert old.replace(b'\r\n',b'\n')==(ROOT/f'src/synth/{name}.v').read_bytes().replace(b'\r\n',b'\n'),('Shared reference engine changed',name)
        for name in ['voice','sine_rom','synth21']:
            data=subprocess.check_output(git+['show',f'7e5ff10:src/synth/{name}.v'],cwd=ROOT).decode('utf-8')
            data=data.replace('module '+name+' ','module reference_'+name+' ')
            if name=='synth21':data=data.replace('voice #(','reference_voice #(')
            if name=='voice':data=data.replace('sine_rom #(','reference_sine_rom #(')
            path=RAW/f'reference_{name}.v';path.write_text(data,encoding='utf-8');refs.append(path)
        tests['tb_touch_performance_audio']=run('tb_touch_performance_audio',ROOT/'sim/tb_touch_performance_audio.sv',extra=refs)
    if args.group in ['raw','all']:
        vectors=(ROOT/'sim_out/touch-patches-v15/frontend-vectors.hex').read_text(encoding='ascii').splitlines()
        assert len(vectors)==2910
        selected=[vectors[trial*97+frame] for trial in range(30) for frame in [0,1,49,96]]
        (RAW/'raw-audio-vectors.hex').write_text('\n'.join(selected)+'\n',encoding='ascii')
        tests['tb_touch_performance_raw']=run('tb_touch_performance_raw',ROOT/'sim/tb_touch_performance_raw.sv')
    if args.group in ['legacy','all']:
        for name in ['tb_touch_mapper_math','tb_touch_piano_health','tb_touch_capture','tb_touch_audio_handoff','tb_web_audio_top']:
            tests[name]=run(name,ROOT/f'sim/{name}.sv')
    (OUT/f'{args.group}-check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,
        tests=tests,source_sha256=sources),indent=2)+'\n',encoding='utf-8')


if __name__=='__main__':main()
