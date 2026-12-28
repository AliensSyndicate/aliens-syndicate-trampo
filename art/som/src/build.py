"""Rebuilds the whole bank, one process per family, then checks every file.
Run with Blender's Python, which already has numpy:
  /Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13 art/som/src/build.py [family ...]"""
import sys, os, time, json, wave
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from concurrent.futures import ProcessPoolExecutor
import numpy as np
FAMILIES = ["engines", "tires", "impacts", "voices", "nature", "city", "interface"]
BANK = os.environ.get("BANK", os.path.join(HERE, "../../../audio/banco"))


def family(name):
    import importlib
    import dsp
    bank = dsp.Bank(BANK)
    began = time.time()
    try:
        importlib.import_module(name).make(bank)
    except Exception:
        import traceback
        print("BROKEN", name, traceback.format_exc()[-900:])
    return name, bank.made, time.time()-began


def check(name):
    """Numbers that would betray a broken file."""
    with wave.open(os.path.join(BANK, name+".wav")) as f:
        ch, sr, n = f.getnchannels(), f.getframerate(), f.getnframes()
        x = np.frombuffer(f.readframes(n), "<i2").reshape(-1, ch)/32768
    raw = open(os.path.join(BANK, name+".wav"), "rb").read()
    loop = b"smpl" in raw[-90:]
    mono = x.mean(1)
    rms = 20*np.log10(np.sqrt((x**2).mean())+1e-9)
    peak = 20*np.log10(np.abs(x).max()+1e-9)
    spec = np.abs(np.fft.rfft(mono))**2
    f = np.fft.rfftfreq(n, 1/sr)
    faults = []
    if peak > -.3:
        faults.append("clips")
    if peak < -30:
        faults.append("silent")
    if abs(mono.mean()) > .01:
        faults.append("offset")
    step = np.abs(np.diff(x, axis=0)).max()
    if loop and np.abs(x[0]-x[-1]).max() > max(step*1.05, .004):
        faults.append("seam")
    if not loop and np.abs(x[-1]).max() > .003:
        faults.append("cut")
    return name, dict(s=round(n/sr, 2), rms=round(rms, 1), peak=round(peak, 1), tone=int((spec*f).sum()/spec.sum()), loop=loop, stereo=ch == 2, faults=faults)


if __name__ == "__main__":
    wanted = sys.argv[1:] or FAMILIES
    with ProcessPoolExecutor(7) as pool:
        made = []
        for name, files, took in pool.map(family, wanted):
            print("%-10s %3d files  %.1f s" % (name, len(files), took))
            made += files
        report = dict(pool.map(check, made, chunksize=16))
    bad = {k: v for k, v in report.items() if v["faults"]}
    size = sum(os.path.getsize(os.path.join(BANK, k+".wav")) for k in report)
    print("%d files, %.0f s, %.1f MB, %d with faults" % (len(report), sum(v["s"] for v in report.values()), size/1e6, len(bad)))
    for k, v in bad.items():
        print("FAULT", k, v)
    json.dump(report, open(os.environ.get("REPORT", "/dev/null"), "w"), indent=0)
    sys.exit(bool(bad))
