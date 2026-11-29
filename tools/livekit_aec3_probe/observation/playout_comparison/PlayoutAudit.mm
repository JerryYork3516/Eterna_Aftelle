#include "ProbeSupport.h"
#include "observation/ObservationCapture.h"
#include "overlay/audio/aftelle_offline_playout_audit.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <dlfcn.h>
#include <string>
#include <vector>

namespace {
using webrtc::offline_playout_audit::Frame;
using webrtc::offline_playout_audit::kFrames;
using webrtc::offline_playout_audit::kRate;
constexpr size_t kBlocks = 600;
constexpr uint32_t kDelayMs = 40;
constexpr size_t kShiftAfter = 100;

struct AudioAtHook {
  uint32_t rate = 0;
  uint32_t frames = 0;
  std::array<float, kFrames> samples{};
};

struct HookData {
  std::vector<AudioAtHook> before = std::vector<AudioAtHook>(kBlocks);
  std::vector<AudioAtHook> after = std::vector<AudioAtHook>(kBlocks);
  const std::vector<AudioAtHook>* replay = nullptr;
  size_t count = 0;
  size_t shift = 0;
  bool error = false;
};

template <typename Data>
bool WriteVector(const std::string& path, const std::vector<Data>& vec) {
  FILE* file = probe::OpenExclusive(path.c_str());
  if (!file) return false;
  const bool ok = std::fwrite(vec.data(), sizeof(Data), vec.size(), file) == vec.size();
  return probe::FinishExclusive(file, path.c_str(), ok);
}

template <typename Data>
bool ReadVector(const std::string& path, std::vector<Data>& vec) {
  FILE* file = std::fopen(path.c_str(), "rb");
  if (!file) return false;
  const bool ok = std::fread(vec.data(), sizeof(Data), vec.size(), file) == vec.size() &&
      std::fgetc(file) == EOF && !std::ferror(file);
  return std::fclose(file) == 0 && ok;
}
}  // namespace

@interface AuditHook : NSObject <LKRTCAudioCustomProcessingDelegate>
- (instancetype)initWithData:(HookData*)data;
@end

@implementation AuditHook {
  HookData* _data;
  size_t _rate;
  size_t _channels;
}

- (instancetype)initWithData:(HookData*)data {
  self = [super init];
  if (self) _data = data;
  return self;
}

- (void)audioProcessingInitializeWithSampleRate:(size_t)rate channels:(size_t)channels {
  _rate = rate;
  _channels = channels;
}

- (void)audioProcessingProcess:(LKRTCAudioBuffer*)buffer {
  const size_t index = _data->count++;
  if (index >= kBlocks || _channels != 1 || buffer.channels != 1 ||
      !buffer.frames || buffer.frames > kFrames || buffer.frames * 100 != _rate) {
    _data->error = true;
    return;
  }
  float* pcm = [buffer rawBufferForChannel:0];
  if (!pcm || !std::all_of(pcm, pcm + buffer.frames, [](float s) { return std::isfinite(s); })) {
    _data->error = true;
    return;
  }
  AudioAtHook& before = _data->before[index];
  before.rate = (uint32_t)_rate;
  before.frames = (uint32_t)buffer.frames;
  std::copy_n(pcm, buffer.frames, before.samples.begin());
  if (_data->replay) {
    if (index >= kShiftAfter && index < kShiftAfter + _data->shift) {
      std::fill_n(pcm, buffer.frames, 0);
    } else {
      const size_t source = index < kShiftAfter ? index : index - _data->shift;
      const AudioAtHook& input = (*_data->replay)[source];
      if (input.frames != before.frames || input.rate != _rate) {
        _data->error = true;
        return;
      }
      // The same in-place write in the probe's render-pre adapter with a
      // captured, already format-adapted buffer as the deterministic fixture.
      std::copy_n(input.samples.data(), buffer.frames, pcm);
    }
  }
  AudioAtHook& after = _data->after[index];
  after.rate = before.rate;
  after.frames = before.frames;
  std::copy_n(pcm, buffer.frames, after.samples.begin());
}

- (void)audioProcessingRelease {}
@end

namespace {
bool RunAudit(int receive, decltype(&AftelleOfflinePlayout) drive,
              HookData& render_data, HookData& capture_data, const std::vector<int16_t>& far,
              const std::vector<int16_t>& input, std::vector<Frame>& frames) {
  @autoreleasepool {
    AuditHook* render = [[AuditHook alloc] initWithData:&render_data];
    AuditHook* capture = [[AuditHook alloc] initWithData:&capture_data];
    LKRTCDefaultAudioProcessingModule* apm = [[LKRTCDefaultAudioProcessingModule alloc]
        initWithConfig:nil capturePostProcessingDelegate:nil renderPreProcessingDelegate:nil];
    apm.renderPreProcessingDelegate = render;
    apm.capturePostProcessingDelegate = capture;
    __attribute__((objc_precise_lifetime)) LKRTCPeerConnectionFactory* factory = [[LKRTCPeerConnectionFactory alloc]
        initWithAudioDeviceModuleType:LKRTCAudioDeviceModuleTypeAudioEngine bypassVoiceProcessing:YES
        encoderFactory:nil decoderFactory:nil audioProcessingModule:apm];
    auto* adm = factory.audioDeviceModule;
    if (!adm || adm.isPlaying || adm.isRecording ||
        [adm setManualRenderingMode:YES] != 0 || !adm.isManualRenderingMode ||
        [adm setPlatformVoiceProcessingAllowed:NO] != 0 || !probe::PlatformPolicyOff(adm)) {
      std::fputs("FAIL could not prepare inactive ADM\n", stderr);
      return false;
    }
    probe::ConfigureApm(apm, true);
    const bool before = probe::ConfigMatches(apm, factory, true);
    if (!before) return false;
    const int code = drive(receive, far.data(), input.data(), kBlocks, kDelayMs, frames.data());
    const bool after = probe::ConfigMatches(apm, factory, true);
    const bool idle = adm.isManualRenderingMode && !adm.isPlaying && !adm.isRecording;
    const bool vp_off = probe::PlatformPolicyOff(adm);
    const auto* state = factory.audioProcessingState;
    std::printf("drive_code=%d receive=%d apm_readback_before=%d apm_readback_after=%d "
                "aec=%d ns=%d agc=%d hpf=%d platform_policy_off=%d adm_idle=%d "
                "render_hook=%zu capture_post=%zu valid_hook_format=%d frame_record_bytes=%zu hook_bytes=%zu\n",
                code, receive, before, after, state.echoCancellation.isSoftwareActive,
                state.noiseSuppression.isSoftwareActive, state.autoGainControl.isSoftwareActive,
                state.highPassFilter.isSoftwareActive, vp_off, idle, render_data.count, capture_data.count,
                !render_data.error && !capture_data.error, sizeof(Frame), sizeof(AudioAtHook));
    apm.renderPreProcessingDelegate = nil;
    apm.capturePostProcessingDelegate = nil;
    return code == 0 && after && idle && vp_off && render_data.count == kBlocks &&
           capture_data.count == kBlocks && !render_data.error && !capture_data.error;
  }
}
}  // namespace

int main(int argc, const char* argv[]) {
  @autoreleasepool {
    if (argc != 5 && argc != 6) return 64;
    const std::string mode = argv[2];
    const bool receive = mode == "receive";
    if ((receive && argc != 5) ||
        (!receive && (argc != 6 || (mode != "inject" && mode != "shifted")))) return 64;
    if (!probe::InitializeProcess(argv[1])) return 1;
    void* sdk = dlopen(argv[1], RTLD_NOLOAD | RTLD_NOW);
    const auto drive = sdk ? reinterpret_cast<decltype(&AftelleOfflinePlayout)>(
        dlsym(sdk, "AftelleOfflinePlayout")) : nullptr;
    if (sdk) dlclose(sdk);
    if (!drive) {
      std::fputs("FAIL offline entry unavailable\n", stderr);
      return 1;
    }
    std::vector<int16_t> far(kBlocks * kFrames), input(kBlocks * kFrames);
    const std::string fixture = argv[3];
    if (!ReadVector(fixture + ".far.s16", far) || !ReadVector(fixture + ".in.s16", input)) return 1;
    HookData render_data;
    HookData capture_data;
    std::vector<AudioAtHook> replay(kBlocks);
    if (!receive) {
      if (!ReadVector(argv[5], replay)) return 1;
      render_data.replay = &replay;
      render_data.shift = mode == "shifted" ? 3 : 0;
    }
    std::vector<Frame> frames(kBlocks);
    probe::ObservationCapture trace(40000, 5000);
    if (!trace.Attach(argv[1])) return 1;
    const bool good = RunAudit(receive, drive, render_data, capture_data, far, input, frames);
    const bool drained = trace.Detach();
    const auto& facts = trace.Facts();
    std::printf("trace_drained=%d capture_records=%zu render_records=%zu drops=%zu mode=%s\n",
                drained, facts.capture.count, facts.render.count,
                facts.capture.dropped + facts.render.dropped, mode.c_str());
    const std::string prefix = argv[4];
    if (!good || !drained || probe::interrupted) return 1;
    return WriteVector(prefix + ".transport.bin", frames) &&
           WriteVector(prefix + ".pre-in.bin", render_data.before) &&
           WriteVector(prefix + ".pre-out.bin", render_data.after) &&
           WriteVector(prefix + ".post.bin", capture_data.after) &&
           trace.Write((prefix + ".trace.bin").c_str()) ? 0 : 1;
  }
}
