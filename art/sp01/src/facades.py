"""Paulistano infill. Street front is local -Y. Secondary facade faces the corner."""
from math import cos,sin,pi
from random import Random
from mesh import Mesh

PAPER='f5e5bd'
INK='213345'
GLAZING=['31586a','2d4c5b','587784','486a82','729299','1e3f56','2b505e','36465b']
# Limewash, architectural shade, storefront and lettering.
PALETTES=[
 ('e6c9a0','ba8156','af3d28',PAPER),('88b6b2','326965','164d55','fff3cd'),
 ('ece2c7','998774','1e5b81','ffffed'),('cf7158','864832','6e2234','ffe6b7'),
 ('e1ae4f','ab632c','1d5141','fff5dc'),('c3cdd2','768f9d','273957','ffe184'),
 ('96b595','4e7263','9b3832','fff3cf'),('ddc5bd','ac7265','89354b','ffedcb')]
SHOPS=['CASA LESTE','LIVRARIA LUZ','PASTELARIA','BAZAR 9','PONTO DO CAFÉ','PADARIA','DROGARIA','FOTO 24','CASA DAS FITAS','HOTEL PRAÇA','CHAVEIRO','BANCA CENTRAL','ÓTICA','LANCHES','CAFÉ DO VALE','EMPÓRIO','RELOJOARIA','CALÇADOS','FLORISTA','QUITANDA','GALERIA 7','CANTINA','ARMAZÉM','BOTECO','CASA DO SOM','ROTA 25','SUCOS','OFICINA','CASA VERDE','BAR DO LARGO']

def awning(g,x,y,z,w,tint):
    for i in range(13):
        left=x-w/2+i*w/13
        right=left+w/13
        c=tint if i%2==0 else PAPER
        g.quad([(left,y-1.12,z-.44),(right,y-1.12,z-.44),(right,y,z),(left,y,z)],c)
        g.quad([(left,y-1.12,z-.64),(right,y-1.12,z-.64),(right,y-1.12,z-.44),(left,y-1.12,z-.44)],c)

def street(g,w,d,wall,dark,brand,letter,rng,shop):
    y=-d/2
    g.box((0,0,0.33),(w,d,4.66),dark)
    g.box((0,0,3.08),(w+.65,d+.65,.26),wall)
    g.box((0,0,3.27),(w+.73,d+.73,.13),PAPER)
    for j in range(3):
        x=(j-1)*w/3
        width=w/3-.46
        g.gloss=1
        g.box((x,y-.036,.79),(width,.09,3.78),rng.choice([INK,'294959','22434b']))
        g.gloss=0
        for k in (-1,0,1):
            g.box((x+k*width/3,y-.12,.88),(.075,.09,3.95),wall)
        g.box((x,y-.135,2.24),(width,.08,.1),wall)
        if j!=1:
            for k in range(5):
                g.box((x-1.62+k*.78,y-.13,1.18),(.52,.05,rng.uniform(.32,.84)),rng.choice([brand,dark,'596a6c',wall]))
        for k in [-1,1]:
            g.box((x+k*(width/2+.11),y-.125,.52),(.24,.25,4.82),wall)
    if shop:
        g.box((0,y-.39,2.84),(w*.74,.23,.98),brand)
        g.text(shop,(0,y-.52,2.86),min(w*.67,len(shop)*.79),.63,letter)
        if rng.random()<.7:
            for j in (-1,1):
                awning(g,j*w/3,y-.34,2.48,w/3-.23,brand)
        if shop=='DROGARIA':
            for dim in [(1.1,.3,.36),(.36,.3,1.1)]:
                g.box((-w*.42,y-.57,3.02),dim,'eaf7de')
    # Shopfront on each return, with exposed columns.
    for side in [-1,1]:
        for j in range(4):
            g.box((side*(w/2+.03),(j-1.5)*d/4,.85),(.12,d/4-.48,3.8),INK)
        g.box((side*(w/2+.11),0,2.49),(.18,d-.5,.43),brand)

def building(w,d,floors,num,style,near=True):
    g=Mesh()
    rng=Random(904+num)
    wall,dark,brand,letter=PALETTES[(num*3+num//5)%len(PALETTES)]
    top=3.5+3*floors
    if near: street(g,w,d,wall,dark,brand,letter,rng,SHOPS[(num*7+num//5)%len(SHOPS)])
    else: g.box((0,0,-3.5),(w,d,14),dark)
    y=-d/2
    # Distinct profiles: ribbon windows, punched bays, horizontal brises, tile fins.
    if style==0:
        g.gloss=1
        g.box((0,0,(top+3.5)/2),(w-.24,d-.24,top-3.5),rng.choice(GLAZING))
        g.gloss=0
        for j in range(floors):
            z=3.5+j*3
            g.box((0,0,z+.44),(w+.08,d+.08,.87),wall)
            g.box((0,0,z+.87),(w+.45,d+.45,.14),PAPER)
            if near:
                for u in range(8):
                    x=(u-3.5)*(w-.4)/8
                    g.quad([(x-0.87,y+.105,z+.96),(x+.87,y+.105,z+.96),(x+.87,y+.105,z+2.89),(x-.87,y+.105,z+2.89)],rng.choice(GLAZING))
        for i in range(-4,5):
            g.box((i*(w-.26)/8,0,(top+3.5)/2),(.12,d+.07,top-3.5),dark)
        for k in (-.45,-.2,.12,.45):
            g.box((0,k*d,(top+3.5)/2),(w+.16,.25,top-3.5),wall)
    elif style==1:
        g.box((0,0,(top+3.5)/2),(w,d,top-3.5),wall)
        for j in range(floors):
            z=5+j*3
            g.box((0,0,z-.98),(w+.31,d+.31,.17),PAPER)
            for k in range(6):
                x=(k-2.5)*w/6
                pane=rng.choice(GLAZING)
                g.box((x,y-.075,z),(w*.095,.16,1.98),dark)
                g.quad([(x-.64,y-.17,z-.84),(x+.64,y-.17,z-.84),(x+.64,y-.17,z+.85),(x-.64,y-.17,z+.85)],pane)
                if near:
                    g.box((x,y-.19,z+.38),(1.34,.04,.065),PAPER)
                    if j%3==1:
                        g.box((x+.45,y-.35,z-.81),(.72,.53,.39),'a69d8d')
            for k in range(4):
                g.box((0,(k-1.5)*d/4,z),(w+.09,d*.12,1.7),rng.choice(GLAZING))
        for idx in [-.47,-.17,.17,.47]:
            g.box((w*idx,y-.13,(top+3.5)/2),(.46,.36,top-3.5),PAPER)
    elif style==2:
        g.gloss=1
        g.box((0,0,(top+3.5)/2),(w-.45,d-.45,top-3.5),rng.choice(GLAZING))
        g.gloss=0
        for j in range(floors):
            z=3.5+j*3
            g.box((0,0,z+.32),(w+.5,d+.5,.73),wall)
            for h in [.92,1.23,2.89]:
                g.box((0,0,z+h),(w+.35,d+.35,.12),PAPER)
        for k in [-.47,-.26,.06,.47]:
            g.box((w*k,0,(top+3.5)/2),(.29,d+.12,top-3.5),dark)
        g.box((w*.31,y-.16,(top+3.5)/2),(w*.12,.58,top-2.7),brand)
        for k in range(4):
            g.box((w*(.26+.032*k),y-.49,(top+3.5)/2),(.075,.14,top-3),wall)
    else:
        g.box((0,0,(top+3.5)/2),(w,d,top-3.5),dark)
        for j in range(floors):
            z=5+j*3
            g.gloss=1
            g.box((0,0,z),(w+.08,d+.08,1.95),rng.choice(GLAZING))
            g.gloss=0
            g.box((0,0,z-1.27),(w+.42,d+.42,.24),wall)
        for k in range(15):
            g.box(((k-7)*(w-.25)/14,0,(top+3.5)/2),(.2,d+.97,top-3.5),PAPER if k%3==0 else wall)
        for k in range(8):
            g.box((0,(k-3.5)*(d-.28)/7,(top+3.5)/2),(w+.56,.26,top-3.5),wall)
    g.box((0,0,top),(w+.42,d+.42,.38),wall)
    g.box((0,0,top+.23),(w-.69,d-.69,.12),'887e70')
    g.box((w*.19,d*.2,top+1.21),(w*.4,d*.32,2.02),wall)
    g.box((w*.19,d*.2,top+2.25),(w*.44,d*.36,.19),PAPER)
    if near:
        for j in range(rng.randint(1,3)):
            x=-w*.36+j*2.7
            g.cyl((x,d*.21,top+.85),1,1.18,'456274',10)
            g.cyl((x,d*.21,top+1.46),1.04,.17,'688897',10)
        if num%3==1:
            g.beam((3,1,top+1),(3,1,top+5),.055,INK)
            for h in (4,4.4,4.8):
                g.box((3,1,top+h),(1.63,.06,.06),INK)
    return g
