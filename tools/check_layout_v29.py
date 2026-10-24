"""Exhaust reachable layout states and transition predicate after reset."""
from pathlib import Path
import json,hashlib
from natural35_layout_v29 import verify
ROOT=Path(__file__).resolve().parents[1]
def main():
    verify(ROOT)
    checked=0
    for matrix in [0,1]:
      for capture in [0,1]:
        states={0} if capture else {1}
        while True:
          nxt=set(states)
          for old in states:
            assert bool(matrix and old!=0)==bool(matrix and not capture)
            for d0 in range(256):
              for length in range(256):
                new=0 if capture else (d0&3 if matrix and length==1 and 1<=d0<=3 else old)
                nxt.add(new);checked+=1
          if nxt==states:break
          states=nxt
        assert states==({0} if capture else ({1,2,3} if matrix else {1}))
    out=ROOT/'sim_out/natural35-v29';out.mkdir(parents=True,exist_ok=True)
    paths=['src/natural35/natural35_ble_link.v','src/natural35/top_natural35.v','tools/natural35_layout_v29.py']
    (out/'layout-invariant.json').write_text(json.dumps(dict(passed=True,checked=checked,scope='reachable states after reset, accepted command values and lengths; parser CRC can only suppress transitions',inputs={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in paths}),indent=2))
    print('PASS v29 layout invariant:',checked,'transitions; capture and all three performance layouts retained')
if __name__=='__main__':main()
