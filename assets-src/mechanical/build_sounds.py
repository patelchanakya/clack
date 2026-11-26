"""Build the app's Mechanical sound set from BigSoundBank desktop-keyboard recordings
(CC0, see recordings/CREDITS.md). Usage: python3 build_sounds.py <flacdir> <outdir>

Same rules as the typewriter set: raw cuts, no voicing, each sample starts within ~1 ms of
its transient, mono, 44.1 kHz, peak -1 dBFS. A desktop keystroke is a press and, ~80-150 ms
later, a release; samples keep both so a key sounds like a whole stroke."""
import sys, os, subprocess, json
import numpy as np
from scipy.signal import butter, sosfilt, find_peaks, resample_poly
from scipy.io import wavfile

SR = 48000
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
SOURCES = ["1734", "1733"]


def load(f):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"{src}/{f}.flac", "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


HP = butter(2, 90, "highpass", fs=SR, output="sos")
def hp(x): return sosfilt(HP, x)


def env_db(x, ms=1.0):
    n = max(1, int(SR * ms / 1000))
    return 20 * np.log10(np.sqrt(np.convolve(hp(x) ** 2, np.ones(n) / n, mode="same")) + 1e-9)


def cut(x, start, length, fade=0.05):
    s = max(0, int(start))
    e = env_db(x[s: s + int(0.04 * SR)])
    s += max(0, int(np.argmax(e > e.max() - 12)) - int(0.001 * SR))   # land on the transient
    seg = hp(x[s: s + int(length * SR)].copy())
    # stop before any later onset (a neighbouring keystroke): env jumps 12 dB within 3 ms
    es = env_db(seg)
    j0, d = int(0.03 * SR), int(0.003 * SR)
    jump = np.where(es[j0 + d:] - es[j0: len(es) - d] > 12)[0]
    if len(jump):
        seg = seg[: max(int(0.06 * SR), j0 + int(jump[0]) - int(0.004 * SR))]
    fi = int(0.0008 * SR); seg[:fi] *= np.linspace(0, 1, fi)
    fo = int(fade * SR); seg[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo)) ** 2
    return seg


def loud(x, ms=40):
    n = int(SR * ms / 1000); return np.sqrt(np.mean(x[:n] ** 2)) + 1e-9


def finish(x, gain_db, name):
    x = x / loud(x) * 0.12 * 10 ** (gain_db / 20)
    pk = np.max(np.abs(x))
    if pk > 0.89: x *= 0.89 / pk
    y = resample_poly(x, 147, 160)
    wavfile.write(f"{out}/{name}.wav", 44100, (np.clip(y, -1, 1) * 32767).astype(np.int16))


def strokes(f):
    """Isolated key presses: a loud onset with quiet before it and no other press for 180 ms."""
    x = load(f); e = env_db(x); floor = np.percentile(e, 20)
    pk, _ = find_peaks(e, height=floor + 26, distance=int(0.05 * SR), prominence=10)
    res = []
    for p in pk:
        before = [q for q in pk if q < p and p - q < 0.11 * SR and e[q] > e[p] - 10]
        after = [q for q in pk if p < q < p + 0.08 * SR and e[q] > e[p] + 3]
        quiet = e[max(0, p - int(0.02 * SR)): p - int(0.003 * SR)]
        if before or after or len(quiet) == 0 or quiet.max() > e[p] - 18:
            continue
        win = np.abs(hp(x[max(0, p - int(0.002 * SR)): p + int(0.24 * SR)]))
        if win[: int(0.045 * SR)].max() < 0.8 * win.max():   # release louder than the press
            continue
        seg = hp(x[p: p + int(0.04 * SR)])
        spec = np.abs(np.fft.rfft(seg * np.hanning(len(seg)), 8192)); fr = np.fft.rfftfreq(8192, 1 / SR)
        # room until the next strong onset (another key): the sample must end before it
        nxt = [q for q in pk if q > p + 0.025 * SR and e[q] > e[p] - 24]
        room = ((nxt[0] - p) / SR - 0.006) if nxt else 1.0
        if room < 0.075:
            continue
        res.append(dict(src=f, p=int(p), db=float(e[p]), room=float(room), cent=float((spec * fr).sum() / spec.sum())))
    return x, res


xs, pool = {}, []
for f in SOURCES:
    x, r = strokes(f)
    xs[f] = x
    pool += r
    print(f, "isolated strokes:", len(r))

manifest = {}
pool.sort(key=lambda c: c["cent"])
# brightest two thirds → letters, spread across brightness so variants differ
bright = pool[len(pool) // 3:]
letters = [bright[int(i)] for i in np.linspace(len(bright) * 0.1, len(bright) * 0.9, 10)]
# darkest third, loudest first → the big keys
dark = sorted(pool[: len(pool) // 3], key=lambda c: -c["db"])
used = {(c["src"], c["p"]) for c in letters}
dark = [c for c in dark if (c["src"], c["p"]) not in used]

for i, c in enumerate(letters):
    finish(cut(xs[c["src"]], c["p"] - 0.002 * SR, min(0.17, c["room"]), fade=0.03), 0, f"mk_key_{i}")
    manifest[f"mk_key_{i}"] = dict(src=c["src"], t=round(c["p"] / SR, 3), centroid=round(c["cent"]))

LP = butter(2, 5200, "lowpass", fs=SR, output="sos")
def big(c, semis, length, gain, name):
    # longer keys sit on stabilisers: a touch lower and duller than a letter
    seg = cut(xs[c["src"]], c["p"] - 0.002 * SR, min(length, c["room"]), fade=0.03)
    up = 2 ** (semis / 12)
    seg = resample_poly(seg, int(round(up * 100)), 100)
    finish(sosfilt(LP, seg), gain, name)
    manifest[name] = dict(src=c["src"], t=round(c["p"] / SR, 3), centroid=round(c["cent"]), semitones_down=semis)

for i in range(3):
    big(dark[i], 3, 0.19, -1.5, f"mk_space_{i}")
for i in range(3):
    big(dark[3 + i], 1, 0.18, -2.0, f"mk_shift_{i}")
for i in range(3):
    big(dark[6 + i], 1, 0.17, -2.5, f"mk_delete_{i}")
big(dark[9], 4, 0.19, -0.5, "mk_return_0")

json.dump(manifest, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "recordings", "sample-manifest.json"), "w"), indent=1)
print(json.dumps({k: (v["src"], v["t"]) for k, v in manifest.items()}))
