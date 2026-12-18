"""Regression checks on the piano signal, independent of the encoded tracks."""
import unittest

import numpy as np

from piano import RATE, coupled_modes, mobility, room, scale, strike, strings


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
        # The hammer is unchanged. The open harp joins in before key release.
        contact = int(.008*RATE)
        np.testing.assert_allclose(dry[:contact], wet[:contact], atol=1e-6)
        ringing = slice(RATE//10, RATE//4)
        self.assertGreater((wet[ringing]-dry[ringing]).std(), .01)
        self.assertGreater(wet[RATE:RATE+500].std(), .001)
        self.assertLess(dry[RATE:].std(), .0001)
        self.assertLess(wet[-RATE//4:].std(), .0001)

    def test_unison_modes_exchange_energy_and_decay(self):
        for midi, count in [(27, 1), (40, 2), (60, 3), (87, 3)]:
            hz, stiffness, mass, strings_per_key = scale(midi)
            self.assertEqual(strings_per_key, count)
            self.assertGreater(stiffness, 0)
            self.assertGreater(mass, 0)
            for harmonic in (1, 2, 5):
                freq = hz*harmonic
                load = mobility(np.array([freq]))[0]
                poles, residues = coupled_modes(midi, freq, load, harmonic)
                self.assertEqual(len(poles), count)
                self.assertTrue(np.all(poles.real < 0))
                self.assertAlmostEqual(abs(residues.sum()-1), 0)
                if count > 1:
                    self.assertGreater(np.ptp(poles.real), .01)

    def test_velocity_crosses_layer_boundaries_continuously(self):
        for velocity in (.4, .5, .6):
            a = np.zeros((2*RATE, 2))
            b = np.zeros_like(a)
            strike(a, 0, 60, velocity-.0001, .4, False)
            strike(b, 0, 60, velocity+.0001, .4, False)
            self.assertLess((a-b).std(), .005*a.std())

    def test_held_key_keeps_ringing_after_pedal_lift(self):
        dry = np.zeros((3*RATE, 2))
        wet = np.zeros_like(dry)
        strike(dry, 0, 57, .54, 1.5, False)
        strike(wet, 0, 57, .54, 1.5, False, .35)
        self.assertGreater(wet[RATE:RATE+500].std(), .01)
        np.testing.assert_allclose(dry[RATE:RATE+500], wet[RATE:RATE+500], atol=1e-5)

    def test_soft_notes_keep_a_dark_attack_and_audible_stereo_tail(self):
        for midi in (57, 62, 67, 76):
            audio = np.zeros((5*RATE, 2))
            strike(audio, 0, midi, .54, 1.1, False, 2.1)
            room(audio, False, .46)
            attack = audio[:RATE//4]
            energy = (abs(np.fft.rfft(attack, axis=0))**2).sum(axis=1)
            # Guard against the previous bright 3 kHz peak and excessive dulling.
            brilliance = energy[500:1000].sum()/energy.sum()
            self.assertLess(brilliance, .002)
            self.assertGreater(brilliance, .00001)
            self.assertLess(np.corrcoef(attack.T)[0, 1], .75)
            self.assertGreater(attack.mean(axis=1).std(), .45*attack.std())
            tail = audio[3*RATE:4*RATE].std()/attack.std()
            self.assertTrue(.005 < tail < .06)

    def test_loop_tail_matches_uninterrupted_note(self):
        ref = np.zeros((5*RATE, 2))
        wrap = np.zeros_like(ref)
        strike(ref, 0, 53, .42, 1.2, False)
        strike(wrap, 4.5, 53, .42, 1.2, True)
        np.testing.assert_array_equal(np.roll(wrap, RATE//2, axis=0), ref)


if __name__ == "__main__":
    unittest.main()
