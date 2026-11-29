# AEC3 内部观测离线对照

在 arm64 macOS 上用 `build_fixed_sdk.sh` 准备固定源码的 `baseline` 和 `observed` framework。发布版输入取固定 `150.7871.08` ZIP 的 `macos-arm64_x86_64` 目录。以下命令从仓库根目录执行。`${runs}` 是已存在的本机私有目录，各次运行使用新建的子目录。

```bash
driver=tools/livekit_aec3_probe/observation/observe_offline.py
python3 "$driver" run "$published/LiveKitWebRTC.framework" "$runs/published" --kind published
python3 "$driver" run "$published/LiveKitWebRTC.framework" "$runs/repeat" --kind published
python3 "$driver" run "$build_root/baseline/LiveKitWebRTC.framework" "$runs/baseline" \
  --kind rebuilt --provenance "$build_root/baseline/build-manifest.txt"
python3 "$driver" run "$build_root/observed/LiveKitWebRTC.framework" "$runs/observed-off" \
  --kind rebuilt --provenance "$build_root/observed/build-manifest.txt"
python3 "$driver" run "$build_root/observed/LiveKitWebRTC.framework" "$runs/observed-on" \
  --kind rebuilt --provenance "$build_root/observed/build-manifest.txt" --observe

python3 "$driver" compare repeat "$runs/published" "$runs/repeat"
python3 "$driver" compare cross-build "$runs/published" "$runs/baseline"
python3 "$driver" compare baseline-observation "$runs/baseline" "$runs/observed-on"
python3 "$driver" compare observation "$runs/observed-off" "$runs/observed-on"
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover \
  -s tools/livekit_aec3_probe/observation -p 'test_observe_offline.py'
```

## 输入与比较门槛

- 每个分支在单独进程创建 Factory、ADM 和 APM。固定 150 ms 静音预热，供数顺序沿用 SDK manual render thread 的先拉取 render 后交付 capture。合成麦克风流为 48 kHz、单声道 PCM16。居民替代信号来自固定整数 LCG 种子 `0xe9934e21`，从 24 kHz 适配到回调实际采样率。近端替代信号由确定性整数波形组成。人工回声由固定 70 ms 和约 92.85 ms 两个延迟和衰减抽头混入采集。
- `matched` 和 `shifted` 使用相同采集输入。后者把送入 `render-pre` 的参考额外推迟 300 ms。捕获 6.30 秒，报告的 RMS 窗依次覆盖近端独讲 0.35–0.85 秒、远端独讲 1.35–2.65 秒、双讲 3.20–4.70 秒和恢复 5.70–6.00 秒。RMS 衡量整段处理输出，比较错位敏感性。
- Capture-post 保存 48 kHz、单声道 little-endian Float32。样本幅值沿用 SDK 的 FloatS16 单位。同一框架二进制的重复执行和观测开关对照要求浮点字节完全一致。跨构建对照事先固定全样本最大绝对误差 1.0 FloatS16，等价于一档 PCM16 量化步长。超过门槛即失败。`result.json` 记录源码夹具摘要、实际加载框架摘要、构建清单、编译参数和显式 field-trial 覆盖列表。运行进程禁网。
- 配置拒绝和图创建回滚均验证设备未启动或图已释放。早停用例验证 `stopRecording`、已验证的图释放和收尾计数稳定。开启内部观测的用例同时验证 SDK 观测缓冲在停止后脱离。取消和失败分支不导出完整试次。

## 逐块证据

Trace 文件开头为四个 little-endian `uint32_t`，依次记录 ABI、单条记录大小、采集 lane 条数和 render lane 条数。其后按 lane 顺序紧接 `Trace.h` 中的定长记录。每次图初始化的 epoch 单独编号，`sample_begin/end` 为该 epoch 的半开 16 kHz 逻辑样本区间。非零 `host_ns` 记录相应 SDK 调用时刻，可辅助关联调用和样本序列。FFT 保存实部后接虚部，包含相邻两个 4 ms 块。抑制后块的 `detail` 保存 overlap-add 对应的源区间起点。重新分帧产生的初始填充单独通过偏移和逐样本拼接校验。

验收脚本把 native capture-post 记录与独立 Objective-C 回调的 Float32 输出逐样本核对，检查 10 ms 和内部 4 ms 区间及部分块拼接，并核对所选 E/Y 对应的时域输入、FFT、处理结果、实际 render 和延迟事件。若 post-filter 缺席，相邻测点必须保持样本一致。取消等异常样本留在本机临时目录。
