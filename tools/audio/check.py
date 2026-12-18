"""Decode the entire bank and check peaks, duration, silence and loop joins."""
from score import OUT, RATE, SCORES
import soundfile as sf
import numpy as np

total = 0
files = sorted(p for p in OUT.iterdir() if p.suffix in (".ogg", ".wav"))
for path in files:
    a, rate = sf.read(path, dtype="float32")
    duration = len(a)/rate
    peak = np.max(abs(a))
    assert np.isfinite(a).all() and .04 < peak < 1 and np.std(a) > .005, (path, peak)
    if path.stem in SCORES:
        bars = {"fallen": 4, "farewell": 8}.get(path.stem, 32)
        assert rate == RATE and len(a) == bars*round(240*RATE/SCORES[path.stem][1]), path
        total += duration
    if path.suffix == ".ogg":
        jump = np.max(abs(a[-1]-a[0]))
        if jump > .1:
            print("Join", path.name, jump)
print(len(files), "files,", round(total, 1), "seconds of music")
