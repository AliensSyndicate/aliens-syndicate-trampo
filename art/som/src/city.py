"""The street: beds that loop under everything and single events around the car."""
from dsp import *
from engines import MOTORS, ride
from tires import rolling, squeal, pebble
from impacts import norm, bar, sheet, tumble, slam, crunch
from voices import crowd, babble, room as _room, call
FLEET = {m.name: m for m in MOTORS}


def hum(r, n, seed, amount=1.0, tone=900):
    """Dozens of engines far away: low noise that breathes, plus faint drones."""
    y = norm(low(noise(r, n), 190, 1, loop=True))+norm(band(noise(r, n), 160, tone, 1, loop=True))*.55
    t = np.arange(n)/n
    for k in range(14):
        f = round(r.uniform(38, 150)*n/SR)
        y += np.sin(TAU*f*t+2.5*np.sin(TAU*r.integers(1, 5)*t+k))*np.exp(.8*wander(r, n, .35, loop=True))*.045
    return y*np.exp(.18*amount*wander(rng("folego "+seed), n, .4, loop=True))


def passing(name, seconds, speed, r, load=.6, closest=5.0, sr=SR):
    """One vehicle that comes, passes and leaves."""
    m = FLEET[name]
    n = n_of(seconds)
    t = np.linspace(-seconds/2, seconds/2, n)
    turns = (m.idle+(m.red-m.idle)*(.32+.16*load))*(1+.05*np.sin(TAU*t/seconds*1.3))
    y = ride(m, turns, np.full(n, load), r)+rolling(r, n, [(300, 1400, .5, 5, .15), (1400, 4200, .25, 8, .15)])
    away = np.sqrt(closest**2+(speed*t)**2)
    doppler = 343/(343+speed*speed*t/away)
    return resample(y*closest/away, doppler)


def make(bank):
    n = n_of(9)
    pair = lambda f: stereo(f(0), f(1))
    bank.save("cidade/fundo_longe", pair(lambda s: hum(rng("longe %d" % s), n, "longe")), -27, loop=True)

    # Close traffic: the hum plus cars that pass at both sides.
    def near(s, title, rate, fleet):
        r = rng("%s %d" % (title, s))
        y = norm(hum(r, n, title, 1.4, 1500))*.8
        r = rng(title+" carros")
        for k in range(rate):
            name = fleet[k % len(fleet)]
            car = norm(passing(name, r.uniform(2.8, 4.5), r.uniform(7, 13), r, r.uniform(.35, .8), r.uniform(6, 14)))
            pan = r.uniform(.15, .85)
            add(y, low(car, r.uniform(1300, 3600), 1), r.uniform(0, 9), r.uniform(.25, .6)*np.sqrt(pan if s else 1-pan), True)
        return y
    bank.save("cidade/transito", pair(lambda s: near(s, "transito", 9, ["sedan", "hatch", "moto", "perua", "van", "sedan", "onibus"])), -23, loop=True)
    bank.save("cidade/avenida", pair(lambda s: near(s, "avenida", 15, ["sedan", "onibus", "moto", "hatch", "van", "caminhao", "moto", "perua"])), -21, loop=True)

    def steps(r, n, rate, loop=True):
        def one(q):
            m = n_of(.07)
            f = q.uniform(130, 230)
            return (modes(q, m, [f, f*2.3], [.012, .007], [1, .5])+band(noise(q, m), 700, 4200)*decay(m, .008)*.35)*q.lognormal(-.5, .5)
        return grains(r, n, rate, one, loop)

    def people(title, count, pace, walk, rms, extra=None):
        r = rng(title)
        y = crowd(r, 9, count, pace)
        y = y/np.abs(y).max()
        for s in range(2):
            y[:, s] += norm(steps(rng("%s passos %d" % (title, s)), n, walk))*.35
            if extra:
                y[:, s] += extra(s)
            y[:, s] = room(rng("sala "+title), y[:, s], .5, .25, 3000, True)
        bank.save("cidade/"+title, y, rms, loop=True)
    people("multidao", 26, 5.2, 11, -24)
    people("calcada", 7, 4.8, 5, -28)
    # 25 de Março and the Mercadão: faster talk, trolleys and crates.
    def trade(s):
        r = rng("comercio miudezas %d" % s)
        y = np.zeros(n)
        for k in range(16):
            add(y, norm(sheet(r, n_of(.2), .6, .4)), r.uniform(0, 9), r.uniform(.04, .16), True)
        for k in range(3):
            add(y, trolley(r, 2.2)*.12, r.uniform(0, 9), 1, True)
        for k in range(4):
            add(y, low(call(r, k % 2, [(0, 1), (.4, 1.4), (1, 1.1)], ["a", "O", "a"], r.uniform(.8, 1.4)), 1900), r.uniform(0, 9), .16, True)
        return y
    people("comercio", 34, 6.0, 14, -22.5, trade)
    def cutlery(s):
        r = rng("talheres %d" % s)
        y = np.zeros(n)
        for k in range(46):
            f = r.uniform(2300, 6200)
            add(y, modes(r, n_of(.14), [f, f*2.4], [.04, .02], [1, .4]), r.uniform(0, 9), r.uniform(.01, .07), True)
        return y
    people("restaurantes", 15, 4.7, 3, -26, cutlery)

    def valley(s):
        r = rng("vale %d" % s)
        y = norm(hum(r, n, "vale", 1.8, 600))
        return room(r, y+norm(low(noise(r, n), 90, 1, loop=True))*.5, 1.2, .5, 1200, True)
    bank.save("cidade/vale", pair(valley), -25, loop=True)

    def terminal(s):
        r = rng("terminal %d" % s)
        y = np.zeros(n)
        m = FLEET["onibus"]
        for k in range(3):
            one = ride(m, np.full(n, m.idle*r.uniform(.96, 1.1)), np.full(n, .15), r)
            cut = n_of(.4)
            one[:cut] = one[:cut]*np.linspace(0, 1, cut)+one[-cut:]*0
            one[-cut:] *= np.linspace(1, 0, cut)
            y += np.roll(norm(low(one, 1500, 1)), r.integers(0, n))*.45
        y += norm(hum(r, n, "terminal", 1, 700))*.4
        return room(r, y, .8, .35, 2200, True)
    bank.save("cidade/terminal", pair(terminal), -24, loop=True)

    def tunnel(s):
        r = rng("tunel %d" % s)
        y = norm(low(noise(r, n), 130, 1, loop=True))+norm(ring(noise(r, n), [(62, 9, 1), (93, 10, .8), (148, 12, .5)], loop=True))*.8
        y += norm(band(noise(r, n), 300, 1400, 1, loop=True))*.14
        return y*np.exp(.2*wander(r, n, .5, loop=True))
    bank.save("cidade/tunel", pair(tunnel), -22, loop=True)

    def vents(s):
        r = rng("ventilacao %d" % s)
        m = n_of(4)
        t = np.arange(m)/m
        y = norm(band(noise(r, m), 140, 1200, 1, loop=True))
        for f, g in [(59, .5), (118, .35), (236, .16), (354, .1)]:
            y += np.sin(TAU*f*4*t+s)*g
        return y
    bank.save("cidade/ventilacao", vents(0), -26, loop=True)
    r = rng("transformador")
    m = n_of(2)
    t = np.arange(m)/m
    bank.save("cidade/zumbido", sum(np.sin(TAU*f*2*t+f)*g for f, g in [(120, 1), (240, .6), (360, .35), (480, .25), (720, .12)])+norm(band(noise(r, m), 1500, 5000, loop=True))*.06, -28, loop=True)

    single(bank, steps)


def trolley(r, seconds):
    """Hard little wheels over pavement joints."""
    n = n_of(seconds)
    y = norm(band(noise(r, n), 240, 2600))*.35*(1+.3*wander(r, n, 20))
    at = 0.0
    while at < seconds-.1:
        hit = ring(noise(r, n_of(.05))*decay(n_of(.05), .003), [(380, 3, 1), (1250, 4, .8), (2600, 4, .4)], .1)
        add(y, norm(hit), at, r.uniform(.5, 1))
        add(y, norm(hit), at+.045, r.uniform(.3, .7))
        at += .19*r.uniform(.9, 1.12)
    return norm(y)


def siren(kind, seconds, r):
    n = n_of(seconds)
    t = np.arange(n)/SR
    if kind == "policia":
        sweep = .5-.5*np.cos(TAU*t*.32)
        f = 640+760*sweep
        cut = (t % 6.4) > 4.6
        f = np.where(cut, 700+640*(.5-.5*np.cos(TAU*t*3.4)), f)
    elif kind == "ambulancia":
        f = np.where((t*1.15) % 1 < .5, 960., 720.)
        f = low(f-840, 40)+840
    else:
        f = 430+300*np.clip(np.sin(TAU*t*.19)*1.4, -1, 1)
    p = TAU*np.cumsum(f)/SR
    x = np.tanh(2.2*np.sin(p))+.35*np.sin(2*p)
    if kind == "bombeiro":
        for at in [2.2, 2.75, 5.6]:
            gate = np.clip((t-at)*60, 0, 1)*np.clip((at+.42-t)*40, 0, 1)
            x += np.tanh(3*(np.sin(TAU*233*t)+np.sin(TAU*294*t)))*gate*1.4
    return ring(x, [(900, 1.6, 1), (1900, 2, .7), (3100, 2.4, .35)], .1)


def single(bank, steps):
    for i in range(4):
        r = rng("passagem carro %d" % i)
        bank.save("cidade/passa_carro_%d" % i, passing(["sedan", "hatch", "perua", "sedan"][i], 3.4, r.uniform(9, 14), r, r.uniform(.4, .8)), -21)
    for i in range(3):
        r = rng("passagem moto %d" % i)
        y = passing("moto", 3.0, r.uniform(13, 19), r, .9, 4)
        if i:
            # The little horn between the lanes.
            t = np.arange(n_of(.08))/SR
            for k in range(4):
                add(y, np.tanh(3*np.sin(TAU*520*t))*np.sin(np.pi*np.linspace(0, 1, len(t))), .75+k*.15, .5*np.abs(y).max())
        bank.save("cidade/passa_moto_%d" % i, y, -20)
        r = rng("passagem caminhao %d" % i)
        bank.save("cidade/passa_caminhao_%d" % i, passing("caminhao", 4.6, 9, r, .8, 6), -19)
    bus = FLEET["onibus"]
    for i in range(2):
        r = rng("onibus sai %d" % i)
        n = n_of(4.6)
        turns = bus.idle+(bus.red-bus.idle)*shape(n, [(0, .02), (.08, .1), (.36, .78), (.4, .34), (.68, .8), (.72, .42), (1, .74)])
        y = ride(bus, turns, shape(n, [(0, .4), (.1, 1), (.36, 1), (.38, .2), (.42, 1), (1, .9)]), r)
        t = np.arange(n)/SR
        y = norm(y)+np.sin(TAU*np.cumsum(turns*1.72)/SR)*.09
        bank.save("cidade/onibus_acelera_%d" % i, y*shape(n, [(0, .3), (.1, 1), (.5, .9), (1, 0)]), -19)
        r = rng("onibus para %d" % i)
        n = n_of(3.6)
        turns = bus.idle+(bus.red-bus.idle)*shape(n, [(0, .4), (.5, .1), (.7, 0), (1, 0)])
        y = norm(ride(bus, turns, np.full(n, .15), r))*.6*shape(n, [(0, .3), (.4, 1), (1, .3)])
        whine = squeal(r, n_of(1.6), [(1840, 1), (2310, .4)], .006, .25, False)*shape(n_of(1.6), [(0, 0), (.6, .6), (.95, 1), (1, 0)])
        add(y, norm(whine), .35, .22)
        puff = band(noise(r, n_of(.8)), 1300, 9500, 1)*shape(n_of(.8), [(0, 0), (.03, 1), (.3, .45), (1, 0)])
        add(y, norm(puff), 2.05, .75)
        bank.save("cidade/onibus_freia_%d" % i, y, -21)
        r = rng("porta onibus %d" % i)
        y = np.zeros(n_of(1.3))
        add(y, norm(band(noise(r, n_of(.5)), 1500, 8000)*shape(n_of(.5), [(0, 0), (.05, 1), (1, 0)])), 0, .7)
        add(y, norm(slam(r, n_of(.3), 90, .3))+norm(sheet(r, n_of(.3), .8, .5))*.6, .72, .8)
        bank.save("cidade/porta_onibus_%d" % i, y, peak=-8)
    for i in range(4):
        r = rng("buzina longe %d" % i)
        a = [415, 370, 311, 247][i]
        parts = [[.12, .12], [.7], [.1, .1, .5], [.35, .2]][i]
        y, at = np.zeros(n_of(2.2)), .02
        for size in parts:
            t = np.arange(n_of(size))/SR
            tone = np.tanh(3*np.sin(TAU*a*t))+np.tanh(3*np.sin(TAU*a*1.26*t))
            add(y, tone*np.clip(np.minimum(t, size-t)*150, 0, 1), at)
            at += size+.09
        bank.save("cidade/buzina_longe_%d" % i, _room(r, low(y, 1500, 1), .9, .5), -24)
    for kind in ["policia", "ambulancia", "bombeiro"]:
        r = rng("sirene "+kind)
        seconds = {"policia": 6.25, "ambulancia": 20/1.15/2.5, "bombeiro": 1/.19*2}[kind]
        y = siren(kind, seconds, r)
        cut = n_of(.02)
        y[:cut] = y[:cut]*np.linspace(0, 1, cut)
        y[-cut:] *= np.linspace(1, 0, cut)
        bank.save("emergencia/sirene_"+kind, y, -17, loop=True)

    # Works, shutters, trolleys, metro.
    for i in range(2):
        r = rng("britadeira %d" % i)
        n = n_of(2.6)
        y = np.zeros(n)
        at = 0.0
        while at < 2.5:
            m = n_of(.06)
            hit = ring(noise(r, m)*decay(m, .004), [(95, 2, 1.4), (480, 3, 1), (1500, 3, .8), (3100, 3, .4)], .1)
            add(y, norm(hit), at, r.uniform(.8, 1))
            at += 1/(23+3*i)
        bank.save("cidade/britadeira_%d" % i, y*shape(n, [(0, 0), (.03, 1), (.96, 1), (1, 0)]), -19)
        r = rng("martelo %d" % i)
        y = np.zeros(n_of(2.2))
        for k in range(5):
            add(y, norm(bar(r, n_of(.4), 640*(1+.1*i), .12, 5))+norm(slam(r, n_of(.4), 130, .2))*.4, .05+k*.41+r.normal(0, .012), r.uniform(.7, 1))
        bank.save("cidade/martelo_%d" % i, _room(r, y, .4, .2), peak=-7)
        r = rng("serra %d" % i)
        n = n_of(2.4)
        t = np.arange(n)/SR
        f = shape(n, [(0, 900), (.15, 2350), (.3, 1950), (.75, 1850), (.85, 2350), (1, 700)])*(1+.01*wander(r, n, 25))
        p = TAU*np.cumsum(f)/SR
        y = np.tanh(2*np.sin(p)+np.sin(p*1.5))*.6+norm(band(noise(r, n), 1800, 9000))*shape(n, [(0, .1), (.2, .3), (.3, 1), (.75, 1), (.85, .2), (1, 0)])
        bank.save("cidade/serra_%d" % i, low(y*shape(n, [(0, 0), (.1, 1), (.9, 1), (1, 0)]), 6000, 1), -21)
        r = rng("porta metalica %d" % i)
        n = n_of(2.1)
        y = np.zeros(n)
        at, gap = .03, .055
        while at < 1.6:
            add(y, norm(sheet(r, n_of(.12), .7, .4)), at, r.uniform(.35, .8))
            at += gap*r.uniform(.85, 1.15)
        add(y, norm(sheet(r, n_of(.45), 1.4, 1))+norm(slam(r, n_of(.45), 85, .5))*.7, 1.62, 1.1)
        bank.save("cidade/porta_metalica_%d" % i, _room(r, y, .5, .2), peak=-4)
    for i in range(3):
        r = rng("carrinho de carga %d" % i)
        y = trolley(r, 2.8)*shape(n_of(2.8), [(0, 0), (.3, 1), (.7, .9), (1, 0)])
        bank.save("cidade/carrinho_%d" % i, y, -22)
        r = rng("mala %d" % i)
        n = n_of(2.6)
        y = norm(band(noise(r, n), 500, 3600))*.4*(1+.5*np.sin(TAU*31*np.arange(n)/SR))
        for k in range(8):
            add(y, norm(ring(noise(r, 500)*decay(500, .002), [(900, 3, 1), (2300, 4, .7)], .1)), k*.33, .6)
        bank.save("cidade/mala_%d" % i, y*shape(n, [(0, 0), (.3, 1), (.7, .9), (1, 0)]), -25)
        r = rng("bicicleta %d" % i)
        y = np.zeros(n_of(2.4))
        for k in range(38):
            add(y, modes(r, n_of(.02), [2600, 4300, 6100], [.003, .002, .0015], [1, .8, .4]), k*2.3/38, .6)
        y += band(noise(r, len(y)), 900, 4500)*.04
        y *= shape(len(y), [(0, 0), (.4, 1), (1, 0)])
        if i:
            bell = modes(r, n_of(.7), [2150, 2168, 5300], [.22, .22, .08], [1, .8, .3])
            add(y, bell, .7, .7)
            add(y, bell, .86, .6)
        bank.save("cidade/bicicleta_%d" % i, y, -25)
        for name, rate, hard in [("andando", 1.95, .7), ("correndo", 3.1, 1)]:
            r = rng("passos %s %d" % (name, i))
            size = 2.6 if name == "andando" else 1.7
            y, at, k = np.zeros(n_of(size)), .02, 0
            heel = [170, 240, 130][i]
            while at < size-.15:
                m = n_of(.11)
                hit = modes(r, m, [heel*(1+.06*(k % 2)), heel*2.4, heel*5.5], [.014, .009, .005], [1, .6, .3+.3*(i == 1)])
                hit += band(noise(r, m), 500, 4800)*decay(m, .011)*.4*hard
                add(y, hit, at, r.uniform(.8, 1))
                add(y, band(noise(r, m), 900, 5200)*decay(m, .012)*.22, at+.055, r.uniform(.6, 1))
                at += r.uniform(.96, 1.04)/rate
                k += 1
            bank.save("cidade/passos_%s_%d" % (name, i), y, peak=-9)
    for i in range(2):
        r = rng("metro trem %d" % i)
        n = n_of(6)
        y = norm(low(noise(r, n), 160))*1.1+norm(band(noise(r, n), 250, 1100))*.4
        for k in range(16):
            for lag in (0, .11):
                add(y, norm(slam(r, n_of(.2), 70, .3)), .5+k*.34+lag, .28)
        y = room(r, y, 1, .5, 1200)*shape(n, [(0, 0), (.35, 1), (.7, .8), (1, 0)])
        bank.save("cidade/metro_trem_%d" % i, y, -23)
    r = rng("metro aviso")
    y = np.zeros(n_of(2.4))
    for at, f in [(0, 659), (.32, 523), (.64, 784)]:
        add(y, modes(r, n_of(1.4), [f, f*2, f*3], [.4, .2, .1], [1, .35, .15]), at)
    bank.save("cidade/metro_aviso", _room(r, y, 1, .4), -25)
    r = rng("catraca")
    y = np.zeros(n_of(1.6))
    for at in (.05, .7, 1.1):
        for k in range(4):
            add(y, modes(r, n_of(.05), [780, 1900, 3300], [.01, .006, .004], [1, .7, .4]), at+k*.028, .8)
    bank.save("cidade/catraca", y, peak=-10)
    # Cathedral: hum, prime, minor third, fifth and nominal of a large bell.
    for i in range(2):
        r = rng("sino %d" % i)
        n = n_of(6.5)
        base = [220, 262][i]
        ratio = np.array([.5, 1, 1.183, 1.506, 2, 2.514, 2.662, 3.011, 4.166])
        y = modes(r, n, base*ratio, 1.9/ratio**.75, [.7, 1, .8, .45, .9, .35, .3, .25, .2])
        y += modes(r, n, base*ratio*1.0035, 1.7/ratio**.75, [.5, .7, .5, .3, .5, .2, .2, .1, .1])
        add(y, norm(noise(r, n_of(.05))*decay(n_of(.05), .006)), 0, .5)
        bank.save("cidade/sino_%d" % i, _room(r, low(y, 2600, 1), 1.4, .35), -21)
