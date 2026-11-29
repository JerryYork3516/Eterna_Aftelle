#ifndef MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_PLAYOUT_TRACE_INTERNAL_H_
#define MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_PLAYOUT_TRACE_INTERNAL_H_

#include <mach/mach_time.h>
#include <pthread.h>
#include <atomic>
#include <cmath>
#include <cstring>
#include <span>

#include "modules/audio_processing/aec3/aftelle_playout_trace.h"

namespace webrtc::aftelle_playout {

inline constexpr uint32_t kClosed = 1u << 31;
static_assert(std::atomic<uint32_t>::is_always_lock_free);
inline std::atomic<uint32_t> gate{kClosed};
inline std::atomic<uint32_t> errors{0};
inline std::atomic_flag source_writer{};
inline std::atomic_flag mixer_writer{};
inline AftellePlayoutObservation* observation = nullptr;
inline const void* source_identity = nullptr;
inline uint64_t source_callbacks = 0;
static_assert(std::atomic<uintptr_t>::is_always_lock_free);
inline std::atomic<uintptr_t> source_thread{0};

inline uintptr_t CurrentThread() {
  return reinterpret_cast<uintptr_t>(pthread_self());
}

inline bool OnSourceThread() {
  const auto thread = source_thread.load(std::memory_order_acquire);
  return thread && thread == CurrentThread();
}

class Lease {
 public:
  Lease() {
    auto state = gate.load(std::memory_order_relaxed);
    while (!(state & kClosed)) {
      if (gate.compare_exchange_weak(state, state + 1, std::memory_order_acquire,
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
  explicit operator bool() const { return entered_; }

 private:
  bool entered_ = false;
};

class Writer {
 public:
  explicit Writer(std::atomic_flag& flag, bool enabled) : flag_(flag) {
    if (enabled) {
      entered_ = !flag_.test_and_set(std::memory_order_acquire);
      if (!entered_) {
        errors.fetch_or(1, std::memory_order_relaxed);
      }
    }
  }
  Writer(const Writer&) = delete;
  ~Writer() {
    if (entered_) {
      flag_.clear(std::memory_order_release);
    }
  }
  explicit operator bool() const { return entered_; }

 private:
  std::atomic_flag& flag_;
  bool entered_ = false;
};

inline bool Start(AftellePlayoutObservation* value) {
  if (!value || value->abi != AFTELLE_PLAYOUT_ABI || observation ||
      gate.load(std::memory_order_acquire) != kClosed) {
    return false;
  }
  for (const auto& lane : value->lanes) {
    if (!lane.records || !lane.pcm || !lane.record_capacity || !lane.pcm_capacity ||
        lane.record_capacity > AFTELLE_PLAYOUT_RECORD_LIMIT ||
        lane.pcm_capacity > AFTELLE_PLAYOUT_PCM_LIMIT) {
      return false;
    }
  }
  for (auto& lane : value->lanes) {
    lane.count = lane.pcm_bytes = 0;
  }
  observation = value;
  source_identity = nullptr;
  source_callbacks = 0;
  value->errors = 0;
  errors.store(0, std::memory_order_relaxed);
  gate.store(0, std::memory_order_release);
  return true;
}

inline bool Stop(AftellePlayoutObservation* value) {
  if (!value || observation != value ||
      (gate.fetch_or(kClosed, std::memory_order_acq_rel) & ~kClosed)) {
    return false;
  }
  value->errors = errors.load(std::memory_order_relaxed);
  observation = nullptr;
  return true;
}

inline bool SameFormat(AftellePlayoutFormat a, AftellePlayoutFormat b) {
  return a.rate == b.rate && a.channels == b.channels &&
         a.sample_format == b.sample_format && a.interleaved == b.interleaved;
}

inline void Write(AftellePlayoutPoint point, AftellePlayoutRecord record,
                  size_t frames, std::span<const AftellePlayoutPlane> planes) {
  const auto& format = record.format;
  if (!frames || frames > 65536 || format.rate < 8000 || format.rate > 192000 ||
      !format.channels || format.channels > 8 || format.interleaved > 1 ||
      format.sample_format < AFTELLE_PLAYOUT_INT16 ||
      format.sample_format > AFTELLE_PLAYOUT_FLOAT32 || !record.callback_host_ticks ||
      planes.size() != (format.interleaved ? 1u : format.channels)) {
    errors.fetch_or(2, std::memory_order_relaxed);
    return;
  }
  auto& lane = observation->lanes[point];
  const size_t width = format.sample_format == AFTELLE_PLAYOUT_INT16 ? 2 : 4;
  const size_t bytes_per_plane = frames * width * (format.interleaved ? format.channels : 1);
  const size_t bytes = bytes_per_plane * planes.size();
  if (lane.count == lane.record_capacity || bytes > lane.pcm_capacity - lane.pcm_bytes) {
    errors.fetch_or(4, std::memory_order_relaxed);
    return;
  }
  for (const auto& plane : planes) {
    if (!plane.data || plane.bytes < bytes_per_plane) {
      errors.fetch_or(2, std::memory_order_relaxed);
      return;
    }
  }
  // The control thread owns these fixed arrays and reads them only after stop.
#if defined(__clang__)
#pragma clang unsafe_buffer_usage begin
#endif
  const auto records = std::span(lane.records, lane.record_capacity);
  const auto pcm = std::span(lane.pcm, lane.pcm_capacity);
#if defined(__clang__)
#pragma clang unsafe_buffer_usage end
#endif
  if (lane.count && !SameFormat(format, records.front().format)) {
    errors.fetch_or(2, std::memory_order_relaxed);
    return;
  }
  record.graph_epoch = 1;
  record.sample_begin = lane.count ? records[lane.count - 1].sample_end : 0;
  record.sample_end = record.sample_begin + frames;
  record.pcm_offset = lane.pcm_bytes;
  for (const auto& plane : planes) {
    std::memcpy(pcm.subspan(lane.pcm_bytes, bytes_per_plane).data(), plane.data, bytes_per_plane);
    lane.pcm_bytes += bytes_per_plane;
  }
  records[lane.count++] = record;
}

inline void SetTime(AftellePlayoutRecord& record, AftellePlayoutTime time) {
  if ((time.flags & AFTELLE_PLAYOUT_HOST_VALID) && time.graph_host_ticks) {
    record.graph_host_ticks = time.graph_host_ticks;
    record.time_flags |= AFTELLE_PLAYOUT_HOST_VALID;
  }
  if ((time.flags & AFTELLE_PLAYOUT_SAMPLE_VALID) && std::isfinite(time.graph_sample_time)) {
    record.graph_sample_time = time.graph_sample_time;
    record.time_flags |= AFTELLE_PLAYOUT_SAMPLE_VALID;
  }
}

class SourceScope {
 public:
  explicit SourceScope(const void* identity) {
    if (!writer_) {
      return;
    }
    if (source_identity && source_identity != identity) {
      errors.fetch_or(2, std::memory_order_relaxed);
      return;
    }
    source_identity = identity;
    ticket_ = ++source_callbacks;
    source_thread.store(CurrentThread(), std::memory_order_release);
    host_ticks_ = mach_absolute_time();
  }
  explicit operator bool() const { return ticket_ != 0; }
  ~SourceScope() {
    if (ticket_) {
      source_thread.store(0, std::memory_order_release);
    }
  }

  void Save(std::span<const int16_t> pcm, uint32_t rate, AftellePlayoutTime time) const {
    if (!ticket_) {
      return;
    }
    AftellePlayoutRecord record{};
    record.callback_host_ticks = host_ticks_;
    record.source_callback = ticket_;
    record.format = {rate, 1, AFTELLE_PLAYOUT_INT16, 1};
    SetTime(record, time);
    AftellePlayoutPlane plane{pcm.data(), pcm.size_bytes()};
    Write(AFTELLE_PLAYOUT_SOURCE, record, pcm.size(), std::span(&plane, 1));
  }

 private:
  Lease lease_;
  Writer writer_{source_writer, bool(lease_)};
  uint64_t ticket_ = 0;
  uint64_t host_ticks_ = 0;
};

class TransportScope;
// Accessed only by the currently admitted source thread.
inline TransportScope* current_transport = nullptr;

class TransportScope {
 public:
  TransportScope() : source_(OnSourceThread() ? source_callbacks : 0) {
    if (source_) {
      current_transport = this;
    }
  }
  TransportScope(const TransportScope&) = delete;
  ~TransportScope() {
    if (source_) {
      current_transport = nullptr;
    }
  }

  void LinkReference(uint64_t epoch, int64_t begin) {
    record_.aec_epoch = epoch;
    record_.aec_sample_begin = begin;
    record_.time_flags |= AFTELLE_PLAYOUT_AEC_VALID;
  }

  void Save(std::span<const int16_t> pcm, uint32_t rate, uint32_t channels, size_t frames) {
    if (!source_) {
      return;
    }
    record_.source_callback = source_;
    record_.callback_host_ticks = mach_absolute_time();
    record_.format = {rate, channels, AFTELLE_PLAYOUT_INT16, 1};
    const AftellePlayoutPlane plane{pcm.data(), pcm.size_bytes()};
    Write(AFTELLE_PLAYOUT_TRANSPORT, record_, frames, std::span(&plane, 1));
  }

 private:
  const uint64_t source_;
  AftellePlayoutRecord record_{};
};

inline void LinkReference(uint64_t epoch, int64_t begin) {
  if (OnSourceThread() && current_transport) {
    current_transport->LinkReference(epoch, begin);
  }
}

inline void Mixer(AftellePlayoutFormat format, AftellePlayoutTime time, size_t frames,
                  std::span<const AftellePlayoutPlane> planes) {
  Lease lease;
  Writer writer(mixer_writer, bool(lease));
  if (!writer) {
    return;
  }
  AftellePlayoutRecord record{};
  record.format = format;
  record.callback_host_ticks = mach_absolute_time();
  SetTime(record, time);
  Write(AFTELLE_PLAYOUT_MIXER, record, frames, planes);
}

}  // namespace webrtc::aftelle_playout

#endif  // MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_PLAYOUT_TRACE_INTERNAL_H_
