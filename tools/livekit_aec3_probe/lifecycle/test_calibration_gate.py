import tempfile
import unittest
from pathlib import Path

import numpy as np

from calibration_gate import CalibrationGate, Profile, admit, render_prediction


class GateTests(unittest.TestCase):
    def setUp(self):
        self.profile=Profile('calibration-fixture',((2240,.5),(2971,.2)))
        rng=np.random.default_rng(871)
        self.render=rng.normal(0,2000,32000)
        self.clock=np.arange(len(self.render))
        self.nominal=render_prediction(self.render,self.profile.taps,self.clock)

    def feed(self,gate,mic):
        for end in range(320,len(mic)+1,320):
            if gate.observe(mic[:end],self.render[:end-320]):
                return end
        return None

    def test_cold_start_never_uses_a_model(self):
        gate=CalibrationGate()
        self.assertFalse(gate.enable(None,'NO_CALIBRATION'))
        self.assertIsNone(self.feed(gate,self.nominal))
        self.assertEqual(gate.state,'UNCALIBRATED')
        self.assertIsNone(gate.profile)

    def test_identity_failure_is_rejected_before_witness_access(self):
        with tempfile.TemporaryDirectory() as directory:
            root=Path(directory)
            model=root/'unrecognized.json'
            model.write_text('{}')
            self.assertEqual(admit(model,root,root),(None,'MODEL_DIGEST_MISMATCH'))

    def test_validated_pure_playback_control_stays_valid(self):
        gate=CalibrationGate()
        self.assertTrue(gate.enable(self.profile,'TEST_VALID'))
        self.assertIsNone(self.feed(gate,self.nominal))
        self.assertEqual(gate.state,'VALID')

    def test_positive_shift_in_pure_playback_control(self):
        gate=CalibrationGate()
        gate.enable(self.profile,'TEST_VALID')
        change=16000
        changed=self.nominal.copy()
        changed[change:]=self.nominal[change-160:-160]
        detected=self.feed(gate,changed)
        self.assertIsNotNone(detected)
        self.assertGreater(detected,change)
        self.assertEqual(gate.transitions[-1]['detected_shift_samples'],160)
        self.assertEqual(gate.state,'INVALID')
        self.assertIsNone(gate.profile)

    def test_cancel_clears_history_and_blocks_reuse(self):
        gate=CalibrationGate()
        gate.enable(self.profile,'TEST_VALID')
        gate.observe(self.nominal[:8000],self.render[:7680])
        self.assertTrue(gate.invalidate('CANCEL',8000))
        self.assertIsNone(gate.profile)
        self.assertIsNone(gate.previous_shift)
        self.assertEqual(gate.match_count,0)
        self.assertFalse(gate.enable(self.profile,'TEST_REUSED'))
        self.assertFalse(gate.observe(self.nominal,self.render))
        self.assertEqual(len(gate.transitions),2)


if __name__=='__main__':
    unittest.main()
