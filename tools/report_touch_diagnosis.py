"""Plot synthetic RTL counterexamples, not measured physical finger accuracy."""
import csv,json,re
from pathlib import Path
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'docs/validation/touch-integration-v11'

def main():
    cases=json.loads((ROOT/'sim_out/touch_integration_v11/mapping_cases.json').read_text())
    rows=list(csv.DictReader((OUT/'mapping_rtl.csv').open()))
    by_id={int(r['case']):r for r in rows}
    n=len(cases)
    weak=by_id[n+1]; history=by_id[n]; fresh=by_id[n-2]
    assert int(weak['x0'])==208 and int(weak['unfiltered_x0'])==238
    assert int(history['count'])==2 and int(fresh['count'])==1
    src=(ROOT/'web/board-layout.js').read_text(encoding='utf-8').split('const BOARD =',1)[1].strip().rstrip(';')
    src=re.sub(r'\b([A-Za-z_]\w*)\s*:',r'"\1":',src)
    src=re.sub(r'0x[0-9A-Fa-f]+',lambda m:str(int(m[0],16)),src)
    cells=json.loads(re.sub(r',\s*([}\]])',r'\1',src))['cells']
    fig,axs=plt.subplots(1,2,figsize=(12,3.6),layout='constrained')
    labels=['A. One point held at its old position','B. Same final data, different touch history']
    for ax,label,case in zip(axs,labels,[cases[n-4],cases[n-2]]):
        for cell in cells:
            poly=[(float(p.split(',')[0])/5585*150,(3162.84-float(p.split(',')[1]))/3162.84*80) for p in cell['pts'].split()]
            w=case['levels'][cell['i']]
            ax.add_patch(Polygon(poly,facecolor=plt.cm.Blues(.25+.6*w/60) if w else '#f4f6f8',edgecolor='#b4bec6',lw=.7))
            if w:
                ax.text(cell['cx']/5585*150,(3162.84-cell['cy'])/3162.84*80,f"{cell['n']}\ndelta={w}",ha='center',va='bottom',fontsize=9)
        ax.set(xlim=(20,64),ylim=(54,73),xlabel='Board X (mm)',ylabel='Board Y (mm)',title=label)
        ax.set_aspect('equal');ax.spines[['top','right']].set_visible(False)
    sx=lambda x:int(x)*150/1023
    sy=lambda y:int(y)*80/575
    axs[0].scatter([sx(weak['x0'])],[sy(weak['y0'])],s=140,c='#cb297b',marker='+',linewidths=2,label='Default output (old lock)')
    axs[0].scatter([sx(weak['unfiltered_x0'])],[sy(weak['unfiltered_y0'])],s=70,c='#202b35',marker='x',linewidths=2,label='Unfiltered centroid')
    axs[0].annotate('',xy=(sx(238),62),xytext=(sx(208),62),arrowprops=dict(arrowstyle='<->'))
    axs[0].text((sx(208)+sx(238))/2,60.6,'4.4 mm',ha='center',fontsize=10)
    axs[1].scatter([sx(history['x0']),sx(history['x1'])],[sy(history['y0']),sy(history['y1'])],s=140,c='#cb297b',marker='+',linewidths=2,label='After left-first approach: 2 points')
    axs[1].scatter([sx(fresh['x0'])],[sy(fresh['y0'])],s=70,c='#202b35',marker='x',linewidths=2,label='Fresh touch: 1 point')
    for ax in axs:ax.legend(loc='lower left',fontsize=8,framealpha=.9)
    fig.suptitle('Synthetic RTL counterexamples on actual electrode geometry; not physical accuracy measurements',fontsize=11)
    fig.savefig(OUT/'mapping_counterexamples.png',dpi=180)
    result=dict(arithmetic_checks=sum(c['arithmetic'] for c in cases),
                weak_lock=dict(filtered_x=208,unfiltered_x=238,error_mm=30*150/1023),
                history=dict(fresh_count=int(fresh['count']),history_count=int(history['count']),
                             fresh_x=int(fresh['x0']),history_x=[int(history['x0']),int(history['x1'])]))
    (OUT/'diagnosis.json').write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps(result),flush=True)

if __name__=='__main__':main()
