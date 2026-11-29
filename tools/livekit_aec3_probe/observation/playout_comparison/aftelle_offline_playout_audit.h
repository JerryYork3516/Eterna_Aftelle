#pragma once

#include <stddef.h>
#include <stdint.h>

namespace webrtc::offline_playout_audit {
inline constexpr size_t kRate = 48000;
inline constexpr size_t kFrames = kRate / 100;

struct Frame {
  int64_t elapsed_ms;
  int64_t ntp_ms;
  uint32_t timestamp;
  uint32_t mix_rate;
  uint32_t mix_frames;
  uint32_t mix_muted;
  uint32_t mix_speech_type;
  uint32_t decoded_rate;
  uint32_t decoded_frames;
  uint32_t decoded_timestamp;
  uint32_t sent_timestamp;
  uint32_t sent_sequence;
  int64_t simulated_us;
  int16_t decoded[kFrames];
  int16_t mixed[kFrames];
  int16_t played[kFrames];
};

extern thread_local Frame* current_frame;
}  // namespace webrtc::offline_playout_audit

extern "C" __attribute__((visibility("default"))) int AftelleOfflinePlayout(
    int receive, const int16_t* far, const int16_t* near,
    size_t blocks, uint32_t capture_delay_ms,
    webrtc::offline_playout_audit::Frame* output);
