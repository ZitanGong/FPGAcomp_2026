"""Generate synthetic vectors on the real PCB geometry; no physical truth data."""
import json,re
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch_integration_v12'

def generate():
    RAW.mkdir(parents=True,exist_ok=True)
    words=[int(s,16) for s in (ROOT/'rom/touch_xy.hex').read_text().split()]
    xy={i:((v>>10)&1023,v&1023) for i,v in enumerate(words) if v>>20}
    cases=[]
    def add(name,levels):
        v=[levels.get(i,0) for i in range(108)]
        active={i for i in xy if v[i]>4}; components=[]
        while active:
            peak=max(active,key=lambda i:(v[i],-i))
            if v[peak]<7:break
            active.remove(peak);comp={peak};todo=[peak]
            while todo:
                i=todo.pop();x,y=xy[i]
                neighbours={j for j in active if abs(x-xy[j][0])+abs(y-xy[j][1])<=125}
                active-=neighbours;comp|=neighbours;todo.extend(neighbours)
            sw=sum(v[i] for i in comp)
            components.append(dict(peak=v[peak],members=sorted(comp),
                x=sum(v[i]*xy[i][0] for i in comp)//sw,y=sum(v[i]*xy[i][1] for i in comp)//sw))
            if len(components)==4:break
        valid=[c for c in components if c['peak']>=12]
        packed=sum(((1<<20)|(c['x']<<10)|c['y'])<<(21*k) for k,c in enumerate(valid))
        cases.append(dict(name=name,levels=v,components=valid,packed=packed))
    for i in xy:add(f'single_{i}',{i:60})
    for i,(x,y) in xy.items():
        for j,(xx,yy) in xy.items():
            if j>i and abs(x-xx)+abs(y-yy)<=125:add(f'pair_{i}_{j}',{i:60,j:30})
    add('chain_full_centroid',{5:50,3:49,44:48})
    add('all_104_max',{i:255 for i in xy})
    add('C4_D4_isolated',{12:60,15:60})
    add('C4_D4_weak_bridge_5',{12:60,23:5,15:60})
    add('C4_D4_bridge_4',{12:60,23:4,15:60})
    add('C4_D4_adjacent_peak_cells',{23:60,15:60})
    chosen=[12,15]
    for i in sorted(xy):
        if xy[i][0]>450 and all(abs(xy[i][0]-xy[j][0])+abs(xy[i][1]-xy[j][1])>250 for j in chosen):
            chosen.append(i)
            if len(chosen)==5:break
    assert len(chosen)==5
    profiles={
        'bridge_clear':{12:60,15:60},'bridge_join':{12:60,23:5,15:60},
        'bridge_split':{12:60,23:4,15:60},
        'peak_left':{12:60,15:30},'peak_right':{12:30,15:60},
        'weak_real':{12:50,15:16},
        'five_candidates':dict(zip(chosen,[50,16,20,19,18])),
        'four_selected_real':dict(zip(chosen,[50,16,20,19,15]))}
    def encode(d):return sum(v<<(8*i) for i,v in d.items())
    (RAW/'neighbour_vectors.hex').write_text(''.join(f'{sum(w<<(8*i) for i,w in enumerate(c["levels"])):0216x}\n' for c in cases))
    (RAW/'neighbour_expected.hex').write_text(''.join(f'{c["packed"]:021x}\n' for c in cases))
    (RAW/'neighbour_cases.json').write_text(json.dumps(cases,indent=2)+'\n')
    names=list(profiles)
    (RAW/'neighbour_profiles.hex').write_text(''.join(f'{encode(profiles[name]):0216x}\n' for name in names))
    (RAW/'neighbour_profiles.json').write_text(json.dumps(dict(names=names,profiles=profiles),indent=2)+'\n')
    (RAW/'neighbour_count.vh').write_text(f'localparam CASES={len(cases)};\n')
    print(f'Generated {len(cases)} centroid/component cases; ghost cells={chosen[2:]}',flush=True)
    return cases

if __name__=='__main__':generate()
