"""Score the selected native output at its original control and suppression boundaries."""
import argparse
import ctypes as ct
import hashlib
import json
from pathlib import Path
import struct

import numpy as np
from scipy import signal

from calibration_gate import RATE, digest
from run_lifecycle import FRAME, INPUT_HASHES

B = 64
FS = RATE // 2
LATENCY = 256
START, END = 2.128, 2.208
D = np.dtype([('begin','<i8'),('end','<i8'),('epoch','<u8'),('host','<i8'),('detail','<i8'),
              ('kind','<u4'),('flags','<u4'),('rate','<u4'),('count','<u4'),('band','<u4'),
              ('channel','<u4'),('pcm','<f4',480)])
G = np.dtype([('begin','<i8'),('epoch','<u8'),('flags','<u4'),('high','<f4'),
              ('gain','<f4',65),('noise','<f4',260),('upper','<f4',64),('reserved','<u4')])
FLOAT = np.ctypeslib.ndpointer(dtype=np.float32, flags='C_CONTIGUOUS')


def trace(directory):
    file=directory/'observed.trace'
    with file.open('rb') as source:
        abi,size,capture,render=struct.unpack('<4I',source.read(16))
    assert (abi,size)==(1,D.itemsize)
    assert file.stat().st_size==16+(capture+render)*size
    return np.memmap(file,dtype=D,mode='r',offset=16,shape=(capture+render,))


def rows(t, kind, band=0):
    r=t[(t['kind']==kind)&(t['band']==band)&(t['channel']==0)]
    return r[np.argsort(r['begin'],kind='stable')]


def native(archive):
    fw=archive/'LiveKitWebRTC.framework/LiveKitWebRTC'
    lib=ct.CDLL(str(fw))
    lib.AftelleStartupSplit.argtypes=(FLOAT,ct.c_size_t,FLOAT,FLOAT)
    lib.AftelleStartupJoin.argtypes=(FLOAT,FLOAT,ct.c_size_t,FLOAT)
    lib.AftelleStartupComponents.argtypes=(ct.c_void_p,ct.c_size_t,FLOAT,FLOAT,FLOAT,ct.c_size_t,FLOAT)
    for name in ('AftelleStartupSplit','AftelleStartupJoin','AftelleStartupComponents'):
        getattr(lib,name).restype=ct.c_int
    return lib


def same(a,b):
    return a.shape==b.shape and a.tobytes()==b.tobytes()


def packed(x):
    return np.ascontiguousarray(x,dtype='f4')


def split(lib,x):
    parts=np.empty((2,len(x)//2),dtype='f4')
    assert not lib.AftelleStartupSplit(x,len(x),*parts)
    return parts


def join(lib,lo,hi):
    lo,hi=packed(lo).ravel(),packed(hi).ravel()
    output=np.empty(len(lo)*2,dtype='f4')
    assert not lib.AftelleStartupJoin(lo,hi,len(lo),output)
    return output


def separate(lib,directory,dry):
    t=trace(directory)
    g=np.fromfile(directory/'gain.raw',dtype=G)
    fft=rows(t,6)
    assert same(fft['detail'],g['begin'])
    assert same(fft['begin'],g['begin']-B)
    assert not np.any(g['reserved'])
    components=np.empty((len(g),4,2,B),dtype='f4')
    assert not lib.AftelleStartupComponents(g.ctypes.data,len(g),packed(fft['pcm'][:,:130]),
        packed(dry[0]),packed(dry[1]),dry.shape[1],components)
    error=float(np.max(np.abs(components[:,:3].astype('f8').sum(axis=1)-components[:,3])))
    assert error<.08
    for band in (0,1):
        out=rows(t,7,band)
        assert same(out['detail'],fft['begin'])
        assert same(out['pcm'][:,:B],components[:,3,band])
    frames=[rows(t,11,band)['pcm'][:,:160].ravel() for band in (0,1)]
    pcm=np.fromfile(directory/'capture.pcm','<f4')
    verify=join(lib,*frames)
    assert same(verify,pcm[:len(verify)])
    seed=rows(t,9)
    profile_used=bool(np.any(rows(t,5)['flags'] & (1<<21)))
    shifts=[[int(x['begin']),int(x['detail'])] for x in seed if int(x['flags']) & 64]
    return {'components':components,'starts':fft['begin'],'pcm':pcm,'shifts':shifts,
            'profile_used':profile_used,'frames':len(verify)//FRAME,'error':error,
            'first_E_s':float(g['begin'][(g['flags'] & 1)!=0][0]/FS) if np.any(g['flags']&1) else None}


def curves(p,full):
    measures={'raw_low':p[0],'raw_upper':p[1],'full_32k':full.reshape(-1,2*B)}
    for band in ((300,3400),(2400,7200),(20,7900)):
        sos=signal.butter(4,band,btype='bandpass',fs=FS,output='sos')
        measures[f'{band[0]}-{band[1]}']=signal.sosfiltfilt(sos,p[0].ravel()).reshape(-1,B)
    return {n:np.sqrt(np.mean(v.astype('f8')**2,axis=1)) for n,v in measures.items()}


def select_samples(normal, calibrated, after_switch):
    mixed=normal.copy()
    chosen=np.flatnonzero(after_switch)
    if len(chosen):
        assert chosen[-1]<len(calibrated)
        mixed[chosen]=calibrated[chosen]
    return mixed


def report_echo(selected,baseline,head,after):
    result={}
    for name,observed in selected.items():
        delta=observed-baseline[name]
        excess=delta>1
        result[name]={'over_limit_blocks':int(excess.sum()),'onset_over_limit':int((excess&head).sum()),
                      'after_fallback_over_limit':int((excess&after).sum()),
                      'max_rms_increase_pcm16':float(delta.max())}
    return result


def voice_ratio(y, reference, mask):
    return float(10*np.log10(np.sum(y[mask].astype('f8')**2)/np.sum(reference[mask].astype('f8')**2)))


def check_routes(run,original,profile,route):
    routed=np.fromfile(run/'output.pcm','<f4').reshape(-1,FRAME)
    expected=original['pcm'].reshape(-1,FRAME).copy()
    if profile:
        pcm=profile['pcm'].reshape(-1,FRAME)
        expected[route]=pcm[route]
        assert profile['frames']==int(route.sum())
    assert same(expected,routed)
    assert same(expected[~route],original['pcm'].reshape(-1,FRAME)[~route])


def assemble(lib, run, source):
    dry,echo=[np.fromfile(source/f'{n}.f32','<f4') for n in ('dry','echo')]
    clean=split(lib,dry)
    log=json.loads((run/'gate.json').read_text())
    route=np.asarray(log['capture_routes'])=='CALIBRATED'
    original=separate(lib,run/'native',clean)
    profile=separate(lib,run/'profile',clean) if np.any(route) else None
    check_routes(run,original,profile,route)
    assert not original['profile_used'] and all(t!=33792 for t,_ in original['shifts'])
    if profile:
        assert profile['profile_used'] and profile['shifts'][0]==[33792,14]
        assert np.array_equal(np.flatnonzero(route),np.arange(route.sum()))
        if not np.all(route):
            assert len(log['retirements'])==1
            retirement=log['retirements'][0]
            assert all(retirement[key] for key in ('old_profile_released','old_fir_cleared','old_seed_cleared'))
            assert retirement['prior_profile_event_count']==int(2*route.sum())

    starts=original['starts']
    source16=(starts[:,None]+np.arange(B)).ravel()
    source32=(2*starts[:,None]+np.arange(2*B)).ravel()
    # The original 1498-block score includes the last block already computed
    # inside the APM but still queued in the 10 ms output packer.
    queued_route=np.r_[route,route[-1]]
    assert (source32[-1]+LATENCY)//FRAME==len(route)
    route16=queued_route[(2*source16+LATENCY)//FRAME]
    route32=queued_route[(source32+LATENCY)//FRAME]
    fallback=(~route32).reshape(-1,2*B).all(axis=1)
    if not profile:
        fallback[:]=False
    echo_bands, echo_full, near_full, near_upper=[],None,None,None
    for component in (0,1):
        auto=original['components'][:,component]
        chosen=[]
        for band in (0,1):
            alternative=profile['components'][:,component,band].ravel() if profile else np.empty(0,'f4')
            chosen.append(select_samples(auto[:,band].ravel(),alternative,route16).reshape(-1,B))
        fallback_full=join(lib,auto[:,0],auto[:,1])
        other=join(lib,profile['components'][:,component,0],profile['components'][:,component,1]) if profile else np.empty(0,'f4')
        full=select_samples(fallback_full,other,route32)
        if component==0:
            near_full,near_upper=full,chosen[1].ravel()
        else:
            echo_bands,echo_full=chosen,full

    head=(starts>=round(START*FS))&(starts<round(END*FS))
    head_full=np.repeat(head,2*B)
    head_upper=np.repeat(head,B)
    duplex=(np.any(dry[source32].reshape(-1,2*B)!=0,axis=1)
             & np.any(echo[source32].reshape(-1,2*B)!=0,axis=1) & (starts>=round(END*FS)))
    clean_full=join(lib,clean[0,source16],clean[1,source16])
    native_echo=original['components'][:,1].transpose(1,0,2)
    echo_summary=report_echo(curves(echo_bands,echo_full),
                             curves(native_echo,join(lib,*native_echo)),head,fallback)
    full_db=voice_ratio(near_full,clean_full,head_full)
    upper_db=voice_ratio(near_upper,clean[1,source16],head_upper)
    result={'onset_full_db':full_db,'onset_upper_db':upper_db,
            'onset_voice_met':full_db>=-3 and upper_db>=-3,
            'sustained_duplex_full_db':voice_ratio(near_full,clean_full,np.repeat(duplex,2*B)),
            'sustained_duplex_upper_db':voice_ratio(near_upper,clean[1,source16],np.repeat(duplex,B)),
            'echo_gate_met':all(item['over_limit_blocks']==0 for item in echo_summary.values()),
            'echo':echo_summary,'selected_profile_capture_frames':int(route.sum()),
            'native_delay_changes_16k_samples_and_4ms_blocks':original['shifts'],
            'native_first_E_s':original['first_E_s'],
            'profile_delay_changes_16k_samples_and_4ms_blocks':profile['shifts'] if profile else [],
            'state_log':log}
    if log['retirements']:
        decision=log['transitions'][-1]['capture_time_samples']
        implementation_done=log['retirements'][0]['processed_at_capture_time_samples']
        result['observed_disable_media_latency_ms']=(implementation_done-decision)/32
    if (source/'scoring_event.json').exists():
        event=json.loads((source/'scoring_event.json').read_text())
        at=event['sample']
        invalid=next((x for x in log['transitions'] if x['state']=='INVALID'),None)
        active=bool(route[at//FRAME])
        detected=active and invalid is not None and invalid['capture_time_samples']>=at
        result['mismatch']={'active_at_actual_change':active,'detected':detected,
            'detection_latency_ms':(invalid['capture_time_samples']-at)/32 if detected else None}
    return result


def check_repeat(work,name):
    left,right=work/name,work/f'{name}-repeat'
    for artifact in ('output.pcm','native/capture.pcm','native/reverse.pcm','native/gain.raw'):
        assert digest((left/artifact).read_bytes())==digest((right/artifact).read_bytes())
    a,b=(json.loads((d/'gate.json').read_text()) for d in (left,right))
    a.pop('release_wall_time_ms')
    b.pop('release_wall_time_ms')
    assert a==b
    for branch in ('native','profile'):
        if (left/branch).exists():
            first,second=(trace(d/branch) for d in (left,right))
            for field in D.names:
                if field!='host':
                    assert same(first[field],second[field]),(name,branch,field)


def main():
    parser=argparse.ArgumentParser()
    for arg in ('base','calibration','work'):
        parser.add_argument(arg,type=Path)
    args=parser.parse_args()
    base,cal,work=args.base,args.calibration,args.work
    for name,sha in INPUT_HASHES.items():
        assert digest((base/name).read_bytes())==sha
    lib=native(cal)
    for name in ('A','B','C'):
        check_repeat(work,name)
    assert digest((work/'A/output.pcm').read_bytes())==digest((base/'a-result/capture.pcm').read_bytes())
    scores={name:assemble(lib,work/name,work/'changed' if name=='C' else base)
            for name in ('A','B','C','cancel')}
    assert scores['cancel']['state_log']['transitions'][-1]['reason']=='CANCEL'
    assert scores['A']['selected_profile_capture_frames']==0
    healthy_prefix=scores['B']['selected_profile_capture_frames']*FRAME*4
    compared=(work/'B/output.pcm').read_bytes()[:healthy_prefix]
    accepted=(cal/'calibrated/capture.pcm').read_bytes()[:healthy_prefix]
    assert compared==accepted
    summary={'fixture_sha256':INPUT_HASHES,'detector_sha256':hashlib.sha256(
                (Path(__file__).parent/'calibration_gate.py').read_bytes()).hexdigest(),
             'admission_controls':json.loads((work/'admission_controls.json').read_text()),
             'stable_run_false_invalidations':sum(
                 bool(json.loads((work/name/'gate.json').read_text())['retirements'])
                 for name in ('B','B-repeat')),
             'device_runs':0,'repeat_trace_pcm_and_decisions_match':True,'cases':scores}
    (work/'result.json').write_text(json.dumps(summary,indent=2,allow_nan=False)+'\n')


if __name__=='__main__':
    main()
