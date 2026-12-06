"""Isolated 32 kHz replay of the four archived Mac/TinyUSB calibration slots."""
from collections import Counter, defaultdict
from dataclasses import dataclass
import csv
import hashlib
import json
from pathlib import Path
import sys
from unittest.mock import patch

import numpy as np
from scipy.linalg import solve_toeplitz
from scipy.signal import correlate, fftconvolve, resample_poly

import shadow_path_shift as shadow
from calibration_gate import Profile

RATE = shadow.RATE
DEVICE_REF_RATE = 48000
DEVICE_MIC_RATE = 16000
FRAME = 320
PRE = RATE // 10
SPAN = 528 * FRAME
GUARD_S = 0.001
EVENT_OUTPUT_INDEX = 115200
EXPECTED_INPUTS = {
    'device/capture.f32':'a9a737a7943932158127e5fd81261d8bc3a6e1a1234676e02d98232042dd2a84',
    'device/timeline.csv':'83e4c2d80c65b4d861ed5397990b095a9d16f54221718aeea9de986290d088d1',
    'device-verification.json':'b07d23dd453e35ebd62261c69bbf2c76b8987c03e66979fd02a988d1e3d677bb',
    'offline-verification.json':'e8ef62978c30b6c88bdfb9a0f315a8d8a27b952900508a3f9ad3ff70cc3fa76f',
}
SOURCE_HASH = 'c25feb7bbb9fd6a882a7af8febcf10d09e7598cd95d1413c4da6c1d718d3dfb7'


def digest(data):
    return hashlib.sha256(data).hexdigest()


def pcm_hash(samples):
    return digest(np.asarray(samples, dtype='<f4').tobytes())


@dataclass
class Evidence:
    slot: int
    mic: np.ndarray
    reference: np.ndarray
    schedule: list
    origin: float
    output_frames: np.ndarray
    output_times: np.ndarray


def read_streams(path, n_capture, n_reference):
    streams = defaultdict(list)
    with path.open() as csvfile:
        for entry in csv.DictReader(csvfile):
            row = {key: int(value) for key, value in entry.items()}
            streams[row['slot']].append(row)
    assert set(streams) == {-1, 0, 1, 2, 3}
    origin_ns = streams[-1][0]['host_ns']
    mapped = {}
    for slot, rows in streams.items():
        role, rate, total = (-1, DEVICE_MIC_RATE, n_capture) if slot == -1 else (0, DEVICE_REF_RATE, n_reference)
        count = np.array([r['frames'] for r in rows])
        offsets = np.array([r['buffer_offset'] for r in rows])
        frames = np.array([r['reference_or_capture_first'] for r in rows])
        native = np.array([r['device_frame'] for r in rows]) + offsets
        time = np.array([(r['host_ns'] - origin_ns) / 1e9 for r in rows]) + offsets / rate
        assert all(r['role'] == role and r['rate'] == rate for r in rows)
        assert frames[0] == 0 and np.all(np.diff(native) == count[:-1])
        assert np.all(np.diff(frames) == count[:-1]) and frames[-1]+count[-1] == total
        assert np.all(np.diff(time) > 0)
        mapped[slot] = (np.r_[frames, total], np.r_[time, time[-1] + count[-1]/rate])
    return mapped


def load(root):
    for file, expected in EXPECTED_INPUTS.items():
        assert digest((root/file).read_bytes()) == expected, file
    physical = json.loads((root/'device-verification.json').read_text())
    offline = json.loads((root/'offline-verification.json').read_text())
    assert physical['pass'] and offline['passed'] and physical['digital'] == offline['digital']
    capture = np.fromfile(root/'device/capture.f32','<f4')
    references = []
    for row in physical['digital']:
        slot = row['slot']
        payload = (root/'device'/f'slot-{slot}-reference.f32').read_bytes()
        assert digest(payload) == row['reference_sha256']
        assert digest((root/'device'/f'slot-{slot}-speaker.f32').read_bytes()) == row['speaker_sha256']
        references.append(np.frombuffer(payload, '<f4'))
    assert len({r.tobytes() for r in references}) == 1
    streams = read_streams(root/'device/timeline.csv',len(capture),len(references[0]))
    upsampled = resample_poly(capture.astype('f8'),2,1)
    mic_frames,mic_times = streams[-1]
    replay = []
    for slot, recorded_reference in enumerate(references):
        frames, times = streams[slot]
        origin = times[0] - PRE/RATE
        common_time = origin + np.arange(SPAN)/RATE
        assert common_time[0] > mic_times[0] and common_time[-1]+GUARD_S < mic_times[-1]
        mic_positions = 2*np.interp(common_time,mic_times,mic_frames)
        mic = (32768*np.interp(mic_positions,np.arange(len(upsampled)),upsampled)).astype('<f4')
        dry = resample_poly(recorded_reference.astype('f8'),2,3)
        reference = np.zeros(SPAN,'<f4')
        reference[PRE:PRE+len(dry)] = 32768*dry
        reference_positions=np.arange(len(dry),dtype='f8')*DEVICE_REF_RATE/RATE
        reference_times=np.interp(reference_positions,frames,times)
        schedule=[]
        for end in range(FRAME,SPAN+1,FRAME):
            render_end = PRE + int(np.searchsorted(reference_times,origin+end/RATE-GUARD_S,side='right'))
            schedule.append((end,render_end))
        assert all(a[1] <= b[1] for a,b in zip(schedule,schedule[1:]))
        replay.append(Evidence(slot,mic,reference,schedule,origin,frames,times))
    assert len({pcm_hash(arm.reference) for arm in replay}) == 1
    return replay


def fit(fit_arm):
    assert fit_arm.slot == 0
    x,y = (np.asarray(values,dtype='f8')/32768 for values in (fit_arm.reference,fit_arm.mic))
    assert np.flatnonzero(x)[-1]+int(.3*RATE)<len(x)
    cross = correlate(y,x,mode='full',method='fft')
    xcorr = correlate(x,x,mode='full',method='fft')
    zero = len(x)-1
    search_min,search_max = int(.010*RATE),int(.300*RATE)
    peak = search_min+int(np.argmax(abs(cross[zero+search_min:zero+search_max])))
    lo,hi = peak-int(.008*RATE),peak+int(.032*RATE)
    assert lo>0 and hi<search_max
    col = xcorr[zero:zero+hi-lo+1].copy()
    col[0] *= 1.001
    weights = solve_toeplitz(col,cross[zero+lo:zero+hi+1])
    assert np.isfinite(weights).all()
    taps = tuple((int(i),float(w)) for i,w in enumerate(weights,lo))
    model = {'training_slot':fit_arm.slot,'lag_min':lo,'lag_max':hi,'dominant_lag_samples':peak,
             'rate':RATE,'ridge_relative_to_reference_energy':0.001,'taps':taps,
             'training_mic_sha256':pcm_hash(fit_arm.mic),'reference_sha256':pcm_hash(fit_arm.reference)}
    payload = (json.dumps(model,indent=2,allow_nan=False)+'\n').encode()
    return payload,Profile(digest(payload),taps),peak


def prediction_diagnostics(arm,profile):
    kernel=np.zeros(profile.taps[-1][0]+1,dtype='f8')
    for lag,weight in profile.taps:
        kernel[lag]=weight
    predicted=fftconvolve(arm.reference,kernel)[:len(arm.reference)]
    region=slice(int(1.25*RATE),int(4.70*RATE))
    pred,observed=predicted[region],arm.mic[region].astype('f8')
    error=observed-pred
    return {'waveform_correlation':float(np.corrcoef(pred,observed)[0,1]),
            'prediction_nmse':float(np.dot(error,error)/np.dot(observed,observed))}


def detect(arm,profile):
    # Only this adapter reaches the existing detector. Event labels are handled after all calls.
    original=shadow.render_prediction
    observed_prefixes=[]
    def audited(reference,taps,indices):
        observed_prefixes.append((len(reference),pcm_hash(reference),int(indices[0]),int(indices[-1])))
        return original(reference,taps,indices)
    with patch.object(shadow,'render_prediction',audited):
        rows=shadow.observe(arm.mic,arm.reference,arm.schedule,profile)
    return rows,observed_prefixes


def score(arm,rows,coarse_lag):
    valid=Counter(w['state'] for w in rows)
    reasons=Counter(w['reason'] for w in rows if w['state']=='UNOBSERVABLE')
    invalid = [w for w in rows if w['state']=='INVALID']
    result = {'slot':arm.slot,'window_counts':dict(valid),'unobservable_reasons':dict(reasons),
              'invalid':invalid,'reference_sha256':pcm_hash(arm.reference),'mic_sha256':pcm_hash(arm.mic)}
    if arm.slot == 2:
        result['false_alarms']=len(invalid)
        return result
    assert arm.slot in (1,3)
    output_event=float(np.interp(EVENT_OUTPUT_INDEX,arm.output_frames,arm.output_times)-arm.origin)
    mic_event=output_event+coarse_lag/RATE
    first_correct=next((w for w in invalid if w['capture_end']/RATE+GUARD_S > mic_event and
                        abs(w['shift_samples']-shadow.PATH_CHANGE_SAMPLES)<=shadow.SHIFT_TOLERANCE),None)
    latency=None if first_correct is None else 1000*(first_correct['capture_end']/RATE+GUARD_S-mic_event)
    trace=[]
    for w in rows:
        past_mic_event=w['capture_end']/RATE+GUARD_S-mic_event
        if -.07 <= past_mic_event <= .35:
            trace.append(w | {'ms_from_estimated_arrival':1000*past_mic_event,
                              'ms_from_digital_switch':1000*(past_mic_event+mic_event-output_event)})
    result.update({'output_event_from_replay_origin_s':output_event,'estimated_mic_event_s':mic_event,
                   'pre_change_false_alarms':sum(w['capture_end']/RATE+GUARD_S <= mic_event for w in invalid),
                   'first_correct':first_correct,'miss_within_202_ms':latency is None or latency>shadow.DETECTION_BUDGET_MS,
                   'latency_from_mic_estimate_ms':latency,
                   'latency_from_digital_switch_ms':None if latency is None else latency+1000*(mic_event-output_event),
                   'confirmation_windows_fully_after_estimated_arrival':bool(
                       first_correct is not None and (first_correct['samples'][0]-shadow.WINDOW)/RATE>=mic_event),
                   'near_event_trace':trace})
    return result


def main():
    root,out=map(Path,sys.argv[1:])
    assert digest(Path(shadow.__file__).read_bytes())==SOURCE_HASH
    inputs=load(root)
    payload,profile,coarse=fit(inputs[0])
    (out/'model-from-original-0.json').open('xb').write(payload)
    outcomes=[(arm,*detect(arm,profile)) for arm in inputs if arm.slot!=0]
    # Recompute matched publication prefix equality (reference, not microphone or labels).
    prefix_identities={}
    for arm,_,reads in outcomes:
        for count,identity,_,_ in reads:
            assert count <= len(arm.reference)
            assert identity == pcm_hash(inputs[0].reference[:count])
            assert prefix_identities.setdefault(count,identity)==identity
    cases=[score(arm,rows,coarse)|{'detector_ref_reads':len(reads)} for arm,rows,reads in outcomes]
    for arm,rows,reads in outcomes:
        (out/f'slot-{arm.slot}-detector.json').write_text(json.dumps({'windows':rows,'reads':reads},indent=2)+'\n')
    diagnostic={'training':prediction_diagnostics(inputs[0],profile),'held_out_original':prediction_diagnostics(inputs[2],profile)}
    changed=[r for r in cases if r['slot'] in (1,3)]
    stable=next(r for r in cases if r['slot']==2)
    verdict=not stable['false_alarms'] and all(
        not r['pre_change_false_alarms'] and not r['miss_within_202_ms'] and
        r['confirmation_windows_fully_after_estimated_arrival'] for r in changed)
    result={'pass':verdict,'detector_sha256':SOURCE_HASH,'recorded_inputs_sha256':EXPECTED_INPUTS,
            'model_sha256':profile.digest,'dominant_original_delay_ms':1000*coarse/RATE,
            'baseline_fit':diagnostic,'device_runs':0,'calibration_switches':0,'cases':cases}
    with (out/'result.json').open('x') as file:
        file.write(json.dumps(result,indent=2,allow_nan=False)+'\n')
    print(json.dumps({k:v for k,v in result.items() if k!='cases'},indent=2))


if __name__=='__main__':
    main()
