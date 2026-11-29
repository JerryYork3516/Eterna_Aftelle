# Stage 7.5.11 · 实机数字参考与播放交接核查

2026-11-29 · 试次 8D85E0D5 · 代码基线 `baec36d3f086d9d03fd0e497e9678a92dabab50b`

原试次在独立 DEBUG 窗口执行一次 15 秒真人双讲。本轮只复用其归档做数字复算。运行身份、签名辅助程序和 framework 两个摘要、两份 WAV、AEC3 trace、三点侧录及固定居民素材摘要均匹配。窗口记录独讲、双讲、恢复、安静、停止五个阶段，辅助进程正常退出且报告 ADM 释放和回调排空。

## 冻结条件

使用 LiveKitWebRTC `150.7871.08` 和 WebRTC `7c1a802ab4e0d74f28ee997678346b3e753ef42a`。实机读回 AEC3 启用，Apple VP 关闭，独立 NS、GC1、GC2 和额外 HPF 关闭。TinyUSB 输入 60.49%，Mac mini 内置扬声器输出 59.86%，Standard Mic Mode。预检时扬声器从 50.00% 恢复到冻结值，复查通过后由用户在窗口授权并主动启动。居民 WAV 为固定原幅资产，24 kHz 单声道，原文件开头含 1 秒静音。

## 覆盖、格式与时标

| 测点 | 实际格式 | 区间与关联 |
| --- | --- | --- |
| AEC3 反向参考 | FloatS16，每频带 16 kHz | 1,511 个 10 ms 调用，3,020 条频带记录。epoch 4 两个调用，epoch 5 共 1,509 个调用。每个调用有且只有一个 Transport 关联，无缺失、重复或越界。 |
| Transport 返回 | 48 kHz 单声道 Int16 | 1,511 次，共 725,280 帧。全部关联有效 Source 回调并晚于该回调进入时刻。 |
| Source 实际交付 | 48 kHz 单声道 Int16 | 1,416 个 512 帧块，共 724,992 帧。sample time 从零连续。 |
| 下游 main mixer | 48 kHz 单声道 Float32 | 125 个块，共 720,000 帧。sample time 从零连续。物理路由另报告 48 kHz 双声道。 |

Source 与 mixer 的第一帧图 host tick 一致。按相同的图样本坐标核对 125 个 mixer 边界，32 个与 Source 块的起点精确相交，其余以包围该坐标的两条 Source 图时标线性插值。mixer 与 Source 的图时标残差为 −0.20 至 +2.46 µs，首末为 0.00、−0.04 µs。未见随时间积累的相对偏移。共同图覆盖为连续的 `[0, 720000)`，首帧图时标在试次计时锚点后 5.67 ms。居民非零交付全在覆盖中，区间为 `[192978, 372813)`。Source 的 4,992 帧额外尾段全静音，Transport 最后 288 帧留在 SDK 队列，亦全静音。

## 内容比对

- 用固定 SDK、已核验原幅 WAV 和现有 `ResampleFixture` 在内存复算。在以 0 起计的编号 301 启用供数时，校准重放的 AEC3 参考首次非零在编号 400，实机参考在编号 401。两者相差一块，由参考侧单独锁定启用块为 302。重新生成的全部 3,020 条频带记录和 483,200 个 FloatS16 样本与实机参考严格一致。
- 锁定参考并完成其逐样本核对后，脚本才读取实机三点侧录。在同一个 302 块条件下，固定 SDK 的分帧、分频、32→48 kHz 回写及量化复算出 725,280 个 Int16 样本，与实机 Transport 全部匹配。Transport 的起点、偏移、增益和时间伸缩参数均未独立拟合。用于初始化与排空 APM 的合成采集为静音，复算不用于评价声学输出。
- Transport 返回与 Source 交付按共同累计样本区间核对，共 724,992 帧，差值为零。
- Source 与 mixer 按相同的图样本坐标核对。源 Int16 转成 Float32 时除以 32,768，共同 720,000 帧的差值为零。

本次数字参考与播放交接一致，可关闭该段疑点。在共同覆盖中未定位到漏帧、重复、错序、内容不一致或渐增时差。该结论限于本次测到的数字边界，历史 E3513EB3 保持证据不足。物理 DAC／ADC 时钟尚未验证，`PHYSICAL_CLOCK_ALIGNMENT = UNKNOWN` 仅表示这项证据缺失。声学表现继续待核验。

## 近端参照

两份麦克风 WAV 均完整保存。用户确认该次手机未录音，因此缺少独立的近端在场及时序证据。本轮保留真人受损和居民残留是否重现为待核验，不沿用历史听感结论。现有 trace 保存线性候选 E、实际 E/Y 选路和抑制器前后样本，残余回声估计与数值增益未记录。

```ini
REFERENCE_PLAYOUT_DIGITAL = CONSISTENT_FOR_RUN
E3513EB3_REFERENCE_PLAYOUT_CONSISTENCY = EVIDENCE_INSUFFICIENT
INDEPENDENT_NEAR_REFERENCE = NOT_RECORDED
ACOUSTIC_REPRODUCTION = UNVERIFIED
PHYSICAL_CLOCK_ALIGNMENT = UNKNOWN
LIVEKIT_AEC3_ACOUSTIC = NOT_ESTABLISHED
LIVEKIT_AFTELLE_ADOPTION = BLOCKED
AEC_ROOT_CAUSE = UNKNOWN
CLOCK_ROOT_CAUSE = UNKNOWN
SQ_M1 = OPEN
Formal_Test3 = BLOCKED
Test3.execution_authorized = false
CAPTURE_DEVICE_RUNS = 1
DEVICE_RUNS_THIS_DELIVERY = 0
ROOM_CONNECTIONS_THIS_TASK = 0
STAGE7_FORBIDDEN_CHECKLIST = PASS
```

## 复现

使用 arm64 macOS、已完成同步及观测构建的固定 SDK 缓存，以及本机原试次目录和原幅 WAV。从仓库根目录运行以下命令，三项输入均为绝对路径。脚本在新建的私有目录重链测试框架并运行两次显式禁网的内存重放，ADM 保持停止。

```bash
results=$(mktemp -d)
bash tools/livekit_aec3_probe/observation/playout/device_replay/run.sh \
  "$sdk_cache" "$results" "$run_dir" "$resident_wav"
```

[离线复算入口](../../../tools/livekit_aec3_probe/observation/playout/device_replay/run.sh) · [结构化结果摘要](../../../tools/livekit_aec3_probe/observation/playout/device_replay/evidence_8D85E0D5.json)

原始录音、trace、三点 PCM 和生成的复算数据留在本机。仓库交付仅新增报告、复算脚本和脱敏摘要。代码改动仅位于独立离线工具，生产语音链、Runtime API、DR schema、平台 target 和 Stage 8 均未涉及。
