"""Build the Cash Register sound set (prefix cr_) from CC0 BigSoundBank recordings (see
recordings/CREDITS.md). Usage: python3 build_sounds.py <flacdir> <outdir>

No CC0 recording of an antique register exists on BigSoundBank, so these are stand-ins
built from real mechanisms: a register key is a short ratchet pawl run ("trk") with a
little weight under it; space is a longer, heavier ratchet sweep (the crank); delete is a
solenoid snap (the clear key's clunk); shift is a single latch click; return is a counter
bell struck over a drawer sliding open. Mono, 44.1 kHz, each sample starts on its
transient, peak at or under -1 dBFS."""
import sys, os, subprocess, json
import numpy as np
from scipy.signal import butter, sosfilt, resample_poly
from scipy.io import wavfile

SR = 48000
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)


def load(n):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"{src}/{n}.flac", "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


HP = butter(2, 70, "highpass", fs=SR, output="sos")
def hp(x): return sosfilt(HP, x)


def env_db(x, ms=2.0):
    n = max(1, int(SR * ms / 1000))
    return 20 * np.log10(np.sqrt(np.convolve(hp(x) ** 2, np.ones(n) / n, mode="same")) + 1e-9)


def strokes(x, rise=25, gap=0.2):
    """Start of each burst: an onset after at least `gap` s of quiet."""
    e = env_db(x)
    floor = np.percentile(e, 20)
    on = np.where((e[1:] > floor + rise) & (e[:-1] <= floor + rise))[0]
    out, last = [], -10 * SR
    for o in on:
        if o - last > gap * SR:
            out.append(int(o))
        last = o
    return out


def cut(x, start, length, fade=0.02):
    s = max(0, start - int(0.001 * SR))
    seg = hp(x[s: s + int(length * SR)].copy())
    fi = int(0.0008 * SR); seg[:fi] *= np.linspace(0, 1, fi)
    fo = int(fade * SR); seg[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo)) ** 2
    return seg


def pitch(x, semis):
    r = 2 ** (-semis / 12)    # positive semis = down
    return resample_poly(x, int(round(r * 1000)), 1000)


def lp(x, f):
    return sosfilt(butter(2, f, "lowpass", fs=SR, output="sos"), x)


def mix(*parts):
    n = max(len(p) for p in parts)
    y = np.zeros(n)
    for p in parts:
        y[: len(p)] += p
    return y


def finish(x, peak_db, name, manifest, info, rms=None):
    # start on the first transient: no silent lead-in may delay the click
    a = np.abs(x)
    s = max(0, int(np.argmax(a > 0.2 * a.max())) - int(0.001 * SR))
    x = x[s:].copy()
    fi = int(0.0008 * SR); x[:fi] *= np.linspace(0, 1, fi)
    if rms:   # level a set of variants by loudness, peak capped
        x = x / (np.sqrt(np.mean(x[: int(0.04 * SR)] ** 2)) + 1e-9) * rms
        cap = 10 ** (peak_db / 20)
        if np.max(np.abs(x)) > cap: x *= cap / np.max(np.abs(x))
    else:
        x = x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)
    y = resample_poly(x, 147, 160)
    wavfile.write(f"{out}/{name}.wav", 44100, (np.clip(y, -1, 1) * 32767).astype(np.int16))
    manifest[name] = info


manifest = {}
small, large = load("0794"), load("0795")
tens, flip = load("1824"), load("3607")
bell, drawer = load("2531"), load("1499")

# keys: the first ~70 ms of a small-ratchet stroke (three or four pawl clicks), plus an
# octave-down, low-passed copy of its first click for the key bottoming on its stop
ks = strokes(small)
pick = [ks[int(i)] for i in np.linspace(1, len(ks) - 2, 10)]
for i, p in enumerate(pick):
    pawl = cut(small, p, 0.12, fade=0.04)[: int(0.11 * SR)]
    body = lp(pitch(cut(small, p, 0.03, fade=0.015), 12), 900) * 0.8
    finish(mix(pawl, body), -1.5, f"cr_key_{i}", manifest, dict(src="0794", t=round(p / SR, 3)), rms=0.07)

# space: a long sweep of the large ratchet, a little darker (the crank turning)
ls = strokes(large)
for i, p in enumerate([ls[3], ls[9], ls[15]]):
    sweep = lp(cut(large, p, 0.24, fade=0.06), 6000)
    finish(sweep, -1.0, f"cr_space_{i}", manifest, dict(src="0795", t=round(p / SR, 3)))

# delete: a solenoid snap, pitched down two semitones (the clear key's heavy clunk)
fs = strokes(flip, gap=0.3)
for i, p in enumerate(fs[:3]):
    finish(lp(pitch(cut(flip, p, 0.12, fade=0.04), 2), 5000), -1.5, f"cr_delete_{i}", manifest,
           dict(src="3607", t=round(p / SR, 3), semitones_down=2))

# shift: one latch click from the strap ratchet
ts = strokes(tens, gap=0.15)
for i, p in enumerate(ts[2:5]):
    finish(cut(tens, p, 0.06, fade=0.02), -3.0, f"cr_shift_{i}", manifest, dict(src="1824", t=round(p / SR, 3)))

# return: the drawer release — a large-ratchet click, the counter bell, the drawer sliding out
bs = strokes(bell, gap=0.5)[0]
ds = strokes(drawer, rise=18)[0]
ding = cut(bell, bs, 1.1, fade=0.5)
slide = lp(cut(drawer, ds, 0.45, fade=0.1), 4000) * 0.45
clunk = cut(large, ls[5], 0.06, fade=0.02) * 0.6
ret = mix(clunk, np.concatenate([np.zeros(int(0.012 * SR)), ding]), np.concatenate([np.zeros(int(0.03 * SR)), slide]))
finish(ret, -1.0, "cr_return_0", manifest, dict(src="2531+1499+0795", bell_t=round(bs / SR, 3), drawer_t=round(ds / SR, 3)))

json.dump(manifest, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "recordings", "sample-manifest.json"), "w"), indent=1)
print(json.dumps(manifest))
