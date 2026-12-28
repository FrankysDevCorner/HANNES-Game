"""Reproducibly downmix the included original water loop to PCM16 mono."""
from pathlib import Path
import wave, array, sys
root=Path(__file__).resolve().parents[1]/'hannes_audio'
with wave.open(str(root/'water.wav'),'rb') as f:
    assert f.getnchannels()==2 and f.getsampwidth()==2
    rate=f.getframerate()
    samples=array.array('h',f.readframes(f.getnframes()))
if sys.byteorder!='little': samples.byteswap()
mono=array.array('h',(round((samples[i]+samples[i+1])/2) for i in range(0,len(samples),2)))
if sys.byteorder!='little': mono.byteswap()
with wave.open(str(root/'water_spatial.wav'),'wb') as f:
    f.setparams((1,2,rate,0,'NONE','not compressed'))
    f.writeframes(mono.tobytes())
