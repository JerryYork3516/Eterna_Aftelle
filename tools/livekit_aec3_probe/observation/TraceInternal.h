#ifndef MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_TRACE_INTERNAL_H_
#define MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_TRACE_INTERNAL_H_

#include <algorithm>
#include <atomic>
#include <limits>
#include <span>

#include "modules/audio_processing/aec3/aftelle_trace.h"

namespace webrtc::aftelle_trace {

inline constexpr int64_t kFrameSamples = 160;
inline constexpr int64_t kBlockSamples = 64;
inline constexpr uint32_t kClosed = 1u << 31;
static_assert(std::atomic<uint32_t>::is_always_lock_free);
static_assert(std::atomic<const void*>::is_always_lock_free);
inline std::atomic<uint32_t> gate{kClosed};
inline std::atomic<const void*> owner{nullptr};
inline AftelleAec3Observation* observation = nullptr;

// Existing APM capture/render locks serialize their corresponding lanes.
inline uint64_t epoch = 0;
inline int64_t capture_frame = 0;
inline int64_t capture_block = 0;
inline int64_t render_frame = 0;
inline int64_t render_block = 0;
inline int64_t render_drained_frame = 0;

class Lease {
 public:
  Lease() {
    auto state = gate.load(std::memory_order_relaxed);
    while (!(state & kClosed)) {
      if (gate.compare_exchange_weak(state, state + 1,
                                     std::memory_order_acquire,
                                     std::memory_order_relaxed)) {
        entered_ = true;
        break;
      }
    }
  }
  Lease(const Lease&) = delete;
  ~Lease() {
    if (entered_) {
      gate.fetch_sub(1, std::memory_order_release);
    }
  }
  bool entered() const { return entered_; }

 private:
  bool entered_ = false;
};

inline bool IsOwner(const void* object) {
  return !(gate.load(std::memory_order_relaxed) & kClosed) &&
         owner.load(std::memory_order_acquire) == object;
}

inline bool Bind(const void* object) {
  Lease lease;
  const void* expected = nullptr;
  return lease.entered() && owner.compare_exchange_strong(
                                expected, object, std::memory_order_release,
                                std::memory_order_relaxed);
}

inline bool ValidLane(const AftelleAec3Lane& lane) {
  const auto base = reinterpret_cast<uintptr_t>(lane.records);
  return base && base % alignof(AftelleAec3Record) == 0 && lane.capacity &&
         lane.capacity <= (std::numeric_limits<uintptr_t>::max() - base) /
                              sizeof(AftelleAec3Record);
}

inline bool Start(AftelleAec3Observation* value) {
  if (!value || value->abi != AFTELLE_AEC3_ABI ||
      gate.load(std::memory_order_acquire) != kClosed || observation ||
      !ValidLane(value->capture) || !ValidLane(value->render)) {
    return false;
  }
  const auto capture_base = reinterpret_cast<uintptr_t>(value->capture.records);
  const auto render_base = reinterpret_cast<uintptr_t>(value->render.records);
  if (capture_base < render_base + value->render.capacity * sizeof(AftelleAec3Record) &&
      render_base < capture_base + value->capture.capacity * sizeof(AftelleAec3Record)) {
    return false;
  }
  value->capture.count = value->capture.dropped = 0;
  value->render.count = value->render.dropped = 0;
  observation = value;
  epoch = 0;
  capture_frame = capture_block = render_frame = render_block = 0;
  render_drained_frame = 0;
  gate.store(0, std::memory_order_release);
  return true;
}

inline bool Stop(AftelleAec3Observation* value) {
  if (!value || observation != value) {
    return false;
  }
  if (gate.fetch_or(kClosed, std::memory_order_acq_rel) & ~kClosed) {
    return false;
  }
  observation = nullptr;
  owner.store(nullptr, std::memory_order_relaxed);
  return true;
}

enum class Lane { kCapture, kRender };

class Scope;
inline thread_local Scope* current_scope = nullptr;

class Scope {
 public:
  Scope(const void* object, Lane lane, int64_t host_ns, bool frame = true)
      : previous_(current_scope), host_ns_(host_ns) {
    current_scope = nullptr;
    if (!lease_.entered() || !IsOwner(object)) {
      return;
    }
    records_ = lane == Lane::kCapture ? &observation->capture : &observation->render;
    auto& cursor = lane == Lane::kCapture ? capture_frame : render_frame;
    frame_begin = cursor;
    if (frame) {
      cursor += kFrameSamples;
    }
    current_scope = this;
  }
  Scope(const Scope&) = delete;
  ~Scope() { current_scope = previous_; }
  explicit operator bool() const { return records_ != nullptr; }

  void Write(AftelleAec3Kind kind,
             int64_t begin,
             int64_t end,
             std::span<const float> pcm,
             uint32_t rate,
             uint32_t flags,
             int64_t detail,
             uint32_t band,
             uint32_t channel) {
    if (pcm.size() > AFTELLE_AEC3_PAYLOAD ||
        records_->count == records_->capacity) {
      ++records_->dropped;
      return;
    }
    // Start validates the caller's fixed C ABI array. This lane owns the index.
#if defined(__clang__)
#pragma clang unsafe_buffer_usage begin
#endif
    const auto lane = std::span(records_->records, records_->capacity);
#if defined(__clang__)
#pragma clang unsafe_buffer_usage end
#endif
    auto& record = lane[records_->count++];
    record.sample_begin = begin;
    record.sample_end = end;
    record.epoch = epoch;
    record.host_ns = host_ns_;
    record.detail = detail;
    record.kind = kind;
    record.flags = flags;
    record.rate = rate;
    record.count = static_cast<uint32_t>(pcm.size());
    record.band = band;
    record.channel = channel;
    const auto samples = std::span(record.samples);
    const auto written = std::copy(pcm.begin(), pcm.end(), samples.begin());
    std::fill(written, samples.end(), 0.f);
  }

  int64_t frame_begin = 0;
  int64_t block_begin = 0;

 private:
  Lease lease_;
  Scope* const previous_;
  const int64_t host_ns_;
  AftelleAec3Lane* records_ = nullptr;
};

inline void Frame(AftelleAec3Kind kind,
                  std::span<const float> pcm,
                  uint32_t rate = 16000,
                  uint32_t flags = 0,
                  int64_t offset = 0,
                  uint32_t band = 0,
                  uint32_t channel = 0) {
  if (auto* scope = current_scope) {
    const auto begin = scope->frame_begin + offset;
    scope->Write(kind, begin, begin + kFrameSamples, pcm, rate, flags, 0, band, channel);
  }
}

inline void Block(AftelleAec3Kind kind,
                  std::span<const float> pcm,
                  uint32_t flags = 0,
                  int64_t detail = 0,
                  uint32_t band = 0,
                  uint32_t channel = 0) {
  if (auto* scope = current_scope) {
    const auto begin = scope->block_begin;
    scope->Write(kind, begin, begin + kBlockSamples, pcm, 16000, flags, detail, band, channel);
  }
}

inline void BeginCaptureBlock() {
  if (auto* scope = current_scope) {
    scope->block_begin = capture_block;
    capture_block += kBlockSamples;
  }
}

inline void SuppressionFft(std::span<const float> fft,
                           uint32_t flags,
                           uint32_t channel) {
  if (auto* scope = current_scope) {
    const auto decision = scope->block_begin;
    scope->Write(AFTELLE_AEC3_SUPPRESSION_FFT, decision - kBlockSamples,
                 decision + kBlockSamples, fft, 16000, flags, decision, 0, channel);
  }
}

inline void RenderBlock(std::span<const float> pcm,
                        uint32_t flags,
                        int64_t event,
                        uint32_t band,
                        uint32_t channel) {
  if (auto* scope = current_scope) {
    scope->Write(AFTELLE_AEC3_RENDER_BLOCK, render_block,
                 render_block + kBlockSamples, pcm, 16000, flags, event, band, channel);
  }
}

inline void EndRenderBlock() {
  if (current_scope) {
    render_block += kBlockSamples;
  }
}

inline void BeginDrainedRenderFrame(bool reset) {
  if (auto* scope = current_scope) {
    if (reset) {
      render_block = render_drained_frame;
      scope->Write(AFTELLE_AEC3_RENDER_RESET, render_block, render_block,
                   {}, 16000, 0, 0, 0, 0);
    }
    render_drained_frame += kFrameSamples;
  }
}

inline void ResetEpoch(uint32_t flags, uint32_t rate) {
  if (auto* scope = current_scope) {
    ++epoch;
    capture_frame = capture_block = render_frame = render_block = 0;
    render_drained_frame = 0;
    scope->Write(AFTELLE_AEC3_APM_INIT, 0, 0, {}, rate, flags, 0, 0, 0);
  }
}

}  // namespace webrtc::aftelle_trace

#endif  // MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_TRACE_INTERNAL_H_
