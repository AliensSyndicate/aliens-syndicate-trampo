"""Crashes and breakage, built from the way each material vibrates."""
from dsp import *
from tires import squeal, rolling, pebble


def spread(r, lo, hi, count):
    return np.sort(np.exp(r.uniform(np.log(lo), np.log(hi), count)))


def sheet(r, n, size=1.0, ringing=1.0):
    """Car body panel: dull, dense, quick to die."""
    f = spread(r, 95/size, 2600, 26)
    d = .16*ringing*(120/f)**.42*r.uniform(.6, 1.3, 26)
    return modes(r, n, f, d, (110/f)**.35*r.uniform(.4, 1, 26))


def bar(r, n, base, seconds, count=7):
    """Hollow steel post: the uneven partials of a free bar."""
    ratio = np.array([1, 2.756, 5.404, 8.933, 13.34, 18.64, 24.8])[:count]
    f = base*ratio*r.uniform(.985, 1.015, count)
    return modes(r, n, np.concatenate([f, f*1.006]), np.tile(seconds/ratio**.45, 2), np.tile(1/ratio**.4, 2))


def wood(r, n, base=180, seconds=.05):
    f = base*np.array([1, 1.62, 2.7, 4.1, 6.3])*r.uniform(.94, 1.06, 5)
    return modes(r, n, f, seconds*(base/f)**.5, [1, .8, .55, .4, .25])


def crunch(r, n, rate, bright=1.0, length=.12):
    """Sheet metal folding: a dense shower of tiny buckles."""
    def one(q):
        m = n_of(q.uniform(.006, .03))
        return ring(noise(q, m)*decay(m, .004), [(q.uniform(250, 900)*bright, 4, 1), (q.uniform(1000, 3800)*bright, 5, .8)], .05)*q.lognormal(0, .7)
    env = np.exp(-np.linspace(0, n/SR, 40)/length)
    return grains(r, n, rate, one, curve=env)


def shard(r):
    n = n_of(r.uniform(.05, .22))
    f = np.exp(r.uniform(np.log(2300), np.log(9500)))
    return modes(r, n, [f, f*1.51, f*2.2], [.045, .03, .018], [1, .6, .35])*decay(n, .06)*r.lognormal(-1, .7)


def glass(r, n, rate=130, curve=(1, .55, .25, .1, 0)):
    y = grains(r, n, rate, shard, curve=curve)
    add(y, high(noise(r, n_of(.09)), 2600)*decay(n_of(.09), .014), 0, .9)
    return y


def slam(r, n, hz, weight):
    """The low blow that carries the mass."""
    t = np.arange(n)/SR
    drop = hz*(1+1.5*np.exp(-t/.018))
    return np.sin(TAU*np.cumsum(drop)/SR)*np.exp(-t/(.05+.07*weight))+low(noise(r, n), 320)*decay(n, .03+.03*weight)*1.6


def norm(x):
    return x/(np.abs(x).max()+1e-9)


def crash(r, seconds, hz, weight, metal, crush, shards=0.0, size=1.0, tail=1.0):
    n = n_of(seconds)
    y = norm(slam(r, n, hz, weight))*1.1*weight+norm(sheet(r, n, size, tail))*metal
    y += norm(crunch(r, n, 520, 1/size**.4, .07+.12*weight))*crush
    y += norm(ring(noise(r, n)*decay(n, .008), [(500, 1.5, 1), (1700, 1.5, .8)], .3))*.8
    if shards:
        add(y, norm(glass(r, n_of(seconds*.9))), .02, shards)
    return np.tanh(y*1.1)


def make(bank):
    # target: (low blow Hz, weight, metal, crush, glass, size, tail)
    body = {
        "carro": (68, .8, .75, .8, .35, 1, 1), "moto": (120, .35, .8, .55, .12, .55, 1.3), "van": (54, .95, .85, .8, .3, 1.35, 1.2),
        "onibus": (42, 1.15, .8, .75, .45, 1.8, 1.5), "caminhao": (38, 1.25, .95, .7, .12, 2.1, 1.7),
        "parede": (50, 1.1, .5, .6, .15, 1.1, .6), "arvore": (60, .95, .4, .45, .1, 1, .6), "barreira": (46, 1.1, .55, .7, .05, 1.2, .6),
    }
    for name, (hz, weight, metal, crush, shards, size, tail) in body.items():
        for step, (force, long) in enumerate([(.35, .4), (.7, .85), (1, 1.5)]):
            for i in range(3 if name in ("carro", "parede") else 2):
                r = rng("batida %s %d %d" % (name, step, i))
                y = crash(r, long, hz*r.uniform(.93, 1.08)*(1.25-.25*force), weight*(.5+.5*force), metal*(.75+.25*force),
                          crush*force, shards*max(0, force-.45)*1.8, size, tail*(.6+.4*force))
                if name in ("parede", "barreira"):
                    add(y, grains(r, n_of(long*.8), 210*force, pebble(700, 4800, .007), curve=[1, .6, .3, .1, 0]), .03, .5)
                if name == "arvore":
                    add(y, norm(wood(r, n_of(.4), 120, .09)), 0, .9)
                    add(y, leaves(r, long*.8), .05, .25*force)
                if name == "moto" and step:
                    add(y, norm(bar(r, n_of(.5), 410, .16, 5)), .05, .3)
                bank.save("batida/%s_%d_%d" % (name, step, i), y, peak=[-7, -3.5, -1][step])
    # Direction of the blow, layered over the target's own sound.
    for i in range(2):
        r = rng("frontal %d" % i)
        n = n_of(.9)
        y = norm(slam(r, n, 47, 1.2))+norm(crunch(r, n, 700, .8, .2))*.7
        bank.save("batida/frontal_%d" % i, np.tanh(y*1.2), peak=-2.5)
        r = rng("lateral %d" % i)
        n = n_of(.8)
        y = norm(sheet(r, n, 1.5, 1.4))+norm(slam(r, n, 83, .6))*.6
        add(y, norm(glass(r, n_of(.6), 80)), .015, .3)
        bank.save("batida/lateral_%d" % i, np.tanh(y*1.1), peak=-3)
        r = rng("traseira %d" % i)
        n = n_of(.7)
        plastic = modes(r, n, spread(r, 160, 1500, 12), [.03]*12, r.uniform(.4, 1, 12))
        y = norm(slam(r, n, 62, .8))*.9+norm(plastic)*.9+norm(crunch(r, n, 260, 1.2, .1))*.5
        bank.save("batida/traseira_%d" % i, np.tanh(y*1.1), peak=-3)
    for i in range(4):
        r = rng("contato %d" % i)
        n = n_of(.3)
        y = norm(sheet(r, n, .8, .6))*.8+norm(slam(r, n, 120, .2))*.5
        bank.save("batida/contato_%d" % i, y, peak=-7)

    n = n_of(2.4)
    scrape = lambda r, lo, hi: ring(noise(r, n)*np.exp(.5*wander(r, n, 26, loop=True)), [(f, 9, r.uniform(.4, 1)) for f in spread(r, lo, hi, 11)], .06, loop=True)
    r = rng("raspagem")
    bank.save("batida/raspagem", np.tanh(norm(scrape(r, 420, 5200))*2.4)+squeal(r, n, [(2210, 1), (2960, .5)], .02, 0)*.03, -18, loop=True)
    r = rng("arrasto")
    y = np.tanh(norm(scrape(r, 180, 3600))*2.6)
    y += grains(r, n, 38, lambda q: sheet(q, n_of(.09), 1, .3)*q.uniform(.1, .4), True)*.12
    bank.save("capota/arrasto_metal", y, -17, loop=True)
    r = rng("deslize")
    bank.save("capota/deslize", rolling(r, n, [(70, 340, .9, 8, .35), (420, 1700, .5, 14, .35), (2000, 6000, .22, 18, .4)]), -19, loop=True)
    for i in range(3):
        r = rng("lataria lado %d" % i)
        m = n_of(.85)
        y = norm(slam(r, m, 72*r.uniform(.9, 1.1), .8))+norm(sheet(r, m, 1.4, 1.1))*.9+norm(crunch(r, m, 380, .9, .1))*.6
        add(y, norm(glass(r, n_of(.6), 60)), .02, .28)
        bank.save("capota/lateral_%d" % i, np.tanh(y), peak=-2)
        r = rng("teto %d" % i)
        y = norm(slam(r, m, 55*r.uniform(.9, 1.1), 1))*1.1+norm(sheet(r, m, 2, .8))*.9+norm(crunch(r, m, 620, .7, .16))*.9
        add(y, norm(glass(r, n_of(.7), 110)), .015, .45)
        bank.save("capota/teto_%d" % i, np.tanh(y), peak=-1.5)
        r = rng("rodas %d" % i)
        y = norm(slam(r, m, 60, .7))+norm(modes(r, m, [88, 174, 330, 710], [.09, .06, .04, .02], [1, .7, .4, .2]))*.8
        add(y, norm(crunch(r, n_of(.4), 90, 1.3, .1)), .02, .3)
        bank.save("capota/rodas_%d" % i, y, peak=-4)
        r = rng("final %d" % i)
        m = n_of(1.1)
        y = norm(slam(r, m, 50, .9))+norm(sheet(r, m, 1.6, 1))*.6
        for k in range(5):
            add(y, norm(sheet(r, n_of(.12), .7, .5)), .16+k*.13+r.uniform(0, .04), .4/(k+1))
        bank.save("capota/final_%d" % i, np.tanh(y), peak=-3)
    # The wreck comes to rest: springs, a hubcap, metal that cools.
    for i in range(2):
        r = rng("repouso %d" % i)
        m = n_of(1.8)
        t = np.arange(m)/SR
        creak = np.tanh(3*np.sin(TAU*np.cumsum(shape(m, [(0, 260), (.3, 190), (.6, 230), (1, 150)])*(1+.05*wander(r, m, 18)))/SR))
        y = ring(creak, [(520, 5, 1), (1300, 6, .7)])*shape(m, [(0, 0), (.1, .5), (.3, .1), (.5, .35), (.8, 0), (1, 0)])
        for k in range(6):
            add(y, bar(r, n_of(.1), r.uniform(1500, 2800), .03, 3), .5+k*.2+r.uniform(0, .1), .16)
        bank.save("capota/repouso_%d" % i, y, peak=-10)
    breakage(bank)
    blasts(bank)


def leaves(r, seconds, rate=900, curve=(0, 1, .7, .4, .15, 0), loop=False):
    def one(q):
        m = n_of(q.uniform(.002, .009))
        return noise(q, m)*decay(m, .0022)*q.lognormal(-.4, .7)
    n = n_of(seconds)
    y = grains(r, n, rate, one, loop, curve=None if loop else curve)
    return norm(band(y, 1700, 9500, 1, loop=loop))


def splinter(r, seconds=.5, rate=70):
    """Fibres giving way: sharp cracks, close together at first."""
    def one(q):
        m = n_of(.03)
        return ring(noise(q, m)*decay(m, .0025), [(q.uniform(600, 1300), 4, 1), (q.uniform(1800, 3800), 4, .8)], .1)*q.lognormal(0, .6)
    return norm(grains(r, n_of(seconds), rate, one, curve=[1, .8, .4, .15, 0]))


def pot(r, n, base=900):
    f = base*np.array([1, 1.83, 2.41, 3.6, 5.1])*r.uniform(.95, 1.05, 5)
    return modes(r, n, f, [.05, .035, .03, .02, .012], [1, .8, .6, .4, .3])


def tumble(r, seconds, make_hit, times, falloff=.62):
    """Bounces that get closer and weaker."""
    y = np.zeros(n_of(seconds))
    at, gap, g = 0.0, times, 1.0
    while at < seconds-.02 and g > .06:
        add(y, make_hit(r), at, g)
        at += gap*r.uniform(.85, 1.15)
        gap *= .72
        g *= falloff
    return y


# Three moments for each object: hit, break (or shift), and pieces landing.
def breakage(bank):
    def save(name, moment, i, y, peak):
        bank.save("quebra/%s_%s_%d" % (name, moment, i), y, peak=peak)
    for i in range(3):
        r = rng("quebra arvore %d" % i)
        n = n_of(.45)
        save("arvore", "golpe", i, mix(norm(wood(r, n, 105, .09)), norm(slam(r, n, 66, .7))*.8, splinter(r, .4, 60)*.5), -3)
        y = np.zeros(n_of(1.3))
        add(y, splinter(r, .9, 85), 0, 1)
        add(y, norm(wood(r, n_of(.4), 140, .07)), .05, .7)
        add(y, leaves(r, 1.1), .12, .6)
        save("arvore", "quebra", i, y, -3)
        y = np.zeros(n_of(1.5))
        add(y, norm(slam(r, n_of(.5), 58, .7)), 0, .9)
        add(y, leaves(r, 1.3, 1300), 0, .8)
        add(y, splinter(r, .6, 40), .04, .4)
        save("arvore", "queda", i, y, -4)

        r = rng("quebra poste %d" % i)
        n = n_of(1.4)
        save("poste", "golpe", i, norm(bar(r, n, 96*r.uniform(.95, 1.05), .55))*.9+norm(slam(r, n, 74, .7)), -2.5)
        groan = np.tanh(4*np.sin(TAU*np.cumsum(shape(n, [(0, 210), (.35, 148), (1, 95)])*(1+.06*wander(r, n, 14)))/SR))
        y = ring(groan, [(330, 6, 1), (870, 7, .8), (1900, 8, .5)])*shape(n, [(0, .2), (.15, 1), (.6, .5), (1, 0)])
        save("poste", "quebra", i, norm(y)*.7+norm(crunch(r, n, 170, 1, .3))*.6, -5)
        y = tumble(r, 1.6, lambda q: norm(bar(q, n_of(.9), 118*q.uniform(.9, 1.15), .38))*.8+norm(slam(q, n_of(.9), 80, .4))*.5, .34, .5)
        save("poste", "queda", i, y, -3)

        r = rng("quebra cone %d" % i)
        n = n_of(.24)
        hollow = lambda q, f: modes(q, n, [f, f*1.9, f*3.1, f*4.6], [.032, .02, .012, .008], [1, .7, .4, .2])
        save("cone", "golpe", i, norm(hollow(r, 235*r.uniform(.9, 1.1)))+norm(noise(r, n)*decay(n, .004))*.5, -5)
        # Plastic gives way with a dull crack and a squeak.
        y = norm(crunch(r, n, 900, .5, .2))*.6+norm(hollow(r, 330*r.uniform(.9, 1.1)))*.8
        save("cone", "quebra", i, y, -8)
        save("cone", "queda", i, tumble(r, .7, lambda q: norm(hollow(q, 290*q.uniform(.85, 1.2))), .17), -9)

        r = rng("quebra grade %d" % i)
        n = n_of(1.1)
        mesh = lambda q, m, d: modes(q, m, spread(q, 420, 5200, 24), q.uniform(.4, 1, 24)*d, q.uniform(.3, 1, 24))
        save("grade", "golpe", i, norm(mesh(r, n, .28))+norm(slam(r, n, 110, .3))*.5, -4)
        shake = norm(grains(r, n, 62, lambda q: mesh(q, n_of(.12), .05)*q.uniform(.2, 1), curve=[1, .9, .6, .3, 0]))
        save("grade", "quebra", i, shake, -6)
        save("grade", "queda", i, tumble(r, 1.4, lambda q: norm(mesh(q, n_of(.6), .2)), .26, .55), -5)

        r = rng("quebra lixeira %d" % i)
        n = n_of(.7)
        drum = lambda q, f, d: modes(q, n, f*np.array([1, 1.59, 2.14, 2.65, 3.5, 4.8, 6.2]), d*np.array([1, .8, .7, .55, .4, .3, .2]), [1, .9, .8, .6, .5, .4, .3])
        save("lixeira", "golpe", i, norm(drum(r, 172, .13))+norm(crunch(r, n, 200, 1, .06))*.4, -3)
        lid = tumble(r, 1.2, lambda q: norm(modes(q, n_of(.3), spread(q, 700, 3600, 9), [.09]*9, q.uniform(.4, 1, 9))), .12, .8)
        save("lixeira", "quebra", i, lid, -6)
        y = np.zeros(n_of(1.5))
        for k in range(16):
            add(y, norm(drum(r, 185*r.uniform(.95, 1.05), .05)), k*.075*(1+k*.03), .7*(1-k/17))
        save("lixeira", "queda", i, y, -6)

        r = rng("quebra carrinho %d" % i)
        n = n_of(.8)
        save("carrinho", "golpe", i, norm(sheet(r, n, .8, 1.1))+norm(slam(r, n, 90, .6))*.7, -2.5)
        y = np.zeros(n_of(1.4))
        for k in range(15):
            f = r.uniform(900, 4200)
            clink = modes(r, n_of(.25), [f, f*2.71, f*5.1], [.07, .04, .02], [1, .5, .3])
            add(y, clink, abs(r.normal(.05, .33)), r.uniform(.25, .8))
        add(y, norm(crunch(r, n_of(.6), 220, 1.1, .15)), 0, .8)
        save("carrinho", "quebra", i, y, -4)
        y = tumble(r, 1.5, lambda q: norm(sheet(q, n_of(.5), .7, .9)), .3, .55)
        for k in range(6):
            f = r.uniform(1300, 3800)
            add(y, modes(r, n_of(.2), [f, f*2.7], [.06, .03], [1, .5]), r.uniform(.1, 1.1), .3)
        save("carrinho", "queda", i, y, -5)

        r = rng("quebra banco %d" % i)
        n = n_of(.6)
        save("banco", "golpe", i, norm(wood(r, n, 165, .06))+norm(bar(r, n, 260, .15, 5))*.5+norm(slam(r, n, 85, .5))*.5, -3)
        y = splinter(r, .7, 60)
        add(y, norm(wood(r, n_of(.3), 230, .04)), .03, .6)
        save("banco", "quebra", i, y, -4)
        save("banco", "queda", i, tumble(r, 1.0, lambda q: norm(wood(q, n_of(.3), 210*q.uniform(.8, 1.3), .045))+norm(bar(q, n_of(.3), 330, .08, 4))*.3, .2), -6)

        r = rng("quebra placa %d" % i)
        n = n_of(1.0)
        t = np.arange(n)/SR
        wobble = modes(r, n, [205, 338, 520, 790, 1240], [.4, .32, .25, .16, .1], [1, .9, .7, .5, .35])*(1+.6*np.sin(TAU*11*t)*np.exp(-t/.5))
        save("placa", "golpe", i, norm(wobble)+norm(noise(r, n)*decay(n, .003))*.6, -4)
        save("placa", "quebra", i, mix(norm(crunch(r, n_of(.5), 150, 1.2, .1))*.7, splinter(r, .5, 20)*.3), -7)
        save("placa", "queda", i, tumble(r, 1.2, lambda q: norm(modes(q, n_of(.5), spread(q, 240, 2600, 9), [.13]*9, q.uniform(.4, 1, 9))), .15, .74), -6)

        r = rng("quebra caixa %d" % i)
        n = n_of(.4)
        card = lambda q, m: band(noise(q, m), 160, 1500)*decay(m, .028)+modes(q, m, [118, 205], [.03, .02], [1.2, .7])
        save("caixa", "golpe", i, norm(card(r, n)), -5)
        crush = grains(r, n_of(.6), 170, lambda q: band(noise(q, 260), 700, 4200)*decay(260, .0024)*q.lognormal(-.3, .6), curve=[1, .8, .4, .1])
        save("caixa", "quebra", i, norm(crush), -8)
        save("caixa", "queda", i, tumble(r, .7, lambda q: norm(card(q, n_of(.2))), .16, .55), -10)

        r = rng("quebra cavalete %d" % i)
        n = n_of(.5)
        save("cavalete", "golpe", i, norm(wood(r, n, 260, .045))+norm(slam(r, n, 100, .3))*.4, -4)
        save("cavalete", "quebra", i, splinter(r, .5, 55), -6)
        save("cavalete", "queda", i, tumble(r, .9, lambda q: norm(wood(q, n_of(.25), 310*q.uniform(.8, 1.25), .035)), .15), -8)

        r = rng("quebra calcada %d" % i)
        n = n_of(.6)
        stone = lambda q, m, f: modes(q, m, [f, f*1.7, f*2.9, f*4.4], [.022, .015, .01, .007], [1, .7, .5, .3])
        save("calcada", "golpe", i, norm(slam(r, n, 84, .6))+norm(stone(r, n, 420))*.7+norm(noise(r, n)*decay(n, .006))*.5, -3)
        save("calcada", "quebra", i, norm(grains(r, n_of(.8), 110, lambda q: stone(q, n_of(.06), q.uniform(600, 2600))*q.lognormal(-.3, .7), curve=[1, .6, .3, .1, 0])), -6)
        drag = band(noise(r, n_of(.7)), 500, 3800)*(1+.6*wander(r, n_of(.7), 40))*shape(n_of(.7), [(0, 0), (.1, 1), (1, 0)])
        save("calcada", "queda", i, mix(norm(drag)*.4, tumble(r, .7, lambda q: norm(stone(q, n_of(.08), q.uniform(500, 1300))), .11, .7)), -8)

        r = rng("quebra vidro %d" % i)
        save("vidro", "golpe", i, norm(glass(r, n_of(.5), 240)), -3)
        save("vidro", "quebra", i, norm(glass(r, n_of(1.2), 260, (1, .8, .5, .25, .1, 0))), -4)
        save("vidro", "queda", i, norm(grains(r, n_of(1.2), 75, shard, curve=[.5, 1, .6, .3, .1, 0])), -9)

        r = rng("quebra vaso %d" % i)
        n = n_of(.5)
        save("vaso", "golpe", i, norm(pot(r, n, 560))+norm(slam(r, n, 105, .3))*.5, -4)
        y = norm(grains(r, n_of(.8), 95, lambda q: pot(q, n_of(.1), q.uniform(800, 2400))*q.lognormal(-.3, .6), curve=[1, .5, .25, .1, 0]))
        soil = band(noise(r, n_of(.8)), 180, 2400)*shape(n_of(.8), [(0, 0), (.1, 1), (.5, .3), (1, 0)])
        save("vaso", "quebra", i, y+norm(soil)*.45, -4)
        save("vaso", "queda", i, norm(grains(r, n_of(.8), 26, lambda q: pot(q, n_of(.08), q.uniform(1100, 2700)), curve=[1, .7, .3, .1]))+norm(soil)*.2, -10)

        r = rng("quebra semaforo %d" % i)
        n = n_of(1.4)
        save("semaforo", "golpe", i, norm(bar(r, n, 88, .6))*.8+norm(sheet(r, n, .7, 1))*.6+norm(slam(r, n, 70, .8)), -2)
        zap = band(noise(r, n_of(.35)), 2500, 11000)*np.clip(wander(r, n_of(.35), 40), 0, 2)*shape(n_of(.35), [(0, 1), (1, 0)])
        y = norm(crunch(r, n_of(1), 200, 1, .2))*.8
        add(y, norm(zap), .05, .4)
        add(y, norm(glass(r, n_of(.7), 100)), .04, .6)
        save("semaforo", "quebra", i, y, -4)
        y = tumble(r, 1.6, lambda q: norm(bar(q, n_of(.8), 104, .4))*.7+norm(sheet(q, n_of(.8), .7, .8))*.6, .3, .5)
        add(y, norm(glass(r, n_of(.5), 90)), .02, .4)
        save("semaforo", "queda", i, y, -3)

    # Small pieces, by material, for the bounces that are strong enough.
    pieces = {"metal": lambda r, n: norm(bar(r, n, r.uniform(420, 900), .09, 5))+norm(sheet(r, n, .5, .4))*.5,
              "madeira": lambda r, n: norm(wood(r, n, r.uniform(240, 420), .035)),
              "plastico": lambda r, n: norm(modes(r, n, [r.uniform(320, 520), 900, 1500], [.022, .014, .008], [1, .6, .3])),
              "folhas": lambda r, n: mix(leaves(r, n/SR, 700, (1, .6, .3, 0))*.8, norm(wood(r, n, 190, .03))*.4),
              "vidro": lambda r, n: norm(glass(r, n, 60, (1, .4, .1, 0))),
              "pedra": lambda r, n: norm(modes(r, n, [r.uniform(500, 900), 1500, 2600], [.018, .012, .008], [1, .6, .4]))}
    for name, one in pieces.items():
        for i in range(4):
            r = rng("pedaco %s %d" % (name, i))
            bank.save("quebra/pedaco_%s_%d" % (name, i), one(r, n_of(.32)), peak=-8)
    r = rng("rolando")
    n = n_of(1.6)
    y = np.zeros(n)
    for k in range(14):
        add(y, norm(drum(r, 200, .04)), k*1.6/14+r.normal(0, .006), r.uniform(.5, 1), True)
    bank.save("quebra/rolando", y, -22, loop=True)


def blasts(bank):
    """Ready for the day the design asks for them; nothing in the game explodes."""
    for name, hz, long, bright in [("pequena", 72, 1.1, 1), ("media", 52, 2.0, .8), ("intensa", 36, 3.2, .62)]:
        for i in range(2):
            r = rng("explosao %s %d" % (name, i))
            n = n_of(long)
            t = np.arange(n)/SR
            y = np.sin(TAU*np.cumsum(hz*(1+2.4*np.exp(-t/.03)))/SR)*np.exp(-t/(long*.2))*1.3
            y += norm(low(noise(r, n), 900*bright))*np.exp(-t/(long*.17))*1.5+norm(band(noise(r, n), 700, 5200*bright))*np.exp(-t/(long*.06))*1.1
            y *= np.exp(.25*wander(r, n, 11))
            bank.save("explosao/%s_%d" % (name, i), np.tanh(y*1.7), peak=-.8)
    r = rng("onda")
    n = n_of(1.2)
    t = np.arange(n)/SR
    y = np.sin(TAU*np.cumsum(30+50*np.exp(-t/.06))/SR)*np.exp(-t/.22)*1.4+norm(band(noise(r, n), 90, 1300))*np.exp(-((t-.12)/.12)**2)
    bank.save("explosao/onda", y, peak=-2)
    for i in range(2):
        r = rng("estilhacos %d" % i)
        y = norm(grains(r, n_of(1.6), 60, lambda q: bar(q, n_of(.12), q.uniform(500, 2600), .05, 4)*q.lognormal(-.4, .6), curve=[0, .5, 1, .6, .3, .1]))
        add(y, norm(glass(r, n_of(1.2), 80)), .15, .5)
        bank.save("explosao/estilhacos_%d" % i, y, peak=-5)
        r = rng("arremesso %d" % i)
        n = n_of(.9)
        t = np.linspace(0, 1, n)
        spin = .55+.45*np.sin(TAU*np.cumsum(shape(n, [(0, 17), (1, 9)]))/SR)
        bank.save("explosao/arremesso_%d" % i, norm(band(noise(r, n), 260, 2200))*spin*np.exp(-((t-.35)/.3)**2), peak=-6)
    # Echo between buildings: separate late reflections, then a wash.
    r = rng("eco")
    n = n_of(3)
    y = np.zeros(n)
    for k, at in enumerate([.09, .17, .31, .46, .7, 1.02, 1.4]):
        add(y, norm(low(noise(r, n_of(.5)), 1100/(1+k*.35)))*decay(n_of(.5), .08+.02*k), at, .9/(1+k*.5))
    y += norm(low(noise(r, n), 420))*shape(n, [(0, 0), (.1, .5), (1, 0)])*.5
    bank.save("explosao/eco", y, peak=-5)
