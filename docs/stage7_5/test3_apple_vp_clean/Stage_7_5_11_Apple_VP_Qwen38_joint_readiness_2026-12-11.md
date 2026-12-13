# Stage 7.5.11 · Apple VP + Qwen3.8 联调准备 · 工程审核

审核日期 2026-12-11。源码基线 `92d357ab754aebed52eb76d61d03c6c75467f9cb`。

| 项目 | 裁定 |
| --- | --- |
| 冻结 Apple VP 基础语音体验 | `APPLE_VP_STS_READINESS = PASS_LIMITED`，沿用前次操作者 15 秒回听结论 |
| Qwen3.8 离线协议预检 | `PASS_LIMITED`，会话请求和模拟回执验收通过 |
| 冻结版 Apple VP 独立窗口 | `BUILD_PASS_LIMITED`，音频 DEBUG 构建通过 |
| Apple VP + Qwen3.8 联合窗口 | `BLOCKED`，现有窗口未接线，详见准入条件 |
| Qwen3.8 真实 API 和联合体验 | `NOT_RUN` |
| 生产接入和正式 Test3 | `BLOCKED`，`Test3.execution_authorized = false` |
| 本轮设备运行次数 | `0` |

## 官方协议与现有 Adapter

官方 WebSocket 模型 ID 为 `qwen3.8-omni-flash-realtime`。以模型 ID 作为 `model` 查询参数。中国站文档提供北京端点，国际站文档提供新加坡端点。分别为 `wss://<WorkspaceId>.cn-beijing.maas.aliyuncs.com/api-ws/v1/realtime` 和 `wss://<WorkspaceId>.ap-southeast-1.maas.aliyuncs.com/api-ws/v1/realtime`。使用 Bearer API Key，地域、工作空间与模型访问权限需匹配。账号是否开通、密钥权限、配额和本次工作空间实际可用性均未验证。保留 WebSocket 方案。 [模型概览](https://www.alibabacloud.com/help/en/model-studio/realtime-api-overview) · [北京接入](https://help.aliyun.com/zh/model-studio/realtime) · [新加坡接入](https://www.alibabacloud.com/help/en/model-studio/realtime) · [API Key 和访问权限](https://help.aliyun.com/zh/model-studio/get-api-key)

| 核查项 | 官方协议 | Aftelle 源码及本轮结论 |
| --- | --- | --- |
| 模型与地址 | 3.8 必须使用工作空间绑定地址。相同地址结构可用于 3.5 | 主链配置已用工作空间地址。`QwenRealtimeResidentBrainConfiguration.supportedModelIDs` 仅有 3.5 Plus / Flash，`openSession` 会拒绝 3.8。3.5 保留为故障对照 |
| 语义 VAD | 3.5 与 3.8 支持 `semantic_vad`。`semantic_vad_ec` 支持 3.8，官方描述对短语音和打断更灵敏。提供 `speech_started`、`speech_stopped`、`committed` 等输入事件 | 3.5 Adapter 解码语音开始、结束并产生插话证据，当前固定 `semantic_vad`、`0.2`、`800 ms`。离线候选只改变 VAD 类型，沿用两个 VAD 参数 |
| 回合与取消控制 | VAD 模式可自动提交输入并触发回复。手动模式用 `turn_detection: null`、`commit` 和 `response.create`，因此无法保留服务端 VAD 插话信号。`response.cancel` 取消当前生成，空闲时可能返回错误。`input_audio_buffer.clear` 清除未提交输入 | 3.5 Adapter 写入 `create_response=false`、`interrupt_response=false` 并在初始化和重启用时要求完整回执。公开协议未列这两个开关，3.8 是否接受、回显并按其行动仍待证。`response.audio.done` 在取消时也可能到达，应结合 `response.done` 状态和运行代际判断。扬声器清理由 Audio Host 执行 |
| 音频 | WebSocket 上行用 `input_audio_buffer.append` 送 Base64 PCM，单声道示例为 16 kHz PCM16LE，下行 24 kHz PCM16，`response.audio.delta` 带响应 ID。3.8 提供多通道输入选项 | `QwenRealtimeResidentBrainAdapter.appendAudio` 已有 16 kHz 单声道转换，输出按 24 kHz 单声道识别。预检沿用 3.5 的兼容 PCM 会话字段。3.8 真实双向供数、响应归属及一次插话跨回合连续性未验证 |
| 工具 | 3.5 和 3.8 可通过 Function Calling 请求客户端执行工具，再提交结果触发续答。3.8 也提供其服务端运行的 MCP 工具。WebSocket 的 `response.create` 是生成命令 | 现有 Adapter 有工具结果回传、续答与文本/音频事件映射。继续由 Runtime 持有工具与权限策略。本轮不接入服务端 MCP、联网搜索或额外模型 |

出处及定位见 [客户端事件](https://help.aliyun.com/zh/model-studio/client-events)、[服务端事件](https://help.aliyun.com/zh/model-studio/server-events)、[现有 Resident Brain Adapter](../../../apps/macos/RuntimeCore/QwenRealtimeResidentBrainAdapter.swift) 和 [Host 音频边界](../7_5_1_A2_realtime_speech_architecture_boundary.md)。表中行为分别来自公开文档或静态代码核查。真实 API 证据为 `NOT_RUN`。

## 专属音色及外部 LLM

- `qwen-voice-enrollment` 生成的声音绑定 `target_model`。若已有该居民、目标正好为 `qwen3.8-omni-flash-realtime`、且来源和地域及工作空间匹配的记录，可以用原音色 ID。若现有音色仅针对 3.5，需另行批准后用授权的原始人声资产为 3.8 重新复刻。保留旧音色作对照。现有居民的 3.8 音色身份尚无已核验记录，本轮未查询、上传或复刻。 [官方复刻指南](https://help.aliyun.com/zh/model-studio/qwen-omni-voice-cloning-user-guide) · [复刻 API](https://help.aliyun.com/zh/model-studio/qwen-omni-voice-cloning)
- `QwenRealtimeResidentBrainAdapter.resolveVoiceBinding` 的 `.providerCloned` 分支目前要求 `.providerDefault` 降级许可，返回配置默认音色。此路径不能满足实验的专属音色约束。离线预检需要已核验的专属音色绑定元数据和对应会话回显。匹配检查本身无法证明提供的元数据来源，也无法证明实际合成音色，后续真实验证要单独取证。
- 可由 Runtime 批准一个外部 LLM 工具并把结果交还 Qwen，用于查询或委派。公开 `response.create` 只触发模型生成，工具结果及 `instructions` 不能保证音频逐字表达外部 LLM 定稿。公开 WebSocket 协议也未提供把外部定稿作为指定音色原样朗读的输入字段。若正式回复权要求外部 LLM 定稿，本轮未找到能满足此约束的 3.8 STS 接法，保持阻断，交主控裁定。 [客户端事件](https://help.aliyun.com/zh/model-studio/client-events)

## 最小适配与离线构建

独立 DEBUG [离线协议预检](../../../tools/qwen38_apple_vp_lab/WireProfile.swift) 生成北京/新加坡 WSS URL 和候选 `session.update`，并核验模型、地域、空间、专属音色绑定以及会话 ACK。两个控制字段来自 3.5 的准入要求，作为待验证的兼容性探针。ACK 缺字段、回退到其他模式、默认音色或出现不符即拒绝。模拟 ACK 通过仅证明本地判定，后续还需验证真实事件行为。此工具没有网络、密钥或设备入口，未加入 App target。

从仓库根目录复验。

```sh
bash tools/qwen38_apple_vp_lab/check.sh
```

[模拟用例](../../../tools/qwen38_apple_vp_lab/WireProfileTests.swift) 覆盖两地域、非法空间、缺少或跨模型/地域/空间的音色、错误事件和 `session.created`、模式及格式不符、缺失或为真的自动控制字段。DEBUG 编译及模拟用例通过，非 DEBUG 目标文件无预检符号。生产 Xcode 工程无该工具引用，本轮未重建完整 Release。

旧 `NativeVoiceSameFrameLabApp` 的 `--apple-native-voice-split-auhal-candidate` 选择 Apple VoiceProcessingIO 采集与 AUHAL 播放，提供本机 WAV 流程。`NativeVoiceAcousticLabApp` 是另一条经 AppController 的实验路由，不能从 Apple VP 名称推断已复用 Split AUHAL。联合适配须在现有窗口复用冻结音频实例，并走现有 Runtime/Orchestration 路由。模型输入事件成为插话证据，Runtime 统一裁定与取消，Audio Host 停播、清理并拒收旧代际帧。播放期间持续采集和上行及换代边界需验证。预检未给旧窗口新增联调启动入口。 [窗口源码](../../../apps/macos/Aftelle/AftelleApp.swift) · [现有 Split 入口](../../../apps/macos/NativeVoiceTransport/NativeVoiceSameFrameLaunch.swift) · [AppController](../../../apps/macos/Aftelle/AppController.swift)

Xcode 27.2、arm64 音频 DEBUG 构建 `BUILD SUCCEEDED`。第一次在受限环境中因 SwiftUI 宏插件响应异常失败，在允许 Xcode 正常加载宏插件的环境中重试通过。使用音频实验构建参数，排除粒子 Metal 着色器，关闭签名和 DEBUG dylib。此次仅编译。构建可执行文件 SHA-256 `0caeba5174c46df8f87a0ed3ba82a153113b26b62b4755350b9ffc09142db345`。

```sh
lab_build=$(mktemp -d /tmp/aftelle-apple-vp-qwen38.XXXXXX)
xcodebuild -project apps/macos/Aftelle/Aftelle.xcodeproj -scheme Aftelle \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$lab_build" CODE_SIGNING_ALLOWED=NO ENABLE_DEBUG_DYLIB=NO \
  EXCLUDED_SOURCE_FILE_NAMES=ParticleCoreShaders.metal PRODUCT_NAME=AftelleAppleVPLab \
  PRODUCT_BUNDLE_IDENTIFIER=com.eterna.aftelle.AppleVPLab \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG NATIVE_VOICE_SAME_FRAME_DIAGNOSTICS NATIVE_VOICE_DIRECT_VPIO APPLE_NATIVE_VOICE_P4_DEVICE_AUTHORIZED APPLE_NATIVE_VOICE_ACOUSTIC_EVIDENCE_AUTHORIZED' \
  build
```

## 待授权项目与停止点

1. 先单独授权一次 API 协议探测。用同地域和空间的密钥验证模型访问和专属音色身份。以合成 PCM 核对 `session.updated`、连续上行、`semantic_vad_ec` 的语音事件，同时验证 Runtime 未发命令时无自动生成或取消。随后核对显式生成、取消以及迟到响应。ACK 和事件行为都符合才接入联合窗口。需要新复刻时，原始音色资产上传须独立授权。
2. 主控确认正式回复生成权的分工，并审查最小 DEBUG 接线。实机另行授权后才复用原窗口，核对 TinyUSB 输入 48.23%、Mac mini 内置扬声器输出 62.50% 和 Standard Mic Mode。观察居民外放是否误触发、正常/轻声/短句能否插话、模型是否正确理解、多轮有无吞字、消音、卡顿或音量跳变。声学参数留作诊断。

Stage 7 禁止项检查 `PASS`。交付仅涉及 `tools/qwen38_apple_vp_lab/` 和本审核文档。Runtime API、DR schema、生产路由及平台 target 无变更。正式 Test3 和生产接入保持 `BLOCKED`。
