# 固定版 AEC3 观测接口

此补丁适用于 `7c1a802ab4e0d74f28ee997678346b3e753ef42a` 的隔离 SDK 构建。应用 `webrtc-7c1a802.patch` 时，将 `Trace.h` 和 `TraceInternal.h` 分别复制到源码目录的 `modules/audio_processing/aec3/aftelle_trace.h` 和 `modules/audio_processing/aec3/aftelle_trace_internal.h`。预编译原包和同版本未加观测的基线都沿用原始构建输入。

探针提供两块不重叠的预分配记录数组，按 `Trace.h` 设置容量和 ABI 版本，然后在创建独立 Factory 和 APM 之前从同一个控制线程调用 `AftelleAec3ObservationStart`。首次创建的 APM 成为该会话的唯一观测实例。两项线性输出开关用于该实例的初始化。未启动观测时，初始化使用原有配置。

在设备或无设备图原生停止并排空后，调用 `AftelleAec3ObservationStop`。返回 0 表示当前还有已准入的复制或传错会话，调用方保持数组所有权。返回 1 后可读数组、计数和溢出量。出现 `dropped` 时该运行证据不完整。存储用完时继续原处理，记录器不写文件。两路写入沿用 APM 已持有的锁，准入及关闭使用无锁原子操作。记录器不会调用线性输出 getter。

## 样本区间

样本区间统一以每秒 16,000 个时基样本计数，采用左闭右开。采集和参考分别计数，`epoch` 变化表示 APM 重新初始化。每条记录的 `rate` 和 `count` 标示载荷及其本身的采样率。PCM 为 SDK 的 FloatS16 幅值。

| 记录 | 样本区间与载荷 |
|---|---|
| `CAPTURE_FRAME_INPUT` | AEC3 已完成可选固定采集延迟的输入。每带每通道 160 个样本。 |
| `CAPTURE_BLOCK_INPUT`、`LINEAR_BLOCK` | 线性抵消前的 64 个样本，及线性候选 `E` 低频带同区间的 64 个样本。 |
| `SUPPRESSION_INPUT` | 当前块选中的 `E` 或 `Y` 低频带，由 `SELECTED_E` 区分。仅在实际执行抑制时记录。 |
| `SUPPRESSION_FFT` | 同一次增益调用实际使用的频谱，65 个实部后接 65 个虚部。区间覆盖前块和当前块，`detail` 是当前决策块的起点。 |
| `SUPPRESSION_OUTPUT` | 增益、舒适噪声和抑制器合成后的 64 个样本，区间按提交给输出分帧器的块计。由于抑制器的重叠相加延迟一块，`detail` 给出对应的输入源区间起点。 |
| `LINEAR_FRAME`、`CAPTURE_FRAME_OUTPUT` | 分别是 AEC3 输出的线性低频带帧和处理后分频带帧。两者分帧器开头均有 64 个补零。输出帧区间可和内部提交块拼接，比较抑制输入时还须处理额外的一块合成延迟。 |
| `PRE_POST_FILTER`、`CAPTURE_POST_INPUT`、`CAPTURE_POST_OUTPUT` | 实际全带处理缓冲。分别在可选 post-filter 前、原生 capture-post 前和回调之后复制。标记真实 post-filter、回调、合频带、全带缓冲、NS 和增益控制状态。 |
| `RENDER_FRAME` | render-pre 和可选的参考高通之后、进入 AEC3 参考队列时实际传入的每带每通道 PCM。队列拒绝写入时，同一区间补一条 `RENDER_QUEUE`。 |
| `RENDER_BLOCK`、`ALIGNED_RENDER` | 前者是从队列读出并分块后，实际写入内部延迟缓冲的参考。区间在被接受的参考流上计数。后者是抵消器本次选用的 `GetBlock(0)`，区间按正在处理的采集块计。 |
| `DELAY` | 记录同一采集块的延迟和异常标记。值使用 SDK 的 4 ms 对齐块，`DELAY_VALID` 表示存在内部估计或已收到外部延迟。欠载、溢出、重置、API 时序偏移和时钟漂移以标志区分。 |

`host_ns` 是所属 APM 采集或参考调用的单调时标。内部块沿用所属调用时标，参考队列读出的块沿用本次采集时标。两者都不代表 DAC 或 ADC 的物理时刻。队列拒绝、重置、启动跳过或未应用抑制时，应先按事件核对区间，再进行跨边界比较。阶段间的处理延迟与分频带响应以匹配合成 PCM 校验。

独立生命周期和区间测试可用 `bash tools/livekit_aec3_probe/observation/test_trace.sh` 运行。该测试验证记录布局、预分配上限、同实例绑定、停止关门和 4 ms／10 ms 区间计算。固定 SDK 中真正的调用次序、PCM 拼接一致性和 DSP 等价性由无设备 SDK 对照另行验证。
