# Stage 7.5.11 · LiveKitWebRTC AEC3 预检收口

2026-11-29，基线 `3f40c410672dda1145d4840e6091aa26be67eb08`。独立 DEBUG 同帧窗保留待机。首次 15 秒双讲需要另一次明确授权。[上轮只读预检报告](Stage_7_5_11_LiveKit_AEC3_UI_preflight_2026-11-29.md)

## 权限闭环

同一签名 DEBUG App 的两个按钮分别申请麦克风权限及刷新预检。申请入口仅在用户点击后派生已打包的同一个签名 probe，通过 stdin 管道提交权限专用确认行及 EOF。这个命令只在系统状态为未决定时调用 AVFoundation 的麦克风权限申请 API，完成后重新读取权限。窗口随后再派生同一助手执行只读预检。真实设备入口使用同一父 App 和助手映像，重查自身有效 TCC 状态，且要求独立的录音确认行、运行 UUID、现场预检及单次设备授权启动参数。两种确认行互不认可。授权入口不创建 Factory、ADM 或音频图。

最终签名待机窗首次回读为 `preflight_mic=not_determined`、`preflight_resident=missing`。用户在该窗主动完成 macOS 麦克风授权并选择固定原幅居民 WAV。窗口先记录 `livekit_ui_permission_result=authorized`，随后由同一包内签名助手重新读回 `preflight_mic=authorized`。选中素材后的完整只读刷新同时记录 `preflight_resident=ready`、`preflight_route=ready`、`preflight_mic_mode=standard`、`preflight_storage=ready` 和 `preflight_apm=verified_stopped`。该读回确认同一 DEBUG 窗口的有效授权，用于首次 15 秒试验准入。窗口仍以无设备运行授权的待机参数启动，尚未观察到试验阶段事件。真实设备试验须另行授权。

## 现场冻结条件

| 项目 | 核验结果 |
| --- | --- |
| 输出音量 | 只对已确认是系统默认输出的 Mac mini 内置扬声器写入一次虚拟主音量 0.5986，返回 0。实际由 37.5000030% 调至 59.8599970%，按冻结规则为 59.86%。 |
| 输入音量和默认路由 | TinyUSB 输入前后读数均为 60.4938269%，按冻结规则为 60.49%。两端仍为 TinyUSB 和 Mac mini 内置扬声器。 |
| 模式和素材 | 只读返回 Standard。固定居民 WAV 的 SHA-256 `774e450ce1ff92402051f89ae4fcd537d74367deff9c2f92670ba0f6637d47ea` 和 PCM16 单声道 24 kHz 解码通过。 |
| 固定库和本机存储 | 仍为 LiveKitWebRTC `150.7871.08`，发布 ZIP SHA-256 `008dbf8187843ab708afa44b65b8041d8ce8da99e530608cd85aa6ea3551529a`；实际签名助手 SHA-256 为 `012bf49e65a3f72f95a87d5810f5f192cc437f1465c818ed590a53583d477b58`，签名框架映像 SHA-256 为 `590d45386438a208b6bd182fb9dd882e5cc5e53282951221176f62d2b6107931`。助手通过载入映像校验后返回预检。本机原私有归档路径和助手输出目录探测通过。预检未创建录音。 |
| APM 和 Apple VP | 无流时读回独立软件 APM 的配置。真实 Factory 的 APM、Apple VP、实际设备路由、协商格式和音频回调的证据只有获准运行后才采集。 |

## 技术记录随 WAV 保存

Swift 子进程适配器在同一运行中有界并发读取 stdout、stderr，等待进程退出及两端 EOF。只保留已知数值、枚举和静态失败原因。未知或超限输出只计入脱敏行数。JSON 不保留原始 stderr、任意路径、设备序列号或逐帧日志。

同帧导出的技术 JSON 包含 LiveKit 子记录。成功记录绑定运行 UUID 和助手回显、助手及实际加载框架文件的 SHA-256、素材 SHA-256、WAV SHA-256。技术事实包含试验启动前后原生 APM、VP 读回、设备路线和采放格式、供帧计数、mixer 时标、录音校验及停止和释放结果。失败或取消保留可用的阶段、退出状态、已知失败原因和安全收束后的部分技术事实。失格 WAV 不交付给窗口保存。默认保存仍需用户点原有 Save，结果仅留本机。

## 验收与边界

- Debug 实验窗构建和签名校验通过。Swift 6 严格编译及模拟回归通过，覆盖权限确认与录音确认分离、证据 UUID 和摘要、成功、失败、提前取消、stderr 脱敏、退出和停机见证。
- 固定版禁网 native 自检及 manual 回归通过。错误权限握手拒绝，无权限弹窗、无设备尝试。通过合成替身核验权限拒绝回读，与现场 TCC 结果分开记载。
- Release 构建、Release Route Guard 和产物隔离检查通过。旧 Native Voice Guard 仍在冻结白名单断言处失败。上一轮同帧套件的 SDK 27 弃用告警失败不纳入本轮修复。
- Stage 7 Forbidden Checklist `PASS`。变更范围仅为原 DEBUG 窗口、独立助手及适配与测试和本报告。未触及六条红线。未改生产语音链、Runtime、Provider、DR schema、AEC3 增益和采放拓扑。本轮真实设备运行 0 次。

```ini
LIVEKIT_AEC3_EXPERIMENT_UI = STANDBY_OPEN_SIMULATION_PASS
LIVEKIT_AEC3_PREFLIGHT = PASS_READY_FOR_TRIAL_AUTHORIZATION
LIVEKIT_AEC3_HARDWARE = NOT_RUN
LIVEKIT_AEC3_ACOUSTIC = NOT_RUN
LIVEKIT_AFTELLE_ADOPTION = BLOCKED
Formal_Test3 = BLOCKED
Test3.execution_authorized = false
DEVICE_RUNS_THIS_TASK = 0
```
