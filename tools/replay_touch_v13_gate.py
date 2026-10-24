"""Replay the archived actual v13 synthesized mapper to reproduce the mismatch.

Requires the vendor primitive simulation library and Icarus. The compressed
netlist is this project's generated logic, not a vendor simulation library.
"""
import gzip
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch_dataset_20261019'
OUT=ROOT/'docs/validation/touch-dataset-20261019'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
PRIM=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')


def main():
    RAW.mkdir(parents=True,exist_ok=True)
    net=gzip.decompress((OUT/'v13-touch-piano-netlist.v.gz').read_bytes())
    evidence=json.loads((OUT/'evidence.json').read_text(encoding='utf-8'))
    assert hashlib.sha256(net).hexdigest()==evidence['original_synthesized_module_sha256']
    (RAW/'touch_piano_gate.v').write_bytes(net)
    shutil.copyfile(OUT/'gate_vectors.hex',RAW/'gate_vectors.hex')
    ref=subprocess.check_output(['git','-c',f'safe.directory={ROOT.as_posix()}',
        'show','65fb993:src/touch/touch_piano.v'],cwd=ROOT).decode('utf-8')
    (RAW/'touch_piano_ref.v').write_text(ref.replace('module touch_piano #','module touch_piano_ref #',1),encoding='utf-8')
    image=RAW/'v13-reproduce.vvp'
    for name,cmd in [('v13-reproduce-compile',[ICARUS/'iverilog.exe','-g2012','-s','tb_touch_gate_replay',
         '-o',image,ROOT/'sim/tb_touch_gate_replay.sv',RAW/'touch_piano_gate.v',RAW/'touch_piano_ref.v',PRIM]),
         ('v13-reproduce',[ICARUS/'vvp.exe',image])]:
        with (OUT/f'{name}.log').open('w',encoding='utf-8') as f:
            subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=f,stderr=subprocess.STDOUT,check=True)
    log=(OUT/'v13-reproduce.log').read_text(encoding='utf-8')
    assert 'case=1 gate_count=4 rtl_count=1' in log
    assert 'case=2 gate_count=3 rtl_count=1' in log
    print(log.strip())


if __name__=='__main__':main()
