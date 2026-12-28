"""Menus and match events: short, dry, tuned to one key so they agree."""
from dsp import *

NOTE = {"D": 293.66, "E": 329.63, "F#": 369.99, "A": 440.0, "B": 493.88, "D5": 587.33, "E5": 659.26, "F#5": 739.99, "A5": 880.0, "B5": 987.77, "D6": 1174.66}


def key(r, f, seconds=.22, hard=.5):
    """Struck wooden bar, somewhere between marimba and agogô."""
    n = n_of(seconds)
    y = modes(r, n, [f, f*2.01, f*3.93, f*9.2], [seconds*.3, seconds*.18, seconds*.1, seconds*.03], [1, .22, .42*hard+.1, .18*hard])
    return y+high(noise(r, n), 3000)*decay(n, .0012)*.25*hard


def line(r, notes, seconds):
    y = np.zeros(n_of(seconds))
    for at, name, g in notes:
        add(y, key(r, NOTE[name], .5), at, g)
    return y


def make(bank):
    def put(name, y, peak):
        # Two channels with a hair of difference: open, still centred.
        d = n_of(.0006)
        bank.save(name, stereo(y, np.concatenate([np.zeros(d), y[:-d]])), peak=peak)
    r = rng("ui")
    put("interface/toque", key(r, NOTE["A5"], .12, .9), -9)
    put("interface/confirma", line(r, [(0, "D5", .8), (.07, "A5", 1)], .45), -8)
    put("interface/volta", line(r, [(0, "A5", .7), (.07, "D5", .9)], .4), -9)
    put("interface/alterna", key(r, NOTE["E5"], .14, .7), -9)
    put("interface/pausa", line(r, [(0, "A5", .8), (.09, "E5", .8), (.18, "A", 1)], .6), -8)
    put("interface/retoma", line(r, [(0, "A", .8), (.08, "E5", .8), (.16, "A5", 1)], .6), -8)
    n = n_of(.3)
    buzz = np.tanh(3*np.sin(TAU*155*np.arange(n)/SR))*shape(n, [(0, 0), (.03, 1), (.4, .8), (.45, 0), (.55, 1), (.9, .8), (1, 0)])
    put("interface/negado", low(buzz, 1500), -11)
    put("interface/avanco", key(r, NOTE["D6"], .07, .5), -14)
    # The match.
    put("evento/nitro_pronto", line(r, [(0, "D5", .6), (.06, "F#5", .7), (.12, "A5", .8), (.18, "D6", 1)], .7), -7)
    put("evento/oferta", line(r, [(0, "A5", .9), (.11, "A5", .7), (.3, "D6", 1)], .85), -6)
    put("evento/aceita", line(r, [(0, "D5", .8), (.09, "F#5", .9), (.18, "A5", 1)], .7), -6)
    put("evento/embarque", line(r, [(0, "E5", .8), (.12, "B5", 1)], .6), -7)
    put("evento/entrega", line(r, [(0, "D5", .8), (.08, "F#5", .8), (.16, "A5", .9), (.28, "D6", 1), (.28, "A5", .6)], 1), -5)
    y = np.zeros(n_of(.9))
    for k in range(9):
        add(y, modes(r, n_of(.2), [3300*r.uniform(.94, 1.06), 5150, 7400], [.05, .03, .02], [1, .7, .4]), .02+k*.045, r.uniform(.5, 1))
    add(y, line(r, [(0, "A5", 1), (.1, "D6", 1)], .6), .05, .7)
    put("evento/dinheiro", y, -6)
    put("evento/bonus", line(r, [(0, "A5", .7), (.06, "B5", .8), (.12, "D6", 1), (.24, "B5", .7), (.3, "D6", 1)], .9), -6)
    put("evento/tempo", line(r, [(0, "D6", 1), (.13, "D6", .5)], .4), -8)
    put("evento/falha", line(r, [(0, "A", 1), (.16, "F#", .9), (.34, "D", 1)], 1), -7)
    put("evento/inicio", line(r, [(0, "D5", .7), (.14, "D5", .7), (.28, "A5", 1), (.42, "D6", 1)], 1.1), -6)
    put("evento/fim", line(r, [(0, "D6", 1), (.14, "A5", .9), (.28, "F#5", .9), (.42, "D5", 1), (.42, "A", .8)], 1.3), -6)
