const chunkFrames = 2048;
const tapCount = 3;

class CaptureWorklet extends AudioWorkletProcessor {
  constructor({ processorOptions }) {
    super();
    this.remaining = processorOptions.maxFrames;
    this.active = false;
    this.buffers = Array.from({ length: tapCount }, () => new Float32Array(chunkFrames));
    this.present = [0, 0, 0];
    this.used = 0;
    this.port.onmessage = ({ data }) => {
      if (data === 'start') this.active = true;
      if (data === 'stop') this.finish('stopped');
    };
  }

  flush() {
    if (!this.used) return;
    this.port.postMessage({
      kind: 'pcm', startFrame: this.first, frames: this.used,
      present: this.present, buffers: this.buffers,
    }, this.buffers.map(buffer => buffer.buffer));
    this.buffers = Array.from({ length: tapCount }, () => new Float32Array(chunkFrames));
    this.present = [0, 0, 0];
    this.used = 0;
  }

  finish(reason) {
    if (!this.active) return;
    this.active = false;
    this.flush();
    this.port.postMessage({ kind: 'done', reason });
  }

  process(inputs, outputs) {
    if (!this.active) return true;
    const quantum = outputs[0][0].length;
    const limit = Math.min(quantum, this.remaining);
    for (let offset = 0; offset < limit;) {
      if (!this.used) this.first = currentFrame + offset;
      const count = Math.min(limit - offset, chunkFrames - this.used);
      for (let tap = 0; tap < tapCount; tap++) {
        const signal = inputs[tap][0];
        if (!signal) continue;
        this.buffers[tap].set(signal.subarray(offset, offset + count), this.used);
        this.present[tap] += count;
      }
      this.used += count;
      offset += count;
      this.remaining -= count;
      if (this.used === chunkFrames) this.flush();
    }
    if (!this.remaining) this.finish('duration_limit');
    return true;
  }
}

registerProcessor('lab-capture', CaptureWorklet);
