"""Compare production RTL with an integer model; measure decay, not board audio."""
from pathlib import Path
import hashlib
import json
import math
import os
import random
import shutil
import subprocess
import argparse
from check_reverb import Room

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'sim_out/reverb-controls'
FS = 52500000 / 1024


def executable(name):
    folder = os.environ.get('IVERILOG_BIN')
    found = shutil.which(str(Path(folder) / name) if folder else name)
    if not found:
        raise RuntimeError('Set IVERILOG_BIN to the installed Icarus bin directory')
    return found


def t20(samples):
    energy = sum(v*v for v in samples)
    total = energy
    assert total > 0
    a = b = None
    for i, v in enumerate(samples):
        db = 10 * math.log10(max(energy, 1) / total)
        if a is None and db <= -5:
            a = i
        if db <= -25:
            b = i
            break
        energy -= v*v
    assert a is not None and b is not None
    return 3 * (b-a) / FS


def main():
    global OUT
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--rtl',type=Path,default=ROOT/'src/natural35/room_reverb.v')
    ap.add_argument('--out',type=Path,default=OUT)
    args=ap.parse_args()
    OUT=args.out.resolve()
    OUT.mkdir(parents=True, exist_ok=True)
    model = Room()
    count = 0
    metrics = []
    rng = random.Random(20261026)
    with (OUT/'vectors.txt').open('w', encoding='ascii') as f:
        def put(x, en=1, wet=8192, decay=2, damping=1, reset=0):
            nonlocal model, count
            if reset:
                model = Room()
            y = model.step(x, en, wet, decay, damping)
            f.write(f'{reset} {en} {wet} {x} {y} {int(model.active)} {model.wet} {decay} {damping}\n')
            count += 1
            return y

        for decay, seconds in enumerate((2, 3, 4, 6)):
            put(0, decay=decay, reset=1)
            for _ in range(600):
                put(0, decay=decay)
            ir = [put(24000 if i == 0 else 0, decay=decay)
                  for i in range(round(seconds*FS))]
            assert not any(ir[1:1559]) and ir[1559] != 0
            assert not any(ir[-20000:]), 'persistent idle noise'
            metrics.append(dict(decay=decay,estimated_t60_from_t20=round(t20(ir[1:]), 3),
                                first_reflection_ms=1559/FS*1000,
                                tail_peak=max(map(abs,ir[1:]))))
        assert all(a['estimated_t60_from_t20'] < b['estimated_t60_from_t20']
                   for a,b in zip(metrics, metrics[1:])), 'decay not monotonic'

        # Every damping/decay combination, polarity, full-scale and live changes.
        for damping in range(3):
            put(0, damping=damping, reset=1)
            for i in range(24000):
                x = (32767 if i<3000 else -32768 if i<6000 else
                     rng.randrange(-32768,32768) if i<16000 else 0)
                put(x, en=int(i<20000), wet=(i*23)%65536,
                    decay=(i//2000)%4, damping=damping)
            put(0, en=0, damping=damping, reset=1)
            for _ in range(4000):
                assert put(0,damping=damping)==0, 'old RAM replayed after reset'
        put(0,en=0,reset=1)
        for i in range(2000):
            x=rng.randrange(-32768,32768)
            assert put(x,en=0,decay=i%4,damping=i%3)==x

    source=(ROOT/'sim/tb_room_reverb.sv').read_text(encoding='utf-8')
    source=source.replace('module tb_room_reverb;',
                          'module tb_room_reverb; reg[1:0]decay,damping; integer dc,dm;')
    source=source.replace("level,2'd0,2'd1,,)", 'level,decay,damping,,)')
    source=source.replace('sim_out/reverb/vectors.txt',(OUT/'vectors.txt').relative_to(ROOT).as_posix())
    source=source.replace('%d %d %d %d %d %d %d\\n",r,e,w,v,expected,al,wl',
                          '%d %d %d %d %d %d %d %d %d\\n",r,e,w,v,expected,al,wl,dc,dm')
    source=source.replace('rc!=7','rc!=9').replace('en=e;wet=w;x=v;iv=1;',
                                                'en=e;wet=w;x=v;decay=dc;damping=dm;iv=1;')
    source=source.replace('#100000000;', '#500000000;')
    (OUT/'tb.sv').write_text(source,encoding='utf-8')
    files=[args.rtl.resolve(), OUT/'tb.sv']
    frozen={str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
    for stage,command in [('compile',[executable('iverilog'),'-g2012','-s','tb_room_reverb',
                                      '-o',OUT/'test.vvp',*files]),
                           ('run',[executable('vvp'),OUT/'test.vvp'])]:
        with (OUT/(stage+'.log')).open('w',encoding='utf-8') as log:
            subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/'run.log').read_text(encoding='utf-8')
    assert 'PASS room reverb' in log
    assert all(hashlib.sha256(Path(p).read_bytes()).hexdigest()==h for p,h in frozen.items())
    result=dict(passed=True,hardware_tested=False,samples=count,decay_measurements=metrics,
                t20_method='Schroeder energy decay -5 to -25 dB, extrapolated x3; mono broadband integer impulse response',
                inputs=frozen,log=log)
    (OUT/'result.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
    print(json.dumps(result,indent=2))


if __name__=='__main__':
    main()
