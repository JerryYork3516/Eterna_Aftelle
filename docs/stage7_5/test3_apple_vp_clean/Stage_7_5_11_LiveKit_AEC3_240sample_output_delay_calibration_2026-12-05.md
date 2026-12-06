# Stage 7.5.11 · 单扬声器播放端 240 样本延迟标定

2026-12-05 · 一次获授权的 Mac mini／TinyUSB 纯居民标定

**离线分流与纯居民物理测量均通过。** 该试验验证在同一扬声器播放链内注入的已知延迟。未改变摆位或物理声路，未运行真人双讲或 202 ms 检测验收。

## 离线分流

原居民素材按原幅度重采样到 48 kHz。四段采用原样／延迟／原样／延迟。播放样本编号从零计，均在样本 115200 处记录对照事件。延迟段从该位置开始读取早 240 个样本的原素材，延迟段和原样段最终都交付 228304 帧。离线与实机输出回调保存的波形逐字节相等。现有冻结影子检测脚本对前置参考的 74 次读取在四段中完全相同，包含样本前缀及供数顺序。本机标定期间只收集波形及时间戳。

## 纯居民物理校准

默认音频设备设置保持原样，探针显式绑定 Mac mini 48 kHz 扬声器及 TinyUSB 16 kHz 单声道输入。全部四段输出及连续 399360 个输入样本（24.960 s）封存。数字事件落点以交付缓冲的帧索引及原始时标重建，时标不当作物理出声起点。

| 对照 | TinyUSB 测得的时延变化 |
| --- | ---: |
| 第一对 原样／延迟 | 5.00 ms |
| 第二对 原样／延迟 | 5.00 ms |
| 两段原样互比 | 0.00 ms |

按试跑前冻结规则，使用事件前后各两个固定窗，同条件麦克风波形互相关。通过条件为两组净变化均在 5.0 ± 0.5 ms，原样互比在 ±0.5 ms，并满足相干峰及窗间稳定条件。事件附近的转折不计入延迟估计。

实际设备运行 1 次，真人双讲 0 次，停用校准 0 次。旧检测器、阈值和生产链未改，工作树干净。Stage 7 越界检查 PASS。正式 Test3 维持 BLOCKED。原始录音及逐块时标留本机。

## 离线复算

[复算脚本](../../../tools/livekit_aec3_probe/lifecycle/verify_speaker_delay_calibration.py)只读本机录证。`CALIBRATION_RECORD` 指向本次已归档的 48 kHz 原始参考、离线分流记录与设备轨；`FROZEN_MODEL` 指向先前冻结的校准模型及其拟合、验证配对目录。从仓库根目录运行，复算文件写到新建私有目录。

```sh
umask 077
work=$(mktemp -d)
ln -s "$CALIBRATION_RECORD/reference48000.f32" "$work/reference48000.f32"
ln -s "$CALIBRATION_RECORD/offline" "$work/offline"
ln -s "$CALIBRATION_RECORD/device" "$work/device"
probe=tools/livekit_aec3_probe/lifecycle
python3 -B "$probe/verify_speaker_delay_calibration.py" "$work" offline "$FROZEN_MODEL"
python3 -B "$probe/verify_speaker_delay_calibration.py" "$work" device
shasum -a 256 "$work/offline-verification.json" "$work/device-verification.json"
```

离线分流复算摘要 `e8ef62978c30b6c88bdfb9a0f315a8d8a27b952900508a3f9ad3ff70cc3fa76f`，设备录证复算摘要 `b07d23dd453e35ebd62261c69bbf2c76b8987c03e66979fd02a988d1e3d677bb`。归档复算与原结果逐字节一致。后续旧检测器结果单独见[纯居民离线回放](Stage_7_5_11_LiveKit_AEC3_resident_only_shadow_replay_2026-12-06.md)。
