"""Extract 12 short mono one-shots from four original Sound Foley takes.
Usage: python tools/prepare_footsteps.py GRASS.wav GRAVEL.wav WOOD.wav HARD.wav
The original generated recordings and private continuation files are not distributed.
No external audio, synthesis or music is used. Cue windows follow measured transients.
"""
from pathlib import Path
import sys,wave
import numpy as np
from scipy.signal import resample_poly

root=Path(__file__).resolve().parents[1]/'hannes_audio/footsteps'
starts={'grass':(.39,2.31,4.03),'gravel':(.47,2.31,4.08),'wood':(.40,2.25,4.06),'hard':(.09,2.28,4.12)}
rate=24000
length=.32

def prepare(surface,path):
    with wave.open(str(path),'rb') as f:
        assert f.getsampwidth()==2 and f.getnchannels()==2 and f.getframerate()==48000
        pcm=np.frombuffer(f.readframes(f.getnframes()),dtype='<i2').reshape(-1,2).astype(np.float64).mean(axis=1)/32768
    for i,start in enumerate(starts[surface],1):
        samples=resample_poly(pcm[round(start*48000):round((start+length)*48000)],1,2)
        samples-=samples.mean()
        fade_in=round(rate*.006);fade_out=round(rate*.065)
        samples[:fade_in]*=(1-np.cos(np.linspace(0,np.pi,fade_in)))/2
        samples[-fade_out:]*=(1+np.cos(np.linspace(0,np.pi,fade_out)))/2
        block=rate//20
        rms=max(np.sqrt(np.mean(samples[j:j+block]**2)) for j in range(0,len(samples),block))
        peak=np.max(np.abs(samples))
        assert peak>0.005 and rms>0.0005,(surface,i,peak,rms)
        samples*=min(.04/rms,.42/peak)
        out=np.rint(samples*32767).astype('<i2')
        out[0]=0;out[-1]=0
        with wave.open(str(root/f'{surface}_{i}.wav'),'wb') as f:
            f.setparams((1,2,rate,0,'NONE','not compressed'));f.writeframes(out.tobytes())
        print(surface,i,len(samples)/rate,round(np.max(np.abs(samples)),4),round(np.sqrt(np.mean(samples**2)),4))

if __name__=='__main__':
    assert len(sys.argv)==5
    root.mkdir(exist_ok=True)
    for surface,path in zip(starts,sys.argv[1:]): prepare(surface,Path(path))
