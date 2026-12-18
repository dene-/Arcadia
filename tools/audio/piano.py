"""Seeded acoustic piano model. No samples or soundfonts."""
from functools import lru_cache

import numpy as np
from scipy import signal

RATE = 32000


@lru_cache(maxsize=180)
def strings(midi, layer):
    """Render a hammer strike with velocity-dependent felt stiffness and string beating."""
    random = np.random.default_rng(midi*16 + layer)
    hz = 440*2**((midi-69)/12 + .00000065*(midi-60)**3/12)
    hard = layer/4
    t = np.arange(6*RATE)/RATE
    key = np.zeros_like(t)
    stiffness = .00008+.00012*2**((midi-60)/10)
    # A stiff string has progressively sharp high partials. The hammer contacts the
    # string near one eighth of its length, leaving a notch in the spectrum.
    for h in range(1, min(32, int(11000/hz))):
        freq = hz*h*np.sqrt(1+stiffness*h*h)
        amp = np.sin(np.pi*h/8.3)*random.uniform(.88, 1.12)
        amp *= np.exp(-freq/(1300+3600*hard))/(h**(1.99-.35*hard))
        if h == 1:
            amp *= 1.24
        if midi < 48 and h == 1:
            amp *= .62
        decay = (.26+hz/940+.073*h+.00021*freq)*random.uniform(.85, 1.15)
        n = min(len(t), round(RATE*6/decay))
        s = t[:n]
        # The coupled strings lose energy quickly at first, then sustain.
        envelope = .59*np.exp(-decay*s)+.41*np.exp(-(decay+3+.32*h)*s)
        phase = random.uniform(-1.35, 1.35)
        unison = np.sin(2*np.pi*freq*s+phase)
        if midi >= 38:
            unison += .56*np.sin(2*np.pi*(freq+.17*h)*s+phase+.09)
        if midi >= 49:
            unison += .38*np.sin(2*np.pi*(freq-.23*h)*s+phase-.08)
        key[:n] += amp*envelope*unison
        # The hammer first excites upper partials, which vanish well before the fundamental.
        if h > 2:
            key[:n] += amp*unison*(1.9+hard*3)*np.exp(-(11+.6*h)*s)
    key *= (1-np.exp(-(260+210*hard)*t))*np.clip(6-t, 0, .45)/.45
    key /= abs(key).max()
    # Wood and felt contact precedes the pitched component, with a much shorter decay.
    hammer = random.normal(size=len(t))
    board = signal.lfilter([.15], [1, -.88], hammer)
    key += board*np.exp(-92*t)*(.34+.31*hard)
    key += .17*np.sin(2*np.pi*random.uniform(95, 155)*t)*np.exp(-54*t)
    key[:60] *= np.linspace(0, 1, 60)
    return key.astype(np.float32)


def strike(out, when, midi, weight, duration, loop):
    note = strings(midi, min(4, round(weight*4)))
    end = int(duration*RATE)
    length = min(len(note), end+int(.55*RATE))
    mono = note[:length]*weight**1.38
    if end < length:
        mono[end:] *= np.exp(np.arange(length-end)*(-15/RATE))
    pan = np.clip((midi-60)*.013, -.48, .48)
    stereo = mono[:, None]*np.sqrt([1-pan, 1+pan])
    start = int(when*RATE)
    if loop:
        start %= len(out)
    n = min(length, len(out)-start)
    out[start:start+n] += stereo[:n]
    if loop and n < length:
        out[:length-n] += stereo[n:]


def room(out, random, loop, wet=.34):
    """Soundboard colour, early wall reflections and diffuse stereo decay."""
    for ch in range(2):
        dry = out[:, ch].copy()
        ir = random.normal(size=RATE*3)*np.exp(-np.arange(RATE*3)/(RATE*.54))
        ir[:980] = 0
        ir = signal.lfilter([.58], [1, -.42], ir)
        ir *= wet/np.linalg.norm(ir)
        for delay, gain in [(.012, .13), (.023, -.09), (.046, .075)]:
            ir[round(RATE*(delay+random.uniform(0, .004)))] += gain
        tail = signal.oaconvolve(dry, ir)
        out[:, ch] += tail[:len(out)]
        if loop:
            out[:len(tail)-len(out), ch] += tail[len(out):]
    out[:] = np.tanh(out*min(1.4/abs(out).max(), .16/out.std()))
    out[:160] *= np.linspace(0, 1, 160)[:, None]
    out[-160:] *= np.linspace(1, 0, 160)[:, None]
