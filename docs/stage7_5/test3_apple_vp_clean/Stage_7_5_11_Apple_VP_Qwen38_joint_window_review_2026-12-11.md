# Stage 7.5.11 · Apple VP + Qwen3.8 联合窗口 · 主控审核

2026-12-11。源码基线 `92d357ab754aebed52eb76d61d03c6c75467f9cb`。本地回滚点 `01be21f`。

| 项目 | 裁定 |
| --- | --- |
| Apple VP 冻结版本 | `APPLE_VP_STS_READINESS = PASS_LIMITED`，沿用已审基础体验结论 |
| 联合窗口工程准备 | `APPLE_VP_QWEN38_JOINT_WINDOW = PASS_LIMITED`，DEBUG 构建与离线验收通过 |
| 居民专属音色 | `NOT_RUN`，缺少已核验的现有 Qwen3.8 音色绑定 |
| 系统测试音色 | `SYSTEM_TEST_ONLY`，龙安灵心。真实使用待用户授权 |
| 联合设备与真实 API | `NOT_RUN`，`DEVICE_RUNS_THIS_TASK = 0`，`LIVE_API_CALLS_THIS_TASK = 0` |
| 生产接入及正式 Test3 | `BLOCKED`，`Test3.execution_authorized = false` |

## 接入与授权

复用既有 `NativeVoiceAcousticLabApp/View` 和原窗口的预检、授权、开始、停止、诊断界面。联合入口选择冻结版 `NativeVoiceDirectVPIO` 和 `NativeVoiceSplitAUHAL`。采集仍由 Apple VoiceProcessingIO 处理，播放仍由 AUHAL 提交。AppController、输入输出 Bridges、Runtime/Orchestration 和 Audio Host 保持原有职责。旧 WAV 同帧窗口及其独立入口保留。单独安装的实验 App 若没有居民书签，可在原窗口通过 `NSOpenPanel` 复用现有 DR 导入及安全书签逻辑。

联合入口由 `DEBUG` 与 `APPLE_VP_QWEN38_LAB` 等现有音频实验编译条件控制。单参数 `--apple-vp-qwen38-lab` 进入待授权模式，开始按钮不可用。用户明确授权使用系统测试音色后，才可由操作者使用额外参数 `--authorize-qwen38-system-test-voice`，随后仍要手动确认开始、满足系统麦克风权限和窗口现有录证授权。当前专属音色兼容性未知，系统音色配置显式标记，并拒绝用已有 3.5 专属绑定自动降级。本轮未复刻音色。

Qwen3.8 通过现有 Realtime Resident Brain Adapter 路由。会话初始化及同会话重连都请求 `semantic_vad_ec`、`threshold=0.2`、`silence_duration_ms=800`、`create_response=false`、`interrupt_response=false`，并要求读取完整控制字段和对应音色。3.5 默认配置保持原状。前一轮独立协议探测已在系统音色及合成语音下验证这些回读和服务端事件。 [真实协议探测审核](Stage_7_5_11_Qwen38_live_protocol_probe_2026-12-11.md) · [阿里云服务端事件](https://help.aliyun.com/zh/model-studio/server-events)

## 持续上行与统一取消

- 居民播放期间，InputBridge 仍读取处理后麦克风 PCM 并经 Runtime 上行。模型的语音活动事件独立进入 Runtime。Qwen Adapter 只发出带响应身份的插话提议。该实验 Runtime 实例以当前会话、在播响应和已验时标授权，复用原有统一中断事务。冻结原生链没有旧声源门所需的判定数据，联合实验单用模型证据。普通 Runtime 实例继续要求既有声学和模型证据相互匹配。
- 确认中断时，Audio Host 撤销旧播放令牌，等待 Source 观察到清理，随后绑定 Runtime 的新代际。旧播放缓冲、旧响应和迟到 PCM/EOS 均由原有代际检查拒绝。输入输出 Bridge 在真正换代时有短暂交接，采集图保持启动，旧代采集缓冲不进入新代。离线检查核验了恢复供数及旧数据拒绝。真实短句能否完整跨过交接属于待授权体验项。
- 未修改 AEC、设备增益算法、原生采放代码、DR schema、Provider 密钥存储或生产入口。联合模式给 Runtime 配置模型信号的授权策略，模型不直接拥有取消或物理停播权。正式回复生成权和统一认知主控不在本次验收内。

## 离线验收

| 检查 | 结果 |
| --- | --- |
| Qwen3.8 Adapter，假 WebSocket | 24 项通过。覆盖会话模式、异常回执、24 kHz 采集转换后继续上行、语音活动提议、`cancelled` 回执和换代 |
| Runtime 与 Audio Host，假 Provider 和回调 | 32 项通过。覆盖预览与音色授权参数、会话播放时持续供帧、没有模型证据时不取消、Runtime 只批准一次、Source 确认、旧 PCM/EOS 拒绝、重绑定后原图继续供数、关停。该次假设备的 Runtime 确认到 Source 回执约 3.58 ms，物理清理时间仍待实测 |
| DEBUG 及 Release 隔离 | Xcode 27.2、arm64 音频构建通过。未启动产物。Release 音频构建使用实验编译条件进行反向隔离检查，二进制无 Qwen3.8 型号、语义模式和联合启动参数。粒子着色器排除在两项音频构建外 |
| 既有原生传输 Guard | 基线与候选均在 `evidence_changes <= evidence_permitted` 失败。基线已包含旧 Split AUHAL 与实验窗口等超出该历史范围的文件，候选另外包含本次三个 Runtime 源文件。未修改 Guard 或其白名单 |

原生回调测试以项目的 macOS 26.5 部署目标运行。首次按主机默认 27.2 部署目标直接编译时，既有 Objective-C++ API 的弃用诊断使 `-Werror` 提前失败。切回项目目标后测试通过。测试使用有仓库清单 SHA-256 的本地居民夹具，未写入本仓库或修改内容。

DEBUG 可执行文件 SHA-256 `29914a875cba19edf7153f6b84aedc7011387e529402937baa59eedf189865ae`。Release 音频隔离产物 SHA-256 `ffa40cb9ca30ce543d710dbc5d22f3f6730f010ec1038f009971e31b1b26696c`。

```sh
# TEST_RESIDENT 指向本机 stage7_5_test_assets.json 锁定的夹具
MACOSX_DEPLOYMENT_TARGET=26.5 bash tools/native_voice_transport_p3_tests/check.sh qwen38 "$TEST_RESIDENT"

wire_dir=$(mktemp -d /tmp/aftelle-qwen38-wire.XXXXXX)
swiftc -D DEBUG -D APPLE_VP_QWEN38_LAB -parse-as-library -default-isolation MainActor \
  -module-cache-path "$wire_dir/modules" -warn-concurrency apps/macos/RuntimeCore/*.swift \
  apps/macos/Aftelle/MacSpeechRealtimeBrainOutputBridge.swift \
  tools/qwen_realtime_resident_brain_tests/FakeRealtimeWebSocketTransport.swift \
  tools/qwen_realtime_resident_brain_tests/QwenRealtimeResidentBrainAdapterTests.swift \
  -o "$wire_dir/wire-tests"
"$wire_dir/wire-tests" --qwen38-lab

lab_dir=$(mktemp -d /tmp/aftelle-apple-vp-qwen38-window.XXXXXX)
xcodebuild -project apps/macos/Aftelle/Aftelle.xcodeproj -scheme Aftelle \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$lab_dir" CODE_SIGNING_ALLOWED=NO ENABLE_DEBUG_DYLIB=NO \
  EXCLUDED_SOURCE_FILE_NAMES=ParticleCoreShaders.metal PRODUCT_NAME=AftelleAppleVPQwen38Lab \
  PRODUCT_BUNDLE_IDENTIFIER=com.eterna.aftelle.AppleVPQwen38Lab \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG NATIVE_VOICE_SAME_FRAME_DIAGNOSTICS NATIVE_VOICE_DIRECT_VPIO APPLE_NATIVE_VOICE_P4_DEVICE_AUTHORIZED APPLE_NATIVE_VOICE_ACOUSTIC_EVIDENCE_AUTHORIZED APPLE_VP_QWEN38_LAB' \
  build
```

## 停止点

等待主控审核及用户授权一次真实联合体验。实机按冻结条件复核 TinyUSB 输入 48.23%、Mac mini 内置扬声器输出 62.50% 和 Standard Mic Mode，核查外放误打断、轻声和短句插话、理解以及多轮听感。授权时还需明确选用经核验的专属音色或系统测试音色。Stage 7 越界检查 `PASS`，历史原生 Guard 结果单独列示。正式 Test3 保持 `BLOCKED`。
