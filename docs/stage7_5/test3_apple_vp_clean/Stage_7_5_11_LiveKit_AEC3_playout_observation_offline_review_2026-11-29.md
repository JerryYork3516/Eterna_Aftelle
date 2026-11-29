# Stage 7.5.11 · 播放三点观测离线验收

2026-11-29 · 审核基线 `bee0d4d5c1b0c24e821edc14756a18b54515d796`

固定版 LiveKitWebRTC `150.7871.08`、WebRTC `7c1a802ab4e0d74f28ee997678346b3e753ef42a` 的三个播放测点已具备同次记录能力。15 秒离线工程验收为 `PASS_LIMITED`。历史 E3513EB3 仍为 `EVIDENCE_INSUFFICIENT`。

## 实际测点与时钟

| 测点 | 写入的内容 | 时序关系 |
| --- | --- | --- |
| WebRTC `NeedMorePlayData` | reverse APM 与 WebRTC 重采样完成后，实际返回的交错 Int16 PCM | 记录返回处的 mach tick，关联触发这次补数的 Source 回调序号。APM 从持有原 render 锁的测点提供实际 `(aec_epoch, aec_sample_begin)`，对应旧 trace 的一个 160 样本参考区间。 |
| `FineAudioBuffer → AVAudioSourceNode` | SDK 按 Source 本次要求填入的实际 Int16 缓冲，包括从先前补数留存的样本 | 保留 Source 回调进入时的 mach tick 和实际 `AudioTimeStamp` 有效的 host time、sample time。一次 Source 可以关联零至多次 Transport 补数。 |
| 同图下游 main mixer tap | 保存 tap 回调交付的逐块 PCM，保留格式、通道与原平面顺序 | 保留回调到达 mach tick 与 AVAudioTime 提供的有效 host time、sample time。 |

三点分别使用每声道累计半开样本区间，独立从零计数。一个导出 UUID 对应一个已授权的单图运行，图 epoch 为 1。现有 DEBUG observer 拒绝同次图重启。APM 初始化有独立的 AEC epoch，关联值只在 Transport 中记录。mach timebase 允许换算成旧 AEC trace 使用的纳秒。Source 与 mixer 的 sample time 在各自格式和图时间域解释。

`playout-observation.bin` 的 little-endian 文件头为 80 字节，包含 AFPL 魔数、ABI 1、96 字节记录宽度、mach timebase 分子分母、36 字节 UUID 以及三个测点的记录数和 PCM 长度。其后按 Transport、Source、mixer 排列固定记录数组及对应 PCM。平面格式按每块的通道次序拼接。Swift 用同次 UUID 和文件边界核对归档，并将摘要写入原 evidence JSON。 [ABI 定义](../../../tools/livekit_aec3_probe/observation/PlayoutTrace.h) · [固定版测点补丁](../../../tools/livekit_aec3_probe/observation/webrtc-7c1a802-playout.patch)

## 记录与排空

每个测点的上限为 16,384 条记录及 6 MiB PCM，开始前在辅助进程中分配。Source 与其同步发起的 Transport 写入使用同一已进入的回调，mixer 独立入场。新增热路径只有格式／边界校验、无锁原子操作及有界复制。代码把供数和 APM 原流程保留在原位置，溢出和无效块只影响证据完整性。停止先拒绝新写入，现有回调退出后才允许读出及写文件。缺测点、错误、溢出、缺少必要 AEC 关联或图时标均会阻止完整证据导出。

只有固定版带观测能力的 DEBUG 实验包启用本侧录。沿用一次性许可和用户现有保存操作，授权文案覆盖三个 PCM 测点。完整侧录与两份 WAV、旧 AEC trace、JSON 一起以原有私有目录和原子发布规则保存。

## 离线验收

用固定 GN 缓存重链候选 framework，测试版额外暴露一个只用于合成夹具的入口。夹具用真实 Factory 的 AudioTransport、SDK AudioDeviceBuffer 和 FineAudioBuffer，再进入 AVAudioEngine 的离线 Source 与实际 mixer tap。测试与真实 Source 复用同一填充及观测函数。两臂各渲染 15 秒，使用同一组合成采放 PCM、同一供数节拍、同一 AEC3 设置。SDK ADM 处于停止状态，两组进程均显式禁网。 [Apple manual rendering 文档](https://developer.apple.com/documentation/avfaudio/performing-offline-audio-processing)

| 核对项 | 实测 |
| --- | --- |
| 开关前后 | 48 kHz 混音输出和 capture-post 各 720,000 个样本逐位一致。排除调用主机时标后，原有 AEC3 trace 的 PCM 与状态摘要一致。 |
| Transport → Source | 两点各覆盖 720,000 帧。1,500 次 10 ms 补数与 2,508 次变长交付按累计区间拼接，Int16 内容逐字节一致。1,500 个补数均映射到真实 AEC3 参考，epoch 4 为 2 帧，epoch 5 为 1,498 帧。 |
| Source → mixer | 150 个 tap 块，共 720,000 帧。人工图实际输出双声道 Float32 平面，每个平面与 Source 的 Int16 除以 32,768 后逐样本匹配，且对上离线 Engine 的单声道输出。Source 和 mixer 的 sample time 各自覆盖完整连续区间。 |
| 失败和排空 | 实际并发负控先持有 Source 写入，再从控制线程停止。提前停止与重挂接均被拒绝，新 mixer 写入被拒绝，已进入的 Source 写完后停止成功。容量溢出、错误布局、截断 PCM、重复区间被检出。导出拒绝覆盖同名文件。 |
| 本机归档 | Swift 模拟授权、提示、取消及留存回归通过。实际离线侧录通过 UUID 与边界验证，错误 UUID、截断及空测点被拒绝。原子归档的 0600 权限、同次身份、重复保存回滚通过。 |

首次较短的完整性试跑只收到 120,000 个 tap 帧，而 offline render 返回了 122,880 帧，完整覆盖断言报失败。后续使用与当前 15 秒试验等长的夹具复验，三路均完整。真实设备侧仍需按实际回调时标核对覆盖范围，不能以归档中存在 tap 数据替代覆盖检查。

完整签名 DEBUG App 构建与签名验证通过。签名助手携带继承沙盒权限，脱离父 App 直接自检退出 134。同一候选 SDK 的独立未签名助手自检通过。候选 SDK 带三个新观测符号，合成夹具入口只存在于测试 SDK。Release 构建通过，检查实际 App 产物和链接，均无 LiveKit framework、实验标记或观测入口。

已有 AEC 记录器测试、6 项 trace 验证器测试、既有固定版接收与注入离线对照、Release Route Guard 均通过。旧 Native Voice Guard 仍在第 48 行的冻结路径断言失败，路径差异集合与审核基线一致。

候选 framework SHA-256 为 `cd85556b39405227f06fe91adba5ae3a09be805e22a97e3f505186dac6c56409`，离线测试 framework SHA-256 为 `47aef848f176761ea14fa3fe21ad8b3731104009d010d427a48920788013483a`。固定 SDK、辅助进程及合成输出留在本机。

## 复现与边界

从仓库根目录运行。SDK 缓存是已有的固定 observed 构建根目录，输出使用新建私有目录。 [固定构建脚本](../../../tools/livekit_aec3_probe/observation/build_fixed_sdk.sh)

```bash
runs=$(mktemp -d)
bash tools/livekit_aec3_probe/observation/playout/run_offline.sh "$sdk_cache" "$runs"
AFTELLE_OBSERVED_SDK="$runs/candidate" bash tools/livekit_aec3_probe/build_lab.sh
```

离线证据限定在上述合成图。实机采样率转换、真实图调度、播放时钟、物理 DAC／ADC 对齐和历史异常均留待相应证据。历史样本缺失继续判为证据不足。后续同次试次只有覆盖完整才做数字归因，数字一致可以关闭该段疑点，出现可重复定位的首处分歧才进入针对性修复。

```ini
LIVEKIT_AEC3_PLAYOUT_OBSERVATION_OFFLINE = PASS_LIMITED
E3513EB3_REFERENCE_PLAYOUT_CONSISTENCY = EVIDENCE_INSUFFICIENT
LIVEKIT_AEC3_HARDWARE = NOT_RUN
LIVEKIT_AEC3_ACOUSTIC = NOT_RUN
LIVEKIT_AFTELLE_ADOPTION = BLOCKED
AEC_ROOT_CAUSE = UNKNOWN
CLOCK_ROOT_CAUSE = UNKNOWN
SQ_M1 = OPEN
Formal_Test3 = BLOCKED
Test3.execution_authorized = false
DEVICE_RUNS_THIS_TASK = 0
ROOM_CONNECTIONS_THIS_TASK = 0
STAGE7_FORBIDDEN_CHECKLIST = PASS
```

变更限于固定版观测探针、离线夹具、实验授权文案和 DEBUG 私有导出。Provider、Runtime API、DR、生产音频处理、平台 target 和 Stage 8 均未涉及。
