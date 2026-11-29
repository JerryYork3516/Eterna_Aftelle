# Stage 7.5.11 · 同次实机参考与播放一致性核查

2026-11-29 · 试次 `E3513EB3` · `EVIDENCE_INSUFFICIENT`

本报告只读复核带独立手机近端参照的同一次真人双讲试次。两份 WAV、原生 trace 的 SHA-256 与归档一致，导出目录和内外层运行 ID 一致。本机同一份签名实验包的助手与 framework 摘要均和归档匹配。

| 数字边界 | 同次证据 | 核查结果 |
| --- | --- | --- |
| AEC3 反向参考 | `RENDER_FRAME` 保留每频带 FloatS16 PCM、16 kHz 累计样本区间和 APM 调用单调时标。`RENDER_BLOCK` 保留从队列读出并分块写入延迟缓冲的 PCM。 | 主 epoch 有 1,509 个 10 ms 帧，每帧两频带，共 3,018 条记录。另有前一初始化段两条记录。各段内记录区间连续，无重复或倒序，两频带区间与调用时标一致。主段每频带 3,772 个已分块区间合计 241,408 个样本，与队列入口逐样本一致，末尾剩 32 个样本不足一块。 |
| APM 回写及 ADM／Source 交付 | 历史包记录 render-pre 32 kHz、居民供数 152,043 帧及 476 个播放期回调块。 | 缺少 post-reverse／`NeedMorePlayData` 的同次交付 PCM、帧区间和时标。缺少 `FineAudioBuffer` 到 `AVAudioSourceNode` 实际提交的数据、帧序及回调时标。render-pre 是更早的测点。 |
| 下游 main mixer tap | 48 kHz 单声道，720,000 帧，其中 176,263 帧高于见证阈值。归档含首末非零缓冲的 host tick 和帧内偏移。物理输出路由记录为 48 kHz 两通道。 | 可确认同图 mixer 有数字输出。缺少 tap 的逐块 PCM、连续样本区间和每块时标。两个端点不足以检测中途缺帧、重复、错序、内容变化或随时间变化的相对偏移。 |

AEC3 的 16 kHz 分频带记录与 32 kHz render-pre、48 kHz mixer 属于不同阶段。跨阶段需要按实际分频、合频、采样率转换和通道格式对齐。现有资料无法复核转换后的同次 PCM，因而无法判定参考与播放是否一致。APM 的单调调用时标与 mixer 的缓冲时标均不提供 DAC／ADC 物理对齐证明。

两份 48 kHz 单声道的 15 秒 WAV 分别取自 SDK 输入 mixer 和 capture-post，属于麦克风采集链。AEC3 的四条 `DELAY` 块记录带欠载标志，记录的是 AEC3 所见的缓冲状态。缺少同次播放侧记录，跨边界的首处分歧仍未知。按证据门槛停在 `EVIDENCE_INSUFFICIENT`，数字交接疑点保持开放。

## 代码测点

- [AEC3 trace 样本区间及 PCM 定义](https://github.com/JerryYork3516/Eterna_Aftelle/blob/4e468e96ef4662dad0a98783b379d897af5a8610/tools/livekit_aec3_probe/observation/TRACE_CONTRACT.md#L22)
- [mixer tap 遍历样本并只保存计数和首末时标](https://github.com/JerryYork3516/Eterna_Aftelle/blob/4e468e96ef4662dad0a98783b379d897af5a8610/tools/livekit_aec3_probe/DeviceProbe.mm#L229)
- [实验归档接收的 mixer 汇总字段](https://github.com/JerryYork3516/Eterna_Aftelle/blob/4e468e96ef4662dad0a98783b379d897af5a8610/apps/macos/Aftelle/NativeVoiceLiveKitLab.swift#L165)
- 固定原生修订 `7c1a802ab4e0d74f28ee997678346b3e753ef42a` 的 `modules/audio_device/audio_device_buffer.cc:346` 调用 `NeedMorePlayData`，`modules/audio_device/audio_engine_device.mm:2556` 的 Source 回调用 `FineAudioBuffer` 填充实际输出。

```ini
REFERENCE_PLAYOUT_CONSISTENCY = EVIDENCE_INSUFFICIENT
STAGE7_FORBIDDEN_CHECKLIST = PASS
Formal_Test3 = BLOCKED
Test3.execution_authorized = false
DEVICE_RUNS_THIS_TASK = 0
ROOM_CONNECTIONS_THIS_TASK = 0
```

本次核查只读，仓库交付仅此报告。Runtime API、DR schema、生产语音链、平台 target 和 Stage 8 均未涉及。原始音频、trace 和诊断留在本机。
