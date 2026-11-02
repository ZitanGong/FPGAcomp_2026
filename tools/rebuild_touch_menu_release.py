"""Rebuild the released synthesis and physical options.

The historical synthesis TCL is retained byte-for-byte for build provenance.
The physical helper applies the released options to its exact fresh netlist.
No device programming is performed.
"""
from pathlib import Path
import argparse,json,subprocess,sys

ROOT=Path(__file__).resolve().parents[1]
PHYSICAL_OPTIONS={'place': 3, 'route': 0, 'replicate': 1, 'maxfan': 25, 'clock_order': 0, 'split_ram': 0}

def run(script,*args,capture=False):
 result=subprocess.run([sys.executable,str(ROOT/'tools'/script),*map(str,args)],cwd=ROOT,check=True,
  text=True,stdout=subprocess.PIPE if capture else None)
 if capture:print(result.stdout,flush=True)
 return result

def main():
 argparse.ArgumentParser(description=__doc__).parse_args()
 run('build_touch_menu.py','--syn-only')
 run('check_live_netlist.py')
 # Use this child's returned directory, not a global directory difference:
 # another isolated physical trial may finish while this build is running.
 physical=run('try_touch_menu_physical.py','--place',PHYSICAL_OPTIONS['place'],'--route',PHYSICAL_OPTIONS['route'],
  '--replicate',PHYSICAL_OPTIONS['replicate'],'--maxfan',PHYSICAL_OPTIONS['maxfan'],
  '--clock-order',PHYSICAL_OPTIONS['clock_order'],'--split-ram',PHYSICAL_OPTIONS.get('split_ram',1),capture=True)
 directory=json.loads(physical.stdout)['directory']
 result=ROOT/directory/'pnr-result.json'
 record=json.loads(result.read_text())
 assert record['qualified'],'Physical build did not meet timing; original exported files are retained'
 run('try_touch_menu_physical.py','--adopt',result)
 run('report_touch_menu.py')
 print('Timing-qualified output: impl/pnr/synth_natural35_v40.fs')

if __name__=='__main__':main()
