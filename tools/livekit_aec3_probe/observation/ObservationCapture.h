#pragma once

#include "Trace.h"

#include <array>
#include <cstdio>
#include <cstdlib>
#include <dlfcn.h>
#include <fcntl.h>
#include <unistd.h>
#include <vector>

namespace probe {
inline FILE *OpenExclusive(const char *destination) {
  const int fd = open(destination, O_CREAT | O_EXCL | O_NOFOLLOW | O_WRONLY, 0600);
  if (fd < 0) return nullptr;
  FILE *file = fdopen(fd, "wb");
  if (!file) {
    close(fd);
    unlink(destination);
  }
  return file;
}

inline bool FinishExclusive(FILE *file, const char *destination, bool written) {
  const int closed = std::fclose(file);
  if (written && closed == 0) return true;
  unlink(destination);
  return false;
}

// Control-thread object. Attach before constructing the observed APM and
// detach after the same ADM has stopped. Readout and export follow detach.
class ObservationCapture {
 public:
  ObservationCapture(size_t captureCapacity, size_t renderCapacity)
      : capture_(captureCapacity), render_(renderCapacity),
        state_{AFTELLE_AEC3_ABI, {capture_.data(), capture_.size(), 0, 0},
               {render_.data(), render_.size(), 0, 0}} {}
  ObservationCapture(const ObservationCapture &) = delete;
  ObservationCapture &operator=(const ObservationCapture &) = delete;

  ~ObservationCapture() {
    if (attached_ && !stop_(&state_)) {
      // An active SDK writer may still hold the buffers. Exit this isolated
      // helper instead of freeing them under that writer.
      std::fputs("FAIL observation not drained\n", stderr);
      std::_Exit(1);
    }
  }

  bool Attach(const char *loadedImage) {
    if (attached_ || detached_) return false;
    void *sdk = dlopen(loadedImage, RTLD_NOLOAD | RTLD_NOW);
    if (!sdk) return false;
    const auto start = reinterpret_cast<decltype(&AftelleAec3ObservationStart)>(
        dlsym(sdk, "AftelleAec3ObservationStart"));
    stop_ = reinterpret_cast<decltype(&AftelleAec3ObservationStop)>(dlsym(sdk, "AftelleAec3ObservationStop"));
    attached_ = start && stop_ && start(&state_);
    dlclose(sdk);
    return attached_;
  }

  bool Detach() {
    if (!attached_ || !stop_(&state_)) return false;
    attached_ = false;
    detached_ = true;
    return Complete();
  }

  const AftelleAec3Observation &Facts() const { return state_; }

  bool Write(const char *destination) const {
    static_assert(sizeof(AftelleAec3Record) == 1984 && __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__);
    if (!Complete()) return false;
    FILE *file = OpenExclusive(destination);
    if (!file) return false;
    const std::array<uint32_t, 4> header{state_.abi, sizeof(AftelleAec3Record),
        static_cast<uint32_t>(state_.capture.count), static_cast<uint32_t>(state_.render.count)};
    const auto laneWritten = [file](const AftelleAec3Lane &lane) {
      return std::fwrite(lane.records, sizeof(AftelleAec3Record), lane.count, file) == lane.count;
    };
    const bool written = std::fwrite(header.data(), sizeof(header[0]), header.size(), file) == header.size() &&
        laneWritten(state_.capture) && laneWritten(state_.render);
    return FinishExclusive(file, destination, written);
  }

 private:
  bool Complete() const {
    return detached_ && state_.capture.count <= state_.capture.capacity && state_.capture.count <= UINT32_MAX &&
        state_.render.count <= state_.render.capacity && state_.render.count <= UINT32_MAX &&
        state_.capture.dropped == 0 && state_.render.dropped == 0;
  }

  std::vector<AftelleAec3Record> capture_;
  std::vector<AftelleAec3Record> render_;
  AftelleAec3Observation state_;
  decltype(&AftelleAec3ObservationStop) stop_ = nullptr;
  bool attached_ = false;
  bool detached_ = false;
};
}  // namespace probe
