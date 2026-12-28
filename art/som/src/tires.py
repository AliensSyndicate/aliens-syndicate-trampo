"""Tires, surfaces, nitro and air."""
from dsp import *


def rolling(r, n, parts):
    """Circular noise shaped by bands: (low, high, gain, flutter Hz, depth)."""
    y = np.zeros(n)
    for a, b, g, hz, depth in parts:
        x = band(noise(r, n), a, b, 1, loop=True)
        x /= x.std()
        if depth:
            x *= np.exp(depth*wander(r, n, hz, loop=True)-depth*depth/2)
        y += x*g
    return y


def pebble(lo, hi, size=.006):
    def one(r):
        n = n_of(size*r.uniform(1.5, 4))
        f = np.exp(r.uniform(np.log(lo), np.log(hi)))
        return modes(r, n, [f, f*1.7], [size*.4, size*.25], [1, .5])*r.lognormal(0, .6)*.4
    return one


def squeal(r, n, notes, jitter, breath, loop=True):
    """Rubber that sticks and slips: unstable tones over a rough hiss."""
    y = np.zeros(n)
    for f, g in notes:
        curve = f*np.exp(jitter*wander(r, n, 9, loop=loop)+jitter*.6*wander(r, n, 45, loop=loop))
        p = wrap_phase(curve) if loop else TAU*np.cumsum(curve)/SR
        tone = np.sin(p+.9*np.sin(p))+.42*np.sin(2*p+.6)+.2*np.sin(3*p)+.1*np.sin(4*p)
        y += tone*g*np.exp(.35*wander(r, n, 14, loop=loop))
    y /= y.std()
    air = band(noise(r, n), 500, 6500, 1, loop=loop)
    return y+air/air.std()*breath


def make(bank):
    n = n_of(3)
    floor = {
        "asfalto": [(60, 260, .9, 3, .12), (500, 1500, .75, 6, .15), (2000, 5200, .22, 9, .2)],
        "concreto": [(80, 320, .8, 3, .12), (700, 2100, .85, 6, .15), (2500, 6500, .3, 9, .2)],
        "terra": [(45, 220, 1.1, 5, .35), (260, 900, .6, 9, .4), (1800, 5000, .28, 16, .5)],
        "grama": [(45, 200, .8, 5, .3), (400, 1500, .35, 8, .3), (2600, 8500, .5, 12, .45)],
        "calcada": [(70, 300, .8, 4, .15), (600, 2300, .75, 7, .2), (2400, 7000, .24, 9, .2)],
        "paralelepipedo": [(50, 240, 1, 6, .3), (420, 1500, .5, 10, .25), (1800, 4200, .14, 9, .2)],
        "molhado": [(60, 260, .55, 3, .12), (900, 3200, .6, 6, .2), (3000, 11000, .95, 8, .22)],
    }
    for name, parts in floor.items():
        r = rng("rolagem "+name)
        y = rolling(r, n, parts)
        if name == "terra":
            y += grains(r, n, 190, pebble(900, 5200), True)*2.4
        elif name == "grama":
            y += grains(r, n, 90, lambda q: band(noise(q, 640), 2500, 9000)*decay(640, .005)*q.uniform(.3, 1), True)*1.3
        elif name == "calcada":
            # Joints between slabs, two axles.
            for k in range(20):
                for lag, g in [(0, 1), (.052, .8)]:
                    b = noise(r, 900)*decay(900, .006)
                    add(y, ring(b, [(110, 2, 2), (420, 2, 1), (1400, 2, .5)], .1), k*3/20+lag, 3.2*g*r.uniform(.8, 1.1), True)
        elif name == "paralelepipedo":
            for k in range(78):
                b = noise(r, 1000)*decay(1000, .008)
                add(y, ring(b, [(75, 2, 2.4), (210, 2, 1.4), (640, 2, .6)], .05), k*3/78+r.normal(0, .004), 3.4*r.uniform(.55, 1.2), True)
        elif name == "molhado":
            y += grains(r, n, 120, lambda q: band(noise(q, 480), 2200, 12000)*decay(480, .003)*q.uniform(.2, 1), True)*.9
        bank.save("pneu/rolagem_"+name, y, -21, loop=True)

    n = n_of(2.2)
    r = rng("freada suave")
    bank.save("pneu/freada_suave", rolling(r, n, [(200, 900, .6, 10, .2), (900, 2600, .7, 14, .2), (3000, 7000, .25, 10, .2)])
              + squeal(r, n, [(1720, 1), (1741, .7)], .008, 0)*.10, -22, loop=True)
    bank.save("pneu/freada_forte", squeal(rng("freada"), n, [(905, 1), (1012, .75), (1388, .35)], .028, .75), -17, loop=True)
    bank.save("pneu/derrapagem", squeal(rng("derrapagem"), n, [(612, 1), (742, .85), (1015, .4)], .045, .95), -17, loop=True)
    bank.save("pneu/drift", squeal(rng("drift"), n, [(498, .8), (668, 1), (835, .6), (1190, .3)], .06, 1.2)
              + rolling(rng("drift ar"), n, [(90, 380, .7, 7, .25)]), -16, loop=True)
    bank.save("pneu/derrapagem_molhada", rolling(rng("molhada"), n, [(300, 1200, .4, 9, .25), (1500, 5200, 1, 12, .25), (5000, 12000, .7, 10, .2)]), -19, loop=True)
    r = rng("solta")
    bank.save("pneu/derrapagem_solta", rolling(r, n, [(80, 420, .8, 9, .3), (900, 4200, .7, 16, .35)])+grains(r, n, 420, pebble(700, 6000), True)*2.6, -18, loop=True)
    # Grip that comes and goes: short yelps rather than a steady tone.
    r = rng("aderencia")
    gate = np.clip(wander(r, n, 7, loop=True)+.35, 0, 1.6)
    bank.save("pneu/perda_aderencia", squeal(r, n, [(770, 1), (1130, .5)], .05, .8)*gate, -20, loop=True)

    for i in range(3):
        r = rng("arrancada %d" % i)
        m = n_of(.75+.12*i)
        t = np.linspace(0, 1, m)
        p = TAU*np.cumsum((760+90*i)*np.exp(-.22*t+.03*wander(r, m, 16)))/SR
        y = np.sin(p+.9*np.sin(p))+.4*np.sin(2*p)+.2*np.sin(3*p)
        y += band(noise(r, m), 600, 7000)*.9
        bank.save("pneu/arrancada_%d" % i, y*shape(m, [(0, 0), (.05, 1), (.55, .8), (1, 0)]), -15)

    def thump(r, m, base, crack, rubber=.045):
        y = modes(r, m, [base, base*1.9, base*3.3, base*6.1], [rubber*1.6, rubber, rubber*.6, rubber*.35], [1.4, .9, .5, .3])
        return y+ring(noise(r, m)*decay(m, .007), [(700, 2, 1), (1900, 2, .8)], .2)*crack

    for i in range(4):
        r = rng("meio fio %d" % i)
        m = n_of(.38)
        y = thump(r, m, 74*r.uniform(.9, 1.15), 1.1)
        add(y, thump(r, n_of(.25), 92*r.uniform(.9, 1.1), .8), .07+.015*i, .75)
        bank.save("pneu/meio_fio_%d" % i, y, peak=-3)
    for i in range(3):
        r = rng("suspensao %d" % i)
        m = n_of(.42)
        y = thump(r, m, 58*r.uniform(.9, 1.1), .25, .07)
        creak = np.sin(TAU*np.cumsum(shape(m, [(0, 340), (.4, 520), (1, 300)])*(1+.02*wander(r, m, 30)))/SR)
        y += np.tanh(creak*3)*shape(m, [(0, 0), (.15, .1), (.5, .05), (1, 0)])
        bank.save("pneu/suspensao_%d" % i, y, peak=-6)
    for i in range(3):
        r = rng("pouso leve %d" % i)
        m = n_of(.5)
        y = thump(r, m, 62*r.uniform(.92, 1.1), .5, .06)
        add(y, thump(r, n_of(.4), 70, .4), .06, .7)
        add(y, band(noise(r, n_of(.16)), 700, 3000)*decay(n_of(.16), .04), .02, .25)
        bank.save("pneu/pouso_leve_%d" % i, y, peak=-5)
        r = rng("pouso forte %d" % i)
        m = n_of(1.0)
        y = thump(r, m, 44*r.uniform(.92, 1.08), 1.5, .11)*1.4
        add(y, thump(r, n_of(.6), 57, 1.1, .08), .055, .9)
        rattle = grains(r, n_of(.6), 60, lambda q: modes(q, n_of(.05), q.uniform(400, 3400, 4), [.012]*4, q.uniform(.2, 1, 4)), curve=[1, .5, .2, 0])
        add(y, rattle, .05, .35)
        add(y, squeal(r, n_of(.28), [(820, 1), (1090, .5)], .03, .8, False)*shape(n_of(.28), [(0, 0), (.15, 1), (1, 0)]), .06, .2)
        bank.save("pneu/pouso_forte_%d" % i, y, peak=-1.5)
        r = rng("poca %d" % i)
        m = n_of(.85)
        y = band(noise(r, m), 380, 7500, 1)*shape(m, [(0, 0), (.05, 1), (.2, .6), (.6, .14), (1, 0)])
        y += grains(r, m, 170, drop, curve=[.2, 1, .8, .35, .1])*1.1
        y += low(noise(r, m), 190)*decay(m, .06)*3
        bank.save("pneu/poca_%d" % i, y, peak=-4)
        # Off the lip of a ramp: load leaves the springs.
        r = rng("rampa %d" % i)
        m = n_of(.45)
        y = thump(r, m, 88, .6, .035)*.8+modes(r, m, [420, 690, 1130], [.05, .04, .03], [.25, .2, .12])
        y += band(noise(r, m), 300, 2600)*shape(m, [(0, 0), (.3, .22), (1, 0)])
        bank.save("pneu/rampa_%d" % i, y, peak=-5)
    air(bank)


def drop(r):
    """A bubble closing: the rising blip that makes water sound like water."""
    n = n_of(r.uniform(.012, .05))
    f = np.exp(r.uniform(np.log(500), np.log(3600)))
    t = np.arange(n)/SR
    return np.sin(TAU*(f*t+f*r.uniform(1, 6)*t*t))*decay(n, n/SR/4)*r.lognormal(-1.2, .7)


def air(bank):
    n = n_of(4)
    r = rng("vento carro")
    y = rolling(r, n, [(70, 420, 1, 2, .25), (400, 1500, .5, 3, .25), (1500, 6000, .16, 4, .25)])
    bank.save("ar/vento_velocidade", y, -20, loop=True)
    r = rng("vento salto")
    y = rolling(r, n, [(180, 900, .9, 2.5, .35), (900, 3200, .5, 4, .3)])
    y = y+ring(noise(r, n), [(640, 14, 1), (910, 16, .6)], 0, loop=True)*2
    bank.save("ar/vento_salto", y, -20, loop=True)
    for i in range(3):
        r = rng("giro %d" % i)
        m = n_of(.5)
        t = np.linspace(0, 1, m)
        whoosh = np.zeros(m)
        for a, b, g in [(160, 500, 1), (400, 1300, .8), (1100, 3600, .35)]:
            whoosh += band(noise(r, m), a, b)*g*np.exp(-((t-.42-.05*i)/(.12+.05*g))**2)*3
        bank.save("ar/giro_%d" % i, whoosh, peak=-4)

    # Nitro: valve, pressure, kick, burn, end.
    r = rng("nitro ativa")
    m = n_of(1.25)
    y = np.zeros(m)
    add(y, modes(r, n_of(.12), [1450, 2600, 3900, 640], [.012, .009, .006, .02], [1, .7, .4, .8]), 0, .9)
    gas = band(noise(r, m), 1700, 12000, 1)*shape(m, [(0, 0), (.02, .8), (.1, .35), (.16, 1), (.4, .45), (1, 0)])
    boom = np.sin(TAU*np.cumsum(shape(m, [(0, 40), (.09, 150), (.2, 70), (1, 38)]))/SR)*shape(m, [(0, 0), (.08, 0), (.1, 1), (.35, .4), (1, 0)])
    roar = np.tanh(ring(noise(r, m), [(130, 1.5, 1), (420, 1.6, .8), (1150, 1.5, .5)], .05)*1.2)*shape(m, [(0, 0), (.08, 0), (.13, 1), (.5, .5), (1, 0)])
    bank.save("nitro/ativa", y+gas*.42+boom*.95+roar*.85, -13, -1.2)
    r = rng("nitro pressao")
    m = n_of(.7)
    bank.save("nitro/pressao", band(noise(r, m), 2200, 13000, 1)*shape(m, [(0, 0), (.02, 1), (.12, .5), (.18, .9), (1, 0)]), peak=-5)
    n = n_of(2.5)
    r = rng("nitro queima")
    burn = rolling(r, n, [(60, 230, 1, 12, .3), (240, 900, .75, 20, .3), (900, 3400, .34, 28, .3), (4000, 11000, .15, 10, .2)])
    flutter = 1+.28*np.sin(TAU*round(31*2.5)*np.arange(n)/n)
    bank.save("nitro/queima", np.tanh(burn*flutter*.9), -17, loop=True)
    # Rises with speed: the game moves its pitch along the boost.
    t = np.arange(n)/n
    p = TAU*round(330*2.5)*t
    y = np.sin(p+.5*np.sin(2*p))+.5*np.sin(2.0*p)+.24*np.sin(3*p+.4)
    y = y*(1+.12*np.sin(TAU*40*t))+band(noise(r, n), 600, 2600, loop=True)*.8
    bank.save("nitro/turbina", y, -24, loop=True)
    r = rng("nitro fim")
    m = n_of(.95)
    y = band(noise(r, m), 900, 9000, 1)*shape(m, [(0, .1), (.05, 1), (.25, .35), (1, 0)])*.6
    y += np.sin(TAU*np.cumsum(shape(m, [(0, 520), (1, 70)]))/SR)*shape(m, [(0, .5), (.7, .12), (1, 0)])
    for k in range(3):
        b = noise(r, n_of(.1))*decay(n_of(.1), .012)
        add(y, ring(b, [(170, 2, 1), (460, 2, .8), (1300, 2, .4)], .1), .12+k*.11, 1.5-.35*k)
    bank.save("nitro/fim", y, peak=-3)
