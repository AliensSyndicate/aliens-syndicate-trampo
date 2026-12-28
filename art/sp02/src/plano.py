"""SP02. Parametric survey grid. The drawn coordinates are in metres, north up."""
from math import sin,cos,hypot,floor
from collections import defaultdict
from random import Random

W,H=14,18
DX,DY=105,109.5
# Vertical and horizontal avenues with named subsegments below.
COLS=['Marginal Oeste','Rua da Consolação','Rua Augusta','Av. São Luís','Rua Treze de Maio','Av. Nove de Julho','Rua Líbero Badaró','Av. Prestes Maia','Rua São Bento','Rua Boa Vista','Rua Galvão Bueno','Rua 25 de Março','Rua Cantareira','Rua da Alfândega','Marginal Leste']
ROWS=['Alameda Sul','Alameda Santos','Av. Paulista','Rua São Carlos','Rua dos Ingleses','Rua do Sol','Rua dos Franceses','Rua do Carmo','Rua do Vale','Ligação Leste-Oeste','Rua Direita','Rua XV de Novembro','Rua Barão de Itapetininga','Rua 24 de Maio','Av. São João','Av. Ipiranga','Rua Mauá','Rua das Palmeiras','Alameda Norte']
VW=[12,17,13,16,10,24,12,21,11,12,10,10,15,13,14]
HW=[12,11,26,10,12,13,10,12,14,18,11,12,14,10,20,17,14,10,14]
SHIFT=[0,-14,-30,-12,29,62,64,36,4,-28,-41,-42,-31,-14,0,11,27,31,4]
ALT=[26,26,26,26,26,21,14,7,1,0,0,0,0,0,0,0,0,0,0]
def node(i,j):
    sx=sin(i*3.14159265/W)
    sy=sin(j*3.14159265/H)
    x=(i-7)*DX+sx*(SHIFT[j]+12*sin(i*1.23+j*.51))
    y=(j-9)*DY+sy*(28*sin(i*.69+j*.43)+12*cos(i*1.38-j*.14))
    return (x,y)
GRID={(i,j):node(i,j) for i in range(W+1) for j in range(H+1)}
def xy(u,v):
    i=max(0,min(W-1,floor(u)))
    j=max(0,min(H-1,floor(v)))
    a=u-i
    b=v-j
    c,d,e,f=GRID[i,j],GRID[i+1,j],GRID[i+1,j+1],GRID[i,j+1]
    return tuple((1-b)*((1-a)*c[k]+a*d[k])+b*((1-a)*f[k]+a*e[k]) for k in [0,1])
def level(v):
    j=max(0,min(H-1,floor(v)))
    return ALT[j]+(v-j)*(ALT[j+1]-ALT[j])
def grade(i,v):
    if i==7:
        return level(v)-min(10,max(0,(v-10)*8),max(0,(16-v)*8))
    if i==5:
        return level(v)-min(9,max(0,(v-.15)*8),max(0,(4-v)*8))
    return level(v)
def deck(u,j):
    if j==9:
        return level(j)+min(8,max(0,(u-3)*6),max(0,(11-u)*6))
    return level(j)
def separated(i,j):
    return (i==7 and 10<j<16) or (i==5 and 0<j<4) or (j==9 and 3<i<11)
def cname(i,j):
    if i==7 and j<10:return 'Av. Brigadeiro Luís Antônio'
    if i==6 and j>=14:return 'Rua Santa Ifigênia'
    if i==5 and j>=10:return 'Av. Ipiranga'
    if i==10 and j>=11:return 'Rua Florêncio de Abreu'
    if i==11 and j<10:return 'Rua da Glória'
    if i==8 and j<9:return 'Rua dos Estudantes'
    return COLS[i]
def rname(i,j):
    if j==15:return 'Rua Vitória'
    if j==12 and i in (6,7):return 'Viaduto do Chá'
    if j==14 and i in (6,7):return 'Viaduto Santa Ifigênia'
    if j==13 and 10<=i<12:return 'Ladeira Porto Geral'
    return ROWS[j]
# Names, distinct model keys and facing angle in quarter turns.
LOTS={
 (8,10):('Praça da Sé / Catedral da Sé','se',0),
 (5,12):('Theatro Municipal / Praça Ramos de Azevedo','theatro',0),
 (8,14):('Mosteiro São Bento','mosteiro',0),
 (10,11):('Pátio do Colégio','patio',0),
 (8,9):('Largo São Francisco','francisco',0),
 (8,11):('Praça do Patriarca','patriarca',1),
 (4,2):('MASP','masp',0),
 (6,2):('FIESP','fiesp',0),
 (1,2):('Conjunto Nacional','nacional',0),
 (4,1):('Parque Trianon','trianon',2),
 (5,2):('Mirante 9 de Julho','mirante',1),
 (2,11):('Copan','copan',0),
 (3,11):('Edifício Itália','italia',0),
 (11,14):('Mercado Municipal','mercadao',0),
 (8,13):('Martinelli','martinelli',0),
 (9,12):('Altino Arantes','altino',0),
 (5,13):('Galeria do Rock','rock',0),
 (10,8):('Praça da Liberdade','liberdade',0),
 (7,16):('Estação da Luz','luz',0),
 (8,16):('Pinacoteca','pinacoteca',0),
 (12,10):('Terminal Parque Dom Pedro II','terminal',0),
 (5,9):('Praça e Terminal Bandeira','bandeira',0),
 (3,13):('Praça da República','republica',0),
 (1,9):('Praça Roosevelt','roosevelt',0),
 (4,7):('Praça Dom Orione','orione',0),
 (4,6):('Bixiga','bixiga',0),
 (9,11):('Impostômetro / Rua Boa Vista','imposto',-1),
 (11,12):('Rua 25 de Março','comercio',0),
 (4,14):('Esquina Ipiranga e São João','esquina',0),
}
METRO=[('Consolação',1,2),('Brigadeiro',7,2),('Sé',9,10),('São Bento',8,14),('República',4,13),('Anhangabaú',6,12),('Trianon-MASP',4,2)]
SPECIAL=[('Viaduto do Chá',7,12),('Viaduto Santa Ifigênia',7,14),('Vale do Anhangabaú',6.68,13.44),('Túnel da Nove de Julho',5,2.58),('Túnel São João Paulo II',7,11.48),('Ladeira Porto Geral',11.51,13)]
def valley(i,j):return i in (6,7) and 11<=j<=14
def alley(i,j):
    if (i,j) in LOTS or valley(i,j) or j in [8,9]:return 0
    a=Random(i*91+j*423).random()
    if a>.82 and i not in (4,5,6,7):return 3 if (i+j)%2 else 4
    if a>.47 and i not in (4,5,6,7):return 1
    return 2 if a<.34 and j not in (1,2,3,10,15) else 0
def network():
    segments=[]
    def push(a,b,name,width,elev):
        pts=[(*xy(a[0]+(b[0]-a[0])*n/8,a[1]+(b[1]-a[1])*n/8),elev(n/8)) for n in range(9)]
        segments.append(dict(name=name,width=width,xyz=[[round(x,3),round(y,3),round(z,3)] for x,y,z in pts]))
    for i in range(W+1):
        for j in range(H):
            split=i>0 and alley(i-1,j)==2 or i<W and alley(i,j)==2
            for a,b in ([(0,.5),(.5,1)] if split else [(0,1)]):
                push((i,j+a),(i,j+b),cname(i,j),VW[i],lambda t:grade(i,j+a+t*(b-a)))
    for j in range(H+1):
        for i in range(W):
            split=j>0 and alley(i,j-1)==1 or j<H and alley(i,j)==1
            for a,b in ([(0,.5),(.5,1)] if split else [(0,1)]):
                push((i+a,j),(i+b,j),rname(i,j),HW[j],lambda t:deck(i+a+t*(b-a),j))
    for i in range(W):
        for j in range(H):
            k=alley(i,j)
            if k==1:push((i+.5,j),(i+.5,j+1),'Travessa %02d-%02d'%(i,j),7,lambda t:level(j+t))
            if k==2:push((i,j+.5),(i+1,j+.5),'Viela %02d-%02d'%(i,j),7,lambda t:level(j+.5))
            if k in (3,4):
                flip=k==4
                push((i+int(flip),j),(i+1-int(flip),j+1),'Passagem %02d-%02d'%(i,j),9,lambda t:level(j+t))
    return segments
