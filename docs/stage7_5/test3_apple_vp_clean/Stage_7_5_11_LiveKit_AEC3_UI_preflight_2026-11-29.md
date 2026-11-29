# Stage 7.5.11 · LiveKitWebRTC AEC3 实验窗口与只读预检

2026-11-29，基线 `a08b6a6e61e2ce06d0e83a0dfd2c41c01efa86f8`。独立 DEBUG 入口复用 Split AUHAL 单段实验的 `NativeVoiceSameFrameLabView`。待机模式仅运行只读预检，Start 保持禁用。首次 15 秒试验等待单次授权。[上轮设备入口验收](Stage_7_5_11_LiveKit_AEC3_device_harness_readiness_2026-11-28.md)

## 现场只读结果

| 核验项 | 结果 |
| --- | --- |
| 固定依赖与加载身份 | `150.7871.08`。实际校验 ZIP SHA-256 `008dbf8187843ab708afa44b65b8041d8ce8da99e530608cd85aa6ea3551529a`。原 macOS 框架映像 SHA-256 `ec5bfaeb84447ae7556cd0614da9d94a3f109705b99d024db5a1464390d18085`。DEBUG 包内对同一框架重新签名，签名映像 SHA-256 `590d45386438a208b6bd182fb9dd882e5cc5e53282951221176f62d2b6107931`。实际窗口启动的子进程通过载入映像路径校验，才输出预检各项。 |
| 系统默认路由 | TinyUSB USB 输入，单声道，名义 16 kHz。Mac mini 内置扬声器默认输出，双声道，名义 48 kHz。这些来自无流系统属性，启动后的 ADM 绑定和协商参数待设备试验确认。 |
| 音量 | 输入 60.4938%，按规则保留两位为 60.49%，通过。输出实际 37.50%，冻结目标 59.86%，阻断。音量由独立的只读 HAL getter 复核。 |
| Standard Mic Mode | 只读检查的当前与偏好读数均为 Standard。实际采放图上的状态待授权启动后核验。 |
| 麦克风权限 | 独立 DEBUG 窗口所启动的签名助手读回 `not_determined`。另一个受控命令行进程读到 `authorized`，其权限状态属于该进程的启动上下文。UI 设备路径只接受自己的助手读回 `authorized`。 |
| 固定居民 WAV | 文件实算 SHA-256 `774e450ce1ff92402051f89ae4fcd537d74367deff9c2f92670ba0f6637d47ea`。首次检查发现 C++ 常量有两处转写误差，改用规范十六进制字符串比较后，同一原幅文件通过摘要和单声道 24 kHz PCM16LE 解码检查。完成后待机窗保留原素材选择交互。 |
| 本机保存 | 已通过窗口私有目录探测与助手输出路径检查。最终保存路径位于该 DEBUG App 容器的 Caches，证据目录及 same-frame-exports 均为 0700。预检未创建目标录音。正式运行的 WAV 先暂存在 0700 私有目录，原窗口 Save 动作再决定最终保留、生成技术记录和显示访达入口。 |
| 软件配置和平台策略 | 实际加载库的独立原生 APM 读回 AEC 开，独立 NS、GC1、GC2、额外 HPF 关。设备图路径沿用已有 Factory、ADM、APM，并在获准运行时重新检查同一 Factory 的 APM 配置、Apple VP 禁用策略和实际图。预检没有创建 Factory 或设备图。 |

[固定发布 ZIP](https://github.com/livekit/webrtc-xcframework/releases/tag/150.7871.08) · [历史原幅素材台账](Stage_7_5_11_split_AUHAL_P0_C_2_onset_history_device_runbook.md) · [Apple 活跃 Mic Mode](https://developer.apple.com/documentation/avfoundation/avcapturedevice/activemicrophonemode)

## 窗口、授权和取消

Debug 使用独立 bundle ID，以原窗口渲染原布局及素材选择、录音保留、授权确认、开始、停止、保存和访达控件。LiveKit 专用状态沿用原状态行依次显示独讲、居民播放时继续讲话、播放结束后继续讲话、停讲和停止中。原 Apple VP 路由及同帧入口沿用现有选择和启动逻辑。

未来有单次授权后，显式以 `--authorize-one-device-run` 启动。还需通过当前权限、路由和素材预检，选择保留录音并在原窗口确认开始。只有该路径才给包内探针发送一次启动命令及私有管道确认行。助手重查 TCC 和固定条件，并观察父进程退出及 SIGINT。停止按钮、关闭窗口和退出 App 的取消路径等待子进程结束。仅在确认有序阶段、ADM 停止及探针回调排空、成功退出和完整 15 秒 WAV 后，开放本机保存。实际设备回调退出与生产清空合同待单独核验。

独立签名 App 保留 App Sandbox、只读音频状态所需的本地访问和素材选择权限。助手继承 App Sandbox，打包不授予网络访问。生产工程的默认编译标记未启用该入口，Release 实际产物也未携带助手和框架。[Apple 辅助程序沙盒继承](https://developer.apple.com/library/archive/documentation/Miscellaneous/Reference/EntitlementKeyReference/Chapters/EnablingAppSandbox.html)

## 离线验证

- 独立 Debug 包构建、严格整包验签通过。待机窗口由 App 自身记录可见状态，签名子进程返回预检结果。没有设备启动参数。
- Swift 模拟测试验证待机禁止启动、缺少留存确认拒绝、提示顺序、模拟 WAV、停止和退出。另用假子进程验证 SIGINT、实际退出后才结束清理，以及替换预检时串行交接。控件覆盖限于模拟事件、窗口可见日志和代码检查，未执行图形点击序列。
- 禁网原生探针自检和 manual 回归通过，覆盖确认行校验、回滚和停止。三个完整 manual 测试臂各得 302,400 帧。固定原幅 WAV 只用于单独的读哈希和解码资格检查，未播放。
- Release 构建和 Release Route Guard 通过。`otool`、`nm`、启动参数字符串及 bundle 文件核验均无 LiveKit 入口、符号、依赖及助手。旧 Native Voice Guard 有已知冻结白名单失败。现有同帧离线测试在 SDK 27 将既有 AVFAudio 弃用告警提升为错误，未宣称通过。两处旧检查策略均照常执行。

模拟交互测试可独立复跑。

```bash
scratch="$(mktemp -d /private/tmp/aftelle-livekit-sim-tests.XXXXXX)"
xcrun swiftc -parse-as-library -swift-version 6 -default-isolation MainActor \
  -warnings-as-errors -module-cache-path "$scratch/modules" -D DEBUG -D NATIVE_VOICE_LIVEKIT_AEC3 \
  apps/macos/Aftelle/NativeVoiceLiveKitLab.swift tools/livekit_aec3_probe/LiveKitLabTests.swift \
  -o "$scratch/tests"
"$scratch/tests"
```

## 待机复建

```bash
LIVEKIT_WEBRTC_ARCHIVE=/absolute/path/LiveKitWebRTC.xcframework.zip \
  tools/livekit_aec3_probe/build_lab.sh

lab='/absolute/path/from/lab_application/AftelleLiveKitAEC3Lab.app'
open -n "$lab" --args --livekit-aec3-lab "$lab/Contents/Resources/LiveKitProbe"
```

对模拟入口，在同一命令末尾加 `--simulate`。它使用模拟提示和合成录音，窗口下的开始和停止动作仍由操作者触发。待机检查结束后，等待用户明确授权。没有尝试正式启动参数。

Stage 7 Forbidden Checklist `PASS`。触碰红线为零。变更范围为 DEBUG 窗口接点、独立探针与构建测试，以及本报告。Runtime API、DR schema、生产语音链、平台 target 与 Stage 8 均无变更。

```ini
LIVEKIT_AEC3_EXPERIMENT_UI = STANDBY_OPEN_SIMULATION_PASS
LIVEKIT_AEC3_PREFLIGHT = BLOCKED_OUTPUT_LEVEL_AND_MIC_AUTHORIZATION
LIVEKIT_AEC3_HARDWARE = NOT_RUN
LIVEKIT_AEC3_ACOUSTIC = NOT_RUN
LIVEKIT_AFTELLE_ADOPTION = BLOCKED
Formal_Test3 = BLOCKED
Test3.execution_authorized = false
DEVICE_RUNS_THIS_TASK = 0
```
