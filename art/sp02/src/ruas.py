"""Continuous street surfaces. All children share the same lattice as the route graph."""
from plano import *
from mesh import Mesh
from math import atan2,pi
ASPH='676b73'
WHITE='fff6df'
YELLOW='ffb72d'
IRON='244243'

def patch(g,a,b,c,d,z,color=ASPH,mat=2):
    g.gloss=mat
    g.quad([(*xy(u,v),z(u,v)) for u,v in [(a,b),(c,b),(c,d),(a,d)]],color)
    g.gloss=0

def vertical(g,i,j):
    w=VW[i]/DX/2
    f=lambda u,v:grade(i,v)
    for k in range(8):
        v=j+k/8
        patch(g,i-w,v,i+w,v+.125,f)
    if i in (5,7):
        for k in range(8):
            a=j+k/8
            b=a+.125
            if f(i,(a+b)/2)>=level((a+b)/2)-.01:continue
            for s in [-1,1]:
                u=i+w*s
                pts=[(*xy(u,v),z) for v,z in [(a,f(i,a)-.11),(b,f(i,b)-.11),(b,level(b)+.46),(a,level(a)+.46)]]
                g.quad(pts[::(-s)],'a6a59a')
                g.quad(pts[::s],'cac6b6')
                g.beam((*xy(u,a),level(a)+.48),(*xy(u,b),level(b)+.48),.12,'dbcaad')
            if (i==7 and 11.5<=a<14.5) or (i==5 and 1.25<=a<2.75):
                patch(g,i-w,a,i+w,b,lambda u,v:level(v)-.47,'938f7f',0)
                g.quad([(*xy(u,v),level(v)-.76) for u,v in [(i-w,a),(i-w,b),(i+w,b),(i+w,a)]],'969488')
                g.gloss=9
                for s in [-1,1]:
                    g.beam((*xy(i+w*.68*s,a),level(a)-.84),(*xy(i+w*.68*s,b),level(b)-.84),.096,'ffeeaf')
                g.gloss=0
    marks(g,i,j,False)

def horizontal(g,i,j):
    w=HW[j]/DY/2
    a=i+VW[i]/DX/2
    b=i+1-VW[i+1]/DX/2
    f=lambda u,v:deck(u,j)+level(v)-level(j)
    if separated(i,j):a=i
    if separated(i+1,j):b=i+1
    for k in range(8 if j==9 else 1):
        m=8 if j==9 else 1
        x=a+(b-a)*k/m
        end=a+(b-a)*(k+1)/m
        patch(g,x,j-w,end,j+w,f)
        if j==9 and 3<=i<=10:
            for s in [-1,1]:
                v=j+w*s
                a1=(*xy(x,v),f(x,v))
                b1=(*xy(end,v),f(end,v))
                for delta,tint in [(-.55,'857e76'),(.27,'d6d0b9')]:
                    g.beam((a1[0],a1[1],a1[2]+delta),(b1[0],b1[1],b1[2]+delta),.58,tint,6)
            if k in (2,6) and f(x,j)>2:
                g.box((*xy(x,j),f(x,j)*.5),(1.65,6,f(x,j)),'ada79c')
            g.quad([(*xy(u,v),f(u,v)-.56) for u,v in [(x,j-w),(x,j+w),(end,j+w),(end,j-w)]],'777574')
    if j==9 and 3<=i<=10:
        patch(g,i+VW[i]/DX/2,j-w,i+1-VW[i+1]/DX/2,j+w,lambda u,v:level(v)-.08,'a79b86',3)
    marks(g,i,j,True)

def marks(g,i,j,flat):
    w=(HW[j] if flat else VW[i])/2
    length=DX if flat else DY
    half=(VW[i] if flat else HW[j])/2
    finish=(VW[i+1] if flat else HW[j+1])/2
    def draw(start,end,left,right,col):
        if flat:
            patch(g,i+start/DX,j+left/DY,i+end/DX,j+right/DY,lambda u,v:deck(u,j)+level(v)-level(j)+.025,col,8)
        else:
            patch(g,i+left/DX,j+start/DY,i+right/DX,j+end/DY,lambda u,v:grade(i,v)+.025,col,8)
    lo=half+5
    hi=length-finish-5
    if separated(i,j):lo=0
    if separated(i+int(flat),j+int(not flat)):hi=length
    # Continuous centre lines with the same cuts as the road.
    for side in [-1,1]:
        for n in range(8):
            a=max(lo,n*length/8)
            b=min(hi,(n+1)*length/8)
            if b<=a: continue
            if w>=7: draw(a,b,side*.21-.07,side*.21+.07,YELLOW)
            elif side==1:draw(a,b,-.085,.085,YELLOW)
            if w>=9:draw(a,b,side*(w-.46)-.09,side*(w-.46)+.09,WHITE)
        if w>=7:
            for k in range(10,99,7):
                if lo<k and k+3<hi:draw(k,k+3,side*w*.5-.08,side*w*.5+.08,WHITE)
    if w>=7 or half>=8 or finish>=8:
        for p in (lo-3.75,hi+1):
            if 0<p<length-3:
                for k in range(int(2*w)-1):
                    draw(p,p+2.68,k-w+.48,k-w+1.02,WHITE)

def lot_surface(g,i,j):
    u0,u1=i+VW[i]/DX/2,i+1-VW[i+1]/DX/2
    v0,v1=j+HW[j]/DY/2,j+1-HW[j+1]/DY/2
    f=lambda u,v:level(v)
    patch(g,u0,v0,u1,v1,f,'c4b9a9',3)
    k=alley(i,j)
    top=lambda u,v:level(v)+.018
    if k==1:patch(g,i+.465,v0,i+.535,v1,top)
    elif k==2:patch(g,u0,j+.468,u1,j+.532,top)
    elif k>=3:
        def diagonal(t):
            return i+1-t if k==4 else i+t
        # Clip the shortcut to the pavement. No asphalt patches over other roads.
        pts=[(u0,v0),(u1,v0),(u1,v1),(u0,v1)]
        for side in [1,-1]:
            clipped=[]
            dist=lambda a:side*(a[0]-diagonal(a[1]-j))-.061
            for a,b in zip(pts,pts[1:]+pts[:1]):
                A,B=dist(a),dist(b)
                if A<=0:clipped.append(a)
                if (A>0)!=(B>0):clipped.append(tuple(x+(y-x)*A/(A-B) for x,y in zip(a,b)))
            pts=clipped
        g.gloss=2
        g.quad([(*xy(u,v),top(u,v)) for u,v in pts],ASPH)
        g.gloss=0
    if j==2 or j==1 or 10<=j<=14:
        for edge in [v0+.013,v1-.013]:
            if not k:patch(g,u0+.018,edge,u1-.018,edge+.003,top,'f1b138',8)
    return u0,v0,u1,v1

def bridges(g):
    # Plazas above the expressway. No turn from the bridge onto the lower road.
    for j in (12,14):
        w=HW[j]/DY/2
        for s in [-1,1]:
            v=j+w*s
            tone='377174' if j==14 else 'bba586'
            for k in range(48):
                a=6.12+k*1.76/48
                b=a+1.76/48
                p=lambda u,z:(*xy(u,v),z)
                g.beam(p(a,.24),p(b,.24),.27,tone,5)
                g.beam(p(a,1.24),p(b,1.24),.073,IRON,4)
                g.beam(p(a,.28),p(a,1.25),.063,IRON,4)
                if j==14:
                    g.beam(p(a,.31),p(b,1.21),.061,tone)
                    g.beam(p(a,1.21),p(b,.31),.061,tone)
                else:
                    for n in range(1,6):
                        u=a+(b-a)*n/6
                        g.cyl(p(u,.8),.074,1,IRON,5)
                if k%6==0:
                    g.cyl(p(a,2.3),.145,4.6,tone,6)
                    g.gloss=9
                    g.cyl(p(a,4.75),.32,.67,'ffe59d',6)
                    g.gloss=0
                    g.cyl(p(a,5.14),.39,.14,IRON,6)
                if j==14 and 4<=k<44:
                    arch=lambda n:1.3+3.8*abs(sin(pi*(n-4)/10))
                    g.beam(p(a,arch(k)),p(b,arch(k+1)),.145,tone,6)
                    g.beam(p(a,1.25),p(a,arch(k)+.08),.062,IRON,5)
    for j in (1,2,3,11,12,13,14,15):
        i=5 if j<4 else 7
        w=VW[i]/DX/2
        h=level(j)-.34
        for s in [-1,1]:
            g.beam((*xy(i-w,j+s*HW[j]/DY/2),h),(*xy(i+w,j+s*HW[j]/DY/2),h),.38,'adb0a9',6)
        g.quad([(*xy(i+a*w,j+s*HW[j]/DY/2),h-.21) for a,s in [(-1,-1),(-1,1),(1,1),(1,-1)]],'75716b')
    for i,j,s in [(5,1.25,-1),(5,2.75,1),(7,11.5,-1),(7,14.5,1)]:
        x,y=xy(i,j)
        w=VW[i]/2
        h=level(j)
        g.box((x,y,h-.38),(w*2+.65,1.25,1.2),'aba498')
        for side in (-1,1):
            g.box((x+side*w,y,h-4.3),(.75,1.32,9),'b7ac95')
            for n in range(8):
                g.box((x+side*(w-.4),y,h-8+n*.5),(.12,1.34,.5),YELLOW if n%2 else '242738')
