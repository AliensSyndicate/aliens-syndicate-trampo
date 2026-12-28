"""Wind, plants, rain and storms."""
from dsp import *
from tires import rolling, drop, pebble
from impacts import leaves, norm, sheet, glass


def both(make_side):
    return stereo(make_side(0), make_side(1))


def rain(r, n, hiss, drops, lo, hi, rumble=0.0):
    y = norm(band(noise(r, n), lo, hi, 1, loop=True))*hiss
    y += norm(grains(r, n, drops, lambda q: band(noise(q, 200), 1500, 12000)*decay(200, .0011)*q.lognormal(-.6, .8), True))*(1-hiss*.5)
    if rumble:
        y += norm(low(noise(r, n), 420, 1, loop=True))*rumble
    return y


def make(bank):
    n = n_of(6)
    bed = {"garoa": (.35, 260, 3500, 12500, 0, -32), "fraca": (.5, 700, 2200, 12000, 0, -27), "moderada": (.7, 1500, 1200, 11000, .15, -23),
           "intensa": (.9, 2600, 650, 9500, .4, -18.5), "tempestade": (1.0, 3600, 380, 8500, .75, -15.5)}
    for name, (hiss, drops, lo, hi, rumble, rms) in bed.items():
        bank.save("clima/chuva_"+name, both(lambda side: rain(rng("chuva %s %d" % (name, side)), n, hiss, drops, lo, hi, rumble)), rms, loop=True)
    # What each drop hits: the game adds these around the car.
    n = n_of(4)
    def on(name, r, rate, one, rms, extra=None):
        y = norm(grains(r, n, rate, one, True))
        bank.save("clima/"+name, y if extra is None else y+extra, rms, loop=True)
    r = rng("gotas asfalto")
    on("gotas_asfalto", r, 420, lambda q: (band(noise(q, 260), 900, 7000)*decay(260, .0016)+modes(q, 260, [q.uniform(700, 1900)], [.004], [.4]))*q.lognormal(-.4, .7), -24)
    r = rng("gotas teto")
    on("gotas_teto", r, 190, lambda q: modes(q, n_of(.09), [q.uniform(240, 420), q.uniform(520, 900), q.uniform(1100, 2100)], [.022, .013, .006], [1, .7, .5])*q.lognormal(-.4, .7), -23)
    r = rng("gotas vidro")
    on("gotas_vidro", r, 240, lambda q: modes(q, n_of(.03), [q.uniform(1500, 2900), q.uniform(3400, 6200)], [.004, .002], [1, .7])*q.lognormal(-.4, .7), -25)
    r = rng("gotas metal")
    on("gotas_metal", r, 150, lambda q: modes(q, n_of(.16), [q.uniform(600, 1300), q.uniform(1700, 3300), q.uniform(3900, 6400)], [.05, .03, .016], [1, .6, .35])*q.lognormal(-.4, .7), -24)
    r = rng("agua escorrendo")
    on("agua_escorrendo", r, 95, drop, -24, norm(band(noise(rng("agua fio"), n), 700, 4200, 1, loop=True))*.10)
    r = rng("agua sarjeta")
    on("agua_acumulada", r, 210, lambda q: low(drop(q), 1500), -25, norm(band(noise(rng("agua funda"), n), 220, 1700, 1, loop=True))*.2)
    r = rng("agua lancada")
    m = n_of(2.4)
    bank.save("clima/agua_lancada", rolling(r, m, [(900, 4200, .8, 9, .3), (3500, 12000, .8, 13, .35)])+grains(r, m, 300, drop, True)*.8, -20, loop=True)
    r = rng("limpador")
    m = n_of(1.3)
    y = np.zeros(m)
    for at, f0, f1 in [(0, 340, 520), (.65, 500, 320)]:
        k = n_of(.46)
        rub = band(noise(r, k), 350, 2300)*np.sin(np.pi*np.linspace(0, 1, k))**.7
        moan = np.sin(TAU*np.cumsum(shape(k, [(0, f0), (1, f1)])*(1+.03*wander(r, k, 20)))/SR)*np.sin(np.pi*np.linspace(0, 1, k))**2
        add(y, rub*.8+moan*.22, at, 1, True)
        add(y, modes(r, n_of(.08), [120, 260], [.02, .012], [1, .6]), at+.47, 1.2, True)
    bank.save("clima/limpador", y, -27, loop=True)

    for name, long, crack, rumble, count in [("longe", 6.5, 0, 1, 3), ("perto", 5.5, .55, 1, 3), ("intenso", 6.0, 1, 1.1, 2)]:
        for i in range(count):
            r = rng("trovao %s %d" % (name, i))
            m = n_of(long)
            y = np.zeros(m)
            for k in range(9 if name == "longe" else 13):
                at = abs(r.normal(0, long*.2))+(.35 if name == "longe" else .02)
                size = n_of(r.uniform(.8, 2.2))
                roll = low(noise(r, size), r.uniform(70, 210 if name == "longe" else 420), 2)
                add(y, norm(roll)*np.sin(np.pi*np.linspace(0, 1, size)**.5), at, rumble*r.uniform(.4, 1)*np.exp(-at/(long*.45)))
            if crack:
                for k in range(int(5+9*crack)):
                    b = n_of(.18)
                    add(y, norm(high(noise(r, b)*decay(b, .012), 500, 1)), abs(r.normal(0, .12)), crack*r.uniform(.4, 1))
                add(y, norm(low(noise(r, n_of(.9)), 1500, 1))*decay(n_of(.9), .16), .01, crack*1.4)
            bank.save("clima/trovao_%s_%d" % (name, i), np.tanh(y*1.1), -17, -1.2)
    n = n_of(7)
    def gusty(name, parts, hum, rms):
        def side(s):
            r = rng("vento %s %d" % (name, s))
            y = rolling(r, n, parts)
            slow = np.exp(.5*wander(rng("vento folego "+name), n, .5, loop=True))
            sing = sum(ring(noise(r, n), [(f, 22, 1)], 0, loop=True)*np.exp(.7*wander(r, n, .7, loop=True)) for f in hum)
            return y*slow+(norm(sing)*1.2 if hum else 0)
        bank.save("clima/vento_"+name, both(side), rms, loop=True)
    gusty("brisa", [(110, 480, .8, .6, .35), (600, 2400, .25, .8, .4)], [], -31)
    gusty("forte", [(80, 420, 1, .7, .4), (420, 1700, .6, 1, .4), (1800, 6000, .14, 1.5, .4)], [430, 610], -20)
    for i in range(3):
        r = rng("rajada %d" % i)
        m = n_of(3)
        y = norm(band(noise(r, m), 130, 900))+norm(band(noise(r, m), 700, 3200))*.55+norm(ring(noise(r, m), [(520*r.uniform(.8, 1.2), 14, 1)]))*.5
        bank.save("clima/rajada_%d" % i, y*shape(m, [(0, 0), (.3, .8), (.45, 1), (.65, .45), (1, 0)])**1.4, -20)
        r = rng("objeto leve %d" % i)
        y = np.zeros(n_of(1.6))
        for k in range(7):
            hit = modes(r, n_of(.1), [r.uniform(500, 1100), r.uniform(1300, 2600)], [.018, .01], [1, .6])
            add(y, hit, k*.17+r.uniform(0, .09), r.uniform(.3, 1))
        add(y, band(noise(r, n_of(1.4)), 1200, 5000)*np.clip(wander(r, n_of(1.4), 6), 0, 2)*.12, .05)
        bank.save("clima/objeto_leve_%d" % i, y, peak=-9)
        r = rng("folhas arrastadas %d" % i)
        m = 2.4
        y = leaves(r, m, 260, (0, .6, 1, .5, .8, .3, 0))
        bank.save("natureza/folhas_arrastadas_%d" % i, y, -25)
        r = rng("folhas caindo %d" % i)
        bank.save("natureza/folhas_caindo_%d" % i, leaves(r, 1.8, 70, (0, 1, .8, .5, .3, 0)), -30)
        r = rng("galho %d" % i)
        m = n_of(1.2)
        t = np.arange(m)/SR
        creak = np.tanh(4*np.sin(TAU*np.cumsum(shape(m, [(0, 95), (.4, 140), (1, 88)])*(1+.12*wander(r, m, 12)))/SR))
        y = ring(creak, [(380, 5, 1), (820, 6, .7), (1500, 6, .3)])*shape(m, [(0, 0), (.2, .8), (.5, .3), (.7, .7), (1, 0)])
        bank.save("natureza/galho_%d" % i, y, -28)
    n = n_of(5)
    def rustle(name, rate, tone, breath, rms):
        def side(s):
            r = rng("copa %s %d" % (name, s))
            y = norm(grains(r, n, rate, lambda q: noise(q, 170)*decay(170, .0014)*q.lognormal(-.5, .7), True))
            y = band(y, *tone, 1, loop=True)
            return norm(y*np.exp(breath*wander(rng("copa folego "+name), n, .7, loop=True)))
        bank.save("natureza/"+name, both(side), rms, loop=True)
    rustle("copa_vento", 1500, (1600, 8500), .7, -27)
    rustle("copa_chuva", 1100, (900, 6500), .15, -25)
