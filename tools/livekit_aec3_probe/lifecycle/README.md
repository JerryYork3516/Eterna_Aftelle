# LiveKit AEC3 校准生命周期离线重放

从 Eterna_Aftelle 工作树根目录运行。使用 macOS arm64、Python、NumPy 和 SciPy，沿用固定版 SDK 的本机 Ninja 构建缓存。需要上一轮保留的重建短启动夹具目录及独立校准实验目录，两者只读。

- `ABLATION` 提供 `capture.f32`、`dry.f32`、`echo.f32`、`render.f32`、`order.u32` 和原生对照 `a-result`。入口核对五份固定输入摘要。
- `CALIBRATION` 提供已审核的 `LiveKitWebRTC.framework`、`replay.cc`、`build_commands.json`、训练与独立纯居民验证对、模型及连续校准的 `calibrated` 对照。对应框架、模型和训练配对输入按摘要核对。原版实验使用归档编译和链接参数，缓存迁移后须可解析其中的编译器及本机 SDK 路径。
- `WEBRTC_AEC3_CACHE_ROOT` 指向用于上一轮固定版构建的本机缓存。生成的 C++、可执行文件、PCM、JSON 和 trace 存在新建私有目录。

```sh
probe=tools/livekit_aec3_probe/lifecycle
work="$(mktemp -d)"
python3 -B "$probe/build_runner.py" Debug "$CALIBRATION" "$work"
python3 -B "$probe/run_lifecycle.py" Debug "$ABLATION" "$CALIBRATION" "$work"
python3 -B "$probe/score_lifecycle.py" "$ABLATION" "$CALIBRATION" "$work"
python3 -B -m unittest discover -s "$probe" -p 'test_*.py' -v
bash tools/livekit_aec3_probe/observation/test_trace.sh
```

实验只在 DEBUG 入口使用两条设备无关的原生 APM 见证。构建脚本从前一轮固定版本地 runner 派生逐事件的管道驱动。每提交一个采集帧，校准分支和原生分支的实测 PCM 进入同一个离线路由选择。校准失效时先释放校准进程及其中的提前对齐和 FIR，再取原生输出。取消测试使用同一个停用入口。两个实验入口遇到 Release 配置在编译或创建目录前退出。

检测器按因果样本前缀估计参考偏移。模型准入和分支选择只接触模型摘要及当时存在的麦克风、播放参考数据。变化时刻和干声只由夹具生成器与评分器读取。状态日志记录实际输出的原生帧、原生延迟变化、误停、两个时延和独立复跑。本报告保留稳定声路误停的失败，检测器参数及原评分门槛保持冻结。

[脱敏实验报告](../../../docs/stage7_5/test3_apple_vp_clean/Stage_7_5_11_LiveKit_AEC3_calibration_lifecycle_review_2026-12-04.md)
