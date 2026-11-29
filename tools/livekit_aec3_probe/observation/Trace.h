#ifndef MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_TRACE_H_
#define MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_TRACE_H_

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum { AFTELLE_AEC3_ABI = 1, AFTELLE_AEC3_PAYLOAD = 480 };

enum AftelleAec3Kind {
  AFTELLE_AEC3_APM_INIT = 1,
  AFTELLE_AEC3_CAPTURE_FRAME_INPUT,
  AFTELLE_AEC3_CAPTURE_BLOCK_INPUT,
  AFTELLE_AEC3_LINEAR_BLOCK,
  AFTELLE_AEC3_SUPPRESSION_INPUT,
  AFTELLE_AEC3_SUPPRESSION_FFT,
  AFTELLE_AEC3_SUPPRESSION_OUTPUT,
  AFTELLE_AEC3_ALIGNED_RENDER,
  AFTELLE_AEC3_DELAY,
  AFTELLE_AEC3_LINEAR_FRAME,
  AFTELLE_AEC3_CAPTURE_FRAME_OUTPUT,
  AFTELLE_AEC3_PRE_POST_FILTER,
  AFTELLE_AEC3_CAPTURE_POST_INPUT,
  AFTELLE_AEC3_CAPTURE_POST_OUTPUT,
  AFTELLE_AEC3_RENDER_FRAME,
  AFTELLE_AEC3_RENDER_BLOCK,
  AFTELLE_AEC3_RENDER_RESET,
  AFTELLE_AEC3_RENDER_QUEUE,
};

enum AftelleAec3Flag {
  AFTELLE_AEC3_SELECTED_E = 1u << 0,
  AFTELLE_AEC3_SUPPRESSION_APPLIED = 1u << 1,
  AFTELLE_AEC3_RENDER_NOT_READY = 1u << 2,
  AFTELLE_AEC3_START_RESET = 1u << 3,
  AFTELLE_AEC3_RENDER_OVERRUN = 1u << 4,
  AFTELLE_AEC3_RENDER_UNDERRUN = 1u << 5,
  AFTELLE_AEC3_DELAY_CHANGED = 1u << 6,
  AFTELLE_AEC3_CLOCK_DRIFT = 1u << 7,
  AFTELLE_AEC3_DELAY_VALID = 1u << 8,
  AFTELLE_AEC3_POST_FILTER_PRESENT = 1u << 9,
  AFTELLE_AEC3_CAPTURE_POST_PRESENT = 1u << 10,
  AFTELLE_AEC3_RENDER_QUEUE_REJECTED = 1u << 11,
  AFTELLE_AEC3_LINEAR_OUTPUT_CONFIGURED = 1u << 12,
  AFTELLE_AEC3_EXTERN_DELAY = 1u << 13,
  AFTELLE_AEC3_HIGH_PASS_PRESENT = 1u << 14,
  AFTELLE_AEC3_BAND_MERGE = 1u << 15,
  AFTELLE_AEC3_FULLBAND_BUFFER = 1u << 16,
  AFTELLE_AEC3_NS_PRESENT = 1u << 17,
  AFTELLE_AEC3_GC1_PRESENT = 1u << 18,
  AFTELLE_AEC3_GC2_PRESENT = 1u << 19,
  AFTELLE_AEC3_RENDER_API_SKEW = 1u << 20,
};

typedef struct AftelleAec3Record {
  // Epoch-local 16 kHz coordinates. Render and capture signals have
  // independent origins. See the record-type contract for causal offsets.
  int64_t sample_begin;
  int64_t sample_end;
  uint64_t epoch;
  int64_t host_ns;
  int64_t detail;
  uint32_t kind;
  uint32_t flags;
  uint32_t rate;
  uint32_t count;
  uint32_t band;
  uint32_t channel;
  float samples[AFTELLE_AEC3_PAYLOAD];
} AftelleAec3Record;

typedef struct AftelleAec3Lane {
  AftelleAec3Record* records;
  size_t capacity;
  size_t count;
  size_t dropped;
} AftelleAec3Lane;

typedef struct AftelleAec3Observation {
  uint32_t abi;
  AftelleAec3Lane capture;
  AftelleAec3Lane render;
} AftelleAec3Observation;

// Call on one control thread before construction of the isolated probe APM.
int AftelleAec3ObservationStart(AftelleAec3Observation* observation);

// Stop after ADM stop/drain. A zero result leaves the buffers owned by the
// recorder until the caller retries successfully after active copies finish.
int AftelleAec3ObservationStop(AftelleAec3Observation* observation);

#ifdef __cplusplus
}
#endif
#endif  // MODULES_AUDIO_PROCESSING_AEC3_AFTELLE_TRACE_H_
