from collections import defaultdict
import csv
import hashlib
import json
from pathlib import Path
import sys
from unittest.mock import patch

import numpy as np
from scipy.signal import fftconvolve, resample_poly

import shadow_path_shift as detector

OUT_RATE, MIC_RATE = 48000, 16000
STEP, DELAY = 115200, 240
PRE = ((1.10, 1.56), (1.70, 2.21))
POST = ((2.63, 3.10), (3.29, 3.95))
TOLERANCE_MS = 0.50

def sha(x):
    return hashlib.sha256(x if isinstance(x,bytes) else x.tobytes()).hexdigest()

def verify_split(root, phase):
    src=np.fromfile(root/'reference48000.f32','<f4')
    assert sha(src)=='bd5cb936465b2c63bd20c623b843e20e055b95908b755082718abc407ce38e65'
    reference=np.r_[src,np.zeros(DELAY,'<f4')]
    shifted=np.r_[src[:STEP],src[STEP-DELAY:]]
    assert len(reference)==len(shifted)==len(src)+DELAY
    assert not np.array_equal(reference[STEP:],shifted[STEP:])
    overlap=len(src)-STEP+DELAY-1
    for wrong_delay in (DELAY-1,DELAY+1):
        expected_start=STEP-wrong_delay
        assert not np.array_equal(src[expected_start:expected_start+overlap],shifted[STEP:STEP+overlap])
    rows=[]
    for slot in range(4):
        dry=np.fromfile(root/phase/f'slot-{slot}-reference.f32','<f4')
        wet=np.fromfile(root/phase/f'slot-{slot}-speaker.f32','<f4')
        assert dry.tobytes()==reference.tobytes(),slot
        expected=shifted if slot%2 else reference
        assert wet.tobytes()==expected.tobytes(),slot
        rows.append({'slot':slot,'step_from_output_start_samples':STEP,'playback_added_samples':DELAY if slot%2 else 0,
                     'frames':len(dry),'reference_sha256':sha(dry),'speaker_sha256':sha(wet)})
    return src, rows

def verify_observer(root, calibration):
    profile,reason=detector.admit(calibration/'model.json',calibration/'fit',calibration/'validate-same')
    if profile is None:
        raise ValueError(reason)
    reports=[]
    for slot in range(4):
        ref=np.fromfile(root/'offline'/f'slot-{slot}-reference.f32','<f4')
        reference=(32768*resample_poly(ref.astype('f8'),2,3)).astype('<f4')
        captured=np.zeros_like(reference)
        schedule=[(end,end-320) for end in range(320,len(reference)+1,320)]
        seen=[]
        native=detector.render_prediction
        def witness(available,taps,indices):
            seen.append((len(available),sha(available),int(indices[0]),int(indices[-1])))
            return native(available,taps,indices)
        with patch.object(detector,'render_prediction',witness):
            decisions=detector.observe(captured,reference,schedule,profile)
        assert seen and len(seen)>50
        reports.append((seen,decisions))
    assert all(report==reports[0] for report in reports)
    return {'observer_reference_reads_per_slot':len(reports[0][0]),
            'reader_event_digest':sha(json.dumps(reports[0][0]).encode()),
            'calibration_model_sha256':profile.digest}

def ncc(signal, template):
    template=template-template.mean()
    n=len(template)
    run=np.r_[0,np.cumsum(signal)]
    power=np.r_[0,np.cumsum(signal**2)]
    local=np.maximum(power[n:]-power[:-n]-(run[n:]-run[:-n])**2/n,0)
    denom=np.linalg.norm(template)*np.sqrt(local)
    return np.divide(fftconvolve(signal,template[::-1],mode='valid'),denom,
                     out=np.zeros_like(denom),where=denom>1e-12)

def peak(signal,template,center,before,after,absolute):
    a=max(0,round(center-before))
    b=min(len(signal),round(center+after)+len(template))
    result=ncc(signal[a:b],template)
    comparable=abs(result) if absolute else result
    index=int(np.argmax(comparable))
    away=abs(np.arange(len(result))-index)>round(0.016*MIC_RATE)
    alternate=float(np.max(comparable[away],initial=0))
    edge=index==0 or index==len(result)-1
    return a+index,float(comparable[index]),alternate,edge

def read_timeline(path,n_capture,n_reference):
    streams=defaultdict(list)
    with path.open() as f:
        for row in csv.DictReader(f):
            row={k:int(v) for k,v in row.items()}
            streams[row['slot']].append(row)
    assert set(streams)=={-1,0,1,2,3}
    anchor=streams[-1][0]['host_ns']
    result={}
    for slot,rows in streams.items():
        rate=MIC_RATE if slot==-1 else OUT_RATE
        role=-1 if slot==-1 else 0
        samples=np.array([r['reference_or_capture_first'] for r in rows])
        counts=np.array([r['frames'] for r in rows])
        device=np.array([r['device_frame']+r['buffer_offset'] for r in rows])
        times=np.array([(r['host_ns']-anchor)/1e9+r['buffer_offset']/rate for r in rows])
        assert all(r['rate']==rate and r['role']==role for r in rows)
        assert samples[0]==0 and np.all(np.diff(samples)==counts[:-1])
        assert np.all(np.diff(device)==counts[:-1]) and np.all(np.diff(times)>0)
        assert samples[-1]+counts[-1]==(n_capture if slot==-1 else n_reference)
        result[slot]=(samples,times)
    return result

def measure(root,phase):
    src,rows=verify_split(root,phase)
    mic=np.fromfile(root/phase/'capture.f32','<f4').astype('f8')
    assert np.isfinite(mic).all() and np.max(abs(mic)) <= 1
    time=read_timeline(root/phase/'timeline.csv',len(mic),rows[0]['frames'])
    sample,seconds=time[-1]
    def render_time(slot,content):
        return np.interp(content*OUT_RATE,*time[slot])
    def mic_time(index):
        return np.interp(index,sample,seconds)
    def mic_pos(host):
        return np.interp(host,seconds,sample)

    resident=resample_poly(src.astype('f8'),1,3)
    gross={}
    for role in (0,2):
        onset=render_time(role,1.10)
        template=resident[round(1.10*MIC_RATE):round(2.21*MIC_RATE)]
        start,score,other,edge=peak(mic,template,mic_pos(onset),0.05*MIC_RATE,0.45*MIC_RATE,True)
        gross[role]={'delay_ms':1000*(mic_time(start)-onset),'ncc':score,'off_peak':other,
                     'qualified':score>=0.35 and score-other>=0.08 and not edge}

    def pair(control,treated):
        windows=[]
        phase_margin=gross[control]['delay_ms']/1000
        for left,right in PRE+POST:
            source_control=render_time(control,left)
            source_treated=render_time(treated,left)
            actual_control=round(mic_pos(source_control+phase_margin))
            total=round((right-left)*MIC_RATE)
            template=mic[actual_control:actual_control+total]
            actual_treated,correlation,alternative,edge=peak(
                mic,template,mic_pos(source_treated+phase_margin),0.025*MIC_RATE,0.025*MIC_RATE,False)
            gap=1000*((mic_time(actual_treated)-source_treated)-(mic_time(actual_control)-source_control))
            windows.append({'resident_range_s':[left,right],'extra_delay_ms':gap,'same_route_ncc':correlation,
                            'off_peak_ncc':alternative,'qualified':correlation>=0.80 and
                            correlation-alternative>=0.08 and not edge})
        before=[w['extra_delay_ms'] for w in windows[:len(PRE)]]
        after=[w['extra_delay_ms'] for w in windows[len(PRE):]]
        estimate=float(np.median(after)-np.median(before))
        qualified=(gross[control]['qualified'] and all(w['qualified'] for w in windows)
                   and np.ptp(before)<=TOLERANCE_MS and np.ptp(after)<=TOLERANCE_MS)
        return {'slots':[control,treated],'windows':windows,'extra_delay_at_event_ms':estimate,
                'measurement_qualified':bool(qualified)}

    sham=pair(0,2)
    shifted=[pair(0,1),pair(2,3)]
    accepted=(sham['measurement_qualified'] and abs(sham['extra_delay_at_event_ms'])<=TOLERANCE_MS
              and all(r['measurement_qualified'] and abs(r['extra_delay_at_event_ms']-5)<=TOLERANCE_MS for r in shifted))
    return {'pass':accepted,'digital':rows,'gross_control_alignment':gross,
            'sham':sham,'shifted':shifted,'mic_samples':int(len(mic)),'mic_peak':float(np.max(abs(mic)))}

def main():
    root=Path(sys.argv[1])
    if sys.argv[2]=='offline':
        _,rows=verify_split(root,'offline')
        result={'passed':True,'event_rate':OUT_RATE,'digital':rows,'fixed_detector':verify_observer(root,Path(sys.argv[3]))}
    else:
        result=measure(root,sys.argv[2])
    print(json.dumps(result,indent=2,allow_nan=False))
    with (root/f'{sys.argv[2]}-verification.json').open('x') as output:
        output.write(json.dumps(result,indent=2,allow_nan=False)+'\n')

if __name__=='__main__':
    main()
