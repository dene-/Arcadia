"""Regression checks on the piano signal, independent of the encoded tracks."""
import unittest

import numpy as np

from piano import RATE, strike, strings


class PianoTest(unittest.TestCase):
    def test_stronger_strike_brightens_the_same_key(self):
        for midi in (40, 60, 76):
            expected = 440*2**((midi-69)/12)
            brightness = []
            peaks = []
            for layer in (1, 4):
                note = strings(midi, layer)[:RATE]
                self.assertTrue(np.isfinite(note).all())
                energy = abs(np.fft.rfft(note))**2
                fundamental = np.arange(round(.96*expected), round(1.04*expected)+1)
                peak = fundamental[energy[fundamental].argmax()]
                # Allow deliberate stretch tuning, plus half an FFT bin of rounding.
                stretched = expected*2**(.000008*(midi-60)**3/12)
                self.assertLess(abs(peak-stretched), .6)
                peaks.append(peak)
                brightness.append(energy[round(expected*3.5):].sum()/energy.sum())
            self.assertEqual(peaks[0], peaks[1])
            self.assertGreater(brightness[1], brightness[0])

    def test_pedal_holds_then_releases_without_changing_the_attack(self):
        dry = np.zeros((3*RATE, 2))
        wet = np.zeros_like(dry)
        strike(dry, 0, 60, .6, .25, False)
        strike(wet, 0, 60, .6, .25, False, 1.5)
        np.testing.assert_array_equal(dry[:RATE//4], wet[:RATE//4])
        self.assertGreater(wet[RATE:RATE+500].std(), .001)
        self.assertLess(dry[RATE:].std(), .0001)
        self.assertLess(wet[-RATE//4:].std(), .0001)

    def test_loop_tail_matches_uninterrupted_note(self):
        ref = np.zeros((5*RATE, 2))
        wrap = np.zeros_like(ref)
        strike(ref, 0, 53, .42, 1.2, False)
        strike(wrap, 4.5, 53, .42, 1.2, True)
        np.testing.assert_array_equal(np.roll(wrap, RATE//2, axis=0), ref)


if __name__ == "__main__":
    unittest.main()
