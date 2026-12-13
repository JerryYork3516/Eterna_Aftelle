# Stage 7.5.11 · T3.6 审核交接 · T3.5 续测 B1 音频传输关停

2026-12-13。固定候选 [6a4d59c](https://github.com/JerryYork3516/Eterna_Aftelle/commit/6a4d59c323a1dbe61432904e2021a697d09a652d)。沿用 [NativeVoice-Test3-v3](NativeVoice_Test3_v3_contract_2026-12-13.md) 和 [上一会话报告](T3_6_T3_5_partial_run_handoff_2026-12-13.md)。经用户另行授权，从 A3 续测，独立记录本次设备与 Provider 会话。B1 后发生异常关停，未执行 B2–B10。

## 故障边界

B1 的 Runtime 确认、Provider 取消、Host 清理、旧代隔离和 N+1 数字播放交付已见证。故障发生在 N+1 的 Source EOS 交付后约 **3.501 秒**。末态为 `rebuildRequired`，路由已 inactive，会话结束标记为 failed，窗口显示 `native_audio_transport_failed`。

| B1 关联事实 | 结果 |
| --- | --- |
| Runtime、Controller、Host 清理 | 同一 decision、目标及代际，原播放 token 6，新清理 token 7。R→C 为 0.606 ms，C→H 为 20.769 ms，**R→H 为 21.375 ms** |
| 取消与旧代 | 对同一 Provider 响应发出一次取消并入队，服务端终态为 cancelled。已有旧文本、旧 EOS 拒绝见证。未见该旧响应复播 |
| N+1 数字恢复 | 代际 1→2，采集栅栏、双 Bridge 重绑、上行及新回复均有记录。N+1 新回复完成 Source 交付，History 提交一次，Memory 与 Relationship 变化为 0 |
| 人工与故障 | 操作者报告 B1 时出错。未取得 B1 结束后的人工 Listening 标记及真实重叠说明。保留诊断和录证，未再启动 |

Host 服务层将多种非权限例外汇总为同一个错误。现在能定位到传输图需要重建的安全关停，缺少当时的底层错误域、错误码和失效触发条件，无法证明设备掉线、格式变化或特定回调就是根因。本次未见环溢出、Source 欠载或渲染事实丢失。采集栅栏按时标拒绝 1,412 个 native 帧，Host 队列在换代丢弃 2 包，分别记录。未据此判定人声缺损或时钟问题。 [Host 服务层](../../../apps/macos/Aftelle/MacSpeechNativeRealtimeSession.swift#L427) · [传输图路由校验](../../../apps/macos/NativeVoiceTransport/AppleNativeVoiceTransport.swift#L294)

## 53-A 和整段验收

默认设备为 TinyUSB 与 Mac mini 内置扬声器，切换前后均已按授权读回输出。A3/A4 档位为 68.75%，随后恢复到 62.50%，输入主级 48.23%。配置回读维持 Apple VP 与 AGC 开启，软件 VAD 配置及 Runtime 回复和取消权威保持原样。

- 操作者报告 A3、A4 外放完整，无失真或误打断。导出在 A4 的观察结束前记录了三个 Source 开始。A3 的尾声标记跨入第 2 段数字播放，A4 的成对标记最接近第 3 段。数字记录与人工两条样本无法一一归属，较高音量两条保留听证，正式核算为 INCONCLUSIVE。没有把重叠标记窗口中的新授权当成自主多发回复。
- A5 标记配对到第 4 段 Source。实际外放结束标记后到安静观察结束标记为 2.623 秒，核算窗口中模型语音活动 0。保留技证。缺少独立的追加听证确认，A5 未判正式通过。首会话 A1、A2 的单样本结果照旧。

| 项目 | 交接判读 |
| --- | --- |
| 53-A | 整组 INCONCLUSIVE。A1、A2 单样本通过，续测的 A3–A5 保留听证和技证的各自边界 |
| 53-B | B1 实际尝试并成功完成本地打断清理，随后异常关停，整组 INCOMPLETE。B2–B10 NOT_RUN |
| 53-C | INCONCLUSIVE，B1 缺可辨真人与居民真实重叠的人工见证 |
| 53-D | INCONCLUSIVE，数字 N+1 已交付，缺同次人工 Listening 恢复和持久化正确性复核。续测会话异常结束 |
| 53-E | B1 数字单样本 PASS，21.375 ms。整组 INCOMPLETE |

## 证据和范围

| 内容 | SHA-256 或关联 |
| --- | --- |
| 签名主程序 | `10783eace4691bde6c02a95b2a3ab07e01a8b93e056675475f45a2f5a2f4eeda` |
| 续测独立诊断 | `6f15eef22a14817588e15e5499c6edcd21170711389c9e41ce7359405edf22dc` |
| 续测本机录证容器 | `b8f4bc52ee931b0b7793db9481fb15e389ea44def549b5215ca9409738911d12` |
| 封存界限 | `identityChanged`，按原规则在换代时停止 PCM。8,044 个上行包、77 个 Provider 参考包。`technicalReadbackMatchesScope=false` 表示后续技术读回与首代 PCM 的作用域不同。独立诊断保留了跨代关键事实 |

原始音频、技术 JSON、人工标记留本机。续测设备和真实模型会话各 1，全阶段合计各 2，均经用户各自授权。没有在 B1 失败后重跑、改代码或启动生产接入。Stage 7 禁止项检查 PASS，变更仅为本报告，Formal Test3 与生产接入 BLOCKED。

操作者反馈十次插话的轮次、音量与计数口令过于复杂。建议把下一次交互给用户的提示收敛为每次只说一句固定插话口令，然后等待回复结束。助手负责给出轻声或正常等必要差异、安排采样位置、记录轮次并核对证据。正式覆盖次数及判据仍用主控合同。任何后续运行由主控根据本报告裁定。
