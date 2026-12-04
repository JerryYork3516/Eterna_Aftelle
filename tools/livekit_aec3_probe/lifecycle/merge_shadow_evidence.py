"""Evaluate one frozen temporal merge of prior shadow evidence."""
import json
from pathlib import Path
import sys
from unittest.mock import patch

import numpy as np

import shadow_path_shift as frozen

RATE = frozen.RATE
WINDOW = frozen.WINDOW
THRESHOLD = frozen.SPECTRAL_AGREEMENT
BUDGET = frozen.DETECTION_BUDGET_MS
HISTORY = BUDGET * RATE // (1000 * WINDOW)
SHAPES = (len(frozen.BANDS_HZ), len(frozen.SHIFTS))
STABLE = abs(frozen.SHIFTS) < frozen.MIN_SHIFT


def band_scores(mic, nominal):
    scores = np.full(SHAPES, np.nan)
    if frozen.rms(nominal) < frozen.MIN_ECHO_RMS:
        return scores
    observed = np.fft.rfft(frozen.TAPERS * mic, axis=1)
    reference = np.fft.rfft(frozen.TAPERS * nominal, axis=1)
    cross = np.sum(observed * reference.conj(), axis=0)
    power = np.sum(abs(reference)**2, axis=0)
    denominator = power * np.sum(abs(observed)**2, axis=0)
    coherence = np.divide(abs(cross)**2, denominator, out=np.zeros_like(power), where=denominator > 0)
    ready = (power >= frozen.REFERENCE_POWER_FRACTION * np.max(power)) & (coherence >= THRESHOLD)
    for band, (low, high) in enumerate(frozen.BANDS_HZ):
        valid = ready & (frozen.FREQUENCIES >= low) & (frozen.FREQUENCIES < high)
        if np.count_nonzero(valid) >= frozen.MIN_BINS_PER_BAND:
            phase = cross[valid] / abs(cross[valid])
            scores[band] = np.mean((frozen.PHASE[:, valid] * phase).real, axis=1)
    return scores


def combine(history):
    values = np.stack([scores for _, scores in history])
    counts = np.count_nonzero(np.isfinite(values[:, :, 0]), axis=0)
    row = {'state': 'UNOBSERVABLE', 'reason': 'MISSING_BAND', 'shift_samples': None,
           'windows_per_band': counts.tolist(), 'supporting_samples': []}
    if np.any(counts == 0):
        return row
    merged = np.nansum(values, axis=0) / counts[:, None]
    score = np.min(merged, axis=0)
    plausible = score >= THRESHOLD
    best = int(np.argmax(score))
    row.update({'best_shift_samples': int(frozen.SHIFTS[best]), 'best_band_floor': float(score[best])})
    if not np.any(plausible) or (np.any(plausible & STABLE) and np.any(plausible & ~STABLE)):
        return row | {'reason': 'AMBIGUOUS_OR_LOW_PHASE_AGREEMENT'}
    support = np.any(values >= THRESHOLD, axis=1)
    confirmed = plausible & (np.count_nonzero(support, axis=0) >= 2)
    if not np.any(confirmed):
        return row | {'reason': 'ONLY_ONE_SUPPORTING_WINDOW'}
    winner = int(np.argmax(np.where(confirmed, score, -np.inf)))
    intervals = [list(interval) for (interval, _), ok in zip(history, support[:, winner]) if ok]
    return row | {'state': 'VALID' if STABLE[winner] else 'INVALID', 'reason': 'MULTIWINDOW_AGREEMENT',
                  'shift_samples': int(frozen.SHIFTS[winner]), 'supporting_samples': intervals}


def observe(mic, render, schedule, profile):
    rows, history = [], []
    min_lag = min(lag for lag, _ in profile.taps)
    for capture_end, render_end in schedule:
        end = (len(rows) + 1) * WINDOW
        if end > capture_end:
            continue
        start = end - WINDOW
        scores = np.full(SHAPES, np.nan)
        if render_end and end - 1 - min_lag < render_end:
            nominal = frozen.render_prediction(render[:render_end], profile.taps, np.arange(start, end))
            scores = band_scores(mic[start:end], nominal)
        history.append(((start, end), scores))
        history = history[-HISTORY:]
        row = combine(history)
        assert all(a[0][1] == b[0][0] for a, b in zip(history, history[1:]))
        assert 0 <= capture_end - history[0][0][0] <= BUDGET * RATE // 1000
        rows.append(row | {'samples': [start, end], 'capture_end': capture_end, 'render_end': render_end,
                           'history_samples': [history[0][0][0], end]})
    assert len(rows) == len(mic) // WINDOW
    return rows


def score(name, mic, render, schedule, profile, change=None):
    rows = observe(mic, render, schedule, profile)
    hit = next((row for row in rows if row['state'] == 'INVALID'), None)
    when = hit['capture_end'] if hit else None
    latency = 1000 * (when - change) / RATE if hit and change is not None else None
    correct = (latency is not None and 0 < latency <= BUDGET
               and abs(hit['shift_samples'] - frozen.PATH_CHANGE_SAMPLES) <= frozen.SHIFT_TOLERANCE
               and sum(start >= change for start, _ in hit['supporting_samples']) >= 2)
    false_stop = hit is not None and (change is None or when <= change)
    return {'case': name, 'capture_sha256': frozen.digest(mic.tobytes()), 'change_sample_for_scoring': change,
            'legacy_first_invalid': frozen.first_legacy_invalid(mic, render, schedule, profile),
            'merged_first_invalid': hit, 'false_stop': false_stop, 'detection_latency_ms': latency,
            'miss_within_budget': change is not None and not correct, 'windows': rows}


def controls():
    generator = np.random.default_rng(1469)
    lag = frozen.PATH_CHANGE_SAMPLES
    x = generator.normal(0, 1000, 2 * WINDOW + lag)
    shifted = []
    stable = []
    for i in range(2):
        a, b = i * WINDOW, (i + 1) * WINDOW
        ref = x[a+lag:b+lag]
        shifted.append(((a, b), band_scores(x[a:b], ref)))
        stable.append(((a, b), band_scores(ref, ref)))
    assert combine(stable)['state'] == 'VALID'
    assert combine(shifted[:1])['state'] == 'UNOBSERVABLE'
    assert combine(shifted)['state'] == 'INVALID'
    assert combine(shifted)['shift_samples'] == lag
    # An eligible corresponding band in one window can complement another.
    # Construct orthogonal masks on already computed positive-control bands.
    shifted[0][1][2] = np.nan
    shifted[1][1][0] = np.nan
    assert combine(shifted)['state'] == 'INVALID'


def main():
    base, model, voices, output = map(Path, sys.argv[1:])
    controls()
    with patch.object(frozen, 'score', score), patch.object(frozen, 'observe', observe):
        result = frozen.run(base, model, voices)
    prior_bytes = (voices / 'result.json').read_bytes()
    assert frozen.digest(prior_bytes) == '29a174a05c922e77cfe748926c985c6340d24e9ef37cd366faf9a7c561543ca1'
    prior = json.loads(prior_bytes)
    for key in ('fixed_fixture_sha256', 'voice_sha256', 'model_sha256'):
        assert result[key] == prior[key]
    assert len(result['cases']) == len(prior['cases'])
    for reused, original in zip(result['cases'], prior['cases']):
        for key in ('capture_sha256', 'change_sample_for_scoring', 'legacy_first_invalid'):
            assert reused[key] == original[key]
        assert len(reused['windows']) == len(original['windows'])
        for sequence, previous in zip(reused['windows'], original['windows']):
            for key in ('samples', 'capture_end', 'render_end'):
                assert sequence[key] == previous[key]
    result['method'] = 'causal_merge_of_last_three_disjoint_windows_per_band'
    result['prior_result_sha256'] = frozen.digest(prior_bytes)
    with output.open('x') as file:
        file.write(json.dumps(result, indent=2, allow_nan=False) + '\n')


if __name__ == '__main__':
    main()
