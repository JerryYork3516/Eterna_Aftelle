#include "ProbeSupport.h"
#include "observation/PlayoutCapture.h"

#include <array>
#include <atomic>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

namespace {
constexpr uint32_t kRate = 48000;
constexpr size_t kFrames = 15 * kRate;
constexpr size_t kTenMs = kRate / 100;
constexpr char kRunID[] = "19C93D77-B459-4AC5-8003-FDE6EF438615";
constexpr std::array<AVAudioFrameCount, 6> kPulls{127, 64, 511, 92, 640, 289};

struct Bridge {
  void* (*create)();
  void (*destroy)(void*);
  void (*pull)(void*, const AudioTimeStamp*, uint32_t, int16_t*);
  int (*capture)(void*, const int16_t*);
  int (*contracts)();
};

struct Pcm {
  std::vector<float> capture = std::vector<float>(kFrames);
  std::vector<float> output = std::vector<float>(kFrames);
  uint32_t seed = 0x6712a831;
  size_t captured = 0;
  std::atomic<bool> error{false};
};

bool Require(bool condition, const char *message) {
  if (!condition) std::fprintf(stderr, "FAIL %s\n", message);
  return condition;
}

bool WriteFloat(const std::string& path, const std::vector<float>& pcm) {
  FILE *file = probe::OpenExclusive(path.c_str());
  if (!file) return false;
  return probe::FinishExclusive(file, path.c_str(),
      std::fwrite(pcm.data(), sizeof(float), pcm.size(), file) == pcm.size());
}
}  // namespace

@interface FixtureProcessing : NSObject <LKRTCAudioCustomProcessingDelegate>
- (instancetype)initWithPcm:(Pcm *)pcm render:(BOOL)render;
@end

@implementation FixtureProcessing {
  Pcm *_pcm;
  size_t _rate;
  size_t _channels;
  BOOL _render;
}

- (instancetype)initWithPcm:(Pcm *)pcm render:(BOOL)render {
  self = [super init];
  if (self) {
    _pcm = pcm;
    _render = render;
  }
  return self;
}

- (void)audioProcessingInitializeWithSampleRate:(size_t)rate channels:(size_t)channels {
  _rate = rate;
  _channels = channels;
}

- (void)audioProcessingProcess:(LKRTCAudioBuffer *)buffer {
  if (_channels != 1 || buffer.channels != 1 || buffer.frames * 100 != _rate) {
    _pcm->error = true;
    return;
  }
  float *samples = [buffer rawBufferForChannel:0];
  if (_render) {
    for (size_t i = 0; i < buffer.frames; ++i) {
      _pcm->seed = 1664525u * _pcm->seed + 1013904223u;
      samples[i] = static_cast<int>(_pcm->seed >> 19) - 4096;
    }
  } else if (_rate == kRate && _pcm->captured + buffer.frames <= kFrames) {
    std::copy_n(samples, buffer.frames, _pcm->capture.data() + _pcm->captured);
    _pcm->captured += buffer.frames;
  } else {
    _pcm->error = true;
  }
}

- (void)audioProcessingRelease {}
@end

namespace {
bool RunGraph(const Bridge& api, Pcm& pcm, probe::PlayoutMixerWriter mixer) {
  auto* state = &pcm;
  FixtureProcessing *render = [[FixtureProcessing alloc] initWithPcm:state render:YES];
  FixtureProcessing *capture = [[FixtureProcessing alloc] initWithPcm:state render:NO];
  LKRTCDefaultAudioProcessingModule *apm = [[LKRTCDefaultAudioProcessingModule alloc] initWithConfig:nil
      capturePostProcessingDelegate:nil renderPreProcessingDelegate:nil];
  apm.renderPreProcessingDelegate = render;
  apm.capturePostProcessingDelegate = capture;
  __attribute__((objc_precise_lifetime)) LKRTCPeerConnectionFactory *factory = [[LKRTCPeerConnectionFactory alloc]
      initWithAudioDeviceModuleType:LKRTCAudioDeviceModuleTypeAudioEngine bypassVoiceProcessing:YES
      encoderFactory:nil decoderFactory:nil audioProcessingModule:apm];
  LKRTCAudioDeviceModule *adm = factory.audioDeviceModule;
  probe::ConfigureApm(apm, true);
  if (!Require(!adm.isPlaying && !adm.isRecording && probe::ConfigMatches(apm, factory, true), "inactive ADM and AEC3")) {
    return false;
  }
  auto fine = std::unique_ptr<void, decltype(api.destroy)>(api.create(), api.destroy);
  if (!Require(bool(fine), "factory transport fixture")) return false;
  void *const fixture = fine.get();
  auto pull = api.pull;
  AVAudioFormat *native = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatInt16
      sampleRate:kRate channels:1 interleaved:YES];
  AVAudioFormat *format = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:kRate channels:1];
  AVAudioEngine *engine = [AVAudioEngine new];
  NSError *error = nil;
  if (!Require([engine enableManualRenderingMode:AVAudioEngineManualRenderingModeOffline
                                        format:format maximumFrameCount:1024 error:&error] &&
               engine.isInManualRenderingMode && engine.manualRenderingMode == AVAudioEngineManualRenderingModeOffline,
               "manual rendering without audio I/O")) return false;

  AVAudioSourceNode *source = [[AVAudioSourceNode alloc] initWithFormat:native
      renderBlock:^OSStatus(BOOL *, const AudioTimeStamp *timestamp, AVAudioFrameCount frames, AudioBufferList *data) {
        if (data->mNumberBuffers != 1 || data->mBuffers[0].mDataByteSize < frames * sizeof(int16_t)) {
          state->error = true;
          return kAudio_ParamError;
        }
        pull(fixture, timestamp, frames, static_cast<int16_t *>(data->mBuffers[0].mData));
        return noErr;
      }];
  [engine attachNode:source];
  [engine connect:source to:engine.mainMixerNode format:format];
  const auto tapped = std::make_shared<std::atomic<size_t>>(0);
  [engine.mainMixerNode installTapOnBus:0 bufferSize:480 format:nil
      block:^(AVAudioPCMBuffer *buffer, AVAudioTime *time) {
        probe::RecordPlayoutTap(mixer, buffer, time);
        tapped->fetch_add(buffer.frameLength, std::memory_order_relaxed);
      }];
  AVAudioPCMBuffer *output = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:1024];
  std::vector<int16_t> near(kFrames);
  for (size_t i = 0; i < near.size(); ++i) {
    near[i] = static_cast<int16_t>(static_cast<int>((i * 73 + i / 29) % 3049) - 1524);
  }
  const bool started = [engine startAndReturnError:&error];
  bool complete = started;
  size_t frames = 0;
  size_t fed = 0;
  for (size_t call = 0; complete && frames < kFrames && !probe::interrupted; ++call) {
    const auto count = std::min<size_t>(kPulls[call % kPulls.size()], kFrames - frames);
    complete = [engine renderOffline:static_cast<AVAudioFrameCount>(count) toBuffer:output error:&error] ==
        AVAudioEngineManualRenderingStatusSuccess && output.frameLength == count;
    if (!complete) break;
    std::copy_n(output.floatChannelData[0], count, pcm.output.data() + frames);
    frames += count;
    while (fed + kTenMs <= frames) {
      complete = api.capture(fixture, near.data() + fed) == 0;
      if (!complete) break;
      fed += kTenMs;
    }
  }
  [engine stop];
  [engine.mainMixerNode removeTapOnBus:0];
  const bool inactive = !adm.isPlaying && !adm.isRecording && !engine.isRunning;
  const size_t tapFrames = tapped->load();
  std::printf("manual_output=%zu capture_post=%zu mixer_tap=%zu adm_idle=%d\n",
              frames, pcm.captured, tapFrames, inactive);
  return Require(complete && inactive && !pcm.error && frames == kFrames &&
      pcm.captured == kFrames && tapFrames == kFrames && probe::ConfigMatches(apm, factory, true),
      "synthetic manual graph coverage and stop");
}
}  // namespace

int main(int argc, const char **argv) {
  @autoreleasepool {
    if (argc != 4 || !probe::InitializeProcess(argv[1])) return 64;
    const bool enabled = std::strcmp(argv[2], "on") == 0;
    if (!enabled && std::strcmp(argv[2], "off") != 0) return 64;
    void *sdk = dlopen(argv[1], RTLD_NOLOAD | RTLD_NOW);
    if (!sdk) return 1;
    Bridge api{};
    api.create = reinterpret_cast<decltype(api.create)>(dlsym(sdk, "AftelleOfflinePlayoutCreate"));
    api.destroy = reinterpret_cast<decltype(api.destroy)>(dlsym(sdk, "AftelleOfflinePlayoutDestroy"));
    api.pull = reinterpret_cast<decltype(api.pull)>(dlsym(sdk, "AftelleOfflinePlayoutPull"));
    api.capture = reinterpret_cast<decltype(api.capture)>(dlsym(sdk, "AftelleOfflinePlayoutCapture"));
    api.contracts = reinterpret_cast<decltype(api.contracts)>(dlsym(sdk, "AftelleOfflinePlayoutContracts"));
    dlclose(sdk);
    if (!Require(api.create && api.destroy && api.pull && api.capture && api.contracts, "offline-only entry")) return 1;
    const int contract = api.contracts();
    std::printf("recorder_contracts=%d\n", contract);
    if (contract) return 1;

    probe::ObservationCapture aec(90000, 8000);
    probe::PlayoutCapture playout(enabled ? AFTELLE_PLAYOUT_RECORD_LIMIT : 0,
                                  enabled ? AFTELLE_PLAYOUT_PCM_LIMIT : 0);
    if (!aec.Attach(argv[1]) || (enabled && !playout.Attach(argv[1], kRunID))) return 1;
    Pcm pcm;
    const bool success = RunGraph(api, pcm, playout.mixer);
    const bool playoutDrained = !enabled || playout.Detach();
    const bool aecDrained = aec.Detach();
    if (!Require(success && playoutDrained && aecDrained && (!enabled || playout.Complete()),
                 "recording complete and detached")) return 1;
    const std::string prefix = argv[3];
    if (!aec.Write((prefix + ".aec.bin").c_str()) ||
        !WriteFloat(prefix + ".mixed.f32", pcm.output) ||
        !WriteFloat(prefix + ".capture.f32", pcm.capture)) return 1;
    if (enabled && (!playout.Write((prefix + ".playout.bin").c_str()) ||
                    playout.Write((prefix + ".playout.bin").c_str()))) return 1;
    std::printf("playout_observation=%d drained=1 device_io_attempted=0\n", enabled);
    return 0;
  }
}
