// Appended to audio_engine_device.mm only in the offline test image.
#include <array>
#include <latch>
#include <thread>
#include "api/environment/environment_factory.h"

namespace webrtc::aftelle_playout_test {
extern std::atomic<AudioTransport*> factory_transport;

struct Fixture {
  explicit Fixture(AudioTransport* transport) : transport(transport), buffer(CreateEnvironment(), true) {
    buffer.RegisterAudioCallback(transport);
    buffer.SetPlayoutSampleRate(48000);
    buffer.SetPlayoutChannels(1);
    fine = std::make_unique<FineAudioBuffer>(&buffer);
  }

  AudioTransport* transport;
  AudioDeviceBuffer buffer;
  std::unique_ptr<FineAudioBuffer> fine;
};
}  // namespace webrtc::aftelle_playout_test

extern "C" __attribute__((visibility("default"))) void* AftelleOfflinePlayoutCreate() {
  using namespace webrtc::aftelle_playout_test;
  auto* transport = factory_transport.load(std::memory_order_acquire);
  return transport ? new Fixture(transport) : nullptr;
}

extern "C" __attribute__((visibility("default"))) void AftelleOfflinePlayoutDestroy(void* fixture) {
  delete static_cast<webrtc::aftelle_playout_test::Fixture*>(fixture);
}

extern "C" __attribute__((visibility("default"))) void AftelleOfflinePlayoutPull(
    void* fixture, const AudioTimeStamp* timestamp, uint32_t frames, int16_t* pcm) {
#if defined(__clang__)
#pragma clang unsafe_buffer_usage begin
#endif
  webrtc::aftelle_playout::FillSource(
      *static_cast<webrtc::aftelle_playout_test::Fixture*>(fixture)->fine,
      std::span(pcm, frames), 48000, timestamp, 0);
#if defined(__clang__)
#pragma clang unsafe_buffer_usage end
#endif
}

extern "C" __attribute__((visibility("default"))) int AftelleOfflinePlayoutCapture(
    void* fixture, const int16_t* pcm) {
  uint32_t mic_level = 0;
  return static_cast<webrtc::aftelle_playout_test::Fixture*>(fixture)->transport->RecordedDataIsAvailable(
      pcm, 480, sizeof(int16_t), 1, 48000, 40, 0, 0, false, mic_level);
}

extern "C" __attribute__((visibility("default"))) int AftelleOfflinePlayoutContracts() {
  using namespace webrtc::aftelle_playout;
  std::array<std::array<AftellePlayoutRecord, 2>, 3> rows{};
  std::array<std::array<uint8_t, 8>, 3> bytes{};
  AftellePlayoutObservation state{AFTELLE_PLAYOUT_ABI, 0, {}};
  for (size_t i = 0; i < rows.size(); ++i) {
    state.lanes[i] = {rows[i].data(), bytes[i].data(), rows[i].size(), bytes[i].size(), 0, 0};
  }
  const std::array<int16_t, 4> pcm{40, -12, 9, 3};
  const AftellePlayoutFormat format{48000, 1, AFTELLE_PLAYOUT_INT16, 1};
  const AftellePlayoutTime stamp{0, 0, AFTELLE_PLAYOUT_SAMPLE_VALID};
  const std::array<AftellePlayoutPlane, 1> planes{{{pcm.data(), sizeof(pcm)}}};
  if (!Start(&state)) return 1;
  std::latch entered(1), finish(1);
  bool admitted = false;
  std::thread callback([&] {
    SourceScope source(&state);
    admitted = bool(source);
    entered.count_down();
    finish.wait();
    source.Save(pcm, format.rate, stamp);
  });
  entered.wait();
  const bool rejected_early_stop = !Stop(&state);
  const bool rejected_early_restart = !Start(&state);
  Mixer(format, stamp, pcm.size(), planes);
  finish.count_down();
  callback.join();
  if (!admitted || !rejected_early_stop || !rejected_early_restart) return 2;
  if (!Stop(&state) || state.errors || state.lanes[AFTELLE_PLAYOUT_SOURCE].count != 1 ||
      state.lanes[AFTELLE_PLAYOUT_MIXER].count != 0) return 3;
  Mixer(format, stamp, pcm.size(), planes);
  if (state.lanes[AFTELLE_PLAYOUT_MIXER].count != 0 || !Start(&state)) return 4;
  Mixer(format, stamp, pcm.size(), planes);
  Mixer(format, stamp, pcm.size(), planes);
  if (!Stop(&state) || state.errors != 4 || state.lanes[AFTELLE_PLAYOUT_MIXER].count != 1 ||
      std::memcmp(bytes[AFTELLE_PLAYOUT_MIXER].data(), pcm.data(), sizeof(pcm))) return 5;
  if (!Start(&state)) return 6;
  Mixer({48000, 2, AFTELLE_PLAYOUT_INT16, 0}, stamp, pcm.size(), planes);
  if (!Stop(&state) || state.errors != 2 || state.lanes[AFTELLE_PLAYOUT_MIXER].count != 0) return 7;
  return 0;
}
