"""Engines. Each vehicle has five layers cut from the same crank turns, so the
game can fade between them without phasing and shift them together in pitch."""
from dsp import *

CYCLES = 36
SPAN = 1280          # samples per full engine cycle (two turns)


class Motor:
    def __init__(self, name, cyl, idle, red, pipes, uneven=0.12, diesel=0.0, breath=0.3, bark=1.0, whistle=0.0, order=None):
        self.name, self.cyl, self.idle, self.red = name, cyl, idle, red
        self.pipes, self.uneven, self.diesel = pipes, uneven, diesel
        self.breath, self.bark, self.whistle = breath, bark, whistle
        self.order = order or [k/cyl for k in range(cyl)]
        # The turn rate at which a layer file plays back at its natural speed.
        self.base = 120*SR/SPAN


# Exhaust and body resonances in Hz set the size of each vehicle.
MOTORS = [
    Motor("hatch", 4, 850, 6400, [(118, 2.2, 1), (265, 2.4, .8), (560, 2.6, .55), (1250, 2, .3), (2700, 1.6, .16)], .10, 0, .34, 1.15),
    Motor("sedan", 4, 780, 6000, [(95, 2, 1), (215, 2.2, .75), (450, 2.4, .42), (980, 2, .2), (2200, 1.6, .1)], .07, 0, .26, .85),
    Motor("perua", 4, 760, 5600, [(82, 2, 1), (180, 2.1, .85), (390, 2.2, .5), (860, 1.8, .26), (1900, 1.5, .12)], .14, 0, .32, 1.05),
    Motor("van", 4, 780, 4200, [(70, 1.9, 1), (155, 2, .9), (340, 2.1, .55), (900, 1.7, .34), (2100, 1.4, .24)], .16, .55, .3, 1, .10),
    Motor("moto", 1, 1500, 8800, [(170, 2.6, 1), (390, 2.6, .9), (820, 2.4, .65), (1750, 2, .42), (3600, 1.6, .24)], .16, 0, .36, 1.5),
    Motor("onibus", 6, 600, 2500, [(48, 1.8, 1), (104, 1.9, 1), (230, 2, .7), (620, 1.6, .4), (1500, 1.4, .28)], .10, .6, .34, 1, .20),
    Motor("caminhao", 6, 580, 2300, [(42, 1.7, 1), (90, 1.8, 1.05), (198, 1.9, .8), (520, 1.6, .5), (1300, 1.4, .34)], .15, .8, .32, 1.2, .16),
    Motor("emergencia", 8, 700, 5400, [(74, 2.1, 1), (165, 2.2, .95), (330, 2.3, .6), (760, 1.9, .34), (1900, 1.6, .16)], .22, .1, .32, 1.25, .05,
          [0, .125, .235, .39, .5, .61, .76, .875]),
]


def pulse(length, sharp):
    """One exhaust blow: quick rise, longer fall, then a slight vacuum."""
    x = np.arange(length)/length
    return (np.exp(-x*sharp)-np.exp(-x*sharp*5))*(1-x)-0.16*np.sin(np.pi*x)*x


def voice(m, x, blows, knocks, sr, load, turns, loop, r):
    """From raw combustion pulses to the sound that leaves the tailpipe."""
    n = len(x)
    hiss = band(noise(r, n), 240, min(5200, sr*0.42), 1, sr, loop)
    body = x+hiss*blows*(m.breath*(0.35+0.9*load))
    y = ring(body, m.pipes, 0.05+0.05*load, sr, loop)
    y /= np.sqrt((y**2).mean())+1e-9
    # Load opens the throttle: more grit and a brighter tone.
    drive = (0.7+1.5*load)*m.bark
    y = np.tanh(y*drive*0.8)/drive
    y = spectrum(y, lambda f: 1/np.sqrt(1+(f/(900+3600*load+turns*0.25))**2.4), sr, loop)
    y /= np.sqrt((y**2).mean())+1e-9
    # Valve train and belts, heard mostly when the exhaust is quiet.
    tick = ring(knocks, [(1500, 5, 1), (2300, 6, .8), (3300, 7, .5)], 0, sr, loop)
    tick /= np.sqrt((tick**2).mean())+1e-9
    y += tick*(0.055+0.05*(1-load)+m.diesel*(0.34-0.16*load))
    return y


def layer(m, turns, load, r):
    """A loop of whole cycles, as heard when it is played back at `turns`."""
    n = SPAN*CYCLES
    sr = SR*turns/m.base
    x, blows, knocks = np.zeros(n), np.zeros(n), np.zeros(n)
    rough = m.uneven*(1.5-load)*(1.6 if turns < m.idle*1.4 else 1)
    fixed = 1+r.normal(0, m.uneven*0.8, m.cyl)
    long = int(SPAN/max(2.0, m.cyl)*(1.25 if load > .4 else .95))
    one = pulse(long, 7+5*load)
    snap = np.exp(-np.arange(200)/26)*np.sin(np.arange(200)*0.9)
    for c in range(CYCLES):
        for k in range(m.cyl):
            at = (c+m.order[k])*SPAN+r.normal(0, SPAN*0.0035*(1.4-load))
            power = fixed[k]*(1+r.normal(0, rough*0.5))
            span = (int(at)+np.arange(long)) % n
            x[span] += one*power
            blows[span] += np.maximum(one, 0)*power
            for v in range(2):
                span = (int(at+SPAN*(0.17+0.31*v))+np.arange(200)) % n
                knocks[span] += snap*r.uniform(.5, 1)
            if m.diesel:
                span = (int(at)+np.arange(200)) % n
                knocks[span] += snap*3*power
    y = voice(m, x, blows, knocks, sr, load, turns, True, r)
    if m.whistle:
        # Turbo: a pure tone and air, on a whole number of periods.
        f = round((m.whistle*(0.35+load))**0+CYCLES*(38 if turns > m.idle*1.6 else 27))
        t = np.arange(n)/n
        y += np.sin(TAU*f*t+0.8*np.sin(TAU*3*t))*m.whistle*load*0.55
        y += band(noise(r, n), 1800, 3400, 2, sr, True)*m.whistle*load
    return y


def ride(m, turns, load, r, sr=SR):
    """The same engine along a curve of turns, for one-shots and passers-by."""
    n = len(turns)
    phase = np.cumsum(turns/120)/sr
    x, blows, knocks = np.zeros(n), np.zeros(n), np.zeros(n)
    snap = np.exp(-np.arange(90)/11)*np.sin(np.arange(90)*0.5)
    for k in range(m.cyl):
        marks = np.arange(np.ceil(phase[0]-m.order[k]), phase[-1]-m.order[k])+m.order[k]
        for at in np.searchsorted(phase, marks):
            if at >= n:
                continue
            gap = 120/max(turns[at], 60)*sr/max(2.0, m.cyl)
            long = int(min(gap*1.25, 4000))
            one = pulse(long, 7+5*load[at])*(1+r.normal(0, m.uneven*.6))*(0.25+0.75*load[at])
            w = min(long, n-at)
            x[at:at+w] += one[:w]
            blows[at:at+w] += np.maximum(one[:w], 0)
            w = min(90, n-at)
            knocks[at:at+w] += snap[:w]*(1+3*m.diesel)
    return voice(m, x, blows, knocks, sr, float(load.mean()), float(turns.mean()), False, r)


def make(bank):
    for m in MOTORS:
        r = rng("motor "+m.name)
        span = m.red-m.idle
        plan = [("lenta", m.idle, .12, -21), ("baixa", m.idle+span*.22, .75, -17), ("media", m.idle+span*.52, .85, -16),
                ("alta", m.idle+span*.9, 1, -15), ("solto", m.idle+span*.42, .08, -20)]
        for title, turns, load, rms in plan:
            bank.save("motor/%s_%s" % (m.name, title), layer(m, turns, load, r), rms, loop=True)
        # Ignition: the starter drags the crank, then the engine catches.
        n = n_of(1.7)
        catch = 0.62
        turns = shape(n, [(0, 180), (catch*.55, 230), (catch*.6, m.idle*.8), (catch*.75, m.idle+span*.24), (1, m.idle)])
        load = shape(n, [(0, .05), (catch*.55, .1), (catch*.62, .9), (catch*.8, .5), (1, .12)])
        y = ride(m, turns, load, r)
        t = np.arange(n)/SR
        crank = t < catch*.6*1.7
        whine = 0.5*np.sign(np.sin(TAU*(188+26*np.sin(TAU*9*t))*t))+0.6*np.sin(TAU*(560+70*np.sin(TAU*9*t))*t)
        whine = band(whine, 250, 3200)*(0.65+0.35*np.sin(TAU*9*t))
        y = y*np.where(crank, .35, 1)+low(whine*crank, 4200)*.8
        bank.save("motor/%s_partida" % m.name, y, -17)
        # Switching off: the last turns get slower and the body shakes.
        n = n_of(1.0)
        turns = shape(n, [(0, m.idle), (.35, m.idle*.75), (.7, m.idle*.35), (1, 60)])
        y = ride(m, turns, shape(n, [(0, .12), (1, .02)]), r)*shape(n, [(0, 1), (.6, .6), (.8, .12), (1, 0)])
        add(y, modes(r, n_of(.25), [70, 133, 240, 610], [.05, .04, .03, .015], [1, .7, .4, .2]), .74, 1.1)
        bank.save("motor/%s_desliga" % m.name, y, -20)
    # Parts shared by every size of vehicle; the game moves them in pitch.
    for i in range(3):
        r = rng("cambio %d" % i)
        n = n_of(.2)
        y = modes(r, n, [92*r.uniform(.9, 1.1), 210, 480, 1150, 2300], [.035, .03, .02, .01, .006], [1, .8, .5, .35, .2])
        add(y, modes(r, n_of(.1), [320, 900, 1900], [.015, .01, .006], [.7, .5, .3]), .045)
        bank.save("motor/marcha_%d" % i, y+low(noise(r, n), 2600)*decay(n, .02)*.3, peak=-5)
    for i in range(4):
        r = rng("escape %d" % i)
        n = n_of(.34)
        y = np.zeros(n)
        for k in range(1+i % 3):
            b = noise(r, n_of(.12))*decay(n_of(.12), .012, .0005)
            add(y, ring(b, [(150, 2, 1), (380, 2, .9), (900, 2, .6), (2200, 1.5, .4)], .1), .01+k*r.uniform(.05, .085), r.uniform(.6, 1))
        bank.save("motor/estouro_%d" % i, y, peak=-3)
    for i in range(2):
        r = rng("ar %d" % i)
        n = n_of(.75+.25*i)
        y = band(noise(r, n), 1300, 9500, 1)*shape(n, [(0, 0), (.02, 1), (.25, .55), (.8, .12), (1, 0)])
        y += modes(r, n, [160, 420], [.03, .02], [2, 1])
        bank.save("motor/freio_ar_%d" % i, y, peak=-4)
    r = rng("ar curto")
    n = n_of(.28)
    bank.save("motor/valvula_ar", band(noise(r, n), 1800, 10000, 1)*shape(n, [(0, 0), (.04, 1), (.3, .4), (1, 0)]), peak=-7)
    # Loose trim and body panels shaking with the engine.
    r = rng("vibracao")
    n = n_of(2)
    y = np.zeros(n)
    for k in range(50):
        add(y, modes(r, n_of(.06), r.uniform(280, 2300, 4), [.012]*4, r.uniform(.3, 1, 4)), k*2/50+r.normal(0, .004), r.uniform(.3, 1), True)
    bank.save("motor/vibracao", y, -24, loop=True)
    # Reversing: the straight-cut gear whine of small gearboxes.
    n = n_of(1.5)
    t = np.arange(n)/n
    y = sum(np.sin(TAU*round(f*1.5)*t+a*np.sin(TAU*12*t))*g for f, a, g in [(410, .5, 1), (820, .8, .5), (1230, 1, .28), (1640, 1, .12)])
    bank.save("motor/re", y+band(noise(rng("re"), n), 300, 1800, loop=True)*.25, -22, loop=True)
    n = n_of(1)
    t = np.arange(n)/SR
    beep = (np.sin(TAU*1250*t)+.35*np.sin(TAU*2500*t))*np.clip(np.minimum(t, .5-t)*400, 0, 1)
    bank.save("motor/bipe_re", beep, -20, loop=True)
    horns(bank)


def horns(bank):
    """Two reeds a third apart, buzzing through a small trumpet."""
    kinds = {"hatch": (415, 498), "sedan": (370, 466), "perua": (349, 440), "van": (311, 392), "moto": (520, 527),
             "onibus": (196, 247), "caminhao": (147, 185), "emergencia": (330, 415)}
    for name, pair in kinds.items():
        for long in [0, 1, 2]:
            r = rng("buzina %s %d" % (name, long))
            size = [.16, .5, 1.15][long]
            n = n_of(size+.07)
            t = np.arange(n)/SR
            x = np.zeros(n)
            for f in pair:
                bend = f*(1-.03*np.exp(-t/.02))*(1+.0015*np.sin(TAU*5.2*t+f))
                p = np.cumsum(bend)/SR
                x += np.tanh(3.2*np.sin(TAU*p)+1.1*np.sin(TAU*2*p+.7))+.25*np.sign(np.sin(TAU*p))
            env = np.clip(t/.008, 0, 1)*np.clip((size-t)/.03+1, 0, 1)
            horn = ring(x, [(pair[0]*2.1, 1.6, 1), (pair[0]*5, 2, .8), (2900, 2.4, .5)], .12)*env
            if long == 0:
                # The double tap of motorbikes between the lanes.
                horn = np.concatenate([horn, horn]) if name == "moto" else horn
            bank.save("buzina/%s_%s" % (name, ["curta", "media", "longa"][long]), horn, -15)
