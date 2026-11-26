"""Voice the raw typewriter samples for a phone speaker. Usage:
python3 voice.py <in_dir_of_raw_wavs> <out_dir> <profile>   (profile: warm)
Raw samples come from build_sounds.py; this only shapes tone and length."""
import sys, os, glob, numpy as np
from scipy.io import wavfile
from scipy.signal import sosfilt, lfilter

def biquad(kind, f0, sr, gain_db=0.0, q=0.707):
    A = 10 ** (gain_db / 40); w = 2 * np.pi * f0 / sr; a = np.sin(w) / (2 * q); c = np.cos(w)
    if kind == "peak":
        b = [1 + a * A, -2 * c, 1 - a * A]; aa = [1 + a / A, -2 * c, 1 - a / A]
    elif kind == "highshelf":
        s = 2 * np.sqrt(A) * a
        b = [A * ((A + 1) + (A - 1) * c + s), -2 * A * ((A - 1) + (A + 1) * c), A * ((A + 1) + (A - 1) * c - s)]
        aa = [(A + 1) - (A - 1) * c + s, 2 * ((A - 1) - (A + 1) * c), (A + 1) - (A - 1) * c - s]
    elif kind == "lowpass":
        b = [(1 - c) / 2, 1 - c, (1 - c) / 2]; aa = [1 + a, -2 * c, 1 - a]
    elif kind == "highpass":
        b = [(1 + c) / 2, -(1 + c), (1 + c) / 2]; aa = [1 + a, -2 * c, 1 - a]
    return np.array(b) / aa[0], np.array(aa) / aa[0]

def eq(x, sr, chain):
    for k, f, g, q in chain:
        b, a = biquad(k, f, sr, g, q); x = lfilter(b, a, x)
    return x

PROFILES = {
    # letters & shift: lose the escapement tick, soften the needle, bring up the clack body
    "key":   dict(length=0.15, fade_from=0.065, chain=[("highpass", 180, 0, .7), ("peak", 900, 5, .8), ("peak", 2200, 2, 1.0),
                                                        ("highshelf", 5000, -7, .7), ("lowpass", 11000, 0, .7)], drive=3.2),
    "space": dict(length=0.20, fade_from=0.12, chain=[("highpass", 150, 0, .7), ("peak", 700, 4, .8), ("highshelf", 4500, -5, .7)], drive=2.0),
    "ret":   dict(length=None, fade_from=None, chain=[("highpass", 150, 0, .7), ("peak", 900, 3, .8), ("highshelf", 6000, -4, .7)], drive=1.5),
}

def voice(x, sr, p):
    if p["length"]:
        n = int(p["length"] * sr); x = x[:n].copy()
        f0 = int(p["fade_from"] * sr); m = len(x) - f0
        if m > 0: x[f0:] *= np.cos(np.linspace(0, np.pi / 2, m)) ** 2
    x = eq(x, sr, p["chain"])
    x = x / (np.max(np.abs(x)) + 1e-9)
    d = p["drive"]; x = np.tanh(d * x) / np.tanh(d)          # round the needle peak, keep the body
    fi = int(0.0008 * sr); x[:fi] *= np.linspace(0, 1, fi)
    return x

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
levels = {"key": 0.80, "shift": 0.85, "space": 0.62, "delete": 0.55, "return": 0.75}
for f in sorted(glob.glob(src + "/tw_*.wav")):
    name = os.path.basename(f); kind = name.split("_")[1]
    sr, x = wavfile.read(f); x = x.astype(np.float64) / 32768
    p = PROFILES["key" if kind in ("key", "shift") else "ret" if kind == "return" else "space"]
    y = voice(x, sr, p) * levels[kind]
    wavfile.write(f"{out}/{name}", sr, (np.clip(y, -1, 1) * 32767).astype(np.int16))
print("voiced", len(glob.glob(out + "/*.wav")))
