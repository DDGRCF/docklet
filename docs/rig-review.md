# Docklet Rig 框架评审

2026-12-24。评审对象为 Android 通过 Bridge 发起的工作区任务。上轮基线为主仓 `386b6b1`、服务端 `eb6014d`、Android `e2d141e`。本轮复评服务端 `2683de3` 和 Android `d820bbd`。以一项任务从发送到回执、失败和人工接手的过程为主线。服务商数量、插件数量、模型答题效果均不计分。

## 一次请求如何流转

```mermaid
flowchart LR
    Phone[Android] --> Manager[工作区请求]
    Schedule[计划调度] --> Manager
    Manager --> Worker[单轮执行]
    Worker --> Provider[Rig 服务商]
    Provider -->|CompletionResponse| Validate[原生调用校验]
    Validate -->|纯文本| Finish[正式回复]
    Validate -->|ToolCall| Batch[有序工具批次]
    Validate -->|派工| Agent[受管会话]
    Batch -->|需要确认| Gate[手机审批]
    Gate -->|批准或拒绝| Batch
    Batch -->|调用与结果配对| Context[工作记忆]
    Context --> Worker
    Agent -->|完成回执| Worker
    Agent -->|用户接手| Independent[独立会话]
    Provider -.->|临时文本| Snapshot[当前快照]
    Finish --> Snapshot
    Snapshot --> Phone
```

服务商流中的文本片段只更新当前快照。完整回复中的工具参数沿用 SDK 原生对象。执行后先去掉写入内容、命令和无效参数，再把原生调用与结果放入下一轮。协议编码、工具自身的结构化数据和持久化仍可使用 JSON。

## 用哪些设计做参照

| 关注点 | 参考实现 | Docklet 的选择 |
| --- | --- | --- |
| 入口和执行循环 | [Hermes 架构](https://hermesagent.com/docs/developer-guide/architecture) 将不同入口接到同一个对话执行流程，分开管理服务商和任务调度 | 手机请求和定时触发进入同一个 Manager。Worker 归工作区所有，断开手机连接不丢失本轮控制状态 |
| 新增工具的维护成本 | [Hermes 工具注册表](https://github.com/NousResearch/hermes-agent/blob/main/tools/registry.py) 把工具定义和处理函数关联起来 | 在同一处声明工具名称、参数、权限和模型定义。执行器按 Rust 枚举穷尽匹配，新增工具漏写执行分支会编译失败 |
| 中断与工具回执 | [Pi 1.10.0 执行循环](https://github.com/earendil-works/pi/blob/v1.10.0/packages/agent/src/agent-loop.ts) 把追加指令、工具批次和结果作为循环的一部分处理 | 轮次版本控制移交，指令序号控制追加请求。仅独立读取可并行，有副作用的操作逐项复核 |
| 上下文切分 | [rig-memory 的 Pi 压缩模块](https://github.com/0xPlaygrounds/rig/blob/681638ff4d5d9dc84b115568947da9396a055a5c/crates/rig-memory/src/compaction/pi.rs) 切分时维护调用与回执的配对关系 | 一次生成助手调用和工具结果两条原生消息，估算、压缩、重放共用。审批、移交、长期记忆分别保存 |

分数只评价本地实现。Hermes 与 Pi 没有接入同一套 Docklet 手机协议和测试环境，不给它们虚构实测分数。每项满分 5 分，须有完整流程、明确的边界处理和可复查的回归证据。有明确局部缺口扣 1 分，缺关键分支扣 2 分，只有孤立实现最多 2 分，缺失为 0 分。越权执行、重复写入、移交后继续控制或截断时执行动作，任何一项复现都不能验收。

## 功能闭环

| 验收项 | 分数 | 本地证据与缺口 |
| --- | ---: | --- |
| 发送、读取、带证据回答 | 5 | `native_stream_reads_once_and_replays_one_result` 经过两轮回环 HTTP、SDK 流和一次真实临时文件读取，第二轮只有一份工具结果 |
| 失败与恢复提示 | 5 | `failed_inference_reports_only_the_category_to_the_phone` 用六种 HTTP 响应检查分类和脱敏。Android 验证九种提示，刷新只取状态，避免重发任务 |
| 批次正确性 | 5 | `ordered_results_keep_invalid_and_denied_slots`、`truncated_output_and_duplicate_ids_never_write` 核对顺序、单项失败与整批拒绝 |
| 读写与审批 | 5 | `phone_gate_and_policy`、`scoped_edits_and_reads` 核对拒绝写入、读后修改、审批过期和命令确认 |
| 协作与移交 | 5 | `reads_scoped_artifacts_and_delegates_again`、`promote_live_call_and_recall_after_reconnect` 验证受管对话、产物、补派和移交 |
| 追加与停止 | 5 | `guidance_replaces_inflight_plan`、`approvals_bind_each_effect_and_denial_or_stop_blocks_remaining_writes` 核对旧计划失效和后续写入被阻止 |
| 断线和重启 | 5 | `task_book_survives_reconnect`、`interrupted_runs_do_not_repeat_writes_or_delegation` 核对恢复、漏跑和禁止重放副作用 |
| 记忆和遗忘 | 5 | `proposed_memories_are_bound_to_visible_sources_and_turn`、`retention_review_and_forgetting_survive_reconnect` 核对引用、用户确认与遗忘 |

## 代码架构

| 验收项 | 分数 | 本地证据与缺口 |
| --- | ---: | --- |
| 接入与调度分离 | 5 | [rig.rs](../server/src/bridge/remote_handler/rig.rs) 处理手机动作，[worker.rs](../server/src/bridge/remote_handler/rig/worker.rs) 独立持有推理和任务预算，计划也使用同一条路径 |
| 模型和传输分离 | 5 | [rig_provider.rs](../server/src/bridge/rig_provider.rs) 只接入注册表和流式模型，传输限制集中在 [http.rs](../server/src/bridge/rig_provider/http.rs)。四种协议共用工具调度 |
| 结果的数据流 | 5 | [native.rs](../server/src/bridge/remote_handler/rig/native.rs) 直接消费 CompletionResponse 与 ToolCall。schema 校验后借用参数解码，文本 JSON 不产生操作 |
| 工具扩展 | 5 | [registry.rs](../server/src/bridge/remote_handler/rig/registry.rs) 集中声明 22 个工具。每个工具都用仅必填字段和全部字段两组样例检查校验与解码。只读可见性、并行资格和运行时复核使用同一权限分类 |
| 调度器复杂度 | 5 | `Scope` 按会话归属保存工具目录、回执和记忆缓存，`Step` 绑定单次推理、权限和草稿。追加指令只撤销当前推理，移交会清除旧目录和回执，均不重置工具预算。见 `guidance_replaces_inflight_plan` 和移交回归 |
| 上下文和控制状态隔离 | 5 | `compacted_dialogue_and_tool_pairs_preserve_control_state` 与 `compacted_batch_keeps_every_call_and_error` 覆盖消息切分、原编号、错误状态与不受摘要影响的会话归属 |
| 有界执行与清理 | 5 | 逐轮限制时长、工具次数、派工数、流量和并行度。模型取消丢弃子进程。流式取消、工具预算、独立回答均有回归 |

## Docklet 适配性

| 验收项 | 分数 | 本地证据与缺口 |
| --- | ---: | --- |
| Android 操作与反馈 | 4 | [RigWorkspace](../android/app/src/main/kotlin/dev/ddgrcf/sidekick/ui/RigWorkspace.kt) 约每 1.1 秒刷新。`interruptedStateRefreshRecoversWithoutSendingAnotherPrompt` 模拟断线后取回原任务。`foregroundRecoveryClearsOnlyTheFailedStatusRead` 模拟前后台切换。尚缺真机弱网联调 |
| 工作区权限 | 5 | 注册目录约束、技能作用域和任务归属均由 Bridge 核对。空策略被拒绝，独立回答禁用工具。见 `project_skill_is_scoped_to_one_auto_turn` |
| 移动端控制独立性 | 5 | `losing_model_access_does_not_lock_an_active_approval` 检查撤下模型配置后已打开工作区可查看、停止或拒绝，禁止批准和新推理 |
| 本地运维 | 4 | 只读私有密钥文件，模型地址固定，回环覆盖四种服务商流式协议。未用真实账户验证服务商鉴权、网络和模型差异 |
| 仓库集成 | 5 | 复用原有帧、任务簿和独立会话接口。主仓协议一致性检查、受限构建、容器测试和启动检查均有明确入口 |

## 实测记录

服务端宿主验证通过 881 项，其中 63 项与 Rig 直接相关。容器通过 869 项。两组覆盖重叠，分开统计。Bridge 发布构建与启动检查通过。

Android 从独立快照执行全量单元测试，快照与提交 `d820bbd` 的 Git 目录树一致。应用模块 61 个测试类共 512 项通过，含 RigMentionTest 2 项和 RigWorkspaceTest 18 项。六个核心模块另有 40 项命中 Gradle 缓存，共 552 项，零跳过。Debug APK 构建通过。未运行设备测试或真实服务商联调。

## 如何复核

在主仓串行运行 `make -C server rig-test`、`./scripts/update bridge --build-only` 和 `./scripts/check`。Android 全量单元测试与 Debug 构建使用 `./scripts/update android --build-only --offline`。真实模型验收见[验证手册](../server/docs/verification.md#rig-工具循环)，会使用指定账户额度。测试结果记录在[工作交接](../server/docs/progress.md)。

### 仍需实机复核的场景

用临时工作区、合成任务和隔离账户测试。只记录状态、操作次数和是否通过，避免采集对话正文、审批令牌和凭据。

| 场景 | 操作 | 验收条件 |
| --- | --- | --- |
| 手机断线 | 发出一次只读查询，断开手机网络，在后台恢复网络并返回原任务 | 恢复后显示当前快照，旧的断线提示消失。查询和任务各只有一份 |
| 审批回包丢失 | 对临时文件的单次修改点批准，断网后恢复，点刷新 | 修改最多发生一次。未确定执行结果前，手机不会把恢复连接当作批准成功，也不会自动重放审批 |
| 真实服务商 | 使用验证手册里的隔离样本分别读取、拒绝和批准一次 | 三次均通过验证，拒绝不改文件，批准只改目标文字，旧审批不能复用 |

## 复评结论

本轮工程自评 **98/100**，功能闭环 40/40、代码架构 35/35、Docklet 适配性 23/25。沿用上轮 95 分的量表，失败提示、工具扩展和调度器复杂度各加 1 分。保留的两项扣分分别需要 Android 真机弱网与后台恢复测试、真实服务商的隔离账户联调。
