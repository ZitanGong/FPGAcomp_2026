"""Summarize synthetic multi-touch counterexamples from production RTL."""
import csv,json,re
from pathlib import Path
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

ROOT=Path(__file__).resolve().parents[1]
REPORT=ROOT/'docs/validation/touch-integration-v12'

def main():
    rows=[{k:int(v) for k,v in r.items()} for r in csv.DictReader((REPORT/'neighbour_rtl.csv').open())]
    cases=json.loads((ROOT/'sim_out/touch_integration_v12/neighbour_cases.json').read_text())
    profiles=json.loads((ROOT/'sim_out/touch_integration_v12/neighbour_profiles.json').read_text())
    log=(REPORT/'tb_touch_neighbours.log').read_text(encoding='utf-8')
    assert 'PASS touch neighbours' in log and 'FATAL' not in log
    max_compute=int(re.search(r'max compute=(\d+) clocks',log)[1])
    def has_xy(r,x,y):
        return any((r['gate']>>i)&1 and r[f'raw_x{i}']==x and r[f'raw_y{i}']==y for i in range(4))
    first=[r for r in rows if r['frame']<36]
    ghosts=[r for r in rows if r['profile'] in (5,6,7)]
    assert all(r['count']==1 for r in first if r['profile']==1)
    assert all(r['count']==2 for r in first if r['profile'] in (0,2))
    assert not has_xy([r for r in ghosts if r['profile']==6][4],227,288)
    assert has_xy([r for r in ghosts if r['profile']==7][4],227,288)
    data=dict(static_case_count=len(cases),
        bridge=dict(left_channel=12,right_channel=15,bridge_channel=23,left_right_peak=60,
            bridge_off_max=4,bridge_on_min=5,off_count=2,on_count=1,
            raw_merged_centroid=[140,315],right_track_was=[227,288],
            repeated_finger_gate_dropouts=sum(1 for a,b in zip(first,first[1:]) if a['count']==2 and b['count']==1)),
        cap=dict(limit=4,profiles=profiles['profiles'],weaker_contact_delta=16,
            fifth_candidate_suppresses_existing_contact=True),
        separated_peak_exchange_preserves_ids=True,
        max_compute_cycles_in_test=max_compute,max_compute_us_in_test_at_52_5_mhz=max_compute/52.5,
        input_kind='Synthetic vectors on actual electrode ROM; not measured physical finger data')
    (REPORT/'diagnosis.json').write_text(json.dumps(data,indent=2)+'\n',encoding='utf-8')
    fig,axs=plt.subplots(3,1,figsize=(11,7),layout='constrained')
    x=[r['frame'] for r in first]
    bridge=[5 if r['profile']==1 else 4 if r['profile']==2 else 0 for r in first]
    axs[0].step(x,bridge,where='post',color='#435e84',label='Bridge electrode delta')
    axs[0].axhline(4,ls='--',color='#b05c46',label='NOISE=4; include only delta>4')
    axs[0].set(ylabel='Bridge delta',ylim=(-.5,6),title='A. Fixed C4 / D4 peaks: one-count bridge change merges two contacts')
    axs[0].legend(loc='upper left',fontsize=8)
    axs[1].step(x,[r['count'] for r in first],where='post',color='#a63473',label='Tracked contacts')
    axs[1].step(x,[bool(r['notes']&(1<<11)) for r in first],where='post',color='#15928d',label='C4 note indicator')
    axs[1].set(ylabel='Count / C4 flag',xlabel='Mapping update index (not measured milliseconds)',yticks=[0,1,2],ylim=(-.15,2.4))
    axs[1].legend(loc='upper left',fontsize=8)
    axs[2].step([r['frame'] for r in ghosts],[has_xy(r,227,288) for r in ghosts],where='post',color='#a63473',label='Existing weaker D4 track retained')
    axs[2].set(ylabel='D4 retained',xlabel='Mapping update index (not measured milliseconds)',yticks=[0,1],ylim=(-.15,1.4),title='B. Four-slot truncation before tracking drops an existing weaker contact')
    axs[2].legend(loc='upper left',fontsize=8)
    for ax in axs:ax.spines[['top','right']].set_visible(False);ax.grid(axis='x',alpha=.15)
    fig.suptitle('Synthetic RTL counterexamples; no hardware positioning accuracy claim',fontsize=11)
    fig.savefig(REPORT/'neighbour_interference.png',dpi=160)
    print(json.dumps({k:v for k,v in data.items() if k!='cap'},indent=2))

if __name__=='__main__':main()
