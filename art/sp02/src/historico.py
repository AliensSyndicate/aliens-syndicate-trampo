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

def mosteiro(g):
    """Conjunto de São Bento com relógio azul e torres geminadas."""
    _forecourt(g,24)
    cor='d8c5a3'
    roof='40525a'
    g.box((0,12,11.5),(31,44,23),cor)
    _gable(g,0,12,23,31.6,45,6.5,roof,cor)
    for s in (-1,1):
        x=15*s
        g.box((x,-6,16.5),(9.5,12,33),cor)
        for k in [-1,1]:
            g.box((x+k*4.51,-6,16.5),(.6,12.65,33),'98846a')
            for z,h in [(5,6),(13,7),(24,6.7)]:
                _arch(g,x+k*1.72,-12.14,z,2.53,h,FERRO)
                _arch(g,s*19.81,-6+k*2,z,2.84,h,FERRO,False,s)
                if z==24:
                    for j in range(6):
                        g.box((x+k*1.72,-12.27,z+.4+j*.74),(2.57,.23,.21),SOMBRA)
        for z in [3.5,11.8,21,23,32,33]:
            g.box((x,-6,z),(10.4,12.95,.48),'a48b6b')
        _hip(g,x,-6,33.2,10.74,13.2,4.53,.67,roof)
        _hip(g,x,-6,37.73,7.2,8.84,4,.11,roof)
        _cross(g,x,-6,41.66)
        g.box((s*24,14,8.4),(16.74,39,16.8),'e4ceb0')
        _hip(g,s*24,14,16.8,17.28,39.51,3.64,.72,roof)
        for y in range(-3,32,4):
            for z in [1,6,11]:
                _arch(g,s*32.43,y,z,2.3,4,VIDRO,False,s)
        for i in range(3):
            for z in [1,6,11]:
                _arch(g,s*(22+3.9*i),-5.62,z,2.18,4,VIDRO)
        for i in range(2):
            _palm(g,s*(22+i*6),-19,1+i)
    for i in range(-2,3):
        _arch(g,4*i,-10.1,1,3.82,6,SOMBRA)
        _arch(g,4*i,-10.18,1,3.3,5.63,MADEIRA)
    for i in range(-3,4):
        _arch(g,2.83*i,-10.07,8,1.89,5.1,FERRO)
    _steps(g,0,-10,20,.19,6)
    g.box((0,-10.8,7),(21,1.9,.54),CREME)
    for j in range(6):
        g.cyl(((j-2.5)*4,-10.73,4),.36,5.9,PEDRA,8)
    for i in [-1,1]:
        _arch(g,i*6.88,-10.2,14.5,2.94,6.8,ARDOSIA)
        g.beam((0,-10.74,29.6),(10.55*i,-10.74,24.91),.24,'a78e6f')
    _clock(g,0,-10.23,18.86,4.32)
    _cross(g,0,-10.22,29.5,1.31)

def patio(g):
    _forecourt(g,33)
    # Igreja e ala do colégio com empenas caiadas e molduras em jacarandá.
    g.box((-9,12,5.4),(39,31,10.8),CAL)
    _hip(g,-9,12,10.8,40,32,3.8,.74,BARRO)
    g.box((-27,11,5.34),(9,43,10.68),CAL)
    _hip(g,-27,11,10.7,10,44,3.47,.66,BARRO)
    for x in [-29,-26]:
        for z in [3,7.41]:
            g.box((x,-10.55,z),(1.9,.24,2.85),MADEIRA)
            g.box((x,-10.71,z),(1.43,.21,2.47),VIDRO)
    for j in range(10):
        x=-20+j*2.91
        for z in [3,7.41]:
            g.box((x,-3.62,z),(1.69,.26,2.45),MADEIRA)
            g.box((x,-3.76,z),(1.27,.11,2.09),ARDOSIA)
            g.box((x,-3.88,z),(.076,.11,2.09),CREME)
            g.box((x,-3.88,z+.28),(1.27,.11,.076),CREME)
            g.box((x,-3.87,z-1.23),(2,.31,.19),OCRE)
    g.box((-6,-3.91,2.23),(3.38,.4,4.37),MADEIRA)
    g.box((-6,-4.05,4.57),(4.11,.56,.3),OCRE)
    g.box((16,10,6.6),(17,34,13.2),CAL)
    _gable(g,16,10,13.2,17.89,35,5.47,BARRO,CAL)
    _cross(g,16,-7.55,18.41)
    g.box((16,-7.18,2.84),(4.05,.47,5.56),OCRE)
    _arch(g,16,-7.5,.5,3.54,5,MADEIRA)
    for x in [10,16,22]:
        g.box((x,-7.21,9.24),(2.38,.45,3.86),OCRE)
        g.box((x,-7.45,9.24),(1.89,.12,3.41),FERRO)
        _gable(g,x,-7.24,11.17,2.94,.78,.72,OCRE,OCRE)
    for z in [1.16,12.85]:
        g.box((16,-7.14,z),(17.5,.76,.5),OCRE)
    _disc(g,16,-7.57,15,1.22,OCRE)
    _disc(g,16,-7.66,15,.96,ARDOSIA)
    g.box((27.5,-3.5,10.6),(6.12,7,21.2),CAL)
    for z in [1,12.9,15.1,20.97]:
        g.box((27.5,-3.5,z),(6.91,7.74,.51),OCRE)
    _arch(g,27.5,-7.12,15.9,3.13,4.18,SOMBRA)
    _arch(g,30.62,-3.5,15.9,3.13,4.18,SOMBRA,False,1)
    _hip(g,27.5,-3.5,21.22,6.88,7.73,4.2,0,BARRO)
    _cross(g,27.5,-3.5,25.4)
    _steps(g,16,-7.41,15,.175,5)
    # Coluna de bronze da praça.
    g.box((0,-22,.55),(7,7,1),SOMBRA)
    g.box((0,-22,1.58),(4.1,4.1,1.58),PEDRA)
    _lathe(g,0,-22,[(2.37,1.85),(3.42,.93),(10,.74),(10.68,1.47)],PEDRA,8)
    _lathe(g,0,-22,[(10.68,1.25),(12,.59),(13.66,.76),(14,0)],FERRO,8)
    for s in [-1,1]:
        g.beam((0,-22,12.11),(s*1.48,-22,13.72),.34,PATINA,6)
        _palm(g,s*25,-24,2)

def francisco(g):
    _forecourt(g,29)
    g.box((-15,10,10.4),(34,39,20.8),'e5c78d')
    _hip(g,-15,10,20.8,35,40,3.85,.75,BARRO)
    for k in range(9):
        x=-29.5+k*3.63
        for h in [1.1,8.3,14.66]:
            _arch(g,x,-9.61,h,2.88,5.23,OCRE)
            _arch(g,x,-9.67,h+.09,2.37,4.93,VIDRO)
            g.box((x,-9.78,h+2.4),(.11,.12,4.53),PEDRA)
        if k in [0,2,6,8]:
            g.box((x-1.71,-9.86,10.65),(.53,.77,20),CREME)
    for z in [1,7,13.88,20.39]:
        g.box((-15,-9.86,z),(35,.8,.37),CREME)
    _gable(g,-15,-10,20.84,17.83,1.2,4.01,BARRO,CREME)
    g.box((-15,-10.23,7.81),(16.3,1.46,1.12),MADEIRA)
    g.text('FACULDADE DE DIREITO',(-15,-11,7.81),14.48,.68,CREME)
    for x in [-22,-8]:
        g.cyl((x,-10.68,4.3),.43,6.71,CREME,8)
    _steps(g,-15,-10.26,16,.17,6)
    for x in (10.51,26.25):
        g.box((x,10.4,7.8),(14.6,37,15.6),CAL)
        _gable(g,x,10.4,15.6,15.28,37.65,4.8,BARRO,CAL)
        _cross(g,x,-8.48,20.4)
        for s in [-1,1]:
            g.box((x+s*6.4,-8.35,7.84),(.69,.56,15.84),'ccb59b')
            g.beam((x,-8.55,20.4),(x+s*7.65,-8.55,15.64),.29,OCRE)
            _lathe(g,x+s*6.46,-8.38,[(15.8,.72),(18.17,0)],PEDRA,6)
        for z in [1,7.66,14.94]:
            g.box((x,-8.38,z),(14.89,.76,.47),PEDRA)
        for k in range(-1,2):
            _arch(g,x+k*4.01,-8.47,.84,3.66,5.98,OCRE)
            _arch(g,x+k*4.01,-8.55,.84,2.94,5.64,MADEIRA)
            g.box((x+k*4.01,-8.39,11.21),(2.43,.67,4.55),OCRE)
            g.box((x+k*4.01,-8.77,11.21),(1.96,.16,4.01),VIDRO)
        _disc(g,x,-8.62,17.12,1.27,OCRE)
        _disc(g,x,-8.68,17.12,.9,SOMBRA)
        _steps(g,x,-8.39,13,.19,5)
    g.box((18.4,-5.87,12.31),(5.31,6,24.62),CAL)
    for z in [15,18.5,24.38]:
        g.box((18.4,-5.87,z),(5.96,6.36,.49),OCRE)
    _arch(g,18.4,-8.93,19.18,2.62,4.18,FERRO)
    _hip(g,18.4,-5.87,24.62,5.78,6.56,3.91,.14,BARRO)
    _cross(g,18.4,-5.87,28.53)
    for s in [-1,1]:
        _palm(g,s*27,-24,4)
        g.box((s*17,-26,.32),(11,1,.56),PEDRA)

def patriarca(g):
    """Praça do Patriarca. Cobertura suspensa e pórtico metálico."""
    _forecourt(g,72)
    g.box((0,1,.17),(25,29,.28),SOMBRA)
    g.box((0,1,.335),(23,27,.13),ARDOSIA)
    for side in [-1,1]:
        g.box((side*11.8,1,.87),(.84,28,1.38),PEDRA)
        g.box((side*11.8,1,1.64),(.94,28,.14),FERRO)
        g.box((side*17,0,9.51),(1.47,3.14,19.02),CAL)
        g.beam((side*17,0,12.51),(side*12,0,18.1),.69,CAL,4)
        g.box((side*17,0,.85),(3,4,1.66),SOMBRA)
    g.box((0,0,18.6),(35.55,3.46,1.8),CAL)
    # Curved girder strips with dark undersides and a contrasting fascia.
    for i in range(24):
        def row(k,drop):
            x=k*1.25-15
            z=7.1+3.05*(x/15)**2-drop
            return [(x,-16,z+.95),(x,15,z)]
        a,b=row(i,0),row(i+1,0)
        c,d=row(i,.52),row(i+1,.52)
        g.quad([a[0],b[0],b[1],a[1]],'e4e7dc')
        g.quad([c[1],d[1],d[0],c[0]],'78909a')
        g.quad([c[0],d[0],b[0],a[0]],CREME)
        g.quad([c[1],a[1],b[1],d[1]],CREME)
        if i%2==0:
            g.beam(c[0],c[1],.14,CREME,5)
        if i in [0,23]:
            a1,b1=(a,c) if i==0 else (d,b)
            g.quad([a1[0],a1[1],b1[1],b1[0]],CAL)
    for s in [-1,1]:
        for j in [-1,1]:
            g.beam((s*12,0,18.49),(s*13,j*12,9.52),.12,FERRO)
        g.box((s*7,-11,.91),(1.66,4,1.22),'89a9a5')
        for j in range(3):
            g.box((s*26,j*18-18,.58),(4.32,7.66,.94),PEDRA)
            g.box((s*26,j*18-18,1.08),(4.11,7.38,.15),'75994e')
            _palm(g,s*26,j*18-18,j+1)
    for j in range(7):
        g.box((0,-15+j*.59,.76-j*.053),(19,.59,.12),PEDRA)
    g.box((0,-27,.64),(4.1,4.1,.99),SOMBRA)
    g.box((0,-27,2.55),(2.26,2.26,3.07),PEDRA)
    _lathe(g,0,-27,[(4.07,1.21),(5.46,.61),(6.77,.83),(7.26,.27)],FERRO,7)
    g.cyl((0,-27,7.57),.43,.77,FERRO,8)
