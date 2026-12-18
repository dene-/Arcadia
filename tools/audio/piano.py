"""Offline piano renderer. No sample files or soundfonts."""
from functools import lru_cache

import numpy as np
from scipy import signal

RATE = 32000
TAIL = 8


def hammer_spectrum(freq, midi, weight):
    """Integrate a felt hammer against the moving modes at the strike point."""
    # Six internal steps per output sample during contact. A mode contributes
    # to the displacement under the hammer in proportion to its shape there.
    dt = 1/(6*RATE)
    shape = np.sin(np.pi*np.arange(1, len(freq)+1)/8.1)
    shape *= np.exp(-.5*(freq/11000)**2)
    omega = 2*np.pi*freq
    mass = .009 * 2**((48-midi)/40)
    string_mass = .012 * 2**((48-midi)/20)
    stiffness = 1.45e10 * 2**((midi-48)/13)
    position = 0.
    speed = .65+3.9*weight**1.8
    modal = np.zeros_like(freq)
    velocity = np.zeros_like(freq)
    impulse = []
    for _ in range(round(.007/dt)):
        compression = max(0., position-shape@modal)
        force = stiffness*compression**2.5
        impulse.append(force)
        speed -= force*dt/mass
        position += speed*dt
        velocity += dt*(shape*(force/string_mass)-omega**2*modal)
        modal += dt*velocity
        if position < 0 and not force:
            break
    spectrum = np.fft.rfft(impulse, 16384)
    bins = np.fft.rfftfreq(16384, dt)
    return shape*np.interp(freq, bins, spectrum)/abs(spectrum[0])


@lru_cache(maxsize=180)
def strings(midi, layer):
    """The same physical key at every velocity, with a different contact pulse."""
    random = np.random.default_rng(midi+1042)
    hz = 440*2**((midi-69+.000008*(midi-60)**3)/12)
    hard = layer/5
    h = np.arange(1, min(65, int(12500/hz)+1))
    stiffness = .00013*2**((midi-60)/9) + .000035*2**((48-midi)/9)
    freq = hz*h*np.sqrt(1+stiffness*(h*h-1))
    spectrum = hammer_spectrum(freq, midi, hard)
    # The bridge radiates the low bass poorly and favours different partials
    # on neighbouring strings. The treble gets a progressively lighter hammer.
    spectrum *= (freq/np.hypot(freq, 103))**2
    spectrum *= random.uniform(.74, 1.24, len(h))*h**(-.93+.26*hard)
    spectrum *= 1 + 1.08*np.exp(-((freq-2750)/1250)**2)
    spectrum[1:] *= .74
    spectrum /= np.linalg.norm(spectrum)
    phases = random.uniform(-np.pi, np.pi, len(h))
    losses = random.uniform(.76, 1.24, len(h))
    t = np.arange(TAIL*RATE)/RATE
    key = np.zeros_like(t)
    for partial, f, amp in zip(h, freq, spectrum):
        if abs(amp) < .001:
            continue
        decay = (.27+.00069*f+.037*partial)*losses[partial-1]
        n = min(len(t), round(RATE*6/decay))
        s = t[:n]
        # Two polarizations lose energy at different rates. The unison
        # strings beat slowly against one another as the hammer noise clears.
        angle = 2*np.pi*f*s+np.angle(amp)+phases[partial-1]
        wave = np.sin(angle)
        if midi >= 35:
            wave += .73*np.sin(angle+2*np.pi*f*.00067*s)
        if midi >= 48:
            wave += .51*np.sin(angle-2*np.pi*f*.00094*s)
        fast = np.exp(-(decay+1.6+.18*partial)*s)
        slow = np.exp(-decay*s)
        key[:n] += abs(amp)*wave*(.53*fast+.47*slow)
        if partial > 2:
            key[:n] += abs(amp)*wave*(.64+1.6*hard)*np.exp(-(14+.001*f)*s)
    key *= (1-np.exp(-144*t))*np.minimum(1, (TAIL-t)*2)
    key /= np.std(key[:RATE//4])
    # A muted knock from the action and short, broadband noise from the felt.
    noise = random.normal(size=RATE//5)
    s = t[:len(noise)]
    wood = signal.sosfilt(signal.butter(2, [95, 490], fs=RATE, btype="bandpass", output="sos"), noise)
    felt = signal.lfilter([.3], [1, -.7], noise)
    key[:len(s)] += wood*np.exp(-56*s)*3.2 + felt*np.exp(-142*s)*(.72+.73*hard)
    key[:len(s)] += keyboard(midi) * (.55+.63*hard)
    # The key bottoms out a few milliseconds after the strike.
    contact = np.maximum(0, s-.009)
    key[:len(s)] += wood*3.1*(1-np.exp(-420*contact))*np.exp(-51*contact)
    key[:48] *= np.linspace(0, 1, 48)
    return key.astype(np.float32)


@lru_cache(maxsize=88)
def keyboard(midi):
    # The initial shock spreads across the bridge, including strings above the dampers.
    random = np.random.default_rng(midi)
    s = np.arange(RATE//5)/RATE
    pulse = np.zeros_like(s)
    for k in range(40, 109):
        hz = 440*2**((k-69)/12)
        phase = random.uniform(-np.pi, np.pi)
        gain = random.uniform(.3, 1)*np.exp(-abs(midi-k)/32)
        pulse += gain*np.sin(2*np.pi*hz*s+phase)*np.exp(-(26+hz*.006)*s)
    return pulse*(1-np.exp(-580*s))*.24


@lru_cache(maxsize=2)
def sympathetic(channel):
    """Impulse response of open strings coupled through a common bridge."""
    random = np.random.default_rng(413+channel)
    t = np.arange(2*RATE)/RATE
    ir = np.zeros_like(t)
    for midi in range(34, 109):
        hz = 440*2**((midi-69)/12)
        for h in range(1, 5):
            f = hz*h*np.sqrt(1+.00018*h*h)
            if f > 6300:
                break
            gain = random.uniform(.64, 1.05)*min(1, f/480)/h
            phase = random.uniform(-np.pi, np.pi)
            ir += gain*np.sin(2*np.pi*f*t+phase)*np.exp(-(3.3+f*.0011)*t)
    ir *= (1-np.exp(-55*t))
    response = np.fft.rfft(ir)
    return ir/np.percentile(abs(response), 99.7)


def strike(out, when, midi, weight, duration, loop, pedal_up=None):
    note = strings(midi, min(5, round(weight*5)))
    # All keys under the same pedal release together, except those still held.
    release = max(when+duration, pedal_up or 0)
    end = round((release-when)*RATE)
    pedal = float(pedal_up is not None)
    length = min(len(note), end+int(1.2*RATE))
    mono = note[:length]*weight**1.12
    if end < length:
        mono[end:] *= np.exp(np.arange(length-end)*(-19+12*pedal)/RATE)
    pan = np.clip((midi-60)*.015, -.48, .48)
    stereo = mono[:, None]*np.sqrt([1-pan, 1+pan])
    start = int(when*RATE)
    if loop:
        start %= len(out)
    n = min(length, len(out)-start)
    out[start:start+n] += stereo[:n]
    if loop and n < length:
        out[:length-n] += stereo[n:]


def room(out, loop, wet=.34):
    """Pass the whole performance through one resonant body and stereo room."""
    random = np.random.default_rng(1168)
    for ch in range(2):
        dry = out[:, ch].copy()
        t = np.arange(RATE*3)/RATE
        ir = random.normal(size=len(t))*np.exp(-t/.56)
        ir[:760] = 0
        ir = signal.lfilter([.68], [1, -.32], ir)
        ir *= wet/np.linalg.norm(ir)
        for delay, gain in [(.008, .16), (.014, -.11), (.027, .09)]:
            ir[round(RATE*(delay+random.uniform(0, .003)))] += gain
        # A dense set of short panel modes, shared by every pitch.
        body = np.zeros(RATE//4)
        for f in np.geomspace(92, 4200, 86):
            s = t[:len(body)]
            body += np.sin(2*np.pi*f*s+random.uniform(-np.pi, np.pi))*np.exp(-(26+.029*f)*s)
        ir[:len(body)] += .31*body/np.linalg.norm(body)
        ir[:2*RATE] += .72*sympathetic(ch)
        tail = signal.oaconvolve(dry, ir)
        out[:, ch] += tail[:len(out)]
        if loop:
            out[:len(tail)-len(out), ch] += tail[len(out):]
    out *= min(.89/abs(out).max(), .14/out.std())
    out[:160] *= np.linspace(0, 1, 160)[:, None]
    out[-160:] *= np.linspace(1, 0, 160)[:, None]
