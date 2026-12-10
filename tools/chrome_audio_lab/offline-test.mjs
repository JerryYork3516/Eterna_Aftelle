import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { once } from 'node:events';
import { mkdtemp, mkdir, readFile, readdir, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';
import { serve } from './serve.mjs';
import { constraintsFor, sampleRate } from './audio-lab.mjs';

const arms = { A: [false, false, false], B: [true, false, false], C: [true, true, true] };
const effects = ['echoCancellation', 'noiseSuppression', 'autoGainControl'];
const chromeBin = process.env.CHROME_BIN ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

function fixture(frequency, frames) {
  const bytes = Buffer.alloc(44 + frames * 2);
  bytes.write('RIFF', 0);
  bytes.writeUInt32LE(bytes.length - 8, 4);
  bytes.write('WAVEfmt ', 8);
  bytes.writeUInt32LE(16, 16);
  bytes.writeUInt16LE(1, 20);
  bytes.writeUInt16LE(1, 22);
  bytes.writeUInt32LE(sampleRate, 24);
  bytes.writeUInt32LE(sampleRate * 2, 28);
  bytes.writeUInt16LE(2, 32);
  bytes.writeUInt16LE(16, 34);
  bytes.write('data', 36);
  bytes.writeUInt32LE(frames * 2, 40);
  for (let i = 0; i < frames; i++) {
    bytes.writeInt16LE(Math.round(7500 * Math.sin(i * 2 * Math.PI * frequency / sampleRate)), 44 + i * 2);
  }
  return bytes;
}

async function until(read, predicate, label, timeout = 15000) {
  const end = Date.now() + timeout;
  let last;
  while (Date.now() < end) {
    last = await read();
    if (predicate(last)) return last;
    await delay(50);
  }
  throw new Error(label + ' timeout. Last observation ' + JSON.stringify(last));
}

class DevTools {
  constructor(url) {
    this.socket = new WebSocket(url);
    this.id = 0;
    this.pending = new Map();
    this.requests = new Set();
    this.socket.addEventListener('message', ({ data }) => {
      const message = JSON.parse(data);
      if (message.method === 'Network.requestWillBeSent') this.requests.add(message.params.request.url);
      const pending = this.pending.get(message.id);
      if (!pending) return;
      this.pending.delete(message.id);
      if (message.error) pending.reject(new Error(message.error.message));
      else pending.resolve(message.result);
    });
  }

  async send(method, params = {}, sessionId) {
    const id = ++this.id;
    const timer = setTimeout(() => {
      this.pending.get(id)?.reject(new Error('CDP timeout ' + method));
      this.pending.delete(id);
    }, 10000);
    try {
      return await new Promise((resolve, reject) => {
        this.pending.set(id, { resolve, reject });
        this.socket.send(JSON.stringify({ id, method, params, sessionId }));
      });
    } finally {
      clearTimeout(timer);
    }
  }
}

function checkWave(bytes, frames, tap) {
  assert.equal(bytes.toString('ascii', 0, 4), 'RIFF');
  assert.equal(bytes.readUInt32LE(4), bytes.length - 8);
  assert.equal(bytes.toString('ascii', 8, 16), 'WAVEfmt ');
  assert.equal(bytes.readUInt16LE(20), 3);
  assert.equal(bytes.readUInt16LE(22), 1);
  assert.equal(bytes.readUInt32LE(24), 48000);
  assert.equal(bytes.readUInt16LE(34), 32);
  assert.equal(bytes.readUInt32LE(44), frames);
  assert.equal(bytes.readUInt32LE(52), frames * 4);
  assert.equal(bytes.length, 56 + frames * 4);
  let peak = 0;
  let overNominal = 0;
  for (let offset = 56; offset < bytes.length; offset += 4) {
    const value = bytes.readFloatLE(offset);
    assert(Number.isFinite(value));
    peak = Math.max(peak, Math.abs(value));
    if (Math.abs(value) > 1) overNominal++;
  }
  assert(peak > 0.005, tap + ' missing signal, peak ' + peak);
  if (tap !== 'capture') assert(peak < 1, tap + ' exceeded the synthetic fixture range');
  return { peak, overNominal };
}

function toneFraction(bytes, startFrame, frequency) {
  const count = 4096;
  let energy = 0;
  let sumCos = 0;
  let sumSin = 0;
  for (let i = 0; i < count; i++) {
    const sample = bytes.readFloatLE(56 + 4 * (startFrame + i));
    const phase = 2 * Math.PI * frequency * i / sampleRate;
    energy += sample * sample;
    sumCos += sample * Math.cos(phase);
    sumSin += sample * Math.sin(phase);
  }
  return 2 * (sumCos ** 2 + sumSin ** 2) / (count * energy);
}

async function verifyExports(directory, mode, timed) {
  const files = await until(() => readdir(directory), entries => entries.length === 4 &&
    entries.every(file => !file.endsWith('.crdownload')), 'local exports');
  const report = JSON.parse(await readFile(join(directory, files.find(file => file.endsWith('.json'))), 'utf8'));
  assert.equal(report.schema_version, 1);
  assert.equal(report.mode, mode);
  assert.equal(report.resident.matchesFrozenFixture, false);
  assert.equal(report.pcm.endFrame - report.pcm.firstFrame, report.pcm.frames);
  assert.equal(report.pcm.drain, timed ? 'duration_limit' : 'stopped');
  if (timed) assert.equal(report.pcm.frames, 3 * sampleRate);
  else assert(report.pcm.frames >= sampleRate && report.pcm.frames < 3 * sampleRate);
  for (const [index, effect] of effects.entries()) {
    assert.equal(report.requestedAudio[effect].exact, arms[mode][index]);
    assert.equal(report.settings[effect], arms[mode][index]);
  }
  const peersConnected = report.events.find(event => event.name === 'peers_connected');
  const captureRequested = report.events.find(event => event.name === 'get_user_media_requested');
  const track = report.events.find(event => event.name === 'microphone_track_ready');
  const play = report.events.find(event => event.name === 'resident_source_scheduled');
  assert(peersConnected.elapsedMs <= captureRequested.elapsedMs);
  assert(captureRequested.elapsedMs <= track.elapsedMs && track.elapsedMs <= play.elapsedMs);
  assert(report.pcm.taps.capture.framesPresent > sampleRate);
  assert(report.pcm.taps.resident_rx.firstNonzeroFrame > report.pcm.taps.resident_tx.firstNonzeroFrame);
  for (const [tap, values] of Object.entries(report.pcm.taps)) {
    const file = files.find(name => name.endsWith('-' + tap + '.wav'));
    assert.equal(file, report.runId + '-' + tap + '.wav');
    const bytes = await readFile(join(directory, file));
    assert.deepEqual(checkWave(bytes, report.pcm.frames, tap), {
      peak: values.peak, overNominal: values.samplesOutsideNominalRange,
    });
    assert.equal(createHash('sha256').update(bytes).digest('hex'), values.waveSha256);
    if (tap !== 'capture') {
      const start = values.firstNonzeroFrame - report.pcm.firstFrame + 4800;
      assert(toneFraction(bytes, start, 893) > 0.9, tap + ' lost the resident tone');
      assert(toneFraction(bytes, start, 487) < 0.01, tap + ' contains off-frequency energy');
    }
  }
  const connected = report.stats.filter(row => row.near.dtls === 'connected' && row.near.selectedPair);
  for (const peer of ['near', 'far']) {
    for (const direction of ['inbound', 'outbound']) {
      const packets = connected.map(row => row[peer][direction][0]?.packets ?? 0);
      assert(packets.length >= 2 && packets.at(-1) > packets[0], peer + ' ' + direction + ' RTP did not advance');
    }
  }
  assert.equal(report.events.at(-1).name, 'resources_released');
  assert.equal(report.events.at(-1).tracksEnded, true);
  assert.deepEqual(report.events.at(-1).peerStates, ['closed', 'closed']);
  assert.equal(report.events.at(-1).contextState, 'closed');
  assert.equal(report.internal.referenceProvider, 'UNKNOWN');
  assert(!/deviceId|groupId|candidateId|localDescription|remoteDescription/.test(JSON.stringify(report)));
  const last = connected.at(-1).near;
  assert.equal(last.outbound[0].codec, 'audio/opus');
  assert.equal(last.inbound[0].codec, 'audio/opus');
  console.log(JSON.stringify({
    mode, frames: report.pcm.frames, drain: report.pcm.drain, statsSamples: report.stats.length,
    rtpPackets: [last.outbound[0].packets, last.inbound[0].packets],
    sampleRate: report.settings.sampleRate, captureChannels: report.settings.channelCount,
    capturePeak: report.pcm.taps.capture.peak,
    digitalRxLagFrames: report.pcm.taps.resident_rx.firstNonzeroFrame - report.pcm.taps.resident_tx.firstNonzeroFrame,
  }));
}

for (const [mode, values] of Object.entries(arms)) {
  assert.deepEqual(effects.map(effect => constraintsFor(mode, 'fixture').audio[effect].exact), values);
}
assert.throws(() => constraintsFor('unknown', ''));

const directory = await mkdtemp(join(tmpdir(), 'chrome-audio-lab-'));
let chrome;
let cdp;
let server;
try {
  server = await serve(0);
  const origin = 'http://127.0.0.1:' + server.address().port;
  assert.equal((await fetch(origin + '/')).status, 200);
  assert.equal((await fetch(origin + '/offline-test.mjs')).status, 404);
  assert.equal((await fetch(origin + '/', { method: 'POST', body: 'audio' })).status, 404);
  const profile = join(directory, 'profile');
  chrome = spawn(chromeBin, [
    '--headless', '--user-data-dir=' + profile, '--remote-debugging-port=0',
    '--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream',
      '--disable-audio-input', '--disable-audio-output', '--mute-audio', '--disable-background-networking',
    '--no-first-run', '--no-default-browser-check',
    '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1',
    'about:blank',
  ], { stdio: ['ignore', 'ignore', 'ignore'] });
  let launchError;
  chrome.on('error', error => { launchError = error; });
  const debuggerInfo = await until(async () => {
    if (launchError) throw launchError;
    if (chrome.exitCode !== null) throw new Error('Chrome headless exited ' + chrome.exitCode);
    return readFile(join(profile, 'DevToolsActivePort'), 'utf8').catch(error => {
      if (error.code !== 'ENOENT') throw error;
      return '';
    });
  }, text => text.includes('/devtools/browser/'), 'Chrome DevTools endpoint');
  const [port, browserPath] = debuggerInfo.trim().split('\n');
  cdp = new DevTools('ws://127.0.0.1:' + port + browserPath);
  await once(cdp.socket, 'open');
  const version = await cdp.send('Browser.getVersion');
  assert.equal(version.product, 'Chrome/158.0.8127.108');
  assert.equal(version.revision, '@5ff9b21a37fbc784561076fb23670ae4694bb605');
  const { targetId } = await cdp.send('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await cdp.send('Target.attachToTarget', { targetId, flatten: true });
  await cdp.send('Network.enable', {}, sessionId);
  await cdp.send('Page.navigate', { url: origin }, sessionId);
  const evaluate = async expression => {
    const response = await cdp.send('Runtime.evaluate', {
      expression, userGesture: true, awaitPromise: true, returnByValue: true,
    }, sessionId);
    if (response.exceptionDetails) throw new Error(response.exceptionDetails.exception?.description ?? response.exceptionDetails.text);
    return response.result.value;
  };
  const state = () => evaluate("(() => { const el=document.querySelector('#status'); return {phase:el?.dataset.phase,message:el?.textContent}; })()");
  const ready = phase => until(state, value => value.phase === phase, phase);
  const action = id => evaluate("document.getElementById(" + JSON.stringify(id) + ").click()");
  await ready('idle');
  assert.equal(await evaluate("document.querySelector('#start').disabled && !document.querySelector('#remote').srcObject"), true);
  const resident = fixture(893, Math.floor(sampleRate * 1.8)).toString('base64');
  const setFixture = value => evaluate("(() => { const data=new DataTransfer(); data.items.add(new File([Uint8Array.from(atob("
    + JSON.stringify(value) + "), c=>c.charCodeAt(0))],'synthetic.wav')); document.querySelector('#resident').files=data.files; })()");
  const configure = (mode, timing) => evaluate("document.querySelector('#seconds').value='3'; document.querySelector('#mode').value="
    + JSON.stringify(mode) + "; document.querySelector('#timing').value=" + JSON.stringify(timing));

  for (const mode of Object.keys(arms)) {
    const downloads = join(directory, 'result-' + mode);
    await mkdir(downloads);
    await cdp.send('Browser.setDownloadBehavior', { behavior: 'allow', downloadPath: downloads });
    await setFixture(resident);
    await configure(mode, mode === 'C' ? 'manual' : 'auto');
    await action('consent');
    await action('start');
    await ready('running');
    if (mode === 'C') await action('play');
    if (mode === 'A') {
      await delay(2200);
      await action('stop');
    }
    assert.match((await ready('idle')).message, /可下载/);
    assert.equal(await evaluate("document.querySelector('#remote').srcObject === null"), true);
    for (let index = 0; index < 4; index++) {
      await evaluate("document.querySelectorAll('#exports a')[" + index + "].click()");
      await delay(130);
    }
    await verifyExports(downloads, mode, mode !== 'A');
  }

  await action('consent');
  await action('start');
  await ready('running');
  await action('cancel');
  assert.match((await ready('idle')).message, /已取消/);
  assert.equal(await evaluate("!document.querySelector('#remote').srcObject && !document.querySelector('#exports a')"), true);

  await setFixture(Buffer.alloc(44).toString('base64'));
  await action('consent');
  await action('start');
  assert.match((await ready('idle')).message, /RIFF WAV/);
  await setFixture(resident);
  await evaluate("window.nativeInput=navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices); navigator.mediaDevices.getUserMedia=async constraints => { const stream=await window.nativeInput(constraints); window.heldTracks=stream.getTracks(); await new Promise(resolve=>{window.releaseHeld=resolve;}); return stream; }");
  await action('consent');
  await action('start');
  await until(() => evaluate('Boolean(window.releaseHeld)'), Boolean, 'held microphone promise');
  await action('cancel');
  await ready('cancelling');
  await evaluate('window.releaseHeld()');
  assert.match((await ready('idle')).message, /已取消/);
  assert(await evaluate("window.heldTracks.every(t=>t.readyState==='ended') && !document.querySelector('#remote').srcObject"));

  await evaluate("navigator.mediaDevices.getUserMedia=async constraints => { const stream=await window.nativeInput(constraints); window.rejectedTracks=stream.getTracks(); const track=window.rejectedTracks[0]; const before=track.getSettings(); track.getSettings=()=>({...before,echoCancellation:!before.echoCancellation}); return stream; }");
  await action('consent');
  await action('start');
  assert.match((await ready('idle')).message, /与所选配置不一致/);
  assert(await evaluate("window.rejectedTracks.every(t=>t.readyState==='ended') && !document.querySelector('#remote').srcObject"));
  assert([...cdp.requests].every(url => url.startsWith(origin + '/')), 'page made a nonlocal request');
  console.log('PASS fake-device Chrome A/B/C, two-way RTP, PCM exports, stop, cancel, late input and mismatch rollback');
} finally {
  cdp?.socket.close();
  if (chrome?.pid && chrome.exitCode === null && chrome.signalCode === null) {
    chrome.kill('SIGTERM');
    await once(chrome, 'exit');
  }
  if (server) await new Promise(resolve => server.close(resolve));
  await rm(directory, { recursive: true, force: true });
}
