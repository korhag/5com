"""Rebuild the original thunder, rifle, strike and near-miss layers with Python."""
from array import array
from math import exp, pi, sin, sqrt, tanh
from pathlib import Path
from random import Random
import sys
import wave

RATE = 32000
OUT = Path(__file__).resolve().parent


def render(name, seconds, voice, seed):
    samples = [0.0] * int(seconds * RATE)
    voice(samples, Random(seed))
    gain = 1.55 / max(map(abs, samples))
    data = array('h', (round(30000 * tanh(s * gain)) for s in samples))
    if sys.byteorder == 'big':
        data.byteswap()
    with wave.open(str(OUT / (name + '.wav')), 'wb') as file:
        file.setparams((1, 2, RATE, 0, 'NONE', 'NONE'))
        file.writeframes(data.tobytes())


def rumble(samples, rng, start, low, high, attack, decay, level):
    # Two one-pole filters carve a band of noise. Their difference removes DC.
    slow, fast = (1 - exp(-2 * pi * f / RATE) for f in (low, high))
    floor = top = 0
    for i in range(int(RATE * start), len(samples)):
        t = i / RATE - start
        if t > 8 * decay:
            break
        n = rng.uniform(-1, 1)
        top += fast * (n - top)
        floor += slow * (n - floor)
        gate = max(0, min(t / attack, 1, (len(samples)-i-1) / (RATE*.14)))
        samples[i] += level * gate * exp(-t / decay) * (top - floor) / sqrt(fast)


def thunder(samples, rng):
    # The nearer pressure front gives way to several more distant rolls.
    rumble(samples, rng, 0, 29, 116, .17, 2.1, .62)
    for delay in (0, .15, .48, .83, 1.27, 1.9, 2.7, 3.35):
        start = delay + rng.uniform(.02, .18)
        gain = rng.uniform(.56, 1.1) * exp(-delay / 2.65)
        rumble(samples, rng, start, 31, rng.uniform(90, 195), .062, .59, gain)
        rumble(samples, rng, start, 114, 490, .039, .43, gain*.32)
    rumble(samples, rng, .31, 175, 1150, .022, .35, .21)


def impact(samples, rng, body=False):
    for i in range(len(samples)):
        t = i / RATE
        # Short downward pitch bend under the recorded rifle or equipment hit.
        phase = 2*pi*((69 if body else 81)*t + 3.8*(1-exp(-66*t)))
        samples[i] = sin(phase)*exp(-(31 if body else 22)*t)*min(1, i/28)
    rumble(samples, rng, 0, 64, 320, .001, .069, 1.15)
    rumble(samples, rng, .006, 570, 6200, .001, .014, .95)
    if body:
        rumble(samples, rng, .037, 220, 1600, .008, .06, .63)
    else:
        for start, gain in ((.073, .68), (.115, .43), (.202, .24)):
            rumble(samples, rng, start, 92, 1050, .006, .118, gain)


def whizz(samples, rng):
    rumble(samples, rng, 0, 880, 6300, .024, .06, 1)
    rumble(samples, rng, .016, 230, 880, .017, .094, 1.4)
    for i in range(len(samples)):
        t = i / RATE
        samples[i] += .28*sin(2*pi*(1440*t - 1570*t*t))*min(1, t/.04)*exp(-21*t)


if __name__ == '__main__':
    render('roll_a', 5.9, thunder, 643)
    render('roll_b', 6.4, thunder, 941)
    render('report', .92, impact, 715)
    render('strike', .39, lambda frames, rng: impact(frames, rng, True), 876)
    render('whizz', .37, whizz, 180)
