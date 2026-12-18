"""Decode the entire bank and check peaks, duration, silence and loop joins."""
from score import OUT, RATE, SCORES
from field import FIELDS
import soundfile as sf
import numpy as np

total = 0
phrases = {f"field_{name}{take}" for name in FIELDS for take in range(3)}
for name in set(SCORES) | phrases:
    assert (OUT / f"{name}.ogg").is_file(), name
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
    if path.stem in phrases:
        assert 5 < duration < 30 and rate == RATE and a.ndim == 2, path
        total += duration
    if path.suffix == ".ogg":
        jump = np.max(abs(a[-1]-a[0]))
        assert jump <= .1, (path, jump)
print(len(files), "files,", round(total, 1), "seconds of music")
