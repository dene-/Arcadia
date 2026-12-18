"""Render Arcadia's original looping score. Requires numpy, scipy and soundfile."""
from pathlib import Path

import numpy as np
from piano import RATE, room, strike
import soundfile as sf

OUT = Path(__file__).resolve().parents[2] / "assets/audio"
# Tonic, BPM, scale, bass degrees, opening and answering phrases, left-hand pattern.
# A dot is a breath and a dash sustains the previous note.
MODES = {
    "dorian": [0, 2, 3, 5, 7, 9, 10], "minor": [0, 2, 3, 5, 7, 8, 10],
    "folk": [0, 2, 4, 5, 7, 9, 10], "dark": [0, 1, 3, 5, 7, 8, 10],
    "major": [0, 2, 4, 5, 7, 9, 11],
}
SCORES = {
    "rekala": (50, 84, "dorian", "03602543", "4-76 5-43 2--1 0-..", "..24 7-98 6-54 3---", "arpeggio"),
    "lanterns": (50, 62, "dorian", "05236030", "4--- ..76 5--- 4-..", "..24 7--- 6-4- 3---", "chime"),
    "woods": (45, 70, "minor", "05360254", ".24- 8-7- 6--- .34-", "2--1 0-.. 5-4- 1---", "echo"),
    "canopy": (45, 56, "dark", "01053610", "0--- .... 1-4- 3---", "..67 4--- ..10 1---", "still"),
    "mire": (41, 58, "dark", "01043160", "..10 .4-- 1--- ....", "3--- .67- 4--- ..1-", "echo"),
    "stones": (48, 65, "minor", "05203564", "7--- 6-42 5--- ....", "2--3 4-7- 8-65 4---", "still"),
    "river": (55, 78, "folk", "03635014", ".42- 1-02 3-54 2-..", "7-46 5-32 1--2 4---", "chime"),
    "hearth": (48, 72, "major", "05340134", "2-1- 0--2 4-52 3---", "5-4- 2-1- 0--- ....", "rocking"),
    "tavern": (50, 114, "dorian", "03603640", "0245 7-64 3453 2-10", "42.4 7654 3-12 0--.", "dance"),
    "market": (53, 102, "folk", "03063540", "2.42 5-43 2.10 1-..", "4-56 7.54 3-21 0---", "dance"),
    "cemetery": (46, 54, "minor", "05320540", "4--- .... 3--- 2---", "1--- 0--- .... ..24", "still"),
    "danger": (38, 86, "dark", "00100510", "0... 1... 0... ....", "4--- ..31 0... ....", "pulse"),
    "battle": (50, 132, "minor", "00563054", "0474 8764 5-32 1-24", "7-97 6543 24.5 4-10", "toccata"),
    "hunt": (45, 148, "dark", "01063010", "0.04 10.1 3.34 1-0.", "7874 6-31 4041 0-..", "toccata"),
    "fallen": (50, 52, "minor", "0530", "7--6 4-32 1--- 0---", ".... .... .... ....", "still"),
    "farewell": (46, 60, "minor", "05360240", "4--- 5-42 3--- .210", "2-34 7--- 1--- 0---", "chime"),
    "spring": (55, 90, "major", "03540314", "024- 5-42 3-21 0-..", "4-57 8-75 4-32 1---", "arpeggio"),
    "summer": (52, 94, "folk", "03603460", "4--5 7-64 2-02 3---", ".234 5-43 1-21 0---", "rocking"),
    "autumn": (48, 76, "minor", "05632540", "7-65 4--- 3-42 1-..", ".123 5-43 2-10 4---", "echo"),
    "winter": (47, 60, "minor", "03520640", "7--- ..46 5--- 2-..", "4--- ..32 1--- 0---", "chime"),
}


# Degrees relative to the bass. Each entry is (beat, offset, dynamic, pedal length).
LEFT = {
    "arpeggio": [(0,-7,.45,3.8), (.62,-3,.29,2.95), (1.45,2,.32,2.2), (2.6,4,.28,1.1)],
    "chime": [(0,-7,.35,3.9), (.08,0,.26,3.75), (2.5,4,.22,1.5)],
    "echo": [(0,-7,.41,3.7), (1.5,0,.29,2.2), (1.59,2,.25,2.1)],
    "still": [(0,-7,.36,4), (.12,-3,.28,3.7)],
    "rocking": [(0,-7,.43,2), (.7,0,.33,1.2), (2,-3,.36,1.9), (2.66,2,.3,1.2)],
    "dance": [(0,-7,.59,.65), (1,0,.34,.36), (1,2,.36,.34),
              (2,-3,.49,.59), (3,0,.28,.4), (3,4,.32,.38)],
    "pulse": [(0,0,.51,.48), (.73,4,.29,.45), (2.5,0,.4,.59)],
    "toccata": [(0,-7,.81,.39), (.5,0,.41,.25), (1,4,.45,.28), (1.5,0,.55,.3),
                (2,-7,.71,.42), (2.75,-3,.49,.28), (3,0,.65,.25), (3.5,4,.46,.32)],
}


def render(name, tonic, bpm, mode, roots, verse, answer, pattern):
    bar = round(240*RATE/bpm)
    bars = {"fallen": 4, "farewell": 8}.get(name, 32)
    looping = bars == 32
    mix = np.zeros((bars*bar, 2), dtype=np.float32)
    random = np.random.default_rng(tonic*100+bpm)
    fast = pattern in ("dance", "toccata", "pulse")
    melody = (verse+answer).replace(" ", "")
    # Carry the two hands through the same breaths, then stagger the fingers.
    starts = np.arange(bars+1)*bar/RATE
    starts[1:-1] += np.sin(np.arange(1, bars)*np.pi/4)*(.04 if fast else .14)
    starts[1:-1] += random.normal(0, .014 if fast else .032, bars-1)

    for i in range(bars):
        section, measure = divmod(i, 8)
        seconds = (starts[i+1]-starts[i])/4
        bass = int(roots[measure])
        if bass > 4:
            bass -= 7
        contour = [1, .84, 1.08, .74][section] * (.92+.11*np.sin(measure*.92))

        def play(beat, degree, weight, hold):
            midi = tonic+12*(degree//7)+MODES[mode][degree%7]
            when = starts[i]+beat*seconds+random.normal(0, .009 if fast else .019)
            velocity = weight*contour*random.uniform(.91, 1.08)
            # Refresh the pedal with the harmony. The faster figures need
            # clear space between notes, especially in the bass.
            pedal_up = None
            if not fast:
                pedal_up = starts[i+1] - .07
                if pattern == "rocking" and beat < 2:
                    pedal_up = starts[i] + 1.94*seconds
            strike(mix, max(.012, when), midi, velocity, seconds*hold, looping, pedal_up)

        if not (section == 1 and measure in [0, 3, 7] and not fast):
            for beat, offset, weight, hold in LEFT[pattern]:
                if section == 3 and beat > 1 and measure%2:
                    continue
                if not fast and measure in [3, 7] and beat > .5:
                    continue
                if pattern == "arpeggio" and measure%2 and offset > 0:
                    offset += 2
                play(beat, bass+offset, weight, hold)
        if section == 2 and measure%2 == 0:
            # A quietly rolled sixth or ninth below the return of the melody.
            play(.06, bass, .34, 3.8)
            play(.13, bass+5, .28, 3.6)
        if section == 1 and measure in (2, 6):
            continue
        for beat in range(4):
            j = measure*4+beat
            if not melody[j].isdigit():
                continue
            degree = int(melody[j])+7
            length = 1
            while j+length < len(melody) and melody[j+length] == "-":
                length += 1
            if section == 1:
                degree += 7 if measure < 4 else -2
            if section == 3 and measure >= 4:
                degree -= 7
            weight = (.82 if fast else .67) * (1 if beat in [0, 2] else .89)
            delay = .14 if pattern == "dance" and beat%2 else 0
            if pattern in ("arpeggio", "rocking", "echo", "chime"):
                # Give each line its own pickups, hesitations and answering grace notes.
                if beat == 3 and measure in [0, 3, 5]:
                    delay = .5
                elif beat == 2 and measure in [1, 4, 6]:
                    delay = -.37
                if section == 2 and beat == 1:
                    play(.81, degree-1, weight*.48, .21)
            play(beat+delay, degree, weight, length*(.69 if fast else 1.13))
            if section == 2 and (length > 1 or beat == 0):
                play(beat+.035, degree-2, weight*.62, length*.92)
            if pattern == "toccata" and beat in (0, 2):
                play(beat+.018, degree-7, weight*.65, .5)
            if length >= 2 and section in (1, 2) and beat < 3:
                play(beat+.77, degree+1, .35, .29)
                play(beat+1.12, degree, .41, .67)
        if measure == 7 and section in (0, 2):
            for j, offset in enumerate([4, 7, 9]):
                play(2.5+j*.43, bass+offset, .34+j*.058, 1.1)
    room(mix, looping, .28 if fast else .41)
    if not looping:
        mix[-3*RATE:] *= np.linspace(1, 0, 3*RATE)[:, None]
    with sf.SoundFile(OUT / (name+".ogg"), "w", RATE, 2) as stream:
        for start in range(0, len(mix), 8192):
            stream.write(mix[start:start+8192])
    print(name, round(len(mix)/RATE, 1), flush=True)


if __name__ == "__main__":
    for track, score in SCORES.items():
        render(track, *score)
