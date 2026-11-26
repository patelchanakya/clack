"""Slice typewriter strikes from recordings and score them.
Usage: python3 slice.py <flacdir> <outdir>
Each sample starts 2 ms before the typebar strike (so a key sounds the instant it's
pressed), keeps the decay and escapement, and fades out by 320 ms."""
import sys, os, subprocess, json
import numpy as np
from scipy.signal import butter, sosfilt, find_peaks
from scipy.io import wavfile

SR_IN, SR_OUT = 48000, 44100
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)

def load(p):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-ac", "1", "-ar", str(SR_IN), "-f", "f32le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()

def envelope(x, ms=1.0):
    hp = sosfilt(butter(2, 120, "highpass", fs=SR_IN, output="sos"), x)
    n = max(1, int(SR_IN * ms / 1000))
    return np.sqrt(np.convolve(hp ** 2, np.ones(n) / n, mode="same")), hp

cands = []
for f in ["1065", "2835", "2836", "2837", "2839", "2842", "2843"]:
    x = load(f"{src}/{f}.flac")
    e, hp = envelope(x)
    edb = 20 * np.log10(e + 1e-9)
    floor = np.percentile(edb, 15)
    peaks, props = find_peaks(edb, height=floor + 30, distance=int(0.12 * SR_IN), prominence=12)
    for k, p in enumerate(peaks):
        nxt = peaks[k + 1] if k + 1 < len(peaks) else len(x)
        prv = peaks[k - 1] if k else -10**9
        win = x[p - int(0.002 * SR_IN): p + int(0.32 * SR_IN)]
        if len(win) < int(0.2 * SR_IN): continue
        iso_after = (nxt - p) / SR_IN
        iso_before = (p - prv) / SR_IN
        seg = hp[p: p + int(0.12 * SR_IN)]
        spec = np.abs(np.fft.rfft(seg * np.hanning(len(seg)), n=16384)); fr = np.fft.rfftfreq(16384, 1 / SR_IN)
        cent = float((spec * fr).sum() / spec.sum())
        low = float(spec[fr < 350].sum() / spec.sum())
        pk = float(edb[p])
        # crest: how sharp the strike is relative to the 60 ms after it
        tail = float(20 * np.log10(np.sqrt(np.mean(hp[p + int(0.005*SR_IN): p + int(0.065*SR_IN)] ** 2)) + 1e-9))
        cands.append(dict(src=f, t=p / SR_IN, peak=pk, floor=float(floor), snr=pk - floor, crest=pk - tail,
                          cent=cent, low=low, iso_after=iso_after, iso_before=iso_before))
json.dump(cands, open(f"{out}/candidates.json", "w"), indent=1)
import collections
by = collections.defaultdict(list)
for c in cands: by[c["src"]].append(c)
for s, cs in by.items():
    a = np.array([[c["peak"], c["snr"], c["crest"], c["cent"], c["low"], c["iso_after"]] for c in cs])
    print(f"{s}: n={len(cs)} peak={np.median(a[:,0]):.1f} snr={np.median(a[:,1]):.0f} crest={np.median(a[:,2]):.1f} cent={np.median(a[:,3]):.0f}Hz low={np.median(a[:,4]):.2f} isolated(>0.33s)={int((a[:,5]>0.33).sum())}")
