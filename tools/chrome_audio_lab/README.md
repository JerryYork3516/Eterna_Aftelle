# Chrome 全双工音频台架 · Stage 7.5.11

独立 macOS 台架，向 Chrome 请求原生 AEC、NS、AGC，通过两个同页 PeerConnection 建立双向音频。仅居民接收轨连接扬声器。实验使用固定 Chrome 158.0.8127.108 和 Chromium `5ff9b21a37fbc784561076fb23670ae4694bb605`。对应 WebRTC 为 `fb1c41a93d92d4188f068f437d80ef2c4b50c3a9`。

## 本机运行

需要 Node.js 24 与固定版 Chrome。台架直接提供静态页面及浏览器 ES modules，依赖安装和打包步骤均为零。

```sh
node tools/chrome_audio_lab/serve.mjs
```

在 Chrome 打开 `http://127.0.0.1:8765`。服务仅监听环回地址。待机时可刷新浏览器已暴露的输入／输出设备列表。首次授予麦克风权限前，Chrome 可能隐藏设备名称或选项。使用系统默认时，开始前应在 macOS 只读确认默认输入与输出。明确选择输出时，台架检查 `setSinkId` 读回，失败会退出。

| 配置 | AEC | NS | AGC |
| --- | --- | --- | --- |
| A | 关 | 关 | 关 |
| B | 开 | 关 | 关 |
| C | 开 | 开 | 开 |

C 与 GPT Live 同次通话中读到的三项开关相符。三组都要求 Chrome 原样读回布尔值，格式则请求 48 kHz、单声道、16 位和约 10 ms，并照实展示实际结果。

## 获授权后的操作

1. 记录 Chrome 版本、设备路由、音量、Mic Mode 和素材哈希。选择 WAV、A/B/C、录证时长和播放时机。纯真人场景可留空素材。
2. 每次授权独立勾选录证同意并点「开始录证」。手动播放用于安排纯居民、真人独讲、持续双讲和播放后恢复。冷启动用「采集就绪后播放」，以实际事件和独立近端轨检验字头位置。
3. 居民首次开始播放前后记下动作。页面音量表读麦克风处理后与居民接收轨的 RMS；如需定量结果以 PCM 为准。
4. 用「停止并保留」结束，或等样本上限自动停止。下载 `timeline.json` 和三个同 UUID 的 WAV。用「取消并丢弃」放弃试次。若 Chrome 的权限提示仍开着，关闭该提示以完成取消。

居民 WAV 通过 `AudioBufferSourceNode → MediaStreamAudioDestinationNode → Resident RTCPeerConnection → Host RTCPeerConnection → audio 元素 → 输出设备`。麦克风经 `getUserMedia → Host RTCPeerConnection → Resident RTCPeerConnection`，居民端收到的麦克风轨始终没有播放接线。台架先建立居民接收播放链，后请求麦克风，最后按实际运行阶段供给居民素材。

三个 WAV 都是 48 kHz、单声道、IEEE float32。观测图使用 `AudioContext` 的 `sinkId: {type: 'none'}`，保留该测点的浮点样本。原轨的采样率或声道不同，由 Chrome 在到达观测点前重采样或混为单声道。比较时同时核对 JSON 的原轨格式和导出格式。居民发送图保持 WAV 解码时的声道数。WebRTC 编解码及浏览器路径可改变接收声道布局和样本。

| 文件 | 测点 |
| --- | --- |
| `capture.wav` | Chrome 原生处理后的本机麦克风轨，编码前 |
| `resident_tx.wav` | WAV 解码后送入居民发送图时的数字样本 |
| `resident_rx.wav` | 主端接收轨解码后的旁路样本，设备播放之前 |
| `timeline.json` | 约束、实际设置、事件、各点样本区间、非零首样本、各 WAV 摘要、双端 RTP 和可用 AEC 统计 |

同一录证在三个测点使用同一 Web Audio 48 kHz 样本坐标，连续性错误会拒绝导出。尚未连接输入的区间以零填充，`framesPresent` 统计实际有输入栅格的样本。`firstNonzeroFrame` 记录数字波形出现时间。应用时间使用单调 `performance.now()`。两个时基都没有给出 ADC、DAC 或内部 AEC 参考 PCM 的时标。

## 离线验收

```sh
node tools/chrome_audio_lab/offline-test.mjs
```

测试新建临时 Chrome profile，并强制 Chrome 内建合成麦克风、虚拟输出和静音。使用真实 Chrome PeerConnection、AudioWorklet 与本地下载流程。版本不符合固定值则拒绝验收。测试实例退出后回收临时 profile、下载及生成的夹具。本机人工实机入口使用日常 Chrome 和另行授权，独立于上述测试进程。
