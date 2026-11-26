"""Envelope plots of given windows. Usage: python3 plot_win.py <flacdir> <out.png> f:t0:t1 ..."""
import sys, subprocess, numpy as np
import matplotlib; matplotlib.use("Agg"); import matplotlib.pyplot as plt
SR=48000
def load(p):
    raw=subprocess.run(["ffmpeg","-v","error","-i",p,"-ac","1","-ar",str(SR),"-f","f32le","-"],capture_output=True).stdout
    return np.frombuffer(raw,dtype=np.float32)
specs=[a.split(":") for a in sys.argv[3:]]
fig,ax=plt.subplots(len(specs),1,figsize=(16,2.6*len(specs)))
for a,(f,t0,t1) in zip(np.atleast_1d(ax),specs):
    t0,t1=float(t0),float(t1); x=load(f"{sys.argv[1]}/{f}.flac")[int(t0*SR):int(t1*SR)]
    n=48; e=np.sqrt(np.convolve(x**2,np.ones(n)/n,mode="same")); t=np.arange(len(x))/SR+t0
    a.plot(t,20*np.log10(e+1e-6),lw=0.4); a.set_ylim(-80,0); a.set_title(f"{f} {t0}-{t1}"); a.grid(alpha=.3)
plt.tight_layout(); plt.savefig(sys.argv[2],dpi=65)
