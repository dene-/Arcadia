"""Offline piano renderer. No sample files or soundfonts."""
from functools import lru_cache

import numpy as np
from scipy import signal

RATE = 32000
TAIL = 8


@lru_cache(maxsize=88)
def scale(midi):
    """Approximate concert grand scale. SI units, interpolated from five registers.

    Anchors informed by Chabassier, Chaigne & Joly (2013), Table III.
    The winding adds mass but only the core contributes to bending stiffness.
    """
    notes = [27, 36, 53, 73, 91]
    length = np.exp(np.interp(midi, notes, np.log([1.945, 1.60, .961, .326, .124])))
    diameter = .001*np.interp(midi, notes, [1.48, .95, 1.053, .921, .794])
    tension = np.interp(midi, notes, [1781, 865, 774, 684, 587])
    inertia = np.pi*diameter**4/64
    stiffness = np.pi**2*2e11*inertia/(tension*length**2)
    hz = 440*2**((midi-69+.000008*(midi-60)**3)/12)
    # Infer effective vibrating mass from the tuned fundamental, including winding.
    modal_mass = tension*(1+stiffness)/(8*length*hz**2)
    count = 1 if midi < 33 else 2 if midi < 44 else 3
    return hz, stiffness, modal_mass, count


def hammer_spectrum(freq, midi, weight):
    """Nonlinear hammer contact with finite felt width and relaxation."""
    dt = 1/(6*RATE)
    harmonics = np.arange(1, len(freq)+1)
    point = np.interp(midi, [27, 53, 91], [.128, .119, .121])
    shape = np.sin(np.pi*harmonics*point)*np.exp(-.5*(freq/11500)**2)
    _, _, string_mass, count = scale(midi)
    mass = .001*np.interp(midi, [27, 36, 53, 73, 91], [12, 10.2, 9, 7.9, 6.77])
    power = np.interp(midi, [27, 36, 53, 73, 91], [2.4, 2.27, 2.4, 2.6, 3.0])
    # Interpolate force at a fixed compression rather than coefficients with
    # different dimensions. One force per string, one hammer for the choir.
    force_ref = 1.65*np.interp(midi, [27, 36, 53, 73, 91], [25, 55, 63, 117, 230])
    position = memory = 0.
    speed = .65+3.9*weight**1.55
    modal = np.zeros_like(freq)
    velocity = np.zeros_like(freq)
    omega2 = (2*np.pi*freq)**2
    impulse = []
    for _ in range(round(.009/dt)):
        compression = max(0., position-shape@modal)
        elastic = force_ref*(compression*1000)**power
        force = max(0., elastic-.29*memory)
        memory += (elastic-memory)*dt/.00021
        impulse.append(force)
        speed -= count*force*dt/mass
        position += speed*dt
        velocity += dt*(shape*(force/string_mass)-omega2*modal)
        modal += dt*velocity
        if position < 0 and not force:
            break
    spectrum = np.fft.rfft(impulse, 16384)
    bins = np.fft.rfftfreq(16384, dt)
    # Alternating signs are the slopes at the far end of the string.
    return (-1.)**harmonics*shape*np.interp(freq, bins, spectrum)/abs(spectrum[0])


@lru_cache(maxsize=1)
def board_modes():
    """A shared modal plate with closer, more heavily damped modes in the treble."""
    random = np.random.default_rng(815)
    upper = np.arange(322, 8700, 15)
    freq = np.r_[87, 118, 144, 178, 209, 242, 274, 296,
                 upper+random.uniform(-6, 6, len(upper))]
    width = (4+.019*freq)*random.uniform(.7, 1.4, len(freq))
    return freq, width, random.uniform(.35, 1.5, len(freq))


def mobility(freq):
    """Complex driving-point response shared by string loading and radiation."""
    modes, width, gain = board_modes()
    f = np.atleast_1d(freq)[:, None]
    response = 1j*f*width/(modes**2-f**2+1j*f*width)
    return (response*gain).sum(axis=1)/(1+freq/580)


@lru_cache(maxsize=4096)
def coupled_modes(midi, f, load, partial):
    """Solve the small complex envelope system for one set of unison partials.

    A rank-one bridge term damps the sum of the string velocities. Opposing
    motions drive the bridge weakly, allowing energy to return after the attack.
    """
    count = scale(midi)[3]
    random = np.random.default_rng(530*midi+partial)
    tuning = np.array([0., .00054, -.00071])[:count]
    tuning *= np.random.default_rng(midi).uniform(.73, 1.19, count)
    tuning += random.normal(0, .000029, count)
    loss = (.20+.00040*f+.020*partial)*random.uniform(.88, 1.12)
    diagonal = 2j*np.pi*f*tuning-loss
    coupling = (.82+.00075*f)*(.47+load*.62)
    matrix = np.diag(diagonal)-coupling*np.ones((count, count))/count
    poles, vectors = np.linalg.eig(matrix)
    excitation = np.array([1., .94, .88])[:count]
    residues = vectors.sum(axis=0)*np.linalg.solve(vectors, excitation)/excitation.sum()
    return poles, residues


@lru_cache(maxsize=180)
def strings(midi, layer):
    hz, stiffness, _, _ = scale(midi)
    hard = layer/5
    h = np.arange(1, min(81, int(12500/hz)+1))
    freq = hz*h*np.sqrt((1+stiffness*h*h)/(1+stiffness))
    load = mobility(freq)
    spectrum = hammer_spectrum(freq, midi, hard)
    spectrum *= (freq/np.hypot(freq, 108))**2
    spectrum *= (.57+load*.48)*h**(-.91+.26*hard)
    # Felt softens the higher modes first, with more bite on harder strikes.
    spectrum *= 1.0/np.sqrt(1+(freq/(1250+850*hard))**4)
    spectrum *= 1+1.08*np.exp(-((freq-1210)/335)**2)
    # A quiet, singing second partial carries softer treble notes.
    if len(h) > 1:
        spectrum[1] *= 1+.65*np.clip((midi-62)/12, 0, 1)
    spectrum[1:] *= .75
    spectrum[1:3] *= 1 + .32*np.exp(-((midi-61)/7)**2)
    spectrum /= np.linalg.norm(spectrum)
    t = np.arange(TAIL*RATE)/RATE
    key = np.zeros_like(t)
    for partial, f, amp, admittance in zip(h, freq, spectrum, load):
        if abs(amp) < .001:
            continue
        poles, residues = coupled_modes(midi, f, admittance, partial)
        for pole, residue in zip(poles, residues):
            if abs(amp*residue) < .0005:
                continue
            n = min(len(t), round(RATE*6/-pole.real))
            s = t[:n]
            angle = (2*np.pi*f+pole.imag)*s+np.angle(amp*residue)
            wave = abs(amp*residue)*np.sin(angle)*np.exp(pole.real*s)
            key[:n] += wave
            if partial >= 3:
                key[:n] += wave*(.45+hard*1.35)*np.exp(-(21+.002*f)*s)
    # Weak quadratic tension modulation produces sum and difference components.
    # Limit it to the lower registers and band-limit before squaring.
    if midi < 65:
        low = signal.sosfilt(signal.butter(4, 4200, fs=RATE, output="sos"), key)
        tension = signal.sosfilt(signal.butter(2, 190, btype="high", fs=RATE, output="sos"), low*low)
        key += .061*hard*min(1, (65-midi)/18)*tension
    key *= (1-np.exp(-365*t))*np.minimum(1, (TAIL-t)*2)
    # Separate the rapid drop in radiated energy from the quieter aftersound.
    key *= .40 + .60*np.exp(-6.3*t)
    key /= np.std(key[:RATE//4])
    random = np.random.default_rng(midi+1042)
    # A short contact pulse drives the board before the note develops.
    pulse = np.hanning(round(RATE*(.0011-.00065*hard)))
    knock = np.convolve(board(2), pulse/pulse.sum())
    key[:len(knock)] += knock*(2.5+hard*2.35)
    s = t[:RATE//5]
    wood = signal.sosfilt(signal.butter(2, [95, 490], fs=RATE, btype="bandpass", output="sos"),
                          random.normal(size=len(s)))
    contact = np.maximum(0, s-.008)
    key[:len(s)] += wood*3.1*(1-np.exp(-430*contact))*np.exp(-57*contact)
    # Felt and key bed couple a short, non-pitched transient to the case.
    felt = signal.lfilter([.3], [1, -.7], random.normal(size=len(s)))
    key[:len(s)] += felt*(.49+hard*.60)*np.exp(-152*s)
    key[:32] *= np.linspace(0, 1, 32)
    return key.astype(np.float32)


@lru_cache(maxsize=3)
def board(channel):
    """Synthesize the panel response from the same modes used by the bridge."""
    modes, width, gain = board_modes()
    random = np.random.default_rng(815+channel)
    t = np.arange(RATE//3)/RATE
    impulse = np.zeros_like(t)
    for f, w, strength in zip(modes, width, gain):
        # Higher modes radiate more directionally and lose coherence between mics.
        n = min(len(t), round(7*RATE/(np.pi*w)))
        s = t[:n]
        phase = random.uniform(-np.pi, np.pi)*min(1, f/780)
        local = np.cos(2*np.pi*f*s+phase)*np.exp(-np.pi*w*s)
        impulse[:n] += strength*local*np.sqrt(w)/(1+(f/3300)**2)
    return impulse/np.linalg.norm(impulse)


@lru_cache(maxsize=2)
def sympathetic(open_pedal):
    """Response of the undamped treble and, with the pedal down, the rest of the harp."""
    t = np.arange(2*RATE)/RATE
    ir = np.zeros_like(t)
    for midi in (range(21, 88) if open_pedal else range(88, 109)):
        hz, b, _, _ = scale(midi)
        for h in range(1, 8):
            f = hz*h*np.sqrt((1+b*h*h)/(1+b))
            if f > 8900:
                break
            gain = min(1, f/650)/np.sqrt(h)
            ir += gain*np.cos(2*np.pi*f*t)*np.exp(-(2.2+f*.0013)*t)
    ir *= 1-np.exp(-65*np.maximum(0, t-.009))
    return ir/abs(np.fft.rfft(ir)).max()


@lru_cache(maxsize=128)
def resonance(midi, layer, open_pedal):
    return signal.oaconvolve(strings(midi, layer), sympathetic(open_pedal))[:TAIL*RATE].astype(np.float32)


def strike(out, when, midi, weight, duration, loop, pedal_up=None):
    # Interpolate between hammer speeds on the same strings and board.
    velocity = min(5., weight*5)
    layer = min(4, int(velocity))
    fraction = velocity-layer
    # All keys under the same pedal release together, except those still held.
    release = max(when+duration, pedal_up or 0)
    end = round((release-when)*RATE)
    pedal = pedal_up is not None
    length = min(TAIL*RATE, end+int(1.2*RATE))
    mono = (1-fraction)*strings(midi, layer)[:length]
    mono += fraction*strings(midi, layer+1)[:length]
    mono *= weight**1.25
    if end < length:
        pedal_release = pedal and pedal_up >= when+duration
        mono[end:] *= np.exp(np.arange(length-end)*(-11 if pedal_release else -22)/RATE)
    # The high treble is always free. Only the lower bank is damped by
    # lifting the pedal, even if a key remains down across the change.
    for bank, gain in ((False, .18), (True, .48)):
        if bank and not pedal:
            continue
        ringing = (1-fraction)*resonance(midi, layer, bank)[:length]
        ringing += fraction*resonance(midi, layer+1, bank)[:length]
        lift = max(0, round((pedal_up-when)*RATE)) if bank else end
        if lift < length:
            ringing[lift:] *= np.exp(np.arange(length-lift)*(-18/RATE))
        mono += ringing*weight*gain
    # A quiet key return, independent of the moment the pedal releases.
    up = round(duration*RATE)
    if up < length:
        stop = min(length-up, RATE//12)
        mono[up:up+stop] += board(2)[:stop]*.085*weight
    mono *= 1-.17*np.clip((midi-66)/18, 0, 1)
    pan = np.clip((midi-60)*.015, -.48, .48)
    stereo = mono[:, None]*np.sqrt([1-pan, 1+pan])
    # Two spaced microphones see a different path from each part of the bridge.
    # Bound the delay for high keys so the fundamental survives a mono fold.
    hz = scale(midi)[0]
    delay = round(RATE*min(.0006, .32/hz))
    stereo[delay:, 0] = stereo[:-delay, 0].copy()
    stereo[:delay, 0] = 0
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
        t = np.arange(RATE*5)/RATE
        ir = random.normal(size=len(t))*np.exp(-t/.86)
        ir *= 1-np.exp(-35*np.maximum(0, t-.022))
        ir = signal.sosfilt(signal.butter(2, [205, 2600], btype="bandpass", fs=RATE, output="sos"), ir)
        ir *= .70*wet/np.linalg.norm(ir)
        for delay, gain in [(.008, .21), (.014, -.15), (.027, .14), (.055, -.12)]:
            ir[round(RATE*(delay+random.uniform(0, .003)))] += gain
        panel = board(ch)
        ir[:len(panel)] += .21*panel
        tail = signal.oaconvolve(dry, ir)
        out[:, ch] += tail[:len(out)]
        if loop:
            out[:len(tail)-len(out), ch] += tail[len(out):]
    # A distant, dark microphone perspective. Preserve the upper register
    # while rolling off the brittle band above it, including action noise.
    sos = signal.butter(5, 2480, fs=RATE, output="sos")
    prefix = out[-1024:] if loop else np.zeros((1024, 2))
    out[:] = signal.sosfilt(sos, np.vstack((prefix, out)), axis=0)[1024:]
    out *= min(.89/abs(out).max(), .14/out.std())
    out[:160] *= np.linspace(0, 1, 160)[:, None]
    out[-160:] *= np.linspace(1, 0, 160)[:, None]
