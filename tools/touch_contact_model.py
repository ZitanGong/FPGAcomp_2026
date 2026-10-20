"""Offline geometry-based contact model. Experimental, not production FPGA RTL.

Uses continuous surface coordinates and real copper polygons, never note names
or expected finger counts. A Gaussian contact footprint is a modeling hypothesis;
its fitted amplitude is a capacitance/contact proxy, not physical force.
"""
import json
import re
from pathlib import Path

import numpy as np
from matplotlib.path import Path as Polygon
from scipy.ndimage import gaussian_filter
from scipy.optimize import nnls
from scipy.sparse import csr_matrix, diags

ROOT=Path(__file__).resolve().parents[1]


def board_geometry():
    s=(ROOT/'web/board-layout.js').read_text(encoding='utf-8').split('const BOARD =',1)[1].strip().rstrip(';')
    s=re.sub(r'\b([A-Za-z_]\w*)\s*:',r'"\1":',s)
    s=re.sub(r'0x[0-9a-fA-F]+',lambda m:str(int(m[0],16)),s)
    return json.loads(re.sub(r',\s*([}\]])',r'\1',s))


class ContactModel:
    def __init__(self,cache,penalty=100,min_separation_mm=6):
        self.penalty=penalty
        self.min_separation=min_separation_mm
        self.sigmas=[1.2,1.8,2.5,3.2]
        if cache.exists():
            z=np.load(cache);h=z['h'];self.xy=z['xy'];self.sigma=z['sigma']
        else:
            board=board_geometry();pixel=.25
            px=(np.arange(600)+.5)*pixel;py=(np.arange(320)+.5)*pixel
            xx,yy=np.meshgrid(px,py);raster=np.c_[xx.ravel(),yy.ravel()]
            xs=np.arange(.5,150,1);ys=np.arange(.5,80,1);xx,yy=np.meshgrid(xs,ys)
            xy=np.c_[xx.ravel(),yy.ravel()]
            self.xy=np.tile(xy,(len(self.sigmas),1))
            self.sigma=np.repeat(self.sigmas,len(xy))
            h=np.zeros((len(self.xy),108),dtype=np.float32)
            ix=np.round(xy[:,0]/pixel-.5).astype(int);iy=np.round(xy[:,1]/pixel-.5).astype(int)
            for cell in board['cells']:
                poly=np.array([[float(v) for v in p.split(',')] for p in cell['pts'].split()])
                poly*=np.array([150/5585,80/3162.84])
                mask=Polygon(poly).contains_points(raster).reshape(320,600).astype(np.float32)
                for j,sigma in enumerate(self.sigmas):
                    field=gaussian_filter(mask,sigma/pixel,mode='constant')
                    h[j*len(xy):(j+1)*len(xy),cell['i']]=field[iy,ix]
            # Observed 1--4 electrode footprint is a prior, not a division rule
            # for counting fingers. Do not let one huge template cover the board.
            order=np.argsort(h,axis=1)
            for i in range(len(h)):
                h[i,order[i,:-4]]=0
                h[i,h[i]<.025*h[i].max()]=0
            h/=np.maximum(h.sum(axis=1,keepdims=True),1e-10)
            cache.parent.mkdir(parents=True,exist_ok=True)
            np.savez_compressed(cache,h=h,xy=self.xy,sigma=self.sigma)
        self.norm=np.sqrt((h*h).sum(axis=1))
        self.q=diags(1/np.maximum(self.norm,1e-8))@csr_matrix(h)
        self.q=self.q.tocsr()
        self.peak=h.max(axis=1)/np.maximum(self.norm,1e-8)

    def best(self,residual,excluded=(),near=None):
        score=np.maximum(self.q@residual,0)
        for i in excluded:
            score[np.sum((self.xy-self.xy[i])**2,axis=1)<self.min_separation**2]=0
        if near is not None:
            score[np.sum((self.xy-self.xy[near])**2,axis=1)>4.1**2]=0
        i=int(np.argmax(score))
        return i,float(score[i]**2)

    def fit(self,y,ids):
        a=self.q[ids].toarray().T
        beta=nnls(a,y,maxiter=100)[0]
        return beta,y-a@beta

    def refine(self,y,ids,iterations=2):
        ids=list(ids);beta,residual=self.fit(y,ids)
        for _ in range(iterations):
            for k in range(len(ids)):
                partial=residual+self.q[ids[k]].toarray().ravel()*beta[k]
                new,_=self.best(partial,[i for j,i in enumerate(ids) if j!=k],near=ids[k])
                ids[k]=new
                beta,residual=self.fit(y,ids)
        return ids,beta,residual

    def single_residual_gain(self,y):
        i,_=self.best(y)
        ids,beta,res=self.refine(y,[i])
        _,gain=self.best(res,ids)
        return gain,float(res@res)

    def detect(self,y,max_contacts=10):
        y=np.asarray(y,dtype=np.float32)
        if y.max()<12:return [],float(y@y)
        ids=[];beta=np.empty(0);res=y.copy();error=float(y@y)
        for _ in range(max_contacts):
            new,gain=self.best(res,ids)
            # Birth of the first contact follows the measured noise floor;
            # extra contacts need stronger evidence against over-splitting.
            penalty=self.penalty if ids else 64
            if gain<penalty:break
            trial,b,r=self.refine(y,ids+[new])
            err=float(r@r)
            if error-err<penalty:break
            if min(b*self.peak[trial])<10:break
            ids,beta,res,error=trial,b,r,err
        contacts=[dict(x_mm=float(self.xy[i,0]),y_mm=float(self.xy[i,1]),
                       x=int(round(self.xy[i,0]/150*1023)),y=int(round((1-self.xy[i,1]/80)*575)),
                       strength=float(b/self.norm[i]),sigma_mm=float(self.sigma[i]))
                  for i,b in zip(ids,beta)]
        return contacts,error
