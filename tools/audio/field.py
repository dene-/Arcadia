"""Loose variations on Arcadia's own field themes, for the exploration scheduler."""
import numpy as np
from piano import strike, room
import soundfile as sf

from score import MODES, OUT, RATE, SCORES

FIELDS = ("woods", "canopy", "mire", "stones", "river", "spring", "summer", "autumn", "winter")


def phrase(name, variation):
    tonic, bpm, mode, _, verse, reply, _ = SCORES[name]
    random = np.random.default_rng(2160 + 17*FIELDS.index(name) + variation)
    line = [int(c) for c in (reply if variation == 1 else verse) if c.isdigit()]
    if variation == 2:
        line = line[::-1]
    start = .12
    notes = []
    for i, degree in enumerate(line[:8]):
        pitch = degree + (0 if variation == 2 else 7)
        if i in (0, 4):
            notes.append((start, pitch-7, .29))
            start += random.uniform(.05, .26)
        # Shape one breath across the line. Leave the last few notes lighter.
        arc = np.sin(np.pi*(i+1)/(min(8, len(line))+1))
        notes.append((start, pitch, random.uniform(.39, .55)+.18*arc))
        pause = 2.4 if i == 2 else random.choice([.42, .61, .94, 1.32])
        start += pause*60/bpm
    out = np.zeros((int((start+6)*RATE), 2))
    for when, degree, gain in notes:
        midi = tonic+12*(degree//7)+MODES[mode][degree%7]
        pedal_up = next((time-.06 for time, _, _ in notes if time > when+1.6), start+2)
        strike(out, when, midi, gain, random.uniform(.65, 1.55), False, pedal_up)
    room(out, False, .46)
    # Leave acoustic space for the environment even on sustained, exposed notes.
    out *= min(1., .086/out.std())
    sf.write(OUT / f"field_{name}{variation}.ogg", out, RATE)


if __name__ == "__main__":
    for field in FIELDS:
        for variant in range(3):
            phrase(field, variant)
