# Stage 7.5.11 · T3.5 · 最小集中验收取证

2026-12-13。批准基线 `84d49aad5101901e750d069ba961909384b26272`。候选源码 [`623fffc`](https://github.com/JerryYork3516/Eterna_Aftelle/commit/623fffc6835e0e06a7d280ada8a6a2220d8219f7)。本轮仅验 DEBUG 取证和离线核算。T3.5、Formal Test3、生产接入保持 BLOCKED。设备会话、真实模型 API 和生产迁移为 0。 [NativeVoice-Test3-v3](NativeVoice_Test3_v3_contract_2026-12-13.md) · [T3.4-R1](T3_4_R1_admission_rework_review_2026-12-13.md)

## 取证补齐

既有独立技术导出原先在 Audio Host 事实分支返回。现沿用这个导出，在原 schema 1 外层添加可选 `acceptance` 字段，该字段内部版本为 1。已有 R/C/H 记录和清理实现保持原样。联合窗口开始一次新尝试时开启同一个诊断缓冲中的低频记录。设备参数、Apple VP、Split AUHAL、Qwen3.8 会话请求、Runtime、工具和持久化的原有决定都沿用批准基线。

| 证据 | 记录边界与关联 |
| --- | --- |
| 会话身份与配置 | Provider 成功验证初始回执后记录本地连接 UUID 和 VAD 配置读回。关联同次 Runtime lease、route epoch、代际和导出构建摘要 |
| 同次采放、语音活动 | 从 Host 非零输出启动与 Source EOS 交付写入实际播放 token、turn 和 response。模型 VAD 在 Adapter 真实事件入口记录，以本机时基对照。上行记录每代第一批成功交给传输层的音频。数字事实供人工真实重叠见证交叉核对 |
| 中断和取消 | 原 Runtime 确认时刻 R、决定与目标绑定，并分别记录实际采纳的触发事件。Adapter 记录取消请求、成功入队、来自 Provider 的终态及成功退役旧代，通过本机关联码与已授权响应对齐。若没有远端终态而同连接旧代隔离成立，报告分别注明。已终止仍在播的场景核对先前终态 |
| 换代和旧代 | Host 确认原图已换代后，记录新采集 token 及软队列换代丢弃差值。Controller 在两座 Bridge 成功重绑后记录相同 decision。保留 N+1 上行、授权、响应和播放末端。Runtime、Adapter、Controller 各保留实际看到的旧代拒绝。重复的同类旧响应或旧 token 拒绝保留首时刻和计数 |
| 持久化和工具 | Runtime 记录授权和提交结果、同身份 History 提交成功或未提交，以及 Relationship/Memory 阶段的已持久化上下文版本增量。工具使用既有审计处置，附回合身份，不写名称、参数、文本和原始 Provider ID。旧代工具拒绝和越权副作用分开判断 |
| 容量和授权 | 每次尝试最多 2,048 条关键事实，满时保留已取得的记录并累加丢失。旧 16 条 R/C/H 容量及覆盖计数原样保留。联合窗口不启动高频同帧取证。其余实验入口的同帧配置不变。PCM 录证继续在换代停止，并保持原导出身份隔离和保留授权 |

这些记录只在 DEBUG 联合实验编译条件中存在，当前候选没有向音频实时回调加入采样、等待、文件写入或逐帧文本日志。历史源代码、录证和未验状态保留。物理播放与真实重叠由实操人员见证，数字交付只能支撑关联。Provider 入队和回执分别报告。

## 操作与输出

实际集中验收仍需主控审核和用户授权。运行时按照旧合同保留 53-A 的 5 次和 53-B 的 10 次，其中至少 3 个真实重叠。每次插话后留正常完整的 N+1 应答，让恢复事实能关联到同一代。熟悉流程的演示、未尝试、证据缺失单列。用户操作限手动开始、分组听证和停止。结束后要从窗口点击「导出诊断」，技术导出包含取证字段。PCM 封存继续按原授权单独保存。

```bash
# 用签名后将实际运行的主程序 SHA-256
python3 -B tools/native_voice_t35_evidence/check.py "$TECHNICAL_JSON" \
  --build-sha256 "$RUNNING_BINARY_SHA256" > "$WITNESS_JSON"
# 操作者在本机填写见证。未参与测试的播放序号从 samples 列表删除
python3 -B tools/native_voice_t35_evidence/check.py "$TECHNICAL_JSON" \
  --build-sha256 "$RUNNING_BINARY_SHA256" --notes "$WITNESS_JSON" > "$ACCEPTANCE_TABLE"
```

模板的序号是同一技术导出中 Source 播放开始的顺序。文件 SHA-256 用于绑定人工见证。编辑后保留 `exportSHA256`，不手工写决策 ID 或技术时标。

| JSON 字段 | 填写口径 |
| --- | --- |
| preflight | 核验后才将 `fixed_route`、`standard_mic_mode`、`approved_volume_groups`、`recording_consent`、`test_voice_consent` 设为 true |
| A | `group` 为 A，核对 `quiet` 和 `audible`。两次 `volume=normal`、两次 `volume=high` 且核对 `no_clipping`，一次 `volume=tail` 且观察满一秒后确认 `tail_observed` |
| B、C | `group` 为 B。`attempted`、`audible`、`clean_interruption`、`overlap`、`short` 根据实际听证。position 用 early、middle、late。effort 用 soft、normal、strong |

脚本结合逐次事实输出 53-A～E Markdown 表和退出码。缺运行身份、未知或溢出的计数、漏清理、错绑定、未完成的 N+1 或缺人工见证时，按具体项保留 FAIL 或 INCONCLUSIVE。53-C 仅计算 B 中拥有可辨人工重叠及同次 Source、VAD 佐证的条目。53-E 每次分别算 R→C、C→H 和 R→H，超 50 ms 失败。导出含本机相关标识，提交或外发只使用脱敏表和摘要。

## 离线核验与指纹

| 入口 | 实测 |
| --- | --- |
| P3 `qwen38-v3` | 167 项通过。Fake 采放及回调验证 R/C/H、唯一决定、受影响旧代和持久化回归、导出同次代际绑定、首条和满容量保留及重复拒绝计数 |
| 假 WebSocket | 26 项通过。核对单次取消、Provider 终态、旧 PCM 拒绝、同连接换代和 N+1 上行 |
| 原中断、持久化、工具权限 | 28 组 239 项通过，工具 7 组 143 项通过。只运行假 Provider 和本地夹具 |
| Python 核算 | 7 组通过，合成 5+10 正控及假中断、旧代持久化、超时和错令牌、记录丢失、来源错配、缺物理重叠等反例 |
| Debug 与 Release | 两种音频构建成功，均未启动。使用 Xcode 27.2，部署目标 26.5，关闭签名并排除粒子 Metal 着色器。既有并发、弃用和沙盒告警保留。SwiftFormat 和 SwiftLint 未取得可执行文件 |
| 版本化 Guard | 新版检查通过，Debug 有取证通路，标准 Release 无新增类型及入口。交换产物负控失败。保留原 Guard、原基线与原失败 |

原 Guard 继续在第 48 行退出 1。53 处共 225 次求值，仍为同样 12 处失败，失败求值由 18 增至 19，第 82 行新增 `RealtimeWebSocketTransport.swift` 的诊断缓冲变更。相对历史基线范围外 18 项，本候选为 23 项，相对 R1 增 1 项。新版封存源码清单，复用 R1 项目对象、本地化、回调调用图和 Release 隔离检查。C 回调分配反例仍会被拒。

| 身份 | 指纹 |
| --- | --- |
| 候选源码提交 | `623fffc6835e0e06a7d280ada8a6a2220d8219f7` |
| apps 树 | `a69423d8cd4c79442fde89d0c0663afb7a6123e5` |
| `git ls-tree -r 候选 -- apps brain shared-protocol` 的 SHA-256 | `18706f8aecf83892dc2fbc9627b619c7881808896583e0a40d16512b6bb9294a` |
| 本轮离线 Debug 主程序 SHA-256 | `9bd2f576f1d7ba19c8e0fe1258aeac49eaab928529346373f5cdb96a8ae75cca` |
| 本轮离线 Release 主程序 SHA-256 | `283e734169a47a7a91a961cbf28a1e6a5e4986ee56119f19be038cb5bc7cea46` |

复用 R1 的构建命令、已校验夹具与离线测试。原中断回归的临时归档使用上表候选源码 SHA。新增检查命令如下。

```bash
export MACOSX_DEPLOYMENT_TARGET=26.5
bash tools/native_voice_transport_p3_tests/check.sh qwen38-v3 "${TEST_RESIDENT:?}"
python3 -B tools/native_voice_t35_evidence/test_check.py
python3 -B tools/native_voice_t35_evidence/guard.py --debug "$DEBUG_BINARY" --release "$RELEASE_BINARY"
```

**Stage 7 禁止项检查 PASS。** 生产源文件变更范围限定为五个文件的 DEBUG 诊断及导出。未改外部 Runtime API、DR schema、平台 target 或 Stage 8。修改清单以源码提交、两个既有测试入口及本次审计工具和报告为准。真实采放、服务和生产迁移为 0。全部 53-A～E 的真人状态仍为 NOT_RUN。等待 GPT 主控审核，尚未授权启动。
