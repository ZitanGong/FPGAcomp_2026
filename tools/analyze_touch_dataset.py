"""Audit user captures, calibrate a PC-only contact model and replay each trial.

Repeated nominal notes remain separate trials. Note labels never enter detection.
Only C4 single-finger calibration trials tune the model-order penalty; B4, moving
fingers, all two-finger and six-finger trials are excluded from that calibration.
All records have been inspected during development: this is not a final unseen
test set. Count agreement is descriptive and does not measure coordinate accuracy.
"""
import argparse
import csv
import hashlib
import json
from collections import Counter
from pathlib import Path

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon as Patch
import numpy as np
from scipy.optimize import linear_sum_assignment
from threadpoolctl import threadpool_limits

from analyze_touch_capture import analyze
from touch_contact_model import ContactModel,board_geometry

ROOT=Path(__file__).resolve().parents[1]
CALIBRATION={10,11,15,16,17,18,19,20}


def load(folder):
    records=[]
    for p in sorted(folder.glob('*.json'),key=lambda p:int(p.name.split('-')[2])):
        r=json.loads(p.read_text(encoding='utf-8-sig'))
        quality,_=analyze(r)
        a=np.array([np.array(f['baseline'])*4-np.array(f['filtered']) for f in r['frames']],dtype=np.float32)
        records.append(dict(path=p,record=r,delta=a,quality=quality,session=r['frames'][0]['session']))
    return records


def track(frames):
    live={};next_id=0;previous_keys={}
    for frame in frames:
        candidates=frame['contacts'];ids=list(live);assigned={}
        if ids and candidates:
            cost=np.array([[np.hypot(live[i][0]-p['x_mm'],live[i][1]-p['y_mm']) for p in candidates] for i in ids])
            rows,cols=linear_sum_assignment(cost)
            for a,b in zip(rows,cols):
                if cost[a,b]<=8:assigned[int(b)]=ids[a]
        new={}
        for j,p in enumerate(candidates):
            if j not in assigned:assigned[j]=next_id;next_id+=1
            ident=assigned[j];p['id']=ident;new[ident]=(p['x_mm'],p['y_mm'])
            col=min(6,int(p['x_mm']/150*7));row=min(2,int((80-p['y_mm'])/80*3))
            old=previous_keys.get(ident)
            if old:
                oc,orr=old
                if oc*150/7-1.2<=p['x_mm']<(oc+1)*150/7+1.2:col=oc
                yup=80-p['y_mm']
                if orr*80/3-1.2<=yup<(orr+1)*80/3+1.2:row=orr
            previous_keys[ident]=(col,row)
            p['key']='CDEFGAB'[col]+str(3+row)
        live=new
        # Audio ownership is merged by key, while finger coordinates/IDs remain
        # separate. This is offline verification only, not an engine connection.
        owners={}
        for p in candidates:owners.setdefault(p['key'],[]).append(p['id'])
        frame['key_owners']=owners
    return frames


def surface(ax,board,values,contacts=(),title=''):
    for c in board['cells']:
        poly=np.array([[float(v) for v in p.split(',')] for p in c['pts'].split()])
        poly*=np.array([150/5585,80/3162.84])
        colour=plt.cm.viridis(np.clip(values[c['i']]/100,0,1))
        ax.add_patch(Patch(poly,facecolor=colour,edgecolor='#c6cdd0',linewidth=.35))
    for row in range(3):
        for col in range(7):
            ax.text((col+.5)*150/7,(row+.5)*80/3,'CDEFGAB'[col]+str(5-row),ha='center',va='center',color='#f5f5f5',fontsize=9,alpha=.75)
    for x in np.arange(1,7)*150/7:ax.axvline(x,color='white',alpha=.25,lw=.6)
    for y in [80/3,160/3]:ax.axhline(y,color='white',alpha=.25,lw=.6)
    for p in contacts:
        ax.plot(p['x_mm'],p['y_mm'],'o',mfc='none',mec='#ff5065',ms=13,mew=2)
        ax.text(p['x_mm']+1,p['y_mm']-2,str(p.get('id','')),color='white',fontsize=10)
    ax.set(xlim=(0,150),ylim=(80,0),aspect='equal',xlabel='X / mm',ylabel='Y from top / mm',title=title)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--input',type=Path,default=ROOT/'test')
    p.add_argument('--out',type=Path,default=ROOT/'reports/touch-dataset-20261019')
    p.add_argument('--model',choices=['gaussian','patch'],default='gaussian')
    p.add_argument('--quick',action='store_true',help='every 8th frame for development, never full validation')
    args=p.parse_args();out=args.out;out.mkdir(parents=True,exist_ok=True)
    records=load(args.input);board=board_geometry()
    idle=next(r for r in records if r['session']==8)['delta']
    offset=np.median(idle,axis=0)
    for r in records:r['signal']=np.maximum(r['delta']-offset,0)
    if args.model=='patch':
        from touch_patch_model import PatchModel
        model=PatchModel()
        if out==ROOT/'reports/touch-dataset-20261019':
            out=ROOT/'reports/touch-patches-v15';out.mkdir(parents=True,exist_ok=True)
    else:model=ContactModel(ROOT/'sim_out/touch_dataset_20261019/contact-dictionary.npz')
    gains=[]
    with threadpool_limits(limits=1):
        for r in records:
            if args.model=='gaussian' and r['session'] in CALIBRATION:
                for y in r['signal'][::8]:gains.append(model.single_residual_gain(y)[0])
        if args.model=='gaussian':
            model.penalty=max(64,float(np.percentile(gains,99))*1.25)
            print(f'calibration extra-contact penalty={model.penalty:.3f}',flush=True)
        summaries=[];all_predictions={}
        for r in records:
            if hasattr(model,'reset'):model.reset()
            fs=r['record']['frames'];stride=8 if args.quick else 1;predictions=[]
            for index in range(0,len(fs),stride):
                contacts,error=model.detect(r['signal'][index])
                predictions.append(dict(index=index,time_ms=((fs[index]['tick']-fs[0]['tick'])&0xffffffff)*.1,
                    contacts=contacts,error=error,signal_energy=float(r['signal'][index]@r['signal'][index])))
            track(predictions);all_predictions[r['session']]=predictions
            counts=Counter(len(f['contacts']) for f in predictions)
            old=Counter(sum(p['valid'] for p in f['points']) for f in fs)
            annotation=r['record']['annotation'];scenario=annotation['scenario'];expected=annotation['expectedFingers']
            scored=scenario not in ['双指抬一留一','邻音双指先后落下']
            summary=dict(session=r['session'],file=r['path'].name,sha256=hashlib.sha256(r['path'].read_bytes()).hexdigest(),
                annotation=annotation,quality=r['quality'],calibration=args.model=='gaussian' and r['session'] in CALIBRATION,
                old_count_histogram=dict(old),prototype_count_histogram=dict(counts),
                evaluated_frames=len(predictions),fully_replayed=not args.quick,
                count_agreement_fraction=counts[expected]/len(predictions) if scored else None,
                peak_delta=int(r['delta'].max()),signal_sum_median=float(np.median(r['signal'].sum(axis=1))),
                signal_peak_median=float(np.median(r['signal'].max(axis=1))))
            summaries.append(summary)
            print(f"session {r['session']:2d}: old={dict(old)} prototype={dict(counts)}",flush=True)
    report=dict(source='user hardware captures; PC prototype output is not FPGA validation',
        quick=args.quick,original_octaves='C3-B5, three rows',sessions=len(records),frames=sum(len(r['record']['frames']) for r in records),
        detector_model=args.model,calibration_sessions=sorted(CALIBRATION) if args.model=='gaussian' else [],
        idle_calibration_session=8,extra_contact_penalty=model.penalty if args.model=='gaussian' else 128,
        same_note_trials_kept_separate=True,detector_uses_note_labels=False,coordinate_accuracy_ground_truth=False,
        development_data_not_unseen_validation=True,
        sessions_detail=summaries)
    (out/'summary.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    (out/'prototype-replay.json').write_text(json.dumps(all_predictions,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    with (out/'sessions.csv').open('w',newline='',encoding='utf-8-sig') as f:
        w=csv.writer(f);w.writerow(['session','scenario','note','expected_target','calibration','old_counts','prototype_counts','count_agreement','peak_delta','sum_median'])
        for s in summaries:w.writerow([s['session'],s['annotation']['scenario'],s['annotation']['note'],s['annotation']['expectedFingers'],s['calibration'],s['old_count_histogram'],s['prototype_count_histogram'],s['count_agreement_fraction'],s['peak_delta'],s['signal_sum_median']])
    chosen=[11,13,24,46,48,49]
    fig,axes=plt.subplots(3,2,figsize=(14,12))
    for ax,n in zip(axes.ravel(),chosen):
        r=next(r for r in records if r['session']==n);pred=all_predictions[n][len(all_predictions[n])//2]
        surface(ax,board,r['signal'][pred['index']],pred['contacts'],f'Session {n}: annotated {r["record"]["annotation"]["expectedFingers"]}, prototype {len(pred["contacts"])}')
    fig.suptitle('Original three-octave layout; raw measured signal + PC-model contacts (not FPGA output)')
    fig.tight_layout();fig.savefig(out/'spatial-examples.png',dpi=150);plt.close(fig)
    fig,axes=plt.subplots(3,1,figsize=(12,9))
    for ax,n in zip(axes,[21,44,48]):
        r=next(r for r in records if r['session']==n);pred=all_predictions[n]
        ax.plot([f['time_ms'] for f in pred],[len(f['contacts']) for f in pred],label='PC prototype',drawstyle='steps-post')
        ax.plot(np.arange(96)*10,[sum(p['valid'] for p in f['points']) for f in r['record']['frames']],label='Recorded v13 FPGA',alpha=.65,drawstyle='steps-post')
        ax.set(title=f'Session {n}: contact counts',xlabel='Time / ms',ylabel='Contacts',ylim=(-.2,10.2));ax.legend();ax.grid(alpha=.2)
    fig.tight_layout();fig.savefig(out/'count-traces.png',dpi=150);plt.close(fig)
    print('Wrote '+str(out),flush=True)


if __name__=='__main__':main()
