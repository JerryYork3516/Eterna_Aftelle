import { AudioLabRun, residentSha256 } from './audio-lab.mjs';

const get = id => document.getElementById(id);
const output = get('remote');
let active;
let phase = 'idle';
let savedUrls = [];
let playbackStarted = false;

function setPhase(next, message) {
  phase = next;
  get('setup').disabled = next !== 'idle';
  get('start').disabled = next !== 'idle' || !get('consent').checked;
  get('play').disabled = next !== 'running' || playbackStarted || !active?.resident;
  get('stop').disabled = next !== 'running';
  get('cancel').disabled = !['starting', 'running', 'stopping'].includes(next);
  if (message) get('status').textContent = message;
  get('status').dataset.phase = next;
}

function showFixture() {
  const file = get('resident').files[0];
  get('fixture').textContent = file ? file.name : '未选择 WAV。可录制真人独讲。';
}

async function refreshDevices() {
  try {
    const devices = await navigator.mediaDevices.enumerateDevices();
    for (const [id, kind] of [['mic', 'audioinput'], ['speaker', 'audiooutput']]) {
      const menu = get(id);
      const previous = menu.value;
      const rows = devices.filter(device => device.kind === kind && device.deviceId && device.deviceId !== 'default');
      menu.replaceChildren(new Option('系统默认', ''));
      rows.forEach((device, index) => menu.add(new Option(device.label || '设备 ' + (index + 1), device.deviceId)));
      if ([...menu.options].some(option => option.value === previous)) menu.value = previous;
      else if (previous) {
        menu.add(new Option('已选设备不再可用', previous));
        menu.value = previous;
      }
    }
  } catch {
    get('status').textContent = '无法读取设备列表。请确认 Chrome 正在打开本机台架。';
  }
}

function clearExports() {
  savedUrls.forEach(url => URL.revokeObjectURL(url));
  savedUrls = [];
  get('exports').textContent = '停止录证并完成排空后可保存。';
}

function offerDownloads({ recordings, report }) {
  const links = get('exports');
  links.replaceChildren();
  for (const [name, bytes] of [
    ...Object.entries(recordings).map(([tap, bytes]) => [tap + '.wav', new Blob([bytes], { type: 'audio/wav' })]),
    ['timeline.json', new Blob([JSON.stringify(report, null, 2)], { type: 'application/json' })],
  ]) {
    const anchor = document.createElement('a');
    anchor.href = URL.createObjectURL(bytes);
    anchor.download = report.runId + '-' + name;
    anchor.textContent = name;
    savedUrls.push(anchor.href);
    links.append(anchor);
  }
}

function update(kind, data) {
  if (kind === 'levels') {
    get('capture-level').value = data[0];
    get('render-level').value = data[2];
  } else if (kind === 'stats') {
    const near = data.near;
    const up = near.outbound[0];
    const down = near.inbound[0];
    get('stats').textContent = [
      'ICE ' + near.ice + ' · DTLS ' + (near.dtls ?? '—'),
      '上行 ' + (up?.packets ?? '—') + ' 包 · ' + (up?.codec ?? '—'),
      '下行 ' + (down?.packets ?? '—') + ' 包 · ' + (down?.codec ?? '—'),
      'ERL ' + (up?.erlDb?.toFixed(2) ?? '—') + ' dB · ERLE ' + (up?.erleDb?.toFixed(2) ?? '—') + ' dB',
    ].join('\n');
  } else if (kind === 'resident_playing') {
    playbackStarted = true;
    if (phase === 'running') setPhase('running', '录证中 · 居民播放');
  } else if (kind === 'resident_ended' && phase === 'running') {
    get('status').textContent = '录证中 · 居民素材供数结束';
  } else if (kind === 'limit') {
    void stop();
  } else if (kind === 'failure') {
    void cancel(data.message);
  }
}

function reset(message) {
  active = undefined;
  get('consent').checked = false;
  get('capture-level').value = 0;
  get('render-level').value = 0;
  setPhase('idle', message);
}

async function start() {
  if (phase !== 'idle' || !get('consent').checked) return;
  clearExports();
  playbackStarted = false;
  get('settings').textContent = '—';
  get('stats').textContent = '—';
  setPhase('starting', '正在连接本地 WebRTC 并打开采集…');
  let run;
  try {
    run = active = new AudioLabRun({
      mode: get('mode').value, mic: get('mic').value, speaker: get('speaker').value,
      seconds: get('seconds').valueAsNumber, timing: get('timing').value,
      file: get('resident').files[0], output, update,
    });
    await run.prepare();
    if (run.closed) return;
    get('settings').textContent = JSON.stringify({ microphone: run.inputKind, ...run.settings }, null, 2);
    if (run.resident) {
      get('fixture').textContent = '居民 WAV SHA-256 ' + run.resident.sha256
        + (run.resident.sha256 === residentSha256 ? ' · 冻结素材' : ' · 其他素材');
    }
    setPhase('running', playbackStarted ? '录证中 · 居民播放' : '录证中 · 等待居民播放');
  } catch (error) {
    try {
      await run?.close();
      if (active === run) reset(run?.cancelMessage ?? '启动失败 · ' + error.message);
    } catch (releaseError) {
      if (active === run) reset('释放失败 · ' + releaseError.message);
    }
  }
}

async function stop() {
  if (phase !== 'running') return;
  const run = active;
  setPhase('stopping', '停止并排空 PCM…');
  try {
    const result = await run.finish();
    if (active !== run || run.cancelMessage) return;
    offerDownloads(result);
    reset('已停止并释放，录证可下载。');
  } catch (error) {
    if (active === run && !run.cancelMessage) await cancel(error.message);
  }
}

async function cancel(message = '已取消并丢弃。') {
  if (!active || phase === 'cancelling') return;
  const run = active;
  run.cancelMessage = message;
  setPhase('cancelling', run.micPending ? '正在取消 · 若有权限提示，请关闭提示。' : '正在取消…');
  try {
    await run.close();
    if (active === run && !run.micPending) reset(message);
  } catch (error) {
    reset('释放失败 · ' + error.message);
  }
}

get('consent').addEventListener('change', () => setPhase(phase));
get('resident').addEventListener('change', showFixture);
get('devices').addEventListener('click', refreshDevices);
get('start').addEventListener('click', start);
get('play').addEventListener('click', () => active?.playResident());
get('stop').addEventListener('click', stop);
get('cancel').addEventListener('click', () => cancel());
window.addEventListener('pagehide', () => {
  if (active) void active.close().catch(error => console.warn(error.name));
  clearExports();
});
setPhase('idle');
void refreshDevices();
