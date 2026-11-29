from collections import defaultdict
from hashlib import sha256
from pathlib import Path
import json
import os
import shlex
import shutil
import subprocess
import sys

work, sdk = map(Path, sys.argv[1:3])
build = sdk/'webrtc-work/_out/build/apple_prefixed-release/macOS-arm64'
src = sdk/'webrtc-work/_source/webrtc/src'
ninja = src/'third_party/ninja/ninja'
target = 'obj/sdk/mac_framework_objc_shared_library/LiveKitWebRTC'
revision = '7c1a802ab4e0d74f28ee997678346b3e753ef42a'
source_commit = subprocess.check_output(
    ['git', '-C', src, 'rev-parse', 'HEAD'], text=True,
).strip()
manifest = dict(
    line.split('=', 1) for line in
    (sdk / 'observed/build-manifest.txt').read_text().splitlines()
    if '=' in line
)
if (source_commit != revision or manifest.get('webrtc_revision') != revision
        or manifest.get('release') != '150.7871.08' or manifest.get('variant') != 'observed'):
    raise SystemExit('Expected the pinned LiveKitWebRTC 150.7871.08 observed build.')

observed_image = sdk / 'observed/LiveKitWebRTC.framework/LiveKitWebRTC'
base_digest = manifest.get('framework_sha256')
for image in (observed_image, build / target):
    if sha256(image.read_bytes()).hexdigest() != base_digest:
        raise SystemExit(f'Cached image does not match the observed manifest: {image}')

units = [
    (f'audio/{name}.cc', f'obj/audio/audio/{name}.o', 'obj/audio/libaudio.a')
    for name in ('audio_state', 'audio_transport_impl')
]
if len(sys.argv) == 4:
    units = json.loads(Path(sys.argv[3]).read_text())
recipe = {'source_commit': source_commit, 'base_framework_sha256': base_digest, 'compiles':[]}
def command(output):
    lines = subprocess.check_output([ninja, '-C', build, '-t', 'commands', output], text=True)
    return shlex.split(lines.strip().splitlines()[-1])

archives = defaultdict(dict)
for relative, old_obj, archive in units:
    rebuilt = work / Path(old_obj).name
    args = command(old_obj)
    assert args[args.index('-MF') + 1] == old_obj + '.d'
    args[args.index('-MF') + 1] = str(rebuilt) + '.d'
    assert args[args.index('-o') + 1] == old_obj
    args[args.index('-o') + 1] = str(rebuilt)
    source = args.index('-c') + 1
    assert args[source].endswith(relative), args[source]
    args[source] = str(work / 'overlay' / relative)
    args[source - 1:source - 1] = ['-I' + str(work / 'overlay'), '-iquote' + str(src / Path(relative).parent)]
    subprocess.run(args, cwd=build, check=True)
    recipe['compiles'].append(args)
    archives[archive][old_obj] = str(rebuilt)

rules = build / 'obj/sdk/mac_framework_objc_shared_library.ninja'
body = rules.read_text().splitlines()
edge = next(line for line in body if line.startswith(f'build {target} ') and ': solink ' in line)
files = shlex.split(edge.split(': solink ', 1)[1].split(' |', 1)[0])
recipe['archives'] = []
for old_archive, objects in archives.items():
    assert files.count(old_archive) == 1
    old = Path(old_archive)
    archive_info = build / old.with_name(old.stem.removeprefix('lib') + '.ninja')
    archive_edge = next(line for line in archive_info.read_text().splitlines()
                        if line.startswith(f'build {old_archive}: alink '))
    members = shlex.split(archive_edge.split(': alink ', 1)[1].split(' |', 1)[0])
    for original, replacement in objects.items():
        assert members.count(original) == 1, original
        members[members.index(original)] = replacement
    archive = work / old.name
    archive_rsp = work / (old.name + '.rsp')
    archive_rsp.write_text(' '.join(shlex.quote(member) for member in members) + '\n')
    archive_cmd = ['/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/libtool',
                   '-static', '-D', '-o', str(archive), '@' + str(archive_rsp)]
    subprocess.run(archive_cmd, cwd=build, check=True)
    recipe['archives'].append(archive_cmd)
    files[files.index(old_archive)] = str(archive)

i=body.index(edge)
variables={}
for line in body[i+1:]:
    if not line.startswith('  '):
        break
    key,value=line.strip().split(' =',1)
    variables[key]=shlex.split(value)
files += [item for key in ['frameworks','swiftmodules','solibs','libs'] for item in variables.get(key,[])]
rsp=work/'framework-link.rsp'
rsp.write_text(' '.join(shlex.quote(item) for item in files)+'\n')
args=command(target)
key,val=args.pop(0).split('=',1)
assert key=='TOOL_VERSION'
args=[x.replace('-Wcrl,tocname,'+target+'.TOC','-Wcrl,tocname,'+str(work/'framework.TOC'))
      for x in args if not x.startswith(('-Wcrl,dsym,','-Wcrl,dsymutilpath,'))]
assert args[args.index('-o')+1]==target
args[args.index('-o')+1]=str(work/'rebuilt-LiveKitWebRTC')
args[args.index('@'+target+'.rsp')]='@'+str(rsp)
recipe['link']=args
recipe['build_dir']=str(build)
recipe['rsp_objects_and_options']=len(files)
(work/'isolated-link-recipe.json').write_text(json.dumps(recipe,indent=2)+'\n')
subprocess.run(args,cwd=build,env={**os.environ,key:val},check=True)
framework=work/'LiveKitWebRTC.framework'
shutil.copytree(sdk/'observed/LiveKitWebRTC.framework',framework,symlinks=True)
shutil.copy2(work/'rebuilt-LiveKitWebRTC',(framework/'LiveKitWebRTC').resolve())
