"""Rebuild the released flow: synthesis, place 4 / route 0 / replication on.

The historical synthesis TCL is retained byte-for-byte for build provenance.
The physical helper applies the released options to its exact fresh netlist.
No device programming is performed.
"""
from pathlib import Path
import argparse,json,subprocess,sys

ROOT=Path(__file__).resolve().parents[1]
PHYSICAL_OPTIONS={'place':4,'route':0,'replicate':1}

def run(script,*args):
 subprocess.run([sys.executable,str(ROOT/'tools'/script),*map(str,args)],cwd=ROOT,check=True)

def main():
 argparse.ArgumentParser(description=__doc__).parse_args()
 run('build_touch_menu.py','--syn-only')
 before=set((ROOT/'sim_out').glob('physical-final-*'))
 run('try_touch_menu_physical.py','--place',PHYSICAL_OPTIONS['place'],'--route',PHYSICAL_OPTIONS['route'],'--replicate',PHYSICAL_OPTIONS['replicate'])
 created=set((ROOT/'sim_out').glob('physical-final-*'))-before
 assert len(created)==1,'Expected exactly one physical result'
 result=created.pop()/'pnr-result.json'
 record=json.loads(result.read_text())
 assert record['qualified'],'Physical build did not meet timing; original exported files are retained'
 run('try_touch_menu_physical.py','--adopt',result)
 run('report_touch_menu.py')
 print('Timing-qualified output: impl/pnr/synth_natural35_v40.fs')

if __name__=='__main__':main()
