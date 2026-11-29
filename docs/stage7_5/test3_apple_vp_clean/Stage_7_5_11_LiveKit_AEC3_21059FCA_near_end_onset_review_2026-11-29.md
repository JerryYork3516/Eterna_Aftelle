# Stage 7.5.11 · 21059FCA 同次双讲起音复核

2026-11-29 · 试次 `21059FCA` · LiveKitWebRTC `150.7871.08` · WebRTC `7c1a802ab4e0d74f28ee997678346b3e753ef42a`

居民出声后，Mac 处理后混合录音有约 80 ms 接近静音，trace 将这段损失定位到 AEC3 内部抑制。对照窗的 20 个完整块均选用采集 `Y`。修正居民参考搜索后，手机模板在该窗与实际播放有强相关。真人声音的独立衰减、字词是否丢失和此次抑制的触发原因仍待核验。

## 试次与录证

原 15 秒补证由用户在独立 DEBUG 窗口手动启动。App、签名助手和加载框架的摘要与 `8D85E0D5` 一致。冻结原幅居民素材、TinyUSB 输入 60.49%、Mac mini 内置扬声器输出 59.86% 和 Standard Mic Mode 均按原条件。诊断确认软件 AEC3 开启，Apple VP、独立 NS、GC1、GC2 和额外 HPF 关闭。五个阶段均完成，助手退出为 0，ADM 停止、释放和回调排空均有见证。 [上一试次及构建基线](Stage_7_5_11_LiveKit_AEC3_8D85E0D5_reference_playout_review_2026-11-29.md)

两份 Mac WAV 各为 48 kHz 单声道 PCM16、720,000 样本。通过运行 UUID、助手回显和存档摘要绑定两份 WAV、AEC3 trace 和播放 trace。AEC3 capture epoch 5 中，`capture-post` 从 16 kHz 等价坐标样本 96 起，按原有量化转换后的 PCM 与整个处理后 WAV 逐样本一致。`pre-post-filter`、`capture-post` 前后记录相等。

手机由操作者在启动前开始录音。按 48 kHz 单声道解码，并与 Mac 一起重采样到 16 kHz 分析。300–1,400 Hz 四阶 Butterworth 双向带通后，居民播放前 0.30–3.70 秒与播放后 8.15–10.80 秒在手机录音中各自做去均值、能量归一化的波形匹配。两处最佳相对时差为 4.476063、4.476250 秒，绝对相关分别为 0.874、0.840，排除峰值附近 ±25 ms 的错位负控分别为 0.158、0.245。用两点插值映射手机坐标。trace 入口相对 Mac 处理前晚 2.375 ms，处理后 WAV 相对处理前晚 1.146 ms。手机是同次独立采集，也拾取室内播放。电平变化在 Mac 和 trace 上计算。

## 起音对照

事后选定的 80 ms 窗覆盖居民首个非零样本之后约 118–198 ms。下表使用各文件自己的时间原点。抑制后 PCM 按 trace `detail` 中的源区间配对，该区间比执行抑制的块早 4 ms。

| 测点 | 时间（秒） |
| --- | --- |
| 手机，解码后 | 8.618–8.698 |
| Mac 处理前 | 4.142–4.222 |
| Mac 处理后 | 4.143–4.223 |
| AEC3 capture trace | 4.144–4.224 |

- **播放前对照。** 居民出声前，trace 3.84–4.02 秒的 300–1,400 Hz 抑制器输入和输出均约 −18.4 dBFS。mixer 首个非零居民样本在 Mac 处理前坐标约 4.024 秒。
- **录音变化。** 80 ms 窗内，Mac 全频混合 PCM RMS 从 −10.66 降至 −64.82 dBFS，下降 54.16 dB。
- **手机模板投影。** 分别用播放前、播放后独讲拟合两个 129 抽头岭回归映射，将已对齐的手机模板投影到同段 AEC3 入口及后续测点。拟合窗与 80 ms 对照窗分开，正则系数为 Gram 矩阵平均对角元素的 0.002 倍。在 150–5,200 Hz，两个预测与入口的相关为 0.782、0.797。把预测分别错移 ±80 至 ±500 ms（20 ms 步进），最大绝对相关为 0.539、0.568。反转负控最高 0.080。抑制器前后，与手机模板相关的分量投影分别下降 61.60、61.47 dB。300–1,400 Hz 的交叉检查分别下降 61.39、61.15 dB。这些数值只描述该窗和所列频带内的模板相关分量。
- **内部边界。** 对照窗的 20 个完整 4 ms 块均选择 `Y`，且抑制入口 PCM 与 `Y` 相等。线性候选 `E` 保留在 trace 中。按输出对应的源区间配准后，混合 PCM 的损失已在 `ApplyGain` 后记录中出现，最后的 WAV 保留该损失。 [记录 ABI](../../../tools/livekit_aec3_probe/observation/Trace.h) · [ApplyGain 观测位置](../../../tools/livekit_aec3_probe/observation/webrtc-7c1a802.patch)

### 修正后的居民参考对照

保持手机拟合、80 ms 窗和频带，单独重算实际 mixer PCM 对照。偏移定义为「播放参考时间 − 采集时间」，回声晚于播放时应在负偏移取到对应参考。复算前固定搜索范围为 ±500 ms，按绝对归一化相关取峰。

| 频带（Hz） | 独讲拟合 | 原区间峰值 | ±500 ms 峰值 | 峰值偏移（ms） |
| --- | --- | ---: | ---: | ---: |
| 300–1,400 | 播放前 | 0.385718 | 0.897789 | −82.6250 |
| 300–1,400 | 播放后 | 0.382938 | 0.904425 | −82.5625 |
| 150–5,200 | 播放前 | 0.197587 | 0.871887 | −82.6250 |
| 150–5,200 | 播放后 | 0.193726 | 0.868936 | −82.5625 |

四组峰均落在原 −40 至 +180 ms 区间以外，并集中在约 −82.6 ms。原报告的 0.198 只覆盖旧区间。扩窗结果表明目标窗的手机模板与较早的居民播放样本存在显著关联，现有投影无法分离真人和居民的贡献。混合信号的损失边界仍可从实际选路和抑制前后 PCM 核对。这里的峰值偏移属于录证坐标，物理传播时延和设备时钟对齐仍待核验。

## 播放时序与下一步审核

Transport 与 AEC3 参考可按 epoch 和样本区间逐块对应。Transport 返回的 PCM 与 Source 交付逐样本匹配。将 Source 投到实际图 sample time 后，48 kHz Int16 除以 32,768 得到的 Float32 与 mixer 的 720,000 帧一致。启动静音期在 Source 的图坐标 `[512, 1708)` 有 1,196 帧（24.92 ms）缺口，mixer 在该段为零。该缺口早于居民出声。现有证据未建立其与人声压低的因果关系，图时标证据覆盖截至 mixer。

trace 坐标 4.05–4.07 秒已出现明显抑制，当时 300–1,400 Hz 从 −27.94 降至 −73.71 dBFS。4.168 秒记录内部 delay 跳到 24 块，晚于先前的明显压低。定量主窗 4.144–4.224 秒跨过这次更新。此前的对齐状态和缓冲历史，以及更新对主窗后半段的影响仍待核验。现有 trace 覆盖 E/Y、真实抑制输入、实际参考及抑制输出，缺少近端判定、残余回声估计和逐频带增益。

下一阶段是固定版原样离线重放。按观测契约在对应的原生边界复注 PCM，保留全部前置历史、epoch、频带和参考实际消费顺序。当前脚本的采集分析只保留主采集 epoch 的第 0 频带，适用于本报告的统计。先核对参考队列、E/Y、线性候选 E、delay／重置事件及抑制输出，确认复现后再按块观测近端判定和退出原因、实际残余回声估计及频带增益。重放存在分歧时，先定位首处差异和缺失状态，触发归因暂停。 [原生观测契约](../../../tools/livekit_aec3_probe/observation/TRACE_CONTRACT.md)

## 离线复算

使用本机保存的试次目录、同次手机录音和经核验的原幅居民 WAV。脚本只读原始输入，手机解码在内存中进行，stdout 是数值摘要。复算环境为 Python 3.9.6、NumPy 2.0.2、SciPy 1.13.1、FFmpeg 8.1.2。

```bash
python3 -B tools/livekit_aec3_probe/observation/verify_21059fca_onset.py \
  "$run_dir" "$phone_recording" "$resident_wav"
```

[离线复算脚本](../../../tools/livekit_aec3_probe/observation/verify_21059fca_onset.py)

方向校验使用固定随机种子 21059 生成 6 秒参考，把它延后 100 ms 作为合成采集。原范围只找到 +158.188 ms、绝对相关 0.128231 的错峰。修正范围命中 −100.000 ms、相关 1.000000。用同次真实材料对照修正前后输出，除居民参考峰值与新增偏移字段外，计数、对齐区间、播放见证、选路及衰减投影在 `1e-8` 数值容差内一致。

原始手机录音、Mac WAV、诊断 JSON 和 trace 均留在本机。本次交付仅包含报告和离线脚本。

```ini
INDEPENDENT_NEAR_REFERENCE = SAME_RUN_ALIGNED
ONSET_ATTENUATION = REPRODUCED_FOR_RUN
ONSET_LOSS_BOUNDARY = AEC3_SUPPRESSION
RESIDENT_REFERENCE_ASSOCIATION = STRONG
NEAR_END_ONLY_ATTENUATION = UNRESOLVED
SUPPRESSION_TRIGGER = UNKNOWN
PHYSICAL_CLOCK_ALIGNMENT = UNKNOWN
AEC_ROOT_CAUSE = UNKNOWN
CLOCK_ROOT_CAUSE = UNKNOWN
LIVEKIT_AFTELLE_ADOPTION = BLOCKED
SQ_M1 = OPEN
Formal_Test3 = BLOCKED
Test3.execution_authorized = false
CAPTURE_DEVICE_RUNS = 1
DEVICE_RUNS_THIS_DELIVERY = 0
STAGE7_FORBIDDEN_CHECKLIST = PASS
```
