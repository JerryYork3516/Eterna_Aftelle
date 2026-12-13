# Stage 7.5.11 · T3.3 / T3.4 · 正式 Test3 集中验收准入报告

2026-12-13 · [NativeVoice-Test3-v3 合同与逐项差异](NativeVoice_Test3_v3_contract_2026-12-13.md) · [冻结实现](https://github.com/JerryYork3516/Eterna_Aftelle/tree/93743f944128846cfaebf54794279e7df0512225) · [已接受的真人体验](Stage_7_5_11_Apple_VP_Qwen38_joint_experience_review_2026-12-13.md)

**准入建议为 BLOCKED。保留成功的音频候选。** 正常事件路径、首句回复及中断后恢复有离线支持。直接调用内部领取接口可复现错响应取走原决定。正式 53-E 还缺逐次可关联的计时证据。原 Guard 仍失败。以下仅报告复核结果和最小修复建议，没有修改冻结逻辑。

| 项目 | 状态 |
| --- | --- |
| APPLE_VP_STS_READINESS / QWEN38_LIVE_PROTOCOL_PROBE / JOINT_USER_EXPERIENCE | 各 PASS_LIMITED，承接主控裁定 |
| T3.3 | 合同适配完成，本地输入、播放和换代路径有离线证据；声学负控、独讲和双讲正式证据未补采 |
| T3.4 | REWORK，内部领取绑定、计时取证及 Guard 治理待裁定 |
| T3.5 / Formal_Test3 / Test3.execution_authorized | NOT_AUTHORIZED / BLOCKED / false |
| SQ_M1 / T3.P / PRODUCTION_ADOPTION | OPEN / 0 of 3 严格 overlap / BLOCKED |
| 本次新增设备运行、真实语音 API 调用、生产迁移 | 0 / 0 / 0 |

## 1. 先处理的两个工程问题

### 1.1 事件进入 Runtime 时核对目标，领取决定时缺少同样的绑定

**已复现的边界。** [正常输出桥](../../../apps/macos/Aftelle/MacSpeechRealtimeBrainOutputBridge.swift#L218) 只向控制器交付已接受事件。[会话门](../../../apps/macos/RuntimeCore/RealtimeResidentBrainProvider.swift#L1924)检查会话、序列、修订、负载及当前允许的回合和响应。普通错误提议没有取消副作用。以下为测试直接调用内部 API 的反例，未观察到真人通话发生错领或取消错对象。

1. 用假 Provider 建立当前回复，送入正常提议。暂停 Provider 的中断完成，保留 Runtime 已确认、尚未领取的决定。
2. 在领取调用处仅替换 response ID，保持同一 session、context revision、sequence 和事件类型。外层与提议内部使用相同的替换身份。
3. [领取键](../../../apps/macos/RuntimeCore/RuntimeCore.swift#L6600)只有上述四项。[领取操作](../../../apps/macos/RuntimeCore/RuntimeCore.swift#L5707)按键移除原值。测试中错响应取得 confirmed，原事件再领返回 ignored。返回的决定仍指向原目标，Provider 仅执行一次中断，代际没有二次推进。
4. [保留的失败测试](../../../tools/native_voice_transport_p3_tests/V3Cases.swift#L8)要求错领失败且原事件仍能领取。当前以非零退出，不能用前面通过的控制器检查覆盖它。

**最小方案，未实施。** 在 `RealtimeInterruptionTriggerKey` 绑定完整触发事件身份，或在移除前比较保存的触发身份。失配时返回 ignored 且不消耗决定。对响应提议核对 turn 和 response，对在播尾段语音起点保留用户触发 turn，单独关联旧播放目标，避免误将两种 turn 当成同一个。复跑错目标、合法一次领取、重复、在播尾段与普通非实验路径。此项涉及冻结 Runtime，需主控批准。没有依据把该反例归为历史漏词原因。

### 1.2 Host 局部超时检查不覆盖完整 53-E

| 时点 | 冻结实现 | 证据限制 |
| --- | --- | --- |
| R | [Runtime 生成决定后写 DEBUG 快照](../../../apps/macos/RuntimeCore/RuntimeCore.swift#L5893)，含 decisionID、旧 session、单调时标 | 最近一次，离线测试可读 |
| C | [Controller 通过身份检查后取时间](../../../apps/macos/Aftelle/AppController.swift#L5290)，随后暂停双桥并传给 Host | 局部变量，不是 R，也非控制器函数入口精确时刻 |
| H | [Host](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeSession.swift#L288)等待同代新 token 的 renderClearAcknowledged，见[传输层](../../../apps/macos/NativeVoiceTransport/AppleNativeVoiceTransport.swift#L204) | 局部超时从 C 起算。[导出](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeFacts.swift#L184)只保留末次清理时间，缺少完整逐次 R/C/H 关联 |

本次控制器离线正控读取同次 Runtime 和 Host 原值，判定 H−R。另以单独 Host 假回调构造反例，将合成 R 设为 C 前 60 ms。同一 H 可同时满足 H−C ≤ 50 ms 且 H−R > 50 ms。该反例只验证计时口径，没有延迟真实停播。历史设备会话逐次 53-E 为 UNKNOWN。

**最小方案，未实施。** 先审核能否用现成调试观察点无停顿地按决定配对并核验完整性。若不可行，仅在已授权 DEBUG 路径以有界记录关联 decision、目标、代际、新 token、R/C/H 和应答结果，时间点取原变量。缺项记证据不足，绝不后补。Host 若需执行完整合同，应传递绑定后的 R，不能从 C 重启预算。不得为了补证延后清理。

## 2. 已验证的工程范围

- [Adapter](../../../apps/macos/RuntimeCore/QwenRealtimeResidentBrainAdapter.swift#L1643) 从活动响应构建模型提议，独立上报用户开口。[Runtime](../../../apps/macos/RuntimeCore/RuntimeCore.swift#L5747) 核对租约、目标、时间和序列。入口使用本机单调时标，显式 ingress 为空时[使用送达时刻](../../../apps/macos/RuntimeCore/RuntimeCore.swift#L5913)。只有启用联合实验策略的 Runtime 实例免旧声学融合。普通实例只有提议时保持 observed。
- [响应取消](../../../apps/macos/RuntimeCore/QwenRealtimeResidentBrainAdapter.swift#L1335) 针对仍在生成的当前响应发送 cancel，按本地在途响应和隔离状态判断后续事件。不能假定每次取消都有 done 回执。模型已终止、本地仍播放时由 [Runtime 匹配在播目标](../../../apps/macos/RuntimeCore/RuntimeCore.swift#L5929)。Provider 接口中断次数与网络 cancel 条数分别记录。
- 首句对照复现缺少路由事实时 listening=0、create=0；带真实绑定逻辑和假设备事实时各 1。仅收到 VAD 时未触发独立回复。采集仍穿过同一图。旧 token、过早的采集内容和缺失时间证明的内容被拒。清理待确认期间不报告已完成，重复清理不再生效。旧 PCM/EOS 未重启播放，N+1 必须先有新回复授权，随后才注入假下行，验证播放、数字 EOS 和回到监听。
- [队列测试](../../../tools/native_voice_transport_p4_tests/CloseoutCases.swift#L40)分别核对溢出、旧包、换代丢弃与关闭丢弃。[换代](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeSession.swift#L147)保留会话图，并明确丢弃旧缓存。历史约 32/64/32 ms 输入间隔（44.1 kHz 下为 1,412、2,822、1,411 帧，共 5,645 帧）、换代丢弃 8 包和关闭丢弃 2 包保留，不能累加成单段丢音。第四处缺逐块证据。一次漏词保持 P2，不归因、不调参。
- [旧代语义提交](../../../apps/macos/RuntimeCore/RuntimeCore.swift#L6626)受事件身份和待处理输入约束。测试比对历史、叙事记忆及关系快照，旧代语义和工具候选被拒。原中断套件含当前代可写记忆正控。工具套件独立覆盖权限、错身份、重复和取消后的结果隔离。上述均不验证真实工具执行或统一大脑。

## 3. 离线回归记录

arm64，Apple Swift 6.4.2，部署目标 macOS 26.5，Python 3.9.6。输入来自本机已校验夹具、假引擎与假传输。每行独立判读，多个模式有重叠，不加总为唯一测试数。

| 入口 | 本次结果 | 覆盖及限制 |
| --- | --- | --- |
| P3 原 `qwen38` | PASS，42 项，退出 0 | C 渲染事实 3 组、采集栅栏、首句有无监听条件、中断及恢复。单次模拟 H−R 为 4,819,250 ns |
| P3 新 `qwen38-v3` | **FAIL，退出 1** | 先完成控制器及前置检查 117 项，单次模拟 H−R 为 2,757,292 ns。随后独立的领取断言失败，`v3_internal_claim_response_binding=FAIL original_target_preserved=1`。117 未包含最终失败检查 |
| Qwen 实验模式假 WebSocket | PASS，24 项 | 模型提议与用户语音活动独立，未获授权前不发取消，已授权取消、代际隔离与危险配置回执拒绝。协议中 cancel 无 response_id，目标依赖本地绑定 |
| 原中断回归 | PASS，28 组 239 项 | 复用 Test 2 相关安全断言，声学单独触发清理 0，权限 6 例，身份栅栏、Host 仅执行、模型仅提议均通过。普通路径保留既有融合要求 |
| Runtime 工具回归，带实验编译条件 | PASS，7 组 143 项 | 模拟注册、权限拒绝与缺失、错误身份、重复、取消和结果隔离。未发送真实工具请求 |
| Release 路由 Guard | PASS | 入口、调用边、麦克风授权先于 Provider、终止栅栏和旧路径符号检查。未重新构建分发包，既有 Debug/Release 音频构建及排除项见[上轮记录](Stage_7_5_11_Apple_VP_Qwen38_joint_experience_review_2026-12-13.md#3-本次归档前复验) |
| NativeVoice 旧 Guard 与 v3 审计 | **FAIL** | 两版本均保留非零退出，详见下节 |
| SwiftFormat / SwiftLint | NOT_RUN | 本机未找到可执行文件，不替代旧格式或静态检查结果 |

[新增用例](../../../tools/native_voice_transport_p3_tests/V3Cases.swift)只由独立模式拼入离线目标。13 个反例涵盖五种错误会话身份、错响应、内外不符、空原因、错 turn、错修订、零时标、未来及过期。另有重放序号拒绝、合法决定仅领一次、待换代旧输入拒绝、5 类旧事件拒绝和新代恢复。在同样有效的新用户开口条件下，模型已结束但仍注册播放时中断 1 次，播放目标已释放时 0 次。判断用实际回合更新后的 context revision。

保留编译器并发与弃用警告。控制器进程有沙盒扩展告警，两种模式都到达业务断言。v3 非零退出由可复现的领取反例触发。模拟耗时随调度变化，不能证明真人峰值、物理静音或 53-A 到 E 已通过。

## 4. Guard 差异与治理建议

原 [guard.py](../../../tools/native_voice_transport_tests/guard.py) 字节未改，SHA-256 见末表。对照 [92d357a](https://github.com/JerryYork3516/Eterna_Aftelle/commit/92d357ab754aebed52eb76d61d03c6c75467f9cb) 的 apps 树为 `6dad15de87339e2bb420dc7f9543d1bf482870ba`。候选 `93743f9` 的 apps 树为 `0450ee395bc28911efaf6b0d4063cfa78c242d0f`。两者均以旧 Guard 中的 `P4_SOURCE=c9838c9` 计算第 48 行差集。

**18 → 21 是超出旧范围的文件数。** 前 18 个仍存在，减少 0 个。基线在 Aftelle 下为 `AftelleApp.swift`、`NativeVoiceLiveKitLab.swift`，另 16 个在 NativeVoiceTransport 下，为 `AppleNativeVoiceTransport.swift`、`AppleNativeVoiceTransportWorker.swift`、`NativeVoiceDirectVPIO.swift`、`NativeVoiceDirectVPIOCleanup.swift`、`NativeVoiceHALRoute.swift`、`NativeVoiceOnsetHistory.swift`、`NativeVoiceRealtime.c`、`NativeVoiceRealtime.h`、`NativeVoiceRing.h`、`NativeVoiceSameFrameDiagnostics.swift`、`NativeVoiceSameFrameEvidence.swift`、`NativeVoiceSameFrameLaunch.swift`、`NativeVoiceSessionGraph.swift`、`NativeVoiceSplitAUHAL.swift`、`NativeVoiceStreamingSRC.swift`、`NativeVoiceSystemEngine.swift`。

新增 3 个均属 RuntimeCore，分别为 `QwenRealtimeResidentBrainAdapter.swift`（实验协议及事件）、`QwenRealtimeRuntimeComposition.swift`（实验配置选择）、`RuntimeCore.swift`（实例授权与在播目标）。两次 apps 树间实际变动 9 个文件。另 6 个为原已超范围的 AftelleApp、旧范围内的 AppController、Session、InputBridge 和两份本地化文件。精确文件名与指纹见末表前九行。

[版本化审计工具](../../../tools/native_voice_transport_tests/guard_v3.py)先跑原文件，两次都在第 48 行退出 1。再独立地在内存中统计原断言表达式，逐处检查是否实际走到，不转发任何旧成功横幅。每版 53 个断言位置、225 次求值。基线 211 次真、14 次假，候选 208 次真、17 次假。**两者均有 12 个位置出现失败**，新增 3 次假值全部在第 82 行。不能把文件数、断言位置数和求值次数混用。

| 原行号 | 基线 → 候选失败求值数 | 复核内容 |
| --- | --- | --- |
| 48 | 1 → 1 | 上述范围差集 |
| 53 | 2 → 2 | 两种本地化新增键超出原声学取证前缀 |
| 82 | 1 → 4，分母 58 | AftelleApp 原已不同，新增三处 Runtime 文件逐字节不相等 |
| 100、105 | 各 1 → 1 | 两处 P3/P4 变更集合分别从 11 个范围外文件增至 14 个 |
| 106、181、183 | 各 1 → 1 | 从项目文件扣除特定成员后，与三处历史快照比较失败 |
| 113、114 | 各 1 → 1 | AppController 初始化器 Release 部分与 DEBUG 固定文本均不同。旧文本比较失败仍保留，不能单凭差异推断生产已切路 |
| 206 | 1 → 1，分母 56 | 旧文件中 AftelleApp 命中传输符号约束 |
| 235 | 2 → 2，分母 10 | C 文件后半段文本包含 calloc、free，见下方调用检查 |

其余 41 处全部求值为真，含原项目成员结构、旧图连接次数、转换器数量、模块依赖、取证授权开关和非阻塞取证约束。两次相同的具体行号为 `39 52 63 71 129 130 131 132 138 142 152 153 155 156 157 158 159 160 161 162 165 166 168 177 179 184 189 190 191 193 198 201 210 213 216 220 221 222 228 242 244`。

**补充检查的边界。** [分配和释放位于上下文创建与销毁](../../../apps/macos/NativeVoiceTransport/NativeVoiceRealtime.c#L463)。对冻结应用树用 Clang 开启 direct VPIO 与同帧取证宏，生成两个 C 单元的未优化 LLVM IR，从 7 个回调入口追踪直接调用并核实最终经过读、写、同帧路径。可达外部调用只有 AudioUnitRender、LLVM fabs、memcpy 和 memset。内存图中注入一条 offer_same_frame → calloc 的反例会被识别。未解析的间接调用、缺入口或未审查的外部函数将阻断检查。该结果限定于此编译配置与可见调用图，不保证系统函数内部行为或实际实时性能。

**建议主控分三项审批 Guard v3。**

1. 保留旧 Guard 与历史红项。对本版固定 Guard 摘要、两个提交、暂存与工作树范围及未跟踪源码。变化即停止，另建版本。禁止按目录扩白名单，禁止把旧失败当作通过。
2. 独立审查旧 18 项历史偏差、3 个新增 Runtime 差异及其余 6 个变更。逐项登记路径、摘要、用途、适用编译条件和替代验证。旧项目快照与文本比较未获替代证据批准前保留失败。分别要求 Release 路由与产物隔离、协议和授权回归、Host 清理、回调调用图及负控，不允许某一项覆盖另一项。
3. 当前脚本只收集差异并执行附加检查，发现旧断言失败仍退出 1。应用工程默认未定义联合编译条件。完整批准前不得将该工具设成替代旧 Guard 的绿色门禁，尤其不能豁免领取绑定反例和逐次计时缺口。

## 5. 复现与判读

在本交付提交的干净检出下执行。需要完整 Git 历史、Swift 6.4.2 对应的 Xcode 工具链、Bash 和 Python 3。先将环境变量 `TEST_RESIDENT` 指向已授权的本地夹具绝对路径。摘要不符立即停止。夹具链接仅在临时归档内创建，临时目录按私人测试数据管理。无需麦克风、扬声器、密钥或远程模型。

```bash
set -eu
export MACOSX_DEPLOYMENT_TARGET=26.5
work="$(mktemp -d)"
fixture="${TEST_RESIDENT:?Set an absolute path to the approved offline fixture}"
[[ "$(shasum -a 256 "$fixture" | cut -d' ' -f1)" == f30d4b2ac33c3598918de992a8178f90b776109d54e3ac33fd88764dde7d1881 ]] || exit 3
ulimit -c 0

bash tools/native_voice_transport_p3_tests/check.sh qwen38 "$fixture"

swiftc -D DEBUG -D APPLE_VP_QWEN38_LAB -parse-as-library -default-isolation MainActor -module-cache-path "$work/modules-wire" -warn-concurrency \
  apps/macos/RuntimeCore/*.swift apps/macos/Aftelle/MacSpeechRealtimeBrainOutputBridge.swift \
  tools/qwen_realtime_resident_brain_tests/FakeRealtimeWebSocketTransport.swift \
  tools/qwen_realtime_resident_brain_tests/QwenRealtimeResidentBrainAdapterTests.swift -o "$work/wire"
"$work/wire" --qwen38-lab

mkdir "$work/tool-home"
swiftc -D DEBUG -D APPLE_VP_QWEN38_LAB -parse-as-library -default-isolation MainActor -module-cache-path "$work/modules-tool" -warn-concurrency \
  apps/macos/RuntimeCore/*.swift tools/realtime_resident_brain_tool_tests/RealtimeResidentBrainToolTests.swift -o "$work/test-tool"
CFFIXED_USER_HOME="$work/tool-home" "$work/test-tool" "$fixture"

set -o pipefail
mkdir "$work/r81"
git archive 93743f944128846cfaebf54794279e7df0512225 apps/macos tools/realtime_interruption_evidence_tests \
  tools/speech_audio_output_tests/FakeMacSpeechAudioOutputPlayer.swift | tar -xf - -C "$work/r81"
ln -s "$fixture" "$work/r81/apps/macos/Aftelle/Fixtures/Stage7_5/resident_stage7_5_fixture_v1.digital_resident"
export CLANG_MODULE_CACHE_PATH="$work/modules-r81"
bash "$work/r81/tools/realtime_interruption_evidence_tests/check.sh"

bash tools/realtime_release_route_guard/check.sh
```

另在相同工作目录与环境下分别执行下列三条，逐条保留真实退出码。在启用 `set -e` 的 shell 请逐条使用独立子进程或退出该模式后执行。当前三条各退出 1，须核对具体失败位置，不能把任意非零视作成功复现。

```bash
bash tools/native_voice_transport_p3_tests/check.sh qwen38-v3 "$TEST_RESIDENT"
python3 tools/native_voice_transport_tests/guard_v3.py --baseline
python3 tools/native_voice_transport_tests/guard_v3.py
```

基线在临时归档和独立 Git 索引执行。逐次核对 `legacy_first_failure_line`、`failed_site`、`added`、`removed`、候选的回调外部调用和分配负控。领取测试必须看到原目标保留与错误身份领取的组合。无夹具、索引漂移、编译中断和未达到业务断言均不能判作该反例。

## 6. 后续计划登记

正式编号以[统一清单](../../r8_5_unified_human_gate_checklist.md#L12-L19)和[开发计划](../../03_dev_plan.md#L369-L372)为准。**Test1–6 完整历史映射 UNKNOWN。** 旧 Test 2 和 Test3 的具体报告仍有效，不能据此补写其他历史节点。下面的提案仅为沟通建议，待用户确认，不改变正式编号、顺序、验收状态或授权。

| 已确认正式编号 | 正式事项 |
| --- | --- |
| R8.5.4 | Device & Network，设备及网络 |
| R8.5.5 | Long-session & Release，长会话及 Release |
| R9 | Independent Speech Route Boundary Regression，独立语音路线边界回归 |
| R10 | Realtime Full-Duplex Speech Final Freeze，实时全双工最终冻结 |

**拟议称呼，未批准**。Test1 对应 R8.5.2 基础会话。Test2 指 R8.5.3 的本地安全与离线回归。Test3 指 R8.5.3 的真人声学与中断集中验收。Test4、Test5、Test6 分别指 R8.5.4、R8.5.5、R9。R10 单独保留最终冻结。该提案不确认 Test1 既往完成，也不表示已经转入 Test4。

**当前停止点。** 请主控裁定是否批准最小领取绑定修复、逐次关联取证及 Guard 差异审查。通过受影响回归后另行冻结候选，再由主控决定是否准入，由用户另行授权 T3.5。继续冻结 Apple VP + AUHAL，不再调 AEC。居民专属音色、十三层蓝图和统一认知主控分别待验。当前系统测试音色及单次体验均不能替代这些验收。

## 7. 源码指纹与范围核验

下表是冻结提交中各文件的原始字节 SHA-256，路径以 apps/macos 为起点，旧 Guard 以仓库根目录为起点。可用 `git show 93743f944128846cfaebf54794279e7df0512225:路径 | shasum -a 256` 复核。测试工具以本报告所在交付提交为准。真人复测可执行文件和归档摘要沿用[原报告](Stage_7_5_11_Apple_VP_Qwen38_joint_experience_review_2026-12-13.md)，本次没有生成新的实机候选。

| 文件 | SHA-256 |
| --- | --- |
| [`Aftelle/AftelleApp.swift`](../../../apps/macos/Aftelle/AftelleApp.swift) | `916c1de1f8f2fff03f3f5485cfcccdfc3804bb66cc6b589aff0e0f04570808e6` |
| [`Aftelle/AppController.swift`](../../../apps/macos/Aftelle/AppController.swift) | `416fd12fdca1d8cb71808bf8e2d187b52479e02e22ac7ac68120c0472b4b1818` |
| [`Aftelle/MacSpeechNativeRealtimeSession.swift`](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeSession.swift) | `5227cd57b621755eef43dd7a85acaa583cb54444ec1d0afea45cc3290759d10f` |
| [`Aftelle/MacSpeechRealtimeBrainInputBridge.swift`](../../../apps/macos/Aftelle/MacSpeechRealtimeBrainInputBridge.swift) | `1169c6e27be29ed65362dfc9c7d780f179195f125c697c0384e7337d385bd943` |
| [`Aftelle/en.lproj/Localizable.strings`](../../../apps/macos/Aftelle/en.lproj/Localizable.strings) | `7cbe86e143ba7691f08ec86942e54ef85875fe9bb01cb2ceb1de71c12db59efb` |
| [`Aftelle/zh-Hans.lproj/Localizable.strings`](../../../apps/macos/Aftelle/zh-Hans.lproj/Localizable.strings) | `c4eb97b8c7459f8aaab1ae61a41aa28b1bb562b226515b30a85d1cef9d50dfd6` |
| [`RuntimeCore/QwenRealtimeResidentBrainAdapter.swift`](../../../apps/macos/RuntimeCore/QwenRealtimeResidentBrainAdapter.swift) | `749a6e7c22c7d88d70b5009e780e235f57c3be28600bf60e02b003f16be70492` |
| [`RuntimeCore/QwenRealtimeRuntimeComposition.swift`](../../../apps/macos/RuntimeCore/QwenRealtimeRuntimeComposition.swift) | `2c966b31ed02ad706a8e4bdff1e849c0ac433570cb34a32aa365007d8e477648` |
| [`RuntimeCore/RuntimeCore.swift`](../../../apps/macos/RuntimeCore/RuntimeCore.swift) | `feec5f6baf9a952dadcb78abc7abaafaba549ef375587aa350d83447f2c92f47` |
| [`RuntimeCore/RealtimeResidentBrainProvider.swift`](../../../apps/macos/RuntimeCore/RealtimeResidentBrainProvider.swift) | `3b035863628186a81f333452ce058cea3fabf50820dd99f5ce22437f5b1d506c` |
| [`Aftelle/MacSpeechNativeRealtimeFacts.swift`](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeFacts.swift) | `64e2b671d553e6e1ddacdf5616192a71c9ef6b2ac93d842d5670379930df5bd0` |
| [`Aftelle/MacSpeechRealtimeBrainOutputBridge.swift`](../../../apps/macos/Aftelle/MacSpeechRealtimeBrainOutputBridge.swift) | `6bbc1224a09c1156cc72cd658ced07a6918844e87d33c5783e3510da5a3531e0` |
| [`NativeVoiceTransport/NativeVoiceRealtime.c`](../../../apps/macos/NativeVoiceTransport/NativeVoiceRealtime.c) | `b13064b15f75eedcab010d1e2defe6ff00a3cbb995d7620b3ba7cf6a52582e6f` |
| [`NativeVoiceTransport/NativeVoiceRing.c`](../../../apps/macos/NativeVoiceTransport/NativeVoiceRing.c) | `019a9635c6548adda18a0d10f142f713d7bf6671d96f3e5c82a3d16ffccd3c34` |
| [`tools/native_voice_transport_tests/guard.py`](../../../tools/native_voice_transport_tests/guard.py) | `3942409037e212f5d4aee12c053c04de8fe1c68df845c833d32ab4324a312844` |

**Stage 7 禁止项检查**。任务前后范围结论 PASS，工程准入 REWORK。触碰红线为无。代码修改仅限下列离线测试与审计工具。Runtime API、DR schema、平台 target、Stage 8 均无变更。停止并等待主控确认，不执行设备、真实语音服务或生产接入。

- [v3 合同](NativeVoice_Test3_v3_contract_2026-12-13.md)
- 本准入报告 `T3_3_T3_4_Qwen38_admission_review_2026-12-13.md`
- [P3 测试入口](../../../tools/native_voice_transport_p3_tests/check.sh)
- [控制器回归](../../../tools/native_voice_transport_p3_tests/ControllerCases.swift)
- [v3 专项用例](../../../tools/native_voice_transport_p3_tests/V3Cases.swift)
- [v3 Guard 复核工具](../../../tools/native_voice_transport_tests/guard_v3.py)
