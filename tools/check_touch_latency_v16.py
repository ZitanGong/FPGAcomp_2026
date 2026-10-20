"""Replay the existing v16 latency benches; write local diagnostic results only."""
import argparse
import hashlib
import json
import re
import subprocess
from check_touch_performance_v16 import ROOT, RAW, ICARUS, PRIM

OUT=RAW/'latency'


def run(name, bench, top, arguments=()):
    image=OUT/f'{name}.vvp'
    command=[ICARUS/'iverilog.exe','-g2012','-s',top,'-o',image,
             *list((ROOT/'src').rglob('*.v')),PRIM,bench]
    with (OUT/f'{name}-compile.log').open('w',encoding='utf-8') as log:
        subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    results=[]
    for label,args in arguments or [(name,[])]:
        with (OUT/f'{label}-replay.log').open('w',encoding='utf-8') as log:
            subprocess.run([str(ICARUS/'vvp.exe'),str(image),*args],cwd=ROOT,
                           stdout=log,stderr=subprocess.STDOUT,check=True)
        results.append((OUT/f'{label}-replay.log').read_text(encoding='utf-8'))
    return results


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--group',choices=['all','audio','frontend'],default='all')
    args=parser.parse_args();OUT.mkdir(parents=True,exist_ok=True)
    summary=dict(hardware_measured=False,clock_hz=52500000,
        source_sha256={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
                       for p in (ROOT/'src').rglob('*.v')},bench_sha256={})
    if args.group in ['all','frontend']:
        fixtures=ROOT/'sim_out/touch-patches-v15'
        for name in ['calibration-vectors.hex','frontend-vectors.hex']:
            if not (fixtures/name).exists():
                raise SystemExit('Missing private replay fixture: '+str(fixtures/name)+
                    '. See docs/touch-latency-v16.md; --group audio needs no captures.')
        rows=(fixtures/'frontend-vectors.hex').read_text(encoding='ascii').splitlines()
        assert len(rows)==2910
        (fixtures/'gate-frontend-vectors.hex').write_text(
            '\n'.join(rows[trial*97+i] for trial in range(30) for i in range(3))+'\n',encoding='ascii')
        bench=ROOT/'sim/tb_latency_frontend.sv'
        log=run('latency-frontend',bench,'tb_latency_frontend')[0]
        values=[int(n) for _,n in re.findall(r'LATENCY (\d+) (\d+)',log)]
        assert len(values)==90 and 'PASS actual ' in log
        summary['frontend']=dict(samples=90,min_cycles=min(values),max_cycles=max(values),
            min_us=min(values)/52.5,mean_us=sum(values)/len(values)/52.5,max_us=max(values)/52.5,
            scope='Idle frontend fresh commit to notes done; no sensor, I2C or busy queue')
        summary['bench_sha256'][bench.name]=hashlib.sha256(bench.read_bytes()).hexdigest()
        print('frontend:',json.dumps(summary['frontend']),flush=True)
    if args.group in ['all','audio']:
        cases=[(f'latency-audio-s{s}-n{n}-p{p}',[f'+STYLE={s}',f'+NOTE={n}',f'+PHASE={p}'])
               for s in range(4) for n in [4,11,17] for p in [940,976]]
        bench=ROOT/'sim/tb_latency_audio.sv'
        rows=[]
        for log in run('latency-audio',bench,'tb_latency_audio',cases):
            m=re.search(r'LATENCY_AUDIO (\d+) (\d+) (\d+) ([\d.]+) ([\d.]+)',log)
            assert m,log
            rows.append(dict(style=int(m[1]),note=int(m[2]),phase=int(m[3]),
                pcm_us=float(m[4]),i2s_us=float(m[5])))
        summary['audio']=dict(samples=len(rows),min_us=min(r['i2s_us'] for r in rows),
            max_us=max(r['i2s_us'] for r in rows),cases=rows,
            scope='Audio core gate to first decoded nonzero I2S word; not audible onset or analog output')
        summary['bench_sha256'][bench.name]=hashlib.sha256(bench.read_bytes()).hexdigest()
        print('audio:',json.dumps({k:v for k,v in summary['audio'].items() if k!='cases'}),flush=True)
    (OUT/f'packaged-{args.group}-check.json').write_text(json.dumps(summary,indent=2)+'\n',encoding='utf-8')


if __name__=='__main__':main()
