"""Landmarks for SP02. Metres, local -Y towards the address, +Z up."""
from math import sin,cos,tau,pi
from random import Random

CONCRETE='b6b3a7'
CHALK='eee9d5'
CHARCOAL='232d33'
PALE='ded5c0'
STONE='a4917b'
GLASS=['38535e','284250','567881','385966','63818c','456775']
STEEL='596870'
RED='d52924'


def _glass(g,p,s,c):
    g.gloss=1
    g.box(p,s,c)
    g.gloss=0


def _panel(g,pt,span,h,c):
    x,y,z=pt
    g.quad([(x-span/2,y,z),(x+span/2,y,z),(x+span/2,y,z+h),(x-span/2,y,z+h)],c)


def _plant(g,x,y,z,h,r,rng,full=False):
    """Angular, low-cost crowns with warm top highlights."""
    tint=rng.choice([('1a442d','3a6f3e','609345','8bb951'),('29483b','286c54','559452','97bc67'),
                     ('273f32','496931','859545','afb655'),('1d4136','276645','4a8044','70a856')])
    g.cyl((x,y,z+h*.32),h*.018,.64*h,'614a35',5)
    for j in range(3 if full else 1):
        ox=x+(0 if j==0 else (j*2-3)*r*.54)
        oy=y+rng.uniform(-.18,.18)*r
        scale=r if j==0 else .65*r
        oz=z+h-.72*scale-j*.12*h
        if j:
            g.beam((x,y,z+h*.42),(ox,oy,oz),h*.011,'604b3d',4)
        pts=[]
        for k in range(2):
            row=[]
            for i in range(6):
                a=i*tau/6+k*.26
                d=scale*rng.uniform(.83,1.04)
                row.append((ox+cos(a)*d,oy+sin(a)*d,oz+scale*(-.49+.78*k+rng.uniform(-.22,.22))))
            pts.append(row)
        for i in range(6):
            n=(i+1)%6
            g.quad([(ox,oy,oz-.95*scale),pts[0][n],pts[0][i]],tint[0])
            g.quad([pts[0][i],pts[0][n],pts[1][n],pts[1][i]],tint[rng.randint(1,2)])
            g.quad([pts[1][i],pts[1][n],(ox,oy,oz+.86*scale)],tint[rng.randint(2,3)])


def _bench(g,x,y,z):
    for k in range(5):
        g.box((x,y-.32+k*.16,z+.48),(3,.14,.09),'9c5938')
    for sign in (-1,1):
        g.box((x+sign,y,z+.24),(.19,.65,.48),CHARCOAL)


def _planter(g,x,y,z,h,r,rng):
    g.cyl((x,y,z+.23),r*.74,.46,STONE,10)
    g.cyl((x,y,z+.48),r*.82,.13,PALE,10)
    g.cyl((x,y,z+.55),r*.72,.08,'638748',10)
    _plant(g,x,y,z+.58,h,r,rng,True)


def masp(g):
    rng=Random(1968)
    g.box((0,0,-.12),(79,74,.38),'bba58c')
    for x in range(-36,37,6):
        g.box((x,0,.076),(.039,74,.012),'897565')
    for y in range(-36,37,6):
        g.box((0,y,.077),(79,.034,.01),'897565')
    # Suspended gallery, broad clear plaza, paired portal frames.
    g.box((0,0,8.55),(68,28,1.3),CONCRETE)
    for x in range(-32,33,4):
        g.box((x,0,7.81),(.32,27.5,.21),'867e74')
    _glass(g,(0,0,14.5),(67.8,27.86,10.6),GLASS[1])
    for side in [-1,1]:
        for i in range(34):
            x=-33+2*i
            for k in range(2):
                z=9.3+5.26*k
                c=rng.choice(GLASS[2:] if k else GLASS[:4])
                pts=[(x-1,side*13.95,z),(x+1,side*13.95,z),(x+1,side*13.95,z+5.07),(x-1,side*13.95,z+5.07)]
                g.gloss=1
                g.quad(pts if side<0 else pts[::-1],c)
                g.gloss=0
            g.box((x-1,side*14,14.5),(.103,.17,10.6),CHARCOAL)
        for j in range(14):
            g.box((side*33.95,2*j-13,14.5),(.14,.11,10.6),CHARCOAL)
    for h in (9.23,11.6,14.55,16.9,19.78):
        g.box((0,0,h),(68.15,28.2,.16),STEEL)
    g.box((0,0,20.18),(68.28,28.26,.69),CONCRETE)
    for side in [-1,1]:
        for end in [-1,1]:
            x,y=36.12*side,9.1*end
            g.box((x,y,11.49),(2.92,2.36,22.98),RED)
            g.box((x,y,.33),(3.28,2.74,.66),'903526')
        g.box((0,9.1*side,21.66),(75.3,2.36,2.98),RED)
        g.box((0,9.1*side,23.19),(75.4,2.44,.1),'ae3027')
    for i in range(4):
        g.box((-19+i*12,0,21.05),(8,4,1.16),'c9c7bc')
    g.box((20,-7,4.25),(4.4,5,8.5),'353f42')
    for j in range(5):
        g.box((20,-9.55,1+j*1.5),(4.44,.09,.19),CONCRETE)
    # Folded stair behind the glass perimeter.
    for j in range(40):
        g.box((-27+j*.39,-8.45,.24+.2*j),(.45,4,.29),PALE)
    for y in (-10.43,-6.47):
        g.beam((-27,y,.16),(-11.42,y,8.1),.24,CONCRETE,5)
        g.beam((-27,y,1.28),(-11.42,y,9.22),.055,CHARCOAL)
        for i in range(9):
            g.box((-27+1.95*i,y,.69+i),(.07,.08,1.12),CHARCOAL)
    g.box((-30,-23,3.05),(2.8,.46,6.1),'ab2020')
    g.text('MASP',(-30,-23.25,5.1),2.47,.89,'fff9e7')
    for x in [-31,31]:
        _planter(g,x,24,.07,10,3,rng)
        _bench(g,x,19,.08)
    for x in [-24,-16,8,16,24]:
        g.box((x,-25,.24),(4.2,1,.39),'c6b09b')


def fiesp(g):
    rng=Random(74)
    g.box((0,0,-.16),(79,74,.44),STONE)
    g.box((0,7,1.3),(62,42,2.6),STEEL)
    _glass(g,(0,7,6.3),(61,41,7.4),GLASS[1])
    for i in range(20):
        g.box((-28.5+i*3,-13.64,6.15),(.21,.47,7.7),STEEL)
    for j in range(13):
        g.box((0,-19.17+.41*j,.16+.2*j),(29,.43,.25),PALE)
    for x in [-24,24]:
        _planter(g,x,-22,.07,9,3.35,rng)
        _bench(g,x,-27,.08)
    # Narrow top; dark horizontal slats and a luminous graphic field.
    def corner(s,t,z):
        f=(z-10)/70
        return (s*(35-21*f),6+t*(21-10*f),z)
    for i in range(22):
        z=10+i*3.14
        for s in [-1,1]:
            pts=[corner(-1,s,z),corner(1,s,z),corner(1,s,z+3.14),corner(-1,s,z+3.14)]
            g.quad(pts if s<0 else pts[::-1],rng.choice(['283941','273439','20333c','1f3036']))
            pts=[corner(s,-1,z),corner(s,1,z),corner(s,1,z+3.14),corner(s,-1,z+3.14)]
            g.quad(pts if s>0 else pts[::-1],'404548')
        for k in range(3):
            h=z+k*1.04
            w,d,_=corner(1,1,h)
            g.box((0,6,h),(2*w+.56,2*(d-6)+.64,.24),'6c7175')
    for s in [-1,1]:
        for t in [-1,1]:
            g.beam(corner(s,t,10),corner(s,t,79.1),.55,'8c8a86',5)
    g.box((0,6,79.32),(29,23,.63),STEEL)
    g.box((0,6,80.45),(23,17,1.8),'474f57')
    for k in range(44):
        z=21+k*.95
        w,d,_=corner(1,-1,z)
        for x in [-1,1]:
            pos=x*(abs(k-22)*.39+1.3)
            g.box((pos,d-.47,z),(2.9,.25,.4),'34bfd3' if k<22 else 'b1d5db')
    g.box((0,-15.23,12.1),(34,1,4.48),CHARCOAL)
    g.text('FIESP',(0,-15.78,12.11),14,2.97,CHALK)
    g.box((0,-17.3,9.9),(63,7,.53),'898a8b')


def nacional(g):
    rng=Random(1955)
    g.box((0,0,-.18),(79,74,.45),'c3bca7')
    _glass(g,(0,0,5.8),(72,57,11.6),GLASS[1])
    for s in [-1,1]:
        for k in range(16):
            g.box((-33.75+k*4.5,29*s,5.6),(.43,.69,11.2),CONCRETE)
        for i in range(8):
            g.box((36.2*s,-23+i*6.5,5.6),(.76,.34,11.2),CONCRETE)
    for z in (4.8,8.5,11.8):
        g.box((0,0,z),(76.5,64,.74),'cfcdbe')
    for j in range(55):
        g.box((-36.45+j*1.35,-31,8.15),(.37,.53,6.41),PALE)
    for j in range(12):
        x=-33+j*6
        g.box((x,-28.82,3.33),(5.69,.57,.64),rng.choice(['176164','bb5130','374e66','742e3b']))
    g.cyl((-15,-13,13),10,1.5,'b1bfc1',20)
    for i in range(6):
        g.cyl((-15,-13,13.82+i*.47),10-.24*i*i,.53,'b3d2d6',20)
    # The long horizontal tower and paired service cores.
    g.box((0,10,46),(69,21,68),STEEL)
    for i in range(23):
        z=12.2+i*2.89
        g.box((0,10,z),(70.4,22.4,.69),CHALK)
        for k in range(14):
            _panel(g,(-32.5+k*5,-.56,z+.44),4.87,1.96,rng.choice(GLASS))
    for x in range(-34,35,2):
        g.box((x,10,46),(.13,21.69,68),PALE)
    for x in (-29,22):
        g.box((x,20,48),(5,5.4,72),CONCRETE)
    g.box((0,10,80.05),(70.7,22.82,.64),CHALK)
    for j in (-1,1):
        g.box((j*12,9,82.9),(.5,1,6.2),STEEL)
    g.box((0,9,86.3),(30,1.42,5.32),CHARCOAL)
    g.text('12:40     26 °C',(0,8.24,86.43),23,3.3,'ffb336')
    g.box((0,-32,4.97),(32,.57,1.71),'46565b')
    g.text('CONJUNTO NACIONAL',(0,-32.32,4.98),26,1.12,CHALK)


def trianon(g):
    rng=Random(1892)
    g.box((0,0,-.1),(79,74,.3),PALE)
    for sx in [-1,1]:
        for sy in [-1,1]:
            x,y=19*sx,18*sy
            g.box((x,y,.08),(32,30,.18),'68884b')
            for i in range(5):
                for j in range(5):
                    tx=x-12+6*i+rng.uniform(-.85,.85)
                    ty=y-11+5.5*j+rng.uniform(-.75,.75)
                    r=rng.uniform(2.57,3.7)
                    _plant(g,tx,ty,0,rng.uniform(7,18),r,rng,j%3==0 and i%2==0)
            g.box((x,sy*33,.32),(33,.48,.65),STONE)
            g.box((x,sy*33,1.31),(33,.1,.12),'233e33')
            for k in range(21):
                g.box((x-16+k*1.6,33*sy,1.04),(.125,.125,.93),'264734')
            _bench(g,sx*5,sy*2,.05)
        g.box((sx*35,0,.36),(.44,66,.72),STONE)
        g.box((sx*3.3,-33.02,1.87),(.8,.81,3.74),'9a886f')
        g.box((sx*3.3,-33.02,3.74),(1.21,1.14,.28),PALE)
    g.box((0,-33.02,3.31),(6,.39,.88),'174835')
    g.text('TRIANON',(0,-33.23,3.32),4.95,.57,'ffeab4')
    g.cyl((0,0,.37),2.43,.74,CONCRETE)
    g.cyl((0,0,.751),2.16,.04,'3a887e')


def mirante(g):
    rng=Random(1938)
    g.box((0,0,-.14),(79,74,.4),STONE)
    for i in range(4):
        y=-22+10*i
        z=i*2.55
        g.box((0,y+6,(z+2.55)/2),(60,7,z+2.55),PALE)
        for j in range(15):
            g.box((0,y-2.45+j*.34,z+j*.17+.18),(22,.355,.21),CONCRETE)
        for s in [-1,1]:
            g.beam((s*10.8,y-2.6,z+1.2),(s*10.8,y+2.52,z+3.75),.063,CHARCOAL)
            for k in range(4):
                g.box((s*10.8,y-2.6+1.69*k,z+.65+k*.85),(.091,.095,1.13),CHARCOAL)
            g.box((s*20.6,y-.6,(z+2.55)/2),(19,6.4,z+2.55),'a48f76')
            _planter(g,s*22,y+4,z+2.56,6,2.56,rng)
            _bench(g,s*15,y+4,z+2.56)
    g.box((0,24,5.1),(60,16,10.2),STONE)
    for s in [-1,1]:
        _glass(g,(s*14,24,12.22),(22,11,4.1),GLASS[1])
        g.box((s*14,24,14.39),(24,15,.34),PALE)
        for k in range(8):
            g.box((s*(4+2.86*k),18.4,12.22),(.16,.33,4.08),CHARCOAL)
        g.box((s*14,17.86,13.63),(19,.45,1.05),'923b29')
        g.text('MIRANTE 9 DE JULHO' if s<0 else 'CAFÉ DO MIRANTE',(s*14,17.61,13.7),14,.68,CHALK)
    for s in [-1,1]:
        for i in range(5):
            _plant(g,s*34,-23+12*i,.04,12,3.3,rng,True)


def copan(g):
    rng=Random(1966)
    g.box((0,0,-.09),(79,74,.28),'b8ac96')
    g.box((0,0,3.3),(71,45,6.6),'415564')
    g.box((0,0,6.55),(72,46,1.1),PALE)
    for i in range(18):
        g.box((-34+i*4,-22.7,2.97),(.4,.65,6.1),'bda47d')
    g.box((0,-22.92,4.23),(20,.56,2.8),CHARCOAL)
    g.text('COPAN',(0,-23.23,4.27),13,1.89,CHALK)
    def pt(i,off,z):
        t=(i/18-.5)
        return t*75,sin(t*tau*.9)*12+off,z
    for i in range(18):
        front=lambda off,low,hi: [pt(i,off,low),pt(i+1,off,low),pt(i+1,off,hi),pt(i,off,hi)]
        horizontal=lambda f,b,z: [pt(i,f,z),pt(i+1,f,z),pt(i+1,b,z),pt(i,b,z)]
        g.quad(front(7,6,94)[::-1],rng.choice(GLASS))
        g.quad(horizontal(-7.85,7,94),CONCRETE)
        g.quad(horizontal(-7.85,7,6)[::-1],STEEL)
        for j in range(30):
            z=6+j*2.93
            g.gloss=1
            g.quad(front(-7,z,z+2.93),rng.choice(GLASS))
            g.gloss=0
            if j%3==0:
                g.quad(front(7.06,z,z+.57)[::-1],PALE)
            for k in (0,1.465):
                g.quad(front(-7.85,z+k,z+k+.44),CHALK)
                g.quad(horizontal(-7.85,-7,z+k+.44),PALE)
                g.quad(horizontal(-7.85,-7,z+k)[::-1],CONCRETE)
    for i in (0,18):
        g.box(pt(i,0,50),(.62,15.9,88),PALE)
    for i in (2,6,11,16):
        g.box(pt(i,0,95.39),(5.3,7,3),'d9cabb')
    for x in (-32,-19,19,32):
        _planter(g,x,-27,.07,8,3,rng)


def italia(g):
    rng=Random(1965)
    g.box((0,0,-.1),(79,74,.28),PALE)
    _glass(g,(0,1,5.67),(54,43,11.34),GLASS[1])
    for j in range(4):
        g.box((0,1,2.4+2.9*j),(56,45,.4),CONCRETE)
    for i in range(18):
        g.box((-25.5+i*3,-21,5.6),(.31,.48,11.2),PALE)
    # Thin projecting floor slabs, lozenge floor plate and service wings.
    def ring(radius):
        return [(cos(i*tau/18)*radius,sin(i*tau/18)*radius*.76) for i in range(18)]
    g.prism(ring(16.8),11,128,GLASS[0])
    for j in range(40):
        z=11+2.92*j
        g.prism(ring(17.97),z,z+.57,CHALK)
        g.prism(ring(17.63),z+1.2,z+1.41,'d1cabb')
    for k in range(18):
        a=k*tau/18
        g.box((cos(a)*16.9,sin(a)*12.84,69.5),(.28,.27,117),PALE)
    for side in [-1,1]:
        g.box((side*15,0,66),(6,8,114),'cbb99f')
        g.box((side*18,0,66),(.17,6.2,114),CONCRETE)
        g.box((side*20,11,22),(11,12,29),'ccc6b2')
        for j in range(9):
            g.box((side*20,11,12+2.82*j),(11.27,12.22,1.61),GLASS[3])
    g.prism(ring(18),127.68,128.72,PALE)
    g.prism(ring(16.5),128.72,133.06,'28424b')
    g.prism(ring(17),133.06,133.69,CHALK)
    g.cyl((0,0,135.5),8,4,CONCRETE,16)
    for k in (-4,0,4):
        h=22 if k==0 else 12
        g.cyl((k,1,137+h/2),.21,h,STEEL,6)
        for j in range(4):
            g.cyl((k,1,137+h*(j+1)/4),.233,.92,'b84d3d',6)
    g.box((0,-21.67,6.5),(28,.42,2.62),'384e54')
    g.text('EDIFÍCIO ITÁLIA',(0,-21.92,6.62),21,1.57,CHALK)
    for x in [-24,-11,11,24]:
        _planter(g,x,-26,.05,8,2.4,rng)
