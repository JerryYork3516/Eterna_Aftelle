#import <AVFoundation/AVFoundation.h>

#include "DeviceRoute.h"
#include "ProbeSupport.h"
#include "WaveFile.h"
#ifdef AFTELLE_AEC3_LAB_OBSERVATION
#include "observation/ObservationCapture.h"
#endif
#ifdef AFTELLE_AEC3_LAB_PLAYOUT
#include "observation/PlayoutCapture.h"
#endif

#include <algorithm>
#include <array>
#include <cerrno>
#include <chrono>
#include <cmath>
#include <csignal>
#include <cstdio>
#include <cstring>
#include <memory>
#include <mach/mach_time.h>
#include <poll.h>
#include <string>
#include <sys/stat.h>
#include <thread>
#include <unistd.h>

namespace {
using namespace std::chrono_literals;
using Clock = std::chrono::steady_clock;
constexpr int scoreSeconds = 15;
constexpr size_t maxCaptureRate = 48000;
constexpr std::array<size_t, 4> renderRates{8000, 16000, 32000, 48000};
constexpr NSInteger rejectGraph = -7702;
constexpr char uiStartLine[] = "start-authorized-local-recording\n";
constexpr char uiMicLine[] = "request-microphone-permission-only\n";
constexpr std::array<AudioObjectPropertyAddress, 2> defaultRouteProperties{{
    {kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain},
    {kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain},
}};

class CallbackGate {
 public:
  bool Arm() {
    uint32_t current = ready;
    return state.compare_exchange_strong(current, 0);
  }
  void Close() { state.fetch_or(closed); }
  bool Enter() {
    uint32_t current = state.load();
    while (current < closed) {
      if (state.compare_exchange_weak(current, current + 1)) return true;
    }
    return false;
  }
  void Leave() { state.fetch_sub(1); }
  bool Drained() const { return (state.load() & (closed - 1)) == 0; }

 private:
  static constexpr uint32_t closed = 1u << 30;
  static constexpr uint32_t ready = 1u << 31;
  std::atomic<uint32_t> state{ready};
};

class CallbackLease {
 public:
  explicit CallbackLease(CallbackGate &gate) : gate(gate), admitted(gate.Enter()) {}
  ~CallbackLease() { if (admitted) gate.Leave(); }
  CallbackLease(const CallbackLease &) = delete;
  explicit operator bool() const { return admitted; }

 private:
  CallbackGate &gate;
  const bool admitted;
};

bool OwnerPresent(pid_t owner) { return owner > 1 && getppid() == owner; }

bool Cancelled(pid_t owner) { return probe::interrupted || (owner && !OwnerPresent(owner)); }

struct DevicePcm {
  explicit DevicePcm(const std::vector<int16_t> &resident, pid_t uiOwner = 0)
      : uiOwner(uiOwner), beforeCapture(uiOwner ? scoreSeconds * maxCaptureRate : 0) {
    for (size_t i = 0; i < renderRates.size(); ++i) {
      render[i] = probe::ResampleFixture(resident, renderRates[i]);
    }
  }

  void Fail(const char *error) {
    gate.Close();
    const char *expected = nullptr;
    fault.compare_exchange_strong(expected, error);
  }

  bool Cancelled() const { return ::Cancelled(uiOwner); }
  bool BeforeComplete() const {
    if (!uiOwner) return true;
    const size_t rate = beforeRate;
    return rate && beforeFrames == scoreSeconds * rate;
  }

  const pid_t uiOwner;
  CallbackGate gate;
  std::array<std::vector<int16_t>, renderRates.size()> render;
  std::vector<int16_t> capture = std::vector<int16_t>(scoreSeconds * maxCaptureRate);
  std::vector<int16_t> beforeCapture;
  std::atomic<const char *> fault{nullptr};
  std::atomic<bool> play{false};
  std::atomic<bool> endOfFixture{false};
  std::atomic<size_t> captureRate{0};
  std::atomic<size_t> captured{0};
  std::atomic<size_t> beforeRate{0};
  std::atomic<size_t> beforeFrames{0};
  std::atomic<int> observedInputVoiceProcessing{-1};
  bool statsDrained = false;
  size_t renderRate = 0;
  size_t rendered = 0;
  size_t renderBlocks = 0;
  size_t captureClipped = 0;
  uint64_t trialHostTime = 0;
  uint64_t firstPostCallbackHostTime = 0;
  uint64_t firstBeforeHostTime = 0;
  size_t firstBeforeOffset = 0;
  AVAudioFramePosition nextBeforeSampleTime = 0;
  AVAudioCommonFormat beforeFormat = AVAudioOtherFormat;
  size_t tapFrames = 0;
  size_t tapNonzeroFrames = 0;
  double tapRate = 0;
  unsigned tapChannels = 0;
  AVAudioCommonFormat tapSampleFormat = AVAudioOtherFormat;
  bool tapInterleaved = false;
  uint64_t firstTapHostTime = 0;
  uint64_t lastTapHostTime = 0;
  size_t firstTapOffset = 0;
  size_t lastTapOffset = 0;
#ifdef AFTELLE_AEC3_LAB_PLAYOUT
  probe::PlayoutMixerWriter playoutMixer = nullptr;
#endif
};

void FeedRender(DevicePcm &pcm, float *samples, size_t frames, size_t rate) {
  std::fill_n(samples, frames, 0.0f);
  CallbackLease lease(pcm.gate);
  if (!lease || !pcm.play) return;

  const auto found = std::find(renderRates.begin(), renderRates.end(), rate);
  if (found == renderRates.end() || (pcm.renderRate && pcm.renderRate != rate)) {
    return pcm.Fail("render-pre rate changed or is unsupported");
  }
  pcm.renderRate = rate;
  const auto &render = pcm.render[found - renderRates.begin()];
  const size_t framesToCopy = std::min(frames, render.size() - pcm.rendered);
  if (!framesToCopy) return;
  ++pcm.renderBlocks;
  std::copy_n(render.data() + pcm.rendered, framesToCopy, samples);
  pcm.rendered += framesToCopy;
  if (pcm.rendered == render.size()) pcm.endOfFixture = true;
}

void SaveCapture(DevicePcm &pcm, const float *samples, size_t frames, size_t rate) {
  CallbackLease lease(pcm.gate);
  if (!lease) return;

  if (!rate || rate > maxCaptureRate || (pcm.captureRate && pcm.captureRate != rate)) {
    return pcm.Fail("capture-post rate changed or is unsupported");
  }
  pcm.captureRate = rate;
  const size_t offset = pcm.captured.load(std::memory_order_relaxed);
  if (!offset && pcm.uiOwner) pcm.firstPostCallbackHostTime = mach_absolute_time();
  const size_t framesToCopy = std::min(frames, scoreSeconds * rate - offset);
  for (size_t frame = 0; frame < framesToCopy; ++frame) {
    const float sample = samples[frame];
    if (!std::isfinite(sample)) return pcm.Fail("capture-post contains nonfinite PCM");
    const float bounded = std::clamp(sample, -32768.0f, 32767.0f);
    if (bounded != sample) ++pcm.captureClipped;
    pcm.capture[offset + frame] = static_cast<int16_t>(std::lround(bounded));
  }
  pcm.captured.store(offset + framesToCopy, std::memory_order_release);
}

void ObserveBeforeCapture(DevicePcm &pcm, AVAudioPCMBuffer *buffer, AVAudioTime *time) {
  CallbackLease lease(pcm.gate);
  if (!lease || pcm.BeforeComplete()) return;

  AVAudioFormat *format = buffer.format;
  const double sampleRate = format.sampleRate;
  const size_t frames = buffer.frameLength;
  const AVAudioCommonFormat sampleFormat = format.commonFormat;
  const bool floatingPoint = sampleFormat == AVAudioPCMFormatFloat32;
  const auto *list = buffer.audioBufferList;
  if (!frames || frames > 65536 || format.channelCount != 1 ||
      (!floatingPoint && sampleFormat != AVAudioPCMFormatInt16) || !std::isfinite(sampleRate) ||
      sampleRate < 8000 || sampleRate > maxCaptureRate || std::floor(sampleRate) != sampleRate ||
      list->mNumberBuffers != 1 || list->mBuffers[0].mNumberChannels != 1 || !list->mBuffers[0].mData ||
      list->mBuffers[0].mDataByteSize < frames * (floatingPoint ? sizeof(float) : sizeof(int16_t)) ||
      !time.isHostTimeValid || !time.hostTime || !time.isSampleTimeValid || time.sampleRate != sampleRate) {
    return pcm.Fail("invalid ADM input mixer PCM or timestamp");
  }
  const size_t rate = static_cast<size_t>(sampleRate);
  const size_t offset = pcm.beforeFrames;
  size_t start = 0;
  if (!offset) {
    if (time.hostTime < pcm.trialHostTime) {
      const double before = [AVAudioTime secondsForHostTime:pcm.trialHostTime - time.hostTime] * rate;
      if (before >= frames) return;
      start = static_cast<size_t>(std::ceil(before));
      if (start == frames) return;
    }
    pcm.beforeRate = rate;
    pcm.beforeFormat = sampleFormat;
    pcm.firstBeforeHostTime = time.hostTime;
    pcm.firstBeforeOffset = start;
  } else if (pcm.beforeRate != rate || pcm.beforeFormat != sampleFormat ||
             time.sampleTime != pcm.nextBeforeSampleTime) {
    return pcm.Fail("ADM input mixer PCM is discontinuous");
  }
  pcm.nextBeforeSampleTime = time.sampleTime + static_cast<AVAudioFramePosition>(frames);
  const size_t count = std::min(frames - start, scoreSeconds * rate - offset);
  const auto *samples = list->mBuffers[0].mData;
  if (floatingPoint) {
    for (size_t frame = 0; frame < count; ++frame) {
      const float sample = static_cast<const float *>(samples)[start + frame];
      if (!std::isfinite(sample)) return pcm.Fail("ADM input mixer PCM is nonfinite");
      pcm.beforeCapture[offset + frame] = static_cast<int16_t>(
          std::lround(std::clamp(sample * 32768.0f, -32768.0f, 32767.0f)));
    }
  } else {
    std::copy_n(static_cast<const int16_t *>(samples) + start, count, pcm.beforeCapture.data() + offset);
  }
  pcm.beforeFrames.store(offset + count, std::memory_order_release);
}

template <typename Sample>
void ObserveSamples(DevicePcm &pcm, const AudioBufferList *list, size_t frames,
                    unsigned channels, bool interleaved, uint64_t hostTime, Sample threshold) {
  const size_t buffers = interleaved ? 1 : channels;
  const size_t stride = interleaved ? channels : 1;
  if (list->mNumberBuffers != buffers) return pcm.Fail("mixer tap channel layout changed");
  for (size_t index = 0; index < buffers; ++index) {
    const auto &buffer = list->mBuffers[index];
    if (!buffer.mData || buffer.mNumberChannels != stride ||
        buffer.mDataByteSize < frames * stride * sizeof(Sample)) {
      return pcm.Fail("mixer tap buffer too short");
    }
  }

  for (size_t frame = 0; frame < frames; ++frame) {
    bool nonzero = false;
    for (size_t buffer = 0; buffer < buffers; ++buffer) {
      const auto *samples = static_cast<const Sample *>(list->mBuffers[buffer].mData);
      for (size_t channel = 0; channel < stride; ++channel) {
        const Sample sample = samples[frame * stride + channel];
        if (!std::isfinite(sample)) return pcm.Fail("mixer tap contains nonfinite PCM");
        nonzero |= sample >= threshold || sample <= -threshold;
      }
    }
    if (!nonzero) continue;
    if (!pcm.play) return pcm.Fail("nonzero mixer output before scheduled resident playback");
    if (!hostTime) return pcm.Fail("nonzero mixer tap has no host time");
    if (!pcm.tapNonzeroFrames) {
      pcm.firstTapHostTime = hostTime;
      pcm.firstTapOffset = frame;
    }
    pcm.lastTapHostTime = hostTime;
    pcm.lastTapOffset = frame;
    ++pcm.tapNonzeroFrames;
  }
  pcm.tapFrames += frames;
}

void ObserveTap(DevicePcm &pcm, AVAudioPCMBuffer *buffer, AVAudioTime *time) {
  CallbackLease lease(pcm.gate);
  if (!lease) return;

  AVAudioFormat *format = buffer.format;
  const size_t frames = buffer.frameLength;
  const unsigned channels = format.channelCount;
  if (!frames || frames > 65536 || !channels || channels > 8 ||
      !std::isfinite(format.sampleRate) || format.sampleRate <= 0 ||
      (pcm.tapRate && (pcm.tapRate != format.sampleRate || pcm.tapChannels != channels ||
                       pcm.tapSampleFormat != format.commonFormat || pcm.tapInterleaved != format.isInterleaved))) {
    return pcm.Fail("mixer tap format changed or is unsupported");
  }
  pcm.tapRate = format.sampleRate;
  pcm.tapChannels = channels;
  pcm.tapSampleFormat = format.commonFormat;
  pcm.tapInterleaved = format.isInterleaved;
#ifdef AFTELLE_AEC3_LAB_PLAYOUT
  probe::RecordPlayoutTap(pcm.playoutMixer, buffer, time);
#endif
  const auto *list = buffer.audioBufferList;
  const auto hostTime = time.isHostTimeValid ? time.hostTime : 0;
  switch (format.commonFormat) {
    case AVAudioPCMFormatFloat32:
      return ObserveSamples(pcm, list, frames, channels, format.isInterleaved, hostTime, 1.0f / 32768.0f);
    case AVAudioPCMFormatInt16:
      return ObserveSamples(pcm, list, frames, channels, format.isInterleaved, hostTime, int16_t{1});
    case AVAudioPCMFormatInt32:
      return ObserveSamples(pcm, list, frames, channels, format.isInterleaved, hostTime, int32_t{65536});
    default:
      return pcm.Fail("unsupported mixer tap sample representation");
  }
}

bool StandardMicMode() {
  return AVCaptureDevice.preferredMicrophoneMode == AVCaptureMicrophoneModeStandard &&
      AVCaptureDevice.activeMicrophoneMode == AVCaptureMicrophoneModeStandard;
}
}  // namespace

@interface DeviceHook : NSObject <LKRTCAudioCustomProcessingDelegate>
- (instancetype)initWithPcm:(std::shared_ptr<DevicePcm>)pcm output:(BOOL)output;
@end

@implementation DeviceHook {
  std::shared_ptr<DevicePcm> _pcm;
  BOOL _output;
  size_t _rate;
  size_t _channels;
}

- (instancetype)initWithPcm:(std::shared_ptr<DevicePcm>)pcm output:(BOOL)output {
  self = [super init];
  if (self) {
    _pcm = std::move(pcm);
    _output = output;
  }
  return self;
}

- (void)audioProcessingInitializeWithSampleRate:(size_t)rate channels:(size_t)channels {
  _rate = rate;
  _channels = channels;
}

- (void)audioProcessingProcess:(LKRTCAudioBuffer *)buffer {
  if (_channels != 1 || buffer.channels != 1 || !_rate || _rate % 100 ||
      buffer.frames != _rate / 100 || buffer.frames > maxCaptureRate / 100) {
    if (_output && buffer.frames <= maxCaptureRate / 100) {
      for (size_t channel = 0; channel < std::min<size_t>(buffer.channels, 8); ++channel) {
        std::fill_n([buffer rawBufferForChannel:channel], buffer.frames, 0.0f);
      }
    }
    return _pcm->Fail("expected mono 10 ms blocks from the native APM");
  }
  float *samples = [buffer rawBufferForChannel:0];
  if (_output) FeedRender(*_pcm, samples, buffer.frames, _rate);
  else SaveCapture(*_pcm, samples, buffer.frames, _rate);
}

- (void)audioProcessingRelease {}
@end

@interface DeviceObserver : NSObject <LKRTCAudioDeviceModuleDelegate>
- (instancetype)initWithPcm:(std::shared_ptr<DevicePcm>)pcm target:(probe_route::Target)target;
- (BOOL)validateLive;
- (void)printHardwareWitness;
- (void)beginStop;
- (BOOL)finishStop:(BOOL)started;
@end

@implementation DeviceObserver {
  std::shared_ptr<DevicePcm> _pcm;
  probe_route::Target _target;
  probe_route::Format _format;
  AVAudioEngine *_engine;
  AVAudioNode *_mixer;
  AVAudioMixerNode *_inputMixer;
  id _changeObserver;
  dispatch_queue_t _routeQueue;
  AudioObjectPropertyListenerBlock _routeListener;
  size_t _routeListeners;
  std::atomic<bool> _attempted;
  std::atomic<bool> _stopping;
  unsigned _created;
  unsigned _stopped;
  unsigned _released;
  BOOL _tapped;
  BOOL _inputTapped;
}

- (instancetype)initWithPcm:(std::shared_ptr<DevicePcm>)pcm target:(probe_route::Target)target {
  self = [super init];
  if (self) {
    _pcm = std::move(pcm);
    _target = target;
    std::atomic_init(&_attempted, false);
    std::atomic_init(&_stopping, false);
  }
  return self;
}

- (NSInteger)audioDeviceModule:(LKRTCAudioDeviceModule *)adm didCreateEngine:(AVAudioEngine *)engine {
  if (!engine || _created || engine.isInManualRenderingMode || _pcm->fault) {
    _pcm->Fail("device graph recreation or unexpected graph mode");
    return rejectGraph;
  }
  ++_created;
  _engine = engine;
  return 0;
}

- (NSInteger)audioDeviceModule:(LKRTCAudioDeviceModule *)adm
              willEnableEngine:(AVAudioEngine *)engine isPlayoutEnabled:(BOOL)playout
            isRecordingEnabled:(BOOL)recording isVoiceProcessingEnabled:(BOOL)voiceProcessing {
  if (engine == _engine && playout && recording && !voiceProcessing && !_pcm->fault &&
      !_pcm->Cancelled()) return 0;
  _pcm->Fail("ADM did not resolve a duplex graph with Apple VP off");
  return rejectGraph;
}

- (NSInteger)audioDeviceModule:(LKRTCAudioDeviceModule *)adm
                        engine:(AVAudioEngine *)engine configureInputFromSource:(AVAudioNode *)source
                 toDestination:(AVAudioNode *)destination withFormat:(AVAudioFormat *)format
                       context:(NSDictionary *)context {
  if (engine == _engine && [source isKindOfClass:[AVAudioInputNode class]]) {
    const bool voiceProcessing = ((AVAudioInputNode *)source).isVoiceProcessingEnabled;
    int unseen = -1;
    _pcm->observedInputVoiceProcessing.compare_exchange_strong(unseen, voiceProcessing);
    if (!voiceProcessing && destination && format.channelCount == 1 && format.sampleRate > 0) {
      if (!_pcm->uiOwner) return 0;
      if ([destination isKindOfClass:AVAudioMixerNode.class] &&
          context[kLKRTCAudioEngineInputMixerNodeKey] == destination && !_inputMixer) {
        _inputMixer = (AVAudioMixerNode *)destination;
        return 0;
      }
    }
  }
  _pcm->Fail("unexpected or VP-enabled ADM capture graph");
  return rejectGraph;
}

- (NSInteger)audioDeviceModule:(LKRTCAudioDeviceModule *)adm
                        engine:(AVAudioEngine *)engine configureOutputFromSource:(AVAudioNode *)source
                 toDestination:(AVAudioNode *)destination withFormat:(AVAudioFormat *)format
                       context:(NSDictionary *)context {
  if (engine == _engine && source == engine.mainMixerNode && destination == engine.outputNode &&
      format.channelCount == 1 && format.sampleRate > 0 && !_mixer) {
    _mixer = source;
    return 0;
  }
  _pcm->Fail("unexpected ADM output path");
  return rejectGraph;
}

- (NSInteger)audioDeviceModule:(LKRTCAudioDeviceModule *)adm
               willStartEngine:(AVAudioEngine *)engine isPlayoutEnabled:(BOOL)playout
            isRecordingEnabled:(BOOL)recording {
  if (_attempted.exchange(true) || engine != _engine || !_mixer || !playout || !recording ||
      _pcm->fault || _pcm->Cancelled()) {
    _pcm->Fail("ADM restart, cancellation or missing duplex path");
    return rejectGraph;
  }
  const char *error = nullptr;
  if (!probe_route::CheckEngine(engine, _target, _format, error)) {
    _pcm->Fail(error);
    return rejectGraph;
  }
  auto pcm = _pcm;
  @try {
    // The SDK has already connected this bus to its output node.
    const auto tapFrames = static_cast<AVAudioFrameCount>(std::ceil(_format.outputRate * 0.12));
    [_mixer installTapOnBus:0 bufferSize:tapFrames format:nil
                    block:^(AVAudioPCMBuffer *buffer, AVAudioTime *time) { ObserveTap(*pcm, buffer, time); }];
    _tapped = YES;
  } @catch (NSException *exception) {
    _pcm->Fail("could not install passive ADM mixer tap");
    return rejectGraph;
  }
  if (pcm->uiOwner) {
    @try {
      if (!_inputMixer) {
        pcm->Fail("missing SDK input mixer for before-APM capture");
        return rejectGraph;
      }
      // This bus already feeds the SDK sink. Observe it without changing connections or format.
      const double rate = [_inputMixer outputFormatForBus:0].sampleRate;
      if (!std::isfinite(rate) || rate < 8000 || rate > maxCaptureRate) {
        pcm->Fail("invalid ADM input mixer PCM or timestamp");
        return rejectGraph;
      }
      const auto inputTapFrames = static_cast<AVAudioFrameCount>(std::ceil(rate * 0.01));
      [_inputMixer installTapOnBus:0 bufferSize:inputTapFrames format:nil
                             block:^(AVAudioPCMBuffer *buffer, AVAudioTime *time) {
        ObserveBeforeCapture(*pcm, buffer, time);
      }];
      _inputTapped = YES;
    } @catch (NSException *exception) {
      pcm->Fail("could not install passive ADM input mixer tap");
      return rejectGraph;
    }
  }
  _changeObserver = [NSNotificationCenter.defaultCenter
      addObserverForName:AVAudioEngineConfigurationChangeNotification object:engine queue:nil
      usingBlock:^(NSNotification *notification) { pcm->Fail("AVAudioEngine configuration changed"); }];
  if (![self watchDefaults:pcm] || !probe_route::CheckEngine(engine, _target, _format, error) ||
      _pcm->fault || _pcm->Cancelled()) {
    _pcm->Fail(error ?: "cannot watch default Core Audio routes or start was cancelled");
    return rejectGraph;
  }
  return 0;
}

- (BOOL)watchDefaults:(const std::shared_ptr<DevicePcm> &)pcm {
  _routeQueue = dispatch_queue_create("com.eterna.aftelle.probe-route", DISPATCH_QUEUE_SERIAL);
  auto owner = pcm;
  _routeListener = ^(UInt32 count, const AudioObjectPropertyAddress *addresses) {
    owner->Fail("system default audio route notification");
  };
  for (const auto &property : defaultRouteProperties) {
    if (AudioObjectAddPropertyListenerBlock(kAudioObjectSystemObject,
                                           &property, _routeQueue, _routeListener)) return NO;
    ++_routeListeners;
  }
  return YES;
}

- (void)printHardwareWitness {
  std::printf("input=TinyUSB device_id=%u rate=%.0f channels=%u "
              "output=Mac_mini_speaker device_id=%u rate=%.0f channels=%u "
              "platform_vp=off mic_mode=Standard route_topology=%s\n",
              _target.input, _format.inputRate, _format.inputChannels,
              _target.output, _format.outputRate, _format.outputChannels,
              _format.sharedAggregate ? "shared_aggregate" : "direct");
  if (_pcm->uiOwner) {
    // validateLive just checked the actual I/O units, live defaults, and Standard Mic Mode.
    std::printf("fact_route_input=TinyUSB\nfact_route_output=Mac_mini_speaker\nfact_route_topology=%s\n"
                "fact_route_input_default_match=1\nfact_route_output_default_match=1\n"
                "fact_hw_input_rate_hz=%.0f\nfact_hw_input_channels=%u\n"
                "fact_hw_output_rate_hz=%.0f\nfact_hw_output_channels=%u\n"
                "fact_standard_mic_mode=1\n",
                _format.sharedAggregate ? "shared_aggregate" : "direct",
                _format.inputRate, _format.inputChannels, _format.outputRate, _format.outputChannels);
  }
}

- (BOOL)validateLive {
  const char *error = nullptr;
  probe_route::Format actual;
  if (_pcm->fault) return NO;
  if (!_engine.isRunning || !probe_route::CheckEngine(_engine, _target, actual, error) ||
      !(actual == _format) || !StandardMicMode()) {
    _pcm->Fail(error ?: "running graph, hardware format or Standard Mic Mode changed");
    return NO;
  }
  return YES;
}

- (void)releaseObservation {
  while (_routeListeners) {
    const auto &property = defaultRouteProperties[--_routeListeners];
    if (AudioObjectRemovePropertyListenerBlock(kAudioObjectSystemObject,
                                              &property, _routeQueue, _routeListener)) {
      _pcm->Fail("could not remove default route listener");
    }
  }
  if (_routeQueue) dispatch_sync(_routeQueue, ^{});
  _routeListener = nil;
  _routeQueue = nil;
  if (_changeObserver) {
    [NSNotificationCenter.defaultCenter removeObserver:_changeObserver];
    _changeObserver = nil;
  }
  if (_tapped) {
    @try {
      [_mixer removeTapOnBus:0];
      _tapped = NO;
    } @catch (NSException *exception) {
      _pcm->Fail("could not remove passive mixer tap");
    }
  }
  if (!_tapped) _mixer = nil;
  if (_inputTapped) {
    @try {
      [_inputMixer removeTapOnBus:0];
      _inputTapped = NO;
    } @catch (NSException *exception) {
      _pcm->Fail("could not remove passive ADM input mixer tap");
    }
  }
  if (!_inputTapped) _inputMixer = nil;
}

- (NSInteger)audioDeviceModule:(LKRTCAudioDeviceModule *)adm
                 didStopEngine:(AVAudioEngine *)engine isPlayoutEnabled:(BOOL)playout
            isRecordingEnabled:(BOOL)recording {
  ++_stopped;
  if (!_stopping || engine.isRunning) _pcm->Fail("device graph stopped unexpectedly");
  [self releaseObservation];
  return 0;
}

- (NSInteger)audioDeviceModule:(LKRTCAudioDeviceModule *)adm
              didDisableEngine:(AVAudioEngine *)engine isPlayoutEnabled:(BOOL)playout
            isRecordingEnabled:(BOOL)recording {
  if (_attempted && !_stopping) _pcm->Fail("ADM disabled the running graph");
  [self releaseObservation];
  return 0;
}

- (NSInteger)audioDeviceModule:(LKRTCAudioDeviceModule *)adm willReleaseEngine:(AVAudioEngine *)engine {
  ++_released;
  if (engine.isRunning) _pcm->Fail("released graph reports it is running");
  [self releaseObservation];
  return 0;
}

- (void)audioDeviceModuleDidUpdateDevices:(LKRTCAudioDeviceModule *)adm {
  if (_attempted && !_stopping) _pcm->Fail("SDK audio device list changed during the trial");
}

- (void)audioDeviceModule:(LKRTCAudioDeviceModule *)adm didReceiveSpeechActivityEvent:(LKRTCSpeechActivityEvent)event {}

- (void)beginStop {
  _stopping = true;
  _pcm->gate.Close();
}

- (BOOL)finishStop:(BOOL)started {
  const bool clear = !_engine.isRunning && !_tapped && !_inputTapped && !_changeObserver && !_routeListeners &&
                     _created == _released && (!started || _stopped == 1);
  if (!_engine.isRunning) {
    [self releaseObservation];
    _engine = nil;
  }
  return clear;
}
@end

namespace {
bool FailMessage(const char *message) {
  std::fprintf(stderr, "FAIL %s\n", message);
  return false;
}

bool HasDeviceAuthorization(int argc, const char *argv[]) {
  const bool terminal = argc == 5 && std::strcmp(argv[0], "--device") == 0;
  const bool ui = argc == 6 && std::strcmp(argv[0], "--device-ui") == 0;
  return (terminal || ui) && std::strcmp(argv[1], "--authorize-device") == 0 &&
      std::strcmp(argv[2], "--standard-mic-mode") == 0 && argv[3][0] == '/' && argv[4][0] == '/';
}

bool IsCanonicalUuid(const char *value) {
  if (std::strlen(value) != 36) return false;
  for (size_t i = 0; i < 36; ++i) {
    const char ch = value[i];
    if (i == 8 || i == 13 || i == 18 || i == 23) {
      if (ch != '-') return false;
    } else if (!((ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F'))) {
      return false;
    }
  }
  return true;
}

template <size_t N>
bool ReadUIAuthorization(int fd, pid_t owner, const char (&token)[N]) {
  struct stat info{};
  if (!OwnerPresent(owner) || fstat(fd, &info) != 0 || !S_ISFIFO(info.st_mode)) return false;

  // Read the complete one-line message. The extra byte detects a trailing payload.
  std::array<char, N> received{};
  size_t length = 0;
  const auto deadline = Clock::now() + 5s;
  while (!probe::interrupted && OwnerPresent(owner) && Clock::now() < deadline) {
    pollfd input{fd, POLLIN, 0};
    const int ready = poll(&input, 1, 50);
    if (ready < 0 && errno == EINTR) continue;
    if (ready < 0 || (input.revents & (POLLERR | POLLNVAL))) return false;
    if (!ready) continue;

    const ssize_t count = read(fd, received.data() + length, received.size() - length);
    if (count < 0 && (errno == EINTR || errno == EAGAIN)) continue;
    if (count < 0) return false;
    if (count == 0) return length == N - 1 && !Cancelled(owner);
    length += static_cast<size_t>(count);
    if (length == received.size() || std::memcmp(received.data(), token, length) != 0) return false;
  }
  return false;
}

const char *MicrophoneStatus() {
  switch ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio]) {
    case AVAuthorizationStatusAuthorized: return "authorized";
    case AVAuthorizationStatusNotDetermined: return "not_determined";
    case AVAuthorizationStatusDenied: return "denied";
    case AVAuthorizationStatusRestricted: return "restricted";
  }
  return "unknown";
}

bool VerifyStandaloneApm() {
  // Initializing a factory would configure HAL notifications. This preflight uses only the linked software APM.
  LKRTCDefaultAudioProcessingModule *apm = [LKRTCDefaultAudioProcessingModule new];
  probe::ConfigureApm(apm, true);
  LKRTCAudioProcessingConfig *config = apm.config;
  return config && config.isEchoCancellationEnabled && !config.isNoiseSuppressionEnabled &&
      !config.isAutoGainControl1Enabled && !config.isAutoGainControl2Enabled && !config.isHighpassFilterEnabled;
}

void ReportPreflight(const char *gate, const char *state, const char *detail = nullptr) {
  std::printf("preflight_%s=%s\n", gate, state);
  if (detail) std::fprintf(stderr, "preflight_%s: %s\n", gate, detail);
}

int RunUIPreflight(const char *residentPath, const char *capturePath) {
  const char *error = nullptr;
  probe_route::Target target;
  const bool routeReady = probe_route::SelectDefaults(target, error);
  ReportPreflight("route", routeReady ? "ready" : "blocked", error);
  ReportPreflight("mic", MicrophoneStatus());
  ReportPreflight("mic_mode", StandardMicMode() ? "standard" : "nonstandard");

  if (std::strcmp(residentPath, "-") == 0) {
    ReportPreflight("resident", "missing");
  } else {
    std::vector<int16_t> resident;
    const bool valid = probe_wave::LoadResident(residentPath, resident, error);
    ReportPreflight("resident", valid ? "ready" : "invalid", error);
  }

  const bool storageReady = probe_wave::CheckCapturePath(capturePath, error);
  ReportPreflight("storage", storageReady ? "ready" : "blocked", error);
  ReportPreflight("apm", VerifyStandaloneApm() ? "verified_stopped" : "failed");
  ReportPreflight("apm_scope", "standalone_factory_rechecked_at_device_start");
  return 0;
}

bool WaitForMicAuthorization(pid_t owner = 0) {
  if (Cancelled(owner)) return false;
  const auto status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
  if (status == AVAuthorizationStatusAuthorized) return true;
  if (status != AVAuthorizationStatusNotDetermined) {
    return FailMessage("macOS denied microphone access for this launch context");
  }

  if (!owner) std::puts("请在 macOS 授权面板确认麦克风权限。等待期间不会打开设备流。");
  if (Cancelled(owner)) return false;
  auto response = std::make_shared<std::atomic<int>>(0);
  [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL granted) {
    response->store(granted ? 1 : -1);
  }];
  const auto deadline = Clock::now() + 60s;
  while (!Cancelled(owner) && !response->load() && Clock::now() < deadline) {
    std::this_thread::sleep_for(50ms);
  }
  return (!Cancelled(owner) && response->load() == 1 &&
          [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] == AVAuthorizationStatusAuthorized) ||
      FailMessage("microphone authorization was not granted or timed out");
}

int RunUIMicRequest() {
  const auto owner = getppid();
  if (std::signal(SIGPIPE, SIG_IGN) == SIG_ERR) {
    FailMessage("could not protect UI cleanup after the parent closes its pipes");
    return 1;
  }
  if (!ReadUIAuthorization(STDIN_FILENO, owner, uiMicLine)) {
    FailMessage("UI microphone permission mode requires the exact authorization line and EOF from its parent control pipe");
    return Cancelled(owner) ? 130 : 64;
  }

  const bool granted = WaitForMicAuthorization(owner);
  ReportPreflight("mic", MicrophoneStatus());
  if (Cancelled(owner)) return 130;
  return granted ? 0 : 1;
}

bool WaitForDrain(DevicePcm &pcm) {
  const auto deadline = Clock::now() + 1s;
  while (!pcm.gate.Drained() && Clock::now() < deadline) std::this_thread::sleep_for(2ms);
  return pcm.gate.Drained();
}

template <typename Start, typename Score, typename Stop>
bool RunTrial(DevicePcm &pcm, Start start, Score score, Stop stop) {
  if (pcm.Cancelled()) return false;
  const bool started = start();
  const bool accepted = started && !pcm.fault && !pcm.Cancelled() && score();
  pcm.gate.Close();
  if (pcm.uiOwner) {
    std::puts("phase=stopping");
    std::fflush(stdout);
  }
  const bool stopped = stop(started);
  pcm.statsDrained = WaitForDrain(pcm);
  std::printf("adm_stop_release=%d admitted_probe_callbacks_drained=%d\n", stopped, pcm.statsDrained);
  if (pcm.uiOwner) {
    std::printf("fact_adm_stop_release=%d\nfact_callbacks_drained=%d\n", stopped, pcm.statsDrained);
  }
  return accepted && stopped && pcm.statsDrained && !pcm.fault && !pcm.Cancelled();
}

void Cue(const DevicePcm &pcm, const char *phase, const char *terminalMessage) {
  if (pcm.uiOwner) {
    std::printf("phase=%s\n", phase);
    std::fflush(stdout);
  } else {
    std::puts(terminalMessage);
  }
}

bool RunScore(DevicePcm &pcm, DeviceObserver *observer, LKRTCAudioDeviceModule *adm,
              LKRTCDefaultAudioProcessingModule *apm, LKRTCPeerConnectionFactory *factory) {
  if (pcm.Cancelled() || !adm.isRecording || adm.isManualRenderingMode || !probe::PlatformPolicyOff(adm) ||
      !probe::ConfigMatches(apm, factory, true) || ![observer validateLive]) {
    return FailMessage("active device route, mode or native APM configuration did not qualify");
  }

  [observer printHardwareWitness];
  const auto start = Clock::now();
  auto nextRouteCheck = start + 100ms;
  pcm.trialHostTime = mach_absolute_time();
  if (!pcm.gate.Arm()) return false;
  Cue(pcm, "solo", "开始。现在请独自持续朗读。");
  bool recovering = false;
  bool quiet = false;
  while (!pcm.fault && !pcm.Cancelled()) {
    const auto now = Clock::now();
    const auto elapsed = now - start;
    if (now >= nextRouteCheck) {
      if (![observer validateLive]) return false;
      nextRouteCheck = now + 100ms;
    }
    if (elapsed >= 3s && !pcm.play.exchange(true)) {
      Cue(pcm, "overlap", "居民开始播放。请继续朗读，保持双讲。");
    }
    if (pcm.endOfFixture && !recovering && !quiet) {
      recovering = true;
      Cue(pcm, "recovery", "居民播放即将结束。请继续朗读，观察声音恢复。");
    }
    if (elapsed >= 11s && !quiet) {
      if (!pcm.endOfFixture) return FailMessage("resident render-pre did not finish before quiet phase");
      quiet = true;
      Cue(pcm, "quiet", "请停止讲话，保持安静。");
    }
    const size_t rate = pcm.captureRate;
    if (elapsed >= 15s && rate && pcm.captured == scoreSeconds * rate && pcm.BeforeComplete()) {
      return [observer validateLive];
    }
    if (elapsed >= 15500ms) {
      return FailMessage(pcm.BeforeComplete() ? "did not collect a full 15 seconds of capture-post" :
                         "did not collect a full 15 seconds of ADM input mixer PCM");
    }
    std::this_thread::sleep_for(5ms);
  }
  return false;
}

bool StopDevice(LKRTCAudioDeviceModule *adm, DeviceObserver *observer, bool started, bool reportStatus) {
  [observer beginStop];
  const NSInteger status = [adm stopRecording];
  if (reportStatus) std::printf("fact_native_stop_status=%ld\n", static_cast<long>(status));
  if (status) {
    const NSInteger fallback = [adm setEngineAvailability:LKRTCAudioEngineAvailability{NO, NO}];
    if (reportStatus) std::printf("fact_native_disable_fallback_status=%ld\n", static_cast<long>(fallback));
  }
  const bool released = [observer finishStop:started];
  return !status && !adm.isRecording && !adm.isPlaying && released;
}

void ReportApmWitness(const char *stage, LKRTCDefaultAudioProcessingModule *apm,
                      LKRTCPeerConnectionFactory *factory, LKRTCAudioDeviceModule *adm) {
  LKRTCAudioProcessingConfig *config = apm.config;
  LKRTCAudioProcessingState *apmState = factory.audioProcessingState;
  if (config) {
    std::printf("fact_apm_%s_aec3=%d\nfact_apm_%s_ns=%d\nfact_apm_%s_gc1=%d\n"
                "fact_apm_%s_gc2=%d\nfact_apm_%s_hpf=%d\n",
                stage, config.isEchoCancellationEnabled, stage, config.isNoiseSuppressionEnabled,
                stage, config.isAutoGainControl1Enabled, stage, config.isAutoGainControl2Enabled,
                stage, config.isHighpassFilterEnabled);
  }
  if (apmState.hasAudioProcessingModule) {
    std::printf("fact_apm_%s_factory_aec3=%d\n", stage, apmState.echoCancellation.isSoftwareActive);
  }
  LKRTCPlatformAudioProcessingState *vp = adm.platformAudioProcessingState;
  if (vp) {
    std::printf("fact_vp_%s_allowed=%d\nfact_vp_%s_requested=%d\nfact_vp_%s_active=%d\n"
                "fact_vp_%s_scope=%s\n",
                stage, adm.isPlatformVoiceProcessingAllowed, stage, vp.isVoiceProcessingEnabledRequested,
                stage, vp.isVoiceProcessingEnabledActive, stage, adm.isEngineRunning ? "running" : "stopped");
  }
}

bool RunHardware(const probe_route::Target &target, const std::shared_ptr<DevicePcm> &owner) {
  auto &pcm = *owner;
  if (pcm.Cancelled()) return false;
  @autoreleasepool {
    __attribute__((objc_precise_lifetime)) DeviceHook *render = [[DeviceHook alloc] initWithPcm:owner output:YES];
    __attribute__((objc_precise_lifetime)) DeviceHook *capture = [[DeviceHook alloc] initWithPcm:owner output:NO];
    __attribute__((objc_precise_lifetime)) DeviceObserver *observer =
        [[DeviceObserver alloc] initWithPcm:owner target:target];
    LKRTCDefaultAudioProcessingModule *apm = [[LKRTCDefaultAudioProcessingModule alloc]
        initWithConfig:nil capturePostProcessingDelegate:nil renderPreProcessingDelegate:nil];
    apm.renderPreProcessingDelegate = render;
    apm.capturePostProcessingDelegate = capture;
    __attribute__((objc_precise_lifetime)) LKRTCPeerConnectionFactory *factory = [[LKRTCPeerConnectionFactory alloc]
        initWithAudioDeviceModuleType:LKRTCAudioDeviceModuleTypeAudioEngine bypassVoiceProcessing:YES
        encoderFactory:nil decoderFactory:nil audioProcessingModule:apm];
    LKRTCAudioDeviceModule *adm = factory.audioDeviceModule;
    probe::ConfigureApm(apm, true);
    const bool configured = adm && !adm.isManualRenderingMode && !adm.isRecording && !adm.isPlaying &&
        [adm setPlatformVoiceProcessingAllowed:NO] == 0 && probe::PlatformPolicyOff(adm) &&
        probe::ConfigMatches(apm, factory, true) && apm.renderPreProcessingDelegate == render &&
        apm.capturePostProcessingDelegate == capture;
    if (pcm.uiOwner) ReportApmWitness("pre", apm, factory, adm);
    if (!configured) {
      return FailMessage("device ADM policy or native APM configuration did not qualify before start");
    }

    adm.observer = observer;
    const bool passed = RunTrial(pcm, [&] {
      if (pcm.uiOwner) std::puts("fact_native_start_attempted=1");
      const NSInteger status = [adm initAndStartRecording];
      if (pcm.uiOwner) {
        std::printf("fact_native_start_status=%ld\nfact_native_started=%d\n",
                    static_cast<long>(status), adm.isRecording && adm.isEngineRunning);
        if (status == 0) ReportApmWitness("post", apm, factory, adm);
      }
      return status == 0 || FailMessage("native ADM start failed");
    }, [&] { return RunScore(pcm, observer, adm, apm, factory); },
       [&](bool started) { return StopDevice(adm, observer, started, pcm.uiOwner != 0); });
    adm.observer = nil;
    apm.renderPreProcessingDelegate = nil;
    apm.capturePostProcessingDelegate = nil;
    return passed;
  }
}

bool EvidenceComplete(const DevicePcm &pcm) {
  const auto rate = std::find(renderRates.begin(), renderRates.end(), pcm.renderRate);
  return rate != renderRates.end() && pcm.rendered == pcm.render[rate - renderRates.begin()].size() &&
      pcm.captureRate && pcm.captured == scoreSeconds * pcm.captureRate &&
      pcm.tapNonzeroFrames >= pcm.tapRate / 10 && pcm.firstTapHostTime &&
      pcm.lastTapHostTime > pcm.firstTapHostTime && pcm.BeforeComplete();
}

void ReportPcmWitness(const DevicePcm &pcm) {
  std::printf("render_pre_rate=%zu blocks_during_playback=%zu resident_frames=%zu "
              "capture_post_rate=%zu mono_frames=%zu pcm16_clipped=%zu\n",
              pcm.renderRate, pcm.renderBlocks, pcm.rendered, pcm.captureRate.load(),
              pcm.captured.load(), pcm.captureClipped);
  std::printf("mixer_tap_rate=%.0f channels=%u frames=%zu nonzero_frames=%zu "
              "first_host_ticks=%llu first_frame_offset=%zu last_host_ticks=%llu last_frame_offset=%zu\n",
              pcm.tapRate, pcm.tapChannels, pcm.tapFrames, pcm.tapNonzeroFrames,
              static_cast<unsigned long long>(pcm.firstTapHostTime), pcm.firstTapOffset,
              static_cast<unsigned long long>(pcm.lastTapHostTime), pcm.lastTapOffset);
  if (pcm.uiOwner) {
    std::puts("fact_capture_before_source=adm_input_mixer_pre_apm");
    std::printf("capture_before_rate=%zu capture_before_frames=%zu capture_before_first_host_ticks=%llu "
                "capture_before_first_frame_offset=%zu capture_post_first_callback_host_ticks=%llu "
                "trial_start_host_ticks=%llu\n",
                pcm.beforeRate.load(), pcm.beforeFrames.load(),
                static_cast<unsigned long long>(pcm.firstBeforeHostTime), pcm.firstBeforeOffset,
                static_cast<unsigned long long>(pcm.firstPostCallbackHostTime),
                static_cast<unsigned long long>(pcm.trialHostTime));
  }
}

bool TestPcm() {
  DevicePcm pcm({0, 1200, -600, 0});
  std::array<float, 8> samples{};
  if (!pcm.gate.Arm()) return false;
  FeedRender(pcm, samples.data(), samples.size(), 48000);
  if (pcm.rendered) return false;
  pcm.play = true;
  FeedRender(pcm, samples.data(), samples.size(), 48000);
  if (!pcm.endOfFixture || samples != std::array<float, 8>{0, 600, 1200, 300, -600, -300, 0, 0}) {
    return false;
  }
  SaveCapture(pcm, samples.data(), samples.size(), 48000);
  AVAudioFormat *format = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:48000 channels:1];
  AVAudioPCMBuffer *buffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:8];
  buffer.frameLength = 8;
  std::copy(samples.begin(), samples.end(), buffer.floatChannelData[0]);
  ObserveTap(pcm, buffer, [AVAudioTime timeWithHostTime:321]);
  pcm.gate.Close();
  SaveCapture(pcm, samples.data(), samples.size(), 48000);
  return pcm.gate.Drained() && !pcm.fault && pcm.captured == 8 && pcm.capture[2] == 1200 &&
      pcm.tapFrames == 8 && pcm.tapNonzeroFrames == 5 && pcm.firstTapHostTime == 321 &&
      pcm.firstTapOffset == 1 && pcm.lastTapOffset == 5;
}

bool TestBeforeCapture() {
  DevicePcm pcm({0}, getppid());
  constexpr double rate = 48000;
  AVAudioFormat *format = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:rate channels:1];
  AVAudioPCMBuffer *buffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:8];
  buffer.frameLength = 8;
  const std::array<float, 8> samples{0.0f, 0.0f, 0.0f, -1.0f, 0.5f, 1.0f, 0.0f, 0.0f};
  std::copy(samples.begin(), samples.end(), buffer.floatChannelData[0]);
  const uint64_t host = [AVAudioTime hostTimeForSeconds:1];
  pcm.trialHostTime = host + [AVAudioTime hostTimeForSeconds:2.5 / rate];
  if (!pcm.gate.Arm()) return false;
  ObserveBeforeCapture(pcm, buffer, [[AVAudioTime alloc] initWithHostTime:host sampleTime:100 atRate:rate]);
  if (pcm.fault || pcm.beforeFrames != 5 || pcm.firstBeforeOffset != 3 || pcm.firstBeforeHostTime != host ||
      pcm.beforeCapture[0] != -32768 || pcm.beforeCapture[1] != 16384 || pcm.beforeCapture[2] != 32767) {
    return false;
  }
  ObserveBeforeCapture(pcm, buffer, [[AVAudioTime alloc] initWithHostTime:host + 5000 sampleTime:108 atRate:rate]);
  if (pcm.fault || pcm.beforeFrames != 13) return false;
  ObserveBeforeCapture(pcm, buffer, [[AVAudioTime alloc] initWithHostTime:host + 10000 sampleTime:117 atRate:rate]);
  if (!pcm.fault || pcm.beforeFrames != 13 || pcm.BeforeComplete() || !pcm.gate.Drained()) return false;

  DevicePcm intPcm({0}, getppid());
  AVAudioFormat *intFormat = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatInt16
                                                              sampleRate:rate channels:1 interleaved:YES];
  AVAudioPCMBuffer *intBuffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:intFormat frameCapacity:8];
  intBuffer.frameLength = 8;
  std::fill_n(intBuffer.int16ChannelData[0], 8, int16_t{-2345});
  intPcm.trialHostTime = host;
  if (!intPcm.gate.Arm()) return false;
  ObserveBeforeCapture(intPcm, intBuffer, [[AVAudioTime alloc] initWithHostTime:host sampleTime:100 atRate:rate]);
  return !intPcm.fault && intPcm.beforeFrames == 8 && intPcm.beforeCapture[7] == -2345;
}

bool TestRollback() {
  DevicePcm pcm({0});
  bool continued = false;
  bool rolledBack = false;
  const bool accepted = RunTrial(pcm, [] { return false; }, [&] {
    continued = true;
    return true;
  }, [&](bool started) {
    rolledBack = !started && !pcm.gate.Arm();
    return rolledBack;
  });
  DevicePcm mismatch({0});
  bool stoppedAfterStart = false;
  const bool activated = RunTrial(mismatch, [] { return true; }, [&] {
    mismatch.Fail("simulated active route mismatch");
    return false;
  }, [&](bool started) {
    stoppedAfterStart = started && !mismatch.gate.Arm();
    return stoppedAfterStart;
  });

  DevicePcm interruptedTrial({0});
  bool stoppedAfterInterrupt = false;
  const bool interruptedAccepted = RunTrial(interruptedTrial, [] { return true; }, [] {
    return std::raise(SIGINT) == 0;
  }, [&](bool started) {
    stoppedAfterInterrupt = started && !interruptedTrial.gate.Arm();
    return stoppedAfterInterrupt;
  });
  const bool signalObserved = probe::interrupted.exchange(false);

  CallbackGate gate;
  if (!gate.Arm() || !gate.Enter()) return false;
  gate.Close();
  const bool refused = !gate.Enter() && !gate.Drained();
  gate.Leave();
  return !accepted && !continued && rolledBack && !activated && stoppedAfterStart &&
      !interruptedAccepted && stoppedAfterInterrupt && signalObserved && refused && gate.Drained();
}

bool TestUIAuthorization() {
  const auto owner = getppid();
  const auto admits = [&](const char *message, pid_t expectedOwner, const auto &token) {
    int pipeEnds[2];
    if (pipe(pipeEnds) != 0) return false;
    const auto length = std::strlen(message);
    const bool wrote = write(pipeEnds[1], message, length) == static_cast<ssize_t>(length);
    close(pipeEnds[1]);
    const bool accepted = wrote && ReadUIAuthorization(pipeEnds[0], expectedOwner, token);
    close(pipeEnds[0]);
    return accepted;
  };
  return !admits("", owner, uiStartLine) && !admits("start-authorized-local-recording", owner, uiStartLine) &&
      !admits("start-authorized-local-recording\nagain\n", owner, uiStartLine) &&
      !admits(uiStartLine, 1, uiStartLine) && admits(uiStartLine, owner, uiStartLine) &&
      !admits(uiMicLine, owner, uiStartLine) && !admits(uiStartLine, owner, uiMicLine) &&
      admits(uiMicLine, owner, uiMicLine);
}

int SelfTest() {
  const char *missing[] = {"--device", "--standard-mic-mode", "/tmp/in", "/tmp/out"};
  const char *approved[] = {"--device", "--authorize-device", "--standard-mic-mode", "/tmp/in", "/tmp/out"};
  const char *ui[] = {"--device-ui", "--authorize-device", "--standard-mic-mode", "/tmp/in", "/tmp/out",
                      "01234567-89AB-CDEF-0123-456789ABCDEF"};
  if (HasDeviceAuthorization(4, missing) || !HasDeviceAuthorization(5, approved) ||
      HasDeviceAuthorization(5, ui) || !HasDeviceAuthorization(6, ui) || !IsCanonicalUuid(ui[5]) ||
      IsCanonicalUuid("01234567-89AB-CDEF-0123-456789ABCDEG") || IsCanonicalUuid("01234567-89AB") ||
      !TestUIAuthorization() ||
      !TestRollback() || !TestPcm() || !TestBeforeCapture() || !probe_wave::SelfTest()) {
    FailMessage("device harness self-test");
    return 1;
  }
  std::puts("device_harness_self_test=PASS device_io_attempted=0");
  return 0;
}

int RunDevice(int argc, const char *argv[], const char *sdkImage) {
  using probe::interrupted;
  if (argc == 1 && std::strcmp(argv[0], "--device-self-test") == 0) return SelfTest();
  if (std::strcmp(argv[0], "--ui-preflight") == 0) {
    if (argc == 3 && (argv[1][0] == '/' || std::strcmp(argv[1], "-") == 0) && argv[2][0] == '/') {
      return RunUIPreflight(argv[1], argv[2]);
    }
    FailMessage("UI preflight requires absolute paths, or '-' for the resident asset");
    return 64;
  }

  if (std::strcmp(argv[0], "--ui-request-mic") == 0) {
    if (argc == 1) return RunUIMicRequest();
    FailMessage("UI microphone permission mode takes no arguments");
    return 64;
  }

  const bool ui = std::strcmp(argv[0], "--device-ui") == 0;
#ifdef AFTELLE_AEC3_LAB_OBSERVATION
  if (!ui) {
    FailMessage("observed SDK requires the single-use DEBUG application gate");
    return 64;
  }
#endif
  if (!HasDeviceAuthorization(argc, argv) || (!ui && (!isatty(STDIN_FILENO) || !isatty(STDOUT_FILENO)))) {
    FailMessage("device mode requires both authorization flags and absolute paths; Terminal mode also requires a tty");
    return 64;
  }
  if (ui && std::signal(SIGPIPE, SIG_IGN) == SIG_ERR) {
    FailMessage("could not protect UI cleanup after the parent closes its pipes");
    return 1;
  }
  const pid_t owner = ui ? getppid() : 0;
  if (ui) {
    if (!IsCanonicalUuid(argv[5])) {
      FailMessage("UI device mode requires a canonical run UUID");
      return 64;
    }
    std::printf("run_id=%s\n", argv[5]);
  }
  if (ui && !ReadUIAuthorization(STDIN_FILENO, owner, uiStartLine)) {
    FailMessage("UI device mode requires the exact authorization line and EOF from its parent control pipe");
    return interrupted || !OwnerPresent(owner) ? 130 : 64;
  }

  const char *error = nullptr;
  const std::string captureBeforePath = ui ? std::string(argv[4]) + ".pre.wav" : "";
#ifdef AFTELLE_AEC3_LAB_OBSERVATION
  const std::string observationPath = std::string(argv[4]) + ".observation.bin";
  if (!probe_wave::CheckCapturePath(observationPath.c_str(), error)) {
    FailMessage(error);
    return 1;
  }
#endif
#ifdef AFTELLE_AEC3_LAB_PLAYOUT
  const std::string playoutPath = std::string(argv[4]) + ".playout.bin";
  if (!probe_wave::CheckCapturePath(playoutPath.c_str(), error)) {
    FailMessage(error);
    return 1;
  }
#endif
  std::vector<int16_t> resident;
  probe_route::Target target;
  if (!probe_wave::LoadResident(argv[3], resident, error) ||
      !probe_wave::CheckCapturePath(argv[4], error) ||
      (ui && !probe_wave::CheckCapturePath(captureBeforePath.c_str(), error)) ||
      !probe_route::SelectDefaults(target, error)) {
    FailMessage(error);
    return 1;
  }
  if (ui) {
    if ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] != AVAuthorizationStatusAuthorized) {
      FailMessage("UI device mode requires existing microphone authorization; no permission was requested");
      return 1;
    }
  } else if (!WaitForMicAuthorization()) {
    return interrupted ? 130 : 1;
  }
  if (!probe_route::SelectDefaults(target, error) || !StandardMicMode()) {
    FailMessage(error ?: "confirm Standard Mic Mode in Control Center");
    return 1;
  }

  auto pcm = std::make_shared<DevicePcm>(resident, owner);
  if (pcm->Cancelled()) return 130;
#ifdef AFTELLE_AEC3_LAB_OBSERVATION
  probe::ObservationCapture observation(90000, 8000);
  if (!observation.Attach(sdkImage)) {
    FailMessage("same-image observation attachment failed");
    return 1;
  }
#endif
#ifdef AFTELLE_AEC3_LAB_PLAYOUT
  probe::PlayoutCapture playout;
  if (!playout.Attach(sdkImage, argv[5])) {
    FailMessage("playout observation attachment failed");
    return 1;
  }
  pcm->playoutMixer = playout.mixer;
#endif
  if (!ui) std::puts("15 秒试验即将开始。看到提示再讲话，Ctrl-C 取消。");
  const bool qualified = RunHardware(target, pcm);
#ifdef AFTELLE_AEC3_LAB_PLAYOUT
  if (!playout.Detach()) {
    FailMessage("playout observation drain failed");
    return 1;
  }
#endif
#ifdef AFTELLE_AEC3_LAB_OBSERVATION
  if (!observation.Detach()) {
    FailMessage("observation drain or record capacity failed");
    return 1;
  }
#endif
  bool evidenceComplete = qualified && EvidenceComplete(*pcm);
#ifdef AFTELLE_AEC3_LAB_PLAYOUT
  if (qualified && !playout.Complete()) {
    FailMessage("playout observation incomplete");
    evidenceComplete = false;
  }
#endif
  if (ui) {
    const int inputVp = pcm->observedInputVoiceProcessing;
    if (inputVp >= 0) std::printf("fact_vp_input_node_active=%d\n", inputVp);
    if (pcm->statsDrained) ReportPcmWitness(*pcm);
    std::printf("fact_evidence_complete=%d\n", evidenceComplete);
  } else if (evidenceComplete) {
    ReportPcmWitness(*pcm);
  }
  if (!evidenceComplete) {
    if (qualified) FailMessage("missing render-pre, capture-post or time-qualified same-graph playback witness");
    if (const char *fault = pcm->fault) FailMessage(fault);
    return pcm->Cancelled() ? 130 : 1;
  }
  if (pcm->Cancelled()) return 130;
  if (!probe_wave::WriteCapture(argv[4], pcm->capture.data(), pcm->captured, pcm->captureRate, error)) {
    FailMessage(error);
    return 1;
  }
  if (ui && !probe_wave::WriteCapture(captureBeforePath.c_str(), pcm->beforeCapture.data(),
                                     pcm->beforeFrames, pcm->beforeRate, error)) {
    FailMessage(error);
    return 1;
  }
#ifdef AFTELLE_AEC3_LAB_OBSERVATION
  if (!observation.Write(observationPath.c_str())) {
    FailMessage("observation export failed");
    return 1;
  }
#endif
#ifdef AFTELLE_AEC3_LAB_PLAYOUT
  if (!playout.Write(playoutPath.c_str())) {
    FailMessage("playout observation export failed");
    return 1;
  }
#endif
  if (ui) std::puts("device_result=completed");
  else std::puts("试验结束。本机录音已保存，可回听。");
  return 0;
}
}  // namespace

int main(int argc, const char *argv[]) {
  @autoreleasepool {
    if (argc < 3) return 64;
    if (!probe::InitializeProcess(argv[1])) return 1;
    return RunDevice(argc - 2, argv + 2, argv[1]);
  }
}
