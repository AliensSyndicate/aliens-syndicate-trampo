from math import pi,sin,cos,tau
from random import Random
from mesh import Mesh
from facades import PAPER,INK

def grade(y):
    t=max(0,min(1,(abs(y)-12)/76))
    return (5 if y>0 else -5)*t*t*(3-2*t)

def height(y):
    a=(y//2)*2
    return grade(a)+(grade(a+2)-grade(a))*(y-a)*.5

def tile(g,pts,dz,tint):
    g.quad([(x,y,height(y)+dz) for x,y in pts],tint)

def streets(survey,coll):
    sectors={}
    colors={'394457':'49505a','fff5db':'eeebd8','ffbc2d':'f6be32','c1baad':'c1b7a6'}
    for code,solid,*pts in survey['base']:
        x=sum(p[0] for p in pts)/4
        y=sum(p[1] for p in pts)/4
        cell=(int(x//60),int(y//60))
        if cell not in sectors: sectors[cell]=Mesh()
        mesh=sectors[cell]
        # Paint just above the asphalt; keep the original underlying pavement.
        if not solid:
            for v in pts:
                v[2]=height(v[1])+.008
        mesh.quad(pts[::-1],colors[code])
    for (x,y),mesh in sectors.items():
        mesh.place('Pista_%d_%d'%(x,y),coll)
    ramp=Mesh()
    ramp.quad([(-12,-146,-5),(-4,-146,-3),(-4,-141,-3),(-12,-141,-5)],'ffc12a')
    for i in range(4):
        x=-11+i*2
        h=-4.72+i*.5
        ramp.quad([(x,-146,h),(x+.48,-146,h+.12),(x+.48,-141,h+.12),(x,-141,h)],'414555')
    ramp.place('Rampa',coll)
    # Paving along the avenue, tactile guide, patterned mosaic, joints.
    for side in [-1,1]:
        for end in [-1,1]:
            g=Mesh()
            X=lambda a:side*a
            def paving(a,b,y0,y1,dz,tint):
                x1,x2=sorted([X(a),X(b)])
                tile(g,[(x1,y0),(x2,y0),(x2,y1),(x1,y1)],dz,tint)
            for k in range(8,100,2):
                y0,y1=sorted([k*end,(k+2)*end])
                paving(8,8.22,y0,y1,.016,'e6dfcf')
                paving(8.45,9.55,y0,y1,.018,'ede3cd')
                paving(10.8,11.12,y0,y1,.016,'e0a544')
                paving(8.22,11.98,y0,y0+.036,.024,'8f897f')
                for j in range(2):
                    y=y0+j
                    # Alternating stepped black and cream chevrons.
                    for h in range(3):
                        a=8.45+h*1.10/3
                        start=y+.16*(h if j==0 else 2-h)
                        paving(a,a+.367,start,start+.5,.032,'32363c')
                if k%12==0:
                    paving(7.71,7.98,y0,y0+1,.034,'262c34')
                    for j in range(8):
                        paving(7.73,7.96,y0+j*.12,y0+j*.12+.05,.042,'787b78')
            for k in range(8,72,2):
                x1,x2=sorted([side*k,side*(k+2)])
                for a,b,c in [(8,8.3,'ebe4d7'),(10.94,11.22,'d8a435')]:
                    y1,y2=sorted([end*a,end*b])
                    tile(g,[(x1,y1),(x2,y1),(x2,y2),(x1,y2)],.022,c)
            # Zebra stop bar, reinforced lane separators.
            if side==end:
                paving(.35,7.6,12.45*end-.2,12.45*end+.2,.042,'ede7cf')
            for i in range(14):
                y=(15+i*6)*end
                g.box((.01*side,y,height(y)+.04),(.115,.23,.052),'e7a426')
            g.place('Calcada_%d_%d'%(side,end),coll)
    ground=Mesh()
    ground.box((0,0,-8),(630,650,1),'a39d90')
    for side in [-1,1]:
        for y in range(-180,180,2):
            x=side*88
            tile(ground,[(x,y),(side*185,y),(side*185,y+2),(x,y+2)][::side],-.15,'a29c90')
        ground.box((0,side*196,5*side-.7),(180,96,1),'ada294')
        ground.box((0,side*124,5*side-.86),(181,48,1.33),'9e988f')

    ground.place('Embasamento',coll)

def canopy(g,center,radius,seed):
    rng=Random(seed)
    x,y,z=center
    hues=rng.choice([('245538','3d7942','66a644','a4c951'),('254733','397352','589753','88b845'),('2a5639','457742','83a547','bbcc52')])
    for j in range(5):
        a=j*2.4
        r=radius*rng.uniform(.51,.79)
        px,py=x+cos(a)*radius*.55,y+sin(a)*radius*.55
        pz=z+rng.uniform(-.58,.7)
        g.beam((x,y,z-1.65),(px,py,pz),.102,'604e3a',5)
        rows=[]
        for dz,t in [(-.82,.48),(-.22,1),(.58,.85),(1,.28)]:
            rows.append([(px+cos(i*tau/7+a)*t*r*rng.uniform(.8,1.2),py+sin(i*tau/7+a)*t*r*rng.uniform(.8,1.2),pz+(dz+rng.uniform(-.15,.15))*r*.91) for i in range(7)])
        for k in range(3):
            for i in range(7):
                q=(i+1)%7
                g.quad([rows[k][i],rows[k][q],rows[k+1][q],rows[k+1][i]],hues[k+rng.randrange(2)])
        for i in range(1,6):
            g.quad([rows[-1][0],rows[-1][i],rows[-1][i+1]],hues[3])
            g.quad([rows[0][0],rows[0][i+1],rows[0][i]],hues[0])

def props(survey,coll):
    # Optional stand-ins only for independent stills. Never stack over game props.
    g=Mesh()
    for i,(kind,x,z,angle) in enumerate(survey['props']):
        y=-z
        h=height(y)
        if kind==7:
            g.cyl((x,y,h+1.99),.21,4,'655038',7)
            canopy(g,(x,y,h+4.6),1.67,i)
        if kind==6:
            s=1 if cos(angle)>0 else -1
            g.cyl((x,y,h+3.7),.085,7.4,'464e53',7)
            g.cyl((x,y,h+.4),.15,.8,INK,8)
            g.beam((x,y,h+6.5),(x-2.55*s,y,h+7.45),.066,INK)
            g.box((x-2.6*s,y,h+7.4),(1.07,.32,.17),INK)
            g.box((x-2.6*s,y,h+7.28),(.97,.3,.1),PAPER)
        if kind==8:
            g.box((x,y,h+.57),(1.06,1.8,1.1),'c63126')
            g.box((x,y,h+1.15),(1.09,1.85,.11),PAPER)
            g.cyl((x,y,h+1.54),.045,1.94,INK,6)
            for k in range(12):
                pts=[(x+1.22*cos(j*tau/12),y+1.22*sin(j*tau/12),h+2.05) for j in [k,k+1]]
                g.quad([*pts,(x,y,h+2.58)],'ec5428' if k%2==0 else PAPER)
    g.place('Estudo • arborização e mobiliário',coll)
    for i in range(4):
        g=Mesh()
        g.cyl((8.6,-12,3.4),.11,6.8,INK,8)
        g.box((6.3,-12,6.7),(4.74,.16,.16),INK)
        g.box((4.2,-12,5.68),(.85,.41,2.14),INK)
        for j in range(3):
            c=('ed3624' if j==0 else '475057') if i%2 else ('36e288' if j==2 else '394342')
            g.box((4.2,-12.22,6.33-.65*j),(.46,.085,.46),c)
        g.place('Estudo • sinal %d'%i,coll,angle=i*pi/2)

def gardens(coll):
    for side in [-1,1]:
        for end in [-1,1]:
            g=Mesh()
            for j in range(7):
                y=end*(22+j*9)
                x=side*40+(-1)**j*5
                h=height(y)
                g.cyl((x,y,h+2.6),.26,5.2,'574637',8)
                canopy(g,(x,y,h+6.2),2.55,j*29+end)
                g.cyl((x,y,h+.16),2.47,.46,'c09574',10)
                g.cyl((x,y,h+.39),2.38,.1,'7c9843',10)
            g.place('Patio_%d_%d'%(side,end),coll)

def detail(coll):
    g=Mesh()
    # Directional boards read from the playable approach.
    for side in [-1,1]:
        y=-side*20
        h=height(y)
        x=side*8.68
        g.cyl((x,y,h+3.45),.084,6.9,'65727a',8)
        g.box((side*6.5,y,h+6.15),(4.67,.17,.19),'465666')
        g.box((side*6.24,y,h+6.18),(4.35,.24,1.68),'f7f4e9')
        g.box((side*6.24,y+.13*side,h+6.18),(4.34,.047,1.66),'5a686f')
        for offset in [-.52,.52]:
            g.box((side*6.24,y+.17*side,h+6.18+offset),(4.31,.06,.09),'444f55')
        c='116156'
        a=0 if side>0 else pi
        g.box((side*6.24,y-.12*side,h+6.18),(4.24,.062,1.58),c)
        for j,txt in enumerate(['Centro','Galeria do Sol'] if side>0 else ['Bela Vista','Cine Aurora']):
            z=h+6.55-j*.77
            g.text(txt,(side*6.39,y-.16*side,z),min(2.94,len(txt)*.31),.4,'fffceb',a)
            x=4.57
            pts=[(-.05,-.235),(.05,-.235),(.05,.05),(.2,.05),(0,.255),(-.2,.05),(-.05,.05)]
            if j: pts=[(-v,u) for u,v in pts]
            g.quad([(side*(x+u),y-.164*side,z+v) for u,v in pts],'fffceb')
        # Weathered boxed paint at the approach, arrow cutouts.
        for lane in (2,6):
            for offset in (22,62):
                coords=[(-.145,0),(.145,0),(.145,2.25),(.63,2.25),(0,4.0),(-.63,2.25),(-.145,2.25)]
                tile(g,[(side*(lane+x),side*(-offset+y)) for x,y in coords],.009,'e7e6d9')
        for k in range(9):
            y=(-89+21*k)*side
            if abs(y)<16:continue
            x=side*7.05
            z=height(y)
            for radius,dz,col in [(.39,0,'272e35'),(.32,.011,'55595c')]:
                p=[]
                for i in range(14):
                    a=i*tau/14
                    p.append((x+radius*cos(a),y+radius*sin(a)))
                tile(g,p,.016+dz,col)
            for i in [-1,0,1]:
                tile(g,[(x-.19,y+i*.112),(x+.19,y+i*.112),(x+.19,y+i*.112+.035),(x-.19,y+i*.112+.035)],.034,'363e44')
    g.place('Sinalização • corredor',coll)

def wires(coll):
    g=Mesh()
    # Separate overhead line study. Attachments match the current set of poles.
    for side in [-1,1]:
        for end in [-1,1]:
            for j in range(3):
                start=26+23*j
                for line in (0,.27):
                    def at(t):
                        y=end*(start+23*t)
                        return side*(8.9-line),y,grade(end*start)*(1-t)+grade(end*(start+23))*t+6.76-.54*sin(t*pi)-line
                    for k in range(5):
                        g.beam(at(k/5),at((k+1)/5),.021,'313940',3)
            for j in [26,49,72,95]:
                g.beam((8.9,j*end,grade(j*end)+6.91),(-8.9,j*end,grade(j*end)+6.91),.012,'424852',3)
    g.place('Estudo • fiação',coll)
