# Docklet

在手机上跟进电脑里的 AI 任务。打开已配对的工作站，查看代码改动，决定是否允许执行命令，再读测试报告或播放录屏。任务在电脑上运行。

[![Docklet 演示，查看代码、审批测试命令、阅读报告和播放录屏](assets/docklet.webp)](https://github.com/DDGRCF/docklet/raw/refs/heads/main/assets/docklet.mp4)

[观看或下载宣传片](https://github.com/DDGRCF/docklet/raw/refs/heads/main/assets/docklet.mp4) · 25 秒 · 1080p · 中文字幕 · Android 离线示例

## 从这里开始

**[让 AI 安装 Bridge 或 Relay](docs/install.md)** · [统一下载 Android、Bridge 和 Relay](https://github.com/DDGRCF/docklet/releases/latest)

- **Android** 可从[发布页](https://github.com/DDGRCF/sidekick.android/releases)下载已发布的版本。开发分支的功能可能尚未发布。
- **iPhone 和 iPad** 见[客户端说明](https://github.com/DDGRCF/sidekick.ios/blob/main/README.md)，含离线示例和安装步骤。
- **Mac 开发预览** 面向 Apple Silicon 的菜单栏 Bridge 与投屏工作进程，尚待真机验收。见[构建和权限说明](macos/README.md)。
- **工作站** 运行 Bridge，管理 AI 会话、终端和文件。Relay 连接已配对的设备。参阅[连接与验证](https://github.com/DDGRCF/sidekick.server/blob/rust/docs/verification.md)及[运行方式](docs/remote-sync-design.md)。

## 本地 CLI

脚本、编辑器和桌面程序可以通过 `docklet` 管理会话、订阅事件、回复问题和传输附件。运行 `./scripts/docklet capabilities` 查询命令表。见[本地 CLI 与 JSON 接入示例](docs/local-cli.md)。

## 界面语言

Android、iPhone 和 iPad 默认跟随系统语言，支持简体中文和英文。Android 13 及以上可在 Docklet 的「设置 → 外观 → 语言」中切换，旧版 Android 跟随系统。iPhone 和 iPad 可在系统「设置 → App → Docklet → 语言」中选择。切换语言会保留工程名称、消息原文和终端输出。

## 给 Agent 安装 Skills

需要让 Agent 在手机上展示交互表单、发送报告或录屏、读取上传的附件时，参阅 [Docklet Bridge Skills 安装说明](skills/README.md)。四个 Skill 使用 `docklet-bridge` 系列名称。手机上传目录为 `.docklet/attachments/`，请同时更新 Bridge 和手机端。

## Android 会话工程

点右下角「＋」直接打开新建会话页，可在「所属工程」里选择或新建工程，也可以默认不加入工程。把一条会话拖到另一条上也能成组。长按工程或点右侧三点，都可以改名、换色、管理对话或删除工程。删除工程会保留对话和历史。工程名旁的绿点和数字显示正在工作的会话数，折叠后也能看到。详见[工程菜单与运行状态](docs/remote-sync-android.md)。

## 本地开发

主仓库记录三个子模块的兼容版本。首次获取时一并检出子模块。

```bash
git clone --recurse-submodules https://github.com/DDGRCF/docklet.git
cd docklet
```

已有副本更新主仓库后，运行 `git submodule update --init --recursive` 同步对应版本。

| 子模块 | 开发分支 | 说明 |
| --- | --- | --- |
| [android](android) | rust | Android 应用、测试和协议副本 |
| [ios](ios) | main | iPhone、iPad 应用及 Rust 通信层 |
| [server](server) | rust | Bridge、Relay、协议定义与部署工具 |

运行 `./scripts/check` 比对三端协议，检查模块边界、Android 图标和更新发布流程。脚本测试包含模拟故障和回滚，结束时应显示通过。构建需要对应平台的开发环境，iOS 使用 macOS 和 Xcode。

```bash
./scripts/update android --build-only
./scripts/update server --build-only
./scripts/pack --dry-run
```

`./scripts/pack` 默认向现有 Android 仓库发布。完整步骤见[更新与发布](docs/update-workflow.md)。应用包名、签名、协议字段、服务名和现有子仓库地址沿用原值，保证升级兼容。

远程 CI 运行同一套 `./scripts/check`。推送主仓库前先同步子模块提交。

## 工程入口

- [在手机上用 Rig 协调 Agent](docs/rig.md)
- [远程同步设计](docs/remote-sync-design.md)
- [图标源文件](assets/docklet.svg) · `./scripts/icons --ios` 同步双端资源
- [更新记录](CHANGELOG.md)
