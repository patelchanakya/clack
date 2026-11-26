"""Find sustained tonal ringing in key samples. Usage: python3 ring.py <dir>"""
import sys, glob, numpy as np
from scipy.io import wavfile
from scipy.signal import find_peaks
for f in sorted(glob.glob(sys.argv[1] + "/tw_key_*.wav"))[:10]:
    sr, x = wavfile.read(f); x = x.astype(np.float32) / 32768
    head = x[: int(.012 * sr)]; tail = x[int(.03 * sr): int(.10 * sr)]; late = x[int(.10 * sr): int(.25 * sr)]
    def spec(s):
        S = np.abs(np.fft.rfft(s * np.hanning(len(s)), 16384)); fr = np.fft.rfftfreq(16384, 1 / sr); return S, fr
    S, fr = spec(tail)
    db = 20 * np.log10(S + 1e-9); base = np.convolve(db, np.ones(200) / 200, mode="same")
    pk, pr = find_peaks(db - base, height=10, distance=40)
    top = sorted(zip(pr["peak_heights"], fr[pk]), reverse=True)[:4]
    e = lambda s: 20 * np.log10(np.sqrt(np.mean(s ** 2)) + 1e-9)
    cent = lambda s: (spec(s)[0] * spec(s)[1]).sum() / spec(s)[0].sum()
    tick = x[int(.09*sr):int(.16*sr)]; pre = x[int(.06*sr):int(.09*sr)]
    print(f.split("/")[-1], f"strike {e(head):.0f}dB  body {e(tail):.0f}dB  tick-jump {e(tick)-e(pre):+.1f}dB  centroid {cent(x[:int(.1*sr)]):.0f}Hz  ringing tones:", [f"{int(f)}Hz +{h:.0f}" for h, f in top])
