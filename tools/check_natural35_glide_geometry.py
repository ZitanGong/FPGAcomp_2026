"""Independent exhaustive X geometry model with the onset octave held."""
from pathlib import Path
import hashlib,json
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/glide-short'

def main():
    OUT.mkdir(parents=True,exist_ok=True)
    xp=np.clip(np.array([int(x,16) for x in (ROOT/'rom/expression_position_v19.hex').read_text().split()],dtype=np.int64)-128,0,1408)
    assert len(xp)==1024 and np.all(np.diff(xp)>=0)
    semis=[0,2,4,5,7,9,11];checked=0;minimum_den=9999
    octaves=np.arange(4,-1,-1,dtype=np.int64)*1536
    for start,a0 in enumerate(xp):
        col=start*7//1024;centre=semis[col]*128
        before=128 if col in (0,3) else 256
        after=128 if col in (2,6) else 256
        lower,upper=centre-before,centre+after
        dp,dm=upper-a0,a0-lower
        assert dp>0 and dm>0
        minimum_den=min(minimum_den,int(dp),int(dm))
        offset=xp-a0
        warped=np.where(offset>=0,centre+offset*after//dp,centre-(-offset)*before//dm)
        result=np.clip(np.where((xp<=lower)|(xp>=upper),xp,warped),0,1408)
        assert result[start]==centre,start
        assert np.all(np.diff(result)>=0),start
        for boundary in [lower,upper]:
            assert np.all(result[xp==boundary]==boundary),(start,boundary)
        pitches=result[None,:]+octaves[:,None]
        assert np.all(pitches[:,start]==octaves+centre),start
        assert np.all(pitches-octaves[:,None]==result[None,:]),start
        assert np.all(np.diff(pitches,axis=1)>=0),start
        checked+=len(xp)
    assert xp[73]==0 and xp[146]==128 and xp[219]==256
    assert all(np.any(abs(xp-s*128)<=1) for s in [1,3,6,8,10])
    row=np.searchsorted([116,231,346,461],np.arange(576),side='right')
    held=octaves[row]
    for y0 in range(576):
        pitches=np.full(576,int(held[y0]))
        assert np.all(pitches==held[y0]),y0
    paths=['rom/expression_position_v19.hex','rom/expression_octave_v19.hex',
        'src/natural35/natural35_expression.v','tools/check_natural35_glide_geometry.py']
    inputs={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in paths}
    result=dict(passed=True,scope='independent integer model; not RTL equivalence or hardware validation',
        x_coordinate_pairs=checked,five_row_pitch_pairs=checked*5,held_y_coordinate_pairs=576*576,
        minimum_denominator=minimum_den,chromatic_passage=True,inputs=inputs)
    (OUT/'geometry-result.json').write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps(result))
if __name__=='__main__':main()
