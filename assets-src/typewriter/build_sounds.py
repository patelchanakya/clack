"""Build the app's typewriter sound set from BigSoundBank recordings (CC0-style,
Hermes Precisa 305, recorded by Joseph Sardin). Usage: python3 build_sounds.py <flacdir> <outdir>

Every sample starts within 2 ms of its transient so a key sounds the instant it lands."""
import sys, os, subprocess, json
import numpy as np
from scipy.signal import butter, sosfilt, find_peaks, resample_poly
from scipy.io import wavfile

SR = 48000
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
rng = np.random.default_rng(3)

def load(f):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"{src}/{f}.flac", "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()

HP = butter(2, 70, "highpass", fs=SR, output="sos")
def hp(x): return sosfilt(HP, x)

def env_db(x, ms=1.0):
    n = max(1, int(SR * ms / 1000))
    return 20 * np.log10(np.sqrt(np.convolve(hp(x) ** 2, np.ones(n) / n, mode="same")) + 1e-9)

def cut(x, start, length, fade=0.08, snap=True):
    s = max(0, int(start))
    if snap:  # start 1 ms before the first moment within 12 dB of the clip's loudest
        e = env_db(x[s: s + int(0.06 * SR)])
        s += max(0, int(np.argmax(e > e.max() - 12)) - int(0.001 * SR))
    seg = x[s: s + int(length * SR)].copy()
    seg = hp(seg)
    fi = int(0.0008 * SR); seg[:fi] *= np.linspace(0, 1, fi)            # click-free start
    fo = int(fade * SR); seg[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo)) ** 2
    return seg

def loud(x, ms=60):
    n = int(SR * ms / 1000); return np.sqrt(np.mean(x[:n] ** 2)) + 1e-9

def finish(x, gain_db, name):
    x = x / loud(x) * 0.12 * 10 ** (gain_db / 20)       # matched punch across variants
    pk = np.max(np.abs(x))
    if pk > 0.89: x *= 0.89 / pk                         # -1 dBFS ceiling
    y = resample_poly(x, 147, 160)                       # 48k -> 44.1k
    wavfile.write(f"{out}/{name}.wav", 44100, (np.clip(y, -1, 1) * 32767).astype(np.int16))
    return y

def strikes(f, min_peak, min_crest, iso=0.33):
    x = load(f); e = env_db(x); floor = np.percentile(e, 15)
    pk, _ = find_peaks(e, height=floor + 30, distance=int(0.12 * SR), prominence=12)
    res = []
    for k, p in enumerate(pk):
        # neighbours = other strikes of similar loudness (not this strike's own escapement tick)
        big = [q for q in pk if e[q] > e[p] - 15 and q != p]
        after = min([(q - p) / SR for q in big if q > p], default=9)
        before = min([(p - q) / SR for q in big if q < p], default=9)
        tail = 20 * np.log10(np.sqrt(np.mean(hp(x[p + int(.005*SR): p + int(.065*SR)]) ** 2)) + 1e-9)
        if e[p] > min_peak and e[p] - tail > min_crest and after > iso and before > 0.15:
            seg = hp(x[p: p + int(0.1 * SR)])
            spec = np.abs(np.fft.rfft(seg * np.hanning(len(seg)), 8192)); fr = np.fft.rfftfreq(8192, 1 / SR)
            res.append((p, float(e[p]), float((spec * fr).sum() / spec.sum())))
    return x, res

manifest = {}

# ---- letters: sharp isolated strikes, spread across brightness
KEY_SOURCES = os.environ.get("KEY_SOURCES", "2835,2836").split(",")
pool = []
for f in KEY_SOURCES:
    x, s = strikes(f, -14 if f != "1065" else -30, 22 if f != "1065" else 14)
    pool += [(x, p, pkdb, cent, f) for p, pkdb, cent in s]
pool.sort(key=lambda c: c[3])
pick = [pool[int(i)] for i in np.linspace(len(pool) * 0.15, len(pool) * 0.85, 10)]
for i, (x, p, pkdb, cent, f) in enumerate(pick):
    finish(cut(x, p - 0.002 * SR, 0.30), 0, f"tw_key_{i}")
    manifest[f"tw_key_{i}"] = dict(src=f, t=round(p / SR, 3), centroid=round(cent))

# ---- shift: heavier strikes from session #4
x4, s4 = strikes("2837", -16, 10, iso=0.5)
s4.sort(key=lambda c: c[2])                     # darkest first
LP = butter(2, 3800, "lowpass", fs=SR, output="sos")
for i, (p, pkdb, cent) in enumerate(s4[:3]):
    # the shift basket is heavier than a typebar: ~2 semitones lower, softer top end
    seg = resample_poly(cut(x4, p - 0.002 * SR, 0.33), 9, 8)
    finish(sosfilt(LP, seg), -1.0, f"tw_shift_{i}")
    manifest[f"tw_shift_{i}"] = dict(src="2837", t=round(p / SR, 3), centroid=round(cent))

# ---- space-bar style presses: onsets with no typebar crack
def presses(f):
    x = load(f); e = env_db(x, 2); floor = np.percentile(e, 15)
    on = np.where((e[1:] > floor + 22) & (e[:-1] <= floor + 22))[0]
    res = []; last = -SR
    for o in on:
        if o - last < 0.2 * SR: continue
        w = e[o: o + int(0.25 * SR)]
        if len(w) and w.max() < floor + 44 and e[max(0, o - int(.08*SR)): o].max() < floor + 26:
            res.append((o, float(w.max()))); last = o
    return x, res
sp = []
xs = load("2843"); es = env_db(xs, 2); o = int(np.argmax(es > np.percentile(es, 15) + 22))
sp.append((xs, o, "2843"))
for f in ["2839", "2836", "2835"]:
    x, r = presses(f)
    print("presses in", f, len(r))
    sp += [(x, o, f) for o, _ in r]
for i, (x, o, f) in enumerate(sp[:3]):
    finish(cut(x, o - 0.001 * SR, 0.28), -3, f"tw_space_{i}")
    manifest[f"tw_space_{i}"] = dict(src=f, t=round(o / SR, 3))
for i, (x, o, f) in enumerate(sp[3:6]):
    finish(cut(x, o - 0.001 * SR, 0.22), -4, f"tw_delete_{i}")
    manifest[f"tw_delete_{i}"] = dict(src=f, t=round(o / SR, 3))

# ---- return: the carriage only (lever click, ratchet zip, slam into the stop).
# Real typewriters don't ring on return; the bell is the end-of-line warning.
total = int(0.62 * SR); ret = np.zeros(total)
x2, s2 = strikes("2835", -14, 22)
clicks = []
for p, _, _ in s2[:40]:                      # escapement tick ~110-170 ms after each strike
    w = x2[p + int(0.10 * SR): p + int(0.20 * SR)]; ew = env_db(w)
    c = int(np.argmax(ew)); clicks.append(cut(w, c - 0.0015 * SR, 0.03, fade=0.015, snap=False))
lever = cut(x4, s4[1][0] - 0.002 * SR, 0.08, fade=0.05)          # lever engages
lever = lever / np.max(np.abs(lever)) * 0.55
ret[: len(lever)] += lever
pos = int(0.035 * SR)
for k in range(15):                          # ratchet: speeds up, then slows into the stop
    c = clicks[k % len(clicks)]; c = c / (np.max(np.abs(c)) + 1e-9) * (0.30 + 0.1 * rng.random())
    ret[pos: pos + len(c)] += c[: max(0, total - pos)]
    pos += int((0.019 + 0.011 * abs(k - 5) / 5) * SR)
stop = cut(x4, s4[0][0] - 0.002 * SR, 0.30); stop = stop / np.max(np.abs(stop)) * 0.9
ret[pos: pos + len(stop)] += stop[: max(0, total - pos)]
fo = int(0.08 * SR); ret[-fo:] *= np.linspace(1, 0, fo)
finish(ret, -1, "tw_return_0")
manifest["tw_return_0"] = dict(src="2837 lever + 2835 escapement clicks + 2837 strike")

# ---- bell: end-of-line warning, rung by the keyboard near the margin
bell = load("2845"); eb = env_db(bell); bo = int(np.argmax(eb > np.max(eb) - 12))
b = cut(bell, bo - 0.002 * SR, 1.1, fade=0.6, snap=False)
finish(b, -7, "tw_bell_0")
manifest["tw_bell_0"] = dict(src="2845")

json.dump(manifest, open(f"{out}/manifest.json", "w"), indent=1)
print(json.dumps({k: v.get("src") for k, v in manifest.items()}))
