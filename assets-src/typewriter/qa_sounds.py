"""Envelope sheet + onset/peak stats for built samples. Usage: python3 qa_sounds.py <dir> <out.png>"""
import sys, glob, os, numpy as np
from scipy.io import wavfile
import matplotlib; matplotlib.use("Agg"); import matplotlib.pyplot as plt
fs = sorted(glob.glob(os.path.join(sys.argv[1], "*.wav")))
fig, ax = plt.subplots(5, 4, figsize=(18, 13)); ax = ax.ravel()
for a, f in zip(ax, fs):
    sr, x = wavfile.read(f); x = x.astype(np.float32) / 32768
    n = 44; e = 20 * np.log10(np.sqrt(np.convolve(x ** 2, np.ones(n) / n, mode="same")) + 1e-6)
    t = np.arange(len(x)) / sr * 1000
    a.plot(t, e, lw=.5); a.set_ylim(-80, 0); a.set_title(os.path.basename(f), fontsize=9); a.grid(alpha=.3)
    onset_ms = np.argmax(e > e.max() - 12) / sr * 1000
    print(f"{os.path.basename(f):18s} len={len(x)/sr*1000:5.0f}ms peak={20*np.log10(np.abs(x).max()):5.1f}dBFS loud-onset={onset_ms:4.1f}ms")
plt.tight_layout(); plt.savefig(sys.argv[2], dpi=60)
