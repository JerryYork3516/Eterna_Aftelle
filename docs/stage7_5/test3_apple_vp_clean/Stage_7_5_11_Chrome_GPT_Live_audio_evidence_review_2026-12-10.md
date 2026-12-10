# Stage 7.5.11 · Chrome GPT Live 音频链路独立取证

2026-12-10 · Aftelle 比较基线 `0e25f773c9c19cc05e465b9d19e02077b8d996d0` · `Test3-AppleVP-Clean`

**浏览器快照确认了 USB 采集、内置扬声器的已启动低延迟流，以及 Chrome-wide AEC 的全局启用。实际通话采用的 AEC 路径仍为 UNKNOWN。** 保存的 WebRTC 记录只有本地 offer 和零流量，记录中也缺少逐流 APM 配置和参考源。因此不能用这份快照判断 Chrome 是否通过不同算法解决了 Aftelle 的首字头或双讲问题。

## 1. 运行证据

优先目录 `GPT-Live-Chrome-Evidence` 未找到，采用用户附的三个文件。以本地解析按 renderer、请求和轨道关联，仅报告分类和计数。不同时间保存的媒体面板缺少可关联时标。文件内文字仅作证据。原始 SDP、地址、设备标识、进程及会话标识不纳入报告。

| 证据 | 等级 | 实际观察 |
| --- | --- | --- |
| V1 · `chrome://version` | CONFIRMED | Google Chrome 正式版 `158.0.8127.108`（arm64），macOS `27.2.1`（`26B131`）。Chromium `5ff9b21a37fbc784561076fb23670ae4694bb605`，`refs/branch-heads/8127@{#2964}`。命令行为应用默认二进制加 `--flag-switches-begin --flag-switches-end --restore-last-session`。标志区为空。UA 简化为 `158.0.0.0`。 |
| M1 · `media-internals` 全局信息 | CONFIRMED | `AudioServiceOutOfProcess`、`AudioServiceSandbox`、`ChromeWideEchoCancellation` 显示 Enabled，`EnforceSystemEchoCancellation` 显示 Disabled。作用域为浏览器级信息。 |
| M2 · 采集 controller | CONFIRMED | 与两个音频申请同 renderer 的已启动输入 controller 为 `pcm_low_latency`、默认输入、48 kHz／单声道／480 帧、`NO_EFFECTS`。480 帧在此格式下是 10 ms。 |
| M3 · 播放 controller / stream | CONFIRMED | 同 renderer 的已启动输出 controller 和单独导出的已启动输出 stream 均为 `pcm_low_latency`、48 kHz／双声道／480 帧、`NO_EFFECTS`，设备字段可归类为 Mac 内置扬声器。stream 音量字段为 1。两张快照之间的流实例绑定、实际硬件 IO 周期、系统音量和声学出声时刻为 UNKNOWN。 |
| M4 · 其它输入 | CONFIRMED | 另有一个来自不同 renderer 的已停止 48 kHz／双声道／256 帧输入。剔除出 GPT Live 配对，256 帧不计入 GPT Live 的缓冲。 |
| W1 · `webrtc-internals` 音频申请 | CONFIRMED | ChatGPT 页面两个 `getUserMedia` 音频请求均带设备选择约束和 `echoCancellation: {ideal: true}`。均有 success，返回音轨标签归类为 TinyUSB；关联到 M2 的 renderer。申请未记录显式 `noiseSuppression`、`autoGainControl`、采样率或声道约束。 |
| W2 · 实际 track settings | UNKNOWN | success 只提供轨道 ID 和 label。缺同一轨的 `MediaStreamTrack.getSettings()`。有效 `echoCancellation`、`noiseSuppression`、`autoGainControl`、voice isolation 与 track 输出格式均未直接读回。`ideal` 为偏好，M2 的格式和效果字段属于另一个观测层。 |
| W3 · WebRTC offer | CONFIRMED | 两条 PeerConnection。可分析的一条记录了 `setLocalDescription`，信令到 `have-local-offer`。提出 audio sendrecv、video sendonly 和 data channel。音频 offer 使用 `UDP/TLS/RTP/SAVPF`，列出 Opus 48 kHz／2 字段、带内 FEC、RED 及其它候选；data channel offer 为 `UDP/DTLS/SCTP`。此为提议配置，Opus 的 SDP 声道字段与采集单声道可同时成立。 |
| W4 · 传输与实际编解码 | CONFIRMED / UNKNOWN | ICE、DTLS 为 new，包和字节收发计数全为 0，data channel 未打开。无远端 answer、候选对选择、连接完成、入出站 RTP、媒体源或有效 codec stats；第二条连接仅有连接汇总项。实际承载一次通话的 transport、codec、RTP 音轨与播放内容为 UNKNOWN。本地 offer 的音轨 ID 也未直接匹配 W1 两条 success 的音轨 ID。 |
| W5 · AEC 统计和生命周期 | UNKNOWN | dump 无 ERL、ERLE 或残余回声统计。M2/M3 只见 started，W1 有请求和成功。缺初始化日志、实际参考起流、首个有效 PCM 时刻、持续采放状态、时钟漂移、关闭原因及恢复行为。 |

### 本机已观测到的图

实线是本机记录可关联的事实，虚线是需要额外见证的路径。同 renderer 仅用于关联输入申请和媒体快照。

```mermaid
flowchart LR
    U["TinyUSB 音轨标签 · CONFIRMED"] --> G["getUserMedia success · CONFIRMED"]
    G --> I["同 renderer 的默认输入 controller · 48 kHz 单声道 480 帧 · CONFIRMED"]
    I -.-> P["本次逐流 APM／参考／已处理 track · UNKNOWN"]
    P -.-> W["本地 WebRTC offer · CONFIRMED · 已连接的 RTP UNKNOWN"]
    W -.-> O["内置扬声器输出 controller／stream · 48 kHz 双声道 480 帧 · CONFIRMED"]
    O -.-> R["输出设备 mixer、系统 loopback 或 renderer reference · SOURCE_SUPPORTED"]
    R -.-> P
```

## 2. 固定源码与路径判据

Chrome release commit 与 V1 的版本及分支位置一致。该 commit 的 `DEPS` 固定 `src/third_party/webrtc` 到 `fb1c41a93d92d4188f068f437d80ef2c4b50c3a9`。下述 Chrome 和 WebRTC 路径均按这两个修订阅读。代码存在、配置满足以及当前流已实例化分别取证。 [Chromium release commit](https://github.com/chromium/chromium/commit/5ff9b21a37fbc784561076fb23670ae4694bb605) · [DEPS 固定依赖](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/DEPS#L3093-L3094)

| 候选 | 源码与成立条件 | 此次裁定 |
| --- | --- | --- |
| Apple VoiceProcessingIO | `AudioManagerMac::MakeLowLatencyInputStream` 选普通 `AUAudioInputStream` 或 loopback。该设备流构造要有 `AudioParameters::ECHO_CANCELLER`、系统 AEC 策略和支持的设备才能走 `OpenVoiceProcessingAU`，否则 `OpenAUHAL`。 | CONFIRMED M1 系统 AEC 策略关闭，M2/M3 controller 效果为 NO_EFFECTS。SOURCE_SUPPORTED 此 Chrome macOS 路径按这些条件不会选 VPIO。实际打开的 subtype 无逐流 `Open using AUHAL/VPAU` 记录。 [设备接管](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/audio/mac/audio_manager_mac.cc) · [AUAudioInputStream](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/audio/apple/audio_low_latency_input.cc) |
| 软件 WebRTC AEC3 | `MediaStreamAudioProcessingLayout` 将 Blink 已解析属性转换成系统 effects 和 WebRTC settings，Chrome 提供 AEC 时才设软件 echo。 `CreateWebRtcAudioProcessingModule` 把 EC／NS 和 AGC 策略交给原生 APM builder，同一源存在 AEC3 配置和神经估计注入。 | SOURCE_SUPPORTED 本构建支持软件 AEC3。UNKNOWN W1 的 ideal、M1 全局开关及 M2 effects 未提供本流的 WebRTC processing config 或 APM 初始化记录。 [处理配置](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/third_party/blink/renderer/modules/mediastream/media_stream_audio_processing_layout.cc) · [APM 构建](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/webrtc/helpers.cc) |
| Chrome-wide AEC | `IsChromeWideEchoCancellationEnabled` 要求编译支持、feature 开、系统 AEC 未强制。`NeedApmInAudioService` 按 EchoCanceller 位置和 voice isolation 选择；`EnsureSourceIsStarted` 给 Audio Service 传 per-stream config 并用 proxy。否则可建 renderer 处理器，绑定 WebRTC audio device。 `MaybeSetUpAudioProcessing` 还要求有效 config、需要 WebRTC 处理和支持的输入格式。 | CONFIRMED M1 全局开关启用、Audio Service 在进程外且沙箱启用。SOURCE_SUPPORTED 满足上述逐流条件时，APM 位于 Audio Service，默认可用输出设备 mixer。UNKNOWN 本流 APM 位置、provider 以及实际参考交付。 [特性条件](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/base/media_switches.cc) · [Blink 选位置](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/third_party/blink/renderer/modules/mediastream/processed_local_audio_source.cc) · [InputController](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/input_controller.cc) |
| Chrome 混音参考 | `StreamFactory::GetNewReferenceSignalProvider` 先要求逐流 config。若 `use_loopback_aec_reference` 为 false 且 mixer manager 存在，取 `OutputDeviceMixerManager` provider。 `OutputTapper` 跟随 AEC 输出设备。 `OutputDeviceMixerImpl::BroadcastToListeners` 把设备混音 PCM、输出率和 delay 交给 listener，`AudioProcessorHandler::OnPlayoutData` 转入 `AudioProcessor`。 | SOURCE_SUPPORTED 浏览器同输出设备的混音参考不同于仅接远端 RTC 音轨。UNKNOWN M3 已起流并未指明参考 listener 或其实际 PCM。 [StreamFactory](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/stream_factory.cc) · [OutputTapper](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/output_tapper.cc) · [OutputDeviceMixerImpl](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/output_device_mixer_impl.cc) |
| 系统 loopback-based AEC | 相同 factory 在 `use_loopback_aec_reference` 为 true 时优先用 `LoopbackReferenceManager`。该 manager 依赖系统 loopback AEC 特性，macOS 录制设备分支可进入 Core Audio tap 或 ScreenCaptureKit，具体入口由设备和特性决定。APM helper 可设 16 kHz 坐标的固定采集延迟与 delay filter 数，使较晚到达的 loopback 先于采集参加 AEC。 | SOURCE_SUPPORTED 独立于 VPIO 和 Chrome 混音参考。UNKNOWN 未见系统 loopback 参考 provider、权限结果、固定补偿值或起流。主输入标为 TinyUSB 不能推断辅助参考的来源。 [StreamFactory](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/stream_factory.cc) · [macOS 设备分流](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/audio/mac/audio_manager_mac.cc) · [loopback APM 补偿](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/webrtc/helpers.cc) |
| 神经残余估计 | Media feature 依赖 Chrome-wide AEC。Audio Service 的 `GetAndLogResidualEchoEstimationModel` 取模型 handle，helper 依据 handle 和配置创建同步或异步估计器，模型为空或初始化失败会缺该实例。该版 WebRTC `ResidualEchoEstimator::Estimate` 的神经执行状态还取决于线性估计可用性，并有原生残余估计分支。 | SOURCE_SUPPORTED 存在模型装载和逐块选择。UNKNOWN 本机 feature/模型交付、初始化、配置和逐块激活。该路径与单独的 voice isolation 功能不同。 [模型条件](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/audio_processor_handler.cc) · [WebRTC 残余估计](https://webrtc.googlesource.com/src/+/fb1c41a93d92d4188f068f437d80ef2c4b50c3a9/modules/audio_processing/aec3/residual_echo_estimator.cc) |
| Renderer APM、其它 OS 效果 | Blink 存在 renderer APM 和 Audio Service 路径。处理布局可按各平台能力和约束分别设 NS、AGC、voice isolation；macOS 有独立 ambient noise reduction 的能力处理。 | SOURCE_SUPPORTED 可存在，UNKNOWN 本次选了哪条以及实际软件 NS/AGC 或系统 Mic Mode。M2 的 NO_EFFECTS 只确认该 controller 所报效果位。 [处理布局](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/third_party/blink/renderer/modules/mediastream/media_stream_audio_processing_layout.h) |

### 时序、缓冲与双讲

- **SOURCE_SUPPORTED · 时钟和参考。** macOS `AUAudioInputStream::GetCaptureTime` 用 Core Audio host time 换算到 Mach `TimeTicks`，在无有效 host time 时回退到 now，并减去硬件延迟；输入 FIFO 对缓冲帧数修正时标。 `AUHALStream::GetPlayoutTime` 从输出侧 host time 估计播放时间。参考的 `OnPlayoutData` 带独立 delay。 `AudioProcessor::AnalyzePlayoutData` 加上 FIFO 的帧延迟后执行 `AnalyzeReverseStream`，采集端计算 capture delay 并与 playout delay 一起交给 APM，再 `ProcessStream`。这提供共同单调时基及估计的延迟，实际麦克风和扬声器是否共硬件时钟、残差漂移、buffer underrun 或时标准确度为 UNKNOWN。 [采集时标](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/audio/apple/audio_low_latency_input.cc) · [播放时标](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/audio/apple/audio_auhal.cc) · [AudioProcessor](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/webrtc/audio_processor.cc)
- **SOURCE_SUPPORTED · 启动和格式。** `InputController::Record` 先使能 reference tap，再启动处理和硬件输入。输入回调有 first-data 及启动成功度量，关闭时停止设备回调、参考和处理。Audio Service 分支请求处理后输出格式，`ComputeInputFormat`、缓冲和 APM 配置是另一个层次。参考按当前采样率形成 10 ms 单元，采样率变化重置参考 FIFO。M2/M3 是 48 kHz controller/stream 快照，内核处理率、每阶段实际转换、参考领先量、冷启动学习历史及 tap 是否成功为 UNKNOWN。 [InputController 生命周期](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/input_controller.cc) · [参考 FIFO](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/webrtc/audio_processor.cc)
- **SOURCE_SUPPORTED · 双讲和残余回声。** 固定版 WebRTC `DominantNearendDetector::Update` 以近端、回声、噪声谱比例及触发／保持计数选择近端主导；`ResidualEchoEstimator::Estimate` 依赖线性可用性，可用线性回声和 ERLE 加混响项，否则使用 render 驱动的非线性估计，还有可选 ML 分支。此机制是 AEC 音频增益决策的一部分，逐块阈值、field trial、使用的估计与实际双讲质量均为 UNKNOWN。 [近端判定](https://webrtc.googlesource.com/src/+/fb1c41a93d92d4188f068f437d80ef2c4b50c3a9/modules/audio_processing/aec3/dominant_nearend_detector.cc) · [残余估计](https://webrtc.googlesource.com/src/+/fb1c41a93d92d4188f068f437d80ef2c4b50c3a9/modules/audio_processing/aec3/residual_echo_estimator.cc)
- **SOURCE_SUPPORTED · 可观测性。** `AudioProcessorHandler::GetStats` 能转发 ERL／ERLE，`InputController` 能按 Chrome-wide、loopback、无服务 AEC 报告采集时延，并记录实际建立的参考与首回调相关事件。这些是后续逐流核对所需证据，W5 无同源读数。 [处理统计](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/audio_processor_handler.cc) · [输入统计](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/input_controller.cc)

## 3. Aftelle 对照

Aftelle 列以固定提交的 LiveKit 候选、Apple VP 参考及独立实验为准，生产采用仍为 BLOCKED。 `CONFIRMED` 在 Aftelle 列仅指相应候选运行得到的见证。 [验收计划](README.md) · [固定 SDK 离线报告](Stage_7_5_11_LiveKit_AEC3_offline_probe_review_2026-11-28.md) · [实机入口](../../../tools/livekit_aec3_probe/DeviceProbe.mm)

| 维度 | Chrome GPT Live | Aftelle | 差异及证据 |
| --- | --- | --- | --- |
| 音频宿主架构 | CONFIRMED 独立 Audio Service 全局开启。SOURCE_SUPPORTED Apple 音频驱动、浏览器服务和 renderer 分工。 | CONFIRMED LiveKit 候选同一 Factory 持有 AudioEngine ADM 与 APM，独立 DEBUG 探针。Apple VP 为另一条既有对照。 | Chrome 多进程可见。相同音频效果可在不同进程处理，不能从此推断算法不同。 |
| WebRTC 版本 | CONFIRMED 源码依赖 `fb1c41a93d92d4188f068f437d80ef2c4b50c3a9`。 | CONFIRMED LiveKitWebRTC `150.7871.08`、WebRTC `7c1a802ab4e0d74f28ee997678346b3e753ef42a`。 | 两个公开修订不同。相关行为需按同一输入实际复测。 |
| AEC 实现 | SOURCE_SUPPORTED 软件 AEC3 路由。当前逐流选路 UNKNOWN。 | CONFIRMED 候选设备策略禁止平台 VP，原生软件 AEC3 读回；另保留 Apple VP 对照。 | 同为 AEC3、音频宿主管线有差异仍是合理假设。现有证据不能判断成功通话采用不同 AEC 实现。 |
| APM 配置 | SOURCE_SUPPORTED Blink 应用已解析属性、平台 effects 与系统策略。实际 AEC、NS、AGC、voice isolation UNKNOWN。 | CONFIRMED 隔离臂软件 AEC 开，独立 NS/GC1/GC2/额外 HPF 关；AEC 关联 HPF 和 PostFilter 单独按旧报告取证。 | 参数取值不可直接等同，48 kHz 面板与 APM 内部处理率属于不同层次。 |
| 播放参考来源 | SOURCE_SUPPORTED 播放设备 mixer 或系统 loopback 可进入同一 Audio Service 的 APM，renderer 有 WebRTC device reference。实际 provider UNKNOWN。 | CONFIRMED render-pre 成熟 SDK 反向链与实际后级播放观测，合成匹配／静音反向对照见证可达 APM。 | Chrome 按设备关联参考的独立接口是可复用设计。Aftelle 已拥有可核对的参考与播放测点，Chrome 使用哪个参考及其相对收益仍 UNKNOWN。 |
| 时钟同步 | SOURCE_SUPPORTED host time、设备延迟、FIFO 延迟和 APM 延迟估计。 | CONFIRMED ADM、mixer、采集与 AEC3 trace 有数字时标，旧实验验证了单次受控播放延迟注入。 | 数字对齐和独立 ADC/DAC 的真实漂移仍待测，两端不能凭时间戳接口互认物理对时。 [Aftelle 播放观测验收](Stage_7_5_11_LiveKit_AEC3_playout_observation_offline_review_2026-11-29.md) · [延迟标定](Stage_7_5_11_LiveKit_AEC3_240sample_output_delay_calibration_2026-12-05.md) |
| 缓冲与重采样 | CONFIRMED 面板采集 48 kHz 单声道、播放 48 kHz 双声道，均 480 帧。SOURCE_SUPPORTED 有输入分帧、参考 FIFO 和格式转换。 | CONFIRMED 手工模式 render-pre 稳态 32 kHz／320 帧，采集 ADM 48 kHz 单声道；设备臂按协商格式检查。 | 均可见 10 ms 边界，内部图和转换链不同，不能从帧数推断端到端延迟。 |
| 冷启动 | SOURCE_SUPPORTED 先参考 tap 后输入，记录首回调与参考错误。实际 GPT Live APM 复用、首块和学习状态 UNKNOWN。 | CONFIRMED 离线对齐、独立预训练及强制首窗选 E 分段研究。首窗预加载改善线性预测，但没有通过最终字头和回声门槛。 | 可借鉴首帧前关联输出设备以及参考 ready／采集 alive 两项独立见证，实际收益需同条件证据。 |
| 双讲保护 | SOURCE_SUPPORTED 原生 AEC3 近端主导、抑制决策与可选 voice isolation。现场激活和保真 UNKNOWN。 | CONFIRMED 已测离线近端在现有原生增益下可被严重压低。隔离强制前 80 ms 用 E 后，抑制增益不变，前字头全频仍损失约 33.85 dB。 | E 可用性和抑制决策是两项结果。Chrome 没有配对轨和输出见证，不能说明它已解决同一失败条件。 |
| 残余回声处理 | SOURCE_SUPPORTED 非神经估计与可注入神经估计。此次神经分支 UNKNOWN。 | CONFIRMED 固定版候选用原生残余估计，当前台架未加载神经模型。一份冻结双讲中，强制 E 仍有两个全频回声增量超限块。 | 神经估计与参考拓扑是不同变量。无证据表明 Chrome 使用了 Aftelle 缺失的模型，也无证据把本轮差距归因于该模型。 |
| 插话职责边界 | UNKNOWN 按时停止、静音、排队、网络事件或 OpenAI 私有服务的触发及生成取消。 | CONFIRMED 实验台架只测本地音频；Aftelle app 有独立采集／输出桥及 stop/cancel 逻辑。正式取消及旧音清理仍按 Test3 验收。 | AEC 近端判定与语义插话、播放停止、服务取消是不同边界。本次不推测私有服务算法。 [输出桥](../../../apps/macos/Aftelle/MacSpeechRealtimeBrainOutputBridge.swift) |

### 对当前瓶颈的价值

1. **CONFIRMED** 这组材料无法完成 Chrome 成功通话的端到端绑定。Chrome-wide 全局启用、没有强制系统 AEC、以及低延迟流已建立是目前最强的运行证据。编解码 offer、controller effects 和浏览器特性各自回答不同问题。
2. **SOURCE_SUPPORTED** 有价值的 Chrome 工程接口是输出设备绑定的参考、参考先起、PCM 与 delay 一起交付、逐流记录所选 provider 和首回调。接口思想可在 macOS 宿主复用，并用现有 ADM、mixer、反向 APM 检查点验证。切换后潜在收益属 HYPOTHESIS。
3. **CONFIRMED** Aftelle 既有对照看到线性预测改善、原生选路未及时用 E、只换 E 而保留抑制增益仍压字头。配对报告局部数字交接结论依赖具体试次；早期资料的 mixer tap 证据有不足。当前缺的是可与 Chrome 同口径对照的实际参考和早期抑制状态，无法确认版本、参考拓扑、设备能力或服务端责任的因果优先级。 [旧配对与取证缺口](Stage_7_5_11_LiveKit_AEC3_reference_playout_consistency_review_2026-11-29.md) · [校准生命周期](Stage_7_5_11_LiveKit_AEC3_calibration_lifecycle_review_2026-12-04.md)

## 4. 唯一优先的下一项验证

等待主控授权后，只做一次**成功且已双向收发的 Chrome GPT Live 通话同次取证**。在同一个采集建立、开始播出、发生短双讲和关闭的时间线上收齐三个关联见证：

- 同一麦克风轨的 resolved settings（EC／NS／AGC、采样率和声道）。
- 同一活动 PeerConnection 的 connected/selected pair、已选 codec、双向音频 RTP 递增。
- 同一已启动 Audio Service 输入流的 per-stream processing config、APM 位置／provider、`Open using AUHAL/VPAU`、reference-start 与首个 PCM 的相对顺序。优先取设备与处理日志，模型字段只需加载／启用布尔值。由原生可用面板和按版本可取得的 trace 核对，敏感内容仅本机留存。

这项验证的完成条件是关联到同一条活跃流并直接判定 AEC 路由和参考来源。查不到的行继续标 UNKNOWN，保留停在证据缺口的结论。完成后才有足够依据选择与 Aftelle 的哪一个客户端环节做受控对照。

```ini
CHROME_CAPTURE_AND_PLAYOUT_CONTROLLERS = CONFIRMED
CHROME_WIDE_AEC_GLOBAL_FEATURE = CONFIRMED_ENABLED
CHROME_GPT_LIVE_ACTIVE_AEC_ROUTE = UNKNOWN
CHROME_GPT_LIVE_CONNECTED_DUPLEX_TRANSPORT_IN_EXPORT = UNWITNESSED
LIVEKIT_AFTELLE_ADOPTION = BLOCKED
Formal_Test3 = BLOCKED
Test3.execution_authorized = false
DEVICE_RUNS_THIS_TASK = 0
```

Stage 7 禁止项检查 **PASS**。修改仅限本研究文档，无红线触碰。Runtime API、DR schema、平台目标与阶段范围均保持现状。
