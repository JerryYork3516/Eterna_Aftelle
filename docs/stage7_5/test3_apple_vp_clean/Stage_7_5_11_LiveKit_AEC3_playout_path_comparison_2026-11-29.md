# Stage 7.5.11 · 固定版远端接收与本地 PCM 播放路径离线对照

2026-11-29 · Aftelle `4d3d17f12cf1b6e851ad184a67e3e15db1f3b57d` · `PASS_LIMITED`

在固定版原生 WebRTC 接收链和本地 `render-pre` 写入之间，使用同一份实测 PCM、同一供数节拍和同一合成采集输入。汇合处后的参考、返回给 ADM 的播放缓冲，以及 AEC3 采集输出逐样本一致。远端接收端在本次离线输入下出现了实际的起播缓冲时间差。两项结果分别约束汇合后的处理和汇合前的供数。

## 源码核对

- 固定 Swift 修订 `1f69f1d77c683a7f46dce653b891edf00660bfc3` 的清单把 WebRTC 固定为 `150.7871.08`。官方发布 ZIP 的 SHA-256 声明为 `008dbf8187843ab708afa44b65b8041d8ce8da99e530608cd85aa6ea3551529a`。本轮使用同版本源码重链的离线专用 framework。 [Swift Package](https://github.com/livekit/client-sdk-swift/blob/1f69f1d77c683a7f46dce653b891edf00660bfc3/Package.swift#L17) · [WebRTC Release Package](https://github.com/livekit/webrtc-xcframework/blob/150.7871.08/Package.swift#L17)
- Swift 订阅流程从已有的原生 WebRTC 媒体轨创建 `RemoteAudioTrack`，再绑定订阅传输和接收器。公开的单轨 renderer 是原生音轨的 sink。Swift 的 `renderPreProcessingDelegate` 直接设置共享 Factory 的 APM delegate，处理的是混合后的远端 PCM。 [RemoteParticipant](https://github.com/livekit/client-sdk-swift/blob/1f69f1d77c683a7f46dce653b891edf00660bfc3/Sources/LiveKit/Participant/RemoteParticipant.swift#L124) · [RemoteAudioTrack](https://github.com/livekit/client-sdk-swift/blob/1f69f1d77c683a7f46dce653b891edf00660bfc3/Sources/LiveKit/Track/Remote/RemoteAudioTrack.swift#L47) · [AudioManager](https://github.com/livekit/client-sdk-swift/blob/1f69f1d77c683a7f46dce653b891edf00660bfc3/Sources/LiveKit/Audio/Manager/AudioManager.swift#L197) · [RTC Factory](https://github.com/livekit/client-sdk-swift/blob/1f69f1d77c683a7f46dce653b891edf00660bfc3/Sources/LiveKit/Core/RTC.swift#L209)
- 本机固定原生源码 HEAD 为 `7c1a802ab4e0d74f28ee997678346b3e753ef42a`。`audio/audio_receive_stream.cc:163,379` 把真实接收流注册为 mixer source 并委托 `ChannelReceive`，`audio/channel_receive.cc:422,691` 收 RTP 并从 NetEq 取解码音频，`audio/audio_state.cc:82` 把 source 加到同一 mixer。`audio/audio_transport_impl.cc:218` 从 mixer 取 10 ms，调用 APM reverse 再返回 ADM 所请求格式的 PCM。`modules/audio_processing/audio_processing_impl.cc:1662` 的顺序是 render-pre、分频带、AEC3 AnalyzeRender、回写。`modules/audio_device/audio_device_buffer.cc:346` 是设备侧消费该 transport 回调的位置。
- 本地探针在同一个 APM 的 render-pre 原地写入 PCM。探针的 WAV 读取、格式适配和实机运行调度留在它自己的上游。 [现有探针写入位置](https://github.com/JerryYork3516/Eterna_Aftelle/blob/4d3d17f12cf1b6e851ad184a67e3e15db1f3b57d/tools/livekit_aec3_probe/DeviceProbe.mm#L150)

## 离线实测

A 组使用原生 `RtpStreamReceiverController → AudioReceiveStreamImpl → ChannelReceive → NetEq/L16 → AudioMixer`。48 kHz 单声道合成 PCM 封装为内存 RTP，精确每 10 ms 一包，L16 保留整数 PCM。记录真实解码 sink、mixer 输出、render-pre 输入与输出、`NeedMorePlayData` 所返回的 PCM 和 AEC3 内部观测。

B 组没有接收流，保留正常的空 mixer 和本地原地写入方式，将 A 组**真实解码并经过原生格式适配后**捕到的 render-pre 帧按原序写回。每组在独立进程中创建同配置的一个 Factory。同一组内，播放参考和采集共用该 Factory 的原生 APM。

测试用 600 个确定性 10 ms 步，固定先拉播放再送采集。采集 PCM 完全相同，向 AudioTransport 提供的模拟采集延迟为 40 ms。驱动直接调用真实 AudioTransport 两条回调。测试读取 `NeedMorePlayData` 的实际输出缓冲，设备和 AudioEngine 调度保持停止。全程显式禁网。

| 实测点 | A 和 B 的差异 |
| --- | --- |
| 进入 render-pre 前 | A 的 288,000 个解码样本与 mixer 输出逐样本相同。B 的 600 个 mixer 帧均静音。 |
| render-pre 写回 | 191,840 个有效样本零差值。首帧 16 kHz，其余 599 帧 32 kHz。 |
| AEC3 实际反向参考 | 191,840 个分频带样本零差值。低频带 600 帧，高频带 599 帧，每频带 16 kHz。 |
| AudioTransport 向 ADM 返回的 PCM | 48 kHz 单声道，288,000 个 Int16 样本零差值。 |
| capture-post | 48 kHz 单声道，288,000 个 Float32 样本零差值。 |
| AEC3 内部状态 | 23,984 条观测记录在排除实际主机时标后完全一致，含样本区间、PCM、E/Y 选路、延迟标志和缓冲事件。 |

- 两组 APM 原生配置前后读回一致。软件 AEC3 开，独立 NS、GC1、GC2 和额外 HPF 配置关，Apple VP 禁用策略生效且 ADM 保持停止。原生观测显示固定版 AEC3 自己要求的 capture HPF 存在。实验未改算法、自动对齐或参数。
- A 和 B 的实际 E/Y 选路都是 E 1,115 块、Y 383 块。两个起步块报告参考未就绪。记录到相同的起步 reset、两次 underrun 和一次延迟更新。1,166 个有效延迟块的 render buffer 偏移均为 11 个 4 ms 块。渲染 lane 无队列拒绝和观测溢出。另一次 A 和 B 独立重复的全部 PCM、传输元数据及排除主机时标后的 trace 也一致。
- 供数节拍每 10 ms 一次，但原生接收 PCM 并未立刻逐帧按 RTP 的标称时刻出现。600 帧之间的 599 个 RTP 时间戳步进，有 591 个为 480 样本、8 个为 360 样本。接收端在前 48 个 10 ms 步内建立了 990 样本的稳定偏移，首个非零样本因此晚了 20.625 ms。补偿该偏移后核对的 239,010 个样本和原始合成输入逐样本相同。A 的 mixer elapsed 有效，B 为 `-1`；两组都没有 RTCP sender report，因此没有有效 NTP 时标。这些是本次模拟 NetEq 的时序数据。
- 负控沿用 B 的采集和配置，仅从预热后将参考推迟 30 ms。capture-post 有 196,783 个样本发生变化，E/Y 变成 1,107/391，有效 render buffer 偏移变成 3 个 4 ms 块。这里的块数是内部缓冲偏移。

## 仍有的缺口

固定版本公开 Swift 订阅接口依赖已有的 Room 轨、publication 和接收器，没有把解码后 PCM 塞进一条已订阅远端轨的入口。离线从内存 RTP 开始，实际跑到原生接收链和共用 APM。真实 Swift 订阅事件、协商出的 Opus 设置、网络抖动、多轨混音、发送轨带来的采集格式配置、系统路由和设备时钟留待对应场景验证。本轮的 20.625 ms 和 30 ms 样本级结果不外推成历史实机的失配。

同一参考波形和供数节拍已经足以复现相同的 AEC3 决策。在这个范围内，换到 Swift 远端音轨后没有额外的抑制步骤可解释差异。现有实验中残留和起音压低的根因仍未知。

## 复现和身份

- 离线专用 framework SHA-256 为 `facc219849fd7bc85828d21951852f46e902cf0b7bf55821ba8e75fb9f8ba5de`，助手 SHA-256 为 `72e6c860cd0f7c620e5afddf36f1bfc9871b56185a5d2506360cc0f984d0738c`。以既有 observed framework `f2c3e897c0c0182d6dd43e71d2e68bf13a0781629c6852ea23b549fdd7fa5a38` 为基线。GN 采用相同 arm64 macOS 配置，未添加运行时 field trial。临时重链只替换了 `audio_state.cc` 和 `audio_transport_impl.cc`，沿用既有 APM trace，设备启动由临时驱动阻止。
- 用仓库的 `tools/livekit_aec3_probe/observation/build_fixed_sdk.sh` 和已同步固定源码准备 observed 缓存。从仓库根目录运行下方命令，`sdk_cache` 指向固定版已构建的私有缓存。脚本在新的私有临时目录构建和运行。已在新目录重跑，排除 framework 构建摘要及含主机时标的 trace 文件摘要后，结构化证据逐字段一致。系统包不允许从已有沙盒再建立禁网子沙盒时，在父沙盒外启动该显式禁网命令。脚本使用固定 PRNG 种子、内存 L16 和合成采集，无私人素材。
- 证据摘要保留逐样本比对、时序、内部状态和合成素材摘要。复现生成的 `isolated-link-recipe.json` 记录编译与链接参数，`final-*.log` 记录原生配置、回调计数、观测排空和 ADM 停止状态。 [脱敏证据摘要](../../../tools/livekit_aec3_probe/observation/playout_comparison/evidence.json) · [临时原生接收驱动补丁](../../../tools/livekit_aec3_probe/observation/playout_comparison/webrtc-7c1a802-playout.patch)

```bash
bash tools/livekit_aec3_probe/observation/playout_comparison/reproduce.sh "$PWD" "$sdk_cache"
```

```ini
LIVEKIT_AEC3_RECEIVE_VS_INJECT_OFFLINE = PASS_LIMITED
LIVEKIT_AEC3_HARDWARE = NOT_RUN
LIVEKIT_AEC3_ACOUSTIC = NOT_RUN
LIVEKIT_AFTELLE_ADOPTION = BLOCKED
AEC_ROOT_CAUSE = UNKNOWN
CLOCK_ROOT_CAUSE = UNKNOWN
SQ_M1 = OPEN
Formal_Test3 = BLOCKED
Test3.execution_authorized = false
DEVICE_RUNS_THIS_TASK = 0
```

Stage 7 禁止项检查为 `PASS`。改动限于独立离线复现目录、计算后的脱敏证据摘要和本报告。Runtime API、DR schema、生产语音链和平台 target 均无改动，未进入 Stage 8。原始 trace、合成音频和构建产物留在本机。
