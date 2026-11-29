#ifndef MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_PLAYOUT_TRACE_H_
#define MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_PLAYOUT_TRACE_H_

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
  AFTELLE_PLAYOUT_MAGIC = 0x4c504641,
  AFTELLE_PLAYOUT_ABI = 1,
  AFTELLE_PLAYOUT_LANES = 3,
  AFTELLE_PLAYOUT_RECORD_LIMIT = 16384,
  AFTELLE_PLAYOUT_PCM_LIMIT = 6 * 1024 * 1024,
};

enum AftellePlayoutPoint {
  AFTELLE_PLAYOUT_TRANSPORT,
  AFTELLE_PLAYOUT_SOURCE,
  AFTELLE_PLAYOUT_MIXER,
};

enum AftellePlayoutSample {
  AFTELLE_PLAYOUT_INT16 = 1,
  AFTELLE_PLAYOUT_INT32 = 2,
  AFTELLE_PLAYOUT_FLOAT32 = 3,
};

enum AftellePlayoutTimeFlag {
  AFTELLE_PLAYOUT_HOST_VALID = 1,
  AFTELLE_PLAYOUT_SAMPLE_VALID = 2,
  AFTELLE_PLAYOUT_AEC_VALID = 4,
};

typedef struct AftellePlayoutFormat {
  uint32_t rate;
  uint32_t channels;
  uint32_t sample_format;
  uint32_t interleaved;
} AftellePlayoutFormat;

typedef struct AftellePlayoutTime {
  uint64_t graph_host_ticks;
  double graph_sample_time;
  uint32_t flags;
} AftellePlayoutTime;

typedef struct AftellePlayoutPlane {
  const void* data;
  size_t bytes;
} AftellePlayoutPlane;

typedef struct AftellePlayoutRecord {
  uint64_t sample_begin;
  uint64_t sample_end;
  uint64_t pcm_offset;
  uint64_t callback_host_ticks;
  uint64_t graph_host_ticks;
  double graph_sample_time;
  uint64_t source_callback;
  uint64_t aec_epoch;
  int64_t aec_sample_begin;
  uint32_t graph_epoch;
  uint32_t time_flags;
  AftellePlayoutFormat format;
} AftellePlayoutRecord;

typedef struct AftellePlayoutLane {
  AftellePlayoutRecord* records;
  uint8_t* pcm;
  size_t record_capacity;
  size_t pcm_capacity;
  size_t count;
  size_t pcm_bytes;
} AftellePlayoutLane;

typedef struct AftellePlayoutObservation {
  uint32_t abi;
  uint32_t errors;
  AftellePlayoutLane lanes[AFTELLE_PLAYOUT_LANES];
} AftellePlayoutObservation;

// A single control thread owns start, successful stop and readout.
int AftellePlayoutObservationStart(AftellePlayoutObservation* observation);
// A zero result keeps ownership with the recorder. Retry after admitted writers exit.
int AftellePlayoutObservationStop(AftellePlayoutObservation* observation);
void AftellePlayoutObservationMixer(AftellePlayoutFormat format, AftellePlayoutTime time,
                                   size_t frames, const AftellePlayoutPlane* planes,
                                   size_t plane_count);

#ifdef __cplusplus
}
#endif
#endif  // MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_PLAYOUT_TRACE_H_
