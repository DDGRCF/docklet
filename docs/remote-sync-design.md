# Docklet 远程同步

手机经 Relay 连接已配对的电脑。Bridge 管理本机工具、工作区、终端和桌面授权。Android 与 iOS 共享同一份协议。构建和检查均从本仓库根目录启动，不需要安装 Neovim 插件。

| 范围 | 入口 |
| --- | --- |
| 协议定义 | [remote.proto](../server/proto/sidekick/v1/remote.proto) |
| Rust Bridge 与 Relay | [V3 设计](../server/docs/design-v3.md)、[验证](../server/docs/verification.md) |
| Android | [客户端设计](remote-sync-android.md) |
| iOS | [客户端架构](../ios/docs/architecture.md) |
| 更新与发布 | [操作说明](update-workflow.md) |

修改协议后运行 `./android/scripts/sync-proto.sh`，同步 `ios/Rust/proto/remote.proto` 并核对各自编解码实现。运行 `./scripts/check` 检查三份定义和主仓库工具。

## 编辑器兼容边界

原生 Agent 会话由 Bridge 的 runtime 启动。旧会话的状态目录和部分 mux 绑定仍沿用插件格式，编辑器快照和 OpenInNvim 仍调用 Neovim。迁移仓库不会移动用户数据或切换已有服务。

下一步将状态目录和会话绑定交给 Bridge，并按电脑能力展示编辑器入口。验收时在没有 nvim 和插件状态文件的环境中验证配对、启动、恢复、审批、文件、终端及断线重连。对旧环境验证历史和绑定仍可识别，恢复不会重复启动同一会话。

旧版 [Go 架构](archive/remote-sync-design.md) 和 [服务端记录](archive/remote-sync-server.md) 仅供追溯。
