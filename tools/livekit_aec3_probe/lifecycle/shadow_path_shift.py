"""Score a passive, causal reference-coherence detector on archived PCM."""
import argparse
import json
from pathlib import Path
import wave

import numpy as np
from scipy.signal.windows import dpss

from attribute_false_invalidation import GATE_HASH, publication_schedule
from calibration_gate import (CalibrationGate, MIN_ECHO_RMS, MIN_SHIFT, RATE,
                              SHIFTS, WINDOW, admit, digest, render_prediction, rms)
from run_lifecycle import FRAME, INPUT_HASHES

SPECTRAL_AGREEMENT = 0.80
REFERENCE_POWER_FRACTION = 0.01
MIN_BINS_PER_BAND = 3
SHIFT_TOLERANCE = 16
DETECTION_BUDGET_MS = 202
PATH_CHANGE_SAMPLES = RATE * 5 // 1000
BANDS_HZ = ((250, 750), (750, 1500), (1500, 3200))
TAPERS = dpss(WINDOW, 2.5, Kmax=4, sym=False)
FREQUENCIES = np.fft.rfftfreq(WINDOW, 1 / RATE)
PHASE = np.exp(2j * np.pi * SHIFTS[:, None] * FREQUENCIES / RATE)


def evidence(mic, nominal):
    row = {'state': 'UNOBSERVABLE', 'shift_samples': None, 'qualified_bins': []}
    if rms(nominal) < MIN_ECHO_RMS:
        return row | {'reason': 'REFERENCE_TOO_QUIET'}
    observed = np.fft.rfft(TAPERS * mic, axis=1)
    reference = np.fft.rfft(TAPERS * nominal, axis=1)
    cross = np.sum(observed * reference.conj(), axis=0)
    ref_power = np.sum(abs(reference)**2, axis=0)
    power_product = ref_power * np.sum(abs(observed)**2, axis=0)
    coherence = np.divide(abs(cross)**2, power_product, out=np.zeros_like(ref_power),
                          where=power_product > 0)
    excited = ref_power >= REFERENCE_POWER_FRACTION * np.max(ref_power)
    scores = []
    for low, high in BANDS_HZ:
        valid = excited & (coherence >= SPECTRAL_AGREEMENT) & (FREQUENCIES >= low) & (FREQUENCIES < high)
        row['qualified_bins'].append(int(np.count_nonzero(valid)))
        if row['qualified_bins'][-1] >= MIN_BINS_PER_BAND:
            phase = cross[valid] / abs(cross[valid])
            scores.append(np.mean((PHASE[:, valid] * phase).real, axis=1))
    if len(scores) != len(BANDS_HZ):
        return row | {'reason': 'INSUFFICIENT_COHERENT_BANDS'}
    # Each band must support the same delay candidate.
    worst_band = np.min(scores, axis=0)
    plausible = worst_band >= SPECTRAL_AGREEMENT
    stable = abs(SHIFTS) < MIN_SHIFT
    if not plausible.any() or ((plausible & stable).any() and (plausible & ~stable).any()):
        return row | {'reason': 'AMBIGUOUS_PHASE_DELAY', 'best_band_floor': float(max(worst_band))}
    winner = int(np.argmax(worst_band))
    shift = int(SHIFTS[winner])
    return row | {'state': 'VALID' if stable[winner] else 'CANDIDATE', 'reason': 'BANDS_AGREE',
                  'shift_samples': shift, 'best_band_floor': float(worst_band[winner])}


def observe(mic, render, schedule, profile):
    prior = None
    rows = []
    for capture_end, render_end in schedule:
        end = (len(rows) + 1) * WINDOW
        if end > capture_end:
            continue
        start = end - WINDOW
        if end - 1 - min(lag for lag, _ in profile.taps) >= render_end or render_end == 0:
            row = {'state': 'UNOBSERVABLE', 'reason': 'REFERENCE_NOT_DELIVERED', 'shift_samples': None}
        else:
            nominal = render_prediction(render[:render_end], profile.taps, np.arange(start, end))
            row = evidence(mic[start:end], nominal)
        shift = row['shift_samples'] if row['state'] == 'CANDIDATE' else None
        if shift is not None and prior is not None and abs(shift - prior) <= SHIFT_TOLERANCE:
            row['state'] = 'INVALID'
        prior = shift
        rows.append(row | {'samples': [start, end], 'capture_end': capture_end, 'render_end': render_end})
    assert len(rows) == len(mic) // WINDOW
    return rows


def first_legacy_invalid(mic, render, schedule, profile):
    legacy = CalibrationGate()
    legacy.enable(profile, 'SHADOW_BASELINE')
    for capture_end, render_end in schedule:
        if legacy.observe(mic[:capture_end], render[:render_end]):
            return legacy.transitions[-1]
    return None


def near_pcm(path, total_samples, onset):
    with wave.open(str(path), 'rb') as file:
        if (file.getframerate(), file.getnchannels(), file.getsampwidth()) != (RATE, 1, 2):
            raise ValueError(f'{path.name} must be 32 kHz mono PCM16')
        samples = np.frombuffer(file.readframes(file.getnframes()), '<i2').astype('f8')
    if len(samples) < 128 or not np.any(samples):
        raise ValueError(f'{path.name} contains no usable synthetic speech')
    peak = float(np.max(abs(samples)))
    hops = samples[:len(samples)//128*128].reshape(-1, 128)
    start = 128 * int(np.flatnonzero(np.mean(hops**2, axis=1) >= (0.01 * peak)**2)[0])
    samples = samples[start:start + total_samples - onset] * (14000 / peak)
    dry = np.zeros(total_samples, '<f4')
    dry[onset:onset + len(samples)] = samples
    return dry


def score(name, mic, render, schedule, profile, change=None):
    rows = observe(mic, render, schedule, profile)
    hit = next((row for row in rows if row['state'] == 'INVALID'), None)
    detected_at = hit['capture_end'] if hit else None
    latency = 1000 * (detected_at - change) / RATE if hit and change is not None else None
    false_stop = hit is not None and (change is None or detected_at <= change)
    correct_and_on_time = (hit is not None and latency is not None and 0 < latency <= DETECTION_BUDGET_MS
                           and abs(hit['shift_samples'] - PATH_CHANGE_SAMPLES) <= SHIFT_TOLERANCE
                           and hit['samples'][0] - WINDOW >= change)
    return {'case': name, 'capture_sha256': digest(mic.tobytes()), 'change_sample_for_scoring': change,
            'legacy_first_invalid': first_legacy_invalid(mic, render, schedule, profile),
            'shadow_first_invalid': hit, 'false_stop': false_stop, 'detection_latency_ms': latency,
            'miss_within_budget': change is not None and not correct_and_on_time,
            'window_counts': {state: sum(row['state'] == state for row in rows)
                              for state in ('VALID', 'UNOBSERVABLE', 'CANDIDATE', 'INVALID')},
            'windows': rows}


def run(base, calibration, voices):
    assert digest(Path(__file__).with_name('calibration_gate.py').read_bytes()) == GATE_HASH
    for name, expected in INPUT_HASHES.items():
        if digest((base / name).read_bytes()) != expected:
            raise ValueError(f'Fixed input hash mismatch for {name}')
    profile, reason = admit(calibration / 'model.json', calibration / 'fit', calibration / 'validate-same')
    if profile is None:
        raise ValueError(reason)
    capture, render, dry, echo = (np.fromfile(base / f'{name}.f32', '<f4')
                                  for name in ('capture', 'render', 'dry', 'echo'))
    order = np.fromfile(base / 'order.u32', '<u4').reshape(-1, 2)
    schedule = list(publication_schedule(iter(order), FRAME, len(capture)))
    baseline = score('A-original', capture, render, schedule, profile)
    assert baseline['legacy_first_invalid']['capture_time_samples'] == 72000
    assert baseline['legacy_first_invalid']['detected_shift_samples'] == -208
    assert all(row['state'] == 'UNOBSERVABLE' for row in observe(
        capture, np.zeros_like(render), schedule, profile))
    results = [baseline]
    voice_hashes = {}
    for index, change_ms in enumerate((3200, 3221, 3243), start=1):
        change = change_ms * RATE // 1000
        stop = change + DETECTION_BUDGET_MS * RATE // 1000
        voice_file = voices / f'{index}.wav'
        near = near_pcm(voice_file, len(capture), int(np.flatnonzero(dry)[0]))
        voice_hashes[str(index)] = {'wav': digest(voice_file.read_bytes()), 'dry': digest(near.tobytes())}
        shifted_echo = echo.copy()
        shifted_echo[change:] = echo[change-PATH_CHANGE_SAMPLES:-PATH_CHANGE_SAMPLES]
        if min(rms(source[change:stop]) for source in (near, echo, shifted_echo)) < MIN_ECHO_RMS:
            raise ValueError(f'Test fixture {index} lacks double-talk energy during the scoring interval')
        stable = (near.astype('f8') + echo).astype('<f4')
        changed = (near.astype('f8') + shifted_echo).astype('<f4')
        assert np.array_equal(stable[:change], changed[:change])
        stable_score = score(f'B-{index}', stable, render, schedule, profile)
        changed_score = score(f'C-{index}', changed, render, schedule, profile, change)
        assert [row for row in stable_score['windows'] if row['capture_end'] <= change] == [
            row for row in changed_score['windows'] if row['capture_end'] <= change]
        results.extend((stable_score, changed_score))
    if len({identity['dry'] for identity in voice_hashes.values()}) != len(voice_hashes):
        raise ValueError('Independent near-end fixtures must differ in their PCM')
    return {'schema_version': 1, 'fixed_fixture_sha256': INPUT_HASHES, 'voice_sha256': voice_hashes,
            'model_sha256': profile.digest, 'configuration': 'Debug', 'device_runs': 0,
            'calibration_switches': 0, 'detection_budget_ms': DETECTION_BUDGET_MS,
            'verdict': 'FAIL' if any(r['false_stop'] or r['miss_within_budget'] for r in results) else 'PASS',
            'cases': results}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('configuration', choices=('Debug', 'Release'))
    for name in ('base', 'calibration', 'voices', 'output'):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    if args.configuration != 'Debug':
        parser.error('Release excludes the calibration shadow experiment')
    result = run(args.base, args.calibration, args.voices)
    with args.output.open('x') as output:
        json.dump(result, output, indent=2, allow_nan=False)
        output.write('\n')
    return 0 if result['verdict'] == 'PASS' else 1


if __name__ == '__main__':
    raise SystemExit(main())
