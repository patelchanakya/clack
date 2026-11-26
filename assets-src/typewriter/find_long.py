"""Find sustained events (carriage returns, ratchets). Usage: python3 find_long.py <flacdir>"""
import sys, subprocess, numpy as np
from scipy.signal import butter, sosfilt
SR=48000
def load(p):
    raw=subprocess.run(["ffmpeg","-v","error","-i",p,"-ac","1","-ar",str(SR),"-f","f32le","-"],capture_output=True).stdout
    return np.frombuffer(raw,dtype=np.float32)
for f in ["2835","2836","2837","2839","1065"]:
    x=load(f"{sys.argv[1]}/{f}.flac")
    hp=sosfilt(butter(2,120,"highpass",fs=SR,output="sos"),x)
    n=int(0.02*SR); e=20*np.log10(np.sqrt(np.convolve(hp**2,np.ones(n)/n,mode="same"))+1e-9)
    floor=np.percentile(e,15)
    above=e>floor+22
    runs=[]; i=0
    while i<len(above):
        if above[i]:
            j=i
            while j<len(above) and (above[j] or (j+int(0.06*SR)<len(above) and above[j:j+int(0.06*SR)].any())): j+=int(0.005*SR)
            if (j-i)/SR>0.45: runs.append((i/SR,(j-i)/SR,float(e[i:j].max())))
            i=j
        i+=int(0.005*SR)
    print(f, [(round(a,2),round(b,2),round(c,1)) for a,b,c in runs][:12])
