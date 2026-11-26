"""Build the app's Arcade sound set from CC0 Freesound recordings (see recordings/CREDITS.md).
Usage: python3 build_sounds.py <recordingsdir> <outdir>

Same rules as the other themes: raw cuts, no voicing, each sample starts within ~1 ms of its
transient, mono, 44.1 kHz, peak about -1 dBFS.

- key (10): the plunger striking its microswitch in 737421 (a real arcade button, close-miked).
  Press only: the keyboard plays on touch-down, and the release click ~150 ms later would land
  on the next keystroke when typing fast.
- shift, delete (3 each): further presses from 737421, 1-2 semitones lower (bigger buttons).
- space (3): the two strokes of a large microswitch button (131306) and one low 737421 press.
- return (1): a coin dropping into a slot (637369): the "insert coin" that starts a game.
"""
import sys, os, subprocess, json
import numpy as np
from scipy.signal import butter, sosfilt, find_peaks, resample_poly
from scipy.io import wavfile

SR = 48000
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
BUTTONS = "737421-sadiquecat-arcade-button-presses.mp3"
BIG = "131306-bicko-bigmack-microswitch.mp3"
COIN = "637369-kyles-coin-in-jukebox-slot.mp3"


def load(f):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(src, f), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


HP = butter(2, 120, "highpass", fs=SR, output="sos")
def hp(x): return sosfilt(HP, x)


def env_db(x, ms=1.0):
    n = max(1, int(SR * ms / 1000))
    return 20 * np.log10(np.sqrt(np.convolve(hp(x) ** 2, np.ones(n) / n, mode="same")) + 1e-9)


def cut(x, start, length, fade=0.02):
    s = max(0, int(start))
    e = env_db(x[s: s + int(0.03 * SR)])
    s += max(0, int(np.argmax(e > e.max() - 12)) - int(0.001 * SR))   # land on the transient
    seg = hp(x[s: s + int(length * SR)].copy())
    fi = int(0.0008 * SR); seg[:fi] *= np.linspace(0, 1, fi)
    fo = min(len(seg) // 2, int(fade * SR)); seg[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo)) ** 2
    return seg


def finish(x, gain_db, name, semis=0):
    if semis:
        x = resample_poly(x, int(round(2 ** (semis / 12) * 100)), 100)
    x = x / (np.sqrt(np.mean(x[: int(0.03 * SR)] ** 2)) + 1e-9) * 0.12 * 10 ** (gain_db / 20)
    pk = np.max(np.abs(x))
    if pk > 0.89: x *= 0.89 / pk
    y = resample_poly(x, 147, 160)
    wavfile.write(f"{out}/{name}.wav", 44100, (np.clip(y, -1, 1) * 32767).astype(np.int16))


def presses(x):
    """Strong onsets (the plunger hitting the switch) with nothing loud in the 40 ms before;
    each with the room until the next onset (its own release)."""
    e = env_db(x)
    floor = np.percentile(e, 20)
    pk, _ = find_peaks(e, height=floor + 25, distance=int(0.03 * SR), prominence=12)
    res = []
    for i, p in enumerate(pk):
        if e[p] < floor + 68:
            continue
        if any(q < p and p - q < 0.04 * SR and e[q] > e[p] - 25 for q in pk):
            continue
        nxt = [q for q in pk if q > p + 0.012 * SR]
        room = (nxt[0] - p) / SR - 0.004 if nxt else 0.2
        seg = hp(x[p: p + int(0.03 * SR)])
        spec = np.abs(np.fft.rfft(seg * np.hanning(len(seg)), 4096)); fr = np.fft.rfftfreq(4096, 1 / SR)
        res.append(dict(p=int(p), db=float(e[p] - floor), room=float(room), cent=float((spec * fr).sum() / spec.sum())))
    return res


manifest = {}
xb = load(BUTTONS)
pool = presses(xb)
print("arcade presses:", len(pool))
pool.sort(key=lambda c: c["cent"])
n = len(pool)
# letters: ten spread across brightness from the brighter two thirds
bright = pool[n // 3:]
letters = [bright[int(i)] for i in np.linspace(0, len(bright) - 1, 10)]
rest = [c for c in pool if c not in letters]
for i, c in enumerate(letters):
    L = min(0.11, max(0.05, c["room"]))
    finish(cut(xb, c["p"] - 0.002 * SR, L), 0, f"ar_key_{i}")
    manifest[f"ar_key_{i}"] = dict(src=BUTTONS, t=round(c["p"] / SR, 3), centroid=round(c["cent"]))

LP = butter(2, 6000, "lowpass", fs=SR, output="sos")
def from_pool(c, semis, gain, name):
    L = min(0.12, max(0.05, c["room"]))
    finish(sosfilt(LP, cut(xb, c["p"] - 0.002 * SR, L)), gain, name, semis)
    manifest[name] = dict(src=BUTTONS, t=round(c["p"] / SR, 3), semitones_down=semis)

rest.sort(key=lambda c: -c["db"])
for i in range(3):
    from_pool(rest[i], 1, -1.0, f"ar_shift_{i}")
for i in range(3):
    from_pool(rest[3 + i], 2, -1.0, f"ar_delete_{i}")

xg = load(BIG)
eg = env_db(xg); fg = np.percentile(eg, 20)
bp, _ = find_peaks(eg, height=fg + 40, distance=int(0.1 * SR), prominence=12)
for i, p in enumerate(bp[:2]):
    finish(cut(xg, p - 0.002 * SR, 0.16, fade=0.04), 0.5, f"ar_space_{i}")
    manifest[f"ar_space_{i}"] = dict(src=BIG, t=round(p / SR, 3))
from_pool(rest[6], 4, 0.5, "ar_space_2")

xc = load(COIN)
ec = env_db(xc)
p0 = int(np.argmax(ec > ec.max() - 20))
finish(cut(xc, p0 - 0.002 * SR, 0.42, fade=0.12), -1.0, "ar_return_0")
manifest["ar_return_0"] = dict(src=COIN, t=round(p0 / SR, 3))

json.dump(manifest, open(os.path.join(src, "sample-manifest.json"), "w"), indent=1)
print(json.dumps({k: v["t"] for k, v in manifest.items()}))
