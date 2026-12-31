"""Trim the original Sound Foley recordings to short mono game one-shots.

Usage: python tools/prepare_event_audio.py INPUT_DIR [--enemy]
Add --enemy to prepare just the three R70 cues.
INPUT_DIR contains a single original WAV in each named subdirectory.
Private source recordings and continuation files are not included.
"""
from pathlib import Path
import sys
import wave
import numpy as np
from scipy.signal import resample_poly

# Cue windows measured from each original take. Preserve the active onset
# and tail, remove long generator lead-in and silence. (seconds, peak cap).
WINDOWS={
    'landing':(.28,.61,.30),
    'shot':(.08,.47,.40),
    'reload':(.87,1.30,.30),
    'pickup':(.28,.72,.28),
    'objective':(0,.27,.28),
    'failure':(.23,.58,.30),
    'zombie':(.05,1.75,.34),
}
ENEMY_WINDOWS={
    'zombie_step':(.085,.56,.34),
    'zombie_alert':(.115,1.235,.37),
    'zombie_swing':(.035,.485,.41),
}
RATE=24000
def prepare(source,root,windows=WINDOWS):
    for name,(start,end,cap) in windows.items():
        paths=list((source/name).glob('*.wav'))
        assert len(paths)==1,name
        with wave.open(str(paths[0]),'rb') as f:
            assert f.getnchannels()==2 and f.getsampwidth()==2 and f.getframerate()==48000
            raw=np.frombuffer(f.readframes(f.getnframes()),dtype='<i2').reshape(-1,2).astype(np.float64).mean(axis=1)/32768
        pcm=resample_poly(raw[round(start*48000):round(end*48000)],1,2)
        pcm-=pcm.mean()
        fin=round(RATE*.004);fout=round(RATE*.035)
        pcm[:fin]*=(1-np.cos(np.linspace(0,np.pi,fin)))/2
        pcm[-fout:]*=(1+np.cos(np.linspace(0,np.pi,fout)))/2
        peak=np.max(np.abs(pcm))
        assert peak>.03,name
        pcm*=cap/peak
        quantized=np.rint(pcm*32767).astype('<i2')
        with wave.open(str(root/(name+'.wav')),'wb') as f:
            f.setnchannels(1);f.setsampwidth(2);f.setframerate(RATE);f.writeframes(quantized.tobytes())
        print(name,len(pcm)/RATE,round(float(np.max(np.abs(pcm))),3),round(float(np.sqrt(np.mean(pcm**2))),4))
if __name__=='__main__':
    prepare(Path(sys.argv[1]),Path(__file__).resolve().parents[1]/'hannes_audio/events', ENEMY_WINDOWS if '--enemy' in sys.argv else WINDOWS)
