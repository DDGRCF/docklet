# Docklet

<img src="assets/docklet.svg" width="108" alt="Docklet">

用手机管理电脑上的 AI 会话、工作区和终端。Bridge 在电脑上运行，Relay 连接手机与已配对的电脑。Android、iOS 和服务端在这里共同维护，构建与发布不依赖 Neovim 插件仓库。

| 子模块 | 开发分支 | 说明 |
| --- | --- | --- |
| [android](android) | rust | Android 应用、测试和协议副本 |
| [ios](ios) | main | iPhone、iPad 应用及 Rust 通信层 |
| [server](server) | rust | Bridge、Relay、协议定义与部署工具 |

## Android 会话工程

点会话页右上角的文件夹加号新建工程，也可以把一条会话拖到另一条上成组。长按工程或点右侧三点，都可以改名、换色、管理对话或删除工程。删除工程会保留对话和历史。工程名旁的小转圈显示正在工作的会话数，折叠后也能看到。详见[工程菜单与运行状态](docs/remote-sync-android.md)。

## 本地开发

主仓库使用 main 分支。首次迁移的提交仅在本机，当前可直接使用已有工作区。若需另建本地副本，在本仓库根目录执行以下命令，将最后一个参数换成目标目录。它从本机读取已提交版本，不会访问远程仓库。

```bash
git -c protocol.file.allow=always clone --recurse-submodules \
  -c "submodule.android.url=$PWD/android" \
  -c "submodule.ios.url=$PWD/ios" \
  -c "submodule.server.url=$PWD/server" . /tmp/docklet-copy
```

运行 `./scripts/check` 比对三端协议，检查模块边界、Android 图标和更新发布流程。脚本测试包含模拟故障和回滚，结束时应显示通过。构建需要对应平台的开发环境，iOS 使用 macOS 和 Xcode。

```bash
./scripts/update android --build-only
./scripts/update server --build-only
./scripts/pack --dry-run
```

`./scripts/pack` 默认向现有 Android 仓库发布。完整步骤见[更新与发布](docs/update-workflow.md)。应用包名、签名、协议字段、服务名和现有子仓库地址沿用原值，保证升级兼容。

远程 CI 运行同一套 `./scripts/check`。推送主仓库前应先同步子模块提交。如果子仓库为私有，在主仓库设置有源码只读权限的 `DOCKLET_READ_TOKEN`。

## 工程入口

- [远程同步和编辑器兼容边界](docs/remote-sync-design.md)
- [Bridge Skills](skills/README.md)
- [图标源文件](assets/docklet.svg) · `./scripts/icons --ios` 同步双端资源
- [更新记录](CHANGELOG.md)
