"""Development probe of geometry support patches; not a production detector."""
from pathlib import Path
import json
import numpy as np
from touch_patch_model import PatchModel

ROOT=Path(__file__).resolve().parents[1]
m=PatchModel()
print('patches',len(m.groups),'max size',max(map(len,m.groups)),flush=True)
for p in sorted((ROOT/'test').glob('*.json'),key=lambda p:int(p.name.split('-')[2])):
    r=json.loads(p.read_text(encoding='utf-8-sig'));s=r['frames'][0]['session']
    y=np.median([np.array(f['baseline'])*4-np.array(f['filtered']) for f in r['frames']],axis=0)
    points,err=m.detect(y)
    print(s,len(points),err,[(tuple(round(p[a],1) for a in ['x_mm','y_mm']),p['support']) for p in points],flush=True)
