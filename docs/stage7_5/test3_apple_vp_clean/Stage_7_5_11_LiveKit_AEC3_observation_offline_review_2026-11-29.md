# Stage 7.5.11 LiveKit AEC3 同版本观测与离线验收

2026-11-29。审核基线 `86c241ec7b662782802baf7da7dcb1aa9c41c779`。本轮只执行无设备工作。历史配对采集属于前一轮独立授权。 [主控审核材料](Stage_7_5_11_LiveKit_AEC3_paired_capture_and_attribution_review_2026-11-29.md)

## 历史配对采集交付

配对采集实现在 `c3e96db`。`DeviceProbe.mm` 的 `DeviceObserver::willStartEngine` 给同一 ADM 输入 mixer 加被动 tap，`ObserveBeforeCapture` 复制该节点输出。`DeviceHook::audioProcessingProcess` 从同一 APM 的 `capture-post` 调用 `SaveCapture`。两侧都经过同一次运行的 `CallbackGate`。`RunScore` 等待两个有界缓冲达到目标帧数，再经 `StopDevice`、停止见证和排空后写文件。`NativeVoiceLiveKitLab` 的 `summarize` 和 `finishTrial` 核对助手运行 ID、阶段、退出状态和两个 WAV 的格式及哈希。`NativeVoiceSameFrameFiles.publish` 将它们与脱敏摘要以同一私有目录发布。 [探针采集代码](../../../tools/livekit_aec3_probe/DeviceProbe.mm) · [DEBUG 入口与绑定](../../../apps/macos/Aftelle/NativeVoiceLiveKitLab.swift) · [本机归档](../../../apps/macos/NativeVoiceTransport/NativeVoiceSameFrameEvidence.swift)

历史两份 WAV 各为 48 kHz、单声道 PCM16、720,000 样本。前端按输入 mixer 的 sample time 核对连续性，首缓冲按试次 host time 去掉 890 样本。后端从首个获准的 `capture-post` 回调取样，校验 10 ms 块长和总样本数。两路都在同次停止和已进入的探针回调排空前完成。独立的 capture-post 逐样本时标、两份文件的末样本 host time、精确历史源码树摘要及 field trials 均为 `UNKNOWN`。历史 HPF 状态来自公开的额外 HPF 配置开关。AEC3 强制关联的内部 HPF 是否实例化仍为 `UNKNOWN`。这次提交的源码是保留的实现快照。历史运行对应的实际 App Debug dylib、助手、签名 framework 和两份 WAV 的 SHA-256 均已从原诊断与保留文件交叉核对。公开清单保存这些摘要、配置读回和测点语义。 [历史脱敏清单](../../../tools/livekit_aec3_probe/paired_capture_evidence.json)

### 可复算方法

```sh
python3 tools/livekit_aec3_probe/analyze_paired_capture.py \
  "$CAPTURE_BEFORE" "$CAPTURE_AFTER" "$RESIDENT_WAV" "$LOCAL_DIAGNOSTICS" \
  --app-debug-binary "$HISTORICAL_APP_DYLIB" --helper "$HISTORICAL_HELPER" \
  --framework "$HISTORICAL_FRAMEWORK_BINARY"
PYTHONDONTWRITEBYTECODE=1 python3 -W error -m unittest discover \
  -s tools/livekit_aec3_probe -p test_paired_capture.py
```

两份录音用 Butterworth 设计阶数 4 的 SOS 双向零相位带通。对齐频带为 1.5–7.5 kHz，独讲窗为 1.10–2.80 秒，恢复窗为 8.15–10.75 秒。对搜索片段分别去均值并以能量归一化，搜索 ±50 ms。错位负控取峰附近 ±5 ms 之外的最大绝对相关，另计算时间反转负控。

| 窗口 | 文件偏移 | 归一化相关 | 错位负控 | 反转负控 |
|---|---:|---:|---:|---:|
| 独讲 | 840 样本／17.500 ms | 0.9897 | 0.2186 | 0.0260 |
| 恢复 | 840 样本／17.500 ms | 0.9913 | 0.3143 | 0.0305 |

这个偏移在两个独讲窗口内稳定，只描述 WAV 文件之间的坐标关系。1.2–3.0 kHz 的居民参考投影从 −29.17 降到 −40.51 dBFS，约 5.929–6.629 秒的处理后残留对应原素材局部，投影只下降 3.56 dB。投影测的是可匹配到原素材的分量。约 7.05–7.20 秒的前端音节在对齐后，110–150 Hz 从 −24.62 降到 −66.95 dBFS。约 42.34 dB 只描述该 150 ms 窄带。独讲及恢复的 150–5,000 Hz 电平前后均相差约 0.24 dB。 [分析代码](../../../tools/livekit_aec3_probe/analyze_paired_capture.py)

## 固定版本与构建配置

使用 `LiveKitWebRTC 150.7871.08`，WebRTC `7c1a802ab4e0d74f28ee997678346b3e753ef42a`，官方 builder `0d1a5f8344c05bf0cf92efd313edcf3f4caf398c`。发布 ZIP SHA-256 为 `008dbf8187843ab708afa44b65b8041d8ce8da99e530608cd85aa6ea3551529a`，macOS framework 二进制为 `ec5bfaeb84447ae7556cd0614da9d94a3f109705b99d024db5a1464390d18085`。官方页面将本版绑定到此 builder，builder 的 `VERSION` 再绑定到 WebRTC 修订。 [发布记录](https://github.com/livekit/webrtc-xcframework/releases/tag/150.7871.08) · [构建版本文件](https://github.com/webrtc-sdk/webrtc-build/blob/0d1a5f8344c05bf0cf92efd313edcf3f4caf398c/VERSION)

复现脚本为两种自编译库使用官方 `apple_prefixed` 的 macOS arm64 slice、`apple_prefix.patch` 和相同的 release DSP 编译参数。带观测补丁的库仅供独立 DEBUG 诊断加载。关键 GN 参数包括 `is_debug=false`、`target_os="mac"`、`target_cpu="arm64"`、`mac_deployment_target="10.15"`、`rtc_enable_symbol_export=true`、`rtc_enable_protobuf=false`、`rtc_use_h264=false`、`is_component_build=false`、`treat_warnings_as_errors=true`。发行工作流使用 Xcode 26.0，本机为 Xcode 27.0 `27A266a`。跨构建对照单独限定误差。同一合成驱动均使用 SDK 默认 field trials，不发起覆盖。历史实机的 field trials 仍为 `UNKNOWN`。 [官方构建参数](https://github.com/webrtc-sdk/webrtc-build/blob/0d1a5f8344c05bf0cf92efd313edcf3f4caf398c/scripts/build.py#L665-L716)

```sh
# SDK_OUT 指向已创建、容量充足的独立空目录。
tools/livekit_aec3_probe/observation/build_fixed_sdk.sh sync "$SDK_OUT"
tools/livekit_aec3_probe/observation/build_fixed_sdk.sh baseline "$SDK_OUT"
tools/livekit_aec3_probe/observation/build_fixed_sdk.sh observed "$SDK_OUT"
```

脚本核对官方脚本和前缀补丁 SHA-256，固定 WebRTC 及本轮实际同步使用的 `depot_tools` 修订。构建成功后将原生 framework、GN 参数、依赖与补丁摘要、Xcode 版本写入调用者的构建目录。原 DEBUG 实验窗口保持同一入口。显式使用 `AFTELLE_OBSERVED_SDK="$SDK_OUT/observed" tools/livekit_aec3_probe/build_lab.sh` 时，构建脚本只接纳声明固定修订、摘要匹配且具备 C ABI 的观测包。签名 DEBUG App 的既有授权框会明示内部 PCM，观测证据通过帧数上限和摘要核对，点击保存后与两份 WAV 同目录原子归档。 [构建复现脚本](../../../tools/livekit_aec3_probe/observation/build_fixed_sdk.sh)

## 原生测点与判据

观测按同一 APM 构建前的一次性控制选择启用，两个线性导出开关仅影响诊断输出。回调写入调用方预分配的 capture 与 render 记录区，按原有 APM 线程边界串行追加。控制面只在停止及排空后读出。实现保留实际 AEC3 入口、候选线性 `E`、`E/Y` 选择和真实抑制器频域输入、抑制输出、APM 各处理边界、实际 render PCM、块号以及可取得的对齐事件。没有使用定时器读取 `GetLinearAecOutput()`。 [固定源码补丁](../../../tools/livekit_aec3_probe/observation/webrtc-7c1a802.patch) · [观测 ABI](../../../tools/livekit_aec3_probe/observation/Trace.h)

1. 若真人在 AEC3 入口完整而实际线性候选变弱，线性阶段已产生变化。只有对应 `E` 被选中，才可把这个变化沿当前信号链与最终输出关联。
2. 若实际抑制输入仍有真人，而抑制后在对应区间变弱，变化落在抑制边界。APM 后端存在的独立处理以真实标志为准。不能把候选 `E` 当作每块实际处理输入。
3. 参考时序问题需在相同输入、配置和初始化条件下，以实际送入参考的 PCM、内部块与重置／迟滞事件佐证。错位改变结果可以确立该离线用例的敏感性。现场设备时钟、物理声路或历史音节的因果仍须另行验证。

内部记录统一以 16 kHz 等价累计样本区间表达 4 ms 块和 10 ms 帧，保留各 PCM 的实际采样率。处理器内部还有分帧和重叠相加延迟。观察者对齐源区间与输出区间后才能比较同一个采样段。已有配对 WAV 没有同次内部输出，无法补录。

## 无设备对照与受影响回归

合成夹具使用固定种子 `0xe9934e21`、每臂独立初始化、150 ms 静音预热及同一 SDK manual ADM 的 render 后接 capture 顺序。由近端独讲、远端独讲、双讲和恢复组成。故意错位臂保持采集反事实输入相同，只把注入参考推迟 300 ms。对照使用整个 302,400 样本的 48 kHz Float32 capture-post，同构建要求字节逐位一致。跨构建预先固定最大绝对差为 1.0 FloatS16，即一个 PCM16 最小量化步长。 [完整命令和对照准则](../../../tools/livekit_aec3_probe/observation/OFFLINE.md)

原发布包做了两次独立 manual 运行。匹配和错位两臂分别逐位一致，最大样本差均为 0。相同采集下，远端独讲输出 RMS 从 0.603 变为 374.162 FloatS16，双讲窗口从 205.237 变为 0.592 FloatS16。近端独讲和恢复的 RMS 保持一致。双讲数据是混合输出。这里证明这组固定合成条件对参考时序敏感。

自编译无观测基线完成完整 macOS arm64 framework 链接。与原发布包对照，两个参考条件均逐位一致，最大误差为 0。基线实际加载的 framework SHA-256 为 `d60657704633c7a8e5fd447aabdd2e05c7851a927379a0fb1dc65a54810d1646`，基线驱动助手为 `c4e4df20fd3eca4f5a75803af1ec47a875efd266aaf8bf7f6bf457119854af6e`。实际 GN 参数文件 SHA-256 为 `dd866f7a3bf41354a64a338ecd4fc98c76d843df8df352f35523d96684f042bb`。固定 DEPS SHA-256 为 `dcf605b64a79a0ea7808b13bd9373a57d3bb441cb00436292ab865485a5ffdd3`。

| 原发布包重复证据 | SHA-256 |
|---|---|
| 夹具标识 | `b6785422cf171b494ba34b5299247db8b054b6a812ca4023451a97b7be3d9af8` |
| 匹配参考 capture-post | `3333280a18e2d29b0b62f405ad460bbfa9fae3b066ec95de28cea1c1170d1376` |
| 错位参考 capture-post | `5e140487fcae8311d55d63f6885c6b6bcb0c5de3a5400799dd38c2b2e3146163` |

原发布包的配置拒绝、图回滚、早停、图释放和收尾计数稳定通过，取消及失败未产生完整试次。独立观测记录器测试通过，覆盖容量、溢出、同实例绑定、关门排空和区间计算。六项合成轨迹验证器测试通过，包含 `E/Y` PCM 错选、帧拼接、坏区间和对照门槛。固定源码补丁通过 `git apply --check --whitespace=error`，四个修改的 WebRTC 编译单元独立生成 ARM64 Mach-O 对象。原发布包构建的签名 DEBUG App、观测助手接线编译及合成自检、Swift 模拟、自包含本机原子导出及重复身份回滚检查通过。Release 实际产物未包含 LiveKit framework、观测符号或实验入口，Release Route Guard 通过。旧 Native Voice Guard 在审核基线和候选均触发 `tools/native_voice_transport_tests/guard.py:48` 的冻结路径白名单断言，差异集合相同。

### 实际观测 framework 对照

首次 GN 尝试停在固定 depot_tools 缺少 `python3_bin_reldir.txt`，现由构建脚本调用同一工具修订的 Python 引导。观测编译随后发现原生记录区的两处缓冲器告警，以及闭包中读取捕获锁保护字段的分析告警。修复将已验证的 C ABI 缓冲转换为有界视图，并在原持锁函数内读取字段后供闭包使用。官方 GN 告警配置与全部 DSP 参数保持原样。无观测和观测两种 framework 均完成正式链接，实际 `args.gn` 字节一致。编译使用固定 DEPS 的 Clang `23.0.0git`，LLVM `20b6ec66967ac2a8f932863c1abf251e5b17a843`。

| 对照 | 最大允许误差 FloatS16 | 匹配参考 | 错位参考 |
|---|---:|---|---|
| 发布包与自编译基线 | 1.0 | 逐位一致，最大差 0 | 逐位一致，最大差 0 |
| 自编译基线与观测开启 | 1.0 | 逐位一致，最大差 0 | 逐位一致，最大差 0 |
| 同一观测 framework 关闭与开启 | 0 | 逐位一致，最大差 0 | 逐位一致，最大差 0 |

实际 GN 参数如下。离线进程的显式 field trials 覆盖列表为 `[]`。

```gn
enable_dsyms = true
enable_libaom = true
enable_stripping = true
ios_enable_code_signing = false
is_component_build = false
is_debug = false
rtc_build_examples = false
rtc_enable_protobuf = false
rtc_enable_symbol_export = true
rtc_include_dav1d_in_internal_decoder_factory = true
rtc_include_tests = false
rtc_libvpx_build_vp9 = true
rtc_use_h264 = false
strip_absolute_paths_from_debug_symbols = true
treat_warnings_as_errors = true
use_rtti = true
target_os = "mac"
target_cpu = "arm64"
mac_deployment_target = "10.15"
```

| 观测产物 | SHA-256 |
|---|---|
| 观测 framework，manual 实测加载 | `f2c3e897c0c0182d6dd43e71d2e68bf13a0781629c6852ea23b549fdd7fa5a38` |
| 合成驱动，观测关闭和开启共用 | `b046223cf4e7c1557d44be81926223259ef721f7fa5f0eca236602ee2b124ea1` |
| 仓库源码补丁 | `29bdc8ec15c17a088303378cf53b5b8ab0e251077040443de1af7cd74bac865b` |
| 实际应用的组合补丁，含两个头文件 | `e0296aaba33b1e1e72254aa3015a06f47bb89f0395686ee9c78d3531166ca307` |
| DEBUG App 内签名 framework | `5c02df5953adeee093cf22b6a7e548205e8d7b6b3c29aca23376b7ca31364e29` |
| DEBUG App 内签名助手 | `99b7b20b979216b261c95b96d28f83525e3c2f5c65d84a2cf2bc24d58f417a41` |

两臂实际各输出 630 个 10 ms 采集帧，采集 lane 各 23,925 条、参考 lane 各 1,259 条。两路均零容量丢弃，参考队列未拒绝写入。每臂 1,575 个内部采集块包含 2 个参考未就绪块，1,573 个块进入抑制。验证器核对了累计样本区间、线性与处理后 4 ms 到 10 ms 的 PCM 拼接、实际 `E/Y` 选择对应的 PCM、抑制 FFT 支持区间、实际 render PCM 和独立 capture-post 回调字节。两臂都报告 post-filter 缺席，其前后测点 PCM 相同。每臂有 630 个采集帧及 629 个参考帧带有效调用时标。时标属于 SDK 调用，物理采放时刻仍无直接观测。图回滚、失败和提前取消均通过关闭及排空验证，未导出不完整试次。

| 参考条件 | 实际抑制输入 E／Y 块数 | 有效内部延迟块数 | 观察到的对齐值 |
|---|---:|---:|---|
| 匹配 | 1,189／384 | 1,239 | 16 个 4 ms 块 |
| 推迟 300 ms | 0／1,573 | 0 | 无有效估计 |

两臂均记录了 1 次启动重置和 2 次 render 欠载，均无溢出或漂移标志。实际 AEC3 参考首个非零帧从累计样本 17,280 移到 22,080，相差 4,800 个 16 kHz 样本。故意错位改变了参考有效性、抑制器选路和结果。本机合成运行中的延迟值不可换算为历史设备的物理时延或时钟差。

### 归因可回答的范围

同次轨迹已能区分变化落在哪个边界。在匹配参考的远端独讲窗 1.35–2.65 秒，使用落在窗内的 324 个完整低频块。以 `sample_begin` 配对入口、线性候选和实际抑制输入，再用抑制输出记录的 `detail` 配准重叠相加前的源区间。四点 RMS 依次为 **1,716.70 → 631.71 → 733.59 → 0.553 FloatS16**。该窗 276 块使用 E，其余选择 Y，所以实际抑制输入与线性候选的整体 RMS 不同。匹配参考的双讲窗全部选择 E，入口／线性候选／抑制后为 2,180.59／1,473.60／205.246 FloatS16。用相同坐标比较能观察线性阶段和实际抑制阶段各自的变化，不能把混合段 RMS 的变化单独赋给某个声源。

线性抵消、内部抑制和参考错位可以形成因果链。固定合成用例证明观测方法和参考错位的敏感性。它没有观察历史原生帧，也无法为历史真人弱化选择已经验证的内部原因。观测版 DEBUG 窗口已编译并通过严格签名检查。其 trace 从原生 APM 初始化开始，可能包含两份 WAV 门控以外的起止样本。同一运行归档已实现，后续 GUI 真机 trace 与两份 WAV 的逐样本关联仍需实机验证。

## 交付边界

本次仅提交配对采集及观测实现、必要复现与验证代码、脱敏清单和本报告。历史 WAV、原始诊断、SDK 和观测二进制留在本机。其他工作树仅检查状态。没有启动 DEBUG 或 Release App，没有启动真实设备。

```ini
LIVEKIT_AFTELLE_ADOPTION = BLOCKED
AEC_ROOT_CAUSE = UNKNOWN
CLOCK_ROOT_CAUSE = UNKNOWN
SQ_M1 = OPEN
Formal_Test3 = BLOCKED
Test3.execution_authorized = false
DEVICE_RUNS_THIS_TASK = 0
```

Stage 7 Forbidden Checklist 为 `PASS`。触碰红线为零。代码变更范围为 DEBUG 实验接线、独立探针、固定版本观测补丁和测试，文档变更为本报告及复现说明。Runtime API、DR schema、平台 target 和 Stage 8 均无改动。本轮授权的离线内容完成后交主控审核。
