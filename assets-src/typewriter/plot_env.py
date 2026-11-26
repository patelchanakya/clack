"""Plot envelopes of recordings. Usage: python3 -I plot_env.py <flacdir> <out.png>"""
import sys, subprocess, numpy as np
import matplotlib; matplotlib.use("Agg"); import matplotlib.pyplot as plt
SR=48000
def load(p):
    raw=subprocess.run(["ffmpeg","-v","error","-i",p,"-ac","1","-ar",str(SR),"-f","f32le","-"],capture_output=True).stdout
    return np.frombuffer(raw,dtype=np.float32)
d=sys.argv[1]
panels=[("2842.flac",0,1.0),("2843.flac",0,1.0),("2835.flac",10,14),("1065.flac",0,6),("2845.flac",0,2.4),("2837.flac",0,13)]
fig,ax=plt.subplots(len(panels),1,figsize=(16,14))
for a,(f,t0,t1) in zip(ax,panels):
    x=load(f"{d}/{f}")[int(t0*SR):int(t1*SR)]
    n=96; e=np.sqrt(np.convolve(x**2,np.ones(n)/n,mode="same"))
    t=np.arange(len(x))/SR+t0
    a.plot(t,20*np.log10(e+1e-6),lw=0.5); a.set_ylim(-80,0); a.set_title(f); a.grid(alpha=.3)
plt.tight_layout(); plt.savefig(sys.argv[2],dpi=70)
