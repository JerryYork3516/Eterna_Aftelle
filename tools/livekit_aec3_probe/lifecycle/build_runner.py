"""Compile the step-controlled offline runner against the audited cached SDK."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

FRAMEWORK_HASH = '3aeba4c94cb6b4d83b530346eecf8e0b3883bc0dac97a8b3abec660bbdfa82c5'


def replace(text, anchor, value):
    if text.count(anchor) != 1:
        raise ValueError(f'Previous runner layout changed: {anchor}')
    return text.replace(anchor, value, 1)


def stepped_source(text):
    text = replace(text, '#include <cmath>', '#include <cmath>\n#include <array>')
    text = replace(text, '  if (argc != 4 && argc != 5) return 64;', '''
#if !defined(AFTELLE_LIFECYCLE_DEBUG)
#error The calibration lifecycle runner is offline DEBUG only.
#endif
  if (argc != 4 && argc != 5) return 64;'''.lstrip('\n'))
    text = replace(text, '  for (const auto& event : order) {', '''
  bool retired = false;
  for (const auto& event : order) {
    const int command = std::getc(stdin);
    if (command == 'Q') {
      retired = true;
      break;
    }
    if (command != 'S') return 23;'''.lstrip('\n'))
    text = replace(text, '      if (apm->set_stream_delay_ms(0) || apm->ProcessStream(&in, fmt, fmt, &out)) return 12;',
                   '''      if (apm->set_stream_delay_ms(0) || apm->ProcessStream(&in, fmt, fmt, &out)) return 12;
      std::array<float, kFrame> emitted;
      for (size_t i = 0; i < kFrame; ++i) emitted[i] = out[i] * kScale;
      if (std::fputc('C', stdout) == EOF ||
          std::fwrite(emitted.data(), sizeof(float), emitted.size(), stdout) != emitted.size() ||
          std::fflush(stdout)) return 24;''')
    text = replace(text, '      if (apm->ProcessReverseStream(&in, fmt, fmt, &out)) return 14;',
                   '''      if (apm->ProcessReverseStream(&in, fmt, fmt, &out)) return 14;
      if (std::fputc('R', stdout) == EOF || std::fflush(stdout)) return 25;''')
    text = replace(text, '  if (n_mic != 600 || n_far != 599) return 16;',
                   '  if (!retired && (n_mic != 600 || n_far != 599)) return 16;')
    text = replace(text, '        !gain_count || count() != (enable ? 1 : 0)) return 19;',
                   '''        (!retired && !gain_count) || count() > (enable ? 1 : 0) ||
        (!retired && count() != (enable ? 1 : 0))) return 19;''')
    return replace(text, '                 count(), gain_count, observation.capture.count, observation.render.count);',
                   '''                 count(), gain_count, observation.capture.count, observation.render.count);
    apm = nullptr;
    if (arm(false) || count() || (model_stop && model_stop())) return 26;
    std::fprintf(stderr, "released_apm=1 cleared_seed=1 cleared_model=1 retired=%d\\n",
                 retired ? 1 : 0);''')


def build(archive, output):
    framework = archive/'LiveKitWebRTC.framework/LiveKitWebRTC'
    if hashlib.sha256(framework.read_bytes()).hexdigest() != FRAMEWORK_HASH:
        raise ValueError('Unexpected cached calibration framework')
    manifest = json.loads((archive/'build_commands.json').read_text())
    args = manifest['runner_compile']
    # The recorded Ninja build used relative SDK/header paths.
    sdk = Path(os.environ.get('WEBRTC_AEC3_CACHE_ROOT','/Volumes/SSD/aftelle-livekit-observation.V6kp8B'))
    build_root = sdk/'webrtc-work/_out/build/apple_prefixed-release/macOS-arm64'
    source = output/'lifecycle_replay.cc'
    obj = output/'lifecycle_replay.o'
    source.write_text(stepped_source((archive/'replay.cc').read_text()))
    for opt, dest in (('-c',source),('-MF',obj.with_suffix('.d')),('-o',obj)):
        args[args.index(opt)+1] = str(dest)
    args.insert(1, '-DAFTELLE_LIFECYCLE_DEBUG=1')
    subprocess.run(args,cwd=build_root,check=True)
    link = manifest['replay_link']
    link[1] = str(obj)
    link[link.index('-o')+1] = str(output/'lifecycle_replay')
    subprocess.run(link,cwd=build_root,check=True)


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('configuration',choices=('Debug','Release'))
    parser.add_argument('archive',type=Path)
    parser.add_argument('output',type=Path)
    args=parser.parse_args()
    if args.configuration!='Debug':
        parser.error('Release excludes the isolated calibration lifecycle runner')
    build(args.archive.resolve(),args.output.resolve())


if __name__=='__main__':
    main()
