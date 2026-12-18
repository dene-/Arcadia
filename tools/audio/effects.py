"""Arcadia ambience, foley and voices synthesized from noise and oscillators."""
from pathlib import Path

import numpy as np
from scipy import signal
import soundfile as sf

OUT = Path(__file__).resolve().parents[2] / "assets/audio"
RATE = 24000
rng = np.random.default_rng(4332)


def clock(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def noise(t, low, high):
    filt = signal.butter(2, [low, high], btype="bandpass", fs=RATE, output="sos")
    n = signal.sosfilt(filt, rng.normal(size=t.size))
    return n / np.std(n)


def wave(hz):
    return np.sin(np.cumsum(hz) * (2*np.pi/RATE))


def add(a, when, sound):
    start = round(when*RATE)
    dest = a[start:start+len(sound)]
    dest += sound[:len(dest)]


def strike(hz, seconds=.22, fall=1, grit=.22):
    t = clock(seconds)
    return (wave(hz*(1+fall*np.exp(-44*t))) + grit*noise(t, 350, 5700)) * np.exp(-6*t/seconds)


def brush(seconds, low, high):
    t = clock(seconds)
    return noise(t, low, high) * np.sin(np.pi*t/seconds)**2


def save(name, a, loop=False):
    a = a.copy()
    if loop:
        n = RATE
        fade = np.linspace(0, np.pi/2, n)
        a[:n] = np.sin(fade)*a[:n] + np.cos(fade)*a[-n:]
        a = a[:-n]
        a[:120] *= np.linspace(0, 1, 120)
        a[-120:] *= np.linspace(1, 0, 120)
    else:
        a[:48] *= np.linspace(0, 1, 48)
        a[-240:] *= np.linspace(1, 0, 240)
    peak = np.max(abs(a))
    assert peak > 0
    a = np.tanh(a * min(1.7/peak, .18/np.std(a))) * .88
    sf.write(OUT / (name + (".ogg" if loop else ".wav")), a, RATE)


def modes(seconds, fundamental, decay, ratios, damping=.36):
    """Impulse response of a struck object. Higher bending modes decay faster."""
    t = clock(seconds)
    out = np.zeros_like(t)
    for partial in ratios:
        freq = fundamental*partial*rng.uniform(.98, 1.02)
        if freq > RATE*.44:
            continue
        rate = (1+damping*partial)/decay
        out += np.sin(t*(2*np.pi*freq))*np.exp(-t*rate)*rng.uniform(.55, 1)/np.sqrt(partial)
    return out / max(.01, np.max(abs(out)))


def fractures(duration, density, low, high, size=.012):
    """Independent grains breaking and sliding under a moving contact patch."""
    out = clock(duration)*0
    for _ in range(density):
        n = max(10, int(RATE*size*rng.lognormal(0, .56)))
        t = np.arange(n)/RATE
        freq = rng.uniform(low, high)
        grain = (np.sin(2*np.pi*freq*t)+rng.normal(size=n)*.42)*np.exp(-5*t/t[-1])
        add(out, duration*rng.beta(2, 3), grain*rng.lognormal(-.45, .68))
    return out / (np.std(out)+.001)


def friction(duration, low, high):
    t = clock(duration)
    grains = np.interp(t, np.linspace(0, duration, max(5, int(duration*115))),
                       rng.lognormal(-.3, .65, max(5, int(duration*115))))
    return brush(duration, low, high) * grains


def footsteps():
    # Heel, sole roll, scattered debris, then a smaller toe release.
    materials = {
        "grass": (132, 860, 6800, 100), "leaves": (146, 1400, 9000, 195),
        "dirt": (104, 370, 3400, 74), "soil": (93, 220, 1800, 38),
        "stone": (435, 1350, 6800, 9), "bridge": (303, 890, 4300, 11),
        "wood": (184, 450, 2200, 7), "parquet": (259, 830, 3800, 12),
        "mud": (82, 160, 730, 45), "swamp": (90, 310, 1950, 80),
        "snow": (111, 800, 5000, 270),
    }
    for material, (f, low, high, density) in materials.items():
        hard = density < 15
        for i in range(8):
            a = clock(.42)*0
            for when, gain in [(0, 1), (rng.uniform(.046, .085), .57), (rng.uniform(.109,.17), rng.uniform(.06,.18))]:
                body = modes(.22, rng.uniform(63, 101), .046, [1, 1.42, 2.37, 3.2, 4.7])
                surface = modes(.22, f, .056 if hard else .021, [1, 1.61, 2.76, 4.1, 5.36])
                t = clock(.22)
                collision = noise(t, 95, 780)*np.exp(-47*t)
                add(a, when, gain*(body+.42*collision+surface*(.54 if hard else .21)))
                add(a, when, friction(.022, low, high)*(.45 if hard else .16))
            # Sole pressure travels from heel to toe and varies between strides.
            roll = rng.uniform(.123, .223)
            add(a, .01, friction(roll, low, high)*(.065 if hard else .175))
            add(a, roll*.64, friction(roll*.77, low*.5, high*.75)*.089)
            add(a, .018, fractures(.23, density, low, high)*(.032 if hard else .082))
            if material in ("swamp", "mud"):
                for _ in range(13):
                    add(a, rng.uniform(.06, .2), strike(rng.uniform(300, 1440), .075, -.6, .18)*.14)
            if material == "snow":
                add(a, .072, friction(.17, 430, 1780)*.35)
            if hard:
                add(a, .012, modes(.31, f*.74, .11, [1, 1.47, 2.72, 4.9])*.17)
            else:
                a = signal.sosfilt(signal.butter(2, rng.uniform(2400, 4400), fs=RATE, output="sos"), a)
            save(f"step_{material}{i}", a)


def creatures():
    # Chaotic pulse train through throat and mouth resonances, without a pitched vowel tail.
    for name, f, length in [("orc", 63, .51), ("goblin", 214, .32), ("effort", 135, .16),
                            ("hurt", 152, .21), ("die", 109, .43), ("sigh", 115, .29),
                            ("snore", 68, 1.1), ("cough", 134, .37), ("frog", 94, .34),
                            ("crow", 412, .39), ("owl", 435, .53)]:
        for i in range(3):
            t = clock(length*rng.uniform(.86, 1.15))
            x = t/t[-1]
            pitch = f*(1.17-.5*x+.07*np.sin(10*x)+.075*noise(t, 30, 104))
            cycle = np.cumsum(pitch) / RATE % 1
            source = np.where(cycle < .54, np.sin(cycle*np.pi/.54)**2, 0)
            source = np.diff(source, prepend=0)
            source /= np.std(source)
            breath = noise(t, 170, 5800)
            human = name in ("effort", "hurt", "die", "sigh", "cough", "snore")
            source = source*.56 + noise(t, 145, 3100)*.62
            source *= 1+.28*noise(t, 10, 58)
            a = np.zeros_like(t)
            for freq, bandwidth, gain in [(510, 250, 1), (1270, 350, .61), (2650, 530, .3)]:
                center = freq*rng.uniform(.84, 1.12)*(1.36 if name == "goblin" else 1)
                b, d = signal.iirpeak(center, center/bandwidth, fs=RATE)
                a += gain*signal.lfilter(b, d, source)
            env = np.sin(np.pi*x)**.8
            if human:
                # Unvoiced airflow. Dialogue and speech bubbles use Godot's character bleeps.
                center = {"sigh": 630, "effort": 920, "hurt": 1380,
                          "die": 670, "cough": 1020, "snore": 310}[name]
                air = noise(t, center*.52, center*1.12)
                mouth = noise(t, center, center*2.7)
                a = air*(.9-x*.65) + mouth*(.2+.65*x) + .14*breath
                a *= 1+.17*noise(t, 9, 47)
                if name == "snore":
                    a *= .7+.26*noise(t, 16, 36)
                elif name == "cough":
                    env = np.sin(np.pi*x*2)**4 * np.exp(-x)
                elif name != "sigh":
                    env = (1-np.exp(-22*x))*np.exp(-3.2*x)
                    a += noise(t, 80, 320)*np.exp(-6*x)
            elif name == "frog":
                env *= .14 + np.sin(x*np.pi*5)**2
            elif name == "goblin":
                env *= .3 + np.sin(x*np.pi*2)**2
            if name == "owl":
                a = wave(435+76*np.sin(5*x)+3*noise(t, 10, 25))+.055*breath
            save(name+str(i), a*env)


def impact(name, f, grit, kind):
    t = clock(.34)
    if kind == "metal":
        out = modes(.34, f, .16, [1, 1.45, 2.32, 3.67, 5.04, 7.8], .18)
    elif kind == "wood":
        out = modes(.34, f, .07, [1, 1.53, 2.74, 3.8, 5.48, 8.6])
    else:
        out = modes(.34, f, .055, [1, 1.25, 1.92, 3.12, 4.2])
        out += noise(t, 56, 430)*np.exp(-t*38)
    out += grit * friction(.34, 250, 3400)*np.exp(-24*t)
    out += grit * noise(t, 710, 7100)*np.exp(-t*134)
    if name in ("heavy", "hit", "body"):
        add(out, .018, fractures(.12, 38, 300, 3100)*.14)
        add(out, .028, friction(.19, 110, 1080)*.4)
    return out


def foley():
    for name, freqs in {
        "tick": [930], "select": [620, 930], "confirm": [587, 880, 1174],
        "cancel": [640, 427], "reject": [180, 151], "ready": [440, 660, 880, 1320],
        "coin": [2500, 3220, 2080], "tusk": [1250, 1875], "ear": [399, 598],
        "merge": [780, 970, 1170], "notice": [880, 1174], "vial": [1830, 2820],
        "plate": [1440, 2730, 1210], "anvil": [1210, 1800], "bell": [294],
    }.items():
        length = 4 if name == "bell" else .9 if name in ("anvil", "ready") else .09 if name == "tick" else .26
        a = clock(length+.05*(len(freqs)-1))*0
        for i, f in enumerate(freqs):
            t = clock(length)
            metal = name in ("anvil", "bell", "coin", "plate", "vial")
            k = 2.71 if metal else 2
            tone = sum(np.sin(t*2*np.pi*f*r)*g for r, g in [(1, 1), (k, .32), (3.13, .16)])
            if metal:
                tone = modes(length, f, length*.6, [1, 1.005, 1.43, 2.37, 2.71, 3.88, 5.19], .17)
                add(tone, 0, noise(clock(.04), 600, 6700)*np.exp(-clock(.04)*160)*.5)
            add(a, .05*i, (tone+.35*strike(f, length, .02))*np.exp(-5*t/length))
        save(name, a)
    for name, low, high, duration, count in [

        ("jump", 360, 2300, .19, 1), ("slide", 240, 2800, .31, 1),
        ("page", 1400, 6500, .14, 1), ("bag", 490, 2500, .16, 2),
        ("cloth", 730, 3900, .21, 1), ("saw", 540, 4000, .3, 4),
        ("dig", 240, 2000, .34, 3), ("splash", 340, 3100, .39, 1),
        ("sizzle", 1700, 8600, 1.1, 1), ("quill", 2300, 6000, .08, 5),
        ("shears", 2400, 7000, .09, 2), ("crunch", 530, 4900, .1, 3),
        ("twig", 750, 7100, .047, 2), ("fade", 180, 1350, .41, 1),
    ]:
        for i in range(3):
            a = clock(duration*count*1.25)*0
            for j in range(count):
                v = friction(duration, low, high)
                v += .17*fractures(duration, 35, low, high)
                if name in ("jump", "fade"):
                    t = clock(duration)
                    v += noise(t, 75, 430)*np.exp(-((t/duration-.51)*6)**2)
                    v += friction(duration, 1800, 7500)*.23
                add(a, j*duration*rng.uniform(1.09, 1.22), v*rng.uniform(.6, 1.0))
            save(name+str(i), a)
    for name, f, grit, count in [

        ("chop", 260, .52, 3), ("loom", 400, .23, 4), ("wood", 162, .21, 3),
        ("drop", 329, .42, 1), ("stack", 385, .35, 4), ("pulse", 66, .05, 2),
        ("latch", 512, .49, 2), ("blood", 550, .61, 6), ("bubble", 760, .08, 6),
    ]:
        for i in range(3):
            a = clock(.34*count)*0
            for j in range(count):
                spacing = .26 if name in ("chop", "loom", "wood") else .043 if name == "blood" else .14
                kind = "wood" if name in ("chop", "loom", "wood", "drop", "stack") else "soft"
                tone = impact(name, f*rng.uniform(.84, 1.16), grit, "metal" if name == "latch" else kind)
                if name in ("blood", "bubble"):
                    tone = strike(f*rng.uniform(.67, 1.61), .11, -.57, grit)
                    add(tone, .002, fractures(.06, 30, 420, 4810)*grit)
                add(a, spacing*j*rng.uniform(.91, 1.08), tone/(1+j*.35))
            save(name+str(i), a[:round((spacing*(count-1)+.32)*RATE)])
    t = clock(.72)
    hinge = np.cumsum(70+24*np.sin(7*t)+11*noise(t, 2, 43))/RATE
    impulses = np.diff(np.floor(hinge), prepend=0)*rng.uniform(.15, 1, t.size)
    door = signal.fftconvolve(impulses, modes(.14, 245, .036, [1, 1.61, 2.7, 4.58]))[:len(t)]
    door *= .42*np.sin(np.pi*t/.72)**2
    add(door, 0, impact("latch", 970, .81, "metal")*np.exp(-clock(.34)*54)*.64)
    add(door, .55, impact("door", 118, .45, "wood")*1.28)
    save("door", door)
    save("build", wave(157+490*t*t)*np.sin(4.35*t) + .2*brush(.72, 220, 1700))
    t = clock(4)
    save("charge", (wave(294+3*np.sin(12*t))+.45*wave(440+2*np.sin(t)))*(.6+.2*np.sin(16*t)), True)


def ambience():
    for name, low, high, motion in [
        ("wind", 80, 675, .5), ("gust", 60, 1250, .85), ("forest", 300, 3600, .6),
        ("rain", 730, 7600, .13), ("pour", 215, 6900, .25), ("roof", 180, 1550, .17),
        ("water", 280, 3500, .23), ("fire", 95, 750, .48), ("room", 105, 400, .2),
        ("bog", 90, 430, .3), ("crickets", 350, 1900, .3), ("bees", 530, 2500, .4),
        ("birds", 520, 2650, .35), ("mill", 80, 410, .4), ("crowd", 190, 630, .33),
    ]:
        t = clock(31)
        gusts = np.interp(t, np.linspace(0, 31, 26), rng.uniform(-.85, .85, 26))
        a = noise(t, low, high) * (1+motion*gusts)
        a += noise(t, low*1.35, high*1.18)*(.28+.26*gusts)
        if name in ("rain", "pour", "water", "roof", "fire", "bog"):
            # Dense distant wash, sparse near impacts. Water bubbles have rising pitch
            # while raindrops on ground and shingles excite fixed resonant modes.
            a += noise(t, 100, 550)*(.68 if name in ("water", "pour") else .28)
            count = {"fire": 110, "bog": 23, "water": 470, "roof": 600}.get(name, 2300)
            for _ in range(round(count*31/19)):
                f = rng.uniform(low, high)
                when = rng.uniform(0, 31)
                if name in ("water", "bog"):
                    grain = strike(f, rng.uniform(.018,.064), -.21, .29)
                elif name == "fire":
                    grain = strike(rng.uniform(320, 4200), rng.uniform(.009,.051), .08, 1.5)
                else:
                    s = clock(rng.uniform(.012, .04))
                    grit = rng.normal(size=s.size)
                    grain = (np.sin(2*np.pi*f*s)+grit*.7)*np.exp(-6*s/s[-1])
                    if name == "roof":
                        grain = np.cumsum(grain) * .17 * np.exp(-4*s/s[-1])
                add(a, when, grain*rng.lognormal(.05, .55))
        elif name == "birds":
            for _ in range(6):
                f = rng.uniform(1550, 3400)
                start = rng.uniform(0, 31)
                for j in range(rng.integers(1, 5)):
                    s = clock(rng.uniform(.09, .29))
                    add(a, start+j*.24, wave(f+360*np.sin(s*26+j))*np.hanning(s.size)*rng.uniform(.8, 1.7))
        elif name in ("crickets", "bees"):
            for f in ([3980, 4580, 3410] if name == "crickets" else [196, 209, 416]):
                for _ in range(14):
                    s = clock(rng.uniform(.3, 1.8))
                    hz = f*rng.uniform(.94, 1.06)
                    flutter = np.maximum(0, np.sin(s*rng.uniform(110, 205)))**2
                    buzz = wave(hz+8*noise(s, 7, 50))+.22*noise(s, hz*.9, hz*1.14)
                    add(a, rng.uniform(0,31), buzz*flutter*np.hanning(len(s))*3)
        elif name == "mill":
            for start in np.arange(0, 31, .79):
                add(a, start, impact("mill", 120, .25, "wood")*3)
                add(a, start+.06, friction(.65, 150, 1950))
        elif name == "crowd":
            # Distant activity behind the individual, live speech bubbles.
            a *= .21
            for _ in range(90):
                start = rng.uniform(0, 31)
                if rng.random() < .72:
                    for step in range(rng.integers(2, 6)):
                        add(a, start+step*.34, impact("step", 108, .35, "soft")*1.6)
                else:
                    add(a, start, friction(.4, 540, 3100)*.55)
                    add(a, start+.18, impact("dish", rng.uniform(850, 2100), .21, "metal")*.71)
            a = signal.sosfilt(signal.butter(2, 2600, fs=RATE, output="sos"), a)
        elif name == "gust":
            a += noise(t, 274, 367)*(.5+.45*np.sin(1.15*t))
        if name in ("rain", "pour", "water", "roof", "fire", "bog"):
            for _ in range(56):
                start = rng.uniform(0, 31)
                cloud = fractures(.52, 160, low, high, .007)
                add(a, start, cloud * rng.uniform(.06, .25))
        else:
            a += noise(t, 56, 260)*(.31+.22*np.sin(t*1.83))
        save(name, a, True)


def details():
    """Short location-specific sounds and independent layers for moving actors."""
    for i in range(3):
        length = rng.uniform(.26, .43)
        # Doppler-like bright leading edge, air passing the blade, blade ringing afterwards.
        for name, width in [("swing", .72), ("slash", 1.15)]:
            s = clock(length*width)
            x = s/s[-1]
            air = sum(noise(s, lo, hi)*np.exp(-((x-peak)/spread)**2)
                      for lo, hi, peak, spread in [(1800, 6200, .26, .11),
                                                   (520, 2000, .39, .15), (88, 580, .5, .19)])
            air += wave(96+440*(1-x)**2)*np.sin(x*np.pi)**4*.72
            blade = modes(.42, rng.uniform(1260, 1650), .13, [1, 1.02, 2.73, 4.12])
            a = clock(.64)*0
            add(a, 0, air)
            add(a, s[-1]*.38, blade*.36)
            save(name+str(i), a)
        # Leather folds and a pair of small loosely attached fittings.
        gear = friction(length, 380, 1560)*.62
        for offset in (.036, .081, .18):
            add(gear, offset*rng.uniform(.8, 1.2),
                modes(.105, rng.uniform(1430, 2240), .03, [1, 1.68, 2.13, 3.9])*rng.uniform(.4, 1.3))
        save("gear"+str(i), gear)
        wet = friction(length, 580, 4400)*.34
        for _ in range(38):
            add(wet, rng.beta(2, 5)*length,
                strike(rng.uniform(410, 3600), rng.uniform(.009, .052), -.33, .24)*rng.random())
        save("wet"+str(i), wet)
        save("brush"+str(i), friction(length, 850, 5300)+fractures(length, 78, 900, 6000)*.46)
        # Distinct calls separated by uneven pauses. A single bird occupies one world point.
        song = clock(2.4)*0
        when = .01
        for _ in range(3+i):
            s = clock(rng.uniform(.095, .31))
            x = s/s[-1]
            curve = np.interp(x, [0, .22, .61, 1], [[0, 620, 340, -80], [480, 40, 210, 0],
                                                    [-160, 260, 680, 510]][i])
            hz = 1650+i*420+rng.uniform(-140, 160)+curve+44*np.sin(106*s)
            call = wave(hz)+.17*wave(2*hz)+.033*noise(s, 2100, 4600)
            add(song, when, call*np.sin(np.pi*x)**1.35*rng.uniform(.53, 1))
            when += s[-1]+rng.uniform(.04, .27)
        save("song"+str(i), song)
        # More than one contact per action, with yielding body and granular outer material.
        for name, hz, spacing in [("hit", 99, .014), ("heavy", 65, .025), ("body", 82, .09)]:
            a = clock(.65)*0
            add(a, 0, impact(name, hz, .65, "soft"))
            add(a, spacing, impact(name, hz*.78, .23, "soft")*.72)
            add(a, rng.uniform(.03, .065), friction(.19, 170, 1400)*.47)
            if name == "heavy":
                add(a, .085, modes(.46, 241, .135, [1, 2.1, 3.77, 5.2])*.55)
            save(name+str(i), a)


if __name__ == "__main__":
    # Independent random streams keep edits to one family from reseeding the rest.
    for seed, render in enumerate((footsteps, creatures, foley, ambience, details), start=4332):
        rng = np.random.default_rng(seed)
        render()
