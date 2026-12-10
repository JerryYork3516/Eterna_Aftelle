export const sampleRate = 48000;
export const residentSha256 = '774e450ce1ff92402051f89ae4fcd537d74367deff9c2f92670ba0f6637d47ea';
export const taps = ['capture', 'resident_tx', 'resident_rx'];

const profiles = Object.freeze({
  A: [false, false, false],
  B: [true, false, false],
  C: [true, true, true],
});
const effects = ['echoCancellation', 'noiseSuppression', 'autoGainControl'];
const settingKeys = [...effects, 'voiceIsolation', 'sampleRate', 'sampleSize', 'channelCount', 'latency'];
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const sha256Hex = async bytes => [...new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))]
  .map(value => value.toString(16).padStart(2, '0')).join('');

export function constraintsFor(mode, mic) {
  if (!Object.hasOwn(profiles, mode)) throw new Error('未知处理配置');
  const settings = Object.fromEntries(effects.map((name, i) => [name, { exact: profiles[mode][i] }]));
  return {
    audio: {
      ...settings,
      ...(mic && { deviceId: { exact: mic } }),
      sampleRate: { ideal: sampleRate }, channelCount: { ideal: 1 },
      sampleSize: { ideal: 16 }, latency: { ideal: 0.01 },
    },
    video: false,
  };
}

export function floatWave(chunks, tap, frames) {
  const header = 56;
  const size = frames * 4;
  const bytes = new ArrayBuffer(header + size);
  const data = new DataView(bytes);
  const ascii = (offset, text) => [...text].forEach((char, index) => data.setUint8(offset + index, char.charCodeAt(0)));
  const number = (offset, value, width = 32) => {
    if (width === 16) data.setUint16(offset, value, true);
    else data.setUint32(offset, value, true);
  };
  ascii(0, 'RIFF');
  number(4, bytes.byteLength - 8);
  ascii(8, 'WAVEfmt ');
  number(16, 16);
  number(20, 3, 16);
  number(22, 1, 16);
  number(24, sampleRate);
  number(28, sampleRate * 4);
  number(32, 4, 16);
  number(34, 32, 16);
  ascii(36, 'fact');
  number(40, 4);
  number(44, frames);
  ascii(48, 'data');
  number(52, size);
  let offset = header;
  for (const chunk of chunks) {
    for (const value of chunk.buffers[tap].subarray(0, chunk.frames)) {
      data.setFloat32(offset, value, true);
      offset += 4;
    }
  }
  if (offset !== bytes.byteLength) throw new Error('PCM 帧数与 WAV 头不一致');
  return bytes;
}

async function readResident(context, file) {
  if (!file) return null;
  if (file.size < 44 || file.size > 32 * 1024 * 1024) throw new Error('居民 WAV 文件大小无效');
  const bytes = await file.arrayBuffer();
  const view = new DataView(bytes);
  if (view.getUint32(0) !== 0x52494646 || view.getUint32(8) !== 0x57415645) throw new Error('请选择 RIFF WAV 文件');
  const sha256 = await sha256Hex(bytes);
  const audio = await context.decodeAudioData(bytes);
  if (audio.numberOfChannels > 2 || audio.duration > 60 || !audio.length) throw new Error('居民 WAV 须为单声道或双声道且不超过 60 秒');
  return { audio, sha256 };
}

function audioStats(report, direction) {
  const outbound = direction === 'outbound-rtp';
  return [...report.values()].filter(row => row.type === direction && row.kind === 'audio').map(row => {
    const source = report.get(row.mediaSourceId);
    const codec = report.get(row.codecId);
    return {
      packets: (outbound ? row.packetsSent : row.packetsReceived) ?? null,
      bytes: (outbound ? row.bytesSent : row.bytesReceived) ?? null,
      codec: codec?.mimeType ?? null, codecClockRate: codec?.clockRate ?? null,
      jitterSeconds: row.jitter ?? null, lost: row.packetsLost ?? null,
      jitterBufferDelay: row.jitterBufferDelay ?? null,
      jitterBufferEmittedCount: row.jitterBufferEmittedCount ?? null,
      audioLevel: source?.audioLevel ?? row.audioLevel ?? null,
      totalAudioEnergy: source?.totalAudioEnergy ?? row.totalAudioEnergy ?? null,
      erlDb: source?.echoReturnLoss ?? null, erleDb: source?.echoReturnLossEnhancement ?? null,
    };
  });
}

function summarizePeer(peer, report) {
  const transport = [...report.values()].find(row => row.type === 'transport');
  const pair = report.get(transport?.selectedCandidatePairId);
  return {
    connection: peer.connectionState, ice: peer.iceConnectionState, dtls: transport?.dtlsState ?? null,
    selectedPair: Boolean(pair), inbound: audioStats(report, 'inbound-rtp'), outbound: audioStats(report, 'outbound-rtp'),
  };
}

export class AudioLabRun {
  constructor({ mode, mic, speaker, seconds, timing, file, output, update }) {
    if (!Number.isInteger(seconds) || seconds < 1 || seconds > 60) throw new Error('录证上限须为 1 至 60 秒的整数');
    this.constraints = constraintsFor(mode, mic);
    Object.assign(this, { mode, mic, speaker, seconds, timing, file, output, update });
    this.started = performance.now();
    this.wallTime = new Date().toISOString();
    this.chunks = [];
    this.events = [];
    this.stats = [];
    this.tracks = new Set();
    this.present = [0, 0, 0];
    this.peaks = [0, 0, 0];
    this.overNominal = [0, 0, 0];
    this.firstSignal = [null, null, null];
    this.frames = 0;
    this.drained = new Promise(resolve => { this.resolveDrain = resolve; });
  }

  event(name, details = {}) {
    this.events.push({
      name, elapsedMs: performance.now() - this.started,
      graphFrame: this.context ? Math.round(this.context.currentTime * sampleRate) : null, ...details,
    });
  }

  checkOpen() {
    if (this.closed) throw new DOMException('已取消', 'AbortError');
  }

  async waitFor(condition, message) {
    const deadline = performance.now() + 8000;
    while (!condition()) {
      this.checkOpen();
      if (performance.now() >= deadline) throw new Error(message);
      await sleep(25);
    }
    this.checkOpen();
  }

  async prepare() {
    this.context = new AudioContext({ sampleRate, sinkId: { type: 'none' } });
    if (this.context.sinkId?.type !== 'none') throw new Error('Chrome 未确认监听图的无设备输出');
    await this.context.resume();
    this.checkOpen();
    this.resident = await readResident(this.context, this.file);
    this.checkOpen();
    await this.context.audioWorklet.addModule('/capture-worklet.js');
    this.checkOpen();
    this.recorder = new AudioWorkletNode(this.context, 'lab-capture', {
      numberOfInputs: 3, numberOfOutputs: 1, outputChannelCount: [1],
      channelCount: 1, channelCountMode: 'explicit',
      processorOptions: { maxFrames: this.seconds * sampleRate },
    });
    this.recorder.port.onmessage = ({ data }) => this.receive(data);
    this.recorder.onprocessorerror = () => this.fail(new Error('PCM 记录处理器异常'));
    this.recorder.connect(this.context.destination);
    await this.connectPeers();
    await this.startMicrophone();
    this.checkOpen();
    this.event('record_requested');
    this.recorder.port.postMessage('start');
    this.recording = true;
    if (this.timing === 'auto' && this.resident) this.playResident();
    this.pollStats();
    this.statsTimer = setInterval(() => this.pollStats(), 1000);
    this.recordingWatchdog = setTimeout(() => this.fail(new Error('PCM 记录超出时限')), (this.seconds + 3) * 1000);
  }

  async connectPeers() {
    this.near = new RTCPeerConnection({ iceServers: [] });
    this.far = new RTCPeerConnection({ iceServers: [] });
    this.sender = this.near.addTransceiver('audio', { direction: 'sendrecv' }).sender;
    this.renderDestination = this.context.createMediaStreamDestination();
    this.renderDestination.channelCount = this.resident?.audio.numberOfChannels ?? 1;
    const residentTrack = this.renderDestination.stream.getAudioTracks()[0];
    this.tracks.add(residentTrack);
    this.far.addTrack(residentTrack, this.renderDestination.stream);
    this.near.ontrack = ({ track }) => {
      if (this.closed) return track.stop();
      this.tracks.add(track);
      this.remoteTrack = track;
      this.event('resident_remote_track');
    };
    this.far.ontrack = ({ track }) => {
      if (this.closed) return track.stop();
      this.tracks.add(track);
      this.event('mic_remote_track');
    };
    await this.near.setLocalDescription(await this.near.createOffer());
    await this.waitFor(() => this.near.iceGatheringState === 'complete', '近端 ICE 收集超时');
    await this.far.setRemoteDescription(this.near.localDescription);
    await this.far.setLocalDescription(await this.far.createAnswer());
    await this.waitFor(() => this.far.iceGatheringState === 'complete', '居民端 ICE 收集超时');
    await this.near.setRemoteDescription(this.far.localDescription);
    await this.waitFor(() => this.remoteTrack && [this.near, this.far].every(peer => peer.connectionState === 'connected'), '本地 WebRTC 未连通');
    this.event('peers_connected');
    this.output.srcObject = new MediaStream([this.remoteTrack]);
    await this.output.setSinkId(this.speaker);
    this.checkOpen();
    if (this.output.sinkId !== this.speaker) throw new Error('扬声器选择未生效');
    this.output.addEventListener('error', this.outputError = () => this.fail(new Error('居民播放路径出错')));
    await this.output.play();
    this.checkOpen();
    this.observeTrack(this.remoteTrack, 2);
    this.event('resident_sink_playing', { sink: this.speaker ? 'explicit' : 'system_default' });
  }

  async startMicrophone() {
    this.event('get_user_media_requested');
    this.micPending = true;
    const input = await navigator.mediaDevices.getUserMedia(this.constraints).finally(() => { this.micPending = false; });
    for (const track of input.getTracks()) this.tracks.add(track);
    if (this.closed) {
      input.getTracks().forEach(track => track.stop());
      this.checkOpen();
    }
    const [track] = input.getAudioTracks();
    if (!track) throw new Error('Chrome 未返回音频轨');
    this.micTrack = track;
    const readback = track.getSettings();
    this.settings = Object.fromEntries(settingKeys.map(name => [name, readback[name] ?? null]));
    this.inputKind = /tinyusb/i.test(track.label) ? 'TinyUSB' : track.label ? 'other' : 'unknown';
    if (effects.some((name, i) => this.settings[name] !== profiles[this.mode][i])) {
      throw new Error('Chrome 实际生效的 AEC、NS、AGC 与所选配置不一致');
    }
    if (this.mic && readback.deviceId !== this.mic) throw new Error('麦克风选择未生效');
    track.addEventListener('ended', () => this.fail(new Error('麦克风轨已中止')), { once: true });
    navigator.mediaDevices.addEventListener('devicechange', this.deviceChange = () => this.event('device_list_changed'));
    this.observeTrack(track, 0);
    this.event('microphone_track_ready');
    await this.sender.replaceTrack(track);
    this.event('microphone_sender_ready');
  }

  observeTrack(track, tap) {
    const node = this.context.createMediaStreamSource(new MediaStream([track]));
    node.connect(this.recorder, 0, tap);
  }

  playResident() {
    if (!this.recording || this.closed || this.stopping || !this.resident || this.source) return;
    this.source = this.context.createBufferSource();
    this.source.buffer = this.resident.audio;
    this.source.connect(this.renderDestination);
    this.source.connect(this.recorder, 0, 1);
    this.source.onended = () => {
      this.event('resident_source_ended');
      this.update('resident_ended');
    };
    const scheduledFrame = Math.ceil((this.context.currentTime + 0.02) * sampleRate);
    this.source.start(scheduledFrame / sampleRate);
    this.event('resident_source_scheduled', { scheduledFrame });
    this.update('resident_playing');
  }

  receive(data) {
    if (this.closed) return;
    if (data.kind === 'done') {
      this.resolveDrain(data.reason);
      if (!this.stopping) this.update('limit');
      return;
    }
    if (data.kind !== 'pcm') return;
    if (this.firstFrame === undefined) this.firstFrame = data.startFrame;
    if (data.startFrame !== this.firstFrame + this.frames || this.frames + data.frames > this.seconds * sampleRate) {
      return this.fail(new Error('PCM 累计样本区间不连续'));
    }
    this.chunks.push(data);
    this.frames += data.frames;
    const levels = data.buffers.map((samples, tap) => {
      this.present[tap] += data.present[tap];
      let energy = 0;
      for (let frame = 0; frame < data.frames; frame++) {
        const value = samples[frame];
        if (!Number.isFinite(value)) return NaN;
        this.peaks[tap] = Math.max(this.peaks[tap], Math.abs(value));
        if (Math.abs(value) > 1) this.overNominal[tap]++;
        if (value !== 0 && this.firstSignal[tap] === null) this.firstSignal[tap] = data.startFrame + frame;
        energy += value * value;
      }
      return Math.sqrt(energy / data.frames);
    });
    if (!levels.every(Number.isFinite)) return this.fail(new Error('PCM 含非有限样本'));
    this.update('levels', levels);
  }

  async pollStats() {
    if (this.statsPending || this.closed || this.stats.length >= 64) return;
    this.statsPending = true;
    try {
      const [near, far] = await Promise.all([this.near.getStats(), this.far.getStats()]);
      if (this.closed) return;
      const row = {
        elapsedMs: performance.now() - this.started,
        near: summarizePeer(this.near, near), far: summarizePeer(this.far, far),
      };
      this.stats.push(row);
      this.update('stats', row);
      if (!this.stopping && [row.near, row.far].some(peer => ['failed', 'closed'].includes(peer.connection))) {
        this.fail(new Error('本地 WebRTC 连接中止'));
      }
    } catch {
      if (!this.closed) this.event('stats_unavailable');
    } finally {
      this.statsPending = false;
    }
  }

  fail(error) {
    if (!this.closed) this.update('failure', error);
  }

  stopRendering() {
    if (this.source) {
      this.source.onended = null;
      this.source.stop();
      this.source = null;
    }
    this.output.pause();
  }

  async finish() {
    this.stopping = true;
    this.event('stop_requested');
    this.stopRendering();
    this.recorder.port.postMessage('stop');
    const drain = await Promise.race([this.drained, sleep(1500).then(() => 'timeout')]);
    this.checkOpen();
    if (drain === 'timeout' || !this.frames || !this.present[0]) throw new Error('PCM 排空或麦克风观测不完整');
    this.event('recorder_drained', { reason: drain });
    await this.close();
    const recordings = Object.fromEntries(taps.map((name, tap) => [name, floatWave(this.chunks, tap, this.frames)]));
    const waveHashes = await Promise.all(taps.map(name => sha256Hex(recordings[name])));
    const report = {
      schema_version: 1, runId: crypto.randomUUID(), startedAt: this.wallTime, mode: this.mode,
      requestedAudio: Object.fromEntries(settingKeys.filter(k => this.constraints.audio[k]).map(k => [k, this.constraints.audio[k]])),
      settings: this.settings, microphoneKind: this.inputKind, outputSelection: this.speaker ? 'explicit' : 'system_default',
      resident: this.resident ? {
        sha256: this.resident.sha256, matchesFrozenFixture: this.resident.sha256 === residentSha256,
        decodedFrames: this.resident.audio.length, decodedChannels: this.resident.audio.numberOfChannels,
      } : null,
      pcm: {
        sampleRate, channels: 1, encoding: 'float32le', firstFrame: this.firstFrame, frames: this.frames,
        endFrame: this.firstFrame + this.frames, drain,
        taps: Object.fromEntries(taps.map((name, i) => [name, {
          framesPresent: this.present[i], firstNonzeroFrame: this.firstSignal[i], peak: this.peaks[i],
          samplesOutsideNominalRange: this.overNominal[i], waveSha256: waveHashes[i],
        }])),
      },
      events: this.events, stats: this.stats,
      internal: {
        apmProcess: 'UNKNOWN', auhalVpio: 'UNKNOWN', referenceProvider: 'UNKNOWN',
        captureDelay: 'UNKNOWN', playoutDelay: 'UNKNOWN', fifoDelay: 'UNKNOWN',
        referenceStartupOrder: 'UNKNOWN', neuralResidualEcho: 'UNKNOWN',
      },
    };
    this.chunks = [];
    return { recordings, report };
  }

  async close() {
    if (this.closePromise) return this.closePromise;
    this.closed = true;
    this.closePromise = this.release();
    return this.closePromise;
  }

  async release() {
    clearInterval(this.statsTimer);
    clearTimeout(this.recordingWatchdog);
    this.stopRendering();
    if (this.outputError) this.output.removeEventListener('error', this.outputError);
    if (this.deviceChange) navigator.mediaDevices.removeEventListener('devicechange', this.deviceChange);
    this.output.srcObject = null;
    this.tracks.forEach(track => track.stop());
    this.near?.close();
    this.far?.close();
    if (this.recorder) {
      this.recorder.disconnect();
      this.recorder.port.close();
    }
    if (this.context && this.context.state !== 'closed') await this.context.close();
    this.event('resources_released', {
      tracksEnded: [...this.tracks].every(track => track.readyState === 'ended'),
      peerStates: [this.near, this.far].filter(Boolean).map(peer => peer.connectionState),
      contextState: this.context?.state ?? null,
    });
  }
}
