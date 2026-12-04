# Stage 7.5.11 · 校准声路变化影子检测 · 离线验收

2026-12-04 · 基线 `b3be06013ec377b7ad27efbcc3de559898749b4c`

## 结论

**`CALIBRATION_SHADOW_PATH_SHIFT = FAIL`。** 两轮复跑中，原误停片段及三个独立合成近端双讲均无误停（0/8）。声路单独增加 5 ms 后，六次对照均漏检（6/6）。两组在 202 ms 内各有一个窗口估到正确的 +5 ms，但后续窗口无法确认。一次估中的时间只计为候选时延。本轮没有最终检测时延，也没有执行停用或回退。

## 冻结条件与判定边界

- 原组读取生命周期实验完全相同的 32 kHz 单声道 `capture.f32`、`render.f32` 和 `order.u32`，校验五份原始夹具 SHA-256。`order.u32` 给出每个 10 ms 采集调用前已交付的播放参考样本。影子计算只使用该前缀，参考来自同一离线重放输入。实际设备播放未验证。
- 使用原冻结校准 FIR 从已交付的播放参考生成名义回声。影子估计使用麦克风与名义回声的互谱，使用四个 DPSS taper，每个 64 ms 确认窗口内得到一份证据。采集与名义回声的时间窗相邻且互不重叠。FIR 计算允许从已交付的历史参考取样，taper 数及相邻频点数不计为确认次数。
- 每窗在 250–750、750–1500、1500–3200 Hz 三带检查相位。入选频点须满足参考功率至少为本窗峰值的 1%，相干度至少 0.80，每带至少三个入选频点。以三带中最弱的相位吻合分数评估 ±8 ms 候选，要求各带的相位吻合分数至少 0.80。名义回声量低、相干证据不足或稳定与位移均有支持时记为 `UNOBSERVABLE`。连续两个独立窗口须都支持绝对位移至少 2 ms，且两窗估计相差不超过 16 样本。上述影子判据在评价目标素材前冻结。旧检测器、旧门槛、AEC3 参数与原评分规则使用原版本。
- B/C 使用三段独立生成的合成近端语音。每对的干声、播放参考、原 FIR、采集与播放顺序均相同，只有 C 的回声支路分别从 3.200、3.221、3.243 s 起延后 160 样本。对每对检查变化前混音逐样本相等、已完成的影子判定一致，并验证评分区间三路各自有能量。干声、干净回声和变化时刻只进入夹具组装或评分。
- 正例门槛为变化后 202 ms 内，有两个完整且位于变化后的证据窗，确认偏移在 +160 样本的 ±16 样本内。时延从变化样本算到采集前缀实际交付并作出判定，单独记录窗口结束样本。误停为稳定组的任何 `INVALID`，以及 C 在变化前判为 `INVALID`。只记录判定，切换次数为零。

## 复跑结果

每行两次独立运行结果相同。下表数值按单次列示。

| 对照 | 原检测器首次失效 | 影子判定 | 首个正确单窗候选 | 最终检测时延 |
| --- | --- | --- | ---: | --- |
| A 原误停 | 2.250 s，−208 样本 | 无误停 | — | — |
| B1 稳定双讲 | 2.320 s，−192 样本 | 无误停 | — | — |
| B2 稳定双讲 | 2.230 s，−256 样本 | 无误停 | — | — |
| B3 稳定双讲 | 3.420 s，−240 样本 | 无误停 | — | — |
| C1 延后 5 ms | 2.320 s，变化前误停 | 漏检 | 200 ms | 无 |
| C2 延后 5 ms | 2.230 s，变化前误停 | 漏检 | 无 | 无 |
| C3 延后 5 ms | 3.300 s，+160 样本 | 漏检 | 87 ms | 无 |

在 202 ms 内，C1 的三份完整变化后窗口依次为相位吻合不足、相干频带不足、+160 样本候选。C2 的两份完整窗口相位吻合均不足。C3 的两份完整窗口先报 +160 样本，下一窗上频带只剩两个合格频点，确认被中断。三组全程都没有两窗连续确认。每行共 93 窗，其中 38 窗参考太弱。剩余 55 窗中，A 和三组稳定双讲仍分别有 43、45、47、45 窗因相干频带不足而无法判断。这个候选的稳定组零误停伴随广泛弃权，不能作为双讲可靠性的通过证据。按冻结停止条件停在本候选，等待审核。

旧误停复算仍然得到同一 JSON 摘要。自动断言复核纯居民四窗均选零、纯真人最多连续三次、原混合与重组均连续四次触发。固定 −208 样本下，四窗参考项与居民项各自均为负，真人项均为正，真人·居民交叉项在 MSE 差中消去。四窗相邻重叠 93.75%，实际分布在 2.240 s、2.250 s 两个采集调用，每次两窗。

## 复现与工程边界

使用 [影子验证脚本](../../../tools/livekit_aec3_probe/lifecycle/shadow_path_shift.py)和[生命周期原始夹具与模型](../../../tools/livekit_aec3_probe/lifecycle/README.md)。本机为 macOS arm64、Python 3、NumPy 2.0.2、SciPy 1.13.1。生成语音只写文件。以下命令从仓库根目录运行，`ABLATION`、`CALIBRATION` 指向已归档的本机目录。

```sh
umask 077
work=$(mktemp -d)
probe=tools/livekit_aec3_probe/lifecycle
/usr/bin/say -v Samantha -r 180 -o "$work/1.aiff" 'Paper boats drift through the quiet harbor while a bicycle rattles past the market.'
/usr/bin/say -v Daniel -r 168 -o "$work/2.aiff" 'Bring three copper bowls to the garden and leave the yellow notebook by the gate.'
/usr/bin/say -v Karen -r 192 -o "$work/3.aiff" 'Seven trains cross the river before sunrise, and the last carriage carries a silver bell.'
for i in 1 2 3; do
  /usr/bin/afconvert -f WAVE -d LEI16@32000 -c 1 "$work/$i.aiff" "$work/$i.wav"
done
python3 -B "$probe/shadow_path_shift.py" Debug "$ABLATION" "$CALIBRATION" "$work" "$work/result.json"
python3 -B "$probe/shadow_path_shift.py" Debug "$ABLATION" "$CALIBRATION" "$work" "$work/repeat.json"
cmp "$work/result.json" "$work/repeat.json"
```

原始三份 WAV 摘要依次为 `aed286463f8e813b2890595976b29471e4cf540b67a8ff74c923aaf364d1cc60`、`2b287713590d866c7a2622a9af6d101040100c4ccb3a608f15693fde77064577`、`8fb859b26ff5003d5d0edbcdd611ee3a9df100f6812108dfbb4b2b704681d450`。系统语音版本可能影响重新合成的字节，独立复跑读取同一组冻结 WAV。沙盒内第一次生成的 WAV 无有效帧，未用于实验，随后通过系统文件渲染生成三个非空且不同的夹具。

两次产出的结果 JSON 逐字节一致，SHA-256 为 `29a174a05c922e77cfe748926c985c6340d24e9ef37cd366faf9a7c561543ca1`。脚本按判定退出码 1。Release 入口拒绝并且未创建输出，旧校准单元测试 5/5 通过。另核对同相参考、+160 样本宽带正控及静音负控。脚本独立读离线 PCM，不运行 LiveKit SDK 或 App，也未重新构建 Release。校准停用执行时延、旧状态清理和真实设备性能本轮 `NOT_RUN`。

Stage 7 越界检查 `PASS`。只增加离线脚本和本报告。设备运行 0。原始 PCM 和逐窗结果留本机。生产语音链、Runtime API、DR schema、平台 target 和阶段边界保持原样。`LIVEKIT_AFTELLE_ADOPTION = BLOCKED`，`Formal Test3 = BLOCKED`，`Test3.execution_authorized = false`。
