"""스케일링 밸런스 시뮬레이터 (Godot 없이 대략 확인용).  실행: python3 tools/sim_scaling.py
게임과 같은 치석 생성 규칙으로 판을 만들고, 이상적인 플레이어(이빨 위에서만 움직이고 실수 없음)가
퍼펙트 클리어에 걸리는 시간을 잼. 숙련 = 이동 400px/초 + 반응 0.15초, 보통 = 250px/초 + 0.3초.
universal = 유니버설만, beaver = 이빨마다 비버테일로 깎고 유니버설로 잔치석 마무리.
LV / TIPS 값은 scripts/scaling_minigame.gd 의 LEVELS / TIPS 와 맞춰서 쓰세요."""
import os
import numpy as np, random, math, sys
from PIL import Image
CELL=3
LV={"easy":(5,1.0,75),"medium":(8,1.5,95),"hard":(10,2.0,105)}
TIPS={"universal":(1.0,6.0,False),"beaver":(2.4,8.5,True)}
def load(sp):
    m=np.array(Image.open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets', 'scaling', 'mouth_%s_map.png' % sp))).astype(int)
    H,W=m.shape[:2]
    cls=np.rint(m[...,0]/85).astype(int); tid=np.rint(m[...,1]/8).astype(int); dist=np.rint(m[...,2]/8).astype(int)
    tc={}
    for cy in range(H//3):
        for cx in range(W//3):
            x,y=cx*3+1,cy*3+1
            if cls[y,x]==1 and dist[y,x]<=12: tc.setdefault(tid[y,x],[]).append((cx,cy))
    return cls,tid,tc
def gen(tc,teeth_n,work,rng):
    teeth=[t for t in tc if len(tc[t])>=6]; rng.shuffle(teeth)
    cells={}
    for t in teeth[:teeth_n]:
        area=tc[t]; ins=set(area)
        n_t=min(max(int(len(area)*0.4),6),70,len(area)); patches=max(1,min(4,n_t//18+1))
        chosen=set(); fr=[rng.choice(area) for _ in range(patches)]
        while len(chosen)<n_t and fr:
            c=fr.pop(rng.randrange(len(fr)))
            if c in chosen: continue
            chosen.add(c)
            for d in((1,0),(-1,0),(0,1),(0,-1)):
                nb=(c[0]+d[0],c[1]+d[1])
                if nb in ins and nb not in chosen: fr.append(nb)
        n=len(chosen); hp=work/max(1,n/12)
        ks=list(chosen); rng.shuffle(ks); res=set(ks[:min(len(ks),max(2,round(n*0.3)))])
        for c in chosen: cells[c]=[hp,hp,t,c in res]
    return cells
def play(cells,cls,tid,strategy,move_speed,reaction):
    # strategy: 'universal' or 'beaver' (beaver first per tooth, then universal for residue)
    t=0.0; pos=None; H,W=cls.shape
    teeth=sorted(set(v[2] for v in cells.values()))
    def center(c): return (c[0]*3+1.5,c[1]*3+1.5)
    while cells:
        # 가장 가까운 남은 이빨
        remaining=set(v[2] for v in cells.values())
        def tooth_center(tt):
            pts=[center(c) for c,v in cells.items() if v[2]==tt]; return (sum(p[0] for p in pts)/len(pts),sum(p[1] for p in pts)/len(pts))
        if pos is None: pos=tooth_center(min(remaining))
        tt=min(remaining,key=lambda q: math.dist(pos,tooth_center(q)))
        for tipname in (['beaver','universal'] if strategy=='beaver' else ['universal']):
            power,rad,resid=TIPS[tipname]
            if tipname=='universal' and strategy=='beaver': t+=0.3   # 팁 바꾸는 시간
            while True:
                mine={c:v for c,v in cells.items() if v[2]==tt and not (resid and v[3] and v[0]<=v[1]*0.3+1e-6)}
                if not mine: break
                # 이빨 픽셀 위의 위치 중 가장 많은 칸을 덮는 곳 (후보: 칸 중심들)
                best=None;bc=-1
                for c in mine:
                    p=center(c)
                    if cls[int(p[1]),int(p[0])]!=1: continue
                    k=sum(1 for d in mine if math.dist(p,center(d))<=rad)
                    if k>bc: bc=k;best=p
                t+=math.dist(pos,best)/move_speed+reaction; pos=best
                # 그 자리에서 칸이 다 떨어질 때까지 (덮는 칸 중 가장 오래 걸리는 것)
                cover=[d for d in mine if math.dist(pos,center(d))<=rad]
                need=0
                for d in cover:
                    v=cells[d]; floor=v[1]*0.3 if (resid and v[3]) else 0
                    need=max(need,(v[0]-floor)/power)
                t+=need
                for d in cover:
                    v=cells[d]; floor=v[1]*0.3 if (resid and v[3]) else 0
                    v[0]=floor
                    if v[0]<=1e-6: del cells[d]
    return t
for sp in ['dog','cat']:
    cls,tid,tc=load(sp)
    for lv,(n,w,T) in LV.items():
        for strat in ['universal','beaver']:
            for speed,react,label in ((400,0.15,'숙련'),(250,0.3,'보통')):
                ts=[]
                for seed in range(40):
                    rng=random.Random(seed); tot=0
                    for side in range(2):
                        tot+=play(gen(tc,n,w,rng),cls,tid,strat,speed,react)
                    ts.append(tot+0.7)  # 면 바꾸기
                print(sp,lv,strat,label,'평균 %.0f초 최대 %.0f초 / 제한 %d초'%(np.mean(ts),max(ts),T))
