"""Trim separately generated original non-musical environmental sounds.
Source recordings are private; run with the two original WAV paths.
PCM16 stereo, 24 kHz, circular crossfaded loop seam, bounded mastering.
No audio synthesis; all signal comes from the source recordings.
"""
from pathlib import Path
import sys, wave
import numpy as np
from scipy.signal import resample_poly, butter, sosfiltfilt
def load(path):
    with wave.open(str(path),'rb') as w:
        assert w.getsampwidth()==2 and w.getnchannels()==2 and w.getframerate()==48000
        return np.frombuffer(w.readframes(w.getnframes()),dtype='<i2').reshape(-1,2).astype(np.float64)/32768.
a,b=map(load,sys.argv[1:3])
out=Path(__file__).resolve().parents[1]/'hannes_audio'
out.mkdir(exist_ok=True)
# Use the second recording's clearer takes, except the quieter night bed
# from the first source (the second's night section contains digital silence).
clips={
 'wind':(b,.5,5.6),'woodland':(b,6.45,11.55),'water':(b,12.4,17.55),
 'rain':(b,18.4,23.55),'night':(a,40.5,49.5),'unease':(b,30.4,35.6)}
for name,(source,start,end) in clips.items():
    x=source[round(start*48000):round(end*48000)]
    x=resample_poly(x,1,2,axis=0)
    x=sosfiltfilt(butter(2,65,fs=24000,btype='highpass',output='sos'),x,axis=0)
    # Overlap the end with the beginning; the seam follows the start segment.
    n=int(.35*24000)
    w=(.5-.5*np.cos(np.linspace(0,np.pi,n)))[:,None]
    x=np.concatenate([x[n:-n],x[-n:]*(1-w)+x[:n]*w],axis=0)
    rms=float(np.sqrt(np.mean(x*x)));peak=float(np.max(np.abs(x)))
    assert rms>1e-5 and peak>1e-4,name
    if peak/rms>18:
        # Smooth peak compression before normalizing the very quiet night bed.
        ceiling=6*rms
        x=np.tanh(x/ceiling)*ceiling
        rms=float(np.sqrt(np.mean(x*x)));peak=float(np.max(np.abs(x)))
    x*=min(.04/rms,.60/peak)
    q=np.round(np.clip(x,-.999,.999)*32767).astype('<i2')
    with wave.open(str(out/(name+'.wav')),'wb') as f:
        f.setnchannels(2);f.setsampwidth(2);f.setframerate(24000);f.writeframes(q.tobytes())
    print(name,len(q)/24000,'s peak',round(float(np.max(abs(x))),3),'RMS',round(float(np.sqrt(np.mean(x*x))),4),'seam jump',round(float(np.max(abs(x[0]-x[-1]))),4))
