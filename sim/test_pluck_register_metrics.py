"""Checks the measurement math with independent synthetic signals."""
import importlib.util
import math
import unittest
from pathlib import Path

import numpy as np

spec = importlib.util.spec_from_file_location(
    "measure", Path(__file__).resolve().parents[1] / "tools/measure_pluck_registers.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


class RegisterMetrics(unittest.TestCase):
    def test_rms_removes_dc_and_scales(self):
        x = np.tile(np.array([-100., 100.]), 1000)
        self.assertAlmostEqual(m.ac_rms(x + 1234), 100)
        self.assertAlmostEqual(m.db(m.ac_rms(x*2))-m.db(m.ac_rms(x)), 20*math.log10(2))

    def test_peak_reference_convention(self):
        self.assertAlmostEqual(m.db(32768), 0)
        self.assertAlmostEqual(m.db(32768/math.sqrt(2)), -3.0102999566)

    def test_sliding_rms_matches_direct_windows(self):
        x = np.random.default_rng(20).integers(-2000, 2000, 20000).astype(np.int16)
        t, rms = m.envelope(x)
        width, hop = round(.05*m.FS), round(.01*m.FS)
        expected = [np.std(x[start:start+width].astype(float))
                    for start in range(0, len(x)-width+1, hop)]
        np.testing.assert_allclose(rms, expected, rtol=1e-12)
        self.assertAlmostEqual(t[0], width/2/m.FS)

    def test_isolated_dip_does_not_count_as_decay(self):
        t = np.arange(10)*.01
        rms = np.array([100,100,1,100,100,1,1,1,1,1])
        self.assertEqual(m.crossing(t, rms, 100, 0, 20), .05)
        self.assertIsNone(m.crossing(t, rms, 100, 0, 60))

    def test_exponential_decay_crossings(self):
        # Amplitude falls by exactly 20dB per 0.5s. Window averaging changes
        # the effective reference time slightly; allow two 10ms hops.
        t = np.arange(round(2*m.FS))/m.FS
        x = 12000*np.sin(2*np.pi*1000*t)*np.exp(-math.log(10)*t/.5)
        data = np.column_stack([x,x]).astype(np.int16)
        row, _, _ = m.metrics(data, 0)
        self.assertTrue(.42 < row["held_drop20_from_120ms_s"] < .49)
        self.assertTrue(.67 < row["held_drop30_from_120ms_s"] < .74)


if __name__ == "__main__":
    unittest.main()
