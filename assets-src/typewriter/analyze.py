"""Find individual strokes in typewriter recordings. Usage: python3 -I analyze.py <dir>"""
import sys, glob, os, subprocess, json
import numpy as np
from scipy.signal import butter, sosfilt

SR = 48000
def load(p):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()

def env(x, ms=2):
    hp = sosfilt(butter(2, 150, "highpass", fs=SR, output="sos"), x)
    n = int(SR * ms / 1000)
    e = np.sqrt(np.convolve(hp ** 2, np.ones(n) / n, mode="same"))
    return e, hp

def events(x):
    e, hp = env(x)
    floor = np.percentile(e, 20) + 1e-6
    thr = floor * 8
    out = []
    i, N = 0, len(e)
    while i < N:
        if e[i] > thr:
            s = i
            pk = s + np.argmax(e[s:s + int(0.03 * SR)])
            peak = e[pk]
            j = pk
            while j < N and e[j] > max(peak * 0.03, thr * 0.7): j += 1   # until -30 dB or near floor
            seg = hp[s:j]
            spec = np.abs(np.fft.rfft(seg * np.hanning(len(seg)), n=8192))
            f = np.fft.rfftfreq(8192, 1 / SR)
            cent = float((spec * f).sum() / (spec.sum() + 1e-9))
            lowfrac = float(spec[f < 400].sum() / (spec.sum() + 1e-9))
            out.append(dict(t=s / SR, dur=(j - s) / SR, peak_db=float(20 * np.log10(peak + 1e-9)), cent=cent, low=lowfrac))
            i = j + int(0.04 * SR)
        else:
            i += 1
    for k, ev in enumerate(out):
        ev["gap_before"] = ev["t"] - (out[k - 1]["t"] + out[k - 1]["dur"]) if k else 9
        ev["gap_after"] = (out[k + 1]["t"] - (ev["t"] + ev["dur"])) if k + 1 < len(out) else 9
    return out

res = {}
for p in sorted(glob.glob(os.path.join(sys.argv[1], "*.flac"))):
    ev = events(load(p))
    res[os.path.basename(p)] = ev
    durs = [e["dur"] for e in ev]
    print(f"{os.path.basename(p)}: {len(ev)} events, dur median {np.median(durs)*1000:.0f} ms, long(>300ms): {sum(d>0.3 for d in durs)}")
json.dump(res, open(os.path.join(sys.argv[1], "events.json"), "w"), indent=1)
