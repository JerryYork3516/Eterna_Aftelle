# Stage 7.5.11 · T3.4-R1 · 限定整改验收

2026-12-13 · 基线 `2d69514ce46dec6f56c8aaa93d4fb693eaf546e6` · [已接受的 v3 合同](NativeVoice_Test3_v3_contract_2026-12-13.md) · [整改前准入报告](T3_3_T3_4_Qwen38_admission_review_2026-12-13.md)

| 项目 | 本次结果 |
| --- | --- |
| F01 决定身份绑定 | PASS，离线 |
| F02 53-E 完整计时 | PASS，离线。正式真人逐次时延待验 |
| F03 Guard 版本化等价检查 | PASS，限固定源码与本次构建。原 Guard 仍 FAIL |
| T3.4 | 整改交付，等待主控审核 |
| T3.5、Formal Test3、生产接入 | BLOCKED。Test3.execution_authorized = false |
| DEVICE_RUNS、REAL_MODEL_API_CALLS、PRODUCTION_MIGRATION | 0 / 0 / 0 |

Apple VP + Split AUHAL、Qwen3.8 联合模式和参数、音频传输和处理实现沿用基线。此前三个 PASS_LIMITED、P2 漏词及历史换代间隔沿用原裁定。T3.P 严格 overlap 0/3 与 SQ-M1 OPEN 保留。

## 1. 决定绑定与完整清理计时

- Runtime 用完整的 `RealtimeBrainEventIdentity`、事件种类和序列定位决定。错 Turn 或 Response 返回 staleEvidence，合法事件随后仍可领取一次。用户开口触发 Turn 与 Runtime 确认的在播 Turn、Response 独立保存。模型已终止但本地仍在播时，只有原用户触发能领取指向该在播目标的决定。目标已释放时中断为 0。普通 Runtime 实例仍要求已有声学授权。 [RuntimeCore.swift](../../../apps/macos/RuntimeCore/RuntimeCore.swift)
- R 由 Runtime 生成确认决定时读取一次。C 由 Controller 完成既有决定身份检查时读取，同时带上旧播放 token。Host 核对会话及代际、Turn、Response、旧 token，再执行现有停播和清理。H 只在看到当前新 token 的 Source 清理应答时读取。有效检查使用同一 uptime 时基，要求 `0 < R ≤ C ≤ H` 且 `H−R ≤ 50,000,000 ns`。C 不用于重新起算。正常非确认清理保有自己的原有时限。 [Controller](../../../apps/macos/Aftelle/AppController.swift) · [Host](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeSession.swift)
- 已授权且身份相符时，先发取消、使旧 PCM 失效，再处理缺时标或已超时。失败沿用 Host 错误和 Controller 停止链，换代需要有效清理。旧 token 或错响应不会被归为成功清理。缺回调应答时 H 缺失。超时检查时若已观察到匹配应答，保留该观察时标并标记 timedOut。
- DEBUG 在 Host 清理结果出来后记录同次 decisionID、Turn、Response、原代与下一代、旧播放身份、请求 token、清理 token、R/C/H 及结果。记录最多保留最近 16 条，覆盖计数单列，换采集配置重置。沿用有录证授权的本机技术导出，不进入实时回调。掉记录、失配或缺时标不能判正式样本通过。Host 看到数字回调应答的时间用于 53-E，物理声学尾声仍为 UNKNOWN。 [技术字段](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeFacts.swift)

## 2. Guard 裁定与验证依据

原 `guard.py`、原 `guard_v3.py`、旧合同和失败记录均保留。相同的 53 处断言各求值 225 次。

| 版本 | 旧范围外文件数 | 断言失败位置 | 失败求值 | 原 Guard |
| --- | ---: | ---: | ---: | --- |
| 历史 `92d357a` | 18 | 12 | 14 | 行 48，退出 1 |
| 上轮冻结实现 `93743f9` | 21 | 12 | 17 | 行 48，退出 1 |
| 本轮候选 `484470d` | 22 | 12 | 18 | 行 48，退出 1 |

第 48 行的原 18 项和上轮三项详见准入报告。本轮额外的范围外文件仅 `RealtimeResidentBrainProvider.swift`，为内部确认决定添加随值传递的可选 Runtime 时标。原构造调用仍可省略，真实 Runtime 确认路径始终填入实际时标，Host 对缺失作失败处理。该文件同时新增第 82 行的一个字节不等。Guard 绑定固定源码及回归提交，与当前工作树和索引核对。逐项验证如下。 [旧准入报告](T3_3_T3_4_Qwen38_admission_review_2026-12-13.md#4-guard-差异与治理建议) · [R1 Guard](../../../tools/native_voice_transport_tests/guard_v3_r1.py)

| 旧行号 | 失配和等价验证 |
| --- | --- |
| 48 | 历史取证边界外文件随不同候选增加。逐版保留完整实际差集并锁定源码。R1 的范围外增项限上表内部时标字段，由身份、缺项及无重启预算反例验证。未来源码漂移必须重新审核 |
| 53 | 比较两份解析后的字符串表。原键与值完整保留，两地各新增 146 个实验键，新增键集合一致且无重复。键按声学取证、联合实验和同帧窗口用途检查 |
| 82 | 固定字节比较仍有 5/58 不匹配。四个 Runtime 文件加 AftelleApp。使用源码指纹、两种编译产物和身份、取消、旧代、持久化、工具回归覆盖已批准变更。下一版不得沿用该快照裁定 |
| 100 | P3 集合范围外为 15 项，原基线为 11。保留逐路径差集和 Runtime 四个差异的审核范围，用同图、首句、清理和换代回归验证候选 |
| 105 | P4 集合范围外同为 15 项。保留独立差集，用旧 P4 捕获栅栏、路由关闭和 N+1、构建授权条件负控验证 |
| 106 | 用 P4 项目对象恢复校验，9 对新增源码引用与构建成员必须一一对应。扣除 DEBUG 的同帧与 direct VPIO 条件后，原始对象、顺序和顶层属性完全相等 |
| 113 | Release 初始化文本与旧快照不同。跑既有 Release 路由、权限先后、终止及调用边 Guard，并检查标准 Release 产物仍有正式路由、无实验入口与 R1 诊断类型 |
| 114 | DEBUG 固定文本与早期快照不同。默认工程不启用任何实验授权条件。显式实验构建须有联合控制符号、模型和授权参数，离线不可启用设备及显式音色授权两项均有负控 |
| 181 | 用 P3 项目对象恢复校验，核实 11 对新增且使用的源码成员。其余关系、原设置及目标一致 |
| 183 | 用 P1 项目对象恢复校验，核实 18 对新增且使用的 P2、P3 与后续源码成员。其余关系、原设置及目标一致 |
| 206 | 旧 AftelleApp 文件扫描仍命中。检查联合和实验窗口编译隔离，Release 去除实验入口、诊断和联合模式授权符号。交换 Debug 与 Release 产物作为负控会被拒 |
| 235 | 保留旧 calloc/free 文本失败。按固定 C 编译配置从七个回调入口遍历直接调用，只允许实际读到的 AudioUnitRender 和 fabs、memcpy、memset LLVM 内建调用。注入可达 calloc 边会被识别。上下文创建、销毁保留原实现 |

其余 41 处旧断言一直执行且无失败。R1 Guard 只有在原失败分布吻合且新增独立检查通过时才返回 0，同时输出 `legacy_guard=FAIL`。定版审查仍以主控为准。调用图检查限本次可见 C 直接调用，产物检查限提交对应的本机构建，记录摘要与构建命令供独立重建。未测系统回调内部开销。

## 3. 回归摘要

| 入口 | 实测 |
| --- | --- |
| P3 `qwen38-v3` | 161 项 PASS。13 类错误提议、错误 Turn/Response 领取、原事件一次领取及重复拒绝、尾段与普通实例、旧代 5 类事件、首句、采集栅栏与 N+1 |
| 53-E 正控及负控 | 同次身份与 token 绑定通过，正常离线 H−R 为 3,559,000 ns。缺 R、R/C 倒序、R 在 C 前 60 ms、无 H、错响应与旧 token 均拒绝计为成功。时间失败仍能撤下旧 PCM，关闭只执行一次 |
| 原 P3/P4 | P3 30 项、P4 52 项通过，设备授权 DEBUG 类型检查及排斥 Release/离线 Shadow 条件通过。脚本最后调用的原 Guard 仍退出 1 |
| 原中断及持久化 | 28 组、239 项通过，声学独立清理 0，原权限门、身份栅栏及当前代正控继续通过 |
| 假 WebSocket 与协议配置 | 24 项通过；独立 profile 支持拒绝不安全读回及非 DEBUG 对象隔离 |
| Runtime 工具 | 7 组、143 项通过，含权限拒绝、缺权限、迟到、重复、取消及已授权正控 |
| Xcode 构建和隔离 | 授权条件 Debug 与默认 Release 均 BUILD SUCCEEDED。产物未启动。原 Release Guard 通过，R1 Guard 交换产物负控退出 1 |
| 静态格式工具 | SwiftFormat 与 SwiftLint 在本机不可用。Git diff 空白检查通过，旧格式结果保留 |

一次未放本机夹具的 P3 启动在导入处停止，一次裁剪复现未带原 Guard。最终用完整临时源文件和本机夹具复跑，测试走到原 Guard 的第 48 行。计时为本机 Fake 回调值，保留工具链既有并发、弃用及沙盒告警。构建关闭签名、排除粒子 Metal 着色器，验收范围为音频编译和 Release 隔离。

## 4. 指纹与复现

源码冻结点 [484470d](https://github.com/JerryYork3516/Eterna_Aftelle/commit/484470d2636d9860c7ac3da42e6abc485ccc01c4)。Git apps 树 `fd8e2aa82678d03a158f45071c9e888d9e243245`。用 `git ls-tree -r 484470d2636d9860c7ac3da42e6abc485ccc01c4 -- apps brain shared-protocol | shasum -a 256` 复核范围清单，SHA-256 为 `44d7b84a07e9c35d9c2a9533e63448ef034206e3bd7301f3d3a97e446b566078`。

| 变更源码或原 Guard | SHA-256 |
| --- | --- |
| [AppController.swift](../../../apps/macos/Aftelle/AppController.swift) | `47a280e631ee3dbf30ad1ae6379ed7a812cfc20d28c9d747832244cedad095ac` |
| [MacSpeechNativeRealtimeFacts.swift](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeFacts.swift) | `362435d039c715583f7c30e26c8be8af7e97e1ad896e8c51dd9503db4674883c` |
| [MacSpeechNativeRealtimeSession.swift](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeSession.swift) | `d8459fbef808a5a3461c71e626451019f27373e78fe214293c665b45217f3d13` |
| [RealtimeResidentBrainProvider.swift](../../../apps/macos/RuntimeCore/RealtimeResidentBrainProvider.swift) | `823e98c9c4c8f9ab3ac46f9a142b54ea1d948e6b52235f6adeb8cf586ec8e278` |
| [RuntimeCore.swift](../../../apps/macos/RuntimeCore/RuntimeCore.swift) | `885a226baf9b7ff4f0f1ef52ab9900ece2b614a018f5d184f5e9fd60aba1a55f` |
| [guard.py](../../../tools/native_voice_transport_tests/guard.py) | `3942409037e212f5d4aee12c053c04de8fe1c68df845c833d32ab4324a312844` |
| Debug 主程序 | `fc445a8cbf7cec9018ca15e3de1a001bc62493c8c0bbb0e73def8fa026c9a4f6` |
| Release 主程序 | `a4bfd16139a3c2c0e9df922173f4a1a12d8c51cf8512fe0ab4c4698b54f4726f` |

使用 Xcode 27.2、arm64、部署目标 26.5。按[前轮复现命令](T3_3_T3_4_Qwen38_admission_review_2026-12-13.md#5-复现与判读)核验夹具并执行假 WebSocket、Runtime 工具与原中断套件。原中断临时归档以本轮源码冻结点代替原归档 SHA。原 P3/P4 `normal` 同样用冻结源码的临时工作目录，在夹具清单同级链接已授权本机夹具，完整保留 `tools/native_voice_transport_tests/guard.py` 与 Git 历史。在独立临时索引读取源码点，脚本最终应在原断言失败处非零退出。

```bash
export MACOSX_DEPLOYMENT_TARGET=26.5
bash tools/native_voice_transport_p3_tests/check.sh qwen38-v3 "${TEST_RESIDENT:?}"
bash tools/qwen38_apple_vp_lab/check.sh
bash tools/realtime_release_route_guard/check.sh
```

基于已冻结源码重建并核验两个主程序。期间禁止启动任何产物。以下为本轮构建条件，构建的可执行文件摘要可能随本机环境而异。

```bash
audio_review_build="$(mktemp -d)"
project=apps/macos/Aftelle/Aftelle.xcodeproj
xcodebuild -project "$project" -scheme Aftelle -configuration Debug \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath "$audio_review_build/debug" \
  CODE_SIGNING_ALLOWED=NO ENABLE_DEBUG_DYLIB=NO EXCLUDED_SOURCE_FILE_NAMES=ParticleCoreShaders.metal \
  PRODUCT_NAME=AftelleAppleVPQwen38Lab PRODUCT_BUNDLE_IDENTIFIER=com.eterna.aftelle.AppleVPQwen38Lab \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG NATIVE_VOICE_SAME_FRAME_DIAGNOSTICS NATIVE_VOICE_DIRECT_VPIO APPLE_NATIVE_VOICE_P4_DEVICE_AUTHORIZED APPLE_NATIVE_VOICE_ACOUSTIC_EVIDENCE_AUTHORIZED APPLE_VP_QWEN38_LAB' \
  build
xcodebuild -project "$project" -scheme Aftelle -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath "$audio_review_build/release" \
  CODE_SIGNING_ALLOWED=NO ENABLE_DEBUG_DYLIB=NO EXCLUDED_SOURCE_FILE_NAMES=ParticleCoreShaders.metal build
python3 tools/native_voice_transport_tests/guard_v3_r1.py \
  --debug "$audio_review_build/debug/Build/Products/Debug/AftelleAppleVPQwen38Lab.app/Contents/MacOS/AftelleAppleVPQwen38Lab" \
  --release "$audio_review_build/release/Build/Products/Release/Aftelle.app/Contents/MacOS/Aftelle"
```

**Stage 7 禁止项核验为 PASS。** 改动为上表五个源码文件、`ControllerCases.swift`、`V3Cases.swift`、`guard_v3_r1.py` 与本报告。内部 Swift 决定新增可选时标，外部 Runtime API、DR schema、平台 target 和 Stage 8 均未变更。无新增跨层调用、Provider 权限、持久化行为或音频设备访问。完成本次工程验证后停止，等待 GPT 主控独立审核。
