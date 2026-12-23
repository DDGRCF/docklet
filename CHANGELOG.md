# Docklet 更新记录

## [Unreleased]

### Features
- Android 0.3.63 新建会话时可选择或新建所属工程，Agent 或终端启动成功后自动归组。
- Android 右下角加号统一新建会话和工程，行内输入工程名称，统一图标底座圆角并用绿点标记运行中的工程。
- Android 发布标题和版本标签说明统一使用 Docklet，保留兼容的下载文件名。
- Android 和 iOS 移除 Neovim 页签、会话打开与编辑器上下文，Bridge 保留默认关闭的兼容选项。
- Android 工程长按和三点共用操作菜单，移除全屏管理页。
- 工程名称旁显示正在工作的会话数量，全部停止后自动隐藏。
- Bridge 独立保存原生会话和终端目录，Neovim 改为按需启用，Android 断开编辑器后仍可浏览文件和 Git。
- iOS 锁屏实时活动和演示工作区同步显示 Docklet。

- 在独立主仓库管理 Android、iOS、Bridge 和 Relay，迁入构建、发布、更新脚本及配套测试。
- Android 和 iOS 采用 Docklet 名称与浅底靛蓝图标，共用一份 SVG 源文件。

### Bug Fixes
- Android 等本机会话就绪后再定位工程，避免进入会话页或返回时工程从顶部滑回原位。

### Docs
- 更新 Docklet Skills 安装来源和会话接入说明，修正媒体卡片数量限制与上传路径示例。
- 新增 Docklet 独立宣传片与安装入口，支持通过 HTTPS 检出三个子模块，补全 iOS 推送步骤。
- 更新 Android 工程入口、运行状态和列表恢复说明。

- 迁入远程同步文档与 Bridge Skills，归档旧版 Go 设计。
