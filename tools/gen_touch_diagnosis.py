"""Generate synthetic, explicitly non-hardware measurements for mapping RTL."""
import json,math
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch_integration_v11'

def generate():
    RAW.mkdir(parents=True,exist_ok=True)
    words=[int(s,16) for s in (ROOT/'rom/touch_xy.hex').read_text().split()]
    coords={i:((w>>10)&1023,w&1023) for i,w in enumerate(words) if w>>20}
    cases=[]
    def add(name,levels,arithmetic=True):
        v=[0]*108
        for i,w in levels.items(): v[i]=w
        sw=sum(v);x=sum(v[i]*xy[0] for i,xy in coords.items())//sw;y=sum(v[i]*xy[1] for i,xy in coords.items())//sw
        cases.append(dict(name=name,levels=v,x=x,y=y,arithmetic=arithmetic))
    for i in coords: add(f'single_{i}',{i:60})
    for i,(x,y) in coords.items():
        for j,(xx,yy) in coords.items():
            if j>i and abs(x-xx)+abs(y-yy)<=125:
                add(f'pair_{i}_{j}',{i:60,j:30})
    add('weak_pair_start',{5:20,3:10})
    add('weak_pair_final',{5:12,3:18})
    add('three_chain_left_peak',{5:50,3:49,44:48},False)
    add('three_chain_middle_peak',{5:49,3:50,44:48},False)
    # One broad Gaussian activation, NOT a calibrated finger forward model.
    levels={i:round(70*math.exp(-((x-340)**2+(y-460)**2)/(2*60**2))) for i,(x,y) in coords.items()}
    add('broad_gaussian_60',{i:w for i,w in levels.items() if w>4},False)
    (RAW/'mapping_vectors.hex').write_text(''.join(f'{sum(w<<(8*i) for i,w in enumerate(c["levels"])):0216x}\n' for c in cases))
    (RAW/'mapping_expected.hex').write_text(''.join(f'{(int(c["arithmetic"])<<20)|(c["x"]<<10)|c["y"]:06x}\n' for c in cases))
    (RAW/'mapping_cases.json').write_text(json.dumps(cases,indent=2))
    (RAW/'mapping_count.vh').write_text(f'localparam CASES={len(cases)};\n')
    print(f'Generated {len(cases)} mapping cases',flush=True)
    return cases

if __name__=='__main__':generate()
