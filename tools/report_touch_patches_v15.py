"""Plot the exact reference outputs already compared against the full raw RTL.

The inputs are physical captures, outputs are RTL-verified reference values;
these figures do not claim a new physical FPGA acceptance measurement.
"""
import json
from pathlib import Path
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np
from analyze_touch_dataset import surface
from touch_contact_model import board_geometry

ROOT=Path(__file__).resolve().parents[1];RAW=ROOT/'sim_out/touch-patches-v15';OUT=ROOT/'docs/validation/touch-patches-v15'


def main():
    check=json.loads((OUT/'frontend-check.json').read_text(encoding='utf-8'));assert check['passed']
    files=sorted((ROOT/'test').glob('*.json'),key=lambda p:int(p.name.split('-')[2]))
    records=[json.loads(p.read_text(encoding='utf-8-sig')) for p in files]
    vectors=[int(v,16) for v in (RAW/'frontend-vectors.hex').read_text(encoding='ascii').split()]
    idle=next(r for r in records if r['frames'][0]['session']==8)['frames']
    means=np.mean([np.array(f['baseline'])*4-np.array(f['filtered']) for f in idle[32:64]],axis=0)
    offset=(np.sign(means)*np.floor(np.abs(means)+.5)).astype(int)
    by_session={r['frames'][0]['session']:(i,r) for i,r in enumerate(records)}
    def decode(s,index):
        i,r=by_session[s];v=vectors[i*97+index+1];points=(v>>1944)&((1<<210)-1);contacts=[]
        for slot in range(10):
            p=(points>>(slot*21))&((1<<21)-1)
            if p>>20:contacts.append(dict(id=slot,x_mm=((p>>10)&1023)/1023*150,y_mm=(1-(p&1023)/575)*80))
        return contacts,(v>>2524)&((1<<21)-1)
    fig,axes=plt.subplots(3,2,figsize=(14,12));board=board_geometry()
    for ax,s in zip(axes.ravel(),[11,24,46,47,48,49]):
        i,r=by_session[s];f=r['frames'][48];y=np.maximum(np.array(f['baseline'])*4-np.array(f['filtered'])-offset,0)
        contacts,_=decode(s,48)
        surface(ax,board,y,contacts,f'Session {s}: {len(contacts)} RTL-verified contacts')
    fig.suptitle('Physical input captures + RTL-verified reference output; original C3-B5 layout')
    fig.tight_layout();fig.savefig(OUT/'rtl-spatial-examples.png',dpi=150);plt.close(fig)
    fig,axes=plt.subplots(3,1,figsize=(12,9))
    for ax,s in zip(axes,[21,44,49]):
        contacts=[decode(s,i) for i in range(96)];time=np.arange(96)*10
        ax.step(time,[len(p) for p,n in contacts],where='post',label='Contacts')
        ax.step(time,[n.bit_count() for p,n in contacts],where='post',label='Distinct keys',alpha=.7)
        ax.set(title=f'Session {s}: contact/key counts',xlabel='Capture time / ms',ylabel='Count',ylim=(-.2,7.2))
        ax.grid(alpha=.25);ax.legend()
    fig.tight_layout();fig.savefig(OUT/'rtl-count-traces.png',dpi=150);plt.close(fig)
    print('PASS plotted physical signals with RTL-verified reference outputs')


if __name__=='__main__':main()
