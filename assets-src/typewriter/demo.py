"""Render a typing demo from a sample set. Usage: python3 demo.py <set_dir> <out.wav>"""
import sys, glob, numpy as np
from scipy.io import wavfile
d = sys.argv[1]; rng = np.random.default_rng(11)
def load(pat): return [wavfile.read(f)[1].astype(np.float64) / 32768 for f in sorted(glob.glob(f"{d}/{pat}"))]
key, space, ret, shift, dele = load("tw_key_*.wav"), load("tw_space_*.wav"), load("tw_return_*.wav"), load("tw_shift_*.wav"), load("tw_delete_*.wav")
text = "Dear Clack, the quick brown fox jumps over the lazy dogg\b.\n"
sr = 44100; out = np.zeros(int(sr * 14)); t = 0.5; last = -1
for ch in text:
    if ch == " ": s = space[rng.integers(len(space))]; gap = 0.20
    elif ch == "\n": s = ret[0]; gap = 1.2
    elif ch == "\b": s = dele[rng.integers(len(dele))]; gap = 0.35
    else:
        if ch.isupper(): sh = shift[0]; i = int(t * sr); out[i:i+len(sh)] += sh[: len(out)-i] * 0.9; t += 0.16
        k = rng.integers(len(key))
        if k == last: k = (k + 1) % len(key)
        last = k; s = key[k] * rng.uniform(0.85, 1.0); gap = rng.uniform(0.11, 0.21)
    i = int(t * sr); out[i:i + len(s)] += s[: len(out) - i]; t += gap
out = out[: int((t + 0.6) * sr)]
out = out / max(1.0, np.max(np.abs(out)) / 0.95)
wavfile.write(sys.argv[2], sr, (out * 32767).astype(np.int16))
print(sys.argv[2], f"{len(out)/sr:.1f}s")
