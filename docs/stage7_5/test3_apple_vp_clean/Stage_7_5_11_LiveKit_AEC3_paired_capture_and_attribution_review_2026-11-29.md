# Stage 7.5.11 LiveKit AEC3 配对双讲证据与归因审核

2026-11-29。供 GPT 独立审核。本报告总结两次获授权的本机 DEBUG 双讲研究运行，以及固定 SDK 的静态核查。配对采集实现保留在本地验证工作树，本次提交只交付这份报告。 [预检收口记录](Stage_7_5_11_LiveKit_AEC3_preflight_closeout_2026-11-29.md)

## 当前结论

- 本机 DEBUG 实机链路完成。同一 LiveKitWebRTC Factory、ADM、APM 使用 TinyUSB 和 Mac mini 内置扬声器，Standard Mic Mode，软件 AEC3 开启，Apple VP 和独立 NS、GC1、GC2、额外 HPF 的公开配置关闭。运行时核对了默认设备和共享聚合设备的物理成员与方向。使用固定居民原幅素材和既有实验配置。
- 配对 WAV 支持居民残留与双讲中局部真人压低。证据将局部人声变化限定在 ADM 输入混音节点至 APM 输出之间。线性抵消、AEC3 内部抑制以及参考对齐的责任尚未分开。
- 固定 WebRTC 源码可生成线性候选输出。当前 macOS 预编译包的公开接口无法取到该信号。下一步建议在同一源码修订的独立 DEBUG 构建中只增加观测，再进行无设备验证。设备执行需另行授权。

## 已有实机证据

两次研究运行各 15 秒。首次导出处理后录音，配对运行导出同次 ADM 输入混音节点和 APM `capture-post` 两份录音。配对运行的两份 WAV 均为 48 kHz、单声道 PCM16、720,000 帧，哈希与同一运行的脱敏 JSON 一致。阶段提示完整，原生开始与停止状态为 0，ADM 释放及已获准进入的探针回调排空。输出 mixer 上有带时标的非零 PCM。该 mixer 测点位于物理扬声器之前。

| 对照 | 观察 | 解释边界 |
|---|---|---|
| 居民参考成分 | 配对运行中，对齐固定居民素材后，1.2–3.0 kHz 参考投影整段约从 −29.2 到 −40.5 dBFS，减少约 11 dB。处理后 5.93–6.63 秒一段只减少约 4 dB，仍显著匹配原素材，与首次双讲的残留窗口重合。 | 同频带、对齐后的参考投影。它只描述可匹配到原素材的分量。 |
| 局部真人变化 | 处理前 7.05–7.20 秒约 123 Hz 的近端基频及其谐波，在处理后约 7.07–7.22 秒变弱。110–150 Hz 从 −24.6 到 −66.9 dBFS。225–260 Hz 约降 12 dB，450–550 Hz 约降 2 dB。固定居民参考在最低一带很弱，局部线性回声拟合也未能解释该分量。 | 约 42 dB 只对应该 150 ms 和这一窄带，支持局部、频率选择性真人压低。 |
| 独讲及恢复 | 播放前和播放后，匹配真人段的宽带电平前后仅差约 0.3 dB。 | 说明本次明显衰减集中于部分双讲窗口。 |

居民参考用固定原 WAV 的同频带波形，在各自文件内寻找相关峰，再比较同一素材时段的幅度投影及错位对照。素材前 1 秒为数字静音，窗口的居民播放提示早于素材实际有声起点。真人对照先用无居民声的独讲段做波形对齐。两份捕获文件约 17.5 ms 的相对偏移只用于对齐 WAV。配对证据没有 AEC3 原生线性流、逐块实际抑制输入或参考延迟估计，无法反推现场的三个内部环节。

参考资产 SHA-256 为 `774e450ce1ff92402051f89ae4fcd537d74367deff9c2f92670ba0f6637d47ea`。私人 WAV、原始诊断和用户目录路径均留在本机。报告中的数字是基于本机文件的脱敏观测，仓库不包含可供复算的私人音频。

## 固定版本能否导出线性信号

核对了 **LiveKitWebRTC 150.7871.08** macOS 双架构 framework 和其 WebRTC 修订 `7c1a802ab4e0d74f28ee997678346b3e753ef42a`。核对的原始 macOS framework 二进制 SHA-256 为 `ec5bfaeb84447ae7556cd0614da9d94a3f109705b99d024db5a1464390d18085`。 [发行记录](https://github.com/livekit/webrtc-xcframework/releases/tag/150.7871.08)

- C++ 的 `GetLinearAecOutput()` 返回最近的线性帧。对本次单声道，输出为 16 kHz、每 10 ms 160 个归一化浮点样本。初始化需要同时打开 `AudioProcessing::Config.echo_canceller.export_linear_aec_output` 和 `EchoCanceller3Config.filter.export_linear_aec_output`，分别建立 APM 输出缓冲和 AEC3 分帧器。两个默认值均为关闭。 [APM 接口与配置](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/api/audio/audio_processing.h#L581-L586) · [AEC3 配置默认值](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/api/audio/echo_canceller3_config.h#L112-L120) · [APM 缓冲初始化](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/modules/audio_processing/audio_processing_impl.cc#L1887-L1893) · [AEC3 分帧器初始化](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/modules/audio_processing/aec3/echo_canceller3.cc#L809-L815)
- macOS 预编译包的公开配置和委托未暴露这两个开关或线性帧。arm64 和 x86_64 均无可直接链接的同名 getter。arm64 的 AEC Dump 工厂实现返回空。固定源码中，普通 dump 的采集 PCM 测点位于 APM 输入和输出，未包含线性候选，反向 PCM 的记录点则先于本探针的 render-pre 注入。 [SDK 包装层](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/sdk/objc/components/audio/RTCDefaultAudioProcessingModule.mm#L39-L64) · [空 dump 工厂](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/modules/audio_processing/aec_dump/null_aec_dump_factory.cc#L24-L43) · [反向记录次序](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/modules/audio_processing/audio_processing_impl.cc#L1584-L1606)
- 线性流导出的是候选 `E` 的低频带。抑制器后续使用 `UseLinearFilterOutput() ? E : Y` 选择实际输入，其中 `Y` 是线性抵消前的采集频谱。最终 `capture-post` 还位于可选的 APM post-filter 之后。严格归因需要观测实际选路和抑制边界。 [线性候选与选路](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/modules/audio_processing/aec3/echo_remover.cc#L423-L475) · [抑制增益应用点](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/modules/audio_processing/aec3/echo_remover.cc#L522-L530) · [APM 回调次序](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/modules/audio_processing/audio_processing_impl.cc#L1417-L1430)

## 下一步审核范围

建议基于相同源码修订制作独立 DEBUG 观测构建。保留现有配对 WAV。仅在 APM 建立时启用两个线性导出开关，冻结其余参数、居民原幅 WAV、设备、电平及 Standard Mic Mode。诊断仅记录同一运行中有界的 PCM、帧号、时标与实际选路。处理回调不写文件，不做逐帧文本日志。当前 getter 会再次获取捕获锁，采集回调已经在该锁内。可在原有处理持锁区直接旁路复制，或在线程串行处理返回后按帧号取值。用 10 ms 定时轮询可能重复或漏掉帧。 [getter 与采集锁](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/modules/audio_processing/audio_processing_impl.cc#L1654-L1676) · [串行处理入口](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/audio/audio_transport_impl.cc#L58-L69)

| 待区分环节 | 同次测点和判据 |
|---|---|
| 线性抵消 | 对照相同帧的 AEC3 入口低频带与线性候选 `E`。若原入口中真人音节完整而 `E` 已变弱，且该窗口抑制器确实使用 `E`，证据指向线性阶段。现有 ADM 输入 WAV 可作旁证。参与精确比较的频带保持一致，以独讲波形校正分帧差和固定响应差。 |
| AEC3 内部抑制 | 每块记录 `E/Y` 选路，旁路取得实际抑制输入和抑制后、APM post-filter 前的低频带。若实际输入中的真人谐波仍清楚而增益应用后才下降，证据指向内部抑制。 |
| 参考对齐 | 同次记录实际进入 AEC3 的 render PCM、块序与可用时标，并关联内部延迟变化、缓冲欠载或溢出、重置与漂移证据。核对异常是否与残留、选路或压制出现在同一窗。对同一输入和参考做仅改变偏移的离线对照，可以检验敏感性。内部 `delay_ms` 基于对齐缓冲的 4 ms 块，默认设备延迟提示也不能当作物理延迟。 [延迟与缓冲事件](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/modules/audio_processing/aec3/block_processor.cc#L136-L194) · [延迟指标](https://github.com/webrtc-sdk/webrtc/blob/7c1a802ab4e0d74f28ee997678346b3e753ef42a/modules/audio_processing/aec3/block_processor.cc#L222-L226) |

审核通过后，先用合成 PCM 在无设备环境比较关闭和启用观测时的处理输出是否一致，并核验线性帧完整性和配对、`E/Y` 切换、参考错位对照、取消和回滚。只有在数字路径等价性和证据完整性成立后，再请用户授权一次配对设备试验。历史的两份录音可用于选取复核窗口，无法补成历史同次线性输出。

请 GPT 重点复核三点。

1. 上述局部真人衰减和居民残留的证据解释，是否与各自的频带、窗口和测点相符。
2. 只增加诊断观测的范围，是否足以分清线性抵消、真实抑制器输入以及 AEC3 参考对齐。
3. 离线等价性、证据完整性和实机单次授权，是否足以作为下一阶段准入。

## 状态

```ini
LIVEKIT_AEC3_DEVICE_HARNESS = PASS_LIMITED
LIVEKIT_AFTELLE_ADOPTION = BLOCKED
AEC_ROOT_CAUSE = UNKNOWN
CLOCK_ROOT_CAUSE = UNKNOWN
SQ_M1 = OPEN
Formal_Test3 = BLOCKED
Test3.execution_authorized = false
DEVICE_RUNS_THIS_TASK = 0
```

`DEVICE_RUNS_THIS_TASK` 指本次审核材料整理。前文的两次研究运行发生在此前的独立授权下。

Stage 7 Forbidden Checklist 为 `PASS`。本次改动仅为本报告，触碰红线为零。代码、Runtime API、DR schema、平台 target 和 Stage 8 均无改动，本次报告提交无待确认项。
