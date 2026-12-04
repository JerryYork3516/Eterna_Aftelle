"""Causal calibration admission and invalidation for the isolated replay."""
from dataclasses import dataclass
import hashlib
import json

import numpy as np

MODEL_SHA = 'a4115054d837128d554067ae4e1b9f2ec40a6d2207c36890001f93385a5646a5'
RATE = 32000
HOP = 128
WINDOW = 2048
SHIFTS = np.arange(-256, 257, 16)
MIN_SHIFT = 64
MIN_ECHO_RMS = 150
MIN_IMPROVEMENT = .80
CONFIRM_WINDOWS = 4


def rms(x):
    return float(np.sqrt(np.mean(np.asarray(x, dtype='f8') ** 2)))


def digest(data):
    return hashlib.sha256(data).hexdigest()


def render_prediction(ref, taps, indices):
    ref = np.asarray(ref,dtype='f8')
    prediction = np.zeros(indices.shape, dtype='f8')
    for lag, weight in taps:
        read = indices - lag
        if np.any(read >= len(ref)):
            raise ValueError('A calibration predictor requested unissued render')
        prediction += weight * np.where(read >= 0, ref[np.maximum(0, read)], 0.0)
    return prediction


@dataclass(frozen=True)
class Profile:
    digest: str
    taps: tuple


def admit(model_file, pairs, independent_pair):
    payload = model_file.read_bytes()
    identity = digest(payload)
    if identity != MODEL_SHA:
        return None, 'MODEL_DIGEST_MISMATCH'
    model = json.loads(payload)
    for name, expected in model['calibration_pair_sha256'].items():
        if digest((pairs / name).read_bytes()) != expected:
            return None, 'CALIBRATION_SOURCE_MISMATCH'
    taps = tuple((int(lag), float(weight)) for lag, weight in model['taps'].items())
    far, mic = (np.fromfile(independent_pair / n, '<f4').astype('f8')
                for n in ('render.f32','mic.f32'))
    if far.shape != mic.shape or len(far) < WINDOW or rms(mic) < 100:
        return None, 'INSUFFICIENT_VALIDATION_AUDIO'
    error = rms(mic - render_prediction(far,taps,np.arange(len(far))))
    if not np.isfinite(error) or error > 1:
        return None, 'PLAYBACK_MICROPHONE_MISMATCH'
    return Profile(identity,taps), 'INDEPENDENT_PLAYBACK_MIC_CALIBRATION_MATCH'


class CalibrationGate:
    def __init__(self):
        self.state = 'UNCALIBRATED'
        self.profile = None
        self.next_window_end = WINDOW
        self.match_count = 0
        self.previous_shift = None
        self.transitions = []

    def enable(self, profile, reason):
        if self.state != 'UNCALIBRATED' or profile is None:
            return False
        self.profile = profile
        self.state = 'VALID'
        self.transitions.append({'state':self.state,'reason':reason,'capture_time_samples':0})
        return True

    def invalidate(self, reason, time, evidence_end=None, shift=None):
        if self.state != 'VALID':
            return False
        self.profile = None
        self.previous_shift = None
        self.match_count = 0
        self.state = 'INVALID'
        self.transitions.append({'state':self.state,'reason':reason,'capture_time_samples':time,
                                 'evidence_end_samples':evidence_end,'detected_shift_samples':shift})
        return True

    def observe(self, mic, render):
        if self.state != 'VALID':
            return False
        while self.next_window_end <= len(mic):
            end = self.next_window_end
            self.next_window_end += HOP
            selected = self._evidence(mic,render,end)
            if self._confirm(selected):
                return self.invalidate('PERSISTENT_REFERENCE_PATH_SHIFT',len(mic),end,selected)
        return False

    def _evidence(self, mic, render, end):
        start = end - WINDOW
        if not len(render) or end - 1 - min(lag for lag,_ in self.profile.taps) + 256 >= len(render):
            return None
        shifts = np.arange(start,end)[None,:] - SHIFTS[:,None]
        predictions = render_prediction(render,self.profile.taps,shifts)
        nominal = len(SHIFTS)//2
        power = float(np.mean(predictions[nominal] ** 2))
        if power < MIN_ECHO_RMS**2:
            return None
        cost = np.mean((mic[start:end] - predictions) ** 2, axis=1)
        winner = int(np.argmin(cost))
        shift = int(SHIFTS[winner])
        if abs(shift) >= MIN_SHIFT and (cost[nominal]-cost[winner])/power >= MIN_IMPROVEMENT:
            return shift
        return None

    def _confirm(self, shift):
        if shift is None:
            self.previous_shift, self.match_count = None,0
        elif self.previous_shift is None or abs(shift-self.previous_shift)>16:
            self.previous_shift, self.match_count = shift,1
        else:
            self.match_count += 1
        return self.match_count >= CONFIRM_WINDOWS
