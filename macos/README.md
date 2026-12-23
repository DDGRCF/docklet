# Docklet for Mac 开发预览

面向 macOS 14 及以上的 Apple Silicon。当前只在 Linux 完成 Rust 回归、Swift 语法与独立协议测试。尚未完成 Xcode 类型检查、签名、真机投屏和键鼠验收。请在隔离的测试桌面上验证。

## 构建

1. 按 [Rust 构建说明](../server/docs/build.md)在受限 Linux 构建机运行 `make macos-bridge`。只构建 Apple arm64 Bridge，Relay 仍在 Linux。将产物保留在 Mac 检出目录的 `server/target/aarch64-apple-darwin/release/sidekick-bridge` 并保留可执行位。
2. 在装有 Xcode 和 XcodeGen 的 Mac 上，从主仓库运行 `./scripts/update bridge --build-only`。脚本运行 Swift 协议测试、生成工程、构建本地应用包、检查签名并验证内嵌 Bridge 的版本命令。输出位于 `macos/.build/Build/Products/Release/Docklet.app`。本地签名用于调试，未公证，不自动安装。
3. 在 Linux 或 Mac 上可单独执行 `./macos/check`。它只解析 Swift 源码并编译不依赖桌面框架的测试。

## 使用与授权

从菜单栏选择 Bridge 配置和已配对身份目录，再启动 Bridge。没有身份目录时只运行本地服务。沿用现有 Relay 客户端，地址须为配置和身份记录一致的回环 WebSocket 端点。未实现首次配对向导。登录时打开菜单栏由用户主动开启，默认不会启动服务。

每次共享都在 Mac 上确认。可选择单个显示器，或明确允许在列出的最多四个显示器间切换。只读模式不接受键鼠输入。控制模式需要辅助功能权限，键鼠作用于整台 Mac。剪贴板写入单独勾选，默认关闭，不读取系统剪贴板。点击菜单栏的停止按钮可退出当次共享。锁屏、切换用户或显示器休眠会请求终止共享。此版本不保存免确认授权。

## 实现与依赖

- Rust Bridge 负责设备身份、权限请求路由和工作进程生命周期。Swift 菜单和投屏使用同一应用程序的独立进程，通过标准流交换 v5 协商消息。匿名管道关闭时退出，输入队列最多 64 项，超过 250 毫秒的积压输入不回放。
- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-in-macos) 只采集画面。按 Retina 像素尺寸等比缩放，输出偶数边长，默认上限 720p 30 fps，最高档请求 1080p 60 fps。静态画面每秒补帧。实际尺寸、帧率与时延需实测。
- [VideoToolbox](https://developer.apple.com/videos/play/wwdc2021/10158/) 探测低延迟 H.264 硬编。探测通过且对端声明支持时优先协商 H.264，否则优先 VP8。实际编码由 WebRTC 管理，探测不保证会话一定使用硬件。未做直播中切换编码器。
- 复用 iOS 锁定的 [WebRTC 159.0.0](https://github.com/stasel/WebRTC/blob/159.0.0/Package.swift)。SwiftPM 清单使用校验和固定的预编译 XCFramework，不引入额外 Swift 包。分发脚本采用 BSD-3-Clause，发布前须核对 [WebRTC 许可与第三方声明](https://webrtc.org/support/license)。预编译原生代码随应用加载，尚未在 Mac 验证二进制、签名和运行时行为。

## 真机验收

- 用空白测试桌面检查首次拒绝、仅查看、允许控制和剪贴板单独授权。拒绝后不得出现画面。手机请求控制而 Mac 只允许查看时，验证 input-0 通道。
- 分别使用 Android 和 iOS 验证首帧、横竖双屏、切换画质、静止 30 秒、恢复移动、断网和重新连接。检查实际协商编码与视频轨方向。
- 验证锁屏、撤销授权、休眠、退出 Bridge、关闭手机页面后不再采集或接受输入。确认鼠标拖动已释放，无残留工作进程。
