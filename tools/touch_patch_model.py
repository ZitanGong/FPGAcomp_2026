"""Local electrode-support model; geometry never depends on the note layout.

Patch sets come from nearby physical copper corners, not whole connected blobs.
The minimum patch explanation is not a guarantee of true finger count when
multiple fingers are observationally indistinguishable within one patch.
"""
import numpy as np
from functools import lru_cache
from scipy.optimize import milp, Bounds, LinearConstraint
from scipy.spatial import cKDTree
from touch_contact_model import board_geometry


class PatchModel:
    def __init__(self,solver='dp',require_edges=True):
        self.solver=solver
        self.require_edges=require_edges
        b=board_geometry();vertices=[];channels=[]
        self.centres=np.zeros((108,2));self.valid=np.zeros(108,dtype=bool)
        for c in b['cells']:
            i=c['i'];self.valid[i]=True
            self.centres[i]=[c['cx']/5585*150,c['cy']/3162.84*80]
            pts=np.array([[float(v) for v in p.split(',')] for p in c['pts'].split()])
            pts*=np.array([150/5585,80/3162.84])
            for pt in pts:vertices.append(pt);channels.append(i)
        v=np.array(vertices);parent=list(range(len(v)))
        def root(a):
            while parent[a]!=a:parent[a]=parent[parent[a]];a=parent[a]
            return a
        for a,z in cKDTree(v).query_pairs(2.0):parent[root(a)]=root(z)
        groups={}
        for j,i in enumerate(channels):groups.setdefault(root(j),set()).add(i)
        self.groups=sorted(set(tuple(sorted(s)) for s in groups.values()) | {(int(i),) for i in np.where(self.valid)[0]})
        self.edge_neighbors=[set() for _ in range(108)]
        polygons={c['i']:np.array([[float(v) for v in p.split(',')] for p in c['pts'].split()])*np.array([150/5585,80/3162.84]) for c in b['cells']}
        pairs=set((a,z) for g in self.groups for a in g for z in g if a<z)
        for a,z in pairs:
            facing=False
            for p,q in zip(polygons[a],np.roll(polygons[a],-1,axis=0)):
                length=np.linalg.norm(q-p)
                if length<5:continue
                direction=(q-p)/length
                for r,s in zip(polygons[z],np.roll(polygons[z],-1,axis=0)):
                    other_length=np.linalg.norm(s-r)
                    if other_length<5 or abs(direction@((s-r)/other_length))<.995:continue
                    projection=sorted([float((r-p)@direction),float((s-p)@direction)])
                    overlap=min(length,projection[1])-max(0,projection[0])
                    gap=abs(direction[0]*(r-p)[1]-direction[1]*(r-p)[0])
                    if gap<=2.1 and overlap>=.45*min(length,other_length):facing=True
            if facing:self.edge_neighbors[a].add(z);self.edge_neighbors[z].add(a)
        self.matrix=np.zeros((108,len(self.groups)))
        for k,g in enumerate(self.groups):self.matrix[list(g),k]=1
        self.previous=[]
        self.stats={}

    def reset(self):self.previous=[]

    def legal_support(self,s):
        if not self.require_edges or len(s)<2:return True
        reached={s[0]}
        while True:
            expanded=reached|{i for i in s if self.edge_neighbors[i]&reached}
            if expanded==reached:return len(reached)==len(s)
            reached=expanded

    def legal_group(self,g,y):
        if not self.require_edges:return True
        active={i for i in g if y[i]>=7}
        if len(active)<2:return True
        present={i for i in g if y[i]>=4}
        reached={min(active)}
        while True:
            expanded=reached|{i for i in present if self.edge_neighbors[i]&reached}
            if expanded==reached:return active<=reached
            reached=expanded

    def detect(self,y,max_contacts=10):
        y=np.maximum(np.asarray(y),0)*self.valid
        if y.max()<12:
            self.previous=[]
            return [],float(y@y)
        active=np.where(y>=7)[0]
        # Collapsing identical active support keeps the integer problem small.
        subsets={}
        for g in self.groups:
            s=tuple(i for i in g if y[i]>=7)
            if s and self.legal_group(g,y) and max(y[list(s)])>=12:subsets.setdefault(s,g)
        ss=list(subsets);m=np.array([[int(i in g) for g in ss] for i in active],dtype=float)
        # 128 is below the ON_TH=12 squared evidence (144), above the
        # OFF_TH=7 squared floor (49). It is not fitted to expected finger counts.
        # History only breaks otherwise near-equal geometric explanations.
        positions=np.array([(self.centres[list(g)]*y[list(g),None]).sum(axis=0)/sum(y[list(g)]) for g in ss])
        tie=np.zeros(len(ss))
        if self.previous:
            tie=np.minimum(((positions[:,None,:]-np.array(self.previous)[None,:,:])**2).sum(axis=2).min(axis=1),625)*1e-5
        costs=np.r_[128+tie,y[active]**2]
        a=np.c_[m,np.eye(len(active))]
        if self.solver=='milp':
            result=milp(costs,integrality=np.ones(len(costs)),bounds=Bounds(0,1),
                        constraints=LinearConstraint(a,1,np.inf),options={'time_limit':1.0})
            if not result.success:raise RuntimeError(result.message)
            chosen=np.where(result.x[:len(ss)]>.5)[0]
        elif self.solver=='greedy':
            chosen=[];remaining=y[active]**2
            while True:
                rewards=m.T@remaining-128
                k=int(np.argmax(rewards))
                if rewards[k]<=0:break
                chosen.append(k);remaining=remaining*(1-m[:,k])
            # Joint recheck: strong middle patches can become redundant after
            # each neighboring finger receives its own local support.
            changed=True
            while changed:
                changed=False
                for k in list(chosen):
                    other=[j for j in chosen if j!=k]
                    lost=np.maximum(m[:,k]-(m[:,other].sum(axis=1) if other else 0),0)
                    if float((lost*y[active]**2).sum())<=128:
                        chosen.remove(k);changed=True;break
        else:
            chosen=self.solve_patches(y,ss,tie)
        if len(chosen)>max_contacts:
            self.stats['overflow']=True
            raise RuntimeError('More than MAX_TOUCH patches; do not silently discard contacts')
        supports=[list(ss[k]) for k in chosen]
        # Coarse centroid provides continuous position, not a key-centre snap.
        owners=np.zeros(108)
        for g in supports:owners[g]+=1
        contacts=[]
        for g in supports:
            w=y[g]/owners[g];xy=(self.centres[g]*w[:,None]).sum(axis=0)/w.sum()
            contacts.append(dict(x_mm=float(xy[0]),y_mm=float(xy[1]),
                x=int(round(xy[0]/150*1023)),y=int(round((1-xy[1]/80)*575)),
                strength=float(w.sum()),support=g,uncertain=True))
        error=float(sum(y[i]**2 for i in active if owners[i]==0))
        self.previous=[[p['x_mm'],p['y_mm']] for p in contacts]
        return contacts,error

    def solve_patches(self,y,subsets,tie):
        """Exact integer primary cost on independent local overlap components.

        This smaller solver is a reference for the FPGA implementation, not an
        FPGA latency claim. A state budget makes broad/complex touch explicit.
        """
        masks=[sum(1<<i for i in s) for s in subsets]
        all_bits=0
        for m in masks:all_bits|=m
        components=[];left=all_bits
        while left:
            component=left&-left
            while True:
                expanded=component
                for m in masks:
                    if m&component:expanded|=m
                if expanded==component:break
                component=expanded
            components.append(component);left&=~component
        chosen=[];states=0;largest=0
        for component in components:
            ids=[i for i,m in enumerate(masks) if m&component]
            options={i:[k for k in ids if masks[k]>>i&1] for i in range(108) if component>>i&1}
            largest=max(largest,component.bit_count())
            calls=0
            @lru_cache(None)
            def solve(bits):
                nonlocal calls
                calls+=1
                if calls>4096:raise RuntimeError('Patch search state budget exceeded')
                if not bits:return (0,0.,())
                # Strong evidence first, then the channel with fewer choices.
                i=max((i for i in options if bits>>i&1),key=lambda i:(y[i]>=12,-len(options[i]),y[i],-i))
                sub=solve(bits&~(1<<i));best=(sub[0]+int(round(y[i]**2)),sub[1],sub[2])
                for k in options[i]:
                    sub=solve(bits&~masks[k]);candidate=(sub[0]+128,sub[1]+float(tie[k]),tuple(sorted(sub[2]+(k,))))
                    if candidate<best:best=candidate
                return best
            result=solve(component);chosen.extend(result[2]);states+=calls
        self.stats=dict(states=states,largest_component=largest,overflow=False)
        return chosen
