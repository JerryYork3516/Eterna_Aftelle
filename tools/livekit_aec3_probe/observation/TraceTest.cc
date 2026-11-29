#include "modules/audio_processing/aec3/aftelle_trace_internal.h"

#include <array>
#include <cassert>
#include <cstdio>
#include <vector>

using namespace webrtc::aftelle_trace;

namespace {

void TestBoundedLifecycle() {
  std::array<AftelleAec3Record, 2> capture{};
  std::array<AftelleAec3Record, 2> render{};
  int apm = 0;
  int other_apm = 0;
  const std::array<float, 1> input{1.f};
  AftelleAec3Observation value{AFTELLE_AEC3_ABI,
                              {capture.data(), 2, 0, 0},
                              {render.data(), 2, 0, 0}};

  auto overlapping = value;
  overlapping.render.records = capture.data() + 1;
  assert(!Start(&overlapping));
  assert(Start(&value));
  assert(!Start(&value));
  assert(Bind(&apm));
  assert(!Bind(&other_apm));
  {
    Scope unbound(&other_apm, Lane::kRender, 1);
    assert(!unbound);
    Frame(AFTELLE_AEC3_RENDER_FRAME, input);
  }
  {
    Scope active(&apm, Lane::kCapture, 2, false);
    assert(active);
    ResetEpoch(AFTELLE_AEC3_LINEAR_OUTPUT_CONFIGURED, 48000);
    capture[1].samples[7] = 100.f;
    Frame(AFTELLE_AEC3_CAPTURE_FRAME_INPUT, input);
    Frame(AFTELLE_AEC3_CAPTURE_FRAME_INPUT, input);
    assert(!Stop(&value));
    Scope closed(&apm, Lane::kRender, 3);
    assert(!closed);
    Frame(AFTELLE_AEC3_RENDER_FRAME, input);
  }
  assert(Stop(&value));
  assert(!Stop(&value));
  assert(value.capture.count == 2 && value.capture.dropped == 1);
  assert(value.render.count == 0 && value.render.dropped == 0);
  assert(capture[0].kind == AFTELLE_AEC3_APM_INIT && capture[0].epoch == 1);
  assert(capture[1].samples[0] == 1.f && capture[1].samples[7] == 0.f);
}

void TestCaptureCoordinateLanes() {
  std::vector<AftelleAec3Record> capture(80);
  std::vector<AftelleAec3Record> render(4);
  AftelleAec3Observation value{AFTELLE_AEC3_ABI,
                              {capture.data(), capture.size(), 0, 0},
                              {render.data(), render.size(), 0, 0}};
  int apm = 0;
  assert(Start(&value));
  assert(Bind(&apm));
  {
    Scope initialize(&apm, Lane::kCapture, 10, false);
    ResetEpoch(AFTELLE_AEC3_POST_FILTER_PRESENT, 48000);
  }
  {
    Scope inject(&apm, Lane::kRender, 11);
    Frame(AFTELLE_AEC3_RENDER_FRAME, {});
    Frame(AFTELLE_AEC3_RENDER_QUEUE, {}, 16000,
          AFTELLE_AEC3_RENDER_QUEUE_REJECTED);
  }
  constexpr int kTestFrames = 5;
  constexpr size_t kTestBlocks = kTestFrames * kFrameSamples / kBlockSamples;
  std::array<int64_t, kTestBlocks> origins{};
  size_t blocks = 0;
  for (size_t frame = 0; frame < kTestFrames; ++frame) {
    const auto frame_begin = static_cast<int64_t>(frame) * kFrameSamples;
    Scope scope(&apm, Lane::kCapture, 20 + frame);
    Frame(AFTELLE_AEC3_CAPTURE_FRAME_INPUT, {});
    while (static_cast<int64_t>(blocks + 1) * kBlockSamples <=
           frame_begin + kFrameSamples) {
      BeginCaptureBlock();
      origins[blocks] = scope.block_begin;
      Block(AFTELLE_AEC3_CAPTURE_BLOCK_INPUT, {});
      SuppressionFft({}, AFTELLE_AEC3_SELECTED_E, 0);
      Block(AFTELLE_AEC3_SUPPRESSION_OUTPUT, {},
            AFTELLE_AEC3_SUPPRESSION_APPLIED, scope.block_begin - kBlockSamples);
      ++blocks;
    }
    Frame(AFTELLE_AEC3_CAPTURE_FRAME_OUTPUT, {}, 16000, 0, -kBlockSamples);
  }
  assert(Stop(&value));
  assert(value.render.count == 2 && value.render.dropped == 0);
  assert(render[0].host_ns == 11 && render[0].sample_end == 160);
  assert(render[1].flags == AFTELLE_AEC3_RENDER_QUEUE_REJECTED);
  assert(value.capture.dropped == 0 && blocks == kTestBlocks);
  size_t frame = 0;
  size_t fft = 0;
  for (size_t i = 0; i < value.capture.count; ++i) {
    const auto& r = capture[i];
    assert(r.epoch == 1);
    if (r.kind == AFTELLE_AEC3_SUPPRESSION_FFT) {
      assert(r.sample_begin == origins[fft] - kBlockSamples);
      assert(r.sample_end == origins[fft] + kBlockSamples);
      assert(r.detail == origins[fft++]);
    }
    if (r.kind == AFTELLE_AEC3_CAPTURE_FRAME_OUTPUT) {
      assert(r.sample_begin == static_cast<int64_t>(frame) * kFrameSamples - kBlockSamples);
      assert(r.sample_end - r.sample_begin == kFrameSamples);
      ++frame;
    }
  }
  assert(frame == kTestFrames && fft == kTestBlocks);
}

}  // namespace

int main() {
  TestBoundedLifecycle();
  TestCaptureCoordinateLanes();
  std::puts("PASS observation bounded lifecycle and sample-coordinate contract");
}
