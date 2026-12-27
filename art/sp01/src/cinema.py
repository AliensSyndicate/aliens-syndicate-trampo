"""Cine Aurora. Detached 18 by 16 m corner cinema, in Blender metres."""

from math import cos, pi, sin, sqrt

CREAM = "efdaa5"
SAND = "c38951"
BRASS = "e5ad4e"
GILT = "ffdc86"
DARK = "112938"
TEAL = "125355"
TILE = "2d7773"
GLASS = "224352"
REFLECTION = "537880"
RUBY = "9e2631"
RED = "e44635"
IVORY = "fff0c2"


def build(g):
    # The sixth bay on each elevation is the shared corner tower.
    cx, cy, radius = -6.4, -5.4, 2.6
    arc = [pi + i * pi / 16 for i in range(9)]

    def wrap(z0, z1, lip, col):
        pts = [(cx + (radius + lip) * cos(t), cy + (radius + lip) * sin(t)) for t in arc]
        pts.extend([(9, -8 - lip), (9, 8), (-9 - lip, 8)])
        g.prism(pts, z0, z1, col)

    for band in [
        (-1.5, .46, 0, DARK), (.46, .55, 0, BRASS), (.55, 3.17, 0, TEAL),
        (3.17, 3.28, .85, DARK), (3.28, 3.44, .98, RED),
        (3.44, 3.54, .92, BRASS), (3.54, 4.48, .91, IVORY),
        (4.48, 4.6, .98, RED), (4.6, 4.73, .98, RUBY),
        (4.73, 6.69, .06, TEAL), (6.69, 6.85, .32, BRASS),
        (6.85, 7.09, .37, CREAM), (7.09, 17.41, 0, CREAM),
        (17.41, 17.6, .14, SAND), (17.6, 17.81, .29, CREAM),
        (17.81, 18.29, .05, TEAL), (18.29, 18.49, .22, GILT),
    ]:
        wrap(*band)

    # The public sides use identical detailing at slightly different widths.
    # Positive depth projects outwards. Thin inlaid trim uses single faces.
    def elevation(west):
        mid, span = ((.98, 11.8) if west else (1.47, 13.3))
        angle = -pi/2 if west else 0
        run = -1 if west else 1

        def p(u, depth, z):
            if west:
                return (-9 - depth, mid - u, z)
            return (mid + u, -8 - depth, z)

        def slab(u, z, w, h, depth, thick, col):
            size = (thick, w, h) if west else (w, thick, h)
            g.box(p(u, depth - thick/2, z), size, col)

        def inlay(u, z, w, h, depth, col):
            g.quad([p(u + a*w/2, depth, z + b*h/2)
                    for a,b in ((-1,-1),(1,-1),(1,1),(-1,1))], col)

        pitch = span/5
        for i in range(5):
            u = (i - 2) * pitch
            if i in (0,4):
                # Bronze-framed lobby posters with geometric sunrise art.
                slab(u, 1.82, 1.62, 2.2, .13, .15, BRASS)
                inlay(u, 1.82, 1.48, 2.06, .137, DARK)
                inlay(u, 1.88, 1.31, 1.78, .15, RED if i else TILE)
                for j in range(6):
                    width = sqrt(1 - ((j - 2.5)/3)**2)
                    inlay(u, 1.95 + j*.126, width*.92, .113, .16, IVORY)
                for j in range(4):
                    inlay(u + .24 - j*.16, 1.09 + j*.1, .17 + .1*j, .24 + .2*j, .18 + .01*j, DARK)
            else:
                slab(u, 1.31, pitch - .19, 3.57, .045, .055, DARK)
                for side in (-1,1):
                    v = u + side*(pitch-.3)/4
                    inlay(v, 1.52, pitch/2-.24, 2.67, .062, GLASS)
                    inlay(v, 2.42, pitch/2-.24, .84, .07, REFLECTION)
                    inlay(v, 1.99, pitch/2-.24, .055, .08, BRASS)
                    slab(u+side*.13, 1.25, .055, .6, .13, .06, GILT)
                inlay(u, 1.45, .048, 2.91, .083, BRASS)
                inlay(u, 2.98, pitch-.3, .15, .082, IVORY)
            slab(u-pitch/2, 1.57, .15, 3.18, .13, .14, TILE)

            # Two stacked sets of industrial steel casements between stucco ribs.
            slab(u, 11.82, pitch-.42, 8.68, .04, .065, SAND)
            slab(u, 11.82, pitch-.54, 8.47, .077, .05, DARK)
            for j in range(2):
                v = 9.7 + j*4.25
                inlay(u, v, pitch-.73, 3.72, .089, GLASS)
                inlay(u, v+.89, pitch-.73, 1.9, .098, REFLECTION)
                for line in (-.86,.09,.98):
                    inlay(u, v+line, pitch-.65, .074, .11, DARK)
                for direction in (-1,1):
                    inlay(u+direction*(pitch-.76)/6, v, .069, 3.76, .124, DARK)
                slab(u, v-1.99, pitch-.4, .16, .24, .19, TEAL)
            slab(u, 16.32, pitch-.4, .26, .25, .26, CREAM)
            inlay(u, 16.82, .75, .18, .025, SAND)

        for j in range(6):
            u = (j-2.5)*pitch
            slab(u, 12.22, .31, 10.28, .25, .27, CREAM)
            slab(u, 12.1, .096, 9.84, .31, .085, SAND)
            slab(u, 17.15, .5, .39, .34, .36, GILT)
        for i in range(3):
            for side in (-1,1):
                inlay(side*span*.402, 5.47+i*.24, span*.18, .087, .086, BRASS)
        g.text("AURORA", p(0,.17,5.73), span*.59, 1.29, IVORY, angle)
        # Changeable, diegetic marquee lettering.
        g.text("SALA  02" if west else "SALA  01", p(0,.941,4), 3.82, .51, DARK, angle)
        for sign in (-1,1):
            inlay(sign*span*.34,4,span*.24,.072,.929,RUBY)
        slab(run*(span/2+.35), 1.56, .33, 3.23, .09, .1, SAND)

    elevation(False)
    elevation(True)

    # Rounded transom on the corner ticket booth, aligned with the cornice arc.
    for i,t in enumerate(arc):
        g.cyl((cx + radius*cos(t),cy + radius*sin(t),1.89),.051,2.48,BRASS,6)
        if i:
            g.quad([(cx + 2.616*cos(a), cy + 2.616*sin(a), z)
                    for a,z in [(arc[i-1],1.19),(t,1.19),(t,2.94),(arc[i-1],2.94)]],GLASS)

    # The corner blade reads from both roads. Local axes are rotated 45 degrees.
    def blade(u,d,z):
        return (cx + (u-d)/sqrt(2), cy - (u+d)/sqrt(2), z)

    def fin(u,width,front,back,z0,z1,col):
        coords = [blade(u+a*width/2,d,0)[:2]
                  for a,d in [(-1,front),(1,front),(1,back),(-1,back)]]
        g.prism(coords,z0,z1,col)

    fin(0, 4.32,2.61,-1,4.74,18.98,CREAM)
    fin(0, 3.64,2.72,-.7,4.74,19.73,TEAL)
    fin(0, 2.93,2.86,-.4,4.74,20.5,BRASS)
    fin(0, 2.55,2.99,-.2,4.74,21.3,RUBY)
    fin(0, 2.28,3.04,2.9,5.04,20.94,RED)
    for sign in (-1,1):
        fin(sign*1.69,.11,2.81,2.7,5.07,19.5,GILT)
        fin(sign*1.3,.112,3.07,2.85,5.07,20.22,GILT)
        fin(sign*.72,.18,2.48,.06,21.3,21.85,SAND)
    fin(0,.5,2.52,.06,21.3,22.57,CREAM)
    fin(0,.112,2.54,2.5,21.36,22.53,BRASS)
    for i,letter in enumerate("CINE"):
        g.text(letter,blade(0,3.11,16.35-3*i),.41 if letter=="I" else 1.68,2.14,IVORY,-pi/4)
    for i in range(9):
        a = i*pi/8
        g.quad([blade(r*cos(t),3.081,18.53 + r*sin(t))
                for r,t in ((.56,a-.057),(1.09,a-.057),(1.09,a+.057),(.56,a+.057))],GILT)
    for j in range(4):
        fin(0,1.98-j*.27,3.092,3.05,18.22-j*.125,18.29-j*.125,IVORY)

    # Non-public elevations and service rooms on the roof.
    for i in range(4):
        z = 5.26 + i*3.53
        g.box((9,.16,z),(.16,13.44,1.85),GLASS)
        g.box((0,8,z),(15.3,.16,1.85),GLASS)
        g.box((9,.16,z-.98),(.34,13.94,.16),SAND)
        g.box((0,8,z-.98),(16,.34,.16),SAND)
    for i in range(-2,3):
        g.box((9.1,i*2.5,10.45),(.17,.28,14),CREAM)
        g.box((i*2.8,8.1,10.45),(.28,.17,14),CREAM)
    g.box((.18,.26,18.535),(16.34,14.13,.11),"817766")
    g.box((2.7,3.2,19.44),(6,4,2.05),CREAM)
    g.box((2.7,3.2,20.51),(6.38,4.38,.19),TEAL)
    for i in range(5):
        g.box((2.7,1.18,19.05+i*.17),(4.85,.14,.11),DARK)
