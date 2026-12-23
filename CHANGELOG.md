# Docklet 更新记录

## [Unreleased]

### Features
- iOS 真机包使用 macOS 26 构建，云端会检查并补装 Metal 工具链，中文界面测试固定使用简体中文，修复实时活动的 Swift 6 并发编译错误。
- Android 0.3.68（84）发布中英文界面，并统一工程内外的会话状态图标。
- Android 和 iOS 界面支持简体中文和英文，默认跟随系统语言。
- macOS Bridge 开发预览按应用包定位 Swift 投屏进程，沿用 v5 协议，Relay 仅支持 Linux。
- Bridge 拆分进程、终端和投屏模块，AMD 输出优先 VA-API，协商前预热失败可在同一授权内回退一次 VP8。
- Bridge 隔离 Linux 终端与主机能力，加入 Ubuntu 基础容器检查，区分 AMD 和 Intel 输出缓存并支持系统内存转 VA 硬编。
- Android 工程内外统一会话状态图标，工作中显示旋转圆环，空闲显示灰色空心圆，保留工程运行数量。
- Android 工程成员图标左侧增加独立灰色短折线，折线和工程色条均不占布局宽度。
- Android 工程左侧常驻 3dp 色条，相邻工程无间距。按现有顺序显示分区和数量，无工程时隐藏「未分组」。
- Android 工程成员行沿用较浅的工程底色，拖入时整组高亮，放入后淡出。
- Android 工程支持 15 种图标与 8 种配色，可实时预览并恢复默认。
- Android 工程改为直角通栏，文件夹组头与缩进的会话行分层显示，保留工程配色和运行状态。
- Android 推理引擎仅提供在线安装，保留本地 .litertlm 模型和屏幕预览引擎的导入入口。
- Android 0.3.64 右下角加号直接打开新建会话页，在「所属工程」中选择或新建工程。
- Android 支持从系统文件管理器导入匹配的 .litertlm 模型，模型、引擎、字体、视频和应用更新共用下载进度条。
- 四个 Bridge Skill 改用 docklet-bridge 系列名称，手机上传路径统一为 `.docklet/attachments/`，不再识别旧路径。
- Android 0.3.63 新建会话时可选择或新建所属工程，Agent 或终端启动成功后自动归组。
- Android 统一图标底座圆角并用绿点标记运行中的工程。
- Android 发布标题和版本标签说明统一使用 Docklet，保留兼容的下载文件名。
- Android 和 iOS 移除 Neovim 页签、会话打开与编辑器上下文，Bridge 保留默认关闭的兼容选项。
- Android 工程长按和三点共用操作菜单，移除全屏管理页。
- 工程名称旁显示正在工作的会话数量，全部停止后自动隐藏。
- Bridge 独立保存原生会话和终端目录，Neovim 改为按需启用，Android 断开编辑器后仍可浏览文件和 Git。
- iOS 锁屏实时活动和演示工作区同步显示 Docklet。

- 在独立主仓库管理 Android、iOS、Bridge 和 Relay，迁入构建、发布、更新脚本及配套测试。
- Android 和 iOS 采用 Docklet 名称与浅底靛蓝图标，共用一份 SVG 源文件。

### Bug Fixes
- Bridge 将 ACP 表单映射为提问卡，按原请求提交回答。中断时取消待答请求，超时后关闭无响应的会话进程。
- Android 等本机会话就绪后再定位工程，避免进入会话页或返回时工程从顶部滑回原位。

### Docs
- 更新 Docklet Skills 安装来源和会话接入说明，修正媒体卡片数量限制与上传路径示例。
- 新增 Docklet 独立宣传片与安装入口，支持通过 HTTPS 检出三个子模块，补全 iOS 推送步骤。
- 更新 Android 工程入口、运行状态和列表恢复说明。

- 迁入远程同步文档与 Bridge Skills，归档旧版 Go 设计。
