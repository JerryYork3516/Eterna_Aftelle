# Stage 7.5.11 · 21059FCA 同次双讲起音复核

2026-11-29 · 试次 `21059FCA` · LiveKitWebRTC `150.7871.08` · WebRTC `7c1a802ab4e0d74f28ee997678346b3e753ef42a`

居民刚出声后，真人仍在讲话。Mac 处理后录音有约 80 ms 接近静音，trace 将这段损失定位到 AEC3 内部抑制。整个对照窗的实际抑制输入均为采集 `Y`。起音压低已在本次重现，具体字词是否丢失和抑制的触发原因仍待核验。

## 试次与录证

原 15 秒补证由用户在独立 DEBUG 窗口手动启动。App、签名助手和加载框架的摘要与 `8D85E0D5` 一致。冻结原幅居民素材、TinyUSB 输入 60.49%、Mac mini 内置扬声器输出 59.86% 和 Standard Mic Mode 均按原条件。诊断确认软件 AEC3 开启，Apple VP、独立 NS、GC1、GC2 和额外 HPF 关闭。五个阶段均完成，助手退出为 0，ADM 停止、释放和回调排空均有见证。 [上一试次及构建基线](Stage_7_5_11_LiveKit_AEC3_8D85E0D5_reference_playout_review_2026-11-29.md)

两份 Mac WAV 各为 48 kHz 单声道 PCM16、720,000 样本。通过运行 UUID、助手回显和存档摘要绑定两份 WAV、AEC3 trace 和播放 trace。AEC3 capture epoch 5 中，`capture-post` 从 16 kHz 等价坐标样本 96 起，按原有量化转换后的 PCM 与整个处理后 WAV 逐样本一致。`pre-post-filter`、`capture-post` 前后记录相等。

手机由操作者在启动前开始录音。按 48 kHz 单声道解码，并与 Mac 一起重采样到 16 kHz 分析。300–1,400 Hz 四阶 Butterworth 双向带通后，居民播放前 0.30–3.70 秒与播放后 8.15–10.80 秒在手机录音中各自做去均值、能量归一化的波形匹配。两处最佳相对时差为 4.476063、4.476250 秒，绝对相关分别为 0.874、0.840，排除峰值附近 ±25 ms 的错位负控分别为 0.158、0.245。用两点插值映射手机坐标。trace 入口相对 Mac 处理前晚 2.375 ms，处理后 WAV 相对处理前晚 1.146 ms。手机用于关联同段人声和声源时序，电平在 Mac 和 trace 上计算。

## 起音对照

事后选定的 80 ms 窗用于定位已观察到的损失。下表使用各文件自己的时间原点。抑制后 PCM 按 trace `detail` 中的源区间配对，该区间比执行抑制的块早 4 ms。

| 测点 | 时间（秒） |
| --- | --- |
| 手机，解码后 | 8.618–8.698 |
| Mac 处理前 | 4.142–4.222 |
| Mac 处理后 | 4.143–4.223 |
| AEC3 capture trace | 4.144–4.224 |

- **播放前对照。** 居民出声前，trace 3.84–4.02 秒的 300–1,400 Hz 抑制器输入和输出均约 −18.4 dBFS。mixer 首个非零居民样本在 Mac 处理前坐标约 4.024 秒。
- **录音变化。** 80 ms 窗内，Mac 全频混合 PCM RMS 从 −10.66 降至 −64.82 dBFS，下降 54.16 dB。
- **人声归属。** 分别用播放前、播放后独讲拟合两个 129 抽头岭回归映射，将已对齐的手机波形投影到同段 AEC3 入口及后续测点。拟合窗与 80 ms 对照窗分开，正则系数为 Gram 矩阵平均对角元素的 0.002 倍。在 150–5,200 Hz，两个预测与入口的相关为 0.782、0.797。把预测分别错移 ±80 至 ±500 ms（20 ms 步进），最大绝对相关为 0.539、0.568。反转负控最高 0.080。在以实际 mixer PCM 为参考、搜索相对偏移 −40 至 +180 ms 的对照中，最大绝对相关为 0.198。两个独讲拟合所得同源分量在抑制器前后下降 61.60、61.47 dB。300–1,400 Hz 的交叉检查分别下降 61.39、61.15 dB。
- **内部边界。** 对照窗的 20 个完整 4 ms 块均选择 `Y`，且抑制入口 PCM 与 `Y` 相等。线性候选 `E` 保留在 trace 中。按输出对应的源区间配准后，损失已在 `ApplyGain` 后记录中出现，最后的 WAV 保留该损失。数值仅覆盖这段相关人声分量和上述频带。 [记录 ABI](../../../tools/livekit_aec3_probe/observation/Trace.h) · [ApplyGain 观测位置](../../../tools/livekit_aec3_probe/observation/webrtc-7c1a802.patch)

## 播放时序与下一步审核

Transport 与 AEC3 参考可按 epoch 和样本区间逐块对应。Transport 返回的 PCM 与 Source 交付逐样本匹配。将 Source 投到实际图 sample time 后，48 kHz Int16 除以 32,768 得到的 Float32 与 mixer 的 720,000 帧一致。启动静音期在 Source 的图坐标 `[512, 1708)` 有 1,196 帧（24.92 ms）缺口，mixer 在该段为零。该缺口早于居民出声。现有证据未建立其与人声压低的因果关系，图时标证据覆盖截至 mixer。

trace 坐标 4.05–4.07 秒已出现明显抑制，当时 300–1,400 Hz 从 −27.94 降至 −73.71 dBFS。4.168 秒才记录内部 delay 跳到 24 块，压低在这次读回变化前已经出现。delay 值属于内部缓冲，物理 DAC／ADC 对齐仍未知。现有 trace 覆盖 E/Y、真实抑制输入、实际参考及抑制输出，近端判定、残余回声估计和逐频带增益未随本次录证保存。

供主控审核的第一步是在固定版本上用本次实际采集与反向参考做原样离线重放，保留此前处理历史、epoch 和块顺序。先以原 trace 的 `Y` 选路、起音压低时刻与幅值核对重放。复现成立后，从 `echo_remover.cc` 的 `ApplyGain` 调用向上追查 4.03–4.224 秒的增益输入，按同一块区间只读观测近端判定、残余回声估计与实际频带增益，并关联 delay 更新。重放若不一致，先找首个分歧及缺失历史。触发归因与后续调参均留待审核。

## 离线复算

使用本机保存的试次目录、同次手机录音和经核验的原幅居民 WAV。脚本只读原始输入，手机解码在内存中进行，stdout 是数值摘要。复算环境为 Python 3.9.6、NumPy 2.0.2、SciPy 1.13.1、FFmpeg 8.1.2。

```bash
python3 -B tools/livekit_aec3_probe/observation/verify_21059fca_onset.py \
  "$run_dir" "$phone_recording" "$resident_wav"
```

[离线复算脚本](../../../tools/livekit_aec3_probe/observation/verify_21059fca_onset.py)

重复复算的区间、计数和选路完全相同，浮点差小于 `1e-8`，报告所列精度一致。以 21 秒合成静音替换手机录音时，脚本在波形对齐检查处拒绝该输入。

原始手机录音、Mac WAV、诊断 JSON 和 trace 均留在本机。本次交付仅包含报告和离线脚本。

```ini
INDEPENDENT_NEAR_REFERENCE = SAME_RUN_ALIGNED
ONSET_ATTENUATION = REPRODUCED_FOR_RUN
ONSET_LOSS_BOUNDARY = AEC3_SUPPRESSION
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
