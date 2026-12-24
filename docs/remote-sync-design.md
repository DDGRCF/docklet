# Docklet 远程同步

## Rig 工作区

空闲 state 在 RigResponse.model_catalog 返回已导入、可导入和失效三组配置，RigResponse.model_id 是工作区选择。import_model 只能导入候选项，select_model 只接受已导入的可用编号，remove_model 只撤销本工作区的引用。模型列表不含端点和认证信息，Relay 无需改动。

Android 的 [Rig 计划与执行记录](rig.md) 由工作站保存。空闲状态下通过 tasks_supported 显示入口，tasks 获取执行和计划，schedule、pause、resume、cancel 修改计划。Android Hello 声明 rig_alerts_v1 后通过同一加密连接接收无正文提醒，点通知用 locate 按随机任务编号重新定位目录。断线时由工作站继续执行，完全离线的手机在重连后补收。详见[服务端设计](../server/docs/design-v3.md)。

空闲 `state` 快照的 `skills` 提供项目、Rig 专用和用户通用目录合并后的技能名和简介，同名按上述顺序优先。自动协作的 `send` 可在 `skill` 指定一个名称，Bridge 在接纳前重读并校验。空值保留按需加载行为，正文不进入协议快照。

Bridge 的 `rig_v1` 能力对应 V3 的 `rig` 和 `rig_resp` 两种帧。手机发送协调请求并按目录取快照，原生 Agent 的订阅、审批、重连和历史仍走普通会话路径。协调器在工作站执行工具。工具记录只保存工具名及是否成功。待审批快照额外返回一次性编号和预览，批准和拒绝均需匹配轮次与编号。新手机通过非空 tool_policy 判断能力，旧手机发送空值时只开放原有查询和委派。移交不重启 Agent，Bridge 解除跟进后通过持久化的移交标识通知后续推理。详见 [Rig 使用与数据范围](rig.md)。

## 会话列表

Codex 的实时会话接收原生改名。历史列表生成时从同一个 Codex 数据目录读取原生线程名，对话文件未更新也可获得新名字。没有原生名称时，仍取第一条有效用户请求。列表缓存有两秒有效期，手机已缓存的历史需刷新后才能显示更新。

手机临时断网、切换网络或 Relay 重连时，Bridge 保留托管的 Agent，释放旧连接的订阅队列。重新连接后，客户端可用原会话标识和已收到的消息序号订阅增量，取回当前运行状态和待答请求。收到重置事件时按快照恢复。等待审批的任务仍需用户答复。主动停止、进程被系统回收和 Bridge 重启会影响任务，详见[更新说明](update-workflow.md)。

Android 和 iOS 直接使用 Session.title、last_reply_preview 和 activity。标题和回复预览由 Bridge 随会话快照同步，历史页使用 HistoryEntry 的 title 和 preview。客户端不请求模型生成摘要，也不主动触发上下文压缩。

手机经 Relay 连接已配对的电脑。Bridge 管理本机工具、工作区、终端和桌面授权。Android 与 iOS 共享同一份协议。构建和检查均从本仓库根目录启动，不需要安装 Neovim 插件。

| 范围 | 入口 |
| --- | --- |
| 协议定义 | [remote.proto](../server/proto/sidekick/v1/remote.proto) |
| Rust Bridge 与 Relay | [V3 设计](../server/docs/design-v3.md)、[验证](../server/docs/verification.md) |
| Android | [客户端设计](remote-sync-android.md) |
| iOS | [客户端架构](../ios/docs/architecture.md) |
| 更新与发布 | [操作说明](update-workflow.md) |

修改协议后运行 `./android/scripts/sync-proto.sh`，同步 `ios/Rust/proto/remote.proto` 并核对各自编解码实现。运行 `./scripts/check` 检查三份定义和主仓库工具。

手机上传只使用会话工作目录中的 `.docklet/attachments/`。Bridge 和客户端须配套更新。旧附件保留原位，历史旧路径按普通文本处理。

## 独立运行

Bridge 负责原生 Agent 的启动、停止及恢复。默认数据目录为 `$XDG_DATA_HOME/sidekick-bridge`，未设置时使用 `~/.local/share/sidekick-bridge`。已有 `state_dir` 配置继续生效。新建终端由 Bridge 分配独立实例并按 SID 保存工作目录。原生会话绑定写入该目录下的 `runtime/`，不复制聊天正文。恢复内容仍来自对应 Agent 的历史文件。

会话列表只显示运行中的实例。没有 tmux 时仍可使用原生会话。恢复前按工具与对话编号核对存活终端，已有终端占用时应连接原实例。Pi 可通过带来源编号的切换请求接管对应终端，其他工具需先结束占用同一对话的终端再恢复。

## Bridge 的编辑器兼容设置

默认不探测编辑器或插件目录。需要联动时，在 Bridge 的 config.toml 顶层设置 `nvim_enabled = true`，并确保服务的 PATH 中有 nvim。旧的 `nvim_repo` 配置会被忽略。编辑器开启后才查注册表与运行时套接字。该开关仅供需要编辑器联动的客户端使用。Docklet Android 和 iOS 忽略编辑器连接状态、缓冲区和诊断信息，不发起编辑器打开或移交请求。文件浏览、Git 变更和普通会话移交继续使用原有接口。

## 本地验证

在主仓库运行 `make -C server verify` 后执行 `python3 tests/standalone.py`。测试使用临时目录和隔离 socket，PATH 中仅有模拟 Pi，覆盖启动、列表、停止与跨进程恢复，不连接 Relay。

旧版 [Go 架构](archive/remote-sync-design.md) 和 [服务端记录](archive/remote-sync-server.md) 仅供追溯。

## Bridge 平台适配

Relay 只支持 Linux。Bridge 基础会话可单独启用，也可在 Linux 构建时加上桌面投屏。Ubuntu 22.04 和 24.04 的基础容器检查见[验证手册](../server/docs/verification.md)。AMD 输出优先尝试 VA-API，优先硬件缩放，缺少可用的后处理器时可尝试 CPU 转色后硬编。硬编预热失败时，在发送协商信息前可沿用本次授权尝试一次 VP8。

macOS 预览版通过菜单栏应用内的 Swift 工作进程处理投屏和输入，每次在电脑上确认。尚未验证真机或接入原生终端。见 [Mac 说明](../macos/README.md)。客户端按 Bridge 握手能力显示可用功能。详见[平台边界](../server/docs/design-v3.md)。
