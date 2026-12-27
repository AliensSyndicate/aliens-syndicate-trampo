from math import pi,cos,sin
from random import Random
from mesh import Mesh
from facades import PAPER,INK,GLAZING

def spire():
    """Layered landmark for the long view up the avenue."""
    g=Mesh()
    tile='ebe2cd'
    def floor(z,top,w,d,tone,bays):
        h=top-z
        g.box((0,0,z+h/2),(w,d,h),tone)
        g.box((0,0,top),(w+.7,d+.7,.55),tile)
        for i in range(bays):
            x=(i-(bays-1)*.5)*(w-1.5)/bays
            g.box((x,0,z+h/2),((w-1.6)*.68/bays,d+.12,h-1.2),'405a66')
            g.box((0,x*d/w,z+h/2),(w+.12,(d-1.5)*.68/bays,h-1.2),'405a66')
        for j in range(3,int(h)-1,3):
            g.box((0,0,z+j),(w+.19,d+.19,.61),tone)
        for side in (-1,1):
            g.box((side*(w*.5-.55),0,top-h*.48),(.63,d+.65,h*.99),tile)
    floor(-5,16,17,21,'d3b989',8)
    floor(16,52,15.5,19,'dbd2c1',9)
    floor(52,68,12.8,15,'e1d1b0',6)
    floor(68,76,9,10,'ede0be',5)
    floor(76,81,6,7,'ced0c8',4)
    for i in range(5):
        g.cyl((0,0,81.6+i*.78),3.6-i*.45,.8,tile,16)
    g.cyl((0,0,89),.16,9,INK,8)
    # two-sided pennant
    for i in range(3):
        a=(i*1.6,0,91.7-i*.2)
        b=((i+1)*1.6,0,91.5-i*.2)
        pts=[a,b,(b[0],0,b[2]+1.78),(a[0],0,a[2]+1.78)]
        g.quad(pts,'009671')
        g.quad([(x,y+.025,z) for x,y,z in pts[::-1]],'009671')
    return g

def sweep():
    """Continuous curved sunshades on an original S-plan slab."""
    g=Mesh()
    rng=Random(70)
    def point(i,front,z):
        x=96*(i/32-.5)
        return x,9*sin(x*.068)+front,z
    for i in range(32):
        p=lambda j,a,z:point(i+j,a,z)
        for j in range(20):
            z=j*3
            col=rng.choice(GLAZING)
            if j==0:
                g.quad([p(0,-6,-8),p(1,-6,-8),p(1,-6,0),p(0,-6,0)],INK)
            g.quad([p(0,-6,z),p(1,-6,z),p(1,-6,z+3),p(0,-6,z+3)],col)
            g.quad([p(1,6,z),p(0,6,z),p(0,6,z+3),p(1,6,z+3)],col)
            for dz in (0,1.5):
                g.quad([p(0,-7,z+dz),p(1,-7,z+dz),p(1,-7,z+dz+.44),p(0,-7,z+dz+.44)],'f8ead6')
                g.quad([p(0,-7,z+dz+.44),p(1,-7,z+dz+.44),p(1,-6,z+dz+.44),p(0,-6,z+dz+.44)],PAPER)
        g.quad([p(0,-7,60),p(1,-7,60),p(1,6,60),p(0,6,60)],'b6ad9b')
        g.quad([p(0,-7,59.5),p(1,-7,59.5),p(1,-7,60),p(0,-7,60)],PAPER)
    for i in (0,32):
        g.box(point(i,0,27),(.8,14,66),PAPER)
    for i in (3,8,16,24,29):
        g.box(point(i,0,61),(6,6,2),'ccbdac')
    return g

def backdrop():
    g=Mesh()
    rng=Random(292)
    for side in [-1,1]:
        for depth in range(2):
            for i in range(-10,11):
                for axis in [0,1]:
                    x,y=(side*(148+depth*53),i*27) if not axis else (i*27,side*(227+depth*54))
                    if y==227 and 30<x<161: continue
                    w=rng.randint(15,24)
                    h=rng.randint(23,74)+depth*20
                    tint=rng.choice(['a8a8a4','b3bfc5','d0c4b2','c7beb6','afbfbc','d5c3ab'])
                    g.box((x,y,(h-12)/2),(w,19,h+12),tint)
                    g.box((x,y,h+1.8),(w*.6,13,3.6),tint)
                    for k in range(6,h-2,5):
                        if axis: g.box((x,y-side*9.6,k),(w*.86,.3,2.4),'73878e')
                        else: g.box((x-side*(w/2+.1),y,k),(.3,16,2.4),'73878e')
    return g

def viaduct():
    # Decorative, outside the north limit. The roadway remains inside y <= 148.
    g=Mesh()
    iron='28504d'
    stone='c2ac92'
    coping='e3d2b6'
    g.box((0,0,6.63),(173,10,.85),stone)
    g.box((0,0,7.08),(173,9.88,.12),'52565a')
    for side in [-1,1]:
        y=side*4.84
        g.box((0,y,6.31),(173,.69,.27),'746759')
        g.box((0,y,6.98),(173,.9,.29),coping)
        g.box((0,y,7.3),(173,.32,.36),stone)
        g.box((0,y,8.38),(173,.17,.16),iron)
        for j in range(-43,44):
            x=j*2
            g.box((x,y,7.92),(.09,.12,.94),iron)
            if j<43:
                for s in [-1,1]:
                    g.beam((x,y,7.93+s*.38),(x+2,y,7.93-s*.38),.038,iron,4)
        for j in range(-3,4):
            x=j*24
            # Arch ribs under each span. Quadratic profile.
            for k in range(12):
                a=k*2-12
                b=a+2
                def spring(u):
                    return 5.9-3.55*(u/12)**2
                for dy in [-.25,.25]:
                    pts=[(x+a,y+dy,spring(a)),(x+b,y+dy,spring(b)),(x+b,y+dy,6.26),(x+a,y+dy,6.26)]
                    g.quad(pts if dy<0 else pts[::-1],stone)
                g.quad([(x+a,y+.25,spring(a)),(x+b,y+.25,spring(b)),(x+b,y-.25,spring(b)),(x+a,y-.25,spring(a))],'887668')
                g.quad([(x+a,y-.28,spring(a)),(x+b,y-.28,spring(b)),(x+b,y-.28,spring(b)+.22),(x+a,y-.28,spring(a)+.22)],coping)
        for j in range(-4,4):
            x=12+j*24
            g.box((x,y,2.2),(2.4,1.22,10.8),stone)
            g.box((x,y,7.83),(1.24,.84,1.32),stone)
            g.box((x,y,8.5),(1.52,1.02,.16),coping)
            g.cyl((x,y,10.17),.086,3.22,iron,7)
            for s in [-1,1]:
                g.beam((x,y,11.3),(x+s*.55,y,11.8),.057,iron)
                g.cyl((x+s*.55,y,12.11),.238,.67,'ffedbf',6)
                g.cyl((x+s*.55,y,12.48),.28,.1,iron,6)
    return g
