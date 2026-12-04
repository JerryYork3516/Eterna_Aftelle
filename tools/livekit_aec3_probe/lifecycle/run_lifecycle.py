"""Step both original native APM paths in input order; retire the entire calibrated path on invalidation."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import time

import numpy as np

from calibration_gate import CalibrationGate, RATE, admit, digest, render_prediction

FRAME = 320
CAPTURE, RENDER = 2, 15
CHANGE = 102400  # Simulator and score side only: 3.200 s at 32 kHz.
SHIFT = 160
INPUT_HASHES = {
    'capture.f32':'c4062507843b17eaa2d82953ed44ce7534087b5fe408915d0a63c23d39a3a1a0',
    'render.f32':'2f833ea2c39e9ea5ef9da2b66f69a969c8e0c0bbeddc0a54b2c45c8705be2c90',
    'echo.f32':'0ebe8aca418325cd9f51e3c7ecb62e5fe2dd559790677a4ae2ce4a14501c9fec',
    'dry.f32':'449640edb945d8aa56800ceeafae9624a1ed1be2c194bf42c8466627170176c3',
    'order.u32':'0ac43087b67d270dc70b606cf4a7a08906dd71dbca1ef04a9dafad43e503a229',
}


class NativeReplay:
    def __init__(self, executable, source, output, prediction=None):
        output.mkdir()
        self.output = output
        self.log = (output/'run.log').open('wb')
        command = [executable,source,'B' if prediction else 'A',output]
        if prediction:
            command.append(prediction)
        self.process = subprocess.Popen(command,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=self.log)
        self.events = 0

    def abort(self):
        if self.process.poll() is None:
            self.process.kill()
            self.process.wait()
        self.process.stdin.close()
        self.process.stdout.close()
        self.log.close()

    def step(self, event):
        self.process.stdin.write(b'S')
        self.process.stdin.flush()
        expected = b'C' if event == CAPTURE else b'R'
        if self.process.stdout.read(1) != expected:
            raise RuntimeError(f'Unexpected native response in {self.output}')
        self.events += 1
        if event == CAPTURE:
            audio = self.process.stdout.read(FRAME*4)
            if len(audio) != FRAME*4:
                raise RuntimeError('Truncated native capture frame')
            return audio
        return None

    def close(self, retire=False):
        if retire:
            self.process.stdin.write(b'Q')
            self.process.stdin.flush()
        self.process.stdin.close()
        try:
            code = self.process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()
            raise
        finally:
            self.log.close()
        extra = self.process.stdout.read()
        self.process.stdout.close()
        diag = (self.output/'run.log').read_text()
        marker = f'released_apm=1 cleared_seed=1 cleared_model=1 retired={int(retire)}'
        if code or extra or marker not in diag:
            raise RuntimeError(f'Native release could not be verified in {self.output}')
        return self.events


def simulate_mismatch(base, output):
    output.mkdir()
    for name in ('render.f32','order.u32','dry.f32'):
        shutil.copyfile(base/name,output/name)
    echo=np.fromfile(base/'echo.f32','<f4')
    mic=np.fromfile(base/'capture.f32','<f4')
    expected=np.fromfile(base/'dry.f32','<f4')
    if not np.any(expected[CHANGE:CHANGE+RATE//3]):
        raise ValueError('The fixed change must be inside the duplex segment')
    shifted=echo.copy()
    shifted[CHANGE:]=echo[CHANGE-SHIFT:-SHIFT]
    delta=(shifted[CHANGE:].astype('f8')-echo[CHANGE:].astype('f8'))
    mic[CHANGE:]=(mic[CHANGE:].astype('f8')+delta).astype('<f4')
    shifted.tofile(output/'echo.f32')
    mic.tofile(output/'capture.f32')
    (output/'scoring_event.json').write_text(json.dumps({'sample':CHANGE,'simulation_shift_samples':SHIFT}))


def run_session(executable, source, output, profile=None, admission_reason='NO_CALIBRATION', cancel=False):
    output.mkdir()
    mic,render=(np.fromfile(source/n,'<f4') for n in ('capture.f32','render.f32'))
    events=np.fromfile(source/'order.u32','<u4').reshape(-1,2)
    gate=CalibrationGate()
    primary=None
    if gate.enable(profile,admission_reason):
        predicted=output/'prediction.f32'
        # The native DSP sees the precomputed values on the input schedule.
        # Verify every used prediction is causal against that exact schedule.
        render_end=0
        for kind,begin in events:
            if kind==RENDER:
                render_end=int(begin)+FRAME
            elif int(begin)+FRAME-1-min(lag for lag,_ in profile.taps)>=render_end:
                raise ValueError('Prediction used reference unavailable at capture time')
        render_prediction(render,profile.taps,np.arange(len(render))).astype('<f4').tofile(predicted)
        primary=NativeReplay(executable,source,output/'profile',predicted)
    del profile
    fallback=NativeReplay(executable,source,output/'native')
    render_end=0
    routes=[]
    updates=[]
    release_wall_time_ms=None
    retired_event_count=None
    try:
        with (output/'output.pcm').open('wb') as result:
            for kind, begin in events:
                kind,begin=int(kind),int(begin)
                if kind==CAPTURE:
                    end=begin+FRAME
                    if cancel and begin == round(RATE*2.2):
                        gate.invalidate('CANCEL',end)
                    else:
                        gate.observe(mic[:end],render[:render_end])
                    if primary and gate.state=='INVALID':
                        clock=time.monotonic_ns()
                        retired_event_count=primary.close(retire=True)
                        release_wall_time_ms=(time.monotonic_ns()-clock)/1e6
                        primary=None
                        updates.append({'first_native_output_sample':begin,'processed_at_capture_time_samples':end,
                                        'prior_profile_event_count':retired_event_count,
                                        'old_profile_released':True,'old_seed_cleared':True,
                                        'old_fir_cleared':True})
                original=fallback.step(kind)
                calibrated=primary.step(kind) if primary else None
                if kind==RENDER:
                    render_end=begin+FRAME
                else:
                    routes.append('CALIBRATED' if primary else 'NATIVE')
                    result.write(calibrated if primary else original)
        fallback.close()
        if primary:
            primary.close()
    except BaseException:
        fallback.abort()
        if primary:
            primary.abort()
        raise
    log={'initial_state':'UNCALIBRATED','admission':{'accepted':bool(gate.transitions),'reason':admission_reason},
         'transitions':gate.transitions,'retirements':updates,'capture_routes':routes,
         'device_runs':0,'release_wall_time_ms':release_wall_time_ms}
    (output/'gate.json').write_text(json.dumps(log,indent=2)+'\n')
    return log


def run(base,calibration,work):
    for name,expected in INPUT_HASHES.items():
        assert digest((base/name).read_bytes())==expected
    binary=work/'lifecycle_replay'
    changed=work/'changed'
    simulate_mismatch(base,changed)
    for name in ('A','A-repeat'):
        run_session(binary,base,work/name)

    profile,reason=admit(calibration/'model.json',calibration/'fit',calibration/'validate-same')
    invalid,negative_reason=admit(calibration/'model.json',calibration/'fit',calibration/'validate-shifted')
    (work/'admission_controls.json').write_text(json.dumps({
        'same_path':{'accepted':profile is not None,'reason':reason},
        'stale_path':{'accepted':invalid is not None,'reason':negative_reason},
    },indent=2)+'\n')
    if invalid:
        raise RuntimeError('STOP: stale calibration accepted')
    if not profile:
        raise RuntimeError('STOP: verified calibration rejected')
    for name in ('B','B-repeat'):
        log=run_session(binary,base,work/name,profile,reason)
        if 'NATIVE' in log['capture_routes']:
            print(f'{name}: active calibrated branch stopped after false invalidation')
    for name in ('C','C-repeat'):
        log=run_session(binary,changed,work/name,profile,reason)
        if not log['retirements']:
            print(f'{name}: mismatch was not detected; no recovery strategy was tried')
    run_session(binary,base,work/'cancel',profile,reason,cancel=True)


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('configuration',choices=('Debug','Release'))
    for arg in ('base','calibration','work'):
        parser.add_argument(arg,type=Path)
    args=parser.parse_args()
    if args.configuration!='Debug':
        parser.error('Release excludes the calibration lifecycle experiment')
    run(args.base.resolve(),args.calibration.resolve(),args.work.resolve())


if __name__=='__main__':
    main()
