"""Actual UART style and source handoff test with B5 continuously held."""
import hashlib
import json
import subprocess
from check_touch_performance_v16 import ROOT, RAW, OUT, run


def main():
    RAW.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    sources={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
             for p in (ROOT/'src').rglob('*.v')}
    git_root=next(p for p in [ROOT,*ROOT.parents] if (p/'.git').exists())
    refs=[]
    for name in ['voice','sine_rom','synth21']:
        data=subprocess.check_output(['git','-c','safe.directory='+git_root.as_posix(),
            'show',f'7e5ff10:src/synth/{name}.v'],cwd=ROOT).decode('utf-8')
        data=data.replace('module '+name+' ','module reference_'+name+' ')
        if name=='synth21':data=data.replace('voice #(','reference_voice #(')
        if name=='voice':data=data.replace('sine_rom #(','reference_sine_rom #(')
        path=RAW/f'held_reference_{name}.v';path.write_text(data,encoding='utf-8');refs.append(path)
    bench=ROOT/'sim/tb_touch_performance_held.sv'
    result=run('tb_touch_style_held',bench,extra=refs)
    record=dict(passed=True,hardware_tested=False,result=result,source_sha256=sources,
                bench_sha256=hashlib.sha256(bench.read_bytes()).hexdigest())
    (OUT/'held-style-check.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')


if __name__=='__main__':main()
