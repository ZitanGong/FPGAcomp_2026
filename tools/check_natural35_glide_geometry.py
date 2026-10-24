"""Exhaustive integer geometry check; complements, not replaces, RTL tests."""
from pathlib import Path
import hashlib,json
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/natural35-v22'

def main():
    xp=np.clip(np.array([int(x,16) for x in (ROOT/'rom/expression_position_v19.hex').read_text().split()])-128,0,1408)
    yp=np.array([int(x,16) for x in (ROOT/'rom/natural35_y_pitch.hex').read_text().split()])[:576]
    semis=[0,2,4,5,7,9,11];checked=0;minimum_den=9999
    for axis,positions in enumerate([xp,yp]):
        for start,a0 in enumerate(positions):
            if axis:
                row=0 if start<116 else 1 if start<231 else 2 if start<346 else 3 if start<461 else 4
                centre=(4-row)*1536;before=after=1536;limit=6144
            else:
                col=start*7//1024;centre=semis[col]*128;limit=1408
                before=128 if col in (0,3) else 256
                after=128 if col in (2,6) else 256
            lower,upper=centre-before,centre+after
            dp,dm=upper-a0,a0-lower
            assert dp>0 and dm>0
            minimum_den=min(minimum_den,int(dp),int(dm))
            offset=positions-a0
            warped=np.where(offset>=0,centre+offset*after//dp,centre-(-offset)*before//dm)
            result=np.clip(np.where((positions<=lower)|(positions>=upper),positions,warped),0,limit)
            assert result[start]==centre,(axis,start)
            assert np.all(np.diff(result)<=0) if axis else np.all(np.diff(result)>=0),(axis,start)
            for boundary in [lower,upper]:
                assert np.all(result[positions==boundary]==boundary),(axis,start,boundary)
            checked+=len(positions)
    inputs={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in [
        'rom/expression_position_v19.hex','rom/natural35_y_pitch.hex','tools/natural35_monotone_glide.py',
        'tools/check_natural35_glide_geometry.py']}
    result=dict(passed=True,scope='integer geometry model; not RTL equivalence or hardware validation',
        coordinate_pairs=checked,minimum_denominator=minimum_den,inputs=inputs)
    (OUT/'geometry-result.json').write_text(json.dumps(result,indent=2))
    print(json.dumps(result))
if __name__=='__main__':main()
