"""TRAMPO · Centro, Luz e Liberdade. Metros, entrada pelo lado -Y.

Cada malha tem origem ao nível da praça e pode ser reposicionada como peça única.
As escalas verticais e as distâncias são deliberadamente condensadas.
"""
from math import cos, sin, pi, tau

GLASS = ('294758', '466979', '39566a', '284957', '678395')
IRON = '20333f'
BRASS = 'cc9a4c'
LIME = 'f2deb5'
STEEL = '576467'
PATINA = '34827d'
BRICK = 'b96243'


class Front:
    """Coordenadas da face em relação à aresta central de cada lado."""
    def __init__(self, g, side, x, y, w, d):
        self.g = g
        self.side = side
        self.a, self.b = ((1,0),(0,1),(-1,0),(0,-1))[side]
        span = d if side%2 else w
        depth = w if side%2 else d
        self.w = span
        self.x, self.y = x+self.b*depth*.5, y-self.a*depth*.5

    def p(self, u, z, v=0):
        return self.x+u*self.a+v*self.b, self.y+u*self.b-v*self.a, z

    def box(self, u, z, width, height, depth, colour, v=0):
        size = (depth,width,height) if self.side%2 else (width,depth,height)
        self.g.box(self.p(u,z,v),size,colour)

    def panel(self, u, z, w, h, col, v=.03):
        a,b = w*.5,h*.5
        self.g.quad([self.p(u+du,z+dz,v) for du,dz in ((-a,-b),(a,-b),(a,b),(-a,b))],col)

    def fan(self, u, z, r0, r1, start, end, col, v=.03):
        self.g.quad([self.p(u+r*cos(a),z+r*sin(a),v)
                     for a,r in ((start,r0),(start,r1),(end,r1),(end,r0))],col)

    def arch(self, u, sill, spring, r, trim=LIME, glass=IRON, stained=False):
        self.panel(u,(spring+sill)/2,2*r,spring-sill,glass,.032)
        for k in range(10):
            a,b = pi*k/10, pi*(k+1)/10
            self.fan(u,spring,0,r,a,b,glass,.032)
            self.fan(u,spring,r,r+.23,a,b,trim,.13)
            if stained:
                hue = ('d98030','ecc264','468a83','b43b2c','e6af49')[k%5]
                self.fan(u,spring,.34*r,r-.06,a+.025,b-.025,hue,.066)
        for s in (-1,1):
            self.panel(u+s*(r+.115),(spring+sill)/2,.23,spring-sill,trim,.13)
        self.panel(u,spring,r*2,.12,trim,.08)
        self.panel(u,(sill+spring)*.5,.1,spring-sill,trim,.08)
        if stained:
            for k in range(4):
                x = u+(k-1.5)*r*.5
                self.panel(x,spring-.56,r*.5-.12,.89,('efb247','cb7641','53948d','deac62')[k],.085)


def _hip(g,x,y,z,w,d,height,top_w,top_d,tint):
    """Quatro águas e espigões retos."""
    corners = ((-1,-1),(1,-1),(1,1),(-1,1))
    base = [(x+u*w/2,y+v*d/2,z) for u,v in corners]
    ridge = [(x+u*top_w/2,y+v*top_d/2,z+height) for u,v in corners]
    for i in range(4):
        j=(i+1)%4
        g.quad([base[i],base[j],ridge[j],ridge[i]],tint)
    g.quad(ridge,tint)


def _clock(f,z,r):
    for k in range(24):
        a,b = tau*k/24, tau*(k+1)/24
        f.fan(0,z,0,r,a,b,'faeac0',.08)
        f.fan(0,z,r,r+.16,a,b,IRON,.1)
        if k%2==0:
            f.fan(0,z,r*.74,r*.95,a-.045,a+.045,IRON,.12)
    for a,length in ((.53,.84),(2.55,.62)):
        f.g.beam(f.p(0,z,.17),f.p(cos(a)*length*r,z+sin(a)*length*r,.17),.07,IRON,5)


def _pavement(g, w=72,d=73):
    g.box((0,0,-.44),(w,d,1.0),'beb2a0')
    for t in range(-30,31,6):
        g.quad([(t,-d/2,.068),(t+.07,-d/2,.068),(t+.07,d/2,.068),(t,d/2,.068)],'948a7b')


def mercadao(g):
    """Mercado Municipal, nave em três corpos, vitrais e pavilhões de esquina."""
    _pavement(g)
    stone='d7b175'
    roof='537477'
    g.box((0,0,4.8),(60,52,13.6),stone)
    g.box((0,0,.73),(60.35,52.35,1.5),'90694b')
    for z,w,d,h,c in [(5.1,60.65,52.65,.45,LIME),(10.55,60.4,52.4,.29,LIME),
                      (11.4,61.2,53.2,.55,'fff0ce')]:
        g.box((0,0,z),(w,d,h),c)
    _hip(g,0,0,11.67,61,53,4.7,48,39,roof)
    g.box((0,0,17.2),(41,21,3),'285458')
    for x in range(-20,21,2):
        g.box((x,0,17.45),(.17,21.3,2.5),LIME)
    _hip(g,0,0,18.7,42.5,22.5,3.6,34,3.5,'486769')
    g.box((0,0,22.5),(34,3.6,.45),PATINA)
    for x in range(-16,17,2):
        for s in [-1,1]:
            g.beam((x,s*11.25,18.73),(x,s*1.75,22.33),.055,'92aa9c',4)
    for side in range(4):
        f=Front(g,side,0,0,60,52)
        n=9 if side%2==0 else 7
        for j in range(n):
            u=(j-(n-1)*.5)*5.63
            f.arch(u,5.43,8.1,2.04,trim=LIME,glass='295761',stained=True)
            f.panel(u,2.6,4.2,4.48,IRON)
            for i in range(4):
                f.panel(u+(i-1.5),2.65,.86,3.98,GLASS[(i+j)%5],.048)
            f.box(u,10.27,.5,.61,.46,LIME)
        for j in range(n+1):
            u=(j-n/2)*5.63
            f.box(u,5.88,.44,10.35,.48,LIME)
            f.box(u,8,.85,.42,.69,'ffebc9')
    for sx in (-1,1):
        for sy in (-1,1):
            x,y=sx*28,sy*24
            g.box((x,y,6.73),(6.85,6.85,15),stone)
            for z,w,h,col in [(1.35,7.15,2.64,'a57952'),(5.2,7.3,.35,LIME),
                              (12.64,7.35,.55,LIME),(13.72,7.7,.32,LIME)]:
                g.box((x,y,z),(w,w,h),col)
            for face in (1 if sx>0 else 3,2 if sy>0 else 0):
                f=Front(g,face,x,y,6.85,6.85)
                f.arch(0,5.57,9.76,1.97,stained=True)
                for s in (-1,1):
                    f.box(s*2.74,7.42,.39,10.38,.46,LIME)
            _hip(g,x,y,14.23,7.3,7.3,3.25,4,4,roof)
            _hip(g,x,y,17.48,4,4,1.4,1.62,1.62,'73938a')
            g.cyl((x,y,19.56),.21,1.5,BRASS,8)
    # Front entrance and canopy.
    g.box((0,-27.36,4.44),(17.75,3.54,.31),'365558')
    g.box((0,-29.12,5.08),(18,.35,1.72),'21514e')
    g.text('MERCADO MUNICIPAL',(0,-29.327,5.1),15.8,.99,'fff1cf')
    for x in (-22,-16,16,22):
        for k in range(9):
            u=x+(k-4)*.57
            g.quad([(u-.284,-29,3.2),(u+.284,-29,3.2),(u+.284,-26.05,4.32),
                    (u-.284,-26.05,4.32)],'d85431' if k%2 else LIME)
        g.box((x,-28.07,.58),(4.66,1.38,1.12),'704734')
        for k in range(4):
            g.box((x+(k-1.5)*1.1,-28,1.33),(1,1.07,.39),('a4ba47','f5aa21','ae3821','e08713')[k])


def martinelli(g):
    """Martinelli, embasamento rosa, massa graduada e cobertura residencial."""
    _pavement(g)
    stucco='e49a83'
    trim='f6d1af'
    clay='b76457'
    for level,(w,d,bottom,rows,nx,ny) in enumerate([
            (49,44,0,2,15,13),(46,41,9,13,14,12),(40,35,48,4,12,11),
            (34,29,60,3,11,9),(27,22,69,2,9,7),(20,16,75,2,7,5)]):
        high=9 if level==0 else 3*rows
        top=bottom+high
        g.box((0,-6,bottom+high/2),(w,d,high),stucco if level!=0 else clay)
        g.box((0,-6,top-.27),(w+.91,d+.91,.62),trim)
        g.box((0,-6,top-.85),(w+.44,d+.44,.22),clay)
        for s in range(4):
            f=Front(g,s,0,-6,w,d)
            n = ny if s%2 else nx
            step=f.w/n
            for i in range(n):
                u=(i-(n-1)/2)*step
                if level==0:
                    f.arch(u,.15,3.3,1.03,trim=trim)
                    f.panel(u,6.46,1.71,2.17,GLASS[i%4])
                    continue
                for j in range(rows):
                    z=bottom+1.35+j*3
                    f.panel(u,z,1.5,1.99,GLASS[(i*13+j*7+s)%5],.053)
                    if level==1 and j in (2,7,10):
                        f.panel(u,z-.99,1.83,.19,trim,.083)
                if i in (1,n-2) and level<4:
                    f.box(u+step*.53,top-high*.5,.29,high-.87,.31,trim)
            if level==1:
                for j in (1,6,11):
                    f.box(0,bottom+j*3,f.w,.27,.53,trim)
    for s in (-1,1):
        for t in (-1,1):
            x,y=s*18.5,-6+t*16
            g.box((x,y,53.12),(4.4,4.4,11.23),clay)
            g.box((x,y,58.8),(4.86,4.86,.4),trim)
            _hip(g,x,y,59,4.8,4.8,3.3,2,2,'805449')
            g.cyl((x,y,63.22),.11,2.08,BRASS,6)
    _hip(g,0,-6,81.06,20.5,16.5,3.93,14,6,'a8513a')
    g.box((0,-6,86.3),(9,5.9,3),'f9c495')
    _hip(g,0,-6,87.8,9.7,6.4,2.1,6,1,'8d3e31')
    g.box((0,-29.4,4.6),(15.4,3.7,.4),IRON)
    g.box((0,-31.18,4.97),(15.48,.37,1.22),'672b24')
    g.text('MARTINELLI',(0,-31.39,4.91),12,.78,'ffd287')


def _flag(g,x,y,z):
    """Bandeira nacional com panos alternados, losango e esfera."""
    def p(u,v,dist=0):
        return (x+u,y+.38*sin(u*.92)-dist,z+v-.12*u)
    for j in range(6):
        a,b=j*1.5,(j+1)*1.5
        for s in (-1,1):
            pts=[p(a,0,.02*s),p(b,0,.02*s),p(b,5.8,.02*s),p(a,5.8,.02*s)]
            g.quad(pts[::s],'06864c')
            h0=2.44*(1-abs(a-4.5)/4.5)
            h1=2.44*(1-abs(b-4.5)/4.5)
            pts=[p(a,2.9-h0,.077*s),p(b,2.9-h1,.077*s),
                 p(b,2.9+h1,.077*s),p(a,2.9+h0,.077*s)]
            g.quad(pts[::s],'ffca1b')
    for s in (-1,1):
        # Split circle into six strips to follow the folds.
        for i in range(6):
            a,b=pi*i/6,pi*(i+1)/6
            pts=[p(4.5+1.47*cos(k),2.9+t*1.47*sin(k),.182*s) for k,t in ((b,-1),(a,-1),(a,1),(b,1))]
            g.quad(pts[::s],'1f439a')


def altino(g):
    """Altino Arantes, nervuras brancas e coroamento em recuos."""
    _pavement(g)
    for i,(w,d,z,h,bays) in enumerate([(43,39,0,12,13),(34,31,12,56,11),(29,26,68,14,9),
                                        (23,20,82,11,7),(17,15,93,9,5),(10,10,102,7,3)]):
        g.box((0,-5,z+h/2),(w,d,h),'ded4bf')
        for side in range(4):
            f=Front(g,side,0,-5,w,d)
            pitch=(f.w-1.7)/bays
            for k in range(bays):
                x=(k-(bays-1)/2)*pitch
                f.panel(x,z+h/2,pitch*.69,h-1.54,GLASS[(k+side)%4])
                f.box(x-pitch*.438,z+h/2,pitch*.156,h-.12,.53,'fff6df',.16)
            for j in range(3,h-1,3):
                f.panel(0,z+j,f.w-.8,.79,'b6afa2',.07)
                f.panel(0,z+j+.29,f.w-.8,.19,'f0e6d4',.08)
            for s in (-1,1):
                f.box(s*(f.w*.5-.48),z+h*.52,.8,h*.994,.55,'f4edda',.18)
        g.box((0,-5,z+h-.13),(w+.92,d+.92,.39),'faefd7')
    g.box((0,-26.31,5.12),(14,4.4,.49),'8a765e')
    g.box((0,-28.58,5.47),(14,.48,1.33),'223639')
    g.text('ALTINO ARANTES',(0,-28.85,5.57),12,.8,'e9c985')
    for j in range(4):
        g.cyl((0,-5,109.4+j*1.17),5.1-j*.66,1.18,'f7eedc' if j%2==0 else '8e8c80',16)
    g.cyl((0,-5,120),.17,14.2,'d4cab8',10)
    _flag(g,0,-5,120.83)


def rock(g):
    """Lâminas ondulantes e faixas de lojas sob a marquise."""
    _pavement(g)
    g.box((0,0,11.3),(51,45,22.6),'9d8174')
    g.box((0,0,22.7),(51.85,45.85,.46),'f1dfbb')
    for side in (1,2,3):
        f=Front(g,side,0,0,51,45)
        for j in range(6):
            f.panel(0,2.1+j*3.72,f.w-.6,2.85,GLASS[j%5])
            f.box(0,3.65+j*3.72,f.w+.5,.61,.76,'d7b99d')
        for i in range(15):
            f.box((i-7)*f.w/15,11.4,.15,22,.39,'6b6158')
    def edge(k):
        return -25.5+51*k/36,-25.7-1.64*cos(k*pi/9)
    for i in range(36):
        x,y=edge(i)
        a,b=edge(i+1)
        for j in range(6):
            z=j*3.72
            g.quad([(x,y,z),(a,b,z),(a,b,z+3.7),(x,y,z+3.7)],GLASS[(i*3+j)%5])
            g.box((x,y,1.89+z),(.094,.1,3.59),IRON)
            thick=1.32 if j==0 else .63
            g.prism([(x,y-thick),(a,b-thick),(a,-22.4),(x,-22.4)],z+3.12,z+3.79,'f0d1ae')
            if j:
                g.quad([(x,y-.02,z+.86),(a,b-.02,z+.86),(a,b-.02,z+.96),(x,y-.02,z+.96)],'97523e')
        if i in (0,35):
            g.box((x,y,10.95),(.97,1.73,22.2),'f7d8ad')
    g.box((0,-28.72,4.1),(20,.65,2.21),'481f26')
    g.text('GALERIA DO ROCK',(0,-29.07,4.16),18,1.41,'ffcf9f')
    g.box((-10.3,4,24.43),(19,13,3.68),'b19a81')
