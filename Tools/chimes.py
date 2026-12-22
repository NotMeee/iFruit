"""Original short melodies for in-app notifications, no external audio samples."""
import numpy as np
from pathlib import Path
import wave

out = Path(__file__).resolve().parents[1] / 'Media'
rate = 24000
# MIDI phrase, beat length, decay, harmonic content, delay level
phrases = [
    ([81,88,85,93], .23, .38, .29, .09),
    ([74,81,86,85,81], .19, .31, .11, .24),
    ([79,None,79,84], .105, .071, 0, .02),
    ([72,72,76,79,84,79], .128, .105, .52, .09),
    ([67,69,71,74,76,78,79,83,86], .075, .27, .32, .26),
    ([70,82,70,82,None,75,87], .09, .038, .74, .09),
    ([76,83,86], .27, .23, .17, .55),
    ([67,71,None,74,76,78,None,74,83], .12, .10, .22, .13),
    ([93,86,81,88,None,90], .128, .15, .048, .22),
    ([64,71,75,78,70], .27, .49, .19, .25),
]
for idx,(notes,beat,decay,harmonic,echo) in enumerate(phrases,1):
    data = np.zeros(int(rate*(beat*len(notes) + min(1.2,decay*4))))
    for i,note in enumerate(notes):
        if note is None: continue
        pos = int(i*beat*rate)
        t = np.arange(len(data)-pos)/rate
        phase = (2*np.pi*440*2**((note-69)/12))*t
        envelope = (1-np.exp(-t*490))*np.exp(-t/decay)
        sound = np.sin(phase)+harmonic*(np.sin(phase*2.003)+.37*np.sin(phase*3.01))
        data[pos:] += sound*envelope
    delay = int(.238*rate)
    data[delay:] += echo*data[:-delay].copy()
    data[-rate//8:] *= np.linspace(1,0,rate//8)
    result = (data*(24000/np.max(np.abs(data)))).astype('<i2')
    with wave.open(str(out/f'bell{idx}.wav'),'wb') as f:
        f.setparams((1,2,rate,len(data),'NONE','uncompressed'))
        f.writeframes(result.tobytes())
