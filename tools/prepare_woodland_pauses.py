"""Edit the original R35 woodland foley into a 24-second intermittent loop.
Usage: python tools/prepare_woodland_pauses.py ORIGINAL_R35_WOODLAND.wav OUTPUT.wav
The original is available in the separately preserved R35 package.
No external sources or synthesis; preserve the original recorded bird sounds.
"""
import argparse
import math
import struct
import wave
from pathlib import Path

RATE=24000
SEGMENTS=((0.0,1.8,1.0,4.8),(1.8,3.2,.88,6.1),(3.2,4.75,.94,8.35))
FADE=0.075

def edit(source:Path, destination:Path) -> None:
    if source.resolve()==destination.resolve(): raise ValueError('Provide a separate source file from R35')
    with wave.open(str(source),'rb') as f:
        assert (f.getnchannels(),f.getsampwidth(),f.getframerate(),f.getnframes())==(2,2,RATE,114000)
        pcm=f.readframes(f.getnframes())
    frames=list(struct.iter_unpack('<hh',pcm))
    result=bytearray()
    fade_frames=round(FADE*RATE)
    for start,end,level,pause in SEGMENTS:
        segment=frames[round(start*RATE):round(end*RATE)]
        for i,(l,r) in enumerate(segment):
            # Raised-cosine edges are zero at both endpoints: no clicks.
            edge=min(1.,i/fade_frames,(len(segment)-1-i)/fade_frames)
            gain=level*(.5-.5*math.cos(math.pi*edge))
            result.extend(struct.pack('<hh',round(l*gain),round(r*gain)))
        result.extend(bytes(round(pause*RATE)*4))
    assert len(result)==24*RATE*4
    with wave.open(str(destination),'wb') as f:
        f.setparams((2,2,RATE,0,'NONE','not compressed'))
        f.writeframes(result)

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source',type=Path);parser.add_argument('destination',type=Path)
    args=parser.parse_args();edit(args.source,args.destination)
