"""Offline decomposition of four archived lifecycle observations."""
import argparse
import json
from pathlib import Path
import sys

import numpy as np

SOURCE = '5229a8beefbfec0535af93bd94ebbe15cd9f0758'
GATE_HASH = '153d587faedeeb354fe14e5f270a93bab53951097a0a7f78ecd392c3049a6e27'
RESULT_HASH = '4a7635790e18e82879dc08a401c27ab52d622e99cf41078790c48d34813b340d'


def publication_schedule(order, frame, last_window):
    microphone_end = 0
    render_end = 0
    while microphone_end < last_window:
        kind, begin = next(order)
        if kind == 15:
            assert int(begin) == render_end
            render_end += frame
        elif kind == 2:
            assert int(begin) == microphone_end
            microphone_end += frame
            yield microphone_end, render_end
        else:
            raise ValueError(kind)


def inspect(mic, predictions, nominal, shifts, power):
    cost = np.mean((mic - predictions) ** 2, axis=1)
    winner = int(np.argmin(cost))
    return {
        'mse_nominal_pcm16_squared':float(cost[nominal]),
        'mse_best_pcm16_squared':float(cost[winner]),
        'rmse_nominal_pcm16':float(np.sqrt(cost[nominal])),
        'rmse_best_pcm16':float(np.sqrt(cost[winner])),
        'best_shift_samples':int(shifts[winner]),
        'improvement_over_nominal_prediction_power':float((cost[nominal]-cost[winner])/power),
    }


def decompose(inputs, predicted, alternative, covered):
    # x = near + resident + rounding. For fixed predictions:
    # (x-p0)^2 - (x-ps)^2 = p0^2 - ps^2 + 2*x*(ps-p0).
    delta = alternative - predicted
    reference = predicted**2 - alternative**2
    near = 2 * inputs['near'] * delta
    resident = 2 * inputs['resident'] * delta
    quantized_mix_error = inputs['original'] - (inputs['near'] + inputs['resident'])
    rounding = 2 * quantized_mix_error * delta
    scale = float(np.dot(predicted,predicted))
    total = ((inputs['original']-predicted)**2 - (inputs['original']-alternative)**2)
    assert np.max(np.abs(reference+near+resident+rounding-total)) < 1e-7
    def improvement(samples):
        return float(np.sum((samples-predicted)**2-(samples-alternative)**2)/scale)
    cross_mse = float(2*np.sum(inputs['near']*inputs['resident'])/scale)
    cross_improvement = (improvement(inputs['near']+inputs['resident'])
                         - improvement(inputs['near']) - improvement(inputs['resident'])
                         + improvement(np.zeros_like(predicted)))
    assert abs(cross_improvement) < 1e-12
    return {
        'reference_power_term':float(np.sum(reference)/scale),
        'resident_linear_term':float(np.sum(resident)/scale),
        'resident_plus_reference_term':float(np.sum(resident+reference)/scale),
        'near_linear_term':float(np.sum(near)/scale),
        'near_linear_term_in_52ms_shared_by_all_four':float(np.sum(near[covered])/scale),
        'mixed_rounding_term':float(np.sum(rounding)/scale),
        'raw_mse_near_resident_cross_at_nominal_and_shift_normalized':
            [cross_mse,cross_mse],
        'near_resident_cross_contribution_to_improvement':cross_improvement,
        'total_improvement':float(np.sum(total)/scale),
        'near_correlates_with_shifted_minus_nominal':float(np.dot(inputs['near'],delta) /
            (np.linalg.norm(inputs['near'])*np.linalg.norm(delta))),
        'resident_nominal_residual_rms_pcm16':float(np.sqrt(np.mean((inputs['resident']-predicted)**2))),
    }


def main():
    parser=argparse.ArgumentParser()
    for name in ('repo','pcm','calibration','lifecycle','output'):
        parser.add_argument(name,type=Path)
    args = parser.parse_args()
    source = args.repo/'tools/livekit_aec3_probe/lifecycle'
    sys.path.insert(0,str(source))
    from calibration_gate import (CalibrationGate, RATE, WINDOW, HOP, SHIFTS, MODEL_SHA,
        MIN_ECHO_RMS, MIN_IMPROVEMENT, MIN_SHIFT, CONFIRM_WINDOWS, admit, digest, render_prediction)
    assert digest((source/'calibration_gate.py').read_bytes()) == GATE_HASH
    original_json=(args.lifecycle/'result.json').read_bytes()
    assert digest(original_json) == RESULT_HASH
    previous=json.loads(original_json)
    for name,sha in previous['fixture_sha256'].items():
        assert digest((args.pcm/name).read_bytes()) == sha
    event=previous['cases']['B']['state_log']['transitions'][-1]
    assert event==json.loads((args.lifecycle/'B-repeat/gate.json').read_bytes())['transitions'][-1]
    assert event['reason']=='PERSISTENT_REFERENCE_PATH_SHIFT'
    ends=np.arange(event['evidence_end_samples']-3*HOP,event['evidence_end_samples']+1,HOP)
    assert CONFIRM_WINDOWS==4 and ends.size==4
    model,reason=admit(args.calibration/'model.json',args.calibration/'fit',args.calibration/'validate-same')
    assert model is not None and model.digest == MODEL_SHA
    order=np.fromfile(args.pcm/'order.u32','<u4').reshape(-1,2)
    frame=int(order[2,1])
    assert frame==320
    capture,near,resident,render=(np.fromfile(args.pcm/f'{name}.f32','<f4').astype('f8')
                                  for name in ('capture','dry','echo','render'))
    first, last = int(ends[0]), int(ends[-1])
    inputs_by_arm = {'original':capture, 'resident':resident, 'near':near,
                   'recombined':(near+resident).astype('<f4').astype('f8')}
    states={name:CalibrationGate() for name in inputs_by_arm}
    original_state = CalibrationGate()
    original_state.enable(model,reason)
    for gate in states.values():
        gate.enable(model,reason)
    publications=list(publication_schedule(iter(order),frame,int(event['capture_time_samples'])))
    for end,available in publications:
        old=original_state.observe(capture[:end],render[:available])
        if old:
            break
    assert original_state.transitions[-1]==event
    rows=[]
    confirmation={}
    for end in ends:
        start=int(end-WINDOW)
        indices=np.arange(start,end)
        published=next(n for cap,n in publications if cap>=end)
        assert end-1-min(lag for lag,_ in model.taps)+max(abs(SHIFTS)) < published
        predictions=render_prediction(render[:published],model.taps,indices[None,:]-SHIFTS[:,None])
        nominal=int(np.flatnonzero(SHIFTS==0)[0])
        power=float(np.mean(predictions[nominal]**2))
        row={'samples':[start,int(end)],'end_s':float(end/RATE),'render_published_samples':published,
             'nominal_prediction_power_pcm16_squared':power,'arms':{}}
        for name,values in inputs_by_arm.items():
            data=inspect(values[indices],predictions,nominal,SHIFTS,power)
            observed=states[name]._evidence(values[:end],render[:published],int(end))
            predicted=data['best_shift_samples']
            required=(power>=MIN_ECHO_RMS**2 and abs(predicted)>=MIN_SHIFT and
                      data['improvement_over_nominal_prediction_power']>=MIN_IMPROVEMENT)
            assert observed==(predicted if required else None)
            triggered=states[name]._confirm(observed)
            if triggered:
                confirmation[name]=int(end)
            data.update({'detector_selected_shift':observed,'consecutive_confirmation_count':states[name].match_count,
                         'four_window_trigger':triggered})
            row['arms'][name]=data
        assert row['arms']['original']['detector_selected_shift'] == event['detected_shift_samples']
        alternative=predictions[int(np.flatnonzero(SHIFTS==event['detected_shift_samples'])[0])]
        shared=(indices>=last-WINDOW)&(indices<first)
        row['common_shift_decomposition']=decompose(
            {n:x[indices] for n,x in inputs_by_arm.items()},predictions[nominal],alternative,shared)
        if not rows:
            near_choice=row['arms']['near']['best_shift_samples']
            choices={}
            for shift in (near_choice,event['detected_shift_samples']):
                test=predictions[int(np.flatnonzero(SHIFTS==shift)[0])]
                choices[str(shift)] = {
                    key:float(np.mean((x[indices]-predictions[nominal])**2-(x[indices]-test)**2)/power)
                    for key,x in inputs_by_arm.items()
                } | {'silence':float(np.mean(predictions[nominal]**2-test**2)/power)}
            row['first_window_candidate_ranking']=choices
            assert choices[str(near_choice)]['near'] > choices[str(event['detected_shift_samples'])]['near']
            assert choices[str(near_choice)]['original'] < choices[str(event['detected_shift_samples'])]['original']
        rows.append(row)
    assert confirmation['original']==last
    assert confirmation['recombined']==last
    assert confirmation.get('resident') is None
    union_len=last-(first-WINDOW)
    common_len=first-(last-WINDOW)
    selected=slice(first-WINDOW,last)
    result={'audited_commit':SOURCE,'prior_result_sha256':RESULT_HASH,'gate_sha256':GATE_HASH,
            'model_sha256':model.digest,'original_false_invalidation':event,
            'offline_only':True,'device_runs':0,'inference':{
                'near_only_can_trigger_same_four_windows':confirmation.get('near')==last,
                'rounding_max_pcm16':float(np.max(np.abs(capture[selected]-inputs_by_arm['recombined'][selected]))),
            },'confirmation':confirmation,'overlap':{
                'adjacent_samples':WINDOW-HOP,'adjacent_ratio':(WINDOW-HOP)/WINDOW,
                'common_samples':common_len,'union_samples':union_len,
                'common_window_fraction':common_len/WINDOW,
                'intersection_samples':[[max(0,WINDOW-abs(int(a-b))) for a in ends] for b in ends]},
            'windows':rows}
    args.output.write_text(json.dumps(result,ensure_ascii=False,indent=2,allow_nan=False)+'\n')


if __name__=='__main__':
    main()
