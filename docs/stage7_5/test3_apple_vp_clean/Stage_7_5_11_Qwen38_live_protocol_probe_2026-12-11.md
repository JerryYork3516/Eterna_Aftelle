# Stage 7.5.11 · Qwen3.8 真实 API 协议探测 · 主控审核

日期 2026-12-11。源码基线 `92d357ab754aebed52eb76d61d03c6c75467f9cb`。复用独立 DEBUG 预检的 WSS 与 `session.update` 生成逻辑。

**最新裁定 `QWEN38_LIVE_PROTOCOL_PROBE = PASS_LIMITED`。** 用户授权重试后，现有账号成功建立一次北京工作空间的 `qwen3.8-omni-flash-realtime` 会话。使用系统测试音色和固定合成 PCM，分别验证了字段回显与实际回复和取消行为。居民专属音色仍为 `NOT_RUN`。联合窗口尚未验收。

## 重试证据

本次读取现有钥匙串成功。只建立一个 WebSocket 会话，服务端回读模型匹配。`session.created` 中两个自动控制字段均为 `true`。同次 `session.updated` 回读 `semantic_vad_ec`、`threshold=0.2`、`silence_duration_ms=800`，且 `create_response` 和 `interrupt_response` 均为 `false`。同时确认回读测试音色及 PCM 输入输出。

| 实际行为 | 同一次会话中的证据 |
| --- | --- |
| 正常提供 VAD，关闭自动回复 | 首段语音触发 `speech_started`、`speech_stopped`、`committed`，输入转写命中计数测试词。从 `committed` 到发 `response.create` 实测 2,903 ms，其间未收到 `response.created` 或音频。观察结论限定于该窗口 |
| 客户端显式生成 | 发送一次 `response.create` 后 273 ms 收到 `response.created`，856 ms 收到首个 `response.audio.delta`。同一响应合计 12 个音频增量，305,380 字节 |
| 生成期间的插话信号 | 首个音频增量之后开始送入第二段合成语音。供数开始 831 ms 后收到同次插话的 `speech_started`。从该事件到主动取消的 465 ms 内，同一响应仍有音频，未看到服务端自行结束 |
| 客户端主动取消 | 独立探针发送一次 `response.cancel`，62 ms 后收到同一响应的 `response.done`，状态 `cancelled`。日志中没有取消命令后的音频增量。插话语音随后仍收到 `speech_stopped`、`committed`，转写命中停止测试词 |
| 音色 | `longanlingxin` 会话回读匹配，并收到该系统测试会话的音频。结果只计为 `SYSTEM_TEST_ONLY`。尚未获得已核验的居民专属音色 ID，未查询或新建音色 |

整个会话可见 `response.created` 和 `response.done` 各一次，无服务端 `error` 事件。以上耗时是客户端事件时标，受网络和探针等待影响。生成和取消由独立探针发出，联合窗口的 Runtime/Orchestration 传播、Audio Host 末级停播和清理及统一认知控制权未参与验证。

重试的原始输入沿用首轮两个合成文件。已核对上行样本区间从零连续，含追加静音首段共 124,027 样本、第二段共 62,516 样本。脱敏事件共 242 条，保留相对时标、事件类型、匿名关联 ID、格式和字节数。重试 `events.redacted.ndjson` SHA-256 `bf1ff4bf554257d56d68cc364b3e66d21ec0d62e3e098be413cb8bef70bc15a9`。重试 `result.redacted.json` SHA-256 `0af5a365bcc6c60624d3dca3299a28c1a12f4e0e78a902cc2903d3d96fb74884`。两个文件与首轮证据分开保留在本机。

## 首轮历史结果

首轮 `QWEN38_LIVE_PROTOCOL_PROBE = BLOCKED_LOCAL_KEYCHAIN`。已找到现有 Qwen 钥匙串条目。无交互读取返回 `OSStatus -25293`，允许系统交互的独立进程随后在 48 秒内未返回凭据。该次没有尝试 WebSocket 握手。

| 验证点 | 实际结果 |
| --- | --- |
| Qwen3.8 真实连接、账号模型权限、`semantic_vad_ec` | `NOT_RUN`，WebSocket 尝试数 0 |
| `create_response=false`、`interrupt_response=false` 的字段接受与回显 | `NOT_RUN`，`session.update` 未发送 |
| 两个字段关闭后的 VAD、插话事件及无指令不生成 | `NOT_RUN`，合成 PCM 上行 0 字节 |
| 显式 `response.create` 及下行音频 | `NOT_RUN` |
| 回复中送入测试语音、主动 `response.cancel` 和同响应 `response.done` | `NOT_RUN` |
| 现有居民复刻音色 | `NOT_RUN`，现有 Realtime Adapter 只解析到配置的系统音色，本轮未获得可提交的已核验专属音色 ID。未判定任何具体音色 ID 不兼容 |
| 系统测试音色 | `NOT_RUN`，独立协议探测预备使用 `longanlingxin`，标签 `SYSTEM_TEST_ONLY`。未申请或创建音色 |

## 首轮探测输入与证据

- 纯本机合成输入为单声道 16 kHz PCM16LE。初始句请求从 1 慢数到 100 并逐项补短句，用来保留中断窗口。第二句明确要求停止计数。初始 98,427 样本，PCM SHA-256 `a96b8ede73329aec2b1bd657f5f2a0e29d561c7bdf2ae185bbdf29fb3938b6f8`。打断 46,516 样本，PCM SHA-256 `a7630fe2e429bd7ab9f275d13b6a7c151605a17e81a681d08400483b55de1272`。
- 计划发送北京工作空间 WebSocket 的 `session.update`，候选设置为 `semantic_vad_ec`、`threshold=0.2`、`silence_duration_ms=800`、`create_response=false`、`interrupt_response=false`。请求带 PCM 输入输出及输入转写，禁用联网搜索。本次只构建和检查了本地预检，以上是拟发参数。将来需分别核对 `session.updated` 的字段回执，以及独立于回执的 VAD、无指令响应、显式响应和取消事件。 [官方客户端事件](https://help.aliyun.com/zh/model-studio/client-events) · [官方服务端事件](https://help.aliyun.com/zh/model-studio/server-events)
- 本地 `events.redacted.ndjson` 只有 2 条合成 PCM 元数据，SHA-256 `69ab216e6fedf09a3687c0cfc658b170c813eb431482d5901269d98c2471fa9c`。`result.redacted.json` 记录 `bounded_timeout` 和 0 次 WebSocket 尝试，SHA-256 `7c62f59cfd2d32e9d8b5358acdb80f6381a6da5a6a3b19ac754714763fe94278`。没有真实请求或服务端帧可以归档。密钥、工作空间标识和语音数据未写进报告或脱敏事件。
- `bash tools/qwen38_apple_vp_lab/check.sh` 通过，非 DEBUG 对象无预检符号。独立运行器完成编译及输入格式检查，保留在本机，未经真实网络事件验收。

## 停止点

限定探测已完成，等待主控审核及用户授权接入联合实验窗口。居民专属音色仍需要已核验的现有音色 ID 才能单独验证。保留 `APPLE_VP_STS_READINESS = PASS_LIMITED`、`DEVICE_RUNS_THIS_TASK = 0`、`Formal_Test3 = BLOCKED` 和 `Test3.execution_authorized = false`。联合实验窗口与生产接入保持 `BLOCKED`。Stage 7 越界检查 `PASS`，本轮无生产、Runtime、DR、Apple VP 或平台 target 变更。
