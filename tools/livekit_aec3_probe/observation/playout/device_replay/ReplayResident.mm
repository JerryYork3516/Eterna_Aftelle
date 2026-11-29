#include "ProbeSupport.h"
#include "WaveFile.h"
#include "observation/ObservationCapture.h"
#include <algorithm>
#include <array>
#include <cstdlib>
#include <memory>
#include <string>
#include <vector>

namespace {
constexpr size_t kFrames = 480;
constexpr std::array<size_t, 3> kSupportedRates{16000, 32000, 48000};
struct Resident {
  std::array<std::vector<int16_t>, 3> wave;
  size_t onset = 0;
  size_t calls = 0;
  size_t written = 0;
  size_t activeRate = 0;
  bool valid = true;
};
}  // namespace

@interface FrozenRender : NSObject<LKRTCAudioCustomProcessingDelegate>
- (instancetype)initWithResident:(Resident*)resident;
@end

@implementation FrozenRender {
  Resident* _resident;
  size_t _rate;
  size_t _channels;
}
- (instancetype)initWithResident:(Resident*)resident {
  self = [super init];
  if (self) _resident = resident;
  return self;
}
- (void)audioProcessingInitializeWithSampleRate:(size_t)rate channels:(size_t)channels {
  _rate = rate;
  _channels = channels;
}
- (void)audioProcessingProcess:(LKRTCAudioBuffer*)buffer {
  const size_t index = _resident->calls++;
  const auto rate = std::find(kSupportedRates.begin(), kSupportedRates.end(), _rate);
  if (_channels != 1 || buffer.channels != 1 || buffer.frames * 100 != _rate ||
      rate == kSupportedRates.end()) {
    _resident->valid = false;
    return;
  }
  auto* output = [buffer rawBufferForChannel:0];
  std::fill_n(output, buffer.frames, 0.0f);
  if (index >= _resident->onset) {
    if (_resident->activeRate && _resident->activeRate != _rate) {
      _resident->valid = false;
      return;
    }
    _resident->activeRate = _rate;
    const auto& input = _resident->wave[rate - kSupportedRates.begin()];
    const size_t count = std::min(buffer.frames, input.size() - _resident->written);
    std::copy_n(input.data() + _resident->written, count, output);
    _resident->written += count;
  }
}
- (void)audioProcessingRelease {}
@end

int main(int argc, const char **argv) {
  @autoreleasepool {
    if (argc != 6 || !probe::InitializeProcess(argv[1])) return 64;
    const size_t total = std::strtoul(argv[3], nullptr, 10);
    Resident resident;
    resident.onset = std::strtoul(argv[4], nullptr, 10);
    if (total < 3 || total > 2000 || resident.onset >= total) return 64;
    const char* loadError = nullptr;
    std::vector<int16_t> mono;
    if (!probe_wave::LoadResident(argv[2], mono, loadError)) return 1;
    for (size_t i = 0; i < kSupportedRates.size(); ++i) {
      resident.wave[i] = probe::ResampleFixture(mono,kSupportedRates[i]);
    }

    auto* image = dlopen(argv[1],RTLD_NOW | RTLD_NOLOAD);
    if (!image) return 1;
    const auto create = reinterpret_cast<void*(*)()>(dlsym(image,"AftelleOfflinePlayoutCreate"));
    const auto destroy = reinterpret_cast<void(*)(void*)>(dlsym(image,"AftelleOfflinePlayoutDestroy"));
    const auto pull = reinterpret_cast<void(*)(void*,const AudioTimeStamp*,uint32_t,int16_t*)>(
        dlsym(image,"AftelleOfflinePlayoutPull"));
    const auto capture = reinterpret_cast<int(*)(void*,const int16_t*)>(dlsym(image,"AftelleOfflinePlayoutCapture"));
    dlclose(image);
    if (!create || !destroy || !pull || !capture) return 1;

    probe::ObservationCapture trace(90000,8000);
    if (!trace.Attach(argv[1])) return 1;
    FrozenRender* render = [[FrozenRender alloc] initWithResident:&resident];
    LKRTCDefaultAudioProcessingModule* apm = [[LKRTCDefaultAudioProcessingModule alloc]
        initWithConfig:nil capturePostProcessingDelegate:nil renderPreProcessingDelegate:nil];
    apm.renderPreProcessingDelegate = render;
    __attribute__((objc_precise_lifetime)) LKRTCPeerConnectionFactory* factory =
        [[LKRTCPeerConnectionFactory alloc] initWithAudioDeviceModuleType:LKRTCAudioDeviceModuleTypeAudioEngine
                            bypassVoiceProcessing:YES encoderFactory:nil decoderFactory:nil audioProcessingModule:apm];
    LKRTCAudioDeviceModule* adm = factory.audioDeviceModule;
    probe::ConfigureApm(apm,true);
    if (adm.isPlaying || adm.isRecording || !probe::ConfigMatches(apm,factory,true)) return 1;
    auto context = std::unique_ptr<void,decltype(destroy)>(create(),destroy);
    if (!context) return 1;
    std::vector<int16_t> output(total*kFrames);
    std::array<int16_t,kFrames> silent{};
    for (size_t i = 0; i < total; ++i) {
      AudioTimeStamp when{};
      when.mSampleTime = i*kFrames;
      when.mFlags = kAudioTimeStampSampleTimeValid;
      pull(context.get(),&when,kFrames,output.data()+i*kFrames);
      if (i >= 1 && capture(context.get(),silent.data()) != 0) return 1;
    }
    if (!resident.valid || resident.calls != total || resident.activeRate != 32000 ||
        resident.written != resident.wave[1].size() || adm.isPlaying || adm.isRecording ||
        !probe::ConfigMatches(apm, factory, true)) return 1;
    if (!trace.Detach()) return 1;
    const std::string path=argv[5];
    FILE* file=probe::OpenExclusive((path+".s16").c_str());
    if (!file || !probe::FinishExclusive(file,(path+".s16").c_str(),
        std::fwrite(output.data(),sizeof(int16_t),output.size(),file)==output.size())) return 1;
    // Reproduce the render-side evidence without exporting the synthetic capture lane.
    const auto &lane = trace.Facts().render;
    const std::array<uint32_t, 4> header{AFTELLE_AEC3_ABI, sizeof(AftelleAec3Record), 0,
        static_cast<uint32_t>(lane.count)};
    const std::string referencePath = path + ".aec.bin";
    file = probe::OpenExclusive(referencePath.c_str());
    if (!file || !probe::FinishExclusive(file, referencePath.c_str(),
        std::fwrite(header.data(), sizeof(uint32_t), header.size(), file) == header.size() &&
        std::fwrite(lane.records, sizeof(AftelleAec3Record), lane.count, file) == lane.count)) return 1;
    std::printf("resident_frames_copied=%zu transport_calls=%zu device_io_attempted=0\n",resident.written,total);
    return 0;
  }
}
