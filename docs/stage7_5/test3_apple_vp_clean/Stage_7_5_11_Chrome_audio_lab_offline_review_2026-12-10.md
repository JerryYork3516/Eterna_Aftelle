# Stage 7.5.11 · Chrome 全双工台架 · 工程验收与实机准备

基线 `bfd9fdc55ef7b6bb881393c6448651f18684fa5b`。固定 Chrome 158.0.8127.108，Chromium `5ff9b21a37fbc784561076fb23670ae4694bb605`，Chrome WebRTC `fb1c41a93d92d4188f068f437d80ef2c4b50c3a9`。Aftelle 对照保留 LiveKitWebRTC `150.7871.08`。台架入口、运行方法和产物合同见[使用说明](../../../tools/chrome_audio_lab/README.md)。

## 1. 信号链和观测点

```mermaid
flowchart LR
    W["居民 WAV"] --> S["Web Audio 解码与供帧"]
    S --> P["居民 PeerConnection"]
    P -->|"连接内的 Opus / RTP"| H["主端 PeerConnection"]
    H --> O["接收音轨 · audio 元素 · 选择的扬声器"]
    M["麦克风"] --> A["Chrome 原生媒体采集与处理"]
    A --> H
    H -->|"麦克风上行 RTP"| P
    A -.-> C["capture.wav"]
    S -.-> X["resident_tx.wav"]
    H -.-> Y["resident_rx.wav"]
    O -.-> R["实际参考供给 · 待逐流核实"]
```

居民端 peer 收到麦克风音轨后只提供接收统计。居民到主端的音轨经过实际 WebRTC 编解码后，才由浏览器播放。监听分支位于无设备输出的 AudioContext。三个 WAV 使用同一图样本索引保存 float32，包含样本数量及 SHA-256，有限值在超出标称范围时仍原样保存并计数。旋钮和 A/B/C 只设置浏览器约束。Chrome 实际设置与三个布尔值不符时会回滚。页面在操作者授权后才启动采放。

### 实机取证矩阵

以下路径基于固定源版本。台架 JSON 内部字段默认 UNKNOWN。已有 GPT Live 通话读到过 ERL/ERLE，也缺实际参考源记录。此处 C 复用已观察到的 AEC/NS/AGC 设置。台架与 GPT Live 的内部拓扑仍需分别取证。[固定版本 GPT Live 审核](Stage_7_5_11_Chrome_GPT_Live_audio_evidence_review_2026-12-10.md)

| 待核查 | 同次运行见证及判据 | 固定源码 |
| --- | --- | --- |
| APM 初始化与运行位置 | 在采集开始前准备诊断。在同一输入流中取得 Blink 的 APM 位置、Audio Service 或 renderer 创建记录及实际配置。活动麦克风媒体源 ERL/ERLE 可支持软件回声控制器存在。仅有 resolved settings 或全局开关时，逐流位置和初始化仍 UNKNOWN。 | [Blink 创建与位置](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/third_party/blink/renderer/modules/mediastream/processed_local_audio_source.cc#L224) · [APM 构建](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/webrtc/helpers.cc#L147-L211) · [AEC3 创建](https://webrtc.googlesource.com/src/+/fb1c41a93d92d4188f068f437d80ef2c4b50c3a9/modules/audio_processing/audio_processing_impl.cc#1842) |
| AUHAL 或 VPIO | 对应输入流的 `Open using AUHAL/VPAU` 原生日志可直接判断。活动 Audio 面板的 effects 位和系统 AEC 策略只支持源码条件。 | [AudioManagerMac](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/audio/mac/audio_manager_mac.cc) · [设备流接管](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/audio/apple/audio_low_latency_input.cc) |
| Chrome-wide AEC 和参考 provider | 分别记录 Audio 面板的全局 feature 与逐流 `SF::GetNewReferenceSignalProvider`。需要同流的 `using OutputDeviceMixerManager` / `using LoopbackReferenceManager`、参考开始或实际回调。配置为空、provider 路由或引用不可见时保留 UNKNOWN。 | [StreamFactory](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/stream_factory.cc#L406-L435) · [InputController](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/input_controller.cc) |
| 播放／采集延迟、FIFO、参考启动 | 按同流和 Chrome 单调时基对齐参考启动、首次 `AudioProcessorHandler::OnPlayoutData`、`AudioProcessor::AnalyzePlayoutData` 与首次 `AudioProcessor::ProcessData`。只有跟踪实际提供某个 delay 字段时才填写对应值。页面 RTP jitter buffer 及图内收发偏移分别留存，不能代替 APM FIFO 或物理 ADC/DAC。 | [AudioProcessorHandler](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/services/audio/audio_processor_handler.cc) · [AudioProcessor](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/webrtc/audio_processor.cc) |
| 神经残余回声估计 | 逐项核对 feature、模型 handle、估计器初始化和活动处理状态。初始化日志中模型存在只证明 handle 已交付。无逐块证据时生效状态 UNKNOWN。 | [估计器装载](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/webrtc/helpers.cc#L163-L211) · [逐块残余估计](https://webrtc.googlesource.com/src/+/fb1c41a93d92d4188f068f437d80ef2c4b50c3a9/modules/audio_processing/aec3/residual_echo_estimator.cc) |

取同次数据时，先打开 `chrome://version`、`chrome://media-internals`、`chrome://webrtc-internals`，分别记录基线与采集中的新增流。保持台架运行时导出 WebRTC 和 Audio 面板信息，避免挂断后条目被删除。若固定环境已有原生追踪能力，先确认记录器能够贯穿用户点击开始、采放和停止，再采短时音频事件，检查停用后仍能取回。默认发行版的公开页面没有保证保留 per-stream 原生日志，`OnLogMessage` 转去原生日志。Chrome 全局功能开关按原值保留。原始调试导出只在本机，与本次 JSON 的起止时刻、配置和 WAV 摘要绑定。[媒体日志生命周期](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/content/browser/media/media_internals.cc#L259-L292)

## 2. 离线验收

运行 `node tools/chrome_audio_lab/offline-test.mjs`。Node 24.17.0 和 Chrome 158.0.8127.108 通过页面语法、静态资源与 Chrome 实际启动检查。CDP 版本回读校验固定 Chromium Revision。虚拟实例使用临时 profile、Chrome 内建合成麦克风、虚拟输出和静音，结束后关闭进程并删除该临时 profile。测试原有 Chrome 实例与设置未参与。固定版本的音频服务将禁用设备输出转成 `AUDIO_FAKE` 路径。[虚拟音频流](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/media/audio/audio_manager_base.cc#L591-L609) · [音频服务参数转交](https://github.com/chromium/chromium/blob/5ff9b21a37fbc784561076fb23670ae4694bb605/content/browser/service_host/utility_process_host.cc#L444-L451)

| 虚拟配置 | 原轨设置 | 两端 RTP 与 PCM | 停止出口 |
| --- | --- | --- | --- |
| A | AEC/NS/AGC 均关闭，44.1 kHz 双声道 | 主端最后一个活动快照上行 100 包、下行 91 包。三点 WAV 同为 106,112 帧。 | 主动停，收到 PCM 排空确认 |
| B | 仅 AEC 开启，48 kHz 单声道 | 主端上行 100 包、下行 91 包。三点均为 144,000 帧。 | 严格按上限自动停 |
| C | AEC/NS/AGC 均开启，48 kHz 单声道 | 主端上行 100 包、下行 91 包。三点均为 144,000 帧。 | 手动发起居民，达到样本上限停 |

同次活动 RTP 观测在双端各方向递增，主端协商 Opus。居民源固定 893 Hz 合成音，发送和接收 WAV 的目标频率能量占比均大于 0.90，异频负控小于 0.01。三点首末坐标连续、WAV 头和实际字节数一致、逐文件 SHA-256 匹配。模式 A 的原轨由 Chrome 转为共同的 48 kHz 单声道观测格式。该 arm 合成输入峰值约 1.13，float32 WAV 保留原幅并在 JSON 记录超标称范围样本。解码后观测偏移随浏览器调度变化，仅用于同次数字时序见证。

取消活动试次、取消后才返回麦克风轨、拒绝错误 WAV 和实际设置失配回滚均通过。正常结束检查所有音轨 ended、两端连接 closed、AudioContext closed，播放器解除 srcObject。应用的请求均指向环回台架，外部资源与上传入口为零。页面 CSP 限制网络资源，测试服务拒绝 POST，PeerConnection 明确使用空 ICE 服务器列表。离线验收覆盖控制链、统计和数据完整性，声学指标维持 NOT_RUN。

最初尝试 Chrome 文件型合成麦克风，采集结果全零，随后改用 Chrome 内建合成输入。该变更保留了硬件禁用和原生媒体采集路径。未将两次零波形试跑计作通过。

## 3. 实机对照预案

每次设备运行待主控审核和用户单独授权。预检用 TinyUSB 输入 60.49%、Mac mini 内置扬声器输出 59.86%、Standard Mic Mode、既有设备与嘴到麦克风位置。固定居民 WAV 的 SHA-256 为 `774e450ce1ff92402051f89ae4fcd537d74367deff9c2f92670ba0f6637d47ea`。Chrome 与 Aftelle 逐次运行，同条件同素材，记录实际激活路由与配置。未得到同条件证明时保留该试次并标记不可比较。[冻结设备与素材](Stage_7_5_11_LiveKit_AEC3_device_harness_readiness_2026-11-28.md)

先按场景建立 A 原始采集对照和 B 仅 AEC 对照。C 单列，看 AGC＋NS 加入后的变化。Aftelle 沿用冻结候选和已批准的测点。预先安排交替 AB/BA 顺序和重复次数。第一次配对仅做可用性核验，独立重复达到预先冻结要求后才比较。每次独立记试次身份，避免挑选音量或输出最低的一次。Chrome 页默认上限 15 秒。

| 场景 | 固定动作与评分窗口 |
| --- | --- |
| 纯居民 | 保持静默，按预定时刻播放固定居民。结合独立扬声器见证和麦克风观测记录回声关联分量、实时延迟和可取得的原生 ERL/ERLE。 |
| 纯真人 | 不选择素材，按同一脚本在固定位置读两次。评估带宽、基础响度、持续人声和独立近端轨的字头完整性。 |
| 400 ms 短句 | 先划定近端参考中的 400 ms 整句及首个 80 ms，随后在对应采集坐标计保持幅度、漏掉的音节及起音延迟。与无居民基线核对。 |
| 弱语音 | 保持增益与距离，按近端参考建立弱语音强度区间，冻结近端阈值后再看各组处理后的字头和持续段。 |
| 持续双讲 | 同一居民素材期间按固定脚本讲话，留出播放前真人、双讲、播放后真人、安静。分别评分人声、居民残留和恢复。 |
| 冷启动双讲 | 每次新建流，选择采集就绪后供数，不放有声预热。用近端见证和居民接收首样本定位真实重叠，用日志报告首个参考和采集时差，达不到冻结窗口的试次单独标记。 |
| 停止与取消 | 由用户在纯居民和双讲中按预定时刻停或取消。核查节点、音轨、连接释放，正常停尾部可读，取消无导出。独立物理见证才能评价停止后的实际余音。 |

**声源身份和时间对齐。** 同次保留固定近讲参考和独立扬声器旁录，开始前以单声源测量串入，至少以两个独立时标锚点估计偏移和漂移，另用未参与拟合的锚点评估误差。不同次真人录音通过同脚本与重复性比较。同一次也只有通过串音与时轴资格的近端轨才可用于定量人声结论。条件不够时将该项标为 INCONCLUSIVE。Chrome 数字 TX/RX 是设备前见证。[独立近端与扬声器见证要求](Stage_7_5_11_independent_acoustic_witness_design_2026-11-28.md)

**保留原评分。** Aftelle 冻结重放以字头 80 ms 全频和原生上频带均在匹配干声 −3 dB 以内为门槛。六项回声按同夹具原生自动对齐基线，1498 个 4 ms 块分别检查 +1 PCM16 RMS 上限。六项包括原生低频、原生上频带、32 kHz 全频以及低频派生的 300–3400、2400–7200、20–7900 Hz。Chrome 实机的 48 kHz 导出若欠缺等价基线、可靠声源分离或原生分带，原门槛维持并把不可比的项标为 UNKNOWN。ERLE 作为浏览器内部指标单列。交互另报短句是否可辨、首音节丢失、播放后恢复时间、播放开始与停止时序及取消释放。需要真实对端的对话或语义插话指标本台架未验证。[Aftelle 冻结门槛](Stage_7_5_11_LiveKit_AEC3_startup_and_calibrated_duplex_review_2026-12-04.md)

## 4. 验证边界

实机路由、Chrome 已选 APM 位置、实际回声参考、FIFO 和硬件时标、神经估计器效果、同条件真人声学比较等待授权及核验。台架静态文件及其 Node 工具位于独立的 `tools/chrome_audio_lab/`，未接入 macOS Debug 或 Release 构建。Stage 7 禁止项检查 PASS。

```ini
CHROME_AUDIO_LAB_READY = PASS_OFFLINE
CHROME_AEC_DEVICE_VALIDATION = NOT_RUN
DEVICE_RUNS_THIS_TASK = 0
LIVEKIT_AFTELLE_ADOPTION = BLOCKED
Formal_Test3 = BLOCKED
Test3.execution_authorized = false
```
