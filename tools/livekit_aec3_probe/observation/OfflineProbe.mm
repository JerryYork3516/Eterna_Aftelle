// Use the existing probe's manual ADM graph and render-pre adapter.
#define main SingleArmOfflineMain
#include "../Probe.mm"
#undef main

#include "ObservationCapture.h"

namespace {
constexpr size_t kFarStart = 110 * blockFrames;
constexpr size_t kFarEnd = 490 * blockFrames;
constexpr size_t kReferenceShift = 30 * blockFrames;
constexpr size_t kFirstEchoDelay = 7 * blockFrames;
constexpr size_t kSecondEchoDelay = 9 * blockFrames + 137;

void MakeTrial(ProbePcm &pcm, bool shifted) {
  const size_t warmupFrames = warmupBlocks * blockFrames;
  std::vector<int16_t> far(fixtureFrames);
  uint32_t rng = 0xe9934e21;
  int32_t smoothed = 0;
  for (size_t i = 0; i < far.size(); ++i) {
    rng = rng * 1664525u + 1013904223u;
    smoothed = (3 * smoothed + static_cast<int32_t>(rng >> 17) - 16384) / 4;
    const size_t frame = warmupFrames + 2 * i;
    if (frame >= kFarStart && frame < kFarEnd) far[i] = static_cast<int16_t>(smoothed);
  }
  const auto physicalRender = ResampleFixture(far, sampleRate);
  const auto echo = [&](size_t frame, size_t delay) {
    const size_t start = warmupFrames + delay;
    return frame >= start && frame - start < physicalRender.size() ? physicalRender[frame - start] : 0;
  };
  const auto tone = [](size_t frame, size_t period) {
    const int phase = static_cast<int>((frame % period) * 4096 / period);
    return 2048 - 2 * std::abs(2048 - phase);
  };
  for (size_t frame = 0; frame < pcm.input.size(); ++frame) {
    const bool hasNear = (frame >= 25 * blockFrames && frame < 95 * blockFrames) ||
        (frame >= 285 * blockFrames && frame < 520 * blockFrames) ||
        (frame >= 565 * blockFrames && frame < 610 * blockFrames);
    const int near = hasNear ? tone(frame, 251) + tone(frame, 127) / 2 + tone(frame, 57) / 3 : 0;
    pcm.input[frame] = static_cast<int16_t>(near + echo(frame, kFirstEchoDelay) / 2 +
                                           echo(frame, kSecondEchoDelay) / 5);
  }
  if (shifted) {
    const size_t shift = kReferenceShift / 2;
    std::move_backward(far.begin(), far.end() - shift, far.end());
    std::fill_n(far.begin(), shift, 0);
  }
  for (size_t index = 0; index < renderRates.size(); ++index) {
    pcm.render[index] = ResampleFixture(far, renderRates[index]);
  }
}
}  // namespace

@interface FloatCapture : NSObject <LKRTCAudioCustomProcessingDelegate>
- (instancetype)initWithPcm:(ProbePcm *)pcm samples:(float *)samples;
@end

@implementation FloatCapture {
  ProbePcm *_pcm;
  float *_samples;
  BOOL _validFormat;
}

- (instancetype)initWithPcm:(ProbePcm *)pcm samples:(float *)samples {
  self = [super init];
  if (self) {
    _pcm = pcm;
    _samples = samples;
  }
  return self;
}

- (void)audioProcessingInitializeWithSampleRate:(size_t)rate channels:(size_t)channels {
  _validFormat = rate == sampleRate && channels == 1;
}

- (void)audioProcessingProcess:(LKRTCAudioBuffer *)buffer {
  if (!_validFormat || buffer.channels != 1 || buffer.frames != blockFrames) {
    _pcm->invalid = true;
    return;
  }
  const size_t offset = _pcm->captured.load(std::memory_order_relaxed);
  if (offset == captureFrames) return;
  const float *samples = [buffer rawBufferForChannel:0];
  if (!samples || !std::all_of(samples, samples + blockFrames, IsSample)) {
    _pcm->invalid = true;
    return;
  }
  std::copy_n(samples, blockFrames, _samples + offset);
  _pcm->captured.store(offset + blockFrames, std::memory_order_release);
}

- (void)audioProcessingRelease {}
@end

namespace {
bool RunFixture(ProbePcm &pcm, std::vector<float> &samples, bool cancel) {
  __attribute__((objc_precise_lifetime)) ProbeHook *render =
      [[ProbeHook alloc] initWithPcm:&pcm render:YES silent:NO];
  __attribute__((objc_precise_lifetime)) FloatCapture *capture =
      [[FloatCapture alloc] initWithPcm:&pcm samples:samples.data()];
  LKRTCDefaultAudioProcessingModule *apm = [[LKRTCDefaultAudioProcessingModule alloc]
      initWithConfig:nil capturePostProcessingDelegate:nil renderPreProcessingDelegate:nil];
  apm.renderPreProcessingDelegate = render;
  apm.capturePostProcessingDelegate = capture;
  __attribute__((objc_precise_lifetime)) ProbeInput *observer =
      [[ProbeInput alloc] initWithPcm:&pcm reject:NO];
  __attribute__((objc_precise_lifetime)) LKRTCPeerConnectionFactory *factory =
      [[LKRTCPeerConnectionFactory alloc]
          initWithAudioDeviceModuleType:LKRTCAudioDeviceModuleTypeAudioEngine bypassVoiceProcessing:YES
          encoderFactory:nil decoderFactory:nil audioProcessingModule:apm];
  LKRTCAudioDeviceModule *adm = factory.audioDeviceModule;
  if (!Require(PrepareAdm(adm) && apm.renderPreProcessingDelegate == render &&
               apm.capturePostProcessingDelegate == capture, "manual graph and hooks")) return false;
  ConfigureApm(apm, true);
  if (!Require(ConfigMatches(apm, factory, true), "fixed native APM configuration") || interrupted) return false;

  adm.observer = observer;
  if (!Require([adm initAndStartRecording] == 0, "start manual rendering")) return false;
  const bool config = ConfigMatches(apm, factory, true) && adm.isRecording &&
      adm.isManualRenderingMode && PlatformPolicyOff(adm);
  const bool captured = config && WaitForCapture(pcm, cancel ? 30 * blockFrames : captureFrames);
  const bool stopped = CheckStopped(adm, observer, pcm);
  adm.observer = nil;
  apm.renderPreProcessingDelegate = nil;
  apm.capturePostProcessingDelegate = nil;
  std::printf("manual_rendering=1 capture_frames=%zu render_blocks=%zu render_rate_hz=%zu "
              "engine_release=%u callback_counts_stable=%d device_io_attempted=0\n",
              pcm.captured.load(), pcm.renderBlocks.load(), pcm.renderRate, observer.released, stopped);
  if (!Require(stopped, "manual stop") || interrupted || !captured) return false;
  return CheckCounts(pcm, cancel ? RunMode::cancel : RunMode::matched);
}

bool WriteCapture(const std::vector<float> &samples, const char *destination) {
  static_assert(sizeof(float) == 4 && __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__);
  FILE *file = OpenExclusive(destination);
  if (!file) return false;
  const size_t written = std::fwrite(samples.data(), sizeof(float), samples.size(), file);
  return FinishExclusive(file, destination, written == samples.size());
}

bool DetachAndReport(ObservationCapture &trace) {
  if (!Require(trace.Detach(), "observation drain without overflow")) return false;
  const auto &facts = trace.Facts();
  std::printf("observed_capture_records=%zu observed_render_records=%zu capture_dropped=%zu render_dropped=%zu\n",
              facts.capture.count, facts.render.count, facts.capture.dropped, facts.render.dropped);
  return true;
}
}  // namespace

int main(int argc, const char *argv[]) {
  @autoreleasepool {
    if (!Require(argc == 5, "manual framework, arm, capture and observation output arguments") ||
        !probe::InitializeProcess(argv[1])) return 1;
    const char *arm = argv[2];
    const bool observe = std::strcmp(argv[4], "-") != 0;
    // 6.3 s at up to 3 AEC3 bands is ~31,500 capture-lane records.
    ObservationCapture trace(observe ? 40000 : 0, observe ? 5000 : 0);
    if (observe && !Require(trace.Attach(argv[1]), "same-image observation API")) return 1;
    bool passed = false;
    if (std::strcmp(arm, "reject_config") == 0 || std::strcmp(arm, "reject_graph") == 0) {
      ProbePcm pcm;
      const auto mode = std::strcmp(arm, "reject_config") == 0 ? RunMode::rejectConfig : RunMode::rejectGraph;
      passed = RunCase(pcm, mode, arm);
      return (!observe || DetachAndReport(trace)) && passed ? 0 : 1;
    }
    const bool shifted = std::strcmp(arm, "shifted") == 0;
    const bool cancel = std::strcmp(arm, "cancel") == 0;
    if (!shifted && !cancel && std::strcmp(arm, "matched") != 0) {
      if (observe) DetachAndReport(trace);
      return 64;
    }
    ProbePcm pcm;
    MakeTrial(pcm, shifted);
    std::vector<float> samples(captureFrames);
    passed = RunFixture(pcm, samples, cancel);
    if ((observe && !DetachAndReport(trace)) || !passed) return interrupted ? 130 : 1;
    if (cancel) return 0;
    if (observe && !Require(trace.Write(argv[4]), "export drained observation")) return 1;
    return Require(WriteCapture(samples, argv[3]), "export completed Float32 capture") ? 0 : 1;
  }
}
