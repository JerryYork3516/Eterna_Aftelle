#pragma once

#import <AVFoundation/AVFoundation.h>

#include "ObservationCapture.h"
#include "PlayoutTrace.h"

#include <algorithm>
#include <cmath>
#include <mach/mach_time.h>
#include <string_view>

namespace probe {
using PlayoutMixerWriter = decltype(&AftellePlayoutObservationMixer);

inline void RecordPlayoutTap(PlayoutMixerWriter write, AVAudioPCMBuffer *buffer, AVAudioTime *time) {
  if (!write) return;
  AVAudioFormat *format = buffer.format;
  const double rate = format.sampleRate;
  AftellePlayoutFormat recorded{
      std::isfinite(rate) && rate >= 8000 && rate <= 192000 && rate == std::floor(rate)
          ? static_cast<uint32_t>(rate) : 0,
      format.channelCount, 0, format.isInterleaved ? 1u : 0u};
  switch (format.commonFormat) {
    case AVAudioPCMFormatInt16: recorded.sample_format = AFTELLE_PLAYOUT_INT16; break;
    case AVAudioPCMFormatInt32: recorded.sample_format = AFTELLE_PLAYOUT_INT32; break;
    case AVAudioPCMFormatFloat32: recorded.sample_format = AFTELLE_PLAYOUT_FLOAT32; break;
    default: break;
  }
  AftellePlayoutTime stamp{};
  if (time.isHostTimeValid) {
    stamp.graph_host_ticks = time.hostTime;
    stamp.flags |= AFTELLE_PLAYOUT_HOST_VALID;
  }
  if (time.isSampleTimeValid && time.sampleRate == rate) {
    stamp.graph_sample_time = static_cast<double>(time.sampleTime);
    stamp.flags |= AFTELLE_PLAYOUT_SAMPLE_VALID;
  }

  const AudioBufferList *list = buffer.audioBufferList;
  std::array<AftellePlayoutPlane, 8> planes{};
  size_t count = list ? list->mNumberBuffers : 0;
  if (count > planes.size()) count = 0;
  for (size_t i = 0; i < count; ++i) {
    const auto &plane = list->mBuffers[i];
    if (plane.mNumberChannels != (recorded.interleaved ? recorded.channels : 1u)) {
      count = 0;
      break;
    }
    planes[i] = {plane.mData, plane.mDataByteSize};
  }
  write(recorded, stamp, buffer.frameLength, planes.data(), count);
}

class PlayoutCapture {
 public:
  explicit PlayoutCapture(size_t recordCapacity = AFTELLE_PLAYOUT_RECORD_LIMIT,
                          size_t pcmCapacity = AFTELLE_PLAYOUT_PCM_LIMIT) {
    for (size_t i = 0; i < records_.size(); ++i) {
      records_[i].resize(recordCapacity);
      pcm_[i].resize(pcmCapacity);
      state_.lanes[i] = {records_[i].data(), pcm_[i].data(), recordCapacity, pcmCapacity, 0, 0};
    }
  }
  PlayoutCapture(const PlayoutCapture &) = delete;
  ~PlayoutCapture() {
    if (attached_ && !stop_(&state_)) {
      std::fputs("FAIL playout observation not drained\n", stderr);
      std::_Exit(1);
    }
  }

  bool Attach(const char *loadedImage, std::string_view runID) {
    if (attached_ || detached_ || runID.size() != id_.size() ||
        mach_timebase_info(&timebase_) != KERN_SUCCESS || !timebase_.numer || !timebase_.denom) {
      return false;
    }
    void *sdk = dlopen(loadedImage, RTLD_NOLOAD | RTLD_NOW);
    if (!sdk) return false;
    const auto start = reinterpret_cast<decltype(&AftellePlayoutObservationStart)>(
        dlsym(sdk, "AftellePlayoutObservationStart"));
    stop_ = reinterpret_cast<decltype(&AftellePlayoutObservationStop)>(
        dlsym(sdk, "AftellePlayoutObservationStop"));
    mixer = reinterpret_cast<PlayoutMixerWriter>(dlsym(sdk, "AftellePlayoutObservationMixer"));
    attached_ = start && stop_ && mixer && start(&state_);
    dlclose(sdk);
    std::copy(runID.begin(), runID.end(), id_.begin());
    return attached_;
  }

  bool Detach() {
    if (!attached_ || !stop_(&state_)) return false;
    attached_ = false;
    detached_ = true;
    return true;
  }

  bool Complete() const {
    if (!detached_ || state_.errors) return false;
    for (size_t i = 0; i < records_.size(); ++i) {
      const auto &lane = state_.lanes[i];
      if (!lane.count || lane.count > lane.record_capacity || !lane.pcm_bytes ||
          lane.pcm_bytes > lane.pcm_capacity) return false;
      const uint32_t mask = i == AFTELLE_PLAYOUT_TRANSPORT
          ? AFTELLE_PLAYOUT_AEC_VALID
          : AFTELLE_PLAYOUT_HOST_VALID | AFTELLE_PLAYOUT_SAMPLE_VALID;
      if (!std::all_of(records_[i].begin(), records_[i].begin() + lane.count,
                       [mask](const auto &record) { return record.time_flags & mask; })) return false;
    }
    return true;
  }

  bool Write(const char *destination) const {
    static_assert(sizeof(AftellePlayoutRecord) == 96 && __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__);
    if (!Complete()) return false;
    FILE *file = OpenExclusive(destination);
    if (!file) return false;
    const std::array<uint32_t, 5> header{AFTELLE_PLAYOUT_MAGIC, state_.abi,
        sizeof(AftellePlayoutRecord), timebase_.numer, timebase_.denom};
    std::array<uint32_t, 6> sizes{};
    for (size_t i = 0; i < records_.size(); ++i) {
      sizes[i * 2] = static_cast<uint32_t>(state_.lanes[i].count);
      sizes[i * 2 + 1] = static_cast<uint32_t>(state_.lanes[i].pcm_bytes);
    }
    bool written = std::fwrite(header.data(), sizeof(uint32_t), header.size(), file) == header.size() &&
        std::fwrite(id_.data(), 1, id_.size(), file) == id_.size() &&
        std::fwrite(sizes.data(), sizeof(uint32_t), sizes.size(), file) == sizes.size();
    for (const auto &lane : state_.lanes) {
      written = written && std::fwrite(lane.records, sizeof(AftellePlayoutRecord), lane.count, file) == lane.count &&
          std::fwrite(lane.pcm, 1, lane.pcm_bytes, file) == lane.pcm_bytes;
    }
    return FinishExclusive(file, destination, written);
  }

  PlayoutMixerWriter mixer = nullptr;

 private:
  std::array<std::vector<AftellePlayoutRecord>, AFTELLE_PLAYOUT_LANES> records_;
  std::array<std::vector<uint8_t>, AFTELLE_PLAYOUT_LANES> pcm_;
  AftellePlayoutObservation state_{AFTELLE_PLAYOUT_ABI, 0, {}};
  std::array<char, 36> id_{};
  mach_timebase_info_data_t timebase_{};
  decltype(&AftellePlayoutObservationStop) stop_ = nullptr;
  bool attached_ = false;
  bool detached_ = false;
};
}  // namespace probe
