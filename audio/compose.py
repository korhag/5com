"""Rebuild the two original, seamless stereo loops using Python 3 and no plugins."""
from math import sin, pi, exp, tau, sqrt
from pathlib import Path
from random import Random
from array import array
import wave

rate = 22050
rng = Random(4211)

def stereo(seconds):
    return [array("f", [0]) * (seconds * rate) for _ in range(2)]

def render(name, signal, level):
    peak = max(max(map(abs, ch)) for ch in signal)
    frames = array("h", (int(x * level * 32767 / peak) for samples in zip(*signal) for x in samples))
    with wave.open(str(Path(__file__).with_name(name + ".wav")), "wb") as stream:
        stream.setparams((2, 2, rate, 0, "NONE", "uncompressed"))
        stream.writeframes(frames)
    print(name, len(frames)//(2*rate), "seconds", flush=True)

def voice(bus, start, seconds, hz, volume, pan, mode):
    length = len(bus[0])
    offset = round(start * rate)
    phase = rng.random() * tau
    step = tau * hz / rate
    gain_l, gain_r = sqrt(1-pan)*volume, sqrt(pan)*volume
    for i in range(int(rate*seconds)):
        t = i/rate
        x = t/seconds
        a = phase+step*i
        if mode == "felt":
            a += .04*sin(4.5*t)
            # Hammer noise, a soft fundamental and mistuned string overtones.
            value = (sin(a)+.48*sin(a*1.002)+.49*exp(-1.3*t)*sin(a*2.004)
                +.18*exp(-1.9*t)*sin(a*3.019)+.06*exp(-27*t)*rng.uniform(-1,1))
            value *= (1-exp(-110*t))*exp(-.82*t)*(1-x*x)
        elif mode == "bell":
            value = (sin(a)+.38*sin(2.55*a)+.28*sin(4.071*a))*exp(-7*t)*(1-exp(-130*t))*(1-x)
        else:
            a += .12*sin(29*t)+.09*sin(2.2*t)
            value = (sin(a)+.32*sin(2*a)+.18*sin(3*a)+.09*sin(4.02*a))*sin(pi*x)**1.5
            value *= .86+.1*sin(3.4*t)+.04*sin(7.1*t)
        idx=(offset+i)%length
        bus[0][idx]+=gain_l*value
        bus[1][idx]+=gain_r*value

def ambience():
    bus = stereo(48)
    # Wind sweeping between the buildings and surf under the pier.
    for side, channel in enumerate(bus):
        low, mid, fine = 0.,0.,0.
        for i in range(len(channel)):
            t=i/rate
            v=rng.uniform(-1.,1.)
            low += .013*(v-low)
            mid += .085*(v-mid)
            fine += .58*(v-fine)
            gust = 1+.37*sin(1.19*t+side*.57)+.3*sin(t*.52)
            channel[i] = (low*1.14*gust+.195*mid+.06*fine+.008*v)*min(1,t*3,(48-t)*3)
    for _ in range(480):
        voice(bus,rng.random()*48,.27,rng.uniform(490,1790),rng.uniform(.002,.018),rng.random(),"bell")
    # Steel dock cables, a distant ferry and a slow mechanical hum.
    for mark, freq in [(4.5,68),(25,51),(29.1,51)]:
        voice(bus,mark,3.9,freq,.098,.69,"horn")
        voice(bus,mark,3.6,freq*1.502,.049,.68,"horn")
    for mark in [2.8,13.6,14.1,32.3,41]:
        voice(bus,mark,1.9,rng.choice((258,391,517)),.089,.3,"bell")
    for mark in range(0,48,8):
        voice(bus,mark,12,39.1,.045,.4,"drone")
    render("quayside",bus,.74)

def score():
    bus = stereo(80)
    def hz(pitch):
        return 440*2**((pitch-69)/12)
    # Slow bowed pedal under a fragmentary felt-piano melody in D minor.
    for bar, chord in enumerate([(38,45,53),(34,41,50),(36,43,52),(33,40,48),
                                 (38,45,52),(31,38,46),(34,41,48),(33,40,49)]):
        for j,pitch in enumerate(chord):
            voice(bus,bar*10-2+j*.53,14-j,hz(pitch),[.22,.111,.061][j], [.47,.28,.74][j],"bow")
            voice(bus,bar*10-.7+j*.53,12-j,hz(pitch)*1.003,.055,.68,"bow")
    motif = [(1,62),(3.6,65),(5,69),(7.6,67),(10.2,65),(13.9,60),(17.2,62),
             (23.5,55),(24.9,60),(27.2,64),(32,61),(35.9,57),
             (41.3,62),(43.7,65),(45.2,69),(48.8,72),(51.4,70),(53.1,69),
             (57,65),(61.1,60),(63,65),(67.5,62),(72.3,61),(76.2,57)]
    for t,n in motif:
        voice(bus,t,7,hz(n),rng.uniform(.11,.21),.48,"felt")
        if n>64: voice(bus,t+.06,6,hz(n-12),.054,.56,"felt")
    for channel in bus:
        for delay,amount in [(0.087,.27),(.155,.21),(.32,.19),(.52,.14),(.91,.127)]:
            tap = int(delay*rate)
            for i in range(len(channel)):
                channel[i]+=channel[i-tap]*amount
    render("last_light",bus,.69)

if __name__ == "__main__":
    ambience()
    score()
