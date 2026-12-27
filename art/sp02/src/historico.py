"""São Paulo histórico. Composições autorais condensadas para os lotes da SP02."""
from math import cos, sin, pi, tau

CREME='f6e8c7'
OCRE='cc9661'
PEDRA='b9ac9b'
SOMBRA='746c62'
ARDOSIA='334351'
PATINA='428582'
FERRO='2a494b'
OURO='edae48'
VIDRO='2c4e67'
CAL='fff6de'
BARRO='b75436'
MADEIRA='653b31'

def _lathe(g,x,y,levels,tint,n=10):
    """Clockwise-looking-out frusta, with a flat cap or a sharp finial."""
    rings=[[(x+r*cos(i*tau/n),y+r*sin(i*tau/n),z) for i in range(n)] for z,r in levels]
    for a,b in zip(rings,rings[1:]):
        for i in range(n):
            j=(i+1)%n
            g.quad([a[i],a[j],b[j],b[i]],tint)
    if levels[-1][1]>0:
        g.quad(rings[-1],tint)

def _gable(g,x,y,z,w,d,h,roof,wall):
    p=[(x-w/2,y-d/2,z),(x+w/2,y-d/2,z),(x,y-d/2,z+h)]
    q=[(u,v+d,b) for u,v,b in p]
    g.quad(p,wall)
    g.quad(q[::-1],wall)
    g.quad([p[0],p[2],q[2],q[0]],roof)
    g.quad([p[2],p[1],q[1],q[2]],roof)

def _hip(g,x,y,z,w,d,up,ratio,color):
    a=[(x+i*w/2,y+j*d/2,z) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    b=[(x+(u-x)*ratio,y+(v-y)*ratio,z+up) for u,v,_ in a]
    for i in range(4):
        g.quad([a[i-1],a[i],b[i],b[i-1]],color)
    if ratio: g.quad(b,color)

def _arch(g,x,y,z,w,h,color,point=False,side=0):
    # Flat reliefs keep distant fenestration legible without bevels.
    r=w/2
    spring=h-min(h*.46,r*(1.8 if point else 1))
    if point:
        profile=[(1,0),(.87,.4),(.56,.74),(0,1),(-.56,.74),(-.87,.4),(-1,0)]
    else: profile=[(cos(i*pi/8),sin(i*pi/8)) for i in range(9)]
    coords=[(-r,0),(r,0)]+[(r*u,spring+v*(h-spring)) for u,v in profile]
    g.quad([(x,y+u*side,z+v) if side else (x+u,y,z+v) for u,v in coords],color)

def _disc(g,x,y,z,r,col,n=20):
    g.quad([(x+r*cos(i*tau/n),y,z+r*sin(i*tau/n)) for i in range(n)],col)

def _clock(g,x,y,z,r):
    for j,(s,c) in enumerate([(1.15,FERRO),(1.07,OURO),(1,CREME)]):
        _disc(g,x,y-.04*j,z,r*s,c,24)
    for i in range(12):
        a=i*tau/12
        g.quad([(x+r*s*cos(a+da),y-.12,z+r*s*sin(a+da))
                for s,da in [(.77,-.046),(.95,-.046),(.95,.046),(.77,.046)]],ARDOSIA)
    for a,l in [(pi*.85,.62),(pi*.22,.81)]:
        g.beam((x,y-.17,z),(x+l*r*cos(a),y-.17,z+l*r*sin(a)),r*.047,FERRO)
    _disc(g,x,y-.29,z,r*.12,OURO)

def _cross(g,x,y,z,scale=1):
    g.box((x,y,z+scale),(scale*.2,scale*.2,scale*2),OURO)
    g.box((x,y,z+scale*1.38),(scale*1.18,scale*.22,scale*.18),OURO)

def _steps(g,x,y,w,h,n):
    for i in range(n):
        g.box((x,y-.52*(i+.5),h*(n-i)/2),(w+.44*i,.53,h*(n-i)),PEDRA if i%2 else 'd1c3aa')

def _palm(g,x,y,n):
    h=6+(n%5)
    g.cyl((x,y,h/2),.22,h,'82634b',7)
    for i in range(11):
        a=tau*i/11+n
        v=(cos(a),sin(a))
        def p(d,s,z):return x+v[0]*d-v[1]*s,y+v[1]*d+v[0]*s,h+z
        pts=[p(0,0,0),p(1.9,-.48,.72),p(3.35,0,-.95+i%3*.9),p(1.9,.48,.72)]
        g.quad(pts,['528338','608e39','378254'][i%3])
        g.quad(pts[::-1],'34593a')

def _forecourt(g,depth=24):
    g.box((0,-36+depth/2,.038),(68,depth,.1),'d9c8ad')
    for i in range(-3,4):
        g.box((i*9,-36+depth/2,.101),(.22,depth,.026),'867967')
    for i in range(int(depth/5)):
        g.box((0,-34+i*5,.102),(68,.18,.03),'998774')

def se(g):
    """Nave com contrafortes, cruzeiro octogonal, cúpula e torres da Sé."""
    _forecourt(g,35)
    for s in [-1,1]:
        for i in range(4):
            x,y=s*(26-i*2),-31+7*i
            g.cyl((x,y,.31),2.15,.46,PEDRA,10)
            g.cyl((x,y,.56),1.91,.08,'72904f',10)
            _palm(g,x,y,i+1)
    g.cyl((0,-27,.47),1.7,.78,SOMBRA,6)
    g.cyl((0,-27,1.55),.72,1.6,PEDRA,6)
    _lathe(g,0,-27,[(2.33,.83),(2.73,0)],OURO,6)
    _steps(g,0,-7,33,.2,10)
    g.box((0,16,9),(25,39,18),PEDRA)
    g.box((0,16,16.4),(15.6,39,13.4),'908c80')
    _gable(g,0,16,22.9,16.2,39.6,6,PATINA,PEDRA)
    g.box((0,21,10.2),(38,10,20.4),PEDRA)
    g.box((0,21,20.4),(38.8,10.5,.54),PATINA)
    _hip(g,0,21,20.65,38.8,10.55,3.4,.56,PATINA)
    for s in [-1,1]:
        for y in [4,9,14,29,34]:
            g.box((s*12.75,y,8.75),(1.12,.9,17.5),'948a7b')
            g.beam((s*13,y,14),(s*7.9,y,21),.56,'cabfa7',6)
            _lathe(g,s*13,y,[(17,.76),(20,0)],PEDRA,5)
        for y in [6.5,11.5,31.5]:
            _arch(g,12.54*s,y,5,3.8,10,VIDRO,True,s)
        for y in [17.9,21,24.1]:
            _arch(g,19.07*s,y,3,2.4,14,VIDRO,True,s)
        x=s*12.3
        g.box((x,-1,17.7),(9.6,10,35.4),'b6afa1')
        for z in (2.4,12.3,21,33.2,35.4):
            g.box((x,-1,z),(10.55,10.9,.51),'d5cdb6')
        for t in [-1,1]:
            for k in [-1,1]:
                u,v=x+t*4.28,-1+k*4.46
                g.box((u,v,18.2),(1.39,1.52,36.4),'d2c9b7')
                _lathe(g,u,v,[(36,.87),(37,1.23),(42.5,0)],'88877f',6)
        for j in [-1,1]:
            for z,h in [(14,6),(23,9.6)]:
                _arch(g,x+j*1.57,-6.06,z,2.25,h,ARDOSIA,True)
                _arch(g,x+s*4.86,-1+j*1.57,z,2.14,h,ARDOSIA,True,s)
                for a in range(int(h)-2):
                    g.box((x+j*1.57,-6.16,z+.28+a),(2,.24,.13),'777675')
        _lathe(g,x,-1,[(35,4.76),(39,3.96),(56,.33),(58,0)],'767c78',8)
        for k in range(8):
            a=k*tau/8
            g.beam((x+4.82*cos(a),-1+4.82*sin(a),35.5),(x,-1,57.1),.18,'b9b8a7',4)
        _cross(g,x,-1,57,1.33)
    g.cyl((0,21,26),8.4,7,PEDRA,16)
    g.cyl((0,21,29.6),9,.66,'ddd0b3',16)
    _lathe(g,0,21,[(29.9,8.65),(33,8.16),(36,6.5),(38,4.4),(39.4,1.65)],PATINA,16)
    for i in range(12):
        a=i*tau/12
        g.cyl((8.42*cos(a),21+8.42*sin(a),26.4),.37,5.8,CREME,6)
        for (r,z),(rr,zz) in zip([(8.7,30),(8.2,33),(6.6,36),(4.5,38)],[(8.2,33),(6.6,36),(4.5,38),(1.55,39.5)]):
            g.beam((r*cos(a),21+r*sin(a),z),(rr*cos(a),21+rr*sin(a),zz),.114,'91b4a2',4)
    g.cyl((0,21,40.25),1.54,2.2,CREME,10)
    _lathe(g,0,21,[(41.35,1.8),(43,0)],FERRO,10)
    _cross(g,0,21,43,1.5)
    g.box((0,-5.1,12.05),(16.8,4,24.1),PEDRA)
    _gable(g,0,-5.1,24.1,17.6,4.4,8,ARDOSIA,'c8bfaf')
    _cross(g,0,-5,32,1.6)
    for s in [-1,1]:
        g.beam((8.8*s,-7.41,24),(0,-7.41,32.2),.28,CREME,5)
        _arch(g,s*12.3,-6.21,2,6,9,SOMBRA,True)
        _arch(g,s*12.3,-6.27,2,4.8,7.6,MADEIRA,True)
    for i,c in enumerate([SOMBRA,'c7b9a2',ARDOSIA,MADEIRA]):
        _arch(g,0,-7.15-i*.11,2,11-i*1.32,12-i*1.22,c,True)
    g.box((0,-7.54,6),(.5,.44,8.5),PEDRA)
    for i,(r,c) in enumerate([(5.55,CREME),(5.18,SOMBRA),(4.88,ARDOSIA)]):
        _disc(g,0,-7.16-.05*i,19.43,r,c,32)
    for i in range(16):
        a=i*tau/16
        def pt(r,d): return r*cos(a+d),-7.36,19.43+r*sin(a+d)
        g.quad([pt(.9,0),pt(3.52,-.149),pt(4.69,0),pt(3.52,.149)],['5da5aa','bd784a','668bbe'][i%3])
        g.beam(pt(1,.19),pt(4.8,.19),.084,CREME,4)
    _disc(g,0,-7.5,19.43,.83,OURO)

def theatro(g):
    _forecourt(g,32)
    g.box((0,17,11.6),(43,35,23.2),OCRE)
    _hip(g,0,17,23,44.4,36.4,4,.65,FERRO)
    g.box((0,23,26),(26,18,9),'b4814c')
    _hip(g,0,23,30.5,27,19,3,.66,PATINA)
    g.box((0,-2,10.5),(38,9,21),OCRE)
    for j in (-1,1):
        x=j*20.5
        g.box((x,-.5,11),(8,12,22),'daa965')
        _hip(g,x,-.5,22,9.1,13.1,4.7,.53,PATINA)
        g.box((x,-.5,26.86),(5.1,7.1,.48),FERRO)
        for v in [-1,1]:
            g.box((x+v*3.2,-6.8,11),(.85,1,22),CREME)
            for z in [5.7,17.6,21.85]:
                g.box((x,-.5,z),(9.35,13.35,.64),CREME)
        for y in range(8,34,4):
            _arch(g,j*21.55,y,8,3,10,ARDOSIA,False,j)
            g.box((j*21.6,y-1.86,12.7),(.48,.41,15),CREME)
        for z in (1.6,7.4,18.3,22.3):
            g.box((j*21.6,19.8,z),(.74,29.8,.64),CREME)
        _arch(g,x,-6.55,7.2,4.9,9.6,FERRO)
        _disc(g,x,-6.67,19.8,1.54,'9a633a')
        _disc(g,x,-6.73,19.8,1.2,OURO)
        g.cyl((x,-.5,27.6),.41,1.25,OURO,8)
    for z in [1.5,6.6,17.6,19.8,21]:
        g.box((0,-6.65,z),(33,1.2,.5),CREME)
    for i in range(-2,3):
        x=i*6.35
        _arch(g,x,-6.6,1.5,4.9,4.9,MADEIRA)
        _arch(g,x,-6.68,7.2,5.6,9.6,CREME)
        _arch(g,x,-6.74,7.2,4.82,9,VIDRO)
        for j in [-1,0,1]:
            g.box((x+1.2*j,-6.8,11),(.1,.08,7.5),OCRE)
        g.box((x,-6.82,13.75),(4.74,.1,.13),OCRE)
        for j in range(-5,6):
            g.cyl((x+.48*j,-7.91,7.94),.119,1.23,CREME,6)
    for j in range(6):
        x=(j-2.5)*6.35
        for u in [x-.38,x+.38]:
            g.cyl((u,-7.36,12.07),.39,9.48,'eed7ac',8)
            for z in [7.46,16.8]:
                g.box((u,-7.36,z),(1.04,1.12,.66),CREME)
        g.box((x,-7.22,4.24),(1.31,1.54,5.48),PEDRA)
        g.cyl((x,-6.85,21.84),.51,1.48,CREME,8)
    for z in [7,8.6]:
        g.box((0,-7.81,z),(32.8,1 if z>8 else 2.9,.33),CREME)
    g.box((0,-6.99,18.67),(17,.32,1.52),'9c5528')
    g.text('THEATRO MUNICIPAL',(0,-7.21,18.75),15,.93,CREME)
    _steps(g,0,-7.9,34,.18,9)
    # Praça Ramos de Azevedo, shallow reflecting pool and bronze group.
    for r,z,c in [(6,.34,PEDRA),(5.56,.58,'469194'),(2.2,.8,CREME),(1.3,1.7,OCRE)]:
        g.cyl((0,-24,z),r,.51 if r>2 else 2,c,16)
    _lathe(g,0,-24,[(2.65,1.44),(4,.67),(5.56,1.05),(6,.48)],PATINA,8)
    for s in [-1,1]:
        g.beam((0,-24,4.92),(s*1.76,-24,6.1),.26,PATINA)
        for i in [-1,1]:
            g.box((s*21,-21+i*7,.27),(12,11,.31),'65964b')
            _palm(g,s*21,-21+i*7,2)
