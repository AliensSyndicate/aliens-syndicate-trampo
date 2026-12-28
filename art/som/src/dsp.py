"""Shared tools for the original sound bank of TRAMPO. Needs only numpy.

Everything is synthesised: no recording, sample pack or third-party audio.
Loops are built in the frequency domain, so their end meets their beginning."""
import zlib, wave, os
import numpy as np

SR = 32000
TAU = 2*np.pi


def rng(name):
    """Same name, same sound: a rebuild never changes approved files."""
    return np.random.default_rng(zlib.crc32(name.encode()))


def n_of(seconds, sr=SR):
    return int(round(seconds*sr))


def t_of(seconds, sr=SR):
    return np.arange(n_of(seconds, sr))/sr


def db(value):
    return 10**(value/20)


def noise(r, n):
    return r.standard_normal(n)


# --- filters: circular on loops, padded on one-shots ------------------------

def spectrum(x, gain, sr=SR, loop=False):
    """Multiply by gain(f). One-shots get silence to keep tails from wrapping."""
    n = len(x)
    size = n if loop else n+n_of(0.25, sr)
    f = np.fft.rfftfreq(size, 1/sr)
    f[0] = 1e-3
    return np.fft.irfft(np.fft.rfft(x, size)*gain(f), size)[:n]


def low(x, cut, order=2, sr=SR, loop=False):
    return spectrum(x, lambda f: 1/np.sqrt(1+(f/cut)**(2*order)), sr, loop)


def high(x, cut, order=2, sr=SR, loop=False):
    return spectrum(x, lambda f: 1/np.sqrt(1+(cut/f)**(2*order)), sr, loop)


def band(x, a, b, order=2, sr=SR, loop=False):
    return spectrum(x, lambda f: 1/np.sqrt((1+(a/f)**(2*order))*(1+(f/b)**(2*order))), sr, loop)


def tilt(x, slope, sr=SR, loop=False):
    """Slope in dB per octave around 1 kHz."""
    return spectrum(x, lambda f: (np.maximum(f, 20)/1000)**(slope/6.02), sr, loop)


def ring(x, peaks, dry=0.0, sr=SR, loop=False):
    """Bank of resonances: (Hz, Q, gain)."""
    def gain(f):
        h = np.full(len(f), dry, complex)
        for hz, q, g in peaks:
            h = h+g/(1+1j*q*(f/hz-hz/f))
        return h
    return spectrum(x, gain, sr, loop)


def wander(r, n, hz, sr=SR, loop=False):
    """Slow random curve with unit deviation; periodic when it is for a loop."""
    size = n if loop else n+n_of(1, sr)
    f = np.fft.rfftfreq(size, 1/sr)
    spec = (r.standard_normal(len(f))+1j*r.standard_normal(len(f)))*np.exp(-(f/hz)**2)
    spec[0] = 0
    y = np.fft.irfft(spec, size)[:n]
    return y/(y.std()+1e-12)


def wrap_phase(freq, sr=SR):
    """Phase of a frequency curve, stretched to end on a whole cycle."""
    phase = np.cumsum(freq)/sr
    return TAU*phase*(max(1, round(phase[-1]))/phase[-1])


# --- envelopes and assembly -------------------------------------------------

def decay(n, seconds, attack=0.001, sr=SR):
    t = np.arange(n)/sr
    return np.minimum(1, t/max(attack, 1/sr))*np.exp(-t/seconds)


def shape(n, points):
    """Curve through (position 0..1, value)."""
    p = np.array(points, float)
    return np.interp(np.linspace(0, 1, n), p[:, 0], p[:, 1])


def fade(x, start=0.002, end=0.02, sr=SR):
    x = x.copy()
    a, b = max(1, n_of(start, sr)), max(1, n_of(end, sr))
    x[:a] *= np.linspace(0, 1, a)
    x[-b:] *= np.linspace(1, 0, b)**1.5
    return x


def add(out, x, at, gain=1.0, loop=False, sr=SR):
    i = int(at*sr)
    if loop:
        k = (i+np.arange(len(x))) % len(out)
        np.add.at(out, k, x*gain)
        return
    if i >= len(out) or i < 0:
        return
    m = min(len(x), len(out)-i)
    out[i:i+m] += x[:m]*gain


def mix(*layers):
    """Sum of sounds of any length."""
    out = np.zeros(max(len(x) for x in layers))
    for x in layers:
        out[:len(x)] += x
    return out


def modes(r, n, freqs, times, gains, sr=SR):
    t = np.arange(n)/sr
    out = np.zeros(n)
    for f, d, g in zip(freqs, times, gains):
        if f < sr*0.47:
            out += g*np.exp(-t/d)*np.sin(TAU*f*t+r.uniform(0, TAU))
    return out


def resample(x, rate):
    """Read x at a (varying) rate, for pitch changes and passing vehicles."""
    pos = np.cumsum(np.broadcast_to(rate, (len(x),))) if np.ndim(rate) else np.arange(0, len(x)-1, rate)
    pos = pos[pos < len(x)-1]
    return np.interp(pos, np.arange(len(x)), x)


def grains(r, n, rate, make, loop=False, sr=SR, curve=None):
    """Scatter small sounds in time. curve weighs where they fall."""
    out = np.zeros(n)
    count = r.poisson(rate*n/sr)
    if count > 1200:
        # Dense showers draw from a fixed set: the ear cannot tell, the build can.
        kept = [make(r) for _ in range(400)]
        make = lambda q: kept[q.integers(400)]*q.uniform(.7, 1.3)
    for _ in range(count):
        at = r.uniform(0, n/sr)
        if curve is not None and r.random() > np.interp(at*sr/n, np.linspace(0, 1, len(curve)), curve):
            continue
        add(out, make(r), at, 1, loop, sr)
    return out


def stereo(left, right):
    return np.stack([left, right], 1)


def room(r, x, seconds=0.5, wet=0.2, tone=3500, loop=False):
    """Short diffuse tail, enough to place a distant sound outdoors."""
    n = n_of(seconds)
    ir = low(noise(r, n)*np.exp(-np.arange(n)/SR/(seconds/5)), tone)
    ir /= np.sqrt((ir**2).sum())
    size = len(x) if loop else len(x)+n
    y = np.fft.irfft(np.fft.rfft(x, size)*np.fft.rfft(ir, size), size)[:len(x)]
    return x*(1-wet)+y*wet


# --- output -----------------------------------------------------------------

def level(x, rms=None, peak=-1.5):
    """RMS target in dBFS, softened by a limiter instead of clipping."""
    x = x-x.mean(0)
    top = np.abs(x).max()+1e-12
    if rms is not None:
        loud = np.sqrt((x**2).mean())+1e-12
        x = x*db(rms)/loud
        top = np.abs(x).max()
        ceiling = db(peak)
        if top > ceiling:
            knee = ceiling*0.6
            over = np.abs(x) > knee
            x[over] = np.sign(x[over])*(knee+(ceiling-knee)*np.tanh((np.abs(x[over])-knee)/(ceiling-knee)))
        return x
    return x*db(peak)/top


class Bank:
    """Writes the files and remembers what was made, for the report."""
    def __init__(self, folder):
        self.folder = folder
        self.made = []

    def save(self, name, x, rms=None, peak=-1.5, loop=False, sr=SR):
        x = level(np.asarray(x, float), rms, peak)
        if not loop:
            # Nothing audible is left past this point.
            loud = np.flatnonzero((np.abs(x) if x.ndim == 1 else np.abs(x).max(1)) > db(-58)*np.abs(x).max())
            x = x[:min(len(x), loud[-1]+n_of(.03, sr))]
            x = fade(x.T, 0.0005, 0.02, sr).T if x.ndim == 1 else np.stack([fade(x[:, 0], 0.0005, 0.02, sr), fade(x[:, 1], 0.0005, 0.02, sr)], 1)
        path = os.path.join(self.folder, name+".wav")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        data = (np.clip(x, -1, 1)*32767).round().astype("<i2").tobytes()
        frames = len(x)
        with wave.open(path, "wb") as f:
            f.setnchannels(1 if x.ndim == 1 else 2)
            f.setsampwidth(2)
            f.setframerate(int(sr))
            f.writeframes(data)
        # Loop points live in the file itself, so the importer needs no setup.
        if loop:
            smpl = np.array([0, 0, int(1e9/sr), 60, 0, 0, 0, 1, 0, 0, 0, 0, frames-1, 0, 0], "<u4").tobytes()
            with open(path, "r+b") as f:
                f.seek(0, 2)
                f.write(b"smpl"+len(smpl).to_bytes(4, "little")+smpl)
                size = f.tell()-8
                f.seek(4)
                f.write(size.to_bytes(4, "little"))
        self.made.append(name)
