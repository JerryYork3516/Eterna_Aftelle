# Stage 7.5.11 · Apple VP 与 Qwen3.8 真人联合体验及 Test3 范围复核

2026-12-13 · 供主控独立审核 · [实验实现与离线测试](https://github.com/JerryYork3516/Eterna_Aftelle/commit/e392a11b6fe479dd4360ba8affe81b292413652a)

**操作者完成了一次可用性验收。** 修复首轮无声后，操作者手动复测，反馈多轮体验接近预期。唯一明确反馈是外放期间直接插话，列举三座城市时漏听末项。操作者同意暂留优化。建议接受本次限定体验，并保留当前候选供审核。原正式 Test3 仍未获执行授权，未修改验收合同或生产配置。

| 项目 | 结论与范围 |
| --- | --- |
| Apple VP 基础体验 | `APPLE_VP_STS_READINESS = PASS_LIMITED`，沿用已审核的独立听感结果 |
| Apple VP + Qwen3.8 | `JOINT_USER_EXPERIENCE = PASS_LIMITED`，一次真实复测的操作者评价与本地证据。前次无声单列保留 |
| 中断 | 有换代、数字停播及恢复证据。逐次真实意图、服务端取消回执、物理声学时延均未逐项证明 |
| 系统测试音色 | 操作者授权龙安灵心。居民专属音色兼容性未验证，统一认知主控未验收 |
| 正式验收 | `Formal_Test3 = BLOCKED`，`Test3.execution_authorized = false`，`SQ_M1 = OPEN`，生产接入保持 `BLOCKED` |

## 1. 试次、实现和归因边界

- 前置记录按各自日期解读。[Apple VP 简化听感](Stage_7_5_11_Apple_VP_simplified_experience_review_2026-12-10.md)的私人录音未随仓库提交。[协议准备](Stage_7_5_11_Apple_VP_Qwen38_joint_readiness_2026-12-11.md)、[合成语音真实 API 探测](Stage_7_5_11_Qwen38_live_protocol_probe_2026-12-11.md)、[联合窗口准备](Stage_7_5_11_Apple_VP_Qwen38_joint_window_review_2026-12-11.md)先于本次手动验收。不可将合成探测的取消时延计入真人结果。
- 首次尝试无声。封存有 1,571 包 Runtime 上行成功记录，下行参考 0 包。缺少完整服务端事件，无法独证唯一原因。离线复现了首句缺少有效监听区间导致未提交回复指令的路径。修复后以真实设备图、帧身份、时标和播放状态提供监听边界，未伪造近端活动。见 [MacSpeechNativeRealtimeSession.swift](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeSession.swift#L51)。
- 联合实验使用独立 DEBUG 入口，Apple VoiceProcessingIO 采集、AUHAL 播放。TinyUSB 输入 48.23%，Mac mini 内置扬声器输出 62.50%，初末主音量一致，Standard 模式。VP 和 AGC 开启，未旁路、未静音。Qwen3.8 实验配置请求 `semantic_vad_ec`，关闭自动生成和自动中断。模型提供语音活动提议，[Runtime](../../../apps/macos/RuntimeCore/RuntimeCore.swift#L5828) 控制实验授权及换代，[主控器](../../../apps/macos/Aftelle/AppController.swift#L5354) 协调 Audio Host 清理与重新绑定。普通配置仍要求声学与模型证据。实验分支与普通分支共用部分代码，未变更 Apple VP 算法、DR schema 或生产默认路由。

## 2. 真实复测能证明什么

| 观测 | 同次结果 | 解释 |
| --- | --- | --- |
| 会话 | 初末系统状态相距 118.565 秒，结束读回 closed | 数字录证覆盖区间，不能推作连续讲话时长 |
| 首段上行 | 24 kHz 单声道 PCM16，836 包，共 16.72 秒。首个非零数字播放起还有 475 包上行成功 | 播放期间仍有上行。Runtime 接受记录不提供逐字识别结果 |
| 首段下行 | 23 包下行参考，22 包有入队证据，末包返回 failed | 首轮存在实际数字播放。该包失败原因未证，不与漏词绑定 |
| 中断与恢复 | Runtime 代际从 1 至 5，前三个切换前后有非零播放、清理及新播放记录，最终非零提交令牌 17 | 支持四次换代及多轮恢复。不计作四次正式有效插话，不推断每次都由真人触发 |
| 采集队列 | 生成 5,917，交付 5,907，转换时丢弃 8，关闭时丢弃 2，待交付 0 | 采集环形缓冲溢出 0，播放欠载 0。转换丢弃不能直接等同网络丢包 |
| 观测限制 | 同帧记录 complete=false，droppedEntries=8,159。物理播放状态 UNKNOWN | 诊断条目缺失量不能换算成丢失语音量。第四次切换没有完整逐块证据 |

**漏词暂不归因。** 前三个切换处，前一输入块结束到后一输入块开始的原生样本间隔分别为 1,412、2,822、1,411 帧，按 44.1 kHz 约 32、64、32 ms。计算用下一块的 sink.sampleTime 减去上一块的 sink.sampleTime 和 callbackFrames。第三处两侧仍有明显输入能量。三个间隔合计 5,645 帧，与 beforeFenceNativeFrames 总数相同，不能再与队列丢弃包数直接相加。没有对应语句的确切轮次、逐句转写或覆盖全程的上行波形，无法证明末项是被换代截短、被声学处理削弱或被模型漏识别。暂不据此调整参数或追加设备运行。

**同次关系与隐私。** 复测封存与导出诊断的构建摘要、初始采集身份一致。按采集顺序，836 包的起始样本与 PCM16 RMS 均匹配，RMS 绝对容差 0.000001。[首次换代](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeSession.swift#L157) 结束该代 PCM 封存，故 identityChanged、technicalReadbackMatchesScope=false。[封存代码](../../../apps/macos/Aftelle/AppController.swift#L10241) 未把结束时的另一代技术状态写入首代。后续信息来自单独导出的原生诊断。只保留以下 SHA-256，原始材料、会话身份、设备标识、居民文件和凭据均不入库。

| 本地证据 | SHA-256 |
| --- | --- |
| 首次无声封存 | `3f87d500fb95fd7c726b35ca818ab9a75385fb1b23b487a521488914591b82c3` |
| 复测签名可执行文件 | `b189bfe38f84146e91d5a99502459ca803b926ea39bfd17139a837d3ed92d211` |
| 复测首代封存 | `347cb94648c78c1252563c3c1fdae96fcdef0fd2799d875e240f055bf342cbe9` |
| 复测原生诊断 | `eb7367e47acca82762036e61b982bcf0722a9264bd5856f208ca8607963eba42` |

## 3. 本次归档前复验

本次仅复核既有材料和离线构建，新增设备运行 0，新增真实 API 调用 0。命令见[窗口准备记录](Stage_7_5_11_Apple_VP_Qwen38_joint_window_review_2026-12-11.md#离线验收)。部署目标 26.5。测试使用清单校验过的本机夹具、假 WebSocket 和模拟回调。

- `bash tools/qwen38_apple_vp_lab/check.sh` 通过，非 DEBUG 对象未检出实验配置。Adapter 24 项、控制器 42 项通过。去掉监听边界时 listening=0、creates=0，恢复后均为 1。模拟 confirmed 至 clear 为 4.121 ms，不能充作真人时延。
- 沙盒内 SwiftUI 宏启动受限。允许宏运行后，独立 Debug 与普通 Release 均构建成功。均关闭签名、排除 ParticleCoreShaders.metal，只验音频构建。Release 未设置联合实验编译条件，主程序未检出实验监听和 VAD 授权符号、模型 ID、入口参数或语义模式字符串。未验完整分发包。
- `python3 tools/native_voice_transport_tests/guard.py` **FAIL** 于第 48 行。用同一文件集合规则复核，基线 `92d357a` 超出历史范围 18 项，候选 21 项。新增 QwenRealtimeResidentBrainAdapter.swift、QwenRealtimeRuntimeComposition.swift、RuntimeCore.swift。未修改保护脚本或白名单。Stage 7 越界检查仅本次离线归档范围 PASS，历史 Guard 问题单列。

## 4. 正式节点与主控待裁定项

[Test 2 原记录](../../r8_5_3_test2_acceptance.md)仅批准本地保护、中断恢复、播放及持久化安全。严格 Provider overlap 资格另列，当时为 0/3，本次没有新合格计数。[Test3 正式计划](README.md#当前节点顺序)的 T3.3 至 T3.6 是 Test3 内部节点。既有 [53-A 至 53-E](../../r8_5_unified_human_gate_checklist.md#5-phase-2--r853-acoustic--interruption) 规定五个纯居民负控周期、十次自然插话、其中至少三次持续双讲、旧代失效与下一轮恢复，以及逐次时延证据。原合同依赖声学与语义联合证据。当前 DEBUG 实验走模型提议，不能直接替换原合同，也没有自动认定正式次数。

检索本地所有 Git 引用的相关文档与代码历史、远端分支与标签、仓库议题及 PR，未找到可确认 Test1–6 完整编号映射的原表，也未找到足以独立确认 Test1 已完成的命名记录。[最早的统一清单](https://github.com/JerryYork3516/Eterna_Aftelle/blob/9358bd01943fe566b5f57d483155aaacf2b7cd37/docs/r8_5_unified_human_gate_checklist.md#L12-L19)与[当前清单](../../r8_5_unified_human_gate_checklist.md#L12-L19)均列预检、基础、声学与中断、设备与网络、长会话与 Release、收口。设备与网络写作 Phase 3 / R8.5.4，不能据此断定旧称 Test4。保留历史编号待核实。

**建议主控先决定验收范围。** 接受一次系统测试音色下的功能体验，保留漏词和切换连续性问题。若要按体验优先路线收口，请明确哪些正式检查仍需保留、哪些需定义 Apple VP 等价证据，并审核新增 Guard 差异。当前不批准正式 Test3、下一节点、生产迁移或进一步调音。

## 5. Stage 7 越界检查

| 检查 | 结果 |
| --- | --- |
| 结论与红线 | 本次归档范围 PASS，未发现新增红线越界。原生传输 Guard 失败见第 3 节 |
| 文件及代码 | [逐文件差异](https://github.com/JerryYork3516/Eterna_Aftelle/compare/92d357ab754aebed52eb76d61d03c6c75467f9cb...e392a11b6fe479dd4360ba8affe81b292413652a) 含已完成的实验代码、资源、测试及四份阶段记录，共 21 个文件。另加本文。本次整理未另改实验逻辑 |
| Runtime、DR、平台 | 包含 Runtime 内部实验分支及共用代码调整，未改变公开 Runtime API、DR schema，未新增平台 target，未进入 Stage 8 |
| 停止点 | 归档推送无需追加确认。交付后等主控审核，不自动进入实机或后续节点 |
