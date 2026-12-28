"""Throats: people without words, dogs, cats and birds.

Real lines will be recorded speech. What is here are the wordless sounds of a
street: murmur, calls from afar, gasps. Nothing sounds like pain or injury."""
from dsp import *

# First three formants of Brazilian Portuguese vowels, adult male.
VOWELS = {"a": (730, 1250, 2550), "e": (430, 1980, 2600), "E": (560, 1800, 2550), "i": (290, 2250, 2950),
          "o": (430, 800, 2500), "O": (580, 950, 2480), "u": (310, 740, 2300)}


def throat(r, pitch, rough=.02, open_=.55):
    """Vocal folds along a pitch curve, with human unsteadiness."""
    n = len(pitch)
    f = pitch*(1+rough*wander(r, n, 28)+rough*.5*wander(r, n, 6))
    phase = np.cumsum(f)/SR
    p = phase % 1
    x = np.where(p < open_, .5*(1-np.cos(TAU*p/open_/1.0))*(1-(p/open_)**5), 0)
    return np.diff(x, prepend=0)*12


def speak(r, pitch, vowels, scale=1.0, breath=.05, rough=.02, sharp=9):
    """Glide through vowels. Several fixed filters are blended along time."""
    n = len(pitch)
    x = throat(r, pitch, rough)
    x = x/(x.std()+1e-9)+noise(r, n)*breath
    marks = np.linspace(0, 1, len(vowels)) if len(vowels) > 1 else np.array([0.])
    t = np.linspace(0, 1, n)
    out = np.zeros(n)
    steps = max(1, (len(vowels)-1)*5)
    for k in range(steps+1):
        at = k/steps
        w = np.clip(1-np.abs(t-at)*steps, 0, 1) if steps > 1 or len(vowels) > 1 else np.ones(n)
        tone = [np.interp(at, marks, [VOWELS[v][i] for v in vowels])*scale for i in range(3)]
        out += ring(x, [(tone[0], sharp*.6, 1), (tone[1], sharp, .6), (tone[2], sharp*1.3, .3), (3500*scale, 9, .12)], .01)*w
    return out/(np.abs(out).max()+1e-9)


def consonant(r, seconds, lo, hi):
    n = n_of(seconds)
    return band(noise(r, n), lo, hi)*decay(n, seconds/3)


def babble(r, seconds, base, scale, pace=5.2):
    """Speech-like syllables that never form a word."""
    n = n_of(seconds)
    out = np.zeros(n)
    at = r.uniform(0, .3)
    while at < seconds-.3:
        phrase = r.integers(3, 9)
        height = base*r.uniform(.9, 1.2)
        for k in range(phrase):
            size = 1/pace*r.uniform(.7, 1.35)*(1.6 if k == phrase-1 else 1)
            if at > seconds-size-.05:
                break
            m = n_of(size)
            fall = height*(1.12-.22*k/phrase)
            curve = shape(m, [(0, fall*r.uniform(.96, 1.04)), (.4, fall*r.uniform(1, 1.12)), (1, fall*r.uniform(.86, .98))])
            v = list(r.choice(list("aeEioOu"), r.integers(1, 3)))
            y = speak(r, curve, v, scale, .06)*shape(m, [(0, 0), (.15, 1), (.7, .8), (1, 0)])
            add(out, y, at, r.uniform(.6, 1))
            if r.random() < .55:
                add(out, consonant(r, .05, 1800, 7000), at, .13)
            at += size*r.uniform(.82, 1)
        at += r.uniform(.25, 1.3)
    return out


def crowd(r, seconds, people, pace=5.2):
    """Many babbling voices on a loop."""
    n = n_of(seconds)
    left, right = np.zeros(n), np.zeros(n)
    for k in range(people):
        woman = r.random() < .5
        y = babble(r, seconds, r.uniform(180, 235) if woman else r.uniform(98, 145), r.uniform(1.12, 1.2) if woman else r.uniform(.95, 1.04), pace*r.uniform(.85, 1.15))
        y = low(y, r.uniform(1100, 3600), 1)
        y = np.roll(y, r.integers(0, n))*r.uniform(.35, 1)
        pan = r.uniform(.1, .9)
        left += y*np.sqrt(1-pan)
        right += y*np.sqrt(pan)
    return stereo(left, right)


def call(r, woman, tune, vowels, size):
    """Street vendor heard from down the block: a sung, wordless cry."""
    n = n_of(size)
    base = (225 if woman else 140)*r.uniform(.94, 1.08)
    curve = base*shape(n, tune)*(1+.012*np.sin(TAU*5.6*np.arange(n)/SR))
    return speak(r, curve, vowels, 1.15 if woman else 1.0, .05, .012)*shape(n, [(0, 0), (.04, 1), (.85, .9), (1, 0)])


def make(bank):
    # Wordless reactions of whoever had to jump aside.
    who = {"homem": (150, 1.0), "mulher": (255, 1.15), "crianca": (340, 1.32), "idoso": (128, .97), "idosa": (215, 1.1)}
    for name, (base, scale) in who.items():
        cries = [("ei", ["e", "i"], .3, [(0, 1.15), (.3, 1.5), (1, 1.05)]), ("opa", ["O", "a"], .36, [(0, 1.1), (.45, 1.45), (1, .9)]),
                 ("oh", ["O", "o"], .45, [(0, 1.5), (.25, 1.7), (1, 1)]), ("ah", ["a"], .33, [(0, 1.6), (.2, 1.8), (1, 1.2)])]
        for i, (title, vowels, size, tune) in enumerate(cries):
            r = rng("grito %s %d" % (name, i))
            n = n_of(size*r.uniform(.92, 1.1))
            rough = .045 if name in ("idoso", "idosa") else .018
            y = speak(r, base*shape(n, tune), vowels, scale, .09, rough)*shape(n, [(0, 0), (.06, 1), (.6, .85), (1, 0)])
            if title == "opa":
                hole = int(n*.42)
                y[hole:hole+n_of(.045)] *= .05
            bank.save("gente/%s_%s" % (name, title), room(r, y, .3, .1), -16)
    for i in range(3):
        r = rng("susto %d" % i)
        n = n_of(.42)
        y = band(noise(r, n), 700, 4800, 1)*shape(n, [(0, 0), (.5, 1), (.62, .1), (1, 0)])
        bank.save("gente/susto_%d" % i, ring(y, [(900, 3, 1), (1700, 4, .7), (2900, 4, .5)], .15), peak=-9)
    vendors = [(0, [(0, 1), (.3, 1.34), (.7, 1.34), (1, 1)], ["O", "a", "i", "a"], 1.3), (1, [(0, 1.2), (.2, 1.5), (.55, 1.2), (.8, 1.5), (1, 1.1)], ["a", "E", "a", "o"], 1.5),
               (0, [(0, 1.5), (.45, 1.5), (.5, 1.12), (1, 1)], ["e", "a", "O"], 1.1), (1, [(0, 1), (.15, 1.33), (.6, 1.5), (1, 1.33)], ["o", "i", "a"], 1.4),
               (0, [(0, 1.12), (.25, 1.5), (.75, 1.68), (1, 1.3)], ["a", "a", "u", "a"], 1.7)]
    for i, (woman, tune, vowels, size) in enumerate(vendors):
        r = rng("camelo %d" % i)
        y = call(r, woman, tune, vowels, size)
        tail = np.concatenate([y, np.zeros(n_of(.5))])
        bank.save("cidade/camelo_%d" % i, room(r, low(tail, 3300, 1), .6, .32), -19)
    for i in range(4):
        r = rng("conversa %d" % i)
        y = babble(r, 3.4, 210 if i % 2 else 118, 1.15 if i % 2 else 1)
        y += np.roll(babble(r, 3.4, 125 if i % 2 else 200, 1 if i % 2 else 1.16), 9000)*.7
        bank.save("cidade/conversa_%d" % i, room(r, low(y, 3000, 1), .3, .15), -21)
    dogs(bank)
    cats(bank)
    birds(bank)


def bark(r, base, size, scale, rough=.05):
    n = n_of(size)
    curve = base*shape(n, [(0, .72), (.18, 1.35), (.45, 1.1), (1, .55)])
    x = throat(r, curve, rough, .5)
    x = x/(x.std()+1e-9)+band(noise(r, n), 400, 5200)*.55
    y = ring(np.tanh(x*1.2), [(620*scale, 3, 1), (1180*scale, 3.5, .9), (2350*scale, 4, .4), (260*scale, 2, .5)], .05)
    return y/np.abs(y).max()*shape(n, [(0, 0), (.07, 1), (.4, .85), (.75, .25), (1, 0)])


def dogs(bank):
    for name, base, scale, size in [("grande", 265, .86, .24), ("pequeno", 520, 1.32, .15)]:
        for i in range(4):
            r = rng("latido %s %d" % (name, i))
            y = np.zeros(n_of(1.5))
            at = 0.0
            for k in range([1, 2, 2, 3][i]):
                add(y, bark(r, base*r.uniform(.93, 1.08), size*r.uniform(.9, 1.15), scale), at, r.uniform(.8, 1))
                at += size+r.uniform(.12, .24)
            bank.save("bicho/cao_%s_%d" % (name, i), room(r, y[:n_of(at+.12)], .25, .1), peak=-3)
        for i in range(2):
            r = rng("alerta %s %d" % (name, i))
            y = np.zeros(n_of(1.9))
            for k in range(5):
                add(y, bark(r, base*1.12*r.uniform(.95, 1.08), size*.85, scale), k*(size+.1)*r.uniform(.96, 1.04), .9)
            bank.save("bicho/cao_%s_alerta_%d" % (name, i), room(r, y, .25, .1)[:n_of(5*(size+.1)+.1)], peak=-3)
            # Startled: one high yap while it is already running off.
            r = rng("susto cao %s %d" % (name, i))
            n = n_of(size*1.1)
            y = bark(r, base*1.75, size*1.1, scale*1.15, .03)
            bank.save("bicho/cao_%s_susto_%d" % (name, i), room(r, y, .2, .08), peak=-5)
    for i in range(2):
        r = rng("rosnado %d" % i)
        n = n_of(1.3)
        x = throat(r, shape(n, [(0, 62), (.5, 84), (1, 66)])*1.0, .09, .45)
        x = x/x.std()+noise(r, n)*.5
        y = ring(x, [(330, 2.5, 1), (780, 3, .7), (1900, 3, .3)], .05)*shape(n, [(0, 0), (.15, .8), (.6, 1), (1, 0)])
        bank.save("bicho/rosnado_%d" % i, y, -19)
    for i in range(3):
        r = rng("latido longe %d" % i)
        y = np.zeros(n_of(2.8))
        for k in range(r.integers(2, 6)):
            add(y, bark(r, 330*r.uniform(.85, 1.2), .2, 1), k*r.uniform(.38, .5), r.uniform(.6, 1))
        bank.save("bicho/cao_longe_%d" % i, room(r, low(y, 1500, 1), .8, .5), -23)
    # Claws on the pavement, for dogs and cats in a hurry.
    for name, rate, tone in [("cao", 13, 1900), ("gato", 15, 1250)]:
        r = rng("patas "+name)
        y = np.zeros(n_of(1.1))
        for k in range(rate):
            m = n_of(.03)
            tap = ring(noise(r, m)*decay(m, .003), [(tone*r.uniform(.8, 1.3), 4, 1), (320, 2, 1)], .1)
            add(y, tap, k/rate+r.normal(0, .006), r.uniform(.5, 1)*(1-.5*k/rate))
        bank.save("bicho/patas_%s" % name, y, peak=-9)


def cats(bank):
    def meow(r, tune, size, vowels, rough=.012, breath=.04):
        n = n_of(size)
        y = speak(r, 100*shape(n, tune), vowels, 1.55, breath, rough, 7)
        return y*shape(n, [(0, 0), (.12, .7), (.45, 1), (.8, .6), (1, 0)])
    for i in range(4):
        r = rng("miado %d" % i)
        k = r.uniform(.92, 1.12)
        y = meow(r, [(0, 4.4*k), (.3, 7.1*k), (.6, 6.6*k), (1, 4.2*k)], r.uniform(.55, .85), ["i", "e", "a", "u"])
        bank.save("bicho/miado_%d" % i, room(r, y, .25, .1), -20)
    for i in range(2):
        r = rng("miado alerta %d" % i)
        y = meow(r, [(0, 3.6), (.3, 4.6), (.7, 5.1), (1, 4.4)], 1.1, ["u", "a", "a", "o"], .05, .16)
        bank.save("bicho/miado_alerta_%d" % i, room(r, y, .25, .1), -19)
        r = rng("gato susto %d" % i)
        n = n_of(.65)
        hiss = band(noise(r, n), 2300, 9500, 1)*shape(n, [(0, 0), (.05, 1), (.5, .7), (1, 0)])
        y = hiss+meow(r, [(0, 8), (.2, 10.5), (1, 7)], .65, ["e", "a"], .07, .3)*.5
        bank.save("bicho/gato_susto_%d" % i, y, peak=-6)


def chirp(r, points, size, harm=.12, trill=0.0, rate=30):
    """A whistle through given frequencies."""
    n = n_of(size)
    t = np.arange(n)/SR
    f = shape(n, points)*(1+trill*np.sin(TAU*rate*t))
    p = TAU*np.cumsum(f)/SR
    return (np.sin(p)+harm*np.sin(2*p))*np.sin(np.pi*np.linspace(0, 1, n))**.6


def birds(bank):
    def song(r, notes, seconds):
        y = np.zeros(n_of(seconds))
        for at, points, size, g in notes:
            add(y, chirp(r, points, size), at, g)
        return y
    # Great kiskadee, the three notes that every Brazilian knows.
    for i in range(2):
        r = rng("bem te vi %d" % i)
        k = r.uniform(.95, 1.06)
        y = song(r, [(0, [(0, 2600*k), (.5, 3300*k), (1, 2900*k)], .17, .8), (.24, [(0, 2700*k), (.6, 3000*k), (1, 2500*k)], .1, .6),
                     (.38, [(0, 2800*k), (.3, 4100*k), (1, 2500*k)], .34, 1)], .95)
        bank.save("bicho/bem_te_vi_%d" % i, room(r, y, .5, .25), -23)
    # Rufous-bellied thrush: slow flute phrases.
    for i in range(3):
        r = rng("sabia %d" % i)
        scale = np.array([1500, 1690, 1900, 2140, 2250, 2520])*r.uniform(.95, 1.06)
        y, at = np.zeros(n_of(3.2)), 0.0
        while at < 2.7:
            a, b, c = r.choice(scale, 3)
            size = r.uniform(.14, .32)
            add(y, chirp(r, [(0, a), (.5, b), (1, c)], size, .08, .004), at, r.uniform(.6, 1))
            at += size+r.uniform(.03, .12)
        bank.save("bicho/sabia_%d" % i, room(r, y, .6, .3), -24)
    for i in range(3):
        r = rng("pardal %d" % i)
        y, at = np.zeros(n_of(1.8)), 0.0
        while at < 1.5:
            k = r.uniform(.9, 1.15)
            add(y, chirp(r, [(0, 3300*k), (.3, 5300*k), (.7, 4200*k), (1, 3600*k)], r.uniform(.05, .11), .2), at, r.uniform(.5, 1))
            at += r.uniform(.12, .42)
        bank.save("bicho/pardal_%d" % i, room(r, y, .4, .2), -24)
    for i in range(3):
        r = rng("pombo %d" % i)
        n = n_of(1.5)
        t = np.arange(n)/SR
        f = shape(n, [(0, 300), (.12, 420), (.3, 370), (.42, 330), (.55, 440), (.8, 380), (1, 320)])*r.uniform(.93, 1.07)
        coo = np.sin(TAU*np.cumsum(f)/SR+.35*np.sin(TAU*np.cumsum(f*2)/SR))
        env = shape(n, [(0, 0), (.08, .8), (.3, .6), (.38, .05), (.5, 1), (.8, .7), (1, 0)])*(1+.45*np.sin(TAU*24*t))
        bank.save("bicho/pombo_%d" % i, coo*env+band(noise(r, n), 250, 700)*env*.12, -23)

    def flap(r, m):
        return band(noise(r, m), 240, 3400, 1)*np.exp(-((np.linspace(0, 1, m)-.35)/.2)**2)
    for i in range(3):
        r = rng("asas %d" % i)
        y, at, k = np.zeros(n_of(1.1)), 0.0, 0
        while at < .95:
            add(y, flap(r, n_of(.055)), at, 1-.55*at)
            add(y, noise(r, 90)*decay(90, .0007), at+.018, .5*(1-.6*at))
            at += .072*r.uniform(.92, 1.08)
        bank.save("bicho/asas_%d" % i, y, peak=-6)
        r = rng("revoada %d" % i)
        y = np.zeros(n_of(2.4))
        for b in range(11):
            at, speed, g = abs(r.normal(0, .14)), r.uniform(.062, .085), r.uniform(.4, 1)
            end = at+r.uniform(1.1, 2.1)
            while at < end and at < 2.3:
                add(y, flap(r, n_of(.05)), at, g*max(0, 1-at/2.3))
                at += speed*r.uniform(.94, 1.06)
        bank.save("bicho/revoada_%d" % i, y, -18)
