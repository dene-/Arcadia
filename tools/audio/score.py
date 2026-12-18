"""Render Arcadia's original looping score. Requires numpy, scipy and soundfile."""
from pathlib import Path

import numpy as np
from scipy import signal
import soundfile as sf

RATE = 32000
OUT = Path(__file__).resolve().parents[2] / "assets/audio"
# Tonic, BPM, scale, bass degrees, opening and answering phrases, orchestration.
# A dot is a breath and a dash sustains the previous note.
MODES = {
    "dorian": [0, 2, 3, 5, 7, 9, 10], "minor": [0, 2, 3, 5, 7, 8, 10],
    "folk": [0, 2, 4, 5, 7, 9, 10], "dark": [0, 1, 3, 5, 7, 8, 10],
    "major": [0, 2, 4, 5, 7, 9, 11],
}
SCORES = {
    "rekala": (50, 84, "dorian", "03602543", "4-76 5-43 2--1 0-..", "..24 7-98 6-54 3---", "flute"),
    "lanterns": (50, 62, "dorian", "05236030", "4--- ..76 5--- 4-..", "..24 7--- 6-4- 3---", "bell"),
    "woods": (45, 70, "minor", "05360254", ".24- 8-7- 6--- .34-", "2--1 0-.. 5-4- 1---", "reed"),
    "canopy": (45, 56, "dark", "01053610", "0--- .... 1-4- 3---", "..67 4--- ..10 1---", "choir"),
    "mire": (41, 58, "dark", "01043160", "..10 .4-- 1--- ....", "3--- .67- 4--- ..1-", "reed"),
    "stones": (48, 65, "minor", "05203564", "7--- 6-42 5--- ....", "2--3 4-7- 8-65 4---", "choir"),
    "river": (55, 78, "folk", "03635014", ".42- 1-02 3-54 2-..", "7-46 5-32 1--2 4---", "bell"),
    "hearth": (48, 72, "major", "05340134", "2-1- 0--2 4-52 3---", "5-4- 2-1- 0--- ....", "lute"),
    "tavern": (50, 114, "dorian", "03603640", "0245 7-64 3453 2-10", "42.4 7654 3-12 0--.", "dance"),
    "market": (53, 102, "folk", "03063540", "2.42 5-43 2.10 1-..", "4-56 7.54 3-21 0---", "dance"),
    "cemetery": (46, 54, "minor", "05320540", "4--- .... 3--- 2---", "1--- 0--- .... ..24", "choir"),
    "danger": (38, 86, "dark", "00100510", "0... 1... 0... ....", "4--- ..31 0... ....", "pulse"),
    "battle": (50, 132, "minor", "00563054", "0474 8764 5-32 1-24", "7-97 6543 24.5 4-10", "war"),
    "hunt": (45, 148, "dark", "01063010", "0.04 10.1 3.34 1-0.", "7874 6-31 4041 0-..", "war"),
    "fallen": (50, 52, "minor", "0530", "7--6 4-32 1--- 0---", ".... .... .... ....", "choir"),
    "farewell": (46, 60, "minor", "05360240", "4--- 5-42 3--- .210", "2-34 7--- 1--- 0---", "bell"),
    "spring": (55, 90, "major", "03540314", "024- 5-42 3-21 0-..", "4-57 8-75 4-32 1---", "flute"),
    "summer": (52, 94, "folk", "03603460", "4--5 7-64 2-02 3---", ".234 5-43 1-21 0---", "lute"),
    "autumn": (48, 76, "minor", "05632540", "7-65 4--- 3-42 1-..", ".123 5-43 2-10 4---", "reed"),
    "winter": (47, 60, "minor", "03520640", "7--- ..46 5--- 2-..", "4--- ..32 1--- 0---", "bell"),
}


def instrument(kind, hz, duration):
    t = np.arange(int(RATE * (duration + 1.6))) / RATE
    phase = 2 * np.pi * hz * t
    vibrato = .09 * np.sin(29 * t) + .13 * np.sin(3 * t)
    p = phase + vibrato
    attack, release = .055, .38
    if kind == "pad":
        wave = sum(np.sin(phase * k + vibrato) for k in (.996, 1.003, 2.001)) / 3
        attack, release = .62, .68
    elif kind == "bass":
        wave = np.sin(p) + .3 * np.sin(2 * p) + .13 * np.sin(3 * p)
        attack, release = .023, .11
    elif kind in ("bell", "lute"):
        ratio = 3.507 if kind == "bell" else 2.002
        wave = np.sin(p + 1.7 * np.exp(-7*t) * np.sin(ratio*p))
        wave += .4 * np.sin(ratio*p) * np.exp(-4*t)
        wave *= np.exp(-t * (1.7 if kind == "bell" else 4.7))
        attack, release = .003, .26
    elif kind == "drum":
        wave = np.sin(phase + 20 * (1 - np.exp(-40*t))) * np.exp(-10*t)
        attack, release = .001, .08
    elif kind in ("frame", "jingle"):
        skin = np.sin(2*np.pi*186*t + 1.8*np.sin(2*np.pi*77*t))*np.exp(-22*t)
        rattle = np.random.default_rng(int(hz*100)).normal(size=len(t))
        rattle = signal.sosfilt(signal.butter(2, [1000, 6500], fs=RATE, btype="bandpass", output="sos"), rattle)
        wave = rattle*np.exp(-t*(16 if kind == "frame" else 26))
        if kind == "frame":
            wave = wave*.55 + skin
        attack, release = .001, .06
    elif kind == "choir":
        wave = sum(np.sin(p * h) * a for h, a in [(1, .7), (2, .4), (3, .32), (5, .15)])
        attack, release = .28, .62
    elif kind in ("reed", "war"):
        wave = sum(np.sin(h*p) / h for h in range(1, 9, 2))
        attack, release = .025, .16
    else:
        wave = np.sin(p) + .24 * np.sin(2*p) + .08 * np.sin(3*p)
    env = (1 - np.exp(-t / attack)) * np.exp(-np.maximum(t-duration, 0) / release)
    return wave * env * np.clip((t[-1]-t)*15, 0, 1)


def render(name, tonic, bpm, mode, roots, verse, answer, voice):
    bar = round(240 * RATE / bpm)
    bars = 4 if name == "fallen" else 8 if name == "farewell" else 32
    mix = np.zeros((bars * bar, 2), dtype=np.float32)
    rng = np.random.default_rng(tonic + bpm)

    def note(beat, degree, length, kind, gain, pan=0):
        midi = tonic + 12 * (degree // 7) + MODES[mode][degree % 7]
        hz = 440 * 2 ** ((midi - 69) / 12)
        mono = instrument(kind, hz, length * bar / (4 * RATE))
        stereo = mono[:, None] * (gain * np.sqrt([1-pan, 1+pan]))
        start = round(beat * bar / 4) % len(mix)
        count = min(len(mono), len(mix)-start)
        mix[start:start+count] += stereo[:count]
        if count < len(mono) and name != "fallen":
            mix[:len(mono)-count] += stereo[count:]

    fast = voice in ("war", "dance", "pulse")
    for i in range(bars):
        b = i * 4
        root = int(roots[i % len(roots)])
        if root > 4:
            root -= 7
        section = i // 8
        note(b, root-7, 3.8, "bass", .29)
        for j, offset in enumerate([0, 4, 9]):
            note(b+j*.035, root+offset, 4, "pad", .34, (j-1)*.52)
        if fast or (voice != "choir" and (section != 2 or i % 2)):
            pattern = [0, 4, 7, 9, 4, 7, 2, 4] if section != 1 else [7, 4, 2, 4, 9, 7, 4, 2]
            for j in range(8):
                if not fast and j in [3, 6]:
                    continue
                note(b+j*.5, root+pattern[j], .42, "lute", .21 if fast else .14, (-1)**j*.39)
        if fast:
            for j in ([0, 1.5, 2, 2.75, 3.5] if voice == "war" else [0, 2]):
                note(b+j, -7 if j % 2 == 0 else 0, .35, "drum", .53 if j == 0 else .31)
        if voice in ("dance", "war"):
            for j in (1, 3):
                note(b+j, root+j, .36, "frame", .47 if voice == "war" else .23, -.18)
            for j in range(4):
                note(b+j+.51, root+j, .21, "jingle", .14 if j%2 else .09, .35)
            if i%8 == 7:
                for j in range(3):
                    note(b+3.25+j*.25, j, .18, "frame", .21+j*.05, -.13)
        if section == 2 and i%2 == 0:
            note(b, root+11, 3, "bell", .18, -.4)
        if i%4 or (section == 2 and i%8 == 0):
            continue
        phrase = (verse if i%8 == 0 else answer).replace(" ", "")
        for j, symbol in enumerate(phrase):
            if not symbol.isdigit():
                continue
            length = 1
            while j+length < len(phrase) and phrase[j+length] == "-":
                length += 1
            degree = int(symbol) + (0 if voice == "pulse" else 7)
            if section == 1 and j > 7:
                degree += 2
            kind = "flute" if voice == "dance" else "bass" if voice == "pulse" else voice
            note(b+j, degree, length*.89, kind, rng.uniform(.26, .36), .12)
            if section == 3 and length >= 2:
                note(b+j+.04, degree-2, length*.82, "choir", .16, -.28)
    # Circular early echoes and a diffuse stereo tail preserve the loop boundary.
    for ch in range(2):
        dry = mix[:, ch].copy()
        impulse = rng.normal(size=RATE*2) * np.exp(-np.arange(RATE*2)/(RATE*.49))
        impulse[:1300] = 0
        impulse *= .32 / np.linalg.norm(impulse)
        tail = signal.oaconvolve(dry, impulse)
        mix[:, ch] += tail[:len(mix)]
        mix[:len(tail)-len(mix), ch] += tail[len(mix):]
        mix[:, ch] += .16 * np.roll(dry, int(bar*(.1875+.0625*ch)))
    mix = signal.sosfilt(signal.butter(2, 7100, fs=RATE, output="sos"), mix, axis=0)
    mix = np.tanh(mix * .18 / np.std(mix))
    if name in ("fallen", "farewell"):
        mix[-RATE*3:] *= np.linspace(1, 0, RATE*3)[:, None]
    mix[:160] *= np.linspace(0, 1, 160)[:, None]
    mix[-160:] *= np.linspace(1, 0, 160)[:, None]
    with sf.SoundFile(OUT / (name+".ogg"), "w", RATE, 2) as stream:
        for start in range(0, len(mix), 8192):
            stream.write(mix[start:start+8192])
    print(name, round(len(mix)/RATE, 1), flush=True)


if __name__ == "__main__":
    for track, score in SCORES.items():
        render(track, *score)
